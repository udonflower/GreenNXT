import base64
from datetime import datetime, timezone
from pathlib import Path
from typing import List, Optional
from fastapi import FastAPI, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from .ai_engine import DELTA_T_HOURS, GreenNXTAIEngine
from .cmms_engine import CMMSEngine
from .database import init_db, repo
from .excel_import import parse_user_data_file
from .models import (
    BatchSimulationRequest,
    OperatingMode,
    ProfileCreate,
    ProfileRecord,
    SummaryMetrics,
    TelemetryInput,
    TelemetryPrediction,
    WorkOrder,
)

app = FastAPI(
    title="GreenNXT Digital Twin API",
    description="AI-Driven Digital Twin for Smart Facility Management & GBI Compliance",
    version="2.1.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Initialize database tables and hydrate in-memory caches from persisted state
init_db()

ai_engine = GreenNXTAIEngine()
cmms_engine = CMMSEngine()
cmms_engine.work_orders = repo.list_work_orders(limit=200)
telemetry_log: List[TelemetryPrediction] = repo.list_telemetry(limit=500)
active_sockets: List[WebSocket] = []


@app.get("/health")
def health() -> dict:
    db_status = repo.get_db_status()
    return {
        "status": "ok",
        "model_r2": round(ai_engine.r2, 4),
        "model_rmse": round(ai_engine.rmse, 4),
        "records_count": db_status["total_records"],
        "database": db_status,
    }


@app.get("/api/db/status")
def database_status() -> dict:
    """Return live database engine info and persisted row counts."""
    return repo.get_db_status()


class DatabaseConnectRequest(BaseModel):
    database_url: str = ""
    migrate_local_data: bool = True


@app.get("/api/db/tables/{table_name}")
def read_database_table(
    table_name: str,
    limit: int = 100,
    mode: Optional[str] = None,
) -> dict:
    """Return newest rows and schema columns for the built-in Database Viewer."""
    try:
        return repo.get_table_rows(table_name=table_name, limit=limit, mode=mode)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@app.post("/api/db/test")
def test_database_connection(req: DatabaseConnectRequest) -> dict:
    """Test connectivity to a Supabase/PostgreSQL or local SQLite database without switching."""
    try:
        return repo.test_connection(req.database_url)
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Connection failed: {exc}") from exc


@app.post("/api/db/connect")
def connect_database(req: DatabaseConnectRequest) -> dict:
    """Connect GreenNXT to Supabase/PostgreSQL (or revert to SQLite) and optionally migrate data."""
    try:
        result = repo.connect_database(
            req.database_url,
            migrate_local_data=req.migrate_local_data,
        )
        cmms_engine.work_orders = repo.list_work_orders(limit=200)
        telemetry_log[:] = repo.list_telemetry(limit=500)
        return result
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Could not connect database: {exc}") from exc


_VALID_PROFILE_ROLES = {"technician", "manager", "system_admin"}


@app.get("/api/profiles", response_model=List[ProfileRecord])
def list_profiles() -> List[dict]:
    """List persisted UEM Edgenta AMS facility staff profiles."""
    return repo.list_profiles(limit=100)


@app.post("/api/profiles", response_model=ProfileRecord)
def create_profile(payload: ProfileCreate) -> dict:
    """Create a facility manager, technician, or system admin profile."""
    normalized_role = payload.role.strip().lower()
    if normalized_role not in _VALID_PROFILE_ROLES:
        raise HTTPException(
            status_code=400,
            detail="Role must be one of: technician, manager, system_admin.",
        )
    return repo.create_profile(
        name=payload.name,
        role=normalized_role,
        email=payload.email,
        assigned_site=payload.assigned_site,
        fcm_token=payload.fcm_token,
    )


@app.post("/api/telemetry")
async def ingest_telemetry(payload: TelemetryInput) -> dict:
    prediction = ai_engine.evaluate_step(payload)
    telemetry_log.append(prediction)
    repo.save_telemetry(prediction)

    work_order = cmms_engine.evaluate(payload, prediction)
    if work_order is not None:
        repo.save_work_order(work_order)

    message = {
        "type": "telemetry_update",
        "prediction": prediction.model_dump(mode="json"),
        "work_order": work_order.model_dump(mode="json") if work_order else None,
    }
    for ws in list(active_sockets):
        try:
            await ws.send_json(message)
        except Exception:
            active_sockets.remove(ws)

    return message


@app.post("/api/telemetry/batch")
def run_user_data_batch(req: BatchSimulationRequest) -> dict:
    """Process manually entered/uploaded user dataset rows and persist them."""
    predictions: List[TelemetryPrediction] = []
    triggered_orders: List[WorkOrder] = []
    batch_cmms = CMMSEngine()

    for row in req.records:
        row.mode = OperatingMode.USER_DATA
        pred = ai_engine.evaluate_step(row)
        predictions.append(pred)
        telemetry_log.append(pred)
        wo = batch_cmms.evaluate(row, pred)
        if wo and wo not in triggered_orders:
            triggered_orders.append(wo)
            cmms_engine.work_orders.insert(0, wo)

    summary = _compute_summary(predictions, len(triggered_orders))
    saved_session = None
    if predictions:
        saved_session = repo.save_import_session(
            filename=f"Manual Entry ({len(predictions)} rows)",
            source="manual_batch",
            predictions=predictions,
            summary=summary,
            work_orders=triggered_orders,
        )

    return {
        "session": saved_session,
        "summary": summary.model_dump(mode="json"),
        "predictions": [p.model_dump(mode="json") for p in predictions],
        "work_orders": [w.model_dump(mode="json") for w in triggered_orders],
    }


@app.get("/api/simulate-14day")
def simulate_14_day_ashrae() -> dict:
    """Run the 14-day (1,344-timestep) ASHRAE 90.1 baseline vs GreenNXT simulation."""
    predictions = [ai_engine.evaluate_step(r) for r in ai_engine.reference_14day_records]
    summary = _compute_summary(predictions, len(cmms_engine.work_orders))
    return {
        "summary": summary.model_dump(mode="json"),
        "sample_predictions": [p.model_dump(mode="json") for p in predictions[-96:]],
    }


@app.post("/api/ai-explain")
def explain_random_forest(payload: TelemetryInput, tree_index: int = 0) -> dict:
    """Return internal Random Forest tree votes, feature importances, and split path."""
    return ai_engine.explain_step(payload, tree_index=tree_index)


class UserDataFileUpload(BaseModel):
    filename: str
    content_base64: str


_TEMPLATE_PATH = Path(__file__).resolve().parents[1] / "templates" / "GreenNXT User Data.xlsx"


@app.get("/api/user-data/template")
def download_user_data_template() -> FileResponse:
    if not _TEMPLATE_PATH.is_file():
        raise HTTPException(status_code=404, detail="Template file not found")
    return FileResponse(
        path=str(_TEMPLATE_PATH),
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        filename="GreenNXT User Data.xlsx",
    )


@app.post("/api/user-data/import")
def import_user_data_file(upload: UserDataFileUpload) -> dict:
    """Parse an uploaded .xlsx or .csv file, evaluate with RF AI & CMMS, and persist to DB."""
    try:
        raw_bytes = base64.b64decode(upload.content_base64)
        records = parse_user_data_file(upload.filename, raw_bytes)
    except Exception as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    predictions: List[TelemetryPrediction] = []
    triggered_orders: List[WorkOrder] = []
    batch_cmms = CMMSEngine()

    for row in records:
        row.mode = OperatingMode.USER_DATA
        pred = ai_engine.evaluate_step(row)
        predictions.append(pred)
        telemetry_log.append(pred)
        wo = batch_cmms.evaluate(row, pred)
        if wo and wo not in triggered_orders:
            triggered_orders.append(wo)
            cmms_engine.work_orders.insert(0, wo)

    summary = _compute_summary(predictions, len(triggered_orders))
    saved_session = repo.save_import_session(
        filename=upload.filename,
        source="excel_upload",
        predictions=predictions,
        summary=summary,
        work_orders=triggered_orders,
    )

    return {
        "session": saved_session,
        "filename": upload.filename,
        "rows_imported": len(predictions),
        "summary": summary.model_dump(mode="json"),
        "predictions": [p.model_dump(mode="json") for p in predictions],
        "work_orders": [w.model_dump(mode="json") for w in triggered_orders],
    }


@app.get("/api/history/telemetry")
def list_telemetry_history(
    mode: Optional[OperatingMode] = None,
    limit: int = 200,
) -> dict:
    """Return persisted telemetry rows from the database."""
    safe_limit = max(1, min(limit, 2000))
    records = repo.list_telemetry(mode=mode, limit=safe_limit)
    return {
        "count": len(records),
        "predictions": [p.model_dump(mode="json") for p in records],
    }


@app.get("/api/history/sessions")
def list_saved_sessions(limit: int = 30) -> dict:
    """List saved User Data Excel/manual import sessions from the database."""
    sessions = repo.list_import_sessions(limit=max(1, min(limit, 100)))
    return {
        "database": repo.get_db_status(),
        "sessions": sessions,
    }


@app.get("/api/history/sessions/{session_id}")
def get_saved_session(session_id: int) -> dict:
    """Load a previously saved dataset session (predictions + CMMS work orders)."""
    result = repo.get_import_session(session_id)
    if result is None:
        raise HTTPException(status_code=404, detail="Saved session not found")
    session_meta, predictions, work_orders = result
    summary = _compute_summary(predictions, sum(1 for w in work_orders if w.status != "RESOLVED"))
    return {
        "session": session_meta,
        "summary": summary.model_dump(mode="json"),
        "predictions": [p.model_dump(mode="json") for p in predictions],
        "work_orders": [w.model_dump(mode="json") for w in work_orders],
    }


@app.delete("/api/history/sessions/{session_id}")
def delete_saved_session(session_id: int) -> dict:
    """Delete a saved dataset session and its associated telemetry records."""
    deleted = repo.delete_import_session(session_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Saved session not found")
    cmms_engine.work_orders = repo.list_work_orders(limit=200)
    return {"deleted": True, "session_id": session_id}


@app.get("/api/metrics", response_model=SummaryMetrics)
def get_metrics(mode: OperatingMode = OperatingMode.LIVE) -> SummaryMetrics:
    filtered = repo.list_telemetry(mode=mode, limit=1000)
    active_wo = sum(1 for w in repo.list_work_orders(limit=200) if w.status != "RESOLVED")
    if not filtered:
        return SummaryMetrics(
            total_timesteps=0,
            baseline_energy_kwh=0.0,
            optimized_energy_kwh=0.0,
            energy_savings_pct=0.0,
            peak_baseline_kw=0.0,
            peak_optimized_kw=0.0,
            gbi_co2_uptime_pct=100.0,
            gbi_thermal_uptime_pct=100.0,
            model_r2=round(ai_engine.r2, 4),
            model_rmse=round(ai_engine.rmse, 4),
            active_work_orders=active_wo,
        )
    return _compute_summary(filtered, active_wo)


@app.get("/api/work-orders", response_model=List[WorkOrder])
def list_work_orders() -> List[WorkOrder]:
    orders = repo.list_work_orders(limit=200)
    cmms_engine.work_orders = orders
    return orders


@app.post("/api/work-orders/{ticket_id}/acknowledge", response_model=WorkOrder)
def acknowledge_work_order(ticket_id: str) -> WorkOrder:
    now = datetime.now(timezone.utc)
    cmms_engine.acknowledge(ticket_id)
    wo = repo.update_work_order_status(ticket_id, status="ACTIVE", acknowledged_at=now)
    if not wo:
        raise HTTPException(status_code=404, detail="Work order not found")
    return wo


@app.post("/api/work-orders/{ticket_id}/resolve", response_model=WorkOrder)
def resolve_work_order(ticket_id: str) -> WorkOrder:
    cmms_engine.resolve(ticket_id)
    wo = repo.update_work_order_status(ticket_id, status="RESOLVED")
    if not wo:
        raise HTTPException(status_code=404, detail="Work order not found")
    return wo


@app.websocket("/ws/telemetry")
async def websocket_endpoint(ws: WebSocket) -> None:
    await ws.accept()
    active_sockets.append(ws)
    try:
        while True:
            await ws.receive_text()
    except WebSocketDisconnect:
        if ws in active_sockets:
            active_sockets.remove(ws)


def _compute_summary(predictions: List[TelemetryPrediction], active_wo_count: int) -> SummaryMetrics:
    n = len(predictions)
    if n == 0:
        return SummaryMetrics(
            total_timesteps=0,
            baseline_energy_kwh=0.0,
            optimized_energy_kwh=0.0,
            energy_savings_pct=0.0,
            peak_baseline_kw=0.0,
            peak_optimized_kw=0.0,
            gbi_co2_uptime_pct=100.0,
            gbi_thermal_uptime_pct=100.0,
            model_r2=round(ai_engine.r2, 4),
            model_rmse=round(ai_engine.rmse, 4),
            active_work_orders=active_wo_count,
        )

    baseline_kwh = sum(p.baseline_power_kw * DELTA_T_HOURS for p in predictions)
    opt_kwh = sum(p.optimized_power_kw * DELTA_T_HOURS for p in predictions)
    savings_pct = ((1.0 - (opt_kwh / baseline_kwh)) * 100.0) if baseline_kwh > 0 else 0.0

    co2_ok = sum(1 for p in predictions if p.gbi_co2_compliant)
    thermal_ok = sum(1 for p in predictions if p.gbi_thermal_compliant)

    return SummaryMetrics(
        total_timesteps=n,
        baseline_energy_kwh=round(baseline_kwh, 2),
        optimized_energy_kwh=round(opt_kwh, 2),
        energy_savings_pct=round(savings_pct, 2),
        peak_baseline_kw=round(max(p.baseline_power_kw for p in predictions), 2),
        peak_optimized_kw=round(max(p.optimized_power_kw for p in predictions), 2),
        gbi_co2_uptime_pct=round((co2_ok / n) * 100.0, 2),
        gbi_thermal_uptime_pct=round((thermal_ok / n) * 100.0, 2),
        model_r2=round(ai_engine.r2, 4),
        model_rmse=round(ai_engine.rmse, 4),
        active_work_orders=active_wo_count,
    )


_WEB_DIR = Path(__file__).resolve().parents[2] / "flutter_app" / "build" / "web"
if _WEB_DIR.is_dir():
    app.mount("/", StaticFiles(directory=str(_WEB_DIR), html=True), name="flutter_web")

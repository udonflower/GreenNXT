"""
GreenNXT Database Layer (SQLAlchemy 2.0)

Defaults to local SQLite (`backend/data/greennxt.db`) for zero-setup offline
operation, and switches seamlessly to Supabase / PostgreSQL when `DATABASE_URL`
is configured in `.env`, environment variables, or via `/api/db/connect`.
"""

from __future__ import annotations

import os
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Optional, Tuple
from urllib.parse import urlsplit

from dotenv import load_dotenv
from sqlalchemy import (
    Boolean,
    DateTime,
    Float,
    ForeignKey,
    Integer,
    String,
    create_engine,
    desc,
    func,
    text,
)
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column, sessionmaker

from .models import OperatingMode, SummaryMetrics, TelemetryPrediction, WorkOrder

_BACKEND_DIR = Path(__file__).resolve().parents[1]
_ENV_PATH = _BACKEND_DIR / ".env"
load_dotenv(_ENV_PATH)

_DATA_DIR = _BACKEND_DIR / "data"
_DATA_DIR.mkdir(parents=True, exist_ok=True)
_DEFAULT_SQLITE_PATH = _DATA_DIR / "greennxt.db"


def _normalize_database_url(raw: str) -> str:
    cleaned = raw.strip()
    if not cleaned:
        return f"sqlite:///{_DEFAULT_SQLITE_PATH.as_posix()}"
    if cleaned.startswith("postgres://"):
        cleaned = "postgresql://" + cleaned[len("postgres://") :]
    if not (cleaned.startswith("sqlite://") or cleaned.startswith("postgresql://")):
        raise ValueError(
            "Database URL must start with postgresql:// or postgres:// (or leave blank for local SQLite)."
        )
    if (
        cleaned.startswith("postgresql://")
        and "supabase" in cleaned.lower()
        and "sslmode=" not in cleaned.lower()
    ):
        sep = "&" if "?" in cleaned else "?"
        cleaned = f"{cleaned}{sep}sslmode=require"
    return cleaned


def _mask_database_url(url: str) -> str:
    if url.startswith("sqlite"):
        return _DEFAULT_SQLITE_PATH.name
    try:
        parsed = urlsplit(url)
        host = parsed.hostname or "postgres-host"
        port = parsed.port or 5432
        path = parsed.path or "/postgres"
        return f"{host}:{port}{path}"
    except Exception:
        return "PostgreSQL / Supabase"


def _create_db_engine(url: str):
    is_sqlite = url.startswith("sqlite")
    connect_args = {"check_same_thread": False} if is_sqlite else {"connect_timeout": 8}
    return create_engine(url, connect_args=connect_args, pool_pre_ping=True)


def _persist_env_database_url(raw_url: str) -> None:
    cleaned = raw_url.strip()
    lines: List[str] = []
    found = False
    if _ENV_PATH.is_file():
        for line in _ENV_PATH.read_text(encoding="utf-8").splitlines():
            if line.strip().startswith("DATABASE_URL="):
                lines.append(f"DATABASE_URL={cleaned}")
                found = True
            else:
                lines.append(line)
    if not found:
        lines.append(f"DATABASE_URL={cleaned}")
    _ENV_PATH.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")


DATABASE_URL: str = _normalize_database_url(os.getenv("DATABASE_URL", ""))
IS_SQLITE: bool = DATABASE_URL.startswith("sqlite")

engine = _create_db_engine(DATABASE_URL)
SessionLocal = sessionmaker(bind=engine, autoflush=False, autocommit=False, expire_on_commit=False)


class Base(DeclarativeBase):
    pass


class ImportSessionRow(Base):
    __tablename__ = "import_sessions"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    filename: Mapped[str] = mapped_column(String(255), nullable=False)
    source: Mapped[str] = mapped_column(String(64), default="excel_upload", nullable=False)
    rows_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    baseline_energy_kwh: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    optimized_energy_kwh: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    energy_savings_pct: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    gbi_co2_uptime_pct: Mapped[float] = mapped_column(Float, default=100.0, nullable=False)
    gbi_thermal_uptime_pct: Mapped[float] = mapped_column(Float, default=100.0, nullable=False)
    work_orders_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )


class TelemetryRow(Base):
    __tablename__ = "telemetry_records"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    session_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("import_sessions.id", ondelete="CASCADE"), nullable=True, index=True
    )
    timestamp: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, index=True)
    building_id: Mapped[str] = mapped_column(String(128), default="Bangunan_Setia_1", nullable=False)
    zone_id: Mapped[str] = mapped_column(String(64), default="Zone_01", nullable=False)
    mode: Mapped[str] = mapped_column(String(32), default="live", nullable=False, index=True)

    temperature: Mapped[float] = mapped_column(Float, nullable=False)
    humidity: Mapped[float] = mapped_column(Float, nullable=False)
    co2_level: Mapped[float] = mapped_column(Float, nullable=False)
    occupancy: Mapped[int] = mapped_column(Integer, nullable=False)
    active_load_kw: Mapped[float] = mapped_column(Float, nullable=False)

    normalized_cooling_demand: Mapped[float] = mapped_column(Float, nullable=False)
    vfd_modulation_beta: Mapped[float] = mapped_column(Float, nullable=False)
    baseline_fan_speed: Mapped[float] = mapped_column(Float, nullable=False)
    baseline_power_kw: Mapped[float] = mapped_column(Float, nullable=False)
    optimized_power_kw: Mapped[float] = mapped_column(Float, nullable=False)
    energy_saved_kwh_step: Mapped[float] = mapped_column(Float, nullable=False)

    gbi_co2_compliant: Mapped[bool] = mapped_column(Boolean, nullable=False)
    gbi_thermal_compliant: Mapped[bool] = mapped_column(Boolean, nullable=False)
    gbi_status: Mapped[str] = mapped_column(String(32), nullable=False)

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )


class WorkOrderRow(Base):
    __tablename__ = "work_orders"

    ticket_id: Mapped[str] = mapped_column(String(32), primary_key=True)
    session_id: Mapped[Optional[int]] = mapped_column(
        Integer, ForeignKey("import_sessions.id", ondelete="SET NULL"), nullable=True, index=True
    )
    asset_id: Mapped[str] = mapped_column(String(128), nullable=False)
    event_id: Mapped[str] = mapped_column(String(32), nullable=False)
    fault_type: Mapped[str] = mapped_column(String(255), nullable=False)
    root_cause: Mapped[str] = mapped_column(String(512), nullable=False)
    severity: Mapped[str] = mapped_column(String(32), nullable=False)
    status: Mapped[str] = mapped_column(String(32), default="PENDING", nullable=False, index=True)
    dispatched_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    acknowledged_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    dispatch_latency_ms: Mapped[float] = mapped_column(Float, default=1.0, nullable=False)
    mode: Mapped[str] = mapped_column(String(32), default="live", nullable=False)


class ProfileRow(Base):
    __tablename__ = "profiles"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    name: Mapped[str] = mapped_column(String(128), nullable=False)
    role: Mapped[str] = mapped_column(String(32), nullable=False, index=True)
    email: Mapped[Optional[str]] = mapped_column(String(160), nullable=True)
    assigned_site: Mapped[str] = mapped_column(String(128), default="Bangunan_Setia_1", nullable=False)
    fcm_token: Mapped[Optional[str]] = mapped_column(String(255), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )


def _seed_default_profiles(target_engine) -> None:
    TargetSession = sessionmaker(bind=target_engine, expire_on_commit=False)
    with TargetSession() as db:
        existing_count = db.scalar(select_count(ProfileRow)) or 0
        if existing_count > 0:
            return
        defaults = [
            ProfileRow(
                id="prof-manager-01",
                name="Zafran Haziq",
                role="manager",
                email="zafran.haziq@uemedgenta.my",
                assigned_site="Bangunan_Setia_1",
            ),
            ProfileRow(
                id="prof-admin-01",
                name="Ts. Muhammad 'Amru",
                role="system_admin",
                email="amru.ams@uemedgenta.my",
                assigned_site="Bangunan_Setia_1",
            ),
            ProfileRow(
                id="prof-tech-01",
                name="Ahmad Faizal",
                role="technician",
                email="faizal.tech@uemedgenta.my",
                assigned_site="Bangunan_Setia_1",
            ),
        ]
        db.add_all(defaults)
        db.commit()


def init_db() -> None:
    Base.metadata.create_all(bind=engine)
    _seed_default_profiles(engine)


def _as_utc(dt: Optional[datetime]) -> Optional[datetime]:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


def _row_to_prediction(row: TelemetryRow) -> TelemetryPrediction:
    return TelemetryPrediction(
        timestamp=_as_utc(row.timestamp) or datetime.now(timezone.utc),
        building_id=row.building_id,
        zone_id=row.zone_id,
        mode=OperatingMode(row.mode),
        temperature=row.temperature,
        humidity=row.humidity,
        co2_level=row.co2_level,
        occupancy=row.occupancy,
        active_load_kw=row.active_load_kw,
        normalized_cooling_demand=row.normalized_cooling_demand,
        vfd_modulation_beta=row.vfd_modulation_beta,
        baseline_fan_speed=row.baseline_fan_speed,
        baseline_power_kw=row.baseline_power_kw,
        optimized_power_kw=row.optimized_power_kw,
        energy_saved_kwh_step=row.energy_saved_kwh_step,
        gbi_co2_compliant=row.gbi_co2_compliant,
        gbi_thermal_compliant=row.gbi_thermal_compliant,
        gbi_status=row.gbi_status,
    )


def _row_to_work_order(row: WorkOrderRow) -> WorkOrder:
    return WorkOrder(
        ticket_id=row.ticket_id,
        asset_id=row.asset_id,
        event_id=row.event_id,
        fault_type=row.fault_type,
        root_cause=row.root_cause,
        severity=row.severity,
        status=row.status,
        dispatched_at=_as_utc(row.dispatched_at) or datetime.now(timezone.utc),
        acknowledged_at=_as_utc(row.acknowledged_at),
        dispatch_latency_ms=row.dispatch_latency_ms,
        mode=OperatingMode(row.mode),
    )


def _session_to_dict(row: ImportSessionRow) -> dict:
    return {
        "id": row.id,
        "filename": row.filename,
        "source": row.source,
        "rows_count": row.rows_count,
        "baseline_energy_kwh": round(row.baseline_energy_kwh, 2),
        "optimized_energy_kwh": round(row.optimized_energy_kwh, 2),
        "energy_savings_pct": round(row.energy_savings_pct, 2),
        "gbi_co2_uptime_pct": round(row.gbi_co2_uptime_pct, 2),
        "gbi_thermal_uptime_pct": round(row.gbi_thermal_uptime_pct, 2),
        "work_orders_count": row.work_orders_count,
        "created_at": (_as_utc(row.created_at) or datetime.now(timezone.utc)).isoformat(),
    }


def _prediction_to_row(pred: TelemetryPrediction, session_id: Optional[int] = None) -> TelemetryRow:
    return TelemetryRow(
        session_id=session_id,
        timestamp=_as_utc(pred.timestamp) or datetime.now(timezone.utc),
        building_id=pred.building_id,
        zone_id=pred.zone_id,
        mode=pred.mode.value,
        temperature=pred.temperature,
        humidity=pred.humidity,
        co2_level=pred.co2_level,
        occupancy=pred.occupancy,
        active_load_kw=pred.active_load_kw,
        normalized_cooling_demand=pred.normalized_cooling_demand,
        vfd_modulation_beta=pred.vfd_modulation_beta,
        baseline_fan_speed=pred.baseline_fan_speed,
        baseline_power_kw=pred.baseline_power_kw,
        optimized_power_kw=pred.optimized_power_kw,
        energy_saved_kwh_step=pred.energy_saved_kwh_step,
        gbi_co2_compliant=pred.gbi_co2_compliant,
        gbi_thermal_compliant=pred.gbi_thermal_compliant,
        gbi_status=pred.gbi_status,
    )


def _work_order_to_row(wo: WorkOrder, session_id: Optional[int] = None) -> WorkOrderRow:
    return WorkOrderRow(
        ticket_id=wo.ticket_id,
        session_id=session_id,
        asset_id=wo.asset_id,
        event_id=wo.event_id,
        fault_type=wo.fault_type,
        root_cause=wo.root_cause,
        severity=wo.severity,
        status=wo.status,
        dispatched_at=_as_utc(wo.dispatched_at) or datetime.now(timezone.utc),
        acknowledged_at=_as_utc(wo.acknowledged_at),
        dispatch_latency_ms=wo.dispatch_latency_ms,
        mode=wo.mode.value,
    )


def _format_iso(dt: Optional[datetime]) -> str:
    utc = _as_utc(dt)
    return utc.isoformat() if utc is not None else ""


class GreenNXTRepository:
    """Persistence facade used by FastAPI endpoints."""

    def get_db_status(self) -> Dict[str, object]:
        with SessionLocal() as db:
            total_records = db.scalar(select_count(TelemetryRow)) or 0
            live_records = db.scalar(
                select_count(TelemetryRow).where(TelemetryRow.mode == OperatingMode.LIVE.value)
            ) or 0
            user_records = db.scalar(
                select_count(TelemetryRow).where(TelemetryRow.mode == OperatingMode.USER_DATA.value)
            ) or 0
            sessions_count = db.scalar(select_count(ImportSessionRow)) or 0
            work_orders_count = db.scalar(select_count(WorkOrderRow)) or 0
            active_work_orders = db.scalar(
                select_count(WorkOrderRow).where(WorkOrderRow.status != "RESOLVED")
            ) or 0
            profiles_count = db.scalar(select_count(ProfileRow)) or 0

        return {
            "engine": "SQLite" if IS_SQLITE else "PostgreSQL / Supabase",
            "location": _mask_database_url(DATABASE_URL),
            "is_cloud": not IS_SQLITE,
            "total_records": int(total_records),
            "live_records": int(live_records),
            "user_data_records": int(user_records),
            "import_sessions": int(sessions_count),
            "work_orders_total": int(work_orders_count),
            "active_work_orders": int(active_work_orders),
            "profiles_count": int(profiles_count),
        }

    def test_connection(self, database_url: str) -> Dict[str, object]:
        norm_url = _normalize_database_url(database_url)
        is_sqlite = norm_url.startswith("sqlite")
        temp_engine = _create_db_engine(norm_url)
        try:
            with temp_engine.connect() as conn:
                conn.execute(text("SELECT 1"))
            return {
                "ok": True,
                "engine": "SQLite" if is_sqlite else "PostgreSQL / Supabase",
                "location": _mask_database_url(norm_url),
                "is_cloud": not is_sqlite,
            }
        finally:
            temp_engine.dispose()

    def connect_database(self, database_url: str, migrate_local_data: bool = True) -> Dict[str, object]:
        global DATABASE_URL, IS_SQLITE, engine, SessionLocal

        norm_url = _normalize_database_url(database_url)
        new_is_sqlite = norm_url.startswith("sqlite")
        new_engine = _create_db_engine(norm_url)

        try:
            with new_engine.connect() as conn:
                conn.execute(text("SELECT 1"))
            Base.metadata.create_all(bind=new_engine)
        except Exception:
            new_engine.dispose()
            raise

        migrated = {"sessions": 0, "telemetry": 0, "work_orders": 0, "profiles": 0}
        if not new_is_sqlite and migrate_local_data and _DEFAULT_SQLITE_PATH.is_file():
            migrated = self._migrate_sqlite_to_target(new_engine)
        _seed_default_profiles(new_engine)

        old_engine = engine
        engine = new_engine
        SessionLocal = sessionmaker(
            bind=engine, autoflush=False, autocommit=False, expire_on_commit=False
        )
        DATABASE_URL = norm_url
        IS_SQLITE = new_is_sqlite

        if old_engine is not new_engine:
            old_engine.dispose()

        _persist_env_database_url(database_url.strip())
        return {
            "connected": True,
            "migrated": migrated,
            "database": self.get_db_status(),
        }

    def _migrate_sqlite_to_target(self, target_engine) -> Dict[str, int]:
        counts = {"sessions": 0, "telemetry": 0, "work_orders": 0, "profiles": 0}
        local_url = f"sqlite:///{_DEFAULT_SQLITE_PATH.as_posix()}"
        local_engine = _create_db_engine(local_url)
        LocalSession = sessionmaker(bind=local_engine, expire_on_commit=False)
        TargetSession = sessionmaker(bind=target_engine, expire_on_commit=False)

        try:
            with LocalSession() as src_db, TargetSession() as dst_db:
                target_sessions = dst_db.scalar(select_count(ImportSessionRow)) or 0
                target_telemetry = dst_db.scalar(select_count(TelemetryRow)) or 0

                session_id_map: Dict[int, int] = {}
                if target_sessions == 0 and target_telemetry == 0:
                    src_sessions = (
                        src_db.query(ImportSessionRow)
                        .order_by(ImportSessionRow.id.asc())
                        .all()
                    )
                    for s in src_sessions:
                        new_s = ImportSessionRow(
                            filename=s.filename,
                            source=s.source,
                            rows_count=s.rows_count,
                            baseline_energy_kwh=s.baseline_energy_kwh,
                            optimized_energy_kwh=s.optimized_energy_kwh,
                            energy_savings_pct=s.energy_savings_pct,
                            gbi_co2_uptime_pct=s.gbi_co2_uptime_pct,
                            gbi_thermal_uptime_pct=s.gbi_thermal_uptime_pct,
                            work_orders_count=s.work_orders_count,
                            created_at=_as_utc(s.created_at) or datetime.now(timezone.utc),
                        )
                        dst_db.add(new_s)
                        dst_db.flush()
                        session_id_map[s.id] = new_s.id
                        counts["sessions"] += 1

                    src_telemetry = (
                        src_db.query(TelemetryRow).order_by(TelemetryRow.id.asc()).all()
                    )
                    for t in src_telemetry:
                        mapped_session = (
                            session_id_map.get(t.session_id)
                            if t.session_id is not None
                            else None
                        )
                        dst_db.add(
                            TelemetryRow(
                                session_id=mapped_session,
                                timestamp=_as_utc(t.timestamp) or datetime.now(timezone.utc),
                                building_id=t.building_id,
                                zone_id=t.zone_id,
                                mode=t.mode,
                                temperature=t.temperature,
                                humidity=t.humidity,
                                co2_level=t.co2_level,
                                occupancy=t.occupancy,
                                active_load_kw=t.active_load_kw,
                                normalized_cooling_demand=t.normalized_cooling_demand,
                                vfd_modulation_beta=t.vfd_modulation_beta,
                                baseline_fan_speed=t.baseline_fan_speed,
                                baseline_power_kw=t.baseline_power_kw,
                                optimized_power_kw=t.optimized_power_kw,
                                energy_saved_kwh_step=t.energy_saved_kwh_step,
                                gbi_co2_compliant=t.gbi_co2_compliant,
                                gbi_thermal_compliant=t.gbi_thermal_compliant,
                                gbi_status=t.gbi_status,
                                created_at=_as_utc(t.created_at) or datetime.now(timezone.utc),
                            )
                        )
                        counts["telemetry"] += 1

                src_orders = (
                    src_db.query(WorkOrderRow)
                    .order_by(WorkOrderRow.dispatched_at.asc())
                    .all()
                )
                for w in src_orders:
                    if dst_db.get(WorkOrderRow, w.ticket_id) is None:
                        mapped_session = (
                            session_id_map.get(w.session_id)
                            if w.session_id is not None
                            else None
                        )
                        dst_db.add(
                            WorkOrderRow(
                                ticket_id=w.ticket_id,
                                session_id=mapped_session,
                                asset_id=w.asset_id,
                                event_id=w.event_id,
                                fault_type=w.fault_type,
                                root_cause=w.root_cause,
                                severity=w.severity,
                                status=w.status,
                                dispatched_at=_as_utc(w.dispatched_at)
                                or datetime.now(timezone.utc),
                                acknowledged_at=_as_utc(w.acknowledged_at),
                                dispatch_latency_ms=w.dispatch_latency_ms,
                                mode=w.mode,
                            )
                        )
                        counts["work_orders"] += 1

                src_profiles = src_db.query(ProfileRow).order_by(ProfileRow.created_at.asc()).all()
                for p in src_profiles:
                    if dst_db.get(ProfileRow, p.id) is None:
                        dst_db.add(
                            ProfileRow(
                                id=p.id,
                                name=p.name,
                                role=p.role,
                                email=p.email,
                                assigned_site=p.assigned_site,
                                fcm_token=p.fcm_token,
                                created_at=_as_utc(p.created_at) or datetime.now(timezone.utc),
                            )
                        )
                        counts["profiles"] += 1

                dst_db.commit()
        finally:
            local_engine.dispose()

        return counts

    def get_table_rows(
        self,
        table_name: str,
        limit: int = 100,
        mode: Optional[str] = None,
    ) -> dict:
        allowed = {"telemetry_records", "import_sessions", "work_orders", "profiles"}
        if table_name not in allowed:
            raise ValueError(
                f"Unknown table '{table_name}'. Must be one of: {', '.join(sorted(allowed))}."
            )
        safe_limit = max(1, min(limit, 500))

        with SessionLocal() as db:
            if table_name == "telemetry_records":
                columns = [
                    "id",
                    "timestamp",
                    "mode",
                    "temperature",
                    "humidity",
                    "co2_level",
                    "occupancy",
                    "active_load_kw",
                    "vfd_modulation_beta",
                    "baseline_power_kw",
                    "optimized_power_kw",
                    "gbi_status",
                    "session_id",
                ]
                q = db.query(TelemetryRow)
                count_q = select_count(TelemetryRow)
                if mode:
                    q = q.filter(TelemetryRow.mode == mode)
                    count_q = count_q.where(TelemetryRow.mode == mode)
                total_count = int(db.scalar(count_q) or 0)
                items = q.order_by(desc(TelemetryRow.id)).limit(safe_limit).all()
                rows = [
                    {
                        "id": r.id,
                        "timestamp": _format_iso(r.timestamp),
                        "mode": r.mode,
                        "temperature": round(r.temperature, 2),
                        "humidity": round(r.humidity, 2),
                        "co2_level": round(r.co2_level, 1),
                        "occupancy": r.occupancy,
                        "active_load_kw": round(r.active_load_kw, 2),
                        "vfd_modulation_beta": round(r.vfd_modulation_beta, 3),
                        "baseline_power_kw": round(r.baseline_power_kw, 2),
                        "optimized_power_kw": round(r.optimized_power_kw, 2),
                        "gbi_status": r.gbi_status,
                        "session_id": r.session_id,
                    }
                    for r in items
                ]
            elif table_name == "import_sessions":
                columns = [
                    "id",
                    "filename",
                    "source",
                    "rows_count",
                    "baseline_energy_kwh",
                    "optimized_energy_kwh",
                    "energy_savings_pct",
                    "gbi_co2_uptime_pct",
                    "gbi_thermal_uptime_pct",
                    "work_orders_count",
                    "created_at",
                ]
                total_count = int(db.scalar(select_count(ImportSessionRow)) or 0)
                items = (
                    db.query(ImportSessionRow)
                    .order_by(desc(ImportSessionRow.id))
                    .limit(safe_limit)
                    .all()
                )
                rows = [_session_to_dict(r) for r in items]
            elif table_name == "profiles":
                columns = [
                    "id",
                    "name",
                    "role",
                    "email",
                    "assigned_site",
                    "fcm_token",
                    "created_at",
                ]
                total_count = int(db.scalar(select_count(ProfileRow)) or 0)
                items = (
                    db.query(ProfileRow)
                    .order_by(desc(ProfileRow.created_at))
                    .limit(safe_limit)
                    .all()
                )
                rows = [
                    {
                        "id": r.id,
                        "name": r.name,
                        "role": r.role,
                        "email": r.email,
                        "assigned_site": r.assigned_site,
                        "fcm_token": r.fcm_token,
                        "created_at": _format_iso(r.created_at),
                    }
                    for r in items
                ]
            else:
                columns = [
                    "ticket_id",
                    "event_id",
                    "severity",
                    "status",
                    "asset_id",
                    "fault_type",
                    "mode",
                    "dispatched_at",
                    "session_id",
                ]
                q = db.query(WorkOrderRow)
                count_q = select_count(WorkOrderRow)
                if mode:
                    q = q.filter(WorkOrderRow.mode == mode)
                    count_q = count_q.where(WorkOrderRow.mode == mode)
                total_count = int(db.scalar(count_q) or 0)
                items = q.order_by(desc(WorkOrderRow.dispatched_at)).limit(safe_limit).all()
                rows = [
                    {
                        "ticket_id": r.ticket_id,
                        "event_id": r.event_id,
                        "severity": r.severity,
                        "status": r.status,
                        "asset_id": r.asset_id,
                        "fault_type": r.fault_type,
                        "mode": r.mode,
                        "dispatched_at": _format_iso(r.dispatched_at),
                        "session_id": r.session_id,
                    }
                    for r in items
                ]

        return {
            "table": table_name,
            "columns": columns,
            "total_count": total_count,
            "returned_count": len(rows),
            "rows": rows,
        }

    def save_telemetry(self, pred: TelemetryPrediction, session_id: Optional[int] = None) -> None:
        with SessionLocal() as db:
            db.add(_prediction_to_row(pred, session_id=session_id))
            db.commit()

    def save_work_order(self, wo: WorkOrder, session_id: Optional[int] = None) -> None:
        with SessionLocal() as db:
            existing = db.get(WorkOrderRow, wo.ticket_id)
            if existing is None:
                db.add(_work_order_to_row(wo, session_id=session_id))
            else:
                existing.status = wo.status
                existing.acknowledged_at = _as_utc(wo.acknowledged_at)
            db.commit()

    def update_work_order_status(
        self,
        ticket_id: str,
        status: str,
        acknowledged_at: Optional[datetime] = None,
    ) -> Optional[WorkOrder]:
        with SessionLocal() as db:
            row = db.get(WorkOrderRow, ticket_id)
            if row is None:
                return None
            row.status = status
            if acknowledged_at is not None:
                row.acknowledged_at = _as_utc(acknowledged_at)
            db.commit()
            db.refresh(row)
            return _row_to_work_order(row)

    def list_work_orders(self, limit: int = 100) -> List[WorkOrder]:
        with SessionLocal() as db:
            rows = (
                db.query(WorkOrderRow)
                .order_by(desc(WorkOrderRow.dispatched_at))
                .limit(limit)
                .all()
            )
            return [_row_to_work_order(r) for r in rows]

    def list_telemetry(
        self,
        mode: Optional[OperatingMode] = None,
        limit: int = 200,
    ) -> List[TelemetryPrediction]:
        with SessionLocal() as db:
            q = db.query(TelemetryRow)
            if mode is not None:
                q = q.filter(TelemetryRow.mode == mode.value)
            rows = q.order_by(desc(TelemetryRow.id)).limit(limit).all()
            rows.reverse()
            return [_row_to_prediction(r) for r in rows]

    def save_import_session(
        self,
        filename: str,
        source: str,
        predictions: List[TelemetryPrediction],
        summary: SummaryMetrics,
        work_orders: List[WorkOrder],
    ) -> dict:
        with SessionLocal() as db:
            session_row = ImportSessionRow(
                filename=filename,
                source=source,
                rows_count=len(predictions),
                baseline_energy_kwh=summary.baseline_energy_kwh,
                optimized_energy_kwh=summary.optimized_energy_kwh,
                energy_savings_pct=summary.energy_savings_pct,
                gbi_co2_uptime_pct=summary.gbi_co2_uptime_pct,
                gbi_thermal_uptime_pct=summary.gbi_thermal_uptime_pct,
                work_orders_count=len(work_orders),
            )
            db.add(session_row)
            db.flush()

            for pred in predictions:
                db.add(_prediction_to_row(pred, session_id=session_row.id))
            for wo in work_orders:
                if db.get(WorkOrderRow, wo.ticket_id) is None:
                    db.add(_work_order_to_row(wo, session_id=session_row.id))

            db.commit()
            db.refresh(session_row)
            return _session_to_dict(session_row)

    def list_import_sessions(self, limit: int = 30) -> List[dict]:
        with SessionLocal() as db:
            rows = (
                db.query(ImportSessionRow)
                .order_by(desc(ImportSessionRow.created_at), desc(ImportSessionRow.id))
                .limit(limit)
                .all()
            )
            return [_session_to_dict(r) for r in rows]

    def get_import_session(
        self, session_id: int
    ) -> Optional[Tuple[dict, List[TelemetryPrediction], List[WorkOrder]]]:
        with SessionLocal() as db:
            s_row = db.get(ImportSessionRow, session_id)
            if s_row is None:
                return None
            t_rows = (
                db.query(TelemetryRow)
                .filter(TelemetryRow.session_id == session_id)
                .order_by(TelemetryRow.id.asc())
                .all()
            )
            w_rows = (
                db.query(WorkOrderRow)
                .filter(WorkOrderRow.session_id == session_id)
                .order_by(desc(WorkOrderRow.dispatched_at))
                .all()
            )
            return (
                _session_to_dict(s_row),
                [_row_to_prediction(r) for r in t_rows],
                [_row_to_work_order(r) for r in w_rows],
            )

    def delete_import_session(self, session_id: int) -> bool:
        with SessionLocal() as db:
            s_row = db.get(ImportSessionRow, session_id)
            if s_row is None:
                return False
            db.query(TelemetryRow).filter(TelemetryRow.session_id == session_id).delete()
            db.query(WorkOrderRow).filter(WorkOrderRow.session_id == session_id).delete()
            db.delete(s_row)
            db.commit()
            return True

    def list_profiles(self, limit: int = 100) -> List[dict]:
        with SessionLocal() as db:
            rows = (
                db.query(ProfileRow)
                .order_by(desc(ProfileRow.created_at))
                .limit(limit)
                .all()
            )
            return [
                {
                    "id": r.id,
                    "name": r.name,
                    "role": r.role,
                    "email": r.email,
                    "assigned_site": r.assigned_site,
                    "fcm_token": r.fcm_token,
                    "created_at": (_as_utc(r.created_at) or datetime.now(timezone.utc)).isoformat(),
                }
                for r in rows
            ]

    def create_profile(
        self,
        name: str,
        role: str,
        email: Optional[str] = None,
        assigned_site: str = "Bangunan_Setia_1",
        fcm_token: Optional[str] = None,
    ) -> dict:
        with SessionLocal() as db:
            row = ProfileRow(
                id=str(uuid.uuid4()),
                name=name.strip(),
                role=role.strip().lower(),
                email=email.strip() if email else None,
                assigned_site=assigned_site.strip() or "Bangunan_Setia_1",
                fcm_token=fcm_token.strip() if fcm_token else None,
            )
            db.add(row)
            db.commit()
            db.refresh(row)
            return {
                "id": row.id,
                "name": row.name,
                "role": row.role,
                "email": row.email,
                "assigned_site": row.assigned_site,
                "fcm_token": row.fcm_token,
                "created_at": (_as_utc(row.created_at) or datetime.now(timezone.utc)).isoformat(),
            }


def select_count(model):
    from sqlalchemy import select
    return select(func.count()).select_from(model)


repo = GreenNXTRepository()

from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)


def test_health():
    res = client.get("/health")
    assert res.status_code == 200
    data = res.json()
    assert data["status"] == "ok"
    assert data["model_r2"] > 0.85


def test_14day_simulation():
    res = client.get("/api/simulate-14day")
    assert res.status_code == 200
    summary = res.json()["summary"]
    assert summary["total_timesteps"] == 1344
    assert summary["energy_savings_pct"] > 0.0
    assert summary["optimized_energy_kwh"] < summary["baseline_energy_kwh"]


def test_live_telemetry_and_cmms_trigger():
    # Trigger EVT-03 Thermal Shock (occupied & temp > 27.0)
    res = client.post(
        "/api/telemetry",
        json={
            "temperature": 28.2,
            "humidity": 58.0,
            "co2_level": 1050.0,
            "occupancy": 1,
            "active_load_kw": 9.8,
            "mode": "live",
        },
    )
    assert res.status_code == 200
    data = res.json()
    assert data["prediction"]["gbi_status"] == "BREACH"
    assert data["work_order"] is not None
    assert data["work_order"]["event_id"] == "EVT-03"


def test_user_data_batch():
    res = client.post(
        "/api/telemetry/batch",
        json={
            "records": [
                {
                    "temperature": 24.0,
                    "humidity": 55.0,
                    "co2_level": 520.0,
                    "occupancy": 1,
                    "active_load_kw": 4.2,
                },
                {
                    "temperature": 26.8,
                    "humidity": 62.0,
                    "co2_level": 1120.0,
                    "occupancy": 1,
                    "active_load_kw": 10.5,
                },
            ]
        },
    )
    assert res.status_code == 200
    data = res.json()
    assert data["summary"]["total_timesteps"] == 2
    assert len(data["predictions"]) == 2


def test_ai_explain():
    res = client.post(
        "/api/ai-explain?tree_index=3",
        json={
            "temperature": 24.5,
            "humidity": 55.0,
            "co2_level": 680.0,
            "occupancy": 1,
            "active_load_kw": 5.8,
        },
    )
    assert res.status_code == 200
    body = res.json()
    assert body["n_estimators"] == 100
    assert body["selected_tree_index"] == 3
    assert len(body["tree_predictions"]) == 100
    assert len(body["feature_importances"]) == 5
    assert len(body["decision_path"]) >= 1
    assert 0.20 <= body["equation"]["clamped_beta"] <= 0.85


def test_template_download_and_csv_import():
    import base64

    tpl_res = client.get("/api/user-data/template")
    assert tpl_res.status_code == 200
    assert tpl_res.content[:2] == b"PK"  # valid .xlsx zip header

    csv_data = (
        "Timeframe ,Temperature \t°C,Humidity % RH,co2_level ppm,Occupancy,Active Power Load kW\n"
        "09:00,24.1,55.0,540,1,4.8\n"
        "10:00,27.5,61.0,1080,1,10.2\n"
    ).encode("utf-8")

    imp_res = client.post(
        "/api/user-data/import",
        json={
            "filename": "GreenNXT User Data.csv",
            "content_base64": base64.b64encode(csv_data).decode("ascii"),
        },
    )
    assert imp_res.status_code == 200
    body = imp_res.json()
    assert body["rows_imported"] == 2
    assert len(body["predictions"]) == 2
    assert len(body["work_orders"]) >= 1
    assert body["session"] is not None
    session_id = body["session"]["id"]

    # Verify DB persistence: list, reload, and delete saved session
    sessions_res = client.get("/api/history/sessions")
    assert sessions_res.status_code == 200
    sessions_body = sessions_res.json()
    assert sessions_body["database"]["engine"] in ("SQLite", "PostgreSQL / Supabase")
    assert any(s["id"] == session_id for s in sessions_body["sessions"])

    reload_res = client.get(f"/api/history/sessions/{session_id}")
    assert reload_res.status_code == 200
    assert len(reload_res.json()["predictions"]) == 2

    del_res = client.delete(f"/api/history/sessions/{session_id}")
    assert del_res.status_code == 200
    assert del_res.json()["deleted"] is True


def test_db_status_and_work_order_persistence():
    status_res = client.get("/api/db/status")
    assert status_res.status_code == 200
    db = status_res.json()
    assert db["engine"] in ("SQLite", "PostgreSQL / Supabase")
    assert db["total_records"] >= 1

    # Acknowledge a work order and verify persisted status
    wo_list = client.get("/api/work-orders").json()
    assert len(wo_list) >= 1
    ticket_id = wo_list[0]["ticket_id"]

    ack_res = client.post(f"/api/work-orders/{ticket_id}/acknowledge")
    assert ack_res.status_code == 200
    assert ack_res.json()["status"] == "ACTIVE"

    res_res = client.post(f"/api/work-orders/{ticket_id}/resolve")
    assert res_res.status_code == 200
    assert res_res.json()["status"] == "RESOLVED"


def test_db_table_viewer_and_connection_test():
    for table_name in ("telemetry_records", "import_sessions", "work_orders", "profiles"):
        res = client.get(f"/api/db/tables/{table_name}?limit=50")
        assert res.status_code == 200
        body = res.json()
        assert body["table"] == table_name
        assert len(body["columns"]) >= 5
        assert isinstance(body["rows"], list)

    bad_table = client.get("/api/db/tables/nonexistent")
    assert bad_table.status_code == 400

    sqlite_test = client.post("/api/db/test", json={"database_url": ""})
    assert sqlite_test.status_code == 200
    test_body = sqlite_test.json()
    assert test_body["ok"] is True
    assert test_body["engine"] == "SQLite"
    assert test_body["is_cloud"] is False

    bad_url = client.post("/api/db/test", json={"database_url": "mysql://bad"})
    assert bad_url.status_code == 400


def test_profiles_list_and_create():
    res = client.get("/api/profiles")
    assert res.status_code == 200
    profiles = res.json()
    assert len(profiles) >= 3
    assert any(p["role"] == "manager" for p in profiles)

    bad_role = client.post(
        "/api/profiles",
        json={"name": "Guest User", "role": "guest"},
    )
    assert bad_role.status_code == 400

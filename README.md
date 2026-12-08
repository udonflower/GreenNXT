# GreenNXT — AI-Driven Digital Twin for Smart Facility Management & GBI Compliance

BBI 30704 Final Year Project 2 (UTHM FPTV) — Modeled on **UEM Edgenta AMS / PNB Bangunan Setia 1 (Level 4 Zone 01)**.

## Architecture & Repository Layout
- `backend/`: Python 3.12 + **FastAPI** + 100-tree **Random Forest Regressor** (`scikit-learn`) + Automated **CMMS Engine** (`EVT-01`–`EVT-04`) + **ASHRAE 90.1** 14-day (1,344-timestep) benchmark simulator + **SQLAlchemy 2.0** relational persistence (`profiles`, `import_sessions`, `telemetry_records`, `work_orders`) supporting local **SQLite** and one-click **Supabase PostgreSQL** sync.
- `flutter_app/`: Cross-platform **Flutter** web/desktop/mobile app (`greennxt_app`) served directly by FastAPI at `http://127.0.0.1:8000/` across 8 modules:
  1. **3D Digital Twin** — Rotatable/zoomable 13-storey Bangunan Setia 1 exterior with Level 4 Zone 01 highlight and interactive sensor popups.
  2. **AI Brain (RF)** — NeuralT-inspired 5-stage visualizer displaying all 100 decision trees, 5 live oscilloscopes, FYP ping-rate pulses (`0.5 Hz` default), and 5 system verdicts.
  3. **GBI Scoreboard** — Live GBI NREB v1.1 audit tracking `EQ1` (`CO₂`), `EQ3` (Thermal Comfort), and `EE1`/`EE2` energy savings.
  4. **AI Energy Forecast** — Baseline binary PLC vs. Random Forest VFD modulation power curve & 14-day benchmark runner.
  5. **User Data Studio** — Downloadable `GreenNXT User Data.xlsx` template, `.xlsx`/`.csv` upload ingestion, manual entry, and saved dataset replay.
  6. **Database Viewer** — Browse raw SQL tables (`Telemetry`, `Saved Datasets`, `CMMS Tickets`, `Profiles`), copy CSV, and test/sync **Supabase PostgreSQL** via URI.
  7. **CMMS Work Orders** — Automated fault tickets (`PENDING → ACTIVE → RESOLVED`) persisted in SQLite/Supabase.
  8. **Hardware & JSON** — ESP32-DevKitC-v4 GPIO pin mapping and serialized JSON telemetry packets.
- `firmware/`: ESP32 Arduino C++ edge telemetry firmware (`sketch.ino`) for DHT22 (`GPIO 32`), MQ135 (`GPIO 33`), PIR (`GPIO 25`), and PZEM-004T AC emulation targeting `Bangunan_Setia_1`.

## Quick Start

### 1. Run Unified Backend + Web App (Port 8000)
```powershell
cd backend
.\.venv\Scripts\uvicorn.exe app.main:app --host 127.0.0.1 --port 8000
```
Open `http://127.0.0.1:8000/` in your browser (Swagger API docs at `http://127.0.0.1:8000/docs`).

### 2. Optional Cloud Database (Supabase PostgreSQL)
- Copy `backend/.env.example` to `backend/.env` and set `DATABASE_URL`, **or** connect directly from the UI under **Database Viewer → Connect Supabase (Cloud)**.

## Verification Tests
```powershell
# Backend API, AI & Database tests
cd backend
.\.venv\Scripts\python.exe -m pytest -v

# Flutter static analysis, 3D projection & widget tests
cd ..\flutter_app
flutter analyze --no-fatal-infos
flutter test
flutter build web
```

from datetime import datetime, timezone
from enum import Enum
from typing import List, Optional
from pydantic import BaseModel, Field


class OperatingMode(str, Enum):
    LIVE = "live"
    USER_DATA = "user_data"


class TelemetryInput(BaseModel):
    timestamp: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))
    building_id: str = "Bangunan_Setia_1"
    zone_id: str = "Zone_01"
    temperature: float = Field(..., ge=-40.0, le=80.0, description="Indoor temperature (°C)")
    humidity: float = Field(..., ge=0.0, le=100.0, description="Indoor relative humidity (%)")
    co2_level: float = Field(..., ge=0.0, le=5000.0, description="Indoor CO2 concentration (ppm)")
    occupancy: int = Field(..., ge=0, le=1, description="Binary occupancy (0=vacant, 1=occupied)")
    active_load_kw: float = Field(..., ge=0.0, le=100.0, description="Active electrical load (kW)")
    hvac_current_a: Optional[float] = Field(default=None, ge=0.0, description="Measured HVAC current (A)")
    hvac_voltage_v: Optional[float] = Field(default=240.0, ge=0.0, description="Line voltage (V)")
    cumulative_energy_kwh: Optional[float] = Field(default=None, ge=0.0)
    mode: OperatingMode = OperatingMode.LIVE


class TelemetryPrediction(BaseModel):
    timestamp: datetime
    building_id: str
    zone_id: str
    mode: OperatingMode
    temperature: float
    humidity: float
    co2_level: float
    occupancy: int
    active_load_kw: float
    # AI & Baseline outputs
    normalized_cooling_demand: float
    vfd_modulation_beta: float
    baseline_fan_speed: float
    baseline_power_kw: float
    optimized_power_kw: float
    energy_saved_kwh_step: float
    gbi_co2_compliant: bool
    gbi_thermal_compliant: bool
    gbi_status: str  # "OPTIMAL" | "WARNING" | "BREACH"


class WorkOrder(BaseModel):
    ticket_id: str
    asset_id: str
    event_id: str
    fault_type: str
    root_cause: str
    severity: str  # "CRITICAL" | "HIGH" | "MEDIUM"
    status: str  # "PENDING" | "ACTIVE" | "RESOLVED"
    dispatched_at: datetime
    acknowledged_at: Optional[datetime] = None
    dispatch_latency_ms: float
    mode: OperatingMode


class BatchSimulationRequest(BaseModel):
    records: List[TelemetryInput]


class SummaryMetrics(BaseModel):
    total_timesteps: int
    baseline_energy_kwh: float
    optimized_energy_kwh: float
    energy_savings_pct: float
    peak_baseline_kw: float
    peak_optimized_kw: float
    gbi_co2_uptime_pct: float
    gbi_thermal_uptime_pct: float
    model_r2: float
    model_rmse: float
    active_work_orders: int


class ProfileCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=128)
    role: str = Field(..., description="One of: technician, manager, system_admin")
    email: Optional[str] = Field(default=None, max_length=160)
    assigned_site: str = Field(default="Bangunan_Setia_1", max_length=128)
    fcm_token: Optional[str] = Field(default=None, max_length=255)


class ProfileRecord(BaseModel):
    id: str
    name: str
    role: str
    email: Optional[str] = None
    assigned_site: str
    fcm_token: Optional[str] = None
    created_at: datetime

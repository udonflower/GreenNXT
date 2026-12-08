from collections import deque
from datetime import datetime, timezone
from typing import Deque, List, Optional
import uuid

from .models import OperatingMode, TelemetryInput, TelemetryPrediction, WorkOrder

RATED_CURRENT_A = 22.0  # Nominal AHU motor current rating (A)


class CMMSEngine:
    """
    Automated Condition-Based Predictive Maintenance (PdM) engine implementing
    EVT-01 through EVT-04 from Table 3.5 of the GreenNXT specification.
    """

    def __init__(self, window_size: int = 12) -> None:
        self.window_size = window_size
        self.history: Deque[TelemetryPrediction] = deque(maxlen=window_size)
        self.work_orders: List[WorkOrder] = []

    def evaluate(self, raw: TelemetryInput, pred: TelemetryPrediction) -> Optional[WorkOrder]:
        t0 = datetime.now(timezone.utc)
        self.history.append(pred)
        asset_id = f"{raw.building_id} {raw.zone_id} AHU"

        # EVT-01: Saturation (fan >= 95% for W=12 intervals without cooling >= 0.2°C)
        if len(self.history) == self.window_size:
            avg_speed = sum(p.baseline_fan_speed for p in self.history) / self.window_size
            temp_delta = self.history[-1].temperature - self.history[0].temperature
            if avg_speed >= 0.95 and temp_delta >= -0.2:
                return self._create_order(
                    asset_id=asset_id,
                    event_id="EVT-01",
                    fault_type="System Overload Anomaly (3h Max Saturation)",
                    root_cause="Mechanical belt slip, fan motor degradation, or cooling coil fouling",
                    severity="CRITICAL",
                    mode=raw.mode,
                    t0=t0,
                )

        # EVT-02: IAQ Breach (CO2 > 1000 ppm for >= 2 consecutive timesteps)
        if len(self.history) >= 2 and self.history[-1].co2_level > 1000.0 and self.history[-2].co2_level > 1000.0:
            return self._create_order(
                asset_id=asset_id,
                event_id="EVT-02",
                fault_type="CO2 Concentration Peak Alert (> 1000 ppm)",
                root_cause="Fresh air intake damper binding or actuator linkage disconnect",
                severity="HIGH",
                mode=raw.mode,
                t0=t0,
            )

        # EVT-03: Thermal Shock (T_in > 27.0°C during occupied hours)
        if raw.occupancy == 1 and raw.temperature > 27.0:
            return self._create_order(
                asset_id=asset_id,
                event_id="EVT-03",
                fault_type="Thermal Shock (> 27.0°C Occupied)",
                root_cause="Chilled water valve actuator failure or supply air failure",
                severity="MEDIUM",
                mode=raw.mode,
                t0=t0,
            )

        # EVT-04: Current Surge (I_load > 1.25 * I_rated)
        current_a = raw.hvac_current_a if raw.hvac_current_a is not None else (raw.active_load_kw * 1000.0) / 240.0
        if current_a > 1.25 * RATED_CURRENT_A:
            return self._create_order(
                asset_id=asset_id,
                event_id="EVT-04",
                fault_type="Electrical Current Surge",
                root_cause="Electrical motor bearing seizure or phase imbalance",
                severity="CRITICAL",
                mode=raw.mode,
                t0=t0,
            )

        return None

    def _create_order(
        self,
        asset_id: str,
        event_id: str,
        fault_type: str,
        root_cause: str,
        severity: str,
        mode: OperatingMode,
        t0: datetime,
    ) -> WorkOrder:
        # Avoid duplicate pending tickets for same event_id & asset_id
        for existing in self.work_orders:
            if existing.event_id == event_id and existing.asset_id == asset_id and existing.status == "PENDING":
                return existing

        now = datetime.now(timezone.utc)
        latency_ms = max(1.0, (now - t0).total_seconds() * 1000.0)
        wo = WorkOrder(
            ticket_id=f"WO-{str(uuid.uuid4())[:6].upper()}",
            asset_id=asset_id,
            event_id=event_id,
            fault_type=fault_type,
            root_cause=root_cause,
            severity=severity,
            status="PENDING",
            dispatched_at=now,
            dispatch_latency_ms=round(latency_ms, 2),
            mode=mode,
        )
        self.work_orders.insert(0, wo)
        return wo

    def acknowledge(self, ticket_id: str) -> Optional[WorkOrder]:
        for wo in self.work_orders:
            if wo.ticket_id == ticket_id:
                wo.status = "ACTIVE"
                wo.acknowledged_at = datetime.now(timezone.utc)
                return wo
        return None

    def resolve(self, ticket_id: str) -> Optional[WorkOrder]:
        for wo in self.work_orders:
            if wo.ticket_id == ticket_id:
                wo.status = "RESOLVED"
                return wo
        return None

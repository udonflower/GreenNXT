import math
from datetime import datetime, timedelta, timezone
from typing import List, Tuple
import numpy as np
from sklearn.ensemble import RandomForestRegressor
from sklearn.metrics import r2_score, root_mean_squared_error
from sklearn.model_selection import train_test_split

from .models import TelemetryInput, TelemetryPrediction

# Rated fan motor power for Bangunan Setia 1 Zone_01 AHU baseline (12.4 kW at 100% speed)
RATED_AHU_POWER_KW = 12.4
DELTA_T_HOURS = 0.25  # 15-minute intervals


def generate_ashrae_90_1_dataset(days: int = 14, seed: int = 42) -> Tuple[np.ndarray, np.ndarray, List[TelemetryInput]]:
    """
    Generate a 14-day (1,344-timestep) ASHRAE 90.1 commercial office thermodynamic
    profile modeled on PNB Bangunan Setia 1 (Level 4 Zone 01, 8:00 AM - 6:00 PM weekday peak).
    """
    rng = np.random.default_rng(seed)
    start = datetime(2026, 1, 5, 0, 0, tzinfo=timezone.utc)
    features = []
    targets = []
    records: List[TelemetryInput] = []

    total_steps = days * 24 * 4
    cumulative_kwh = 0.0

    for step in range(total_steps):
        ts = start + timedelta(minutes=15 * step)
        hour = ts.hour + ts.minute / 60.0
        is_weekday = ts.weekday() < 5
        is_office_hours = is_weekday and (8.0 <= hour <= 18.0)

        # Occupancy probability
        if is_office_hours:
            occ_prob = 0.92 if (9.0 <= hour <= 17.0) else 0.65
        else:
            occ_prob = 0.05
        occupancy = int(rng.random() < occ_prob)

        # Diurnal outdoor & indoor thermal profile
        solar_wave = math.sin(max(0.0, (hour - 6.0) / 12.0) * math.pi) if 6.0 <= hour <= 18.0 else 0.0
        temp = 22.8 + 2.6 * solar_wave + 0.9 * occupancy + rng.normal(0.0, 0.35)
        temp = float(np.clip(temp, 20.0, 31.0))

        humidity = 54.0 + 4.0 * (1.0 - solar_wave) + 2.5 * occupancy + rng.normal(0.0, 1.5)
        humidity = float(np.clip(humidity, 40.0, 75.0))

        # CO2 rises during occupied peak
        co2_base = 440.0 + (480.0 * occupancy * (0.6 + 0.4 * solar_wave)) + rng.normal(0.0, 35.0)
        if is_office_hours and occupancy == 1 and 13.5 <= hour <= 16.0 and rng.random() < 0.25:
            co2_base += 160.0  # afternoon peak surge
        co2_level = float(np.clip(co2_base, 400.0, 1450.0))

        # Normalized ideal cooling demand y_opt in [0, 1]
        temp_norm = np.clip((temp - 22.0) / 6.0, 0.0, 1.0)
        co2_norm = np.clip((co2_level - 450.0) / 650.0, 0.0, 1.0)
        occ_factor = 0.22 * occupancy
        y_opt = float(np.clip(0.48 * temp_norm + 0.30 * co2_norm + occ_factor + rng.normal(0.0, 0.02), 0.05, 1.0))

        # Simulated measured active load (kW)
        active_load = float(np.clip(RATED_AHU_POWER_KW * (0.20 + 0.65 * y_opt) ** 1.3 + rng.normal(0.0, 0.2), 0.8, RATED_AHU_POWER_KW))
        cumulative_kwh += active_load * DELTA_T_HOURS

        features.append([temp, humidity, co2_level, occupancy, active_load])
        targets.append(y_opt)
        records.append(
            TelemetryInput(
                timestamp=ts,
                building_id="Bangunan_Setia_1",
                zone_id="Zone_01",
                temperature=round(temp, 2),
                humidity=round(humidity, 2),
                co2_level=round(co2_level, 1),
                occupancy=occupancy,
                active_load_kw=round(active_load, 2),
                hvac_current_a=round((active_load * 1000.0) / 240.0, 2),
                cumulative_energy_kwh=round(cumulative_kwh, 2),
            )
        )

    return np.array(features, dtype=float), np.array(targets, dtype=float), records


class GreenNXTAIEngine:
    """Random Forest Regressor supervisory controller & ASHRAE 90.1 evaluator."""

    def __init__(self) -> None:
        self.model = RandomForestRegressor(
            n_estimators=100,
            max_depth=12,
            min_samples_split=5,
            criterion="squared_error",
            bootstrap=True,
            random_state=42,
        )
        X, y, self.reference_14day_records = generate_ashrae_90_1_dataset(days=14, seed=42)
        X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=42)
        self.model.fit(X_train, y_train)
        y_pred = self.model.predict(X_test)
        self.r2 = float(r2_score(y_test, y_pred))
        self.rmse = float(root_mean_squared_error(y_test, y_pred))

    def evaluate_step(self, data: TelemetryInput) -> TelemetryPrediction:
        X = np.array([[data.temperature, data.humidity, data.co2_level, data.occupancy, data.active_load_kw]])
        y_opt = float(np.clip(self.model.predict(X)[0], 0.0, 1.0))

        # Equation (3.2) from FYP 1 report: VFD modulation ratio beta in [0.20, 0.85]
        w1, w2 = 0.60, 0.40
        c_target, c_max = 600.0, 1000.0
        co2_term = (data.co2_level - c_target) / (c_max - c_target)
        raw_beta = w1 * y_opt + w2 * co2_term
        beta = float(min(0.85, max(0.20, raw_beta)))

        # Baseline binary PLC logic (40% idle, 100% if T > 26°C or CO2 > 1000 ppm)
        baseline_speed = 1.0 if (data.temperature > 26.0 or data.co2_level > 1000.0) else 0.40

        # HVAC affinity law P ~ N^3 scaled to RATED_AHU_POWER_KW (with base auxiliary floor)
        baseline_power = round(RATED_AHU_POWER_KW * (0.18 + 0.82 * (baseline_speed ** 3)), 3)
        optimized_power = round(RATED_AHU_POWER_KW * (0.18 + 0.82 * (beta ** 3)), 3)
        energy_saved_step = round((baseline_power - optimized_power) * DELTA_T_HOURS, 4)

        gbi_co2_ok = data.co2_level <= 1000.0
        gbi_thermal_ok = (23.0 <= data.temperature <= 25.0) and (50.0 <= data.humidity <= 60.0)

        if data.co2_level > 1000.0 or data.temperature > 27.0:
            gbi_status = "BREACH"
        elif data.co2_level >= 800.0 or not gbi_thermal_ok:
            gbi_status = "WARNING"
        else:
            gbi_status = "OPTIMAL"

        return TelemetryPrediction(
            timestamp=data.timestamp,
            building_id=data.building_id,
            zone_id=data.zone_id,
            mode=data.mode,
            temperature=data.temperature,
            humidity=data.humidity,
            co2_level=data.co2_level,
            occupancy=data.occupancy,
            active_load_kw=data.active_load_kw,
            normalized_cooling_demand=round(y_opt, 4),
            vfd_modulation_beta=round(beta, 4),
            baseline_fan_speed=baseline_speed,
            baseline_power_kw=baseline_power,
            optimized_power_kw=optimized_power,
            energy_saved_kwh_step=energy_saved_step,
            gbi_co2_compliant=gbi_co2_ok,
            gbi_thermal_compliant=gbi_thermal_ok,
            gbi_status=gbi_status,
        )

    def explain_step(self, data: TelemetryInput, tree_index: int = 0) -> dict:
        feature_names = [
            "Temperature (°C)",
            "Humidity (%)",
            "CO₂ (ppm)",
            "Occupancy (0/1)",
            "Active Load (kW)",
        ]
        feature_keys = [
            "temperature",
            "humidity",
            "co2_level",
            "occupancy",
            "active_load_kw",
        ]
        X = np.array(
            [[data.temperature, data.humidity, data.co2_level, float(data.occupancy), data.active_load_kw]]
        )

        # 1. All 100 individual decision tree predictions
        tree_preds = [
            round(float(np.clip(est.predict(X)[0], 0.0, 1.0)), 4)
            for est in self.model.estimators_
        ]
        y_opt = float(np.clip(np.mean(tree_preds), 0.0, 1.0))
        tree_std = float(np.std(tree_preds))

        # 2. Walk exact split path of selected tree
        idx = max(0, min(len(self.model.estimators_) - 1, tree_index))
        chosen_est = self.model.estimators_[idx]
        t_struct = chosen_est.tree_

        path_steps = []
        node = 0
        depth = 0
        while t_struct.children_left[node] != t_struct.children_right[node] and depth < 6:
            f_idx = int(t_struct.feature[node])
            thresh = float(t_struct.threshold[node])
            actual = float(X[0, f_idx])
            go_left = actual <= thresh
            left_child = int(t_struct.children_left[node])
            right_child = int(t_struct.children_right[node])
            path_steps.append(
                {
                    "depth": depth + 1,
                    "feature_name": feature_names[f_idx],
                    "feature_key": feature_keys[f_idx],
                    "actual_value": round(actual, 2),
                    "threshold": round(thresh, 2),
                    "went_left": bool(go_left),
                    "node_prediction": round(float(t_struct.value[node].flat[0]), 4),
                    "left_prediction": round(float(t_struct.value[left_child].flat[0]), 4),
                    "right_prediction": round(float(t_struct.value[right_child].flat[0]), 4),
                    "samples": int(t_struct.n_node_samples[node]),
                }
            )
            node = left_child if go_left else right_child
            depth += 1

        chosen_tree_pred = round(float(np.clip(t_struct.value[node].flat[0], 0.0, 1.0)), 4)

        # 3. Feature importances
        importances = [
            {
                "name": feature_names[i],
                "key": feature_keys[i],
                "value": round(float(X[0, i]), 2),
                "importance": round(float(self.model.feature_importances_[i]), 4),
            }
            for i in range(len(feature_names))
        ]

        # 4. Equation (3.2) breakdown
        w1, w2 = 0.60, 0.40
        thermal_term = w1 * y_opt
        co2_term = w2 * ((data.co2_level - 600.0) / 400.0)
        raw_beta = thermal_term + co2_term
        beta = float(min(0.85, max(0.20, raw_beta)))
        baseline_speed = 1.0 if (data.temperature > 26.0 or data.co2_level > 1000.0) else 0.40
        baseline_power = round(RATED_AHU_POWER_KW * (0.18 + 0.82 * (baseline_speed ** 3)), 3)
        optimized_power = round(RATED_AHU_POWER_KW * (0.18 + 0.82 * (beta ** 3)), 3)

        return {
            "n_estimators": len(self.model.estimators_),
            "max_depth": 12,
            "model_r2": round(self.r2, 4),
            "model_rmse": round(self.rmse, 4),
            "selected_tree_index": idx,
            "selected_tree_prediction": chosen_tree_pred,
            "tree_predictions": tree_preds,
            "tree_min": round(float(min(tree_preds)), 4),
            "tree_max": round(float(max(tree_preds)), 4),
            "tree_std": round(tree_std, 4),
            "y_opt": round(y_opt, 4),
            "feature_importances": importances,
            "decision_path": path_steps,
            "equation": {
                "thermal_term": round(thermal_term, 4),
                "co2_term": round(co2_term, 4),
                "raw_beta": round(raw_beta, 4),
                "clamped_beta": round(beta, 4),
                "baseline_speed": baseline_speed,
                "baseline_power_kw": baseline_power,
                "optimized_power_kw": optimized_power,
            },
        }

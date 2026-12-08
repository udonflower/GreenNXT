import 'package:flutter/material.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';

class GbiScreen extends StatelessWidget {
  final GreenNxtService service;
  const GbiScreen({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    final rec = service.latestRecord;
    final metrics = service.getSummaryMetrics();

    final tempOk =
        rec != null && rec.temperature >= 23.0 && rec.temperature <= 25.0;
    final rhOk = rec != null && rec.humidity >= 50.0 && rec.humidity <= 60.0;
    final co2Ok = rec != null && rec.co2Level <= 1000.0;
    final eeOk = rec != null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'GBI NREB Audit Scoreboard',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Real-time Indoor Environmental Quality (EQ1, EQ3) & Energy Efficiency (EE1) compliance.',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                'CO₂ Uptime (EQ1)',
                '${metrics.gbiCo2UptimePct}%',
                AppColors.optimal,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                'Thermal Uptime (EQ3)',
                '${metrics.gbiThermalUptimePct}%',
                AppColors.teal,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                'Timesteps',
                '${metrics.totalTimesteps}',
                AppColors.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _criterionRow(
          code: 'GBI EQ1',
          title: 'Indoor Air Quality (CO₂ < 1,000 ppm)',
          current: rec != null ? '${rec.co2Level.toStringAsFixed(0)} ppm' : '--',
          target: 'Optimal < 800 ppm • Max 1,000 ppm',
          passed: co2Ok,
        ),
        const SizedBox(height: 10),
        _criterionRow(
          code: 'GBI EQ3',
          title: 'Thermal Comfort — Dry Bulb Temperature',
          current: rec != null ? '${rec.temperature.toStringAsFixed(1)} °C' : '--',
          target: 'ASHRAE 55: 23.0 – 25.0 °C',
          passed: tempOk,
        ),
        const SizedBox(height: 10),
        _criterionRow(
          code: 'GBI EQ3',
          title: 'Thermal Comfort — Relative Humidity',
          current: rec != null ? '${rec.humidity.toStringAsFixed(1)} %' : '--',
          target: 'ASHRAE 55: 50.0 – 60.0 % RH',
          passed: rhOk,
        ),
        const SizedBox(height: 10),
        _criterionRow(
          code: 'GBI EE1',
          title: 'Minimum Energy Performance Sub-Metering',
          current: rec != null
              ? '${rec.optimizedPowerKw.toStringAsFixed(2)} kW (Saved ${metrics.energySavingsPct}%)'
              : '--',
          target: 'Continuous PZEM-004T kW tracking active',
          passed: eeOk,
        ),
      ],
    );
  }

  Widget _kpiCard(String title, String value, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _criterionRow({
    required String code,
    required String title,
    required String current,
    required String target,
    required bool passed,
  }) {
    final badgeCol = passed ? AppColors.optimal : AppColors.breach;
    final badgeBg = passed ? AppColors.optimalBg : AppColors.breachBg;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                code,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Current: $current  •  $target',
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: badgeCol),
              ),
              child: Text(
                passed ? 'PASS' : 'BREACH',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: badgeCol,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../models/telemetry_models.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';
import '../widgets/energy_chart.dart';

class ForecastScreen extends StatefulWidget {
  final GreenNxtService service;
  const ForecastScreen({super.key, required this.service});

  @override
  State<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends State<ForecastScreen> {
  bool _running = false;
  SummaryMetrics? _benchmark;

  Future<void> _runBenchmark() async {
    setState(() => _running = true);
    final res = await widget.service.fetchBenchmark();
    if (!mounted) return;
    setState(() {
      _running = false;
      if (res != null) _benchmark = res;
    });
    if (res == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backend offline — start uvicorn on port 8000'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.service.getSummaryMetrics();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Baseline PLC vs. GreenNXT AI Load (kW)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Row(
                  children: [
                    Icon(Icons.circle, size: 10, color: AppColors.warning),
                    SizedBox(width: 4),
                    Text(
                      'Baseline PLC',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                    SizedBox(width: 16),
                    Icon(Icons.circle, size: 10, color: AppColors.primary),
                    SizedBox(width: 4),
                    Text(
                      'Random Forest AI',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                EnergyComparisonChart(records: widget.service.currentRecords),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _metricTile(
                'ENERGY SAVINGS',
                '${metrics.energySavingsPct}%',
                '${metrics.optimizedEnergyKwh} vs ${metrics.baselineEnergyKwh} kWh',
                AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricTile(
                'PEAK LOAD SHAVING',
                '${metrics.peakOptimizedKw} kW',
                'Baseline Peak: ${metrics.peakBaselineKw} kW',
                AppColors.pzemBlue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _metricTile(
                'GBI CO₂ UPTIME',
                '${metrics.gbiCo2UptimePct}%',
                '${metrics.totalTimesteps} Timesteps Evaluated',
                AppColors.optimal,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricTile(
                'THERMAL UPTIME',
                '${metrics.gbiThermalUptimePct}%',
                'ASHRAE 55 / GBI EQ3',
                AppColors.warning,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '14-Day ASHRAE 90.1 Benchmark (1,344 Timesteps)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Evaluates full 14-day office profile via the Python Random Forest backend.',
                          style: TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                    FilledButton.icon(
                      onPressed: _running ? null : _runBenchmark,
                      icon: _running
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.play_arrow),
                      label: const Text('Run 14-Day ASHRAE Benchmark'),
                    ),
                  ],
                ),
                if (_benchmark != null) ...[
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 8),
                  Text(
                    'Results (${_benchmark!.totalTimesteps} steps): '
                    'Baseline ${_benchmark!.baselineEnergyKwh} kWh → '
                    'GreenNXT ${_benchmark!.optimizedEnergyKwh} kWh '
                    '(${_benchmark!.energySavingsPct}% saved) • '
                    'Peak ${_benchmark!.peakBaselineKw} → ${_benchmark!.peakOptimizedKw} kW • '
                    'CO₂ Uptime ${_benchmark!.gbiCo2UptimePct}%',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _metricTile(
    String title,
    String value,
    String subtitle,
    Color accent,
  ) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent, width: 1.4),
      ),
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
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: accent),
            ),
          ],
        ),
      ),
    );
  }
}

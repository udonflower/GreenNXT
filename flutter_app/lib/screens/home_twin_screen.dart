import 'package:flutter/material.dart';
import '../models/telemetry_models.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';
import '../widgets/twin3d/digital_twin_view.dart';
import '../widgets/twin3d/twin_scene.dart';

class HomeTwinScreen extends StatelessWidget {
  final GreenNxtService service;
  final TwinNode? selectedNode;
  final ValueChanged<TwinNode?> onNodeSelected;
  final VoidCallback onOpenStudio;
  final VoidCallback onOpenAiBrain;

  const HomeTwinScreen({
    super.key,
    required this.service,
    required this.selectedNode,
    required this.onNodeSelected,
    required this.onOpenStudio,
    required this.onOpenAiBrain,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;
        if (wide) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 8, child: _buildTwinCard(context)),
                const SizedBox(width: 16),
                SizedBox(
                  width: 340,
                  child: SingleChildScrollView(
                    child: _buildHudStack(context),
                  ),
                ),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            SizedBox(height: 380, child: _buildTwinCard(context)),
            const SizedBox(height: 12),
            _buildHudStack(context),
          ],
        );
      },
    );
  }

  Widget _buildTwinCard(BuildContext context) {
    final rec = service.latestRecord;
    final hasFault = service.hasActiveFault;
    final statusCol = hasFault
        ? AppColors.breach
        : AppColors.statusColor(rec?.gbiStatus ?? 'OPTIMAL');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.card,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: statusCol,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '3D Twin — ${service.buildingLabel}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: hasFault ? service.clearFaults : service.simulateFault,
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        hasFault ? AppColors.optimalBg : AppColors.breachBg,
                    foregroundColor:
                        hasFault ? AppColors.optimal : AppColors.breach,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  child: Text(
                    hasFault ? 'Clear Fault' : 'Simulate Fault',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF8FAFC), Color(0xFFEEF2F6)],
                ),
              ),
              child: DigitalTwinView(
                record: rec,
                hasFault: hasFault,
                selectedNodeId: selectedNode?.id,
                onNodeTap: onNodeSelected,
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.card,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: selectedNode == null
                ? const Text(
                    'Drag to rotate • Scroll/pinch to zoom • Hover or tap any sensor/equipment on the building',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${selectedNode!.title}: ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              TextSpan(
                                text: selectedNode!.description,
                                style: const TextStyle(color: AppColors.ink),
                              ),
                            ],
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.canvas,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          selectedNode!.pinLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHudStack(BuildContext context) {
    final rec = service.latestRecord;
    final metrics = service.getSummaryMetrics();
    final gbiStatus = service.hasActiveFault
        ? 'BREACH'
        : (rec?.gbiStatus ?? 'OPTIMAL');
    final sColor = AppColors.statusColor(gbiStatus);
    final sBg = AppColors.statusBg(gbiStatus);

    final beta = rec?.vfdModulationBeta ?? 0.52;
    final baseSpeedPct = ((rec?.baselineFanSpeed ?? 0.40) * 100).toStringAsFixed(0);
    final baseKw = (rec?.baselinePowerKw ?? 2.9).toStringAsFixed(1);
    final isLive = service.mode == OperatingMode.live;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. GBI Live Compliance Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'GBI LIVE COMPLIANCE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: AppColors.muted,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: sBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: sColor),
                      ),
                      child: Text(
                        gbiStatus,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: sColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _hudTile(
                        'Temp (EQ3)',
                        rec != null ? '${rec.temperature.toStringAsFixed(1)} °C' : '--',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _hudTile(
                        'Humidity (EQ3)',
                        rec != null ? '${rec.humidity.toStringAsFixed(1)} %' : '--',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _hudTile(
                        'CO₂ (EQ1)',
                        rec != null ? '${rec.co2Level.toStringAsFixed(0)} ppm' : '--',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _hudTile(
                        'HVAC Power (EE1)',
                        rec != null ? '${rec.optimizedPowerKw.toStringAsFixed(2)} kW' : '--',
                        valueColor: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 2. AI Supervisory VFD Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'AI SUPERVISORY VFD (β)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    Text(
                      '${(beta * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: beta.clamp(0.0, 1.0),
                    minHeight: 10,
                    backgroundColor: AppColors.border,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Baseline PLC: $baseSpeedPct% ($baseKw kW)',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ),
                    Text(
                      'Saved: ${metrics.energySavingsPct}%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: onOpenAiBrain,
                    icon: const Icon(Icons.psychology_outlined, size: 16),
                    label: const Text(
                      'See How AI Decided β →',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 3. Mode Card
        Card(
          color: isLive ? AppColors.optimalBg : const Color(0xFFF0FDFA),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isLive
                  ? AppColors.primary.withAlpha(90)
                  : AppColors.teal.withAlpha(90),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isLive
                      ? (service.liveStreaming
                          ? 'Live MCU Stream Active'
                          : 'Live MCU Mode Ready')
                      : 'User Data Studio Active',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: isLive ? AppColors.primary : AppColors.teal,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isLive
                      ? 'Streams ESP32 telemetry every 3s into the 3D Twin & Random Forest loop.'
                      : '3D Twin reflects your manually entered or batch field dataset.',
                  style: const TextStyle(fontSize: 11, color: AppColors.ink),
                ),
                const SizedBox(height: 10),
                if (isLive)
                  FilledButton.icon(
                    onPressed: service.toggleLiveStream,
                    icon: Icon(
                      service.liveStreaming ? Icons.pause : Icons.play_arrow,
                      size: 18,
                    ),
                    label: Text(
                      service.liveStreaming ? 'Pause Live Stream' : 'Start Live Stream',
                    ),
                  )
                else
                  FilledButton(
                    onPressed: onOpenStudio,
                    style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                    child: const Text('Key In / Import Data →'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _hudTile(String label, String value, {Color valueColor = AppColors.ink}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

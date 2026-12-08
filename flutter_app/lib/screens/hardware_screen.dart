import 'package:flutter/material.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';

class HardwareScreen extends StatelessWidget {
  final GreenNxtService service;
  const HardwareScreen({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    final statusLabel = service.backendConnected ? 'Cloud' : 'Online (sim)';
    final statusCol =
        service.backendConnected ? AppColors.optimal : AppColors.teal;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'ESP32 Edge Hardware & Telemetry JSON',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Physical pin mapping (Section 4.3.1) and serialized MQTT/HTTP JSON packets.',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _pinTile('GPIO 32', 'DHT22 Temp/RH', statusLabel, statusCol),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _pinTile(
                'GPIO 33 (ADC1)',
                'MQ135 CO₂',
                statusLabel,
                statusCol,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _pinTile('GPIO 25', 'PIR Occupancy', statusLabel, statusCol),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _pinTile(
                'UART2 / ModBus',
                'PZEM-004T AC',
                statusLabel,
                statusCol,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'FastAPI Cloud Endpoint',
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                      Text(
                        service.backendUrl,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                Chip(
                  label: Text(
                    service.backendConnected ? 'Connected' : 'Local Fallback',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusCol,
                    ),
                  ),
                  backgroundColor:
                      service.backendConnected ? AppColors.optimalBg : AppColors.canvas,
                  side: BorderSide(color: statusCol),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SelectableText(
            service.lastPayloadJson ?? 'No payload yet',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              color: Color(0xFF34D399),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pinTile(String pin, String name, String status, Color statusCol) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              pin,
              style: const TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              status,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: statusCol,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

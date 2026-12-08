import 'package:flutter/material.dart';
import '../services/greennxt_service.dart';
import '../theme/app_theme.dart';

class CmmsScreen extends StatelessWidget {
  final GreenNxtService service;
  const CmmsScreen({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    final orders = service.workOrders;
    if (orders.isEmpty) {
      return const Center(
        child: Text(
          'No active CMMS work orders.\nAll monitored mechanical assets are operating normally.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length,
      itemBuilder: (context, idx) {
        final wo = orders[idx];
        final sevColor = wo.severity == 'CRITICAL'
            ? AppColors.breach
            : AppColors.warning;
        final sevBg = wo.severity == 'CRITICAL'
            ? AppColors.breachBg
            : AppColors.warningBg;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: sevColor.withAlpha(180), width: 1.4),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${wo.ticketId} • ${wo.eventId}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Chip(
                      label: Text(
                        wo.severity,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: sevColor,
                        ),
                      ),
                      backgroundColor: sevBg,
                      side: BorderSide(color: sevColor),
                    ),
                  ],
                ),
                Text(
                  wo.faultType,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Asset: ${wo.assetId}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                Text(
                  'Root Cause: ${wo.rootCause}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Status: ${wo.status} (${wo.dispatchLatencyMs} ms)',
                      style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                    Row(
                      children: [
                        if (wo.status == 'PENDING')
                          FilledButton(
                            onPressed: () =>
                                service.acknowledgeWorkOrder(wo.ticketId),
                            child: const Text('Acknowledge'),
                          ),
                        if (wo.status == 'ACTIVE')
                          OutlinedButton(
                            onPressed: () =>
                                service.resolveWorkOrder(wo.ticketId),
                            child: const Text('Resolve'),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

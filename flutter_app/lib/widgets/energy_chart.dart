import 'dart:math';
import 'package:flutter/material.dart';
import '../models/telemetry_models.dart';
import '../theme/app_theme.dart';

class EnergyComparisonChart extends StatelessWidget {
  final List<TelemetryRecord> records;

  const EnergyComparisonChart({super.key, required this.records});

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const SizedBox(
        height: 180,
        child: Center(
          child: Text(
            'No telemetry data yet. Start Live Stream or enter User Data.',
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      );
    }
    return SizedBox(
      height: 190,
      width: double.infinity,
      child: CustomPaint(
        painter: _EnergyChartPainter(records),
      ),
    );
  }
}

class _EnergyChartPainter extends CustomPainter {
  final List<TelemetryRecord> records;
  _EnergyChartPainter(this.records);

  @override
  void paint(Canvas canvas, Size size) {
    const padLeft = 36.0;
    const padBottom = 20.0;
    const padTop = 12.0;
    const padRight = 10.0;

    final chartW = size.width - padLeft - padRight;
    final chartH = size.height - padTop - padBottom;

    final gridPaint = Paint()
      ..color = Colors.black12
      ..strokeWidth = 1;

    final maxKw = max(
      14.0,
      records.map((r) => max(r.baselinePowerKw, r.optimizedPowerKw)).reduce(max),
    );

    for (int i = 0; i <= 4; i++) {
      final y = padTop + (chartH / 4) * i;
      canvas.drawLine(
        Offset(padLeft, y),
        Offset(size.width - padRight, y),
        gridPaint,
      );
      final labelVal = (maxKw * (1 - i / 4)).toStringAsFixed(0);
      final tp = TextPainter(
        text: TextSpan(
          text: '${labelVal}kW',
          style: const TextStyle(color: AppColors.muted, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - 6));
    }

    if (records.length == 1) {
      final r = records.first;
      _drawDot(
        canvas,
        padLeft + chartW / 2,
        padTop + chartH * (1 - r.baselinePowerKw / maxKw),
        AppColors.warning,
      );
      _drawDot(
        canvas,
        padLeft + chartW / 2,
        padTop + chartH * (1 - r.optimizedPowerKw / maxKw),
        AppColors.primary,
      );
      return;
    }

    final basePath = Path();
    final optPath = Path();

    for (int i = 0; i < records.length; i++) {
      final x = padLeft + (i / (records.length - 1)) * chartW;
      final yBase = padTop + chartH * (1 - (records[i].baselinePowerKw / maxKw));
      final yOpt = padTop + chartH * (1 - (records[i].optimizedPowerKw / maxKw));

      if (i == 0) {
        basePath.moveTo(x, yBase);
        optPath.moveTo(x, yOpt);
      } else {
        basePath.lineTo(x, yBase);
        optPath.lineTo(x, yOpt);
      }
    }

    final basePaint = Paint()
      ..color = AppColors.warning
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final optPaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;

    canvas.drawPath(basePath, basePaint);
    canvas.drawPath(optPath, optPaint);
  }

  void _drawDot(Canvas canvas, double x, double y, Color color) {
    canvas.drawCircle(Offset(x, y), 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _EnergyChartPainter oldDelegate) => true;
}

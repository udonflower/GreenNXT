import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/telemetry_models.dart';
import '../theme/app_theme.dart';

class _SignalStrand {
  final int inputIdx;
  final int bankAIdx;
  final int bankBIdx;
  final int blendIdx;
  final int verdictIdx;
  final int braidType; // 0 = downward, 1 = X-weave, 2 = upward
  final double stagger;

  const _SignalStrand({
    required this.inputIdx,
    required this.bankAIdx,
    required this.bankBIdx,
    required this.blendIdx,
    required this.verdictIdx,
    required this.braidType,
    required this.stagger,
  });
}

class _SignalWave {
  final double spawnedAt;
  final List<_SignalStrand> strands;
  const _SignalWave(this.spawnedAt, this.strands);
}

/// NeuralT-inspired 5-stage luminous AI visualizer where end-to-end signal pulses
/// spawn at the exact ping rate (Hz) from the FYP 1 paper (ESP32 DHT22 = 0.5 Hz / 2s,
/// WebSocket stream = 2.0 Hz / 500ms, or 1.0 Hz) and travel continuously from
/// Input Sensors -> Forest Bank A -> intertwined Forest Bank B -> Blend -> System Verdicts.
class NeuralFlowBoard extends StatefulWidget {
  final RfExplanation explanation;
  final bool animate;

  const NeuralFlowBoard({
    super.key,
    required this.explanation,
    this.animate = true,
  });

  @override
  State<NeuralFlowBoard> createState() => _NeuralFlowBoardState();
}

class _NeuralFlowBoardState extends State<NeuralFlowBoard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<_SignalWave> _waves = [];
  double _clockSec = 0.0;
  double _lastSpawnSec = -10.0;
  int _spawnCounter = 0;

  /// Default 0.5 Hz = 1 ping every 2.0s (matches FYP 1 Section 4.3.2 sketch.ino delay(2000) for DHT22)
  double _pingHz = 0.5;
  static const double _travelDurationSec = 2.4;

  @override
  void initState() {
    super.initState();
    _spawnWave(); // immediate first ping on load
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..addListener(_onTick);
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant NeuralFlowBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.explanation.clampedBeta - widget.explanation.clampedBeta)
            .abs() >
        0.001 ||
        (oldWidget.explanation.yOpt - widget.explanation.yOpt).abs() > 0.001) {
      _spawnWave();
    }
  }

  void _onTick() {
    _clockSec += 1.0 / 60.0;
    final interval = 1.0 / _pingHz;
    if (_clockSec - _lastSpawnSec >= interval) {
      _spawnWave();
    }
    _waves.removeWhere(
      (w) => (_clockSec - w.spawnedAt) > (_travelDurationSec + 0.35),
    );
  }

  void _spawnWave() {
    _lastSpawnSec = _clockSec;
    final seed = _spawnCounter++;
    final strands = <_SignalStrand>[];
    // Each ping spawns 5 continuous end-to-end pulses (1 per sensor input)
    // travelling all the way to all 5 System Verdicts.
    for (int i = 0; i < 5; i++) {
      final bankA = (i * 9 + seed * 7) % 50;
      final braid = (i + seed) % 3;
      final bankB = braid == 0
          ? (bankA + 11) % 50
          : (braid == 1 ? (49 - bankA) : (bankA + 41) % 50);
      final blend = i == 2 ? 1 : 0; // CO2 sensor also routes through CO2 Guard
      final verdict = i; // Maps across all 5 System Verdicts
      strands.add(
        _SignalStrand(
          inputIdx: i,
          bankAIdx: bankA,
          bankBIdx: bankB,
          blendIdx: blend,
          verdictIdx: verdict,
          braidType: braid,
          stagger: i * 0.04,
        ),
      );
    }
    _waves.add(_SignalWave(_clockSec, strands));
    if (_waves.length > 16) {
      _waves.removeAt(0);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  String _rateDescription() {
    if (_pingHz <= 0.51) {
      return '0.5 Hz (1 ping / 2s — ESP32 DHT22 sketch.ino)';
    }
    if (_pingHz <= 1.01) {
      return '1.0 Hz (1 ping / s — Bench Testbed)';
    }
    return '2.0 Hz (2 pings / s — WebSocket <500ms)';
  }

  @override
  Widget build(BuildContext context) {
    final exp = widget.explanation;
    final fanPct = (exp.clampedBeta * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 455,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF040914), Color(0xFF0A162C)],
              ),
              border: Border.all(color: const Color(0xFF1E3A5F), width: 1.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(
              children: [
                SizedBox.expand(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => CustomPaint(
                      painter: _NeuralTForestPainter(
                        explanation: exp,
                        clockSec: _clockSec,
                        waves: _waves,
                        travelDurationSec: _travelDurationSec,
                      ),
                    ),
                  ),
                ),
                // Bottom-left FYP Ping-Rate (Hz) selector
                Positioned(
                  bottom: 14,
                  left: 16,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Ping Rate:',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                      ),
                      _rateChip('0.5 Hz (ESP32)', 0.5),
                      _rateChip('1.0 Hz', 1.0),
                      _rateChip('2.0 Hz (WS)', 2.0),
                    ],
                  ),
                ),
                // Bottom-right manual ping trigger
                Positioned(
                  bottom: 14,
                  right: 16,
                  child: FilledButton.tonalIcon(
                    onPressed: _spawnWave,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0EA5E9).withAlpha(40),
                      foregroundColor: const Color(0xFFBAE6FD),
                      side: const BorderSide(
                        color: Color(0xFF38BDF8),
                        width: 0.9,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.bolt, size: 14),
                    label: const Text(
                      'Ping Now',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.optimalBg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.primary),
          ),
          child: Row(
            children: [
              const Icon(Icons.auto_awesome, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Spawning at ${_rateDescription()} → Verdict: $fanPct% VFD Fan (${exp.optimizedPowerKw.toStringAsFixed(2)} kW)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rateChip(String label, double hz) {
    final active = (_pingHz - hz).abs() < 0.01;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () {
        setState(() {
          _pingHz = hz;
        });
        _spawnWave();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF0EA5E9).withAlpha(75)
              : const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? const Color(0xFF38BDF8) : const Color(0xFF334155),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : const Color(0xFF94A3B8),
            fontSize: 10,
            fontWeight: FontWeight.w700,
            fontFamily: 'monospace',
          ),
        ),
      ),
    );
  }
}

class _NeuralTForestPainter extends CustomPainter {
  final RfExplanation explanation;
  final double clockSec;
  final List<_SignalWave> waves;
  final double travelDurationSec;

  _NeuralTForestPainter({
    required this.explanation,
    required this.clockSec,
    required this.waves,
    required this.travelDurationSec,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final framePaint = Paint()
      ..color = const Color(0xFF38BDF8).withAlpha(115)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final topPad = 12.0;
    final botPad = h - 46.0;

    final frames = [
      (
        Rect.fromLTRB(10, topPad, w * 0.24, botPad),
        'Input Sensors',
        'Channels: 5  •  Live',
      ),
      (
        Rect.fromLTRB(w * 0.255, topPad, w * 0.455, botPad),
        'Forest Bank A',
        'Trees: 50  •  T1–T50',
      ),
      (
        Rect.fromLTRB(w * 0.47, topPad, w * 0.67, botPad),
        'Forest Bank B',
        'Trees: 50  •  T51–T100',
      ),
      (
        Rect.fromLTRB(w * 0.685, topPad, w * 0.815, botPad),
        'Blend Layer',
        'Eq 3.2  •  0.6 / 0.4',
      ),
      (
        Rect.fromLTRB(w * 0.83, topPad, w - 10, botPad),
        'System Verdicts',
        'Outputs: 5  •  Live',
      ),
    ];

    for (final f in frames) {
      canvas.drawRect(f.$1, framePaint);
      _drawLeftText(
        canvas,
        Offset(f.$1.left + 7, f.$1.top + 6),
        f.$2,
        color: const Color(0xFFE2E8F0),
        fontSize: 10.5,
        bold: true,
      );
      _drawLeftText(
        canvas,
        Offset(f.$1.left + 7, f.$1.top + 20),
        f.$3,
        color: const Color(0xFF7DD3FC),
        fontSize: 8.5,
      );
    }

    // Coordinates
    final feats = explanation.featureImportances;
    final preds = explanation.treePredictions;
    final maxImp = feats.isEmpty
        ? 1.0
        : feats.map((f) => f.importance).reduce(math.max);

    final inputNodeX = w * 0.215;
    final inputCenters = <Offset>[];
    for (int i = 0; i < feats.length; i++) {
      final y = _distribute(i, feats.length, topPad + 86, botPad - 64);
      inputCenters.add(Offset(inputNodeX, y));
    }

    const bankCount = 50;
    final bankAX = w * 0.43;
    final bankACenters = List<Offset>.generate(
      bankCount,
      (i) => Offset(bankAX, _distribute(i, bankCount, topPad + 40, botPad - 10)),
    );

    final bankBX = w * 0.645;
    final bankBCenters = List<Offset>.generate(
      bankCount,
      (i) => Offset(bankBX, _distribute(i, bankCount, topPad + 40, botPad - 10)),
    );

    final blendX = w * 0.75;
    final blendCenters = [
      Offset(blendX, topPad + (botPad - topPad) * 0.40),
      Offset(blendX, topPad + (botPad - topPad) * 0.68),
    ];

    final outX = w * 0.855;
    final outCenters = List<Offset>.generate(
      5,
      (i) => Offset(outX, _distribute(i, 5, topPad + 72, botPad - 50)),
    );
    final fanPct = (explanation.clampedBeta * 100).round();

    double featVal(String key, double fallback) {
      for (final f in feats) {
        if (f.key == key) return f.value;
      }
      return fallback;
    }

    final liveTemp = featVal('temperature', 24.0);
    final liveHum = featVal('humidity', 55.0);
    final liveCo2 = featVal('co2_level', 520.0);
    final liveOcc = featVal('occupancy', 0.0);

    final eq1Pass = liveCo2 <= 1000.0;
    final eq3Pass =
        (liveTemp >= 23.0 && liveTemp <= 25.0) &&
        (liveHum >= 50.0 && liveHum <= 60.0);
    final cmmsAlert = liveCo2 > 1000.0 || (liveOcc >= 0.5 && liveTemp > 27.0);

    final verdicts = [
      ('VFD Fan', '$fanPct%', const Color(0xFFD9F99D), const Color(0xFF0F172A), true),
      (
        'AI Power',
        '${explanation.optimizedPowerKw.toStringAsFixed(1)}kW',
        const Color(0xFFBAE6FD),
        const Color(0xFF0F172A),
        true,
      ),
      (
        'GBI EQ1',
        eq1Pass ? 'PASS' : 'BREACH',
        eq1Pass ? const Color(0xFFD9F99D) : const Color(0xFFFCA5A5),
        const Color(0xFF0F172A),
        true,
      ),
      (
        'GBI EQ3',
        eq3Pass ? 'PASS' : 'WARN',
        eq3Pass ? const Color(0xFFD9F99D) : const Color(0xFFFDE68A),
        const Color(0xFF0F172A),
        true,
      ),
      (
        'CMMS',
        cmmsAlert ? 'ALERT' : 'OK',
        cmmsAlert ? const Color(0xFFEF4444) : const Color(0xFF1E293B),
        cmmsAlert ? Colors.white : const Color(0xFF94A3B8),
        cmmsAlert,
      ),
    ];

    // Background static synaptic web (Golden-Amber -> Intertwined Magenta -> Violet -> Golden-Amber)
    final amberPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    for (int i = 0; i < inputCenters.length; i++) {
      final src = inputCenters[i];
      final imp = feats[i].importance;
      final isTop = imp >= maxImp - 0.001;
      for (int j = 0; j < bankCount; j++) {
        final dst = bankACenters[j];
        final vote = preds[j.clamp(0, preds.length - 1)];
        final alpha = ((isTop ? 0.22 : 0.09) + 0.20 * vote).clamp(0.06, 0.45);
        amberPaint.color = (j % 11 == 0 && isTop)
            ? const Color(0xFFFB7185).withValues(alpha: alpha * 1.1)
            : const Color(0xFFF59E0B).withValues(alpha: alpha);
        canvas.drawLine(src, dst, amberPaint);
      }
    }

    final violetPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.68;
    for (int i = 0; i < bankCount; i++) {
      final src = bankACenters[i];
      final targets = [
        (i + 11) % bankCount,
        (bankCount - 1 - i),
        (i + bankCount - 9) % bankCount,
      ];
      for (int m = 0; m < targets.length; m++) {
        final j = targets[m];
        final dst = bankBCenters[j];
        final vote = preds[(50 + j).clamp(0, preds.length - 1)];
        final midX = (src.dx + dst.dx) * 0.5;
        final ctrl1 = Offset(midX + (m == 1 ? 14 : -8), src.dy);
        final ctrl2 = Offset(midX + (m == 1 ? -14 : 8), dst.dy);
        final path = Path()
          ..moveTo(src.dx, src.dy)
          ..cubicTo(ctrl1.dx, ctrl1.dy, ctrl2.dx, ctrl2.dy, dst.dx, dst.dy);
        violetPaint.color = (m == 1
                ? const Color(0xFFE879F9)
                : (m == 0 ? const Color(0xFFD946EF) : const Color(0xFFA855F7)))
            .withValues(alpha: (0.10 + 0.24 * vote).clamp(0.08, 0.42));
        canvas.drawPath(path, violetPaint);
      }
    }

    for (int i = 0; i < bankCount; i++) {
      final src = bankBCenters[i];
      final dst = i < 42 ? blendCenters[0] : blendCenters[1];
      final vote = preds[(50 + i).clamp(0, preds.length - 1)];
      final midX = (src.dx + dst.dx) * 0.5;
      final path = Path()
        ..moveTo(src.dx, src.dy)
        ..cubicTo(midX, src.dy, midX, dst.dy, dst.dx, dst.dy);
      violetPaint.color = (i < 42
              ? const Color(0xFFA855F7)
              : const Color(0xFF38BDF8))
          .withValues(alpha: (0.12 + 0.26 * vote).clamp(0.10, 0.46));
      canvas.drawPath(path, violetPaint);
    }

    for (int i = 0; i < blendCenters.length; i++) {
      for (int j = 0; j < outCenters.length; j++) {
        final highlighted = verdicts[j].$5;
        canvas.drawLine(
          blendCenters[i],
          outCenters[j],
          Paint()
            ..color = highlighted
                ? const Color(0xFFFBBF24).withValues(alpha: 0.45)
                : const Color(0xFFF59E0B).withValues(alpha: 0.18)
            ..strokeWidth = highlighted ? 1.4 : 0.8,
        );
      }
    }

    // Track node flash intensities triggered as travelling pings arrive at each stage
    final litBankA = <int, double>{};
    final litBankB = <int, double>{};
    final litBlend = <int, double>{};
    final litVerdict = <int, double>{};

    // Draw Continuous End-to-End Travelling Signal Nodes (Input -> Bank A -> Bank B -> Blend -> Verdict)
    for (final wave in waves) {
      for (final s in wave.strands) {
        if (s.inputIdx >= inputCenters.length) continue;
        final u = ((clockSec - wave.spawnedAt) - s.stagger) / travelDurationSec;
        if (u < 0.0 || u > 1.0) continue;

        final pIn = inputCenters[s.inputIdx];
        final pA = bankACenters[s.bankAIdx];
        final pB = bankBCenters[s.bankBIdx];
        final pM = blendCenters[s.blendIdx];
        final pOut = outCenters[s.verdictIdx];

        Offset pos;
        Color sparkCol;

        if (u < 0.28) {
          // Hop 1: Input -> Bank A
          final k = u / 0.28;
          pos = Offset.lerp(pIn, pA, k)!;
          sparkCol = const Color(0xFFFDE68A);
        } else if (u < 0.60) {
          // Hop 2: Bank A -> intertwined curved filament -> Bank B
          final k = (u - 0.28) / 0.32;
          final midX = (pA.dx + pB.dx) * 0.5;
          final ctrl1 = Offset(midX + (s.braidType == 1 ? 14 : -8), pA.dy);
          final ctrl2 = Offset(midX + (s.braidType == 1 ? -14 : 8), pB.dy);
          pos = _cubic(pA, ctrl1, ctrl2, pB, k);
          sparkCol = const Color(0xFFF5D0FE);
          if (k < 0.25) litBankA[s.bankAIdx] = 1.0 - (k / 0.25);
        } else if (u < 0.82) {
          // Hop 3: Bank B -> Blend Layer
          final k = (u - 0.60) / 0.22;
          final midX = (pB.dx + pM.dx) * 0.5;
          pos = _cubic(pB, Offset(midX, pB.dy), Offset(midX, pM.dy), pM, k);
          sparkCol = const Color(0xFFBAE6FD);
          if (k < 0.30) litBankB[s.bankBIdx] = 1.0 - (k / 0.30);
        } else {
          // Hop 4: Blend Layer -> Verdict Output
          final k = (u - 0.82) / 0.18;
          pos = Offset.lerp(pM, pOut, k)!;
          sparkCol = const Color(0xFFD9F99D);
          if (k < 0.35) litBlend[s.blendIdx] = 1.0 - (k / 0.35);
          if (k > 0.72) litVerdict[s.verdictIdx] = (k - 0.72) / 0.28;
        }

        // Bright glowing travelling packet orb
        canvas.drawCircle(pos, 6.2, Paint()..color = sparkCol.withAlpha(115));
        canvas.drawCircle(pos, 2.8, Paint()..color = Colors.white);
      }
    }

    // Draw Layer 1 Input Nodes (Mini-Oscilloscopes + Lime Circles)
    for (int i = 0; i < feats.length; i++) {
      final f = feats[i];
      final c = inputCenters[i];
      final isTop = f.importance >= maxImp - 0.001;
      final normVal = _normalizedFeature(f.key, f.value);

      final nameText = _sensorLabel(f.key);
      final sparkLeft = (c.dx - 76).clamp(16.0, c.dx - 38);
      final sparkRect = Rect.fromLTWH(sparkLeft, c.dy - 10, 44, 20);

      if (isTop && sparkLeft > 62) {
        final pill = RRect.fromRectAndRadius(
          Rect.fromLTWH(16, c.dy - 9, sparkLeft - 22, 18),
          const Radius.circular(3),
        );
        canvas.drawRRect(pill, Paint()..color = const Color(0xFFD9F99D));
        _drawRightText(
          canvas,
          Offset(sparkLeft - 9, c.dy),
          nameText,
          color: const Color(0xFF0F172A),
          fontSize: 9.5,
          bold: true,
        );
      } else if (sparkLeft > 42) {
        _drawRightText(
          canvas,
          Offset(sparkLeft - 6, c.dy),
          nameText,
          color: const Color(0xFFCBD5E1),
          fontSize: 9.5,
        );
      }

      canvas.drawRect(sparkRect, Paint()..color = const Color(0xFF061022));
      canvas.drawRect(
        sparkRect,
        Paint()
          ..color = const Color(0xFF334155)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      final wavePath = Path();
      final freq = 1.6 + i * 0.35;
      final amp = 4.0 + 4.5 * normVal;
      for (int s = 0; s <= 18; s++) {
        final fx = s / 18.0;
        final px = sparkRect.left + 2 + (sparkRect.width - 4) * fx;
        final py = c.dy -
            math.sin(fx * math.pi * 2 * freq - clockSec * 3.5 + i) * amp;
        if (s == 0) {
          wavePath.moveTo(px, py);
        } else {
          wavePath.lineTo(px, py);
        }
      }
      canvas.drawPath(
        wavePath,
        Paint()
          ..color = const Color(0xFF34D399)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );

      canvas.drawCircle(c, 11.5, Paint()..color = const Color(0xFFECFCCB));
      canvas.drawCircle(
        c,
        11.5,
        Paint()
          ..color = const Color(0xFF84CC16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      _drawCenterText(
        canvas,
        c,
        normVal.toStringAsFixed(2),
        color: const Color(0xFF0F172A),
        fontSize: 7.8,
        bold: true,
      );
    }

    // Draw Layer 2 Nodes (50 Circular Trees T1–T50, flashing when a traveling pulse hits!)
    for (int i = 0; i < bankCount; i++) {
      final c = bankACenters[i];
      final vote = preds[i.clamp(0, preds.length - 1)];
      final flash = litBankA[i] ?? 0.0;
      final glow = Color.lerp(
            const Color(0xFF38BDF8),
            const Color(0xFFFBBF24),
            vote,
          ) ??
          const Color(0xFFFBBF24);

      if (flash > 0) {
        canvas.drawCircle(
          c,
          7.5 + 5.0 * (1.0 - flash),
          Paint()..color = const Color(0xFFFDE68A).withValues(alpha: flash * 0.7),
        );
      }
      canvas.drawCircle(
        c,
        flash > 0 ? 4.2 : 3.0,
        Paint()..color = flash > 0 ? Colors.white : glow,
      );
      canvas.drawCircle(
        c,
        3.0,
        Paint()
          ..color = const Color(0xFFFFEDD5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      if (i % 5 == 0) {
        _drawRightText(
          canvas,
          Offset(c.dx - 7, c.dy),
          'T${i + 1}',
          color: const Color(0xFF94A3B8),
          fontSize: 7.5,
        );
      }
    }

    // Draw Layer 3 Nodes (50 Diamond Trees T51–T100, flashing when hit!)
    for (int i = 0; i < bankCount; i++) {
      final c = bankBCenters[i];
      final vote = preds[(50 + i).clamp(0, preds.length - 1)];
      final flash = litBankB[i] ?? 0.0;
      final fill = Color.lerp(
            const Color(0xFF7DD3FC),
            const Color(0xFFE879F9),
            vote,
          ) ??
          const Color(0xFF7DD3FC);
      if (flash > 0) {
        canvas.drawCircle(
          c,
          7.5 + 5.0 * (1.0 - flash),
          Paint()..color = const Color(0xFFF5D0FE).withValues(alpha: flash * 0.7),
        );
      }
      _drawDiamond(
        canvas,
        c,
        flash > 0 ? 4.6 : 3.4,
        flash > 0 ? Colors.white : fill,
        Colors.white70,
      );
      if (i % 5 == 0) {
        _drawRightText(
          canvas,
          Offset(c.dx - 8, c.dy),
          'T${51 + i}',
          color: const Color(0xFF94A3B8),
          fontSize: 7.5,
        );
      }
    }

    // Draw Layer 4 Blend Nodes (flashing when pulses arrive)
    final blendLabels = [
      ('AVG', '${(explanation.yOpt * 100).round()}%'),
      ('CO₂', '${explanation.co2Term >= 0 ? "+" : ""}${(explanation.co2Term * 100).round()}%'),
    ];
    for (int i = 0; i < blendCenters.length; i++) {
      final c = blendCenters[i];
      final flash = litBlend[i] ?? 0.0;
      canvas.drawCircle(
        c,
        19 + 8 * flash,
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.18 + 0.35 * flash),
      );
      _drawDiamond(
        canvas,
        c,
        14.5 + 2.0 * flash,
        i == 0 ? AppColors.primary : const Color(0xFF0EA5E9),
        Colors.white,
      );
      _drawCenterText(
        canvas,
        c,
        blendLabels[i].$1,
        color: Colors.white,
        fontSize: 8.5,
        bold: true,
      );
      _drawCenterText(
        canvas,
        c + const Offset(0, 22),
        blendLabels[i].$2,
        color: const Color(0xFFBAE6FD),
        fontSize: 9,
        bold: true,
      );
    }

    // Draw Layer 5 System Verdict Output Nodes (flashing when each travelling pulse lands!)
    for (int i = 0; i < outCenters.length; i++) {
      final c = outCenters[i];
      final v = verdicts[i];
      final pillBg = v.$3;
      final pillText = v.$4;
      final highlighted = v.$5;
      final flash = litVerdict[i] ?? 0.0;

      if (highlighted || flash > 0) {
        canvas.drawCircle(
          c,
          13.5 + 7.0 * flash,
          Paint()..color = pillBg.withValues(alpha: 0.24 + 0.50 * flash),
        );
      }
      canvas.drawCircle(c, 9.0, Paint()..color = pillBg);
      canvas.drawCircle(
        c,
        9.0,
        Paint()
          ..color = (highlighted || flash > 0) ? Colors.white : const Color(0xFFF59E0B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 + 1.2 * flash,
      );
      _drawCenterText(
        canvas,
        c,
        '${i + 1}',
        color: pillText,
        fontSize: 8.5,
        bold: true,
      );

      final pillLeft = c.dx + 13;
      final pillWidth = (w - 15 - pillLeft).clamp(52.0, 140.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(pillLeft, c.dy - 10, pillWidth, 20),
          const Radius.circular(4),
        ),
        Paint()..color = pillBg,
      );
      _drawLeftText(
        canvas,
        Offset(pillLeft + 5, c.dy - 5.5),
        '${v.$1}: ${v.$2}',
        color: pillText,
        fontSize: 8.8,
        bold: true,
      );
    }
  }

  void _drawDiamond(
    Canvas canvas,
    Offset c,
    double r,
    Color fill,
    Color stroke,
  ) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
  }

  double _distribute(int i, int count, double top, double bottom) {
    if (count <= 1) return (top + bottom) / 2;
    return top + (bottom - top) * (i / (count - 1));
  }

  Offset _cubic(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
    final u = 1.0 - t;
    final tt = t * t;
    final uu = u * u;
    return Offset(
      uu * u * p0.dx + 3 * uu * t * p1.dx + 3 * u * tt * p2.dx + tt * t * p3.dx,
      uu * u * p0.dy + 3 * uu * t * p1.dy + 3 * u * tt * p2.dy + tt * t * p3.dy,
    );
  }

  double _normalizedFeature(String key, double v) {
    switch (key) {
      case 'temperature':
        return ((v - 20.0) / 11.0).clamp(0.0, 1.0);
      case 'humidity':
        return ((v - 30.0) / 60.0).clamp(0.0, 1.0);
      case 'co2_level':
        return ((v - 400.0) / 1000.0).clamp(0.0, 1.0);
      case 'occupancy':
        return v.clamp(0.0, 1.0);
      case 'active_load_kw':
        return (v / 12.4).clamp(0.0, 1.0);
      default:
        return 0.5;
    }
  }

  String _sensorLabel(String key) {
    switch (key) {
      case 'temperature':
        return 'Temp';
      case 'humidity':
        return 'Humidity';
      case 'co2_level':
        return 'CO₂ Level';
      case 'occupancy':
        return 'Occupancy';
      case 'active_load_kw':
        return 'Load kW';
      default:
        return key;
    }
  }

  void _drawCenterText(
    Canvas canvas,
    Offset center,
    String text, {
    required Color color,
    required double fontSize,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  void _drawLeftText(
    Canvas canvas,
    Offset topLeft,
    String text, {
    required Color color,
    required double fontSize,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, topLeft);
  }

  void _drawRightText(
    Canvas canvas,
    Offset rightCenter,
    String text, {
    required Color color,
    required double fontSize,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(rightCenter.dx - tp.width, rightCenter.dy - tp.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _NeuralTForestPainter oldDelegate) => true;
}

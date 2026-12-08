import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../models/telemetry_models.dart';
import '../../theme/app_theme.dart';
import 'twin_math.dart';
import 'twin_scene.dart';

class _RenderFace {
  final TwinFace face;
  final double depth;
  final double shade;
  _RenderFace(this.face, this.depth, this.shade);
}

class TwinPainter extends CustomPainter {
  final TwinCamera camera;
  final TwinSceneData scene;
  final TelemetryRecord? record;
  final bool hasFault;
  final String? selectedNodeId;
  final String? hoveredNodeId;
  final double t;

  static final Vec3 _lightDir = const Vec3(0.35, 0.85, 0.4).normalized();

  TwinPainter({
    required this.camera,
    required this.scene,
    required this.record,
    required this.hasFault,
    required this.selectedNodeId,
    required this.hoveredNodeId,
    required this.t,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final proj = TwinProjector(camera, size);
    final gbiStatus = hasFault ? 'BREACH' : (record?.gbiStatus ?? 'OPTIMAL');
    final statusCol = AppColors.statusColor(gbiStatus);
    final beta = record?.vfdModulationBeta ?? 0.52;

    // 1. Collect & sort faces far -> near
    final renderFaces = <_RenderFace>[];
    for (final box in scene.boxes) {
      for (final face in facesOf(box)) {
        final rotNormal = proj.rotate(face.normal);
        if (box.opacity >= 1.0 && rotNormal.z < 0) {
          continue;
        }
        final avgDepth = face.corners.fold<double>(
              0.0,
              (sum, c) => sum + proj.depth(c),
            ) /
            4.0;
        final depthBias = box.opacity < 1.0 ? -1000.0 : 0.0;
        final shade =
            0.62 + 0.38 * math.max(0.0, rotNormal.normalized().dot(_lightDir));
        renderFaces.add(_RenderFace(face, avgDepth + depthBias, shade));
      }
    }
    renderFaces.sort((a, b) => a.depth.compareTo(b.depth));

    final edgePaint = Paint()
      ..color = Colors.black.withAlpha(25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final mullionPaint = Paint()
      ..color = Colors.white.withAlpha(110)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final rf in renderFaces) {
      final box = rf.face.box;
      final pts = rf.face.corners.map(proj.project).toList();
      final path = Path()
        ..moveTo(pts[0].dx, pts[0].dy)
        ..lineTo(pts[1].dx, pts[1].dy)
        ..lineTo(pts[2].dx, pts[2].dy)
        ..lineTo(pts[3].dx, pts[3].dy)
        ..close();

      final shaded = Color.lerp(Colors.black, box.color, rf.shade) ?? box.color;
      final fillPaint = Paint()
        ..color = shaded.withValues(alpha: box.opacity)
        ..style = PaintingStyle.fill;

      canvas.drawPath(path, fillPaint);

      if ((box.id.startsWith('glass_') || box.id == 'lobby_glass') &&
          rf.face.normal.y == 0) {
        _drawMullions(canvas, proj, box, rf.face.normal, mullionPaint);
      }

      canvas.drawPath(path, edgePaint);
    }

    // 2. Level 4 Zone 01 highlight overlay
    final zoneAlpha = hasFault
        ? (0.15 + 0.35 * (0.5 + 0.5 * math.sin(t * 2 * math.pi)))
        : 0.22;
    final zoneFill = Paint()
      ..color = statusCol.withValues(alpha: zoneAlpha)
      ..style = PaintingStyle.fill;
    final zoneStroke = Paint()
      ..color = statusCol
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    for (final face in facesOf(scene.highlightZone)) {
      if (proj.rotate(face.normal).z < 0) continue;
      final pts = face.corners.map(proj.project).toList();
      final path = Path()
        ..moveTo(pts[0].dx, pts[0].dy)
        ..lineTo(pts[1].dx, pts[1].dy)
        ..lineTo(pts[2].dx, pts[2].dy)
        ..lineTo(pts[3].dx, pts[3].dy)
        ..close();
      canvas.drawPath(path, zoneFill);
      canvas.drawPath(path, zoneStroke);
    }

    // 3. Airflow streamlines (fresh-air intake at L4 & cooling-tower exhaust)
    final flowColor = hasFault ? AppColors.breach : AppColors.primary;
    final flowPaint = Paint()
      ..color = flowColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 + 3.0 * beta
      ..strokeCap = StrokeCap.round;

    _drawDashed3DLine(
      canvas,
      proj,
      const Vec3(-3.0, -3.45, 6.8),
      const Vec3(-3.0, -3.45, 4.15),
      flowPaint,
      t * 28.0,
    );
    _drawDashed3DLine(
      canvas,
      proj,
      const Vec3(-3.1, 5.65, -2.5),
      const Vec3(-3.1, 7.6, -2.5),
      flowPaint,
      t * 28.0,
    );
    _drawDashed3DLine(
      canvas,
      proj,
      const Vec3(-2.6, 5.65, -2.2),
      const Vec3(-2.6, 7.3, -2.2),
      flowPaint,
      t * 28.0,
    );

    // 4. Rooftop cooling-tower fan disc
    const fanCenter3D = Vec3(-3.1, 5.62, -2.5);
    final fanCenter2D = proj.project(fanCenter3D);
    final ringPath = Path();
    for (int i = 0; i < 16; i++) {
      final a = (i / 16.0) * 2 * math.pi;
      final pt = proj.project(
        fanCenter3D + Vec3(0.7 * math.cos(a), 0, 0.7 * math.sin(a)),
      );
      if (i == 0) {
        ringPath.moveTo(pt.dx, pt.dy);
      } else {
        ringPath.lineTo(pt.dx, pt.dy);
      }
    }
    ringPath.close();
    canvas.drawPath(ringPath, Paint()..color = AppColors.optimalBg);
    canvas.drawPath(
      ringPath,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final bladePaint = Paint()
      ..color = hasFault ? AppColors.breach : AppColors.primary
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final baseAngle = t * 2 * math.pi * (1.0 + 4.0 * beta);
    for (int i = 0; i < 4; i++) {
      final theta = baseAngle + i * (math.pi / 2);
      final tip = proj.project(
        fanCenter3D + Vec3(0.6 * math.cos(theta), 0, 0.6 * math.sin(theta)),
      );
      canvas.drawLine(fanCenter2D, tip, bladePaint);
    }

    // 5. Recognizable physical item shapes at each node (depth-sorted)
    final sortedNodes = List<TwinNode>.from(scene.nodes)
      ..sort((a, b) => proj.depth(a.anchor).compareTo(proj.depth(b.anchor)));

    final zoomScale = camera.zoom.clamp(0.8, 1.45);
    final pulse = 0.5 + 0.5 * math.sin(t * 2 * math.pi);

    for (final node in sortedNodes) {
      final pos = proj.project(node.anchor);
      final isActive = node.id == hoveredNodeId || node.id == selectedNodeId;
      final isFaultNode =
          hasFault && (node.id == 'ahu' || node.id == 'iaq' || node.id == 'pzem');
      final itemScale = zoomScale * (isActive ? 1.22 : 1.0);

      _drawHardwareShape(
        canvas: canvas,
        id: node.id,
        center: pos,
        scale: itemScale,
        isActive: isActive,
        isFault: isFaultNode,
        pulse: pulse,
        beta: beta,
      );
    }
  }

  void _drawHardwareShape({
    required Canvas canvas,
    required String id,
    required Offset center,
    required double scale,
    required bool isActive,
    required bool isFault,
    required double pulse,
    required double beta,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);

    final accent = isFault ? AppColors.breach : AppColors.primary;

    // Active / Fault highlight halo behind the physical item shape
    if (isActive || isFault) {
      canvas.drawCircle(
        Offset.zero,
        17.0 + 2.5 * pulse,
        Paint()..color = accent.withValues(alpha: isActive ? 0.28 : 0.22),
      );
    }

    // Subtle ground/wall shadow for crisp contrast against glass facade
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(0, 1.5), width: 26, height: 22),
        const Radius.circular(5),
      ),
      Paint()..color = Colors.black.withAlpha(45),
    );

    switch (id) {
      case 'esp32':
        // ESP32 DevKit PCB + Silver RF Shield + Gold GPIO Pins + Wi-Fi Arcs
        final pcb = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 24, height: 18),
          const Radius.circular(3),
        );
        canvas.drawRRect(pcb, Paint()..color = const Color(0xFF1E293B));
        canvas.drawRRect(
          pcb,
          Paint()
            ..color = isActive ? accent : Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        // Silver WROOM RF shield
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: const Offset(-2, 0), width: 12, height: 11),
            const Radius.circular(1.5),
          ),
          Paint()..color = const Color(0xFFCBD5E1),
        );
        // Gold GPIO pin ticks top & bottom
        final pinPaint = Paint()
          ..color = const Color(0xFFFBBF24)
          ..strokeWidth = 1.5;
        for (double x = -8; x <= 8; x += 4) {
          canvas.drawLine(Offset(x, -9), Offset(x, -6.8), pinPaint);
          canvas.drawLine(Offset(x, 6.8), Offset(x, 9), pinPaint);
        }
        // Status LED + Wi-Fi wave on right
        canvas.drawCircle(
          const Offset(7.5, 0),
          2.0,
          Paint()..color = const Color(0xFF34D399),
        );
        break;

      case 'iaq':
        // Dual Pod: White Perforated DHT22 (left) + Silver Mesh MQ135 Gas Dome (right)
        final basePlate = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 28, height: 19),
          const Radius.circular(4),
        );
        canvas.drawRRect(basePlate, Paint()..color = const Color(0xFF0F172A));
        canvas.drawRRect(
          basePlate,
          Paint()
            ..color = isActive || isFault ? accent : Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        // DHT22 white slotted housing
        final dht = RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(-6.5, 0), width: 10, height: 13),
          const Radius.circular(2),
        );
        canvas.drawRRect(dht, Paint()..color = Colors.white);
        final slotPaint = Paint()
          ..color = const Color(0xFF64748B)
          ..strokeWidth = 1.0;
        for (double y = -3.5; y <= 3.5; y += 3.5) {
          canvas.drawLine(Offset(-9, y), Offset(-4, y), slotPaint);
        }
        // MQ135 cylindrical metallic gas mesh dome
        canvas.drawCircle(
          const Offset(6.5, 0),
          5.8,
          Paint()..color = const Color(0xFF94A3B8),
        );
        canvas.drawCircle(
          const Offset(6.5, 0),
          3.8,
          Paint()..color = const Color(0xFF475569),
        );
        break;

      case 'pir':
        // HC-SR501 PIR Sensor: Teal PCB Square + White Faceted Fresnel Dome + Motion Arc
        final pirBase = RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(0, 1), width: 22, height: 18),
          const Radius.circular(4),
        );
        canvas.drawRRect(pirBase, Paint()..color = AppColors.teal);
        canvas.drawRRect(
          pirBase,
          Paint()
            ..color = isActive ? accent : Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        // White Fresnel dome
        canvas.drawCircle(const Offset(0, 1), 6.5, Paint()..color = Colors.white);
        canvas.drawCircle(
          const Offset(0, 1),
          3.5,
          Paint()
            ..color = const Color(0xFFCBD5E1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
        // Motion wave arc above dome
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(0, 1), radius: 11.5),
          -2.3,
          1.5,
          false,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round,
        );
        break;

      case 'pzem':
        // PZEM-004T Blue Module + LCD Window + Black/Amber Split-Core CT Clamp Ring
        final meter = RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(-4, 0), width: 17, height: 20),
          const Radius.circular(3),
        );
        canvas.drawRRect(meter, Paint()..color = AppColors.pzemBlue);
        canvas.drawRRect(
          meter,
          Paint()
            ..color = isActive || isFault ? accent : Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        // Glowing LCD screen
        canvas.drawRect(
          Rect.fromCenter(center: const Offset(-4, -3), width: 11, height: 6),
          Paint()..color = const Color(0xFFBAE6FD),
        );
        // Split-core CT clamp ring on the right
        canvas.drawCircle(
          const Offset(9, 1),
          5.5,
          Paint()
            ..color = const Color(0xFF1E293B)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0,
        );
        // Live AC wire passing through CT clamp
        canvas.drawLine(
          const Offset(9, -6),
          const Offset(9, 8),
          Paint()
            ..color = const Color(0xFFF59E0B)
            ..strokeWidth = 2.0,
        );
        break;

      case 'ahu':
        // Industrial AHU Handler Box: Blower Fan Section + Louvred Damper Section
        final ahuBox = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 30, height: 19),
          const Radius.circular(3.5),
        );
        canvas.drawRRect(ahuBox, Paint()..color = const Color(0xFF334155));
        canvas.drawRRect(
          ahuBox,
          Paint()
            ..color = isFault ? AppColors.breach : (isActive ? accent : Colors.white)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
        // Spinning fan wheel on left half
        const fc = Offset(-6.5, 0);
        canvas.drawCircle(fc, 6.2, Paint()..color = const Color(0xFF0F172A));
        final spin = t * 2 * math.pi * (1.0 + 3.0 * beta);
        final fanPaint = Paint()
          ..color = isFault ? AppColors.breach : const Color(0xFF34D399)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        for (int i = 0; i < 4; i++) {
          final a = spin + i * (math.pi / 2);
          canvas.drawLine(
            fc,
            Offset(fc.dx + 4.8 * math.cos(a), fc.dy + 4.8 * math.sin(a)),
            fanPaint,
          );
        }
        // Coil/louvre lines on right half
        final slatPaint = Paint()
          ..color = const Color(0xFF94A3B8)
          ..strokeWidth = 1.4;
        for (double y = -5; y <= 5; y += 3.3) {
          canvas.drawLine(Offset(2, y), Offset(11.5, y), slatPaint);
        }
        break;

      case 'vfd':
        // VFD Inverter Panel: Dark Drive Enclosure + Green Frequency Screen + Dial
        final vfdBox = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 20, height: 24),
          const Radius.circular(3),
        );
        canvas.drawRRect(vfdBox, Paint()..color = AppColors.darkPanel);
        canvas.drawRRect(
          vfdBox,
          Paint()
            ..color = isActive ? accent : Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        // Green frequency display
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: const Offset(0, -5.5), width: 13, height: 6),
            const Radius.circular(1.5),
          ),
          Paint()..color = const Color(0xFF10B981),
        );
        // Run/Stop buttons & speed dial
        canvas.drawCircle(
          const Offset(-4, 3.5),
          2.2,
          Paint()..color = const Color(0xFF22C55E),
        );
        canvas.drawCircle(
          const Offset(4, 3.5),
          2.8,
          Paint()..color = const Color(0xFF94A3B8),
        );
        break;

      case 'duct':
        // Fresh-Air Intake Louvre Grille + Airflow Slats
        final vent = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 26, height: 18),
          const Radius.circular(3),
        );
        canvas.drawRRect(vent, Paint()..color = const Color(0xFF475569));
        canvas.drawRRect(
          vent,
          Paint()
            ..color = isActive ? accent : Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        final louvrePaint = Paint()
          ..color = const Color(0xFFE2E8F0)
          ..strokeWidth = 1.5;
        for (double y = -5; y <= 5; y += 3.3) {
          canvas.drawLine(Offset(-9.5, y), Offset(9.5, y), louvrePaint);
        }
        break;

      case 'building':
      default:
        // Architectural Tower Crest Emblem on Rooftop Crown
        final crest = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 24, height: 22),
          const Radius.circular(5),
        );
        canvas.drawRRect(crest, Paint()..color = AppColors.primary);
        canvas.drawRRect(
          crest,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = isActive ? 2.0 : 1.4,
        );
        // Mini twin-tower / high-rise glyph inside crest
        canvas.drawRect(
          const Rect.fromLTWH(-6, -6, 6, 12),
          Paint()..color = Colors.white,
        );
        canvas.drawRect(
          const Rect.fromLTWH(1.5, -2.5, 5, 8.5),
          Paint()..color = Colors.white.withAlpha(210),
        );
        break;
    }

    canvas.restore();
  }

  void _drawMullions(
    Canvas canvas,
    TwinProjector proj,
    TwinBox box,
    Vec3 normal,
    Paint paint,
  ) {
    const step = 0.8;
    if (normal.x.abs() > 0.5) {
      final x = normal.x > 0 ? box.max.x : box.min.x;
      for (double z = box.min.z + step; z < box.max.z - 0.1; z += step) {
        canvas.drawLine(
          proj.project(Vec3(x, box.min.y, z)),
          proj.project(Vec3(x, box.max.y, z)),
          paint,
        );
      }
    } else if (normal.z.abs() > 0.5) {
      final z = normal.z > 0 ? box.max.z : box.min.z;
      for (double x = box.min.x + step; x < box.max.x - 0.1; x += step) {
        canvas.drawLine(
          proj.project(Vec3(x, box.min.y, z)),
          proj.project(Vec3(x, box.max.y, z)),
          paint,
        );
      }
    }
  }

  void _drawDashed3DLine(
    Canvas canvas,
    TwinProjector proj,
    Vec3 start,
    Vec3 end,
    Paint paint,
    double phase,
  ) {
    final p0 = proj.project(start);
    final p1 = proj.project(end);
    final delta = p1 - p0;
    final totalLen = delta.distance;
    if (totalLen <= 0.5) return;
    final dir = delta / totalLen;

    const dash = 8.0;
    const gap = 6.0;
    const period = dash + gap;
    var dist = -(phase % period);

    while (dist < totalLen) {
      final segStart = math.max(0.0, dist);
      final segEnd = math.min(totalLen, dist + dash);
      if (segEnd > segStart) {
        canvas.drawLine(p0 + dir * segStart, p0 + dir * segEnd, paint);
      }
      dist += period;
    }
  }

  @override
  bool shouldRepaint(covariant TwinPainter oldDelegate) => true;
}

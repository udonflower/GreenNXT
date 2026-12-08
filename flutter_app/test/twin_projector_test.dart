import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:greennxt_app/widgets/twin3d/twin_math.dart';
import 'package:greennxt_app/widgets/twin3d/twin_scene.dart';

void main() {
  test('TwinProjector projects origin to (200, 224) on 400x400', () {
    final proj = TwinProjector(TwinCamera(), const Size(400, 400));
    final o = proj.project(const Vec3(0, 0, 0));
    expect(o.dx, closeTo(200.0, 0.01));
    expect(o.dy, closeTo(224.0, 0.01));
  });

  test('Increasing zoom moves projection of Vec3(5, 0, 0) farther from centre', () {
    const size = Size(400, 400);
    final p1 = TwinProjector(TwinCamera(zoom: 1.0), size).project(const Vec3(5, 0, 0));
    final p2 = TwinProjector(TwinCamera(zoom: 1.5), size).project(const Vec3(5, 0, 0));
    final center = TwinProjector(TwinCamera(zoom: 1.0), size).project(const Vec3(0, 0, 0));

    expect((p2 - center).distance, greaterThan((p1 - center).distance));
  });

  test('buildScene contains all expected sensor and asset node ids', () {
    final scene = buildScene(gbiStatus: 'OPTIMAL');
    final ids = scene.nodes.map((n) => n.id).toSet();
    expect(
      ids,
      containsAll({'building', 'ahu', 'vfd', 'pzem', 'esp32', 'duct', 'iaq', 'pir'}),
    );
  });

  test('buildScene includes 10 tower glass levels, podium roof, and level4_zone highlight', () {
    final scene = buildScene(gbiStatus: 'OPTIMAL');
    final boxIds = scene.boxes.map((b) => b.id).toSet();
    for (int n = 4; n <= 13; n++) {
      expect(boxIds, contains('glass_L$n'));
    }
    expect(boxIds, contains('podium_roof'));
    expect(scene.highlightZone.id, equals('level4_zone'));
  });
}

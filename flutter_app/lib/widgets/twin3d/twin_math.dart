import 'dart:math' as math;
import 'dart:ui';

class Vec3 {
  final double x;
  final double y;
  final double z;

  const Vec3(this.x, this.y, this.z);

  Vec3 operator +(Vec3 other) => Vec3(x + other.x, y + other.y, z + other.z);
  Vec3 operator -(Vec3 other) => Vec3(x - other.x, y - other.y, z - other.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);

  double dot(Vec3 other) => x * other.x + y * other.y + z * other.z;

  Vec3 normalized() {
    final len = math.sqrt(x * x + y * y + z * z);
    if (len == 0) return const Vec3(0, 0, 0);
    return Vec3(x / len, y / len, z / len);
  }
}

class TwinCamera {
  double yaw;
  double pitch;
  double zoom;

  TwinCamera({
    this.yaw = -0.65,
    this.pitch = 0.32,
    this.zoom = 1.2,
  });

  TwinCamera copy() => TwinCamera(yaw: yaw, pitch: pitch, zoom: zoom);
}

class TwinProjector {
  final TwinCamera cam;
  final Size size;

  late final double _cosY;
  late final double _sinY;
  late final double _cosX;
  late final double _sinX;
  late final double _scale;

  TwinProjector(this.cam, this.size) {
    _cosY = math.cos(cam.yaw);
    _sinY = math.sin(cam.yaw);
    _cosX = math.cos(cam.pitch);
    _sinX = math.sin(cam.pitch);
    _scale = (size.shortestSide / 26.0) * cam.zoom;
  }

  /// Rotates around Y by yaw, then around X by pitch.
  Vec3 rotate(Vec3 p) {
    final x1 = p.x * _cosY + p.z * _sinY;
    final z1 = -p.x * _sinY + p.z * _cosY;
    final y2 = p.y * _cosX - z1 * _sinX;
    final z2 = p.y * _sinX + z1 * _cosX;
    return Vec3(x1, y2, z2);
  }

  Offset project(Vec3 p) {
    final r = rotate(p);
    const d = 45.0;
    final denom = (d - r.z).clamp(1.0, 200.0);
    final k = d / denom;
    return Offset(
      size.width / 2.0 + r.x * _scale * k,
      size.height * 0.56 - r.y * _scale * k,
    );
  }

  double depth(Vec3 p) => rotate(p).z;
}

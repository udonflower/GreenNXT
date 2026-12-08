import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'twin_math.dart';

class TwinBox {
  final String id;
  final Vec3 min;
  final Vec3 max;
  final Color color;
  final double opacity;

  const TwinBox({
    required this.id,
    required this.min,
    required this.max,
    required this.color,
    this.opacity = 1.0,
  });
}

class TwinFace {
  final TwinBox box;
  final List<Vec3> corners;
  final Vec3 normal;

  const TwinFace({
    required this.box,
    required this.corners,
    required this.normal,
  });

  Vec3 get center => Vec3(
        (corners[0].x + corners[1].x + corners[2].x + corners[3].x) / 4.0,
        (corners[0].y + corners[1].y + corners[2].y + corners[3].y) / 4.0,
        (corners[0].z + corners[1].z + corners[2].z + corners[3].z) / 4.0,
      );
}

List<TwinFace> facesOf(TwinBox b) {
  final x0 = b.min.x, y0 = b.min.y, z0 = b.min.z;
  final x1 = b.max.x, y1 = b.max.y, z1 = b.max.z;

  return [
    // +Y top
    TwinFace(
      box: b,
      corners: [
        Vec3(x0, y1, z0),
        Vec3(x1, y1, z0),
        Vec3(x1, y1, z1),
        Vec3(x0, y1, z1),
      ],
      normal: const Vec3(0, 1, 0),
    ),
    // -Y bottom
    TwinFace(
      box: b,
      corners: [
        Vec3(x0, y0, z1),
        Vec3(x1, y0, z1),
        Vec3(x1, y0, z0),
        Vec3(x0, y0, z0),
      ],
      normal: const Vec3(0, -1, 0),
    ),
    // +X right
    TwinFace(
      box: b,
      corners: [
        Vec3(x1, y0, z0),
        Vec3(x1, y1, z0),
        Vec3(x1, y1, z1),
        Vec3(x1, y0, z1),
      ],
      normal: const Vec3(1, 0, 0),
    ),
    // -X left
    TwinFace(
      box: b,
      corners: [
        Vec3(x0, y0, z1),
        Vec3(x0, y1, z1),
        Vec3(x0, y1, z0),
        Vec3(x0, y0, z0),
      ],
      normal: const Vec3(-1, 0, 0),
    ),
    // +Z front
    TwinFace(
      box: b,
      corners: [
        Vec3(x0, y0, z1),
        Vec3(x1, y0, z1),
        Vec3(x1, y1, z1),
        Vec3(x0, y1, z1),
      ],
      normal: const Vec3(0, 0, 1),
    ),
    // -Z back
    TwinFace(
      box: b,
      corners: [
        Vec3(x1, y0, z0),
        Vec3(x0, y0, z0),
        Vec3(x0, y1, z0),
        Vec3(x1, y1, z0),
      ],
      normal: const Vec3(0, 0, -1),
    ),
  ];
}

class TwinNode {
  final String id;
  final String title;
  final String description;
  final String pinLabel;
  final Vec3 anchor;
  final double chipLift;

  const TwinNode({
    required this.id,
    required this.title,
    required this.description,
    required this.pinLabel,
    required this.anchor,
    this.chipLift = 0.9,
  });
}

class TwinSceneData {
  final List<TwinBox> boxes;
  final List<TwinNode> nodes;
  final TwinBox highlightZone;

  const TwinSceneData({
    required this.boxes,
    required this.nodes,
    required this.highlightZone,
  });
}

TwinSceneData buildScene({required String gbiStatus}) {
  const double storeyH = 0.85;
  const double groundY = -6.5;

  final boxes = <TwinBox>[
    // Site & Road & Trees (non-overlapping)
    const TwinBox(
      id: 'site',
      min: Vec3(-9.5, -6.8, -8),
      max: Vec3(9.5, -6.5, 8),
      color: Color(0xFFE2E8F0),
    ),
    const TwinBox(
      id: 'road',
      min: Vec3(-9.5, -6.5, 6.9),
      max: Vec3(9.5, -6.48, 8),
      color: Color(0xFF94A3B8),
    ),
    const TwinBox(
      id: 'tree_fl',
      min: Vec3(-9.05, -6.5, 6.0),
      max: Vec3(-8.15, -5.6, 6.9),
      color: Color(0xFF4ADE80),
    ),
    const TwinBox(
      id: 'tree_fr',
      min: Vec3(8.15, -6.5, 6.0),
      max: Vec3(9.05, -5.6, 6.9),
      color: Color(0xFF4ADE80),
    ),
    const TwinBox(
      id: 'tree_bl',
      min: Vec3(-9.05, -6.5, -7.35),
      max: Vec3(-8.15, -5.6, -6.45),
      color: Color(0xFF4ADE80),
    ),
    const TwinBox(
      id: 'tree_br',
      min: Vec3(8.15, -6.5, -7.35),
      max: Vec3(9.05, -5.6, -6.45),
      color: Color(0xFF4ADE80),
    ),

    // Podium (Levels 1–3: Lobby + 2 Carpark Levels)
    const TwinBox(
      id: 'podium_base',
      min: Vec3(-8, -6.5, -6),
      max: Vec3(8, -6.35, 6),
      color: Color(0xFFD6DCE4),
    ),
    const TwinBox(
      id: 'lobby_glass',
      min: Vec3(-7.8, -6.35, -5.8),
      max: Vec3(7.8, -5.65, 5.8),
      color: Color(0xFF7FB3C8),
    ),
    const TwinBox(
      id: 'podium_l2_parapet',
      min: Vec3(-8, -5.65, -6),
      max: Vec3(8, -5.3, 6),
      color: Color(0xFFD6DCE4),
    ),
    const TwinBox(
      id: 'podium_l2_open',
      min: Vec3(-7.85, -5.3, -5.85),
      max: Vec3(7.85, -4.8, 5.85),
      color: Color(0xFF64748B),
    ),
    const TwinBox(
      id: 'podium_l3_parapet',
      min: Vec3(-8, -4.8, -6),
      max: Vec3(8, -4.45, 6),
      color: Color(0xFFD6DCE4),
    ),
    const TwinBox(
      id: 'podium_l3_open',
      min: Vec3(-7.85, -4.45, -5.85),
      max: Vec3(7.85, -4.1, 5.85),
      color: Color(0xFF64748B),
    ),
    const TwinBox(
      id: 'podium_roof',
      min: Vec3(-8, -4.1, -6),
      max: Vec3(8, -3.95, 6),
      color: Color(0xFFE2E8F0),
    ),
    const TwinBox(
      id: 'canopy',
      min: Vec3(-2.5, -5.75, 6),
      max: Vec3(2.5, -5.6, 7.6),
      color: Color(0xFFFFFFFF),
    ),
  ];

  // Tower (Levels 4–13)
  for (int n = 4; n <= 13; n++) {
    final y0 = groundY + (n - 1) * storeyH;
    boxes.add(
      TwinBox(
        id: 'band_L$n',
        min: Vec3(-5.1, y0, -4.1),
        max: Vec3(5.1, y0 + 0.15, 4.1),
        color: const Color(0xFFF1F5F9),
      ),
    );
    boxes.add(
      TwinBox(
        id: 'glass_L$n',
        min: Vec3(-5, y0 + 0.15, -4),
        max: Vec3(5, y0 + storeyH, 4),
        color: const Color(0xFF7FB3C8),
      ),
    );
  }

  // Roof & Mechanical Core
  boxes.addAll(const [
    TwinBox(
      id: 'roof_slab',
      min: Vec3(-5.1, 4.55, -4.1),
      max: Vec3(5.1, 4.75, 4.1),
      color: Color(0xFFE2E8F0),
    ),
    TwinBox(
      id: 'lift_crown',
      min: Vec3(-1.6, 4.75, -1.6),
      max: Vec3(1.6, 6.0, 1.6),
      color: Color(0xFFCBD5E1),
    ),
    TwinBox(
      id: 'cooling_tower',
      min: Vec3(-4, 4.75, -3.4),
      max: Vec3(-2.2, 5.6, -1.6),
      color: Color(0xFF94A3B8),
    ),
    TwinBox(
      id: 'rooftop_chiller',
      min: Vec3(2.2, 4.75, -3.4),
      max: Vec3(4.4, 5.4, -1.2),
      color: Color(0xFF64748B),
    ),

    // Exterior Equipment (+X east & +Z front faces)
    TwinBox(
      id: 'ahu_louvre',
      min: Vec3(5.0, -3.75, -3.2),
      max: Vec3(5.12, -3.15, -1.6),
      color: Color(0xFF475569),
    ),
    TwinBox(
      id: 'vfd_panel',
      min: Vec3(5.0, -3.75, -0.6),
      max: Vec3(5.12, -3.2, 0.4),
      color: AppColors.darkPanel,
    ),
    TwinBox(
      id: 'fresh_air_louvre',
      min: Vec3(-3.8, -3.75, 4.0),
      max: Vec3(-2.2, -3.15, 4.12),
      color: Color(0xFF475569),
    ),
    TwinBox(
      id: 'iaq_pod',
      min: Vec3(0.5, -3.6, 4.0),
      max: Vec3(1.1, -3.3, 4.08),
      color: Color(0xFFFFFFFF),
    ),
    TwinBox(
      id: 'pir_sensor',
      min: Vec3(3.3, -3.25, 4.0),
      max: Vec3(3.8, -3.12, 4.1),
      color: AppColors.teal,
    ),
    TwinBox(
      id: 'pzem_db',
      min: Vec3(7.8, -6.2, -2.6),
      max: Vec3(7.92, -5.75, -1.8),
      color: AppColors.pzemBlue,
    ),
    TwinBox(
      id: 'esp32_box',
      min: Vec3(7.8, -6.2, 1.6),
      max: Vec3(7.92, -5.8, 2.4),
      color: AppColors.primary,
    ),
  ]);

  final highlightZone = TwinBox(
    id: 'level4_zone',
    min: const Vec3(-5.1, -3.95, -4.1),
    max: const Vec3(5.1, -3.1, 4.1),
    color: AppColors.statusColor(gbiStatus),
  );

  const nodes = <TwinNode>[
    TwinNode(
      id: 'building',
      title: 'Bangunan Setia 1',
      description:
          '13-storey corporate office tower at Lorong Dungun, Damansara Heights (PHNB/PNB). ~298k sq ft GFA, ~14k sq ft floor plates, refurbished 2020. GreenNXT testbed: Level 4 Zone 01.',
      pinLabel: 'PHNB / PNB',
      anchor: Vec3(0, 6.0, 0),
      chipLift: 0.6,
    ),
    TwinNode(
      id: 'ahu',
      title: 'Level 4 AHU Plant Room',
      description:
          'Level 4 louvred AHU plant room supplying conditioned air; monitored for EVT-01 (3h saturation / belt slip / coil fouling).',
      pinLabel: 'Asset BS1-L4-AHU',
      anchor: Vec3(5.15, -3.45, -2.4),
      chipLift: 0.9,
    ),
    TwinNode(
      id: 'vfd',
      title: 'VFD Supervisory Panel',
      description:
          'Modulates fan speed continuously (20%–85% β) using the Random Forest cooling load prediction.',
      pinLabel: 'GPIO 26 PWM',
      anchor: Vec3(5.15, -3.45, -0.1),
      chipLift: 1.8,
    ),
    TwinNode(
      id: 'duct',
      title: 'Fresh-Air Intake & Damper',
      description:
          'Fresh-air intake louvre delivering outdoor air into Level 4 Zone 01; linked to EVT-02 IAQ damper checks.',
      pinLabel: 'ASHRAE 62.1',
      anchor: Vec3(-3.0, -3.45, 4.15),
      chipLift: 0.9,
    ),
    TwinNode(
      id: 'iaq',
      title: 'DHT22 + MQ135 Sensor Pod',
      description:
          'Tracks GBI EQ3 Thermal Comfort (23–25°C, 50–60% RH) and EQ1 IAQ (< 1000 ppm CO₂).',
      pinLabel: 'GPIO 32 & 33',
      anchor: Vec3(0.8, -3.45, 4.1),
      chipLift: 1.8,
    ),
    TwinNode(
      id: 'pir',
      title: 'PIR Occupancy Sensor',
      description:
          'Detects real-time zone occupancy (0/1) to pre-ventilate ahead of CO₂ accumulation.',
      pinLabel: 'GPIO 25',
      anchor: Vec3(3.55, -3.2, 4.1),
      chipLift: 0.9,
    ),
    TwinNode(
      id: 'pzem',
      title: 'PZEM-004T Energy Meter',
      description:
          'Sub-meters 240V AC active power (kW) for GBI EE1/EE2 verification and EVT-04 current surge.',
      pinLabel: 'UART2',
      anchor: Vec3(7.95, -6.0, -2.2),
      chipLift: 0.9,
    ),
    TwinNode(
      id: 'esp32',
      title: 'ESP32 Edge Gateway',
      description:
          'Dual-core microcontroller publishing serialized JSON telemetry over MQTT/TLS Port 8883.',
      pinLabel: 'MQTT/TLS 8883',
      anchor: Vec3(7.95, -6.0, 2.0),
      chipLift: 1.6,
    ),
  ];

  return TwinSceneData(
    boxes: boxes,
    nodes: nodes,
    highlightZone: highlightZone,
  );
}

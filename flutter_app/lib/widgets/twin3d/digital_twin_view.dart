import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../models/telemetry_models.dart';
import '../../theme/app_theme.dart';
import 'twin_math.dart';
import 'twin_painter.dart';
import 'twin_scene.dart';

class DigitalTwinView extends StatefulWidget {
  final TelemetryRecord? record;
  final bool hasFault;
  final ValueChanged<TwinNode?>? onNodeTap;
  final String? selectedNodeId;
  final bool animate;

  const DigitalTwinView({
    super.key,
    required this.record,
    required this.hasFault,
    this.onNodeTap,
    this.selectedNodeId,
    this.animate = true,
  });

  @override
  State<DigitalTwinView> createState() => _DigitalTwinViewState();
}

class _DigitalTwinViewState extends State<DigitalTwinView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  TwinCamera _cam = TwinCamera();
  double _baseZoom = 1.0;
  bool _autoRotate = false;
  String? _hoveredNodeId;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _controller.addListener(_onTick);
    if (widget.animate) {
      _controller.repeat();
    }
  }

  void _onTick() {
    if (_autoRotate) {
      _cam.yaw += 0.004;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  TwinNode? _hitTestNode(TwinSceneData scene, Size size, Offset localPos, double radius) {
    final proj = TwinProjector(_cam, size);
    TwinNode? best;
    double bestDist = radius;
    for (final node in scene.nodes) {
      final p = proj.project(node.anchor);
      final dist = (p - localPos).distance;
      if (dist <= bestDist) {
        bestDist = dist;
        best = node;
      }
    }
    return best;
  }

  String _liveReadingFor(TwinNode node) {
    final r = widget.record;
    switch (node.id) {
      case 'building':
        return '13 Storeys • Testbed: Level 4 Zone 01';
      case 'ahu':
        return widget.hasFault
            ? '⚠ Fault Breach Active (EVT-01 / EVT-03)'
            : 'Supplying Conditioned Air • Optimal';
      case 'vfd':
        final pct = ((r?.vfdModulationBeta ?? 0.52) * 100).toStringAsFixed(1);
        return 'AI Modulation β = $pct%';
      case 'duct':
        return 'Outdoor Fresh-Air Intake Active';
      case 'iaq':
        if (r == null) return 'Awaiting DHT22 / MQ135 telemetry';
        return '${r.temperature.toStringAsFixed(1)} °C • ${r.humidity.toStringAsFixed(1)}% RH • ${r.co2Level.toStringAsFixed(0)} ppm';
      case 'pir':
        if (r == null) return 'Occupancy Sensor Ready';
        return r.occupancy == 1 ? 'Zone Occupied (1)' : 'Zone Vacant (0)';
      case 'pzem':
        if (r == null) return '240V AC Sub-Meter Ready';
        return 'Active Power: ${r.optimizedPowerKw.toStringAsFixed(2)} kW';
      case 'esp32':
        return 'Streaming JSON Telemetry';
      default:
        return node.pinLabel;
    }
  }

  @override
  Widget build(BuildContext context) {
    final gbiStatus =
        widget.hasFault ? 'BREACH' : (widget.record?.gbiStatus ?? 'OPTIMAL');
    final scene = buildScene(gbiStatus: gbiStatus);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final proj = TwinProjector(_cam, size);

        final activeId = _hoveredNodeId ?? widget.selectedNodeId;
        TwinNode? activeNode;
        if (activeId != null) {
          for (final n in scene.nodes) {
            if (n.id == activeId) {
              activeNode = n;
              break;
            }
          }
        }

        Offset? popupAnchor;
        if (activeNode != null) {
          popupAnchor = proj.project(activeNode.anchor);
        }

        return Stack(
          children: [
            MouseRegion(
              cursor: _hoveredNodeId != null
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.grab,
              onHover: (event) {
                final hitRadius = 24.0 * _cam.zoom.clamp(0.8, 1.5);
                final hit =
                    _hitTestNode(scene, size, event.localPosition, hitRadius);
                if (hit?.id != _hoveredNodeId) {
                  setState(() => _hoveredNodeId = hit?.id);
                }
              },
              onExit: (_) {
                if (_hoveredNodeId != null) {
                  setState(() => _hoveredNodeId = null);
                }
              },
              child: Listener(
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    setState(() {
                      final factor = event.scrollDelta.dy > 0 ? 0.92 : 1.08;
                      _cam.zoom = (_cam.zoom * factor).clamp(0.6, 2.4);
                    });
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: (_) {
                    _baseZoom = _cam.zoom;
                  },
                  onScaleUpdate: (details) {
                    setState(() {
                      _cam.yaw += details.focalPointDelta.dx * 0.01;
                      _cam.pitch =
                          (_cam.pitch + details.focalPointDelta.dy * 0.006)
                              .clamp(0.12, 1.25);
                      if (details.pointerCount > 1) {
                        _cam.zoom = (_baseZoom * details.scale).clamp(0.6, 2.4);
                      }
                    });
                  },
                  onTapUp: (details) {
                    if (widget.onNodeTap == null) return;
                    final hitRadius = 26.0 * _cam.zoom.clamp(0.8, 1.5);
                    final hit =
                        _hitTestNode(scene, size, details.localPosition, hitRadius);
                    widget.onNodeTap!(hit);
                  },
                  child: SizedBox.expand(
                    child: CustomPaint(
                      painter: TwinPainter(
                        camera: _cam,
                        scene: scene,
                        record: widget.record,
                        hasFault: widget.hasFault,
                        selectedNodeId: widget.selectedNodeId,
                        hoveredNodeId: _hoveredNodeId,
                        t: _controller.value,
                        repaint: _controller,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Floating Hover / Selection Pop-up Card
            if (activeNode != null && popupAnchor != null)
              Builder(
                builder: (context) {
                  const cardWidth = 230.0;
                  const cardHeight = 76.0;
                  final left = (popupAnchor!.dx - cardWidth / 2.0)
                      .clamp(10.0, (size.width - cardWidth - 10.0).clamp(10.0, double.infinity));
                  final preferAbove = popupAnchor.dy - cardHeight - 16.0;
                  final top = preferAbove >= 10.0
                      ? preferAbove
                      : (popupAnchor.dy + 16.0)
                          .clamp(10.0, (size.height - cardHeight - 10.0).clamp(10.0, double.infinity));

                  final isFaultNode = widget.hasFault &&
                      (activeNode!.id == 'ahu' ||
                          activeNode.id == 'iaq' ||
                          activeNode.id == 'pzem');
                  final accent =
                      isFaultNode ? AppColors.breach : AppColors.primary;

                  return Positioned(
                    left: left,
                    top: top,
                    width: cardWidth,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.ink.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: accent, width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(45),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    activeNode!.title,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _liveReadingFor(activeNode),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isFaultNode
                                    ? const Color(0xFFFCA5A5)
                                    : const Color(0xFF34D399),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              activeNode.pinLabel,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

            Positioned(
              top: 10,
              right: 10,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Reset View',
                    icon: const Icon(Icons.center_focus_strong, size: 18),
                    onPressed: () {
                      setState(() {
                        _cam = TwinCamera();
                      });
                    },
                  ),
                  const SizedBox(height: 4),
                  IconButton.filledTonal(
                    tooltip: 'Auto-rotate',
                    isSelected: _autoRotate,
                    icon: const Icon(Icons.threesixty, size: 18),
                    onPressed: () {
                      setState(() {
                        _autoRotate = !_autoRotate;
                      });
                    },
                  ),
                  const SizedBox(height: 4),
                  IconButton.filledTonal(
                    tooltip: 'Zoom in',
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: () {
                      setState(() {
                        _cam.zoom = (_cam.zoom * 1.15).clamp(0.6, 2.4);
                      });
                    },
                  ),
                  const SizedBox(height: 4),
                  IconButton.filledTonal(
                    tooltip: 'Zoom out',
                    icon: const Icon(Icons.remove, size: 18),
                    onPressed: () {
                      setState(() {
                        _cam.zoom = (_cam.zoom * 0.85).clamp(0.6, 2.4);
                      });
                    },
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/features/room_sweep/data/room_sweep_service.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';

/// Motion-tracked 12-sector viewing sphere sweep using `sensors_plus`.
class RoomSweepScreen extends StatefulWidget {
  const RoomSweepScreen({super.key});

  @override
  State<RoomSweepScreen> createState() => _RoomSweepScreenState();
}

class _RoomSweepScreenState extends State<RoomSweepScreen> {
  final RoomSweepTracker _tracker = RoomSweepTracker();
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<MagnetometerEvent>? _magSub;

  DateTime? _lastGyroTime;
  double? _accelY;
  double? _accelZ;
  double? _magHeading;
  bool _gyroAvailable = false;
  bool _magAvailable = false;

  @override
  void initState() {
    super.initState();
    _startSensors();
  }

  void _startSensors() {
    try {
      _accelSub = accelerometerEventStream().listen(
        (e) {
          _accelY = e.y;
          _accelZ = e.z;
        },
        onError: (_) {},
      );
    } catch (_) {}

    try {
      _magSub = magnetometerEventStream().listen(
        (e) {
          _magAvailable = true;
          _magHeading = (math.atan2(e.y, e.x) * 180.0 / math.pi + 360.0) % 360.0;
        },
        onError: (_) {},
      );
    } catch (_) {}

    try {
      _gyroSub = gyroscopeEventStream().listen(
        (e) {
          final now = DateTime.now();
          final dt = _lastGyroTime == null
              ? 0.02
              : now.difference(_lastGyroTime!).inMicroseconds / 1e6;
          _lastGyroTime = now;
          _gyroAvailable = true;
          _tracker.updateMotion(
            gyroZRadPerSec: e.y.abs() > e.z.abs() ? e.y : e.z,
            dtSeconds: dt,
            accelY: _accelY,
            accelZ: _accelZ,
          );
          if (mounted) setState(() {});
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _gyroSub?.cancel();
    _accelSub?.cancel();
    _magSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final currentSector = _tracker.sectors[_tracker.currentSectorIndex];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Guided Room Sweep'),
        actions: [
          IconButton(
            tooltip: 'Reset Sweep',
            onPressed: () {
              setState(() => _tracker.reset());
            },
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CyberCard(
              gradient: SpySenseColors.heroGradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusPill(
                        label:
                            'Coverage: ${_tracker.coveragePercent.toStringAsFixed(0)}% (${_tracker.completedCount}/12)',
                        color: SpySenseColors.statusSuccess,
                      ),
                      const Spacer(),
                      StatusPill(
                        label: _gyroAvailable ? 'Gyro Active' : 'Waiting for Gyro',
                        color: _gyroAvailable
                            ? SpySenseColors.cyanHighlight
                            : SpySenseColors.statusWarning,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: SizedBox(
                      width: 240,
                      height: 240,
                      child: CustomPaint(
                        painter: _SectorSpherePainter(
                          sectors: _tracker.sectors,
                          currentSectorIndex: _tracker.currentSectorIndex,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Current Sector: ${currentSector.label}',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _tracker.nextIncompleteGuidance,
                    style: textTheme.bodyMedium?.copyWith(
                      color: SpySenseColors.cyanHighlight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Relative Yaw: ${_tracker.yawDeg.toStringAsFixed(0)}° • '
                    'Pitch: ${_tracker.pitchDeg.toStringAsFixed(0)}°'
                    '${_magAvailable && _magHeading != null ? " • Mag: ${_magHeading!.toStringAsFixed(0)}°" : ""}',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        setState(() {
                          _tracker.addCandidateMarkerInCurrentSector();
                        });
                      },
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: const Text('Mark Candidate in Current Sector'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            CyberCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Viewing Sphere Sectors', style: textTheme.titleMedium),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in _tracker.sectors)
                        Chip(
                          avatar: Icon(
                            s.completed
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked,
                            size: 16,
                            color: s.completed
                                ? SpySenseColors.statusSuccess
                                : SpySenseColors.textMuted,
                          ),
                          label: Text(
                            s.candidateMarkerCount > 0
                                ? '${s.label} (${s.candidateMarkerCount}★)'
                                : s.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Limitation: Smartphone inertial sensors drift over time and track directional sweep coverage only—never exact room coordinates or distance.',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectorSpherePainter extends CustomPainter {
  _SectorSpherePainter({
    required this.sectors,
    required this.currentSectorIndex,
  });

  final List<SweepSector> sectors;
  final int currentSectorIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width * 0.46;
    final innerR = size.width * 0.24;

    for (final s in sectors) {
      final startAngle = (-math.pi / 2) + (s.azimuthIndex * (math.pi / 3));
      const sweepAngle = math.pi / 3 - 0.05;
      final rOuter = s.elevationIndex == 0 ? innerR : outerR;
      final rInner = s.elevationIndex == 0 ? 18.0 : innerR + 4.0;

      final isCurrent = s.index == currentSectorIndex;
      final fillColor = isCurrent
          ? SpySenseColors.cyanHighlight.withValues(alpha: 0.45)
          : (s.completed
              ? SpySenseColors.statusSuccess.withValues(alpha: 0.35)
              : SpySenseColors.cardElevated);

      final path = Path()
        ..addArc(Rect.fromCircle(center: center, radius: rOuter), startAngle, sweepAngle)
        ..arcTo(
          Rect.fromCircle(center: center, radius: rInner),
          startAngle + sweepAngle,
          -sweepAngle,
          false,
        )
        ..close();

      canvas.drawPath(path, Paint()..color = fillColor);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isCurrent ? 2.0 : 1.0
          ..color = isCurrent
              ? SpySenseColors.cyanHighlight
              : SpySenseColors.borderSubtle,
      );

      if (s.candidateMarkerCount > 0) {
        final midAngle = startAngle + sweepAngle / 2;
        final markerR = (rOuter + rInner) / 2;
        final pos = Offset(
          center.dx + markerR * math.cos(midAngle),
          center.dy + markerR * math.sin(midAngle),
        );
        canvas.drawCircle(pos, 5, Paint()..color = SpySenseColors.statusWarning);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SectorSpherePainter oldDelegate) {
    return oldDelegate.currentSectorIndex != currentSectorIndex ||
        oldDelegate.sectors != sectors;
  }
}

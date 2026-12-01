import 'dart:math' as math;

/// Represents one of 12 directional sectors around the viewing sphere
/// (6 azimuth wedges x 2 elevation bands).
class SweepSector {
  const SweepSector({
    required this.index,
    required this.azimuthIndex,
    required this.elevationIndex,
    required this.label,
    required this.completed,
    required this.candidateMarkerCount,
  });

  final int index;
  final int azimuthIndex; // 0..5 (60 deg each)
  final int elevationIndex; // 0 = Upper, 1 = Level/Lower
  final String label;
  final bool completed;
  final int candidateMarkerCount;

  SweepSector copyWith({
    bool? completed,
    int? candidateMarkerCount,
  }) {
    return SweepSector(
      index: index,
      azimuthIndex: azimuthIndex,
      elevationIndex: elevationIndex,
      label: label,
      completed: completed ?? this.completed,
      candidateMarkerCount: candidateMarkerCount ?? this.candidateMarkerCount,
    );
  }
}

/// Pure-Dart directional sphere tracker using gyroscope + accelerometer inputs.
class RoomSweepTracker {
  RoomSweepTracker() : sectors = _buildInitialSectors();

  static const List<String> _azimuthNames = [
    'Front (0°)',
    'Front-Right (60°)',
    'Back-Right (120°)',
    'Back (180°)',
    'Back-Left (240°)',
    'Front-Left (300°)',
  ];

  static const List<String> _elevationNames = [
    'Upper',
    'Lower/Eye',
  ];

  static List<SweepSector> _buildInitialSectors() {
    final list = <SweepSector>[];
    var idx = 0;
    for (var elev = 0; elev < 2; elev++) {
      for (var az = 0; az < 6; az++) {
        list.add(
          SweepSector(
            index: idx++,
            azimuthIndex: az,
            elevationIndex: elev,
            label: '${_azimuthNames[az]} • ${_elevationNames[elev]}',
            completed: false,
            candidateMarkerCount: 0,
          ),
        );
      }
    }
    return list;
  }

  List<SweepSector> sectors;
  double yawDeg = 0.0;
  double pitchDeg = 0.0;

  void reset() {
    sectors = _buildInitialSectors();
    yawDeg = 0.0;
    pitchDeg = 0.0;
  }

  /// Integrates gyroscope angular rate (rad/s) over [dtSeconds] and updates
  /// pitch from accelerometer gravity vector when available.
  void updateMotion({
    required double gyroZRadPerSec,
    required double dtSeconds,
    double? accelY,
    double? accelZ,
  }) {
    final dt = dtSeconds.clamp(0.0, 0.25);
    // Phone held upright: rotating horizontally turns around Y/Z depending on orientation;
    // combine yaw smoothly within [0, 360).
    yawDeg = (yawDeg + (gyroZRadPerSec * 180.0 / math.pi) * dt) % 360.0;
    if (yawDeg < 0) yawDeg += 360.0;

    if (accelY != null && accelZ != null) {
      pitchDeg = math.atan2(accelZ, accelY) * 180.0 / math.pi;
    }

    final current = currentSectorIndex;
    if (!sectors[current].completed) {
      sectors[current] = sectors[current].copyWith(completed: true);
    }
  }

  int get currentSectorIndex {
    final az = ((yawDeg / 60.0).floor()) % 6;
    final elev = pitchDeg > 15.0 ? 0 : 1;
    return elev * 6 + az;
  }

  void addCandidateMarkerInCurrentSector() {
    final idx = currentSectorIndex;
    final s = sectors[idx];
    sectors[idx] = s.copyWith(
      completed: true,
      candidateMarkerCount: s.candidateMarkerCount + 1,
    );
  }

  int get completedCount => sectors.where((s) => s.completed).length;

  double get coveragePercent => (completedCount / sectors.length) * 100.0;

  String get nextIncompleteGuidance {
    final next = sectors.where((s) => !s.completed).toList();
    if (next.isEmpty) {
      return 'All 12 directional viewing sectors swept.';
    }
    return 'Turn toward ${next.first.label}';
  }
}

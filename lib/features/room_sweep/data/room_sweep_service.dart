import 'dart:math' as math;
import 'dart:typed_data';

import 'package:spy_sense/core/ml/reflection_model_types.dart';
import 'package:spy_sense/features/optical/data/optical_feature_extractor.dart';

/// Represents one of 12 directional places around the room
/// (6 horizontal directions x 2 height levels).
class SweepSector {
  const SweepSector({
    required this.index,
    required this.azimuthIndex,
    required this.elevationIndex,
    required this.label,
    required this.completed,
    required this.candidateMarkerCount,
    this.framesAnalyzed = 0,
    this.cameraProbability = 0.0,
    this.classProbabilities = const {},
    this.glareDetected = false,
    this.bestCropBytes,
  });

  final int index;
  final int azimuthIndex; // 0..5
  final int elevationIndex; // 0 = High / Ceiling, 1 = Eye & Desk Level
  final String label;
  final bool completed;
  final int candidateMarkerCount;

  /// Number of normalized camera frames analyzed in this place.
  final int framesAnalyzed;

  /// Highest camera-lens probability (0.0..1.0) observed in this place.
  final double cameraProbability;

  /// Full 5-class probability breakdown for the strongest reflection here.
  final Map<String, double> classProbabilities;

  /// Whether broad screen or mirror torch glare was detected in this place.
  final bool glareDetected;

  /// Thumbnail of the strongest reflection spotted in this place.
  final Uint8List? bestCropBytes;

  bool get hasDetection => candidateMarkerCount > 0 || cameraProbability >= 0.25;

  String get riskLabel {
    if (!completed && framesAnalyzed == 0) return 'Not Checked';
    if (cameraProbability >= 0.60) return 'High Chance';
    if (cameraProbability >= 0.30) return 'Worth Checking';
    if (cameraProbability >= 0.12) return 'Low Chance';
    return 'Looks Clear';
  }

  SweepSector copyWith({
    bool? completed,
    int? candidateMarkerCount,
    int? framesAnalyzed,
    double? cameraProbability,
    Map<String, double>? classProbabilities,
    bool? glareDetected,
    Uint8List? bestCropBytes,
  }) {
    return SweepSector(
      index: index,
      azimuthIndex: azimuthIndex,
      elevationIndex: elevationIndex,
      label: label,
      completed: completed ?? this.completed,
      candidateMarkerCount: candidateMarkerCount ?? this.candidateMarkerCount,
      framesAnalyzed: framesAnalyzed ?? this.framesAnalyzed,
      cameraProbability: cameraProbability ?? this.cameraProbability,
      classProbabilities: classProbabilities ?? this.classProbabilities,
      glareDetected: glareDetected ?? this.glareDetected,
      bestCropBytes: bestCropBytes ?? this.bestCropBytes,
    );
  }
}

/// Tracks 12 room areas with automatic motion + optical probability scoring.
class RoomSweepTracker {
  RoomSweepTracker() : sectors = _buildInitialSectors();

  static const List<String> _azimuthNames = [
    'Straight Ahead',
    'Front Right',
    'Back Right',
    'Behind You',
    'Back Left',
    'Front Left',
  ];

  static const List<String> _elevationNames = [
    'High / Ceiling',
    'Eye & Desk Level',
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

  /// Integrates motion sensor updates over [dtSeconds] to track which place
  /// in the room the user is currently pointing at.
  void updateMotion({
    required double gyroZRadPerSec,
    required double dtSeconds,
    double? accelY,
    double? accelZ,
  }) {
    final dt = dtSeconds.clamp(0.0, 0.25);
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

  /// Records a frame where no suspicious reflection was found in the current place.
  void recordClearFrameInCurrentSector({bool glareDetected = false}) {
    final idx = currentSectorIndex;
    final s = sectors[idx];
    sectors[idx] = s.copyWith(
      completed: true,
      framesAnalyzed: s.framesAnalyzed + 1,
      glareDetected: s.glareDetected || glareDetected,
    );
  }

  /// Automatically records an optical ML detection and its full class
  /// probability scores into the current room place.
  void recordDetectionInCurrentSector(OpticalCandidateResult result) {
    final idx = currentSectorIndex;
    final s = sectors[idx];
    final scores = result.prediction?.classScores ?? const <String, double>{};
    var camProb = scores[ReflectionClass.cameraLens.rawLabel] ?? 0.0;

    // If broad screen/glass glare was active in this frame, slightly dampen
    // unconfirmed single-frame spikes so screen glare doesn't dominate.
    if (result.glareSuppressed && result.features.persistence == null) {
      camProb = (camProb * 0.85).clamp(0.0, 1.0);
    }

    final isNewPeak = camProb >= s.cameraProbability;
    sectors[idx] = s.copyWith(
      completed: true,
      candidateMarkerCount:
          camProb >= 0.25 ? s.candidateMarkerCount + 1 : s.candidateMarkerCount,
      framesAnalyzed: s.framesAnalyzed + 1,
      cameraProbability: isNewPeak ? camProb : s.cameraProbability,
      classProbabilities: isNewPeak && scores.isNotEmpty
          ? Map<String, double>.from(scores)
          : s.classProbabilities,
      glareDetected: s.glareDetected || result.glareSuppressed,
      bestCropBytes: isNewPeak ? result.cropPngBytes : s.bestCropBytes,
    );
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

  /// Highest camera-lens probability across all scanned places in the room.
  double get overallCameraProbability {
    var peak = 0.0;
    for (final s in sectors) {
      if (s.cameraProbability > peak) {
        peak = s.cameraProbability;
      }
    }
    return peak;
  }

  /// Plain-English summary of the room's overall camera likelihood.
  String get overallVerdict {
    if (completedCount == 0) {
      return 'Pan slowly around the room to start checking.';
    }
    final peak = overallCameraProbability;
    if (peak >= 0.60) {
      return 'A spot needs a closer look — check the flagged area below.';
    }
    if (peak >= 0.30) {
      return 'Mild reflection found — worth a quick visual check.';
    }
    return 'No strong hidden-camera reflections detected so far.';
  }

  /// Places sorted by camera probability (highest first), with checked places
  /// prioritized above unchecked ones.
  List<SweepSector> get rankedPlaces {
    final copy = List<SweepSector>.from(sectors);
    copy.sort((a, b) {
      final byProb = b.cameraProbability.compareTo(a.cameraProbability);
      if (byProb != 0) return byProb;
      if (a.completed != b.completed) return a.completed ? -1 : 1;
      return a.index.compareTo(b.index);
    });
    return copy;
  }

  String get nextIncompleteGuidance {
    final next = sectors.where((s) => !s.completed).toList();
    if (next.isEmpty) {
      return 'All 12 room areas checked!';
    }
    return 'Slowly point toward ${next.first.label}';
  }
}

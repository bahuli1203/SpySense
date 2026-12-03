import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';
import 'package:spy_sense/features/optical/data/optical_feature_extractor.dart';
import 'package:spy_sense/features/room_sweep/data/room_sweep_service.dart';

void main() {
  test('RoomSweepTracker scores places and ranks highest probability first', () async {
    final classifier = ReflectionClassifier.fromConfigAndRunner(
      config: const CameraModelConfig.defaults(),
      runner: (_) async {
        final logits = List<double>.filled(13, 0.0);
        logits[4] = 4.0; // mini_pinhole_camera
        return logits;
      },
    );
    const extractor = OpticalFeatureExtractor();
    final tracker = RoomSweepTracker();

    expect(tracker.sectors.length, 12);
    expect(tracker.overallCameraProbability, 0.0);

    // Record a pinpoint glint in sector 6 (Straight Ahead • Eye & Desk Level)
    final yPlane = Uint8List.fromList(List<int>.filled(320 * 240, 25));
    for (var y = 118; y <= 122; y++) {
      for (var x = 158; x <= 162; x++) {
        yPlane[y * 320 + x] = 245;
      }
    }
    final hit = await extractor.analyzeLiveLumaFrame(
      yPlaneBytes: yPlane,
      width: 320,
      height: 240,
      rowStride: 320,
      classifier: classifier,
      angleLabel: 'Straight Ahead • Eye & Desk Level',
      torchUsed: true,
      cameraOrientation: 'Straight Ahead • Eye & Desk Level',
    );
    expect(hit, isNotNull);

    tracker.recordDetectionInCurrentSector(hit!);
    final ranked = tracker.rankedPlaces;
    expect(ranked.first.framesAnalyzed, 1);
    expect(ranked.first.classProbabilities.length, 13);
    expect(
      tracker.overallCameraProbability,
      closeTo(ranked.first.cameraProbability, 1e-9),
    );
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/features/optical/data/optical_feature_extractor.dart';

Uint8List _makeFrameWithGlint({
  required int cx,
  required int cy,
  required int radius,
  int bgLuma = 24,
  int glintLuma = 245,
}) {
  final frame = img.Image(width: 320, height: 240);
  img.fill(frame, color: img.ColorRgb8(bgLuma, bgLuma, bgLuma));
  // Add subtle structured texture across the frame so edge gradient sharpness reflects a real scene.
  for (var x = 0; x < 320; x++) {
    for (var y = 0; y < 240; y++) {
      final v = ((x + y) % 4 == 0) ? bgLuma + 28 : bgLuma;
      frame.setPixelRgb(x, y, v, v, v);
    }
  }
  img.fillCircle(
    frame,
    x: cx,
    y: cy,
    radius: radius,
    color: img.ColorRgb8(glintLuma, glintLuma, glintLuma),
  );
  return Uint8List.fromList(img.encodePng(frame));
}

void main() {
  late ReflectionClassifier classifier;

  setUpAll(() {
    classifier = ReflectionClassifier.fromJsonString(
      File('assets/ml/best_model.json').readAsStringSync(),
    );
  });

  test('checkQuality flags pitch-dark frames and accepts textured frames', () {
    const extractor = OpticalFeatureExtractor();

    final dark = img.Image(width: 320, height: 240);
    img.fill(dark, color: img.ColorRgb8(2, 2, 2));
    final darkQuality = extractor.checkQuality(dark);
    expect(darkQuality.isAcceptable, isFalse);
    expect(darkQuality.warnings, isNotEmpty);

    final goodBytes = _makeFrameWithGlint(cx: 160, cy: 120, radius: 3);
    final goodImg = img.decodeImage(goodBytes)!;
    final goodQuality = extractor.checkQuality(goodImg);
    expect(goodQuality.isAcceptable, isTrue);
  });

  test('analyzeBurst extracts 8 optical features, crops PNG, and classifies via best_model', () async {
    const extractor = OpticalFeatureExtractor();
    final f1 = _makeFrameWithGlint(cx: 160, cy: 120, radius: 3);
    final f2 = _makeFrameWithGlint(cx: 162, cy: 120, radius: 3);
    final f3 = _makeFrameWithGlint(cx: 161, cy: 121, radius: 3);
    final offRef = _makeFrameWithGlint(cx: 160, cy: 120, radius: 0, glintLuma: 24);

    final results = await extractor.analyzeBurst(
      frameBytesList: [f1, f2, f3],
      torchOffReferenceBytes: offRef,
      classifier: classifier,
      angleLabel: 'Center (0°)',
      torchUsed: true,
      cameraOrientation: 'gx=0.01, gy=0.02, gz=0.00',
      motionMagnitude: 0.12,
    );

    expect(results, isNotEmpty);
    final first = results.first;
    expect(first.features.brightnessDiff, greaterThan(100));
    expect(first.features.glintArea, greaterThan(5));
    expect(first.features.glintCircularity, inInclusiveRange(0.2, 1.0));
    expect(first.features.persistence, closeTo(1.0, 1e-6));
    expect(first.features.angleConsistency, isNotNull);
    expect(first.features.motionMagnitude, closeTo(0.12, 1e-6));
    expect(first.prediction, isNotNull);
    expect(first.prediction!.nEstimators, 300);

    final decodedCrop = img.decodePng(first.cropPngBytes);
    expect(decodedCrop, isNotNull);
    expect(decodedCrop!.width, greaterThan(10));
  });
}

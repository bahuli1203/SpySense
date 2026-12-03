import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';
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
    classifier = ReflectionClassifier.fromConfigAndRunner(
      config: const CameraModelConfig.defaults(),
      runner: (input) async {
        final logits = List<double>.filled(13, 0.0);
        logits[4] = 4.0; // mini_pinhole_camera
        return logits;
      },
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
    expect(first.prediction!.modelName, 'efficientnet_b0');
    expect(first.prediction!.predictedClass, ReflectionClass.miniPinholeCamera);

    final decodedCrop = img.decodePng(first.cropPngBytes);
    expect(decodedCrop, isNotNull);
    expect(decodedCrop!.width, greaterThan(10));
  });

  test('checkQuality flags broad screen/torch glare and analyzeLiveLumaFrame normalizes Y-plane', () async {
    const extractor = OpticalFeatureExtractor();

    // Simulate a bright broad screen glare patch (100x80 at luma 238)
    final glareFrame = img.Image(width: 320, height: 240);
    img.fill(glareFrame, color: img.ColorRgb8(40, 40, 40));
    img.fillRect(
      glareFrame,
      x1: 60,
      y1: 50,
      x2: 180,
      y2: 140,
      color: img.ColorRgb8(238, 238, 238),
    );
    final glareQuality = extractor.checkQuality(glareFrame);
    expect(glareQuality.screenGlareDetected, isTrue);
    expect(glareQuality.lightingLabel, 'Screen Glare');

    // Simulate a live Y-plane buffer with a compact bright pinpoint glint
    final yPlane = Uint8List.fromList(List<int>.filled(320 * 240, 28));
    for (var y = 117; y <= 123; y++) {
      for (var x = 157; x <= 163; x++) {
        yPlane[y * 320 + x] = 240;
      }
    }
    final liveHit = await extractor.analyzeLiveLumaFrame(
      yPlaneBytes: yPlane,
      width: 320,
      height: 240,
      rowStride: 320,
      classifier: classifier,
      angleLabel: 'Straight Ahead',
      torchUsed: true,
      cameraOrientation: 'Straight Ahead',
    );
    expect(liveHit, isNotNull);
    expect(liveHit!.prediction, isNotNull);
    expect(liveHit.prediction!.classScores.length, 13);
  });
}

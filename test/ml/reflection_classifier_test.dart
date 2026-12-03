import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

void main() {
  late CameraModelConfig config;

  setUpAll(() {
    final configJson = File('assets/ml/model_config.json').readAsStringSync();
    config = CameraModelConfig.fromJsonString(configJson);
  });

  test('loads exact model_config.json schema for unified efficientnet_b0', () {
    expect(config.modelName, 'efficientnet_b0');
    expect(config.numClasses, 13);
    expect(config.classNames.length, 13);
    expect(config.classNames, contains('mini_pinhole_camera'));
    expect(config.classNames, contains('laptop_hidden_camera'));
    expect(config.classNames, contains('normal_objects'));
    expect(config.classNames, contains('laptop_normal_webcam'));
    expect(config.imageSize, 224);
    expect(config.confidenceThreshold, closeTo(0.45, 1e-9));
    expect(config.imagenetMean, equals([0.485, 0.456, 0.406]));
    expect(config.imagenetStd, equals([0.229, 0.224, 0.225]));
    expect(config.displayLabelFor('mini_pinhole_camera'), 'Mini Pinhole Camera');
    expect(config.displayLabelFor('normal_objects'), 'Normal Object');
    expect(config.displayLabelFor('uncertain'), 'UNCERTAIN');
  });

  test('preprocessImage center-crops, resizes to 224x224, and applies ImageNet norm', () {
    final classifier = ReflectionClassifier.fromConfigAndRunner(
      config: config,
      runner: (input) async => List<double>.filled(13, 0.0),
    );

    final image = img.Image(width: 320, height: 240);
    img.fill(image, color: img.ColorRgb8(255, 128, 0));

    final tensor = classifier.preprocessImage(image);
    expect(tensor.length, 3 * 224 * 224);

    expect(tensor[0], closeTo((1.0 - 0.485) / 0.229, 1e-5));
    expect(
      tensor[224 * 224],
      closeTo(((128.0 / 255.0) - 0.456) / 0.224, 1e-5),
    );
    expect(tensor[2 * 224 * 224], closeTo((0.0 - 0.406) / 0.225, 1e-5));
  });

  test('applies softmax and confidence_threshold (0.45) for camera, normal, and uncertain', () async {
    final img224 = img.Image(width: 224, height: 224);

    // High-confidence mini_pinhole_camera (index 4)
    final cameraClassifier = ReflectionClassifier.fromConfigAndRunner(
      config: config,
      runner: (_) async {
        final logits = List<double>.filled(13, 0.0);
        logits[4] = 4.0;
        return logits;
      },
    );
    final camPred = await cameraClassifier.predictImage(img224);
    expect(camPred.predictedClass, ReflectionClass.miniPinholeCamera);
    expect(camPred.isCameraLike, isTrue);
    expect(camPred.isUncertain, isFalse);
    expect(camPred.displayLabel, 'Mini Pinhole Camera');
    expect(camPred.hiddenCameraProbability, greaterThan(0.8));

    // High-confidence normal_objects (index 10)
    final normalClassifier = ReflectionClassifier.fromConfigAndRunner(
      config: config,
      runner: (_) async {
        final logits = List<double>.filled(13, 0.0);
        logits[10] = 4.0;
        return logits;
      },
    );
    final normPred = await normalClassifier.predictImage(img224);
    expect(normPred.predictedClass, ReflectionClass.normalObjects);
    expect(normPred.isCameraLike, isFalse);
    expect(normPred.isUncertain, isFalse);
    expect(normPred.displayLabel, 'Normal Object');

    // Uniform logits -> max prob 1/13 (~0.077) < 0.45 -> UNCERTAIN
    final uncertainClassifier = ReflectionClassifier.fromConfigAndRunner(
      config: config,
      runner: (_) async => List<double>.filled(13, 0.0),
    );
    final uncertainPred = await uncertainClassifier.predictImage(img224);
    expect(uncertainPred.predictedClass, ReflectionClass.uncertain);
    expect(uncertainPred.displayLabel, 'UNCERTAIN');
    expect(uncertainPred.jsonPredictionLabel, 'UNCERTAIN');
    expect(uncertainPred.isUncertain, isTrue);
  });
}

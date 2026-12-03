import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:spy_sense/core/ml/reflection_model_types.dart';

/// Function signature for executing raw TorchScript forward inference on an
/// NCHW float32 tensor of shape `[1, 3, imageSize, imageSize]`.
typedef TorchInferenceRunner = Future<List<double>> Function(
  Float32List nchwInput,
);

/// On-device `mobilenet_v3_small` image classifier backed by
/// `assets/ml/best_model.torchscript.pt` and `assets/ml/model_config.json`.
class ReflectionClassifier {
  ReflectionClassifier._({
    required this.config,
    required TorchInferenceRunner runner,
  }) : _runner = runner;

  static const String defaultModelAssetPath =
      'assets/ml/best_model.torchscript.pt';
  static const String defaultConfigAssetPath = 'assets/ml/model_config.json';
  static const MethodChannel _channel = MethodChannel('com.spysense.privacy/ml');

  final CameraModelConfig config;
  final TorchInferenceRunner _runner;

  String get modelName => config.modelName;
  List<String> get classes => config.classNames;
  int get imageSize => config.imageSize;
  double get confidenceThreshold => config.confidenceThreshold;

  /// Loads `model_config.json` and initializes the native PyTorch Mobile module.
  static Future<ReflectionClassifier> loadFromAsset({
    String modelAssetPath = defaultModelAssetPath,
    String configAssetPath = defaultConfigAssetPath,
  }) async {
    final configJson = await rootBundle.loadString(configAssetPath);
    final config = CameraModelConfig.fromJsonString(configJson);

    final loaded = await _channel.invokeMethod<bool>(
      'loadModel',
      {'assetPath': modelAssetPath},
    );
    if (loaded != true) {
      throw PlatformException(
        code: 'MODEL_LOAD_FAILED',
        message: 'Native PyTorch module failed to load $modelAssetPath.',
      );
    }

    return ReflectionClassifier._(
      config: config,
      runner: (Float32List input) async {
        final raw = await _channel.invokeMethod<List<dynamic>>(
          'predict',
          {'input': input},
        );
        if (raw == null || raw.length != config.numClasses) {
          throw PlatformException(
            code: 'INVALID_OUTPUT',
            message:
                'Expected ${config.numClasses} logits, got ${raw?.length}.',
          );
        }
        return raw.map((e) => (e as num).toDouble()).toList(growable: false);
      },
    );
  }

  /// Creates a classifier instance with a custom inference runner (for tests).
  factory ReflectionClassifier.fromConfigAndRunner({
    CameraModelConfig config = const CameraModelConfig.defaults(),
    required TorchInferenceRunner runner,
  }) {
    return ReflectionClassifier._(config: config, runner: runner);
  }

  /// Center-crops [image] to a square, resizes to `224x224`, and normalizes
  /// RGB channels into an NCHW `Float32List` using ImageNet mean/std.
  Float32List preprocessImage(img.Image image) {
    final targetSize = config.imageSize;
    final minDim = math.min(image.width, image.height);
    final offsetX = (image.width - minDim) ~/ 2;
    final offsetY = (image.height - minDim) ~/ 2;

    final cropped = (image.width == image.height)
        ? image
        : img.copyCrop(
            image,
            x: offsetX,
            y: offsetY,
            width: minDim,
            height: minDim,
          );

    final resized = (cropped.width == targetSize && cropped.height == targetSize)
        ? cropped
        : img.copyResize(
            cropped,
            width: targetSize,
            height: targetSize,
            interpolation: img.Interpolation.linear,
          );

    final planeSize = targetSize * targetSize;
    final tensor = Float32List(3 * planeSize);
    final mean = config.imagenetMean;
    final std = config.imagenetStd;

    for (var y = 0; y < targetSize; y++) {
      for (var x = 0; x < targetSize; x++) {
        final pixel = resized.getPixel(x, y);
        final idx = y * targetSize + x;
        final r = pixel.r / 255.0;
        final g = pixel.g / 255.0;
        final b = pixel.b / 255.0;
        tensor[idx] = (r - mean[0]) / std[0];
        tensor[planeSize + idx] = (g - mean[1]) / std[1];
        tensor[2 * planeSize + idx] = (b - mean[2]) / std[2];
      }
    }

    return tensor;
  }

  /// Runs preprocessing + model inference on [image] and applies
  /// `confidence_threshold` (0.7) gating.
  Future<ReflectionPrediction> predictImage(img.Image image) async {
    final inputTensor = preprocessImage(image);
    final logits = await _runner(inputTensor);
    return predictionFromLogits(logits);
  }

  /// Converts raw model logits into a [ReflectionPrediction] using softmax
  /// and `config.confidenceThreshold`.
  ReflectionPrediction predictionFromLogits(List<double> logits) {
    if (logits.length != config.classNames.length) {
      throw ArgumentError.value(
        logits.length,
        'logits',
        'Expected ${config.classNames.length} logits.',
      );
    }

    final maxLogit = logits.reduce(math.max);
    final exps = logits.map((v) => math.exp(v - maxLogit)).toList(growable: false);
    final sumExp = exps.reduce((a, b) => a + b);
    final probs = exps.map((e) => e / sumExp).toList(growable: false);

    final classScores = <String, double>{};
    var bestIdx = 0;
    var bestProb = -1.0;
    for (var i = 0; i < config.classNames.length; i++) {
      final clsName = config.classNames[i];
      final prob = probs[i];
      classScores[clsName] = prob;
      if (prob > bestProb) {
        bestProb = prob;
        bestIdx = i;
      }
    }

    final rawTopName = config.classNames[bestIdx];
    final rawTopClass = ReflectionClass.fromRawLabel(rawTopName);
    final isUncertain = bestProb < config.confidenceThreshold;
    final finalRawName = isUncertain ? 'uncertain' : rawTopName;
    final predictedClass =
        isUncertain ? ReflectionClass.uncertain : rawTopClass;

    return ReflectionPrediction(
      predictedClass: predictedClass,
      rawTopClass: rawTopClass,
      classScores: classScores,
      confidence: bestProb,
      confidenceThreshold: config.confidenceThreshold,
      displayLabel: config.displayLabelFor(finalRawName),
      jsonPredictionLabel: config.jsonLabelFor(finalRawName),
      modelName: config.modelName,
    );
  }
}

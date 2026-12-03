import 'dart:convert';

/// Parsed configuration from `assets/ml/model_config.json`.
class CameraModelConfig {
  const CameraModelConfig({
    required this.project,
    required this.modelName,
    required this.numClasses,
    required this.classNames,
    required this.normalClasses,
    required this.displayLabels,
    required this.jsonPredictionLabels,
    required this.imageSize,
    required this.imagenetMean,
    required this.imagenetStd,
    required this.confidenceThreshold,
  });

  const CameraModelConfig.defaults()
      : project = 'SpySense Universal Camera ML',
        modelName = 'efficientnet_b0',
        numClasses = 13,
        classNames = const [
          'smoke_detector_camera',
          'wall_clock_camera',
          'usb_charger_camera',
          'light_bulb_camera',
          'mini_pinhole_camera',
          'air_freshener_camera',
          'mirror_frame_camera',
          'pen_camera',
          'decorative_figurine_camera',
          'other_concealed_device',
          'normal_objects',
          'laptop_hidden_camera',
          'laptop_normal_webcam',
        ],
        normalClasses = const ['normal_objects', 'laptop_normal_webcam'],
        displayLabels = const {
          'smoke_detector_camera': 'Smoke Detector Camera',
          'wall_clock_camera': 'Wall Clock Camera',
          'usb_charger_camera': 'USB Charger Camera',
          'light_bulb_camera': 'Light Bulb Camera',
          'mini_pinhole_camera': 'Mini Pinhole Camera',
          'air_freshener_camera': 'Air Freshener Camera',
          'mirror_frame_camera': 'Mirror Frame Camera',
          'pen_camera': 'Pen Camera',
          'decorative_figurine_camera': 'Decorative Figurine Camera',
          'other_concealed_device': 'Other Concealed Device',
          'normal_objects': 'Normal Object',
          'laptop_hidden_camera': 'PINHOLE-LIKE OPENING (LAPTOP BEZEL)',
          'laptop_normal_webcam': 'NORMAL WEBCAM (LAPTOP BEZEL)',
          'uncertain': 'UNCERTAIN',
        },
        jsonPredictionLabels = const {
          'smoke_detector_camera': 'SMOKE_DETECTOR_CAMERA',
          'wall_clock_camera': 'WALL_CLOCK_CAMERA',
          'usb_charger_camera': 'USB_CHARGER_CAMERA',
          'light_bulb_camera': 'LIGHT_BULB_CAMERA',
          'mini_pinhole_camera': 'MINI_PINHOLE_CAMERA',
          'air_freshener_camera': 'AIR_FRESHENER_CAMERA',
          'mirror_frame_camera': 'MIRROR_FRAME_CAMERA',
          'pen_camera': 'PEN_CAMERA',
          'decorative_figurine_camera': 'DECORATIVE_FIGURINE_CAMERA',
          'other_concealed_device': 'OTHER_CONCEALED_DEVICE',
          'normal_objects': 'NORMAL_OBJECTS',
          'laptop_hidden_camera': 'LAPTOP_HIDDEN_CAMERA',
          'laptop_normal_webcam': 'LAPTOP_NORMAL_WEBCAM',
          'uncertain': 'UNCERTAIN',
        },
        imageSize = 224,
        imagenetMean = const [0.485, 0.456, 0.406],
        imagenetStd = const [0.229, 0.224, 0.225],
        confidenceThreshold = 0.45;

  factory CameraModelConfig.fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid model_config.json root object.');
    }
    final cfg = decoded['model_config'] as Map<String, dynamic>? ?? decoded;

    final classNames = (cfg['class_names'] as List<dynamic>)
        .map((e) => e.toString())
        .toList(growable: false);
    final normalClasses = (cfg['normal_classes'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList(growable: false) ??
        const ['normal_objects', 'laptop_normal_webcam'];
    final displayLabels = (cfg['display_labels'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v.toString())) ??
        const CameraModelConfig.defaults().displayLabels;
    final jsonLabels = (cfg['json_prediction_labels'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v.toString())) ??
        const CameraModelConfig.defaults().jsonPredictionLabels;
    final mean = (cfg['imagenet_mean'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);
    final std = (cfg['imagenet_std'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    return CameraModelConfig(
      project: cfg['project']?.toString() ?? 'SpySense Universal Camera ML',
      modelName: cfg['model_name']?.toString() ??
          cfg['architecture']?.toString() ??
          'efficientnet_b0',
      numClasses: (cfg['num_classes'] as num?)?.toInt() ?? classNames.length,
      classNames: classNames,
      normalClasses: normalClasses,
      displayLabels: displayLabels,
      jsonPredictionLabels: jsonLabels,
      imageSize: (cfg['image_size'] as num?)?.toInt() ?? 224,
      imagenetMean: mean,
      imagenetStd: std,
      confidenceThreshold:
          (cfg['confidence_threshold'] as num?)?.toDouble() ?? 0.45,
    );
  }

  final String project;
  final String modelName;
  final int numClasses;
  final List<String> classNames;
  final List<String> normalClasses;
  final Map<String, String> displayLabels;
  final Map<String, String> jsonPredictionLabels;
  final int imageSize;
  final List<double> imagenetMean;
  final List<double> imagenetStd;
  final double confidenceThreshold;

  String displayLabelFor(String rawClass) =>
      displayLabels[rawClass] ?? rawClass.toUpperCase();

  String jsonLabelFor(String rawClass) =>
      jsonPredictionLabels[rawClass] ?? rawClass.toUpperCase();
}

/// Output categories produced by `unified_camera_model` (`efficientnet_b0`, 13 classes)
/// plus confidence threshold gating (`uncertain`).
enum ReflectionClass {
  smokeDetectorCamera(
    'smoke_detector_camera',
    'Smoke Detector Camera',
    'SMOKE_DETECTOR_CAMERA',
    'Smoke-detector-like concealed camera pattern — inspect physically',
    true,
  ),
  wallClockCamera(
    'wall_clock_camera',
    'Wall Clock Camera',
    'WALL_CLOCK_CAMERA',
    'Wall-clock-like concealed camera pattern — inspect physically',
    true,
  ),
  usbChargerCamera(
    'usb_charger_camera',
    'USB Charger Camera',
    'USB_CHARGER_CAMERA',
    'USB-charger-like concealed camera pattern — inspect physically',
    true,
  ),
  lightBulbCamera(
    'light_bulb_camera',
    'Light Bulb Camera',
    'LIGHT_BULB_CAMERA',
    'Light-bulb-like concealed camera pattern — inspect physically',
    true,
  ),
  miniPinholeCamera(
    'mini_pinhole_camera',
    'Mini Pinhole Camera',
    'MINI_PINHOLE_CAMERA',
    'Mini pinhole camera pattern — inspect physically',
    true,
  ),
  airFreshenerCamera(
    'air_freshener_camera',
    'Air Freshener Camera',
    'AIR_FRESHENER_CAMERA',
    'Air-freshener-like concealed camera pattern — inspect physically',
    true,
  ),
  mirrorFrameCamera(
    'mirror_frame_camera',
    'Mirror Frame Camera',
    'MIRROR_FRAME_CAMERA',
    'Mirror-frame-like concealed camera pattern — inspect physically',
    true,
  ),
  penCamera(
    'pen_camera',
    'Pen Camera',
    'PEN_CAMERA',
    'Pen-like concealed camera pattern — inspect physically',
    true,
  ),
  decorativeFigurineCamera(
    'decorative_figurine_camera',
    'Decorative Figurine Camera',
    'DECORATIVE_FIGURINE_CAMERA',
    'Decorative-figurine-like concealed camera pattern — inspect physically',
    true,
  ),
  otherConcealedDevice(
    'other_concealed_device',
    'Other Concealed Device',
    'OTHER_CONCEALED_DEVICE',
    'Concealed camera-like pattern — inspect physically',
    true,
  ),
  normalObjects(
    'normal_objects',
    'Normal Object',
    'NORMAL_OBJECTS',
    'Normal everyday object characteristics observed',
    false,
  ),
  laptopHiddenCamera(
    'laptop_hidden_camera',
    'PINHOLE-LIKE OPENING (LAPTOP BEZEL)',
    'LAPTOP_HIDDEN_CAMERA',
    'Pinhole-like opening on laptop bezel — inspect physically',
    true,
  ),
  laptopNormalWebcam(
    'laptop_normal_webcam',
    'NORMAL WEBCAM (LAPTOP BEZEL)',
    'LAPTOP_NORMAL_WEBCAM',
    'Normal laptop webcam characteristics observed',
    false,
  ),
  uncertain(
    'uncertain',
    'UNCERTAIN',
    'UNCERTAIN',
    'Below confidence threshold — manual verification advised',
    false,
  );

  const ReflectionClass(
    this.rawLabel,
    this.shortLabel,
    this.jsonLabel,
    this.guidanceLabel,
    this.isCameraLike,
  );

  final String rawLabel;
  final String shortLabel;
  final String jsonLabel;
  final String guidanceLabel;
  final bool isCameraLike;

  static ReflectionClass fromRawLabel(String raw) {
    for (final value in ReflectionClass.values) {
      if (value.rawLabel == raw || value.jsonLabel == raw) {
        return value;
      }
    }
    // Graceful fallbacks for legacy stored rows.
    if (raw == 'hidden_camera' || raw == 'PINHOLE_LIKE_OPENING') {
      return ReflectionClass.laptopHiddenCamera;
    }
    if (raw == 'normal_webcam' || raw == 'NORMAL_WEBCAM') {
      return ReflectionClass.laptopNormalWebcam;
    }
    if (raw == 'camera_lens') {
      return ReflectionClass.miniPinholeCamera;
    }
    return ReflectionClass.uncertain;
  }
}

/// Prediction output from [ReflectionClassifier] (`unified_camera_model` / `efficientnet_b0`).
class ReflectionPrediction {
  const ReflectionPrediction({
    required this.predictedClass,
    required this.rawTopClass,
    required this.classScores,
    required this.confidence,
    required this.confidenceThreshold,
    required this.displayLabel,
    required this.jsonPredictionLabel,
    required this.modelName,
  });

  final ReflectionClass predictedClass;
  final ReflectionClass rawTopClass;

  /// Softmax probabilities keyed by raw class label (all 13 classes).
  final Map<String, double> classScores;

  /// Highest class probability in [0, 1].
  final double confidence;

  /// Threshold from `model_config.json` (0.45) below which [predictedClass] is [ReflectionClass.uncertain].
  final double confidenceThreshold;

  /// Human-readable label.
  final String displayLabel;

  /// Structured JSON label.
  final String jsonPredictionLabel;

  final String modelName;

  bool get isUncertain => predictedClass == ReflectionClass.uncertain;

  bool get isCameraLike => predictedClass.isCameraLike;

  double get topScore => confidence;

  /// Aggregate probability across all 11 camera-like classes.
  double get hiddenCameraProbability {
    var sum = 0.0;
    for (final entry in classScores.entries) {
      final cls = ReflectionClass.fromRawLabel(entry.key);
      if (cls.isCameraLike) {
        sum += entry.value;
      }
    }
    return sum.clamp(0.0, 1.0);
  }

  /// Aggregate probability across normal classes (`normal_objects`, `laptop_normal_webcam`).
  double get normalObjectProbability {
    var sum = 0.0;
    for (final entry in classScores.entries) {
      final cls = ReflectionClass.fromRawLabel(entry.key);
      if (!cls.isCameraLike && cls != ReflectionClass.uncertain) {
        sum += entry.value;
      }
    }
    return sum.clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => {
        'model_name': modelName,
        'prediction': jsonPredictionLabel,
        'display_label': displayLabel,
        'raw_class': predictedClass.rawLabel,
        'raw_top_class': rawTopClass.rawLabel,
        'is_camera_like': isCameraLike,
        'confidence': confidence,
        'confidence_threshold': confidenceThreshold,
        'camera_like_probability': hiddenCameraProbability,
        'normal_probability': normalObjectProbability,
        'class_scores': classScores,
      };
}

/// Optical glint telemetry vector extracted for database logging and heuristics.
class ReflectionFeatureVector {
  const ReflectionFeatureVector({
    this.brightnessDiff,
    this.glintArea,
    this.glintCircularity,
    this.glintAspectRatio,
    this.glintIntensity,
    this.persistence,
    this.angleConsistency,
    this.motionMagnitude,
  });

  final double? brightnessDiff;
  final double? glintArea;
  final double? glintCircularity;
  final double? glintAspectRatio;
  final double? glintIntensity;
  final double? persistence;
  final double? angleConsistency;
  final double? motionMagnitude;
}

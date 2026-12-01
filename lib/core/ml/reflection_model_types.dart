/// Exact feature vector required by `best_model.joblib` in exact column order.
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

  /// Constructs a vector from a raw 8-element list matching [featureNames].
  factory ReflectionFeatureVector.fromList(List<double?> values) {
    if (values.length != 8) {
      throw ArgumentError.value(
        values.length,
        'values',
        'Expected exactly 8 features matching best_model.joblib.',
      );
    }
    return ReflectionFeatureVector(
      brightnessDiff: values[0],
      glintArea: values[1],
      glintCircularity: values[2],
      glintAspectRatio: values[3],
      glintIntensity: values[4],
      persistence: values[5],
      angleConsistency: values[6],
      motionMagnitude: values[7],
    );
  }

  static const List<String> featureNames = [
    'brightness_diff',
    'glint_area',
    'glint_circularity',
    'glint_aspect_ratio',
    'glint_intensity',
    'persistence',
    'angle_consistency',
    'motion_magnitude',
  ];

  final double? brightnessDiff;
  final double? glintArea;
  final double? glintCircularity;
  final double? glintAspectRatio;
  final double? glintIntensity;
  final double? persistence;
  final double? angleConsistency;
  final double? motionMagnitude;

  List<double?> toList() => [
        brightnessDiff,
        glintArea,
        glintCircularity,
        glintAspectRatio,
        glintIntensity,
        persistence,
        angleConsistency,
        motionMagnitude,
      ];

  Map<String, double?> toNamedMap() => {
        'brightness_diff': brightnessDiff,
        'glint_area': glintArea,
        'glint_circularity': glintCircularity,
        'glint_aspect_ratio': glintAspectRatio,
        'glint_intensity': glintIntensity,
        'persistence': persistence,
        'angle_consistency': angleConsistency,
        'motion_magnitude': motionMagnitude,
      };
}

/// Output categories trained in `best_model.joblib`.
enum ReflectionClass {
  cameraLens('camera_lens', 'Camera Lens', 'Camera Lens — requires further manual inspection'),
  glassBead('glass_bead', 'Glass Bead', 'Glass Bead — reflective object detected'),
  led('led', 'LED', 'LED — light-emitting indicator detected'),
  metal('metal', 'Metal', 'Metal — reflective metallic object detected'),
  mirror('mirror', 'Mirror', 'Mirror — reflective surface detected');

  const ReflectionClass(this.rawLabel, this.shortLabel, this.guidanceLabel);

  final String rawLabel;
  final String shortLabel;
  final String guidanceLabel;

  static ReflectionClass fromRawLabel(String raw) {
    for (final value in ReflectionClass.values) {
      if (value.rawLabel == raw) {
        return value;
      }
    }
    throw ArgumentError.value(raw, 'raw', 'Unknown model class label.');
  }
}

/// Prediction output from [ReflectionClassifier] with full transparency.
class ReflectionPrediction {
  const ReflectionPrediction({
    required this.predictedClass,
    required this.classScores,
    required this.imputedFeatures,
    required this.nEstimators,
  });

  final ReflectionClass predictedClass;

  /// Raw uncalibrated ensemble proportions keyed by raw class label.
  final Map<String, double> classScores;

  /// Names of features that were null/NaN/non-finite and filled by SimpleImputer medians.
  final List<String> imputedFeatures;

  final int nEstimators;

  /// Highest class score (uncalibrated random-forest ensemble proportion).
  double get topScore => classScores[predictedClass.rawLabel] ?? 0.0;

  bool get hadImputedFeatures => imputedFeatures.isNotEmpty;
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

void main() {
  late ReflectionClassifier classifier;
  late Map<String, dynamic> golden;

  setUpAll(() {
    final modelJson = File('assets/ml/best_model.json').readAsStringSync();
    classifier = ReflectionClassifier.fromJsonString(modelJson);
    golden = jsonDecode(
      File('test/fixtures/best_model_golden.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('loads exact schema, classes, and 300 trees from best_model export', () {
    expect(classifier.treeCount, 300);
    expect(
      classifier.featureNames,
      equals(ReflectionFeatureVector.featureNames),
    );
    expect(
      classifier.classes,
      equals(['camera_lens', 'glass_bead', 'led', 'metal', 'mirror']),
    );
  });

  test('matches best_model.joblib predictions across all 40 golden cases', () {
    final cases = golden['cases'] as List<dynamic>;
    expect(cases.length, 40);

    for (final rawCase in cases) {
      final item = rawCase as Map<String, dynamic>;
      final name = item['name'] as String;
      final features = (item['features'] as List<dynamic>)
          .map((e) => e == null ? null : (e as num).toDouble())
          .toList(growable: false);
      final expectedClass = item['expected_class'] as String;
      final expectedProbs = (item['expected_probabilities'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(growable: false);

      final result = classifier.predict(
        ReflectionFeatureVector.fromList(features),
      );

      expect(
        result.predictedClass.rawLabel,
        expectedClass,
        reason: 'Class mismatch on golden case $name',
      );

      for (var i = 0; i < classifier.classes.length; i++) {
        final cls = classifier.classes[i];
        expect(
          result.classScores[cls]!,
          closeTo(expectedProbs[i], 1e-12),
          reason: 'Probability mismatch for $cls on $name',
        );
      }
    }
  });

  test('rejects invalid vector length and safely imputes NaN/Inf/null', () {
    expect(
      () => ReflectionFeatureVector.fromList([1.0, 2.0]),
      throwsArgumentError,
    );

    final nonFiniteResult = classifier.predict(
      const ReflectionFeatureVector(
        brightnessDiff: double.nan,
        glintArea: double.infinity,
        glintCircularity: double.negativeInfinity,
        glintAspectRatio: null,
        glintIntensity: 220.0,
        persistence: 0.7,
        angleConsistency: 0.6,
        motionMagnitude: 0.2,
      ),
    );

    expect(
      nonFiniteResult.imputedFeatures,
      equals([
        'brightness_diff',
        'glint_area',
        'glint_circularity',
        'glint_aspect_ratio',
      ]),
    );
    final scoreSum = nonFiniteResult.classScores.values.fold<double>(
      0.0,
      (a, b) => a + b,
    );
    expect(scoreSum, closeTo(1.0, 1e-9));
  });
}

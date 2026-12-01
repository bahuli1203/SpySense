import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spy_sense/core/ml/reflection_classifier.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

void main() {
  test('pure-Dart ReflectionClassifier matches best_model.joblib across all 1000 synthetic dataset rows', () {
    final modelJson = File('assets/ml/best_model.json').readAsStringSync();
    final classifier = ReflectionClassifier.fromJsonString(modelJson);

    final evalPayload = jsonDecode(
      File('test/fixtures/synthetic_dataset_eval.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final cases = evalPayload['cases'] as List<dynamic>;
    expect(cases.length, 1000);

    var correctVsTrue = 0;
    for (final raw in cases) {
      final item = raw as Map<String, dynamic>;
      final features = (item['features'] as List<dynamic>)
          .map((e) => e == null ? null : (e as num).toDouble())
          .toList(growable: false);
      final expectedPred = item['expected_pred'] as String;
      final expectedProbs = (item['expected_probs'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(growable: false);
      final trueLabel = item['true_label'] as String;

      final prediction = classifier.predict(
        ReflectionFeatureVector.fromList(features),
      );

      expect(
        prediction.predictedClass.rawLabel,
        expectedPred,
        reason: 'Prediction mismatch on ${item['sample_id']}',
      );

      for (var c = 0; c < classifier.classes.length; c++) {
        final cls = classifier.classes[c];
        expect(
          prediction.classScores[cls]!,
          closeTo(expectedProbs[c], 1e-12),
          reason: 'Probability mismatch for $cls on ${item['sample_id']}',
        );
      }

      if (prediction.predictedClass.rawLabel == trueLabel) {
        correctVsTrue++;
      }
    }

    expect(correctVsTrue, 918);
  });
}

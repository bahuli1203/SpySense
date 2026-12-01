import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

/// Pure-Dart RandomForest + SimpleImputer inference engine backed by the
/// lossless export of `best_model.joblib` (`assets/ml/best_model.json`).
class ReflectionClassifier {
  ReflectionClassifier._({
    required this.featureNames,
    required this.classes,
    required this.imputerMedians,
    required List<_DecisionTreeNodeData> trees,
  }) : _trees = trees;

  static const String defaultAssetPath = 'assets/ml/best_model.json';

  final List<String> featureNames;
  final List<String> classes;
  final List<double> imputerMedians;
  final List<_DecisionTreeNodeData> _trees;

  int get treeCount => _trees.length;

  /// Loads and parses the bundled model asset off the UI isolate.
  static Future<ReflectionClassifier> loadFromAsset([
    String assetPath = defaultAssetPath,
  ]) async {
    final rawJson = await rootBundle.loadString(assetPath);
    return compute(ReflectionClassifier.fromJsonString, rawJson);
  }

  /// Parses an exported `best_model.json` payload synchronously.
  factory ReflectionClassifier.fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid model JSON root object.');
    }

    final featureNames = (decoded['feature_names'] as List<dynamic>)
        .map((e) => e.toString())
        .toList(growable: false);
    if (featureNames.length != ReflectionFeatureVector.featureNames.length) {
      throw FormatException(
        'Unexpected feature count: ${featureNames.length}',
      );
    }
    for (var i = 0; i < featureNames.length; i++) {
      if (featureNames[i] != ReflectionFeatureVector.featureNames[i]) {
        throw FormatException(
          'Feature mismatch at index $i: ${featureNames[i]}',
        );
      }
    }

    final classes = (decoded['classes'] as List<dynamic>)
        .map((e) => e.toString())
        .toList(growable: false);
    final imputerMedians = (decoded['imputer_medians'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    if (imputerMedians.length != featureNames.length) {
      throw const FormatException('Imputer median length mismatch.');
    }

    final rawTrees = decoded['trees'] as List<dynamic>;
    final trees = <_DecisionTreeNodeData>[];
    for (final rawTree in rawTrees) {
      final treeMap = rawTree as Map<String, dynamic>;
      final left = (treeMap['l'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(growable: false);
      final right = (treeMap['r'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(growable: false);
      final feat = (treeMap['f'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(growable: false);
      final thresh = (treeMap['t'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(growable: false);

      final rawLeaves = treeMap['v'] as Map<String, dynamic>;
      final leaves = <int, List<double>>{};
      for (final entry in rawLeaves.entries) {
        leaves[int.parse(entry.key)] = (entry.value as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList(growable: false);
      }

      trees.add(
        _DecisionTreeNodeData(
          left: left,
          right: right,
          feature: feat,
          threshold: thresh,
          leaves: leaves,
        ),
      );
    }

    if (trees.isEmpty) {
      throw const FormatException('Exported model contains zero decision trees.');
    }

    return ReflectionClassifier._(
      featureNames: featureNames,
      classes: classes,
      imputerMedians: imputerMedians,
      trees: trees,
    );
  }

  /// Evaluates a single reflection candidate using exact SimpleImputer medians
  /// (cast to IEEE-754 float32 to match scikit-learn's internal Tree DTYPE)
  /// and 300-tree RandomForest leaf averaging.
  ReflectionPrediction predict(ReflectionFeatureVector vector) {
    final rawValues = vector.toList();
    final imputed = Float32List(featureNames.length);
    final imputedNames = <String>[];

    for (var i = 0; i < rawValues.length; i++) {
      final val = rawValues[i];
      if (val == null || val.isNaN || val.isInfinite) {
        imputed[i] = imputerMedians[i];
        imputedNames.add(featureNames[i]);
      } else {
        imputed[i] = val;
      }
    }

    final accum = List<double>.filled(classes.length, 0.0);
    for (final tree in _trees) {
      final leafProbs = tree.evaluate(imputed);
      for (var c = 0; c < classes.length; c++) {
        accum[c] += leafProbs[c];
      }
    }

    final nTrees = _trees.length.toDouble();
    final classScores = <String, double>{};
    var bestIdx = 0;
    var bestScore = -1.0;

    for (var c = 0; c < classes.length; c++) {
      final meanProb = accum[c] / nTrees;
      classScores[classes[c]] = meanProb;
      if (meanProb > bestScore) {
        bestScore = meanProb;
        bestIdx = c;
      }
    }

    return ReflectionPrediction(
      predictedClass: ReflectionClass.fromRawLabel(classes[bestIdx]),
      classScores: classScores,
      imputedFeatures: imputedNames,
      nEstimators: _trees.length,
    );
  }
}

class _DecisionTreeNodeData {
  const _DecisionTreeNodeData({
    required this.left,
    required this.right,
    required this.feature,
    required this.threshold,
    required this.leaves,
  });

  final List<int> left;
  final List<int> right;
  final List<int> feature;
  final List<double> threshold;
  final Map<int, List<double>> leaves;

  List<double> evaluate(Float32List x) {
    var node = 0;
    while (left[node] != -1 && right[node] != -1) {
      final fIdx = feature[node];
      if (x[fIdx] <= threshold[node]) {
        node = left[node];
      } else {
        node = right[node];
      }
    }
    final leaf = leaves[node];
    if (leaf == null) {
      throw StateError('Missing leaf probability vector at node $node.');
    }
    return leaf;
  }
}

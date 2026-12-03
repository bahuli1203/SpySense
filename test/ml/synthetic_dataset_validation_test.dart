import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

void main() {
  test('bundled TorchScript model and model_config.json are present and valid', () {
    final modelFile = File('assets/ml/best_model.torchscript.pt');
    final configFile = File('assets/ml/model_config.json');

    expect(modelFile.existsSync(), isTrue);
    expect(modelFile.lengthSync(), greaterThan(1000000));
    expect(configFile.existsSync(), isTrue);

    final config = CameraModelConfig.fromJsonString(configFile.readAsStringSync());
    expect(config.modelName, 'efficientnet_b0');
    expect(config.numClasses, 13);
    expect(config.confidenceThreshold, 0.45);
  });
}

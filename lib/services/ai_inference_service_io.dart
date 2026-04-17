import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import 'ai_inference_types.dart';

class AIInferenceService {
  Interpreter? _interpreter;
  bool _isInitialized = false;

  Future<void> initialize() async {
    if (_isInitialized) return;
    try {
      final options = InterpreterOptions();
      _interpreter = await Interpreter.fromAsset('pulse_ai.tflite', options: options);
      _isInitialized = true;
    } catch (e) {
      debugPrint('ML Model could not load physically (continuing with synthetic rule engine): $e');
    }
  }

  /// Evaluates signal features using either the loaded ML model or a hybrid synthetic engine
  AIDataResult analyzeFeatures({
    required List<double> normalizedWaveform,
    required double baseBpm,
    required double rmssd,
    required double rawAmplitude,
  }) {
    if (_interpreter != null) {
      // --- ML TENSOR INFERENCE PATHWAY ---
      // Convert waveform to tensor input format expected by the model.
      final inputTensor = [normalizedWaveform];

      // We expect [1, 3] output array: [BPM_offset, Quality, Stress_Score]
      final List<List<double>> outputTensor = List.generate(1, (_) => List.filled(3, 0.0));

      try {
        _interpreter!.run(inputTensor, outputTensor);

        final refinedBpm = baseBpm + outputTensor[0][0];
        final quality = outputTensor[0][1].clamp(0.0, 1.0);
        final stressValue = outputTensor[0][2];

        String stress;
        if (stressValue > 0.7) {
          stress = "High";
        } else if (stressValue > 0.3) {
          stress = "Medium";
        } else {
          stress = "Low";
        }

        return AIDataResult(
          refinedBpm: refinedBpm,
          signalQuality: quality,
          stressLevel: stress,
        );
      } catch (e) {
        debugPrint('TFLite Execution Error: $e');
      }
    }

    // --- HYBRID RULE-BASED ML BACKUP ENGINE ---
    double signalQuality = 1.0;
    if (rawAmplitude < 0.5) signalQuality -= 0.3;
    if (rawAmplitude > 10.0) signalQuality -= 0.5;

    double variance = 0;
    if (normalizedWaveform.isNotEmpty) {
      double mean = normalizedWaveform.reduce((a, b) => a + b) / normalizedWaveform.length;
      variance = normalizedWaveform.map((x) => math.pow(x - mean, 2)).reduce((a, b) => a + b) / normalizedWaveform.length;
    }
    if (variance < 0.01) signalQuality -= 0.4;

    signalQuality = signalQuality.clamp(0.01, 1.0);

    double refinedBpm = baseBpm;
    if (signalQuality < 0.5) {
      refinedBpm = (baseBpm + 75.0) / 2.0;
    }

    String stress = "Medium";
    if (rmssd > 0) {
      if (rmssd < 20.0) {
        stress = "High";
      } else if (rmssd > 45.0) {
        stress = "Low";
      }
    }

    return AIDataResult(
      refinedBpm: refinedBpm,
      signalQuality: signalQuality,
      stressLevel: stress,
    );
  }

  void dispose() {
    _interpreter?.close();
  }
}

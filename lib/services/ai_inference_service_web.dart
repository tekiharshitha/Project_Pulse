import 'dart:math' as math;
import 'ai_inference_types.dart';

/// Web-safe implementation: does not import dart:ffi or tflite_flutter.
/// Uses the hybrid rule-based engine only.
class AIInferenceService {
  Future<void> initialize() async {
    // Nothing to initialize on web; model execution is not supported here.
    return;
  }

  AIDataResult analyzeFeatures({
    required List<double> normalizedWaveform,
    required double baseBpm,
    required double rmssd,
    required double rawAmplitude,
  }) {
    // Hybrid rule-based ML Backup Engine (same heuristics as native)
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
    // nothing to dispose on web
  }
}

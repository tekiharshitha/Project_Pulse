class AIDataResult {
  final double refinedBpm;
  final double signalQuality; // 0.0 to 1.0
  final String stressLevel; // "Low", "Medium", "High"

  AIDataResult({
    required this.refinedBpm,
    required this.signalQuality,
    required this.stressLevel,
  });
}

// Conditional export: pick the native implementation on non-web targets.
export 'ai_inference_service_io.dart'
  if (dart.library.html) 'ai_inference_service_web.dart';

export 'ai_inference_types.dart';

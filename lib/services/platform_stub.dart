// Conditional export: pick the IO implementation when dart:io is available,
// otherwise use the web stub.
export 'platform_stub_io.dart'
  if (dart.library.html) 'platform_stub_web.dart';

// Access point for the sherpa-onnx local speech engine inside the vendored
// memex app (Smart Gen pane).
//
// The real engine is phone-only — it binds through dart:ffi, which does not
// exist on the web platform. The conditional export keeps the web build
// compiling: on phones the engine is fully available, on web the stub answers
// with a visible UnsupportedError at the call site (caught by the services'
// existing error paths), so local transcription is honestly unavailable
// rather than silently broken.
export 'sherpa_stub.dart' if (dart.library.ffi) 'sherpa_native.dart';

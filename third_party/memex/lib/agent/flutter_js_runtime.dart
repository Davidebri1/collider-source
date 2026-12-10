// Conditional access to the phone-only JavaScript runtime (QuickJS on
// Android/Linux/Windows, JavaScriptCore on iOS/macOS via flutter_js).
//
// The native engines bind through dart:ffi, which does not exist on the web
// platform. On web the stub answers with a visible failure result at the call
// site — file-system Skills report that JavaScript execution runs on the
// phone build — instead of failing the compile.
export 'flutter_js_runtime_stub.dart'
    if (dart.library.ffi) 'flutter_js_runtime_native.dart';

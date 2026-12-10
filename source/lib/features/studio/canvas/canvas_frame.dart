/// The canvas page is a webview on a phone and an iframe on the web. Both
/// speak the same protocol, so the module never has to know which one it is
/// running on.
library;

export 'canvas_frame_web.dart' if (dart.library.io) 'canvas_frame_native.dart';

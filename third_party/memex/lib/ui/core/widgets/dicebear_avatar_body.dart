// Conditional avatar body: the phone path reads the cached SVG file back
// through dart:io; the web path has no local file cache (dart:io is a stub
// there) and renders straight from the DiceBear URL.
export 'dicebear_avatar_body_web.dart'
    if (dart.library.ffi) 'dicebear_avatar_body_native.dart';

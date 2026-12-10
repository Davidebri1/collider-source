import 'dart:io' as io;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Web-safe view of dart:io's Platform.
///
/// dart:io is not available on the web target: Platform._operatingSystem
/// throws "Unsupported operation" for every read, including Platform.isIOS
/// and Platform.isAndroid. Upstream memex reads those in many places, so
/// every read is routed through this helper. On the web the platform answers
/// are the safe ones (not iOS, not Android, 'web', '/'), which makes the
/// device-only branches inert instead of crashing the host app.
class MavisPlatform {
  MavisPlatform._();

  static bool get isIOS => kIsWeb ? false : io.Platform.isIOS;
  static bool get isAndroid => kIsWeb ? false : io.Platform.isAndroid;
  static bool get isMacOS => kIsWeb ? false : io.Platform.isMacOS;
  static bool get isLinux => kIsWeb ? false : io.Platform.isLinux;
  static bool get isWindows => kIsWeb ? false : io.Platform.isWindows;
  static bool get isFuchsia => kIsWeb ? false : io.Platform.isFuchsia;
  static String get operatingSystem => kIsWeb ? 'web' : io.Platform.operatingSystem;
  static String get pathSeparator => kIsWeb ? '/' : io.Platform.pathSeparator;
  static Map<String, String> get environment =>
      kIsWeb ? const <String, String>{} : io.Platform.environment;
  static String get version => kIsWeb ? '' : io.Platform.version;
}

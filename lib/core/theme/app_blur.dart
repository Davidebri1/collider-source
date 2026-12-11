import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's one blur switch.
///
/// Every blur filter in Mavis is built by [AppBlur.filter]. No screen decides
/// its own blur strength any more, so one checkbox turns all of them off in
/// the same frame.
class AppBlur {
  AppBlur._();

  static const String _prefsKey = 'mavis.blur.enabled';

  /// Master switch. false = no blur anywhere in the app.
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  /// Read the saved choice. Call once before the first frame.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_prefsKey);
      if (saved != null) enabled.value = saved;
    } on Object {
      // No stored preference is not a failure: blur stays on.
    }
  }

  /// Flip the switch and remember it.
  static Future<void> set(bool on) async {
    enabled.value = on;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsKey, on);
    } on Object {
      // The switch still works for this session if the write fails.
    }
  }

  /// The only blur filter constructor in the app.
  static ui.ImageFilter filter({
    required double sigmaX,
    required double sigmaY,
    ui.TileMode? tileMode,
  }) {
    final mode = tileMode ?? ui.TileMode.clamp;
    if (!enabled.value) {
      // Zero sigma: the engine skips the blur pass entirely.
      return ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0, tileMode: mode);
    }
    return ui.ImageFilter.blur(sigmaX: sigmaX, sigmaY: sigmaY, tileMode: mode);
  }
}

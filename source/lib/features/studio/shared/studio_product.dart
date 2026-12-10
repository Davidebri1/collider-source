import 'package:flutter/material.dart';

import '../studio_module.dart';
import 'studio_intake.dart';

/// Contract for a Studio product module.
///
/// A module owns its *content and its own menu*; the container owns the
/// window chrome and the selector. Each module gets its own file intake
/// (filtered to its own formats) and its own toolbar inside `buildSurface`.
abstract class StudioProductModule implements StudioProduct {
  /// Formats this module's intake accepts.
  List<String> get acceptedExtensions;

  /// The module's toolbar + body. Must handle its own empty state (offer an
  /// "Open file" affordance) and its own menus.
  @override
  Widget buildSurface(BuildContext context);

  /// Open one file, surfacing a readable message on failure. Returns null if
  /// the user cancelled. Parsing is the caller's job, so this stays generic.
  static Future<StudioFile?> openFile(BuildContext context, List<String> extensions) async {
    try {
      return await StudioIntake.pick(extensions: extensions);
    } on StudioIntakeException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return null;
    }
  }

  /// Open several files at once (PDF merge).
  static Future<List<StudioFile>> openFiles(BuildContext context, List<String> extensions) async {
    try {
      return await StudioIntake.pickMany(extensions: extensions);
    } on StudioIntakeException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return const [];
    }
  }
}
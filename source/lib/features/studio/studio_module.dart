import 'package:flutter/material.dart';

/// The Studio products. Each is a self-contained module with its own
/// file intake and its own menu bar; this enum is only the selector's index.
enum StudioModule { docs, pdf, sheets, canvas }

extension StudioModuleMeta on StudioModule {
  String get id => switch (this) {
        StudioModule.docs => 'docs',
        StudioModule.pdf => 'pdf',
        StudioModule.sheets => 'sheets',
        StudioModule.canvas => 'canvas',
      };

  /// One word. An icon alone is ambiguous in a launcher.
  String get label => switch (this) {
        StudioModule.docs => 'Writer',
        StudioModule.pdf => 'PDF',
        StudioModule.sheets => 'Sheets',
        StudioModule.canvas => 'Canvas',
      };

  String get tagline => switch (this) {
        StudioModule.docs => 'Rich documents',
        StudioModule.pdf => 'Read, annotate, OCR',
        StudioModule.sheets => 'Formulas and data',
        StudioModule.canvas => 'Draw and sketch',
      };

  IconData get icon => switch (this) {
        StudioModule.docs => Icons.description_rounded,
        StudioModule.pdf => Icons.picture_as_pdf_rounded,
        StudioModule.sheets => Icons.grid_on_rounded,
        StudioModule.canvas => Icons.draw_rounded,
      };

  /// Top and bottom of the module's colour fill, matching AppsPopupPane's
  /// gradient discs so the two launchers read as one system.
  List<Color> get colors => switch (this) {
        StudioModule.docs => const [Color(0xFF93C5FD), Color(0xFF1D4ED8)],
        StudioModule.pdf => const [Color(0xFFFCA5A5), Color(0xFFB91C1C)],
        StudioModule.sheets => const [Color(0xFF6EE7B7), Color(0xFF047857)],
        StudioModule.canvas => const [Color(0xFFC4B5FD), Color(0xFF6D28D9)],
      };
}

/// One Studio product. Implemented once per module.
abstract class StudioProduct {
  StudioModule get module;

  /// The module's own UI. Built lazily by the container and kept alive while
  /// the user moves between modules so an unsaved document survives a trip to
  /// Sheets and back.
  Widget buildSurface(BuildContext context);
}
import 'package:flutter/material.dart';

import '../shared/studio_product.dart';
import '../studio_module.dart';
import 'canvas_controller.dart';

/// Formats the Canvas module opens.
const canvasAcceptedExtensions = ['json', 'png', 'jpg', 'jpeg', 'svg'];

/// The Studio "Canvas" product.
///
/// The drawing itself lives in a web page (a vendored Fabric.js canvas); this
/// module owns the Studio side of that: the document, the file intake, the
/// toolbar and the save/share path.
class CanvasModule implements StudioProductModule {
  @override
  StudioModule get module => StudioModule.canvas;

  @override
  List<String> get acceptedExtensions => canvasAcceptedExtensions;

  @override
  Widget buildSurface(BuildContext context) => const CanvasController();
}

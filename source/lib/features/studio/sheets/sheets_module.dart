import 'package:flutter/material.dart';

import '../shared/studio_product.dart';
import '../studio_module.dart';
import 'sheets_controller.dart';

/// The Studio "Sheets" product.
///
/// The container keeps this surface alive with a GlobalKey, so all document
/// state lives in [SheetsController] rather than in this object. This class is
/// only the identity the container addresses: which module it is, which files
/// it accepts, and what to build.
class SheetsModule implements StudioProductModule {
  @override
  StudioModule get module => StudioModule.sheets;

  @override
  List<String> get acceptedExtensions => sheetsAcceptedExtensions;

  @override
  Widget buildSurface(BuildContext context) => const SheetsController();
}
import 'package:flutter/widgets.dart';

import '../shared/studio_product.dart';
import '../studio_module.dart';
import 'docs_surface.dart';

/// Studio's Writer.
///
/// Deliberately stateless: the container keeps one of these alive with a
/// GlobalKey, and all the state that must survive a trip to Sheets and back —
/// the Quill controller, the session, the open document — lives in
/// [DocsSurface], which sits under that key for the module's lifetime.
class DocsModule implements StudioProductModule {
  @override
  StudioModule get module => StudioModule.docs;

  @override
  List<String> get acceptedExtensions => const [
    'docx',
    'txt',
    'md',
    'markdown',
    'html',
    'htm',
    'json',
  ];

  @override
  Widget buildSurface(BuildContext context) => const DocsSurface();
}

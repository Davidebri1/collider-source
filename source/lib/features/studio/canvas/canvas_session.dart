import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../shared/studio_intake.dart';
import '../shared/studio_session.dart';

/// The working drawing inside the Canvas module.
///
/// The document is the page's own JSON (Fabric's format). It is what the page
/// restores from, what the module saves as a drawing, and what an opened
/// `.json` file contains. The rendered PNG is kept beside it so a save or a
/// share does not have to wait for a re-render.
class CanvasSession extends StudioSession {
  String? _document;
  Uint8List? _png;

  /// The document as the page stores it.
  String? get document => _document;

  /// The last rendered PNG, if the page has produced one.
  Uint8List? get png => _png;

  /// The base class asks for its own payload to decide whether a document is
  /// open. This module keeps the drawing in its own field, so it answers for
  /// itself: the sheet counts as open once there is a document or a file.
  @override
  SessionKind get kind {
    if (_document == null && fileName == null) return SessionKind.empty;
    return dirty ? SessionKind.dirty : SessionKind.opened;
  }

  /// Start a blank sheet.
  void startBlank() {
    _document = null;
    _png = null;
    reset();
  }

  /// The page changed: keep the document and the render.
  void update(String document, {Uint8List? png}) {
    _document = document;
    if (png != null) _png = png;
    touch();
  }

  /// A render arrived from the page. The document itself has not changed, so
  /// this does not mark the sheet dirty.
  void setPng(Uint8List png) => _png = png;

  @override
  void adopt(StudioFile file, Object? payload) {
    super.adopt(file, payload);
    _document = payload is String ? payload : null;
    _png = null;
  }

  @override
  Future<Uint8List> serialize() async {
    final png = _png;
    if (png != null) return png;
    final doc = _document;
    if (doc != null) return Uint8List.fromList(utf8.encode(doc));
    return Uint8List(0);
  }
}

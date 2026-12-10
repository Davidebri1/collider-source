import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_quill/quill_delta.dart';

import '../shared/studio_session.dart';

/// The Writer's [StudioSession].
///
/// The base session owns naming, dirtiness and the autosave timer; the one
/// thing it cannot know is what this module's content serialises to. For
/// Writer that is the Quill Delta as UTF-8 JSON — deliberately the same shape
/// the `.json` export writes, so a recovered autosave reloads straight into
/// `Document.fromJson` with no conversion step.
class DocsSession extends StudioSession {
  DocsSession(this._readDelta);

  /// Read lazily so the session never holds a stale snapshot of the document:
  /// the autosave timer fires on its own clock, not on an edit boundary.
  final Delta Function() _readDelta;

  @override
  Future<Uint8List> serialize() async {
    try {
      return Uint8List.fromList(utf8.encode(jsonEncode(_readDelta().toJson())));
    } catch (_) {
      // Autosave runs inside a plain Timer. Throwing here would take the whole
      // editor down for a formatting problem, so an empty result simply
      // means "nothing to write this tick".
      return Uint8List(0);
    }
  }
}

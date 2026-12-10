import 'dart:async';
import 'dart:convert';
import 'dart:io';

// foundation re-exports Uint8List, so no dart:typed_data import is needed.
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'studio_intake.dart';

/// What a module is holding right now.
enum SessionKind { empty, opened, dirty }

/// The working document inside one Studio module.
///
/// Three modules, one lifecycle: open a file, edit it, it becomes dirty, you
/// save it out or share it. Rather than write this three times, each module
/// owns only its own *content* (a Delta, a PDF byte list, a grid) and inherits
/// naming, dirtiness and persistence from here.
///
/// Abstract because every module must say how its content serialises.
abstract class StudioSession extends ChangeNotifier {
  String? _fileName;
  Uint8List? _originalBytes;

  /// The module's own opaque serialisation of the current content.
  Object? _payload;

  bool _dirty = false;
  Timer? _autosave;

  /// Where autosave writes while the document is open.
  File? _autosaveFile;

  SessionKind get kind {
    if (_fileName == null && _payload == null) return SessionKind.empty;
    return _dirty ? SessionKind.dirty : SessionKind.opened;
  }

  String? get fileName => _fileName;
  bool get dirty => _dirty;
  Object? get payload => _payload;

  /// Display title: the file name, or an untitled placeholder.
  String get title => _fileName ?? 'Untitled';

  /// Bytes as they were when the file was opened — used for "revert".
  Uint8List? get originalBytes => _originalBytes;

  /// Called after a successful save; clears the dirty flag.
  void markSaved(Uint8List bytes, {String? name}) {
    _originalBytes = bytes;
    _dirty = false;
    if (name != null) _fileName = name;
    _cancelAutosave();
    notifyListeners();
  }

  /// Adopt an opened file. [payload] is the module's parsed form.
  void adopt(StudioFile file, Object? payload) {
    _fileName = file.name;
    _originalBytes = file.bytes;
    _payload = payload;
    _dirty = false;
    _cancelAutosave();
    notifyListeners();
  }

  /// New blank document.
  void reset() {
    _fileName = null;
    _originalBytes = null;
    _payload = null;
    _dirty = false;
    _cancelAutosave();
    notifyListeners();
  }

  /// The module called setState on its content.
  void touch() {
    _dirty = true;
    _scheduleAutosave();
    notifyListeners();
  }

  /// Mark clean without writing bytes — for changes that are reversible
  /// (undo back to the opened state).
  void markClean() {
    _dirty = false;
    notifyListeners();
  }

  /// Ask the module to hand over its current bytes. Implemented per module.
  Future<Uint8List> serialize();

  /// Autosave every few seconds while dirty, so a crash or a swipe away does
  /// not lose work. Uses the OS app-support directory; nothing leaves device.
  void _scheduleAutosave() {
    _autosave?.cancel();
    _autosave = Timer(const Duration(seconds: 4), () => _writeAutosave());
  }

  Future<void> _writeAutosave() async {
    try {
      final bytes = await serialize();
      if (bytes.isEmpty) return;
      final dir = await getApplicationSupportDirectory();
      final folder = Directory('${dir.path}/collider_studio');
      if (!await folder.exists()) await folder.create(recursive: true);
      final safe = (_fileName ?? 'untitled').replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final f = File('${folder.path}/$safe.studio');
      await f.writeAsBytes(bytes, flush: true);
      _autosaveFile = f;
    } catch (_) {
      // Autosave is a safety net, never a hard failure.
    }
  }

  /// The autosave file for the current document, if one exists.
  File? get autosaveFile => _autosaveFile;

  Future<void> disposeSession() async {
    _cancelAutosave();
    if (_dirty) await _writeAutosave();
    super.dispose();
  }

  void _cancelAutosave() {
    _autosave?.cancel();
    _autosave = null;
  }

  // ---- plain-text helpers shared by intake/export ----
  static String decodeText(Uint8List bytes) {
    // Strip a UTF-8 BOM if present; otherwise editors show a stray glyph.
    if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3));
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      // Fall back to latin1 so a mis-encoded file still opens as text.
      return latin1.decode(bytes);
    }
  }
}
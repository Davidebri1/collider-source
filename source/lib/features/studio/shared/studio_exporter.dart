import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Getting bytes out of Studio: write to a real file, hand it to the system
/// share sheet, or open it in the platform viewer.
///
/// Every module exports through here so the "Save" / "Share" / "Open in" trio
/// behaves identically across Writer, PDF and Sheets.
class StudioExporter {
  /// Write [bytes] to a file named [name] in the app's documents directory.
  /// Returns the file so the caller can open or share it.
  static Future<File> writeToDocuments(Uint8List bytes, String name) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/Studio');
    if (!await folder.exists()) await folder.create(recursive: true);

    // Never let a user-supplied name escape the folder.
    final safe = _sanitize(name);
    final f = File('${folder.path}/$safe');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  /// Everything exported this session, newest first — the Studio Files view
  /// and the "Recent exports" menu both read this.
  static Future<List<File>> listExports() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory('${dir.path}/Studio');
      if (!await folder.exists()) return const [];
      final files = await folder
          .list()
          .where((e) => e is File)
          .cast<File>()
          .toList();
      files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      return files;
    } catch (_) {
      return const [];
    }
  }

  /// Open in the platform viewer (Quick Look / Files / whatever is default).
  static Future<bool> openInViewer(File f) async {
    try {
      final res = await OpenFilex.open(f.path);
      return res.type == ResultType.done;
    } catch (_) {
      return false;
    }
  }

  /// System share sheet.
  static Future<void> share(File f, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path)],
        subject: subject,
      ),
    );
  }

  /// Delete an exported file.
  static Future<bool> delete(File f) async {
    try {
      if (await f.exists()) {
        await f.delete();
        return true;
      }
    } catch (_) {}
    return false;
  }

  static String _sanitize(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'untitled' : cleaned;
  }
}
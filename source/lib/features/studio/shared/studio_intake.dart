import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// A file the user brought into Studio, held in memory.
///
/// Studio works on bytes rather than paths: the same session is used on a
/// phone (where a picked file is a cache copy that the OS may delete) and on
/// desktop, and every module needs to read the bytes more than once.
class StudioFile {
  final String name;
  final Uint8List bytes;

  /// Lowercased extension without the dot, e.g. `pdf`, `docx`, `xlsx`.
  /// Empty when the file has no extension.
  final String extension;

  int get sizeBytes => bytes.length;

  double get sizeMb => bytes.length / (1024 * 1024);

  StudioFile({required this.name, required this.bytes})
      : extension = _extOf(name);

  static String _extOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  /// `.pdf` / `.docx` — for building a suggested filename on Save As.
  String get extensionSuffix => extension.isEmpty ? '' : '.$extension';
}

/// File intake for all three modules.
///
/// Each module filters by its own formats but shares one code path, so a
/// future module gets uploads for free and there is exactly one place that
/// knows how the platform hands back a file.
class StudioIntake {
  /// Returns null when the user cancels. Throws [StudioIntakeException] when
  /// the pick succeeds but the file cannot be read.
  static Future<StudioFile?> pick({
    required List<String> extensions,
    String? dialogTitle,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: extensions.isEmpty ? FileType.any : FileType.custom,
      allowedExtensions: extensions.isEmpty ? null : extensions,
      allowMultiple: false,
      withData: true,
    );

    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.first;

    Uint8List? bytes = picked.bytes;
    // `withData: true` can still hand back a path-only result for very large
    // files on some platforms; fall back to reading it ourselves.
    if (bytes == null && picked.path != null) {
      bytes = await File(picked.path!).readAsBytes();
    }
    if (bytes == null) {
      throw const StudioIntakeException('That file could not be read.');
    }

    return StudioFile(name: picked.name, bytes: bytes);
  }

  /// Several files at once — used by the PDF module's merge.
  static Future<List<StudioFile>> pickMany({
    required List<String> extensions,
    String? dialogTitle,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: extensions.isEmpty ? FileType.any : FileType.custom,
      allowedExtensions: extensions.isEmpty ? null : extensions,
      allowMultiple: true,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return const [];

    final out = <StudioFile>[];
    for (final picked in result.files) {
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        try {
          bytes = await File(picked.path!).readAsBytes();
        } catch (_) {
          continue;
        }
      }
      if (bytes == null) continue;
      out.add(StudioFile(name: picked.name, bytes: bytes));
    }
    return out;
  }

  /// Human-readable size for a file, matching the Files app's units.
  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class StudioIntakeException implements Exception {
  final String message;
  const StudioIntakeException(this.message);
  @override
  String toString() => message;
}

/// Format filters per module, kept next to the enum so adding a module keeps
/// its accepted formats in one obvious place.
class StudioFormats {
  static const docs = ['docx', 'txt', 'md', 'markdown', 'html', 'htm', 'json'];
  static const pdf = ['pdf'];
  static const sheets = ['xlsx', 'xls', 'csv', 'ods'];

  static List<String> forModule(String id) => switch (id) {
        'docs' => docs,
        'pdf' => pdf,
        'sheets' => sheets,
        _ => const [],
      };
}
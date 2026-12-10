// Web: there is no documents folder, so the browser is handed the bytes. A
// save becomes a download under the drawing's own name; a share goes to the
// Web Share API, which the browser falls back to a download when it has no
// share sheet of its own.
import 'dart:typed_data';

import 'package:collider_flutter/core/files/file_blobs.dart';
import 'package:share_plus/share_plus.dart';

class CanvasExport {
  CanvasExport._();

  /// Save [bytes] under [name]. Returns the name the file was saved as.
  static Future<String> save(Uint8List bytes, String name) async {
    await FileBlobs.openExternal(name, bytes, _mimeOf(name));
    return name;
  }

  /// Hand [bytes] to the browser's share sheet.
  static Future<void> share(Uint8List bytes, String name) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: name, mimeType: _mimeOf(name))],
      ),
    );
  }

  static String _mimeOf(String name) {
    final ext = name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toLowerCase() : '';
    return switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'svg' => 'image/svg+xml',
      'json' => 'application/json',
      _ => 'application/octet-stream',
    };
  }
}

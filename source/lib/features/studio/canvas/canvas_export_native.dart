// iOS / Android: a saved drawing lands in the app's documents folder, and a
// shared drawing goes through the system share sheet.
import 'dart:typed_data';

import '../shared/studio_exporter.dart';

class CanvasExport {
  CanvasExport._();

  /// Save [bytes] under [name]. Returns the name the file was saved as.
  static Future<String> save(Uint8List bytes, String name) async {
    final file = await StudioExporter.writeToDocuments(bytes, name);
    return file.uri.pathSegments.last;
  }

  /// Hand [bytes] to the system share sheet.
  static Future<void> share(Uint8List bytes, String name) async {
    final file = await StudioExporter.writeToDocuments(bytes, name);
    await StudioExporter.share(file);
  }
}

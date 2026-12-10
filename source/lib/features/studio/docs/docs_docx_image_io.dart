import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Write a picture carried by a `.docx` into the app's media folder and
/// return its path.
///
/// One unreadable picture must not cost the person their document, so every
/// failure here is swallowed and reported as "no path".
Future<String?> writeDocxImage(Uint8List bytes, String name) async {
  try {
    final support = await getApplicationSupportDirectory();
    final folder = Directory('${support.path}/collider_studio/media');
    if (!await folder.exists()) await folder.create(recursive: true);
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final file =
        File('${folder.path}/docx_${_seq++}_${safe.isEmpty ? 'image' : safe}');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } on Object {
    return null;
  }
}

/// Keeps two pictures with the same name from overwriting each other.
int _seq = 0;

/// Read a picture back out of app storage.
Future<Uint8List?> readDocxImage(String path) async {
  try {
    final File file = File(path);
    if (!file.existsSync()) return null;
    final Uint8List bytes = await file.readAsBytes();
    return bytes.isEmpty ? null : bytes;
  } on Object {
    return null;
  }
}

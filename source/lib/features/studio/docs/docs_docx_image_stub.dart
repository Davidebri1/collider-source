import 'dart:typed_data';

/// The web has no file system to write a picture into.
///
/// The import still succeeds: the text, the headings, the lists and the
/// tables all arrive, and only the pictures are left out.
Future<String?> writeDocxImage(Uint8List bytes, String name) async => null;

/// The web has no file system to read a picture from.
Future<Uint8List?> readDocxImage(String path) async => null;

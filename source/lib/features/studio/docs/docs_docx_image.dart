import 'dart:typed_data';

import 'docs_docx_image_stub.dart'
    if (dart.library.io) 'docs_docx_image_io.dart' as impl;

/// Write a picture carried by a `.docx` into app storage and return its path,
/// or null when this platform cannot.
///
/// A `.docx` keeps its pictures inside the package, so an import has to put
/// them somewhere the editor can show. On a platform with a file system that
/// is app storage; on the web there is nowhere to put them, so the picture is
/// left out and the rest of the document still imports.
Future<String?> writeDocxImage(Uint8List bytes, String name) =>
    impl.writeDocxImage(bytes, name);

/// Read a picture back out of app storage so it can be embedded in a `.docx`.
///
/// Returns null when this platform has no file system, or when the file has
/// gone; the export then leaves the picture out rather than failing.
Future<Uint8List?> readDocxImage(String path) => impl.readDocxImage(path);

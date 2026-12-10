/// Getting a drawing out of the Canvas module.
///
/// A phone writes the file into the app's documents folder and hands it to
/// the system share sheet. A browser has no documents folder, so it hands
/// the bytes to the browser instead: a download for a save, the share sheet
/// for a share. Same call either way.
export 'canvas_export_web.dart' if (dart.library.io) 'canvas_export_native.dart';

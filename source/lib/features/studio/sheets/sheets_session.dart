import 'dart:typed_data';

import '../shared/studio_intake.dart';
import '../shared/studio_session.dart';
import 'io/xlsx_codec.dart';
import 'model/workbook.dart';

/// The Sheets module's session.
///
/// Studio hands every module the same lifecycle — adopt, edit, dirty, save —
/// so this only has to say how a workbook becomes bytes. `serialize` is also
/// what autosave calls every few seconds, so it must never throw and must be
/// cheap enough to run on a background timer.
class SheetsSession extends StudioSession {
  /// The live workbook, or null when nothing is open.
  Workbook? workbook;

  /// Set once a file has been decoded, so a failed open can roll back.
  Workbook? adoptWorkbook(StudioFile file, Workbook wb) {
    workbook = wb;
    adopt(file, wb);
    return wb;
  }

  void newWorkbook(Workbook wb) {
    workbook = wb;
    reset();
  }

  @override
  Future<Uint8List> serialize() async {
    final wb = workbook;
    if (wb == null) return Uint8List(0);
    try {
      return XlsxCodec.save(wb) ?? Uint8List(0);
    } catch (_) {
      // Autosave and Save both go through here; a failure must not take the
      // surface down with it.
      return Uint8List(0);
    }
  }
}
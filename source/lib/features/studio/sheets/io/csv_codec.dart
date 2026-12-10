import 'dart:convert';
import 'dart:typed_data';

import '../model/cell.dart';
import '../model/workbook.dart';

/// CSV import/export.
///
/// RFC 4180 quoting: a field may be wrapped in `"`, a `""` inside is a literal
/// quote, and newlines are only structural outside quotes. Newlines inside a
/// quoted field are supported because real exports contain them.
class CsvCodec {
  static List<List<String>> parseRows(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var i = 0;
    var sawContent = false;

    void endField() {
      row.add(field.toString());
      field.clear();
    }

    void endRow() {
      endField();
      rows.add(row);
      row = <String>[];
      sawContent = false;
    }

    while (i < text.length) {
      final ch = text[i];

      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i += 2;
            continue;
          }
          inQuotes = false;
          i++;
          continue;
        }
        field.write(ch);
        i++;
        continue;
      }

      if (ch == '"') {
        inQuotes = true;
        sawContent = true;
        i++;
        continue;
      }
      if (ch == ',') {
        endField();
        sawContent = true;
        i++;
        continue;
      }
      if (ch == '\r') {
        if (i + 1 < text.length && text[i + 1] == '\n') i++;
        endRow();
        i++;
        continue;
      }
      if (ch == '\n') {
        endRow();
        i++;
        continue;
      }
      field.write(ch);
      sawContent = true;
      i++;
    }

    if (field.isNotEmpty || row.isNotEmpty || sawContent) endRow();
    return rows;
  }

  /// Replace the contents of the workbook's active sheet with the CSV.
  static void load(Uint8List bytes, Workbook wb, {String sheetName = 'Sheet1'}) {
    final text = decodeText(bytes);
    final rows = parseRows(text);
    final sheet = wb.active;
    sheet.clearAll();

    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final raw = row[c];
        if (raw.isEmpty) continue;
        sheet.write(r, c, parseCellInput(raw));
      }
    }
    if (wb.length == 1) wb.renameSheet(0, sheetName);
  }

  /// Serialise one sheet to CSV text. The active sheet is what a user means
  /// by "export CSV" — a workbook has many sheets, a CSV has one.
  static String encode(SheetModel sheet) {
    final rowCount = sheet.rowCount;
    final colCount = sheet.columnCount;
    if (rowCount == 0 || colCount == 0) return '';

    final buf = StringBuffer();
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < colCount; c++) {
        if (c > 0) buf.write(',');
        buf.write(_escape(sheet.read(r, c).display));
      }
      buf.write('\r\n');
    }
    return buf.toString();
  }

  static String _escape(String value) {
    final needsQuotes =
        value.contains(',') || value.contains('"') || value.contains('\n') || value.contains('\r');
    if (!needsQuotes) return value;
    return '"${value.replaceAll('"', '""')}"';
  }

  /// BOM-aware decode with a latin1 fallback, so a mis-encoded export still
  /// opens as readable text instead of throwing.
  static String decodeText(Uint8List bytes) {
    if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3));
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }
}
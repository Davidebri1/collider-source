import 'dart:typed_data';

import 'package:quds_office_engine/quds_office_engine.dart';

import '../formula/value.dart';
import '../model/cell.dart';
import '../model/workbook.dart';

/// XLSX import/export, backed by `quds_office_engine` (pure Dart, MIT).
///
/// The engine reads and writes the OOXML package directly, so a workbook
/// keeps its formulas (not just its values), its column widths, its number
/// formats and its fills. The engine's formula engine also recalculates on
/// save, so a file that opens with stale cached values still shows the right
/// numbers in Excel.
///
/// The app keeps its own sparse model; this class is the translation layer
/// between the two.
class XlsxCodec {
  /// Read every worksheet into [wb]. Throws [XlsxException] on anything the
  /// engine cannot open, so the caller can show a message instead of crashing.
  static void load(Uint8List bytes, Workbook wb) {
    final SmlWorkbook book;
    try {
      book = SheetDeserializer().readBytes(bytes);
    } on Object catch (e) {
      throw XlsxException('This file could not be opened as a workbook: $e');
    }

    if (book.sheets.isEmpty) {
      throw const XlsxException('That workbook has no readable sheets.');
    }

    // Clear the default sheet, then adopt the file's sheets in order.
    while (wb.length > 1) {
      wb.removeSheet(wb.length - 1);
    }
    wb.sheets.first.clearAll();

    var index = 0;
    for (final SmlWorksheet sheet in book.sheets) {
      final SheetModel target = index == 0 ? wb.sheets.first : wb.addSheet();
      _readSheet(sheet, book.styles, target);
      wb.renameSheet(index, _safeName(sheet.name, index));
      index++;
    }

    wb.selectSheet(0);
  }

  static void _readSheet(SmlWorksheet source, SmlStyleSheet? styles, SheetModel target) {
    for (final SmlCell cell in source.allCells) {
      final SheetCell? converted = _readCell(cell, styles);
      if (converted == null) continue;
      target.write(cell.ref.row, cell.ref.col, converted);
    }
  }

  static SheetCell? _readCell(SmlCell cell, SmlStyleSheet? styles) {
    final CellStyleSpec style = _readStyle(styles, cell.styleIndex);
    final String? formula = cell.formula;
    if (formula != null && formula.isNotEmpty) {
      final String source = formula.startsWith('=') ? formula.substring(1) : formula;
      return SheetCell(type: CellType.formula, formula: source, style: style);
    }

    final Object? value = cell.value;
    if (value == null) {
      return style.isDefault ? null : SheetCell(type: CellType.empty, style: style);
    }

    if (value is bool) {
      return SheetCell(type: CellType.boolean, boolean: value, style: style);
    }
    if (value is num) {
      // A date is a serial number wearing a date number format.
      if (_isDateFormat(_numFmtCode(styles, cell.styleIndex))) {
        return SheetCell(
          type: CellType.date,
          date: serialToDate(value.toDouble()),
          style: style,
        );
      }
      return SheetCell(type: CellType.number, number: value, style: style);
    }
    final String text = value.toString();
    if (text.isEmpty) {
      return style.isDefault ? null : SheetCell(type: CellType.empty, style: style);
    }
    // A leading apostrophe is Excel's "this is text" marker.
    return SheetCell(
      type: CellType.text,
      text: text.startsWith("'") ? text.substring(1) : text,
      style: style,
    );
  }

  /// Map what the engine surfaces back onto the app's style vocabulary.
  static CellStyleSpec _readStyle(SmlStyleSheet? styles, int styleIndex) {
    if (styles == null || styleIndex <= 0) return const CellStyleSpec();
    final SmlHAlign align = styleIndex < styles.cellXfsAlign.length
        ? styles.cellXfsAlign[styleIndex]
        : SmlHAlign.general;
    final int fontId =
        styleIndex < styles.cellXfsFontId.length ? styles.cellXfsFontId[styleIndex] : 0;
    final int fillId =
        styleIndex < styles.cellXfsFillId.length ? styles.cellXfsFillId[styleIndex] : 0;
    final String fontRgb = fontId < styles.fontRgbs.length ? styles.fontRgbs[fontId] : '';
    final bool bold = fontId < styles.fontBolds.length ? styles.fontBolds[fontId] : false;
    final String fillRgb = fillId < styles.fillRgbs.length ? styles.fillRgbs[fillId] : '';

    return CellStyleSpec(
      bold: bold,
      textColor: fontRgb.isEmpty ? null : _argb(fontRgb),
      fillColor: fillRgb.isEmpty ? null : _argb(fillRgb),
      align: switch (align) {
        SmlHAlign.left => SheetAlign.left,
        SmlHAlign.center => SheetAlign.center,
        SmlHAlign.right => SheetAlign.right,
        SmlHAlign.general => SheetAlign.general,
      },
      numberFormat: _numberFormatOf(_numFmtCode(styles, styleIndex)),
    );
  }

  static String _numFmtCode(SmlStyleSheet? styles, int styleIndex) {
    if (styles == null || styleIndex < 0) return '';
    if (styleIndex >= styles.cellXfsNumFmt.length) return '';
    final int numFmtId = styles.cellXfsNumFmt[styleIndex];
    return styles.numFmts[numFmtId] ?? '';
  }

  static bool _isDateFormat(String code) {
    if (code.isEmpty) return false;
    if (RegExp(r'^[ymd]').hasMatch(code) || code.contains('yy')) return true;
    return false;
  }

  static SheetNumberFormat _numberFormatOf(String code) {
    if (code.isEmpty) return SheetNumberFormat.general;
    if (code.contains('%')) return SheetNumberFormat.percent;
    if (code.contains(r'$') || code.contains('€') || code.contains('£')) {
      return SheetNumberFormat.currency;
    }
    if (_isDateFormat(code)) return SheetNumberFormat.date;
    if (code.contains('.0')) return SheetNumberFormat.number;
    return SheetNumberFormat.general;
  }

  // -------------------------------------------------------------------------
  // write
  // -------------------------------------------------------------------------

  /// Encode the whole workbook.
  static Uint8List? save(Workbook wb) {
    try {
      final _StyleBook styles = _StyleBook();
      final List<SmlWorksheet> sheets = <SmlWorksheet>[];

      for (var i = 0; i < wb.sheets.length; i++) {
        final SheetModel model = wb.sheets[i];
        final SmlWorksheet sheet = SmlWorksheet(name: model.name, sheetId: i + 1);

        for (var c = 0; c < model.columnCount; c++) {
          sheet.setColumnWidth(c, model.columnWidth(c));
        }

        for (final MapEntry<CellKey, SheetCell> entry in model.snapshot().entries) {
          final SheetCell cell = entry.value;
          final int row = entry.key.$1;
          final int col = entry.key.$2;
          final SmlCell target = sheet.cell(SmlCellRef(col, row));
          target.styleIndex = styles.indexFor(cell.style);

          switch (cell.type) {
            case CellType.empty:
              break;
            case CellType.number:
              target.value = cell.number!.toDouble();
              target.type = SmlCellType.number;
            case CellType.text:
              target.value = cell.text;
              target.type = SmlCellType.string;
            case CellType.boolean:
              target.value = cell.boolean;
              target.type = SmlCellType.boolean;
            case CellType.date:
              target.value = dateToSerial(cell.date!);
              target.type = SmlCellType.number;
            case CellType.formula:
              // Formulas go out as formulas so Excel recalculates them itself.
              target.formula = cell.formula;
              target.type = SmlCellType.formula;
          }
        }
        sheets.add(sheet);
      }

      final SmlWorkbook book = SmlWorkbook(sheets: sheets);
      book.styles = styles.build();
      return SheetSerializer().writeBytes(book);
    } on Object catch (e) {
      throw XlsxException('The workbook could not be encoded: $e');
    }
  }

  /// Excel tab names: no `: \ / ? * [ ]`, at most 31 characters.
  static String _safeName(String raw, int index) {
    final String clean = Workbook.sanitizeSheetName(raw);
    return clean.isEmpty ? 'Sheet${index + 1}' : clean;
  }

  /// `RRGGBB` -> opaque ARGB.
  static int _argb(String rgb) {
    final String hex = rgb.replaceAll('#', '').toUpperCase();
    if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(hex)) return 0xFF000000;
    return 0xFF000000 | int.parse(hex, radix: 16);
  }
}

/// Builds the engine's style sheet from the app's cell styles, and remembers
/// which index each style landed at so a cell can point at it.
class _StyleBook {
  /// Excel's built-in number format ids. The engine does not emit a
  /// `<numFmts>` block, so a custom id would arrive in Excel undefined; the
  /// built-ins are understood everywhere.
  static const Map<SheetNumberFormat, int> _numFmtIds = <SheetNumberFormat, int>{
    SheetNumberFormat.general: 0,
    SheetNumberFormat.number: 2, // 0.00
    SheetNumberFormat.percent: 10, // 0.00%
    SheetNumberFormat.date: 14, // mm-dd-yy
    SheetNumberFormat.currency: 7, // $#,##0.00
  };

  final Map<CellStyleSpec, int> _index = <CellStyleSpec, int>{};
  final List<String> fillRgbs = <String>['', ''];
  final List<String> fontRgbs = <String>[''];
  final List<bool> fontBolds = <bool>[false];
  final List<double> fontSizes = <double>[11];
  final List<int> cellXfsNumFmt = <int>[0];
  final List<SmlHAlign> cellXfsAlign = <SmlHAlign>[SmlHAlign.general];
  final List<int> cellXfsFillId = <int>[0];
  final List<int> cellXfsFontId = <int>[0];

  _StyleBook() {
    // Index 0 is always the default style, which is what every unstyled cell
    // points at.
    _index[const CellStyleSpec()] = 0;
  }

  int indexFor(CellStyleSpec spec) {
    final int? existing = _index[spec];
    if (existing != null) return existing;

    final int numFmtId = _numFmtIds[spec.numberFormat] ?? 0;
    final int fontId = _fontId(spec);
    final int fillId = _fillId(spec.fillColor);

    final int i = cellXfsAlign.length;
    cellXfsNumFmt.add(numFmtId);
    cellXfsAlign.add(_align(spec.align));
    cellXfsFillId.add(fillId);
    cellXfsFontId.add(fontId);
    _index[spec] = i;
    return i;
  }

  int _fontId(CellStyleSpec spec) {
    final String? rgb = spec.textColor == null ? null : _rgb(spec.textColor!);
    if (!spec.bold && rgb == null) return 0;
    final String key = '${spec.bold}|$rgb';
    for (var i = 0; i < fontRgbs.length; i++) {
      final bool bold = fontBolds[i];
      final String color = fontRgbs[i];
      if ('$bold|$color' == key) return i;
    }
    fontRgbs.add(rgb ?? '');
    fontBolds.add(spec.bold);
    fontSizes.add(11);
    return fontRgbs.length - 1;
  }

  int _fillId(int? argb) {
    final String? rgb = argb == null ? null : _rgb(argb);
    if (rgb == null) return 0;
    for (var i = 0; i < fillRgbs.length; i++) {
      if (fillRgbs[i] == rgb) return i;
    }
    fillRgbs.add(rgb);
    return fillRgbs.length - 1;
  }

  static SmlHAlign _align(SheetAlign align) => switch (align) {
        SheetAlign.left => SmlHAlign.left,
        SheetAlign.center => SmlHAlign.center,
        SheetAlign.right => SmlHAlign.right,
        SheetAlign.general => SmlHAlign.general,
      };

  SmlStyleSheet build() {
    final SmlStyleSheet base = SmlStyleSheet();
    return SmlStyleSheet(
      numFmts: base.numFmts,
      cellXfsNumFmt: cellXfsNumFmt,
      cellXfsAlign: cellXfsAlign,
      fillRgbs: fillRgbs,
      fontRgbs: fontRgbs,
      fontBolds: fontBolds,
      fontSizes: fontSizes,
      cellXfsFillId: cellXfsFillId,
      cellXfsFontId: cellXfsFontId,
    );
  }

  /// ARGB -> `RRGGBB`, the form the engine's style model uses.
  static String? _rgb(int argb) {
    final String hex = (argb & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
    if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(hex)) return null;
    return hex;
  }
}

class XlsxException implements Exception {
  final String message;
  const XlsxException(this.message);
  @override
  String toString() => message;
}

/// Re-exported so callers can format a formula result without importing the
/// formula library directly.
Val? sheetCachedValue(SheetCell cell) => cell.cached;

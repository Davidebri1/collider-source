import 'dart:math' as math;

import '../formula/value.dart';

/// (row, col), zero-based. Dart records hash structurally, so this is a
/// usable Map key with no wrapper class.
typedef CellKey = (int row, int col);

enum CellType { empty, number, text, boolean, date, formula }

/// The number-format families the grid can both render and export.
enum SheetNumberFormat { general, number, currency, percent, date }

/// `general` defers to the value type, the way a spreadsheet does.
enum SheetAlign { general, left, center, right }

/// Cell-level formatting. Immutable so an undo snapshot is just a clone.
class CellStyleSpec {
  final bool bold;
  final bool italic;
  final bool underline;

  /// ARGB ints rather than `Color` so this model stays UI-free.
  final int? textColor;
  final int? fillColor;
  final SheetAlign align;
  final SheetNumberFormat numberFormat;

  const CellStyleSpec({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.textColor,
    this.fillColor,
    this.align = SheetAlign.general,
    this.numberFormat = SheetNumberFormat.general,
  });

  bool get isDefault =>
      !bold &&
      !italic &&
      !underline &&
      textColor == null &&
      fillColor == null &&
      align == SheetAlign.general &&
      numberFormat == SheetNumberFormat.general;

  CellStyleSpec copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    int? textColor,
    bool clearTextColor = false,
    int? fillColor,
    bool clearFillColor = false,
    SheetAlign? align,
    SheetNumberFormat? numberFormat,
  }) {
    return CellStyleSpec(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      textColor: clearTextColor ? null : (textColor ?? this.textColor),
      fillColor: clearFillColor ? null : (fillColor ?? this.fillColor),
      align: align ?? this.align,
      numberFormat: numberFormat ?? this.numberFormat,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CellStyleSpec &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.textColor == textColor &&
      other.fillColor == fillColor &&
      other.align == align &&
      other.numberFormat == numberFormat;

  @override
  int get hashCode => Object.hash(bold, italic, underline, textColor, fillColor, align, numberFormat);
}

/// One grid cell. Immutable; editing produces a replacement and the undo stack
/// keeps the old one.
class SheetCell {
  final CellType type;
  final num? number;
  final String? text;
  final bool? boolean;
  final DateTime? date;

  /// Formula source without the leading `=`.
  final String? formula;
  final CellStyleSpec style;

  /// Result of the last evaluation for a formula cell.
  final Val? cached;

  const SheetCell({
    required this.type,
    this.number,
    this.text,
    this.boolean,
    this.date,
    this.formula,
    this.style = const CellStyleSpec(),
    this.cached,
  });

  static const SheetCell blank = SheetCell(type: CellType.empty);

  bool get isBlank => type == CellType.empty;

  bool get isFormula => type == CellType.formula;

  SheetCell withStyle(CellStyleSpec s) => SheetCell(
        type: type,
        number: number,
        text: text,
        boolean: boolean,
        date: date,
        formula: formula,
        style: s,
        cached: cached,
      );

  SheetCell withCached(Val v) => SheetCell(
        type: type,
        number: number,
        text: text,
        boolean: boolean,
        date: date,
        formula: formula,
        style: style,
        cached: v,
      );

  /// The formula bar shows the source, not the result.
  String get editText {
    switch (type) {
      case CellType.empty:
        return '';
      case CellType.number:
        return numToString(number!);
      case CellType.text:
        return text ?? '';
      case CellType.boolean:
        return (boolean ?? false) ? 'TRUE' : 'FALSE';
      case CellType.date:
        return formatDate(date!);
      case CellType.formula:
        return '=${formula ?? ''}';
    }
  }

  /// What the grid paints.
  String get display {
    switch (type) {
      case CellType.empty:
        return '';
      case CellType.number:
        return applyNumberFormat(number!, style.numberFormat);
      case CellType.text:
        return text ?? '';
      case CellType.boolean:
        return (boolean ?? false) ? 'TRUE' : 'FALSE';
      case CellType.date:
        return formatDate(date!);
      case CellType.formula:
        final c = cached;
        if (c == null || c.isEmpty) return '';
        if (c.isError) return c.err!;
        return displayFor(c, style.numberFormat);
    }
  }

  AlignmentX get alignmentX => switch (style.align) {
        SheetAlign.left => AlignmentX.left,
        SheetAlign.center => AlignmentX.center,
        SheetAlign.right => AlignmentX.right,
        SheetAlign.general => switch (type) {
            CellType.number || CellType.boolean || CellType.formula => AlignmentX.right,
            _ => AlignmentX.left,
          },
      };

  @override
  String toString() => 'SheetCell($type, $editText)';
}

enum AlignmentX { left, center, right }

String applyNumberFormat(num v, SheetNumberFormat fmt) => switch (fmt) {
      SheetNumberFormat.general => numToString(v),
      SheetNumberFormat.number => v.toDouble().toStringAsFixed(2),
      SheetNumberFormat.currency => '\$${v.toDouble().toStringAsFixed(2)}',
      SheetNumberFormat.percent => '${(v.toDouble() * 100).toStringAsFixed(1)}%',
      SheetNumberFormat.date => serialToDate(v.toDouble()).year.toString(),
    };

String displayFor(Val v, SheetNumberFormat fmt) {
  if (v.isError) return v.err!;
  switch (fmt) {
    case SheetNumberFormat.percent:
      final n = v.asNumber;
      return n == null ? v.asText : '${(n * 100).toStringAsFixed(1)}%';
    case SheetNumberFormat.currency:
      final n = v.asNumber;
      return n == null ? v.asText : '\$${n.toStringAsFixed(2)}';
    case SheetNumberFormat.number:
      final n = v.asNumber;
      return n == null ? v.asText : n.toStringAsFixed(2);
    case SheetNumberFormat.date:
      if (v.kind == ValKind.date) return formatDate(v.d!);
      final n = v.asNumber;
      return n == null ? v.asText : formatDate(serialToDate(n));
    case SheetNumberFormat.general:
      if (v.kind == ValKind.matrix) return '';
      return v.asText;
  }
}

final RegExp _numberRe = RegExp(r'^-?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');
final RegExp _dateRe = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$');

/// Auto-typing on commit: `=` starts a formula, ISO dates become dates,
/// TRUE/FALSE become booleans, anything numeric becomes a number, else text.
SheetCell parseCellInput(String raw, {CellStyleSpec style = const CellStyleSpec()}) {
  final t = raw.trim();
  if (t.isEmpty) return SheetCell(type: CellType.empty, style: style);

  if (t.startsWith('=')) {
    return SheetCell(type: CellType.formula, formula: t.substring(1), style: style);
  }

  final up = t.toUpperCase();
  if (up == 'TRUE' || up == 'FALSE') {
    return SheetCell(type: CellType.boolean, boolean: up == 'TRUE', style: style);
  }

  final dm = _dateRe.firstMatch(t);
  if (dm != null) {
    final y = int.parse(dm.group(1)!);
    final mo = int.parse(dm.group(2)!);
    final da = int.parse(dm.group(3)!);
    if (mo >= 1 && mo <= 12 && da >= 1 && da <= 31) {
      final made = DateTime.utc(y, mo, da);
      // Reject overflow like 2024-02-31, which DateTime would silently roll.
      if (made.year == y && made.month == mo && made.day == da) {
        return SheetCell(type: CellType.date, date: made, style: style);
      }
    }
  }

  if (_numberRe.hasMatch(t)) {
    final parsed = num.tryParse(t);
    if (parsed != null) {
      final asInt = parsed is int ? parsed : (parsed == parsed.roundToDouble() && parsed.abs() < 1e15 ? parsed.toInt() : null);
      return SheetCell(type: CellType.number, number: asInt ?? parsed, style: style);
    }
  }

  return SheetCell(type: CellType.text, text: t, style: style);
}

/// 0 -> A, 25 -> Z, 26 -> AA.
String columnName(int col) {
  var n = col;
  final buf = StringBuffer();
  while (true) {
    buf.write(String.fromCharCode(65 + (n % 26)));
    n = (n ~/ 26) - 1;
    if (n < 0) break;
  }
  return buf.toString().split('').reversed.join();
}

int? columnIndexOf(String name) {
  if (name.isEmpty || name.length > 3) return null;
  var n = 0;
  for (final ch in name.toUpperCase().codeUnits) {
    if (ch < 65 || ch > 90) return null;
    n = n * 26 + (ch - 64);
  }
  return n - 1;
}

/// A1-style label for the formula bar and the selection summary.
String cellLabel(int row, int col) => '${columnName(col)}${row + 1}';

const int maxColumns = 16384; // XFD
const int maxRows = 1048576;

/// Clamp so a column/row argument can never address outside the sheet.
int clampCol(int c) => c < 0 ? 0 : (c >= maxColumns ? maxColumns - 1 : c);
int clampRow(int r) => r < 0 ? 0 : (r >= maxRows ? maxRows - 1 : r);

/// Parse `A1`, `$A$1` (absolute markers are ignored by the grid but accepted so
/// a formula typed by hand still resolves). Returns null when malformed.
({int row, int col, bool colAbs, bool rowAbs})? parseCellRef(String text) {
  final m = RegExp(r'^(\$?)([A-Za-z]{1,3})(\$?)(\d{1,7})$').firstMatch(text.trim());
  if (m == null) return null;
  final col = columnIndexOf(m.group(2)!);
  if (col == null) return null;
  final row = int.parse(m.group(4)!);
  if (row < 1 || row > maxRows) return null;
  return (row: row - 1, col: col, colAbs: m.group(1) == r'$', rowAbs: m.group(3) == r'$');
}

double niceWidth(int chars) => math.max(56.0, 8.0 + chars * 7.2);
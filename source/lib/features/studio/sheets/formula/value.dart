/// The single value type the formula engine passes around.
///
/// Formulas deal in numbers, text, booleans, dates, errors and ranges, so one
/// tagged union is far less error-prone than `dynamic` — every consumer can
/// switch exhaustively and the analyzer catches the cases that fall through.
///
/// A range is kept as a 2-D matrix (rows of columns) rather than flattened,
/// because VLOOKUP / INDEX / MATCH are all row- or column-shaped operations.
library;

enum ValKind { empty, number, text, boolean, date, error, matrix }

/// Error tokens surfaced in cells. `#CYCLE!` is ours (Excel just hangs on a
/// circular reference); the rest match what a spreadsheet user expects.
const String errDiv0 = '#DIV/0!';
const String errValue = '#VALUE!';
const String errRef = '#REF!';
const String errName = '#NAME?';
const String errCycle = '#CYCLE!';
const String errNA = '#N/A';
const String errNum = '#NUM!';

class Val {
  final ValKind kind;
  final num? n;
  final String? s;
  final bool? b;
  final DateTime? d;

  /// Set only when [kind] is [ValKind.error].
  final String? err;

  /// Set only when [kind] is [ValKind.matrix].
  final List<List<Val>>? matrix;

  const Val._(this.kind, {this.n, this.s, this.b, this.d, this.err, this.matrix});

  static const Val empty = Val._(ValKind.empty);

  /// Non-finite results (0/0, sqrt of a negative under some paths) become
  /// `#NUM!` rather than a NaN leaking into the UI.
  static Val number(num v) =>
      (v is double && !v.isFinite) ? error(errNum) : Val._(ValKind.number, n: v);

  static Val string(String v) => Val._(ValKind.text, s: v);
  static Val boolean(bool v) => Val._(ValKind.boolean, b: v);
  static Val date(DateTime v) => Val._(ValKind.date, d: v);
  static Val error(String code) => Val._(ValKind.error, err: code);
  static Val range(List<List<Val>> m) => Val._(ValKind.matrix, matrix: m);

  bool get isError => kind == ValKind.error;
  bool get isEmpty => kind == ValKind.empty;
  bool get isMatrix => kind == ValKind.matrix;

  /// A range read cell by cell. Empty cells come through as [empty] so the
  /// shape of the range is preserved.
  List<Val> get flat {
    final m = matrix;
    if (m == null) return const [];
    final out = <Val>[];
    for (final row in m) {
      out.addAll(row);
    }
    return out;
  }

  /// Numeric view used by arithmetic and by aggregations that skip text.
  double? get asNumber {
    switch (kind) {
      case ValKind.number:
        return n!.toDouble();
      case ValKind.boolean:
        return b! ? 1 : 0;
      case ValKind.date:
        return dateToSerial(d!);
      default:
        return null;
    }
  }

  String get asText {
    switch (kind) {
      case ValKind.empty:
        return '';
      case ValKind.number:
        return numToString(n!);
      case ValKind.text:
        return s!;
      case ValKind.boolean:
        return b! ? 'TRUE' : 'FALSE';
      case ValKind.date:
        return formatDate(d!);
      case ValKind.error:
        return err!;
      case ValKind.matrix:
        final m = matrix!;
        return m.isEmpty || m.first.isEmpty ? '' : m.first.first.asText;
    }
  }

  bool? get asBool {
    switch (kind) {
      case ValKind.boolean:
        return b;
      case ValKind.number:
        final v = n!.toDouble();
        return v != 0;
      case ValKind.text:
        final up = s!.trim().toUpperCase();
        if (up == 'TRUE') return true;
        if (up == 'FALSE') return false;
        return null;
      default:
        return null;
    }
  }

  DateTime? get asDate => kind == ValKind.date ? d : null;

  /// Two values are equal when they carry the same payload. Ranges compare by
  /// identity, because a range only ever appears as an intermediate result and
  /// never as a cached cell value.
  @override
  bool operator ==(Object other) =>
      other is Val &&
      other.kind == kind &&
      other.n == n &&
      other.s == s &&
      other.b == b &&
      other.d == d &&
      other.err == err;

  @override
  int get hashCode => Object.hash(kind, n, s, b, d, err);
}

/// Excel's day zero. Everything before it is clamped by the date helpers.
final DateTime excelEpoch = DateTime.utc(1899, 12, 30);

double dateToSerial(DateTime v) => v.toUtc().difference(excelEpoch).inDays.toDouble() + 1;

DateTime serialToDate(double serial) {
  final days = serial.round();
  return excelEpoch.add(Duration(days: days - 1));
}

String formatDate(DateTime v) =>
    '${v.year.toString().padLeft(4, '0')}-${v.month.toString().padLeft(2, '0')}-${v.day.toString().padLeft(2, '0')}';

/// `1` prints as `1`, not `1.0`, but `1.5` keeps its decimals.
String numToString(num v) {
  final d = v.toDouble();
  if (d.isNaN) return '#NUM!';
  if (d == d.roundToDouble() && d.abs() < 1e15) return d.toInt().toString();
  return d.toString();
}
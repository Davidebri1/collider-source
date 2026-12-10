import 'package:quds_office_engine/quds_office_engine.dart';

import '../model/cell.dart';
import '../model/workbook.dart';
import 'value.dart';

/// (sheetIndex, row, col). A cell's identity across the whole workbook,
/// because a formula on Sheet2 can depend on a cell on Sheet1.
typedef NodeKey = (int sheet, int row, int col);

/// Formula evaluation, delegated to `quds_office_engine`.
///
/// The app keeps its own sparse [Workbook] model: it is what the grid, the
/// undo stack and the exporters read, and cloning it is cheap. The engine
/// works in its own shape (`SmlWorkbook` / `SmlWorksheet` / `SmlCell`), so
/// this class mirrors the model into that shape, evaluates with the engine's
/// dependency graph, and copies the results back into the model's cached
/// values.
///
/// The mirror is rebuilt from the model on every recalculation. That costs one
/// pass over the populated cells and buys certainty: a structural edit (insert
/// row, delete sheet, paste a block) can never leave the two views out of
/// step, which is exactly the class of bug a stale graph produces.
class FormulaEngine {
  final Workbook wb;

  FormulaEngine(this.wb);

  /// The engine's error tokens, mapped onto the app's own vocabulary so the
  /// grid, the docs and the exporter all speak the same dialect.
  static const Map<String, String> _errorTokens = <String, String>{
    '#DIV/0!': errDiv0,
    '#VALUE!': errValue,
    '#REF!': errRef,
    '#NAME?': errName,
    '#N/A': errNA,
    '#NUM!': errNum,
    '#CIRC!': errCycle,
  };

  /// The engine rebuilds its dependency graph on every pass, so there is no
  /// separate graph to drop here. Kept so callers do not have to know that.
  void invalidateAll() {}

  /// The engine rebuilds its dependency graph on every pass, so there is no
  /// separate graph to drop here. Kept so callers do not have to know that.
  void invalidateGraph() {}

  /// A cell's registration is rebuilt from the model on the next pass, so
  /// forgetting one is a no-op. Kept so callers do not have to know that.
  void forgetCell(int sheetIndex, int row, int col) {}

  /// Recalculate [sheetIndex]. [seeds] is the set of cells that just changed;
  /// pass an empty set (or null) for a full recalculation.
  ///
  /// Returns every cell whose displayed value changed, so the UI can bump
  /// exactly those notifiers instead of repainting the grid.
  Set<NodeKey> recalcSheet(int sheetIndex, Set<NodeKey>? seeds) {
    return _recalculate().where((NodeKey k) => k.$1 == sheetIndex).toSet();
  }

  /// Full recalculation across every sheet in the workbook.
  Set<int> recalcWorkbook() {
    return _recalculate().map((NodeKey k) => k.$1).toSet();
  }

  /// Evaluate the whole workbook and write the results back into the model.
  Set<NodeKey> _recalculate() {
    final Set<NodeKey> changed = <NodeKey>{};
    if (wb.length == 0) return changed;

    final SmlWorkbook mirror = _buildMirror();
    // The engine's graph resolves dependencies, evaluates in topological
    // order and flags circular references instead of hanging on them.
    FormulaDepGraph(mirror).recalculate();

    for (int s = 0; s < wb.length; s++) {
      final SheetModel model = wb.sheets[s];
      if (s >= mirror.sheets.length) continue;
      final SmlWorksheet mirrorSheet = mirror.sheets[s];

      for (final MapEntry<CellKey, SheetCell> entry in model.snapshot().entries) {
        final SheetCell cell = entry.value;
        if (!cell.isFormula) continue;
        final int row = entry.key.$1;
        final int col = entry.key.$2;
        final SmlCell? computed = mirrorSheet.cellOrNull(SmlCellRef(col, row));
        if (computed == null) continue;
        final Val next = _toVal(computed.value);
        if (next == cell.cached) continue;
        model.write(row, col, cell.withCached(next));
        changed.add((s, row, col));
      }
    }
    return changed;
  }

  /// Mirror the app's model into the engine's shape.
  SmlWorkbook _buildMirror() {
    final List<SmlWorksheet> sheets = <SmlWorksheet>[];
    for (int s = 0; s < wb.length; s++) {
      final SheetModel model = wb.sheets[s];
      final SmlWorksheet sheet = SmlWorksheet(name: model.name, sheetId: s + 1);

      for (final MapEntry<CellKey, SheetCell> entry in model.snapshot().entries) {
        final SheetCell cell = entry.value;
        final int row = entry.key.$1;
        final int col = entry.key.$2;
        final SmlCell target = sheet.cell(SmlCellRef(col, row));

        switch (cell.type) {
          case CellType.empty:
            break;
          case CellType.number:
            // Excel has one numeric type. The engine's lookup functions match
            // a numeric key against the cell's own numeric type, so an int
            // cell never matches a numeric key. Normalising to double at this
            // boundary is what a spreadsheet does anyway.
            target.value = cell.number!.toDouble();
            target.type = SmlCellType.number;
          case CellType.text:
            target.value = cell.text;
            target.type = SmlCellType.string;
          case CellType.boolean:
            target.value = cell.boolean;
            target.type = SmlCellType.boolean;
          case CellType.date:
            // Excel stores a date as a serial number with a date format on the
            // cell, which is also how the engine wants to see it.
            target.value = dateToSerial(cell.date!);
            target.type = SmlCellType.number;
          case CellType.formula:
            target.formula = cell.formula;
            target.type = SmlCellType.formula;
            target.value = _fromVal(cell.cached);
        }
      }
      sheets.add(sheet);
    }
    return SmlWorkbook(sheets: sheets);
  }

  /// Engine value -> app value.
  static Val _toVal(Object? value) {
    if (value == null) return Val.empty;
    if (value is num) return Val.number(value);
    if (value is bool) return Val.boolean(value);
    if (value is String) {
      if (value.startsWith('#')) {
        final String mapped = _errorTokens[value] ?? value;
        return Val.error(mapped);
      }
      return Val.string(value);
    }
    return Val.string(value.toString());
  }

  /// App value -> engine value.
  static Object? _fromVal(Val? value) {
    if (value == null) return null;
    switch (value.kind) {
      case ValKind.empty:
        return null;
      case ValKind.number:
        return value.n;
      case ValKind.text:
        return value.s;
      case ValKind.boolean:
        return value.b;
      case ValKind.date:
        return dateToSerial(value.d!);
      case ValKind.error:
        return value.err;
      case ValKind.matrix:
        return null;
    }
  }
}

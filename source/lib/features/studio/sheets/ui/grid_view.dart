import 'package:flutter/material.dart';
import 'package:pluto_grid/pluto_grid.dart';

import '../../../../core/vision/vision_kit.dart';
import '../model/cell.dart';
import '../model/workbook.dart';

/// Kept for surrounding chrome that still measures against the grid.
const double gridHeaderHeight = 30;
const double gridHeaderWidth = 54;
const double gridMinRowHeight = 22;
const double gridMinColWidth = 40;

/// The spreadsheet grid.
///
/// Rendering is PlutoGrid (MIT) rather than a hand-rolled grid. The previous
/// in-repo grid threw a `RangeError` the first time it painted and laid every
/// row and column into header strips that overflowed the viewport by thousands
/// of pixels. Virtualisation, frozen panes, column resizing and cell editing
/// are exactly what a maintained grid already solves, so this delegates them.
///
/// What PlutoGrid does not provide stays in-repo and is untouched: the
/// workbook model, the formula engine, and the selection bookkeeping the
/// formula bar, toolbar and clipboard read from. This widget's only job is to
/// translate between that model and the grid.
class SheetsGrid extends StatelessWidget {
  final Workbook workbook;
  final int sheetIndex;
  final SheetModel sheet;

  /// The cell the formula bar and toolbar act on.
  final CellKey focus;

  /// Raw text the user committed in a cell. The controller parses it,
  /// recalculates, records undo and marks the document dirty; this widget
  /// never writes the model itself.
  final void Function(CellKey cell, String raw) onCellCommitted;

  final void Function(CellKey cell, bool extend) onSelectCell;

  const SheetsGrid({
    super.key,
    required this.workbook,
    required this.sheetIndex,
    required this.sheet,
    required this.focus,
    required this.onCellCommitted,
    required this.onSelectCell,
  });

  static String _fieldFor(int col) => 'c$col';

  /// Rows and columns offered beyond the used range, so there is always
  /// somewhere to type.
  static const int _minRows = 60;
  static const int _minCols = 12;

  int get _rowCount {
    final used = sheet.rowCount;
    return used < _minRows ? _minRows : used + 10;
  }

  int get _columnCount {
    final used = sheet.columnCount;
    return used < _minCols ? _minCols : used + 3;
  }

  /// Raw text for a cell: the formula when there is one, else the literal.
  ///
  /// This is what PlutoGrid builds its editor from, so a formula cell shows
  /// its computed result but opens on the formula the user typed, which is
  /// how Excel behaves.
  String _editText(int row, int col) {
    final cell = sheet.read(row, col);
    return cell.isBlank ? '' : cell.editText;
  }

  List<PlutoColumn> _columns() {
    return [
      for (var c = 0; c < _columnCount; c++)
        PlutoColumn(
          title: columnName(c),
          field: _fieldFor(c),
          type: PlutoColumnType.text(),
          width: sheet.columnWidth(c),
          readOnly: false,
          // Display the computed value; the editor still opens on the raw
          // text held in cell.value, so a formula cell shows its result but
          // edits as the formula the user typed.
          renderer: (cell) => Text(
            sheet.read(cell.rowIdx, c).display,
            style: VType.callout(
              color: VColors.textPrimary,
              weight: FontWeight.w500,
            ),
          ),
        ),
    ];
  }

  /// Column index encoded in a cell's field name, for selection events that
  /// carry the cell rather than the column.
  static int? _columnOfField(String? field) {
    if (field == null || !field.startsWith('c')) return null;
    return int.tryParse(field.substring(1));
  }

  List<PlutoRow> _rows() {
    return [
      for (var r = 0; r < _rowCount; r++)
        PlutoRow(
          cells: {
            for (var c = 0; c < _columnCount; c++)
              _fieldFor(c): PlutoCell(
                key: ValueKey<String>(_fieldFor(c)),
                value: _editText(r, c),
              ),
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return PlutoGrid(
      columns: _columns(),
      rows: _rows(),
      onChanged: (e) {
        onCellCommitted((e.rowIdx, e.columnIdx), e.value?.toString() ?? '');
      },
      onSelected: (e) {
        final r = e.rowIdx;
        final k = e.cell?.key;
        final c = k is ValueKey<String> ? _columnOfField(k.value) : null;
        if (r == null || c == null) return;
        onSelectCell((r, c), false);
      },
      noRowsWidget: const SizedBox.shrink(),
      configuration: const PlutoGridConfiguration(
        // Enter moves down after committing, which is what a spreadsheet does.
        enableMoveDownAfterSelecting: true,
        enableMoveHorizontalInEditing: true,
        style: PlutoGridStyleConfig(
          enableGridBorderShadow: false,
          enableColumnBorderVertical: true,
          enableCellBorderVertical: true,
          gridBorderColor: VColors.borderLight,
          gridBackgroundColor: VColors.fillRecessed,
          oddRowColor: VColors.fillRecessed,
          evenRowColor: VColors.fillRecessed,
          activatedColor: VColors.fillActive,
          cellColorInEditState: VColors.fillCell,
          rowHeight: gridMinRowHeight + 14,
        ),
      ),
    );
  }
}
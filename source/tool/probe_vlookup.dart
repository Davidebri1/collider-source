// Focused probe: how does the engine's VLOOKUP match a numeric key?
//
//   C:\Users\D\flutter\bin\cache\dart-sdk\bin\dart.exe run tool/probe_vlookup.dart

import 'package:quds_office_engine/quds_office_engine.dart';

Object? run(void Function(SmlWorksheet sheet) setup, String formula) {
  final SmlWorkbook book = SmlWorkbook(
    sheets: <SmlWorksheet>[SmlWorksheet(name: 'S', sheetId: 1)],
  );
  final SmlWorksheet sheet = book.sheets.first;
  setup(sheet);
  sheet.cellA1('E1').formula = formula;
  sheet.cellA1('E1').type = SmlCellType.formula;
  FormulaDepGraph(book).recalculate();
  return sheet.cellA1('E1').value;
}

void main() {
  void mixed(SmlWorksheet s) {
    s.cellA1('B1').value = 1; // int
    s.cellA1('B2').value = 2; // int
    s.cellA1('C1').value = 'one';
    s.cellA1('C2').value = 'two';
  }

  void doubles(SmlWorksheet s) {
    s.cellA1('B1').value = 1.0; // double
    s.cellA1('B2').value = 2.0; // double
    s.cellA1('C1').value = 'one';
    s.cellA1('C2').value = 'two';
  }

  void texts(SmlWorksheet s) {
    s.cellA1('B1').value = 'a';
    s.cellA1('B2').value = 'b';
    s.cellA1('C1').value = 'one';
    s.cellA1('C2').value = 'two';
  }

  print('int cells, int-looking key   : '
      '${run(mixed, '=VLOOKUP(2,B1:C2,2,FALSE)')}');
  print('int cells, double key         : '
      '${run(mixed, '=VLOOKUP(2.0,B1:C2,2,FALSE)')}');
  print('double cells, int key         : '
      '${run(doubles, '=VLOOKUP(2,B1:C2,2,FALSE)')}');
  print('double cells, double key      : '
      '${run(doubles, '=VLOOKUP(2.0,B1:C2,2,FALSE)')}');
  print('text cells, text key          : '
      '${run(texts, '=VLOOKUP("b",B1:C2,2,FALSE)')}');

  // The same comparison without VLOOKUP, to see whether the mismatch is in
  // the key comparison or in the lookup itself.
  print('MATCH int cells, int key      : '
      '${run(mixed, '=MATCH(2,B1:B2,0)')}');
  print('MATCH double cells, int key   : '
      '${run(doubles, '=MATCH(2,B1:B2,0)')}');
  print('MATCH int cells, double key   : '
      '${run(mixed, '=MATCH(2.0,B1:B2,0)')}');

  // Equality, to see how numbers compare in general.
  print('=B2=2                         : ${run(mixed, '=B2=2')}');
  print('=B2=2.0                       : ${run(mixed, '=B2=2.0')}');
  print('=B2="2"                       : ${run(mixed, '=B2="2"')}');
}

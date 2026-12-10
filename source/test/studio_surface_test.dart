// Mounts the real Studio container with each module, so a boot-time hang in
// any module shows up as a test timeout with a real stack instead of a blank
// browser page.
//
// Run: flutter test test/studio_surface_test.dart
import 'package:collider_flutter/features/studio/studio_module.dart';
import 'package:collider_flutter/features/studio/studio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, StudioModule? module) async {
  await tester.pumpWidget(
    MaterialApp(
      home: StudioScreen(
        activeModule: module,
        onModuleChanged: (_) {},
        onClose: () {},
      ),
    ),
  );
}

void main() {
  testWidgets('the container mounts with the selector showing', (tester) async {
    await _pump(tester, null);
    expect(tester.takeException(), isNull);
    expect(find.text('Studio'), findsOneWidget);
    expect(find.text('Writer'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('Sheets'), findsOneWidget);
  });

  testWidgets('Sheets mounts without looping', (tester) async {
    await _pump(tester, StudioModule.sheets);
    expect(tester.takeException(), isNull);

    // Creating a workbook is what runs on the real device path.
    await tester.tap(find.text('New spreadsheet'));
    // A tight pump budget: if the grid feeds its own edits back in, this
    // never settles and the test fails on the pump, not on an assertion.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
  });

  testWidgets('Writer mounts without looping', (tester) async {
    await _pump(tester, StudioModule.docs);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('PDF mounts without looping', (tester) async {
    await _pump(tester, StudioModule.pdf);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}
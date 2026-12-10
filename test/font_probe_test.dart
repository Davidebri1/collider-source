// Font probe: renders the same string in several families to isolate
// which font bindings resolve. Temporary diagnostic.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('font probe', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('DEFAULT: Handgloves 123'),
                SizedBox(height: 16),
                Text('INSTRUMENT: Handgloves 123',
                    style: TextStyle(fontFamily: 'InstrumentSans')),
                SizedBox(height: 16),
                Text('INTER: Handgloves 123',
                    style: TextStyle(fontFamily: 'Inter')),
                SizedBox(height: 16),
                Text('CORMORANT: Handgloves 123',
                    style: TextStyle(fontFamily: 'CormorantGaramond')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/verify/font_probe.png'),
    );
  });
}

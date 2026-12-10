// Screenshot harness: renders Smart Gen surfaces to test/goldens/verify/.
// Run with: flutter test test/smartgen_shots_test.dart --update-goldens
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:collider_flutter/features/smartgen/screens/smartgen_screen.dart';
import 'package:collider_flutter/features/smartgen/state/smartgen_store.dart';
import 'package:collider_flutter/features/smartgen/widgets/sg_card_face.dart';

Future<void> _save(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/verify/$name.png'),
  );
}

Future<SmartGenStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  final store = SmartGenStore();
  await store.load();
  store.seedStarterIfEmpty();
  return store;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    const fontDir =
        r'C:\Users\D\Documents\collider-muse-apps-bound-20260930\collider-muse-apps-bound-20260930\assets\fonts';
    const weights = {400: 'Regular', 500: 'Medium', 600: 'SemiBold', 700: 'Bold'};
    for (final e in weights.entries) {
      final data =
          File('$fontDir\\instrument-sans-${e.key}.ttf').readAsBytesSync();
      // google_fonts paints with the variant family (InstrumentSans-Medium…)
      // and falls back to InstrumentSans — register both.
      for (final family in ['InstrumentSans', 'InstrumentSans-${e.value}']) {
        final loader = FontLoader(family)
          ..addFont(Future.value(ByteData.view(data.buffer)));
        await loader.load();
      }
    }
    final icons = File(
            r'C:\Users\D\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf')
        .readAsBytesSync();
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.buffer)));
    await iconLoader.load();
  });

  testWidgets('shot: smart gen screen', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final store = await _store();
    await tester.pumpWidget(
      ChangeNotifierProvider<SmartGenStore>.value(
        value: store,
        child: MaterialApp(
          theme: ThemeData.dark(useMaterial3: true)
              .copyWith(scaffoldBackgroundColor: const Color(0xFF07080B)),
          home: Scaffold(
            body: SmartGenScreen(onClose: () {}, isPro: true),
          ),
        ),
      ),
    );
    await _save(tester, 'smartgen_screen');
  });

  testWidgets('shot: card face wash', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final store = await _store();
    final cards = store.boardCards(store.activeBoard!.id).take(3).toList();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true)
            .copyWith(scaffoldBackgroundColor: const Color(0xFF07080B)),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in cards) ...[
                  SGCardFace(card: c, template: null, title: Text(c.title)),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    await _save(tester, 'card_face_wash');
  });
}

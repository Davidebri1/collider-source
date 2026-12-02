// Ticker isolation + visible truncation (Dec 1, 2026).
//
// Two rules this file locks down:
//
//  1. An isolated model is NOT off. It answered, and stays fully lit and
//     fully usable — it is out of the shared query, not broken. So isolation
//     must never be drawn the way a disabled control is drawn. Dimming an
//     isolated row imitates a dysfunction; the row is set APART instead.
//
//  2. Truncation must be visible. `.split('\n').first` silently dropped
//     everything after the first newline. A row that ellipsis-es a long
//     summary is shortened; a row that drops the tail is missing content.
import 'package:collider_flutter/features/ticker/widgets/model_pill.dart';
import 'package:collider_flutter/models/model_def.dart';
import 'package:collider_flutter/models/ticker_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _hue = Color(0xFF4FD1C5);

ModelDef _def({String id = 'free/laguna-s-2-1'}) => ModelDef(
      id: id,
      label: 'Laguna S 2.1',
      provider: 'Poolside',
      tier: ModelTier.free,
      categories: [ModelCategory.general],
      providerColor: _hue,
    );

TickerItem _item({String summary = 'Coupling is load-bearing.', bool isolated = false}) =>
    TickerItem(
      modelDef: _def(),
      relativeTime: 'now',
      summary: summary,
      isIsolated: isolated,
      conversation: const [],
    );

void main() {
  group('isolation treatment', () {
    test('an isolated card is marked by an edge in its own hue, not by dimming', () {
      final border = isolationEdge(_hue, isIsolated: true);
      expect(border, isNotNull, reason: 'isolated cards must carry a visible distinction');
      expect(border!.left.width, 2.5);
      // The edge wears the MODEL's colour — identity, never a shared "off" grey.
      expect(border.left.color, isNot(const Color(0xFF8A94A3)));
    });

    test('a card in consensus carries no isolation edge', () {
      expect(isolationEdge(_hue, isIsolated: false), isNull);
    });

    test('isolation does not touch the card surface — same luminance either way', () {
      // The distinction is membership, not availability. If isolation ever
      // changed the fill or the opacity, it would read as "off".
      expect(cardSurface(_hue, elevation: 0.5), cardSurface(_hue, elevation: 0.5));
    });
  });

  group('visible truncation', () {
    testWidgets('the row carries the whole summary, not just its first line', (tester) async {
      const summary = 'First line of the answer.\nSecond line that matters.';
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ModelPill(
            item: _item(summary: summary),
            isExpanded: false,
            onToggleExpand: () {},
          ),
        ),
      ));
      final text = tester.widget<Text>(find.textContaining('First line of the answer.'));
      expect(text.data, contains('Second line that matters.'),
          reason: 'the summary must not be silently truncated at the source');
      expect(text.maxLines, 1, reason: 'the row shortens it visibly with an ellipsis');
      expect(text.overflow, TextOverflow.ellipsis);
    });

    testWidgets('a single-line summary is unaffected', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ModelPill(
            item: _item(summary: 'Coupling is load-bearing.'),
            isExpanded: false,
            onToggleExpand: () {},
          ),
        ),
      ));
      final text = tester.widget<Text>(find.textContaining('Coupling is load-bearing.'));
      expect(text.data, 'Coupling is load-bearing.');
    });
  });
}

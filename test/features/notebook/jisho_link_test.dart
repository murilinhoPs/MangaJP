import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/theme/app_theme.dart';
import 'package:manga_jp/features/notebook/presentation/jisho_link.dart';

void main() {
  test('encodes the complete search as one path segment', () {
    expect(
      jishoUri('高い').toString(),
      'https://jisho.org/search/%E9%AB%98%E3%81%84',
    );
    expect(
      jishoUri('先', kanji: true).toString(),
      'https://jisho.org/search/%E5%85%88%23kanji',
    );
    expect(
      jishoUri('辻\uFE0F/#?').toString(),
      'https://jisho.org/search/%E8%BE%BB%2F%23%3F',
    );
  });
  for (final throws in [false, true]) {
    testWidgets('failed launch shows feedback (throws: $throws)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            jishoOpenerProvider.overrideWithValue((uri) async {
              if (throws) throw StateError('failed');
              return false;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: JishoLink(term: '高い')),
          ),
        ),
      );
      await tester.tap(find.text('Ver no Jisho'));
      await tester.pump();
      expect(find.text('Não foi possível abrir o Jisho.'), findsOneWidget);
    });
  }
}

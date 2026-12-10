import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/theme/app_theme.dart';
import 'package:manga_jp/features/dictionary/domain/dict_entry.dart';
import 'package:manga_jp/features/dictionary/domain/lookup_result.dart';
import 'package:manga_jp/features/dictionary/domain/name_word.dart';
import 'package:manga_jp/features/dictionary/presentation/lookup_sheet.dart';
import 'package:manga_jp/features/pages/domain/page_labels.dart';
import 'package:manga_jp/features/words/domain/word_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const phone = Size(390, 844);
  const desktop = Size(1280, 800);

  for (final size in [phone, desktop]) {
    testWidgets('a name ficha shows the label and only Salvar at $size', (
      tester,
    ) async {
      await _pump(
        tester,
        size: size,
        child: LookupSheet(
          result: LookupResult(
            surface: 'ことゆき',
            entries: [
              const DictEntry(
                seq: -100,
                lemma: 'ことゆき',
                reading: 'ことゆき',
                glosses: [],
                isName: true,
                nameTypes: ['nome'],
              ),
            ],
          ),
          sentence: 'ことゆきさん',
          highlightStart: 0,
          highlightEnd: 4,
          wordState: WordState.unknown,
          onAction: (action, _) async {
            expect(action, LookupAction.save);
          },
        ),
      );

      expect(find.text('nome próprio\nnome'), findsOneWidget);
      expect(find.byKey(LookupSheetKeys.save), findsOneWidget);
      expect(find.byKey(LookupSheetKeys.learn), findsNothing);
      expect(find.byKey(LookupSheetKeys.known), findsNothing);
      expect(find.byKey(LookupSheetKeys.ignore), findsNothing);
      expect(find.text(PageLabels.aprendendo), findsNothing);

      await tester.tap(find.byKey(LookupSheetKeys.save));
      await tester.pump();
    });

    testWidgets(
      'a miss shows Procurando nomes and stays without a note at $size',
      (tester) async {
        await _pump(
          tester,
          size: size,
          child: LookupSheet.custom(
            surface: 'ことゆき',
            sentence: 'ことゆき',
            highlightStart: 0,
            highlightEnd: 4,
            wordState: WordState.unknown,
            namesPending: true,
            onCustomAction: (_, _) async {},
          ),
        );

        expect(find.text(NameWords.searching), findsOneWidget);
        expect(find.byKey(LookupSheetKeys.note), findsNothing);
        expect(find.byKey(LookupSheetKeys.save), findsNothing);
        expect(find.byKey(LookupSheetKeys.learn), findsNothing);
      },
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  required Widget child,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

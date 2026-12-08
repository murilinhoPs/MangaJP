import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/app.dart';
import 'package:manga_jp/core/database/app_database.dart';
import 'package:manga_jp/core/database/app_database_provider.dart';
import 'package:manga_jp/core/router/routes.dart';
import 'package:manga_jp/core/theme/app_theme.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_provider.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/dictionary/data/kanjivg_provider.dart';
import 'package:manga_jp/features/dictionary/data/kanjivg_service.dart';
import 'package:manga_jp/features/dictionary/presentation/kanji_sheet.dart';
import 'package:manga_jp/features/dictionary/presentation/kanji_stroke_order.dart';
import 'package:manga_jp/features/home/presentation/home_page.dart';
import 'package:manga_jp/features/notebook/presentation/notebook_kanji_page.dart';
import 'package:material_ui/material_ui.dart';

import 'bake_jmdict_fixture.dart';
import 'kanjivg_fixture.dart';

const _literalKey = Key('literal');
const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

String _counter(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(StrokeOrderKeys.counter)).data!;

String? _tooltip(WidgetTester tester, Key key) => tester
    .widget<IconButton>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(IconButton),
        matchRoot: true,
      ),
    )
    .tooltip;

Future<void> _pumpStandalone(
  WidgetTester tester, {
  String literal = '先',
  KanjivgService? service,
  bool serviceMissing = false,
  bool reduceMotion = false,
  double width = 600,
}) async {
  final kanjivg = service ?? kanjivgFixtureService();
  addTearDown(kanjivg.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        kanjivgServiceProvider.overrideWith(
          (ref) async => serviceMissing ? null : kanjivg,
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: _Host(literal: literal),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

class _Host extends StatelessWidget {
  const _Host({required this.literal});

  final String literal;

  @override
  Widget build(BuildContext context) {
    return KanjiLiteralWithStrokeOrder(
      literal: literal,
      literalText: Text(
        literal,
        key: _literalKey,
        style: AppTypeScale.detalheMobileJp,
      ),
    );
  }
}

void main() {
  group('AC-strokes-play', () {
    testWidgets('before the tap only the kanji and play show', (tester) async {
      await _pumpStandalone(tester);

      expect(find.byKey(_literalKey), findsOneWidget);
      expect(find.byKey(StrokeOrderKeys.play), findsOneWidget);
      expect(find.byKey(StrokeOrderKeys.panel), findsNothing);
      expect(_tooltip(tester, StrokeOrderKeys.play), 'Ver ordem dos traços');
      expect(
        tester.getSize(find.byKey(StrokeOrderKeys.play)).shortestSide,
        greaterThanOrEqualTo(44),
      );
    });

    testWidgets('play opens a second widget beside the kanji and animates', (
      tester,
    ) async {
      await _pumpStandalone(tester);
      final literalBefore = tester.getRect(find.byKey(_literalKey));
      final styleBefore = tester.widget<Text>(find.byKey(_literalKey)).style;

      await tester.tap(find.byKey(StrokeOrderKeys.play));
      await tester.pump();

      expect(find.byKey(StrokeOrderKeys.panel), findsOneWidget);
      expect(_counter(tester), '1 / 6');
      expect(_tooltip(tester, StrokeOrderKeys.playPause), 'Pausar');
      // Beside, not below, when there is room.
      final panel = tester.getRect(find.byKey(StrokeOrderKeys.panel));
      expect(panel.left, greaterThan(literalBefore.right));

      await tester.pump(const Duration(milliseconds: 1700));
      expect(_counter(tester), '3 / 6');

      // The main kanji never animates or moves.
      expect(tester.getRect(find.byKey(_literalKey)), literalBefore);
      expect(tester.widget<Text>(find.byKey(_literalKey)).data, '先');
      expect(tester.widget<Text>(find.byKey(_literalKey)).style, styleBefore);

      await tester.pumpAndSettle();
      // At the end the complete kanji stays.
      expect(_counter(tester), '6 / 6');
      expect(_tooltip(tester, StrokeOrderKeys.playPause), 'Reproduzir');
    });

    testWidgets('without room the panel wraps below, uncut', (tester) async {
      await _pumpStandalone(tester, width: 220);
      await tester.tap(find.byKey(StrokeOrderKeys.play));
      await tester.pumpAndSettle();

      final literal = tester.getRect(find.byKey(_literalKey));
      final panel = tester.getRect(find.byKey(StrokeOrderKeys.panel));
      expect(panel.top, greaterThanOrEqualTo(literal.bottom));
      expect(panel.right, lessThanOrEqualTo(220));
      expect(tester.takeException(), isNull);
    });
  });

  group('AC-strokes-controls', () {
    testWidgets('pause, previous, next, play and replay', (tester) async {
      await _pumpStandalone(tester);
      await tester.tap(find.byKey(StrokeOrderKeys.play));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(StrokeOrderKeys.playPause));
      await tester.pump();
      expect(_tooltip(tester, StrokeOrderKeys.playPause), 'Reproduzir');
      await tester.pump(const Duration(seconds: 2));
      expect(_counter(tester), '1 / 6');

      await tester.tap(find.byKey(StrokeOrderKeys.next));
      await tester.pump();
      expect(_counter(tester), '2 / 6');
      await tester.tap(find.byKey(StrokeOrderKeys.next));
      await tester.pump();
      expect(_counter(tester), '3 / 6');
      await tester.tap(find.byKey(StrokeOrderKeys.previous));
      await tester.pump();
      expect(_counter(tester), '2 / 6');
      await tester.tap(find.byKey(StrokeOrderKeys.previous));
      await tester.tap(find.byKey(StrokeOrderKeys.previous));
      await tester.pump();
      expect(_counter(tester), '1 / 6');

      // Next while playing pauses the animation.
      await tester.tap(find.byKey(StrokeOrderKeys.playPause));
      await tester.pump();
      expect(_tooltip(tester, StrokeOrderKeys.playPause), 'Pausar');
      await tester.tap(find.byKey(StrokeOrderKeys.next));
      await tester.pump();
      expect(_tooltip(tester, StrokeOrderKeys.playPause), 'Reproduzir');
      final paused = _counter(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(_counter(tester), paused);

      for (var i = 0; i < 8; i++) {
        await tester.tap(find.byKey(StrokeOrderKeys.next));
      }
      await tester.pump();
      expect(_counter(tester), '6 / 6');

      await tester.tap(find.byKey(StrokeOrderKeys.replay));
      await tester.pump();
      expect(_counter(tester), '1 / 6');
      expect(_tooltip(tester, StrokeOrderKeys.playPause), 'Pausar');
      await tester.pumpAndSettle();
      expect(_counter(tester), '6 / 6');

      // Play from the end starts over.
      await tester.tap(find.byKey(StrokeOrderKeys.playPause));
      await tester.pump();
      expect(_counter(tester), '1 / 6');
      await tester.pumpAndSettle();
    });

    testWidgets('every control has a label and a 44 px target', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpStandalone(tester);
      await tester.tap(find.byKey(StrokeOrderKeys.play));
      await tester.pump();

      for (final key in [
        StrokeOrderKeys.playPause,
        StrokeOrderKeys.previous,
        StrokeOrderKeys.next,
        StrokeOrderKeys.replay,
      ]) {
        expect(_tooltip(tester, key), isNotEmpty);
        final size = tester.getSize(find.byKey(key));
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));
      }
      expect(find.bySemanticsLabel('traço 1 de 6'), findsOneWidget);
      for (final (key, label) in [
        (StrokeOrderKeys.playPause, 'Pausar'),
        (StrokeOrderKeys.previous, 'Anterior'),
        (StrokeOrderKeys.next, 'Próximo'),
        (StrokeOrderKeys.replay, 'Repetir'),
      ]) {
        expect(
          tester.getSemantics(
            find.descendant(
              of: find.byKey(key),
              matching: find.byType(IconButton),
            ),
          ),
          isSemantics(tooltip: label, isButton: true),
        );
      }
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('another kanji resets and stops; leaving disposes', (
      tester,
    ) async {
      final service = kanjivgFixtureService();
      await _pumpStandalone(tester, service: service);
      await tester.tap(find.byKey(StrokeOrderKeys.play));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kanjivgServiceProvider.overrideWith((ref) async => service),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: _Host(literal: '食')),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(StrokeOrderKeys.panel), findsNothing);
      expect(find.byKey(StrokeOrderKeys.play), findsOneWidget);

      // Leaving the screen disposes the controller without errors.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });
  });

  group('AC-strokes-motion', () {
    testWidgets('reduce motion: complete kanji, no Reproduzir, steps work', (
      tester,
    ) async {
      await _pumpStandalone(tester, reduceMotion: true);
      await tester.tap(find.byKey(StrokeOrderKeys.play));
      await tester.pump();

      expect(find.byKey(StrokeOrderKeys.panel), findsOneWidget);
      expect(find.byKey(StrokeOrderKeys.playPause), findsNothing);
      expect(_counter(tester), '6 / 6');
      await tester.pump(const Duration(seconds: 2));
      expect(_counter(tester), '6 / 6');

      await tester.tap(find.byKey(StrokeOrderKeys.previous));
      await tester.pump();
      expect(_counter(tester), '5 / 6');
      await tester.tap(find.byKey(StrokeOrderKeys.replay));
      await tester.pump();
      expect(_counter(tester), '1 / 6');
      // Repetir does not animate either.
      await tester.pump(const Duration(seconds: 2));
      expect(_counter(tester), '1 / 6');
      await tester.tap(find.byKey(StrokeOrderKeys.next));
      await tester.pump();
      expect(_counter(tester), '2 / 6');
    });
  });

  group('AC-strokes-miss', () {
    testWidgets('character without data: no play, no panel, no error', (
      tester,
    ) async {
      await _pumpStandalone(tester, literal: '猫');
      expect(find.byKey(_literalKey), findsOneWidget);
      expect(find.byKey(StrokeOrderKeys.play), findsNothing);
      expect(find.byKey(StrokeOrderKeys.panel), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('missing asset: the kanji shows alone', (tester) async {
      await _pumpStandalone(tester, serviceMissing: true);
      expect(find.byKey(_literalKey), findsOneWidget);
      expect(find.byKey(StrokeOrderKeys.play), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('AC-strokes-where', () {
    late Directory tmp;
    late String jmdictPath;

    setUpAll(() async {
      tmp = await Directory.systemTemp.createTemp('kanji_strokes_');
      jmdictPath = await bakeJmdictFixture(tmp);
    });

    tearDownAll(() async {
      if (tmp.existsSync()) {
        await tmp.delete(recursive: true);
      }
    });

    Future<AppDatabase> pumpApp(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final kanjivg = kanjivgFixtureService();
      addTearDown(kanjivg.close);
      await db
          .into(db.savedKanji)
          .insert(
            SavedKanjiCompanion.insert(
              literal: '食',
              savedAt: DateTime.utc(2026, 1, 1),
              originPageId: const Value(null),
            ),
          );
      await tester.pumpWidget(
        MangaJpApp(
          overrides: [
            appDatabaseProvider.overrideWith((ref) => db),
            jmdictServiceProvider.overrideWith((ref) async {
              final service = JmdictService()..openFile(jmdictPath);
              ref.onDispose(service.close);
              return service;
            }),
            kanjivgServiceProvider.overrideWith((ref) async => kanjivg),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return db;
    }

    for (final size in [_phone, _desktop]) {
      final label = '${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('detail /notebook/kanji/食 has play at $label', (
        tester,
      ) async {
        await pumpApp(tester, size);
        const NotebookKanjiRoute(char: '食')
            .go(tester.element(find.byType(HomePage)));
        await tester.pumpAndSettle();

        expect(find.byKey(NotebookKanjiKeys.literal), findsOneWidget);
        await tester.tap(find.byKey(StrokeOrderKeys.play));
        await tester.pump();
        expect(_counter(tester), '1 / 3');
        await tester.pumpAndSettle();
        expect(_counter(tester), '3 / 3');
        expect(find.byKey(NotebookKanjiKeys.strokes), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('kanji sheet has play and Salvar kanji stays at $label', (
        tester,
      ) async {
        final db = await pumpApp(tester, size);
        await db.delete(db.savedKanji).go();
        showKanjiSheet(tester.element(find.byType(HomePage)), literal: '食');
        await tester.pumpAndSettle();

        final saveBefore = tester.getRect(find.byKey(KanjiSheetKeys.save));
        await tester.tap(find.byKey(StrokeOrderKeys.play));
        await tester.pumpAndSettle();

        expect(find.byKey(StrokeOrderKeys.panel), findsOneWidget);
        // Panel scrolls with the fields; Salvar kanji stays pinned.
        expect(tester.getRect(find.byKey(KanjiSheetKeys.save)), saveBefore);
        expect(
          find.descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byKey(StrokeOrderKeys.panel),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(KanjiSheetKeys.save));
        await tester.pumpAndSettle();
        final saved = await db.select(db.savedKanji).get();
        expect(saved.map((row) => row.literal), ['食']);
      });
    }
  });
}

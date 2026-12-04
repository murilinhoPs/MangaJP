import 'dart:io';

import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:manga_jp/app.dart';
import 'package:manga_jp/core/database/app_database.dart';
import 'package:manga_jp/core/database/app_database_provider.dart';
import 'package:manga_jp/core/router/routes.dart';
import 'package:manga_jp/core/shell/shell_layout.dart';
import 'package:manga_jp/core/srs/card_srs_state.dart';
import 'package:manga_jp/core/srs/sm2_jr.dart';
import 'package:manga_jp/core/theme/app_theme.dart';
import 'package:manga_jp/features/notebook/presentation/notebook_labels.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_provider.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/dictionary/presentation/lookup_sheet.dart';
import 'package:manga_jp/features/dictionary/presentation/kanji_sheet.dart';
import 'package:manga_jp/features/flashcards/domain/flashcard.dart';
import 'package:manga_jp/features/flashcards/presentation/deck_page.dart';
import 'package:manga_jp/features/home/presentation/home_page.dart';
import 'package:manga_jp/features/notebook/presentation/notebook_page.dart';
import 'package:manga_jp/features/notebook/presentation/notebook_word_page.dart';
import 'package:manga_jp/features/pages/presentation/page_detail_page.dart';
import 'package:manga_jp/features/words/domain/word_state.dart';

import '../dictionary/bake_jmdict_fixture.dart';

const _taberuSeq = 1358280;
final _progressedDue = DateTime.utc(2026, 6, 15);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late String jmdictPath;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('notebook_word_');
    jmdictPath = await bakeJmdictFixture(tmp);
  });

  tearDownAll(() async {
    if (tmp.existsSync()) {
      await tmp.delete(recursive: true);
    }
  });

  test('gloss is loaded from JMdict by seq, not stored or hardcoded', () {
    expect(JmdictService.assetPath, 'assets/dict/jmdict.sqlite');
    for (final path in [
      'lib/features/notebook/presentation/notebook_word_page.dart',
      'lib/features/notebook/presentation/notebook_controller.dart',
      'lib/features/notebook/data/notebook_repository.dart',
      'lib/features/notebook/domain/notebook_word_detail.dart',
      'lib/core/database/tables/user_words.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src, isNot(contains('to eat')), reason: path);
      expect(src, isNot(contains('to live on')), reason: path);
    }
    expect(
      File('lib/core/database/tables/user_words.dart').readAsStringSync(),
      isNot(contains('gloss')),
    );
  });

  testWidgets(
    'tap on the list opens /notebook/word/:id with lemma, reading, state, '
    'fixture gloss, and first crop sentence',
    (tester) async {
      final env = await _openNotebook(tester, jmdictPath: jmdictPath);

      expect(find.byType(NotebookPage), findsOneWidget);
      expect(find.byType(NotebookWordPage), findsNothing);

      await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
      await tester.pumpAndSettle();

      expect(find.byType(NotebookWordPage), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.back), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(
        GoRouter.of(tester.element(find.byType(NotebookWordPage)))
            .state
            .uri
            .path,
        '/notebook/word/${env.wordId}',
      );
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data,
        '食べる',
      );
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.reading)).data,
        'たべる',
      );
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Salvo',
      );

      final gloss = tester
          .widget<Text>(find.byKey(NotebookWordKeys.gloss))
          .data!;
      final jmdict = JmdictService()..openFile(jmdictPath);
      addTearDown(jmdict.close);
      final entry = jmdict.entryBySeq(_taberuSeq)!;
      expect(gloss, entry.glossText);
      expect(gloss, contains('to eat'));
      expect(gloss, contains('to live on (e.g. a salary)'));
      final dataJson =
          jmdict.database.select(
                'SELECT data_json FROM entries WHERE seq = ?',
                [_taberuSeq],
              ).single['data_json']
              as String;
      for (final item in entry.glosses) {
        expect(dataJson, contains(item));
      }

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.sentence)).data,
        '食べたよ、相棒',
      );
      expect(find.text('later sentence'), findsNothing);
      expect(find.byKey(NotebookWordKeys.pageLink), findsOneWidget);
      expect(find.text('Ver no Jisho'), findsOneWidget);
      final pageText = tester.getRect(find.text('Ver página'));
      final jishoText = tester.getRect(find.text('Ver no Jisho'));
      expect(pageText.center.dy, jishoText.center.dy);
      expect(jishoText.left - pageText.right, 24);
      expect(
        pageText.left,
        tester.getRect(find.byKey(NotebookWordKeys.lemma)).left,
      );

      expect(find.byKey(NotebookWordKeys.learn), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.known), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.ignore), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.deleteCard), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.removeFromNotebook), findsOneWidget);
      expect(find.text('Remover card'), findsOneWidget);
      expect(find.text('Remover do Caderno'), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.note), findsNothing);

      _expectNoOutOfScopeControls(tester);
      final states = await env.db.select(env.db.userWordStates).get();
      expect(states, hasLength(1));
      expect(states.single.state, WordState.saved.name);
      expect(states.single.updatedAt, env.stateUpdatedAt);
    },
  );

  testWidgets('remove actions fit side by side on phone', (tester) async {
    final env = await _openNotebook(tester, jmdictPath: jmdictPath);
    await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(NotebookWordKeys.removeFromNotebook));
    await tester.pumpAndSettle();
    final first = tester.getRect(find.byKey(NotebookWordKeys.deleteCard));
    final second = tester.getRect(
      find.byKey(NotebookWordKeys.removeFromNotebook),
    );
    expect(first.height, greaterThanOrEqualTo(44));
    expect(second.height, greaterThanOrEqualTo(44));
    expect(first.top, second.top);
    expect(first.right, lessThan(second.left));
  });

  testWidgets('links remain distinct at 200 percent text', (tester) async {
    final env = await _openNotebook(tester, jmdictPath: jmdictPath);
    await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
    await tester.pumpAndSettle();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    final page = tester.getRect(find.text('Ver página'));
    final jisho = tester.getRect(find.text('Ver no Jisho'));
    expect(jisho.top > page.top || jisho.left - page.right >= 24, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remove actions wrap with 200 percent text', (tester) async {
    final env = await _openNotebook(tester, jmdictPath: jmdictPath);
    await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
    await tester.pumpAndSettle();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(NotebookWordKeys.removeFromNotebook));
    await tester.pumpAndSettle();
    final first = tester.getRect(find.byKey(NotebookWordKeys.deleteCard));
    final second = tester.getRect(
      find.byKey(NotebookWordKeys.removeFromNotebook),
    );
    expect(second.top, greaterThan(first.top));
    expect(first.height, greaterThanOrEqualTo(44));
    expect(second.height, greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);
  });

  for (final size in [_phone, _desktop]) {
    testWidgets('kanji no Caderno abre ficha e salva separadamente em $size', (
      tester,
    ) async {
      final env = await _openNotebook(
        tester,
        jmdictPath: jmdictPath,
        size: size,
      );
      await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
      await tester.pumpAndSettle();
      expect(find.byKey(NotebookWordKeys.kanji('べ', 1)), findsNothing);
      await tester.tap(find.byKey(NotebookWordKeys.kanji('食', 0)));
      await tester.pumpAndSettle();
      expect(find.byKey(KanjiSheetKeys.sheet), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(KanjiSheetKeys.literal)).data, '食');
      await tester.tap(find.byKey(KanjiSheetKeys.save));
      await tester.pumpAndSettle();
      final saved = await env.db.select(env.db.savedKanji).get();
      expect(saved.map((row) => row.literal), ['食']);
      expect(find.byType(NotebookWordPage), findsOneWidget);
    });
  }

  testWidgets(
    'custom word detail shows user_note read-only and no JMdict gloss',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const wordId = 'custom:piyo';
      const pageId = 'page-piyo';
      await db
          .into(db.userWords)
          .insert(
            UserWordsCompanion.insert(
              id: wordId,
              seq: -1,
              lemma: 'ぴよ',
              reading: 'ぴよ',
              userNote: const Value('nome do personagem'),
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          );
      await db
          .into(db.userWordStates)
          .insert(
            UserWordStatesCompanion.insert(
              wordId: wordId,
              state: WordState.saved.name,
              updatedAt: DateTime.utc(2026, 1, 1),
            ),
          );
      await _seedCrop(
        db,
        cropId: 'crop-piyo',
        pageId: pageId,
        ocrText: 'ぴよだよ',
        createdAt: DateTime.utc(2026, 1, 2),
      );
      await db
          .into(db.cropWords)
          .insert(
            CropWordsCompanion.insert(
              cropId: 'crop-piyo',
              wordId: wordId,
              createdAt: DateTime.utc(2026, 1, 2),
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
          ],
        ),
      );
      await tester.pumpAndSettle();
      const NotebookWordRoute(id: wordId)
          .go(tester.element(find.byType(HomePage)));
      await tester.pumpAndSettle();

      expect(find.byType(NotebookWordPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data,
        'ぴよ',
      );
      expect(find.byKey(NotebookWordKeys.gloss), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.note)).data,
        'nome do personagem',
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Editar nota'), findsNothing);
      expect(find.byKey(NotebookWordKeys.learn), findsOneWidget);
      _expectNoOutOfScopeControls(tester);
    },
  );

  testWidgets('page link goes to the first crop page', (tester) async {
    final env = await _openNotebook(tester, jmdictPath: jmdictPath);

    await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(NotebookWordKeys.pageLink));
    await tester.pumpAndSettle();

    expect(find.byType(PageDetailPage), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(PageDetailPage))).state.uri.path,
      '/pages/${env.pageId}',
    );
    expect(find.text('食べたよ、相棒'), findsOneWidget);
    expect(find.text('later sentence'), findsNothing);

    expect(find.text('Remover palavra'), findsNothing);
    expect(find.text('Remove'), findsNothing);
    expect(find.text('Add card'), findsNothing);
    expect(find.text('Salvar'), findsNothing);
    expect(find.byType(DeckPage), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    final states = await env.db.select(env.db.userWordStates).get();
    expect(states.single.state, WordState.saved.name);
    expect(states.single.updatedAt, env.stateUpdatedAt);
  });

  testWidgets('Aprender with no card sets learning and creates golden SRS', (
    tester,
  ) async {
    final env = await _openWord(tester, jmdictPath: jmdictPath);

    await tester.ensureVisible(find.byKey(NotebookWordKeys.learn));
    await tester.tap(find.byKey(NotebookWordKeys.learn));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Aprendendo',
    );
    expect(find.byKey(NotebookWordKeys.learn), findsNothing);
    _expectNoOutOfScopeControls(tester);

    final state = (await env.db.select(env.db.userWordStates).get()).single;
    expect(state.state, WordState.learning.name);

    final card = (await env.db.select(env.db.userCards).get()).single;
    expect(card.wordId, env.wordId);
    expect(card.kind, FlashcardKind.vocab.name);
    final srs = (await env.db.select(env.db.userCardSrs).get()).single;
    expect(srs.cardId, card.id);
    expect(srs.easeFactor, kDefaultEaseFactor);
    expect(srs.intervalDays, 0);
    expect(srs.repetitions, 0);
    expect(srs.phase, CardPhase.neu.name);
    expect(srs.engineId, kSm2JrEngineId);
  });

  testWidgets('Aprender is hidden when the word is already learning', (
    tester,
  ) async {
    final env = await _openWord(
      tester,
      jmdictPath: jmdictPath,
      state: WordState.learning,
      card: true,
    );
    final beforeCard = (await env.db.select(env.db.userCards).get()).single;
    final beforeSrs = await _srsSnapshot(env.db);
    final beforeState =
        (await env.db.select(env.db.userWordStates).get()).single;

    expect(find.byKey(NotebookWordKeys.learn), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Aprendendo',
    );
    final cards = await env.db.select(env.db.userCards).get();
    expect(cards, hasLength(1));
    expect(cards.single.id, beforeCard.id);
    expect(cards.single.createdAt, beforeCard.createdAt);
    expect(await _srsSnapshot(env.db), beforeSrs);
    final state = (await env.db.select(env.db.userWordStates).get()).single;
    expect(state.state, WordState.learning.name);
    expect(state.updatedAt, beforeState.updatedAt);
  });

  testWidgets(
    'known word detail scrolls Remover do Caderno above the nav cards',
    (tester) async {
      tester.view.padding = const FakeViewPadding(bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);

      await _openWord(tester, jmdictPath: jmdictPath, state: WordState.known);

      final last = find.byKey(NotebookWordKeys.removeFromNotebook);
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();

      final lastBox = tester.getRect(last);
      final nav = tester.getRect(find.byKey(ShellKeys.navCards));
      expect(lastBox.bottom, lessThanOrEqualTo(nav.top + 0.5));
    },
  );

  testWidgets('Aprender from known returns to learning without resetting SRS', (
    tester,
  ) async {
    final env = await _openWord(
      tester,
      jmdictPath: jmdictPath,
      state: WordState.known,
      card: true,
    );
    final beforeCard = (await env.db.select(env.db.userCards).get()).single;
    final beforeSrs = await _srsSnapshot(env.db);

    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Conhecido',
    );
    await tester.ensureVisible(find.byKey(NotebookWordKeys.learn));
    await tester.tap(find.byKey(NotebookWordKeys.learn));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Aprendendo',
    );
    final cards = await env.db.select(env.db.userCards).get();
    expect(cards, hasLength(1));
    expect(cards.single.id, beforeCard.id);
    expect(await _srsSnapshot(env.db), beforeSrs);
    expect(
      (await env.db.select(env.db.userWordStates).get()).single.state,
      WordState.learning.name,
    );
  });

  testWidgets(
    'Aprender from ignored returns to learning without resetting SRS',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.ignored,
        card: true,
      );
      final beforeCard = (await env.db.select(env.db.userCards).get()).single;
      final beforeSrs = await _srsSnapshot(env.db);

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Ignorado',
      );
      await tester.ensureVisible(find.byKey(NotebookWordKeys.learn));
      await tester.tap(find.byKey(NotebookWordKeys.learn));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Aprendendo',
      );
      final cards = await env.db.select(env.db.userCards).get();
      expect(cards, hasLength(1));
      expect(cards.single.id, beforeCard.id);
      expect(await _srsSnapshot(env.db), beforeSrs);
      expect(
        (await env.db.select(env.db.userWordStates).get()).single.state,
        WordState.learning.name,
      );
    },
  );

  testWidgets(
    'Conhecido with a card sets known and suspend_reason without touching SRS',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.learning,
        card: true,
      );
      final beforeCard = (await env.db.select(env.db.userCards).get()).single;
      final beforeSrs = await _srsSnapshot(env.db);
      final tablesBefore = await _tableNames(env.db);

      await tester.ensureVisible(find.byKey(NotebookWordKeys.known));
      await tester.tap(find.byKey(NotebookWordKeys.known));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Conhecido',
      );
      expect(find.byKey(NotebookWordKeys.known), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.ignore), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.learn), findsOneWidget);
      _expectNoOutOfScopeControls(tester);

      final state = (await env.db.select(env.db.userWordStates).get()).single;
      expect(state.state, WordState.known.name);
      final cards = await env.db.select(env.db.userCards).get();
      expect(cards, hasLength(1));
      expect(cards.single.id, beforeCard.id);
      expect(cards.single.createdAt, beforeCard.createdAt);
      expect(cards.single.suspendReason, WordState.known.name);
      expect(await _srsSnapshot(env.db), beforeSrs);
      expect(await env.db.select(env.db.userCardSrs).get(), hasLength(1));
      expect(await _tableNames(env.db), tablesBefore);
    },
  );

  testWidgets(
    'Ignorar with a card sets ignored and suspend_reason without touching SRS',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.learning,
        card: true,
      );
      final beforeCard = (await env.db.select(env.db.userCards).get()).single;
      final beforeSrs = await _srsSnapshot(env.db);

      await tester.ensureVisible(find.byKey(NotebookWordKeys.ignore));
      await tester.tap(find.byKey(NotebookWordKeys.ignore));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Ignorado',
      );
      final cards = await env.db.select(env.db.userCards).get();
      expect(cards, hasLength(1));
      expect(cards.single.id, beforeCard.id);
      expect(cards.single.suspendReason, WordState.ignored.name);
      expect(await _srsSnapshot(env.db), beforeSrs);
    },
  );

  testWidgets('Conhecido without a card only changes state', (tester) async {
    final env = await _openWord(tester, jmdictPath: jmdictPath);

    await tester.ensureVisible(find.byKey(NotebookWordKeys.known));
    await tester.tap(find.byKey(NotebookWordKeys.known));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Conhecido',
    );
    expect(
      (await env.db.select(env.db.userWordStates).get()).single.state,
      WordState.known.name,
    );
    expect(await env.db.select(env.db.userCards).get(), isEmpty);
    expect(await env.db.select(env.db.userCardSrs).get(), isEmpty);
  });

  testWidgets('Ignorar without a card only changes state', (tester) async {
    final env = await _openWord(tester, jmdictPath: jmdictPath);

    await tester.ensureVisible(find.byKey(NotebookWordKeys.ignore));
    await tester.tap(find.byKey(NotebookWordKeys.ignore));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Ignorado',
    );
    expect(
      (await env.db.select(env.db.userWordStates).get()).single.state,
      WordState.ignored.name,
    );
    expect(await env.db.select(env.db.userCards).get(), isEmpty);
  });

  testWidgets(
    'switching known to ignored updates suspend_reason and keeps the card',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.known,
        card: true,
        suspendReason: WordState.known.name,
      );
      final beforeCard = (await env.db.select(env.db.userCards).get()).single;
      final beforeSrs = await _srsSnapshot(env.db);

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Conhecido',
      );
      await tester.ensureVisible(find.byKey(NotebookWordKeys.ignore));
      await tester.tap(find.byKey(NotebookWordKeys.ignore));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Ignorado',
      );
      var cards = await env.db.select(env.db.userCards).get();
      expect(cards, hasLength(1));
      expect(cards.single.id, beforeCard.id);
      expect(cards.single.suspendReason, WordState.ignored.name);
      expect(await _srsSnapshot(env.db), beforeSrs);

      await tester.tap(find.byKey(NotebookWordKeys.known));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Conhecido',
      );
      cards = await env.db.select(env.db.userCards).get();
      expect(cards, hasLength(1));
      expect(cards.single.id, beforeCard.id);
      expect(cards.single.suspendReason, WordState.known.name);
      expect(await _srsSnapshot(env.db), beforeSrs);
    },
  );

  testWidgets('second Conhecido tap is a no-op', (tester) async {
    final env = await _openWord(
      tester,
      jmdictPath: jmdictPath,
      state: WordState.learning,
      card: true,
    );

    await tester.ensureVisible(find.byKey(NotebookWordKeys.known));
    await tester.tap(find.byKey(NotebookWordKeys.known));
    await tester.pumpAndSettle();
    final afterFirst = await _studySnapshot(env.db);

    await tester.tap(find.byKey(NotebookWordKeys.known));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(NotebookWordKeys.known));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Conhecido',
    );
    expect(await _studySnapshot(env.db), afterFirst);
  });

  testWidgets('second Ignorar tap is a no-op', (tester) async {
    final env = await _openWord(
      tester,
      jmdictPath: jmdictPath,
      state: WordState.learning,
      card: true,
    );

    await tester.ensureVisible(find.byKey(NotebookWordKeys.ignore));
    await tester.tap(find.byKey(NotebookWordKeys.ignore));
    await tester.pumpAndSettle();
    final afterFirst = await _studySnapshot(env.db);

    await tester.tap(find.byKey(NotebookWordKeys.ignore));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Ignorado',
    );
    expect(await _studySnapshot(env.db), afterFirst);
  });

  testWidgets('known word stays on the Caderno list and detail', (
    tester,
  ) async {
    final env = await _openWord(tester, jmdictPath: jmdictPath);

    await tester.ensureVisible(find.byKey(NotebookWordKeys.known));
    await tester.tap(find.byKey(NotebookWordKeys.known));
    await tester.pumpAndSettle();

    expect(find.byType(NotebookWordPage), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data, '食べる');
    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Conhecido',
    );

    const NotebookRoute().go(tester.element(find.byType(NotebookWordPage)));
    await tester.pumpAndSettle();

    expect(find.byType(NotebookPage), findsOneWidget);
    expect(find.byKey(NotebookKeys.row(env.wordId)), findsOneWidget);
    expect(
      tester
          .widget<ListTile>(find.byKey(NotebookKeys.row(env.wordId)))
          .trailing,
      isA<Text>().having((text) => text.data, 'label', 'Conhecido'),
    );

    await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
    await tester.pumpAndSettle();

    expect(find.byType(NotebookWordPage), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data, '食べる');
    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Conhecido',
    );
    expect(
      (await env.db.select(env.db.userWordStates).get()).single.state,
      WordState.known.name,
    );
  });

  testWidgets(
    'confirming Remover card deletes card and SRS and returns to saved',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.learning,
        card: true,
      );
      final tablesBefore = await _tableNames(env.db);

      await _tapDeleteCard(tester, confirm: true);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(NotebookWordPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data,
        '食べる',
      );
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Salvo',
      );
      expect(find.byKey(NotebookWordKeys.deleteCard), findsOneWidget);
      _expectNoOutOfScopeControls(tester);

      expect(
        (await env.db.select(env.db.userWordStates).get()).single.state,
        WordState.saved.name,
      );
      expect(
        (await env.db.select(env.db.userWords).get()).single.id,
        env.wordId,
      );
      expect(await env.db.select(env.db.userCards).get(), isEmpty);
      expect(await env.db.select(env.db.userCardSrs).get(), isEmpty);
      expect(await env.db.select(env.db.cropWords).get(), isNotEmpty);
      expect(await _tableNames(env.db), tablesBefore);
      expect(tablesBefore, contains('review_logs'));
      expect(await env.db.select(env.db.userReviewLogs).get(), isEmpty);

      const NotebookRoute().go(tester.element(find.byType(NotebookWordPage)));
      await tester.pumpAndSettle();

      expect(find.byType(NotebookPage), findsOneWidget);
      expect(find.byKey(NotebookKeys.row(env.wordId)), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(find.byKey(NotebookKeys.row(env.wordId)))
            .trailing,
        isA<Text>().having((text) => text.data, 'label', 'Salvo'),
      );

      await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
      await tester.pumpAndSettle();

      expect(find.byType(NotebookWordPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data,
        '食べる',
      );
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Salvo',
      );
    },
  );

  testWidgets('cancelling Remover card is a no-op', (tester) async {
    final env = await _openWord(
      tester,
      jmdictPath: jmdictPath,
      state: WordState.learning,
      card: true,
    );
    final before = await _studySnapshot(env.db);

    await _tapDeleteCard(tester, confirm: false);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(NotebookWordPage), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
      'Aprendendo',
    );
    expect(await _studySnapshot(env.db), before);
    expect(await env.db.select(env.db.userCards).get(), hasLength(1));
    expect(await env.db.select(env.db.userCardSrs).get(), hasLength(1));
  });

  testWidgets(
    'Remover card without a card does not delete the word or create a card',
    (tester) async {
      final env = await _openWord(tester, jmdictPath: jmdictPath);
      final before = await _studySnapshot(env.db);

      await _tapDeleteCard(tester, confirm: true);

      expect(find.byType(NotebookWordPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data,
        '食べる',
      );
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Salvo',
      );
      expect(await _studySnapshot(env.db), before);
      expect(
        (await env.db.select(env.db.userWords).get()).single.id,
        env.wordId,
      );
      expect(await env.db.select(env.db.userCards).get(), isEmpty);
      expect(await env.db.select(env.db.userCardSrs).get(), isEmpty);

      const NotebookRoute().go(tester.element(find.byType(NotebookWordPage)));
      await tester.pumpAndSettle();

      expect(find.byKey(NotebookKeys.row(env.wordId)), findsOneWidget);
    },
  );

  testWidgets(
    'confirming Remover do Caderno without a card leaves the list and '
    'deletes the word',
    (tester) async {
      final env = await _openWord(tester, jmdictPath: jmdictPath);
      final before = await _persistSnapshot(env.db);

      await _tapRemoveFromNotebook(tester, confirmFirst: true);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(NotebookPage), findsOneWidget);
      expect(find.byType(NotebookWordPage), findsNothing);
      expect(find.byKey(NotebookKeys.row(env.wordId)), findsNothing);
      expect(find.text('Remover card'), findsNothing);

      expect(await env.db.select(env.db.userWords).get(), isEmpty);
      expect(await env.db.select(env.db.userWordStates).get(), isEmpty);
      expect(await env.db.select(env.db.cropWords).get(), isEmpty);
      expect(await env.db.select(env.db.userCards).get(), isEmpty);
      expect(await _persistSnapshot(env.db, includeWordGraph: false), {
        'crops': before['crops'],
        'pages': before['pages'],
      });

      NotebookWordRoute(id: env.wordId)
          .go(tester.element(find.byType(NotebookPage)));
      await tester.pumpAndSettle();
      expect(find.text('Nenhuma palavra.'), findsOneWidget);
    },
  );

  testWidgets('cancelling Remover do Caderno without a card is a no-op', (
    tester,
  ) async {
    final env = await _openWord(tester, jmdictPath: jmdictPath);
    final before = await _persistSnapshot(env.db);

    await _tapRemoveFromNotebook(tester, confirmFirst: false);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(NotebookWordPage), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(NotebookWordKeys.lemma)).data, '食べる');
    expect(find.byKey(NotebookWordKeys.removeFromNotebook), findsOneWidget);
    expect(find.byKey(NotebookWordKeys.deleteCard), findsOneWidget);
    expect(await _persistSnapshot(env.db), before);
  });

  testWidgets(
    'confirming both Remover do Caderno dialogs deletes word, card, SRS, '
    'logs, and occurrences; crop and page stay',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.learning,
        card: true,
      );
      await env.db
          .into(env.db.userReviewLogs)
          .insert(
            UserReviewLogsCompanion.insert(
              id: 'log-eat',
              cardId: 'card-eat',
              ratedAt: DateTime.utc(2026, 3, 1),
              rating: 3,
              quality: 4,
              engineId: kSm2JrEngineId,
              isDrill: 0,
            ),
          );
      final before = await _persistSnapshot(env.db);

      await _tapRemoveFromNotebook(
        tester,
        confirmFirst: true,
        confirmSecond: true,
      );

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(NotebookPage), findsOneWidget);
      expect(find.byType(NotebookWordPage), findsNothing);
      expect(find.byKey(NotebookKeys.row(env.wordId)), findsNothing);

      expect(await env.db.select(env.db.userWords).get(), isEmpty);
      expect(await env.db.select(env.db.userWordStates).get(), isEmpty);
      expect(await env.db.select(env.db.cropWords).get(), isEmpty);
      expect(await env.db.select(env.db.userCards).get(), isEmpty);
      expect(await env.db.select(env.db.userCardSrs).get(), isEmpty);
      expect(await env.db.select(env.db.userReviewLogs).get(), isEmpty);
      expect(await _persistSnapshot(env.db, includeWordGraph: false), {
        'crops': before['crops'],
        'pages': before['pages'],
      });

      NotebookWordRoute(id: env.wordId)
          .go(tester.element(find.byType(NotebookPage)));
      await tester.pumpAndSettle();
      expect(find.text('Nenhuma palavra.'), findsOneWidget);
    },
  );

  testWidgets(
    'cancelling the first Remover do Caderno dialog with a card deletes nothing',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.learning,
        card: true,
      );
      await env.db
          .into(env.db.userReviewLogs)
          .insert(
            UserReviewLogsCompanion.insert(
              id: 'log-eat',
              cardId: 'card-eat',
              ratedAt: DateTime.utc(2026, 3, 1),
              rating: 3,
              quality: 4,
              engineId: kSm2JrEngineId,
              isDrill: 0,
            ),
          );
      final before = await _persistSnapshot(env.db);

      await _tapRemoveFromNotebook(tester, confirmFirst: false);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(NotebookWordPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Aprendendo',
      );
      expect(find.byKey(NotebookWordKeys.deleteCard), findsOneWidget);
      expect(await _persistSnapshot(env.db), before);
    },
  );

  testWidgets(
    'cancelling the second Remover do Caderno dialog deletes nothing',
    (tester) async {
      final env = await _openWord(
        tester,
        jmdictPath: jmdictPath,
        state: WordState.learning,
        card: true,
      );
      await env.db
          .into(env.db.userReviewLogs)
          .insert(
            UserReviewLogsCompanion.insert(
              id: 'log-eat',
              cardId: 'card-eat',
              ratedAt: DateTime.utc(2026, 3, 1),
              rating: 3,
              quality: 4,
              engineId: kSm2JrEngineId,
              isDrill: 0,
            ),
          );
      final before = await _persistSnapshot(env.db);

      await _tapRemoveFromNotebook(
        tester,
        confirmFirst: true,
        confirmSecond: false,
      );

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(NotebookWordPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
        'Aprendendo',
      );
      expect(find.byKey(NotebookWordKeys.deleteCard), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.removeFromNotebook), findsOneWidget);
      expect(await _persistSnapshot(env.db), before);
    },
  );

  testWidgets(
    'after Remover do Caderno, saving the same lemma from lookup is a new word',
    (tester) async {
      final env = await _openWord(tester, jmdictPath: jmdictPath);
      await _tapRemoveFromNotebook(tester, confirmFirst: true);

      expect(find.byType(NotebookPage), findsOneWidget);
      PageDetailRoute(id: env.pageId)
          .go(tester.element(find.byType(NotebookPage)));
      await tester.pumpAndSettle();
      expect(find.byType(PageDetailPage), findsOneWidget);

      final ocr = find.byKey(PageDetailKeys.ocrText);
      await tester.tapAt(tester.getTopLeft(ocr) + const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.byKey(LookupSheetKeys.save), findsOneWidget);
      await tester.tap(find.byKey(LookupSheetKeys.save));
      await tester.pumpAndSettle();

      final words = await env.db.select(env.db.userWords).get();
      expect(words, hasLength(1));
      expect(words.single.id, isNot(env.wordId));
      expect(words.single.lemma, '食べる');
      final states = await env.db.select(env.db.userWordStates).get();
      expect(states, hasLength(1));
      expect(states.single.wordId, words.single.id);
      expect(states.single.state, WordState.saved.name);
      expect(await env.db.wordsDao.stateFor(env.wordId), isNull);

      const NotebookRoute().go(tester.element(find.byType(PageDetailPage)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(NotebookKeys.search), '食べる');
      await tester.pumpAndSettle();
      expect(find.byKey(NotebookKeys.row(env.wordId)), findsNothing);
      expect(find.byKey(NotebookKeys.row(words.single.id)), findsOneWidget);
    },
  );

  for (final size in [_phone, _desktop]) {
    final label = '${size.width.toInt()}x${size.height.toInt()}';
    final wide = size.width >= AppBreakpoints.wide;

    testWidgets('Caderno detail uses DS type-scale and one primary at $label', (
      tester,
    ) async {
      await _openWord(tester, jmdictPath: jmdictPath, size: size);

      expect(find.byType(NotebookWordPage), findsOneWidget);
      final lemma = tester.widget<Text>(find.byKey(NotebookWordKeys.lemma));
      expect(lemma.style?.fontFamily, AppFonts.jp);
      expect(lemma.style?.fontSize, wide ? 56 : 48);
      expect(lemma.style?.color, AppColors.text);

      final reading = tester.widget<Text>(find.byKey(NotebookWordKeys.reading));
      expect(reading.style?.fontFamily, AppFonts.jp);
      expect(reading.style?.color, AppColors.text2);

      final state = tester.widget<Text>(find.byKey(NotebookWordKeys.state));
      expect(state.data, 'Salvo');
      expect(state.style?.color, AppColors.text);

      expect(find.text('FRASE'), findsOneWidget);
      final sentence = tester.widget<Text>(
        find.byKey(NotebookWordKeys.sentence),
      );
      expect(sentence.style?.fontFamily, AppFonts.jp);
      expect(sentence.style?.fontSize, wide ? 30 : 22);

      if (wide) {
        expect(find.byKey(ShellKeys.rail), findsOneWidget);
        expect(find.byKey(ShellKeys.navCards), findsNothing);
      } else {
        expect(find.byKey(ShellKeys.navCards), findsOneWidget);
        expect(find.byKey(ShellKeys.rail), findsNothing);
      }

      final learn = tester.widget<FilledButton>(
        find.byKey(NotebookWordKeys.learn),
      );
      expect(
        learn.style?.side?.resolve(const <WidgetState>{})?.color,
        AppColors.coral,
      );
      expect(
        learn.style?.backgroundColor?.resolve(const <WidgetState>{}),
        AppColors.overlayEstadoAtivo,
      );
      expect(
        learn.style?.foregroundColor?.resolve(const <WidgetState>{}),
        AppColors.violetText,
      );

      final coralPrimaries = tester
          .widgetList<FilledButton>(find.byType(FilledButton))
          .where(
            (btn) =>
                btn.style?.side?.resolve(const <WidgetState>{})?.color ==
                AppColors.coral,
          );
      expect(coralPrimaries, hasLength(1));

      final pageLink = tester.widget<TextButton>(
        find.byKey(NotebookWordKeys.pageLink),
      );
      expect(
        pageLink.style?.foregroundColor?.resolve(const <WidgetState>{}),
        AppColors.text2,
      );

      final known = tester.widget<OutlinedButton>(
        find.byKey(NotebookWordKeys.known),
      );
      expect(
        known.style?.foregroundColor?.resolve(const <WidgetState>{}),
        AppColors.mint,
      );
      expect(
        known.style?.side?.resolve(const <WidgetState>{})?.color,
        AppColors.border,
      );
    });

    testWidgets('Caderno missing word uses the empty state at $label', (
      tester,
    ) async {
      final env = await _openWord(tester, jmdictPath: jmdictPath, size: size);
      await _tapRemoveFromNotebook(tester, confirmFirst: true);
      expect(find.byType(NotebookPage), findsOneWidget);

      NotebookWordRoute(id: env.wordId)
          .go(tester.element(find.byType(NotebookPage)));
      await tester.pumpAndSettle();

      expect(find.text(NotebookLabels.empty), findsOneWidget);
      expect(find.byKey(NotebookKeys.empty), findsOneWidget);
      expect(find.text(NotebookLabels.emptyHint), findsOneWidget);
      expect(find.text(NotebookLabels.watermark), findsOneWidget);
      expect(find.byKey(NotebookWordKeys.learn), findsNothing);
    });

    testWidgets(
      'Caderno hides Aprender when the word is already learning at $label',
      (tester) async {
        await _openWord(
          tester,
          jmdictPath: jmdictPath,
          size: size,
          state: WordState.learning,
          card: true,
        );

        expect(find.byType(NotebookWordPage), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
          'Aprendendo',
        );
        expect(find.byKey(NotebookWordKeys.learn), findsNothing);
        expect(find.text(NotebookLabels.aprender), findsNothing);
        expect(find.byKey(NotebookWordKeys.known), findsOneWidget);
        expect(find.byKey(NotebookWordKeys.ignore), findsOneWidget);

        final coralPrimaries = tester
            .widgetList<FilledButton>(find.byType(FilledButton))
            .where(
              (btn) =>
                  btn.style?.side?.resolve(const <WidgetState>{})?.color ==
                  AppColors.coral,
            );
        expect(coralPrimaries, isEmpty);
      },
    );

    testWidgets('Caderno Remover actions are danger text at $label', (
      tester,
    ) async {
      await _openWord(tester, jmdictPath: jmdictPath, size: size);

      await tester.scrollUntilVisible(
        find.byKey(NotebookWordKeys.removeFromNotebook),
        80,
        scrollable: find.descendant(
          of: find.byType(NotebookWordPage),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getRect(find.byKey(NotebookWordKeys.deleteCard)).top -
            tester.getRect(find.byKey(NotebookWordKeys.ignore)).bottom,
        closeTo(16, 0.5),
      );

      for (final key in [
        NotebookWordKeys.deleteCard,
        NotebookWordKeys.removeFromNotebook,
      ]) {
        final button = tester.widget<TextButton>(find.byKey(key));
        expect(
          button.style?.foregroundColor?.resolve(const <WidgetState>{}),
          AppColors.danger,
        );
        final overlay = button.style?.overlayColor;
        expect(overlay, isNotNull);
        expect(
          overlay!.resolve(const {WidgetState.hovered}),
          AppColors.dangerBg,
        );
        expect(
          overlay.resolve(const {WidgetState.pressed}),
          AppColors.dangerBg,
        );
        expect(
          overlay.resolve(const {WidgetState.focused}),
          AppColors.dangerBg,
        );
        expect(
          overlay.resolve(const {
            WidgetState.hovered,
            WidgetState.pressed,
            WidgetState.focused,
          }),
          AppColors.dangerBg,
        );
        expect(overlay.resolve(const <WidgetState>{}), Colors.transparent);
      }
    });

    testWidgets(
      'Caderno confirm dialog is danger filled and ghost cancel at $label',
      (tester) async {
        await _openWord(tester, jmdictPath: jmdictPath, size: size);

        await tester.scrollUntilVisible(
          find.byKey(NotebookWordKeys.removeFromNotebook),
          80,
          scrollable: find.descendant(
            of: find.byType(NotebookWordPage),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(NotebookWordKeys.removeFromNotebook));
        await tester.pumpAndSettle();

        _expectDangerDialogChrome(
          tester,
          title: 'Remover do Caderno?',
          cancelKey: NotebookWordKeys.removeFromNotebookCancel,
          confirmKey: NotebookWordKeys.removeFromNotebookConfirm,
        );

        await tester.tap(find.byKey(NotebookWordKeys.removeFromNotebookCancel));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(NotebookWordPage), findsOneWidget);
      },
    );

    testWidgets(
      'Remover card dialog is danger filled and ghost cancel at $label',
      (tester) async {
        final env = await _openWord(
          tester,
          jmdictPath: jmdictPath,
          size: size,
          state: WordState.learning,
          card: true,
        );
        final before = await _studySnapshot(env.db);

        await tester.scrollUntilVisible(
          find.byKey(NotebookWordKeys.deleteCard),
          80,
          scrollable: find.descendant(
            of: find.byType(NotebookWordPage),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(NotebookWordKeys.deleteCard));
        await tester.pumpAndSettle();

        _expectDangerDialogChrome(
          tester,
          title: 'Remover card?',
          cancelKey: NotebookWordKeys.deleteCardCancel,
          confirmKey: NotebookWordKeys.deleteCardConfirm,
        );

        await tester.tap(find.byKey(NotebookWordKeys.deleteCardCancel));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(NotebookWordPage), findsOneWidget);
        expect(await _studySnapshot(env.db), before);

        await tester.tap(find.byKey(NotebookWordKeys.deleteCard));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(NotebookWordKeys.deleteCardConfirm));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(NotebookWordPage), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(NotebookWordKeys.state)).data,
          'Salvo',
        );
        expect(await env.db.select(env.db.userCards).get(), isEmpty);
      },
    );

    testWidgets(
      'Apagar o card também dialog is danger filled and ghost cancel at $label',
      (tester) async {
        final env = await _openWord(
          tester,
          jmdictPath: jmdictPath,
          size: size,
          state: WordState.learning,
          card: true,
        );
        final before = await _persistSnapshot(env.db);

        await tester.scrollUntilVisible(
          find.byKey(NotebookWordKeys.removeFromNotebook),
          80,
          scrollable: find.descendant(
            of: find.byType(NotebookWordPage),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(NotebookWordKeys.removeFromNotebook));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(NotebookWordKeys.removeFromNotebookConfirm),
        );
        await tester.pumpAndSettle();

        _expectDangerDialogChrome(
          tester,
          title: 'Apagar o card também?',
          cancelKey: NotebookWordKeys.removeFromNotebookCardCancel,
          confirmKey: NotebookWordKeys.removeFromNotebookCardConfirm,
        );

        await tester.tap(
          find.byKey(NotebookWordKeys.removeFromNotebookCardCancel),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(NotebookWordPage), findsOneWidget);
        expect(await _persistSnapshot(env.db), before);

        await tester.tap(find.byKey(NotebookWordKeys.removeFromNotebook));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(NotebookWordKeys.removeFromNotebookConfirm),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(NotebookWordKeys.removeFromNotebookCardConfirm),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(NotebookPage), findsOneWidget);
        expect(find.byKey(NotebookKeys.row(env.wordId)), findsNothing);
        expect(await env.db.select(env.db.userWords).get(), isEmpty);
      },
    );

    testWidgets(
      'double Enter within 40 ms or held Enter does not confirm Apagar o card também at $label',
      (tester) async {
        final env = await _openWord(
          tester,
          jmdictPath: jmdictPath,
          size: size,
          state: WordState.learning,
          card: true,
        );
        final before = await _persistSnapshot(env.db);

        await tester.scrollUntilVisible(
          find.byKey(NotebookWordKeys.removeFromNotebook),
          80,
          scrollable: find.descendant(
            of: find.byType(NotebookWordPage),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();

        // Case 1: Enter, release, then Enter again ~40 ms later.
        await tester.tap(find.byKey(NotebookWordKeys.removeFromNotebook));
        await tester.pumpAndSettle();
        expect(find.text('Remover do Caderno?'), findsOneWidget);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.text('Apagar o card também?'), findsOneWidget);
        expect(await _persistSnapshot(env.db), before);

        await tester.tap(
          find.byKey(NotebookWordKeys.removeFromNotebookCardCancel),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(await _persistSnapshot(env.db), before);

        // Case 2: Held Enter (KeyRepeatEvent) across the transition.
        await tester.tap(find.byKey(NotebookWordKeys.removeFromNotebook));
        await tester.pumpAndSettle();
        expect(find.text('Remover do Caderno?'), findsOneWidget);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.text('Apagar o card também?'), findsOneWidget);
        expect(await _persistSnapshot(env.db), before);

        await tester.tap(
          find.byKey(NotebookWordKeys.removeFromNotebookCardCancel),
        );
        await tester.pumpAndSettle();
        expect(await _persistSnapshot(env.db), before);
      },
    );
  }
}

void _expectDangerDialogChrome(
  WidgetTester tester, {
  required String title,
  required Key cancelKey,
  required Key confirmKey,
}) {
  expect(find.byType(AlertDialog), findsOneWidget);
  expect(find.text(title), findsOneWidget);
  expect(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(OutlinedButton),
    ),
    findsNothing,
  );
  expect(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Cancelar'),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Remover'),
    ),
    findsOneWidget,
  );
  final cancel = tester.widget<TextButton>(find.byKey(cancelKey));
  expect(cancel, isA<TextButton>());
  expect(
    cancel.style?.foregroundColor?.resolve(const <WidgetState>{}),
    AppColors.text2,
  );
  expect(
    cancel.style?.backgroundColor?.resolve(const <WidgetState>{}),
    Colors.transparent,
  );
  final cancelSide = cancel.style?.side?.resolve(const <WidgetState>{});
  expect(
    cancelSide == null ||
        cancelSide.style == BorderStyle.none ||
        cancelSide.width == 0,
    isTrue,
  );
  final confirm = tester.widget<FilledButton>(find.byKey(confirmKey));
  expect(
    confirm.style?.backgroundColor?.resolve(const <WidgetState>{}),
    AppColors.danger,
  );
  expect(
    confirm.style?.backgroundColor?.resolve(const <WidgetState>{}),
    const Color(0xFFFF6A4D),
  );
  expect(
    confirm.style?.foregroundColor?.resolve(const <WidgetState>{}),
    AppColors.onCoral,
  );
  expect(
    confirm.style?.side?.resolve(const <WidgetState>{})?.color,
    AppColors.danger,
  );

  final filledDanger = tester
      .widgetList<FilledButton>(find.byType(FilledButton))
      .where(
        (btn) =>
            btn.style?.backgroundColor?.resolve(const <WidgetState>{}) ==
            AppColors.danger,
      );
  expect(filledDanger, hasLength(1));
}

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

class _Env {
  const _Env({
    required this.db,
    required this.wordId,
    required this.pageId,
    required this.stateUpdatedAt,
  });

  final AppDatabase db;
  final String wordId;
  final String pageId;
  final DateTime stateUpdatedAt;
}

typedef _SrsSnapshot = ({
  double easeFactor,
  double intervalDays,
  int repetitions,
  DateTime dueAt,
  String phase,
  String engineId,
});

Future<_Env> _openNotebook(
  WidgetTester tester, {
  required String jmdictPath,
  WordState state = WordState.saved,
  bool card = false,
  String? suspendReason,
  Size size = _phone,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);

  const wordId = 'eat';
  const pageId = 'page-eat';
  final seededAt = DateTime.utc(2026, 1, 1);

  await db
      .into(db.userWords)
      .insert(
        UserWordsCompanion.insert(
          id: wordId,
          seq: _taberuSeq,
          lemma: '食べる',
          reading: 'たべる',
          createdAt: seededAt,
        ),
      );
  await db
      .into(db.userWordStates)
      .insert(
        UserWordStatesCompanion.insert(
          wordId: wordId,
          state: state.name,
          updatedAt: seededAt,
        ),
      );
  if (card) {
    await db
        .into(db.userCards)
        .insert(
          UserCardsCompanion.insert(
            id: 'card-eat',
            wordId: wordId,
            kind: FlashcardKind.vocab.name,
            createdAt: DateTime.utc(2026, 2, 1),
            suspendReason: Value(suspendReason),
          ),
        );
    await db
        .into(db.userCardSrs)
        .insert(
          UserCardSrsCompanion.insert(
            cardId: 'card-eat',
            easeFactor: 2.36,
            intervalDays: 14,
            repetitions: 3,
            dueAt: _progressedDue,
            phase: CardPhase.review.name,
            engineId: kSm2JrEngineId,
          ),
        );
  }
  await _seedCrop(
    db,
    cropId: 'crop-later',
    pageId: 'page-later',
    ocrText: 'later sentence',
    createdAt: DateTime.utc(2026, 1, 3),
  );
  await _seedCrop(
    db,
    cropId: 'crop-first',
    pageId: pageId,
    ocrText: '食べたよ、相棒',
    createdAt: DateTime.utc(2026, 1, 4),
  );
  await db
      .into(db.cropWords)
      .insert(
        CropWordsCompanion.insert(
          cropId: 'crop-first',
          wordId: wordId,
          createdAt: DateTime.utc(2026, 1, 2),
        ),
      );
  await db
      .into(db.cropWords)
      .insert(
        CropWordsCompanion.insert(
          cropId: 'crop-later',
          wordId: wordId,
          createdAt: DateTime.utc(2026, 1, 5),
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
      ],
    ),
  );
  await tester.pumpAndSettle();

  const NotebookRoute().go(tester.element(find.byType(HomePage)));
  await tester.pumpAndSettle();
  final stateUpdatedAt =
      (await db.select(db.userWordStates).get()).single.updatedAt;
  return _Env(
    db: db,
    wordId: wordId,
    pageId: pageId,
    stateUpdatedAt: stateUpdatedAt,
  );
}

Future<_Env> _openWord(
  WidgetTester tester, {
  required String jmdictPath,
  WordState state = WordState.saved,
  bool card = false,
  String? suspendReason,
  Size size = _phone,
}) async {
  final env = await _openNotebook(
    tester,
    jmdictPath: jmdictPath,
    state: state,
    card: card,
    suspendReason: suspendReason,
    size: size,
  );
  await tester.tap(find.byKey(NotebookKeys.row(env.wordId)));
  await tester.pumpAndSettle();
  return env;
}

Future<_SrsSnapshot> _srsSnapshot(AppDatabase db) async {
  final row = (await db.select(db.userCardSrs).get()).single;
  return (
    easeFactor: row.easeFactor,
    intervalDays: row.intervalDays,
    repetitions: row.repetitions,
    dueAt: row.dueAt,
    phase: row.phase,
    engineId: row.engineId,
  );
}

typedef _StudySnapshot = ({
  String state,
  DateTime stateUpdatedAt,
  String? cardId,
  DateTime? cardCreatedAt,
  String? suspendReason,
  _SrsSnapshot? srs,
});

Future<_StudySnapshot> _studySnapshot(AppDatabase db) async {
  final state = (await db.select(db.userWordStates).get()).single;
  final cards = await db.select(db.userCards).get();
  final card = cards.isEmpty ? null : cards.single;
  return (
    state: state.state,
    stateUpdatedAt: state.updatedAt,
    cardId: card?.id,
    cardCreatedAt: card?.createdAt,
    suspendReason: card?.suspendReason,
    srs: card == null ? null : await _srsSnapshot(db),
  );
}

Future<Set<String>> _tableNames(AppDatabase db) async {
  final rows = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  return {for (final row in rows) row.read<String>('name')};
}

Future<void> _seedCrop(
  AppDatabase db, {
  required String cropId,
  required String pageId,
  required String ocrText,
  required DateTime createdAt,
}) async {
  await db
      .into(db.capturedPages)
      .insert(
        CapturedPagesCompanion.insert(
          id: pageId,
          sha256: pageId,
          createdAt: createdAt,
        ),
        mode: InsertMode.insertOrIgnore,
      );
  await db
      .into(db.capturedCrops)
      .insert(
        CapturedCropsCompanion.insert(
          id: cropId,
          pageId: pageId,
          ocrText: ocrText,
          engineId: 'fake',
          left: 0.1,
          top: 0.1,
          width: 0.5,
          height: 0.5,
          createdAt: createdAt,
        ),
      );
}

Future<void> _tapDeleteCard(
  WidgetTester tester, {
  required bool confirm,
}) async {
  final delete = find.byKey(NotebookWordKeys.deleteCard);
  await tester.scrollUntilVisible(
    delete,
    80,
    scrollable: find.descendant(
      of: find.byType(NotebookWordPage),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(delete);
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
  expect(find.text('Remover card?'), findsOneWidget);
  final key = confirm
      ? NotebookWordKeys.deleteCardConfirm
      : NotebookWordKeys.deleteCardCancel;
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _tapRemoveFromNotebook(
  WidgetTester tester, {
  required bool confirmFirst,
  bool? confirmSecond,
}) async {
  final button = find.byKey(NotebookWordKeys.removeFromNotebook);
  await tester.scrollUntilVisible(
    button,
    80,
    scrollable: find.descendant(
      of: find.byType(NotebookWordPage),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
  expect(find.text('Remover do Caderno?'), findsOneWidget);
  expect(find.text('Apagar o card também?'), findsNothing);
  await tester.tap(
    find.byKey(
      confirmFirst
          ? NotebookWordKeys.removeFromNotebookConfirm
          : NotebookWordKeys.removeFromNotebookCancel,
    ),
  );
  await tester.pumpAndSettle();
  if (confirmSecond == null) {
    expect(find.text('Apagar o card também?'), findsNothing);
    return;
  }
  expect(find.byType(AlertDialog), findsOneWidget);
  expect(find.text('Apagar o card também?'), findsOneWidget);
  await tester.tap(
    find.byKey(
      confirmSecond
          ? NotebookWordKeys.removeFromNotebookCardConfirm
          : NotebookWordKeys.removeFromNotebookCardCancel,
    ),
  );
  await tester.pumpAndSettle();
}

Future<Map<String, Object>> _persistSnapshot(
  AppDatabase db, {
  bool includeWordGraph = true,
}) async {
  final crops = await db.select(db.capturedCrops).get()
    ..sort((a, b) => a.id.compareTo(b.id));
  final pages = await db.select(db.capturedPages).get()
    ..sort((a, b) => a.id.compareTo(b.id));
  if (!includeWordGraph) {
    return {'crops': crops, 'pages': pages};
  }
  final words = await db.select(db.userWords).get()
    ..sort((a, b) => a.id.compareTo(b.id));
  final states = await db.select(db.userWordStates).get()
    ..sort((a, b) => a.wordId.compareTo(b.wordId));
  final links = await db.select(db.cropWords).get()
    ..sort((a, b) {
      final byCrop = a.cropId.compareTo(b.cropId);
      return byCrop != 0 ? byCrop : a.wordId.compareTo(b.wordId);
    });
  final cards = await db.select(db.userCards).get()
    ..sort((a, b) => a.id.compareTo(b.id));
  final srs = await db.select(db.userCardSrs).get()
    ..sort((a, b) => a.cardId.compareTo(b.cardId));
  final logs = await db.select(db.userReviewLogs).get()
    ..sort((a, b) => a.id.compareTo(b.id));
  return {
    'crops': crops,
    'pages': pages,
    'words': words,
    'states': states,
    'cropWords': links,
    'cards': cards,
    'srs': srs,
    'logs': logs,
  };
}

void _expectNoOutOfScopeControls(WidgetTester tester) {
  expect(find.text('Remover palavra'), findsNothing);
  expect(find.text('Remove'), findsNothing);
  expect(find.text('Add card'), findsNothing);
  expect(find.text('Salvar'), findsNothing);
  expect(find.byType(DeckPage), findsNothing);
  expect(find.byIcon(Icons.delete_outline), findsNothing);
}

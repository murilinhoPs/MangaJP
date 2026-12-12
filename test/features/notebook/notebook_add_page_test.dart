import 'dart:io';

import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:manga_jp/features/dictionary/data/jmnedict_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/app.dart';
import 'package:manga_jp/core/database/app_database.dart';
import 'package:manga_jp/core/database/app_database_provider.dart';
import 'package:manga_jp/core/router/routes.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_provider.dart';
import 'package:manga_jp/features/dictionary/data/jmnedict_provider.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/dictionary/presentation/kanji_sheet.dart';
import 'package:manga_jp/features/dictionary/presentation/lookup_sheet.dart';
import 'package:manga_jp/features/home/presentation/home_page.dart';
import 'package:manga_jp/features/notebook/presentation/notebook_add_page.dart';
import 'package:manga_jp/features/notebook/presentation/notebook_labels.dart';
import 'package:manga_jp/features/notebook/presentation/notebook_page.dart';
import 'package:manga_jp/features/pages/domain/page_labels.dart';

import '../dictionary/bake_jmdict_fixture.dart';

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);
const _catSeq = 1583470;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late String jmdictPath;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('notebook_add_');
    jmdictPath = await bakeJmdictFixture(tmp);
  });

  tearDownAll(() async {
    if (tmp.existsSync()) {
      await tmp.delete(recursive: true);
    }
  });

  for (final size in [_phone, _desktop]) {
    testWidgets(
      'names with the same reading remain distinct at ${size.width}',
      (tester) async {
        final namesDb = sqlite.sqlite3.openInMemory();
        addTearDown(namesDb.close);
        namesDb.execute('''
        CREATE TABLE names(seq INTEGER PRIMARY KEY, types TEXT, readings TEXT);
        CREATE TABLE name_forms(text TEXT, seq INTEGER);
        INSERT INTO names VALUES (1, '["fem"]', '["ことゆき"]');
        INSERT INTO names VALUES (2, '["given"]', '["ことゆき"]');
        INSERT INTO name_forms VALUES ('ことゆき', 1), ('琴雪', 1),
          ('ことゆき', 2), ('事行', 2);
      ''');
        final db = await _openNotebook(
          tester,
          jmdictPath: jmdictPath,
          size: size,
          names: JmnedictService(namesDb),
        );
        await tester.tap(find.byKey(NotebookKeys.add));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(NotebookAddKeys.field), 'ことゆき');
        await tester.pumpAndSettle();
        expect(find.textContaining('琴雪'), findsOneWidget);
        expect(find.textContaining('事行'), findsOneWidget);
        expect(find.byKey(NotebookAddKeys.word(-1)), findsOneWidget);
        expect(find.byKey(NotebookAddKeys.word(-2)), findsOneWidget);
        await tester.tap(find.byKey(NotebookAddKeys.word(-2)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(LookupSheetKeys.save));
        await tester.pumpAndSettle();
        final words = await db.select(db.userWords).get();
        expect(words.single.seq, -2);
        expect(words.single.lemma, 'ことゆき');
        expect(words.single.reading, 'ことゆき');
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [_phone, _desktop]) {
    testWidgets(
      'Adicionar opens search at ${size.width.toInt()}×${size.height.toInt()}',
      (tester) async {
        final db = await _openNotebook(
          tester,
          jmdictPath: jmdictPath,
          size: size,
        );

        expect(find.byKey(NotebookKeys.add), findsOneWidget);
        await tester.tap(find.byKey(NotebookKeys.tabKanji));
        await tester.pumpAndSettle();
        expect(find.byKey(NotebookKeys.add), findsOneWidget);

        await tester.tap(find.byKey(NotebookKeys.add));
        await tester.pumpAndSettle();
        expect(find.byKey(NotebookAddKeys.hint), findsOneWidget);
        expect(find.text(NotebookLabels.addHint), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.enterText(find.byKey(NotebookAddKeys.field), '猫');
        await tester.pumpAndSettle();
        expect(find.byKey(NotebookAddKeys.word(_catSeq)), findsOneWidget);
        expect(find.byKey(NotebookAddKeys.kanjiLiteral('猫')), findsOneWidget);
        expect(find.byKey(NotebookAddKeys.custom), findsNothing);
        expect(await db.select(db.userWords).get(), isEmpty);

        await tester.tap(find.byKey(NotebookAddKeys.word(_catSeq)));
        await tester.pumpAndSettle();
        expect(find.byKey(LookupSheetKeys.phrase), findsNothing);
        await tester.tap(find.byKey(LookupSheetKeys.save));
        await tester.pumpAndSettle();

        final words = await db.select(db.userWords).get();
        expect(words, hasLength(1));
        expect(words.single.lemma, '猫');
        expect(
          (await db.select(db.userWordStates).get()).single.state,
          'saved',
        );
        expect(await db.select(db.cropWords).get(), isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in [_phone, _desktop]) {
    testWidgets(
      'kana search opens and saves kanji without a page at ${size.width}',
      (tester) async {
        final db = await _openNotebook(
          tester,
          jmdictPath: jmdictPath,
          size: size,
        );
        await tester.tap(find.byKey(NotebookKeys.add));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(NotebookAddKeys.field), 'ねこ');
        await tester.pumpAndSettle();
        expect(find.byKey(NotebookAddKeys.kanjiLiteral('猫')), findsNothing);
        await tester.tap(find.byKey(NotebookAddKeys.word(_catSeq)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(LookupSheetKeys.kanji('猫', 0)));
        await tester.pumpAndSettle();
        expect(find.byKey(KanjiSheetKeys.sheet), findsOneWidget);
        await tester.tap(find.byKey(KanjiSheetKeys.save));
        await tester.pumpAndSettle();

        final saved = await db.select(db.savedKanji).get();
        expect(saved, hasLength(1));
        expect(saved.single.literal, '猫');
        expect(saved.single.originPageId, isNull);
        expect(await db.select(db.capturedPages).get(), isEmpty);
        expect(await db.select(db.capturedCrops).get(), isEmpty);
        expect(await db.select(db.userWords).get(), isEmpty);
        expect(find.byKey(LookupSheetKeys.save), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('食べた offers 食べる and its kanji', (tester) async {
    await _openNotebook(tester, jmdictPath: jmdictPath, size: _phone);
    await tester.tap(find.byKey(NotebookKeys.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(NotebookAddKeys.field), '食べた');
    await tester.pumpAndSettle();

    expect(find.text('食べる'), findsOneWidget);
    expect(find.byKey(NotebookAddKeys.kanjiLiteral('食')), findsOneWidget);
    expect(find.byKey(NotebookAddKeys.custom), findsNothing);
  });

  testWidgets('a sentence is not split into words', (tester) async {
    await _openNotebook(tester, jmdictPath: jmdictPath, size: _phone);
    await tester.tap(find.byKey(NotebookKeys.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(NotebookAddKeys.field), '猫を食べた');
    await tester.pumpAndSettle();

    expect(find.byKey(NotebookAddKeys.miss), findsOneWidget);
    expect(find.byKey(NotebookAddKeys.custom), findsOneWidget);
    expect(find.byKey(NotebookAddKeys.kanjiLiteral('猫')), findsOneWidget);
    expect(find.byKey(NotebookAddKeys.kanjiLiteral('食')), findsOneWidget);
    expect(find.text('食べる'), findsNothing);
  });

  testWidgets('custom save needs a note and writes no crop', (tester) async {
    final db = await _openNotebook(
      tester,
      jmdictPath: jmdictPath,
      size: _phone,
    );
    await tester.tap(find.byKey(NotebookKeys.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(NotebookAddKeys.field), 'ぴよ');
    await tester.pumpAndSettle();

    expect(find.text(NotebookLabels.addMiss), findsOneWidget);
    await tester.tap(find.byKey(NotebookAddKeys.custom));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.phrase), findsNothing);

    final blocked = tester.widget<InkWell>(
      find.descendant(
        of: find.byKey(LookupSheetKeys.save),
        matching: find.byType(InkWell),
      ),
    );
    expect(blocked.onTap, isNull);

    await tester.enterText(find.byKey(LookupSheetKeys.note), 'nome');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(LookupSheetKeys.save));
    await tester.pumpAndSettle();

    final words = await db.select(db.userWords).get();
    expect(words, hasLength(1));
    expect(words.single.lemma, 'ぴよ');
    expect(words.single.reading, 'ぴよ');
    expect(words.single.userNote, 'nome');
    expect(await db.select(db.cropWords).get(), isEmpty);
  });

  testWidgets('先 opens the kanji card and saves with no origin page', (
    tester,
  ) async {
    final db = await _openNotebook(
      tester,
      jmdictPath: jmdictPath,
      size: _desktop,
    );
    await tester.tap(find.byKey(NotebookKeys.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(NotebookAddKeys.field), '先');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(NotebookAddKeys.kanjiLiteral('先')));
    await tester.pumpAndSettle();
    expect(find.byKey(KanjiSheetKeys.sheet), findsOneWidget);
    await tester.tap(find.byKey(KanjiSheetKeys.save));
    await tester.pumpAndSettle();

    final saved = await db.select(db.savedKanji).get();
    expect(saved, hasLength(1));
    expect(saved.single.literal, '先');
    expect(saved.single.originPageId, isNull);
    expect(await db.select(db.userWords).get(), isEmpty);
  });

  testWidgets('missing dictionary shows Portuguese and no custom entry', (
    tester,
  ) async {
    await _openNotebook(
      tester,
      jmdictPath: jmdictPath,
      size: _phone,
      dictionaryUnavailable: true,
    );
    await tester.tap(find.byKey(NotebookKeys.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(NotebookAddKeys.field), '猫');
    await tester.pumpAndSettle();

    expect(find.byKey(NotebookAddKeys.error), findsOneWidget);
    expect(find.text(PageLabels.dicionarioIndisponivel), findsOneWidget);
    expect(find.byKey(NotebookAddKeys.custom), findsNothing);
    expect(find.byKey(NotebookAddKeys.miss), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<AppDatabase> _openNotebook(
  WidgetTester tester, {
  required String jmdictPath,
  required Size size,
  bool dictionaryUnavailable = false,
  JmnedictService? names,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);

  await tester.pumpWidget(
    MangaJpApp(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => db),
        if (dictionaryUnavailable)
          dictionaryLookupProvider.overrideWith(
            (ref) async =>
                throw const DictionaryUnavailable('assets/dict/jmdict.sqlite'),
          )
        else
          jmdictServiceProvider.overrideWith((ref) async {
            final service = JmdictService()..openFile(jmdictPath);
            ref.onDispose(service.close);
            return service;
          }),
        // The bundled name file is not part of this fixture. Opening it
        // leaves «Procurando nomes…» up, and pumpAndSettle does not wait.
        jmnedictServiceProvider.overrideWith((ref) async => names),
      ],
    ),
  );
  await tester.pumpAndSettle();
  const NotebookRoute().go(tester.element(find.byType(HomePage)));
  await tester.pumpAndSettle();
  return db;
}

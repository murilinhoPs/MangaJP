import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/database/app_database.dart';
import 'package:manga_jp/features/pages/data/page_image_store.dart';
import 'package:manga_jp/features/pages/data/pages_repository.dart';

void main() {
  late AppDatabase db;
  late PagesRepository pages;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    pages = PagesRepository(db);
  });

  tearDown(() => db.close());

  test('Sim deletes exclusive words and unlinks a word on two pages', () async {
    await _page(db, pages, id: 'page-a', cropId: 'crop-a', text: '猫を食べた');
    await _page(db, pages, id: 'page-b', cropId: 'crop-b', text: '町');
    await _word(db, id: 'only-a', seq: 1, cropId: 'crop-a', withCard: true);
    await _word(db, id: 'shared', seq: 2, cropId: 'crop-a');
    await db.wordsDao.insertCropWord(
      CropWordsCompanion.insert(
        cropId: 'crop-b',
        wordId: 'shared',
        createdAt: DateTime.utc(2026, 1, 2),
      ),
    );

    expect(await pages.exclusiveWordCount('page-a'), 1);

    final path = await pages.deletePage(
      pageId: 'page-a',
      deleteExclusiveWords: true,
    );
    expect(path, 'pages/page-a.png');
    expect(await pages.pageById('page-a'), isNull);
    expect(await pages.cropsForPage('page-a'), isEmpty);
    expect(await db.wordsDao.wordById('only-a'), isNull);
    expect(await db.cardsDao.cardForWord('only-a'), isNull);
    expect(await db.wordsDao.wordById('shared'), isNotNull);
    expect(await db.wordsDao.firstCropFor('shared'), isNotNull);
    expect((await db.wordsDao.firstCropFor('shared'))!.pageId, 'page-b');
    expect(await pages.pageById('page-b'), isNotNull);
  });

  test('deleted page leaves the list and the recent Home query', () async {
    await _page(db, pages, id: 'page-a', cropId: 'crop-a', text: '猫');
    await _page(db, pages, id: 'page-b', cropId: 'crop-b', text: '町');
    final afterDelete = pages.watchPageEntries().skip(1).first;

    await pages.deletePage(pageId: 'page-a', deleteExclusiveWords: true);

    expect((await pages.listPages()).map((page) => page.id), ['page-b']);
    expect((await pages.listRecentPages()).map((page) => page.id), ['page-b']);
    final rows = await afterDelete.timeout(const Duration(seconds: 2));
    expect(rows.map((row) => row.id), ['page-b']);
  });

  test('Não copies the balloon and keeps the word', () async {
    await _page(db, pages, id: 'page-a', cropId: 'crop-a', text: '猫を食べた');
    await _word(db, id: 'only-a', seq: 1, cropId: 'crop-a', withCard: true);

    await pages.deletePage(pageId: 'page-a', deleteExclusiveWords: false);

    final word = await db.wordsDao.wordById('only-a');
    expect(word, isNotNull);
    expect(word!.contextSentence, '猫を食べた');
    expect(await db.cardsDao.cardForWord('only-a'), isNotNull);
    expect(await db.wordsDao.firstCropFor('only-a'), isNull);
    expect(await pages.pageById('page-a'), isNull);
  });

  test('Não does not overwrite a sentence already stored', () async {
    await _page(db, pages, id: 'page-a', cropId: 'crop-a', text: '新しい');
    await _word(db, id: 'only-a', seq: 1, cropId: 'crop-a');
    await (db.update(db.userWords)..where((t) => t.id.equals('only-a'))).write(
      const UserWordsCompanion(contextSentence: Value('antiga')),
    );

    await pages.deletePage(pageId: 'page-a', deleteExclusiveWords: false);

    final word = await db.wordsDao.wordById('only-a');
    expect(word!.contextSentence, 'antiga');
  });

  test('missing page and missing png are not errors', () async {
    expect(
      await pages.deletePage(pageId: 'gone', deleteExclusiveWords: true),
      isNull,
    );
    expect(await pages.countPages(), 0);

    await _page(db, pages, id: 'page-a', cropId: 'crop-a', text: '猫');
    final path = await pages.deletePage(
      pageId: 'page-a',
      deleteExclusiveWords: true,
    );
    await expectLater(
      const PageImageStore().deleteStoredImage(path),
      completes,
    );
    await expectLater(
      const PageImageStore(documentsPath: '/tmp/mangajp-133-missing-docs')
          .deleteStoredImage('pages/nope.png'),
      completes,
    );
  });

  test('a second page keeps its own file path', () async {
    final dir = Directory.systemTemp.createTempSync('page-delete-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = PageImageStore(documentsPath: dir.path);
    await store.savePageImage(
      pageId: 'page-a',
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    await store.savePageImage(
      pageId: 'page-b',
      bytes: Uint8List.fromList([4, 5, 6]),
    );
    await _page(db, pages, id: 'page-a', cropId: 'crop-a', text: '猫');

    final path = await pages.deletePage(
      pageId: 'page-a',
      deleteExclusiveWords: false,
    );
    await store.deleteStoredImage(path);

    expect(File('${dir.path}/pages/page-a.png').existsSync(), isFalse);
    expect(File('${dir.path}/pages/page-b.png').existsSync(), isTrue);
  });
}

Future<void> _page(
  AppDatabase db,
  PagesRepository pages, {
  required String id,
  required String cropId,
  required String text,
}) async {
  await pages.saveRecognizedCrop(
    pageId: id,
    sourceSha256: 'sha-$id',
    left: 0.1,
    top: 0.1,
    width: 0.2,
    height: 0.2,
    ocrText: text,
    engineId: 'manga_ocr',
    imagePath: 'pages/$id.png',
  );
  final crops = await pages.cropsForPage(id);
  if (crops.single.id == cropId) {
    return;
  }
  await db.customStatement('UPDATE crops SET id = ? WHERE id = ?', [
    cropId,
    crops.single.id,
  ]);
}

Future<void> _word(
  AppDatabase db, {
  required String id,
  required int seq,
  required String cropId,
  bool withCard = false,
}) async {
  final now = DateTime.utc(2026, 1, 1);
  await db.wordsDao.insertWord(
    UserWordsCompanion.insert(
      id: id,
      seq: seq,
      lemma: id,
      reading: 'よみ',
      createdAt: now,
    ),
  );
  await db.wordsDao.insertState(
    UserWordStatesCompanion.insert(
      wordId: id,
      state: 'learning',
      updatedAt: now,
    ),
  );
  await db.wordsDao.insertCropWord(
    CropWordsCompanion.insert(cropId: cropId, wordId: id, createdAt: now),
  );
  if (!withCard) {
    return;
  }
  await db.cardsDao.insertCard(
    UserCardsCompanion.insert(
      id: 'card-$id',
      wordId: id,
      kind: 'vocab',
      createdAt: now,
    ),
  );
  await db.cardsDao.insertSrs(
    UserCardSrsCompanion.insert(
      cardId: 'card-$id',
      easeFactor: 2.5,
      intervalDays: 0,
      repetitions: 0,
      dueAt: now,
      phase: 'new',
      engineId: 'sm2-jr@1',
    ),
  );
  await db.cardsDao.insertLog(
    UserReviewLogsCompanion.insert(
      id: 'log-$id',
      cardId: 'card-$id',
      ratedAt: now,
      rating: 3,
      quality: 3,
      engineId: 'sm2-jr@1',
      isDrill: 0,
    ),
  );
}

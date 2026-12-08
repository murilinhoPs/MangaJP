import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/database/app_database.dart';
import 'package:manga_jp/features/backup/data/backup_repository.dart';
import 'package:manga_jp/features/backup/domain/backup_codec.dart';
import 'package:manga_jp/features/notebook/data/notebook_repository.dart';
import 'package:manga_jp/features/words/domain/word_state.dart';

void main() {
  test(
    'list is first_saved_at descending for every listed word_state',
    () async {
      final env = await _openRepo();
      addTearDown(env.db.close);

      await _seedWord(
        env.db,
        id: 'oldest',
        seq: 1,
        lemma: '古い',
        reading: 'ふるい',
        state: WordState.saved,
        createdAt: DateTime.utc(2026, 1, 1),
      );
      await _seedWord(
        env.db,
        id: 'middle',
        seq: 2,
        lemma: '学ぶ',
        reading: 'まなぶ',
        state: WordState.learning,
        createdAt: DateTime.utc(2026, 2, 1),
      );
      await _seedWord(
        env.db,
        id: 'newest',
        seq: 3,
        lemma: '知る',
        reading: 'しる',
        state: WordState.known,
        createdAt: DateTime.utc(2026, 3, 1),
      );
      await _seedWord(
        env.db,
        id: 'ignored',
        seq: 4,
        lemma: '無視',
        reading: 'むし',
        state: WordState.ignored,
        createdAt: DateTime.utc(2026, 2, 15),
      );
      await _seedWord(
        env.db,
        id: 'no-state',
        seq: 5,
        lemma: '無し',
        reading: 'なし',
        createdAt: DateTime.utc(2026, 4, 1),
      );
      await _seedWord(
        env.db,
        id: 'unknown',
        seq: 6,
        lemma: '不明',
        reading: 'ふめい',
        state: WordState.unknown,
        createdAt: DateTime.utc(2026, 5, 1),
      );

      final listed = await env.notebook.list();
      expect(listed.map((row) => row.wordId).toList(), [
        'newest',
        'ignored',
        'middle',
        'oldest',
      ]);
      expect(listed.map((row) => row.firstSavedAt.toUtc()).toList(), [
        DateTime.utc(2026, 3, 1),
        DateTime.utc(2026, 2, 15),
        DateTime.utc(2026, 2, 1),
        DateTime.utc(2026, 1, 1),
      ]);
      for (var i = 0; i < listed.length - 1; i++) {
        expect(
          listed[i].firstSavedAt.isAfter(listed[i + 1].firstSavedAt),
          isTrue,
        );
      }
    },
  );

  test('search matches lemma and reading', () async {
    final env = await _openRepo();
    addTearDown(env.db.close);

    await _seedWord(
      env.db,
      id: 'eat',
      seq: 10,
      lemma: '食べる',
      reading: 'たべる',
      state: WordState.saved,
      createdAt: DateTime.utc(2026, 1, 2),
    );
    await _seedWord(
      env.db,
      id: 'drink',
      seq: 11,
      lemma: '飲む',
      reading: 'のむ',
      state: WordState.saved,
      createdAt: DateTime.utc(2026, 1, 1),
    );

    final byLemma = await env.notebook.list(search: '食べ');
    expect(byLemma, hasLength(1));
    expect(byLemma.single.wordId, 'eat');
    expect(byLemma.single.lemma, '食べる');

    final byReading = await env.notebook.list(search: 'のむ');
    expect(byReading, hasLength(1));
    expect(byReading.single.wordId, 'drink');
    expect(byReading.single.reading, 'のむ');
  });

  test('state filter hides the other states', () async {
    final env = await _openRepo();
    addTearDown(env.db.close);

    await _seedWord(
      env.db,
      id: 'saved',
      seq: 20,
      lemma: '保存',
      reading: 'ほぞん',
      state: WordState.saved,
      createdAt: DateTime.utc(2026, 1, 4),
    );
    await _seedWord(
      env.db,
      id: 'learning',
      seq: 21,
      lemma: '学習',
      reading: 'がくしゅう',
      state: WordState.learning,
      createdAt: DateTime.utc(2026, 1, 3),
    );
    await _seedWord(
      env.db,
      id: 'known',
      seq: 22,
      lemma: '既知',
      reading: 'きち',
      state: WordState.known,
      createdAt: DateTime.utc(2026, 1, 2),
    );
    await _seedWord(
      env.db,
      id: 'ignored',
      seq: 23,
      lemma: '無視',
      reading: 'むし',
      state: WordState.ignored,
      createdAt: DateTime.utc(2026, 1, 1),
    );

    final learning = await env.notebook.list(state: WordState.learning);
    expect(learning.map((row) => row.wordId).toList(), ['learning']);
    expect(learning.single.state, WordState.learning);

    final known = await env.notebook.list(state: WordState.known);
    expect(known.map((row) => row.wordId).toList(), ['known']);
    expect(known.single.state, WordState.known);
    expect(known.map((row) => row.state), isNot(contains(WordState.saved)));
    expect(known.map((row) => row.state), isNot(contains(WordState.learning)));
    expect(known.map((row) => row.state), isNot(contains(WordState.ignored)));
  });

  test(
    'byId returns lemma, reading, state, and the first crop sentence',
    () async {
      final env = await _openRepo();
      addTearDown(env.db.close);

      await _seedWord(
        env.db,
        id: 'eat',
        seq: 1358280,
        lemma: '食べる',
        reading: 'たべる',
        state: WordState.saved,
        createdAt: DateTime.utc(2026, 1, 1),
      );
      await _seedCrop(
        env.db,
        cropId: 'crop-second',
        pageId: 'page-later',
        ocrText: 'second sentence',
        createdAt: DateTime.utc(2026, 1, 3),
      );
      await _seedCrop(
        env.db,
        cropId: 'crop-first',
        pageId: 'page-first',
        ocrText: '食べたよ',
        createdAt: DateTime.utc(2026, 1, 4),
      );
      await _linkCrop(
        env.db,
        cropId: 'crop-first',
        wordId: 'eat',
        createdAt: DateTime.utc(2026, 1, 2),
      );
      await _linkCrop(
        env.db,
        cropId: 'crop-second',
        wordId: 'eat',
        createdAt: DateTime.utc(2026, 1, 5),
      );

      final detail = await env.notebook.byId('eat');
      expect(detail, isNotNull);
      expect(detail!.wordId, 'eat');
      expect(detail.seq, 1358280);
      expect(detail.lemma, '食べる');
      expect(detail.reading, 'たべる');
      expect(detail.state, WordState.saved);
      expect(detail.sentence, '食べたよ');
      expect(detail.pageId, 'page-first');
      expect(detail.sentence, isNot('second sentence'));
    },
  );

  test('byId is null when the word does not exist', () async {
    final env = await _openRepo();
    addTearDown(env.db.close);
    expect(await env.notebook.byId('missing'), isNull);
  });

  test('a word with no page has no sentence and no page link', () async {
    final env = await _openRepo();
    addTearDown(env.db.close);
    await _seedWord(
      env.db,
      id: 'cat',
      seq: 1583470,
      lemma: '猫',
      reading: 'ねこ',
      state: WordState.saved,
      createdAt: DateTime.utc(2026, 4, 1),
    );

    final detail = await env.notebook.byId('cat');
    expect(detail, isNotNull);
    expect(detail!.sentence, isNull);
    expect(detail.pageId, isNull);
    expect(await env.db.select(env.db.cropWords).get(), isEmpty);
  });

  test('a kept sentence shows without a page and survives backup', () async {
    final env = await _openRepo();
    addTearDown(env.db.close);
    await _seedWord(
      env.db,
      id: 'kept',
      seq: 1358280,
      lemma: '食べる',
      reading: 'たべる',
      state: WordState.learning,
      createdAt: DateTime.utc(2026, 4, 2),
    );
    await (env.db.update(env.db.userWords)..where((t) => t.id.equals('kept')))
        .write(const UserWordsCompanion(contextSentence: Value('猫を食べた')));

    final detail = await env.notebook.byId('kept');
    expect(detail!.sentence, '猫を食べた');
    expect(detail.pageId, isNull);

    final json = encodeBackupJson(await BackupRepository(env.db).export());
    final other = AppDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    await BackupRepository(other).restoreJson(json);
    final restored = await NotebookRepository(other).byId('kept');
    expect(restored!.sentence, '猫を食べた');
    expect(restored.pageId, isNull);
    expect(await other.select(other.cropWords).get(), isEmpty);
  });
}

class _Env {
  const _Env({required this.db, required this.notebook});

  final AppDatabase db;
  final NotebookRepository notebook;
}

Future<_Env> _openRepo() async {
  final db = AppDatabase(NativeDatabase.memory());
  return _Env(db: db, notebook: NotebookRepository(db));
}

Future<void> _seedWord(
  AppDatabase db, {
  required String id,
  required int seq,
  required String lemma,
  required String reading,
  WordState? state,
  required DateTime createdAt,
}) async {
  await db
      .into(db.userWords)
      .insert(
        UserWordsCompanion.insert(
          id: id,
          seq: seq,
          lemma: lemma,
          reading: reading,
          createdAt: createdAt,
        ),
      );
  if (state == null) {
    return;
  }
  await db
      .into(db.userWordStates)
      .insert(
        UserWordStatesCompanion.insert(
          wordId: id,
          state: state.name,
          updatedAt: createdAt,
        ),
      );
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

Future<void> _linkCrop(
  AppDatabase db, {
  required String cropId,
  required String wordId,
  required DateTime createdAt,
}) async {
  await db
      .into(db.cropWords)
      .insert(
        CropWordsCompanion.insert(
          cropId: cropId,
          wordId: wordId,
          createdAt: createdAt,
        ),
      );
}

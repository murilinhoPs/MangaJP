import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/app_database_provider.dart';
import '../../../core/utils/ids.dart';
import '../domain/ocr_block_geometry.dart';
import '../domain/page.dart';
import '../domain/page_crop.dart';
import '../domain/page_list_entry.dart';
import '../domain/recent_pages.dart';
import 'ocr_blocks_json.dart';

part 'pages_repository.g.dart';

@Riverpod(keepAlive: true)
PagesRepository pagesRepository(Ref ref) {
  return PagesRepository(ref.watch(appDatabaseProvider));
}

/// Pages + crops persistence (M1.1: OCR text; lookup/save is dictionary/words).
class PagesRepository {
  const PagesRepository(this._db);

  final AppDatabase _db;

  /// Persist one OCR crop on [pageId].
  ///
  /// Dedupes by **geometry** (`left`/`top`/`width`/`height`) on that page:
  /// identical rects count as one row, and an OCR retry of a crop already
  /// written for this page returns the existing row instead of inserting
  /// another. A different rect on the same page is a new crop.
  Future<PageCrop> saveRecognizedCrop({
    required String pageId,
    required String sourceSha256,
    required double left,
    required double top,
    required double width,
    required double height,
    required String ocrText,
    required String engineId,
    String? imagePath,
    List<OcrBlockGeometry> ocrBlocks = const [],
  }) async {
    final now = DateTime.now().toUtc();
    await _db.pagesDao.insertPage(
      CapturedPagesCompanion.insert(
        id: pageId,
        sha256: sourceSha256,
        createdAt: now,
        imagePath: Value(imagePath),
      ),
    );
    if (imagePath != null) {
      await _db.pagesDao.setImagePathIfNull(pageId, imagePath);
    }
    final existing = await cropsForPage(pageId);
    for (final crop in existing) {
      if (crop.left == left &&
          crop.top == top &&
          crop.width == width &&
          crop.height == height) {
        return crop;
      }
    }
    final cropId = newId();
    final blocksJson = OcrBlocksJson.encode(ocrBlocks);
    await _db.pagesDao.insertCrop(
      CapturedCropsCompanion.insert(
        id: cropId,
        pageId: pageId,
        ocrText: ocrText,
        engineId: engineId,
        left: left,
        top: top,
        width: width,
        height: height,
        createdAt: now,
        ocrBlocksJson: Value(blocksJson),
      ),
    );
    return PageCrop(
      id: cropId,
      pageId: pageId,
      ocrText: ocrText,
      engineId: engineId,
      left: left,
      top: top,
      width: width,
      height: height,
      createdAt: now,
      ocrBlocks: ocrBlocks,
    );
  }

  Future<List<PageCrop>> listCrops() async {
    final rows = await _db.pagesDao.listCrops();
    return [for (final row in rows) _toCrop(row)];
  }

  Future<List<PageCrop>> cropsForPage(String pageId) async {
    final rows = await _db.pagesDao.cropsForPage(pageId);
    return [for (final row in rows) _toCrop(row)];
  }

  Future<void> updateCropOcr({
    required String cropId,
    required String ocrText,
  }) {
    return _db.pagesDao.updateCropOcr(cropId: cropId, ocrText: ocrText);
  }

  Future<MangaPage?> pageById(String id) async {
    final row = await (_db.select(
      _db.capturedPages,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return _toPage(row);
  }

  /// Newest [limit] pages (`created_at` descending). Does not load crops.
  Future<List<MangaPage>> listRecentPages({
    int limit = RecentPages.limit,
  }) async {
    final rows = await _db.pagesDao.listRecentPages(limit);
    return [for (final row in rows) _toPage(row)];
  }

  /// Full history, newest first. Does not load crops.
  Future<List<MangaPage>> listPages() async {
    final rows = await _db.pagesDao.listPages();
    return [for (final row in rows) _toPage(row)];
  }

  /// Full `/pages` history with the first crop's OCR as title/thumb source.
  Future<List<PageListEntry>> listPageEntries() async {
    final rows = await _db.pagesDao.listPagesWithFirstOcr();
    return [for (final row in rows) _toListEntry(row)];
  }

  /// Live `/pages` history. Emits again when a page or crop is written.
  Stream<List<PageListEntry>> watchPageEntries() {
    return _db.pagesDao.watchPagesWithFirstOcr().map((rows) {
      return [for (final row in rows) _toListEntry(row)];
    });
  }

  static PageListEntry _toListEntry((CapturedPage, String?) row) {
    final (page, ocrPreview) = row;
    return PageListEntry(
      id: page.id,
      createdAt: page.createdAt,
      ocrPreview: ocrPreview,
    );
  }

  Future<int> countPages() => _db.pagesDao.countPages();

  /// Words whose only page link is [pageId]. Sim deletes this many.
  Future<int> exclusiveWordCount(String pageId) async {
    final row = await _db
        .customSelect(
          '''
      SELECT COUNT(*) AS n FROM (
        SELECT cw.word_id
        FROM crop_words cw
        INNER JOIN crops c ON c.id = cw.crop_id
        WHERE cw.word_id IN (
          SELECT cw2.word_id
          FROM crop_words cw2
          INNER JOIN crops c2 ON c2.id = cw2.crop_id
          WHERE c2.page_id = ?
        )
        GROUP BY cw.word_id
        HAVING COUNT(DISTINCT c.page_id) = 1
      )
      ''',
          variables: [Variable.withString(pageId)],
          readsFrom: {_db.cropWords, _db.capturedCrops},
        )
        .getSingle();
    return row.read<int>('n');
  }

  /// Deletes the page row, its crops, and the links.
  ///
  /// [deleteExclusiveWords] true (Sim) also deletes words that exist only on
  /// this page, with their cards, SRS, and review logs. A word linked to
  /// another page stays and only loses this page's link.
  ///
  /// False (Não) copies each linked crop's OCR into `words.context_sentence`
  /// when that field is still empty, then keeps the word.
  ///
  /// One transaction. Returns the stored image path so the caller can delete
  /// the PNG after commit. Missing page returns null and writes nothing.
  Future<String?> deletePage({
    required String pageId,
    required bool deleteExclusiveWords,
  }) {
    return _db.transaction(() async {
      final page = await (_db.select(
        _db.capturedPages,
      )..where((t) => t.id.equals(pageId))).getSingleOrNull();
      if (page == null) {
        return null;
      }
      final crops = await _db.pagesDao.cropsForPage(pageId);
      final cropIds = [for (final crop in crops) crop.id];
      final links = cropIds.isEmpty
          ? <CropWord>[]
          : await (_db.select(
              _db.cropWords,
            )..where((t) => t.cropId.isIn(cropIds))).get();
      final wordIds = {for (final link in links) link.wordId};

      if (!deleteExclusiveWords) {
        await _copyContextSentences(
          wordIds: wordIds,
          crops: crops,
          links: links,
        );
      } else {
        final exclusive = await _exclusiveWordIds(wordIds, pageId);
        for (final wordId in exclusive) {
          await _deleteWordTree(wordId);
        }
      }

      if (cropIds.isNotEmpty) {
        await (_db.delete(
          _db.cropWords,
        )..where((t) => t.cropId.isIn(cropIds))).go();
        await (_db.delete(
          _db.capturedCrops,
        )..where((t) => t.id.isIn(cropIds))).go();
      }
      await (_db.delete(
        _db.capturedPages,
      )..where((t) => t.id.equals(pageId))).go();
      return page.imagePath;
    });
  }

  Future<void> _copyContextSentences({
    required Set<String> wordIds,
    required List<CapturedCrop> crops,
    required List<CropWord> links,
  }) async {
    for (final wordId in wordIds) {
      final word = await _db.wordsDao.wordById(wordId);
      if (word == null) {
        continue;
      }
      final existing = word.contextSentence?.trim();
      if (existing != null && existing.isNotEmpty) {
        continue;
      }
      final texts = <String>[];
      for (final crop in crops) {
        final linked = links.any(
          (link) => link.cropId == crop.id && link.wordId == wordId,
        );
        if (!linked) {
          continue;
        }
        final text = crop.ocrText.trim();
        if (text.isEmpty || texts.contains(text)) {
          continue;
        }
        texts.add(text);
      }
      if (texts.isEmpty) {
        continue;
      }
      await (_db.update(_db.userWords)..where((t) => t.id.equals(wordId)))
          .write(UserWordsCompanion(contextSentence: Value(texts.join('\n'))));
    }
  }

  Future<Set<String>> _exclusiveWordIds(
    Set<String> wordIds,
    String pageId,
  ) async {
    if (wordIds.isEmpty) {
      return const {};
    }
    final allLinks = await (_db.select(
      _db.cropWords,
    )..where((t) => t.wordId.isIn(wordIds))).get();
    final cropIds = {for (final link in allLinks) link.cropId};
    final pageOfCrop = <String, String>{};
    if (cropIds.isNotEmpty) {
      final rows = await (_db.select(
        _db.capturedCrops,
      )..where((t) => t.id.isIn(cropIds))).get();
      for (final row in rows) {
        pageOfCrop[row.id] = row.pageId;
      }
    }
    final pagesOfWord = <String, Set<String>>{};
    for (final link in allLinks) {
      final linkedPage = pageOfCrop[link.cropId];
      if (linkedPage == null) {
        continue;
      }
      (pagesOfWord[link.wordId] ??= {}).add(linkedPage);
    }
    return {
      for (final wordId in wordIds)
        if ((pagesOfWord[wordId] ?? const {}).length == 1 &&
            pagesOfWord[wordId]!.contains(pageId))
          wordId,
    };
  }

  Future<void> _deleteWordTree(String wordId) async {
    final cards = await (_db.select(
      _db.userCards,
    )..where((t) => t.wordId.equals(wordId))).get();
    for (final card in cards) {
      await _db.cardsDao.deleteLogsFor(card.id);
      await _db.cardsDao.deleteSrs(card.id);
      await _db.cardsDao.deleteCard(card.id);
    }
    await _db.wordsDao.deleteCropWordsFor(wordId);
    await _db.wordsDao.deleteState(wordId);
    await _db.wordsDao.deleteWord(wordId);
  }

  static MangaPage _toPage(CapturedPage row) {
    return MangaPage(
      id: row.id,
      sha256: row.sha256,
      createdAt: row.createdAt,
      imagePath: row.imagePath,
    );
  }

  static PageCrop _toCrop(CapturedCrop row) {
    return PageCrop(
      id: row.id,
      pageId: row.pageId,
      ocrText: row.ocrText,
      engineId: row.engineId,
      left: row.left,
      top: row.top,
      width: row.width,
      height: row.height,
      createdAt: row.createdAt,
      ocrBlocks: OcrBlocksJson.decode(row.ocrBlocksJson),
    );
  }
}

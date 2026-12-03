import 'package:drift/drift.dart';

import '../../features/words/domain/custom_word_merge.dart';
import '../utils/graphemes.dart';
import '../utils/ids.dart';
import '../../features/ocr/data/cloud_vision_shot.dart';
import '../../features/pages/data/ocr_overlay_shot.dart';
import '../../features/pages/data/page_image_store.dart';
import 'app_database_open.dart';
import 'demo_seed.dart';
import 'daos/app_meta_dao.dart';
import 'daos/cards_dao.dart';
import 'daos/pages_dao.dart';
import 'daos/saved_kanji_dao.dart';
import 'daos/words_dao.dart';
import 'tables/app_meta.dart';
import 'tables/captured_crops.dart';
import 'tables/captured_pages.dart';
import 'tables/crop_words.dart';
import 'tables/saved_kanji.dart';
import 'tables/user_card_srs.dart';
import 'tables/user_cards.dart';
import 'tables/user_review_logs.dart';
import 'tables/user_word_states.dart';
import 'tables/user_words.dart';

part 'app_database.g.dart';
part 'migrations/merge_custom_ivs_duplicates.dart';

@DriftDatabase(
  tables: [
    AppMeta,
    CapturedPages,
    CapturedCrops,
    UserWords,
    UserWordStates,
    CropWords,
    UserCards,
    UserCardSrs,
    UserReviewLogs,
    SavedKanji,
  ],
  daos: [AppMetaDao, PagesDao, WordsDao, CardsDao, SavedKanjiDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
        await batch((batch) {
          batch.insertAll(appMeta, [
            AppMetaCompanion.insert(key: 'hello', value: 'MangaJP M0.1'),
            AppMetaCompanion.insert(key: 'schema_version', value: '11'),
            AppMetaCompanion.insert(key: 'engine_id', value: 'sm2-jr@1'),
            AppMetaCompanion.insert(key: 'ocr_engine_id', value: 'manga_ocr'),
          ]);
        });
      },
      onUpgrade: (m, from, to) async {
        if (from < 2) {
          await m.createTable(capturedPages);
          await m.createTable(capturedCrops);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '2'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('2')),
            ),
          );
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'ocr_engine_id', value: 'manga_ocr'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('manga_ocr')),
            ),
          );
        }
        if (from < 3) {
          await m.createTable(userWords);
          await m.createTable(userWordStates);
          await m.createTable(cropWords);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '3'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('3')),
            ),
          );
        }
        if (from < 4) {
          await m.createTable(userCards);
          await m.createTable(userCardSrs);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '4'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('4')),
            ),
          );
        }
        if (from < 5) {
          await m.addColumn(userCards, userCards.suspendReason);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '5'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('5')),
            ),
          );
        }
        if (from < 6) {
          await m.createTable(userReviewLogs);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '6'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('6')),
            ),
          );
        }
        if (from < 7) {
          await m.addColumn(userWords, userWords.userNote);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '7'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('7')),
            ),
          );
        }
        if (from < 8) {
          await transaction(() async {
            await m.addColumn(userWords, userWords.lemmaKey);
            await backfillLemmaKeysAndMergeCustomIvsDuplicates(this);
            await m.createIndex(idxWordsLemmaKey);
            await m.createIndex(idxWordsCustomLemmaKey);
            await into(appMeta).insert(
              AppMetaCompanion.insert(key: 'schema_version', value: '8'),
              onConflict: DoUpdate(
                (_) => const AppMetaCompanion(value: Value('8')),
              ),
            );
            await assertNoForeignKeyViolations(this);
          });
        }
        if (from < 9) {
          await m.createTable(savedKanji);
          await m.createIndex(idxSavedKanjiSavedAt);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '9'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('9')),
            ),
          );
        }
        if (from < 10) {
          await m.addColumn(capturedPages, capturedPages.imagePath);
          await m.addColumn(capturedCrops, capturedCrops.ocrBlocksJson);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '10'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('10')),
            ),
          );
        }
        if (from < 11 && to >= 11) {
          await m.addColumn(userWords, userWords.contextSentence);
          await into(appMeta).insert(
            AppMetaCompanion.insert(key: 'schema_version', value: '11'),
            onConflict: DoUpdate(
              (_) => const AppMetaCompanion(value: Value('11')),
            ),
          );
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
        await migrateAbsolutePageImagePaths(this);
        await seedDemoIfRequested(this);
        await seedCloudVisionShotIfRequested(this);
        await seedOcrOverlayShotIfRequested(this);
      },
    );
  }

  static QueryExecutor _openConnection() => openMangaJpDatabase();
}

/// Normalizes legacy absolute `.../pages/<file>` paths in `captured_pages`
/// to relative `pages/<file>` paths so iOS container UUID changes on reinstall
/// or update do not break saved page images.
Future<void> migrateAbsolutePageImagePaths(AppDatabase db) async {
  final rows = await (db.select(
    db.capturedPages,
  )..where((t) => t.imagePath.isNotNull())).get();
  if (rows.isEmpty) {
    return;
  }
  await db.batch((batch) {
    for (final row in rows) {
      final normalized = normalizePageImagePath(row.imagePath);
      if (normalized != null && normalized != row.imagePath) {
        batch.update(
          db.capturedPages,
          CapturedPagesCompanion(imagePath: Value(normalized)),
          where: (t) => t.id.equals(row.id),
        );
      }
    }
  });
}

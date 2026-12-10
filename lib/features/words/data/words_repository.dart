import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/app_database_provider.dart';
import '../../../core/utils/graphemes.dart';
import '../../../core/utils/ids.dart';
import '../../dictionary/domain/name_word.dart';
import '../domain/custom_word_merge.dart';
import '../domain/word_state.dart';
import '../domain/word_state_index.dart';

part 'words_repository.g.dart';

@Riverpod(keepAlive: true)
WordsRepository wordsRepository(Ref ref) {
  return WordsRepository(ref.watch(appDatabaseProvider));
}

/// Words + word_states + crop_words. Save never creates a card.
///
/// [removeFromNotebook] deletes the word and dependents (state, crop_words,
/// and if a card exists: review_logs, card_srs, cards). Crops and pages stay.
/// FKs have no ON DELETE CASCADE; dependents are deleted in the same
/// transaction. Does not insert a leftover `word_states` row.
class WordsRepository {
  const WordsRepository(this._db);

  final AppDatabase _db;

  /// True when [wordId] has a `cards` row. Used by Caderno confirmations.
  Future<bool> hasCard(String wordId) async {
    return (await _db.cardsDao.cardForWord(wordId)) != null;
  }

  /// Persist the chosen JMdict entry.
  ///
  /// Writes `words` (keyed by `seq`) and `word_states=saved` when missing.
  /// [cropId] also writes `crop_words`. Omit it for a Caderno entry with no
  /// page (#139). A second save does not duplicate the word and does not
  /// rewrite a protected state. Returns the word id.
  Future<String> saveFromLookup({
    String? cropId,
    required int seq,
    required String lemma,
    required String reading,
  }) {
    return _db.transaction(() async {
      final existing = await _db.wordsDao.wordBySeq(seq);
      final wordId = existing?.id ?? newId();
      if (existing == null) {
        await _db.wordsDao.insertWord(
          UserWordsCompanion.insert(
            id: wordId,
            seq: seq,
            lemma: lemma,
            reading: reading,
            lemmaKey: Value(stripVariationSelectors(lemma)),
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }

      await _ensureSavedState(wordId);
      if (cropId != null) {
        await _db.wordsDao.insertCropWord(
          CropWordsCompanion.insert(
            cropId: cropId,
            wordId: wordId,
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }
      return wordId;
    });
  }

  /// Persist one JMnedict entry. No card.
  ///
  /// [jmnedictSeq] is the positive dictionary id. The row is
  /// `name:<seq>` / `words.seq = -<seq>`. [lemma] is the writing the user
  /// saw or typed, including a kana name, and is not replaced by a kanji
  /// from the dictionary. A second save does not duplicate or rewrite it.
  Future<String> saveNameFromLookup({
    String? cropId,
    required int jmnedictSeq,
    required String lemma,
    required String reading,
  }) {
    final written = lemma.trim();
    if (written.isEmpty) {
      throw ArgumentError.value(lemma, 'lemma', 'required');
    }
    final id = NameWords.idFor(jmnedictSeq);
    final seq = NameWords.storedSeq(jmnedictSeq);
    return _db.transaction(() async {
      final existing = await _db.wordsDao.wordBySeq(seq);
      if (existing == null) {
        await _db.wordsDao.insertWord(
          UserWordsCompanion.insert(
            id: id,
            seq: seq,
            lemma: written,
            reading: reading,
            lemmaKey: Value(stripVariationSelectors(written)),
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }
      await _ensureSavedState(existing?.id ?? id);
      if (cropId != null) {
        await _db.wordsDao.insertCropWord(
          CropWordsCompanion.insert(
            cropId: cropId,
            wordId: existing?.id ?? id,
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }
      return existing?.id ?? id;
    });
  }

  /// Persist a custom word when JMdict has no hit.
  ///
  /// [surface] becomes `lemma` / `reading`. [userNote] is required (trimmed
  /// non-empty). Id is `custom:<uuid>`. Gloss is not stored. No card.
  ///
  /// Dedupes against existing custom rows by [stripVariationSelectors]
  /// (M1.26) via indexed [UserWords.lemmaKey]. The stored lemma keeps the
  /// first-saved form, selectors included. A second save merges [userNote]
  /// into the existing note (survivor first, distinct lines). Returns the
  /// word id. [cropId] links a balloon; omit it for a manual entry (#139).
  Future<String> saveCustomFromLookup({
    String? cropId,
    required String surface,
    required String userNote,
  }) {
    final dictForm = surface.trim();
    final note = userNote.trim();
    if (dictForm.isEmpty) {
      throw ArgumentError.value(surface, 'surface', 'required');
    }
    if (note.isEmpty) {
      throw ArgumentError.value(userNote, 'userNote', 'required');
    }

    return _db.transaction(() async {
      final existing = await _existingCustomWord(dictForm);
      final wordId = existing?.id ?? newCustomWordId();
      if (existing == null) {
        await _db.wordsDao.insertWord(
          UserWordsCompanion.insert(
            id: wordId,
            seq: await _unusedCustomSeq(),
            lemma: dictForm,
            reading: dictForm,
            userNote: Value(note),
            lemmaKey: Value(stripVariationSelectors(dictForm)),
            createdAt: DateTime.now().toUtc(),
          ),
        );
      } else {
        final merged = mergeUserNotes(existing.userNote, [note]);
        if (merged != existing.userNote) {
          await _db.wordsDao.updateUserNote(wordId, merged);
        }
      }
      await _ensureSavedState(wordId);
      if (cropId != null) {
        await _db.wordsDao.insertCropWord(
          CropWordsCompanion.insert(
            cropId: cropId,
            wordId: wordId,
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }
      return wordId;
    });
  }

  /// Listed Caderno states for Página coloring (`seq` and `lemma`).
  Future<WordStateIndex> stateIndex() async {
    final rows = await _db.wordsDao.listWithStates();
    final bySeq = <int, WordState>{};
    final byLemma = <String, WordState>{};
    for (final (word, stateRow) in rows) {
      final state = WordState.fromDb(stateRow.state);
      bySeq[word.seq] = state;
      byLemma[stripVariationSelectors(word.lemma)] = state;
    }
    return WordStateIndex(bySeq: bySeq, byLemma: byLemma);
  }

  /// Delete [wordId] from the Caderno.
  ///
  /// Missing word → no-op. Existing word → drop that word's `crop_words`,
  /// `word_states`, and `words`. If a card exists, drop that card's
  /// `review_logs`, then `card_srs`, then `cards` (FK order) first. Crops
  /// and pages are not rewritten. No leftover `word_states` row is inserted.
  Future<void> removeFromNotebook(String wordId) {
    return _db.transaction(() async {
      final word = await _db.wordsDao.wordById(wordId);
      if (word == null) {
        return;
      }

      final card = await _db.cardsDao.cardForWord(wordId);
      if (card != null) {
        await _db.cardsDao.deleteLogsFor(card.id);
        await _db.cardsDao.deleteSrs(card.id);
        await _db.cardsDao.deleteCard(card.id);
      }

      await _db.wordsDao.deleteCropWordsFor(wordId);
      await _db.wordsDao.deleteState(wordId);
      await _db.wordsDao.deleteWord(wordId);
    });
  }

  Future<void> _ensureSavedState(String wordId) async {
    final stateRow = await _db.wordsDao.stateFor(wordId);
    if (stateRow == null) {
      await _db.wordsDao.insertState(
        UserWordStatesCompanion.insert(
          wordId: wordId,
          state: WordState.saved.name,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      return;
    }
    final current = WordState.fromDb(stateRow.state);
    if (!current.isProtected && current != WordState.saved) {
      await _db.wordsDao.updateState(
        wordId: wordId,
        state: WordState.saved.name,
        updatedAt: DateTime.now().toUtc(),
      );
    }
  }

  /// Custom row whose lemma matches [surface] with variation selectors dropped.
  Future<UserWord?> _existingCustomWord(String surface) async {
    final key = stripVariationSelectors(surface);
    if (key.isEmpty) {
      return null;
    }
    return _db.wordsDao.customWordByLemmaKey(key);
  }

  /// Negative seq so custom rows never collide with JMdict (positive) seqs.
  Future<int> _unusedCustomSeq() async {
    var seq = -DateTime.now().toUtc().microsecondsSinceEpoch.abs();
    if (seq >= 0) {
      seq = -1;
    }
    while (await _db.wordsDao.wordBySeq(seq) != null) {
      seq--;
    }
    return seq;
  }
}

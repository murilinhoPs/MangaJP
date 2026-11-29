import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/app_database_provider.dart';
import '../../../core/srs/card_srs_state.dart';
import '../../../core/srs/sm2_jr.dart';
import '../../../core/utils/ids.dart';
import '../../words/domain/word_state.dart';
import '../domain/deck_card.dart';
import '../domain/flashcard.dart';
import '../domain/suspend_reason.dart';

part 'flashcards_repository.g.dart';

@Riverpod(keepAlive: true)
FlashcardsRepository flashcardsRepository(Ref ref) {
  return FlashcardsRepository(ref.watch(appDatabaseProvider));
}

/// Cards + card_srs. [learn] sets `word_states=learning` and creates a card
/// only when the word has none; existing SRS is never rewritten.
///
/// [markKnown] / [markIgnored] set `word_states` and, when a card exists,
/// `cards.suspend_reason`. They never create, delete, or reschedule a card.
///
/// [suspendByUser] / [reactivate] are F23 (Deck). Suspend writes
/// `suspend_reason=user` and does not change `word_states`. Reactivate
/// writes `null` and `word_states=learning`. Neither rewrites SRS nor
/// deletes `cards` / `card_srs` / `review_logs`.
///
/// [deleteCard] removes `review_logs` for that card, then `card_srs`, then
/// `cards` (FK order) and sets `word_states=saved`. The word and
/// `crop_words` stay. No card → no-op on the word (does not delete it, does
/// not create a card).
class FlashcardsRepository {
  const FlashcardsRepository(this._db);

  final AppDatabase _db;

  /// Every vocab card, newest first. Suspended cards stay in the list.
  Future<List<DeckCard>> listDeck() async {
    final rows = await _db.cardsDao.listDeck();
    return [
      for (final row in rows)
        DeckCard(
          cardId: row.$1.id,
          wordId: row.$1.wordId,
          lemma: row.$3.lemma,
          reading: row.$3.reading,
          createdAt: row.$1.createdAt,
          wordState: WordState.fromDb(row.$4?.state ?? ''),
          srs: CardSrsState(
            easeFactor: row.$2.easeFactor,
            intervalDays: row.$2.intervalDays,
            repetitions: row.$2.repetitions,
            dueAt: row.$2.dueAt,
            phase: CardPhase.values.byName(row.$2.phase),
            engineId: row.$2.engineId,
          ),
          suspendReason: row.$1.suspendReason,
        ),
    ];
  }

  /// Mark [wordId] as learning and ensure it has one vocab card.
  ///
  /// Missing card → insert with [initialCardSrsState] (`sm2-jr@1` golden).
  /// Existing card → same row, same interval / ease / repetitions / due / phase.
  /// A leftover `suspend_reason` is cleared; SRS is not rewritten.
  /// Already learning with a card and no suspend reason → no-op.
  Future<void> learn(String wordId) {
    return _db.transaction(() async {
      final word = await _db.wordsDao.wordById(wordId);
      if (word == null) {
        return;
      }

      final now = DateTime.now().toUtc();
      final stateRow = await _db.wordsDao.stateFor(wordId);
      final current = WordState.fromDb(stateRow?.state ?? '');
      if (stateRow == null) {
        await _db.wordsDao.insertState(
          UserWordStatesCompanion.insert(
            wordId: wordId,
            state: WordState.learning.name,
            updatedAt: now,
          ),
        );
      } else if (current != WordState.learning) {
        await _db.wordsDao.updateState(
          wordId: wordId,
          state: WordState.learning.name,
          updatedAt: now,
        );
      }

      final existing = await _db.cardsDao.cardForWord(wordId);
      if (existing != null) {
        if (existing.suspendReason != null) {
          await _db.cardsDao.updateSuspendReason(existing.id, null);
        }
        return;
      }

      final cardId = newId();
      final srs = initialCardSrsState(now);
      await _db.cardsDao.insertCard(
        UserCardsCompanion.insert(
          id: cardId,
          wordId: wordId,
          kind: FlashcardKind.vocab.name,
          createdAt: now,
        ),
      );
      await _db.cardsDao.insertSrs(
        UserCardSrsCompanion.insert(
          cardId: cardId,
          easeFactor: srs.easeFactor,
          intervalDays: srs.intervalDays,
          repetitions: srs.repetitions,
          dueAt: srs.dueAt,
          phase: srs.phase.name,
          engineId: srs.engineId,
        ),
      );
    });
  }

  /// Set `word_states=known`. If a card exists, set `suspend_reason=known`.
  Future<void> markKnown(String wordId) =>
      _setSuspended(wordId, WordState.known);

  /// Set `word_states=ignored`. If a card exists, set `suspend_reason=ignored`.
  Future<void> markIgnored(String wordId) =>
      _setSuspended(wordId, WordState.ignored);

  /// F23: set `suspend_reason=user`. Does not change `word_states`, SRS, or logs.
  ///
  /// Missing word or missing card → no-op. Already `user` → no-op.
  /// Known / ignored (reason or word_states) → no-op.
  Future<void> suspendByUser(String wordId) {
    return _db.transaction(() async {
      final word = await _db.wordsDao.wordById(wordId);
      if (word == null) {
        return;
      }
      final card = await _db.cardsDao.cardForWord(wordId);
      if (card == null) {
        return;
      }
      if (card.suspendReason == SuspendReason.user.dbValue) {
        return;
      }
      if (card.suspendReason == SuspendReason.known.dbValue ||
          card.suspendReason == SuspendReason.ignored.dbValue) {
        return;
      }
      final stateRow = await _db.wordsDao.stateFor(wordId);
      final current = WordState.fromDb(stateRow?.state ?? '');
      if (current == WordState.known || current == WordState.ignored) {
        return;
      }
      await _db.cardsDao.updateSuspendReason(
        card.id,
        SuspendReason.user.dbValue,
      );
    });
  }

  /// F23: clear `suspend_reason=user` and set `word_states=learning`. SRS stays.
  ///
  /// Missing word or missing card → no-op. Reason other than `user` (including
  /// known / ignored / already clear) → no-op. Does not delete `cards`,
  /// `card_srs`, or `review_logs`.
  Future<void> reactivate(String wordId) {
    return _db.transaction(() async {
      final word = await _db.wordsDao.wordById(wordId);
      if (word == null) {
        return;
      }
      final card = await _db.cardsDao.cardForWord(wordId);
      if (card == null) {
        return;
      }

      if (card.suspendReason != SuspendReason.user.dbValue) {
        return;
      }

      final stateRow = await _db.wordsDao.stateFor(wordId);
      final current = WordState.fromDb(stateRow?.state ?? '');
      final now = DateTime.now().toUtc();
      if (stateRow == null) {
        await _db.wordsDao.insertState(
          UserWordStatesCompanion.insert(
            wordId: wordId,
            state: WordState.learning.name,
            updatedAt: now,
          ),
        );
      } else if (current != WordState.learning) {
        await _db.wordsDao.updateState(
          wordId: wordId,
          state: WordState.learning.name,
          updatedAt: now,
        );
      }

      await _db.cardsDao.updateSuspendReason(card.id, null);
    });
  }

  Future<void> _setSuspended(String wordId, WordState target) {
    assert(
      target == WordState.known || target == WordState.ignored,
      'suspend_reason is only known or ignored',
    );
    return _db.transaction(() async {
      final word = await _db.wordsDao.wordById(wordId);
      if (word == null) {
        return;
      }

      final stateRow = await _db.wordsDao.stateFor(wordId);
      final current = WordState.fromDb(stateRow?.state ?? '');
      final card = await _db.cardsDao.cardForWord(wordId);
      final stateAlready = stateRow != null && current == target;
      final reasonAlready = card == null || card.suspendReason == target.name;
      if (stateAlready && reasonAlready) {
        return;
      }

      final now = DateTime.now().toUtc();
      if (stateRow == null) {
        await _db.wordsDao.insertState(
          UserWordStatesCompanion.insert(
            wordId: wordId,
            state: target.name,
            updatedAt: now,
          ),
        );
      } else if (current != target) {
        await _db.wordsDao.updateState(
          wordId: wordId,
          state: target.name,
          updatedAt: now,
        );
      }

      if (card != null && card.suspendReason != target.name) {
        await _db.cardsDao.updateSuspendReason(card.id, target.name);
      }
    });
  }

  /// Delete the vocab card and its SRS. The word stays in the Caderno as saved.
  ///
  /// Missing word or missing card → no-op (does not delete the word, does not
  /// create a card). Existing card → delete that card's `review_logs`, then
  /// `card_srs`, then `cards`, then set `word_states=saved`.
  Future<void> deleteCard(String wordId) {
    return _db.transaction(() async {
      final word = await _db.wordsDao.wordById(wordId);
      if (word == null) {
        return;
      }

      final card = await _db.cardsDao.cardForWord(wordId);
      if (card == null) {
        return;
      }

      await _db.cardsDao.deleteLogsFor(card.id);
      await _db.cardsDao.deleteSrs(card.id);
      await _db.cardsDao.deleteCard(card.id);

      final now = DateTime.now().toUtc();
      final stateRow = await _db.wordsDao.stateFor(wordId);
      final current = WordState.fromDb(stateRow?.state ?? '');
      if (stateRow == null) {
        await _db.wordsDao.insertState(
          UserWordStatesCompanion.insert(
            wordId: wordId,
            state: WordState.saved.name,
            updatedAt: now,
          ),
        );
        return;
      }
      if (current != WordState.saved) {
        await _db.wordsDao.updateState(
          wordId: wordId,
          state: WordState.saved.name,
          updatedAt: now,
        );
      }
    });
  }
}

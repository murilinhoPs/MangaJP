import 'dart:math' as math;

import '../../../core/deinflect/deinflector.dart';
import '../../../core/utils/graphemes.dart';
import '../../words/domain/word_state_index.dart';
import '../domain/dict_entry.dart';
import '../domain/lookup_result.dart';
import '../domain/morphological_terms.dart';
import '../domain/phrase_term.dart';
import 'jmdict_service.dart';

/// Deinflect + local JMdict `forms` / `sense_pos` / `data_json` (M1.3).
///
/// Gloss text is always copied from JMdict `data_json`. Homographs are sorted
/// by `forms.priority` (highest first). MeCab terms are reordered afterwards
/// by context ranking; this fallback order stays the default without MeCab.
class DictionaryLookup {
  DictionaryLookup(this._jmdict, {this.deinflector = const Deinflector()});

  final JmdictService _jmdict;
  final Deinflector deinflector;

  /// Whole typed term. No substring scan and no sentence split.
  ///
  /// An exact `forms` hit wins. Otherwise Yomitan deinflection
  /// (`食べた` → 食べる). Homographs stay in JMdict priority order.
  LookupResult? lookupTerm(String raw) {
    final typed = raw.trim();
    final query = stripVariationSelectors(typed);
    if (query.isEmpty) {
      return null;
    }
    final exact = _matchEntries([DeinflectedText(text: query, conditions: 0)]);
    final entries = exact.isNotEmpty
        ? exact
        : _matchEntries(deinflector.transform(query));
    if (entries.isEmpty) {
      return null;
    }
    return LookupResult(surface: typed, entries: entries);
  }

  /// Look up the complete MeCab term without searching neighbouring words.
  LookupResult? findTerm(MorphTerm term) {
    var entries = _entriesForSurface(term.lookup);
    if (entries.isEmpty && term.lookup != term.surface) {
      entries = _entriesForSurface(term.surface);
    }
    if (entries.isEmpty) return null;
    return LookupResult(
      surface: term.surface,
      entries: entries,
      start: term.start,
    );
  }

  /// Longest `forms` hit whose span covers [tapIndex] (UTF-16 offset).
  ///
  /// Variation selectors are stripped only from the JMdict query. [LookupResult]
  /// surface, start, and end stay on the original OCR string.
  LookupResult? findAt(String text, {int tapIndex = 0}) {
    if (text.isEmpty) {
      return null;
    }
    final cover = graphemeStart(
      text,
      tapIndex < 0 ? 0 : (tapIndex >= text.length ? text.length - 1 : tapIndex),
    );
    final boundaries = <int>{0};
    for (var i = 0; i < text.length; i = graphemeEnd(text, i)) {
      boundaries.add(i);
    }
    boundaries.add(text.length);
    final cache = <String, List<DictEntry>>{};

    LookupResult? best;
    var bestLen = -1;
    var bestStart = 1 << 30;

    for (var start = 0; start <= cover; start = graphemeEnd(text, start)) {
      final maxLen = math.min(text.length - start, 24);
      for (var len = maxLen; len >= 1; len--) {
        if (start + len <= cover) {
          break;
        }
        if (!boundaries.contains(start + len) && start + len < text.length) {
          continue;
        }
        final surface = text.substring(start, start + len);
        final entries = cache.putIfAbsent(
          stripVariationSelectors(surface),
          () => _entriesForSurface(surface),
        );
        if (entries.isEmpty) {
          continue;
        }
        if (len > bestLen || (len == bestLen && start < bestStart)) {
          bestLen = len;
          bestStart = start;
          best = LookupResult(surface: surface, entries: entries, start: start);
        }
        break;
      }
    }
    return best;
  }

  /// Contiguous kana/kanji run covering [tapIndex], used when JMdict misses.
  String? missSurface(String text, {int tapIndex = 0}) {
    return missAt(text, tapIndex: tapIndex)?.surface;
  }

  static const _grammarParticles = <String>{
    'は',
    'が',
    'を',
    'に',
    'へ',
    'で',
    'と',
    'の',
    'も',
    'や',
    'か',
    'ね',
    'よ',
    'な',
    'わ',
    'ぞ',
    'ぜ',
    'さ',
    'かな',
    'っけ',
    'って',
    'には',
    'では',
    'へは',
    'とは',
    'にも',
    'でも',
    'とも',
    'への',
    'での',
    'との',
    'からの',
    'までの',
    'から',
    'まで',
    'より',
    'だけ',
    'しか',
    'ばかり',
    'ば',
    'たら',
    'なら',
    'ても',
    'けど',
    'けれど',
    'けれども',
    'のに',
    'ので',
    'し',
    'て',
    'つつ',
    'ながら',
  };

  /// Whether [surface] is a closed-list grammatical particle.
  static bool isGrammarParticle(String surface) =>
      _grammarParticles.contains(stripVariationSelectors(surface));

  /// Complete terms in [text], walking left-to-right with longest-cover lookup
  /// and excluding grammatical particles and non-Japanese punctuation.
  List<PhraseTerm> phraseTerms(String text, WordStateIndex states) {
    if (text.isEmpty) {
      return const [];
    }
    final terms = <PhraseTerm>[];
    var i = 0;
    while (i < text.length) {
      final hit = findAt(text, tapIndex: i);
      if (hit != null && hit.end > i && hit.start <= i) {
        final start = math.max(hit.start, i);
        final surface = text.substring(start, hit.end);
        if (!isGrammarParticle(surface)) {
          terms.add(
            PhraseTerm(
              surface: surface,
              start: start,
              end: hit.end,
              seq: hit.selected.seq,
              state: states.ofSeq(hit.selected.seq),
            ),
          );
        }
        i = hit.end;
        continue;
      }
      if (hit != null && hit.start > i) {
        _emitMissTermsUntil(terms, text, states, i, hit.start);
        i = hit.start;
        continue;
      }
      final miss = missAt(text, tapIndex: i);
      if (miss != null && miss.start == i) {
        if (!isGrammarParticle(miss.surface)) {
          terms.add(
            PhraseTerm(
              surface: miss.surface,
              start: miss.start,
              end: miss.end,
              state: states.ofLemma(miss.surface),
            ),
          );
        }
        i = miss.end;
        continue;
      }
      i = graphemeEnd(text, i);
    }
    return terms;
  }

  void _emitMissTermsUntil(
    List<PhraseTerm> terms,
    String text,
    WordStateIndex states,
    int from,
    int to,
  ) {
    var i = from;
    while (i < to) {
      final miss = missAt(text, tapIndex: i);
      if (miss != null && miss.start == i && miss.end <= to) {
        if (!isGrammarParticle(miss.surface)) {
          terms.add(
            PhraseTerm(
              surface: miss.surface,
              start: miss.start,
              end: miss.end,
              state: states.ofLemma(miss.surface),
            ),
          );
        }
        i = miss.end;
        continue;
      }
      i = graphemeEnd(text, i);
    }
  }

  /// Same run as [missSurface], with UTF-16 offsets into [text].
  ({String surface, int start, int end})? missAt(
    String text, {
    int tapIndex = 0,
  }) {
    if (text.isEmpty) {
      return null;
    }
    final cover = graphemeStart(
      text,
      tapIndex < 0 ? 0 : (tapIndex >= text.length ? text.length - 1 : tapIndex),
    );
    if (!_isJapaneseAt(text, cover)) {
      return null;
    }
    var start = cover;
    var end = graphemeEnd(text, cover);
    while (start > 0) {
      final prev = graphemeStart(text, start - 1);
      if (!_isJapaneseAt(text, prev)) {
        break;
      }
      start = prev;
    }
    while (end < text.length && _isJapaneseAt(text, end)) {
      end = graphemeEnd(text, end);
    }
    return (surface: text.substring(start, end), start: start, end: end);
  }

  List<DictEntry> _entriesForSurface(String surface) {
    final query = stripVariationSelectors(surface);
    if (query.isEmpty) {
      return const [];
    }
    return _matchEntries(deinflector.transform(query));
  }

  List<DictEntry> _matchEntries(List<DeinflectedText> transformed) {
    if (transformed.isEmpty) {
      return const [];
    }
    final byText = <String, List<DeinflectedText>>{};
    for (final item in transformed) {
      byText.putIfAbsent(item.text, () => []).add(item);
    }

    final hits = _jmdict.formHits(byText.keys);
    if (hits.isEmpty) {
      return const [];
    }

    final posCache = <int, List<String>>{};
    final best = <int, FormHit>{};

    for (final hit in hits) {
      final candidates = byText[hit.text];
      if (candidates == null) {
        continue;
      }
      final pos = posCache.putIfAbsent(
        hit.seq,
        () => _jmdict.posForSeq(hit.seq),
      );
      final ok = candidates.any((item) => _posMatches(item.conditions, pos));
      if (!ok) {
        continue;
      }
      final prev = best[hit.seq];
      if (prev == null || _priorityBetter(hit.priority, prev.priority)) {
        best[hit.seq] = hit;
      }
    }

    final entries = [
      for (final hit in best.values)
        JmdictService.entryFromDataJson(
          seq: hit.seq,
          dataJson: hit.dataJson,
          priority: hit.priority,
        ),
    ];
    entries.sort(_byPriorityThenSeq);
    return entries;
  }

  bool _posMatches(int conditions, List<String> jmdictPos) {
    if (conditions == 0) {
      return true;
    }
    final ids = <String>[];
    for (final pos in jmdictPos) {
      final id = _yomitanCondition(pos);
      if (id != null) {
        ids.add(id);
      }
    }
    if (ids.isEmpty) {
      return false;
    }
    return (conditions & deinflector.flagsFor(ids)) != 0;
  }

  static int _byPriorityThenSeq(DictEntry a, DictEntry b) {
    final pa = a.priority ?? -1;
    final pb = b.priority ?? -1;
    final byPri = pb.compareTo(pa);
    if (byPri != 0) {
      return byPri;
    }
    return a.seq.compareTo(b.seq);
  }

  static bool _priorityBetter(int? next, int? current) {
    return (next ?? -1) > (current ?? -1);
  }
}

/// JMdict POS tag → Yomitan deinflect condition id.
String? _yomitanCondition(String pos) {
  if (pos == 'adj-i' || pos == 'adj-ix') {
    return 'adj-i';
  }
  if (pos.startsWith('v1')) {
    return 'v1';
  }
  if (pos.startsWith('v5')) {
    return 'v5';
  }
  if (pos == 'vk') {
    return 'vk';
  }
  if (pos.startsWith('vs')) {
    return 'vs';
  }
  if (pos == 'vz') {
    return 'vz';
  }
  return null;
}

/// Kana or kanji nearest [tapIndex].
///
/// A crop tap starts at 0. When OCR prefixes a colon or an ellipsis, that
/// offset is not a dictionary span and the lookup would drop the sentence.
/// Returns null when [text] has no kana or kanji.
int? japaneseIndexNear(String text, [int tapIndex = 0]) {
  if (text.isEmpty) {
    return null;
  }
  final cover = graphemeStart(
    text,
    tapIndex < 0 ? 0 : (tapIndex >= text.length ? text.length - 1 : tapIndex),
  );
  if (_isJapaneseAt(text, cover)) {
    return cover;
  }
  for (
    var i = graphemeEnd(text, cover);
    i < text.length;
    i = graphemeEnd(text, i)
  ) {
    if (_isJapaneseAt(text, i)) {
      return i;
    }
  }
  var i = cover;
  while (i > 0) {
    i = graphemeStart(text, i - 1);
    if (_isJapaneseAt(text, i)) {
      return i;
    }
  }
  return null;
}

bool _isJapaneseAt(String text, int offset) {
  if (offset < 0 || offset >= text.length) {
    return false;
  }
  final end = graphemeEnd(text, offset);
  return _isJapaneseCodePoint(text.substring(offset, end).runes.first);
}

bool _isJapaneseCodePoint(int unit) {
  return (unit >= 0x3040 && unit <= 0x30FF) ||
      (unit >= 0x31F0 && unit <= 0x31FF) ||
      (unit >= 0x3400 && unit <= 0x9FFF) ||
      (unit >= 0xF900 && unit <= 0xFAFF) ||
      unit == 0x3005 ||
      (unit >= 0xFF66 && unit <= 0xFF9D) ||
      (unit >= 0x20000 && unit <= 0x2FA1F) ||
      (unit >= 0x30000 && unit <= 0x323AF);
}

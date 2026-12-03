import '../../words/domain/word_state_index.dart';
import '../domain/context_rank.dart';
import '../domain/lookup_result.dart';
import '../domain/morphological_terms.dart';
import '../domain/phrase_term.dart';
import 'dictionary_lookup.dart';
import 'mecab_segmenter.dart';

class _TermMatch {
  const _TermMatch(this.term, this.result);
  final MorphTerm term;
  final LookupResult? result;
}

class SegmentedAnalysis {
  const SegmentedAnalysis(this.tokens, this._matches, [this._taps = const []]);
  final List<MorphToken> tokens;
  final List<_TermMatch> _matches;
  final List<_TermMatch> _taps;

  List<PhraseTerm> withStates(WordStateIndex states) => [
    for (final match in _matches)
      PhraseTerm(
        surface: match.term.surface,
        start: match.term.start,
        end: match.term.end,
        seq: match.result?.selected.seq,
        state: match.result == null
            ? states.ofLemma(match.term.surface)
            : states.ofSeq(match.result!.selected.seq),
      ),
  ];

  ({MorphTerm term, LookupResult? result})? at(int offset) {
    final term = termAt(
      [for (final match in _matches) match.term],
      tokens,
      offset,
    );
    if (term != null) {
      final match = _matches.firstWhere((item) => identical(item.term, term));
      return (term: term, result: match.result);
    }
    for (final tap in _taps) {
      if (offset >= tap.term.start && offset < tap.term.end) {
        return (term: tap.term, result: tap.result);
      }
    }
    return null;
  }
}

/// Cache contains no notebook state or fallback results.
class SegmentedLookup {
  SegmentedLookup(this.segmenter, this.dictionary);
  final MecabSegmenter segmenter;
  final DictionaryLookup dictionary;
  final _cache = <String, SegmentedAnalysis>{};
  final _pending = <String, Future<SegmentedAnalysis>>{};

  LookupResult? _ranked(MorphTerm term, List<MorphToken> tokens) {
    final found = dictionary.findTerm(term);
    if (found == null) return null;
    return applyContextRank(found, term, tokens);
  }

  Future<SegmentedAnalysis> analyze(String text) {
    final cached = _cache.remove(text);
    if (cached != null) {
      _cache[text] = cached;
      return Future.value(cached);
    }
    return _pending.putIfAbsent(text, () async {
      try {
        final tokens = await segmenter.parse(text);
        final terms = buildMorphTerms(text, tokens);
        final taps = tapTerms(text, tokens, terms);
        final result = SegmentedAnalysis(
          tokens,
          [for (final term in terms) _TermMatch(term, _ranked(term, tokens))],
          [for (final term in taps) _TermMatch(term, _ranked(term, tokens))],
        );
        if (_cache.length >= 100) _cache.remove(_cache.keys.first);
        _cache[text] = result;
        return result;
      } finally {
        _pending.remove(text);
      }
    });
  }
}

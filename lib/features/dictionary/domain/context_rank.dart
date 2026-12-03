import 'dict_entry.dart';
import 'lookup_result.dart';
import 'morphological_terms.dart';

/// How stage 2 orders the homographs of one MeCab term.
class TermRankContext {
  const TermRankContext({
    required this.surface,
    required this.mecabReading,
    required this.applyReading,
    required this.ipadicPos,
    this.ipadicSubtype = '',
    required this.mergedName,
    required this.grammarAfter,
    this.lookup = '',
  });

  factory TermRankContext.of(MorphTerm term, List<MorphToken> tokens) {
    return TermRankContext(
      surface: term.surface,
      lookup: term.lookup,
      mecabReading: term.reading,
      applyReading: term.applyReading,
      ipadicPos: term.pos,
      ipadicSubtype: term.subtype,
      mergedName: term.mergedName,
      grammarAfter: tokens.any(
        (token) =>
            token.start == term.end &&
            (token.pos == '助詞' || token.pos == '助動詞'),
      ),
    );
  }

  final String surface;

  /// Dictionary form. Empty means [surface].
  final String lookup;
  final String mecabReading;
  final bool applyReading;
  final String ipadicPos;

  /// IPADIC subtype. `形容動詞語幹` is a noun token whose JMdict class is `adj-na`.
  final String ipadicSubtype;
  final bool mergedName;
  final bool grammarAfter;

  bool get kanaSurface => !containsKanji(surface) && _isKanaOnly(surface);

  String get exactForm => lookup.isEmpty ? surface : lookup;
}

/// Reorders [result] so the first entry is the context default.
LookupResult applyContextRank(
  LookupResult result,
  MorphTerm term,
  List<MorphToken> tokens,
) {
  final ranked = rankEntries(result.entries, TermRankContext.of(term, tokens));
  return LookupResult(
    surface: result.surface,
    entries: ranked,
    start: result.start,
  );
}

/// Higher rank first.
///
/// Part of speech comes first, then priority. `uk`, the exact kanji form and
/// the MeCab reading only separate entries that already tied on those two,
/// so a rare usually-kana homograph cannot outrank a common one.
List<DictEntry> rankEntries(List<DictEntry> entries, TermRankContext context) {
  final copy = [...entries];
  copy.sort((a, b) => _compare(a, b, context));
  return copy;
}

int _compare(DictEntry a, DictEntry b, TermRankContext context) {
  for (final key in [_pos, _neighbor, _priority, _uk, _exact, _reading]) {
    final byKey = key(b, context).compareTo(key(a, context));
    if (byKey != 0) return byKey;
  }
  return a.seq.compareTo(b.seq);
}

int _uk(DictEntry entry, TermRankContext context) =>
    context.kanaSurface && entry.usuallyKana ? 1 : 0;

int _exact(DictEntry entry, TermRankContext context) {
  final form = context.exactForm;
  if (!containsKanji(form)) return 0;
  return entry.kanjiForms.contains(form) || entry.lemma == form ? 1 : 0;
}

int _reading(DictEntry entry, TermRankContext context) {
  if (!context.applyReading) return 0;
  final want = toHiragana(context.mecabReading);
  if (want.isEmpty) return 0;
  final readings = entry.readings.isEmpty ? [entry.reading] : entry.readings;
  return readings.any((reading) => toHiragana(reading) == want) ? 1 : 0;
}

int _pos(DictEntry entry, TermRankContext context) =>
    posMatches(
      context.ipadicPos,
      entry.sensePos,
      subtype: context.ipadicSubtype,
    )
    ? 1
    : 0;

int _neighbor(DictEntry entry, TermRankContext context) {
  final name = entry.sensePos.contains('n-pr');
  if (context.mergedName && name) return 1;
  if (context.grammarAfter && !name) return 1;
  return 0;
}

int _priority(DictEntry entry, TermRankContext _) => entry.priority ?? -1;

bool posMatches(
  String ipadicPos,
  List<String> sensePos, {
  String subtype = '',
}) {
  bool hit(bool Function(String pos) test) => sensePos.any(test);
  switch (ipadicPos) {
    case '名詞':
      final noun = hit(
        (pos) => pos == 'n' || pos.startsWith('n-') || pos == 'pn',
      );
      if (subtype == '形容動詞語幹') {
        return noun ||
            hit((pos) => pos == 'adj-na' || pos.startsWith('adj-na'));
      }
      return noun;
    case '動詞':
      return hit((pos) => pos.startsWith('v'));
    case '形容詞':
      return hit((pos) => pos == 'adj-i' || pos == 'adj-ix');
    case '形容動詞':
      return hit((pos) => pos == 'adj-na' || pos.startsWith('adj-na'));
    case '副詞':
      return hit((pos) => pos.startsWith('adv'));
    case '接続詞':
      return hit((pos) => pos == 'conj');
    case '連体詞':
      return hit((pos) => pos == 'adj-pn');
    case '感動詞':
      return hit((pos) => pos == 'int');
    default:
      return false;
  }
}

bool containsKanji(String text) => text.runes.any(_isKanji);

String toHiragana(String text) {
  return String.fromCharCodes(
    text.runes.map((unit) {
      if (unit >= 0x30A1 && unit <= 0x30F6) return unit - 0x60;
      return unit;
    }),
  );
}

bool _isKanaOnly(String text) {
  var kana = false;
  for (final unit in text.runes) {
    if (_isKana(unit) || unit == 0x30FC) {
      kana = kana || _isKana(unit);
      continue;
    }
    return false;
  }
  return kana;
}

bool _isKana(int unit) =>
    (unit >= 0x3041 && unit <= 0x3096) || (unit >= 0x30A1 && unit <= 0x30F6);

bool _isKanji(int unit) =>
    (unit >= 0x3400 && unit <= 0x9FFF) ||
    (unit >= 0xF900 && unit <= 0xFAFF) ||
    unit == 0x3005 ||
    (unit >= 0x20000 && unit <= 0x2FA1F);

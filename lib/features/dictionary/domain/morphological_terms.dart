/// One IPADIC token, with UTF-16 offsets in the original OCR text.
class MorphToken {
  const MorphToken({
    required this.surface,
    required this.start,
    required this.end,
    required this.pos,
    required this.subtype,
    required this.base,
    this.reading = '',
  });
  final String surface;
  final int start;
  final int end;
  final String pos;
  final String subtype;
  final String base;
  final String reading;
}

/// A complete term used by both chips and text selection.
class MorphTerm {
  const MorphTerm({
    required this.surface,
    required this.start,
    required this.end,
    required this.lookup,
    required this.pos,
    this.subtype = '',
    this.reading = '',
    this.mergedName = false,
    this.compound = false,
  });
  final String surface;
  final int start;
  final int end;
  final String lookup;
  final String pos;

  /// IPADIC subtype of the head token, such as `形容動詞語幹`.
  final String subtype;

  /// Head-token MeCab reading. Empty when MeCab reports `*`.
  final String reading;

  /// Several nouns joined before a name marker (`ことゆき`).
  final bool mergedName;

  /// Noun plus する, including its endings (`勉強している`).
  final bool compound;

  /// Reading may reorder homographs only for a plain, uninflected term.
  bool get applyReading => !mergedName && !compound && surface == lookup;
}

/// Builds terms without changing the original text or its UTF-16 offsets.
List<MorphTerm> buildMorphTerms(String text, List<MorphToken> tokens) {
  const content = {'名詞', '動詞', '形容詞', '形容動詞', '副詞', '接続詞', '連体詞', '感動詞'};
  const nameMarkers = {'って', 'っていう', 'さん', 'ちゃん', 'くん', '君', '様'};
  const connectors = {'て', 'で', 'ば', 'ちゃ', 'じゃ'};
  bool contiguous(MorphToken a, MorphToken b) => a.end == b.start;
  bool suffix(MorphToken t) =>
      t.pos == '助動詞' ||
      ((t.pos == '動詞' || t.pos == '形容詞') &&
          (t.subtype == '非自立' || t.subtype == '接尾')) ||
      (t.pos == '助詞' && t.subtype == '接続助詞' && connectors.contains(t.surface));
  final terms = <MorphTerm>[];
  for (var i = 0; i < tokens.length;) {
    final first = tokens[i];
    var last = i;
    var name = false;
    if (first.pos == '名詞' && first.subtype != '接尾') {
      while (last + 1 < tokens.length &&
          contiguous(tokens[last], tokens[last + 1]) &&
          tokens[last + 1].pos == '名詞' &&
          !nameMarkers.contains(tokens[last + 1].surface) &&
          tokens[last + 1].subtype != '接尾') {
        last++;
      }
      if (last > i &&
          last + 1 < tokens.length &&
          contiguous(tokens[last], tokens[last + 1]) &&
          nameMarkers.contains(tokens[last + 1].surface)) {
        name = true;
      } else {
        last = i;
      }
    }
    var lookup = name
        ? text.substring(first.start, tokens[last].end)
        : first.surface;
    var compound = false;
    if (!name &&
        first.pos == '名詞' &&
        first.subtype == 'サ変接続' &&
        last + 1 < tokens.length &&
        contiguous(tokens[last], tokens[last + 1]) &&
        tokens[last + 1].base == 'する') {
      compound = true;
      last++;
      while (last + 1 < tokens.length &&
          contiguous(tokens[last], tokens[last + 1]) &&
          suffix(tokens[last + 1])) {
        last++;
      }
    } else if (!name &&
        (first.pos == '動詞' || first.pos == '形容詞') &&
        first.subtype == '自立') {
      lookup = first.base == '*' || first.base.isEmpty
          ? first.surface
          : first.base;
      while (last + 1 < tokens.length &&
          contiguous(tokens[last], tokens[last + 1]) &&
          suffix(tokens[last + 1])) {
        last++;
      }
    }
    if (content.contains(first.pos) &&
        (name || (first.subtype != '非自立' && first.subtype != '接尾'))) {
      final reading = first.reading == '*' ? '' : first.reading;
      terms.add(
        MorphTerm(
          surface: text.substring(first.start, tokens[last].end),
          start: first.start,
          end: tokens[last].end,
          lookup: lookup,
          pos: first.pos,
          subtype: first.subtype,
          reading: reading,
          mergedName: name,
          compound: compound,
        ),
      );
    }
    i = last + 1;
  }
  return terms;
}

/// Nouns MeCab marks as bound (`こと` in `行くことがある`) are not chips.
/// A tap still looks them up. Tokens already inside a chip stay out.
List<MorphTerm> tapTerms(
  String text,
  List<MorphToken> tokens,
  List<MorphTerm> chips,
) {
  final taps = <MorphTerm>[];
  for (final token in tokens) {
    if (token.pos != '名詞' || token.subtype != '非自立') continue;
    if (token.surface == 'ん') continue;
    final covered = chips.any(
      (term) => token.start >= term.start && token.end <= term.end,
    );
    if (covered) continue;
    taps.add(
      MorphTerm(
        surface: text.substring(token.start, token.end),
        start: token.start,
        end: token.end,
        lookup: token.surface,
        pos: token.pos,
        subtype: token.subtype,
        reading: token.reading == '*' ? '' : token.reading,
      ),
    );
  }
  return taps;
}

/// Resolve taps on grammatical suffixes to the nearest preceding term.
MorphTerm? termAt(List<MorphTerm> terms, List<MorphToken> tokens, int offset) {
  for (final term in terms) {
    if (offset >= term.start && offset < term.end) return term;
  }
  MorphToken? token;
  for (final item in tokens) {
    if (offset >= item.start && offset < item.end) {
      token = item;
      break;
    }
  }
  if (token == null ||
      !(token.pos == '助詞' ||
          token.pos == '助動詞' ||
          (token.surface == 'ん' &&
              token.pos == '名詞' &&
              token.subtype == '非自立'))) {
    return null;
  }
  for (final term in terms.reversed) {
    if (term.end <= token.start) return term;
  }
  return null;
}

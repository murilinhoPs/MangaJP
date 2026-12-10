import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/domain/dict_entry.dart';
import 'package:manga_jp/features/dictionary/domain/lookup_result.dart';
import 'package:manga_jp/features/dictionary/domain/morphological_terms.dart';
import 'package:manga_jp/features/dictionary/domain/name_labels.dart';
import 'package:manga_jp/features/dictionary/domain/name_query.dart';

void main() {
  test('name types use the short Portuguese labels', () {
    expect(nameTypeLabel('surname'), 'sobrenome');
    expect(nameTypeLabel('fem'), 'nome');
    expect(nameTypeLabel('masc'), 'nome');
    expect(nameTypeLabel('place'), 'lugar');
    expect(nameTypeLabel('station'), 'estação');
    expect(nameTypeLabel('company'), 'empresa');
    expect(nameTypeLabel('unknown-tag'), 'outro');
    expect(nameTypeLabels(['fem', 'masc', 'place']), ['nome', 'lugar']);
  });

  test('さん ちゃん くん and a merged name are name context', () {
    final hashi = _term('橋');
    expect(
      indicatesName(hashi, [_token('橋', 0, 1), _token('さん', 1, 3)]),
      isTrue,
    );
    expect(
      personHonorificAfter(hashi, [_token('橋', 0, 1), _token('さん', 1, 3)]),
      isTrue,
    );
    expect(
      personHonorificAfter(hashi, [_token('橋', 0, 1), _token('ちゃん', 1, 4)]),
      isTrue,
    );
    expect(
      personHonorificAfter(hashi, [_token('橋', 0, 1), _token('くん', 1, 3)]),
      isTrue,
    );
    expect(
      indicatesName(hashi, [_token('橋', 0, 1), _token('君', 1, 2)]),
      isTrue,
    );
    expect(
      personHonorificAfter(hashi, [_token('橋', 0, 1), _token('君', 1, 2)]),
      isFalse,
    );
    expect(
      indicatesName(hashi, [_token('橋', 0, 1), _token('様', 1, 2)]),
      isTrue,
    );
    expect(
      personHonorificAfter(hashi, [_token('橋', 0, 1), _token('様', 1, 2)]),
      isFalse,
    );
    expect(
      indicatesName(
        const MorphTerm(
          surface: 'ことゆき',
          start: 0,
          end: 4,
          lookup: 'ことゆき',
          pos: '名詞',
          mergedName: true,
        ),
        const [],
      ),
      isTrue,
    );
    expect(indicatesName(hashi, [_token('橋', 0, 1)]), isFalse);
  });

  test('name context puts n-pr, then other JMdict, then names', () {
    final common = _entry(1, pos: const ['n']);
    final proper = _entry(2, pos: const ['n-pr']);
    final name = _name(-100, const ['nome']);
    final ordered = orderNameContext([common, proper], [name]);
    expect(ordered.map((entry) => entry.seq), [2, 1, -100]);
  });

  test('without name context a JMdict hit is left alone', () {
    final common = _entry(1, pos: const ['n']);
    final hit = LookupResult(surface: '橋', entries: [common]);
    final merged = withNames(
      jmdict: hit,
      names: [
        _name(-100, const ['sobrenome']),
      ],
      nameContext: false,
      surface: '橋',
      start: 0,
    );
    expect(merged, same(hit));
  });

  test('a JMdict miss uses the name list, or nothing', () {
    final name = _name(-100, const ['nome']);
    final hit = withNames(
      jmdict: null,
      names: [name],
      nameContext: false,
      surface: 'ことゆき',
      start: 0,
    );
    expect(hit!.entries.single.seq, -100);
    expect(hit.entries.single.lemma, 'ことゆき');
    expect(
      withNames(
        jmdict: null,
        names: const [],
        nameContext: false,
        surface: '千鶴屋',
        start: 0,
      ),
      isNull,
    );
  });

  test('person names move ahead of places only as a stable split', () {
    final place = _name(-150, const ['lugar']);
    final person = _name(-300, const ['sobrenome']);
    final other = _name(-400, const ['outro']);
    expect(placePersonNamesFirst([place, person, other]).map((e) => e.seq), [
      -300,
      -150,
      -400,
    ]);
  });

  test('a name gloss is the label, the type, and extra readings', () {
    const entry = DictEntry(
      seq: -100,
      lemma: 'ことゆき',
      reading: 'ことゆき',
      readings: ['ことゆき', 'ことゆき'],
      glosses: ['should not show'],
      isName: true,
      nameTypes: ['nome'],
    );
    expect(entry.glossText, 'nome próprio\nnome\nことゆき、ことゆき');
  });
}

DictEntry _entry(int seq, {required List<String> pos}) {
  return DictEntry(
    seq: seq,
    lemma: '橋',
    reading: 'はし',
    glosses: const ['bridge'],
    sensePos: pos,
  );
}

DictEntry _name(int seq, List<String> types) {
  return DictEntry(
    seq: seq,
    lemma: 'ことゆき',
    reading: 'ことゆき',
    glosses: const [],
    isName: true,
    nameTypes: types,
  );
}

MorphTerm _term(String surface) {
  return MorphTerm(
    surface: surface,
    start: 0,
    end: surface.length,
    lookup: surface,
    pos: '名詞',
  );
}

MorphToken _token(String surface, int start, int end) {
  return MorphToken(
    surface: surface,
    start: start,
    end: end,
    pos: '名詞',
    subtype: '',
    base: surface,
  );
}

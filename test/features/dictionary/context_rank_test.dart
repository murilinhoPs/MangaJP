import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/domain/context_rank.dart';
import 'package:manga_jp/features/dictionary/domain/dict_entry.dart';
import 'package:manga_jp/features/dictionary/domain/lookup_result.dart';
import 'package:manga_jp/features/dictionary/domain/morphological_terms.dart';

DictEntry entry({
  required int seq,
  required String lemma,
  required String reading,
  List<String>? kanji,
  List<String> pos = const ['n'],
  bool uk = false,
  int? priority,
}) {
  return DictEntry(
    seq: seq,
    lemma: lemma,
    reading: reading,
    glosses: const ['gloss'],
    priority: priority,
    kanjiForms: kanji ?? [lemma],
    readings: [reading],
    sensePos: pos,
    usuallyKana: uk,
  );
}

TermRankContext ctx({
  required String surface,
  String reading = '',
  bool applyReading = false,
  String pos = '名詞',
  bool mergedName = false,
  bool grammarAfter = false,
}) {
  return TermRankContext(
    surface: surface,
    mecabReading: reading,
    applyReading: applyReading,
    ipadicPos: pos,
    mergedName: mergedName,
    grammarAfter: grammarAfter,
  );
}

void main() {
  final koto = entry(seq: 1, lemma: '事', reading: 'こと', uk: true, priority: 10);
  final kotoInstrument = entry(seq: 2, lemma: '琴', reading: 'こと', priority: 90);

  test('kana こと opens 事 before 琴', () {
    final ranked = rankEntries([kotoInstrument, koto], ctx(surface: 'こと'));
    expect(ranked.map((item) => item.lemma), ['事', '琴']);
  });

  test('kanji 琴 stays 琴', () {
    final ranked = rankEntries([koto, kotoInstrument], ctx(surface: '琴'));
    expect(ranked.first.lemma, '琴');
    expect(ranked.map((item) => item.lemma), contains('事'));
  });

  test('uninflected reading breaks the tie after uk and exact form', () {
    final rain = entry(seq: 1, lemma: '雨', reading: 'あめ', priority: 1);
    final heaven = entry(seq: 2, lemma: '天', reading: 'あま', priority: 100);
    final ranked = rankEntries([
      heaven,
      rain,
    ], ctx(surface: 'あめ', reading: 'アメ', applyReading: true));
    expect(ranked.first.lemma, '雨');
  });

  test('inflected, merged and compound terms ignore reading', () {
    final rain = entry(seq: 1, lemma: '雨', reading: 'あめ', priority: 1);
    final heaven = entry(seq: 2, lemma: '天', reading: 'あま', priority: 100);
    for (final context in [
      ctx(surface: 'あめで', reading: 'アメ'),
      ctx(surface: 'あめ', reading: 'アメ', mergedName: true),
      ctx(surface: 'あめ', reading: 'アメ', applyReading: false),
    ]) {
      expect(
        rankEntries([heaven, rain], context).first.lemma,
        '天',
        reason: context.surface,
      );
    }
  });

  test('a following particle prefers the common noun over a name', () {
    final person = entry(
      seq: 1,
      lemma: '葵',
      reading: 'あおい',
      pos: const ['n-pr'],
      priority: 100,
    );
    final plant = entry(seq: 2, lemma: '葵', reading: 'あおい', priority: 1);
    final ranked = rankEntries([
      person,
      plant,
    ], ctx(surface: 'あおい', grammarAfter: true));
    expect(ranked.first.seq, plant.seq);
  });

  test('a merged name prefers the name entry', () {
    final person = entry(
      seq: 1,
      lemma: '葵',
      reading: 'あおい',
      pos: const ['n-pr'],
      priority: 1,
    );
    final plant = entry(seq: 2, lemma: '葵', reading: 'あおい', priority: 100);
    final ranked = rankEntries([
      plant,
      person,
    ], ctx(surface: 'あおい', mergedName: true));
    expect(ranked.first.seq, person.seq);
  });

  test('part of speech ranks a verb above a noun before priority', () {
    final noun = entry(seq: 1, lemma: '行く', reading: 'いく', priority: 100);
    final verb = entry(
      seq: 2,
      lemma: '行く',
      reading: 'ゆく',
      pos: const ['v5k'],
      priority: 1,
    );
    final ranked = rankEntries([noun, verb], ctx(surface: '行く', pos: '動詞'));
    expect(ranked.first.seq, verb.seq);
  });

  test('applyContextRank uses the particle after the term', () {
    final person = entry(
      seq: 1,
      lemma: '葵',
      reading: 'あおい',
      pos: const ['n-pr'],
      priority: 100,
    );
    final plant = entry(seq: 2, lemma: '葵', reading: 'あおい', priority: 1);
    const term = MorphTerm(
      surface: 'あおい',
      start: 0,
      end: 3,
      lookup: 'あおい',
      pos: '名詞',
    );
    const tokens = [
      MorphToken(
        surface: 'あおい',
        start: 0,
        end: 3,
        pos: '名詞',
        subtype: '一般',
        base: 'あおい',
      ),
      MorphToken(
        surface: 'は',
        start: 3,
        end: 4,
        pos: '助詞',
        subtype: '係助詞',
        base: 'は',
      ),
    ];
    final ranked = applyContextRank(
      LookupResult(surface: 'あおい', entries: [person, plant]),
      term,
      tokens,
    );
    expect(ranked.selected.seq, plant.seq);
    expect(ranked.entries, hasLength(2));
  });

  test('katakana MeCab reading matches hiragana', () {
    expect(toHiragana('コト'), 'こと');
    expect(toHiragana('こと'), 'こと');
  });
}

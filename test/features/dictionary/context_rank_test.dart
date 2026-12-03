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
  String subtype = '',
  bool mergedName = false,
  bool grammarAfter = false,
}) {
  return TermRankContext(
    surface: surface,
    mecabReading: reading,
    applyReading: applyReading,
    ipadicPos: pos,
    ipadicSubtype: subtype,
    mergedName: mergedName,
    grammarAfter: grammarAfter,
  );
}

void main() {
  final koto = entry(seq: 1, lemma: '事', reading: 'こと', uk: true, priority: 90);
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

  test('reading only breaks a tie of part of speech and priority', () {
    final rain = entry(seq: 1, lemma: '雨', reading: 'あめ', priority: 90);
    final heaven = entry(seq: 2, lemma: '天', reading: 'あま', priority: 90);
    final ranked = rankEntries([
      heaven,
      rain,
    ], ctx(surface: 'あめ', reading: 'アメ', applyReading: true));
    expect(ranked.first.lemma, '雨');

    final common = entry(seq: 3, lemma: '橋', reading: 'はし', priority: 90);
    final beak = entry(seq: 4, lemma: '嘴', reading: 'はし', uk: true);
    expect(
      rankEntries([
        beak,
        common,
      ], ctx(surface: 'はし', reading: 'ハシ', applyReading: true)).first.lemma,
      '橋',
    );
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

  test(
    'part of speech keeps the common word ahead of a usually-kana homograph',
    () {
      final good = entry(
        seq: 1,
        lemma: 'いい',
        reading: 'いい',
        pos: const ['adj-i'],
        priority: 90,
      );
      final said = entry(
        seq: 2,
        lemma: '謂',
        reading: 'いい',
        uk: true,
        priority: 90,
      );
      expect(
        rankEntries([said, good], ctx(surface: 'いい', pos: '形容詞')).first.lemma,
        'いい',
      );

      final goHome = entry(
        seq: 3,
        lemma: '帰る',
        reading: 'かえる',
        pos: const ['v5r'],
        priority: 90,
      );
      final frog = entry(
        seq: 4,
        lemma: '蛙',
        reading: 'かえる',
        uk: true,
        priority: 90,
      );
      expect(
        rankEntries([
          frog,
          goHome,
        ], ctx(surface: 'かえった', pos: '動詞')).first.lemma,
        '帰る',
      );
    },
  );

  test('MeCab reading does not replace the common kanji reading', () {
    final koto = entry(
      seq: 1,
      lemma: '琴',
      reading: 'こと',
      kanji: const ['琴'],
      priority: 90,
    );
    final qin = entry(
      seq: 2,
      lemma: '琴',
      reading: 'きん',
      kanji: const ['琴'],
      priority: null,
    );
    final ranked = rankEntries([
      qin,
      koto,
    ], ctx(surface: '琴', reading: 'キン', applyReading: true, pos: '名詞'));
    expect(ranked.first.reading, 'こと');
  });

  test('na-adjective stem ranks 大切 and 静か above the noun', () {
    final important = entry(
      seq: 1,
      lemma: '大切',
      reading: 'たいせつ',
      pos: const ['adj-na'],
      priority: 90,
    );
    final cut = entry(seq: 2, lemma: '大切り', reading: 'おおぎり');
    final stem = ctx(surface: '大切', subtype: '形容動詞語幹');
    expect(rankEntries([cut, important], stem).first.lemma, '大切');
    expect(
      rankEntries([important, cut], ctx(surface: '大切')).first.lemma,
      '大切り',
    );

    final quiet = entry(
      seq: 3,
      lemma: '静か',
      reading: 'しずか',
      pos: const ['adj-na'],
      priority: 90,
    );
    final quietNoun = entry(seq: 4, lemma: '静か', reading: 'しずか');
    expect(
      rankEntries([
        quietNoun,
        quiet,
      ], ctx(surface: '静か', subtype: '形容動詞語幹')).first.seq,
      quiet.seq,
    );
    expect(
      rankEntries([quiet, quietNoun], ctx(surface: '静か')).first.seq,
      quietNoun.seq,
    );

    const term = MorphTerm(
      surface: '大切',
      start: 0,
      end: 2,
      lookup: '大切',
      pos: '名詞',
      subtype: '形容動詞語幹',
    );
    const tokens = [
      MorphToken(
        surface: '大切',
        start: 0,
        end: 2,
        pos: '名詞',
        subtype: '形容動詞語幹',
        base: '大切',
      ),
      MorphToken(
        surface: 'な',
        start: 2,
        end: 3,
        pos: '助動詞',
        subtype: '*',
        base: 'だ',
      ),
      MorphToken(
        surface: '日',
        start: 3,
        end: 4,
        pos: '名詞',
        subtype: '一般',
        base: '日',
      ),
    ];
    final ranked = applyContextRank(
      LookupResult(surface: '大切', entries: [cut, important]),
      term,
      tokens,
    );
    expect(ranked.selected.lemma, '大切');
  });
}

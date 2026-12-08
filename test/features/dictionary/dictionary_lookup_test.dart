import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/utils/kanji.dart';
import 'package:manga_jp/features/dictionary/data/dictionary_lookup.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/words/domain/word_state_index.dart';
import 'package:sqlite3/sqlite3.dart';

import 'bake_jmdict_fixture.dart';

const taberuSeq = 1358280;
const highHomographSeq = 9990001;
const lowHomographSeq = 9990002;

void main() {
  late Directory tmp;
  late String dbPath;
  late JmdictService jmdict;
  late DictionaryLookup lookup;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('lookup_fixture_');
    dbPath = await bakeJmdictFixture(tmp);
  });

  tearDownAll(() async {
    if (tmp.existsSync()) {
      await tmp.delete(recursive: true);
    }
  });

  setUp(() {
    jmdict = JmdictService()..openFile(dbPath);
    lookup = DictionaryLookup(jmdict);
  });

  tearDown(() {
    jmdict.close();
  });

  test('real app path is the M0.5 asset, not a hardcoded gloss', () {
    expect(JmdictService.assetPath, 'assets/dict/jmdict.sqlite');
    final providerSrc = File(
      'lib/features/dictionary/data/jmdict_provider.dart',
    ).readAsStringSync();
    expect(providerSrc, contains('openJmdictFromAsset'));
    final nativeOpenSrc = File(
      'lib/features/dictionary/data/jmdict_open_io.dart',
    ).readAsStringSync();
    expect(nativeOpenSrc, contains('ensureJmdictFile'));
    expect(nativeOpenSrc, contains('JmdictService.assetPath'));
    for (final path in [
      'lib/features/dictionary/data/dictionary_lookup.dart',
      'lib/features/dictionary/data/jmdict_provider.dart',
      'lib/features/dictionary/presentation/lookup_sheet.dart',
      'lib/features/notebook/presentation/notebook_word_page.dart',
      'lib/features/notebook/presentation/notebook_controller.dart',
      'lib/features/notebook/data/notebook_repository.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src, isNot(contains('to eat')), reason: path);
      expect(
        src,
        isNot(contains('high-priority fixture homograph')),
        reason: path,
      );
    }
  });

  test('lookupTerm is exact, else deinflected, and does not split a sentence', () {
    final cat = lookup.lookupTerm('  猫  ');
    expect(cat, isNotNull);
    expect(cat!.surface, '猫');
    expect(cat.selected.lemma, '猫');

    final ate = lookup.lookupTerm('食べた');
    expect(ate, isNotNull);
    expect(ate!.surface, '食べた');
    expect(ate.selected.lemma, '食べる');
    expect(ate.selected.glosses, contains('to eat'));

    expect(lookup.lookupTerm('猫を食べた'), isNull);
    expect(lookup.lookupTerm('   '), isNull);
    expect(lookup.lookupTerm('ぴよ'), isNull);
  });

  test('cjkIdeographsIn lists each kanji once, in order', () {
    expect(cjkIdeographsIn('猫を食べた猫'), ['猫', '食']);
    expect(cjkIdeographsIn('食べた'), ['食']);
    expect(cjkIdeographsIn('ぴよ'), isEmpty);
    expect(cjkIdeographsIn('先'), ['先']);
  });

  test('conjugated 食べた resolves to 食べる gloss from JMdict data_json', () {
    final result = lookup.findAt('食べた');
    expect(result, isNotNull);
    expect(result!.entries, hasLength(1));
    expect(result.selected.seq, taberuSeq);
    expect(result.selected.lemma, '食べる');
    expect(result.selected.glosses, contains('to eat'));
    expect(result.selected.glossText, contains('to live on (e.g. a salary)'));

    final rows = jmdict.database.select(
      'SELECT data_json FROM entries WHERE seq = ?',
      [taberuSeq],
    );
    expect(rows, hasLength(1));
    final dataJson = rows.single['data_json'] as String;
    expect(dataJson, contains('to eat'));
    expect(result.selected.glossText, contains('to eat'));
    for (final gloss in result.selected.glosses) {
      expect(dataJson, contains(gloss));
    }
  });

  test('食べます / 高くない also resolve via deinflector', () {
    final ate = lookup.findAt('食べます');
    expect(ate, isNotNull);
    expect(ate!.selected.lemma, '食べる');
    expect(ate.selected.glosses, contains('to eat'));

    final tall = lookup.findAt('高くない');
    expect(tall, isNotNull);
    expect(tall!.selected.lemma, '高い');
    expect(tall.selected.glosses, contains('high'));
    expect(tall.selected.glosses, contains('expensive'));
  });

  test('tap on 食べた inside 猫を食べた still hits 食べる, not 猫', () {
    const text = '猫を食べた';
    final atCat = lookup.findAt(text, tapIndex: 0);
    expect(atCat, isNotNull);
    expect(atCat!.selected.lemma, '猫');
    expect(
      atCat.selected.glosses,
      contains('cat (esp. the domestic cat, Felis catus)'),
    );

    final atEat = lookup.findAt(text, tapIndex: text.indexOf('食'));
    expect(atEat, isNotNull);
    expect(atEat!.surface, '食べた');
    expect(atEat.selected.lemma, '食べる');
    expect(atEat.selected.glosses, contains('to eat'));
  });

  test('several entries: default is highest forms.priority', () {
    final result = lookup.findAt('優先語');
    expect(result, isNotNull);
    expect(result!.entries.map((e) => e.seq), [
      highHomographSeq,
      lowHomographSeq,
    ]);
    expect(result.selectedSeq, highHomographSeq);
    expect(result.selected.priority, 90);
    expect(result.entries.last.priority, isNull);
    expect(result.selected.glosses, ['high-priority fixture homograph']);
    expect(result.entries.last.glosses, ['low-priority fixture homograph']);
  });

  test('missSurface is the kana/kanji run covering the tap', () {
    expect(lookup.missSurface('ぴよ'), 'ぴよ');
    expect(lookup.missSurface('よぉ、相棒', tapIndex: 0), 'よぉ');
    expect(lookup.findAt('ぴよ'), isNull);
  });

  test('IVS and VS are stripped only from the JMdict query', () {
    const ivs = '\u{E0100}';
    const vs16 = '\u{FE0F}';
    const vs1 = '\u{FE00}';
    const tsujiIvs = '辻$ivs';
    const kuzuIvs = '葛$ivs';
    const tsujiVs = '辻$vs16';
    expect(tsujiIvs.length, 3);
    expect(kuzuIvs.length, 3);
    expect(tsujiVs.length, 2);

    final byIvs = lookup.findAt(tsujiIvs);
    expect(byIvs, isNotNull);
    expect(byIvs!.selected.lemma, '辻');
    expect(byIvs.surface, tsujiIvs, reason: 'displayed surface keeps the IVS');
    expect(byIvs.start, 0);
    expect(byIvs.end, tsujiIvs.length);

    final byVs16 = lookup.findAt(tsujiVs);
    expect(byVs16, isNotNull);
    expect(byVs16!.selected.lemma, '辻');
    expect(byVs16.surface, tsujiVs);
    expect(byVs16.end, tsujiVs.length);

    final byVs1 = lookup.findAt('葛$vs1');
    expect(byVs1, isNotNull);
    expect(byVs1!.selected.lemma, '葛');
    expect(byVs1.surface, '葛$vs1');

    expect(lookup.findAt(kuzuIvs)!.selected.lemma, '葛');
    expect(lookup.findAt(kuzuIvs)!.surface, kuzuIvs);
  });

  test(
    'two IVS kanji in a row: second highlight range stays on the original',
    () {
      const ivs = '\u{E0100}';
      const first = '辻$ivs';
      const second = '葛$ivs';
      const text = '$first$second';
      expect(first.length, 3);
      expect(text.length, 6);

      for (final tap in [first.length, first.length + 1, first.length + 2]) {
        final hit = lookup.findAt(text, tapIndex: tap);
        expect(hit, isNotNull, reason: 'tap $tap');
        expect(hit!.selected.lemma, '葛', reason: 'tap $tap');
        expect(hit.surface, second, reason: 'tap $tap keeps the second IVS');
        expect(hit.start, first.length, reason: 'tap $tap');
        expect(hit.end, text.length, reason: 'tap $tap');
      }

      final firstHit = lookup.findAt(text, tapIndex: 1);
      expect(firstHit, isNotNull);
      expect(firstHit!.selected.lemma, '辻');
      expect(firstHit.surface, first);
      expect(firstHit.start, 0);
      expect(firstHit.end, first.length);
    },
  );

  test('surrogate-pair kanji is one miss character, never half', () {
    const kanji = '𠮟';
    const mid = '猫$kanjiを';
    const trailing = '猫$kanji';
    expect(kanji.length, 2);

    final midStart = mid.indexOf(kanji);
    expect(lookup.missAt(mid, tapIndex: midStart)?.start, 0);
    expect(lookup.missAt(mid, tapIndex: midStart)?.end, mid.length);
    expect(lookup.missAt(mid, tapIndex: midStart)?.surface, mid);
    expect(
      lookup.missAt(mid, tapIndex: midStart + 1)?.surface,
      mid,
      reason: 'low surrogate must snap to the same run',
    );

    final endStart = trailing.indexOf(kanji);
    expect(lookup.missAt(trailing, tapIndex: endStart)?.surface, trailing);
    expect(lookup.missAt(trailing, tapIndex: endStart + 1)?.surface, trailing);
    expect(lookup.findAt(kanji), isNull);
  });

  test('punctuation tap moves to the nearest kana or kanji', () {
    const leading = '：もうすぐ、大切な日なんだから';
    expect(lookup.missAt(leading), isNull);
    expect(lookup.findAt(leading), isNull);
    expect(japaneseIndexNear(leading, 0), leading.indexOf('も'));

    const trailing = '千鶴屋でも行くか：';
    expect(
      japaneseIndexNear(trailing, trailing.length - 1),
      trailing.lastIndexOf('か'),
    );

    const middle = '猫、犬';
    expect(
      japaneseIndexNear(middle, middle.indexOf('、')),
      middle.indexOf('犬'),
    );
    expect(japaneseIndexNear('猫'), 0);
    expect(japaneseIndexNear('：、…'), isNull);
    expect(japaneseIndexNear(''), isNull);

    const prefixed = '：猫を食べた';
    final atCat = japaneseIndexNear(prefixed, 0)!;
    expect(lookup.findAt(prefixed), isNull);
    final hit = lookup.findAt(prefixed, tapIndex: atCat);
    expect(hit, isNotNull);
    expect(hit!.selected.lemma, '猫');
    expect(hit.start, prefixed.indexOf('猫'));
  });

  test('phraseTerms lists complete words and excludes JMdict particles', () {
    final copyPath = '${tmp.path}${Platform.pathSeparator}jmdict_prt.sqlite';
    File(dbPath).copySync(copyPath);
    final writable = sqlite3.open(copyPath);
    try {
      writable.execute(
        'INSERT INTO entries (seq, data_json) VALUES (2029010, \'{"kanji":[],"kana":[{"text":"を"}],"senses":[{"gloss":["indicates direct object"]}]}\')',
      );
      writable.execute(
        "INSERT INTO forms (text, seq, is_kana, priority) VALUES ('を', 2029010, 1, 50)",
      );
      writable.execute(
        "INSERT INTO sense_pos (seq, pos) VALUES (2029010, 'prt')",
      );
    } finally {
      writable.close();
    }

    final prtService = JmdictService()..openFile(copyPath);
    addTearDown(prtService.close);
    final prtLookup = DictionaryLookup(prtService);

    final terms = prtLookup.phraseTerms('猫を食べた。', WordStateIndex.empty);
    expect(terms.map((t) => t.surface).toList(), ['猫', '食べた']);
  });

  test(
    'phraseTerms excludes closed-list particles (に/で/と/も/か/の/は) and keeps kana nouns (こと/もの/よう)',
    () {
      final copyPath =
          '${tmp.path}${Platform.pathSeparator}jmdict_closed_prt.sqlite';
      File(dbPath).copySync(copyPath);
      final writable = sqlite3.open(copyPath);
      try {
        void addEntry(
          int seq,
          String lemma,
          String kana,
          List<String> posList,
          int priority, {
          bool includeKanjiForm = true,
        }) {
          final kanjiJson = includeKanjiForm && lemma != kana
              ? '[{"text":"$lemma"}]'
              : '[]';
          writable.execute(
            'INSERT INTO entries (seq, data_json) VALUES ($seq, \'{"kanji":$kanjiJson,"kana":[{"text":"$kana"}],"senses":[{"gloss":["test"]}]}\')',
          );
          if (includeKanjiForm && lemma != kana) {
            writable.execute(
              "INSERT INTO forms (text, seq, is_kana, priority) VALUES ('$lemma', $seq, 0, $priority)",
            );
          }
          writable.execute(
            "INSERT INTO forms (text, seq, is_kana, priority) VALUES ('$kana', $seq, 1, $priority)",
          );
          for (final pos in posList) {
            writable.execute(
              "INSERT INTO sense_pos (seq, pos) VALUES ($seq, '$pos')",
            );
          }
        }

        addEntry(9100001, '私', 'わたし', ['pn'], 90);
        addEntry(9100002, '名前', 'なまえ', ['n'], 90);
        addEntry(9100003, '狐', 'きつね', ['n'], 90);
        addEntry(9100004, '噛む', 'かむ', ['v5m'], 90);
        // Substantivos em kana com entrada prt no JMdict:
        addEntry(9100005, '事', 'こと', ['n'], 90);
        addEntry(9100006, 'こと', 'こと', ['prt'], 40, includeKanjiForm: false);
        addEntry(9100007, '物', 'もの', ['n'], 90);
        addEntry(9100008, 'もの', 'もの', ['prt'], 40, includeKanjiForm: false);
        addEntry(9100009, '様', 'よう', ['n'], 90);
        addEntry(9100040, 'よう', 'よう', ['prt'], 40, includeKanjiForm: false);

        // Partículas com homônimos e classes mistas (conj,prt):
        addEntry(9100010, '野', 'の', ['n'], 90);
        addEntry(9100011, 'の', 'の', ['prt'], 80, includeKanjiForm: false);
        addEntry(9100020, '歯', 'は', ['n'], 90);
        addEntry(9100021, 'は', 'は', ['prt'], 80, includeKanjiForm: false);
        addEntry(9100030, '荷', 'に', ['n'], 90);
        addEntry(9100031, 'に', 'に', ['conj', 'prt'], 80, includeKanjiForm: false);
        addEntry(9100032, 'で', 'で', ['conj', 'prt'], 80, includeKanjiForm: false);
        addEntry(9100033, 'と', 'と', ['conj', 'prt'], 80, includeKanjiForm: false);
        addEntry(9100034, 'も', 'も', ['conj', 'prt'], 80, includeKanjiForm: false);
        addEntry(9100035, 'か', 'か', ['conj', 'prt'], 80, includeKanjiForm: false);
        addEntry(9100036, 'って', 'って', ['prt'], 80, includeKanjiForm: false);
        addEntry(9100037, 'んだ', 'んだ', ['exp'], 80, includeKanjiForm: false);
      } finally {
        writable.close();
      }

      final closedService = JmdictService()..openFile(copyPath);
      addTearDown(closedService.close);
      final closedLookup = DictionaryLookup(closedService);

      expect(
        closedLookup
            .phraseTerms('私の名前は', WordStateIndex.empty)
            .map((t) => t.surface)
            .toList(),
        ['私', '名前'],
      );
      expect(
        closedLookup
            .phraseTerms('狐に噛まれたんだ', WordStateIndex.empty)
            .map((t) => t.surface)
            .toList(),
        ['狐', '噛まれた', 'んだ'],
      );
      expect(
        closedLookup
            .phraseTerms('猫で食べた', WordStateIndex.empty)
            .map((t) => t.surface)
            .toList(),
        ['猫', '食べた'],
      );
      expect(
        closedLookup
            .phraseTerms('猫と食べた', WordStateIndex.empty)
            .map((t) => t.surface)
            .toList(),
        ['猫', '食べた'],
      );
      expect(
        closedLookup
            .phraseTerms('猫も食べたか', WordStateIndex.empty)
            .map((t) => t.surface)
            .toList(),
        ['猫', '食べた'],
      );
      final kotoyukiTerms = closedLookup
          .phraseTerms('ぼ、ぼくは、ことゆきっていいます！', WordStateIndex.empty)
          .map((t) => t.surface)
          .toList();
      expect(kotoyukiTerms, contains('こと'));
      expect(kotoyukiTerms, isNot(contains('は')));
      expect(kotoyukiTerms, isNot(contains('って')));
      expect(
        closedLookup
            .phraseTerms('もの よう', WordStateIndex.empty)
            .map((t) => t.surface)
            .toList(),
        ['もの', 'よう'],
      );
      expect(
        closedLookup
            .phraseTerms('歯', WordStateIndex.empty)
            .map((t) => t.surface)
            .toList(),
        ['歯'],
      );
    },
  );
}

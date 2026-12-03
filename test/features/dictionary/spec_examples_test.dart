import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/data/dictionary_lookup.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/dictionary/data/mecab_segmenter.dart';
import 'package:manga_jp/features/dictionary/data/segmented_lookup.dart';
import 'package:manga_jp/features/dictionary/domain/morphological_terms.dart';
import 'package:manga_jp/features/words/domain/word_state_index.dart';
import 'package:sqlite3/sqlite3.dart';

class _FixedSegmenter extends MecabSegmenter {
  _FixedSegmenter(this.tokens);

  final List<MorphToken> tokens;

  @override
  Future<List<MorphToken>> parse(String text) async => tokens;
}

void main() {
  late Directory tmp;
  late JmdictService jmdict;
  late DictionaryLookup dictionary;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_examples_');
    final db = sqlite3.open('${tmp.path}/jmdict.sqlite');
    db.execute('''
      CREATE TABLE entries (seq INTEGER PRIMARY KEY, data_json TEXT NOT NULL);
      CREATE TABLE forms (
        text TEXT NOT NULL,
        seq INTEGER NOT NULL,
        is_kana INTEGER NOT NULL,
        priority INTEGER
      );
      CREATE TABLE sense_pos (
        seq INTEGER NOT NULL,
        pos TEXT NOT NULL,
        PRIMARY KEY (seq, pos)
      );
    ''');

    void add({
      required int seq,
      required String form,
      required int isKana,
      required String json,
      required List<String> pos,
      int? priority,
    }) {
      db.execute('INSERT INTO entries(seq, data_json) VALUES (?, ?)', [
        seq,
        json,
      ]);
      db.execute(
        'INSERT INTO forms(text, seq, is_kana, priority) VALUES (?, ?, ?, ?)',
        [form, seq, isKana, priority],
      );
      for (final tag in pos) {
        db.execute('INSERT INTO sense_pos(seq, pos) VALUES (?, ?)', [seq, tag]);
      }
    }

    add(
      seq: 1240530,
      form: 'たま',
      isKana: 1,
      priority: 90,
      pos: const ['n'],
      json:
          '{"kanji":[{"text":"玉"}],"kana":[{"text":"たま"}],'
          '"senses":[{"pos":["n"],"gloss":["ball"]}]}',
    );
    add(
      seq: 2068840,
      form: 'たま',
      isKana: 1,
      priority: null,
      pos: const ['n', 'adj-na'],
      json:
          '{"kanji":[{"text":"偶"}],"kana":[{"text":"たま"}],'
          '"senses":[{"pos":["n","adj-na"],"misc":["uk"],'
          '"gloss":["occasional"]}]}',
    );
    add(
      seq: 1241450,
      form: '琴',
      isKana: 0,
      priority: 90,
      pos: const ['n'],
      json:
          '{"kanji":[{"text":"琴"}],"kana":[{"text":"こと"}],'
          '"senses":[{"pos":["n"],"gloss":["koto"]}]}',
    );
    add(
      seq: 2229960,
      form: '琴',
      isKana: 0,
      priority: null,
      pos: const ['n'],
      json:
          '{"kanji":[{"text":"琴"}],"kana":[{"text":"きん"}],'
          '"senses":[{"pos":["n"],"gloss":["qin"]}]}',
    );
    add(
      seq: 1137720,
      form: 'ラーメン',
      isKana: 1,
      priority: 90,
      pos: const ['n'],
      json:
          '{"kanji":[{"text":"拉麺"}],"kana":[{"text":"ラーメン"}],'
          '"senses":[{"pos":["n"],"misc":["uk"],"gloss":["ramen"]}]}',
    );
    add(
      seq: 2207500,
      form: 'ラーメン',
      isKana: 1,
      priority: null,
      pos: const ['n'],
      json:
          '{"kanji":[],"kana":[{"text":"ラーメン"}],'
          '"senses":[{"pos":["n"],"gloss":["rigid frame"]}]}',
    );
    db.close();
    jmdict = JmdictService()..openFile('${tmp.path}/jmdict.sqlite');
    dictionary = DictionaryLookup(jmdict);
  });

  tearDown(() {
    jmdict.close();
    tmp.deleteSync(recursive: true);
  });

  test('kana たま opens 玉, not the usually-kana 偶', () async {
    const text = 'たま';
    final analysis = await SegmentedLookup(
      _FixedSegmenter(const [
        MorphToken(
          surface: text,
          start: 0,
          end: text.length,
          pos: '名詞',
          subtype: '一般',
          base: text,
          reading: 'タマ',
        ),
      ]),
      dictionary,
    ).analyze(text);
    final selected = analysis.at(0);
    expect(selected, isNotNull);
    expect(selected!.result!.selected.lemma, '玉');
    expect(selected.result!.entries.map((entry) => entry.lemma), ['玉', '偶']);
  });

  test('琴を弾く opens 琴 koto even when MeCab reads キン', () async {
    const text = '琴を弾く';
    final analysis = await SegmentedLookup(
      _FixedSegmenter([
        const MorphToken(
          surface: '琴',
          start: 0,
          end: 1,
          pos: '名詞',
          subtype: '一般',
          base: '琴',
          reading: 'キン',
        ),
        const MorphToken(
          surface: 'を',
          start: 1,
          end: 2,
          pos: '助詞',
          subtype: '格助詞',
          base: 'を',
        ),
        const MorphToken(
          surface: '弾く',
          start: 2,
          end: 4,
          pos: '動詞',
          subtype: '自立',
          base: '弾く',
          reading: 'ヒク',
        ),
      ]),
      dictionary,
    ).analyze(text);
    expect(
      analysis.withStates(WordStateIndex.empty).map((term) => term.surface),
      ['琴', '弾く'],
    );
    final selected = analysis.at(0);
    expect(selected!.term.surface, '琴');
    expect(selected.result!.selected.lemma, '琴');
    expect(selected.result!.selected.reading, 'こと');
    expect(selected.result!.entries.map((entry) => entry.reading), [
      'こと',
      'きん',
    ]);
  });

  test('the ー in ラーメン is not punctuation and opens 拉麺', () async {
    const text = 'ラーメン';
    final mark = text.indexOf('ー');
    expect(japaneseIndexNear(text, mark), mark);

    const half = 'ﾗｰﾒﾝ';
    final halfMark = half.indexOf('ｰ');
    expect(japaneseIndexNear(half, halfMark), halfMark);

    final analysis = await SegmentedLookup(
      _FixedSegmenter(const [
        MorphToken(
          surface: text,
          start: 0,
          end: text.length,
          pos: '名詞',
          subtype: '一般',
          base: text,
          reading: 'ラーメン',
        ),
      ]),
      dictionary,
    ).analyze(text);
    final selected = analysis.at(mark);
    expect(selected, isNotNull);
    expect(selected!.term.surface, text);
    expect(selected.result!.selected.lemma, '拉麺');
    expect(selected.result!.entries.map((entry) => entry.lemma), [
      '拉麺',
      'ラーメン',
    ]);
  });
}

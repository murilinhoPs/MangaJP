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
    tmp = Directory.systemTemp.createTempSync('koto_rank_');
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
    void add(int seq, String kanji, String json, int priority) {
      db.execute('INSERT INTO entries(seq, data_json) VALUES (?, ?)', [
        seq,
        json,
      ]);
      db.execute(
        'INSERT INTO forms(text, seq, is_kana, priority) VALUES (?, ?, 1, ?)',
        ['こと', seq, priority],
      );
      db.execute('INSERT INTO sense_pos(seq, pos) VALUES (?, ?)', [seq, 'n']);
    }

    add(
      1313580,
      '事',
      '{"kanji":[{"text":"事"}],"kana":[{"text":"こと"}],'
          '"senses":[{"pos":["n"],"misc":["uk"],"gloss":["thing"]}]}',
      90,
    );
    add(
      1241450,
      '琴',
      '{"kanji":[{"text":"琴"}],"kana":[{"text":"こと"}],'
          '"senses":[{"pos":["n"],"misc":[],"gloss":["koto"]}]}',
      90,
    );
    db.close();
    jmdict = JmdictService()..openFile('${tmp.path}/jmdict.sqlite');
    dictionary = DictionaryLookup(jmdict);
  });

  tearDown(() {
    jmdict.close();
    tmp.deleteSync(recursive: true);
  });

  test('tapping grammatical こと opens 事 and does not chip it', () async {
    const text = '行くことがある';
    const tokens = [
      MorphToken(
        surface: '行く',
        start: 0,
        end: 2,
        pos: '動詞',
        subtype: '自立',
        base: '行く',
        reading: 'イク',
      ),
      MorphToken(
        surface: 'こと',
        start: 2,
        end: 4,
        pos: '名詞',
        subtype: '非自立',
        base: 'こと',
        reading: 'コト',
      ),
      MorphToken(
        surface: 'が',
        start: 4,
        end: 5,
        pos: '助詞',
        subtype: '格助詞',
        base: 'が',
      ),
      MorphToken(
        surface: 'ある',
        start: 5,
        end: 7,
        pos: '動詞',
        subtype: '自立',
        base: 'ある',
        reading: 'アル',
      ),
    ];
    final analysis = await SegmentedLookup(
      _FixedSegmenter(tokens),
      dictionary,
    ).analyze(text);
    expect(
      analysis.withStates(WordStateIndex.empty).map((term) => term.surface),
      ['行く', 'ある'],
    );
    final selected = analysis.at(text.indexOf('こと'));
    expect(selected, isNotNull);
    expect(selected!.term.surface, 'こと');
    expect(selected.result!.selected.lemma, '事');
    expect(selected.result!.selected.usuallyKana, isTrue);
    expect(selected.result!.entries.map((entry) => entry.lemma), ['事', '琴']);
  });
}

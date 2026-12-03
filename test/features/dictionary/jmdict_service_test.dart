import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';

/// Known fixture entry: 食べる (JMdict seq 1358280), POS v1/vt.
const taberuSeq = 1358280;

void main() {
  late Directory tmp;
  late String dbPath;
  late JmdictService jmdict;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('jmdict_fixture_');
    dbPath = '${tmp.path}${Platform.pathSeparator}jmdict.sqlite';
    final result = await Process.run('python3', [
      'tools/build_jmdict_sqlite/build_jmdict_sqlite.py',
      '--input',
      'tools/build_jmdict_sqlite/testdata/jmdict_fixture.xml',
      '--kanjidic',
      'tools/build_jmdict_sqlite/testdata/kanjidic2_fixture.xml',
      '--no-download',
      '--output',
      dbPath,
    ]);
    expect(
      result.exitCode,
      0,
      reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
    );
  });

  tearDownAll(() async {
    if (tmp.existsSync()) {
      await tmp.delete(recursive: true);
    }
  });

  setUp(() {
    jmdict = JmdictService()..openFile(dbPath);
  });

  tearDown(() {
    jmdict.close();
  });

  test('entryFromDataJson reads uk, kanji, readings and sense pos', () {
    const dataJson =
        '{"kanji":[{"text":"事"}],"kana":[{"text":"こと"}],'
        '"senses":[{"pos":["n"],"misc":["uk"],"gloss":["thing"]}]}';
    final entry = JmdictService.entryFromDataJson(
      seq: 1313580,
      dataJson: dataJson,
      priority: 90,
    );
    expect(entry.lemma, '事');
    expect(entry.kanjiForms, ['事']);
    expect(entry.readings, ['こと']);
    expect(entry.sensePos, ['n']);
    expect(entry.usuallyKana, isTrue);
    expect(entry.glosses, ['thing']);
  });

  test('opens fixture with PRD tables and 食べる sense_pos', () {
    expect(
      jmdict.tableNames(),
      containsAll(<String>['entries', 'forms', 'sense_pos']),
    );
    expect(jmdict.posForSeq(taberuSeq), containsAll(<String>['v1', 'vt']));
  });

  test('entryBySeq copies gloss from fixture data_json', () {
    final entry = jmdict.entryBySeq(taberuSeq);
    expect(entry, isNotNull);
    expect(entry!.seq, taberuSeq);
    expect(entry.lemma, '食べる');
    expect(entry.glosses, contains('to eat'));
    expect(entry.glossText, contains('to live on (e.g. a salary)'));

    final rows = jmdict.database.select(
      'SELECT data_json FROM entries WHERE seq = ?',
      [taberuSeq],
    );
    expect(rows, hasLength(1));
    final dataJson = rows.single['data_json'] as String;
    for (final gloss in entry.glosses) {
      expect(dataJson, contains(gloss));
    }
    expect(jmdict.entryBySeq(0), isNull);
  });

  test('kanjiByCharacter copies on/kun/meanings/strokes from the fixture', () {
    expect(jmdict.tableNames(), contains('kanji'));
    final entry = jmdict.kanjiByCharacter('食');
    expect(entry, isNotNull);
    expect(entry!.character, '食');
    expect(entry.onReadings, ['ショク', 'ジキ']);
    expect(entry.kunReadings, contains('た.べる'));
    expect(entry.meanings, ['eat', 'food']);
    expect(entry.strokeCount, 9);
    expect(entry.freq, 328);
    expect(jmdict.kanjiByCharacter('食\u{E0100}'), isNotNull);
    expect(jmdict.kanjiByCharacter('食\u{E0100}')!.character, '食');
    expect(jmdict.kanjiByCharacter('猫'), isNull);

    final sei = jmdict.kanjiByCharacter('生');
    expect(sei, isNotNull);
    expect(sei!.onReadings, ['セイ', 'ショウ']);
    expect(sei.kunReadings, containsAll(<String>['い.きる', 'なま', 'は.える']));
    expect(sei.meanings, ['life', 'genuine', 'birth', 'raw', 'fresh']);
    expect(sei.strokeCount, 5);
  });
}

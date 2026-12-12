import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/data/jmnedict_service.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('exact form returns file order and skips a missing compound', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('''
      CREATE TABLE names (
        seq INTEGER PRIMARY KEY,
        types TEXT NOT NULL,
        readings TEXT NOT NULL
      );
      CREATE TABLE name_forms (
        text TEXT NOT NULL,
        seq INTEGER NOT NULL
      );
    ''');
    db.execute('INSERT INTO names(seq, types, readings) VALUES (?, ?, ?)', [
      100,
      jsonEncode(['fem']),
      jsonEncode(['ことゆき']),
    ]);
    db.execute('INSERT INTO name_forms(text, seq) VALUES (?, ?)', [
      'ことゆき',
      100,
    ]);
    db.execute('INSERT INTO names(seq, types, readings) VALUES (?, ?, ?)', [
      150,
      jsonEncode(['place']),
      jsonEncode(['ばし']),
    ]);
    db.execute('INSERT INTO name_forms(text, seq) VALUES (?, ?)', ['橋', 150]);
    db.execute('INSERT INTO names(seq, types, readings) VALUES (?, ?, ?)', [
      300,
      jsonEncode(['surname']),
      jsonEncode(['はし']),
    ]);
    db.execute('INSERT INTO name_forms(text, seq) VALUES (?, ?)', ['橋', 300]);

    db.execute('INSERT INTO name_forms(text, seq) VALUES (?, ?)', ['琴雪', 100]);
    db.execute('INSERT INTO name_forms(text, seq) VALUES (?, ?)', ['琴雪', 100]);
    db.execute('INSERT INTO name_forms(text, seq) VALUES (?, ?)', [
      'ことゆき',
      100,
    ]);

    final service = JmnedictService(db);
    final kotoyuki = service.byForm('ことゆき');
    expect(kotoyuki, hasLength(1));
    expect(kotoyuki.single.seq, -100);
    expect(kotoyuki.single.lemma, 'ことゆき');
    expect(kotoyuki.single.reading, 'ことゆき');
    expect(kotoyuki.single.isName, isTrue);
    expect(kotoyuki.single.nameTypes, ['nome']);
    expect(kotoyuki.single.kanjiForms, ['琴雪']);

    expect(service.byForm('橋').map((entry) => entry.seq), [-150, -300]);
    expect(service.byForm('橋').map((entry) => entry.nameTypes.single), [
      'lugar',
      'sobrenome',
    ]);
    expect(service.byForm('千鶴屋'), isEmpty);
    expect(service.typesForSeq(100), ['nome']);
    expect(service.typesForSeq(999), isEmpty);
  });
}

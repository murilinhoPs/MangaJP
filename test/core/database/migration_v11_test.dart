import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/database/app_database.dart';

import '../../drift/schema.dart';
import '../../drift/schema_v10.dart' as v10;

void main() {
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('schema dump v10 upgrades to v11 and adds context_sentence', () async {
    final connection = await verifier.startAt(10);
    final db = AppDatabase(connection);
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 11);
    expect(await db.appMetaDao.getValue('schema_version'), '11');

    final words = await db.customSelect('PRAGMA table_info(words)').get();
    final column = words.singleWhere(
      (row) => row.read<String>('name') == 'context_sentence',
    );
    expect(column.read<int>('notnull'), 0);
  });

  test('v10 words survive v11 with context_sentence null', () async {
    final schema = await verifier.schemaAt(10);
    addTearDown(schema.rawDatabase.dispose);
    final old = v10.DatabaseAtV10(schema.newConnection());
    await old.customStatement(
      'INSERT INTO words (id, seq, lemma, reading, lemma_key, created_at) '
      "VALUES ('word-old', 1, '猫', 'ねこ', '猫', 0)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 11);

    final word = await db.wordsDao.wordById('word-old');
    expect(word, isNotNull);
    expect(word!.lemma, '猫');
    expect(word.contextSentence, isNull);
  });
}

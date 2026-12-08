import 'dart:convert';

import 'package:manga_jp/features/dictionary/data/kanjivg_service.dart';
import 'package:sqlite3/sqlite3.dart';

/// Invented test strokes in the KanjiVG 109×109 box (not KanjiVG data).
const fixtureStrokes = <String, List<String>>{
  '先': [
    'M30,20c0,8-4,16-10,24',
    'M35,32c10,0,25-2,40-3',
    'M54,12c0,10,0,25,0,38',
    'M15,53c25,0,50-2,80-4',
    'M45,56c0,15-10,30-25,40',
    'M60,54c0,10,0,20,0,30s5,10,30,0',
  ],
  '食': [
    'M54,10c-10,15-25,25-40,32',
    'M54,10c10,15,25,25,40,32',
    'M35,45c10,0,30,0,40,0',
  ],
};

/// In-memory `kanjivg.sqlite` with [rows] (defaults to [fixtureStrokes]).
KanjivgService kanjivgFixtureService([
  Map<String, List<String>> rows = fixtureStrokes,
]) {
  final db = sqlite3.openInMemory()
    ..execute(
      'CREATE TABLE strokes (character TEXT PRIMARY KEY NOT NULL, '
      'paths_json TEXT NOT NULL)',
    );
  for (final entry in rows.entries) {
    db.execute('INSERT INTO strokes VALUES (?, ?)', [
      entry.key,
      jsonEncode(entry.value),
    ]);
  }
  return KanjivgService(db);
}

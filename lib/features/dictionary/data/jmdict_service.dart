import 'dart:convert';

import 'package:sqlite3/common.dart';

import '../../../core/utils/graphemes.dart';
import '../domain/dict_entry.dart';
import '../domain/kanji_entry.dart';
import 'jmdict_open.dart';

/// One `forms` row joined to `entries.data_json`.
class FormHit {
  const FormHit({
    required this.text,
    required this.seq,
    required this.isKana,
    required this.priority,
    required this.dataJson,
  });

  final String text;
  final int seq;
  final bool isKana;
  final int? priority;
  final String dataJson;
}

/// Read-only JMdict (`jmdict.sqlite`, PRD §9.2).
///
/// Bake the DB with `tools/build_jmdict_sqlite`. Native copies the Flutter
/// asset to a filesystem path; web loads sqlite3.wasm and opens the bytes
/// in memory (`openJmdictFromAsset`).
class JmdictService {
  JmdictService();

  CommonDatabase? _db;

  /// Flutter asset path listed in `pubspec.yaml`.
  static const assetPath = 'assets/dict/jmdict.sqlite';

  bool get isOpen => _db != null;

  CommonDatabase get database {
    final db = _db;
    if (db == null) {
      throw StateError('JmdictService is not open');
    }
    return db;
  }

  /// Attaches an already-open read-only JMdict connection.
  void open(CommonDatabase db) {
    close();
    _db = db;
  }

  /// Opens [path] read-only (native / `flutter test`). Web has no filesystem
  /// sqlite path — use [open] after `openJmdictFromAsset()`.
  void openFile(String path) {
    open(openJmdictFile(path));
  }

  void close() {
    _db?.close();
    _db = null;
  }

  List<String> tableNames() {
    final rows = database.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
    );
    return [for (final row in rows) row['name'] as String];
  }

  /// POS tags for one JMdict seq (Yomitan deinflect filter input).
  List<String> posForSeq(int seq) {
    final rows = database.select(
      'SELECT pos FROM sense_pos WHERE seq = ? ORDER BY pos',
      [seq],
    );
    return [for (final row in rows) row['pos'] as String];
  }

  /// Exact surface in `forms` (kanji or kana). Used to score deinflect lemmas.
  bool hasForm(String text) {
    final rows = database.select('SELECT 1 FROM forms WHERE text = ? LIMIT 1', [
      text,
    ]);
    return rows.isNotEmpty;
  }

  /// `forms` ⨝ `entries` for exact [texts] (kanji or kana).
  List<FormHit> formHits(Iterable<String> texts) {
    final unique = <String>{...texts}.toList();
    if (unique.isEmpty) {
      return const [];
    }
    final placeholders = List.filled(unique.length, '?').join(', ');
    final rows = database.select(
      'SELECT f.text, f.seq, f.is_kana, f.priority, e.data_json '
      'FROM forms f '
      'JOIN entries e ON e.seq = f.seq '
      'WHERE f.text IN ($placeholders)',
      unique,
    );
    return [
      for (final row in rows)
        FormHit(
          text: row['text'] as String,
          seq: row['seq'] as int,
          isKana: (row['is_kana'] as int) != 0,
          priority: row['priority'] as int?,
          dataJson: row['data_json'] as String,
        ),
    ];
  }

  /// One KANJIDIC2 row by `kanji.character`. Null when the table has no line.
  ///
  /// The lookup key is stripped of IVS/VS, same as `saved_kanji.literal`.
  KanjiEntry? kanjiByCharacter(String character) {
    final key = stripVariationSelectors(character);
    if (key.isEmpty) {
      return null;
    }
    final rows = database.select(
      'SELECT character, readings_json, meanings_json, stroke_count, freq '
      'FROM kanji WHERE character = ?',
      [key],
    );
    if (rows.isEmpty) {
      return null;
    }
    final row = rows.single;
    return KanjiEntry.fromRow(
      character: row['character'] as String,
      readingsJson: row['readings_json'] as String?,
      meaningsJson: row['meanings_json'] as String?,
      strokeCount: row['stroke_count'] as int?,
      freq: row['freq'] as int?,
    );
  }

  /// KANJIDIC2 rows for [characters], keyed by `kanji.character`.
  Map<String, KanjiEntry> kanjiByCharacters(Iterable<String> characters) {
    final unique = <String>{
      for (final character in characters) stripVariationSelectors(character),
    }.where((key) => key.isNotEmpty).toList();
    if (unique.isEmpty) {
      return const {};
    }
    final placeholders = List.filled(unique.length, '?').join(', ');
    final rows = database.select(
      'SELECT character, readings_json, meanings_json, stroke_count, freq '
      'FROM kanji WHERE character IN ($placeholders)',
      unique,
    );
    return {
      for (final row in rows)
        row['character'] as String: KanjiEntry.fromRow(
          character: row['character'] as String,
          readingsJson: row['readings_json'] as String?,
          meaningsJson: row['meanings_json'] as String?,
          strokeCount: row['stroke_count'] as int?,
          freq: row['freq'] as int?,
        ),
    };
  }

  /// One `entries` row by JMdict seq. Gloss comes from `data_json`, never invented.
  DictEntry? entryBySeq(int seq) {
    final rows = database.select(
      'SELECT data_json FROM entries WHERE seq = ?',
      [seq],
    );
    if (rows.isEmpty) {
      return null;
    }
    return entryFromDataJson(
      seq: seq,
      dataJson: rows.single['data_json'] as String,
    );
  }

  /// Parse glosses / lemma / reading from one `entries.data_json` blob.
  static DictEntry entryFromDataJson({
    required int seq,
    required String dataJson,
    int? priority,
  }) {
    final data = jsonDecode(dataJson) as Map<String, dynamic>;
    final senses = data['senses'];
    final kanji = _formTexts(data['kanji']);
    final kana = _formTexts(data['kana']);
    final lemma = kanji.isNotEmpty ? kanji.first : kana.first;
    final reading = kana.isNotEmpty ? kana.first : lemma;
    return DictEntry(
      seq: seq,
      lemma: lemma,
      reading: reading,
      glosses: _glosses(senses),
      priority: priority,
      kanjiForms: kanji,
      readings: kana,
      sensePos: _senseTags(senses, 'pos'),
      usuallyKana: _senseHas(senses, 'misc', 'uk'),
    );
  }

  static List<String> _formTexts(Object? raw) {
    if (raw is! List) {
      return const [];
    }
    return [
      for (final item in raw)
        if (item is Map && item['text'] is String) item['text'] as String,
    ];
  }

  static List<String> _senseTags(Object? raw, String key) {
    if (raw is! List) return const [];
    final tags = <String>{};
    for (final sense in raw) {
      if (sense is! Map) continue;
      final values = sense[key];
      if (values is! List) continue;
      for (final value in values) {
        if (value is String && value.isNotEmpty) tags.add(value);
      }
    }
    final list = tags.toList()..sort();
    return list;
  }

  static bool _senseHas(Object? raw, String key, String tag) {
    if (raw is! List) return false;
    for (final sense in raw) {
      if (sense is! Map) continue;
      final values = sense[key];
      if (values is List && values.contains(tag)) return true;
    }
    return false;
  }

  static List<String> _glosses(Object? raw) {
    if (raw is! List) {
      return const [];
    }
    return [
      for (final sense in raw)
        if (sense is Map && sense['gloss'] is List)
          for (final gloss in sense['gloss'] as List)
            if (gloss is String && gloss.isNotEmpty) gloss,
    ];
  }
}

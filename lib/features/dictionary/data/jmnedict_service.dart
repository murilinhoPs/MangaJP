import 'dart:convert';

import 'package:sqlite3/common.dart';

import '../domain/dict_entry.dart';
import '../domain/name_labels.dart';
import '../domain/name_word.dart';

/// Read-only JMnedict (`jmnedict.sqlite`).
///
/// Bake with `tools/build_jmnedict_sqlite`. The file is EDRDG data,
/// CC BY-SA 4.0, shipped as its own asset. A missing file is not an error:
/// lookup keeps going with JMdict only.
class JmnedictService {
  JmnedictService(this._db);

  static const assetPath = 'assets/dict/jmnedict.sqlite';
  static const fileName = 'jmnedict.sqlite';

  final CommonDatabase _db;

  /// Exact form, in file order (`seq` ascending). [surface] is the writing
  /// the user saw or typed; it is stored as the headword, not a kanji guess.
  List<DictEntry> byForm(String surface) {
    final text = surface.trim();
    if (text.isEmpty) return const [];
    final rows = _db.select(
      '''
      SELECT DISTINCT n.seq, n.types, n.readings
      FROM name_forms f
      JOIN names n ON n.seq = f.seq
      WHERE f.text = ?
      ORDER BY n.seq
      ''',
      [text],
    );
    if (rows.isEmpty) return const [];
    final forms = <int, List<String>>{};
    final placeholders = List.filled(rows.length, '?').join(',');
    final writings = _db.select(
      'SELECT seq, text FROM name_forms WHERE seq IN ($placeholders) ORDER BY rowid',
      [for (final row in rows) row['seq']],
    );
    for (final row in writings) {
      final values = forms.putIfAbsent(row['seq'] as int, () => []);
      final writing = row['text'] as String;
      if (!values.contains(writing)) values.add(writing);
    }
    return [for (final row in rows) _entry(row, text, forms[row['seq']] ?? [])];
  }

  /// Portuguese type labels for one dictionary seq, or empty when it is gone.
  List<String> typesForSeq(int jmnedictSeq) {
    final rows = _db.select('SELECT types FROM names WHERE seq = ?', [
      jmnedictSeq,
    ]);
    if (rows.isEmpty) return const [];
    return nameTypeLabels(_decode(rows.single['types']));
  }

  void close() => _db.close();

  DictEntry _entry(Row row, String surface, List<String> forms) {
    final seq = row['seq'] as int;
    final readings = _decode(row['readings']);
    final reading = readings.isEmpty ? surface : readings.first;
    return DictEntry(
      seq: NameWords.storedSeq(seq),
      lemma: surface,
      reading: reading,
      readings: readings.isEmpty ? [reading] : readings,
      kanjiForms: [
        for (final form in forms)
          if (!readings.contains(form)) form,
      ],
      glosses: const [],
      isName: true,
      nameTypes: nameTypeLabels(_decode(row['types'])),
    );
  }

  List<String> _decode(Object? raw) {
    if (raw is! String || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [for (final item in decoded) item.toString()];
  }
}

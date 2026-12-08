import 'dart:convert';

import 'package:sqlite3/common.dart';

import '../../../core/utils/graphemes.dart';
import '../domain/kanji_strokes.dart';

/// Read-only stroke-order data (`kanjivg.sqlite`, ADR-0007).
///
/// Bake with `tools/build_kanjivg_sqlite`. The data is KanjiVG
/// (© Ulrich Apel, CC BY-SA 3.0), shipped as a separate asset.
class KanjivgService {
  KanjivgService(this._db);

  /// Flutter asset path listed in `pubspec.yaml` (`assets/dict/`).
  static const assetPath = 'assets/dict/kanjivg.sqlite';
  static const fileName = 'kanjivg.sqlite';

  final CommonDatabase _db;
  final _cache = <String, KanjiStrokes?>{};

  /// Strokes for [character], or `null` when KanjiVG has no data for it.
  KanjiStrokes? strokesFor(String character) {
    final key = stripVariationSelectors(character);
    if (key.isEmpty) {
      return null;
    }
    return _cache.putIfAbsent(key, () {
      final rows = _db.select(
        'SELECT paths_json FROM strokes WHERE character = ?',
        [key],
      );
      if (rows.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(rows.single['paths_json'] as String);
      final paths = [for (final path in decoded as List) path as String]
          .where((path) => path.isNotEmpty)
          .toList();
      if (paths.isEmpty) {
        return null;
      }
      return KanjiStrokes(literal: key, paths: paths);
    });
  }

  void close() => _db.close();
}

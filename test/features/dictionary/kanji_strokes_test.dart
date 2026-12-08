import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/data/kanjivg_service.dart';
import 'package:manga_jp/features/dictionary/domain/kanji_strokes.dart';
import 'package:manga_jp/features/dictionary/domain/svg_path_parser.dart';
import 'package:sqlite3/sqlite3.dart';

import 'kanjivg_fixture.dart';

void main() {
  group('StrokeFrame', () {
    test('starts drawing stroke 1 of n', () {
      final frame = StrokeFrame.at(0, 6);
      expect(frame.current, 0);
      expect(frame.done, 0);
      expect(frame.fraction, 0);
      expect(frame.counter(6), 1);
    });

    test('each slot draws, then pauses fully drawn', () {
      final drawing = StrokeFrame.at((2 + 0.5 * StrokeFrame.drawShare) / 6, 6);
      expect(drawing.current, 2);
      expect(drawing.done, 2);
      expect(drawing.fraction, closeTo(0.5, 1e-9));
      expect(drawing.counter(6), 3);

      final pausing = StrokeFrame.at((2 + 0.9) / 6, 6);
      expect(pausing.current, 2);
      expect(pausing.fraction, 1);
    });

    test('progress 1 is the complete kanji with no highlight', () {
      final frame = StrokeFrame.at(1, 6);
      expect(frame.current, isNull);
      expect(frame.done, 6);
      expect(frame.counter(6), 6);
    });

    test('steps land on a fully drawn, highlighted stroke', () {
      for (var step = 1; step <= 6; step++) {
        final frame = StrokeFrame.at(StrokeFrame.progressForStep(step, 6), 6);
        expect(frame.current, step - 1);
        expect(frame.fraction, closeTo(1, 1e-9));
        expect(frame.counter(6), step);
      }
    });

    test('timing is ~0.6 s per stroke plus 0.2 s pause', () {
      expect(StrokeFrame.totalDuration(6), const Duration(milliseconds: 4800));
    });
  });

  group('KanjivgService', () {
    test('returns strokes in stored order', () {
      final service = kanjivgFixtureService();
      addTearDown(service.close);
      final strokes = service.strokesFor('先')!;
      expect(strokes.count, 6);
      expect(strokes.paths.first, fixtureStrokes['先']!.first);
      expect(strokes.paths.last, fixtureStrokes['先']!.last);
    });

    test('strips variation selectors before lookup', () {
      final service = kanjivgFixtureService();
      addTearDown(service.close);
      expect(service.strokesFor('先\u{E0100}')?.count, 6);
    });

    test('missing character or empty data is null', () {
      final service = kanjivgFixtureService({
        '先': fixtureStrokes['先']!,
        '空': const [],
      });
      addTearDown(service.close);
      expect(service.strokesFor('猫'), isNull);
      expect(service.strokesFor('空'), isNull);
      expect(service.strokesFor(''), isNull);
    });

    // Real data check, like the MeCab one: runs only where the baked asset
    // exists (`tools/build_kanjivg_sqlite`). CI uses the fixture above.
    final asset = File('assets/dict/kanjivg.sqlite');
    test('baked KanjiVG has 先 with 6 strokes', () {
      final service = KanjivgService(
        sqlite3.open(asset.path, mode: OpenMode.readOnly),
      );
      addTearDown(service.close);
      final strokes = service.strokesFor('先')!;
      expect(strokes.count, 6);
      // Stroke 1 of 先 is the short left-falling stroke in the top half.
      final first = parseSvgPathData(strokes.paths.first).getBounds();
      expect(first.top, lessThan(KanjiStrokes.viewBox / 2));
      expect(first.center.dx, lessThan(KanjiStrokes.viewBox / 2));
    }, skip: asset.existsSync() ? false : 'kanjivg.sqlite not baked');
  });
}

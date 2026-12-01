import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:manga_jp/features/dictionary/data/mecab_segmenter.dart';
import 'package:manga_jp/features/dictionary/domain/morphological_terms.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native MeCab segments terms with IPADIC', (tester) async {
    final segmenter = MecabSegmenter();
    addTearDown(segmenter.dispose);
    final done = Completer<void>();
    segmenter.addListener(() {
      if (segmenter.status != SegmenterStatus.pending && !done.isCompleted) {
        done.complete();
      }
    });
    await tester.runAsync(() async {
      await segmenter.initialize();
      await done.future.timeout(const Duration(seconds: 30));
      expect(segmenter.status, SegmenterStatus.ready);
      const text = '狐に噛まれたんだ';
      final raw = await segmenter.parse(text);
      final terms = buildMorphTerms(text, raw);
      expect(terms.map((term) => term.surface), ['狐', '噛まれた']);
      expect(termAt(terms, raw, text.indexOf('ん'))?.lookup, '噛む');
      final names = await segmenter.parse('ぼ、ぼくは、ことゆきっていいます！');
      final grouped = buildMorphTerms('ぼ、ぼくは、ことゆきっていいます！', names);
      expect(grouped.map((term) => term.surface), contains('ことゆき'));
      expect(grouped.last.lookup, 'いう');
      const sample =
          'ぼ、ぼくは、ことゆきっていいます！狐に噛まれたんだ。食べてる猫を見てください。勉強している。今日は天気がいいですね。';
      await segmenter.parse(sample);
      final samples = <int>[];
      for (var i = 0; i < 100; i++) {
        final timer = Stopwatch()..start();
        await segmenter.parse(sample);
        samples.add(timer.elapsedMicroseconds);
      }
      samples.sort();
      // Output helps compare native performance on each platform and device.
      // ignore: avoid_print
      print(
        'MeCab parse p95: ${samples[94]} µs (${sample.length} UTF-16 units)',
      );
    });
  });
}

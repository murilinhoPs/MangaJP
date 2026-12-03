import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/data/dictionary_lookup.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/dictionary/data/mecab_segmenter.dart';
import 'package:manga_jp/features/dictionary/data/segmented_lookup.dart';
import 'package:manga_jp/features/words/domain/word_state_index.dart';

/// The full JMdict and the IPADIC archive are gitignored. CI fetches IPADIC
/// but not the dictionary, so this test skips there.
final _dict = File('assets/dict/jmdict.sqlite');
final _ipadic = File('assets/dict/ipadic.zip');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'real JMdict and MeCab match the spec examples',
    () async {
      final support = await Directory.systemTemp.createTemp('mecab-real-');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => support.path);
      addTearDown(() async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        await support.delete(recursive: true);
      });

      final segmenter = MecabSegmenter();
      addTearDown(segmenter.dispose);
      final ready = Completer<void>();
      segmenter.addListener(() {
        if (segmenter.status != SegmenterStatus.pending && !ready.isCompleted) {
          ready.complete();
        }
      });
      await segmenter.initialize();
      await ready.future.timeout(const Duration(seconds: 30));
      expect(segmenter.status, SegmenterStatus.ready);

      final jmdict = JmdictService()..openFile(_dict.path);
      addTearDown(jmdict.close);
      final lookup = SegmentedLookup(segmenter, DictionaryLookup(jmdict));

      final tama = await lookup.analyze('たま');
      final tamaHit = tama.at(0);
      expect(tamaHit, isNotNull);
      expect(tamaHit!.result, isNotNull, reason: 'MeCab did not cover たま');
      expect(tamaHit.result!.selected.lemma, '玉');
      expect(
        tamaHit.result!.entries.map((entry) => entry.lemma),
        contains('偶'),
      );

      const koto = '琴を弾く';
      final played = await lookup.analyze(koto);
      expect(
        played.withStates(WordStateIndex.empty).map((term) => term.surface),
        isNot(contains('を')),
      );
      final kotoHit = played.at(0);
      expect(kotoHit, isNotNull);
      expect(kotoHit!.term.surface, '琴');
      expect(kotoHit.term.reading, 'キン');
      expect(kotoHit.result!.selected.lemma, '琴');
      expect(kotoHit.result!.selected.reading, 'こと');

      const ramen = 'ラーメン';
      final mark = ramen.indexOf('ー');
      expect(japaneseIndexNear(ramen, mark), mark);
      const half = 'ﾗｰﾒﾝ';
      expect(japaneseIndexNear(half, half.indexOf('ｰ')), half.indexOf('ｰ'));
      final ramenHit = (await lookup.analyze(ramen)).at(mark);
      expect(ramenHit, isNotNull);
      expect(ramenHit!.term.surface, ramen);
      expect(ramenHit.result!.selected.lemma, '拉麺');
    },
    skip: _dict.existsSync() && _ipadic.existsSync()
        ? false
        : 'needs assets/dict/jmdict.sqlite and assets/dict/ipadic.zip',
  );
}

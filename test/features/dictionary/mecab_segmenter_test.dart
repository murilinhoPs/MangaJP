import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/data/mecab_segmenter.dart';
import 'package:manga_jp/features/dictionary/data/dictionary_lookup.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/dictionary/data/segmented_lookup.dart';
import 'package:manga_jp/features/dictionary/domain/morphological_terms.dart';
import 'package:manga_jp/features/words/domain/word_state.dart';
import 'package:manga_jp/features/words/domain/word_state_index.dart';

import 'bake_jmdict_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('IPADIC parses a sentence off the UI isolate', () async {
    final support = await Directory.systemTemp.createTemp('mecab-test-');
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
    final cached = MecabSegmenter();
    addTearDown(cached.dispose);
    final cachedReady = Completer<void>();
    cached.addListener(() {
      if (cached.status != SegmenterStatus.pending &&
          !cachedReady.isCompleted) {
        cachedReady.complete();
      }
    });
    await cached.initialize(
      loadAsset: () async => throw StateError('must not read ZIP'),
    );
    await cachedReady.future.timeout(const Duration(seconds: 30));
    expect(cached.status, SegmenterStatus.ready);
    expect(await cached.parse('猫'), isNotEmpty);

    const source = 'ぼ、ぼくは、ことゆきっていいます！';
    final raw = await segmenter.parse(source);
    final terms = buildMorphTerms(source, raw);
    expect(terms.map((t) => t.surface), contains('ことゆき'));
    expect(terms.map((t) => t.surface), contains('いいます'));
    for (final example in <String, String>{
      '食べてる': '食べる',
      '行っちゃう': '行く',
      'しなきゃ': 'する',
      '見てください': '見る',
      '勉強している': '勉強',
    }.entries) {
      final parsed = await segmenter.parse(example.key);
      final grouped = buildMorphTerms(example.key, parsed);
      expect(grouped, hasLength(1), reason: example.key);
      expect(grouped.single.surface, example.key);
      expect(grouped.single.lookup, example.value);
    }
    final fixture = await bakeJmdictFixture(support);
    final dict = JmdictService()..openFile(fixture);
    addTearDown(dict.close);
    final cache = SegmentedLookup(segmenter, DictionaryLookup(dict));
    final first = await cache.analyze('猫を食べてる');
    final second = await cache.analyze('猫を食べてる');
    expect(identical(first, second), isTrue);
    expect(identical(first, await cache.analyze('猫を食べた')), isFalse);
    expect(first.at('猫を食べてる'.indexOf('て'))?.result?.selected.lemma, '食べる');
    expect(
      first.withStates(WordStateIndex.empty).last.state,
      WordState.unknown,
    );
    expect(
      first
          .withStates(
            const WordStateIndex(
              bySeq: {1358280: WordState.learning},
              byLemma: {},
            ),
          )
          .last
          .state,
      WordState.learning,
    );
  }, skip: !File('assets/dict/ipadic.zip').existsSync());
}

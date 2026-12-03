import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'jmdict_provider.dart';
import 'mecab_segmenter.dart';
import 'segmented_lookup.dart';

final mecabSegmenterProvider = ChangeNotifierProvider<MecabSegmenter>((ref) {
  final segmenter = MecabSegmenter();
  segmenter.initialize();
  return segmenter;
});

final segmentedLookupProvider = FutureProvider<SegmentedLookup>((ref) async {
  final segmenter = ref.read(mecabSegmenterProvider);
  final lookup = await ref.watch(dictionaryLookupProvider.future);
  return SegmentedLookup(segmenter, lookup);
});

final segmentedAnalysisProvider = FutureProvider.autoDispose
    .family<SegmentedAnalysis?, String>((ref, text) async {
      final segmenter = ref.watch(mecabSegmenterProvider);
      if (segmenter.status != SegmenterStatus.ready) return null;
      final lookup = await ref.watch(segmentedLookupProvider.future);
      try {
        return await lookup.analyze(text);
      } catch (_) {
        return null;
      }
    });

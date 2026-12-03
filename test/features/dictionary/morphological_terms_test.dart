import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/domain/morphological_terms.dart';

List<MorphToken> tokens(String text, List<List<String>> rows) {
  var cursor = 0;
  return [
    for (final row in rows)
      () {
        final start = text.indexOf(row[0], cursor);
        if (start < 0) throw StateError('Missing token ${row[0]}');
        cursor = start + row[0].length;
        return MorphToken(
          surface: row[0],
          start: start,
          end: cursor,
          pos: row[1],
          subtype: row[2],
          base: row[3],
        );
      }(),
  ];
}

void main() {
  test('merges a name before the name marker without consuming it', () {
    const text = 'ぼ、ぼくは、ことゆきっていいます！';
    final raw = tokens(text, [
      ['ぼ', '名詞', '一般', 'ぼ'],
      ['、', '記号', '読点', '、'],
      ['ぼく', '名詞', '代名詞', 'ぼく'],
      ['は', '助詞', '係助詞', 'は'],
      ['、', '記号', '読点', '、'],
      ['こと', '名詞', '非自立', 'こと'],
      ['ゆき', '名詞', '一般', 'ゆき'],
      ['って', '助詞', '格助詞', 'って'],
      ['いい', '動詞', '自立', 'いう'],
      ['ます', '助動詞', '*', 'ます'],
      ['！', '記号', '一般', '！'],
    ]);
    final terms = buildMorphTerms(text, raw);
    expect(terms.map((e) => e.surface), ['ぼ', 'ぼく', 'ことゆき', 'いいます']);
    expect(terms.last.lookup, 'いう');
    final name = terms.firstWhere((term) => term.surface == 'ことゆき');
    expect(name.mergedName, isTrue);
    expect(name.applyReading, isFalse);
    expect(terms.last.applyReading, isFalse);
    expect(termAt(terms, raw, text.indexOf('ます'))?.surface, 'いいます');
    expect(termAt(terms, raw, text.indexOf('って'))?.surface, 'ことゆき');
  });

  test('composes predicates and resolves grammatical suffix taps', () {
    const text = '狐に噛まれたんだ';
    final raw = tokens(text, [
      ['狐', '名詞', '一般', '狐'],
      ['に', '助詞', '格助詞', 'に'],
      ['噛ま', '動詞', '自立', '噛む'],
      ['れ', '動詞', '接尾', 'れる'],
      ['た', '助動詞', '*', 'た'],
      ['ん', '名詞', '非自立', 'ん'],
      ['だ', '助動詞', '*', 'だ'],
    ]);
    final terms = buildMorphTerms(text, raw);
    expect(terms.map((e) => e.surface), ['狐', '噛まれた']);
    expect(terms.last.lookup, '噛む');
    expect(termAt(terms, raw, text.indexOf('ん'))?.lookup, '噛む');
    expect(termAt(terms, raw, text.indexOf('だ'))?.lookup, '噛む');
  });

  test(
    'sahen compounds retain noun lookup and particle does not join names',
    () {
      const text = '勉強している猫と犬';
      final raw = tokens(text, [
        ['勉強', '名詞', 'サ変接続', '勉強'],
        ['し', '動詞', '自立', 'する'],
        ['て', '助詞', '接続助詞', 'て'],
        ['いる', '動詞', '非自立', 'いる'],
        ['猫', '名詞', '一般', '猫'],
        ['と', '助詞', '並立助詞', 'と'],
        ['犬', '名詞', '一般', '犬'],
      ]);
      final terms = buildMorphTerms(text, raw);
      expect(terms.map((e) => e.surface), ['勉強している', '猫', '犬']);
      expect(terms.first.lookup, '勉強');
      expect(terms.first.compound, isTrue);
      expect(terms.first.applyReading, isFalse);
      expect(terms[1].applyReading, isTrue);
      expect(termAt(terms, raw, text.indexOf('いる'))?.lookup, '勉強');
    },
  );

  test('bound こと is a tap and not a chip', () {
    const text = '行くことがある';
    final raw = tokens(text, [
      ['行く', '動詞', '自立', '行く'],
      ['こと', '名詞', '非自立', 'こと'],
      ['が', '助詞', '格助詞', 'が'],
      ['ある', '動詞', '自立', 'ある'],
    ]);
    final terms = buildMorphTerms(text, raw);
    expect(terms.map((term) => term.surface), ['行く', 'ある']);
    final taps = tapTerms(text, raw, terms);
    expect(taps.map((term) => term.surface), ['こと']);
    expect(taps.single.applyReading, isTrue);
    expect(termAt(terms, raw, text.indexOf('こと')), isNull);
    expect(taps.single.subtype, '非自立');
  });

  test('keeps the na-adjective stem subtype on the term', () {
    const text = '大切な日';
    final raw = tokens(text, [
      ['大切', '名詞', '形容動詞語幹', '大切'],
      ['な', '助動詞', '*', 'だ'],
      ['日', '名詞', '一般', '日'],
    ]);
    final terms = buildMorphTerms(text, raw);
    expect(terms.map((term) => term.surface), ['大切', '日']);
    expect(terms.first.subtype, '形容動詞語幹');
    expect(terms.last.subtype, '一般');
  });
}

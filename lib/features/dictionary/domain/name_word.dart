/// Saved JMnedict row. `words.id` is `name:<seq>` and `words.seq` is `-<seq>`,
/// so it never collides with a JMdict seq (positive) or a custom seq.
abstract final class NameWords {
  static const prefix = 'name:';
  static const label = 'nome próprio';
  static const searching = 'Procurando nomes…';

  static String idFor(int jmnedictSeq) => '$prefix$jmnedictSeq';

  static bool isId(String wordId) => wordId.startsWith(prefix);

  /// Negative seq stored on `words`. [jmnedictSeq] is the dictionary id.
  static int storedSeq(int jmnedictSeq) => -jmnedictSeq.abs();
}

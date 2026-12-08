/// Phrase shown on the Caderno detail and the card back.
///
/// Live balloon text wins. Otherwise the sentence kept when the page was
/// deleted (#133). Empty and whitespace-only values are absent.
String? wordSentence({String? cropText, String? stored}) {
  final live = cropText?.trim();
  if (live != null && live.isNotEmpty) {
    return live;
  }
  final kept = stored?.trim();
  if (kept != null && kept.isNotEmpty) {
    return kept;
  }
  return null;
}

/// JMnedict `name_type` entity name → the label the ficha shows.
String nameTypeLabel(String raw) {
  return switch (raw) {
    'surname' => 'sobrenome',
    'given' || 'masc' || 'fem' => 'nome',
    'place' => 'lugar',
    'station' => 'estação',
    'person' => 'pessoa',
    'company' || 'organization' => 'empresa',
    _ => 'outro',
  };
}

/// Labels in file order, without repeating the same Portuguese word.
List<String> nameTypeLabels(List<String> rawTypes) {
  final labels = <String>[];
  for (final raw in rawTypes) {
    final label = nameTypeLabel(raw);
    if (!labels.contains(label)) labels.add(label);
  }
  return labels;
}

/// Surname, given name, or a particular person. Places and companies are not.
bool nameTypeIsPerson(List<String> labels) {
  return labels.any(
    (label) => label == 'sobrenome' || label == 'nome' || label == 'pessoa',
  );
}

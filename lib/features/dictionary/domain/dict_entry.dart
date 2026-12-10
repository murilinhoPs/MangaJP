/// One JMdict entry (`entries.seq`) with glosses from `data_json`.
class DictEntry {
  const DictEntry({
    required this.seq,
    required this.lemma,
    required this.reading,
    required this.glosses,
    this.priority,
    this.kanjiForms = const [],
    this.readings = const [],
    this.sensePos = const [],
    this.usuallyKana = false,
    this.isName = false,
    this.nameTypes = const [],
  });

  final int seq;

  /// Headword as stored in JMdict (kanji if present, else kana).
  final String lemma;

  /// First kana reading from `data_json`, else [lemma].
  final String reading;

  /// Gloss strings copied from JMdict senses. Never invented by the app.
  final List<String> glosses;

  /// Best `forms.priority` among matching surfaces (higher = more common).
  final int? priority;

  /// Kanji headwords from `data_json`, in JMdict order.
  final List<String> kanjiForms;

  /// Kana readings from `data_json`, in JMdict order.
  final List<String> readings;

  /// Union of sense POS tags (`n`, `v1`, …).
  final List<String> sensePos;

  /// True when a sense misc tag is `uk` (usually written in kana).
  final bool usuallyKana;

  /// JMnedict row. [seq] is the negative dictionary id (`name:<abs>`).
  final bool isName;

  /// Portuguese type labels (sobrenome, nome, lugar, …).
  final List<String> nameTypes;

  bool get nameIsPerson {
    for (final label in nameTypes) {
      if (label == 'sobrenome' || label == 'nome' || label == 'pessoa') {
        return true;
      }
    }
    return false;
  }

  String get glossText {
    if (!isName) return glosses.join('; ');
    final lines = <String>['nome próprio'];
    if (nameTypes.isNotEmpty) lines.add(nameTypes.join(', '));
    if (readings.length > 1) lines.add(readings.join('、'));
    return lines.join('\n');
  }
}

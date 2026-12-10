import 'dict_entry.dart';
import 'lookup_result.dart';
import 'morphological_terms.dart';
import 'name_labels.dart';

/// Markers that make a term a name even when it is a single noun.
/// The merge of two or more nouns uses the same list in the segmenter.
const nameContextMarkers = {'さん', 'ちゃん', 'くん', '君', '様'};

/// Only these put person names ahead of places. `君` and `様` keep file order.
const personHonorifics = {'さん', 'ちゃん', 'くん'};

/// True when the term is a merged name, or the next token is a name marker.
bool indicatesName(MorphTerm term, List<MorphToken> tokens) {
  if (term.mergedName) return true;
  return _followedBy(term, tokens, nameContextMarkers);
}

/// True when the next token is さん, ちゃん, or くん.
bool personHonorificAfter(MorphTerm term, List<MorphToken> tokens) {
  return _followedBy(term, tokens, personHonorifics);
}

bool _followedBy(MorphTerm term, List<MorphToken> tokens, Set<String> markers) {
  for (final token in tokens) {
    if (token.start == term.end && markers.contains(token.surface)) {
      return true;
    }
  }
  return false;
}

/// Name context: JMdict `n-pr`, then the other JMdict entries, then names.
///
/// Relative order inside each group stays as it arrived. Without a name
/// context the caller must not call this: common-word ranking stays put.
List<DictEntry> orderNameContext(
  List<DictEntry> rankedJmdict,
  List<DictEntry> names,
) {
  final proper = <DictEntry>[];
  final rest = <DictEntry>[];
  for (final entry in rankedJmdict) {
    if (entry.isName) continue;
    if (entry.sensePos.contains('n-pr')) {
      proper.add(entry);
    } else {
      rest.add(entry);
    }
  }
  return [...proper, ...rest, ...names];
}

/// Person names first. Entries that are not people keep their file order.
List<DictEntry> placePersonNamesFirst(List<DictEntry> names) {
  final people = <DictEntry>[];
  final rest = <DictEntry>[];
  for (final entry in names) {
    if (nameTypeIsPerson(entry.nameTypes)) {
      people.add(entry);
    } else {
      rest.add(entry);
    }
  }
  return [...people, ...rest];
}

/// Joins a JMdict hit with name hits.
///
/// No name context and a JMdict hit: the JMdict list is returned unchanged.
/// No JMdict hit: the name list, or null when that is empty too.
LookupResult? withNames({
  required LookupResult? jmdict,
  required List<DictEntry> names,
  required bool nameContext,
  required String surface,
  required int start,
}) {
  if (!nameContext) {
    if (jmdict != null) return jmdict;
    if (names.isEmpty) return null;
    return LookupResult(surface: surface, entries: names, start: start);
  }
  final ordered = orderNameContext(jmdict?.entries ?? const [], names);
  if (ordered.isEmpty) return null;
  return LookupResult(
    surface: jmdict?.surface ?? surface,
    entries: ordered,
    start: jmdict?.start ?? start,
    selectedSeq: ordered.first.seq,
  );
}

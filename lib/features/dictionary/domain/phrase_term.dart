import '../../words/domain/word_state.dart';

/// One complete word/term extracted from a balloon sentence (excluding particles).
class PhraseTerm {
  const PhraseTerm({
    required this.surface,
    required this.start,
    required this.end,
    this.seq,
    this.state = WordState.unknown,
  });

  final String surface;
  final int start;
  final int end;
  final int? seq;
  final WordState state;
}

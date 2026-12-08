/// Stroke-order data for one character (KanjiVG, ADR-0007).
///
/// [paths] are SVG path `d` strings in stroke order, in the KanjiVG
/// 109×109 coordinate box.
class KanjiStrokes {
  const KanjiStrokes({required this.literal, required this.paths});

  /// Side of the KanjiVG viewBox.
  static const viewBox = 109.0;

  final String literal;
  final List<String> paths;

  int get count => paths.length;
}

/// Frame of the stroke-order animation at a given progress.
///
/// Each stroke gets one slot: [drawShare] of it draws the stroke, the rest is
/// the pause before the next one. Progress 1 shows the finished kanji.
class StrokeFrame {
  const StrokeFrame({
    required this.current,
    required this.fraction,
    required this.done,
  });

  /// Default timing from the spec: ~0.6 s per stroke + 0.2 s pause.
  static const strokeDuration = Duration(milliseconds: 600);
  static const pauseDuration = Duration(milliseconds: 200);
  static const drawShare = 0.75;

  /// Index of the highlighted stroke, or `null` when the kanji is complete.
  final int? current;

  /// How much of [current] is drawn (0–1).
  final double fraction;

  /// Strokes before [current] (or all strokes when complete).
  final int done;

  /// One-based counter value ("3 / 6").
  int counter(int total) => current == null ? total : current! + 1;

  static Duration totalDuration(int count) =>
      (strokeDuration + pauseDuration) * count;

  static StrokeFrame at(double progress, int count) {
    if (count <= 0) {
      return const StrokeFrame(current: null, fraction: 1, done: 0);
    }
    if (progress >= 1) {
      return StrokeFrame(current: null, fraction: 1, done: count);
    }
    final slot = progress.clamp(0.0, 1.0) * count;
    final index = slot.floor().clamp(0, count - 1);
    final fraction = ((slot - index) / drawShare).clamp(0.0, 1.0);
    return StrokeFrame(current: index, fraction: fraction, done: index);
  }

  /// Progress that shows stroke [oneBased] fully drawn and highlighted.
  static double progressForStep(int oneBased, int count) {
    final index = (oneBased - 1).clamp(0, count - 1);
    return (index + drawShare) / count;
  }
}

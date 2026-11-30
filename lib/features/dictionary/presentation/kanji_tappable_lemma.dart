import 'package:material_ui/material_ui.dart';

import '../../../core/utils/graphemes.dart';
import '../../../core/utils/kanji.dart';

/// Lemma text with opaque hit targets on each CJK ideograph.
class KanjiTappableLemma extends StatelessWidget {
  const KanjiTappableLemma({
    super.key,
    required this.lemma,
    required this.style,
    required this.onKanjiTap,
    required this.textKey,
    required this.kanjiKey,
    this.maxLines,
  });

  final String lemma;
  final TextStyle style;
  final ValueChanged<String>? onKanjiTap;
  final Key textKey;
  final Key Function(String, int) kanjiKey;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final tap = onKanjiTap;
    if (tap == null) {
      return Text(
        lemma,
        key: textKey,
        style: style,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: lemma, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: maxLines,
          ellipsis: maxLines == null ? null : '…',
        )..layout(maxWidth: constraints.maxWidth);
        final hits = <Widget>[];
        var offset = 0;
        var index = 0;
        for (final grapheme in lemma.characters) {
          final start = offset;
          offset += grapheme.length;
          final stripped = stripVariationSelectors(grapheme);
          if (!isSingleCjkIdeograph(stripped)) {
            continue;
          }
          final boxes = painter.getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: offset),
          );
          for (final box in boxes) {
            final rect = box.toRect();
            hits.add(
              Positioned(
                left: rect.left,
                top: rect.top,
                width: rect.width,
                height: rect.height,
                child: GestureDetector(
                  key: kanjiKey(stripped, index),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => tap(stripped),
                ),
              ),
            );
          }
          index += 1;
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Text(
              lemma,
              key: textKey,
              style: style,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
            ),
            ...hits,
          ],
        );
      },
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../data/kanjivg_provider.dart';
import '../domain/kanji_strokes.dart';
import '../domain/svg_path_parser.dart';

/// Keys for the stroke-order play button and panel (#153).
abstract final class StrokeOrderKeys {
  static const play = Key('stroke-order-play');
  static const panel = Key('stroke-order-panel');
  static const canvas = Key('stroke-order-canvas');
  static const playPause = Key('stroke-order-play-pause');
  static const previous = Key('stroke-order-previous');
  static const next = Key('stroke-order-next');
  static const replay = Key('stroke-order-replay');
  static const counter = Key('stroke-order-counter');
}

abstract final class StrokeOrderLabels {
  static const open = 'Ver ordem dos traços';
  static const close = 'Fechar ordem dos traços';
  static const play = 'Reproduzir';
  static const pause = 'Pausar';
  static const previous = 'Anterior';
  static const next = 'Próximo';
  static const replay = 'Repetir';

  static String counter(int current, int total) => '$current / $total';
  static String counterSemantics(int current, int total) =>
      'traço $current de $total';
  static String canvas(String literal) => 'Ordem dos traços de $literal';
}

/// Size of the square stroke-order frame.
const _canvasSide = 168.0;

/// Minimum hit target for every stroke-order control.
const _target = 44.0;

/// Rendered side of each control (Material icon button: 24 + 2×12).
const _controlSide = 48.0;

/// The large kanji plus a play button. Tapping play opens a second widget
/// beside it (or below, without room) that draws the kanji stroke by stroke.
/// The large kanji itself never animates.
///
/// Without KanjiVG data for [literal] only [literalText] is shown.
class KanjiLiteralWithStrokeOrder extends ConsumerStatefulWidget {
  const KanjiLiteralWithStrokeOrder({
    super.key,
    required this.literal,
    required this.literalText,
    this.center = false,
  });

  final String literal;
  final Widget literalText;
  final bool center;

  @override
  ConsumerState<KanjiLiteralWithStrokeOrder> createState() =>
      _KanjiLiteralWithStrokeOrderState();
}

class _KanjiLiteralWithStrokeOrderState
    extends ConsumerState<KanjiLiteralWithStrokeOrder> {
  bool _open = false;

  @override
  void didUpdateWidget(KanjiLiteralWithStrokeOrder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.literal != widget.literal) {
      // Another kanji: reset and stop.
      _open = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(kanjivgServiceProvider).asData?.value;
    final strokes = service?.strokesFor(widget.literal);
    if (strokes == null) {
      return widget.literalText;
    }
    final tokens = context.tokens;
    return Wrap(
      alignment: widget.center ? WrapAlignment.center : WrapAlignment.start,
      // Top-aligned: opening the panel must not move the main kanji.
      crossAxisAlignment: WrapCrossAlignment.start,
      spacing: 16,
      runSpacing: 12,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            widget.literalText,
            const SizedBox(width: 8),
            IconButton(
              key: StrokeOrderKeys.play,
              tooltip: _open ? StrokeOrderLabels.close : StrokeOrderLabels.open,
              constraints: const BoxConstraints(
                minWidth: _target,
                minHeight: _target,
              ),
              color: _open ? tokens.coralText : tokens.text2,
              icon: Icon(
                _open ? Icons.close_rounded : Icons.play_circle_outline_rounded,
              ),
              onPressed: () => setState(() => _open = !_open),
            ),
          ],
        ),
        if (_open)
          KanjiStrokeOrderPanel(
            key: ValueKey('stroke-order-${strokes.literal}'),
            strokes: strokes,
          ),
      ],
    );
  }
}

/// Square frame that draws [strokes] one by one, with the step controls.
class KanjiStrokeOrderPanel extends StatefulWidget {
  const KanjiStrokeOrderPanel({super.key, required this.strokes});

  final KanjiStrokes strokes;

  @override
  State<KanjiStrokeOrderPanel> createState() => _KanjiStrokeOrderPanelState();
}

class _KanjiStrokeOrderPanelState extends State<KanjiStrokeOrderPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<Path> _paths;
  bool _started = false;
  bool _reduceMotion = false;

  int get _count => widget.strokes.count;

  @override
  void initState() {
    super.initState();
    _paths = [for (final d in widget.strokes.paths) parseSvgPathData(d)];
    _controller = AnimationController(
      vsync: this,
      duration: StrokeFrame.totalDuration(_count),
    );
  }

  void _onStatus(AnimationStatus _) {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _controller.stop();
    }
    if (!_started) {
      _started = true;
      if (_reduceMotion) {
        // Complete kanji, no animation; step through with Anterior / Próximo.
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
      // Listen after the first start so no rebuild is requested mid-build.
      _controller.addStatusListener(_onStatus);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (_controller.isAnimating) {
      _controller.stop();
    } else {
      _controller.forward(from: _controller.value >= 1 ? 0 : null);
    }
    setState(() {});
  }

  void _step(int delta) {
    _controller.stop();
    final frame = StrokeFrame.at(_controller.value, _count);
    final target = (frame.counter(_count) + delta).clamp(1, _count);
    _controller.value = StrokeFrame.progressForStep(target, _count);
    setState(() {});
  }

  void _replay() {
    if (_reduceMotion) {
      _controller.value = StrokeFrame.progressForStep(1, _count);
    } else {
      _controller.forward(from: 0);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final playing = _controller.isAnimating;
    return SizedBox(
      key: StrokeOrderKeys.panel,
      width: _controlSide * 4,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final frame = StrokeFrame.at(_controller.value, _count);
              final current = frame.counter(_count);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    image: true,
                    label: StrokeOrderLabels.canvas(widget.strokes.literal),
                    child: Container(
                      key: StrokeOrderKeys.canvas,
                      width: _canvasSide,
                      height: _canvasSide,
                      decoration: BoxDecoration(
                        color: tokens.surfaceLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: tokens.border),
                      ),
                      child: CustomPaint(
                        painter: KanjiStrokesPainter(
                          paths: _paths,
                          frame: frame,
                          done: tokens.text,
                          current: tokens.coral,
                          pending: tokens.text4.withValues(alpha: 0.35),
                          guide: tokens.border,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Semantics(
                    liveRegion: true,
                    label: StrokeOrderLabels.counterSemantics(current, _count),
                    child: ExcludeSemantics(
                      child: Text(
                        StrokeOrderLabels.counter(current, _count),
                        key: StrokeOrderKeys.counter,
                        style: AppTypeScale.ui13.copyWith(color: tokens.text2),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!_reduceMotion)
                _Control(
                  key: StrokeOrderKeys.playPause,
                  tooltip: playing
                      ? StrokeOrderLabels.pause
                      : StrokeOrderLabels.play,
                  icon: playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  onPressed: _togglePlay,
                ),
              _Control(
                key: StrokeOrderKeys.previous,
                tooltip: StrokeOrderLabels.previous,
                icon: Icons.skip_previous_rounded,
                onPressed: () => _step(-1),
              ),
              _Control(
                key: StrokeOrderKeys.next,
                tooltip: StrokeOrderLabels.next,
                icon: Icons.skip_next_rounded,
                onPressed: () => _step(1),
              ),
              _Control(
                key: StrokeOrderKeys.replay,
                tooltip: StrokeOrderLabels.replay,
                icon: Icons.replay_rounded,
                onPressed: _replay,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Control extends StatelessWidget {
  const _Control({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: _target, minHeight: _target),
      color: context.tokens.text,
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }
}

/// Paints KanjiVG strokes: done in [done], the current one (partly drawn)
/// in [current], the rest in [pending].
class KanjiStrokesPainter extends CustomPainter {
  KanjiStrokesPainter({
    required this.paths,
    required this.frame,
    required this.done,
    required this.current,
    required this.pending,
    required this.guide,
  });

  final List<Path> paths;
  final StrokeFrame frame;
  final Color done;
  final Color current;
  final Color pending;
  final Color guide;

  @override
  void paint(Canvas canvas, Size size) {
    final guidePaint = Paint()
      ..color = guide
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      guidePaint,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      guidePaint,
    );

    final scale = size.shortestSide / KanjiStrokes.viewBox;
    canvas.save();
    canvas.scale(scale);
    Paint stroke(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final donePaint = stroke(done);
    final pendingPaint = stroke(pending);
    for (var i = 0; i < paths.length; i++) {
      if (i < frame.done) {
        canvas.drawPath(paths[i], donePaint);
      } else {
        canvas.drawPath(paths[i], pendingPaint);
      }
    }
    final index = frame.current;
    if (index != null && index < paths.length && frame.fraction > 0) {
      final currentPaint = stroke(current);
      for (final metric in paths[index].computeMetrics()) {
        canvas.drawPath(
          metric.extractPath(0, metric.length * frame.fraction),
          currentPaint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(KanjiStrokesPainter old) =>
      old.frame.current != frame.current ||
      old.frame.fraction != frame.fraction ||
      old.frame.done != frame.done ||
      old.paths != paths ||
      old.done != done ||
      old.current != current ||
      old.pending != pending;
}

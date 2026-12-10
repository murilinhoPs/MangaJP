import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/opaque_cupertino_page.dart';
import '../../../core/shell/kbd_chip.dart';
import '../../../core/shell/shell_dialog.dart';
import '../../../core/shell/shell_layout.dart';
import '../../../core/shell/shell_nav.dart';
import '../../../core/shell/shell_registry.dart';
import '../../../core/shell/task_dock.dart';
import '../../../core/theme/app_theme.dart';
import '../../home/presentation/home_controller.dart';
import '../../dictionary/data/jmdict_provider.dart';
import '../domain/review_labels.dart';
import '../domain/review_rating.dart';
import 'review_controller.dart';
import 'review_exit_guard.dart';

/// Keys for `/review` (front, reveal, ratings, empty / done).
abstract final class ReviewKeys {
  static const empty = Key('review-empty');
  static const done = Key('review-done');
  static const requeued = Key('review-requeued');
  static const reload = Key('review-reload');
  static const leaveDialog = Key('review-leave-dialog');
  static const leaveCancel = Key('review-leave-cancel');
  static const leaveConfirm = Key('review-leave-confirm');
  static const card = Key('review-card');
  static const remaining = Key('review-remaining');
  static const lemma = Key('review-lemma');
  static const reading = Key('review-reading');
  static const gloss = Key('review-gloss');
  static const note = Key('review-note');
  static const contextSentence = Key('review-context-sentence');
  static const reveal = Key('review-reveal');

  static Key rating(ReviewRating rating) => Key('review-${rating.name}');

  static Key interval(ReviewRating rating) =>
      Key('review-${rating.name}-interval');
}

ReviewExitGuard _reviewExitGuard(BuildContext context) {
  return ProviderScope.containerOf(context).read(reviewExitGuardProvider);
}

/// Confirm when this session has ≥1 answer and is not done. Used by
/// [PopScope] and [ReviewRoute.onExit] so swipe / system back / Fechar
/// share one dialog.
Future<bool> confirmLeaveReviewIfNeeded(BuildContext context) async {
  final guard = _reviewExitGuard(context);
  if (guard.consumeAllowNextExit()) {
    return true;
  }
  final needsConfirm =
      ProviderScope.containerOf(context)
          .read(reviewSessionProvider)
          .asData
          ?.value
          ?.needsExitConfirm ??
      false;
  if (!needsConfirm) {
    return true;
  }
  return confirmLeaveReview(context);
}

Future<bool> confirmLeaveReview(BuildContext context) async {
  final guard = _reviewExitGuard(context);
  if (guard.leaveDialogOpen) {
    return false;
  }
  guard.leaveDialogOpen = true;
  try {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.tokens;
        return EnterConfirms(
          onConfirm: () => Navigator.of(dialogContext).pop(true),
          child: AlertDialog(
            key: ReviewKeys.leaveDialog,
            title: const Text(ReviewLabels.sairTitulo),
            actions: [
              TextButton(
                key: ReviewKeys.leaveCancel,
                style: TextButton.styleFrom(foregroundColor: tokens.text2),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text(ReviewLabels.cancelar),
              ),
              TextButton(
                key: ReviewKeys.leaveConfirm,
                autofocus: true,
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(
                  ReviewLabels.sair,
                  style: TextStyle(color: tokens.coral),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (leave == true) {
      return true;
    }
    restoreBlockedCupertinoPop(guard.popRestorer);
    return false;
  } finally {
    guard.leaveDialogOpen = false;
  }
}

void _requestReviewExit(BuildContext context) {
  Navigator.of(context).maybePop();
}

/// `/review` — session snapshot of the due queue (at most 15 new cards
/// per study-day). Front is the lemma; Mostrar shows kana + JMdict
/// gloss, then Errei / Difícil / Bom / Fácil with DS interval captions
/// (`srs.*.interval`). Bom is the only filled primary. Again/Hard go to
/// the back of this session; Good/Easy leave it.
class ReviewPage extends ConsumerWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(reviewSessionProvider);
    final waiting = ref.watch(homeReviewCountsProvider).value?.waiting;
    final needsConfirm = view.asData?.value?.needsExitConfirm ?? false;

    return PopScope(
      canPop: !needsConfirm,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          return;
        }
        if (!needsConfirm) {
          popTaskOrHome(context);
          return;
        }
        final leave = await confirmLeaveReview(context);
        if (leave && context.mounted) {
          _reviewExitGuard(context).allowNextExit = true;
          popTaskOrHome(context);
        }
      },
      child: Scaffold(
        backgroundColor: context.tokens.bg,
        body: view.when(
          data: (item) {
            if (item == null || item.isEmpty) {
              return const _ReviewEndState(
                statusKey: ReviewKeys.empty,
                title: ReviewLabels.empty,
                hint: ReviewLabels.emptyHint,
              );
            }
            if (item.isDone) {
              final n = waiting ?? item.remaining;
              return _ReviewEndState(
                statusKey: ReviewKeys.done,
                title: ReviewLabels.done,
                hint: ReviewLabels.doneRequeuedHint(n),
                remaining: n,
                onReload: n == 0
                    ? null
                    : () => ref
                          .read(reviewSessionProvider.notifier)
                          .reloadQueue(),
              );
            }
            final live = waiting ?? item.remaining;
            return _ReviewCardBody(
              key: ValueKey('${item.card!.cardId}-${item.showSeq}'),
              view: live == item.remaining
                  ? item
                  : ReviewView(
                      remaining: live,
                      startedWith: item.startedWith,
                      card: item.card,
                      reading: item.reading,
                      glossText: item.glossText,
                      showSeq: item.showSeq,
                      answeredCount: item.answeredCount,
                    ),
            );
          },
          loading: () => const _ReviewScaffold(
            meta: ReviewLabels.sessao,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => _ReviewScaffold(
            meta: ReviewLabels.sessao,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  error is DictionaryUnavailable
                      ? ReviewLabels.dictionaryUnavailable
                      : ReviewLabels.reviewUnavailable,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReviewEndState extends StatelessWidget {
  const _ReviewEndState({
    required this.statusKey,
    required this.title,
    required this.hint,
    this.remaining = 0,
    this.onReload,
  });

  final Key statusKey;
  final String title;
  final String hint;
  final int remaining;
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) {
    final wide = ShellLayout.isWide(context);
    final reload = onReload;
    return _ReviewScaffold(
      meta: ReviewLabels.sessao,
      actions: [
        ShellAction(
          id: 'close',
          label: ReviewLabels.fechar,
          shortcut: 'Esc',
          primary: reload == null,
          onPressed: () => _requestReviewExit(context),
        ),
        if (reload != null)
          ShellAction(
            id: 'reload',
            label: ReviewLabels.revisarDeNovo,
            shortcut: wide ? 'Enter' : null,
            onPressed: reload,
          ),
      ],
      child: _ReviewStatus(
        statusKey: statusKey,
        title: title,
        hint: hint,
        remaining: remaining,
        onReload: reload,
        wide: wide,
      ),
    );
  }
}

class _ReviewCardBody extends ConsumerStatefulWidget {
  const _ReviewCardBody({super.key, required this.view});

  final ReviewView view;

  @override
  ConsumerState<_ReviewCardBody> createState() => _ReviewCardBodyState();
}

class _ReviewScaffold extends StatelessWidget {
  const _ReviewScaffold({
    required this.child,
    required this.meta,
    this.metaHint,
    this.actions = const [],
  });

  final Widget child;
  final String meta;
  final String? metaHint;
  final List<ShellAction> actions;

  @override
  Widget build(BuildContext context) {
    final wide = ShellLayout.isWide(context);
    return ShellBinder(
      task: ShellTask(meta: meta, metaHint: metaHint, actions: actions),
      child: Column(
        children: [
          Expanded(child: child),
          if (!wide)
            TaskDock(
              meta: meta,
              metaHint: metaHint,
              leading: [
                DockIconButton(
                  key: ShellKeys.dockAction('close'),
                  icon: Icons.close,
                  tooltip: ReviewLabels.fechar,
                  onPressed: () => _requestReviewExit(context),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ReviewCardBodyState extends ConsumerState<_ReviewCardBody> {
  bool _revealed = false;

  void _reveal() {
    if (!_revealed) {
      setState(() => _revealed = true);
    }
  }

  void _rate(ReviewRating rating) {
    if (!_revealed) {
      return;
    }
    ref.read(reviewSessionProvider.notifier).answer(rating);
  }

  @override
  Widget build(BuildContext context) {
    final wide = ShellLayout.isWide(context);
    final card = widget.view.card!;
    final gloss = widget.view.glossText;
    final kana = widget.view.reading;
    final showKana = _revealed && kana.isNotEmpty && kana != card.lemma;
    final remaining = ReviewLabels.restantes(widget.view.remaining);
    final actions = <ShellAction>[
      ShellAction(
        id: 'close',
        label: ReviewLabels.fechar,
        shortcut: 'Esc',
        onPressed: () => _requestReviewExit(context),
      ),
      if (!_revealed)
        ShellAction(
          id: 'mostrar',
          label: ReviewLabels.mostrar,
          shortcut: 'Espaço',
          onPressed: _reveal,
        ),
    ];

    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.space): _CardIntent('space'),
        SingleActivator(LogicalKeyboardKey.digit1): _CardIntent('1'),
        SingleActivator(LogicalKeyboardKey.digit2): _CardIntent('2'),
        SingleActivator(LogicalKeyboardKey.digit3): _CardIntent('3'),
        SingleActivator(LogicalKeyboardKey.digit4): _CardIntent('4'),
      },
      child: Actions(
        actions: {
          _CardIntent: _ReviewKeyAction((intent) {
            switch (intent.id) {
              case 'space':
                _reveal();
              case '1':
                _rate(ReviewRating.again);
              case '2':
                _rate(ReviewRating.hard);
              case '3':
                _rate(ReviewRating.good);
              case '4':
                _rate(ReviewRating.easy);
            }
          }),
        },
        child: Focus(
          autofocus: true,
          child: _ReviewScaffold(
            meta: card.lemma,
            metaHint: remaining,
            actions: actions,
            child: Padding(
              padding: ShellLayout.withSafePadding(
                context,
                wide
                    ? const EdgeInsets.fromLTRB(48, 36, 48, 24)
                    : const EdgeInsets.fromLTRB(16, 16, 16, 16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                // Desktop card max width. Deck / not in tokens.json.
                                constraints: const BoxConstraints(
                                  maxWidth: 640,
                                ),
                                child: _ReviewCard(
                                  lemma: card.lemma,
                                  remaining: remaining,
                                  contextSentence: _shownSentence(
                                    card.contextSentence,
                                  ),
                                  reading: showKana ? kana : null,
                                  gloss: _revealed && gloss.isNotEmpty
                                      ? gloss
                                      : null,
                                  note:
                                      _revealed &&
                                          card.userNote != null &&
                                          card.userNote!.isNotEmpty
                                      ? card.userNote
                                      : null,
                                  wide: wide,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!_revealed)
                    FilledButton(
                      key: ReviewKeys.reveal,
                      onPressed: _reveal,
                      style: FilledButton.styleFrom(
                        minimumSize: Size.fromHeight(
                          wide
                              ? AppTargets.min
                              : AppTargets.respostaReviewMobile,
                        ),
                      ),
                      child: const Text(ReviewLabels.mostrar),
                    )
                  else
                    _RatingRow(wide: wide, onRate: _rate),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? _shownSentence(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) {
    return null;
  }
  return text;
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.lemma,
    required this.remaining,
    required this.wide,
    this.contextSentence,
    this.reading,
    this.gloss,
    this.note,
  });

  final String lemma;
  final String remaining;
  final String? contextSentence;
  final String? reading;
  final String? gloss;
  final String? note;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      key: ReviewKeys.card,
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheetReview),
        side: BorderSide(color: tokens.border),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: wide ? 32 : 20,
          vertical: wide ? 36 : 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  ReviewLabels.sessao.toUpperCase(),
                  style: AppTypeScale.mono10.copyWith(
                    color: tokens.text3,
                    letterSpacing: 0.8,
                  ),
                ),
                const Spacer(),
                Text(
                  remaining,
                  key: ReviewKeys.remaining,
                  style: AppTypeScale.metadados12.copyWith(color: tokens.text3),
                ),
              ],
            ),
            SizedBox(height: wide ? 28 : 20),
            Text(
              lemma,
              key: ReviewKeys.lemma,
              style: wide
                  ? AppTypeScale.reviewDesktopJp
                  : AppTypeScale.reviewMobileJp,
              textAlign: TextAlign.center,
            ),
            if (contextSentence != null) ...[
              const SizedBox(height: 8),
              Text(
                contextSentence!,
                key: ReviewKeys.contextSentence,
                style: AppTypeScale.ui14.copyWith(
                  fontFamily: AppFonts.jp,
                  color: tokens.text2,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (reading != null) ...[
              const SizedBox(height: 8),
              Text(
                reading!,
                key: ReviewKeys.reading,
                style: AppTypeScale.ui14.copyWith(
                  fontFamily: AppFonts.jp,
                  color: tokens.text2,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (gloss != null) ...[
              const SizedBox(height: 16),
              Text(
                gloss!,
                key: ReviewKeys.gloss,
                style: AppTypeScale.definicao.copyWith(color: tokens.text2),
                textAlign: TextAlign.center,
              ),
            ],
            if (note != null) ...[
              const SizedBox(height: 16),
              Text(
                note!,
                key: ReviewKeys.note,
                style: AppTypeScale.definicao.copyWith(color: tokens.text3),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewStatus extends StatelessWidget {
  const _ReviewStatus({
    required this.statusKey,
    required this.title,
    required this.hint,
    required this.wide,
    this.remaining = 0,
    this.onReload,
  });

  final Key statusKey;
  final String title;
  final String hint;
  final bool wide;
  final int remaining;
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final body = Center(
      child: Padding(
        padding: ShellLayout.withSafePadding(context, const EdgeInsets.all(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IgnorePointer(
                child: Text(
                  '復習',
                  style:
                      (wide
                              ? AppTypeScale.reviewDesktopJp
                              : AppTypeScale.reviewMobileJp)
                          .copyWith(
                            color: tokens.text4.withValues(alpha: 0.35),
                            height: 1,
                          ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                key: statusKey,
                textAlign: TextAlign.center,
                style: AppTypeScale.tituloTela.copyWith(color: tokens.text),
              ),
              const SizedBox(height: 8),
              Text(
                hint,
                key: remaining > 0 ? ReviewKeys.requeued : null,
                textAlign: TextAlign.center,
                style: AppTypeScale.ui14.copyWith(color: tokens.text3),
              ),
              if (onReload != null) ...[
                const SizedBox(height: 24),
                FilledButton(
                  key: ReviewKeys.reload,
                  onPressed: onReload,
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.coral,
                    foregroundColor: tokens.onCoral,
                    surfaceTintColor: Colors.transparent,
                    minimumSize: Size.fromHeight(
                      wide ? AppTargets.min : AppTargets.respostaReviewMobile,
                    ),
                    side: BorderSide(color: tokens.coral),
                  ),
                  child: const Text(ReviewLabels.revisarDeNovo),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (onReload == null) {
      return body;
    }
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): _CardIntent('enter'),
        SingleActivator(LogicalKeyboardKey.numpadEnter): _CardIntent('enter'),
      },
      child: Actions(
        actions: {
          _CardIntent: _ReviewKeyAction((intent) {
            if (intent.id == 'enter') {
              onReload!();
            }
          }),
        },
        child: Focus(autofocus: true, child: body),
      ),
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.wide, required this.onRate});

  final bool wide;
  final ValueChanged<ReviewRating> onRate;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final rating in ReviewRating.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FilledButton(
                key: ReviewKeys.rating(rating),
                style: _ratingStyle(rating, context.tokens, wide: wide),
                onPressed: () => onRate(rating),
                child: _RatingButtonLabel(
                  rating: rating,
                  interval: ReviewLabels.interval(rating),
                  wide: wide,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

ButtonStyle _ratingStyle(
  ReviewRating rating,
  MangaJpTokens tokens, {
  required bool wide,
}) {
  // Bom is the only primary (mint fill + border). Errei / Difícil / Fácil
  // share border + surface; only Errei's interval caption stays coral.
  final (Color border, Color fill, Color fg) = switch (rating) {
    ReviewRating.again => (tokens.border, tokens.surface, tokens.text),
    ReviewRating.hard => (tokens.border, tokens.surface, tokens.text),
    ReviewRating.good => (tokens.mint, tokens.srsBomFill, tokens.text),
    ReviewRating.easy => (tokens.border, tokens.surface, tokens.text),
  };
  // `side` must be set here: FilledButton.styleFrom merges with
  // filledButtonTheme, whose coral outline would otherwise win over
  // `shape.side` for Hard/Easy (tokens: border + surface only).
  return FilledButton.styleFrom(
    backgroundColor: fill,
    foregroundColor: fg,
    surfaceTintColor: Colors.transparent,
    minimumSize: Size.fromHeight(
      wide ? AppTargets.min : AppTargets.respostaReviewMobile,
    ),
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
    side: BorderSide(color: border),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.dockAcaoBusca),
    ),
  );
}

class _RatingButtonLabel extends StatelessWidget {
  const _RatingButtonLabel({
    required this.rating,
    required this.wide,
    required this.interval,
  });

  final ReviewRating rating;
  final String interval;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final intervalColor = switch (rating) {
      ReviewRating.again => tokens.coralText,
      ReviewRating.good => tokens.mint,
      ReviewRating.hard || ReviewRating.easy => tokens.text3,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(ReviewLabels.rating(rating), textAlign: TextAlign.center),
        Text(
          interval,
          key: ReviewKeys.interval(rating),
          textAlign: TextAlign.center,
          style: AppTypeScale.mono10.copyWith(color: intervalColor),
        ),
        if (wide) ...[
          const SizedBox(height: 4),
          KbdChip(label: ReviewLabels.ratingShortcut(rating)),
        ],
      ],
    );
  }
}

/// Card keys only. Using [ShellShortcutIntent] here stopped the search at
/// this widget, so Esc never reached [AppChrome]'s Fechar action.
class _CardIntent extends Intent {
  const _CardIntent(this.id);
  final String id;
}

class _ReviewKeyAction extends Action<_CardIntent> {
  _ReviewKeyAction(this._onInvoke);

  final void Function(_CardIntent intent) _onInvoke;

  @override
  bool isEnabled(_CardIntent intent) => !ShellShortcuts.isTyping;

  @override
  bool consumesKey(_CardIntent intent) => !ShellShortcuts.isTyping;

  @override
  Object? invoke(_CardIntent intent) {
    _onInvoke(intent);
    return null;
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../core/shell/kbd_chip.dart';
import '../../../core/shell/shell_layout.dart';
import '../../../core/shell/shell_snackbar.dart';
import '../../../core/theme/app_theme.dart';
import '../../pages/domain/page_labels.dart';
import '../../pages/presentation/clickable_phrase.dart';
import '../../pages/presentation/ocr_char_index.dart';
import '../../words/domain/word_state.dart';
import 'kanji_tappable_lemma.dart';
import '../domain/dict_entry.dart';
import '../domain/lookup_result.dart';
import '../domain/name_word.dart';
import '../domain/phrase_term.dart';

/// Keys for the lookup sheet (gloss + state actions; custom note when JMdict misses).
abstract final class LookupSheetKeys {
  static const sheet = Key('lookup-sheet');
  static const modal = Key('lookup-modal');
  static const drawer = Key('lookup-drawer');
  static const phrase = Key('lookup-phrase');
  static const gloss = Key('lookup-gloss');
  static const miss = Key('lookup-miss');
  static const note = Key('lookup-note');
  static const save = Key('lookup-save');
  static const learn = Key('lookup-learn');
  static const known = Key('lookup-known');
  static const ignore = Key('lookup-ignore');
  static const empty = Key('lookup-empty');
  static const loading = Key('lookup-loading');
  static const error = Key('lookup-error');
  static const lemma = Key('lookup-lemma');
  static const handle = Key('lookup-handle');
  static const close = Key('lookup-close');
  static const terms = Key('lookup-terms');

  static Key option(int seq) => Key('lookup-option-$seq');

  static Key term(int index) => Key('lookup-term-$index');

  static Key kanji(String literal, [int index = 0]) =>
      Key('lookup-kanji-$literal-$index');
}

enum LookupAction { learn, known, ignore, save }

/// What the open sheet should show while a name query finishes.
class LookupSnapshot {
  const LookupSnapshot({this.result, this.namesPending = false});

  final LookupResult? result;
  final bool namesPending;
}

/// Half-screen sheet height, minus the on-screen keyboard.
///
/// [Scaffold] zeroes inherited [MediaQuery.viewInsets] for its body, so
/// this also reads the [View] insets. Callers should still depend on
/// [MediaQuery] (or a [LayoutBuilder] under a resizing [Scaffold]) so the
/// widget rebuilds when the keyboard opens.
double keyboardInsetOf(BuildContext context) {
  final inherited = MediaQuery.viewInsetsOf(context).bottom;
  final fromView = MediaQueryData.fromView(View.of(context)).viewInsets.bottom;
  return inherited > fromView ? inherited : fromView;
}

double lookupSheetHeightOf(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final keyboard = keyboardInsetOf(context);
  return (size.height - keyboard) * PageLayout.lookupSheetFraction;
}

Future<void> showLookupSheet(
  BuildContext context, {
  required LookupResult result,
  required String sentence,
  required WordState wordState,
  required Future<void> Function(LookupAction action, DictEntry selected)
  onAction,
  ValueChanged<String>? onKanjiTap,
  ValueChanged<int>? onSentenceTap,
  List<PhraseTerm> terms = const [],
  ValueListenable<List<PhraseTerm>>? termsListenable,
  ValueChanged<PhraseTerm>? onTermTap,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheetReview),
      ),
    ),
    builder: (context) => SizedBox(
      key: LookupSheetKeys.modal,
      height: lookupSheetHeightOf(context),
      child: _LiveTerms(
        terms: terms,
        listenable: termsListenable,
        builder: (context, currentTerms) => LookupSheet(
          result: result,
          sentence: sentence,
          highlightStart: result.start,
          highlightEnd: result.end,
          wordState: wordState,
          popOnAction: true,
          onAction: onAction,
          onKanjiTap: onKanjiTap,
          onSentenceTap: onSentenceTap,
          terms: currentTerms,
          onTermTap: onTermTap,
        ),
      ),
    ),
  );
}

Future<void> showCustomLookupSheet(
  BuildContext context, {
  required String surface,
  required String sentence,
  required int highlightStart,
  required int highlightEnd,
  required WordState wordState,
  required Future<void> Function(LookupAction action, String userNote) onAction,
  ValueChanged<String>? onKanjiTap,
  ValueChanged<int>? onSentenceTap,
  List<PhraseTerm> terms = const [],
  ValueListenable<List<PhraseTerm>>? termsListenable,
  ValueChanged<PhraseTerm>? onTermTap,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheetReview),
      ),
    ),
    builder: (context) => SizedBox(
      key: LookupSheetKeys.modal,
      height: lookupSheetHeightOf(context),
      child: _LiveTerms(
        terms: terms,
        listenable: termsListenable,
        builder: (context, currentTerms) => LookupSheet.custom(
          surface: surface,
          sentence: sentence,
          highlightStart: highlightStart,
          highlightEnd: highlightEnd,
          wordState: wordState,
          popOnAction: true,
          onCustomAction: onAction,
          onKanjiTap: onKanjiTap,
          onSentenceTap: onSentenceTap,
          terms: currentTerms,
          onTermTap: onTermTap,
        ),
      ),
    ),
  );
}

/// Phone sheet that can start on a JMdict hit, or on «Procurando nomes…»,
/// and then pick up names without closing. The modal route does not rebuild
/// with the page, so [live] carries the update.
Future<void> showResolvingLookupSheet(
  BuildContext context, {
  required ValueListenable<LookupSnapshot> live,
  required String surface,
  required String sentence,
  required int highlightStart,
  required int highlightEnd,
  required WordState wordState,
  required Future<void> Function(LookupAction action, DictEntry selected)
  onAction,
  required Future<void> Function(LookupAction action, String userNote)
  onCustomAction,
  ValueChanged<String>? onKanjiTap,
  ValueChanged<int>? onSentenceTap,
  List<PhraseTerm> terms = const [],
  ValueListenable<List<PhraseTerm>>? termsListenable,
  ValueChanged<PhraseTerm>? onTermTap,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheetReview),
      ),
    ),
    builder: (context) => SizedBox(
      key: LookupSheetKeys.modal,
      height: lookupSheetHeightOf(context),
      child: _LiveTerms(
        terms: terms,
        listenable: termsListenable,
        builder: (context, currentTerms) =>
            ValueListenableBuilder<LookupSnapshot>(
              valueListenable: live,
              builder: (context, snap, _) {
                final result = snap.result;
                if (result == null) {
                  return LookupSheet.custom(
                    surface: surface,
                    sentence: sentence,
                    highlightStart: highlightStart,
                    highlightEnd: highlightEnd,
                    wordState: wordState,
                    namesPending: snap.namesPending,
                    popOnAction: true,
                    onAction: onAction,
                    onCustomAction: onCustomAction,
                    onKanjiTap: onKanjiTap,
                    onSentenceTap: onSentenceTap,
                    terms: currentTerms,
                    onTermTap: onTermTap,
                  );
                }
                return LookupSheet(
                  result: result,
                  sentence: sentence,
                  highlightStart: result.start,
                  highlightEnd: result.end,
                  wordState: wordState,
                  namesPending: snap.namesPending,
                  popOnAction: true,
                  onAction: onAction,
                  onCustomAction: onCustomAction,
                  onKanjiTap: onKanjiTap,
                  onSentenceTap: onSentenceTap,
                  terms: currentTerms,
                  onTermTap: onTermTap,
                );
              },
            ),
      ),
    ),
  );
}

class _LiveTerms extends StatelessWidget {
  const _LiveTerms({
    required this.terms,
    required this.listenable,
    required this.builder,
  });
  final List<PhraseTerm> terms;
  final ValueListenable<List<PhraseTerm>>? listenable;
  final Widget Function(BuildContext, List<PhraseTerm>) builder;

  @override
  Widget build(BuildContext context) {
    final source = listenable;
    if (source == null) return builder(context, terms);
    return ValueListenableBuilder<List<PhraseTerm>>(
      valueListenable: source,
      builder: (context, value, _) => builder(context, value),
    );
  }
}

/// Homograph list + selected entry gloss (default = highest `forms.priority`).
///
/// [LookupSheet.custom] is the no-JMdict path: required [userNote], no gloss.
class LookupSheet extends StatefulWidget {
  LookupSheet({
    super.key,
    required LookupResult result,
    required this.sentence,
    required this.highlightStart,
    required this.highlightEnd,
    required this.wordState,
    required this.onAction,
    this.popOnAction = false,
    this.onKanjiTap,
    this.onSentenceTap,
    this.terms = const [],
    this.onTermTap,
    this.namesPending = false,
    this.onCustomAction,
  }) : result = result,
       surface = result.surface;

  const LookupSheet.custom({
    super.key,
    required this.surface,
    required this.sentence,
    required this.highlightStart,
    required this.highlightEnd,
    required this.wordState,
    required this.onCustomAction,
    this.popOnAction = false,
    this.onKanjiTap,
    this.onSentenceTap,
    this.terms = const [],
    this.onTermTap,
    this.namesPending = false,
    this.onAction,
  }) : result = null;

  final LookupResult? result;
  final String surface;
  final String sentence;
  final int highlightStart;
  final int highlightEnd;
  final WordState wordState;
  final bool popOnAction;
  final ValueChanged<String>? onKanjiTap;
  final ValueChanged<int>? onSentenceTap;
  final List<PhraseTerm> terms;
  final ValueChanged<PhraseTerm>? onTermTap;
  final Future<void> Function(LookupAction action, DictEntry selected)?
  onAction;
  final Future<void> Function(LookupAction action, String userNote)?
  onCustomAction;

  /// True while the name dictionary is still being copied or queried.
  /// A JMdict hit stays on screen. A miss shows «Procurando nomes…»
  /// instead of the custom note until the query finishes.
  final bool namesPending;

  @override
  State<LookupSheet> createState() => _LookupSheetState();
}

class _LookupSheetState extends State<LookupSheet> {
  late int? _selectedSeq;
  bool _saving = false;
  final _note = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _selectedSeq = widget.result?.selectedSeq;
    _note.addListener(_onNoteChanged);
  }

  @override
  void didUpdateWidget(covariant LookupSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_lookupIdentity(oldWidget) != _lookupIdentity(widget)) {
      _selectedSeq = widget.result?.selectedSeq;
      _note.clear();
      _saving = false;
    }
  }

  static Object _lookupIdentity(LookupSheet sheet) {
    final result = sheet.result;
    if (result == null) {
      return (
        sheet.surface,
        sheet.highlightStart,
        sheet.highlightEnd,
        'custom',
      );
    }
    return (
      result.surface,
      result.start,
      result.end,
      result.selectedSeq,
      [for (final entry in result.entries) entry.seq].join(','),
    );
  }

  @override
  void dispose() {
    _note.removeListener(_onNoteChanged);
    _note.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onNoteChanged() => setState(() {});

  bool get _isSearchingMiss => widget.result == null && widget.namesPending;

  bool get _isNameOnly => widget.result != null && _selected.isName;

  /// JMdict missed and every row is a name. The custom note stays available.
  bool get _namesOnlyMiss =>
      widget.result != null &&
      widget.onCustomAction != null &&
      widget.result!.entries.every((entry) => entry.isName);

  /// A filled note on a name-only miss saves a custom entry, not the name.
  bool get _writingCustom => _namesOnlyMiss && _note.text.trim().isNotEmpty;

  bool get _isCustom => widget.result == null && !widget.namesPending;

  DictEntry get _selected {
    final entries = widget.result!.entries;
    for (final entry in entries) {
      if (entry.seq == _selectedSeq) {
        return entry;
      }
    }
    return entries.first;
  }

  bool get _canAct {
    if (_saving || _isSearchingMiss) {
      return false;
    }
    if (_isCustom || _writingCustom) {
      return _note.text.trim().isNotEmpty;
    }
    return true;
  }

  WordState get _activeState => widget.wordState;

  Future<void> _run(LookupAction action) async {
    if (!_canAct) {
      return;
    }
    if (_isNameOnly && !_writingCustom && action != LookupAction.save) {
      return;
    }
    setState(() => _saving = true);
    try {
      if (_isCustom || _writingCustom) {
        await widget.onCustomAction!(action, _note.text.trim());
      } else {
        await widget.onAction!(action, _selected);
      }
      if (!mounted) {
        return;
      }
      if (widget.popOnAction) {
        Navigator.of(context).pop();
      } else {
        setState(() => _saving = false);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      showShellSnackBar(context, 'Falha ao salvar: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final wide = ShellLayout.isWide(context);
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyA): _LookupIntent(
          LookupAction.learn,
        ),
        SingleActivator(LogicalKeyboardKey.keyK): _LookupIntent(
          LookupAction.known,
        ),
        SingleActivator(LogicalKeyboardKey.keyI): _LookupIntent(
          LookupAction.ignore,
        ),
        SingleActivator(LogicalKeyboardKey.keyS): _LookupIntent(
          LookupAction.save,
        ),
      },
      child: Actions(
        actions: {
          _LookupIntent: _LookupPassthroughAction(
            onInvoke: (intent) {
              if (_isNameOnly &&
                  !_writingCustom &&
                  intent.action != LookupAction.save) {
                return null;
              }
              _run(intent.action);
              return null;
            },
          ),
        },
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          child: Column(
            key: LookupSheetKeys.sheet,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.sentence.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _PhraseHeader(
                    sentence: widget.sentence,
                    start: widget.highlightStart,
                    end: widget.highlightEnd,
                    wide: wide,
                    onTapCharacter: widget.onSentenceTap,
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    16 + ShellLayout.commandBarPaddingOf(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.terms.isNotEmpty) ...[
                        _PhraseTermsStrip(
                          terms: widget.terms,
                          highlightStart: widget.highlightStart,
                          highlightEnd: widget.highlightEnd,
                          onTermTap: widget.onTermTap,
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (result == null)
                        _LemmaHeader(
                          lemma: widget.surface,
                          onKanjiTap: widget.onKanjiTap,
                        )
                      else if (result.entries.length == 1)
                        _LemmaHeader(
                          lemma: _selected.lemma,
                          reading: _selected.reading,
                          onKanjiTap: widget.onKanjiTap,
                        )
                      else ...[
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 180),
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              for (final entry in result.entries)
                                ListTile(
                                  key: LookupSheetKeys.option(entry.seq),
                                  selected: entry.seq == _selectedSeq,
                                  title: Text(
                                    entry.lemma,
                                    style: AppTypeScale.linhaCadernoJp,
                                  ),
                                  subtitle: Text(
                                    [
                                      if (entry.reading != entry.lemma)
                                        entry.reading,
                                      if (entry.isName &&
                                          entry.nameTypes.isNotEmpty)
                                        entry.nameTypes.join(', ')
                                      else if (entry.glosses.isNotEmpty)
                                        entry.glosses.first,
                                    ].join(' · '),
                                  ),
                                  onTap: () =>
                                      setState(() => _selectedSeq = entry.seq),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _LemmaHeader(
                          lemma: _selected.lemma,
                          reading: _selected.reading,
                          onKanjiTap: widget.onKanjiTap,
                        ),
                      ],
                      if (result != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _selected.glossText,
                          key: LookupSheetKeys.gloss,
                          style: AppTypeScale.definicao,
                        ),
                        if (widget.namesPending) ...[
                          const SizedBox(height: 12),
                          const Text(
                            NameWords.searching,
                            key: LookupSheetKeys.loading,
                            style: AppTypeScale.definicao,
                          ),
                        ],
                        if (_namesOnlyMiss) ...[
                          const SizedBox(height: 12),
                          TextField(
                            key: LookupSheetKeys.note,
                            controller: _note,
                            minLines: 2,
                            maxLines: 4,
                            textInputAction: TextInputAction.newline,
                            decoration: const InputDecoration(
                              labelText: 'Nota',
                              hintText: 'Obrigatória',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ] else if (widget.namesPending) ...[
                        const SizedBox(height: 12),
                        const Text(
                          NameWords.searching,
                          key: LookupSheetKeys.loading,
                          style: AppTypeScale.definicao,
                        ),
                      ] else ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Nenhuma entrada no dicionário.',
                          key: LookupSheetKeys.miss,
                          style: AppTypeScale.definicao,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: LookupSheetKeys.note,
                          controller: _note,
                          minLines: 2,
                          maxLines: 4,
                          textInputAction: TextInputAction.newline,
                          decoration: const InputDecoration(
                            labelText: 'Nota',
                            hintText: 'Obrigatória',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                      if (!_isSearchingMiss) ...[
                        const SizedBox(height: 16),
                        _ActionRow(
                          canAct: _canAct,
                          active: _activeState,
                          onlySave: _isNameOnly && !_writingCustom,
                          onPressed: _run,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LookupIntent extends Intent {
  const _LookupIntent(this.action);
  final LookupAction action;
}

class _LookupPassthroughAction extends CallbackAction<_LookupIntent> {
  _LookupPassthroughAction({required super.onInvoke});

  @override
  bool isEnabled(_LookupIntent intent) => !ShellShortcuts.isTyping;

  @override
  bool consumesKey(_LookupIntent intent) => !ShellShortcuts.isTyping;
}

class _PhraseTermsStrip extends StatelessWidget {
  const _PhraseTermsStrip({
    required this.terms,
    required this.highlightStart,
    required this.highlightEnd,
    this.onTermTap,
  });

  final List<PhraseTerm> terms;
  final int highlightStart;
  final int highlightEnd;
  final ValueChanged<PhraseTerm>? onTermTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Wrap(
      key: LookupSheetKeys.terms,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < terms.length; i++)
          _TermChip(
            key: LookupSheetKeys.term(i),
            term: terms[i],
            selected:
                terms[i].start < highlightEnd && terms[i].end > highlightStart,
            tokens: tokens,
            onTap: onTermTap == null ? null : () => onTermTap!(terms[i]),
          ),
      ],
    );
  }
}

class _TermChip extends StatelessWidget {
  const _TermChip({
    super.key,
    required this.term,
    required this.selected,
    required this.tokens,
    this.onTap,
  });

  final PhraseTerm term;
  final bool selected;
  final MangaJpTokens tokens;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fill = selected
        ? Color.alphaBlend(tokens.overlayPalavraNaFrase, tokens.surfaceRaised)
        : tokens.surfaceRaised;
    final border = selected ? tokens.coral : tokens.border;
    final ink = term.state == WordState.unknown
        ? tokens.text
        : tokens.wordState(term.state.name);
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.dockAcaoBusca),
        side: BorderSide(color: border, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.dockAcaoBusca),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            term.surface,
            style: AppTypeScale.ui14.copyWith(
              fontFamily: AppFonts.jp,
              color: ink,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _PhraseHeader extends StatefulWidget {
  const _PhraseHeader({
    required this.sentence,
    required this.start,
    required this.end,
    required this.wide,
    this.onTapCharacter,
  });

  final String sentence;
  final int start;
  final int end;
  final bool wide;
  final ValueChanged<int>? onTapCharacter;

  @override
  State<_PhraseHeader> createState() => _PhraseHeaderState();
}

class _PhraseHeaderState extends State<_PhraseHeader> {
  void _onTapDown(TapDownDetails details) {
    final onTap = widget.onTapCharacter;
    if (onTap == null || widget.sentence.isEmpty) {
      return;
    }
    final paragraph = _paragraph();
    if (paragraph == null) {
      return;
    }
    final local = paragraph.globalToLocal(details.globalPosition);
    final index = charIndexAt(paragraph, local);
    if (index == null) {
      return;
    }
    onTap(index);
  }

  RenderParagraph? _paragraph() {
    RenderParagraph? found;
    void walk(RenderObject node) {
      if (found != null) {
        return;
      }
      if (node is RenderParagraph) {
        found = node;
        return;
      }
      node.visitChildren(walk);
    }

    final root = context.findRenderObject();
    if (root != null) {
      walk(root);
    }
    return found;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final style = widget.wide
        ? AppTypeScale.fraseLeitorDesktopJp
        : AppTypeScale.balaoPaginaMobileJp;
    final lo = widget.start.clamp(0, widget.sentence.length);
    final hi = widget.end.clamp(lo, widget.sentence.length);
    final text = Text.rich(
      TextSpan(
        style: style,
        children: [
          if (lo > 0) TextSpan(text: widget.sentence.substring(0, lo)),
          if (hi > lo)
            TextSpan(
              text: widget.sentence.substring(lo, hi),
              style: style.copyWith(
                backgroundColor: tokens.overlayPalavraNaFrase,
              ),
            ),
          if (hi < widget.sentence.length)
            TextSpan(text: widget.sentence.substring(hi)),
        ],
      ),
      key: LookupSheetKeys.phrase,
    );
    if (widget.onTapCharacter == null) {
      return text;
    }
    return ClickablePhrase(onTapDown: _onTapDown, child: text);
  }
}

class _LemmaHeader extends StatelessWidget {
  const _LemmaHeader({required this.lemma, this.reading, this.onKanjiTap});

  final String lemma;
  final String? reading;
  final ValueChanged<String>? onKanjiTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KanjiTappableLemma(
          textKey: LookupSheetKeys.lemma,
          kanjiKey: LookupSheetKeys.kanji,
          maxLines: 2,
          lemma: lemma,
          style: AppTypeScale.lookupJp,
          onKanjiTap: onKanjiTap,
        ),
        if (reading != null && reading != lemma)
          Text(
            reading!,
            style: AppTypeScale.ui14.copyWith(
              fontFamily: AppFonts.jp,
              color: tokens.text2,
            ),
          ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.canAct,
    required this.active,
    required this.onPressed,
    this.onlySave = false,
  });

  final bool canAct;
  final WordState active;
  final ValueChanged<LookupAction> onPressed;
  final bool onlySave;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final specs = _actionSpecs(tokens, wide: ShellLayout.isWide(context));
    return Row(
      children: [
        for (var i = 0; i < specs.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: LookupActionButton(
              key: specs[i].key,
              label: specs[i].label,
              shortcut: specs[i].shortcut,
              foreground: specs[i].foreground,
              active: specs[i].state == active,
              activeFill: specs[i].fill,
              enabled: canAct,
              onPressed: () => onPressed(specs[i].action),
            ),
          ),
        ],
      ],
    );
  }

  List<_ActionSpec> _actionSpecs(MangaJpTokens tokens, {required bool wide}) {
    final save = _ActionSpec(
      action: LookupAction.save,
      key: LookupSheetKeys.save,
      label: PageLabels.salvar,
      shortcut: wide ? 'S' : null,
      state: WordState.saved,
      foreground: tokens.text,
      fill: tokens.text.withValues(alpha: 0.14),
    );
    if (onlySave) return [save];
    return [
      _ActionSpec(
        action: LookupAction.learn,
        key: LookupSheetKeys.learn,
        label: PageLabels.aprendendo,
        shortcut: 'A',
        state: WordState.learning,
        foreground: tokens.violetText,
        fill: tokens.overlayEstadoAtivo,
      ),
      _ActionSpec(
        action: LookupAction.known,
        key: LookupSheetKeys.known,
        label: PageLabels.conhecido,
        shortcut: 'K',
        state: WordState.known,
        foreground: tokens.mint,
        fill: tokens.srsBomFill,
      ),
      _ActionSpec(
        action: LookupAction.ignore,
        key: LookupSheetKeys.ignore,
        label: PageLabels.ignorar,
        shortcut: 'I',
        state: WordState.ignored,
        foreground: tokens.text3,
        fill: tokens.text3.withValues(alpha: 0.14),
      ),
      save,
    ];
  }
}

class _ActionSpec {
  const _ActionSpec({
    required this.action,
    required this.key,
    required this.label,
    required this.shortcut,
    required this.state,
    required this.foreground,
    required this.fill,
  });

  final LookupAction action;
  final Key key;
  final String label;
  final String? shortcut;
  final WordState state;
  final Color foreground;
  final Color fill;
}

/// 52px state action (`target.acao-estado`), radius 14 (`dock-acao-busca`).
class LookupActionButton extends StatelessWidget {
  const LookupActionButton({
    super.key,
    required this.label,
    required this.foreground,
    required this.active,
    required this.activeFill,
    required this.onPressed,
    this.shortcut,
    this.enabled = true,
  });

  final String label;
  final String? shortcut;
  final Color foreground;
  final bool active;
  final Color activeFill;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // Overlay fills are translucent (14%). Blend onto `surface` so the ink
    // and coral ring stay visible on the desktop drawer (`bg`), not only on
    // the mobile sheet (`surface`).
    final fill = active
        ? Color.alphaBlend(activeFill, tokens.surface)
        : tokens.surfaceRaised;
    final border = active ? tokens.coral : tokens.border;
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.dockAcaoBusca),
        side: BorderSide(color: border, width: active ? 1.5 : 1),
      ),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(AppRadius.dockAcaoBusca),
        child: SizedBox(
          height: AppTargets.acaoEstado,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTypeScale.metadados11.copyWith(
                    color: enabled ? foreground : tokens.text4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (shortcut != null) ...[
                  const SizedBox(height: 2),
                  KbdChip(label: shortcut!, emphasis: active),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async' show unawaited;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/copy/recortes_label.dart';
import '../../../core/router/routes.dart';
import '../../../core/shell/shell_dialog.dart';
import '../../../core/shell/shell_layout.dart';
import '../../../core/shell/shell_snackbar.dart';
import '../../../core/shell/shell_nav.dart';
import '../../../core/shell/shell_registry.dart';
import '../../../core/shell/task_dock.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/graphemes.dart';
import '../../capture/presentation/crop_overlay.dart';
import '../../dictionary/data/jmdict_provider.dart';
import '../../dictionary/data/jmnedict_provider.dart';
import '../../dictionary/data/dictionary_lookup.dart';
import '../../dictionary/data/mecab_provider.dart';
import '../../dictionary/data/mecab_segmenter.dart';
import '../../dictionary/data/segmented_lookup.dart';
import '../../dictionary/domain/morphological_terms.dart';
import '../../dictionary/domain/name_query.dart';
import '../../dictionary/domain/dict_entry.dart';
import '../../dictionary/domain/lookup_result.dart';
import '../../dictionary/domain/phrase_term.dart';
import '../../dictionary/presentation/kanji_sheet.dart';
import '../../dictionary/presentation/lookup_sheet.dart';
import '../../flashcards/data/flashcards_repository.dart';
import '../../ocr/domain/ocr_engine_chip.dart';
import '../../ocr/presentation/ocr_engine_chip.dart';
import '../../notebook/presentation/notebook_controller.dart';
import '../../review/data/review_repository.dart';
import '../../words/data/words_repository.dart';
import '../../words/domain/word_state.dart';
import '../../words/domain/word_state_index.dart';
import '../data/ocr_overlay_shot.dart';
import '../data/page_image_store.dart';
import '../data/pages_repository.dart';
import '../data/reader_overlay_store.dart';
import '../domain/ocr_overlay_box.dart';
import '../domain/page_crop.dart';
import '../domain/page_delete.dart';
import '../domain/page_labels.dart';
import 'clickable_phrase.dart';
import 'delete_page_dialog.dart';
import 'ocr_char_index.dart';
import 'ocr_overlay.dart';
import 'ocr_token_spans.dart';
import 'page_detail_controller.dart';
import 'page_image.dart';

/// Keys for `/pages/:id` OCR text (persisted Drift `crops.ocr_text`).
abstract final class PageDetailKeys {
  static const back = Key('page-detail-back');
  static const ocrText = Key('page-detail-ocr-text');
  static const edit = Key('page-detail-edit');
  static const add = Key('page-detail-add');
  static const ocrEditor = Key('page-detail-ocr-editor');
  static const ocrEditorSave = Key('page-detail-ocr-editor-save');
  static const image = PageOverlayKeys.image;
  static const overlay = PageOverlayKeys.overlay;
  static const overlayToggle = PageOverlayKeys.toggle;
}

class _TouchRange {
  const _TouchRange({
    required this.cropId,
    required this.start,
    required this.end,
  });

  final String cropId;
  final int start;
  final int end;
}

class _LookupSession {
  const _LookupSession({
    required this.crop,
    required this.surface,
    required this.start,
    required this.end,
    required this.wordState,
    this.sentence,
    this.result,
    this.terms = const [],
    this.namesPending = false,
  });

  final PageCrop crop;
  final String surface;
  final int start;
  final int end;
  final WordState wordState;
  final String? sentence;
  final LookupResult? result;
  final List<PhraseTerm> terms;

  /// Name dictionary still opening or still being queried.
  final bool namesPending;

  _LookupSession copyWith({
    LookupResult? result,
    bool clearResult = false,
    bool? namesPending,
    WordState? wordState,
    List<PhraseTerm>? terms,
  }) {
    return _LookupSession(
      crop: crop,
      surface: surface,
      start: start,
      end: end,
      wordState: wordState ?? this.wordState,
      sentence: sentence,
      result: clearResult ? null : (result ?? this.result),
      terms: terms ?? this.terms,
      namesPending: namesPending ?? this.namesPending,
    );
  }

  String get lookupSentence => sentence ?? crop.ocrText;

  bool get isCustom => result == null;
}

/// `/pages/:id` — OCR text; tap looks up JMdict; state actions persist the word.
class PageDetailPage extends ConsumerStatefulWidget {
  const PageDetailPage({super.key, required this.pageId});

  final String pageId;

  @override
  ConsumerState<PageDetailPage> createState() => _PageDetailPageState();
}

class _ToggleOverlayIntent extends Intent {
  const _ToggleOverlayIntent();
}

class _NextBoxIntent extends Intent {
  const _NextBoxIntent();
}

class _PrevBoxIntent extends Intent {
  const _PrevBoxIntent();
}

class _OpenBoxIntent extends Intent {
  const _OpenBoxIntent();
}

class _ClearBoxIntent extends Intent {
  const _ClearBoxIntent();
}

class _PageDetailPageState extends ConsumerState<PageDetailPage>
    with WidgetsBindingObserver {
  _TouchRange? _touch;
  _LookupSession? _session;
  bool _lookupLoading = false;
  String? _lookupError;
  bool _didAutoLookup = false;
  bool _didShotPrefs = false;
  String? _selectedBoxId;
  String? _hoveredBoxId;
  String? _sizedImagePath;
  String? _resolvedImagePath;
  Size? _imageSize;
  int _imageOrientation = 1;
  bool _imageResolved = true;
  int _imageLoadGen = 0;
  int _lookupGeneration = 0;
  final _liveTerms = ValueNotifier<List<PhraseTerm>>(const []);
  ValueNotifier<LookupSnapshot>? _lookupSnap;
  late final MecabSegmenter _segmenter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _segmenter = ref.read(mecabSegmenterProvider);
    _segmenter.addListener(_segmenterChanged);
  }

  @override
  void dispose() {
    _segmenter.removeListener(_segmenterChanged);
    _liveTerms.dispose();
    _lookupSnap?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _segmenterChanged() {
    if (_segmenter.status == SegmenterStatus.ready) {
      _refreshTerms();
    }
  }

  Future<void> _refreshTerms() async {
    final session = _session;
    if (session == null) return;
    final generation = _lookupGeneration;
    try {
      final states = await ref.read(listedWordStatesProvider.future);
      final segmented = await ref.read(segmentedLookupProvider.future);
      final analysis = await segmented.analyze(session.lookupSentence);
      if (!mounted ||
          generation != _lookupGeneration ||
          !identical(_session, session)) {
        return;
      }
      final terms = analysis.withStates(states);
      _liveTerms.value = terms;
      setState(() {
        _session = session.copyWith(terms: terms);
      });
    } catch (_) {
      // Continue with the fallback terms if initialization or parsing fails.
    }
  }

  @override
  void didChangeMetrics() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final crops = ref.watch(pageCropsProvider(widget.pageId));
    final page = ref.watch(mangaPageProvider(widget.pageId)).asData?.value;
    final overlayOn = ref.watch(readerOcrOverlayProvider);
    final wide = ShellLayout.isWide(context);
    final items = crops.asData?.value ?? const <PageCrop>[];
    final boxes = overlayBoxesFor(items, orientation: _imageOrientation);
    final imagePath = page?.imagePath;
    _scheduleImageSize(imagePath);
    final imageSize = _imageSize;
    final resolvedImagePath = _resolvedImagePath;
    final hasImage = imageSize != null && resolvedImagePath != null;
    final waitingImage =
        imagePath != null && imagePath.isNotEmpty && !_imageResolved;
    _maybeApplyShot(boxes, hasImage);
    final count = items.length;
    final hint = count == 0 ? null : RecortesLabel.count(count);
    final overlayAction = hasImage
        ? ShellAction(
            id: 'ocr-overlay',
            label: overlayOn ? PageLabels.overlayOn : PageLabels.overlayOff,
            shortcut: 'B',
            icon: Icons.crop_free,
            enabled: true,
            onPressed: _toggleOverlay,
          )
        : null;

    final body = crops.when(
      data: (list) {
        _maybeAutoLookup(list);
        if (waitingImage) {
          return const Center(child: CircularProgressIndicator());
        }
        if (hasImage) {
          return _PageImageBody(
            path: resolvedImagePath,
            imageSize: imageSize,
            crops: list,
            boxes: boxes,
            overlayOn: overlayOn,
            selectedId: _selectedBoxId,
            hoveredId: _hoveredBoxId,
            onSelect: (box) => _openBox(list, box),
            onHover: (box) => setState(() => _hoveredBoxId = box?.id),
          );
        }
        return _PageOcrBody(
          crops: list,
          touch: _touch,
          onTapCharacter: (crop, index) => _lookup(crop, index),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '$error',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.tokens.coral),
          ),
        ),
      ),
    );

    final overlaySheetOpen =
        !wide && overlayOn && _isOverlayPage && _session != null && hasImage;
    final taskActions = <ShellAction>[
      ?overlayAction,
      if (overlaySheetOpen)
        ShellAction(
          id: 'close-lookup',
          label: PageLabels.fechar,
          shortcut: 'Esc',
          onPressed: _clearBox,
        ),
      ShellAction(
        id: 'edit',
        label: PageLabels.editar,
        icon: Icons.edit_outlined,
        enabled: items.isNotEmpty,
        onPressed: () => _editOcr(items),
      ),
      ShellAction(
        id: 'add',
        label: '+',
        icon: Icons.add,
        onPressed: () => const CaptureRoute().push<void>(context),
      ),
      ShellAction(
        id: 'delete-page',
        label: PageLabels.excluirPagina,
        icon: Icons.delete_outline,
        danger: true,
        onPressed: _confirmDeletePage,
      ),
    ];
    final task = ShellTask(
      meta: widget.pageId,
      metaHint: hint,
      actions: taskActions,
    );
    final shortcuts = <ShortcutActivator, Intent>{
      if (hasImage)
        const SingleActivator(LogicalKeyboardKey.keyB):
            const _ToggleOverlayIntent(),
      if (hasImage && overlayOn && wide) ...{
        const SingleActivator(LogicalKeyboardKey.tab): const _NextBoxIntent(),
        const SingleActivator(LogicalKeyboardKey.tab, shift: true):
            const _PrevBoxIntent(),
        const SingleActivator(LogicalKeyboardKey.enter): const _OpenBoxIntent(),
      },
      // Phone in-tree sheet and desktop selected box both own Esc.
      if (overlaySheetOpen || _selectedBoxId != null)
        const SingleActivator(LogicalKeyboardKey.escape):
            const _ClearBoxIntent(),
    };

    return ShellBinder(
      task: task,
      child: Shortcuts(
        shortcuts: shortcuts,
        child: Actions(
          actions: {
            _ToggleOverlayIntent: CallbackAction<_ToggleOverlayIntent>(
              onInvoke: (_) {
                _toggleOverlay();
                return null;
              },
            ),
            _NextBoxIntent: CallbackAction<_NextBoxIntent>(
              onInvoke: (_) {
                _cycleBox(boxes, 1);
                return null;
              },
            ),
            _PrevBoxIntent: CallbackAction<_PrevBoxIntent>(
              onInvoke: (_) {
                _cycleBox(boxes, -1);
                return null;
              },
            ),
            _OpenBoxIntent: CallbackAction<_OpenBoxIntent>(
              onInvoke: (_) {
                _openSelected(items, boxes);
                return null;
              },
            ),
            _ClearBoxIntent: CallbackAction<_ClearBoxIntent>(
              onInvoke: (_) {
                _clearBox();
                return null;
              },
            ),
          },
          child: Focus(
            autofocus: true,
            child: PopScope(
              canPop: !overlaySheetOpen,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) {
                  return;
                }
                _clearBox();
              },
              child: Scaffold(
                backgroundColor: context.tokens.bg,
                appBar: wide
                    ? null
                    : AppBar(
                        leading: BackButton(
                          key: PageDetailKeys.back,
                          onPressed: overlaySheetOpen
                              ? _clearBox
                              : () => popTaskOrHome(context),
                        ),
                      ),
                body: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final keyboard = keyboardInsetOf(context);
                          final imageMin = keyboard > 0
                              ? PageLayout.overlayImageMinWithKeyboard
                              : PageLayout.overlayImageMin;
                          final maxSheet = (constraints.maxHeight - imageMin)
                              .clamp(0.0, double.infinity);
                          final sheetHeight = overlaySheetOpen
                              ? lookupSheetHeightOf(context)
                                    .clamp(0.0, maxSheet)
                              : 0.0;
                          return Column(
                            children: [
                              Expanded(
                                child: wide
                                    ? Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(child: body),
                                          _LookupDrawer(
                                            loading: _lookupLoading,
                                            error: _lookupError,
                                            session: _session,
                                            originPageId: widget.pageId,
                                            onAction: _applyLookup,
                                            onCustomAction: _applyCustomLookup,
                                            onSentenceTap: (session, index) =>
                                                _lookup(
                                                  session.crop,
                                                  index,
                                                  fromBox: session.sentence,
                                                ),
                                            onTermTap: (session, term) =>
                                                _lookup(
                                                  session.crop,
                                                  term.start,
                                                  fromBox: session.sentence,
                                                ),
                                          ),
                                        ],
                                      )
                                    : body,
                              ),
                              if (overlaySheetOpen)
                                _OverlayLookupPanel(
                                  height: sheetHeight,
                                  onClose: _clearBox,
                                  child: _LookupDrawer(
                                    loading: _lookupLoading,
                                    error: _lookupError,
                                    session: _session,
                                    originPageId: widget.pageId,
                                    onAction: _applyLookup,
                                    onCustomAction: _applyCustomLookup,
                                    onSentenceTap: (session, index) => _lookup(
                                      session.crop,
                                      index,
                                      fromBox: session.sentence,
                                    ),
                                    onTermTap: (session, term) => _lookup(
                                      session.crop,
                                      term.start,
                                      fromBox: session.sentence,
                                    ),
                                  ).sessionChild(context),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    if (!wide)
                      TaskDock(
                        meta: widget.pageId,
                        metaHint: hint,
                        trailing: [
                          if (hasImage)
                            DockIconButton(
                              key: PageDetailKeys.overlayToggle,
                              icon: Icons.crop_free,
                              tooltip: overlayOn
                                  ? PageLabels.overlayOn
                                  : PageLabels.overlayOff,
                              toggled: overlayOn,
                              onPressed: _toggleOverlay,
                            ),
                          DockIconButton(
                            key: PageDetailKeys.edit,
                            icon: Icons.edit_outlined,
                            tooltip: PageLabels.editar,
                            enabled: items.isNotEmpty,
                            onPressed: () => _editOcr(items),
                          ),
                          DockIconButton(
                            key: PageDetailKeys.add,
                            icon: Icons.add,
                            tooltip: PageLabels.adicionar,
                            onPressed: () =>
                                const CaptureRoute().push<void>(context),
                          ),
                          DockIconButton(
                            key: DeletePageKeys.action,
                            icon: Icons.delete_outline,
                            tooltip: PageLabels.excluirPagina,
                            danger: true,
                            onPressed: _confirmDeletePage,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Overlay reader vs text-card page. Loading a path is still overlay;
  /// orphan paths fall back to cards after the header size read fails.
  bool get _isOverlayPage {
    final path = _sizedImagePath;
    if (path == null || path.isEmpty) {
      return false;
    }
    if (_imageResolved && _imageSize == null) {
      return false;
    }
    return true;
  }

  void _scheduleImageSize(String? imagePath) {
    if (imagePath == _sizedImagePath) {
      return;
    }
    _sizedImagePath = imagePath;
    final gen = ++_imageLoadGen;
    if (imagePath == null || imagePath.isEmpty) {
      _resolvedImagePath = null;
      _imageSize = null;
      _imageOrientation = 1;
      _imageResolved = true;
      return;
    }
    _resolvedImagePath = null;
    _imageSize = null;
    _imageOrientation = 1;
    _imageResolved = false;
    _loadImageSize(imagePath, gen);
  }

  Future<void> _loadImageSize(String imagePath, int gen) async {
    String? resolved;
    Size? size;
    var orientation = 1;
    try {
      resolved = await ref
          .read(pageImageStoreProvider)
          .resolvePageImagePath(imagePath);
      size = resolved == null ? null : await pageImagePixelSize(resolved);
      orientation = resolved == null
          ? 1
          : await pageImageExifOrientation(resolved);
    } catch (_) {
      // Keep persisted OCR usable when storage or image reads fail.
      resolved = null;
      size = null;
      orientation = 1;
    }
    if (!mounted || gen != _imageLoadGen) {
      return;
    }
    setState(() {
      _resolvedImagePath = resolved;
      _imageSize = size;
      _imageOrientation = orientation;
      _imageResolved = true;
    });
  }

  void _maybeApplyShot(List<OcrOverlayBox> boxes, bool hasImage) {
    if (!kOcrOverlayShotEnabled) {
      return;
    }
    if (!_didShotPrefs) {
      _didShotPrefs = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        ref
            .read(readerOcrOverlayProvider.notifier)
            .setEnabled(!kOcrOverlayShotForceOff);
      });
    }
    if (boxes.isEmpty || !hasImage) {
      return;
    }
    final select = kOcrOverlayShotSelectFirst && _selectedBoxId == null
        ? boxes.first.id
        : null;
    final hover =
        kOcrOverlayShotHoverSecond && boxes.length > 1 && _hoveredBoxId == null
        ? boxes[1].id
        : null;
    if (select == null && hover == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedBoxId ??= select;
        _hoveredBoxId ??= hover;
      });
    });
  }

  void _toggleOverlay() {
    final overlayOn = ref.read(readerOcrOverlayProvider);
    ref.read(readerOcrOverlayProvider.notifier).toggle();
    if (overlayOn) {
      _clearBox();
    }
  }

  void _cycleBox(List<OcrOverlayBox> boxes, int delta) {
    if (boxes.isEmpty) {
      return;
    }
    final ids = [for (final box in boxes) box.id];
    final current = _selectedBoxId;
    final from = current == null ? (delta > 0 ? -1 : 0) : ids.indexOf(current);
    final next = (from + delta) % ids.length;
    setState(() => _selectedBoxId = ids[next < 0 ? next + ids.length : next]);
  }

  void _openSelected(List<PageCrop> crops, List<OcrOverlayBox> boxes) {
    final id = _selectedBoxId;
    if (id == null) {
      return;
    }
    for (final box in boxes) {
      if (box.id == id) {
        _openBox(crops, box);
        return;
      }
    }
  }

  void _clearBox() {
    _lookupGeneration++;
    setState(() {
      _selectedBoxId = null;
      _session = null;
      _touch = null;
    });
  }

  void _openBox(List<PageCrop> crops, OcrOverlayBox box) {
    PageCrop? crop;
    for (final item in crops) {
      if (item.id == box.cropId) {
        crop = item;
        break;
      }
    }
    if (crop == null) {
      return;
    }
    setState(() => _selectedBoxId = box.id);
    _lookup(crop, 0, fromBox: box.text);
  }

  void _maybeAutoLookup(List<PageCrop> crops) {
    if (!kPageShotLookup || _didAutoLookup || crops.isEmpty) {
      return;
    }
    _didAutoLookup = true;
    final crop = crops.first;
    final index = crop.ocrText.indexOf('食べ');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _lookup(crop, index < 0 ? 0 : index);
    });
  }

  Future<void> _lookup(PageCrop crop, int tapIndex, {String? fromBox}) async {
    final generation = ++_lookupGeneration;
    final text = (fromBox != null && fromBox.isNotEmpty)
        ? fromBox
        : crop.ocrText;
    final startGuess = text.isEmpty
        ? 0
        : graphemeStart(
            text,
            tapIndex < 0
                ? 0
                : (tapIndex >= text.length ? text.length - 1 : tapIndex),
          );
    // A crop tap starts at 0. A leading colon is not a word, so the panel
    // would close the whole sentence. Land on the nearest kana or kanji.
    final index = japaneseIndexNear(text, startGuess) ?? startGuess;
    setState(() {
      _lookupLoading = true;
      _lookupError = null;
      _touch = _TouchRange(
        cropId: crop.id,
        start: index,
        end: graphemeEnd(text, index),
      );
    });
    try {
      final lookup = await ref.read(dictionaryLookupProvider.future);
      final states = await ref.read(listedWordStatesProvider.future);
      if (!mounted) {
        return;
      }
      final segmenter = ref.read(mecabSegmenterProvider);
      SegmentedAnalysis? analysis;
      if (segmenter.status == SegmenterStatus.ready) {
        try {
          final segmented = await ref.read(segmentedLookupProvider.future);
          analysis = await segmented
              .analyze(text)
              .timeout(const Duration(seconds: 1));
        } catch (_) {
          // Keep the previous longest-match lookup available.
        }
      }
      if (!mounted || generation != _lookupGeneration) return;
      final terms =
          analysis?.withStates(states) ?? lookup.phraseTerms(text, states);
      _liveTerms.value = terms;
      final selected = analysis?.at(index);
      final MorphTerm? selectedTerm = selected?.term;
      final result = selectedTerm == null
          ? lookup.findAt(text, tapIndex: index)
          : selected?.result;
      final tokens = analysis?.tokens ?? const <MorphToken>[];
      final nameContext =
          selectedTerm != null && indicatesName(selectedTerm, tokens);
      final personFirst =
          selectedTerm != null && personHonorificAfter(selectedTerm, tokens);
      final miss = result != null
          ? null
          : selectedTerm == null
          ? lookup.missAt(text, tapIndex: index)
          : (
              surface: selectedTerm.surface,
              start: selectedTerm.start,
              end: selectedTerm.end,
            );
      if (result == null && miss == null) {
        setState(() {
          _lookupLoading = false;
          _session = null;
        });
        if (!ShellLayout.isWide(context)) {
          showShellSnackBar(context, 'Nenhuma entrada no dicionário.');
        } else {
          setState(() => _lookupError = 'Nenhuma entrada no dicionário.');
        }
        return;
      }
      final surface = result?.surface ?? miss!.surface;
      final start = result?.start ?? miss!.start;
      final end = result?.end ?? miss!.end;
      final queryNames = nameContext || result == null;
      final session = _LookupSession(
        crop: crop,
        surface: surface,
        start: start,
        end: end,
        wordState: result == null
            ? states.ofLemma(surface)
            : states.ofSeq(result.selected.seq),
        sentence: text,
        result: result,
        terms: terms,
        namesPending: queryNames,
      );
      final snap = ValueNotifier(
        LookupSnapshot(result: result, namesPending: queryNames),
      );
      _lookupSnap?.dispose();
      _lookupSnap = snap;
      setState(() {
        _lookupLoading = false;
        _session = session;
        _touch = _TouchRange(cropId: crop.id, start: start, end: end);
      });
      if (queryNames) {
        unawaited(
          _fillNames(
            generation: generation,
            surface: surface,
            start: start,
            jmdict: result,
            nameContext: nameContext,
            personFirst: personFirst,
          ),
        );
      }
      if (analysis == null && segmenter.status == SegmenterStatus.ready) {
        _refreshTerms();
      }
      if (!ShellLayout.isWide(context) && !_isOverlayPage) {
        await showResolvingLookupSheet(
          context,
          live: snap,
          surface: surface,
          sentence: text,
          highlightStart: start,
          highlightEnd: end,
          wordState: session.wordState,
          terms: terms,
          termsListenable: _liveTerms,
          onKanjiTap: (literal) => showKanjiSheet(
            context,
            literal: literal,
            originPageId: widget.pageId,
          ),
          onSentenceTap: (index) {
            Navigator.of(context).pop();
            _lookup(crop, index, fromBox: fromBox);
          },
          onTermTap: (term) {
            Navigator.of(context).pop();
            _lookup(crop, term.start, fromBox: fromBox);
          },
          onAction: (action, entry) => _applyLookup(session, action, entry),
          onCustomAction: (action, note) =>
              _applyCustomLookup(session, action, note),
        );
        if (mounted && generation == _lookupGeneration) {
          setState(() {
            _session = null;
            _touch = null;
          });
        }
      }
    } catch (error) {
      if (!mounted || generation != _lookupGeneration) {
        return;
      }
      final message = error is DictionaryUnavailable
          ? PageLabels.dicionarioIndisponivel
          : PageLabels.consultaIndisponivel;
      setState(() {
        _lookupLoading = false;
        _lookupError = message;
      });
      if (!ShellLayout.isWide(context)) {
        showShellSnackBar(context, message);
      }
    }
  }

  Future<void> _fillNames({
    required int generation,
    required String surface,
    required int start,
    required LookupResult? jmdict,
    required bool nameContext,
    required bool personFirst,
  }) async {
    LookupResult? merged = jmdict;
    try {
      final names = await ref.read(jmnedictServiceProvider.future);
      if (!mounted || generation != _lookupGeneration) return;
      var hits = names?.byForm(surface) ?? const <DictEntry>[];
      if (personFirst) hits = placePersonNamesFirst(hits);
      merged = withNames(
        jmdict: jmdict,
        names: hits,
        nameContext: nameContext,
        surface: surface,
        start: start,
      );
    } catch (_) {
      merged = jmdict;
    }
    if (!mounted || generation != _lookupGeneration) return;
    final session = _session;
    _lookupSnap?.value = LookupSnapshot(result: merged, namesPending: false);
    if (session == null) return;
    setState(() {
      _session = session.copyWith(
        result: merged,
        clearResult: merged == null,
        namesPending: false,
      );
    });
  }

  Future<void> _applyLookup(
    _LookupSession session,
    LookupAction action,
    DictEntry entry,
  ) {
    if (entry.isName && action != LookupAction.save) return Future.value();
    return _commit(
      session: session,
      action: action,
      save: () {
        final words = ref.read(wordsRepositoryProvider);
        if (entry.isName) {
          return words.saveNameFromLookup(
            cropId: session.crop.id,
            jmnedictSeq: entry.seq.abs(),
            lemma: entry.lemma,
            reading: entry.reading,
          );
        }
        return words.saveFromLookup(
          cropId: session.crop.id,
          seq: entry.seq,
          lemma: entry.lemma,
          reading: entry.reading,
        );
      },
    );
  }

  Future<void> _applyCustomLookup(
    _LookupSession session,
    LookupAction action,
    String userNote,
  ) {
    return _commit(
      session: session,
      action: action,
      save: () {
        return ref
            .read(wordsRepositoryProvider)
            .saveCustomFromLookup(
              cropId: session.crop.id,
              surface: session.surface,
              userNote: userNote,
            );
      },
    );
  }

  Future<void> _commit({
    required _LookupSession session,
    required LookupAction action,
    required Future<String> Function() save,
  }) async {
    final wordId = await save();
    final cards = ref.read(flashcardsRepositoryProvider);
    switch (action) {
      case LookupAction.save:
        break;
      case LookupAction.learn:
        await cards.learn(wordId);
      case LookupAction.known:
        await cards.markKnown(wordId);
      case LookupAction.ignore:
        await cards.markIgnored(wordId);
    }
    ref.invalidate(listedWordStatesProvider);
    if (!mounted) {
      return;
    }
    final next = switch (action) {
      LookupAction.save => WordState.saved,
      LookupAction.learn => WordState.learning,
      LookupAction.known => WordState.known,
      LookupAction.ignore => WordState.ignored,
    };
    // Save on a protected word leaves learning/known/ignored as-is.
    final shown = session.wordState.isProtected && action == LookupAction.save
        ? session.wordState
        : next;
    if (!ShellLayout.isWide(context)) {
      _clearBox();
      return;
    }
    setState(() {
      _session = session.copyWith(
        wordState: shown,
        terms: [
          for (final term in session.terms)
            if (term.start == session.start && term.end == session.end)
              PhraseTerm(
                surface: term.surface,
                start: term.start,
                end: term.end,
                seq: term.seq,
                state: shown,
              )
            else
              term,
        ],
      );
    });
  }

  Future<void> _editOcr(List<PageCrop> crops) async {
    if (crops.isEmpty) {
      return;
    }
    final controllers = [
      for (final crop in crops) TextEditingController(text: crop.ocrText),
    ];
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return EnterConfirms(
          onConfirm: () => Navigator.of(dialogContext).pop(true),
          child: AlertDialog(
            key: PageDetailKeys.ocrEditor,
            title: const Text(PageLabels.editarOcrTitulo),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < crops.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      TextField(
                        controller: controllers[i],
                        minLines: 2,
                        maxLines: 6,
                        decoration: InputDecoration(
                          labelText: '${PageLabels.recorteN} ${i + 1}',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                key: PageDetailKeys.ocrEditorSave,
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text(PageLabels.salvarOcr),
              ),
            ],
          ),
        );
      },
    );
    final texts = [for (final controller in controllers) controller.text];
    for (final controller in controllers) {
      controller.dispose();
    }
    if (saved != true || !mounted) {
      return;
    }
    final repo = ref.read(pagesRepositoryProvider);
    for (var i = 0; i < crops.length; i++) {
      await repo.updateCropOcr(cropId: crops[i].id, ocrText: texts[i]);
    }
    ref.invalidate(pageCropsProvider(widget.pageId));
    if (mounted) _clearBox();
  }

  Future<void> _confirmDeletePage() async {
    final repo = ref.read(pagesRepositoryProvider);
    final count = await repo.exclusiveWordCount(widget.pageId);
    if (!mounted) {
      return;
    }
    final choice = await showDialog<PageDeleteChoice>(
      context: context,
      builder: (dialogContext) {
        return DeletePageDialog(exclusiveWordCount: count);
      },
    );
    if (!mounted || choice == null || choice == PageDeleteChoice.cancel) {
      return;
    }
    final imagePath = await repo.deletePage(
      pageId: widget.pageId,
      deleteExclusiveWords: choice == PageDeleteChoice.deleteWords,
    );
    await ref.read(pageImageStoreProvider).deleteStoredImage(imagePath);
    ref.invalidate(notebookListedWordsProvider);
    ref.read(reviewRevisionProvider.notifier).bump();
    if (!mounted) {
      return;
    }
    popTaskOrHome(context);
  }
}

class _PageImageBody extends ConsumerWidget {
  const _PageImageBody({
    required this.path,
    required this.imageSize,
    required this.crops,
    required this.boxes,
    required this.overlayOn,
    required this.onSelect,
    required this.onHover,
    this.selectedId,
    this.hoveredId,
  });

  final String path;
  final Size imageSize;
  final List<PageCrop> crops;
  final List<OcrOverlayBox> boxes;
  final bool overlayOn;
  final String? selectedId;
  final String? hoveredId;
  final ValueChanged<OcrOverlayBox> onSelect;
  final ValueChanged<OcrOverlayBox?> onHover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chip = OcrEngineChipData.of(crops.map((crop) => crop.engineId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chip != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OcrEngineChip(data: chip),
            ),
          ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              12,
              12,
              12 +
                  (ShellLayout.isWide(context)
                      ? ShellLayout.commandBarPaddingOf(context)
                      : 0),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final dest = containedDest(constraints.biggest, imageSize);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fromRect(
                      rect: dest,
                      child: PageImageView(
                        key: PageDetailKeys.image,
                        path: path,
                      ),
                    ),
                    if (overlayOn)
                      Positioned.fill(
                        child: OcrPageOverlay(
                          key: PageDetailKeys.overlay,
                          boxes: boxes,
                          imageSize: imageSize,
                          selectedId: selectedId,
                          hoveredId: hoveredId,
                          onSelect: onSelect,
                          onHover: onHover,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _PageOcrBody extends ConsumerWidget {
  const _PageOcrBody({
    required this.crops,
    required this.onTapCharacter,
    this.touch,
  });

  final List<PageCrop> crops;
  final _TouchRange? touch;
  final void Function(PageCrop crop, int index) onTapCharacter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (crops.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            PageLabels.nenhumOcr,
            textAlign: TextAlign.center,
            style: AppTypeScale.ui14.copyWith(color: context.tokens.text2),
          ),
        ),
      );
    }

    final lookup = ref.watch(dictionaryLookupProvider).asData?.value;
    final states =
        ref.watch(listedWordStatesProvider).asData?.value ??
        WordStateIndex.empty;
    final tokens = context.tokens;
    final wide = ShellLayout.isWide(context);
    final style = wide
        ? AppTypeScale.fraseLeitorDesktopJp
        : AppTypeScale.balaoPaginaMobileJp;

    final chip = OcrEngineChipData.of(crops.map((crop) => crop.engineId));

    return ListView(
      padding: ShellLayout.withSafePadding(
        context,
        const EdgeInsets.fromLTRB(20, 16, 20, 24),
      ),
      children: [
        if (chip != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OcrEngineChip(data: chip),
            ),
          ),
        for (final crop in crops)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                side: BorderSide(color: tokens.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _TappableOcrText(
                  text: crop.ocrText,
                  style: style,
                  tokens: tokens,
                  spans: _spansFor(ref, crop.ocrText, lookup, states),
                  touchStart: touch?.cropId == crop.id ? touch!.start : null,
                  touchEnd: touch?.cropId == crop.id ? touch!.end : null,
                  onTapCharacter: (index) => onTapCharacter(crop, index),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

List<OcrTokenSpan> _spansFor(
  WidgetRef ref,
  String text,
  DictionaryLookup? lookup,
  WordStateIndex states,
) {
  final analysis = ref.watch(segmentedAnalysisProvider(text)).asData?.value;
  if (analysis != null) {
    return spansFromTerms(text, analysis.withStates(states));
  }
  return lookup == null ? const [] : tokenizeOcr(text, lookup, states);
}

/// OCR string; tap position maps to a UTF-16 index for longest-cover lookup.
class _TappableOcrText extends StatefulWidget {
  const _TappableOcrText({
    required this.text,
    required this.style,
    required this.tokens,
    required this.spans,
    required this.onTapCharacter,
    this.touchStart,
    this.touchEnd,
  });

  final String text;
  final TextStyle style;
  final MangaJpTokens tokens;
  final List<OcrTokenSpan> spans;
  final int? touchStart;
  final int? touchEnd;
  final ValueChanged<int> onTapCharacter;

  @override
  State<_TappableOcrText> createState() => _TappableOcrTextState();
}

class _TappableOcrTextState extends State<_TappableOcrText> {
  void _onTapDown(TapDownDetails details) {
    final text = widget.text;
    if (text.isEmpty) {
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
    widget.onTapCharacter(index);
  }

  /// The laid-out [Text], including wrap and `textAlign`. A separate
  /// [TextPainter.layout] without `maxWidth` would measure one line.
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
    return Center(
      child: ClickablePhrase(
        onTapDown: _onTapDown,
        child: Text.rich(
          _span(),
          key: PageDetailKeys.ocrText,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  TextSpan _span() {
    final base = widget.style;
    final spans = widget.spans;
    if (spans.isEmpty) {
      return TextSpan(text: widget.text, style: base);
    }
    return TextSpan(
      style: base,
      children: [
        for (final token in spans)
          TextSpan(
            text: widget.text.substring(token.start, token.end),
            style: base.copyWith(
              color: widget.tokens.wordState(token.state.name),
              backgroundColor: _touched(token)
                  ? widget.tokens.overlaySelecaoToque
                  : null,
            ),
          ),
      ],
    );
  }

  bool _touched(OcrTokenSpan token) {
    final start = widget.touchStart;
    final end = widget.touchEnd;
    if (start == null || end == null) {
      return false;
    }
    return token.start < end && token.end > start;
  }
}

class _OverlayLookupPanel extends StatelessWidget {
  const _OverlayLookupPanel({
    required this.height,
    required this.onClose,
    required this.child,
  });

  final double height;
  final VoidCallback onClose;
  final Widget child;

  static const _dismissVelocity = 280.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheetReview),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SizedBox(
              height: AppTargets.dockTela,
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      key: LookupSheetKeys.handle,
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragEnd: (details) {
                        if ((details.primaryVelocity ?? 0) > _dismissVelocity) {
                          onClose();
                        }
                      },
                      child: Center(
                        child: Container(
                          width: 32,
                          height: 4,
                          decoration: BoxDecoration(
                            color: tokens.text3,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: LookupSheetKeys.close,
                    tooltip: PageLabels.fechar,
                    constraints: const BoxConstraints(
                      minWidth: AppTargets.min,
                      minHeight: AppTargets.min,
                    ),
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _LookupDrawer extends StatelessWidget {
  const _LookupDrawer({
    required this.loading,
    required this.error,
    required this.session,
    required this.originPageId,
    required this.onAction,
    required this.onCustomAction,
    this.onSentenceTap,
    this.onTermTap,
  });

  final bool loading;
  final String? error;
  final _LookupSession? session;
  final String originPageId;
  final Future<void> Function(
    _LookupSession session,
    LookupAction action,
    DictEntry entry,
  )
  onAction;
  final Future<void> Function(
    _LookupSession session,
    LookupAction action,
    String userNote,
  )
  onCustomAction;
  final void Function(_LookupSession session, int index)? onSentenceTap;
  final void Function(_LookupSession session, PhraseTerm term)? onTermTap;

  Widget sessionChild(BuildContext context) {
    return _body(context, context.tokens);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final body = _body(context, tokens);
    return ShellSidePanel(
      width: PageLayout.lookupDrawerWidth,
      child: Material(
        color: tokens.bg,
        child: Container(
          key: LookupSheetKeys.drawer,
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: tokens.border)),
          ),
          child: body,
        ),
      ),
    );
  }

  Widget _body(BuildContext context, MangaJpTokens tokens) {
    final session = this.session;
    if (loading && session == null) {
      return const Center(
        key: LookupSheetKeys.loading,
        child: CircularProgressIndicator(),
      );
    }
    if (error != null && session == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            error!,
            key: LookupSheetKeys.error,
            textAlign: TextAlign.center,
            style: AppTypeScale.ui14.copyWith(color: tokens.coral),
          ),
        ),
      );
    }
    if (session == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            PageLabels.toquePalavra,
            key: LookupSheetKeys.empty,
            textAlign: TextAlign.center,
            style: AppTypeScale.ui14.copyWith(color: tokens.text3),
          ),
        ),
      );
    }
    final result = session.result;
    if (result == null) {
      return LookupSheet.custom(
        surface: session.surface,
        sentence: session.lookupSentence,
        highlightStart: session.start,
        highlightEnd: session.end,
        wordState: session.wordState,
        namesPending: session.namesPending,
        terms: session.terms,
        onKanjiTap: (literal) => showKanjiSheet(
          context,
          literal: literal,
          originPageId: originPageId,
        ),
        onSentenceTap: onSentenceTap == null
            ? null
            : (index) => onSentenceTap!(session, index),
        onTermTap: onTermTap == null
            ? null
            : (term) => onTermTap!(session, term),
        onCustomAction: (action, note) => onCustomAction(session, action, note),
      );
    }
    return LookupSheet(
      result: result,
      sentence: session.lookupSentence,
      highlightStart: session.start,
      highlightEnd: session.end,
      wordState: session.wordState,
      namesPending: session.namesPending,
      terms: session.terms,
      onKanjiTap: (literal) =>
          showKanjiSheet(context, literal: literal, originPageId: originPageId),
      onSentenceTap: onSentenceTap == null
          ? null
          : (index) => onSentenceTap!(session, index),
      onTermTap: onTermTap == null ? null : (term) => onTermTap!(session, term),
      onAction: (action, entry) => onAction(session, action, entry),
      onCustomAction: (action, note) => onCustomAction(session, action, note),
    );
  }
}

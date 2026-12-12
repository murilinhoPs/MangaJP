import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shell/shell_layout.dart';
import '../../../core/shell/shell_nav.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/kanji.dart';
import '../../dictionary/data/dictionary_lookup.dart';
import '../../dictionary/data/jmdict_provider.dart';
import '../../dictionary/data/jmnedict_provider.dart';
import '../../dictionary/domain/dict_entry.dart';
import '../../dictionary/domain/name_word.dart';
import '../../dictionary/domain/lookup_result.dart';
import '../../dictionary/presentation/kanji_sheet.dart';
import '../../dictionary/presentation/lookup_sheet.dart';
import '../../flashcards/data/flashcards_repository.dart';
import '../../pages/domain/page_labels.dart';
import '../../words/data/words_repository.dart';
import '../../words/domain/word_state.dart';
import '../../words/domain/word_state_index.dart';
import 'notebook_controller.dart';
import 'notebook_labels.dart';

/// Keys for `/notebook/add` (typed search, word rows, kanji rows, custom).
abstract final class NotebookAddKeys {
  static const back = Key('notebook-add-back');
  static const field = Key('notebook-add-field');
  static const hint = Key('notebook-add-hint');
  static const miss = Key('notebook-add-miss');
  static const custom = Key('notebook-add-custom');
  static const error = Key('notebook-add-error');

  static Key word(int seq) => Key('notebook-add-word-$seq');

  static Key kanjiLiteral(String literal) => Key('notebook-add-kanji-$literal');
}

/// Caderno search that saves a word or kanji with no page (#139).
class NotebookAddPage extends ConsumerStatefulWidget {
  const NotebookAddPage({super.key});

  @override
  ConsumerState<NotebookAddPage> createState() => _NotebookAddPageState();
}

class _NotebookAddPageState extends ConsumerState<NotebookAddPage> {
  final TextEditingController _field = TextEditingController();
  WordStateIndex _states = WordStateIndex.empty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reloadStates());
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _reloadStates() async {
    final index = await ref.read(wordsRepositoryProvider).stateIndex();
    if (mounted) {
      setState(() => _states = index);
    }
  }

  Future<void> _applyDict(LookupAction action, DictEntry entry) async {
    final words = ref.read(wordsRepositoryProvider);
    if (entry.isName) {
      if (action != LookupAction.save) return;
      final wordId = await words.saveNameFromLookup(
        jmnedictSeq: entry.seq.abs(),
        lemma: entry.lemma,
        reading: entry.reading,
      );
      await _afterSave(LookupAction.save, wordId);
      return;
    }
    final wordId = await words.saveFromLookup(
      seq: entry.seq,
      lemma: entry.lemma,
      reading: entry.reading,
    );
    await _afterSave(action, wordId);
  }

  Future<void> _applyCustom(LookupAction action, String note) async {
    final wordId = await ref
        .read(wordsRepositoryProvider)
        .saveCustomFromLookup(surface: _field.text, userNote: note);
    await _afterSave(action, wordId);
  }

  Future<void> _afterSave(LookupAction action, String wordId) async {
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
    ref.invalidate(notebookListedWordsProvider);
    await _reloadStates();
  }

  Future<void> _openWord(LookupResult result, DictEntry entry) async {
    final focused = LookupResult(
      surface: result.surface,
      entries: result.entries,
      selectedSeq: entry.seq,
    );
    await showLookupSheet(
      context,
      result: focused,
      sentence: '',
      onKanjiTap: (literal) => showKanjiSheet(context, literal: literal),
      wordState: _states.ofSeq(entry.seq),
      onAction: (action, selected) => _applyDict(action, selected),
    );
  }

  Future<void> _openCustom(String surface) async {
    await showCustomLookupSheet(
      context,
      surface: surface,
      sentence: '',
      highlightStart: 0,
      highlightEnd: 0,
      wordState: _states.ofLemma(surface),
      onAction: (action, note) => _applyCustom(action, note),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = ShellLayout.isWide(context);
    final padH = wide ? 48.0 : 16.0;
    final query = _field.text;
    final dictionary = ref.watch(dictionaryLookupProvider);

    return Scaffold(
      backgroundColor: context.tokens.bg,
      appBar: AppBar(
        leading: BackButton(
          key: NotebookAddKeys.back,
          onPressed: () => popTaskOrHome(context),
        ),
        title: const Text(NotebookLabels.adicionar),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(padH, wide ? 8 : 4, padH, 0),
            child: TextField(
              key: NotebookAddKeys.field,
              controller: _field,
              autofocus: true,
              textInputAction: TextInputAction.search,
              style: AppTypeScale.ui14.copyWith(fontFamily: AppFonts.jp),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: NotebookLabels.addHint,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: _AddBody(
              query: query,
              dictionary: dictionary,
              states: _states,
              wide: wide,
              padH: padH,
              onWord: _openWord,
              onCustom: _openCustom,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddBody extends ConsumerWidget {
  const _AddBody({
    required this.query,
    required this.dictionary,
    required this.states,
    required this.wide,
    required this.padH,
    required this.onWord,
    required this.onCustom,
  });

  final String query;
  final AsyncValue<DictionaryLookup> dictionary;
  final WordStateIndex states;
  final bool wide;
  final double padH;
  final Future<void> Function(LookupResult result, DictEntry entry) onWord;
  final Future<void> Function(String surface) onCustom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typed = query.trim();
    if (typed.isEmpty) {
      return _Status(
        statusKey: NotebookAddKeys.hint,
        text: NotebookLabels.addHint,
        padH: padH,
      );
    }
    return dictionary.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _Status(
        statusKey: NotebookAddKeys.error,
        text: error is DictionaryUnavailable
            ? PageLabels.dicionarioIndisponivel
            : PageLabels.consultaIndisponivel,
        padH: padH,
      ),
      data: (lookup) {
        final result = lookup.lookupTerm(typed);
        final kanji = cjkIdeographsIn(typed);
        return ListView(
          padding: ShellLayout.withCommandBarPadding(
            context,
            EdgeInsets.fromLTRB(padH, 16, padH, wide ? 32 : 16),
          ),
          children: [
            if (result != null) ...[
              const _SectionLabel(NotebookLabels.tabWords),
              const SizedBox(height: 8),
              for (final entry in result.entries) ...[
                _WordRow(
                  entry: entry,
                  state: states.ofSeq(entry.seq),
                  onTap: () => onWord(result, entry),
                ),
                const SizedBox(height: 8),
              ],
            ] else
              ..._nameFallback(context, ref, typed),
            if (kanji.isNotEmpty) ...[
              const SizedBox(height: 16),
              const _SectionLabel(NotebookLabels.tabKanji),
              const SizedBox(height: 8),
              for (final literal in kanji) ...[
                _KanjiRow(literal: literal),
                const SizedBox(height: 8),
              ],
            ],
          ],
        );
      },
    );
  }

  List<Widget> _nameFallback(
    BuildContext context,
    WidgetRef ref,
    String typed,
  ) {
    final names = ref.watch(jmnedictServiceProvider);
    return names.when(
      loading: () => const [
        Text(
          NameWords.searching,
          key: NotebookAddKeys.miss,
          style: AppTypeScale.definicao,
        ),
      ],
      error: (error, _) => _customMiss(context, typed),
      data: (service) {
        final hits = service?.byForm(typed) ?? const <DictEntry>[];
        if (hits.isEmpty) return _customMiss(context, typed);
        final result = LookupResult(surface: typed, entries: hits);
        return [
          const _SectionLabel(NotebookLabels.tabWords),
          const SizedBox(height: 8),
          for (final entry in hits) ...[
            _WordRow(
              entry: entry,
              state: states.ofSeq(entry.seq),
              onTap: () => onWord(result, entry),
            ),
            const SizedBox(height: 8),
          ],
          _customButton(context, typed),
        ];
      },
    );
  }

  List<Widget> _customMiss(BuildContext context, String typed) {
    return [
      const Text(
        NotebookLabels.addMiss,
        key: NotebookAddKeys.miss,
        style: AppTypeScale.definicao,
      ),
      const SizedBox(height: 12),
      _customButton(context, typed),
    ];
  }

  Widget _customButton(BuildContext context, String typed) {
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton(
        key: NotebookAddKeys.custom,
        style: OutlinedButton.styleFrom(
          foregroundColor: context.tokens.text,
          minimumSize: const Size(44, 44),
          side: BorderSide(color: context.tokens.border),
        ),
        onPressed: () => onCustom(typed),
        child: const Text(NotebookLabels.addCustom),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({
    required this.statusKey,
    required this.text,
    required this.padH,
  });

  final Key statusKey;
  final String text;
  final double padH;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(padH, 24, padH, 0),
      child: Text(
        text,
        key: statusKey,
        style: AppTypeScale.definicao.copyWith(color: context.tokens.text2),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: AppTypeScale.mono10.copyWith(
        color: context.tokens.text3,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.entry,
    required this.state,
    required this.onTap,
  });

  final DictEntry entry;
  final WordState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = BorderRadius.circular(AppRadius.linha);
    final gloss = entry.isName
        ? (entry.nameTypes.isEmpty
              ? NameWords.label
              : entry.nameTypes.join(', '))
        : (entry.glosses.isEmpty ? null : entry.glosses.first);
    final nameWritings = entry.isName
        ? entry.kanjiForms.where((form) => form != entry.lemma).join('、')
        : '';
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: tokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: NotebookAddKeys.word(entry.seq),
        shape: RoundedRectangleBorder(borderRadius: radius),
        title: Text(entry.lemma, style: AppTypeScale.linhaCadernoJp),
        subtitle: Text.rich(
          TextSpan(
            style: AppTypeScale.ui14.copyWith(color: tokens.text2),
            children: [
              TextSpan(
                text: entry.reading,
                style: const TextStyle(fontFamily: AppFonts.jp),
              ),
              if (gloss != null) TextSpan(text: ' · $gloss'),
              if (nameWritings.isNotEmpty)
                TextSpan(
                  text: ' · $nameWritings',
                  style: const TextStyle(fontFamily: AppFonts.jp),
                ),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: state == WordState.unknown
            ? null
            : Text(
                NotebookLabels.state(state),
                style: AppTypeScale.metadados11.copyWith(
                  color: tokens.wordState(state.name),
                ),
              ),
        onTap: onTap,
      ),
    );
  }
}

class _KanjiRow extends StatelessWidget {
  const _KanjiRow({required this.literal});

  final String literal;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = BorderRadius.circular(AppRadius.linha);
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: tokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: NotebookAddKeys.kanjiLiteral(literal),
        shape: RoundedRectangleBorder(borderRadius: radius),
        title: Text(literal, style: AppTypeScale.linhaCadernoJp),
        onTap: () => showKanjiSheet(context, literal: literal),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/page_delete.dart';
import '../domain/page_labels.dart';

/// Keys for the Excluir página dialog.
abstract final class DeletePageKeys {
  static const dialog = Key('delete-page-dialog');
  static const count = Key('delete-page-count');
  static const sim = Key('delete-page-sim');
  static const nao = Key('delete-page-nao');
  static const cancelar = Key('delete-page-cancelar');
  static const action = Key('delete-page-action');
}

/// Three answers: Sim deletes exclusive words, Não keeps them, Cancelar
/// writes nothing. Sim is filled danger (#FF6A4D).
class DeletePageDialog extends StatelessWidget {
  const DeletePageDialog({super.key, required this.exclusiveWordCount});

  final int exclusiveWordCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AlertDialog(
      key: DeletePageKeys.dialog,
      title: const Text(PageLabels.excluirPagina),
      content: Text(
        '${pageDeleteExclusiveLabel(exclusiveWordCount)}\n\n'
        'Sim apaga a página e essas palavras, com cards e revisão. '
        'Palavra que também está em outra página fica.\n\n'
        'Não apaga a página e guarda a frase do balão na palavra.\n\n'
        'Cancelar não apaga nada.',
        key: DeletePageKeys.count,
      ),
      actions: [
        TextButton(
          key: DeletePageKeys.cancelar,
          style: TextButton.styleFrom(
            foregroundColor: tokens.text2,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            side: BorderSide.none,
          ),
          onPressed: () => Navigator.of(context).pop(PageDeleteChoice.cancel),
          child: const Text(PageLabels.cancelar),
        ),
        TextButton(
          key: DeletePageKeys.nao,
          style: TextButton.styleFrom(foregroundColor: tokens.danger),
          onPressed: () =>
              Navigator.of(context).pop(PageDeleteChoice.keepWords),
          child: const Text(PageLabels.nao),
        ),
        FilledButton(
          key: DeletePageKeys.sim,
          style: FilledButton.styleFrom(
            backgroundColor: tokens.danger,
            foregroundColor: tokens.onCoral,
            surfaceTintColor: Colors.transparent,
            side: BorderSide(color: tokens.danger),
          ),
          onPressed: () =>
              Navigator.of(context).pop(PageDeleteChoice.deleteWords),
          child: const Text(PageLabels.sim),
        ),
      ],
    );
  }
}

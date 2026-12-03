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

/// The page is deleted either way. [DeletePageKeys.sim] also deletes words
/// that exist only on this page (filled danger). [DeletePageKeys.nao] keeps
/// the words and stores the balloon sentence. Cancel writes nothing.
class DeletePageDialog extends StatelessWidget {
  const DeletePageDialog({super.key, required this.exclusiveWordCount});

  final int exclusiveWordCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AlertDialog(
      key: DeletePageKeys.dialog,
      title: const Text(PageLabels.excluirPaginaTitulo),
      content: Text(
        '${PageLabels.excluirPaginaCorpo}\n\n'
        '${pageDeleteExclusiveLabel(exclusiveWordCount)}\n'
        '${PageLabels.palavraDeOutraPaginaFica}',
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
          style: TextButton.styleFrom(
            foregroundColor: tokens.text,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            side: BorderSide.none,
          ),
          onPressed: () =>
              Navigator.of(context).pop(PageDeleteChoice.keepWords),
          child: const Text(PageLabels.manterPalavras),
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
          child: const Text(PageLabels.apagarPalavrasTambem),
        ),
      ],
    );
  }
}

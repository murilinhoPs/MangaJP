import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/theme/app_theme.dart';
import 'package:manga_jp/features/pages/domain/page_delete.dart';
import 'package:manga_jp/features/pages/presentation/delete_page_dialog.dart';

void main() {
  testWidgets('dialog shows the count and the three answers', (tester) async {
    PageDeleteChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () async {
                  choice = await showDialog<PageDeleteChoice>(
                    context: context,
                    builder: (_) =>
                        const DeletePageDialog(exclusiveWordCount: 3),
                  );
                },
                child: const Text('open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Excluir página?'), findsOneWidget);
    expect(
      find.textContaining(
        'A página será apagada. O que fazer com as palavras dela no Caderno?',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('3 palavras serão apagadas.'), findsOneWidget);
    expect(
      find.textContaining('Palavra que também está em outra página fica.'),
      findsOneWidget,
    );
    expect(find.textContaining('Não apaga a página'), findsNothing);
    expect(find.text('Apagar palavras também'), findsOneWidget);
    expect(find.text('Manter palavras'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('Sim'), findsNothing);
    expect(find.text('Não'), findsNothing);

    final sim = tester.widget<FilledButton>(find.byKey(DeletePageKeys.sim));
    final style = sim.style!.backgroundColor!.resolve({});
    expect(style, AppColors.danger);

    await tester.tap(find.byKey(DeletePageKeys.cancelar));
    await tester.pumpAndSettle();
    expect(choice, PageDeleteChoice.cancel);
  });

  testWidgets(
    'Manter palavras and Apagar palavras também return their choices',
    (tester) async {
      PageDeleteChoice? naoChoice;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () async {
                    naoChoice = await showDialog<PageDeleteChoice>(
                      context: context,
                      builder: (_) =>
                          const DeletePageDialog(exclusiveWordCount: 0),
                    );
                  },
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Nenhuma palavra será apagada.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(DeletePageKeys.nao));
      await tester.pumpAndSettle();
      expect(naoChoice, PageDeleteChoice.keepWords);

      await tester.pumpWidget(const SizedBox.shrink());
      PageDeleteChoice? simChoice;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () async {
                    simChoice = await showDialog<PageDeleteChoice>(
                      context: context,
                      builder: (_) =>
                          const DeletePageDialog(exclusiveWordCount: 1),
                    );
                  },
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 palavra será apagada.'), findsOneWidget);
      await tester.tap(find.byKey(DeletePageKeys.sim));
      await tester.pumpAndSettle();
      expect(simChoice, PageDeleteChoice.deleteWords);
    },
  );
}

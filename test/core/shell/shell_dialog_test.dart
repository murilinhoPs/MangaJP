import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/shell/shell_dialog.dart';

void main() {
  Future<void> openDialog(
    WidgetTester tester,
    ValueChanged<bool?> onResult,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result = await showDialog<bool>(
                  context: context,
                  builder: (context) => EnterConfirms(
                    onConfirm: () => Navigator.pop(context, true),
                    child: Focus(
                      autofocus: true,
                      child: AlertDialog(
                        title: const Text('Confirmar?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancelar'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Confirmar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
                onResult(result);
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('Enter confirms without a focused button', (tester) async {
    bool? result;
    await openDialog(tester, (value) => result = value);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('Tab to Cancelar and Enter cancels', (tester) async {
    bool? result;
    await openDialog(tester, (value) => result = value);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus!.context!
          .findAncestorWidgetOfExactType<TextButton>()
          ?.child,
      isA<Text>().having((text) => text.data, 'label', 'Cancelar'),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('holding Enter does not repeat confirmation on a second dialog', (
    tester,
  ) async {
    bool? firstResult;
    bool? secondResult;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                firstResult = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => EnterConfirms(
                    onConfirm: () => Navigator.pop(dialogContext, true),
                    child: const Focus(
                      autofocus: true,
                      child: AlertDialog(title: Text('Primeiro?')),
                    ),
                  ),
                );
                if (!context.mounted || firstResult != true) {
                  return;
                }
                secondResult = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => EnterConfirms(
                    onConfirm: () => Navigator.pop(dialogContext, true),
                    child: const Focus(
                      autofocus: true,
                      child: AlertDialog(title: Text('Segundo?')),
                    ),
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(firstResult, isTrue);
    expect(find.text('Segundo?'), findsOneWidget);

    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(secondResult, isNull);
    expect(find.text('Segundo?'), findsOneWidget);
  });
}

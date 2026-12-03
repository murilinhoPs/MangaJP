import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/shell/shell_layout.dart';
import 'package:manga_jp/core/shell/shell_snackbar.dart';
import 'package:manga_jp/core/theme/app_theme.dart';

void main() {
  testWidgets('the notice floats above the command bar', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: CommandBarInset(
          bottom: ShellLayout.commandBarClearance,
          child: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () => showShellSnackBar(context, 'Chave salva.'),
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.behavior, SnackBarBehavior.floating);
    expect(
      (bar.margin! as EdgeInsets).bottom,
      ShellLayout.commandBarClearance + 8,
    );
    expect(find.text('Chave salva.'), findsOneWidget);
  });
}

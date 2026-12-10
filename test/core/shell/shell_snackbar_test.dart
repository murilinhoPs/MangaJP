import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
    final margin = bar.margin! as EdgeInsets;
    expect(margin.left, ShellLayout.railWidth + 16);
    expect(margin.bottom, ShellLayout.commandBarClearance + 8);
    expect(find.text('Chave salva.'), findsOneWidget);
  });

  testWidgets('the notice clears the phone dock on a task screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/review',
      routes: [
        GoRoute(
          path: '/review',
          builder: (context, _) {
            return Scaffold(
              body: TextButton(
                onPressed: () => showShellSnackBar(context, 'Aviso.'),
                child: const Text('open'),
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    final margin =
        tester.widget<SnackBar>(find.byType(SnackBar)).margin! as EdgeInsets;
    expect(margin.left, 16);
    expect(margin.bottom, 8 + AppTargets.dockTela + 8 + 8);
  });

  testWidgets('the notice clears the phone nav cards off a task screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, _) {
            return Scaffold(
              body: TextButton(
                onPressed: () => showShellSnackBar(context, 'Aviso.'),
                child: const Text('open'),
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    final margin =
        tester.widget<SnackBar>(find.byType(SnackBar)).margin! as EdgeInsets;
    expect(margin.bottom, 8 + AppTargets.navCards + 8 + 8);
  });
}

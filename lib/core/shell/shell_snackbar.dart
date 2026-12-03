import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_targets.dart';
import 'shell_layout.dart';

/// Floating notice that sits above the command bar, the phone dock, or the
/// home indicator. A fixed snackbar paints over that chrome.
void showShellSnackBar(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 4),
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    return;
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(16, 0, 16, shellSnackBarBottom(context)),
      duration: duration,
    ),
  );
}

/// Bottom margin so the notice clears whatever owns the bottom edge.
double shellSnackBarBottom(BuildContext context) {
  final command = ShellLayout.commandBarPaddingOf(context);
  final safe = MediaQuery.paddingOf(context).bottom;
  if (command > 0) {
    return command + 8;
  }
  final path = GoRouter.maybeOf(context)?.state.uri.path ?? '';
  if (!ShellLayout.isWide(context) && ShellLayout.isTask(path)) {
    return 8 + AppTargets.dockTela + 8 + safe + 8;
  }
  return 8 + safe;
}

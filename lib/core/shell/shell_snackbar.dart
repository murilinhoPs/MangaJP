import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_targets.dart';
import 'shell_layout.dart';

/// Floating notice that sits above the command bar, the phone dock, or the
/// nav cards, and stays out of the desktop rail. A fixed snackbar paints
/// over that chrome.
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
      margin: shellSnackBarMargin(context),
      duration: duration,
    ),
  );
}

/// Insets so the notice clears the rail, the command bar, the dock, or the
/// phone nav cards. [ShellLayout.commandBarPaddingOf] wins when the bar
/// published a clearance.
EdgeInsets shellSnackBarMargin(BuildContext context) {
  final wide = ShellLayout.isWide(context);
  final left = wide ? ShellLayout.railWidth + 16 : 16.0;
  return EdgeInsets.fromLTRB(left, 0, 16, shellSnackBarBottom(context));
}

/// Bottom margin so the notice clears whatever owns the bottom edge.
double shellSnackBarBottom(BuildContext context) {
  final command = ShellLayout.commandBarPaddingOf(context);
  final safe = MediaQuery.paddingOf(context).bottom;
  if (command > 0) {
    return command + 8;
  }
  if (ShellLayout.isWide(context)) {
    return 8 + safe;
  }
  final path = GoRouter.maybeOf(context)?.state.uri.path ?? '';
  final chrome = ShellLayout.isTask(path)
      ? AppTargets.dockTela
      : AppTargets.navCards;
  return 8 + chrome + 8 + safe + 8;
}

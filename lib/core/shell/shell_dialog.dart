import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'shell_layout.dart';

/// Enter confirms a dialog unless a text field has focus.
///
/// The confirm button should also set `autofocus: true`, so the first Enter
/// lands on that button. A dialog with more than one proceed action (delete
/// page) must not use this: Enter would have to guess.
class EnterConfirms extends StatelessWidget {
  const EnterConfirms({
    super.key,
    required this.onConfirm,
    required this.child,
  });

  final VoidCallback onConfirm;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): _ConfirmDialogIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): _ConfirmDialogIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _ConfirmDialogIntent: CallbackAction<_ConfirmDialogIntent>(
            onInvoke: (_) {
              if (ShellShortcuts.isTyping) {
                return null;
              }
              onConfirm();
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }
}

class _ConfirmDialogIntent extends Intent {
  const _ConfirmDialogIntent();
}

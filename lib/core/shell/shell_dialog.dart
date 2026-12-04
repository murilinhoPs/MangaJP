import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'shell_layout.dart';

/// Enter confirms a dialog unless a text field or button has focus.
///
/// Focused buttons receive their normal activation instead. A dialog with more
/// than one proceed action (delete page) must not use this: Enter would have
/// to guess.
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
        SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
            _ConfirmDialogIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false):
            _ConfirmDialogIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _ConfirmDialogIntent: CallbackAction<_ConfirmDialogIntent>(
            onInvoke: (_) {
              if (ShellShortcuts.isTyping) {
                return null;
              }
              final focusContext = FocusManager.instance.primaryFocus?.context;
              var buttonFocused = focusContext?.widget is ButtonStyleButton;
              focusContext?.visitAncestorElements((element) {
                if (element.widget is ButtonStyleButton) {
                  buttonFocused = true;
                  return false;
                }
                return true;
              });
              if (buttonFocused && focusContext != null) {
                Actions.maybeInvoke(focusContext, const ActivateIntent());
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

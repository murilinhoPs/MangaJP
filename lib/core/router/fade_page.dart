import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

/// Opacity only. The previous route stays put; this one fades over it.
///
/// [opaque] stays true so the route underneath is dropped once the fade
/// finishes. A solid [MangaJpTokens.bg] keeps transparent children from
/// showing the page below mid-transition.
Page<void> fadePage(
  BuildContext context, {
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    child: ColoredBox(color: context.tokens.bg, child: child),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
  );
}

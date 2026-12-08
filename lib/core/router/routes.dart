import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:manga_jp/core/shell/shell_layout.dart';

import '../../features/capture/domain/incoming_image.dart';
import '../../features/capture/presentation/capture_page.dart';
import '../../features/flashcards/presentation/deck_page.dart';
import '../../features/home/presentation/home_page.dart';
import '../../features/notebook/presentation/notebook_add_page.dart';
import '../../features/notebook/presentation/notebook_kanji_page.dart';
import '../../features/notebook/presentation/notebook_page.dart';
import '../../features/notebook/presentation/notebook_word_page.dart';
import '../../features/pages/presentation/page_detail_page.dart';
import '../../features/pages/presentation/pages_list_page.dart';
import '../../features/review/presentation/review_exit_guard.dart';
import '../../features/review/presentation/review_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../shell/app_chrome.dart';
import '../widgets/app_scaffold.dart';
import 'fade_page.dart';
import 'opaque_cupertino_page.dart';

part 'routes.g.dart';

@TypedShellRoute<AppChromeRoute>(
  routes: <TypedRoute<RouteData>>[
    TypedStatefulShellRoute<AppShellRoute>(
      branches: <TypedStatefulShellBranch<StatefulShellBranchData>>[
        TypedStatefulShellBranch<HomeBranch>(
          routes: <TypedRoute<RouteData>>[
            TypedGoRoute<HomeRoute>(path: '/home'),
          ],
        ),
        TypedStatefulShellBranch<NotebookBranch>(
          routes: <TypedRoute<RouteData>>[
            TypedGoRoute<NotebookRoute>(
              path: '/notebook',
              routes: <TypedRoute<RouteData>>[
                TypedGoRoute<NotebookAddRoute>(path: 'add'),
                TypedGoRoute<NotebookWordRoute>(path: 'word/:id'),
                TypedGoRoute<NotebookKanjiRoute>(path: 'kanji/:char'),
              ],
            ),
          ],
        ),
      ],
    ),
    TypedGoRoute<PageDetailRoute>(path: '/pages/:id'),
    TypedGoRoute<PagesRoute>(path: '/pages'),
    TypedGoRoute<ReviewRoute>(path: '/review'),
    TypedGoRoute<CaptureRoute>(path: '/capture'),
    TypedGoRoute<SettingsRoute>(path: '/settings'),
    TypedGoRoute<DeckRoute>(path: '/deck'),
    TypedGoRoute<MoreRoute>(path: '/more'),
  ],
)
class AppChromeRoute extends ShellRouteData {
  const AppChromeRoute();

  @override
  Widget builder(BuildContext context, GoRouterState state, Widget navigator) {
    return AppChrome(child: navigator);
  }
}

class AppShellRoute extends StatefulShellRouteData {
  const AppShellRoute();

  @override
  Page<void> pageBuilder(
    BuildContext context,
    GoRouterState state,
    StatefulNavigationShell navigationShell,
  ) {
    return fadePage(
      context,
      key: state.pageKey,
      child: AppScaffold(navigationShell: navigationShell),
    );
  }
}

class HomeBranch extends StatefulShellBranchData {
  const HomeBranch();
}

class NotebookBranch extends StatefulShellBranchData {
  const NotebookBranch();
}

class HomeRoute extends GoRouteData with $HomeRoute {
  const HomeRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const HomePage();
  }
}

/// `/pages` history list (F21). Home **Capturas recentes** stays the cap of 6.
class PagesRoute extends GoRouteData with $PagesRoute {
  const PagesRoute();

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return fadePage(context, key: state.pageKey, child: const PagesListPage());
  }
}

class PageDetailRoute extends GoRouteData with $PageDetailRoute {
  const PageDetailRoute({required this.id});

  final String id;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return ShellLayout.isWide(context)
        ? fadePage(
            context,
            key: state.pageKey,
            child: PageDetailPage(pageId: id),
          )
        : opaqueCupertinoPage(
            context,
            key: state.pageKey,
            child: PageDetailPage(pageId: id),
          );
  }
}

class ReviewRoute extends GoRouteData with $ReviewRoute {
  const ReviewRoute();

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    final guard = ProviderScope.containerOf(context)
        .read(reviewExitGuardProvider);
    return ShellLayout.isWide(context)
        ? fadePage(context, key: state.pageKey, child: const ReviewPage())
        : opaqueCupertinoPage(
            context,
            key: state.pageKey,
            allowPopGestureWhenBlocked: true,
            restorer: guard.popRestorer,
            child: const ReviewPage(),
          );
  }

  @override
  Future<bool> onExit(BuildContext context, GoRouterState state) {
    return confirmLeaveReviewIfNeeded(context);
  }
}

class NotebookRoute extends GoRouteData with $NotebookRoute {
  const NotebookRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return const NotebookPage();
  }
}

class NotebookAddRoute extends GoRouteData with $NotebookAddRoute {
  const NotebookAddRoute();

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return opaqueCupertinoPage(
      context,
      key: state.pageKey,
      child: const NotebookAddPage(),
    );
  }
}

class NotebookWordRoute extends GoRouteData with $NotebookWordRoute {
  const NotebookWordRoute({required this.id});

  final String id;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return opaqueCupertinoPage(
      context,
      key: state.pageKey,
      child: NotebookWordPage(wordId: id),
    );
  }
}

class NotebookKanjiRoute extends GoRouteData with $NotebookKanjiRoute {
  const NotebookKanjiRoute({required this.char});

  /// Normalized `saved_kanji.literal`, URL-encoded in the path.
  final String char;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return opaqueCupertinoPage(
      context,
      key: state.pageKey,
      child: NotebookKanjiPage(char: char),
    );
  }
}

/// Deep-link shim: `/more` (Mais) now opens Ajustes.
class MoreRoute extends GoRouteData with $MoreRoute {
  const MoreRoute();

  @override
  String? redirect(BuildContext context, GoRouterState state) => '/settings';
}

class CaptureRoute extends GoRouteData with $CaptureRoute {
  const CaptureRoute({this.$extra});

  /// Share / gallery / test fixture. Not a URL param (bytes are not serializable).
  final IncomingImage? $extra;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return opaqueCupertinoPage(
      context,
      key: state.pageKey,
      child: CapturePage(image: $extra),
    );
  }
}

class SettingsRoute extends GoRouteData with $SettingsRoute {
  const SettingsRoute();

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return fadePage(context, key: state.pageKey, child: const SettingsPage());
  }
}

class DeckRoute extends GoRouteData with $DeckRoute {
  const DeckRoute();

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) {
    return fadePage(context, key: state.pageKey, child: const DeckPage());
  }
}

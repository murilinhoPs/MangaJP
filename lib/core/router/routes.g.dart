// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'routes.dart';

// **************************************************************************
// GoRouterGenerator
// **************************************************************************

List<RouteBase> get $appRoutes => [$appChromeRoute];

RouteBase get $appChromeRoute => ShellRouteData.$route(
  factory: $AppChromeRouteExtension._fromState,
  routes: [
    StatefulShellRouteData.$route(
      factory: $AppShellRouteExtension._fromState,
      branches: [
        StatefulShellBranchData.$branch(
          routes: [
            GoRouteData.$route(
              path: '/home',
              hasOverriddenOnExit: false,
              factory: $HomeRoute._fromState,
            ),
          ],
        ),
        StatefulShellBranchData.$branch(
          routes: [
            GoRouteData.$route(
              path: '/notebook',
              hasOverriddenOnExit: false,
              factory: $NotebookRoute._fromState,
              routes: [
                GoRouteData.$route(
                  path: 'add',
                  hasOverriddenOnExit: false,
                  factory: $NotebookAddRoute._fromState,
                ),
                GoRouteData.$route(
                  path: 'word/:id',
                  hasOverriddenOnExit: false,
                  factory: $NotebookWordRoute._fromState,
                ),
                GoRouteData.$route(
                  path: 'kanji/:char',
                  hasOverriddenOnExit: false,
                  factory: $NotebookKanjiRoute._fromState,
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    GoRouteData.$route(
      path: '/pages/:id',
      hasOverriddenOnExit: false,
      factory: $PageDetailRoute._fromState,
    ),
    GoRouteData.$route(
      path: '/pages',
      hasOverriddenOnExit: false,
      factory: $PagesRoute._fromState,
    ),
    GoRouteData.$route(
      path: '/review',
      hasOverriddenOnExit: true,
      factory: $ReviewRoute._fromState,
    ),
    GoRouteData.$route(
      path: '/capture',
      hasOverriddenOnExit: false,
      factory: $CaptureRoute._fromState,
    ),
    GoRouteData.$route(
      path: '/settings',
      hasOverriddenOnExit: false,
      factory: $SettingsRoute._fromState,
    ),
    GoRouteData.$route(
      path: '/deck',
      hasOverriddenOnExit: false,
      factory: $DeckRoute._fromState,
    ),
    GoRouteData.$route(
      path: '/more',
      hasOverriddenOnExit: false,
      factory: $MoreRoute._fromState,
    ),
  ],
);

extension $AppChromeRouteExtension on AppChromeRoute {
  static AppChromeRoute _fromState(GoRouterState state) =>
      const AppChromeRoute();
}

extension $AppShellRouteExtension on AppShellRoute {
  static AppShellRoute _fromState(GoRouterState state) => const AppShellRoute();
}

mixin $HomeRoute on GoRouteData {
  static HomeRoute _fromState(GoRouterState state) => const HomeRoute();

  @override
  String get location => GoRouteData.$location('/home');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NotebookRoute on GoRouteData {
  static NotebookRoute _fromState(GoRouterState state) => const NotebookRoute();

  @override
  String get location => GoRouteData.$location('/notebook');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NotebookAddRoute on GoRouteData {
  static NotebookAddRoute _fromState(GoRouterState state) =>
      const NotebookAddRoute();

  @override
  String get location => GoRouteData.$location('/notebook/add');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NotebookWordRoute on GoRouteData {
  static NotebookWordRoute _fromState(GoRouterState state) =>
      NotebookWordRoute(id: state.pathParameters['id']!);

  NotebookWordRoute get _self => this as NotebookWordRoute;

  @override
  String get location =>
      GoRouteData.$location('/notebook/word/${Uri.encodeComponent(_self.id)}');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $NotebookKanjiRoute on GoRouteData {
  static NotebookKanjiRoute _fromState(GoRouterState state) =>
      NotebookKanjiRoute(char: state.pathParameters['char']!);

  NotebookKanjiRoute get _self => this as NotebookKanjiRoute;

  @override
  String get location => GoRouteData.$location(
    '/notebook/kanji/${Uri.encodeComponent(_self.char)}',
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $PageDetailRoute on GoRouteData {
  static PageDetailRoute _fromState(GoRouterState state) =>
      PageDetailRoute(id: state.pathParameters['id']!);

  PageDetailRoute get _self => this as PageDetailRoute;

  @override
  String get location =>
      GoRouteData.$location('/pages/${Uri.encodeComponent(_self.id)}');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $PagesRoute on GoRouteData {
  static PagesRoute _fromState(GoRouterState state) => const PagesRoute();

  @override
  String get location => GoRouteData.$location('/pages');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ReviewRoute on GoRouteData {
  static ReviewRoute _fromState(GoRouterState state) => const ReviewRoute();

  @override
  String get location => GoRouteData.$location('/review');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $CaptureRoute on GoRouteData {
  static CaptureRoute _fromState(GoRouterState state) =>
      CaptureRoute($extra: state.extra as IncomingImage?);

  CaptureRoute get _self => this as CaptureRoute;

  @override
  String get location => GoRouteData.$location('/capture');

  @override
  void go(BuildContext context) => context.go(location, extra: _self.$extra);

  @override
  Future<T?> push<T>(BuildContext context) =>
      context.push<T>(location, extra: _self.$extra);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location, extra: _self.$extra);

  @override
  void replace(BuildContext context) =>
      context.replace(location, extra: _self.$extra);
}

mixin $SettingsRoute on GoRouteData {
  static SettingsRoute _fromState(GoRouterState state) => const SettingsRoute();

  @override
  String get location => GoRouteData.$location('/settings');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $DeckRoute on GoRouteData {
  static DeckRoute _fromState(GoRouterState state) => const DeckRoute();

  @override
  String get location => GoRouteData.$location('/deck');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $MoreRoute on GoRouteData {
  static MoreRoute _fromState(GoRouterState state) => const MoreRoute();

  @override
  String get location => GoRouteData.$location('/more');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

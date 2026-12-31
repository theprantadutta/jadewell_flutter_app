import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/account/account_screen.dart';
import 'screens/cleared/cleared_screen.dart';
import 'screens/daily/daily_screen.dart';
import 'screens/dev_gallery/dev_gallery_screen.dart';
import 'screens/developer/developer_screen.dart';
import 'screens/friends/friends_screen.dart';
import 'screens/game/game_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/leaderboard/leaderboard_screen.dart';
import 'screens/legal/legal_screen.dart';
import 'screens/more_games/more_games_screen.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/settings/language_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/stats/stats_screen.dart';
import 'screens/store/store_screen.dart';

/// Route paths. Navigate with `context.go(AppRoutes.home)` /
/// `context.push(AppRoutes.game('turtle'))`.
abstract final class AppRoutes {
  static const splash = '/';

  /// The tutorial, replayed from Settings → How to play.
  static const howToPlay = '/how-to-play';

  /// The tutorial on first run; it ends on the starter board [layoutId].
  static String firstRunTutorial(String layoutId) => '$howToPlay?board=$layoutId';
  static const home = '/home';

  /// Home, opened on the collection.
  static const collection = '$home?view=collection';
  static String game(String layoutId) => '/game/$layoutId';
  static const dailyPlay = '/daily/play';
  static String cleared(String layoutId) => '/cleared/$layoutId';
  static const daily = '/daily';
  static const leaderboard = '/leaderboard';
  static const stats = '/stats';
  static const settings = '/settings';
  static const store = '/store';

  /// The store with the entry point for `iap_view` / `iap_dismiss` `source`.
  static String storeFrom(String source) => '$store?source=$source';
  static const account = '/account';
  static const friends = '/friends';
  static String legal(LegalDoc doc) => '/legal/${doc.name}';

  /// The owner's other games (docs/CROSS_PROMO.md); `source` feeds
  /// `more_games` `opened`.
  static const language = '/settings/language';
  static const moreGames = '/more-games';
  static const developer = '/developer';
  static String moreGamesFrom(String source) => '$moreGames?source=$source';
  static const devGallery = '/dev/gallery';
}

final rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createAppRouter({List<NavigatorObserver> observers = const []}) => GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: AppRoutes.splash,
  observers: observers,
  routes: [
    GoRoute(path: AppRoutes.splash, name: 'splash', pageBuilder: (_, s) => _fade(s, const SplashScreen())),
    GoRoute(
      path: AppRoutes.howToPlay,
      name: 'howToPlay',
      builder: (_, s) => OnboardingScreen(firstBoard: s.uri.queryParameters['board']),
    ),
    GoRoute(
      path: AppRoutes.home,
      name: 'home',
      pageBuilder: (_, s) => _fade(s, HomeScreen(collection: s.uri.queryParameters['view'] == 'collection')),
    ),
    GoRoute(
      path: '/game/:layoutId',
      name: 'game',
      builder: (_, s) => GameScreen(layoutId: s.pathParameters['layoutId']!),
    ),
    GoRoute(
      path: AppRoutes.dailyPlay,
      name: 'dailyPlay',
      builder: (_, _) => const GameScreen(layoutId: '', daily: true),
    ),
    GoRoute(
      path: '/cleared/:layoutId',
      name: 'cleared',
      builder: (_, s) => ClearedScreen(layoutId: s.pathParameters['layoutId']!),
    ),
    GoRoute(path: AppRoutes.daily, name: 'daily', builder: (_, _) => const DailyScreen()),
    GoRoute(path: AppRoutes.leaderboard, name: 'leaderboard', builder: (_, _) => const LeaderboardScreen()),
    GoRoute(path: AppRoutes.stats, name: 'stats', builder: (_, _) => const StatsScreen()),
    GoRoute(path: AppRoutes.settings, name: 'settings', builder: (_, _) => const SettingsScreen()),
    GoRoute(path: AppRoutes.language, name: 'language', builder: (_, _) => const LanguageScreen()),
    GoRoute(
      path: AppRoutes.store,
      name: 'store',
      builder: (_, s) => StoreScreen(source: s.uri.queryParameters['source'] ?? 'direct'),
    ),
    GoRoute(
      path: AppRoutes.developer,
      name: 'developer',
      builder: (_, s) => DeveloperScreen(version: s.extra as String?),
    ),
    GoRoute(path: AppRoutes.account, name: 'account', builder: (_, _) => const AccountScreen()),
    GoRoute(path: AppRoutes.friends, name: 'friends', builder: (_, _) => const FriendsScreen()),
    GoRoute(
      path: '/legal/:doc',
      name: 'legal',
      builder: (_, s) => LegalScreen(doc: LegalDoc.fromName(s.pathParameters['doc'])),
    ),
    // Screen name `more_games` (screen_view, docs/ANALYTICS.md).
    GoRoute(
      path: AppRoutes.moreGames,
      name: 'more_games',
      builder: (_, s) => MoreGamesScreen(source: s.uri.queryParameters['source'] ?? 'direct'),
    ),
    if (kDebugMode)
      GoRoute(path: AppRoutes.devGallery, name: 'devGallery', builder: (_, _) => const DevGalleryScreen()),
  ],
);

/// 200 ms cross-fade (SPLASH.md handoff: splash → home).
CustomTransitionPage<void> _fade(GoRouterState state, Widget child) => CustomTransitionPage<void>(
  key: state.pageKey,
  name: state.name,
  child: child,
  transitionDuration: const Duration(milliseconds: 200),
  reverseTransitionDuration: const Duration(milliseconds: 200),
  transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
);

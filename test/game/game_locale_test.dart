import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_controller.dart';
import 'package:jadewell_flutter_app/state/game/game_launch.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_view_state.dart';
import 'package:jadewell_flutter_app/ui/board/board_tile.dart';
import 'package:jadewell_flutter_app/ui/l10n/generated/app_localizations.dart';
import 'package:jadewell_flutter_app/ui/router.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_modals.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_widgets.dart';
import 'package:jadewell_flutter_app/ui/theme/jw_theme.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart' as material_ui show GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import '../screens/meta_checks.dart' show caseL10n, overflowCases, setTextScale;
import '../ui/golden_helpers.dart';

/// Serves `assets/` from disk so the real catalogue loads without the
/// platform channel.
class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

Future<void> _wait(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Pumps the turtle board in [locale] and returns its controller.
Future<(GameController, GameViewState Function())> _pumpTurtle(
  WidgetTester tester,
  Locale locale, {
  Size size = const Size(390, 844),
  Brightness brightness = Brightness.light,
}) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: AppRoutes.game('turtle'),
    routes: [
      GoRoute(
        path: '/game/:layoutId',
        builder: (_, s) => GameScreen(layoutId: s.pathParameters['layoutId']!),
      ),
      GoRoute(
        path: '/:a',
        builder: (_, s) => Scaffold(body: Text('route:${s.uri}')),
      ),
      GoRoute(
        path: '/:a/:b',
        builder: (_, s) => Scaffold(body: Text('route:${s.uri}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(AssetCatalogueRepository(bundle: _DiskBundle())),
        progressRepositoryProvider.overrideWithValue(MemoryProgressRepository()),
        gameSeedSourceProvider.overrideWithValue(() => 42),
        gameDealerProvider.overrideWithValue(
          (layout, seed, parMs) async => GameState.newGame(layout, seed, parMs: parMs),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: locale,
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          ...material_ui.GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildJwThemeData(brightness, cursive: JwTheme.isCursive(locale)),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await _wait(tester, 50);
  }
  await _wait(tester, 2200); // the board's entry
  final container = ProviderScope.containerOf(tester.element(find.byType(GameScreen)));
  const launch = GameLaunch.layout('turtle');
  return (
    container.read(gameControllerProvider(launch).notifier),
    () => container.read(gameControllerProvider(launch)),
  );
}

List<Offset> _tileCentres(WidgetTester tester) => [
  for (final t in tester.widgetList<BoardTile>(find.byType(BoardTile))) tester.getCenter(find.byWidget(t)),
];

Finder _knob(int i) => find.descendant(of: find.byType(GameTool).at(i), matching: find.byType(ClayPressable));

void main() {
  setUpAll(loadJwFonts);

  // The game HUD, hint toast, shuffle dialog and pause card in every
  // translation: no overflow at the narrow phone and the tablet.
  for (final c in overflowCases(english: const {})) {
    testWidgets('game HUD · ${c.tag}: no overflow', (tester) async {
      setTextScale(tester, c.scale);
      final l = caseL10n(c);
      final (ctrl, state) = await _pumpTurtle(tester, c.locale, size: c.size, brightness: c.brightness!);
      expect(state().phase, GamePhase.playing);
      for (var i = 0; i < 4; i++) {
        final (a, b) = findHint(state().game!)!;
        ctrl
          ..tap(a)
          ..tap(b);
        await _wait(tester, 300);
      }
      expect(tester.takeException(), isNull);
      // Hint toast.
      await tester.tap(_knob(0));
      await _wait(tester, 900);
      expect(state().hint, isNotNull);
      expect(tester.takeException(), isNull);
      await _wait(tester, 1400);
      // Shuffle confirmation, cancelled.
      await tester.tap(_knob(2));
      await _wait(tester, 500);
      expect(find.text(l.gameShuffleTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Undo's label is the same word in some languages.
      await tester.tap(find.text(l.commonCancel).last);
      await _wait(tester, 400);
      // Pause card.
      await tester.tap(find.byType(GameTimerPill));
      await _wait(tester, 600);
      expect(find.byType(PausedCard), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  // Arabic lays the screen out right to left, but the board is geometry: the
  // same tiles sit in the same places and real taps land on them.

  testWidgets('the board does not mirror in Arabic and taps still match tiles', (tester) async {
    final (_, enState) = await _pumpTurtle(tester, const Locale('en'));
    expect(enState().phase, GamePhase.playing);
    final enCentres = _tileCentres(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));

    final (_, state) = await _pumpTurtle(tester, const Locale('ar'));
    expect(Directionality.of(tester.element(find.byType(GameScreen))), TextDirection.rtl);
    expect(state().phase, GamePhase.playing);
    final arCentres = _tileCentres(tester);
    expect(arCentres, hasLength(enCentres.length));
    // Within a point: the Arabic tool labels are a hair taller, which
    // may shrink the board by a fraction of one.
    for (var i = 0; i < arCentres.length; i++) {
      expect(arCentres[i].dx, closeTo(enCentres[i].dx, 1), reason: 'tile $i x');
      expect(arCentres[i].dy, closeTo(enCentres[i].dy, 1), reason: 'tile $i y');
    }

    // Two real taps on a free matching pair clear it.
    final (a, b) = findHint(state().game!)!;
    final tiles = tester.widgetList<BoardTile>(find.byType(BoardTile)).toList();
    await tester.tap(find.byWidget(tiles[a]));
    await _wait(tester, 200);
    await tester.tap(find.byWidget(tiles[b]));
    await _wait(tester, 900);
    expect(state().game!.tilesMatched, 2);
    expect(state().game!.remaining.contains(a), isFalse);
    expect(state().game!.remaining.contains(b), isFalse);

    // The HUD is translated (no English tool labels).
    expect(find.textContaining('Hint'), findsNothing);
    expect(find.textContaining('تلميح'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

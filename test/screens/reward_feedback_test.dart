import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_controller.dart';
import 'package:jadewell_flutter_app/state/game/game_launch.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/l10n/generated/app_localizations.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_widgets.dart';
import 'package:jadewell_flutter_app/ui/theme/jw_theme.dart';
import 'package:jadewell_flutter_app/ui/widgets/reward_toast.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart' as material_ui show GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import '../ui/golden_helpers.dart';
import 'home/screen_harness.dart';
import 'meta_checks.dart' show caseL10n, overflowCases, setTextScale;

/// A tapped rewarded offer always ends in the reward or in a message with the
/// true reason; an offer that cannot be kept is not made.
class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

Future<void> _wait(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Widget _app(Widget home, {Locale locale = const Locale('en'), Brightness brightness = Brightness.dark}) =>
    MaterialApp.router(
      routerConfig: GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => home)],
      ),
      locale: locale,
      localizationsDelegates: [
        AppLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        ...material_ui.GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildJwThemeData(brightness, cursive: JwTheme.isCursive(locale)),
    );

Future<(GameController, RecordingAnalytics)> _pumpBoard(WidgetTester tester, InstantAdService ads) async {
  tester.view
    ..physicalSize = const Size(390, 844) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final analytics = RecordingAnalytics();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(AssetCatalogueRepository(bundle: _DiskBundle())),
        progressRepositoryProvider.overrideWithValue(MemoryProgressRepository()),
        analyticsProvider.overrideWithValue(analytics),
        adServiceProvider.overrideWithValue(ads),
        gameSeedSourceProvider.overrideWithValue(() => 42),
        gameDealerProvider.overrideWithValue(
          (layout, seed, parMs) async => GameState.newGame(layout, seed, parMs: parMs),
        ),
      ],
      child: _app(const GameScreen(layoutId: 'turtle')),
    ),
  );
  await _wait(tester, 2700);
  final container = ProviderScope.containerOf(tester.element(find.byType(GameScreen)));
  final c = container.read(gameControllerProvider(const GameLaunch.layout('turtle')).notifier);
  GameState game() => container.read(gameControllerProvider(const GameLaunch.layout('turtle'))).game!;
  while (game().freeHintsLeft > 0) {
    // One hint per pair: the same pair again would not cost another.
    c.useHint();
    final (a, b) = findHint(game())!;
    c
      ..tap(a)
      ..tap(b);
  }
  while (c.shuffleWithCredit()) {}
  await _wait(tester, 2400);
  return (c, analytics);
}

Finder _knob(int i) => find.descendant(of: find.byType(GameTool).at(i), matching: find.byType(ClayPressable));

Future<void> _leave(WidgetTester tester) async {
  await _wait(tester, 5000); // the toast's timers
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(loadJwFonts);

  const messages = {
    RewardResult.offline: "You're offline. Check your connection and try again.",
    RewardResult.unavailable: 'No video right now. Try again in a moment.',
    RewardResult.closedEarly: 'The video closed early, so there was no reward.',
    RewardResult.dayLimit: "That's all the videos for today. More tomorrow.",
  };

  for (final (tool, offer) in const [(0, 'Out of free hints'), (2, 'Out of free shuffles')]) {
    for (final MapEntry(key: failure, value: message) in messages.entries) {
      testWidgets('$offer: ${failure.name} is explained', (tester) async {
        await _pumpBoard(tester, InstantAdService(reward: false, failure: failure));
        await tester.tap(_knob(tool));
        await _wait(tester, 500);
        expect(find.text(offer), findsOneWidget);
        await tester.tap(find.text('Watch video'));
        await _wait(tester, 700);
        expect(find.text(offer), findsNothing);
        expect(find.text(message), findsOneWidget);
        await _wait(tester, 2800);
        expect(find.text(message), findsOneWidget, reason: 'long enough to read');
        await _leave(tester);
      });
    }

    for (final plus in const [false, true]) {
      testWidgets('$offer, plus=$plus: at the limit it says so and offers nothing', (tester) async {
        final ads = InstantAdService(plus: plus)..boardHelpLimit = RewardResult.boardLimit;
        final (_, analytics) = await _pumpBoard(tester, ads);
        await tester.tap(_knob(tool));
        await _wait(tester, 700);
        expect(find.text(offer), findsNothing);
        expect(find.text("That's all the extra help for this board"), findsOneWidget);
        expect(ads.shown, isEmpty);
        expect(analytics.events.where((e) => e.$1 == AnalyticsEvents.rewardOffer).single.$2['result'], 'limit');
        await _leave(tester);
      });
    }
  }

  testWidgets('Plus: "Show hint" shows the hint', (tester) async {
    final (c, _) = await _pumpBoard(tester, InstantAdService(plus: true));
    await tester.tap(_knob(0));
    await _wait(tester, 500);
    await tester.tap(find.text('Show hint'));
    await _wait(tester, 700);
    expect(find.text('Out of free hints'), findsNothing);
    expect(find.text('This pair is ready'), findsOneWidget);
    expect(c.helpLimit, isNull);
    await _leave(tester);
  });

  for (final c in overflowCases()) {
    testWidgets('every reward message fits · ${c.tag}', (tester) async {
      setTextScale(tester, c.scale);
      tester.view
        ..physicalSize = c.size * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      late BuildContext context;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (ctx) {
              context = ctx;
              return const SizedBox.expand();
            },
          ),
          locale: c.locale,
          brightness: c.brightness ?? Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();
      final l = caseL10n(c);
      for (final result in RewardResult.values.where((r) => !r.granted)) {
        showRewardToast(context, result, notApplied: l.gameShuffleFailed);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final text = find.descendant(of: find.byType(JwToast), matching: find.byType(RichText)).last;
        expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse, reason: result.name);
        expect(tester.takeException(), isNull);
      }
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
    });
  }
}

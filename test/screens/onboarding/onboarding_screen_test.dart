import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jadewell_flutter_app/data/models/settings.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/audio/audio_service.dart';
import 'package:jadewell_flutter_app/platform/haptics/haptic_service.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/board/board_tile.dart';
import 'package:jadewell_flutter_app/ui/board/board_view.dart';
import 'package:jadewell_flutter_app/ui/board/tile/tile_face_spec.dart';
import 'package:jadewell_flutter_app/ui/screens/onboarding/onboarding_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/onboarding/practice_game.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../home/screen_harness.dart';
import '../meta_checks.dart' show harnessLocale, translatedLocales;
import 'tutorial_helpers.dart';

class _BrokenSettings extends MemorySettingsRepository {
  @override
  Future<void> write(AppSettings settings) async => throw StateError('disk full');
}

void main() {
  setUpAll(loadJwFonts);
  final faces = TileFaceSpec.parse(File(TileFaceSpec.assetPath).readAsStringSync());
  final nextKey = find.byKey(const ValueKey('onboarding-next'));
  final skipKey = find.byKey(const ValueKey('onboarding-skip'));

  Future<(MemorySettingsRepository, RecordingAnalytics)> pump(
    WidgetTester tester, {
    required bool firstRun,
    MemorySettingsRepository? repo,
    Future<List<TileFaceSpec>> Function()? load,
  }) async {
    final settings = repo ?? MemorySettingsRepository();
    final analytics = RecordingAnalytics();
    await pumpScreen(
      tester,
      initial: firstRun ? '/how-to-play' : '/settings',
      screens: {
        '/settings': (context) => Scaffold(
          body: Center(
            child: TextButton(onPressed: () => context.push('/how-to-play'), child: const Text('settings')),
          ),
        ),
        '/how-to-play': (_) => OnboardingScreen(firstBoard: firstRun ? 'seedling' : null),
      },
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        analyticsProvider.overrideWithValue(analytics),
        onboardingFacesProvider.overrideWith((ref) => load?.call() ?? Future.value(faces)),
      ],
    );
    if (!firstRun) await tester.tap(find.text('settings'));
    await settle(tester);
    return (settings, analytics);
  }

  bool nextEnabled(WidgetTester tester) => tester.widget<JwButton>(nextKey).onPressed != null;

  List<Map<String, Object>> named(RecordingAnalytics a, String event) => [
    for (final e in a.events)
      if (e.$1 == event) e.$2,
  ];

  group('first run', () {
    testWidgets('every lesson by tapping, then the starter board', (tester) async {
      final (settings, analytics) = await pump(tester, firstRun: true);
      final container = ProviderScope.containerOf(tester.element(find.byType(OnboardingScreen)));
      // Saved already: an app closed halfway never shows it again.
      expect((await settings.read()).onboardingDone, isTrue);

      expect(find.text('LESSON 01 / 04'), findsOneWidget);
      expect(board(tester).hint, isNotNull, reason: 'the pair glows from the start');
      expect(board(tester).tapCue, isNotNull);
      expect(nextEnabled(tester), isFalse);
      await matchPair(tester);
      expect(find.text('Well done!'), findsOneWidget);
      expect(nextEnabled(tester), isTrue);

      await tester.tap(nextKey);
      await settle(tester);
      expect(find.text('LESSON 02 / 04'), findsOneWidget);
      await matchPair(tester);
      expect(nextEnabled(tester), isFalse);
      await matchPair(tester);
      await matchPair(tester);
      expect(board(tester).game.isCleared, isTrue);
      expect(nextEnabled(tester), isTrue);

      await tester.tap(nextKey);
      await settle(tester);
      expect(find.text('Flowers and seasons'), findsOneWidget);
      await matchPair(tester);
      await matchPair(tester);

      await tester.tap(nextKey);
      await settle(tester);
      expect(find.text('LESSON 04 / 04'), findsOneWidget);
      expect(find.text('Play first board'), findsOneWidget);
      await tester.tap(nextKey);
      await settle(tester);
      expect(find.text('route:/game/seedling'), findsOneWidget);
      expect(container.read(tutorialFinishedProvider), isTrue);

      expect(named(analytics, AnalyticsEvents.onboardingStep), [
        for (var i = 1; i <= 4; i++) {'flow': 'tutorial', 'step': i},
      ]);
      expect(named(analytics, AnalyticsEvents.onboardingComplete), [
        {'flow': 'tutorial', 'step': 4, 'skipped': false},
      ]);
      expect(analytics.names, isNot(contains(AnalyticsEvents.howToPlayOpen)));
      expect(analytics.names, isNot(contains(AnalyticsEvents.layoutStart)));
    });

    testWidgets('Skip goes to the starter board and leaves its coach on', (tester) async {
      final (settings, analytics) = await pump(tester, firstRun: true);
      final container = ProviderScope.containerOf(tester.element(find.byType(OnboardingScreen)));
      expect(tester.getSize(skipKey).height, greaterThanOrEqualTo(48));
      await tester.tap(skipKey);
      await settle(tester);
      expect(find.text('route:/game/seedling'), findsOneWidget);
      expect((await settings.read()).onboardingDone, isTrue);
      expect(container.read(tutorialFinishedProvider), isFalse);
      expect(named(analytics, AnalyticsEvents.onboardingComplete), [
        {'flow': 'tutorial', 'step': 1, 'skipped': true},
      ]);
    });

    testWidgets('system Back: the lesson before, then the starter board, never out of the app', (tester) async {
      final (_, analytics) = await pump(tester, firstRun: true);
      await matchPair(tester);
      await tester.tap(nextKey);
      await settle(tester);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await settle(tester);
      expect(find.text('LESSON 01 / 04'), findsOneWidget);
      expect(nextEnabled(tester), isTrue, reason: 'already done once');
      expect(await tester.binding.handlePopRoute(), isTrue);
      await settle(tester);
      expect(find.text('route:/game/seedling'), findsOneWidget);
      expect(named(analytics, AnalyticsEvents.onboardingStep), hasLength(2), reason: 'going back logs nothing');
      expect(named(analytics, AnalyticsEvents.onboardingComplete).single['skipped'], isTrue);
    });

    testWidgets('settings that cannot be saved do not stop it', (tester) async {
      await pump(tester, firstRun: true, repo: _BrokenSettings());
      expect(tester.takeException(), isNull);
      await tester.tap(skipKey);
      await settle(tester);
      expect(find.text('route:/game/seedling'), findsOneWidget);
    });

    testWidgets('tiles that cannot load never hold the player', (tester) async {
      await pump(tester, firstRun: true, load: () async => throw StateError('no asset'));
      expect(find.byType(BoardView), findsNothing);
      expect(nextEnabled(tester), isTrue);
    });
  });

  group('from Settings', () {
    testWidgets('replays, and Got it goes back', (tester) async {
      final (settings, analytics) = await pump(tester, firstRun: false);
      for (final matches in [1, 3, 2]) {
        for (var i = 0; i < matches; i++) {
          await matchPair(tester);
        }
        await tester.tap(nextKey);
        await settle(tester);
      }
      expect(find.text('Got it'), findsOneWidget);
      await tester.tap(nextKey);
      await settle(tester);
      expect(find.text('settings'), findsOneWidget);
      expect((await settings.read()).onboardingDone, isFalse);
      expect(analytics.events.single.$1, AnalyticsEvents.howToPlayOpen);
      expect(analytics.events.single.$2, {'source': 'settings'});
    });

    testWidgets('Close leaves from any lesson; Back goes one lesson at a time', (tester) async {
      await pump(tester, firstRun: false);
      await matchPair(tester);
      await tester.tap(nextKey);
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('LESSON 01 / 04'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('settings'), findsOneWidget);

      await tester.tap(find.text('settings'));
      await settle(tester);
      await matchPair(tester);
      await tester.tap(nextKey);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('onboarding-close')));
      await settle(tester);
      expect(find.text('settings'), findsOneWidget);
    });
  });

  testWidgets('a blocked tile stays, and the line says why', (tester) async {
    await pump(tester, firstRun: true);
    await matchPair(tester);
    await tester.tap(nextKey);
    await settle(tester);
    // An end of the row: its lower half shows under the tile resting on it.
    final end = tester.getRect(tileAt(0));
    await tester.tapAt(end.bottomCenter - const Offset(0, 14));
    await settle(tester);
    expect(find.text('Another tile is on top of this one.'), findsOneWidget);
    await tester.tap(tileAt(1));
    await settle(tester);
    expect(find.text('This tile is closed in on both sides.'), findsOneWidget);
    expect(board(tester).game.tilesMatched, 0);
    await matchPair(tester);
    expect(find.text('Tap two matching free tiles'), findsOneWidget);
  });

  testWidgets('the pair glows again after 6 idle seconds', (tester) async {
    await pump(tester, firstRun: true);
    await matchPair(tester);
    await tester.tap(nextKey);
    await settle(tester);
    await matchPair(tester);
    expect(board(tester).hint, isNull);
    await tester.pump(PracticeGame.idle);
    await tester.pump();
    expect(board(tester).hint, isNotNull);
  });

  testWidgets('Hint, Undo and Shuffle work on the practice tiles', (tester) async {
    await pump(tester, firstRun: true);
    for (final matches in [1, 3, 2]) {
      for (var i = 0; i < matches; i++) {
        await matchPair(tester);
      }
      await tester.tap(nextKey);
      await settle(tester);
    }
    expect(find.textContaining('$kFreeHintsPerBoard'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('onboarding-hint')));
    await tester.pump();
    expect(board(tester).hint, isNotNull);
    await tester.pump(const Duration(seconds: 3));
    expect(board(tester).hint, isNull);
    await matchPair(tester);
    expect(board(tester).game.tilesMatched, 2);
    await tester.tap(find.byKey(const ValueKey('onboarding-undo')));
    await settle(tester);
    expect(board(tester).game.tilesMatched, 0);
    await tester.tap(find.byKey(const ValueKey('onboarding-shuffle')));
    await settle(tester);
    expect(board(tester).game.shufflesUsed, 1);
    // Cleared: fresh tiles arrive.
    await matchPair(tester);
    await matchPair(tester);
    await settle(tester, 2500);
    expect(find.byType(BoardTile), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  // The smallest phone supported, with its status and navigation bars.
  for (final locale in [const Locale('en'), ...translatedLocales]) {
    testWidgets('nothing scrolls on 360 × 720 with system bars ($locale)', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 24 * 3, bottom: 48 * 3);
      harnessLocale = locale;
      addTearDown(() => harnessLocale = null);
      await pumpScreen(
        tester,
        initial: '/how',
        size: const Size(360, 720),
        screens: {'/how': (_) => const OnboardingScreen(firstBoard: 'seedling')},
        overrides: [
          settingsRepositoryProvider.overrideWithValue(MemorySettingsRepository()),
          analyticsProvider.overrideWithValue(RecordingAnalytics()),
          onboardingFacesProvider.overrideWith((ref) async => faces),
        ],
      );
      await settle(tester);
      for (final (page, matches) in [1, 3, 2, 0].indexed) {
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: find.byType(OnboardingScreen), matching: find.byType(Scrollable)).first,
        );
        expect(scroll.position.maxScrollExtent, 0, reason: 'lesson ${page + 1}');
        final tile = tester.getSize(find.byType(BoardTile).first).width;
        final drawn = tester.getRect(find.byType(BoardTile).first).width;
        if (page < 3) expect(drawn, greaterThanOrEqualTo(48), reason: 'lesson ${page + 1} tile ($tile at 1x)');
        for (var i = 0; i < matches; i++) {
          await matchPair(tester);
        }
        if (page < 3) await tester.tap(nextKey);
        await settle(tester);
      }
      expect(tester.takeException(), isNull);
    });
  }

  test('every practice board can be cleared, and only in the taught order on the stack', () {
    for (final lesson in TutorialLesson.values) {
      final g = lesson.deal();
      // The faces are listed in the engine's own order.
      expect(g.layout.positions, lesson.positions, reason: lesson.name);
      expect(solve(g.layout, g.faces), isA<SolveSolvable>(), reason: lesson.name);
    }
    final stack = TutorialLesson.free.deal();
    expect(stack.availableMoves, [(4, 5)]);
    expect(stack.layout.coveredBy(0), [4]);
    expect(stack.layout.coveredBy(1), isEmpty);
    const audio = NoOpAudio();
    const haptics = NoOpHaptics();
    final game = PracticeGame(TutorialLesson.free, audio: audio, haptics: haptics);
    addTearDown(game.dispose);
    game.tap(1);
    expect(game.blocked, BlockedWhy.closedIn);
    game.tap(0);
    expect(game.blocked, BlockedWhy.covered);
  });
}

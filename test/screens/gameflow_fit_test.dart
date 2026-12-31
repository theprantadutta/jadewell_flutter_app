import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/settings.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_view_state.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/board/board_view.dart';
import 'package:jadewell_flutter_app/ui/board/tile/tile_face_spec.dart';
import 'package:jadewell_flutter_app/ui/l10n/generated/app_localizations.dart';
import 'package:jadewell_flutter_app/ui/screens/cleared/cleared_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_modals.dart';
import 'package:jadewell_flutter_app/ui/screens/onboarding/onboarding_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/splash/splash_screen.dart';
import 'package:jadewell_flutter_app/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/golden_helpers.dart' show loadJwFonts;
import 'home/screen_harness.dart';
import 'meta_checks.dart' show harnessLocale, localeSizes, maybeShot, tabletShots, translatedLocales;
import 'onboarding/tutorial_helpers.dart' show matchPair, settle;

/// The game-flow screens (splash, onboarding, game modals, cleared) must lay
/// out without overflow on the phone frame (390 × 844) and the tablet
/// (Tab A9, ≈ 600 × 1005), at text scale 1.0 and 1.3, in both themes. Any
/// overflow is a FlutterError, which fails the test.
const _sizes = [Size(360, 780), Size(390, 844), Size(509, 853)];
const _scales = [1.0, 1.3];

void _forEachConfig(void Function(String name, Size size, double scale, Brightness b, Locale locale) body) {
  for (final size in _sizes) {
    for (final scale in _scales) {
      for (final b in Brightness.values) {
        body('${size.width.toInt()}x${size.height.toInt()} @$scale ${b.name}', size, scale, b, const Locale('en'));
      }
    }
  }
  // Every translation at the narrow phone and the tablet.
  for (final locale in translatedLocales) {
    for (final size in localeSizes.values) {
      for (final scale in _scales) {
        for (final b in Brightness.values) {
          body(
            '${locale.languageCode} ${size.width.toInt()}x${size.height.toInt()} @$scale ${b.name}',
            size,
            scale,
            b,
            locale,
          );
        }
      }
    }
  }
}

/// Text scale and locale for the rest of the test; returns the locale's strings.
AppLocalizations _configure(WidgetTester tester, double scale, Locale locale) {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  harnessLocale = locale;
  addTearDown(() => harnessLocale = null);
  return lookupAppLocalizations(locale);
}

Future<void> _settle(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// With `JW_SHOTS=tablet`, the English tablet cases also write a screenshot.
bool _tabletShot(Size size, double scale, Locale locale) =>
    tabletShots && size.width == 509 && scale == 1 && locale.languageCode == 'en';

class _FixedCleared extends LastClearedController {
  _FixedCleared(this.result);
  final ClearedResult result;
  @override
  ClearedResult? build() => result;
}

/// [id] outside the translated catalogue keeps [name] as is (a long name).
ClearedResult _result({required String name, required bool newBest, int stars = 3, String id = 'turtle'}) =>
    ClearedResult(
      layoutId: id,
      layoutName: name,
      chapterId: 'classics',
      chapterName: 'Classics',
      tileCount: 144,
      isDaily: false,
      stats: ClearStats(
        elapsedMs: 4087000,
        hintsUsed: 12,
        shufflesUsed: 1,
        rewardedShuffles: 0,
        undos: 3,
        longestStreak: 144,
        tilesMatched: 144,
        parMs: 360000,
        stars: stars,
      ),
      stars: stars,
      isNewBest: newBest,
      previousBestMs: newBest ? 4300000 : 4000000,
      firstClear: !newBest,
    );

void main() {
  setUpAll(loadJwFonts);
  final faces = TileFaceSpec.parse(File(TileFaceSpec.assetPath).readAsStringSync());

  _forEachConfig((name, size, scale, brightness, locale) {
    testWidgets('game modals fit ($name)', (tester) async {
      final l = _configure(tester, scale, locale);
      Future<RewardResult> watch() async => RewardResult.earned;
      final modals = <(Widget, bool)>[
        (PausedCard(time: '1:08:12', meta: l.gamePausedMeta('Butterfly Garden', l.chapterNameCreatures, 144)), false),
        (const NoMovesSheet(tilesLeft: 144, canUndo: true), true),
        (const ShuffleConfirmDialog(tilesLeft: 144, freeLeft: 2), false),
        (
          RewardOfferSheet(title: l.gameRewardHintTitle, body: l.gameRewardHintBody, watch: watch, icon: JwIcons.hint),
          true,
        ),
        (
          RewardOfferSheet(
            title: l.gameRewardShuffleTitle,
            body: l.gameRewardShuffleBody,
            watch: watch,
            icon: JwIcons.shuffle,
          ),
          true,
        ),
        // With the quiet "Get Plus · no videos" link, and the Plus variant.
        (
          RewardOfferSheet(
            title: l.gameRewardHintTitle,
            body: l.gameRewardHintBody,
            watch: watch,
            icon: JwIcons.hint,
            onGetPlus: () {},
          ),
          true,
        ),
        (
          RewardOfferSheet(
            title: l.gameRewardShuffleTitle,
            body: l.gameRewardPlusShuffleBody,
            watch: watch,
            icon: JwIcons.shuffle,
            plusLabel: l.gameRewardPlusShuffle,
          ),
          true,
        ),
        // Second chance (no moves left) and the Plus unlock wording.
        (
          RewardOfferSheet(
            title: l.gameSecondChanceTitle,
            body: l.gameSecondChanceBody,
            watch: watch,
            icon: JwIcons.sparkle,
          ),
          true,
        ),
        (const QuitDialog(), false),
      ];
      for (final (i, (modal, bottom)) in modals.indexed) {
        await pumpScreen(
          tester,
          initial: '/m',
          size: size,
          brightness: brightness,
          screens: {
            // The same placement as showGameModal.
            '/m': (_) => Material(
              type: MaterialType.transparency,
              child: SafeArea(
                child: bottom
                    ? Align(alignment: Alignment.bottomCenter, child: modal)
                    : Center(child: SingleChildScrollView(child: modal)),
              ),
            ),
          },
          overrides: const [],
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        if (_tabletShot(size, scale, locale)) await maybeShot(tester, 'modal_${i}_${brightness.name}', depth: 2);
      }
    });

    testWidgets('rewarded intro sheet fits ($name)', (tester) async {
      final l = _configure(tester, scale, locale);
      await pumpScreen(
        tester,
        initial: '/m',
        size: size,
        brightness: brightness,
        screens: {
          '/m': (_) => Material(
            type: MaterialType.transparency,
            child: SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: RewardedIntroSheet(
                  title: l.clearedHeadStartTitle,
                  body: l.clearedHeadStartBody,
                  icon: JwIcons.hint,
                  watch: () async => RewardResult.unavailable,
                ),
              ),
            ),
          ),
        },
        overrides: const [],
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('cleared screen fits ($name)', (tester) async {
      final l = _configure(tester, scale, locale);
      for (final r in [
        _result(name: 'Butterfly Garden Extended Edition', newBest: true, id: 'garden'),
        _result(name: 'Turtle', newBest: false, stars: 2),
      ]) {
        await pumpScreen(
          tester,
          initial: '/cleared/${r.layoutId}',
          size: size,
          brightness: brightness,
          screens: {'/cleared/${r.layoutId}': (_) => ClearedScreen(layoutId: r.layoutId)},
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(testCatalogue())),
            progressRepositoryProvider.overrideWithValue(MemoryProgressRepository()),
            adServiceProvider.overrideWithValue(InstantAdService(reward: false)),
            analyticsProvider.overrideWithValue(RecordingAnalytics()),
            lastClearedProvider.overrideWith(() => _FixedCleared(r)),
          ],
        );
        // The whole beat sheet, then the Head start sheet on top.
        await _settle(tester, ClearedBeats.end + 1200);
        expect(find.text(l.clearedBoardTitle), findsOneWidget);
        // Everything shows at once; only large text on a small phone scrolls.
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: find.byType(ClearedScreen), matching: find.byType(Scrollable)).first,
        );
        if (scale == 1.0) expect(scroll.position.maxScrollExtent, 0, reason: '${r.layoutId} scrolls');
        if (_tabletShot(size, scale, locale)) {
          await maybeShot(tester, 'cleared_${r.layoutId}_${brightness.name}', depth: 2, settle: false);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
      }
    });

    testWidgets('onboarding fits ($name)', (tester) async {
      _configure(tester, scale, locale);
      await pumpScreen(
        tester,
        initial: '/onboarding',
        size: size,
        brightness: brightness,
        screens: {'/onboarding': (_) => const OnboardingScreen()},
        overrides: [
          settingsRepositoryProvider.overrideWithValue(MemorySettingsRepository()),
          analyticsProvider.overrideWithValue(RecordingAnalytics()),
          onboardingFacesProvider.overrideWith((ref) async => faces),
        ],
      );
      await settle(tester);
      for (final (page, matches) in [1, 3, 2, 0].indexed) {
        expect(find.textContaining('0${page + 1} / 04'), findsOneWidget);
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: find.byType(OnboardingScreen), matching: find.byType(Scrollable)).first,
        );
        if (scale == 1.0) expect(scroll.position.maxScrollExtent, 0, reason: 'lesson ${page + 1} scrolls');
        for (var i = 0; i < matches; i++) {
          await tester.ensureVisible(find.byType(BoardView));
          await matchPair(tester);
        }
        if (page < 3) await tester.tap(find.byKey(const ValueKey('onboarding-next')));
        await settle(tester);
      }
    });

    testWidgets('splash fits ($name)', (tester) async {
      _configure(tester, scale, locale);
      await pumpScreen(
        tester,
        initial: '/',
        size: size,
        brightness: brightness,
        screens: {
          '/': (_) => const SplashScreen(),
          '/home': (_) => const Scaffold(body: Text('home')),
        },
        overrides: [
          settingsRepositoryProvider.overrideWithValue(
            MemorySettingsRepository(const AppSettings(onboardingDone: true)),
          ),
          analyticsProvider.overrideWithValue(RecordingAnalytics()),
        ],
      );
      await _settle(tester, 560);
      expect(find.text('Jadewell'), findsOneWidget);
      // Past the hold, then the hand-over to home.
      await _settle(tester, 600);
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });
  });
}

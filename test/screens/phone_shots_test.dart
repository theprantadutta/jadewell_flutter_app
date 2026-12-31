// Phone-width screenshots of the collection and meta screens (390 pt wide,
// full length), light and dark, for side-by-side review against
// design/screens. Opt-in, writes outside the repo's tracked files:
//
//   JW_SHOTS=1 flutter test test/screens/phone_shots_test.dart --update-goldens
//
// Output: build/phone_shots/<screen>_<light|dark>.png, or tablet_<...> at the
// Tab A9's size with JW_SHOTS=tablet.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/catalogue.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/board/tile/tile_face_spec.dart';
import 'package:jadewell_flutter_app/ui/screens/home/home_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/onboarding/onboarding_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/golden_helpers.dart' show loadJwFonts;
import 'home/screen_harness.dart';
import 'meta_checks.dart' show maybeShot;
import 'onboarding/tutorial_helpers.dart' show matchPair, settle;

final bool _enabled = Platform.environment.containsKey('JW_SHOTS');

GameResult _clear(String id, int ms, int stars) => GameResult(
  layoutId: id,
  seed: 1,
  generatorVersion: 1,
  outcome: GameOutcome.cleared,
  timeMs: ms,
  stars: stars,
  hintsUsed: 0,
  undos: 0,
  shufflesUsed: 0,
  tilesMatched: 4,
  longestStreak: 1,
  playedAt: DateTime(2026, 11, 15),
);

late Catalogue _catalogue;

Future<void> _shot(WidgetTester tester, String name) => maybeShot(tester, name, depth: 2);

Future<MemoryProgressRepository> _homeRepo({required bool populated}) async {
  final repo = MemoryProgressRepository();
  if (populated) {
    await repo.recordResult(_clear('pyramid', 228000, 2));
    await repo.recordResult(_clear('fortress', 662000, 3));
    await repo.recordResult(_clear('crab', 375000, 1));
    await repo.saveGame('turtle', stateJson: const {}, elapsedMs: 1000, fractionCleared: 0.4);
  }
  return repo;
}

void main() {
  setUpAll(() async {
    await loadJwFonts();
    _catalogue = await AssetCatalogueRepository().load();
  });

  for (final b in Brightness.values) {
    final theme = b == Brightness.light ? 'light' : 'dark';
    for (final populated in const [true, false]) {
      testWidgets('home ${populated ? '11' : '17a'} $theme', skip: !_enabled, (tester) async {
        await pumpScreen(
          tester,
          initial: '/home',
          brightness: b,
          size: const Size(390, 844),
          screens: {'/home': (_) => const HomeScreen()},
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(_catalogue)),
            progressRepositoryProvider.overrideWithValue(await _homeRepo(populated: populated)),
            dailyProvider.overrideWith(
              (ref) => Stream.value(const DailyStatus(date: '2026-11-15', layoutId: 'lotus', seed: 7, streak: 5)),
            ),
            analyticsProvider.overrideWithValue(RecordingAnalytics()),
            adServiceProvider.overrideWithValue(InstantAdService()),
          ],
        );
        await tester.pumpAndSettle();
        await _shot(tester, populated ? 'home_$theme' : 'first_run_$theme');
        if (!populated) return;
        await tester.tap(find.text('All layouts'));
        await tester.pumpAndSettle();
        await _shot(tester, 'collection_$theme');
      });
    }

    testWidgets('how to play $theme', skip: !_enabled, (tester) async {
      final faces = TileFaceSpec.parse(File(TileFaceSpec.assetPath).readAsStringSync());
      await pumpScreen(
        tester,
        initial: '/how',
        brightness: b,
        size: const Size(390, 844),
        screens: {'/how': (_) => const OnboardingScreen()},
        overrides: [onboardingFacesProvider.overrideWith((ref) async => faces)],
      );
      await settle(tester);
      for (final (i, matches) in [1, 3, 2, 0].indexed) {
        await maybeShot(tester, 'lesson_${i + 1}_$theme', depth: 2, settle: false);
        for (var m = 0; m < matches; m++) {
          await matchPair(tester);
        }
        if (i < 3) await tester.tap(find.byKey(const ValueKey('onboarding-next')));
        await settle(tester);
      }
    });
  }
}

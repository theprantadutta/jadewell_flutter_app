// The app screens behind the store screenshots: a played account, no status bar
// clutter, in any language. Opt-in, writes only under build/:
//
//   JW_STORE_SHOTS=en,de flutter test test/store_shots_test.dart --update-goldens
//
// Output: build/store_shots/<phone|tablet|ipad>/<language>/<screen>.png, which
// tool/store/generate.py frames and captions.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/catalogue.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/asset_catalogue_repository.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/data/repositories/social_repository.dart';
import 'package:jadewell_flutter_app/engine/engine.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_providers.dart';
import 'package:jadewell_flutter_app/state/game/game_view_state.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/session_controller.dart';
import 'package:jadewell_flutter_app/state/social_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/cleared/cleared_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/daily/daily_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/daily/daily_top_three.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/game/game_widgets.dart';
import 'package:jadewell_flutter_app/ui/screens/home/home_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/leaderboard/leaderboard_screen.dart';
import 'package:jadewell_flutter_app/ui/theme/jw_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home/screen_harness.dart' as home;
import 'screens/meta_checks.dart' show harnessLocale;
import 'screens/settings/harness.dart' show FakeSession, FakeSocialRepository, guestIdentity, testUser;
import 'ui/golden_helpers.dart';

final List<String> _languages = (Platform.environment['JW_STORE_SHOTS'] ?? '')
    .split(',')
    .where((l) => l != '')
    .toList();

/// Canvas in logical pixels, and how sharp to draw it. The tablet is
/// `JwTabletScale.canvasFor` a 7 to 10 inch tablet held upright, the iPad the same
/// for a 13 inch one (1032 x 1376). JW_STORE_DEVICES=phone,ipad draws only those.
const _allSizes = {
  'phone': (Size(390, 844), 3.0),
  'tablet': (Size(533, 853), 3.0),
  'ipad': (Size(645, 860), 3.2),
};
final _sizes = {
  for (final MapEntry(:key, :value) in _allSizes.entries)
    if ((Platform.environment['JW_STORE_DEVICES'] ?? 'phone,tablet').split(',').contains(key)) key: value,
};

const _daily = DailyStatus(
  date: '2026-12-27',
  layoutId: 'lotus',
  seed: 7,
  streak: 6,
  weekDone: [true, true, true, true, true, true, false],
);

/// The font a phone would fall back to, by language. `tool/store/fonts.py`
/// writes the files.
const _scripts = {'ru': 'ru', 'hi': 'indic', 'bn': 'indic', 'ja': 'ja', 'ko': 'ko'};

/// The app's text falls back to one bundled family, the Arabic one, and the test
/// renderer has no system fonts. So the script's own font is loaded under that
/// name, which limits a run to one script.
Future<void> _loadScriptFont() async {
  final scripts = {for (final l in _languages) ?_scripts[l]};
  if (scripts.isEmpty) return;
  if (scripts.length > 1 || _languages.contains('ar')) {
    throw StateError('Run each script on its own: ru | hi,bn | ja | ko | ar and the rest');
  }
  final loader = FontLoader(JwFonts.arabic);
  for (final weight in const ['regular', 'bold']) {
    final bytes = File('build/store_fonts/${scripts.single}-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

class _Cleared extends LastClearedController {
  @override
  ClearedResult? build() => const ClearedResult(
    layoutId: 'turtle',
    layoutName: 'Turtle',
    chapterId: 'classics',
    chapterName: 'Classics',
    tileCount: 144,
    isDaily: false,
    stats: ClearStats(
      elapsedMs: 278000,
      hintsUsed: 0,
      shufflesUsed: 0,
      rewardedShuffles: 0,
      undos: 1,
      longestStreak: 21,
      tilesMatched: 144,
      parMs: 360000,
      stars: 3,
    ),
    stars: 3,
    isNewBest: true,
    previousBestMs: 301000,
    firstClear: false,
  );
}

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
  playedAt: DateTime(2026, 12, 26),
);

LeaderboardEntry _entry(int rank, String name, int stars, int seconds, {bool me = false}) => LeaderboardEntry(
  rank: rank,
  userId: 'u$rank',
  displayName: name,
  avatarColor: '#2E8B57',
  stars: stars,
  timeMs: seconds * 1000,
  isMe: me,
);

final _leaders = LeaderboardPage(
  totalPlayers: 143,
  layoutId: 'lotus',
  entries: [
    _entry(1, 'Mira', 3, 178),
    _entry(2, 'Tilewhisper', 3, 191),
    _entry(3, 'Kofi', 3, 206),
    _entry(4, 'Ines', 3, 220),
    _entry(5, 'Lotuslover', 3, 232),
    _entry(6, 'Theo', 2, 243),
    _entry(7, 'Sana', 2, 257),
    _entry(8, 'June', 2, 269),
    _entry(9, 'Rahul', 2, 281),
  ],
  me: LeaderboardMe(entry: _entry(12, 'Jade', 2, 302, me: true), topPercent: 9),
);

Future<void> _wait(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  late Catalogue catalogue;
  setUpAll(() async {
    await _loadScriptFont();
    await loadJwFonts();
    loadFaces();
    catalogue = await AssetCatalogueRepository(bundle: _DiskBundle()).load();
  });

  if (_languages.isEmpty) {
    test('store screens', () {}, skip: 'set JW_STORE_SHOTS=en,de,...');
  }

  for (final language in _languages) {
    for (final MapEntry(key: device, value: (size, ratio)) in _sizes.entries) {
      Future<void> pump(WidgetTester tester, Widget screen, Brightness b, List<Override> overrides, String path) async {
        harnessLocale = Locale(language);
        addTearDown(() => harnessLocale = null);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        await home.pumpScreen(
          tester,
          initial: path,
          size: size,
          brightness: b,
          screens: {path: (_) => screen},
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(home.FakeCatalogueRepository(catalogue)),
            analyticsProvider.overrideWithValue(home.RecordingAnalytics()),
            adServiceProvider.overrideWithValue(home.InstantAdService()),
            sharedPreferencesProvider.overrideWithValue(prefs),
            dailyProvider.overrideWith((ref) => Stream.value(_daily)),
            ...overrides,
          ],
        );
        tester.view
          ..devicePixelRatio = ratio
          ..physicalSize = size * ratio
          ..padding = FakeViewPadding(top: 30 * ratio, bottom: 14 * ratio);
        await _wait(tester, 200);
      }

      Future<void> shot(WidgetTester tester, String name) async {
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pump(const Duration(milliseconds: 16));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../build/store_shots/$device/$language/$name.png'),
        );
      }

      Future<void> close(WidgetTester tester) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
      }

      final tag = '$device $language';

      for (final (name, layout, seed, matches, hint, b) in const [
        ('board', 'turtle', 42, 9, false, Brightness.light),
        ('hint', 'butterfly', 11, 7, true, Brightness.light),
        ('dark', 'dragon', 5, 6, false, Brightness.dark),
      ]) {
        testWidgets('$tag $name', (tester) async {
          final info = catalogue.layouts[layout]!;
          var game = GameState.newGame(info.layout, seed, parMs: info.parMs);
          for (var i = 0; i < matches; i++) {
            final (x, y) = findHint(game)!;
            (game, _) = match(game, x, y);
          }
          final repo = MemoryProgressRepository();
          await repo.saveGame(
            layout,
            stateJson: game.toJson(),
            elapsedMs: 74000,
            fractionCleared: matches * 2 / info.layout.length,
          );
          await pump(tester, GameScreen(layoutId: layout), b, [
            progressRepositoryProvider.overrideWithValue(repo),
            gameSeedSourceProvider.overrideWithValue(() => seed),
            gameDealerProvider.overrideWithValue(
              (layout, seed, parMs) async => GameState.newGame(layout, seed, parMs: parMs),
            ),
          ], '/play');
          await _wait(tester, 3200);
          if (hint) {
            await tester.tap(find.byType(GameTool).first);
            await _wait(tester, 900);
          }
          await shot(tester, name);
          await close(tester);
        });
      }

      Future<MemoryProgressRepository> played() async {
        final repo = MemoryProgressRepository();
        await repo.recordResult(_clear('pyramid', 208000, 3));
        await repo.recordResult(_clear('turtle', 278000, 3));
        await repo.recordResult(_clear('fortress', 342000, 2));
        await repo.saveGame('bridge', stateJson: const {}, elapsedMs: 1000, fractionCleared: 0.6);
        return repo;
      }

      for (final collection in const [false, true]) {
        final name = collection ? 'collection' : 'home';
        testWidgets('$tag $name', (tester) async {
          await pump(tester, HomeScreen(collection: collection), Brightness.light, [
            progressRepositoryProvider.overrideWithValue(await played()),
          ], '/home');
          await _wait(tester, 1500);
          await shot(tester, name);
          await close(tester);
        });
      }

      testWidgets('$tag daily', (tester) async {
        await pump(tester, const DailyScreen(), Brightness.light, [
          progressRepositoryProvider.overrideWithValue(await played()),
          dailyTopThreeProvider.overrideWith(
            (ref) async => const [
              DailyTopEntry(rank: 1, name: 'Mira', timeMs: 178000),
              DailyTopEntry(rank: 2, name: 'Tilewhisper', timeMs: 191000),
              DailyTopEntry(rank: 3, name: 'Kofi', timeMs: 206000),
            ],
          ),
        ], '/daily');
        await _wait(tester, 1500);
        await shot(tester, 'daily');
        await close(tester);
      });

      testWidgets('$tag leaderboard', (tester) async {
        await pump(tester, const LeaderboardScreen(), Brightness.light, [
          sessionProvider.overrideWith(
            () => FakeSession(const BackendSession(identity: guestIdentity, user: testUser)),
          ),
          socialRepositoryProvider.overrideWithValue(FakeSocialRepository(pages: {LeaderboardKind.daily: _leaders})),
        ], '/board');
        await _wait(tester, 1500);
        await shot(tester, 'leaderboard');
        await close(tester);
      });

      testWidgets('$tag cleared', (tester) async {
        await pump(tester, const ClearedScreen(layoutId: 'turtle'), Brightness.light, [
          progressRepositoryProvider.overrideWithValue(await played()),
          lastClearedProvider.overrideWith(_Cleared.new),
        ], '/done');
        await _wait(tester, 3400);
        await shot(tester, 'cleared');
        await close(tester);
      });
    }
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/cross_promo.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/state/cross_promo_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/more_games/more_games_screen.dart';
import 'package:jadewell_flutter_app/ui/screens/more_games/shooter_scene.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/golden_helpers.dart' show loadJwFonts;
import '../meta_checks.dart';
import '../settings/harness.dart';

const _playGames = ['Space Shooter Classic', 'Snake Classic', 'Sunstone', 'Pourfect', 'Screw Out', 'Gridwell'];
const _appStoreGames = [..._playGames, 'Featherwell'];

void main() {
  late RecordingAnalytics analytics;
  late List<Uri> launched;
  late bool launchResult;

  setUpAll(loadJwFonts);

  setUp(() {
    analytics = RecordingAnalytics();
    launched = [];
    launchResult = true;
  });

  Future<void> pump(
    WidgetTester tester, {
    TargetPlatform? platform = TargetPlatform.android,
    Size size = const Size(390, 1600),
    Brightness brightness = Brightness.light,
    String source = 'settings',
  }) =>
      pumpScreen(
        tester,
        MoreGamesScreen(source: source),
        size: size,
        brightness: brightness,
        overrides: [
          analyticsProvider.overrideWithValue(analytics),
          storePlatformProvider.overrideWithValue(platform),
          externalUrlOpenerProvider.overrideWithValue((uri) async {
            launched.add(uri);
            return launchResult;
          }),
        ],
      );

  List<Map<String, Object>> moreGames() =>
      [for (final (e, p) in analytics.events) if (e == AnalyticsEvents.moreGames) p];

  group('catalogue', () {
    test('Android lists only games on Google Play, with the Jadewell referrer', () {
      final games = CrossPromo.forPlatform(TargetPlatform.android);
      expect(games.map((g) => g.name), _playGames);
      for (final g in games) {
        final url = g.urlFor(TargetPlatform.android).toString();
        expect(url, startsWith('https://play.google.com/store/apps/details?id=com.pranta.'));
        expect(url, endsWith('&referrer=utm_source%3Djadewell%26utm_medium%3Dmore_games'));
      }
    });

    test('iOS lists only games on the App Store, with the campaign token', () {
      final games = CrossPromo.forPlatform(TargetPlatform.iOS);
      expect(games.map((g) => g.name), _appStoreGames);
      for (final g in games) {
        expect(
          g.urlFor(TargetPlatform.iOS).toString(),
          matches(RegExp(r'^https://apps\.apple\.com/app/id\d+\?ct=jadewell_more_games&mt=8$')),
        );
      }
    });

    test('web and desktop list nothing; Jadewell never promotes itself', () {
      expect(CrossPromo.forPlatform(null), isEmpty);
      for (final p in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux, TargetPlatform.fuchsia]) {
        expect(CrossPromo.forPlatform(p), isEmpty, reason: p.name);
      }
      expect(CrossPromo.games.where((g) => g.name.toLowerCase().contains('jadewell')), isEmpty);
      expect(CrossPromo.games.map((g) => g.id).toSet(), hasLength(CrossPromo.games.length));
    });

    test('exact store links', () {
      final snake = CrossPromo.games.firstWhere((g) => g.id == 'snake_classic');
      expect(
        snake.urlFor(TargetPlatform.android).toString(),
        'https://play.google.com/store/apps/details?id=com.pranta.snakeclassic&referrer=utm_source%3Djadewell%26utm_medium%3Dmore_games',
      );
      expect(snake.urlFor(TargetPlatform.iOS).toString(), 'https://apps.apple.com/app/id6779621362?ct=jadewell_more_games&mt=8');
      final featherwell = CrossPromo.games.firstWhere((g) => g.id == 'featherwell');
      expect(featherwell.urlFor(TargetPlatform.android), isNull);
    });
  });

  testWidgets('Android shows only the Google Play games', (tester) async {
    await pump(tester);
    for (final name in _playGames) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Featherwell'), findsNothing);
    expect(find.text('More games'), findsOneWidget);
    expect(find.text('Get'), findsNWidgets(_playGames.length - 1));
    expect(find.text('Get it free'), findsOneWidget);
  });

  testWidgets('iOS shows only the App Store games', (tester) async {
    await pump(tester, platform: TargetPlatform.iOS);
    for (final name in _appStoreGames) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
  });

  testWidgets('every game has its translated line and its icon asset', (tester) async {
    await pump(tester, platform: TargetPlatform.iOS);
    final l = l10n(tester);
    for (final g in CrossPromo.games) {
      expect(moreGameDescription(l, g.id), isNotNull, reason: g.id);
      expect(find.textContaining(g.name), findsWidgets, reason: g.id);
    }
    for (final e in find.byType(Image).evaluate()) {
      final image = (e.widget as Image).image as AssetImage;
      expect(image.assetName, startsWith('assets/cross_promo/'));
    }
  });

  testWidgets('logs opened with the source and each card shown once', (tester) async {
    await pump(tester);
    final events = moreGames();
    expect(events.first, {'stage': 'opened', 'source': 'settings'});
    final shown = [for (final p in events) if (p['stage'] == 'shown') p['game']];
    expect(shown, ['cosmo_strike', 'snake_classic', 'sunstone', 'pourfect', 'screw_out', 'gridwell']);
    // A rebuild does not log them again.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pump(const Duration(seconds: 1));
    expect(moreGames().where((p) => p['stage'] == 'shown'), hasLength(6));
  });

  testWidgets('tapping Get logs tapped and opens the Play listing', (tester) async {
    await pump(tester);
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('more-games-sunstone')), matching: find.text('Get')));
    await tester.pump(const Duration(seconds: 1));
    expect(launched, [
      Uri.parse(
        'https://play.google.com/store/apps/details?id=com.pranta.sunstone&referrer=utm_source%3Djadewell%26utm_medium%3Dmore_games',
      ),
    ]);
    expect(moreGames().last, {'stage': 'tapped', 'game': 'sunstone'});
  });

  testWidgets('tapping the card on iOS opens the App Store listing', (tester) async {
    await pump(tester, platform: TargetPlatform.iOS);
    await tester.tap(find.text('Featherwell'));
    await tester.pump(const Duration(seconds: 1));
    expect(launched, [Uri.parse('https://apps.apple.com/app/id6844372274?ct=jadewell_more_games&mt=8')]);
    expect(moreGames().last, {'stage': 'tapped', 'game': 'featherwell'});
  });

  testWidgets('a link that cannot open logs open_failed and says so', (tester) async {
    launchResult = false;
    await pump(tester);
    await tester.tap(find.text('Gridwell'));
    await tester.pump();
    await tester.pump();
    final events = moreGames();
    expect(events[events.length - 2], {'stage': 'tapped', 'game': 'gridwell'});
    expect(events.last, {'stage': 'open_failed', 'game': 'gridwell'});
    expect(find.text("Couldn't open the store."), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the featured game: its picture and its big button open its listing', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Get it free'));
    await tester.tap(find.byType(ShooterScene));
    await tester.pump(const Duration(seconds: 1));
    expect(launched.map((u) => u.queryParameters['id']), ['com.pranta.cosmostrike', 'com.pranta.cosmostrike']);
    expect(moreGames().last, {'stage': 'tapped', 'game': 'cosmo_strike'});
  });

  testWidgets('everything is in view without scrolling on phones and tablets', (tester) async {
    for (final size in const [Size(360, 720), Size(360, 804), Size(390, 844), Size(510, 850)]) {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        await pump(tester, platform: platform, size: size);
        await tester.pump(const Duration(seconds: 1));
        final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
        expect(position.maxScrollExtent, 0, reason: '$size ${platform.name}');
        await resetApp(tester);
      }
    }
  });

  testWidgets('web / desktop: an empty list, nothing to open', (tester) async {
    await pump(tester, platform: null);
    expect(find.text('Get'), findsNothing);
    expect(moreGames().where((p) => p['stage'] == 'shown'), isEmpty);
  });

  testWidgets('Arabic lays the cards out right to left', (tester) async {
    harnessLocale = const Locale('ar');
    addTearDown(() => harnessLocale = null);
    await pump(tester);
    final icon = tester.getCenter(find.byType(Image).first);
    final name = tester.getCenter(find.text('Space Shooter Classic'));
    expect(icon.dx, greaterThan(name.dx));
  });

  group('layout', () {
    // iOS has the longest list. English runs light and dark here; the
    // translations get both themes from overflowCases.
    for (final c in overflowCases()) {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        testWidgets('more games · ${platform.name} · ${c.tag}: no overflow', (tester) async {
          applyCase(tester, c);
          // The live picture never settles.
          tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          for (final b in c.brightness == null ? Brightness.values : [c.brightness!]) {
            await pump(tester, platform: platform, size: c.size, brightness: b);
            await expectNoOverflow(tester);
            await resetApp(tester);
          }
        });
      }
    }
    for (final b in Brightness.values) {
      testWidgets('more games shots ${b.name}', skip: !shotsEnabled, (tester) async {
        await pump(tester, platform: TargetPlatform.iOS, brightness: b, size: const Size(390, 844));
        await tester.pump(const Duration(seconds: 1));
        await maybeShot(tester, 'more_games_${b.name}', settle: false);
      });
    }
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/models/catalogue.dart';
import 'package:jadewell_flutter_app/data/models/settings.dart';
import 'package:jadewell_flutter_app/data/repositories/memory_repositories.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/splash/splash_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../home/screen_harness.dart';

class _StuckSettings extends MemorySettingsRepository {
  int writes = 0;
  @override
  Stream<AppSettings> watch() => const Stream.empty();
  @override
  Future<AppSettings> read() => Completer<AppSettings>().future;
  @override
  Future<void> write(AppSettings settings) async => writes++;
}

void main() {
  Future<(RecordingAnalytics, MemorySettingsRepository)> pump(
    WidgetTester tester,
    AppSettings settings, {
    Catalogue? catalogue,
    MemorySettingsRepository? repo,
  }) async {
    final analytics = RecordingAnalytics();
    repo ??= MemorySettingsRepository(settings);
    await pumpScreen(
      tester,
      initial: '/',
      screens: {
        '/': (_) => const SplashScreen(),
        '/home': (_) => const Scaffold(body: Text('home')),
      },
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repo),
        catalogueRepositoryProvider.overrideWithValue(FakeCatalogueRepository(catalogue ?? testCatalogue())),
        analyticsProvider.overrideWithValue(analytics),
      ],
    );
    return (analytics, repo);
  }

  Future<void> finish(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('first run: wordmark, app_open once, then the tutorial', (tester) async {
    final (analytics, repo) = await pump(tester, const AppSettings());
    expect(find.text('Jadewell'), findsOneWidget);
    expect(find.text('MAHJONG SOLITAIRE'), findsOneWidget);
    await finish(tester);
    expect(find.text('route:/how-to-play?board=sprout'), findsOneWidget);
    expect(analytics.names.where((n) => n == AnalyticsEvents.appOpen), hasLength(1));
    // The tutorial marks first run as done once it is on screen, not the splash.
    expect((await repo.read()).onboardingDone, isFalse);
    expect(analytics.names, isNot(contains(AnalyticsEvents.onboardingComplete)));
  });

  testWidgets('returning player goes home, no first-run events', (tester) async {
    final (analytics, _) = await pump(tester, const AppSettings(onboardingDone: true));
    await finish(tester);
    expect(find.text('home'), findsOneWidget);
    expect(analytics.names, isNot(contains(AnalyticsEvents.onboardingComplete)));
  });

  testWidgets('first run without a starter board goes home and tries again next launch', (tester) async {
    final c = testCatalogue();
    final (analytics, repo) = await pump(
      tester,
      const AppSettings(),
      catalogue: Catalogue(chapters: c.chapters, layouts: c.layouts, dailyPool: c.dailyPool),
    );
    await finish(tester);
    expect(find.text('home'), findsOneWidget);
    expect((await repo.read()).onboardingDone, isFalse);
    expect(analytics.names, isNot(contains(AnalyticsEvents.onboardingComplete)));
  });

  testWidgets('settings that never load go home and write nothing', (tester) async {
    final repo = _StuckSettings();
    final (analytics, _) = await pump(tester, const AppSettings(), repo: repo);
    await tester.pump(SplashScreen.settingsTimeout);
    await finish(tester);
    expect(find.text('home'), findsOneWidget);
    expect(repo.writes, 0);
    expect(analytics.names, isNot(contains(AnalyticsEvents.onboardingComplete)));
  });

  test('layout: the numbers the native splash screens share', () {
    final design = SplashLayout(const Size(390, 824));
    expect(design.unit, 1);
    expect(design.y(SplashLayout.bloomY), 229);
    expect(design.y(SplashLayout.artTop), 385);
    // Same picture at any scale: twice the size, twice the distances.
    final tablet = SplashLayout(const Size(780, 1648));
    expect(tablet.unit, 2);
    expect(tablet.y(SplashLayout.wordBaseline), closeTo(642, 0.001));
    expect(tablet.x(0), 0);
  });

  for (final size in const [Size(360, 640), Size(412, 915), Size(800, 1280)]) {
    testWidgets('fits ${size.width.toInt()} × ${size.height.toInt()} without overflow or debug text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, const AppSettings(onboardingDone: true));
      expect(tester.takeException(), isNull);
      for (final text in ['Jadewell', 'MAHJONG SOLITAIRE']) {
        final rendered = tester.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText)));
        expect(
          rendered.text.style!.decoration,
          isNot(TextDecoration.underline),
          reason: 'splash text needs a Material above it',
        );
      }
      await finish(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('unmounted mid-load: no late navigation or errors', (tester) async {
    await pump(tester, const AppSettings());
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}

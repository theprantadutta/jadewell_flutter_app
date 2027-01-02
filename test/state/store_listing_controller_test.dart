import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/api/app_release_api.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/store_listing/store_listing_service.dart';
import 'package:jadewell_flutter_app/state/app_providers.dart';
import 'package:jadewell_flutter_app/state/platform_providers.dart';
import 'package:jadewell_flutter_app/state/social_providers.dart' show appVersionProvider;
import 'package:jadewell_flutter_app/state/store_listing_controller.dart';
import 'package:jadewell_flutter_app/state/update_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeStore implements StoreListingService {
  FakeStore(this.check, {this.flow = UpdateFlowResult.accepted, this.shareLink, this.releasePlatform = 'android'});

  @override
  final String? releasePlatform;
  bool storeOpens = true;

  @override
  Future<bool> openUpdatePage(Uri url) async {
    calls.add('store $url');
    return storeOpens;
  }

  UpdateCheck check;
  UpdateFlowResult flow;
  final calls = <String>[];

  @override
  bool get supportsUpdates => releasePlatform == 'android';
  @override
  bool get canOpenStoreListing => true;
  @override
  Future<UpdateCheck> checkForUpdate() async {
    calls.add('check');
    return check;
  }

  @override
  Future<UpdateFlowResult> startImmediateUpdate() async {
    calls.add('immediate');
    return flow;
  }

  @override
  Future<UpdateFlowResult> startFlexibleUpdate() async {
    calls.add('flexible');
    return flow;
  }

  @override
  Future<void> completeFlexibleUpdate() async => calls.add('complete');
  @override
  Future<void> requestReview() async => calls.add('review');
  @override
  Future<bool> openStoreListing() async {
    calls.add('listing');
    return true;
  }

  @override
  final Uri? shareLink;
}

const _available = UpdateCheck(state: UpdateState.available, immediateAllowed: true, flexibleAllowed: true);

class _Analytics implements AnalyticsService {
  final events = <(String, Map<String, Object>)>[];
  List<Map<String, Object>> get updates => [for (final e in events) if (e.$1 == 'app_update') e.$2];
  List<Object?> get stages => [for (final p in updates) p['stage']];
  @override
  Future<void> log(String event, [Map<String, Object> params = const {}]) async => events.add((event, params));
  @override
  Future<void> screen(String name) async {}
  @override
  Future<void> setUserProperty(String name, String? value) async {}
}

void main() {
  group('AppUpdateController', () {
    late SharedPreferences prefs;
    late _Analytics analytics;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      analytics = _Analytics();
    });

    ProviderContainer containerFor(FakeStore store, {bool enabled = true, AppRelease? release}) {
      final c = ProviderContainer(overrides: [
        storeListingProvider.overrideWithValue(store),
        sharedPreferencesProvider.overrideWithValue(prefs),
        analyticsProvider.overrideWithValue(analytics),
        updateChecksEnabledProvider.overrideWithValue(enabled),
        appReleaseProvider.overrideWithValue((_) async => release),
        appVersionProvider.overrideWith((_) => '2.1.0 (13)'),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    group('dashboard versions', () {
      AppRelease release(String latest, String minimum, {bool enabled = true}) => AppRelease(
        latestVersion: latest,
        minimumVersion: minimum,
        storeUrl: Uri.parse('https://apps.apple.com/app/id1'),
        enabled: enabled,
      );
      AppUpdateController of(ProviderContainer c) => c.read(appUpdateProvider.notifier);

      test('below the minimum: required on both platforms, whatever Play says', () async {
        for (final platform in ['android', 'ios']) {
          final c = containerFor(
            FakeStore(const UpdateCheck(state: UpdateState.upToDate), releasePlatform: platform),
            release: release('2.2.0', '2.2.0'),
          );
          expect(await of(c).checkOnHome(), UpdateAction.required);
          expect(of(c).updateRequired, isTrue);
          expect(of(c).promptedThisSession, isTrue);
        }
      });

      test('the required update runs in Play, or opens the store when Play cannot', () async {
        final play = FakeStore(_available);
        var c = containerFor(play, release: release('2.2.0', '2.2.0'));
        await of(c).checkOnHome();
        expect(await of(c).runRequiredUpdate(), isTrue);
        expect(play.calls, containsAll(['immediate']));
        expect(play.calls.where((x) => x.startsWith('store')), isEmpty);

        final broken = FakeStore(_available, flow: UpdateFlowResult.failed);
        c = containerFor(broken, release: release('2.2.0', '2.2.0'));
        await of(c).checkOnHome();
        expect(await of(c).runRequiredUpdate(), isTrue);
        expect(broken.calls.last, 'store https://apps.apple.com/app/id1');
        broken.storeOpens = false;
        expect(await of(c).runRequiredUpdate(), isFalse);
      });

      test('Android leaves a newer version to Play', () async {
        final c = containerFor(
          FakeStore(const UpdateCheck(state: UpdateState.upToDate)),
          release: release('2.2.0', '1.0.0'),
        );
        expect(await of(c).checkOnHome(), UpdateAction.none);
      });

      test('iOS: offers a newer version, Later snoozes, Update now opens the App Store', () async {
        final store = FakeStore(UpdateCheck.unknown, releasePlatform: 'ios');
        var c = containerFor(store, release: release('2.2.0', '1.0.0'));
        expect(await of(c).checkOnHome(), UpdateAction.offer);
        expect(of(c).opensStore, isTrue);
        expect(await of(c).acceptOffer(), isTrue);
        expect(store.calls, ['store https://apps.apple.com/app/id1']);
        await of(c).snoozeOffer();

        c = containerFor(store, release: release('2.2.0', '1.0.0'));
        expect(await of(c).checkOnHome(), UpdateAction.none);
        expect(await of(c).checkFromSettings(), ManualUpdateResult.started, reason: 'the player asked');
      });

      test('iOS: nothing to offer when current, switched off or unreadable', () async {
        for (final (rel, manual) in [
          (release('2.1.0', '1.0.0'), ManualUpdateResult.upToDate),
          (release('2.2.0', '2.2.0', enabled: false), ManualUpdateResult.started),
          (null, ManualUpdateResult.unavailable),
        ]) {
          final c = containerFor(FakeStore(UpdateCheck.unknown, releasePlatform: 'ios'), release: rel);
          expect(await of(c).checkOnHome(), UpdateAction.none);
          expect(await of(c).checkFromSettings(), manual);
        }
      });
    });

    test('a routine release is an offer, checked once per session, nothing started', () async {
      final store = FakeStore(_available);
      final ctl = containerFor(store).read(appUpdateProvider.notifier);
      expect(await ctl.checkOnHome(), UpdateAction.offer);
      expect(await ctl.checkOnHome(), UpdateAction.offer);
      expect(store.calls, ['check']);
      expect(ctl.offerPending, isTrue);
      expect(ctl.promptedThisSession, isFalse); // not until the dialog is up
      expect(analytics.updates, isEmpty);
    });

    test('Update now runs the full-screen update', () async {
      final store = FakeStore(_available);
      final ctl = containerFor(store).read(appUpdateProvider.notifier);
      await ctl.checkOnHome();
      ctl.markOfferShown();
      await ctl.acceptOffer();
      expect(store.calls, ['check', 'immediate']);
      expect(ctl.offerPending, isFalse);
      expect(ctl.promptedThisSession, isTrue);
      expect(analytics.stages, ['offered', 'accepted', 'immediate_result']);
      expect(analytics.updates.last['result'], 'success');
      expect(prefs.getInt(AppUpdateController.snoozeUntilKey), isNull);
    });

    test('Later snoozes for 48 h; the next session stays quiet', () async {
      final ctl = containerFor(FakeStore(_available)).read(appUpdateProvider.notifier);
      await ctl.checkOnHome();
      await ctl.snoozeOffer();
      expect(analytics.stages, ['snoozed']);
      final until = DateTime.fromMillisecondsSinceEpoch(prefs.getInt(AppUpdateController.snoozeUntilKey)!);
      expect(until.difference(DateTime.now()).inHours, inInclusiveRange(47, 48));
      // A new session (new container), same prefs.
      final next = containerFor(FakeStore(_available)).read(appUpdateProvider.notifier);
      expect(await next.checkOnHome(), UpdateAction.none);
    });

    test("backing out of Play's screen counts as Later", () async {
      final store = FakeStore(_available, flow: UpdateFlowResult.declined);
      final ctl = containerFor(store).read(appUpdateProvider.notifier);
      await ctl.checkOnHome();
      await ctl.acceptOffer();
      expect(analytics.updates.last, {'stage': 'immediate_result', 'result': 'userDeniedUpdate'});
      expect(prefs.getInt(AppUpdateController.snoozeUntilKey), isNotNull);
    });

    test('a priority 4+ release opens the full-screen update through a snooze', () async {
      await prefs.setInt(
        AppUpdateController.snoozeUntilKey,
        DateTime.now().add(const Duration(hours: 40)).millisecondsSinceEpoch,
      );
      final store = FakeStore(const UpdateCheck(state: UpdateState.available, priority: 4, immediateAllowed: true));
      final ctl = containerFor(store).read(appUpdateProvider.notifier);
      expect(await ctl.checkOnHome(), UpdateAction.immediate);
      expect(store.calls, ['check', 'immediate']);
      expect(ctl.promptedThisSession, isTrue);
      expect(analytics.stages, ['urgent', 'immediate_result']);
    });

    test('a finished download installs on Home', () async {
      final store = FakeStore(const UpdateCheck(state: UpdateState.downloaded));
      final ctl = containerFor(store).read(appUpdateProvider.notifier);
      expect(await ctl.checkOnHome(), UpdateAction.installDownloaded);
      expect(store.calls, ['check', 'complete']);
      expect(analytics.updates.single, {'stage': 'auto_completed', 'result': 'home'});
    });

    test('skipped when disabled (debug builds) or unsupported', () async {
      final store = FakeStore(_available);
      expect(await containerFor(store, enabled: false).read(appUpdateProvider.notifier).checkOnHome(), UpdateAction.none);
      expect(store.calls, isEmpty);
    });

    testWidgets('a slow check gives up after 5 s', (tester) async {
      UpdateAction? got;
      unawaited(containerFor(_SlowStore(_available)).read(appUpdateProvider.notifier).checkOnHome().then((a) => got = a));
      await tester.pump(const Duration(seconds: 4));
      expect(got, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(got, UpdateAction.none);
    });

    test('a failing check gives up quietly', () async {
      final ctl = containerFor(_ThrowingStore(_available)).read(appUpdateProvider.notifier);
      expect(await ctl.checkOnHome(), UpdateAction.none);
    });

    test('Settings: up to date, unavailable, downloaded → restart, available → full screen', () async {
      final store = FakeStore(const UpdateCheck(state: UpdateState.upToDate));
      final ctl = containerFor(store).read(appUpdateProvider.notifier);
      expect(await ctl.checkFromSettings(), ManualUpdateResult.upToDate);
      store.check = UpdateCheck.unknown;
      expect(await ctl.checkFromSettings(), ManualUpdateResult.unavailable);
      store.check = const UpdateCheck(state: UpdateState.downloaded);
      expect(await ctl.checkFromSettings(), ManualUpdateResult.started);
      expect(store.calls.last, 'complete');
      store.check = _available;
      expect(await ctl.checkFromSettings(), ManualUpdateResult.started);
      expect(store.calls.last, 'immediate');
      store.flow = UpdateFlowResult.declined;
      expect(await ctl.checkFromSettings(), ManualUpdateResult.declined);
      expect(
        [for (final p in analytics.updates) if (p['stage'] == 'manual_check') p['result']],
        ['up_to_date', 'unavailable', 'downloaded', 'available', 'available'],
      );
    });

    test('Settings: only a background download allowed → downloads, then ready to restart', () async {
      final store = FakeStore(const UpdateCheck(state: UpdateState.available, flexibleAllowed: true));
      final c = containerFor(store);
      expect(await c.read(appUpdateProvider.notifier).checkFromSettings(), ManualUpdateResult.started);
      await Future<void>.delayed(Duration.zero);
      expect(store.calls, ['check', 'flexible']);
      expect(c.read(appUpdateProvider), UpdateState.downloaded);
    });
  });

  group('ReviewPrompter', () {
    late SharedPreferences prefs;
    var now = DateTime(2026, 11, 19);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      now = DateTime(2026, 11, 19);
    });

    ReviewPrompter prompter(FakeStore store, {int cleared = 5, AnalyticsService analytics = const NoOpAnalytics()}) =>
        ReviewPrompter(
          store: store,
          prefs: () => prefs,
          stats: () async => PlayerStats(boardsCleared: cleared),
          analytics: analytics,
          clock: () => now,
        );

    test('logs review_prompt (requested) only when it asks', () async {
      final store = FakeStore(UpdateCheck.unknown);
      final analytics = _Analytics();
      expect(await prompter(store, cleared: 2, analytics: analytics).maybeAskAfterClear(stars: 3), isFalse);
      expect(analytics.events, isEmpty);
      expect(await prompter(store, analytics: analytics).maybeAskAfterClear(stars: 3), isTrue);
      expect(analytics.events.single.$1, 'review_prompt');
      expect(analytics.events.single.$2, {'result': 'requested'});
    });

    test('asks after a good clear once enough boards are cleared, once per session', () async {
      final store = FakeStore(UpdateCheck.unknown);
      final p = prompter(store);
      expect(await p.maybeAskAfterClear(stars: 3), isTrue);
      expect(await p.maybeAskAfterClear(stars: 3), isFalse);
      expect(store.calls, ['review']);
    });

    test('never on a 1-star clear or before 3 clears', () async {
      final store = FakeStore(UpdateCheck.unknown);
      expect(await prompter(store).maybeAskAfterClear(stars: 1), isFalse);
      expect(await prompter(store, cleared: 2).maybeAskAfterClear(stars: 3), isFalse);
      expect(store.calls, isEmpty);
    });

    test('waits 60 days between asks and stops after 4', () async {
      final store = FakeStore(UpdateCheck.unknown);
      expect(await prompter(store).maybeAskAfterClear(stars: 2), isTrue);
      now = now.add(const Duration(days: 59));
      expect(await prompter(store).maybeAskAfterClear(stars: 2), isFalse);
      for (var i = 0; i < 3; i++) {
        now = now.add(const Duration(days: 61));
        expect(await prompter(store).maybeAskAfterClear(stars: 2), isTrue);
      }
      now = now.add(const Duration(days: 400));
      expect(await prompter(store).maybeAskAfterClear(stars: 3), isFalse);
      expect(store.calls.length, 4);
    });
  });
}

class _SlowStore extends FakeStore {
  _SlowStore(super.check);
  @override
  Future<UpdateCheck> checkForUpdate() => Completer<UpdateCheck>().future;
}

class _ThrowingStore extends FakeStore {
  _ThrowingStore(super.check);
  @override
  Future<UpdateCheck> checkForUpdate() async => throw Exception('no Play');
}

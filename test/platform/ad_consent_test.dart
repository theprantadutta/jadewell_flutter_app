// The plugin's own channels, with their codecs, so the real AdServiceImpl runs.
// ignore_for_file: implementation_imports
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_activity.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_gate.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service.dart';
import 'package:jadewell_flutter_app/platform/ads/ad_service_impl.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';

void main() {
  final ump = MethodChannel('plugins.flutter.io/google_mobile_ads/ump', StandardMethodCodec(UserMessagingCodec()));

  /// UMP's answer to the status request: null = fine, else its error code.
  int? umpError;
  late int asked;
  late int forms;
  late List<String> loads;
  late AdServiceImpl ads;
  late AdActivity activity;

  void mock(WidgetTester tester) {
    asked = 0;
    forms = 0;
    loads = [];
    var answered = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ump, (call) async {
      switch (call.method) {
        case 'ConsentInformation#requestConsentInfoUpdate':
          asked++;
          if (umpError case final code?) throw PlatformException(code: '$code', message: 'no');
          answered = true;
          return null;
        case 'UserMessagingPlatform#loadAndShowConsentFormIfRequired':
          forms++;
          return null;
        case 'ConsentInformation#canRequestAds':
          return answered;
        default:
          return 0;
      }
    });
    messenger.setMockMethodCallHandler(instanceManager.channel, (call) async {
      if (call.method.startsWith('load')) loads.add(call.method);
      if (call.method == 'MobileAds#initialize') return InitializationStatus({});
      return null;
    });
    activity = AdActivity();
    ads = AdServiceImpl(store: MemoryAdGateStore(), analytics: const NoOpAnalytics(), activity: activity);
  }

  Future<RewardResult> tapWatch(WidgetTester tester) async {
    RewardResult? result;
    unawaited(ads.showRewarded(RewardedPlacement.unlockLayout).then((r) => result = r));
    for (var i = 0; i < 15 && result == null; i++) {
      await tester.pump(const Duration(seconds: 1)); // the on-demand wait for a fill
      // A cancelled subscription's future completes outside the fake clock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    return result!;
  }

  testWidgets('a session started offline asks for consent again on a tapped offer', (tester) async {
    umpError = 2; // INTERNET_ERROR
    mock(tester);
    await ads.init();
    expect(asked, 1);
    expect(await tapWatch(tester), RewardResult.offline);
    expect(asked, 2);
    expect(loads, isEmpty);

    umpError = null; // back online
    await tapWatch(tester);
    expect(asked, 3);
    expect(forms, 1);
    expect(loads, contains('loadRewardedAd'));

    await tapWatch(tester);
    expect(asked, 3, reason: 'settled: not asked again');
    ads.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('on a board no form is shown', (tester) async {
    umpError = 2;
    mock(tester);
    await ads.init();
    activity.boardScreenEntered();
    umpError = null;
    await tapWatch(tester);
    expect(forms, 0);
    expect(loads, contains('loadRewardedAd'));
    ads.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('any other consent failure is "unavailable", not "offline"', (tester) async {
    umpError = 1;
    mock(tester);
    await ads.init();
    expect(await tapWatch(tester), RewardResult.unavailable);
    ads.dispose();
  });
}

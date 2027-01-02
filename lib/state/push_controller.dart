import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api/notifications_api.dart';
import '../platform/analytics/analytics_service.dart';
import '../platform/notifications/notification_service.dart';
import '../platform/push/push_service.dart';
import 'app_providers.dart';
import 'data_providers.dart';
import 'platform_providers.dart';
import 'reminder_controller.dart';
import 'session_controller.dart';
import 'social_providers.dart';

/// Language code of the texts on screen; main.dart supplies it.
final appLanguageCodeProvider = Provider<String Function()>(
  (ref) =>
      () => 'en',
);

final notificationsApiProvider = Provider<NotificationsApi>((ref) => NotificationsApi(ref.watch(apiClientProvider)));

/// Settings → Notifications, next to the daily reminder. Kept per device,
/// like the OS permission they depend on.
typedef PushSwitches = ({bool friends, bool news});

final pushSwitchesProvider = NotifierProvider<PushSwitchesController, PushSwitches>(PushSwitchesController.new);

class PushSwitchesController extends Notifier<PushSwitches> {
  static const friendsKey = 'push.friends';
  static const newsKey = 'push.news';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  /// Friends is on from the start: it only ever answers something a player
  /// did. News waits for a yes (the primer names it, or the switch).
  @override
  PushSwitches build() => (friends: _prefs.getBool(friendsKey) ?? true, news: _prefs.getBool(newsKey) ?? false);

  void set({bool? friends, bool? news}) {
    state = (friends: friends ?? state.friends, news: news ?? state.news);
    if (friends != null) unawaited(_prefs.setBool(friendsKey, friends));
    if (news != null) unawaited(_prefs.setBool(newsKey, news));
  }
}

final pushControllerProvider = Provider<PushController>((ref) {
  final c = PushController(
    service: ref.watch(pushServiceProvider),
    notifications: ref.watch(notificationServiceProvider),
    analytics: ref.watch(analyticsProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    // Signed in to the backend right now, or null.
    userId: () {
      final s = ref.read(sessionProvider).value;
      return s != null && s.isOnline ? s.user?.id : null;
    },
    register: (token, allowed) async {
      final switches = ref.read(pushSwitchesProvider);
      final settings = await ref.read(settingsRepositoryProvider).read();
      return (
        signature:
            '$token|$allowed|${settings.dailyReminder}|$switches|${ref.read(appLanguageCodeProvider)()}'
            '|${DateTime.now().timeZoneOffset.inMinutes}',
        send: () async =>
            (await ref
                    .read(notificationsApiProvider)
                    .registerToken(
                      token: token,
                      platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
                      language: ref.read(appLanguageCodeProvider)(),
                      tzOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
                      allowed: allowed,
                      reminders: settings.dailyReminder,
                      friends: switches.friends,
                      news: switches.news,
                    ))
                .isSuccess,
      );
    },
    onFriendsChanged: () {
      if (ref.read(friendsProvider.exists)) ref.invalidate(friendsProvider);
    },
  );
  void sync(Object? _, Object? _) => unawaited(c.sync());
  ref
    ..listen(sessionProvider.select((s) => (s.value?.user?.id, s.value?.isOnline)), sync)
    ..listen(settingsProvider.select((s) => (s.value?.dailyReminder, s.value?.language)), sync)
    ..listen(pushSwitchesProvider, sync)
    // Read again after every resume and every answer to the OS dialog.
    ..listen(reminderPermissionProvider, sync)
    ..onDispose(c.dispose);
  return c;
});

/// Registers this device with the backend and handles the pushes that reach
/// the app. Nothing exists on Google's or our side until the player has
/// allowed notifications; if they switch them off later, the backend is told
/// once and stays quiet.
class PushController {
  PushController({
    required this.service,
    required this.notifications,
    required this.analytics,
    required this.prefs,
    required this.userId,
    required this.register,
    required this.onFriendsChanged,
  });

  /// The backend knows this device as one that may be rung.
  static const registeredKey = 'push.registered';

  /// Notification id of a push shown by the app itself (foreground).
  static const foregroundId = 7201;

  final PushService service;
  final NotificationService notifications;
  final AnalyticsService analytics;
  final SharedPreferences prefs;
  final String? Function() userId;
  final Future<({String signature, Future<bool> Function() send})> Function(String token, bool allowed) register;
  final void Function() onFriendsChanged;

  final _opens = StreamController<String>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];
  Future<void>? _running;
  bool _again = false;
  bool _started = false;
  String? _sent;
  String? _openedId;

  /// Routes of tapped pushes (`home`, `daily`, `friends`); app.dart opens them.
  Stream<String> get opens => _opens.stream;

  /// After the first frame.
  Future<void> start() async {
    if (!service.isSupported || _started) return;
    _started = true;
    _subs
      ..add(service.tokenChanges.listen((_) => unawaited(sync())))
      ..add(service.opened.listen(_open))
      ..add(service.received.listen(_received))
      ..add(notifications.taps.listen(openPayload));
    unawaited(sync());
    final launch = await service.launchMessage();
    if (launch != null) _open(launch);
  }

  /// A tapped local notification; anything but a push is not ours.
  void openPayload(String payload) {
    final m = PushMessage.parsePayload(payload);
    if (m != null) _open(m);
  }

  void _open(PushMessage m) {
    // Android can report the tap that launched the app twice: as the launch
    // message and as a tap from the background.
    if (m.id != null) {
      if (m.id == _openedId) return;
      _openedId = m.id;
    }
    unawaited(analytics.log(AnalyticsEvents.pushOpen, {'type': m.type}));
    if (m.isFriends) onFriendsChanged();
    _opens.add(m.route);
  }

  /// In front: the lists update, and the notification waits in the shade
  /// without a sound or a banner over the board.
  void _received(PushMessage m) {
    if (m.isFriends) onFriendsChanged();
    final title = m.title;
    if (m.type == 'win_back' || title == null) return;
    unawaited(notifications.showQuietly(id: foregroundId, title: title, body: m.body ?? '', payload: m.payload));
  }

  /// Tells the backend about this device when something changed since the
  /// last time, and once per start. Failures wait for the next trigger.
  Future<void> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _syncAll().whenComplete(() => _running = null);
  }

  Future<void> _syncAll() async {
    do {
      _again = false;
      try {
        await _syncOnce();
      } on Object catch (e) {
        debugPrint('push: registration failed: $e');
      }
    } while (_again);
  }

  Future<void> _syncOnce() async {
    final user = userId();
    if (!_started || user == null) return;
    final allowed = await notifications.hasPermission();
    if (!allowed && !(prefs.getBool(registeredKey) ?? false)) return;
    final token = await service.token();
    if (token == null) return;
    await notifications.preparePushChannel();
    final r = await register(token, allowed);
    final signature = '$user|${r.signature}';
    if (signature == _sent || user != userId()) return;
    if (!await r.send()) return;
    _sent = signature;
    await prefs.setBool(registeredKey, allowed);
  }

  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_opens.close());
  }
}

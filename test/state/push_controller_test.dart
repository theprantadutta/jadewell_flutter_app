import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/platform/analytics/analytics_service.dart';
import 'package:jadewell_flutter_app/platform/push/push_service.dart';
import 'package:jadewell_flutter_app/state/push_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

class FakePush implements PushService {
  String? id = 'fid-1';
  int asked = 0;
  PushMessage? launch;
  final changes = StreamController<String>.broadcast();
  final incoming = StreamController<PushMessage>.broadcast();
  final taps = StreamController<PushMessage>.broadcast();

  @override
  bool get isSupported => true;
  @override
  Future<String?> token() async {
    asked++;
    return id;
  }

  @override
  Stream<String> get tokenChanges => changes.stream;
  @override
  Stream<PushMessage> get received => incoming.stream;
  @override
  Stream<PushMessage> get opened => taps.stream;
  @override
  Future<PushMessage?> launchMessage() async => launch;
}

void main() {
  late FakePush push;
  late FakeNotifications notifications;
  late SharedPreferences prefs;
  late List<String> sent;
  late String? user;
  late String switches;
  late bool online;
  late int friendsReloads;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    push = FakePush();
    notifications = FakeNotifications(permitted: true);
    sent = [];
    user = 'u1';
    switches = 'on';
    online = true;
    friendsReloads = 0;
  });

  Future<PushController> start() async {
    final c = PushController(
      service: push,
      notifications: notifications,
      analytics: const NoOpAnalytics(),
      prefs: prefs,
      userId: () => user,
      register: (token, allowed) async => (
        signature: '$token|$allowed|$switches',
        send: () async {
          if (online) sent.add('$user $token $allowed $switches');
          return online;
        },
      ),
      onFriendsChanged: () => friendsReloads++,
    );
    addTearDown(c.dispose);
    await c.start();
    await c.sync();
    return c;
  }

  test('nothing is registered before the player allows notifications', () async {
    notifications.permitted = false;
    final c = await start();
    expect(push.asked, 0, reason: 'asking Firebase would already create an id');
    expect(sent, isEmpty);

    notifications.permitted = true;
    await c.sync();
    expect(sent, ['u1 fid-1 true on']);
  });

  test('sends once per start, then only what changed', () async {
    final c = await start();
    await c.sync();
    expect(sent, hasLength(1));

    switches = 'off';
    await c.sync();
    user = 'u2'; // another account on this phone
    await c.sync();
    push.id = 'fid-2';
    push.changes.add('fid-2');
    await pumpEventQueue();
    expect(sent, ['u1 fid-1 true on', 'u1 fid-1 true off', 'u2 fid-1 true off', 'u2 fid-2 true off']);
  });

  test('a failed or offline registration is tried again at the next trigger', () async {
    online = false;
    final c = await start();
    expect(sent, isEmpty);
    online = true;
    await c.sync();
    expect(sent, hasLength(1));
    user = null; // no backend session
    switches = 'x';
    await c.sync();
    expect(sent, hasLength(1));
  });

  test('switched off in the phone settings: the backend hears it once', () async {
    await start();
    notifications.permitted = false;
    final again = await start();
    expect(sent.last, 'u1 fid-1 false on');
    final count = sent.length;
    switches = 'x';
    await again.sync();
    expect(sent, hasLength(count));
  });

  test('a change during a registration is not lost', () async {
    final c = await start();
    switches = 'a';
    final first = c.sync();
    switches = 'b';
    unawaited(c.sync());
    await first;
    expect(sent.last, 'u1 fid-1 true b');
  });

  test('in front: friends reload and the notification arrives quietly; a win-back does nothing', () async {
    await start();
    push.incoming.add(const PushMessage(type: 'friend_request', route: 'friends', title: 'T', body: 'B'));
    push.incoming.add(const PushMessage(type: 'win_back', route: 'home', title: 'T'));
    push.incoming.add(const PushMessage(type: 'announcement', route: 'daily', title: 'T'));
    await pumpEventQueue();
    expect(notifications.shown, ['push:friend_request:friends', 'push:announcement:daily']);
    expect(friendsReloads, 1);
  });

  test('taps from the background, a cold start and the app itself all open their screen', () async {
    push.launch = const PushMessage(id: 'm1', type: 'announcement', route: 'daily');
    final opens = <String>[];
    final c = PushController(
      service: push,
      notifications: notifications,
      analytics: const NoOpAnalytics(),
      prefs: prefs,
      userId: () => null,
      register: (_, _) async => (signature: '', send: () async => true),
      onFriendsChanged: () {},
    );
    addTearDown(c.dispose);
    c.opens.listen(opens.add);
    await c.start();
    push.taps
      ..add(const PushMessage(id: 'm1', type: 'announcement', route: 'daily')) // the launch tap again
      ..add(const PushMessage(id: 'm2', type: 'friend_accepted', route: 'friends'));
    notifications.tapController
      ..add('push:friend_request:friends')
      ..add('reminder:1:daily'); // not ours
    await pumpEventQueue();
    expect(opens, ['daily', 'friends', 'friends']);
  });
}

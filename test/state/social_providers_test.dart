import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/api/api_result.dart';
import 'package:jadewell_flutter_app/data/models/progress.dart';
import 'package:jadewell_flutter_app/data/repositories/social_repository.dart';
import 'package:jadewell_flutter_app/state/data_providers.dart';
import 'package:jadewell_flutter_app/state/session_controller.dart';
import 'package:jadewell_flutter_app/state/social_providers.dart';
import 'package:jadewell_flutter_app/ui/screens/daily/daily_top_three.dart';

import '../screens/settings/harness.dart';

LeaderboardPage _page(String name) => LeaderboardPage(
  entries: [LeaderboardEntry(rank: 1, userId: name, displayName: name, avatarColor: null, stars: 3, timeMs: 1000)],
);

DailyStatus _day(String date) => DailyStatus(date: date, layoutId: 'lotus', seed: 1);

class _Session extends FakeSession {
  _Session(super.initial);
  void become(BackendSession s) => state = AsyncData(s);
}

void main() {
  late DateTime now;
  late StreamController<DailyStatus> days;
  late FakeSocialRepository repo;
  late _Session session;
  late ProviderContainer c;

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

  void start(BackendSession s, FakeSocialRepository r) {
    now = DateTime.utc(2026, 11, 16, 23, 59);
    days = StreamController<DailyStatus>();
    repo = r;
    session = _Session(s);
    c = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sessionProvider.overrideWith(() => session),
        socialRepositoryProvider.overrideWithValue(repo),
        socialClockProvider.overrideWithValue(() => now),
        dailyProvider.overrideWith((ref) => days.stream),
      ],
    );
    addTearDown(c.dispose);
    addTearDown(days.close);
  }

  const online = BackendSession(identity: guestIdentity, user: testUser);
  final daily = leaderboardProvider(LeaderboardKind.daily);

  test("past midnight UTC the board loads the new day, and yesterday's page is not kept", () async {
    start(online, FakeSocialRepository(pages: {LeaderboardKind.daily: _page('Yesterday')}));
    c.listen(daily, (_, _) {});
    days.add(_day('2026-11-16'));
    await settle();
    expect(c.read(daily).value!.page!.entries.single.displayName, 'Yesterday');

    // Same day: a failed refresh keeps the page.
    repo.failWith = ApiFailure.timeout;
    await c.read(daily.notifier).refresh();
    expect(c.read(daily).value!.page, isNotNull);

    now = now.add(const Duration(minutes: 2));
    days.add(_day('2026-11-17'));
    await settle();
    expect(c.read(daily).value!.page, isNull);
    expect(c.read(daily).value!.failure, ApiFailure.timeout);
  });

  test('a board and friends that failed load again once the session is online', () async {
    start(
      const BackendSession(identity: guestIdentity, user: testUser, fromCache: true),
      FakeSocialRepository(failWith: ApiFailure.offlineOrTransport, pages: {LeaderboardKind.daily: _page('Mira')}),
    );
    c
      ..listen(daily, (_, _) {})
      ..listen(friendsProvider, (_, _) {});
    await settle();
    expect(c.read(daily).value!.failure, isNotNull);

    repo.failWith = null;
    session.become(online);
    await settle();
    expect(c.read(daily).value!.page!.entries.single.displayName, 'Mira');
    expect(c.read(friendsProvider).value!.loaded, isTrue);
  });

  test('daily top three: an error while the board is unknown, and fresh on the next visit', () async {
    start(online, FakeSocialRepository(failWith: ApiFailure.offlineOrTransport));
    var visit = c.listen(dailyTopThreeProvider, (_, _) {});
    await settle();
    expect(visit.read().error, isA<DailyTopThreeUnavailable>().having((e) => e.offline, 'offline', isTrue));
    visit.close();
    await settle();

    repo.failWith = null;
    visit = c.listen(dailyTopThreeProvider, (_, _) {});
    await settle();
    await settle();
    expect(visit.read().hasError, isFalse);
    expect(visit.read().value, isEmpty, reason: 'loaded: nobody has a result yet');
  });
}

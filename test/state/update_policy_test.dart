import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/platform/store_listing/store_listing_service.dart';
import 'package:jadewell_flutter_app/state/update_policy.dart';

void main() {
  final now = DateTime(2026, 12, 15, 12);

  UpdateAction decide(UpdateCheck check, {DateTime? snoozedUntil}) =>
      UpdatePolicy.decide(check, snoozedUntil: snoozedUntil, now: now);

  const routine = UpdateCheck(state: UpdateState.available, immediateAllowed: true, flexibleAllowed: true);
  const urgent = UpdateCheck(state: UpdateState.available, priority: 4, immediateAllowed: true);

  test('nothing when up to date, unknown or downloading', () {
    for (final s in [UpdateState.unknown, UpdateState.upToDate, UpdateState.downloading]) {
      expect(decide(UpdateCheck(state: s, immediateAllowed: true)), UpdateAction.none, reason: s.name);
    }
  });

  test('a routine release is offered', () {
    expect(decide(routine), UpdateAction.offer);
    expect(decide(const UpdateCheck(state: UpdateState.available, priority: 3, immediateAllowed: true)),
        UpdateAction.offer);
  });

  test('a snoozed offer waits until the snooze ends', () {
    expect(decide(routine, snoozedUntil: now.add(const Duration(minutes: 1))), UpdateAction.none);
    expect(decide(routine, snoozedUntil: now), UpdateAction.offer);
    expect(decide(routine, snoozedUntil: now.subtract(const Duration(hours: 1))), UpdateAction.offer);
  });

  test('priority 4+ runs the full-screen update, through the snooze', () {
    expect(decide(urgent), UpdateAction.immediate);
    expect(decide(urgent, snoozedUntil: now.add(UpdatePolicy.snooze)), UpdateAction.immediate);
    expect(decide(const UpdateCheck(state: UpdateState.available, priority: 5, immediateAllowed: true)),
        UpdateAction.immediate);
  });

  test('nothing when Play will not run the full-screen update', () {
    expect(decide(const UpdateCheck(state: UpdateState.available, flexibleAllowed: true)), UpdateAction.none);
    expect(decide(const UpdateCheck(state: UpdateState.available, priority: 5, flexibleAllowed: true)),
        UpdateAction.none);
  });

  test('a finished download is installed, snooze or not', () {
    const done = UpdateCheck(state: UpdateState.downloaded);
    expect(decide(done), UpdateAction.installDownloaded);
    expect(decide(done, snoozedUntil: now.add(UpdatePolicy.snooze)), UpdateAction.installDownloaded);
  });

  test('the snooze is 48 hours', () => expect(UpdatePolicy.snooze, const Duration(hours: 48)));
}

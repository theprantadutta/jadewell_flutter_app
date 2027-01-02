import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/api/app_release_api.dart';
import 'package:jadewell_flutter_app/state/app_release_policy.dart';

AppRelease release(String latest, String minimum, {bool enabled = true}) => AppRelease(
  latestVersion: latest,
  minimumVersion: minimum,
  storeUrl: Uri.parse('https://apps.apple.com/app/id1'),
  enabled: enabled,
);

void main() {
  test('versions compare number by number', () {
    int compare(String a, String b) => AppVersion.tryParse(a)!.compareTo(AppVersion.tryParse(b)!);
    expect(compare('2.10.0', '2.9.9'), greaterThan(0));
    expect(compare('2.1', '2.1.0'), 0);
    expect(compare('2.1.0 (13)', '2.1.0+99'), 0);
    for (final bad in [null, '', 'v2', '2..1', '1.2.3.4.5', '-1']) {
      expect(AppVersion.tryParse(bad), isNull, reason: '$bad');
    }
  });

  test('status against the dashboard', () {
    for (final (current, rel, status) in [
      ('2.1.0 (13)', release('2.1.0', '1.0.0'), ReleaseStatus.upToDate),
      ('2.1.0', release('2.2.0', '1.0.0'), ReleaseStatus.newer),
      ('2.1.0', release('2.2.0', '2.1.1'), ReleaseStatus.required),
      ('2.1.0', release('2.2.0', '2.1.0'), ReleaseStatus.newer),
      ('2.3.0', release('2.2.0', '2.2.0'), ReleaseStatus.upToDate),
      ('2.1.0', release('2.2.0', '2.2.0', enabled: false), ReleaseStatus.newer), // never blocks when off
      ('garbage', release('2.2.0', '2.2.0'), ReleaseStatus.unknown),
      ('2.1.0', release('oops', 'oops'), ReleaseStatus.unknown),
      ('2.1.0', null, ReleaseStatus.unknown),
    ]) {
      expect(releaseStatus(rel, current), status, reason: '$current vs ${rel?.latestVersion}/${rel?.minimumVersion}');
    }
  });
}

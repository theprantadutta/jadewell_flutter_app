import '../data/api/app_release_api.dart';

/// A dotted version of 1 to 4 numbers, ordered like `AppVersion` on the
/// backend: number by number, a missing one counts as 0.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion._(this._parts);

  final List<int> _parts;

  static final _shape = RegExp(r'^\d{1,6}(\.\d{1,6}){0,3}$');

  /// Null for anything else. A build suffix (`2.1.0 (13)`) is ignored.
  static AppVersion? tryParse(String? raw) {
    final v = raw?.split(RegExp('[+ ]')).first.trim() ?? '';
    return _shape.hasMatch(v) ? AppVersion._([for (final p in v.split('.')) int.parse(p)]) : null;
  }

  @override
  int compareTo(AppVersion other) {
    for (var i = 0; i < _parts.length || i < other._parts.length; i++) {
      final a = i < _parts.length ? _parts[i] : 0;
      final b = i < other._parts.length ? other._parts[i] : 0;
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  bool operator <(AppVersion other) => compareTo(other) < 0;
}

enum ReleaseStatus {
  /// Nothing readable to compare.
  unknown,
  upToDate,

  /// A newer version is in the store.
  newer,

  /// Below the minimum: the player must update first.
  required,
}

/// Where this build stands. Only a readable minimum above a readable version
/// can block anyone; every doubt lets the player play.
ReleaseStatus releaseStatus(AppRelease? release, String? currentVersion) {
  final current = AppVersion.tryParse(currentVersion);
  if (release == null || current == null) return ReleaseStatus.unknown;
  final minimum = AppVersion.tryParse(release.minimumVersion);
  if (release.enabled && minimum != null && current < minimum) return ReleaseStatus.required;
  final latest = AppVersion.tryParse(release.latestVersion);
  if (latest == null) return ReleaseStatus.unknown;
  return current < latest ? ReleaseStatus.newer : ReleaseStatus.upToDate;
}

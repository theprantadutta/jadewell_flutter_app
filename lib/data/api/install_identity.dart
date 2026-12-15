import 'dart:io' show Platform;

import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// A random per-install id plus app/build/platform/locale, sent as headers
/// on every request (snake-classic's InstallIdentity), and the install's
/// first-launch time. Contains no PII.
class InstallIdentity {
  InstallIdentity._(this.installId, this.appVersion, this.appBuild, this.platform, this.locale, this.installedAt);

  static const _key = 'install_id';

  /// SharedPreferences: ms since epoch of the first launch that stored it
  /// (the first launch of this install, or of 1.0.9 for older installs).
  static const installedAtKey = 'install_first_launch_ms';

  final String installId;
  final String appVersion;
  final String appBuild;
  final String platform;

  /// Device locale, e.g. `en_US` (`Platform.localeName` without a charset).
  final String locale;

  /// First launch (see [installedAtKey]); analytics `days_since_install`.
  final DateTime installedAt;

  static Future<InstallIdentity> load() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_key);
    if (id == null) {
      id = const Uuid().v4();
      await prefs.setString(_key, id);
    }
    var installedMs = prefs.getInt(installedAtKey);
    if (installedMs == null) {
      installedMs = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt(installedAtKey, installedMs);
    }
    final info = await PackageInfo.fromPlatform();
    final platform = Platform.isIOS ? 'ios' : Platform.isAndroid ? 'android' : Platform.operatingSystem;
    return InstallIdentity._(
      id,
      info.version,
      info.buildNumber,
      platform,
      localeTag(Platform.localeName),
      DateTime.fromMillisecondsSinceEpoch(installedMs),
    );
  }

  /// `en_US.UTF-8` → `en_US`; empty → `und`.
  static String localeTag(String raw) {
    final tag = raw.split('.').first.split('@').first.trim();
    return tag.isEmpty ? 'und' : tag;
  }

  Map<String, String> get headers => {
        'X-Install-Id': installId,
        'X-App-Version': appVersion,
        'X-App-Build': appBuild,
        'X-Platform': platform,
        'X-Locale': locale,
      };
}

/// Whole local calendar days from [installedAt] to [now] (0 on install day).
int daysSinceInstall(DateTime installedAt, DateTime now) {
  final a = installedAt.toLocal(), b = now.toLocal();
  final days = DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  return days < 0 ? 0 : days;
}

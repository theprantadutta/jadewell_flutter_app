import 'api_client.dart';

/// What the store offers, as set on the dashboard (App releases).
class AppRelease {
  const AppRelease({
    required this.latestVersion,
    required this.minimumVersion,
    required this.storeUrl,
    required this.enabled,
  });

  final String latestVersion;
  final String minimumVersion;
  final Uri storeUrl;
  final bool enabled;
}

class AppReleaseApi {
  AppReleaseApi(this._client);

  final ApiClient _client;

  /// Null when it can't be read. Sent without a session: a build too old to
  /// sign in still has to learn that it must update.
  Future<AppRelease?> get(String platform) async {
    final r = await _client.get('/app-release/$platform', authenticated: false);
    final j = r.value;
    if (!r.isSuccess || j == null) return null;
    final url = Uri.tryParse('${j['store_url']}');
    return switch (j) {
      {
        'latest_version': final String latest,
        'minimum_supported_version': final String minimum,
        'enabled': final bool on,
      }
          when url != null && url.isScheme('https') =>
        AppRelease(latestVersion: latest, minimumVersion: minimum, storeUrl: url, enabled: on),
      _ => null,
    };
  }
}

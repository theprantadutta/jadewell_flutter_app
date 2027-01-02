import 'api_client.dart';
import 'api_result.dart';

/// `/notifications/*`.
class NotificationsApi {
  NotificationsApi(this._client);

  final ApiClient _client;

  /// Registers this device for pushes, or updates what it may receive. The
  /// token moves to the signed-in player if another account had it.
  Future<ApiResult<void>> registerToken({
    required String token,
    required String platform,
    required String language,
    required int tzOffsetMinutes,
    required bool allowed,
    required bool reminders,
    required bool friends,
    required bool news,
  }) async {
    final r = await _client.post(
      '/notifications/token',
      body: {
        'token': token,
        'platform': platform,
        'language': language,
        'tz_offset_minutes': tzOffsetMinutes,
        'allowed': allowed,
        'reminders': reminders,
        'friends': friends,
        'news': news,
      },
    );
    return r.isSuccess
        ? ApiResult<void>.success(null, statusCode: r.statusCode)
        : ApiResult.failed(r.failure!, statusCode: r.statusCode, message: r.message);
  }
}

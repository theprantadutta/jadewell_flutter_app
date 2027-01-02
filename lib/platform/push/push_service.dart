/// A server push (docs of the payload: backend ARCHITECTURE.md §7.1).
class PushMessage {
  const PushMessage({required this.type, required this.route, this.title, this.body, this.id});

  /// `friend_request`, `friend_accepted`, `win_back` or `announcement`.
  /// FCM message id; null for one the app showed itself.
  final String? id;
  final String type;

  /// What a tap opens: `home`, `daily` or `friends`.
  final String route;
  final String? title;
  final String? body;

  bool get isFriends => type == 'friend_request' || type == 'friend_accepted';

  /// For a local notification that stands in for a push received in the foreground.
  String get payload => 'push:$type:$route';

  static PushMessage? parsePayload(String? raw) {
    final p = raw?.split(':');
    return p == null || p.length != 3 || p[0] != 'push' ? null : PushMessage(type: p[1], route: p[2]);
  }
}

/// Firebase Cloud Messaging. Never asks for permission: [NotificationService]
/// does, and only after the player said yes to us first.
abstract interface class PushService {
  bool get isSupported;

  /// This device's address for pushes. Created on the first call, so call it only once
  /// notifications are allowed. Null when there is none yet (offline, no Play services).
  Future<String?> token();

  /// A new one replaced the old one.
  Stream<String> get tokenChanges;

  /// Messages that arrive while the app is in front; the OS shows nothing then.
  Stream<PushMessage> get received;

  /// Pushes tapped while the app was in the background.
  Stream<PushMessage> get opened;

  /// The push whose tap started the app, once.
  Future<PushMessage?> launchMessage();
}

class NoOpPush implements PushService {
  const NoOpPush();
  @override
  bool get isSupported => false;
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokenChanges => const Stream.empty();
  @override
  Stream<PushMessage> get received => const Stream.empty();
  @override
  Stream<PushMessage> get opened => const Stream.empty();
  @override
  Future<PushMessage?> launchMessage() async => null;
}

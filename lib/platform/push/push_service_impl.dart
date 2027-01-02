import 'dart:async';

import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../data/diagnostics/error_sink.dart';
import 'push_service.dart';

/// [PushService] on `package:firebase_messaging`.
///
/// Automatic start is off on both platforms (AndroidManifest.xml, Info.plist):
/// no token exists until [token] switches it on. The OS itself shows pushes
/// while the app is in the background, so there is no background handler.
/// The same two files opt in to registration by installation ID
/// (`firebase_messaging_installation_id_enabled`).
class FirebasePushService implements PushService {
  FirebasePushService({this.errors = const NoOpErrorSink()});

  final ErrorSink errors;

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;

  @override
  bool get isSupported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  String? _id;

  /// The Firebase installation ID, which FCM sends to since it retired
  /// registration tokens (needs the two flags named in the class comment).
  @override
  Future<String?> token() async {
    if (_id != null) return _id;
    try {
      // On iOS this also registers with Apple, whose token arrives a moment later.
      if (!_fcm.isAutoInitEnabled) await _fcm.setAutoInitEnabled(true);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (var i = 0; await _fcm.getAPNSToken() == null; i++) {
          if (i == 10) return null; // tried again on the next start or resume
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      await _fcm.register();
      return _id = await FirebaseInstallations.instance.getId();
    } on FirebaseException catch (e) {
      debugPrint('push: not registered (${e.code}: ${e.message})'); // offline, or no Play services
      return null;
    } on Object catch (e, st) {
      debugPrint('push: not registered: $e');
      errors.recordNonFatal(e, st, reason: 'push_register');
      return null;
    }
  }

  @override
  Stream<String> get tokenChanges => _fcm.onRegistered.where((id) => id != _id).map((id) => _id = id);

  @override
  Stream<PushMessage> get received => FirebaseMessaging.onMessage.map(_message);

  @override
  Stream<PushMessage> get opened => FirebaseMessaging.onMessageOpenedApp.map(_message);

  @override
  Future<PushMessage?> launchMessage() async {
    try {
      final m = await _fcm.getInitialMessage();
      return m == null ? null : _message(m);
    } on Object catch (e, st) {
      errors.recordNonFatal(e, st, reason: 'push_launch');
      return null;
    }
  }

  static PushMessage _message(RemoteMessage m) => PushMessage(
    id: m.messageId,
    type: '${m.data['type'] ?? 'other'}',
    route: '${m.data['nav_route'] ?? 'home'}',
    title: m.notification?.title,
    body: m.notification?.body,
  );
}

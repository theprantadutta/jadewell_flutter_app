import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models/cross_promo.dart';

/// The store platform for cross-promotion links: Android (Google Play) or
/// iOS (App Store); null on web and desktop, where More games is hidden.
/// Tests override it to check each store's list.
final storePlatformProvider = Provider<TargetPlatform?>((ref) {
  if (kIsWeb) return null;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => defaultTargetPlatform,
    _ => null,
  };
});

/// The games shown on More games for this platform, in display order.
final promotedGamesProvider = Provider<List<PromotedGame>>(
  (ref) => CrossPromo.forPlatform(ref.watch(storePlatformProvider)),
);

/// Opens [uri] in the store app (or browser); false when nothing opened.
typedef ExternalUrlOpener = Future<bool> Function(Uri uri);

/// `url_launcher` with [LaunchMode.externalApplication]. Tests override it
/// with a fake that records the URL.
final externalUrlOpenerProvider = Provider<ExternalUrlOpener>((ref) => _openExternal);

Future<bool> _openExternal(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    return false;
  }
}

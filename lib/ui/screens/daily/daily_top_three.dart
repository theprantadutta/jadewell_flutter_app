import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/api/api_result.dart';
import '../../../data/repositories/social_repository.dart';
import '../../../state/social_providers.dart';

/// One row of today's top-3 preview on the daily screen.
class DailyTopEntry {
  const DailyTopEntry({required this.rank, required this.name, required this.timeMs, this.stars = 0});

  final int rank;
  final String name;
  final int timeMs;
  final int stars;
}

/// Today's board couldn't be loaded, so nobody knows who leads.
class DailyTopThreeUnavailable implements Exception {
  const DailyTopThreeUnavailable({required this.offline});
  final bool offline;
}

/// Runs once per visit to the daily screen: the daily tab is kept alive, so a
/// page (or a failure) from hours ago is loaded again.
final _refreshOnVisitProvider = Provider.autoDispose<void>((ref) {
  final board = leaderboardProvider(LeaderboardKind.daily);
  Future.microtask(() {
    // Loading: this visit is the first, or someone else asked already.
    if (ref.mounted && !ref.read(board).isLoading) ref.invalidate(board);
  });
});

/// Today's top three, from the (cached, kept-alive) daily leaderboard tab.
/// Empty only when nobody has a verified result yet; throws
/// [DailyTopThreeUnavailable] when the board couldn't be loaded.
final dailyTopThreeProvider = FutureProvider.autoDispose<List<DailyTopEntry>>((ref) async {
  ref.watch(_refreshOnVisitProvider);
  final view = await ref.watch(leaderboardProvider(LeaderboardKind.daily).future);
  final failure = view.failure;
  if (failure != null && view.page == null && !view.isUnavailable) {
    throw DailyTopThreeUnavailable(offline: failure == ApiFailure.offlineOrTransport || failure == ApiFailure.timeout);
  }
  final entries = view.page?.entries ?? const [];
  return [
    for (final e in entries.take(3)) DailyTopEntry(rank: e.rank, name: e.displayName, timeMs: e.timeMs, stars: e.stars),
  ];
});

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../models/settings.dart';
import 'daos/daily_dao.dart';
import 'daos/entitlements_dao.dart';
import 'daos/outbox_dao.dart';
import 'daos/progress_dao.dart';
import 'daos/settings_dao.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The app's Drift database. `*.g.dart` is gitignored: run
/// `dart run build_runner build --delete-conflicting-outputs` after a clone.
@DriftDatabase(
  tables: [
    SettingsTable,
    LayoutProgressTable,
    SavedGameTable,
    GameResultsTable,
    DailyEntriesTable,
    StreakTable,
    EntitlementsTable,
    SyncOutboxTable,
  ],
  daos: [SettingsDao, ProgressDao, DailyDao, EntitlementsDao, OutboxDao],
)
class AppDatabase extends _$AppDatabase {
  /// On-device database (`jadewell.sqlite`), opened on a background isolate.
  AppDatabase() : super(driftDatabase(name: 'jadewell'));

  /// Any executor, e.g. `NativeDatabase.memory()` in tests.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('CREATE INDEX IF NOT EXISTS idx_game_results_played_at ON game_results (played_at)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sync_outbox_due ON sync_outbox (next_attempt_at)');
    },
    onUpgrade: (m, from, to) async {
      // Step by step from the installed version; never drop user data.
      // 1 → 2: Settings → High refresh rate.
      if (from < 2) await m.addColumn(settingsTable, settingsTable.highRefreshRate);
      // 2 → 3: Settings → Daily reminder (on).
      if (from < 3) await m.addColumn(settingsTable, settingsTable.dailyReminder);
      // 3 → 4: Jadewell Plus (a second product; an existing Remove ads row keeps its values).
      // (Created whole if it is somehow missing, e.g. a partial test database.)
      if (from < 4) {
        final exists = await customSelect("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'entitlements'")
            .get();
        if (exists.isEmpty) {
          await m.createTable(entitlementsTable);
        } else {
          await m.addColumn(entitlementsTable, entitlementsTable.plus);
          await m.addColumn(entitlementsTable, entitlementsTable.plusVerifiedAt);
        }
      }
      // 4 → 5: Settings → Language (follows the device).
      if (from < 5) {
        final exists = await customSelect("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'settings'")
            .get();
        if (exists.isEmpty) {
          await m.createTable(settingsTable);
        } else {
          await m.addColumn(settingsTable, settingsTable.language);
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

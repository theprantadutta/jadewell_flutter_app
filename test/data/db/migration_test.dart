import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/data/db/app_database.dart';
import 'package:jadewell_flutter_app/data/models/settings.dart';

void main() {
  test('schema 1 → 3 keeps the saved settings and adds High refresh rate (off) and Daily reminder (on)', () async {
    // The settings table exactly as schema 1 (1.0.0–1.0.5) created it, with a
    // player's saved choices in it.
    final db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
        CREATE TABLE settings (
          id INTEGER NOT NULL DEFAULT 0,
          theme TEXT NOT NULL DEFAULT 'system',
          music INTEGER NOT NULL DEFAULT 1 CHECK (music IN (0, 1)),
          sound_effects INTEGER NOT NULL DEFAULT 1 CHECK (sound_effects IN (0, 1)),
          haptics INTEGER NOT NULL DEFAULT 1 CHECK (haptics IN (0, 1)),
          show_timer INTEGER NOT NULL DEFAULT 1 CHECK (show_timer IN (0, 1)),
          tile_size TEXT NOT NULL DEFAULT 'medium',
          reduce_motion INTEGER NOT NULL DEFAULT 0 CHECK (reduce_motion IN (0, 1)),
          onboarding_done INTEGER NOT NULL DEFAULT 0 CHECK (onboarding_done IN (0, 1)),
          PRIMARY KEY (id)
        )''');
          raw.execute(
            "INSERT INTO settings (id, theme, music, tile_size, onboarding_done) VALUES (0, 'dark', 0, 'large', 1)",
          );
          raw.userVersion = 1;
        },
      ),
    );
    addTearDown(db.close);

    final s = await db.settingsDao.read();
    expect(s.theme, ThemePreference.dark);
    expect(s.music, isFalse);
    expect(s.tileSize, TileSizePreference.large);
    expect(s.onboardingDone, isTrue);
    expect(s.highRefreshRate, isFalse);

    await db.settingsDao.write(s.copyWith(highRefreshRate: true));
    expect((await db.settingsDao.read()).highRefreshRate, isTrue);
    expect(s.dailyReminder, isTrue);
    expect(db.schemaVersion, 5);
  });

  test('schema 2 → 3 keeps the saved settings and adds Daily reminder (on), which persists', () async {
    // The settings table exactly as schema 2 (1.0.6) created it.
    final db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
        CREATE TABLE settings (
          id INTEGER NOT NULL DEFAULT 0,
          theme TEXT NOT NULL DEFAULT 'system',
          music INTEGER NOT NULL DEFAULT 1 CHECK (music IN (0, 1)),
          sound_effects INTEGER NOT NULL DEFAULT 1 CHECK (sound_effects IN (0, 1)),
          haptics INTEGER NOT NULL DEFAULT 1 CHECK (haptics IN (0, 1)),
          show_timer INTEGER NOT NULL DEFAULT 1 CHECK (show_timer IN (0, 1)),
          tile_size TEXT NOT NULL DEFAULT 'medium',
          reduce_motion INTEGER NOT NULL DEFAULT 0 CHECK (reduce_motion IN (0, 1)),
          high_refresh_rate INTEGER NOT NULL DEFAULT 0 CHECK (high_refresh_rate IN (0, 1)),
          onboarding_done INTEGER NOT NULL DEFAULT 0 CHECK (onboarding_done IN (0, 1)),
          PRIMARY KEY (id)
        )''');
          raw.execute(
            "INSERT INTO settings (id, theme, haptics, high_refresh_rate, onboarding_done) VALUES (0, 'light', 0, 1, 1)",
          );
          raw.userVersion = 2;
        },
      ),
    );
    addTearDown(db.close);

    final s = await db.settingsDao.read();
    expect(s.theme, ThemePreference.light);
    expect(s.haptics, isFalse);
    expect(s.highRefreshRate, isTrue);
    expect(s.onboardingDone, isTrue);
    expect(s.dailyReminder, isTrue);

    await db.settingsDao.write(s.copyWith(dailyReminder: false));
    expect((await db.settingsDao.read()).dailyReminder, isFalse);
    expect((await db.settingsDao.read()).highRefreshRate, isTrue);
  });

  test('schema 3 → 4 keeps a bought Remove ads and adds Plus (not owned)', () async {
    // The entitlements table exactly as schemas 1–3 created it, with a
    // verified Remove ads purchase in it.
    final db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
        CREATE TABLE entitlements (
          id INTEGER NOT NULL DEFAULT 0,
          remove_ads INTEGER NOT NULL DEFAULT 0 CHECK (remove_ads IN (0, 1)),
          source TEXT NULL,
          verified_at INTEGER NULL,
          PRIMARY KEY (id)
        )''');
          raw.execute(
            "INSERT INTO entitlements (id, remove_ads, source, verified_at) VALUES (0, 1, 'play', 1765000000)",
          );
          raw.userVersion = 3;
        },
      ),
    );
    addTearDown(db.close);

    final row = (await db.entitlementsDao.read())!;
    expect(row.removeAds, isTrue);
    expect(row.source, 'play');
    expect(row.verifiedAt, isNotNull);
    expect(row.plus, isFalse);
    expect(row.plusVerifiedAt, isNull);

    final at = DateTime.utc(2026, 12, 15);
    await db.entitlementsDao.setPlus(true, source: 'play', verifiedAt: at);
    final after = (await db.entitlementsDao.read())!;
    expect(after.plus, isTrue);
    expect(after.plusVerifiedAt!.toUtc(), at);
    expect(after.removeAds, isTrue, reason: 'writing Plus leaves Remove ads alone');
    expect(after.verifiedAt, row.verifiedAt);
  });

  test('schema 4 → 5 keeps the saved settings and adds Language (follows the device), which persists', () async {
    // The settings table exactly as schemas 3 and 4 (1.1.0) created it.
    final db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
        CREATE TABLE settings (
          id INTEGER NOT NULL DEFAULT 0,
          theme TEXT NOT NULL DEFAULT 'system',
          music INTEGER NOT NULL DEFAULT 1 CHECK (music IN (0, 1)),
          sound_effects INTEGER NOT NULL DEFAULT 1 CHECK (sound_effects IN (0, 1)),
          haptics INTEGER NOT NULL DEFAULT 1 CHECK (haptics IN (0, 1)),
          show_timer INTEGER NOT NULL DEFAULT 1 CHECK (show_timer IN (0, 1)),
          tile_size TEXT NOT NULL DEFAULT 'medium',
          reduce_motion INTEGER NOT NULL DEFAULT 0 CHECK (reduce_motion IN (0, 1)),
          high_refresh_rate INTEGER NOT NULL DEFAULT 0 CHECK (high_refresh_rate IN (0, 1)),
          daily_reminder INTEGER NOT NULL DEFAULT 1 CHECK (daily_reminder IN (0, 1)),
          onboarding_done INTEGER NOT NULL DEFAULT 0 CHECK (onboarding_done IN (0, 1)),
          PRIMARY KEY (id)
        )''');
          raw.execute("INSERT INTO settings (id, theme, music, onboarding_done) VALUES (0, 'dark', 0, 1)");
          raw.userVersion = 4;
        },
      ),
    );
    addTearDown(db.close);

    final s = await db.settingsDao.read();
    expect(s.theme, ThemePreference.dark);
    expect(s.music, isFalse);
    expect(s.onboardingDone, isTrue);
    expect(s.language, isNull);

    await db.settingsDao.write(s.copyWith(language: () => 'bn'));
    expect((await db.settingsDao.read()).language, 'bn');
    await db.settingsDao.write((await db.settingsDao.read()).copyWith(language: () => null));
    expect((await db.settingsDao.read()).language, isNull);
  });

  test('a fresh install has Daily reminder on', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    expect((await db.settingsDao.read()).dailyReminder, isTrue);
    await db.settingsDao.write(const AppSettings(dailyReminder: false));
    expect((await db.settingsDao.read()).dailyReminder, isFalse);
  });
}

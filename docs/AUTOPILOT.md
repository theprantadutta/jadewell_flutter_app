# Autopilot guide (Windows and macOS sessions)

How to make the app play itself, make store screenshots with sample data, research store keywords and fill in the
store consoles. Written on Windows on 2026-12-29. Steps marked **Mac: untested** have not been run on a Mac yet; fix
this file when you do.

## The owner's rules

- **60 fps first.** No new version goes out before a profile build of that code has been measured on a real device,
  splash included.
- **Play Console labels:** always "Don't label assets". Mark nothing as AI-generated.
- **Nothing is sent for review or published without the owner's OK.** Drafts are fine.
- Commit messages carry no co-author line and name no AI tool. Push only when the owner says so.
- Phones and tablets go back to the home screen whenever they're not in use. Other sessions share them: ask first.
- No Unity Ads or Liftoff in Jadewell. No CI, no Sentry.
- Store texts may say "No ads while you play a board", never plain "No ads" (`docs/store/KEYWORDS.md`).

## 1. The app plays itself (demo mode)

`lib/ui/demo/demo_driver.dart`. Only in debug and profile builds, and only with `JW_DEMO=true`; a release build leaves
it out. Progress stays in memory, nothing syncs and no ads load, so an account on the device is safe.

It loops through splash, home, collection, a whole board with hints, undo and shuffle, the cleared screen, then every
other screen, and swaps dark and light after each loop. Every step logs a line:
`JWPERF seg=game:turtle frames=6104 ... over_budget=1 (0.0%) severe=0`.

| Define | Effect |
|---|---|
| `JW_DEMO=true` | The app plays itself |
| `JW_LANGUAGE_TOUR=true` (with `JW_DEMO`) | Shows the main screens in all 15 languages and logs `[SHOT] <language>/<screen>` |
| `JW_TOUR_LANGUAGES=ar.bn` | Limits the tour to these, separated by dots |
| `JW_TRACE=true` | Adds a trace to look into slow frames (`tool/perf/trace.py`) |

**Android, from Windows or a Mac** (needs `adb`):

```bash
flutter build apk --profile --dart-define=JW_DEMO=true
tool/perf/profile.sh <serial> 420 --no-build   # plays 7 minutes, then prints slow frames per screen
tool/perf/splash.sh <serial> 5                 # 5 cold starts
python3 tool/shots/language_tour.py <serial> <folder>   # needs a JW_LANGUAGE_TOUR build installed
```

- Pass: next to no slow frames in `game:*`, and `missed=0` on every `splash_native` line. A few slow frames while a
  screen opens are normal. Compare with the table in `docs/PERFORMANCE.md`.
- Check the log for "overflowed", "No Material" and "Exception" after every run.
- One interrupted run says nothing: if another app came to the front, repeat it.
- 2.2.0 (14), 2027-01-02: `profile.sh` on A24 7 / 16,694 slow frames in play, 1.4% on the other screens; splash 0 to 1 dropped. Tablet not measured.
- 2.1.0 (13), 2026-12-31: `perf_test` on A24 2 / 983 slow builds and 0 slow rasters, tablet 4 / 932 and 0; splash 0 dropped once warm (6 to 8 on the first start after installing).
- 2.0.0 (12), 2026-12-29: A24 5 / 16,706 slow frames in play, tablet 1 / 7,923, splash 0 dropped on both.

**iPhone and iPad (Mac: untested):** `flutter run --profile --dart-define=JW_DEMO=true -d <device>`. The `JWPERF` lines
should appear in that console. `profile.sh`, `splash.sh` and `language_tour.py` use `adb`, so they're Android only, and
the native splash timing (`SplashPerf.kt`) has no iOS twin.

### Demo mode is not a release test

It has no ads, no store and no saved data. Before a release also run the real
app (a profile build uses Google's test ads) on a phone and a tablet:

- Hint, Shuffle, second chance, head start, unlock and streak repair: the
  video plays and the reward arrives.
- The same with the per-board limit reached, offline, and with the video
  closed early: each shows a toast that says why. Nothing fails silently.
- Leave the app with a dialog open, come back, and use its buttons.
- The phone's own Back on every screen: it never closes the app from inside.
- Once more with `--dart-define=JW_PLUS=true` (Plus on, never in release).

## 2. Screenshots with sample data

`test/store_shots_test.dart` draws the real screens as pictures. No device, account or server is needed.

**Where the sample data is** (edit there to change what the pictures show):

| Shown | In the test |
|---|---|
| Leaderboard names and times | `_leaders`; the daily top 3 is in the `daily` test |
| Daily streak and week | `_daily` |
| Stars and progress on home and collection | `played()` |
| Boards in play | the `('board', 'turtle', 42, 9, ...)` list: layout, deal number, pairs already matched, hint, theme. Same numbers, same board |
| Cleared screen | `_Cleared` |

**Make them:**

```bash
python3 tool/store/fonts.py      # Windows only, see below
JW_STORE_SHOTS=en,es,pt,de,fr,it,id,pl,tr,ar flutter test test/store_shots_test.dart --update-goldens
JW_STORE_SHOTS=ru    flutter test test/store_shots_test.dart --update-goldens
JW_STORE_SHOTS=hi,bn flutter test test/store_shots_test.dart --update-goldens
JW_STORE_SHOTS=ja    flutter test test/store_shots_test.dart --update-goldens
JW_STORE_SHOTS=ko    flutter test test/store_shots_test.dart --update-goldens
python3 tool/store/generate.py --out <folder> --languages en,es,...
```

Screens go to `build/store_shots/`. `generate.py` puts them on one koi pond that runs across all 8 pictures from day to
night, with captions from `tool/store/captions.json`. It needs Pillow and Chrome.

**On a Mac (run on 2026-12-29):**

- After a pull run `dart run build_runner build` first: the Drift code isn't committed, and an old copy breaks the build.
- Set Chrome's path: `export CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"`.
- `fonts.py` copies Windows fonts. Instead, put full Noto fonts (github.com/notofonts; the Google Fonts CSS links only
  give a small Latin part) in `build/store_fonts/`, named
  `ru-`, `indic-`, `ja-` and `ko-`, each with `regular.ttf` and `bold.ttf`. `indic` must cover both Devanagari and
  Bengali, or run `hi` and `bn` apart and swap the file. Never bundle these with the app.
- Look at one picture per script. Boxes instead of letters mean the font didn't load.

**App Store pictures** use the same scripts with Apple's two required sizes, 1206 x 2622 (iPhone 6.3") and 2064 x 2752
(iPad 13"), checked 2026-12-29:

```sh
JW_STORE_DEVICES=phone,ipad JW_STORE_SHOTS=en flutter test test/store_shots_test.dart --update-goldens
python3 tool/store/generate.py --out build/app_store --languages en --only iphone-6.3in,ipad-13in
```

They are JPEG because Apple takes no transparency. Texts: `python3 tool/store/app_store.py` writes
`docs/store/app_store_listing.json` and checks Apple's limits and repeated words. How they get into App Store Connect is
in `docs/store/APP_STORE.md`.

## 3. Keyword research

Results and rules are in `docs/store/KEYWORDS.md`. To repeat it:

1. Open AppTweak's free Keyword Suggest page and paste in `tool/store/apptweak.js`.
2. Run `suggest([['us', 'mahjong'], ['jp', '麻雀']])` and read `R` and `LG` about 90 seconds per search later. Refused
   requests in `LG` mean the result can't be trusted: wait and search again.
3. Check how hard a word is on AppBrain:
   `https://www.appbrain.com/keyword-search?q=<word>&country=<cc>`. "Easy" or "Medium" is realistic for a small app.
4. Lead the title with the best word that is realistic, put the hard words in the description, and check that each
   claim is true in the code.
5. Edit `tool/store/listing.py` and run it (`PYTHONUTF8=1` on Windows). It writes `docs/store/play_listing.json` and
   checks the lengths.

These are Google Play suggestions. Apple differs: it has a hidden 100-character keyword field and ignores the
description for search, so pick App Store words separately (switch the tool's store to iOS). Another developer
already has "Jadewell: Mahjong Solitaire" there (`docs/store/APP_STORE.md`).

## 4. Filling in Play Console

Done this way for 2.0.0, all in the owner's Chrome.

**Texts.** Store listings, Default store listing, "Import a file". It takes a JSON of
`{"de-DE": {"app_name", "short_description", "full_description"}}` for all languages at once. The import is done by AI
and can change text: it swaps some Bengali full stops (U+0964) for Chinese ones (U+3002), in 2.0.0 and again in
2.2.0. Compare every language with `play_listing.json` afterwards.

**Pictures.**

1. `python3 tool/store/bundle.py <pictures folder> <output folder>`. The browser tool sends about 10 MB per call.
2. Paste in `tool/store/play_console.js`, upload the bundles one per call into the box it adds, then
   `runAll([['es-419', 'es'], ['es-ES', 'es'], ['pt-BR', 'pt'], ...])`. About 75 seconds a language, saved as a draft.
   The file is a tidied copy of what ran on 2026-12-29, so try one language first.
3. Keep the tab in front. Chrome slows hidden tabs a lot; taking a screenshot every 10 seconds keeps it going.
4. Icon and feature graphic: remove the old one, open its library, upload. English only, the others inherit them.
5. Reload the page and check the names and their order in every language.

**Label question.** On the Review step choose "Don't label assets", then Save. That only moves the changes to
Publishing overview.

**Release.** Production, Create new release. Paste `docs/store/release_notes_<version>.txt`, whose `<en-US>` tags fill
every language. The app bundle is too big for the browser tool, so the owner drops it in:
`build/app/outputs/bundle/release/app-release.aab`. Leave it in that folder.

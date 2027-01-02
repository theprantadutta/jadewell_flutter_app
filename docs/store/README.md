# Store listing assets

Google Play, Koi Garden design. All of it was entered in Play Console on 2026-12-29 and waits there for the 2.0.0
release; it isn't live yet. The live text is in `PLAY_LISTING_EN.md`. How to do all this again: `../AUTOPILOT.md`.

- `play_listing.json`: title, short and full description for every language. Written by
  `tool/store/listing.py`, which also checks the length limits.
- `release_notes_2.2.0.txt`: "What's new" in every language, ready to paste.
- `app_store_listing.json`: the App Store texts of every language, written by `tool/store/app_store.py`. The App Store
  screenshots come from `generate.py` too (`../AUTOPILOT.md`, section 2).
- `KEYWORDS.md`: the search words behind those texts.
- `play-store-icon-512.png`, `play-feature-graphic-1024x500.png`: icon and feature graphic.
- Screenshots: 8 each for phone, 7 inch and 10 inch tablet, in 15 languages. Too big for git; they are in
  `Koi-Garden-Implementation/store/screenshots/<set>/<language>/` next to this repo.

## Making the pictures again

One run renders one script, because the test renderer has no system fonts:

```bash
python tool/store/fonts.py
JW_STORE_SHOTS=en,es,pt,de,fr,it,id,pl,tr,ar flutter test test/store_shots_test.dart --update-goldens
JW_STORE_SHOTS=ru flutter test test/store_shots_test.dart --update-goldens   # then hi,bn | ja | ko
python tool/store/generate.py --out <dir> --languages en,es,...
```

The screens are the real app widgets with a sample account. Captions are in `tool/store/captions.json`.

The images in `play-store-screenshots/`, `play-store-tablet-screenshots/` and `app-store-screenshots/` still show the
old design. See `APP_STORE.md` for the App Store name and the iOS setup.

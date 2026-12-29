"""Copies the Windows fonts for the scripts Outfit lacks to build/store_fonts/.

Phones draw Cyrillic, Devanagari, Bengali, Japanese and Korean with their own
system font. The test renderer has none, so test/store_shots_test.dart loads
these instead. Only for rendering pictures: never bundle them with the app.
"""

from pathlib import Path

from fontTools.ttLib import TTCollection

FONTS = Path("C:/Windows/Fonts")
OUT = Path(__file__).resolve().parents[2] / "build" / "store_fonts"
WANTED = {
    "indic": ("Nirmala.ttc", "Nirmala UI", "Nirmala UI Bold"),
    "ja": (("YuGothM.ttc", "Yu Gothic UI Regular"), ("YuGothB.ttc", "Yu Gothic UI Bold")),
}


def pick(file, name):
    for font in TTCollection(FONTS / file).fonts:
        if font["name"].getDebugName(4) == name:
            return font
    raise SystemExit(f"{name} is not in {file}")


OUT.mkdir(parents=True, exist_ok=True)
file, regular, bold = WANTED["indic"]
pick(file, regular).save(OUT / "indic-regular.ttf")
pick(file, bold).save(OUT / "indic-bold.ttf")
for (file, name), weight in zip(WANTED["ja"], ("regular", "bold")):
    pick(file, name).save(OUT / f"ja-{weight}.ttf")
for out, file in {"ko-regular": "malgun", "ko-bold": "malgunbd", "ru-regular": "segoeui", "ru-bold": "segoeuib"}.items():
    (OUT / f"{out}.ttf").write_bytes((FONTS / f"{file}.ttf").read_bytes())
print("\n".join(sorted(p.name for p in OUT.iterdir())))

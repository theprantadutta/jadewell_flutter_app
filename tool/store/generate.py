"""Builds the store pictures: icon, feature graphic and framed screenshots.

    JW_STORE_SHOTS=en,de flutter test test/store_shots_test.dart --update-goldens
    python tool/store/generate.py --out <dir> [--languages en,de] [--only phone]
    python tool/store/generate.py --out <dir> --languages en,de --only iphone-6.3in,ipad-13in   # App Store

The eight screenshots of a set are cut from one wide picture: a single koi pond
that goes from day to night, with the koi swimming from one screenshot into the
next. Captions live in tool/store/captions.json.

Needs Pillow and Google Chrome (headless), like tool/brand/generate.py.
"""

import argparse
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tool" / "brand"))
from generate import CHROME, DEFS, PAIR, bg, ring  # noqa: E402

ORDER = ["board", "home", "hint", "daily", "collection", "leaderboard", "cleared", "dark"]
CAPTIONS = json.loads((ROOT / "tool/store/captions.json").read_text(encoding="utf8"))

# name: (width, height, screens folder, screen width, caption height)
# Lengths other than the first two are on a canvas 1080 wide.
SETS = {
    "phone": (1080, 1920, "phone", 706, 330),
    "tablet-7in": (1080, 1920, "tablet", 906, 330),
    "tablet-10in": (1440, 2560, "tablet", 906, 330),
    # App Store: the sizes Apple requires. Saved as JPEG, since it takes no alpha.
    "iphone-6.3in": (1206, 2622, "phone", 850, 390),
    "ipad-13in": (2064, 2752, "ipad", 820, 262),
}
APPLE = ("iphone-6.3in", "ipad-13in")

# --- pond art, from the Koi Garden design --------------------------------------

BLOOM = (
    ring(10, 36, "M0 0Q-21-17 0-37Q21-17 0 0", ["#ffc4c9", "#ff98a4"])
    + ring(7, 51, "M0 0Q-15-13 0-23Q15-13 0 0", ["#fff0e7"])
    + '<circle r="8" fill="#ffad48"/>'
)


def at(x, y, s=1.0, r=0, body=""):
    return f'<g transform="translate({x} {y}) rotate({r}) scale({s})">{body}</g>'


def koi(patch="#ff6944"):
    # Centred on the body; the head points right.
    return (
        '<g transform="translate(34 2)"><path d="M-49 8Q-103-16-115 31Q-113 55-144 53L-123 43L-145 34Q-128 40-121 23Q-109-17-60-13'
        'M-13-12Q-36-50-51-32L-37-8M-9 11Q-26 51-46 39L-32 6" fill="#58b5a4"/>'
        '<path d="M-101 7C-28-17-23-40 19-28C59-18 53 22 16 28Q-9 34-49 11Q-66 4-101 7" fill="#fffef2"/>'
        f'<path d="M4-30Q26-29 32-18Q19 12 4 7Q-13 3 4-30M-45-12L-26-22Q-8-13-22 6L-35 17L-50 11Z" fill="{patch}"/>'
        '<circle cx="31" cy="-12" r="3" fill="#073d47"/><circle cx="31" cy="12" r="3" fill="#073d47"/></g>'
    )


def pad(fill="#2f9a7c"):
    veins = "".join(
        f'<path d="M0 0L{40 * math.cos(math.radians(a)):.1f} {40 * math.sin(math.radians(a)):.1f}" '
        'stroke="#ffffff" stroke-opacity=".16" stroke-width="1.4"/>'
        for a in range(50, 330, 40)
    )
    return f'<path d="M0 0L43-12A45 45 0 1 0 44 10Z" fill="{fill}"/>{veins}'


def rings(x, y, n, step, flat=0.55):
    return "".join(
        f'<ellipse cx="{x}" cy="{y}" rx="{60 + i * step}" ry="{(60 + i * step) * flat:.0f}" fill="none" '
        f'stroke="#ffffff" stroke-opacity="{0.2 * (1 - i / n):.3f}" stroke-width="2.5"/>'
        for i in range(n)
    )


# --- fonts ---------------------------------------------------------------------

FONTS = "".join(
    f"@font-face{{font-family:Outfit;font-weight:{w};src:url('{(ROOT / f'assets/fonts/Outfit-{n}.ttf').as_uri()}')}}"
    for n, w in (("Medium", 500), ("SemiBold", 600), ("Bold", 700))
) + f"@font-face{{font-family:JwArabic;font-weight:700;src:url('{(ROOT / 'assets/fonts/NotoSansArabic-Bold.ttf').as_uri()}')}}"
FAMILY = "Outfit,JwArabic,'Noto Sans','Segoe UI','Nirmala UI','Yu Gothic UI','Malgun Gothic',sans-serif"


def shoot(html, w, h):
    with tempfile.TemporaryDirectory() as tmp:
        page, out = Path(tmp) / "i.html", Path(tmp) / "o.png"
        page.write_text(
            f"<!doctype html><meta charset=utf-8><style>{FONTS}*{{margin:0;box-sizing:border-box}}"
            f"body{{width:{w}px;height:{h}px;overflow:hidden;font-family:{FAMILY}}}</style>{html}",
            encoding="utf8",
        )
        subprocess.run(
            [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files",
             "--force-device-scale-factor=1", f"--user-data-dir={tmp}/p", "--virtual-time-budget=4000",
             f"--window-size={w},{h + 200}", f"--screenshot={out}", page.as_uri()],
            check=True, capture_output=True, timeout=110,
        )
        return Image.open(out).convert("RGB").crop((0, 0, w, h))


# --- screenshots -----------------------------------------------------------------


def pond(total, h=1920):
    """Everything behind the screens, on a canvas [total] x [h]."""
    w = 1080
    k = h / 1920  # the art is placed on a canvas 1920 high; only the places move
    s = f'<rect width="{total}" height="{h}" fill="url(#pond)"/><rect width="{total}" height="{h}" fill="url(#depth)"/>'
    for i, (y, n) in enumerate([(430, 8), (1500, 7), (520, 8), (1380, 7), (460, 8), (1540, 7), (500, 8), (1300, 9)]):
        s += rings(i * w + (180 if i % 2 else 900), y * k, n, 95)
    # Koi on the seams, so each one swims from a screenshot into the next.
    for i, (y, size, turn, patch) in enumerate([
        (1560, 2.5, -24, "#ff6944"), (620, 2.3, 20, "#ff6944"), (1500, 2.6, -16, "#ffad48"), (560, 2.2, 28, "#ff6944"),
        (1580, 2.4, -26, "#ff6944"), (600, 2.4, 16, "#ffad48"), (1520, 2.6, -20, "#ff6944"),
    ]):
        s += at((i + 1) * w, y * k, size, turn, koi(patch))
    for x, y, size, turn, fill in [
        (40, 1640, 3.3, 20, "#2f9a7c"), (200, 1840, 2.0, 160, "#58b98f"), (1010, 560, 2.2, 200, "#2f9a7c"),
        (1240, 1760, 2.8, 80, "#2a9076"), (2100, 1700, 2.6, 10, "#2f9a7c"), (2230, 500, 1.9, 120, "#58b98f"),
        (3300, 1780, 3.0, 50, "#2a9076"), (3180, 520, 2.0, 230, "#2f9a7c"), (4370, 1740, 2.8, 140, "#2a9076"),
        (4260, 460, 1.7, 20, "#4fae88"), (5330, 1500, 2.4, 60, "#24806b"), (5480, 1800, 2.8, 200, "#24806b"),
        (6420, 1780, 2.8, 30, "#1f7665"), (6560, 520, 2.0, 100, "#1f7665"), (7620, 1720, 2.4, 160, "#1a6a5e"),
        (8590, 620, 2.8, 210, "#1a6a5e"), (8560, 1760, 3.4, 40, "#1a6a5e"),
    ]:
        s += at(x, y * k, size, turn, pad(fill))
    for x, y, size in [(30, 1600, 2.6), (1240, 1740, 2.1), (2230, 490, 1.5), (3320, 1760, 2.3), (4370, 1730, 2.1),
                       (5480, 1790, 2.1), (6560, 510, 1.6), (8590, 610, 2.2), (8550, 1740, 2.6)]:
        s += at(x, y * k, size, 0, BLOOM)
    for i in range(80):
        x, y = i * 1187 % total, i * i * 211 % h
        s += at(x, y, 1.1 + i % 3 * .3, i * 47, '<path d="M0-11Q9-2 0 11Q-9-2 0-11" fill="#ffb9b4" fill-opacity=".7"/>')
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{total}" height="{h}" viewBox="0 0 {total} {h}" '
        'style="position:absolute;inset:0"><defs><linearGradient id="pond"><stop stop-color="#0b857b"/>'
        '<stop offset=".62" stop-color="#066b6a"/><stop offset="1" stop-color="#0c333c"/></linearGradient>'
        '<linearGradient id="depth" x2="0" y2="1"><stop stop-color="#04363d" stop-opacity="0"/>'
        f'<stop offset="1" stop-color="#04363d" stop-opacity=".55"/></linearGradient></defs>{s}</svg>'
    )


def screenshots(name, language, out):
    w, h, folder, screen_w, cap = SETS[name]
    k = w / 1080
    tall = round(h / k)
    cells = ""
    for i, shot in enumerate(ORDER):
        src = ROOT / "build/store_shots" / folder / language / f"{shot}.png"
        if not src.exists():
            raise SystemExit(f"missing {src}: run test/store_shots_test.dart first")
        dark = shot == "dark"
        cells += (
            f'<section style="left:{i * 1080}px"><h1><span>{CAPTIONS[language][shot]}</span></h1>'
            f'<div class="screen{" night" if dark else ""}"><img src="{src.as_uri()}"></div></section>'
        )
    rtl = ' dir="rtl"' if language == "ar" else ""
    tight = "normal" if language in ("ar", "hi", "bn", "ja", "ko") else "-.022em"
    html = (
        "<style>"
        f"main{{position:absolute;width:8640px;height:{tall}px;zoom:{k}}}"
        f"section{{position:absolute;top:0;width:1080px;height:{tall}px}}"
        f"h1{{height:{cap}px;padding:44px 70px 0;display:flex;align-items:center;justify-content:center;text-align:center;"
        f"color:#fffef7;font-size:92px;line-height:1.08;font-weight:700;letter-spacing:{tight};text-wrap:balance;word-break:{'keep-all' if language == 'ko' else 'normal'}}}"
        f".screen{{position:absolute;top:{cap + 36}px;left:{(1080 - screen_w - 32) // 2}px;width:{screen_w + 32}px;padding:16px;"
        "border-radius:84px;background:#05373d;box-shadow:0 34px 80px #00212999,0 0 0 2px #ffffff26}"
        ".screen.night{background:#0a4a4c}"
        ".screen img{display:block;width:100%;border-radius:68px}"
        f"</style><main{rtl}>{pond(8640, tall)}{cells}</main>"
        "<script>for(const h of document.querySelectorAll('h1')){const s=h.firstChild;let f=92;"
        "while(f>50&&(s.offsetHeight>210||s.offsetWidth>944||s.scrollWidth>944))h.style.fontSize=--f+'px'}</script>"
    )
    # Chrome can't draw a page wider than 16384 px, so a big set comes in halves.
    halves = 2 if w * 8 > 16000 else 1
    wide = Image.new("RGB", (w * 8, h))
    for i in range(halves):
        shift = f"<style>main{{left:{-i * 4320}px}}</style>"
        wide.paste(shoot(html + shift, w * 8 // halves, h), (i * w * 4, 0))
    target = out / "screenshots" / name / language
    target.mkdir(parents=True, exist_ok=True)
    for i, shot in enumerate(ORDER):
        one = wide.crop((i * w, 0, (i + 1) * w, h))
        if name in APPLE:
            one.save(target / f"{i + 1:02d}-{shot}.jpg", quality=92, subsampling=0, optimize=True)
        else:
            one.save(target / f"{i + 1:02d}-{shot}.png", optimize=True)


# --- icon and feature graphic ------------------------------------------------------


def icon(out):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 256 256">{DEFS}{bg()}{PAIR}</svg>'
    shoot(f"<style>svg{{display:block}}</style>{svg}", 1024, 1024).resize((512, 512), Image.LANCZOS).save(
        out / "icon-512.png", optimize=True
    )


def feature(out):
    art = (
        '<defs><linearGradient id="water" x2="1" y2="1"><stop stop-color="#0b857b"/><stop offset="1" stop-color="#083f48"/>'
        "</linearGradient></defs>"
        '<rect width="1024" height="500" fill="url(#water)"/>' + rings(742, 262, 9, 62, .62)
        + at(1000, 60, 2.3, 200, pad()) + at(560, 466, 1.7, 30, pad("#2a9076")) + at(20, 30, 1.9, 60, pad("#2a9076"))
        + at(955, 440, 1.9, 120, pad("#58b98f"))
        + at(1000, 52, 1.7, 0, BLOOM) + at(560, 462, 1.05, 0, BLOOM)
        + at(618, 118, 1.25, -28, koi()) + at(905, 372, 1.3, 146, koi("#ffad48"))
        + f'<g transform="translate(584 92) scale(1.38)">{PAIR}</g>'
        + "".join(
            at(x, y, .9 + i % 3 * .2, i * 47,
               '<path d="M0-11Q9-2 0 11Q-9-2 0-11" fill="#ffb9b4" fill-opacity=".75"/>')
            for i, (x, y) in enumerate([(172, 60), (330, 96), (24, 330), (470, 60), (250, 410), (120, 455), (400, 380), (960, 250)])
        )
    )
    html = (
        "<style>h1{position:absolute;left:64px;top:158px;font-size:108px;line-height:1;font-weight:700;letter-spacing:-.035em;"
        "color:#fffef7}p{position:absolute;left:70px;top:284px;font-size:40px;font-weight:600;color:#bff3df}svg{display:block}"
        f'</style><svg xmlns="http://www.w3.org/2000/svg" width="1024" height="500">{DEFS}{art}</svg>'
        "<h1>Jadewell</h1><p>Mahjong solitaire</p>"
    )
    shoot(html, 1024, 500).save(out / "feature-1024x500.png", optimize=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--languages", default="en")
    ap.add_argument("--only", default="icon,feature,phone,tablet-7in,tablet-10in")
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    for part in a.only.split(","):
        if part == "icon":
            icon(a.out)
        elif part == "feature":
            feature(a.out)
        else:
            for language in a.languages.split(","):
                screenshots(part, language, a.out)


if __name__ == "__main__":
    main()

"""Renders every Garden Pair brand asset from the vector master below.

    python tool/brand/generate.py [--previews <dir>]

Needs Pillow and Google Chrome (headless, used as the SVG rasteriser; set
CHROME to its path if it isn't in the default Windows location).

Writes the Android launcher layers and legacy mipmaps, the notification glyph,
the iOS, macOS, web and Windows icons, the iOS launch blossom and assets/brand.
The native splash itself is drawn in code (docs/ARCHITECTURE.md, Splash).
"""

import argparse
import math
import os
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
CHROME = os.environ.get("CHROME", r"C:\Program Files\Google\Chrome\Application\chrome.exe")
MASTER = 2048

# --- Garden Pair (Jadewell-Logos/Jadewell-Garden-Pair.svg), 256 unit canvas ---

LEAVES = "M122 178C64 186 40 144 29 112Q86 106 122 178M134 178C192 186 216 144 227 112Q170 106 134 178"
SIDE = "M114 160Q61 133 65 65Q101 90 114 160M142 160Q195 133 191 65Q155 90 142 160"
CORE = "M128 159Q80 102 128 39Q176 102 128 159"
WATER = "M78 193Q128 209 178 193"
BACK = "translate(-14 30) rotate(-15 101 102) scale(.8)"
FRONT = "translate(66 29) rotate(13 106 105) scale(.8)"
SEAL_BACK = "translate(61 57) scale(.53)"
SEAL_FRONT = "translate(49 48) scale(.62)"

DEFS = (
    '<defs><linearGradient id="bg" x1=".18" y1="0" x2=".82" y2="1"><stop stop-color="#94e5ac"/>'
    '<stop offset="1" stop-color="#079388"/></linearGradient>'
    '<linearGradient id="deep" x1=".18" y1="0" x2=".82" y2="1"><stop stop-color="#17464a"/>'
    '<stop offset="1" stop-color="#09272f"/></linearGradient>'
    '<linearGradient id="ivory" x1=".18" y1="0" x2=".82" y2="1"><stop stop-color="#ffffff"/>'
    '<stop offset="1" stop-color="#ffefd5"/></linearGradient></defs>'
)


def tile(place, seal, side, core):
    return (
        f'<g transform="{place}"><rect x="48" y="33" width="160" height="202" rx="34" fill="#075056"/>'
        '<rect x="48" y="25" width="160" height="201" rx="34" fill="#7adac1"/>'
        '<rect x="48" y="20" width="160" height="194" rx="34" fill="url(#ivory)"/>'
        f'<g transform="{seal}"><path d="{LEAVES}" fill="#006662"/><path d="{SIDE}" fill="{side}"/>'
        f'<path d="{CORE}" fill="{core}"/>'
        f'<path d="{WATER}" fill="none" stroke="#006662" stroke-width="9" stroke-linecap="round"/></g></g>'
    )


PAIR = tile(BACK, SEAL_BACK, "#13a389", "#006662") + tile(FRONT, SEAL_FRONT, "#ff865c", "#f25045")

# One colour version: solid faces, the lotus cut out, a gap around the front
# tile so the overlap still reads, and the raised edge as a separate band.
def glyph(gap=7, seal_scale=1.0, band=True, water=True):
    def cut(seal):
        s = f'<path d="{LEAVES}{SIDE}{CORE}" stroke="#000" stroke-width="{5 if seal_scale > 1.2 else 0}"/>'
        if water:
            s += f'<path d="{WATER}" fill="none" stroke="#000" stroke-width="{11 * seal_scale}" stroke-linecap="round"/>'
        k = seal_scale
        return f'<g transform="translate(128 117) scale({k}) translate(-128 -117) {seal}">{s}</g>'

    face = '<rect x="48" y="20" width="160" height="{h}" rx="34" fill="{f}"/>'
    whole = '<rect x="48" y="20" width="160" height="215" rx="34"'

    def one(name, place, seal, minus=""):
        edge = (
            f'<g transform="{place}">{whole} fill="#fff"/>'
            + '<rect x="42" y="12" width="172" height="209" rx="38" fill="#000"/></g>'
        ) if band else ""
        return (
            f'<mask id="{name}" maskUnits="userSpaceOnUse" x="0" y="0" width="256" height="256">{edge}'
            f'<g transform="{place}">{face.format(h=194 if band else 215, f="#fff")}{cut(seal)}</g>{minus}</mask>'
        )

    # The gap is in tile units (the tiles are scaled .8).
    outline = f'<g transform="{FRONT}">{whole} fill="#000" stroke="#000" stroke-width="{gap * 2 / .8}"/></g>'
    return (
        "<defs>" + one("a", BACK, SEAL_BACK, outline) + one("b", FRONT, SEAL_FRONT) + "</defs>"
        '<rect width="256" height="256" fill="#fff" mask="url(#a)"/>'
        '<rect width="256" height="256" fill="#fff" mask="url(#b)"/>'
    )


def svg(body, view="0 0 256 256", size=1024):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="{view}">{body}</svg>'


def bg(fill="bg", rx=0):
    return f'<rect width="256" height="256" rx="{rx}" fill="url(#{fill})"/>'


def about(cx, cy, k, body):
    """[body] scaled by k with (cx, cy) moved to the canvas centre."""
    return f'<g transform="translate(128 128) scale({k}) translate({-cx} {-cy})">{body}</g>'


def ring(n, step, d, fills):
    return "".join(f'<path transform="rotate({step * j})" d="{d}" fill="{fills[j % len(fills)]}"/>' for j in range(n))


BLOOM = (
    ring(10, 36, "M0 0Q-21-17 0-37Q21-17 0 0", ["#ffc4c9", "#ff98a4"])
    + ring(7, 51, "M0 0Q-15-13 0-23Q15-13 0 0", ["#fff0e7"])
    + '<circle r="8" fill="#ffad48"/>'
)

# --- rendering ---------------------------------------------------------------

_cache = {}


def render(markup):
    """The SVG at MASTER px, RGBA."""
    if markup in _cache:
        return _cache[markup]
    with tempfile.TemporaryDirectory() as tmp:
        page, out = Path(tmp) / "i.html", Path(tmp) / "o.png"
        page.write_text(
            "<!doctype html><style>*{margin:0}svg{display:block;width:%dpx;height:%dpx}</style>%s" % (MASTER, MASTER, markup),
            encoding="utf8",
        )
        subprocess.run(
            [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--user-data-dir={tmp}/p",
             "--default-background-color=00000000", f"--window-size={MASTER},{MASTER + 200}",
             f"--screenshot={out}", page.as_uri()],
            check=True, capture_output=True,
        )
        img = Image.open(out).convert("RGBA").crop((0, 0, MASTER, MASTER))
    _cache[markup] = img
    return img


def sized(img, px):
    """Premultiplied downscale, so transparent edges don't darken."""
    return img.convert("RGBa").resize((px, px), Image.LANCZOS).convert("RGBA")


def save(img, path, opaque=False):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    if opaque:
        img = img.convert("RGB")
    img.save(path, optimize=True)


def reach(img):
    """Centre of the mark's bounding box and its farthest painted distance from it (256 units)."""
    a = img.getchannel("A").resize((512, 512))
    x0, y0, x1, y1 = a.getbbox()
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    px = a.load()
    r = max(math.hypot(x + .5 - cx, y + .5 - cy) for y in range(y0, y1) for x in range(x0, x1) if px[x, y] > 40)
    return cx / 2, cy / 2, r / 2


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--previews", type=Path)
    args = ap.parse_args()

    pair = render(svg(DEFS + PAIR))
    cx, cy, r = reach(pair)
    print(f"mark centre ({cx:.1f}, {cy:.1f}), reach {r:.1f} of 128")

    # Adaptive layers: 108 dp canvas, everything inside the 66 dp circle.
    safe = 33 / 108 * 256 / r
    fg = render(svg(DEFS + about(cx, cy, safe, PAIR)))
    mono = render(svg(about(cx, cy, safe, glyph())))
    full = render(svg(DEFS + bg()))
    # Legacy and Play-style icons.
    square = render(svg(DEFS + bg(rx=58) + PAIR))
    legacy = render(svg(DEFS + f'<g transform="translate(128 128) scale(.92) translate(-128 -128)">{bg(rx=58)}{PAIR}</g>'))
    disc = render(svg(DEFS + '<circle cx="128" cy="128" r="118" fill="url(#bg)"/>' + about(cx, cy, 104 / r, PAIR)))
    flat = render(svg(DEFS + bg() + PAIR))
    maskable = render(svg(DEFS + bg() + about(cx, cy, 100 / r, PAIR)))
    dark = render(svg(DEFS + bg("deep", 58) + PAIR))
    stat_svg = svg(about(cx, cy, .98 * 128 / (128 - 10) * .98, glyph(gap=9, seal_scale=1.12, band=False, water=False)))
    stat = render(stat_svg)

    res = "android/app/src/main/res"
    for d, k in {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}.items():
        m = f"{res}/mipmap-{d}"
        save(sized(fg, int(108 * k)), f"{m}/ic_launcher_foreground.png")
        save(sized(mono, int(108 * k)), f"{m}/ic_launcher_monochrome.png")
        save(sized(full, int(108 * k)), f"{m}/ic_launcher_background.png", opaque=True)
        save(sized(legacy, int(48 * k)), f"{m}/ic_launcher.png")
        save(sized(disc, int(48 * k)), f"{m}/ic_launcher_round.png")
        save(sized(stat, int(24 * k)), f"{res}/drawable-{d}/ic_stat_jadewell.png")

    ios = "ios/Runner/Assets.xcassets"
    for f in (ROOT / ios / "AppIcon.appiconset").glob("AppIcon-*.png"):
        save(sized(flat, int(f.stem.split("-")[1])), f.relative_to(ROOT), opaque=True)
    # The launch screen's opened blossom: 120 pt across, in a 144 pt box.
    bloom = render(svg(BLOOM, view="-44.4 -44.4 88.8 88.8"))
    for k, suffix in ((1, ""), (2, "@2x"), (3, "@3x")):
        save(sized(bloom, 144 * k), f"{ios}/LaunchBlossom.imageset/LaunchBlossom{suffix}.png")

    # macOS icons carry their own rounded plate and margin (824 of 1024).
    mac = render(svg(DEFS + f'<g transform="translate(128 128) scale(.8047) translate(-128 -128)">{bg(rx=58)}{PAIR}</g>'))
    for f in (ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset").glob("app_icon_*.png"):
        save(sized(mac, int(f.stem.split("_")[-1])), f.relative_to(ROOT))

    for px in (192, 512):
        save(sized(square, px), f"web/icons/Icon-{px}.png")
        save(sized(maskable, px), f"web/icons/Icon-maskable-{px}.png", opaque=True)
    save(sized(square, 32), "web/favicon.png")
    sizes = [16, 24, 32, 48, 64, 128, 256]
    sized(square, 256).save(
        ROOT / "windows/runner/resources/app_icon.ico", sizes=[(s, s) for s in sizes],
        append_images=[sized(square, s) for s in sizes[:-1]],
    )

    brand = ROOT / "assets/brand"
    for name, body, img, pxs in (
        ("mark_light", DEFS + bg(rx=58) + PAIR, square, [512]),
        ("mark_dark", DEFS + bg("deep", 58) + PAIR, dark, [512]),
        ("mark_tiles_only", DEFS + PAIR, pair, [512, 1024]),
    ):
        (brand / f"{name}.svg").write_text(svg(body), encoding="utf8", newline="\n")
        for px in pxs:
            save(sized(img, px), f"assets/brand/{name}_{px}.png")

    if args.previews:
        previews(args.previews, fg, mono, full, flat, legacy, disc, stat)


def mask(px, kind):
    m = Image.new("L", (px * 8, px * 8), 0)
    d = ImageDraw.Draw(m)
    if kind == "circle":
        d.ellipse((0, 0, px * 8 - 1, px * 8 - 1), fill=255)
    else:
        n, a = 5, px * 4
        pts = []
        for i in range(720):
            t = math.radians(i / 2)
            c, s = math.cos(t), math.sin(t)
            pts.append((a + a * math.copysign(abs(c) ** (2 / n), c), a + a * math.copysign(abs(s) ** (2 / n), s)))
        d.polygon(pts, fill=255)
    return m.resize((px, px), Image.LANCZOS)


def previews(out, fg, mono, full, flat, legacy, disc, stat):
    out.mkdir(parents=True, exist_ok=True)

    def masked(layer, px, kind):
        """What a launcher shows: the centre 72 of 108 dp under its mask."""
        big = sized(layer, round(px * 1.5))
        o = (big.width - px) // 2
        img = big.crop((o, o, o + px, o + px))
        img.putalpha(ImageChops.multiply(img.getchannel("A"), mask(px, kind)))
        return img

    def themed(px, kind, back, ink):
        big = Image.new("RGBA", (MASTER, MASTER), back)
        big.paste(Image.new("RGBA", big.size, ink), (0, 0), mono.getchannel("A"))
        return masked(big, px, kind)

    adaptive = Image.alpha_composite(full, fg)
    sizes = (48, 72, 108, 192)
    rows = [
        lambda p: masked(adaptive, p, "circle"),
        lambda p: masked(adaptive, p, "squircle"),
        lambda p: themed(p, "circle", "#cde9df", "#084d50"),
        lambda p: themed(p, "circle", "#17464a", "#ddfbf2"),
        lambda p: sized(legacy, p),
        lambda p: sized(disc, p),
        lambda p: (lambda i: (i.putalpha(mask(p, "squircle")), i)[1])(sized(flat, p)),
    ]
    names = ["adaptive-circle", "adaptive-squircle", "themed-light", "themed-dark", "legacy", "legacy-round", "ios-squircle"]
    width = 40 + sum(s + 24 for s in sizes)
    for theme, colour in (("light", "#f3f6f5"), ("dark", "#101a1c")):
        sheet = Image.new("RGB", (width * 2, 4 * 216 + 24), colour)
        for i, row in enumerate(rows):
            x, y = 24 + (i // 4) * width, 24 + (i % 4) * 216
            for s in sizes:
                im = row(s)
                sheet.paste(im, (x, y + (192 - s) // 2), im)
                if theme == "light":
                    im.save(out / f"icon-{names[i]}-{s}.png")
                x += s + 24
        sheet.save(out / f"icon-sheet-{theme}.png")
    bar = Image.new("RGB", (560, 120), "#09272f")
    x = 16
    for s in (24, 36, 48, 72, 96):
        im = sized(stat, s)
        bar.paste(im, (x, (120 - s) // 2), im)
        x += s + 28
    ImageDraw.Draw(bar).rectangle((400, 0, 560, 120), fill="#f3f6f5")
    im = sized(stat, 96)
    bar.paste(Image.new("RGB", im.size, "#084d50"), (432, 12), im.getchannel("A"))
    bar.save(out / "notification-glyph.png")


if __name__ == "__main__":
    main()

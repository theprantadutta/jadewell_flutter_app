"""Packs the store pictures into bundles small enough for the browser tool.

    python tool/store/bundle.py <pictures folder> <output folder>

The browser tool sends at most about 10 MB per upload. Each bundle holds a few
whole pictures; tool/store/play_console.js unpacks them again in the page,
byte for byte. Layout: 4-byte little-endian header length, a JSON list of
[name, size], then the files one after another.
"""

import json
import struct
import sys
from pathlib import Path

LIMIT = 9_700_000
SETS = {"phone": "phone", "tablet-7in": "t7", "tablet-10in": "t10"}

src, out = Path(sys.argv[1]), Path(sys.argv[2])
files = [(f"koi-{p.name}", p) for p in sorted(src.glob("*.png"))]
languages = sorted({p.name for p in src.glob("screenshots/*/*")}, key=lambda l: (l != "en", l))
for language in languages:
    for folder, short in SETS.items():
        files += [(f"koi-{short}-{language}-{p.name}", p) for p in sorted((src / "screenshots" / folder / language).glob("*.png"))]

bundles, size = [[]], 0
for name, path in files:
    n = path.stat().st_size
    if size + n > LIMIT and bundles[-1]:
        bundles.append([])
        size = 0
    bundles[-1].append((name, path))
    size += n

out.mkdir(parents=True, exist_ok=True)
for i, bundle in enumerate(bundles, 1):
    header = json.dumps([(name, path.stat().st_size) for name, path in bundle]).encode()
    data = struct.pack("<I", len(header)) + header + b"".join(path.read_bytes() for _, path in bundle)
    (out / f"p{i:02}.bin").write_bytes(data)
print(f"{len(files)} pictures in {len(bundles)} bundles")

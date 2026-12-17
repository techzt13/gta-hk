#!/usr/bin/env python3
"""Generate custom macOS GTA_HK.icns app icon from concept art using Pillow + iconutil."""

from __future__ import annotations

import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[1]
CONCEPT_SRC = REPO_ROOT / "docs" / "assets" / "concept-central-night.jpg"
ICON_OUT = REPO_ROOT / "game" / "assets" / "icon" / "GTA_HK.icns"

ICON_SIZES = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]


def build_base_icon() -> Image.Image:
    if CONCEPT_SRC.exists():
        src = Image.open(CONCEPT_SRC).convert("RGBA")
        w, h = src.size
        side = min(w, h)
        left = (w - side) // 2
        top = (h - side) // 2
        base = src.crop((left, top, left + side, top + side)).resize((1024, 1024), Image.Resampling.LANCZOS)
    else:
        base = Image.new("RGBA", (1024, 1024), (18, 22, 34, 255))

    # Rounded macOS squircle mask + sleek neon cyan/magenta trim border
    mask = Image.new("L", (1024, 1024), 0)
    mdraw = ImageDraw.Draw(mask)
    mdraw.rounded_rectangle((36, 36, 988, 988), radius=210, fill=255)

    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    canvas.paste(base, (0, 0), mask)

    draw = ImageDraw.Draw(canvas)
    draw.rounded_rectangle((42, 42, 982, 982), radius=204, outline=(36, 232, 255, 220), width=16)
    draw.rounded_rectangle((58, 58, 966, 966), radius=190, outline=(255, 38, 138, 200), width=8)
    return canvas


def main() -> int:
    ICON_OUT.parent.mkdir(parents=True, exist_ok=True)
    master = build_base_icon()

    with tempfile.TemporaryDirectory() as tmp:
        iconset = Path(tmp) / "GTA_HK.iconset"
        iconset.mkdir(parents=True, exist_ok=True)
        for px, fname in ICON_SIZES:
            resized = master.resize((px, px), Image.Resampling.LANCZOS)
            resized.save(iconset / fname, "PNG")
        subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(ICON_OUT)], check=True)

    print(f"Generated {ICON_OUT} ({ICON_OUT.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

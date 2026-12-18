#!/usr/bin/env python3
"""Generate high-contrast glowing Cantonese neon signboard textures via Pillow.

Run:
    python3 tools/blender_assets/props/generate_neon_textures.py

Outputs (game/assets/props/):
    - neon_hk_magenta_vert.png (512x1024)
    - neon_hk_cyan_vert.png    (512x1024)
    - neon_hk_crimson_vert.png (512x1024)
    - neon_hk_gold_horiz.png   (1024x512)
    - neon_hk_jade_horiz.png   (1024x512)
    - neon_hk_cyber_horiz.png  (1024x512)
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT_DIR = Path(__file__).resolve().parents[3] / "game" / "assets" / "props"

FONT_CANDIDATES = [
    "/System/Library/Fonts/STHeiti Medium.ttc",
    "/System/Library/Fonts/Hiragino Sans GB.ttc",
    "/System/Library/Fonts/STHeiti Light.ttc",
]


def load_cjk_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for fp in FONT_CANDIDATES:
        if Path(fp).exists():
            try:
                return ImageFont.truetype(fp, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def render_neon_sign(
    filename: str,
    width: int,
    height: int,
    bg_rgb: tuple[int, int, int],
    border_rgb: tuple[int, int, int],
    text_rgb: tuple[int, int, int],
    accent_rgb: tuple[int, int, int],
    lines: list[str],
    sub_label: str,
    vertical: bool,
) -> None:
    base = Image.new("RGB", (width, height), bg_rgb)
    glow = Image.new("RGB", (width, height), (0, 0, 0))
    gdraw = ImageDraw.Draw(glow)

    pad = 26
    # Outer + inner neon tube frame
    gdraw.rounded_rectangle(
        (pad, pad, width - pad, height - pad),
        radius=28,
        outline=border_rgb,
        width=12,
    )
    gdraw.rounded_rectangle(
        (pad + 20, pad + 20, width - pad - 20, height - pad - 20),
        radius=18,
        outline=accent_rgb,
        width=5,
    )

    if vertical:
        chars = list("".join(lines))
        font_sz = int(min(width * 0.56, (height - 200) / max(1, len(chars)) * 0.90))
        font = load_cjk_font(font_sz)
        total_h = len(chars) * (font_sz + 14)
        start_y = (height - 70 - total_h) // 2 + 10
        for idx, ch in enumerate(chars):
            cy = start_y + idx * (font_sz + 14) + font_sz // 2
            col = text_rgb if idx % 2 == 0 else (255, 248, 238)
            gdraw.text((width // 2, cy), ch, font=font, fill=col, anchor="mm")
        sub_font = load_cjk_font(34)
        gdraw.text((width // 2, height - 66), sub_label, font=sub_font, fill=accent_rgb, anchor="mm")
    else:
        main_txt = lines[0] if lines else "香港"
        font_sz = int(min(height * 0.42, (width - 120) / max(1, len(main_txt))))
        font = load_cjk_font(font_sz)
        gdraw.text((width // 2, int(height * 0.43)), main_txt, font=font, fill=text_rgb, anchor="mm")
        sub_font = load_cjk_font(54)
        gdraw.text((width // 2, int(height * 0.77)), sub_label, font=sub_font, fill=accent_rgb, anchor="mm")

    # Multi-pass Gaussian neon bloom composite
    halo_wide = glow.filter(ImageFilter.GaussianBlur(radius=22))
    halo_tight = glow.filter(ImageFilter.GaussianBlur(radius=8))

    out = Image.new("RGB", (width, height), bg_rgb)
    opx = out.load()
    bpx = base.load()
    wpx = halo_wide.load()
    tpx = halo_tight.load()
    cpx = glow.load()

    for y in range(height):
        for x in range(width):
            br, bg, bb = bpx[x, y]
            wr, wg, wb = wpx[x, y]
            tr, tg, tb = tpx[x, y]
            cr, cg, cb = cpx[x, y]
            r = min(255, int(br + wr * 0.9 + tr * 1.1 + cr * 0.95))
            g = min(255, int(bg + wg * 0.9 + tg * 1.1 + cg * 0.95))
            b = min(255, int(bb + wb * 0.9 + tb * 1.1 + cb * 0.95))
            opx[x, y] = (r, g, b)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / filename
    out.save(out_path, compress_level=4)
    print(f"Generated {out_path.name} ({width}x{height})")


def main() -> None:
    signs = [
        ("neon_hk_magenta_vert.png", 512, 1024, (14, 6, 18), (255, 42, 195), (255, 110, 225), (45, 240, 255), ["香港大押"], "24H • CENTRAL", True),
        ("neon_hk_cyan_vert.png", 512, 1024, (5, 14, 22), (30, 235, 255), (150, 250, 255), (255, 195, 55), ["海皇酒樓"], "VICTORIA SEAFOOD", True),
        ("neon_hk_crimson_vert.png", 512, 1024, (20, 6, 8), (255, 45, 55), (255, 210, 75), (255, 70, 80), ["龍鳳茶樓"], "WAN CHAI", True),
        ("neon_hk_gold_horiz.png", 1024, 512, (18, 10, 6), (255, 185, 40), (255, 230, 120), (255, 55, 70), ["金龍大押"], "中環不夜天 • PAWN SHOP", False),
        ("neon_hk_jade_horiz.png", 1024, 512, (6, 18, 12), (40, 245, 145), (170, 255, 200), (255, 65, 185), ["翡翠娛樂"], "銅鑼灣霓虹 • NIGHTCLUB", False),
        ("neon_hk_cyber_horiz.png", 1024, 512, (8, 10, 24), (45, 210, 255), (255, 85, 220), (65, 245, 255), ["維港名店"], "時代廣場 • CAUSEWAY BAY", False),
    ]
    for s in signs:
        render_neon_sign(*s)


if __name__ == "__main__":
    main()

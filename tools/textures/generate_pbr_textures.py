#!/usr/bin/env python3
"""Deterministic tileable 1024x1024 PBR texture generator for GTA HK.

Generates albedo, normal, and roughness maps across 9 Hong Kong architectural
and terrain material families in game/assets/textures/ (27 PNG files total).
"""

from __future__ import annotations

from pathlib import Path
import numpy as np
from PIL import Image

SIZE = 1024
OUT_DIR = Path(__file__).resolve().parents[2] / "game" / "assets" / "textures"


def periodic_noise(size: int, grid_n: int, rng: np.random.Generator) -> np.ndarray:
    """Bilinear smoothstep periodic value noise on a size x size tile."""
    grid = rng.random((grid_n, grid_n), dtype=np.float32)
    coords = np.arange(size, dtype=np.float32) * (grid_n / float(size))
    i0 = np.floor(coords).astype(np.int32) % grid_n
    i1 = (i0 + 1) % grid_n
    f = coords - np.floor(coords)
    s = f * f * (3.0 - 2.0 * f)

    v00 = grid[i0[:, None], i0[None, :]]
    v10 = grid[i0[:, None], i1[None, :]]
    v01 = grid[i1[:, None], i0[None, :]]
    v11 = grid[i1[:, None], i1[None, :]]

    sx = s[None, :]
    sy = s[:, None]
    nx0 = v00 * (1.0 - sx) + v10 * sx
    nx1 = v01 * (1.0 - sx) + v11 * sx
    return (nx0 * (1.0 - sy) + nx1 * sy).astype(np.float32)


def periodic_fbm(size: int, octaves: list[tuple[int, float]], seed: int) -> np.ndarray:
    """Multi-octave periodic fBm normalized into [0, 1]."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    w_sum = 0.0
    for grid_n, weight in octaves:
        acc += periodic_noise(size, grid_n, rng) * weight
        w_sum += weight
    if w_sum > 0.0:
        acc /= w_sum
    return np.clip(acc, 0.0, 1.0)


def height_to_normal(height: np.ndarray, strength: float = 3.0) -> np.ndarray:
    """Sobel wrap-around normal map encoded as RGB uint8 [0..255]."""
    tl = np.roll(np.roll(height, 1, axis=0), 1, axis=1)
    t_ = np.roll(height, 1, axis=0)
    tr = np.roll(np.roll(height, 1, axis=0), -1, axis=1)
    l_ = np.roll(height, 1, axis=1)
    r_ = np.roll(height, -1, axis=1)
    bl = np.roll(np.roll(height, -1, axis=0), 1, axis=1)
    b_ = np.roll(height, -1, axis=0)
    br = np.roll(np.roll(height, -1, axis=0), -1, axis=1)

    dx = (tr + 2.0 * r_ + br) - (tl + 2.0 * l_ + bl)
    dy = (bl + 2.0 * b_ + br) - (tl + 2.0 * t_ + tr)

    nx = -dx * strength
    ny = dy * strength
    nz = np.ones_like(height, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)

    rgb = np.empty((height.shape[0], height.shape[1], 3), dtype=np.uint8)
    rgb[..., 0] = np.clip((nx * inv_len * 0.5 + 0.5) * 255.0, 0.0, 255.0).astype(np.uint8)
    rgb[..., 1] = np.clip((ny * inv_len * 0.5 + 0.5) * 255.0, 0.0, 255.0).astype(np.uint8)
    rgb[..., 2] = np.clip((nz * inv_len * 0.5 + 0.5) * 255.0, 0.0, 255.0).astype(np.uint8)
    return rgb


def save_rgb(name: str, arr_01: np.ndarray) -> None:
    u8 = np.clip(arr_01 * 255.0, 0.0, 255.0).astype(np.uint8)
    Image.fromarray(u8, mode="RGB").save(OUT_DIR / name, compress_level=4)


def save_normal(name: str, height: np.ndarray, strength: float) -> None:
    rgb = height_to_normal(height, strength=strength)
    Image.fromarray(rgb, mode="RGB").save(OUT_DIR / name, compress_level=4)


def save_roughness(name: str, rough_01: np.ndarray) -> None:
    u8 = np.clip(rough_01 * 255.0, 0.0, 255.0).astype(np.uint8)
    Image.fromarray(u8, mode="L").save(OUT_DIR / name, compress_level=4)


def gen_mosaic() -> None:
    """HK ceramic mosaic apartment tiles with staggered joints and monsoon streaks."""
    rng = np.random.default_rng(101)
    y_idx, x_idx = np.mgrid[0:SIZE, 0:SIZE]
    tile_h, tile_w = 16, 16
    row = y_idx // tile_h
    col = (x_idx + (row % 2) * (tile_w // 2)) // tile_w
    ly = y_idx % tile_h
    lx = (x_idx + (row % 2) * (tile_w // 2)) % tile_w

    grout = (lx < 2) | (ly < 2)
    bevel = (~grout) & ((lx == 2) | (ly == 2) | (lx == tile_w - 1) | (ly == tile_h - 1))

    tile_rand = rng.random((SIZE // tile_h + 2, SIZE // tile_w + 2), dtype=np.float32)
    per_tile = tile_rand[row % (SIZE // tile_h), col % (SIZE // tile_w)]

    micro = periodic_fbm(SIZE, [(16, 0.4), (64, 0.35), (256, 0.25)], 102)
    # Vertical tropical rain streaks
    col_streak = periodic_noise(SIZE, 32, np.random.default_rng(103))
    streak = np.clip((col_streak * 0.65 + micro * 0.35 - 0.48) * 1.8, 0.0, 1.0)

    base = np.array([0.82, 0.81, 0.78], dtype=np.float32)[None, None, :]
    var_col = base * (0.90 + 0.16 * per_tile[..., None]) * (0.92 + 0.14 * micro[..., None])
    # Weathering grime tint
    grime_col = np.array([0.36, 0.38, 0.35], dtype=np.float32)[None, None, :]
    albedo = var_col * (1.0 - 0.38 * streak[..., None]) + grime_col * (0.38 * streak[..., None])

    grout_col = np.array([0.30, 0.31, 0.30], dtype=np.float32)[None, None, :]
    albedo = np.where(grout[..., None], grout_col, albedo)
    albedo = np.where(bevel[..., None], albedo * 0.94, albedo)

    height = np.where(grout, 0.15, np.where(bevel, 0.72, 0.88)) + 0.08 * per_tile + 0.06 * micro
    rough = np.where(grout, 0.92, 0.48 + 0.24 * streak + 0.14 * (1.0 - per_tile))

    save_rgb("hk_mosaic_albedo.png", albedo)
    save_normal("hk_mosaic_normal.png", height, strength=3.4)
    save_roughness("hk_mosaic_roughness.png", rough)


def gen_glass() -> None:
    """Glass curtain wall mullions, structural spandrels, and reflective double-glazing."""
    y_idx, x_idx = np.mgrid[0:SIZE, 0:SIZE]
    # 4 vertical bays x 4 floor bays across 1024px (256px each)
    bw, bh = 256, 256
    lx = x_idx % bw
    ly = y_idx % bh

    vert_mullion = (lx < 14) | (lx >= bw - 14)
    sub_mullion = np.abs(lx - bw // 2) < 6
    spandrel = (ly < 36) | (ly >= bh - 12)
    transom = np.abs(ly - int(bh * 0.42)) < 7
    is_frame = vert_mullion | sub_mullion | spandrel | transom

    warp = periodic_fbm(SIZE, [(8, 0.5), (32, 0.35), (128, 0.15)], 201)
    grad_y = 0.88 + 0.20 * np.sin((ly / float(bh)) * np.pi)

    glass_col = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    glass_col[..., 0] = 0.14 + 0.06 * warp
    glass_col[..., 1] = 0.24 + 0.08 * warp * grad_y
    glass_col[..., 2] = 0.32 + 0.10 * warp * grad_y

    frame_col = np.array([0.11, 0.13, 0.16], dtype=np.float32)[None, None, :] * (0.85 + 0.3 * warp[..., None])
    spandrel_col = np.array([0.07, 0.09, 0.12], dtype=np.float32)[None, None, :]

    albedo = np.where(is_frame[..., None], frame_col, glass_col)
    albedo = np.where(spandrel[..., None] & (~vert_mullion[..., None]), spandrel_col, albedo)

    height = np.where(is_frame, 0.85, 0.25 + 0.05 * warp)
    height = np.where(spandrel, 0.65, height)
    rough = np.where(is_frame, 0.36 + 0.12 * warp, 0.07 + 0.05 * warp)

    save_rgb("hk_glass_albedo.png", albedo)
    save_normal("hk_glass_normal.png", height, strength=2.8)
    save_roughness("hk_glass_roughness.png", rough)


def gen_shopfront() -> None:
    """Ground-floor Hong Kong street arcade: piers, shop windows, awnings, HK signs, shutters."""
    rng = np.random.default_rng(301)
    y_idx, x_idx = np.mgrid[0:SIZE, 0:SIZE]
    bay_w = 256
    bay_id = x_idx // bay_w
    lx = x_idx % bay_w

    # Structural concrete/granite arcade columns
    pier = (lx < 20) | (lx >= bay_w - 20)

    # Vertical bands (y=0 top -> y=1023 bottom)
    fascia_top = (y_idx >= 70) & (y_idx < 245)      # Cantonese colorful signboard strip
    awning = (y_idx >= 245) & (y_idx < 345)         # Striped shop awning
    window_zone = (y_idx >= 345) & (y_idx < 890)    # Illuminated retail window / shutter
    plinth = (y_idx >= 890)                         # Granite shop sill

    micro = periodic_fbm(SIZE, [(16, 0.45), (64, 0.35), (256, 0.20)], 302)

    # Base concrete arcade wall
    albedo = np.array([0.52, 0.50, 0.47], dtype=np.float32)[None, None, :] * (0.85 + 0.25 * micro[..., None])
    height = np.full((SIZE, SIZE), 0.72, dtype=np.float32) + 0.08 * micro
    rough = np.full((SIZE, SIZE), 0.76, dtype=np.float32)

    # Distinct HK shop fascia palettes per bay (crimson, gold, jade, neon-cyan)
    sign_pal = np.array([
        [0.82, 0.14, 0.14],
        [0.88, 0.64, 0.12],
        [0.10, 0.58, 0.42],
        [0.14, 0.48, 0.82],
    ], dtype=np.float32)
    fascia_col = sign_pal[bay_id % 4]
    # Faux glyph blocks on fascia
    glyph_cell_x = (lx % 34)
    glyph_cell_y = ((y_idx - 90) % 44)
    is_glyph = fascia_top & (~pier) & (y_idx >= 95) & (y_idx < 220) & (glyph_cell_x > 6) & (glyph_cell_x < 26) & (glyph_cell_y > 6) & (glyph_cell_y < 36)
    glyph_noise = rng.random((SIZE // 32 + 2, SIZE // 32 + 2), dtype=np.float32)[(y_idx // 32), (x_idx // 32)]
    is_glyph = is_glyph & (glyph_noise > 0.32)

    albedo = np.where((fascia_top & (~pier))[..., None], fascia_col * (0.88 + 0.20 * micro[..., None]), albedo)
    albedo = np.where(is_glyph[..., None], np.array([0.98, 0.94, 0.82], dtype=np.float32)[None, None, :], albedo)
    height = np.where(fascia_top & (~pier), 0.84, height)
    rough = np.where(fascia_top & (~pier), 0.32, rough)

    # Striped awning
    stripe = ((lx // 16) % 2) == 0
    awn_a = np.array([0.75, 0.18, 0.16], dtype=np.float32)[None, None, :]
    awn_b = np.array([0.92, 0.88, 0.78], dtype=np.float32)[None, None, :]
    awn_col = np.where(stripe[..., None], awn_a, awn_b) * (0.80 + 0.20 * ((y_idx - 245) / 100.0)[..., None])
    albedo = np.where((awning & (~pier))[..., None], awn_col, albedo)
    height = np.where(awning & (~pier), 0.92 - 0.15 * ((y_idx - 245) / 100.0), height)
    rough = np.where(awning & (~pier), 0.82, rough)

    # Retail window bays vs corrugated security shutter (bay 2 has half-down shutter)
    shutter_mask = window_zone & (~pier) & (
        ((bay_id == 2) & (y_idx < 640)) | ((bay_id == 1) & (y_idx < 450))
    )
    corrugation = 0.5 + 0.5 * np.sin(y_idx * 0.65)
    shutter_col = np.array([0.36, 0.39, 0.42], dtype=np.float32)[None, None, :] * (0.72 + 0.40 * corrugation[..., None])

    glass_interior = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    shelf_y = 0.65 + 0.35 * np.sin((y_idx - 345) * 0.05)
    glass_interior[..., 0] = 0.86 * shelf_y
    glass_interior[..., 1] = 0.68 * shelf_y
    glass_interior[..., 2] = 0.42 * shelf_y

    win_open = window_zone & (~pier) & (~shutter_mask)
    albedo = np.where(win_open[..., None], glass_interior * (0.85 + 0.25 * micro[..., None]), albedo)
    albedo = np.where(shutter_mask[..., None], shutter_col, albedo)
    height = np.where(win_open, 0.22, height)
    height = np.where(shutter_mask, 0.55 + 0.16 * corrugation, height)
    rough = np.where(win_open, 0.10, rough)
    rough = np.where(shutter_mask, 0.45, rough)

    # Arcade piers & granite plinth
    stone_col = np.array([0.34, 0.33, 0.31], dtype=np.float32)[None, None, :] * (0.82 + 0.30 * micro[..., None])
    albedo = np.where((pier | plinth)[..., None], stone_col, albedo)
    height = np.where(pier | plinth, 0.86 + 0.08 * micro, height)
    rough = np.where(pier | plinth, 0.68 + 0.14 * micro, rough)

    save_rgb("hk_shopfront_albedo.png", albedo)
    save_normal("hk_shopfront_normal.png", height, strength=3.2)
    save_roughness("hk_shopfront_roughness.png", rough)


def gen_roof() -> None:
    """Dark weathered tar, gravel ballast, waterproof seams, and rooftop HVAC unit boxes."""
    y_idx, x_idx = np.mgrid[0:SIZE, 0:SIZE]
    gravel = periodic_fbm(SIZE, [(16, 0.25), (64, 0.30), (256, 0.45)], 401)
    stain = periodic_fbm(SIZE, [(4, 0.5), (12, 0.35), (32, 0.15)], 402)
    seams = ((x_idx % 256) < 4) | ((y_idx % 256) < 4)

    # Rooftop HVAC / chiller equipment boxes in repeatable grid quarters
    hvac1 = (x_idx >= 120) & (x_idx < 340) & (y_idx >= 140) & (y_idx < 310)
    hvac2 = (x_idx >= 620) & (x_idx < 860) & (y_idx >= 580) & (y_idx < 790)
    hvac_grille1 = hvac1 & ((x_idx % 16) < 8) & (x_idx >= 145) & (x_idx < 315) & (y_idx >= 165) & (y_idx < 285)
    hvac_grille2 = hvac2 & ((y_idx % 14) < 7) & (x_idx >= 645) & (x_idx < 835) & (y_idx >= 605) & (y_idx < 765)
    is_hvac = hvac1 | hvac2
    is_grille = hvac_grille1 | hvac_grille2

    tar_col = np.array([0.16, 0.17, 0.18], dtype=np.float32)[None, None, :]
    albedo = tar_col * (0.68 + 0.55 * gravel[..., None]) * (0.72 + 0.40 * stain[..., None])
    albedo = np.where(seams[..., None], albedo * 0.72, albedo)

    hvac_col = np.array([0.38, 0.40, 0.42], dtype=np.float32)[None, None, :] * (0.85 + 0.20 * gravel[..., None])
    albedo = np.where(is_hvac[..., None], hvac_col, albedo)
    albedo = np.where(is_grille[..., None], np.array([0.10, 0.11, 0.12], dtype=np.float32)[None, None, :], albedo)

    height = 0.28 + 0.28 * gravel + np.where(seams, -0.08, 0.0)
    height = np.where(is_hvac, 0.88, height)
    height = np.where(is_grille, 0.62, height)

    rough = 0.74 + 0.20 * gravel - 0.22 * np.clip((stain - 0.58) * 2.5, 0.0, 1.0)
    rough = np.where(is_hvac, 0.52, rough)
    rough = np.clip(rough, 0.18, 0.96)

    save_rgb("hk_roof_albedo.png", albedo)
    save_normal("hk_roof_normal.png", height, strength=3.6)
    save_roughness("hk_roof_roughness.png", rough)


def gen_paving() -> None:
    """Classic Hong Kong concrete sidewalk interlocking brick pavers."""
    rng = np.random.default_rng(501)
    y_idx, x_idx = np.mgrid[0:SIZE, 0:SIZE]
    bw, bh = 64, 32
    row = y_idx // bh
    shift_x = x_idx + (row % 2) * (bw // 2)
    col = shift_x // bw
    lx = shift_x % bw
    ly = y_idx % bh

    joint = (lx < 4) | (ly < 4)
    brick_rand = rng.random((SIZE // bh + 2, SIZE // bw + 2), dtype=np.float32)[row % (SIZE // bh), col % (SIZE // bw)]
    grain = periodic_fbm(SIZE, [(16, 0.35), (64, 0.35), (256, 0.30)], 502)

    # HK sidewalk muted terracotta-red & slate concrete paver blend
    is_red = ((row + col) % 5 == 0) | ((row % 8 == 0) & (col % 2 == 0))
    grey_col = np.array([0.48, 0.48, 0.49], dtype=np.float32)[None, None, :]
    red_col = np.array([0.56, 0.32, 0.28], dtype=np.float32)[None, None, :]

    brick_col = np.where(is_red[..., None], red_col, grey_col)
    brick_col = brick_col * (0.86 + 0.24 * brick_rand[..., None]) * (0.84 + 0.28 * grain[..., None])
    mortar_col = np.array([0.22, 0.22, 0.23], dtype=np.float32)[None, None, :]
    albedo = np.where(joint[..., None], mortar_col, brick_col)

    height = np.where(joint, 0.18, 0.80 + 0.08 * brick_rand + 0.10 * grain)
    rough = np.where(joint, 0.94, 0.72 + 0.18 * grain)

    save_rgb("hk_paving_albedo.png", albedo)
    save_normal("hk_paving_normal.png", height, strength=3.5)
    save_roughness("hk_paving_roughness.png", rough)


def gen_plaza() -> None:
    """Urban Central/Admiralty speckled granite plaza slabs."""
    rng = np.random.default_rng(601)
    y_idx, x_idx = np.mgrid[0:SIZE, 0:SIZE]
    sw, sh = 128, 128
    row = y_idx // sh
    shift_x = x_idx + (row % 2) * (sw // 2)
    col = shift_x // sw
    lx = shift_x % sw
    ly = y_idx % sh

    joint = (lx < 4) | (ly < 4)
    slab_rand = rng.random((SIZE // sh + 2, SIZE // sw + 2), dtype=np.float32)[row % (SIZE // sh), col % (SIZE // sw)]
    speckle = periodic_fbm(SIZE, [(32, 0.25), (128, 0.35), (512, 0.40)], 602)
    wear = periodic_fbm(SIZE, [(6, 0.6), (24, 0.4)], 603)

    granite = np.array([0.46, 0.45, 0.44], dtype=np.float32)[None, None, :]
    albedo = granite * (0.86 + 0.20 * slab_rand[..., None]) * (0.80 + 0.34 * speckle[..., None]) * (0.88 + 0.18 * wear[..., None])
    albedo = np.where(joint[..., None], np.array([0.21, 0.21, 0.22], dtype=np.float32)[None, None, :], albedo)

    height = np.where(joint, 0.20, 0.82 + 0.08 * speckle + 0.05 * slab_rand)
    rough = np.where(joint, 0.90, 0.56 + 0.24 * wear + 0.12 * speckle)

    save_rgb("hk_plaza_albedo.png", albedo)
    save_normal("hk_plaza_normal.png", height, strength=2.6)
    save_roughness("hk_plaza_roughness.png", rough)


def gen_jungle() -> None:
    """Subtropical HK hillside foliage, ferns, emerald canopy & dark humus floor."""
    macro = periodic_fbm(SIZE, [(6, 0.45), (16, 0.35), (48, 0.20)], 701)
    leaves = periodic_fbm(SIZE, [(32, 0.35), (96, 0.40), (256, 0.25)], 702)
    fine = periodic_fbm(SIZE, [(128, 0.5), (384, 0.5)], 703)

    # Layer bright olive, deep subtropical emerald, and dark shaded understory
    deep_col = np.array([0.07, 0.16, 0.06], dtype=np.float32)[None, None, :]
    mid_col = np.array([0.14, 0.28, 0.10], dtype=np.float32)[None, None, :]
    bright_col = np.array([0.27, 0.39, 0.14], dtype=np.float32)[None, None, :]

    canopy = np.clip(0.55 * leaves + 0.45 * macro, 0.0, 1.0)
    t1 = np.clip((canopy - 0.25) * 2.0, 0.0, 1.0)[..., None]
    t2 = np.clip((canopy - 0.58) * 2.4, 0.0, 1.0)[..., None]

    albedo = deep_col * (1.0 - t1) + mid_col * t1
    albedo = albedo * (1.0 - t2) + bright_col * t2
    albedo *= 0.80 + 0.42 * fine[..., None]

    height = 0.25 + 0.50 * leaves + 0.25 * fine
    rough = 0.72 + 0.22 * (1.0 - leaves)

    save_rgb("hk_jungle_albedo.png", albedo)
    save_normal("hk_jungle_normal.png", height, strength=4.5)
    save_roughness("hk_jungle_roughness.png", rough)


def gen_cliff() -> None:
    """Fractured Hong Kong granite cliff strata with ochre weathering & crevices."""
    strata_warp = periodic_fbm(SIZE, [(8, 0.5), (24, 0.35), (96, 0.15)], 801)
    y_idx = np.mgrid[0:SIZE, 0:SIZE][0].astype(np.float32) / float(SIZE)
    strata = 0.5 + 0.5 * np.sin((y_idx * 14.0 + strata_warp * 3.8) * np.pi * 2.0)
    cracks = periodic_fbm(SIZE, [(24, 0.40), (96, 0.35), (320, 0.25)], 802)

    crevice = np.clip(1.0 - np.abs(cracks - 0.5) * 9.0, 0.0, 1.0)
    rock_a = np.array([0.36, 0.33, 0.29], dtype=np.float32)[None, None, :]
    rock_b = np.array([0.49, 0.44, 0.37], dtype=np.float32)[None, None, :]
    albedo = rock_a * (1.0 - strata[..., None]) + rock_b * strata[..., None]
    albedo *= 0.76 + 0.42 * cracks[..., None]
    albedo *= 1.0 - 0.55 * crevice[..., None]

    height = np.clip(0.50 + 0.22 * strata + 0.28 * cracks - 0.40 * crevice, 0.0, 1.0)
    rough = np.clip(0.80 + 0.16 * cracks, 0.45, 0.98)

    save_rgb("hk_cliff_albedo.png", albedo)
    save_normal("hk_cliff_normal.png", height, strength=4.8)
    save_roughness("hk_cliff_roughness.png", rough)


def gen_seawall() -> None:
    """Victoria Harbour dressed granite ashlar masonry with salt-spray & damp streaks."""
    rng = np.random.default_rng(901)
    y_idx, x_idx = np.mgrid[0:SIZE, 0:SIZE]
    bw, bh = 128, 64
    row = y_idx // bh
    shift_x = x_idx + (row % 2) * (bw // 2)
    col = shift_x // bw
    lx = shift_x % bw
    ly = y_idx % bh

    joint = (lx < 5) | (ly < 5)
    block_rand = rng.random((SIZE // bh + 2, SIZE // bw + 2), dtype=np.float32)[row % (SIZE // bh), col % (SIZE // bw)]
    grain = periodic_fbm(SIZE, [(16, 0.35), (64, 0.35), (256, 0.30)], 902)
    damp = periodic_fbm(SIZE, [(6, 0.55), (20, 0.45)], 903)

    stone = np.array([0.42, 0.41, 0.39], dtype=np.float32)[None, None, :]
    albedo = stone * (0.82 + 0.28 * block_rand[..., None]) * (0.80 + 0.34 * grain[..., None])
    albedo *= 0.78 + 0.30 * damp[..., None]
    albedo = np.where(joint[..., None], np.array([0.16, 0.17, 0.16], dtype=np.float32)[None, None, :], albedo)

    height = np.where(joint, 0.12, 0.78 + 0.10 * block_rand + 0.12 * grain)
    rough = np.where(joint, 0.92, 0.62 + 0.26 * damp)

    save_rgb("hk_seawall_albedo.png", albedo)
    save_normal("hk_seawall_normal.png", height, strength=4.2)
    save_roughness("hk_seawall_roughness.png", rough)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    gen_mosaic()
    gen_glass()
    gen_shopfront()
    gen_roof()
    gen_paving()
    gen_plaza()
    gen_jungle()
    gen_cliff()
    gen_seawall()
    pngs = sorted(OUT_DIR.glob("hk_*.png"))
    print(f"Generated {len(pngs)} PBR textures ({SIZE}x{SIZE}) in {OUT_DIR}")


if __name__ == "__main__":
    main()

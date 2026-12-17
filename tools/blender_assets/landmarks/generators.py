"""Headless Blender (bpy) geometry generators for Hong Kong hero landmarks and neon signs."""

from __future__ import annotations

from math import cos, pi, sin
from pathlib import Path

import bpy

from mesh_kit import Part, export_glb_deterministic, make_material, make_node


def _reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0


def _shared_night_materials() -> tuple[bpy.types.Material, bpy.types.Material]:
    night_win = make_material(
        "Mat_NightWindows",
        "c8e4ff",
        metal=0.25,
        rough=0.18,
        coat=0.65,
        emission_strength=1.45,
        emission_hex="ffdca8",
    )
    neon_accent = make_material(
        "Mat_NeonAccent",
        "8ae8ff",
        metal=0.1,
        rough=0.22,
        emission_strength=3.6,
        emission_hex="78e6ff",
    )
    return night_win, neon_accent


def build_bank_of_china_tower(out_dir: Path) -> Path:
    """Bank of China Tower (Central): 4 triangular glass quadrants, silver X-bracing, twin spires (367.4m)."""
    _reset_scene()
    root = make_node("Bank_of_China_Tower")
    m_stone = make_material("Mat_BOC_Granite", "9fa4ab", metal=0.05, rough=0.72)
    m_glass = make_material("Mat_BOC_Glass", "365978", metal=0.55, rough=0.12, coat=0.85)
    m_truss = make_material("Mat_BOC_Aluminum", "dce4ed", metal=0.88, rough=0.22)
    m_win, m_neon = _shared_night_materials()

    p_struct = Part()
    p_glass = Part()
    p_truss = Part()

    # Granite podium base
    p_struct.box(m_stone, (0.0, 0.0, 7.0), (54.0, 54.0, 14.0))
    p_struct.box(m_stone, (0.0, 0.0, 16.5), (48.0, 48.0, 5.0))

    # Four triangular quadrant prisms splitting the 46m x 46m square along diagonals
    # Center (0,0), corners (+/-23, +/-23), base at Z=18.5m, sloping dramatic roofs
    h = 23.0
    z0 = 18.5
    quadrants = [
        # West quadrant (stepped lower-mid, peaks along diagonal)
        [(-h, h), (-h, -h), (0.0, 0.0), (78.0, 96.0, 128.0)],
        # North quadrant (faces Victoria Harbour)
        [(h, h), (-h, h), (0.0, 0.0), (156.0, 156.0, 196.0)],
        # East quadrant
        [(h, -h), (h, h), (0.0, 0.0), (222.0, 245.0, 268.0)],
        # South quadrant (tallest peak at 305m roof)
        [(-h, -h), (h, -h), (0.0, 0.0), (282.0, 305.0, 305.0)],
    ]

    for c0, c1, c2, (z_a, z_b, z_c) in quadrants:
        # Check CCW winding in XY: (c1-c0) x (c2-c0) > 0
        cross = (c1[0] - c0[0]) * (c2[1] - c0[1]) - (c1[1] - c0[1]) * (c2[0] - c0[0])
        if cross < 0:
            c1, c2 = c2, c1
            z_b, z_c = z_c, z_b
        bot_tri = [(c0[0], c0[1], z0), (c1[0], c1[1], z0), (c2[0], c2[1], z0)]
        top_tri = [(c0[0], c0[1], z_a), (c1[0], c1[1], z_b), (c2[0], c2[1], z_c)]
        p_glass.prism(m_glass, bot_tri, top_tri)

        # Illuminated night window bands recessed slightly inside each triangle
        s = 1.004
        w_bot = [(x * s, y * s, z0 + 4.0) for (x, y, _) in bot_tri]
        w_top = [(x * s, y * s, z - 4.0) for (x, y, z) in top_tri]
        p_glass.prism(m_win, w_bot, w_top)

        # Diagonal structural X-bracing bays along outer face (c0 -> c1)
        max_face_z = min(z_a, z_b)
        bay_h = 34.0
        z_cur = z0
        while z_cur + bay_h <= max_face_z + 2.0:
            z_next = min(z_cur + bay_h, max_face_z)
            a0 = (c0[0] * 1.015, c0[1] * 1.015, z_cur)
            b0 = (c1[0] * 1.015, c1[1] * 1.015, z_cur)
            a1 = (c0[0] * 1.015, c0[1] * 1.015, z_next)
            b1 = (c1[0] * 1.015, c1[1] * 1.015, z_next)
            p_truss.rod(m_truss, a0, b0, 0.55, sides=6)
            p_truss.rod(m_truss, a0, b1, 0.52, sides=6)
            p_truss.rod(m_truss, b0, a1, 0.52, sides=6)
            p_truss.rod(m_neon, a0, b1, 0.16, sides=6)
            p_truss.rod(m_neon, b0, a1, 0.16, sides=6)
            z_cur += bay_h

    # Vertical corner structural spine columns & glowing edges
    for cx, cy, z_top in [(-h, h, 156.0), (h, h, 222.0), (h, -h, 305.0), (-h, -h, 282.0)]:
        p_truss.rod(m_truss, (cx * 1.01, cy * 1.01, z0), (cx * 1.01, cy * 1.01, z_top), 0.85, sides=8)
        p_truss.rod(m_neon, (cx * 1.02, cy * 1.02, z0), (cx * 1.02, cy * 1.02, z_top), 0.22, sides=6)

    # Twin signature pinnacle masts up to 367.4m
    p_truss.rod(m_truss, (-4.5, -9.0, 302.0), (-4.5, -9.0, 367.4), 0.65, sides=8, end_radius=0.14)
    p_truss.rod(m_truss, (4.5, -9.0, 302.0), (4.5, -9.0, 367.4), 0.65, sides=8, end_radius=0.14)
    p_truss.rod(m_neon, (-4.5, -9.0, 355.0), (-4.5, -9.0, 367.4), 0.25, sides=6)
    p_truss.rod(m_neon, (4.5, -9.0, 355.0), (4.5, -9.0, 367.4), 0.25, sides=6)

    p_struct.finish("Podium", root)
    p_glass.finish("Facade", root)
    p_truss.finish("Exoskeleton", root)
    out = out_dir / "Bank_of_China_Tower.glb"
    export_glb_deterministic(out)
    return out


def build_two_ifc(out_dir: Path) -> Path:
    """Two IFC (Central Waterfront): 412m stepped chamfered obelisk with vertical fins & crown."""
    _reset_scene()
    root = make_node("Two_IFC")
    m_podium = make_material("Mat_IFC_Stone", "b7bec7", metal=0.1, rough=0.62)
    m_glass = make_material("Mat_IFC_Curtain", "4b7396", metal=0.45, rough=0.14, coat=0.8)
    m_fin = make_material("Mat_IFC_Fin", "e2e7ed", metal=0.82, rough=0.26)
    m_win, m_neon = _shared_night_materials()

    p = Part()
    # Harbourfront podium
    p.chamfer_box(m_podium, (0.0, 0.0, 11.0), (70.0, 70.0, 22.0), 4.0)

    # Stepped shaft tiers
    tiers = [
        (22.0, 265.0, 56.0, 6.0),
        (265.0, 338.0, 50.0, 5.5),
        (338.0, 388.0, 44.0, 5.0),
    ]
    for z0, z1, width, ch in tiers:
        h = z1 - z0
        p.chamfer_box(m_glass, (0.0, 0.0, z0 + h * 0.5), (width, width, h), ch)
        p.add_window_bands(m_win, width - 0.8, width - 0.8, z0 + 2.0, z1 - 3.0, 7.2, 3.2, outset=0.95)
        # Vertical silver mullions on 4 sides
        half = width * 0.5 + 0.35
        for offset in (-width * 0.28, -width * 0.10, width * 0.10, width * 0.28):
            p.box(m_fin, (offset, half, z0 + h * 0.5), (0.7, 0.7, h))
            p.box(m_fin, (offset, -half, z0 + h * 0.5), (0.7, 0.7, h))
            p.box(m_fin, (half, offset, z0 + h * 0.5), (0.7, 0.7, h))
            p.box(m_fin, (-half, offset, z0 + h * 0.5), (0.7, 0.7, h))

    # Iconic stepped vertical crown teeth (388m -> 412m)
    crown_r = 21.0
    for i in range(12):
        ang = 2.0 * pi * i / 12.0
        px = crown_r * cos(ang)
        py = crown_r * sin(ang)
        tooth_h = 24.0 if i % 3 == 0 else 16.0
        p.box(m_fin, (px, py, 388.0 + tooth_h * 0.5), (2.8, 2.8, tooth_h))
        p.box(m_neon, (px * 1.02, py * 1.02, 388.0 + tooth_h - 1.5), (1.2, 1.2, 3.0))

    # Glowing night accent ribs on chamfered corners
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            p.rod(m_neon, (sx * 24.5, sy * 24.5, 24.0), (sx * 24.5, sy * 24.5, 265.0), 0.32, sides=6)
            p.rod(m_neon, (sx * 20.0, sy * 20.0, 338.0), (sx * 20.0, sy * 20.0, 388.0), 0.28, sides=6)

    p.finish("Two_IFC_Tower", root)
    out = out_dir / "Two_IFC.glb"
    export_glb_deterministic(out)
    return out


def build_hsbc_main_building(out_dir: Path) -> Path:
    """HSBC Main Building (Central): 178.8m steel exoskeleton V-trusses & open ground plaza."""
    _reset_scene()
    root = make_node("HSBC_Main_Building")
    m_plaza = make_material("Mat_HSBC_Plaza", "8f949a", metal=0.1, rough=0.78)
    m_steel = make_material("Mat_HSBC_Steel", "b8c2cc", metal=0.82, rough=0.30)
    m_glass = make_material("Mat_HSBC_Glass", "344d63", metal=0.4, rough=0.15, coat=0.75)
    m_win, m_neon = _shared_night_materials()

    p = Part()
    # Ground plaza plinth
    p.box(m_plaza, (0.0, 0.0, 0.4), (58.0, 74.0, 0.8))

    # 8 structural mast columns (4 pairs on East/West perimeter)
    mast_x = [-25.0, 25.0]
    mast_y = [-27.0, -9.0, 9.0, 27.0]
    for mx in mast_x:
        for my in mast_y:
            p.cylinder(m_steel, (mx, my, 0.5), 1.35, 178.3, sides=10)
            p.box(m_neon, (mx, my, 92.0), (0.45, 0.45, 150.0))

    # Three stepped suspended office blocks above 13m open atrium
    # Outer East/West bays up to 118m; inner bays 148m; central bay 176m
    p.box(m_glass, (0.0, 0.0, 65.5), (47.0, 64.0, 105.0))
    p.box(m_glass, (0.0, 0.0, 133.0), (35.0, 56.0, 30.0))
    p.box(m_glass, (0.0, 0.0, 162.0), (24.0, 48.0, 28.0))

    p.add_window_bands(m_win, 47.0, 64.0, 16.0, 116.0, 6.0, 3.2, outset=0.25)
    p.add_window_bands(m_win, 35.0, 56.0, 120.0, 146.0, 6.0, 3.2, outset=0.25)
    p.add_window_bands(m_win, 24.0, 48.0, 150.0, 174.0, 6.0, 3.2, outset=0.25)

    # 5 levels of iconic exterior coat-hanger V-trusses on North/South facades & sides
    for z_truss in (28.0, 58.0, 88.0, 118.0, 148.0):
        half_span = 25.0 if z_truss <= 118.0 else 18.0
        for fy in (-32.5, 32.5):
            # Horizontal chord + V hangers
            p.rod(m_steel, (-half_span, fy, z_truss), (half_span, fy, z_truss), 0.72, sides=8)
            p.rod(m_steel, (-half_span, fy, z_truss + 12.0), (0.0, fy, z_truss - 6.0), 0.65, sides=8)
            p.rod(m_steel, (half_span, fy, z_truss + 12.0), (0.0, fy, z_truss - 6.0), 0.65, sides=8)
            p.rod(m_neon, (-half_span, fy * 1.01, z_truss), (half_span, fy * 1.01, z_truss), 0.16, sides=6)

        for fx in (-25.0, 25.0):
            if z_truss <= 118.0:
                p.rod(m_steel, (fx, -27.0, z_truss), (fx, 27.0, z_truss), 0.68, sides=8)

    # Rooftop sunscoop & crane
    p.box(m_steel, (0.0, 0.0, 177.2), (16.0, 26.0, 2.4))
    p.rod(m_steel, (6.0, 0.0, 178.4), (18.0, 10.0, 186.0), 0.45, sides=6)

    p.finish("HSBC_Structure", root)
    out = out_dir / "HSBC_Main_Building.glb"
    export_glb_deterministic(out)
    return out


def build_hkcec_wan_chai(out_dir: Path) -> Path:
    """HKCEC Atrium Link / Extension (Wan Chai): 210m x 110m harbourfront hall with 3 gull-wing roofs."""
    _reset_scene()
    root = make_node("HKCEC_Wan_Chai")
    m_plinth = make_material("Mat_HKCEC_Plinth", "9ba2ab", metal=0.08, rough=0.72)
    m_roof = make_material("Mat_HKCEC_Roof", "dfe6ed", metal=0.72, rough=0.28, coat=0.45)
    m_glass = make_material("Mat_HKCEC_Glass", "3d6685", metal=0.42, rough=0.14, coat=0.8)
    m_win, m_neon = _shared_night_materials()

    p = Part()
    # Harbour seawall promenade plinth
    p.box(m_plinth, (0.0, 0.0, 2.5), (210.0, 110.0, 5.0))
    # Main exhibition glass atrium
    p.box(m_glass, (0.0, -6.0, 15.0), (178.0, 82.0, 20.0))
    p.add_window_bands(m_win, 178.0, 82.0, 6.5, 24.0, 5.5, 3.4, outset=0.25, center_xy=(0.0, -6.0))

    # Three layered sweeping gull-wing roof shells overhanging toward Victoria Harbour (+Y)
    shells = [
        (-56.0, 10.0, 22.0, 96.0, 22.0),
        (0.0, -8.0, 28.0, 108.0, 26.0),
        (56.0, 10.0, 22.0, 96.0, 22.0),
    ]
    for cx, cy, z_base, span_x, arch_h in shells:
        rings = []
        steps_x = 18
        for ix in range(steps_x + 1):
            u = (ix / steps_x) * 2.0 - 1.0  # -1..1
            x = cx + u * (span_x * 0.5)
            # Smooth arched gull-wing profile rising gently toward center and curving up at tips
            crest = arch_h * (0.45 * (1.0 - u * u) + 0.55 * (cos(u * pi * 0.5) ** 2))
            z_top = z_base + crest
            z_bot = z_top - 2.4
            y_front = cy + 44.0 + 10.0 * (1.0 - u * u)
            y_back = cy - 44.0
            # CCW loop in YZ slice
            rings.append([(x, y_front, z_bot), (x, y_front, z_top), (x, y_back, z_top - 3.0), (x, y_back, z_bot - 3.0)])
        p.loft(m_roof, rings, caps=True)

        # Illuminated soffit contour along harbour-facing gull-wing lip
        for ix in range(steps_x):
            u0 = (ix / steps_x) * 2.0 - 1.0
            u1 = ((ix + 1) / steps_x) * 2.0 - 1.0
            x0, x1 = cx + u0 * (span_x * 0.5), cx + u1 * (span_x * 0.5)
            z0 = z_base + arch_h * (0.45 * (1.0 - u0 * u0) + 0.55 * (cos(u0 * pi * 0.5) ** 2)) - 2.4
            z1 = z_base + arch_h * (0.45 * (1.0 - u1 * u1) + 0.55 * (cos(u1 * pi * 0.5) ** 2)) - 2.4
            y0 = cy + 44.0 + 10.0 * (1.0 - u0 * u0)
            y1 = cy + 44.0 + 10.0 * (1.0 - u1 * u1)
            p.rod(m_neon, (x0, y0, z0), (x1, y1, z1), 0.35, sides=6)

    p.finish("HKCEC_Complex", root)
    out = out_dir / "HKCEC_Wan_Chai.glb"
    export_glb_deterministic(out)
    return out


def build_the_peak_tower(out_dir: Path) -> Path:
    """The Peak Tower (Victoria Peak): 64m x 34m terraced base + cantilevered upward-curving wok roof (36m)."""
    _reset_scene()
    root = make_node("The_Peak_Tower")
    m_base = make_material("Mat_Peak_Granite", "7c7873", metal=0.05, rough=0.76)
    m_clad = make_material("Mat_Peak_Titanium", "b5bcc4", metal=0.68, rough=0.32)
    m_glass = make_material("Mat_Peak_Glass", "385c75", metal=0.45, rough=0.14, coat=0.75)
    m_win, m_neon = _shared_night_materials()

    p = Part()
    # Terraced mountain-top plinth & podium levels
    p.box(m_base, (0.0, 0.0, 4.0), (54.0, 32.0, 8.0))
    p.box(m_glass, (0.0, 0.0, 11.5), (48.0, 28.0, 7.0))
    p.add_window_bands(m_win, 48.0, 28.0, 8.5, 14.5, 3.2, 2.0, outset=0.22)

    # Four sculpted support piers framing the central breeze-way opening
    for px in (-19.0, -9.0, 9.0, 19.0):
        p.box(m_clad, (px, 0.0, 17.5), (4.6, 22.0, 6.0))

    # Signature cantilevered upward-flaring wok / anvil roof bowl (Z = 20.0 -> 36.0m)
    bowl_sections = [
        (20.0, 21.0, 12.0),
        (22.5, 24.5, 13.5),
        (25.5, 27.5, 14.8),
        (29.0, 30.0, 16.0),
        (33.0, 31.8, 17.0),
        (36.0, 32.5, 17.5),
    ]
    rings = []
    for z, hx, hy in bowl_sections:
        rings.append([(hx, hy, z), (-hx, hy, z), (-hx, -hy, z), (hx, -hy, z)])
    p.loft(m_clad, rings, caps=True)

    # Sky Terrace 428 glass parapet & glowing rim accent
    p.box(m_glass, (0.0, 0.0, 36.8), (62.0, 32.0, 1.4))
    p.box(m_neon, (0.0, 0.0, 35.4), (65.4, 35.4, 0.65))
    p.box(m_win, (0.0, 0.0, 27.5), (56.5, 30.2, 3.2))

    p.finish("The_Peak_Tower", root)
    out = out_dir / "The_Peak_Tower.glb"
    export_glb_deterministic(out)
    return out


def build_star_ferry_pier(out_dir: Path) -> Path:
    """Central Star Ferry Pier & Clock Tower: heritage terminal, green roofs, twin boarding gangways (+Y North)."""
    _reset_scene()
    root = make_node("Star_Ferry_Pier_Central")
    m_cream = make_material("Mat_Pier_Cream", "e3dccb", metal=0.02, rough=0.68)
    m_green = make_material("Mat_Pier_HeritageGreen", "1b5c42", metal=0.25, rough=0.45, coat=0.35)
    m_deck = make_material("Mat_Pier_Deck", "6d737a", metal=0.05, rough=0.82)
    m_glass = make_material("Mat_Pier_Glass", "3c5a6e", metal=0.35, rough=0.18)
    m_win, m_neon = _shared_night_materials()

    p = Part()
    # Harbour quay concrete apron + main two-story concourse
    p.box(m_deck, (0.0, 4.0, 0.6), (60.0, 38.0, 1.2))
    p.box(m_cream, (0.0, -4.0, 6.2), (56.0, 18.0, 10.0))
    p.box(m_glass, (0.0, -4.0, 6.2), (52.0, 18.4, 6.8))
    p.add_window_bands(m_win, 52.0, 18.4, 2.5, 9.5, 3.5, 1.8, outset=0.18, center_xy=(0.0, -4.0))

    # Pitched green Edwardian roof over terminal
    p.loft(
        m_green,
        [
            [(29.0, 6.0, 11.2), (-29.0, 6.0, 11.2), (-29.0, -14.0, 11.2), (29.0, -14.0, 11.2)],
            [(26.0, 1.0, 14.8), (-26.0, 1.0, 14.8), (-26.0, -9.0, 14.8), (26.0, -9.0, 14.8)],
        ],
        caps=True,
    )
    p.box(m_neon, (0.0, -4.0, 11.1), (58.4, 20.4, 0.35))

    # Twin covered ferry boarding fingers extending North (+Y) into Victoria Harbour
    for px in (-16.0, 16.0):
        p.box(m_deck, (px, 14.0, 1.0), (9.0, 20.0, 1.4))
        p.box(m_green, (px, 14.0, 5.8), (9.6, 20.0, 0.7))
        p.box(m_neon, (px, 14.0, 5.3), (9.8, 20.2, 0.22))
        for side_x in (-4.0, 4.0):
            for py in (6.0, 12.0, 18.0, 23.0):
                p.cylinder(m_green, (px + side_x, py, 1.6), 0.22, 4.0, sides=8)

    # Iconic Central Ferry Clock Tower (26m)
    p.box(m_cream, (0.0, -1.0, 17.0), (7.6, 7.6, 12.0))
    p.box(m_win, (0.0, -1.0, 20.2), (7.8, 7.8, 3.2))  # 4 glowing clock dials
    p.loft(
        m_green,
        [
            [(4.2, 3.2, 23.0), (-4.2, 3.2, 23.0), (-4.2, -5.2, 23.0), (4.2, -5.2, 23.0)],
            [(0.5, -0.5, 26.2), (-0.5, -0.5, 26.2), (-0.5, -1.5, 26.2), (0.5, -1.5, 26.2)],
        ],
        caps=True,
    )

    p.finish("Star_Ferry_Pier", root)
    out = out_dir / "Star_Ferry_Pier_Central.glb"
    export_glb_deterministic(out)
    return out


def build_neon_signs(out_dir: Path) -> list[Path]:
    """Generate 3 distinct cantilevered Hong Kong vertical/arched neon street signs."""
    outputs: list[Path] = []

    # 1. Neon_Sign_Vertical_Pink
    _reset_scene()
    root = make_node("Neon_Sign_Vertical_Pink")
    m_steel = make_material("Mat_Sign_Steel", "22262c", metal=0.78, rough=0.4)
    m_body = make_material("Mat_Sign_Body", "12141a", metal=0.3, rough=0.6)
    m_pink = make_material("Mat_NeonAccent", "ff2488", metal=0.1, rough=0.18, emission_strength=4.8, emission_hex="ff2488")
    m_cyan = make_material("Mat_NightWindows", "24ebff", metal=0.1, rough=0.18, emission_strength=3.6, emission_hex="24ebff")
    p = Part()
    # Wall mount base at X=0, sign extending along +X to +3.2m, Z from 0..5.8m
    p.box(m_body, (2.2, 0.0, 2.9), (1.6, 0.24, 5.8))
    p.rod(m_steel, (0.0, -0.18, 0.8), (1.6, 0.0, 0.8), 0.06, sides=6)
    p.rod(m_steel, (0.0, 0.18, 0.8), (1.6, 0.0, 0.8), 0.06, sides=6)
    p.rod(m_steel, (0.0, -0.18, 5.0), (1.6, 0.0, 5.0), 0.06, sides=6)
    p.rod(m_steel, (0.0, 0.18, 5.0), (1.6, 0.0, 5.0), 0.06, sides=6)
    p.rod(m_steel, (0.0, 0.0, 5.2), (2.2, 0.0, 5.8), 0.04, sides=6)
    # Glowing perimeter border tubes + inner glyph bars
    for sy in (-0.15, 0.15):
        p.rod(m_pink, (1.46, sy, 0.12), (2.94, sy, 0.12), 0.05, sides=6)
        p.rod(m_pink, (1.46, sy, 5.68), (2.94, sy, 5.68), 0.05, sides=6)
        p.rod(m_pink, (1.46, sy, 0.12), (1.46, sy, 5.68), 0.05, sides=6)
        p.rod(m_pink, (2.94, sy, 0.12), (2.94, sy, 5.68), 0.05, sides=6)
        for kz in (1.0, 2.0, 3.0, 4.0, 4.9):
            p.box(m_cyan, (2.2, sy, kz), (0.95, 0.06, 0.42))
    p.finish("Neon_Sign_Vertical_Pink", root)
    out1 = out_dir / "Neon_Sign_Vertical_Pink.glb"
    export_glb_deterministic(out1)
    outputs.append(out1)

    # 2. Neon_Sign_Arch_Gold
    _reset_scene()
    root = make_node("Neon_Sign_Arch_Gold")
    m_steel = make_material("Mat_Sign_Steel", "25282e", metal=0.78, rough=0.4)
    m_body = make_material("Mat_Sign_Body", "1d1314", metal=0.25, rough=0.55)
    m_gold = make_material("Mat_NeonAccent", "ffbb28", metal=0.1, rough=0.18, emission_strength=4.5, emission_hex="ffbb28")
    m_crimson = make_material("Mat_NightWindows", "ff2840", metal=0.1, rough=0.18, emission_strength=3.4, emission_hex="ff2840")
    p = Part()
    p.box(m_body, (2.4, 0.0, 1.3), (3.4, 0.26, 2.4))
    p.rod(m_steel, (0.0, 0.0, 0.5), (0.8, 0.0, 0.5), 0.07, sides=6)
    p.rod(m_steel, (0.0, 0.0, 2.1), (0.8, 0.0, 2.1), 0.07, sides=6)
    for sy in (-0.16, 0.16):
        p.box(m_gold, (2.4, sy, 2.46), (3.46, 0.08, 0.14))
        p.box(m_gold, (2.4, sy, 0.14), (3.46, 0.08, 0.14))
        for gx in (1.25, 2.0, 2.75, 3.5):
            p.box(m_crimson, (gx, sy, 1.3), (0.48, 0.06, 1.35))
    p.finish("Neon_Sign_Arch_Gold", root)
    out2 = out_dir / "Neon_Sign_Arch_Gold.glb"
    export_glb_deterministic(out2)
    outputs.append(out2)

    # 3. Neon_Sign_Corner_Cyan
    _reset_scene()
    root = make_node("Neon_Sign_Corner_Cyan")
    m_steel = make_material("Mat_Sign_Steel", "22262c", metal=0.78, rough=0.4)
    m_body = make_material("Mat_Sign_Body", "111722", metal=0.3, rough=0.58)
    m_cyan = make_material("Mat_NeonAccent", "1ee8ff", metal=0.1, rough=0.18, emission_strength=4.8, emission_hex="1ee8ff")
    m_mag = make_material("Mat_NightWindows", "e838ff", metal=0.1, rough=0.18, emission_strength=3.6, emission_hex="e838ff")
    p = Part()
    p.box(m_body, (1.6, 0.0, 2.3), (1.1, 0.22, 4.6))
    p.rod(m_steel, (0.0, 0.0, 0.7), (1.1, 0.0, 0.7), 0.06, sides=6)
    p.rod(m_steel, (0.0, 0.0, 3.9), (1.1, 0.0, 3.9), 0.06, sides=6)
    for sy in (-0.14, 0.14):
        p.rod(m_cyan, (1.08, sy, 0.08), (1.08, sy, 4.52), 0.05, sides=6)
        p.rod(m_cyan, (2.12, sy, 0.08), (2.12, sy, 4.52), 0.05, sides=6)
        for kz in (0.85, 1.80, 2.75, 3.70):
            p.box(m_mag, (1.6, sy, kz), (0.64, 0.06, 0.45))
    p.finish("Neon_Sign_Corner_Cyan", root)
    out3 = out_dir / "Neon_Sign_Corner_Cyan.glb"
    export_glb_deterministic(out3)
    outputs.append(out3)

    return outputs

#!/usr/bin/env python3
"""Headless Blender generator for GTA HK articulated 3D protagonist & pedestrian GLBs.

Run:
    blender --background --python tools/blender_assets/characters/build_characters.py

Outputs (game/assets/characters/):
    - hk_protagonist.glb   (~1.78 m, leather bomber jacket, sunglasses, jeans, sneakers)
    - hk_ped_suit.glb      (~1.76 m, tailored HK finance suit, tie, black umbrella)
    - hk_ped_casual.glb    (~1.70 m, casual overshirt, chinos, crossbody bag, cyan umbrella)
    - hk_ped_streetwear.glb (~1.74 m, oversized hoodie, cargo joggers, amber umbrella)
"""

from __future__ import annotations

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_DIR = Path(__file__).resolve().parents[3] / "game" / "assets" / "characters"


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(
    name: str,
    rgba: tuple[float, float, float, float],
    roughness: float = 0.65,
    metallic: float = 0.0,
    emission_rgba: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if emission_rgba is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_rgba
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


class MeshPartBuilder:
    """Accumulates multi-material smooth/flat primitives into one Blender Mesh object."""

    def __init__(self, name: str) -> None:
        self.name = name
        self.bm = bmesh.new()
        self.mats: list[bpy.types.Material] = []
        self._mat_map: dict[str, int] = {}

    def _mat_idx(self, mat: bpy.types.Material) -> int:
        if mat.name not in self._mat_map:
            self._mat_map[mat.name] = len(self.mats)
            self.mats.append(mat)
        return self._mat_map[mat.name]

    def _append_temp(self, temp_bm: bmesh.types.BMesh, mat: bpy.types.Material, smooth: bool = True) -> None:
        m_idx = self._mat_idx(mat)
        vert_map: dict[bmesh.types.BMVert, bmesh.types.BMVert] = {}
        for v in temp_bm.verts:
            vert_map[v] = self.bm.verts.new(v.co)
        for f in temp_bm.faces:
            try:
                nf = self.bm.faces.new([vert_map[v] for v in f.verts])
                nf.material_index = m_idx
                nf.smooth = smooth
            except ValueError:
                pass
        temp_bm.free()

    def add_box(
        self,
        mat: bpy.types.Material,
        center: tuple[float, float, float],
        size: tuple[float, float, float],
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        bevel: float = 0.012,
        smooth: bool = True,
    ) -> None:
        tbm = bmesh.new()
        bmesh.ops.create_cube(tbm, size=1.0)
        sx, sy, sz = size
        bmesh.ops.scale(tbm, vec=(sx, sy, sz), verts=tbm.verts)
        if bevel > 0.001:
            bmesh.ops.bevel(
                tbm,
                geom=list(tbm.edges),
                offset=min(bevel, sx * 0.28, sy * 0.28, sz * 0.28),
                segments=2,
                affect="EDGES",
            )
        rot_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xf = Matrix.Translation(Vector(center)) @ rot_m
        bmesh.ops.transform(tbm, matrix=xf, verts=tbm.verts)
        self._append_temp(tbm, mat, smooth=smooth)

    def add_tapered_limb(
        self,
        mat: bpy.types.Material,
        center: tuple[float, float, float],
        radius_bottom: float,
        radius_top: float,
        height: float,
        scale_xy: tuple[float, float] = (1.0, 1.0),
        segments: int = 14,
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        smooth: bool = True,
    ) -> None:
        tbm = bmesh.new()
        bmesh.ops.create_cone(
            tbm,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=radius_bottom,
            radius2=radius_top,
            depth=height,
        )
        if scale_xy != (1.0, 1.0):
            bmesh.ops.scale(tbm, vec=(scale_xy[0], scale_xy[1], 1.0), verts=tbm.verts)
        rot_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xf = Matrix.Translation(Vector(center)) @ rot_m
        bmesh.ops.transform(tbm, matrix=xf, verts=tbm.verts)
        self._append_temp(tbm, mat, smooth=smooth)

    def add_ellipsoid(
        self,
        mat: bpy.types.Material,
        center: tuple[float, float, float],
        radii: tuple[float, float, float],
        u_seg: int = 16,
        v_seg: int = 12,
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        smooth: bool = True,
    ) -> None:
        tbm = bmesh.new()
        bmesh.ops.create_uvsphere(tbm, u_segments=u_seg, v_segments=v_seg, radius=1.0)
        bmesh.ops.scale(tbm, vec=radii, verts=tbm.verts)
        rot_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xf = Matrix.Translation(Vector(center)) @ rot_m
        bmesh.ops.transform(tbm, matrix=xf, verts=tbm.verts)
        self._append_temp(tbm, mat, smooth=smooth)

    def finish(
        self,
        parent: bpy.types.Object,
        local_pos: tuple[float, float, float],
    ) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name + "_Mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.mats:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = parent
        obj.matrix_parent_inverse.identity()
        obj.location = Vector(local_pos)
        return obj


def build_umbrella(
    parent: bpy.types.Object,
    handle_mat: bpy.types.Material,
    canopy_mat: bpy.types.Material,
) -> bpy.types.Object:
    """Create a held umbrella attached to Arm_R hand."""
    mb = MeshPartBuilder("Umbrella")
    # Handle + shaft extending upward (+Z) from hand grip
    mb.add_tapered_limb(handle_mat, (0.0, 0.0, -0.02), 0.016, 0.016, 0.14)
    mb.add_tapered_limb(handle_mat, (0.0, 0.0, 0.48), 0.011, 0.010, 0.92)
    mb.add_tapered_limb(handle_mat, (0.0, 0.0, 1.00), 0.012, 0.004, 0.14)
    # Curved 8-panel canopy dome around Z = 0.88..0.98
    mb.add_tapered_limb(canopy_mat, (0.0, 0.0, 0.91), 0.56, 0.18, 0.15, segments=10, smooth=False)
    mb.add_tapered_limb(canopy_mat, (0.0, 0.0, 0.82), 0.62, 0.56, 0.05, segments=10, smooth=False)
    return mb.finish(parent, (0.0, 0.14, -0.49))


def build_character(
    spec: dict,
    out_path: Path,
) -> None:
    reset_scene()
    s = float(spec["scale"])
    is_protagonist = bool(spec.get("protagonist", False))

    root = bpy.data.objects.new(spec["root_name"], None)
    bpy.context.scene.collection.objects.link(root)

    # Shared & variant PBR materials
    mat_skin = make_mat("Mat_Skin", spec["skin"], roughness=0.58)
    mat_hair = make_mat("Mat_Hair", spec["hair"], roughness=0.45)
    mat_top = make_mat("Mat_Top", spec["top"], roughness=spec["top_rough"])
    mat_top_trim = make_mat("Mat_TopTrim", spec["top_trim"], roughness=0.48, metallic=spec.get("trim_metal", 0.0))
    mat_inner = make_mat("Mat_Inner", spec["inner"], roughness=0.78)
    mat_pants = make_mat("Mat_Pants", spec["pants"], roughness=0.84)
    mat_shoes = make_mat("Mat_Shoes", spec["shoes"], roughness=0.55)
    mat_sole = make_mat("Mat_Sole", (0.90, 0.90, 0.88, 1.0) if not spec.get("dark_sole") else (0.10, 0.10, 0.11, 1.0), roughness=0.75)
    mat_belt = make_mat("Mat_Belt", (0.18, 0.12, 0.09, 1.0), roughness=0.45)
    mat_metal = make_mat("Mat_Metal", (0.78, 0.80, 0.84, 1.0), roughness=0.22, metallic=0.92)
    mat_glass_lens = make_mat("Mat_Sunglasses", (0.04, 0.05, 0.07, 1.0), roughness=0.08, metallic=0.65)
    mat_accent = make_mat("Mat_Accent", spec["accent"], roughness=0.50)

    # 1. HIPS (Pelvis anchor at Z = 0.92 * s -> Legs reach down -0.90 to Z ~ 0.0)
    hips_b = MeshPartBuilder("Hips")
    hips_b.add_box(mat_pants, (0.0, 0.0, 0.0), (0.31 * s, 0.20 * s, 0.16 * s), bevel=0.035)
    hips_b.add_box(mat_belt, (0.0, 0.0, 0.065 * s), (0.322 * s, 0.212 * s, 0.034 * s), bevel=0.008)
    hips_b.add_box(mat_metal, (0.0, 0.108 * s, 0.065 * s), (0.055 * s, 0.016 * s, 0.038 * s), bevel=0.005)
    hips_obj = hips_b.finish(root, (0.0, 0.0, 0.92 * s))

    # 2. TORSO (Child of Hips, Z = +0.06 * s)
    torso_b = MeshPartBuilder("Torso")
    # Main chest & waist
    torso_b.add_tapered_limb(
        mat_top,
        (0.0, 0.0, 0.24 * s),
        0.165 * s,
        0.195 * s,
        0.46 * s,
        scale_xy=(1.12, 0.70),
        segments=16,
    )
    # Shoulders
    torso_b.add_box(mat_top, (0.0, 0.0, 0.41 * s), (0.43 * s, 0.22 * s, 0.12 * s), bevel=0.04)
    # Inner tee / dress shirt V-front
    torso_b.add_box(mat_inner, (0.0, 0.118 * s, 0.34 * s), (0.10 * s, 0.04 * s, 0.20 * s), bevel=0.01)
    # Jacket collar
    torso_b.add_tapered_limb(mat_top, (0.0, -0.01 * s, 0.47 * s), 0.10 * s, 0.11 * s, 0.07 * s, scale_xy=(1.05, 0.95))

    if is_protagonist:
        # Bomber jacket front silver zipper + ribbed bottom hem
        torso_b.add_box(mat_metal, (0.0, 0.132 * s, 0.22 * s), (0.018 * s, 0.014 * s, 0.38 * s), bevel=0.003)
        torso_b.add_box(mat_top_trim, (0.0, 0.0, 0.03 * s), (0.34 * s, 0.22 * s, 0.055 * s), bevel=0.012)
        # Jacket lapels
        for side in (-1.0, 1.0):
            torso_b.add_box(mat_top_trim, (side * 0.065 * s, 0.125 * s, 0.39 * s), (0.055 * s, 0.025 * s, 0.13 * s), rot_deg=(0.0, side * 14.0, 0.0), bevel=0.008)
    elif spec.get("has_tie"):
        # Crimson tie for HK finance suit
        torso_b.add_box(mat_accent, (0.0, 0.136 * s, 0.29 * s), (0.036 * s, 0.012 * s, 0.26 * s), bevel=0.004)
    elif spec.get("has_hood"):
        # Streetwear hoodie pocket + hood behind neck + drawstrings
        torso_b.add_box(mat_top_trim, (0.0, 0.132 * s, 0.11 * s), (0.21 * s, 0.035 * s, 0.12 * s), bevel=0.014)
        torso_b.add_ellipsoid(mat_top, (0.0, -0.095 * s, 0.45 * s), (0.12 * s, 0.10 * s, 0.08 * s))
        for side in (-1.0, 1.0):
            torso_b.add_tapered_limb(mat_inner, (side * 0.04 * s, 0.138 * s, 0.34 * s), 0.008 * s, 0.008 * s, 0.16 * s)
    elif spec.get("has_bag"):
        # Crossbody strap
        torso_b.add_box(mat_accent, (0.0, 0.0, 0.24 * s), (0.38 * s, 0.245 * s, 0.036 * s), rot_deg=(0.0, 38.0, 0.0), bevel=0.006)
        torso_b.add_box(mat_accent, (-0.17 * s, -0.04 * s, 0.05 * s), (0.08 * s, 0.16 * s, 0.17 * s), bevel=0.016)

    torso_obj = torso_b.finish(hips_obj, (0.0, 0.0, 0.06 * s))

    # 3. HEAD (Child of Torso, Z = +0.48 * s -> crown around 0.92 + 0.06 + 0.48 + 0.32 = 1.78 * s)
    head_b = MeshPartBuilder("Head")
    head_b.add_tapered_limb(mat_skin, (0.0, 0.0, 0.04 * s), 0.058 * s, 0.052 * s, 0.10 * s)
    head_b.add_ellipsoid(mat_skin, (0.0, 0.01 * s, 0.18 * s), (0.102 * s, 0.115 * s, 0.126 * s))
    # Nose bridge & ears
    head_b.add_box(mat_skin, (0.0, 0.120 * s, 0.175 * s), (0.024 * s, 0.028 * s, 0.042 * s), bevel=0.008)
    for side in (-1.0, 1.0):
        head_b.add_ellipsoid(mat_skin, (side * 0.102 * s, 0.0, 0.175 * s), (0.018 * s, 0.026 * s, 0.036 * s))

    # Styled hair
    head_b.add_ellipsoid(mat_hair, (0.0, -0.018 * s, 0.235 * s), (0.110 * s, 0.124 * s, 0.092 * s))
    if is_protagonist:
        # Swept-back urban Hong Kong hairstyle + reflective dark sunglasses
        head_b.add_box(mat_hair, (0.0, 0.025 * s, 0.295 * s), (0.145 * s, 0.155 * s, 0.062 * s), rot_deg=(12.0, 0.0, 0.0), bevel=0.024)
        # Sunglasses frame & dark reflective lenses
        head_b.add_box(mat_metal, (0.0, 0.124 * s, 0.205 * s), (0.165 * s, 0.014 * s, 0.016 * s), bevel=0.003)
        for side in (-1.0, 1.0):
            head_b.add_box(mat_glass_lens, (side * 0.044 * s, 0.124 * s, 0.194 * s), (0.062 * s, 0.016 * s, 0.038 * s), bevel=0.005)
            head_b.add_box(mat_metal, (side * 0.088 * s, 0.055 * s, 0.205 * s), (0.010 * s, 0.14 * s, 0.012 * s), bevel=0.002)
    else:
        head_b.add_box(mat_hair, (0.0, 0.015 * s, 0.285 * s), (0.14 * s, 0.13 * s, 0.048 * s), bevel=0.02)

    head_b.finish(torso_obj, (0.0, 0.0, 0.48 * s))

    # 4. ARMS (Children of Torso, shoulder pivot at (+/-0.23, 0, 0.42) * s)
    for side_name, side_sign in (("Arm_L", -1.0), ("Arm_R", 1.0)):
        arm_b = MeshPartBuilder(side_name)
        arm_b.add_ellipsoid(mat_top, (0.0, 0.0, 0.0), (0.068 * s, 0.068 * s, 0.068 * s))
        arm_b.add_tapered_limb(mat_top, (0.0, 0.0, -0.14 * s), 0.056 * s, 0.064 * s, 0.26 * s)
        arm_b.add_tapered_limb(mat_top, (0.0, 0.0, -0.36 * s), 0.044 * s, 0.055 * s, 0.22 * s)
        if is_protagonist:
            arm_b.add_tapered_limb(mat_top_trim, (0.0, 0.0, -0.46 * s), 0.045 * s, 0.047 * s, 0.04 * s)
        # Wrist & sculpted hand
        arm_b.add_tapered_limb(mat_skin, (0.0, 0.0, -0.51 * s), 0.036 * s, 0.038 * s, 0.08 * s)
        arm_b.add_box(mat_skin, (0.0, 0.012 * s, -0.56 * s), (0.044 * s, 0.072 * s, 0.085 * s), bevel=0.014)
        arm_obj = arm_b.finish(torso_obj, (side_sign * 0.235 * s, 0.0, 0.42 * s))

        if side_name == "Arm_R" and spec.get("umbrella_color") is not None:
            mat_umb = make_mat("Mat_Umbrella", spec["umbrella_color"], roughness=0.35)
            mat_umb_handle = make_mat("Mat_UmbHandle", (0.10, 0.10, 0.11, 1.0), roughness=0.45)
            build_umbrella(arm_obj, mat_umb_handle, mat_umb)

    # 5. LEGS (Children of Hips, hip pivot at (+/-0.10, 0, -0.02) * s -> length 0.90 * s so sole rests at Z = 0.0)
    for leg_name, side_sign in (("Leg_L", -1.0), ("Leg_R", 1.0)):
        leg_b = MeshPartBuilder(leg_name)
        leg_b.add_tapered_limb(mat_pants, (0.0, 0.0, -0.21 * s), 0.072 * s, 0.092 * s, 0.42 * s)
        leg_b.add_tapered_limb(mat_pants, (0.0, 0.0, -0.59 * s), 0.056 * s, 0.070 * s, 0.36 * s)
        # Sneaker / dress shoe with sole resting strictly at local Z = -0.90 * s (world Z = 0.0)
        leg_b.add_box(mat_shoes, (0.0, 0.045 * s, -0.825 * s), (0.108 * s, 0.22 * s, 0.085 * s), bevel=0.024)
        leg_b.add_box(mat_sole, (0.0, 0.048 * s, -0.882 * s), (0.114 * s, 0.232 * s, 0.036 * s), bevel=0.008)
        if is_protagonist:
            # Red high-top sneaker stripe accent
            leg_b.add_box(mat_accent, (0.0, 0.045 * s, -0.805 * s), (0.112 * s, 0.15 * s, 0.024 * s), bevel=0.004)
        leg_b.finish(hips_obj, (side_sign * 0.102 * s, 0.0, -0.02 * s))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    result = bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        export_yup=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    if result != {"FINISHED"}:
        raise RuntimeError(f"glTF export failed for {out_path}")
    print(f"Exported {out_path} ({out_path.stat().st_size} bytes)")


CHARACTERS = [
    {
        "file": "hk_protagonist.glb",
        "root_name": "HK_Protagonist",
        "protagonist": True,
        "scale": 1.00,
        "skin": (0.82, 0.65, 0.52, 1.0),
        "hair": (0.06, 0.06, 0.07, 1.0),
        "top": (0.10, 0.11, 0.13, 1.0),       # Charcoal leather bomber jacket
        "top_trim": (0.16, 0.17, 0.20, 1.0),
        "top_rough": 0.36,
        "inner": (0.90, 0.90, 0.88, 1.0),      # White inner tee
        "pants": (0.11, 0.18, 0.30, 1.0),      # Indigo jeans
        "shoes": (0.92, 0.92, 0.90, 1.0),      # White high-tops
        "accent": (0.78, 0.12, 0.14, 1.0),     # Crimson accent
        "umbrella_color": None,
    },
    {
        "file": "hk_ped_suit.glb",
        "root_name": "HK_Ped_Suit",
        "scale": 0.99,
        "has_tie": True,
        "skin": (0.80, 0.64, 0.52, 1.0),
        "hair": (0.07, 0.07, 0.08, 1.0),
        "top": (0.11, 0.14, 0.22, 1.0),       # Central finance navy suit
        "top_trim": (0.09, 0.11, 0.18, 1.0),
        "top_rough": 0.68,
        "inner": (0.94, 0.95, 0.96, 1.0),
        "pants": (0.10, 0.12, 0.19, 1.0),
        "shoes": (0.08, 0.07, 0.07, 1.0),
        "dark_sole": True,
        "accent": (0.68, 0.12, 0.16, 1.0),     # Silk tie
        "umbrella_color": (0.09, 0.10, 0.12, 1.0),
    },
    {
        "file": "hk_ped_casual.glb",
        "root_name": "HK_Ped_Casual",
        "scale": 0.96,
        "has_bag": True,
        "skin": (0.84, 0.68, 0.56, 1.0),
        "hair": (0.12, 0.09, 0.08, 1.0),
        "top": (0.34, 0.44, 0.36, 1.0),       # Olive casual overshirt
        "top_trim": (0.28, 0.36, 0.30, 1.0),
        "top_rough": 0.80,
        "inner": (0.90, 0.87, 0.80, 1.0),
        "pants": (0.48, 0.42, 0.32, 1.0),      # Khaki chinos
        "shoes": (0.26, 0.32, 0.42, 1.0),
        "accent": (0.24, 0.18, 0.14, 1.0),     # Crossbody bag
        "umbrella_color": (0.36, 0.78, 0.88, 1.0),
    },
    {
        "file": "hk_ped_streetwear.glb",
        "root_name": "HK_Ped_Streetwear",
        "scale": 0.98,
        "has_hood": True,
        "skin": (0.81, 0.64, 0.51, 1.0),
        "hair": (0.08, 0.08, 0.09, 1.0),
        "top": (0.64, 0.14, 0.18, 1.0),       # Crimson streetwear hoodie
        "top_trim": (0.52, 0.10, 0.14, 1.0),
        "top_rough": 0.85,
        "inner": (0.92, 0.90, 0.86, 1.0),
        "pants": (0.11, 0.11, 0.13, 1.0),      # Black cargo joggers
        "shoes": (0.16, 0.16, 0.18, 1.0),
        "accent": (0.88, 0.68, 0.20, 1.0),
        "umbrella_color": (0.90, 0.64, 0.14, 1.0),
    },
]


def main() -> None:
    for spec in CHARACTERS:
        build_character(spec, OUT_DIR / spec["file"])


if __name__ == "__main__":
    main()

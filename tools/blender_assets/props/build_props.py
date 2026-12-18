#!/usr/bin/env python3
"""Headless Blender generator for lightweight HK street & forest MultiMesh props.

Run:
    blender --background --python tools/blender_assets/props/build_props.py

Outputs (game/assets/props/):
    - prop_banyan_palm.glb
    - prop_canopy_cluster.glb
    - prop_hk_streetlamp.glb
    - prop_traffic_light.glb
    - prop_guardrail.glb
    - prop_bus_shelter.glb
    - prop_bamboo_scaffolding.glb
"""

from __future__ import annotations

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_DIR = Path(__file__).resolve().parents[3] / "game" / "assets" / "props"


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(
    name: str,
    rgba: tuple[float, float, float, float],
    roughness: float = 0.72,
    metallic: float = 0.0,
    emission_rgba: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if alpha < 1.0 and "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = alpha
            mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "OPAQUE"
        if emission_rgba is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_rgba
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


class SingleMeshProp:
    """Single-object multi-material mesh accumulator for MultiMeshInstance3D."""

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

    def _append(self, tbm: bmesh.types.BMesh, mat: bpy.types.Material, smooth: bool = True) -> None:
        m_idx = self._mat_idx(mat)
        vmap: dict[bmesh.types.BMVert, bmesh.types.BMVert] = {}
        for v in tbm.verts:
            vmap[v] = self.bm.verts.new(v.co)
        for f in tbm.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
                nf.material_index = m_idx
                nf.smooth = smooth
            except ValueError:
                pass
        tbm.free()

    def box(
        self,
        mat: bpy.types.Material,
        center: tuple[float, float, float],
        size: tuple[float, float, float],
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        smooth: bool = False,
    ) -> None:
        tbm = bmesh.new()
        bmesh.ops.create_cube(tbm, size=1.0)
        bmesh.ops.scale(tbm, vec=size, verts=tbm.verts)
        xf = Matrix.Translation(Vector(center)) @ Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tbm, matrix=xf, verts=tbm.verts)
        self._append(tbm, mat, smooth=smooth)

    def cone(
        self,
        mat: bpy.types.Material,
        center: tuple[float, float, float],
        r1: float,
        r2: float,
        height: float,
        segments: int = 8,
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        smooth: bool = True,
    ) -> None:
        tbm = bmesh.new()
        bmesh.ops.create_cone(
            tbm,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=r1,
            radius2=r2,
            depth=height,
        )
        xf = Matrix.Translation(Vector(center)) @ Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tbm, matrix=xf, verts=tbm.verts)
        self._append(tbm, mat, smooth=smooth)

    def icosphere(
        self,
        mat: bpy.types.Material,
        center: tuple[float, float, float],
        radii: tuple[float, float, float],
        subdivisions: int = 2,
        smooth: bool = True,
    ) -> None:
        tbm = bmesh.new()
        bmesh.ops.create_icosphere(tbm, subdivisions=subdivisions, radius=1.0)
        bmesh.ops.scale(tbm, vec=radii, verts=tbm.verts)
        bmesh.ops.transform(tbm, matrix=Matrix.Translation(Vector(center)), verts=tbm.verts)
        self._append(tbm, mat, smooth=smooth)

    def rod(
        self,
        mat: bpy.types.Material,
        p0: tuple[float, float, float],
        p1: tuple[float, float, float],
        radius: float,
        segments: int = 6,
    ) -> None:
        a = Vector(p0)
        b = Vector(p1)
        vec = b - a
        length = vec.length
        if length < 1e-4:
            return
        mid = (a + b) * 0.5
        quat = vec.normalized().to_track_quat("Z", "Y")
        tbm = bmesh.new()
        bmesh.ops.create_cone(
            tbm,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=radius,
            radius2=radius,
            depth=length,
        )
        xf = Matrix.Translation(mid) @ quat.to_matrix().to_4x4()
        bmesh.ops.transform(tbm, matrix=xf, verts=tbm.verts)
        self._append(tbm, mat, smooth=True)

    def export(self, out_path: Path) -> None:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name + "_Mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.mats:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        res = bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            export_format="GLB",
            export_yup=True,
            export_animations=False,
            export_cameras=False,
            export_lights=False,
        )
        if res != {"FINISHED"}:
            raise RuntimeError(f"Failed to export {out_path}")
        print(f"Exported {out_path.name} ({out_path.stat().st_size} bytes)")


def build_banyan_palm() -> None:
    reset_scene()
    p = SingleMeshProp("HK_BanyanPalm")
    bark = make_mat("Mat_Bark", (0.28, 0.22, 0.16, 1.0), roughness=0.92)
    deep_leaf = make_mat("Mat_LeafDeep", (0.09, 0.24, 0.08, 1.0), roughness=0.80)
    mid_leaf = make_mat("Mat_LeafMid", (0.14, 0.34, 0.11, 1.0), roughness=0.76)
    bright_leaf = make_mat("Mat_LeafBright", (0.22, 0.42, 0.13, 1.0), roughness=0.74)

    # Tapered banyan/palm trunk with root flare + 2 upper branches
    p.cone(bark, (0.0, 0.0, 2.1), 0.34, 0.16, 4.2, segments=8)
    p.rod(bark, (0.0, 0.0, 3.6), (-0.85, 0.45, 5.1), 0.11, segments=6)
    p.rod(bark, (0.0, 0.0, 3.8), (0.90, -0.35, 5.3), 0.10, segments=6)

    # Layered subtropical canopy crown + arching palm fronds (~7.5 m tall)
    p.icosphere(deep_leaf, (0.0, 0.0, 5.2), (2.4, 2.3, 1.5), subdivisions=2)
    p.icosphere(mid_leaf, (-1.1, 0.65, 5.6), (1.7, 1.6, 1.3), subdivisions=2)
    p.icosphere(mid_leaf, (1.15, -0.55, 5.7), (1.65, 1.6, 1.25), subdivisions=2)
    p.icosphere(bright_leaf, (0.05, 0.15, 6.4), (1.55, 1.55, 1.15), subdivisions=2)

    # Arching crown fronds
    for i in range(6):
        ang = i * (360.0 / 6.0)
        rad = math.radians(ang)
        p.box(
            bright_leaf,
            (math.cos(rad) * 1.45, math.sin(rad) * 1.45, 6.6),
            (2.2, 0.42, 0.10),
            rot_deg=(0.0, 18.0, ang),
        )

    p.export(OUT_DIR / "prop_banyan_palm.glb")


def build_canopy_cluster() -> None:
    reset_scene()
    p = SingleMeshProp("HK_CanopyCluster")
    bark = make_mat("Mat_Bark", (0.25, 0.19, 0.14, 1.0), roughness=0.94)
    deep_leaf = make_mat("Mat_CanopyDeep", (0.07, 0.19, 0.06, 1.0), roughness=0.84)
    mid_leaf = make_mat("Mat_CanopyMid", (0.12, 0.28, 0.09, 1.0), roughness=0.80)
    bright_leaf = make_mat("Mat_CanopyBright", (0.20, 0.37, 0.12, 1.0), roughness=0.76)

    trunks = [
        ((0.0, 0.0), 0.36, 5.2),
        ((-2.6, 1.8), 0.28, 4.4),
        ((2.8, 1.2), 0.30, 4.6),
        ((0.4, -2.5), 0.26, 4.2),
    ]
    for (tx, ty), rad, h in trunks:
        p.cone(bark, (tx, ty, h * 0.5), rad, rad * 0.55, h, segments=7)

    p.icosphere(deep_leaf, (0.0, 0.0, 5.4), (3.8, 3.6, 2.4), subdivisions=2)
    p.icosphere(mid_leaf, (-2.6, 1.8, 4.8), (2.7, 2.6, 2.0), subdivisions=2)
    p.icosphere(mid_leaf, (2.8, 1.2, 5.0), (2.8, 2.6, 2.1), subdivisions=2)
    p.icosphere(deep_leaf, (0.4, -2.5, 4.6), (2.6, 2.5, 1.9), subdivisions=2)
    p.icosphere(bright_leaf, (-0.3, 0.4, 7.1), (2.6, 2.4, 1.8), subdivisions=2)
    p.icosphere(bright_leaf, (2.1, -0.8, 6.2), (1.9, 1.9, 1.4), subdivisions=2)

    p.export(OUT_DIR / "prop_canopy_cluster.glb")


def build_streetlamp() -> None:
    reset_scene()
    p = SingleMeshProp("HK_Streetlamp")
    pole_mat = make_mat("Mat_LampPole", (0.34, 0.37, 0.40, 1.0), roughness=0.42, metallic=0.82)
    hood_mat = make_mat("Mat_LampHood", (0.18, 0.20, 0.23, 1.0), roughness=0.38, metallic=0.75)
    glow_mat = make_mat(
        "Mat_LampGlow",
        (1.0, 0.88, 0.62, 1.0),
        roughness=0.15,
        emission_rgba=(1.0, 0.80, 0.45, 1.0),
        emission_strength=3.5,
    )

    # Flanged base + tall galvanized pole + curved cobra-head outreach arm (+Y forward -> -Z Godot)
    p.cone(pole_mat, (0.0, 0.0, 0.35), 0.14, 0.11, 0.70, segments=8)
    p.cone(pole_mat, (0.0, 0.0, 3.65), 0.085, 0.055, 6.20, segments=8)
    p.rod(pole_mat, (0.0, 0.0, 6.65), (0.0, 0.75, 7.15), 0.048, segments=6)
    p.rod(pole_mat, (0.0, 0.75, 7.15), (0.0, 1.75, 7.22), 0.040, segments=6)
    p.box(hood_mat, (0.0, 1.92, 7.22), (0.34, 0.62, 0.12))
    p.box(glow_mat, (0.0, 1.94, 7.14), (0.26, 0.46, 0.05))

    p.export(OUT_DIR / "prop_hk_streetlamp.glb")


def build_traffic_light() -> None:
    reset_scene()
    p = SingleMeshProp("HK_TrafficLight")
    post_mat = make_mat("Mat_SignalPost", (0.18, 0.19, 0.21, 1.0), roughness=0.48, metallic=0.72)
    stripe_mat = make_mat("Mat_SignalYellow", (0.86, 0.68, 0.10, 1.0), roughness=0.45)
    red_mat = make_mat("Mat_TrafficRed", (0.95, 0.12, 0.10, 1.0), roughness=0.2, emission_rgba=(1.0, 0.12, 0.10, 1.0), emission_strength=3.0)
    amber_mat = make_mat("Mat_TrafficAmber", (0.95, 0.64, 0.10, 1.0), roughness=0.2, emission_rgba=(1.0, 0.65, 0.10, 1.0), emission_strength=2.2)
    green_mat = make_mat("Mat_TrafficGreen", (0.12, 0.92, 0.34, 1.0), roughness=0.2, emission_rgba=(0.14, 1.0, 0.38, 1.0), emission_strength=2.8)

    p.cone(post_mat, (0.0, 0.0, 2.7), 0.10, 0.075, 5.4, segments=8)
    p.cone(stripe_mat, (0.0, 0.0, 1.2), 0.102, 0.095, 0.45, segments=8)
    p.rod(post_mat, (0.0, 0.0, 5.15), (0.0, 1.35, 5.25), 0.055, segments=6)

    # Vertical signal head + cantilevered head
    p.box(post_mat, (0.0, 1.35, 5.22), (0.34, 0.34, 0.95))
    p.box(red_mat, (0.0, 1.52, 5.50), (0.18, 0.05, 0.18))
    p.box(amber_mat, (0.0, 1.52, 5.22), (0.18, 0.05, 0.18))
    p.box(green_mat, (0.0, 1.52, 4.94), (0.18, 0.05, 0.18))

    p.box(post_mat, (0.0, 0.16, 3.05), (0.28, 0.24, 0.80))
    p.box(green_mat, (0.0, 0.29, 2.82), (0.15, 0.04, 0.15))

    p.export(OUT_DIR / "prop_traffic_light.glb")


def build_guardrail() -> None:
    reset_scene()
    p = SingleMeshProp("HK_Guardrail")
    steel = make_mat("Mat_RailSteel", (0.76, 0.78, 0.80, 1.0), roughness=0.35, metallic=0.80)
    accent = make_mat("Mat_RailSafety", (0.92, 0.74, 0.14, 1.0), roughness=0.45)

    # 3.0 m pedestrian kerb guardrail aligned along X axis
    for px in (-1.35, 0.0, 1.35):
        p.box(steel, (px, 0.0, 0.52), (0.07, 0.07, 1.04))
    p.box(steel, (0.0, 0.0, 0.98), (3.00, 0.065, 0.065))
    p.box(steel, (0.0, 0.0, 0.58), (3.00, 0.055, 0.055))
    p.box(steel, (0.0, 0.0, 0.24), (3.00, 0.055, 0.055))
    for vx in range(-6, 7):
        if vx % 3 == 0:
            continue
        p.box(steel, (vx * 0.22, 0.0, 0.58), (0.032, 0.032, 0.70))
    p.box(accent, (0.0, 0.04, 0.98), (0.48, 0.015, 0.045))

    p.export(OUT_DIR / "prop_guardrail.glb")


def build_bus_shelter() -> None:
    reset_scene()
    p = SingleMeshProp("HK_BusShelter")
    frame = make_mat("Mat_ShelterFrame", (0.14, 0.16, 0.19, 1.0), roughness=0.38, metallic=0.82)
    glass = make_mat("Mat_ShelterGlass", (0.46, 0.64, 0.72, 1.0), roughness=0.12, metallic=0.25, alpha=0.48)
    ad_glow = make_mat(
        "Mat_AdGlow",
        (0.95, 0.88, 0.72, 1.0),
        roughness=0.25,
        emission_rgba=(0.88, 0.92, 1.0, 1.0),
        emission_strength=2.2,
    )
    bench = make_mat("Mat_Bench", (0.58, 0.60, 0.64, 1.0), roughness=0.42, metallic=0.7)

    # Posts + cantilevered canopy roof (4.2 m wide along X, facing +Y road)
    for px in (-1.95, -0.55, 0.85, 1.95):
        p.box(frame, (px, -0.55, 1.25), (0.09, 0.09, 2.50))
    p.box(frame, (0.0, 0.15, 2.55), (4.35, 1.75, 0.12))
    p.box(glass, (-0.55, -0.55, 1.35), (2.75, 0.04, 2.05))
    # Backlit ad lightbox panel at right end
    p.box(frame, (1.42, 0.10, 1.28), (0.26, 1.32, 2.15))
    p.box(ad_glow, (1.42, 0.10, 1.28), (0.30, 1.12, 1.78))
    # Bench
    p.box(bench, (-0.65, -0.22, 0.48), (2.10, 0.44, 0.08))

    p.export(OUT_DIR / "prop_bus_shelter.glb")


def build_bamboo_scaffolding() -> None:
    reset_scene()
    p = SingleMeshProp("HK_BambooScaffolding")
    bamboo = make_mat("Mat_Bamboo", (0.76, 0.62, 0.34, 1.0), roughness=0.76)
    net_mat = make_mat("Mat_SafetyNet", (0.10, 0.56, 0.38, 1.0), roughness=0.88, alpha=0.62)

    # 6.0 m wide x 9.5 m tall iconic HK bamboo scaffolding frame
    for x in (-2.8, -1.4, 0.0, 1.4, 2.8):
        p.cone(bamboo, (x, 0.0, 4.75), 0.055, 0.042, 9.5, segments=6)
    for z in (1.2, 3.0, 4.8, 6.6, 8.4):
        p.rod(bamboo, (-3.0, 0.06, z), (3.0, 0.06, z), 0.045, segments=6)
    # Crossed diagonal braces
    p.rod(bamboo, (-2.8, 0.11, 0.4), (2.8, 0.11, 8.8), 0.042, segments=6)
    p.rod(bamboo, (2.8, 0.11, 0.4), (-2.8, 0.11, 8.8), 0.042, segments=6)
    p.box(net_mat, (0.0, -0.04, 5.2), (5.8, 0.03, 7.6))

    p.export(OUT_DIR / "prop_bamboo_scaffolding.glb")


def main() -> None:
    build_banyan_palm()
    build_canopy_cluster()
    build_streetlamp()
    build_traffic_light()
    build_guardrail()
    build_bus_shelter()
    build_bamboo_scaffolding()


if __name__ == "__main__":
    main()

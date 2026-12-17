"""Deterministic Blender 5.x mesh & GLB helpers for GTA HK landmarks (1 unit = 1m, +Y North, +Z Up)."""

from __future__ import annotations

import json
import struct
import tempfile
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Vector


def make_material(
    name: str,
    hex_color: str,
    metal: float = 0.0,
    rough: float = 0.42,
    coat: float = 0.0,
    emission_strength: float = 0.0,
    emission_hex: str | None = None,
) -> bpy.types.Material:
    """Create a Principled BSDF material with deterministic linear RGB values."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    rgb = tuple((int(hex_color[i : i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4)) + (1.0,)
    for socket, value in (
        ("Base Color", rgb),
        ("Metallic", metal),
        ("Roughness", rough),
        ("Coat Weight", coat),
        ("Coat Roughness", 0.14),
    ):
        if socket in shader.inputs:
            shader.inputs[socket].default_value = value
    if emission_strength > 0.0:
        e_hex = emission_hex or hex_color
        e_rgb = tuple((int(e_hex[i : i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4)) + (1.0,)
        shader.inputs["Emission Color"].default_value = e_rgb
        shader.inputs["Emission Strength"].default_value = emission_strength
    mat.diffuse_color = rgb
    return mat


def make_node(
    name: str,
    parent: bpy.types.Object | None = None,
    position: tuple[float, float, float] = (0.0, 0.0, 0.0),
    mesh: bpy.types.Mesh | None = None,
) -> bpy.types.Object:
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = position
    return obj


class Part:
    """Batch geometry by material slot into clean, validated Blender meshes."""

    def __init__(self) -> None:
        self.vertices: list[tuple[float, float, float]] = []
        self.faces: list[tuple[int, ...]] = []
        self.slots: dict[bpy.types.Material, int] = {}
        self.indices: list[int] = []

    def add(self, mat: bpy.types.Material, points: list[tuple[float, float, float]], faces: list[tuple[int, ...]]) -> None:
        start = len(self.vertices)
        self.vertices.extend(points)
        slot = self.slots.setdefault(mat, len(self.slots))
        for face in faces:
            self.faces.append(tuple(start + i for i in face))
            self.indices.append(slot)

    def finish(self, name: str, root: bpy.types.Object, origin: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> bpy.types.Object:
        mesh = bpy.data.meshes.new(name)
        ox, oy, oz = origin
        mesh.from_pydata([(v[0] - ox, v[1] - oy, v[2] - oz) for v in self.vertices], [], self.faces)
        for mat in self.slots:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set("material_index", self.indices)
        mesh.update()
        if mesh.validate():
            raise ValueError(f"Invalid geometry on {name}")
        return make_node(name, root, origin, mesh)

    def loft(self, mat: bpy.types.Material, rings: list[list[tuple[float, float, float]]], caps: bool = True) -> None:
        """Join equally sampled CCW rings along +Z / loft axis."""
        n = len(rings[0])
        points = [p for ring in rings for p in ring]
        faces: list[tuple[int, ...]] = []
        if caps:
            faces.append(tuple(range(n - 1, -1, -1)))
            faces.append(tuple(range(len(points) - n, len(points))))
        for j in range(0, len(points) - n, n):
            for i in range(n):
                a, b = j + i, j + (i + 1) % n
                faces.append((a, b, b + n, a + n))
        self.add(mat, points, faces)

    def prism(self, mat: bpy.types.Material, bottom_ring: list[tuple[float, float, float]], top_ring: list[tuple[float, float, float]]) -> None:
        """Extrude any CCW polygon ring to a top ring of equal vertex count (supports slanted roofs)."""
        assert len(bottom_ring) == len(top_ring) and len(bottom_ring) >= 3
        self.loft(mat, [bottom_ring, top_ring], caps=True)

    def box(self, mat: bpy.types.Material, center: tuple[float, float, float], size: tuple[float, float, float]) -> None:
        cx, cy, cz = center
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        bot = [(cx + hx, cy + hy, cz - hz), (cx - hx, cy + hy, cz - hz), (cx - hx, cy - hy, cz - hz), (cx + hx, cy - hy, cz - hz)]
        top = [(cx + hx, cy + hy, cz + hz), (cx - hx, cy + hy, cz + hz), (cx - hx, cy - hy, cz + hz), (cx + hx, cy - hy, cz + hz)]
        self.loft(mat, [bot, top], caps=True)

    def chamfer_box(
        self,
        mat: bpy.types.Material,
        center: tuple[float, float, float],
        size: tuple[float, float, float],
        chamfer: float,
    ) -> None:
        cx, cy, cz = center
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        c = min(chamfer, hx * 0.45, hy * 0.45)
        xy = [
            (cx + hx, cy + hy - c),
            (cx + hx - c, cy + hy),
            (cx - hx + c, cy + hy),
            (cx - hx, cy + hy - c),
            (cx - hx, cy - hy + c),
            (cx - hx + c, cy - hy),
            (cx + hx - c, cy - hy),
            (cx + hx, cy - hy + c),
        ]
        bot = [(x, y, cz - hz) for x, y in xy]
        top = [(x, y, cz + hz) for x, y in xy]
        self.loft(mat, [bot, top], caps=True)

    def cylinder(
        self,
        mat: bpy.types.Material,
        base_center: tuple[float, float, float],
        radius: float,
        height: float,
        sides: int = 16,
        top_radius: float | None = None,
    ) -> None:
        cx, cy, cz = base_center
        r_top = radius if top_radius is None else top_radius
        bot = [(cx + radius * cos(2.0 * pi * i / sides), cy + radius * sin(2.0 * pi * i / sides), cz) for i in range(sides)]
        top = [(cx + r_top * cos(2.0 * pi * i / sides), cy + r_top * sin(2.0 * pi * i / sides), cz + height) for i in range(sides)]
        self.loft(mat, [bot, top], caps=True)

    def rod(
        self,
        mat: bpy.types.Material,
        start: tuple[float, float, float],
        end: tuple[float, float, float],
        radius: float,
        sides: int = 8,
        end_radius: float | None = None,
    ) -> None:
        a, b = Vector(start), Vector(end)
        diff = b - a
        if diff.length < 1e-5:
            return
        axis = diff.normalized()
        up_ref = Vector((0.0, 1.0, 0.0)) if abs(axis.y) < 0.92 else Vector((1.0, 0.0, 0.0))
        v = axis.cross(up_ref).normalized()
        u = v.cross(axis).normalized()
        r0 = radius
        r1 = radius if end_radius is None else end_radius
        ring_a = [tuple(a + r0 * (cos(2.0 * pi * i / sides) * u + sin(2.0 * pi * i / sides) * v)) for i in range(sides)]
        ring_b = [tuple(b + r1 * (cos(2.0 * pi * i / sides) * u + sin(2.0 * pi * i / sides) * v)) for i in range(sides)]
        self.loft(mat, [ring_a, ring_b], caps=True)

    def add_window_bands(
        self,
        mat: bpy.types.Material,
        width: float,
        depth: float,
        z_min: float,
        z_max: float,
        step_z: float,
        band_h: float,
        outset: float = 0.14,
        center_xy: tuple[float, float] = (0.0, 0.0),
    ) -> None:
        cx, cy = center_xy
        z = z_min
        while z + band_h <= z_max + 1e-4:
            self.box(mat, (cx, cy, z + band_h * 0.5), (width + outset, depth + outset, band_h))
            z += step_z


def _single_root_glb(glb: bytes) -> bytes:
    """Apply GODOT_single_root extension on flat static landmark exports."""
    magic, version, size, length, kind = struct.unpack_from("<4sIII4s", glb)
    if (magic, version, size, kind) != (b"glTF", 2, len(glb), b"JSON"):
        raise ValueError("Expected valid GLB 2.0 container")
    doc = json.loads(glb[20 : 20 + length])
    scene, = doc["scenes"]
    root_idx, = scene["nodes"]
    nodes = doc["nodes"]
    root = nodes[root_idx]
    children = root.get("children", [])
    if set(children) != set(range(len(nodes))) - {root_idx}:
        return glb
    doc["nodes"] = [root] + [nodes[i] for i in children]
    root["children"] = list(range(1, len(nodes)))
    scene["nodes"] = [0]
    ext = doc.setdefault("extensionsUsed", [])
    if "GODOT_single_root" not in ext:
        ext.append("GODOT_single_root")
    payload = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    payload += b" " * (-len(payload) % 4)
    header = struct.pack("<4sIII4s", magic, version, size - length + len(payload), len(payload), kind)
    return header + payload + glb[20 + length :]


def export_glb_deterministic(target_path: Path) -> None:
    """Export current Blender scene to GLB deterministically, replacing only if bytes differ."""
    target_path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        raw_path = Path(tmp) / target_path.name
        result = bpy.ops.export_scene.gltf(
            filepath=str(raw_path),
            export_format="GLB",
            export_yup=True,
            export_animations=False,
            export_texcoords=False,
            export_cameras=False,
            export_lights=False,
        )
        if result != {"FINISHED"}:
            raise RuntimeError(f"glTF export failed for {target_path.name}")
        payload = _single_root_glb(raw_path.read_bytes())

    if not target_path.exists() or target_path.read_bytes() != payload:
        tmp_out = target_path.with_suffix(".glb.tmp")
        tmp_out.write_bytes(payload)
        tmp_out.replace(target_path)

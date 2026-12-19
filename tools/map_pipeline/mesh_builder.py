"""Builds 500m x 500m LOD0/LOD1/LOD2 .glb chunks for Godot 4."""

from __future__ import annotations

import math
from collections import Counter
from zlib import crc32
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
import trimesh
from shapely import constrained_delaunay_triangles
from shapely.geometry import LineString, MultiLineString, Point, Polygon, box
from shapely.geometry.polygon import orient

from config import CHUNK_SIZE_M, classify_district
from dem import TerrariumDEM, carve_roads_into_grid, smooth_polyline_elevations
from fetch_osm import BuildingFootprint, PolylineFeature, RoadWay
from projection import HKProjection
from profiles import deck_points
from pavement import add_pavement

ARCHETYPE_MATERIALS: dict[str, tuple[str, list[int], float, float]] = {
    "glass_tower": ("Mat_Building_GlassTower", [125, 160, 195, 255], 0.35, 0.25),
    "highrise": ("Mat_Building_Highrise", [185, 188, 195, 255], 0.10, 0.65),
    "podium": ("Mat_Building_Podium", [165, 155, 145, 255], 0.05, 0.78),
    "lowrise": ("Mat_Building_Lowrise", [205, 190, 170, 255], 0.02, 0.85),
}

TERRAIN_MAT = trimesh.visual.material.PBRMaterial(
    name="Mat_Terrain_Land",
    baseColorFactor=[88, 118, 76, 255],
    metallicFactor=0.0,
    roughnessFactor=0.92,
)
ROAD_MAT = trimesh.visual.material.PBRMaterial(
    name="Mat_Road_Asphalt",
    baseColorFactor=[48, 52, 58, 255],
    metallicFactor=0.0,
    roughnessFactor=0.72,
)
SIDEWALK_MAT = trimesh.visual.material.PBRMaterial(
    name="Mat_Sidewalk",
    baseColorFactor=[142, 142, 146, 255],
    metallicFactor=0.0,
    roughnessFactor=0.88,
)
TRAM_MAT = trimesh.visual.material.PBRMaterial(
    name="Mat_TramRails",
    baseColorFactor=[155, 165, 175, 255],
    metallicFactor=0.75,
    roughnessFactor=0.35,
)
SEAWALL_MAT = trimesh.visual.material.PBRMaterial(
    name="Mat_Seawall",
    baseColorFactor=[120, 118, 112, 255],
    metallicFactor=0.0,
    roughnessFactor=0.85,
)

BUILDING_MATS: dict[str, trimesh.visual.material.PBRMaterial] = {
    k: trimesh.visual.material.PBRMaterial(
        name=mat_name,
        baseColorFactor=rgba,
        metallicFactor=metal,
        roughnessFactor=rough,
    )
    for k, (mat_name, rgba, metal, rough) in ARCHETYPE_MATERIALS.items()
}


@dataclass
class PreparedRoad:
    road_class: str
    width_m: float
    is_arterial: bool
    is_bridge: bool
    pts_xyz: np.ndarray  # (N, 3) world coords


@dataclass
class PreparedPolyline:
    kind: str
    pts_xyz: np.ndarray  # (N, 3) world coords


class _MeshAccum:
    """Fast vertex/face/UV accumulator converted once per mesh node into trimesh.Trimesh."""

    def __init__(self) -> None:
        self.verts: list[np.ndarray] = []
        self.faces: list[np.ndarray] = []
        self.uvs: list[np.ndarray] = []
        self.v_offset: int = 0

    def add(self, verts: np.ndarray, faces: np.ndarray, uvs: np.ndarray) -> None:
        if len(verts) == 0 or len(faces) == 0:
            return
        self.verts.append(verts.astype(np.float32, copy=False))
        self.faces.append((faces + self.v_offset).astype(np.int32, copy=False))
        self.uvs.append(uvs.astype(np.float32, copy=False))
        self.v_offset += len(verts)

    def to_trimesh(self, material: trimesh.visual.material.PBRMaterial) -> trimesh.Trimesh | None:
        if self.v_offset == 0:
            return None
        v_all = np.vstack(self.verts)
        f_all = np.vstack(self.faces)
        uv_all = np.vstack(self.uvs)
        vis = trimesh.visual.TextureVisuals(uv=uv_all, material=material)
        return trimesh.Trimesh(vertices=v_all, faces=f_all, visual=vis, process=False)


def prepare_roads(roads: list[RoadWay], heights: dict[int, float]) -> list[PreparedRoad]:
    out: list[PreparedRoad] = []
    for r in roads:
        if r.is_tunnel or len(r.points_xz) < 2:
            continue
        pts_xyz = deck_points(r, heights)
        out.append(
            PreparedRoad(
                road_class=r.road_class,
                width_m=r.width_m,
                is_arterial=r.is_arterial,
                is_bridge=r.is_bridge,
                pts_xyz=pts_xyz,
            )
        )
    return out


def prepare_polylines(
    features: list[PolylineFeature],
    dem: TerrariumDEM,
    proj: HKProjection,
    y_offset: float = 0.22,
    clamp_water_edge: bool = False,
) -> list[PreparedPolyline]:
    out: list[PreparedPolyline] = []
    for feat in features:
        if len(feat.points_xz) < 2:
            continue
        if clamp_water_edge:
            ys = np.full((len(feat.points_xz),), 0.75, dtype=np.float32)
        else:
            ys = smooth_polyline_elevations(feat.points_xz, dem, proj, is_bridge=False) + y_offset
        pts_xyz = np.column_stack([feat.points_xz[:, 0], ys, feat.points_xz[:, 1]]).astype(np.float32)
        out.append(PreparedPolyline(kind=feat.kind, pts_xyz=pts_xyz))
    return out


def _build_terrain_mesh(
    cx: int,
    cz: int,
    grid_res: int,
    dem: TerrariumDEM,
    proj: HKProjection,
    carve_segments: list[tuple[np.ndarray, np.ndarray, float]],
) -> tuple[trimesh.Trimesh, float, float]:
    x0 = cx * CHUNK_SIZE_M
    z0 = cz * CHUNK_SIZE_M
    xs_local = np.linspace(0.0, CHUNK_SIZE_M, grid_res, dtype=np.float64)
    zs_local = np.linspace(0.0, CHUNK_SIZE_M, grid_res, dtype=np.float64)
    gx_local, gz_local = np.meshgrid(xs_local, zs_local)

    gx_world = gx_local + x0
    gz_world = gz_local + z0
    heights = dem.sample_local(gx_world.ravel(), gz_world.ravel(), proj).reshape(gx_world.shape)

    # Keep underwater ocean floor slightly below Y=0; keep land >= 0.45m when positive
    heights = np.where(heights > 0.0, np.maximum(heights, 0.45), np.maximum(heights, -4.0))

    if carve_segments:
        heights = carve_roads_into_grid(gx_world, gz_world, heights, carve_segments)

    verts = np.column_stack([gx_local.ravel(), heights.ravel(), gz_local.ravel()]).astype(np.float32)
    uvs = np.column_stack([gx_local.ravel() / 25.0, gz_local.ravel() / 25.0]).astype(np.float32)

    # +Y upward CCW winding: (p00, p11, p10) and (p00, p01, p11)
    r_idx = np.arange(grid_res - 1, dtype=np.int32)[:, None]
    c_idx = np.arange(grid_res - 1, dtype=np.int32)[None, :]
    p00 = (r_idx * grid_res + c_idx).ravel()
    p10 = p00 + 1
    p01 = p00 + grid_res
    p11 = p01 + 1

    f1 = np.column_stack([p00, p11, p10])
    f2 = np.column_stack([p00, p01, p11])
    faces = np.vstack([f1, f2]).astype(np.int32)

    vis = trimesh.visual.TextureVisuals(uv=uvs, material=TERRAIN_MAT)
    mesh = trimesh.Trimesh(vertices=verts, faces=faces, visual=vis, process=False)
    return mesh, float(np.min(heights)), float(np.max(heights))


def _terrain_lod(source: trimesh.Trimesh, stride: int) -> trimesh.Trimesh:
    """Thin only the interior. Keep the carved 65-sample rim and local relief."""
    from shapely import MultiPoint, delaunay_triangles, get_coordinates

    n = 65
    row, col = np.indices((n, n))
    rim = (row == 0) | (col == 0) | (row == n - 1) | (col == n - 1)
    grid = (row % stride == 0) & (col % stride == 0)
    # Retain sharp crests and cuts, not just points on the decimation lattice.
    h = source.vertices[:, 1].reshape(n, n)
    residual = np.abs(h[1:-1, 1:-1] - .25 * (
        h[2:, 1:-1] + h[:-2, 1:-1] + h[1:-1, 2:] + h[1:-1, :-2]))
    grid[1:-1, 1:-1] |= residual > (1.5 if stride == 2 else 3.0)
    ids = np.flatnonzero(grid | rim)
    lookup = np.full(n * n, -1, dtype=np.int32)
    lookup[ids] = np.arange(len(ids))
    # Triangulate integer (column, row), then reverse XZ winding for +Y.
    points = MultiPoint(np.column_stack((ids % n, ids // n)))
    xy = get_coordinates(delaunay_triangles(points)).astype(int).reshape(-1, 4, 2)[:, :3]
    faces = lookup[xy[:, :, 1] * n + xy[:, :, 0]][:, ::-1]
    visual = trimesh.visual.TextureVisuals(uv=source.visual.uv[ids], material=TERRAIN_MAT)
    result = trimesh.Trimesh(vertices=source.vertices[ids], faces=faces, visual=visual,
                             vertex_normals=source.vertex_normals[ids], process=False)
    if np.any(result.face_normals[:, 1] <= 0) or len(np.unique(faces)) != len(ids):
        raise ValueError('Invalid terrain triangulation')
    return result


def _append_ribbon(
    acc: _MeshAccum,
    pts_local_xyz: np.ndarray,
    half_width: float,
    lateral_offset: float = 0.0,
    y_bias: float = 0.0,
    uv_scale_v: float = 0.1,
    skirt_drop_m: float = 0.0,
) -> None:
    n = len(pts_local_xyz)
    if n < 2:
        return

    tangents = np.zeros((n, 2), dtype=np.float64)
    diffs = pts_local_xyz[1:, [0, 2]] - pts_local_xyz[:-1, [0, 2]]
    norms = np.hypot(diffs[:, 0], diffs[:, 1])
    valid = norms > 1e-5
    seg_dirs = np.zeros_like(diffs)
    seg_dirs[valid] = diffs[valid] / norms[valid, None]

    tangents[0] = seg_dirs[0]
    tangents[-1] = seg_dirs[-1]
    if n > 2:
        tangents[1:-1] = seg_dirs[:-1] + seg_dirs[1:]
        tn = np.hypot(tangents[1:-1, 0], tangents[1:-1, 1])
        ok = tn > 1e-5
        tangents[1:-1][ok] /= tn[ok, None]
        tangents[1:-1][~ok] = seg_dirs[:-1][~ok]

    # Skip completely degenerate lines
    if np.all(np.hypot(tangents[:, 0], tangents[:, 1]) < 1e-5):
        return

    # Right vector in XZ plane (+X East, -Z North): right = (-tz, tx)
    rights = np.column_stack([-tangents[:, 1], tangents[:, 0]])
    centers_xz = pts_local_xyz[:, [0, 2]] + rights * lateral_offset
    ys = pts_local_xyz[:, 1] + y_bias

    left_xz = centers_xz - rights * half_width
    right_xz = centers_xz + rights * half_width

    cum_dist = np.zeros((n,), dtype=np.float32)
    cum_dist[1:] = np.cumsum(norms).astype(np.float32)

    verts = np.empty((n * 2, 3), dtype=np.float32)
    verts[0::2, 0] = left_xz[:, 0]
    verts[0::2, 1] = ys
    verts[0::2, 2] = left_xz[:, 1]
    verts[1::2, 0] = right_xz[:, 0]
    verts[1::2, 1] = ys
    verts[1::2, 2] = right_xz[:, 1]

    uvs = np.empty((n * 2, 2), dtype=np.float32)
    uvs[0::2, 0] = 0.0
    uvs[0::2, 1] = cum_dist * uv_scale_v
    uvs[1::2, 0] = 1.0
    uvs[1::2, 1] = cum_dist * uv_scale_v

    idx = np.arange(n - 1, dtype=np.int32)
    l0 = idx * 2
    r0 = l0 + 1
    l1 = l0 + 2
    r1 = l0 + 3
    faces = np.vstack([np.column_stack([l0, r0, r1]), np.column_stack([l0, r1, l1])])
    acc.add(verts, faces, uvs)

    # Downward curb/embankment skirts so sloped roads & sidewalks never float like paper strips
    if skirt_drop_m > 0.01:
        y_bot = ys - skirt_drop_m
        # Left skirt facing -rights
        l_verts = np.empty((n * 2, 3), dtype=np.float32)
        l_verts[0::2, 0] = left_xz[:, 0]
        l_verts[0::2, 1] = ys
        l_verts[0::2, 2] = left_xz[:, 1]
        l_verts[1::2, 0] = left_xz[:, 0]
        l_verts[1::2, 1] = y_bot
        l_verts[1::2, 2] = left_xz[:, 1]
        l_uvs = np.empty((n * 2, 2), dtype=np.float32)
        l_uvs[0::2, 0] = 0.01
        l_uvs[0::2, 1] = cum_dist * uv_scale_v
        l_uvs[1::2, 0] = 0.01
        l_uvs[1::2, 1] = cum_dist * uv_scale_v
        lt0 = idx * 2
        lb0 = lt0 + 1
        lt1 = lt0 + 2
        lb1 = lt0 + 3
        l_faces = np.vstack([np.column_stack([lt0, lt1, lb1]), np.column_stack([lt0, lb1, lb0])])
        acc.add(l_verts, l_faces, l_uvs)

        # Right skirt facing +rights
        r_verts = np.empty((n * 2, 3), dtype=np.float32)
        r_verts[0::2, 0] = right_xz[:, 0]
        r_verts[0::2, 1] = ys
        r_verts[0::2, 2] = right_xz[:, 1]
        r_verts[1::2, 0] = right_xz[:, 0]
        r_verts[1::2, 1] = y_bot
        r_verts[1::2, 2] = right_xz[:, 1]
        r_uvs = np.empty((n * 2, 2), dtype=np.float32)
        r_uvs[0::2, 0] = 0.99
        r_uvs[0::2, 1] = cum_dist * uv_scale_v
        r_uvs[1::2, 0] = 0.99
        r_uvs[1::2, 1] = cum_dist * uv_scale_v
        rt0 = idx * 2
        rb0 = rt0 + 1
        rt1 = rt0 + 2
        rb1 = rt0 + 3
        r_faces = np.vstack([np.column_stack([rt0, rb0, rb1]), np.column_stack([rt0, rb1, rt1])])
        acc.add(r_verts, r_faces, r_uvs)


def _clip_polyline_to_chunk(
    pts_world_xyz: np.ndarray,
    cx: int,
    cz: int,
    margin_m: float = 12.0,
) -> list[np.ndarray]:
    """Clip a 3D world polyline to chunk bounds + margin, interpolating Y at clip boundaries."""
    x0 = cx * CHUNK_SIZE_M
    z0 = cz * CHUNK_SIZE_M
    # Shapely operates in (x, y_north = -z)
    yn_min = -(z0 + CHUNK_SIZE_M + margin_m)
    yn_max = -(z0 - margin_m)
    chunk_box = box(x0 - margin_m, yn_min, x0 + CHUNK_SIZE_M + margin_m, yn_max)

    ls_2d = LineString([(float(p[0]), float(-p[2])) for p in pts_world_xyz])
    if not ls_2d.intersects(chunk_box):
        return []
    clipped = ls_2d.intersection(chunk_box)
    if clipped.is_empty:
        return []

    lines: list[LineString] = []
    if isinstance(clipped, LineString):
        lines = [clipped]
    elif isinstance(clipped, MultiLineString):
        lines = list(clipped.geoms)
    else:
        for g in getattr(clipped, "geoms", []):
            if isinstance(g, LineString):
                lines.append(g)

    if not lines:
        return []

    # Build cumulative 2D distance along original polyline to interpolate Y cleanly
    orig_2d = np.column_stack([pts_world_xyz[:, 0], -pts_world_xyz[:, 2]])
    seg_d = np.hypot(np.diff(orig_2d[:, 0]), np.diff(orig_2d[:, 1]))
    cum_d = np.concatenate([[0.0], np.cumsum(seg_d)])
    orig_y = pts_world_xyz[:, 1]

    out_segments: list[np.ndarray] = []
    for line in lines:
        coords = list(line.coords)
        if len(coords) < 2:
            continue
        local_pts = np.empty((len(coords), 3), dtype=np.float32)
        for i, (px, pyn) in enumerate(coords):
            d_proj = ls_2d.project(LineString([(px, pyn), (px, pyn)]).centroid)
            y_interp = float(np.interp(d_proj, cum_d, orig_y))
            local_pts[i, 0] = float(px - x0)
            local_pts[i, 1] = y_interp
            local_pts[i, 2] = float(-pyn - z0)
        out_segments.append(local_pts)
    return out_segments


def _append_extruded_building(
    acc: _MeshAccum,
    poly_ynorth: Polygon,
    base_y: float,
    top_y: float,
    chunk_x0: float,
    chunk_z0: float,
    cap: bool = True,
) -> None:
    poly = orient(poly_ynorth, sign=1.0)
    height = max(2.5, top_y - base_y)

    # 1. Walls: exterior CCW + interior holes CW
    rings = [list(poly.exterior.coords)] + [list(r.coords) for r in poly.interiors]
    wall_verts: list[list[float]] = []
    wall_faces: list[list[int]] = []
    wall_uvs: list[list[float]] = []

    for ring in rings:
        if len(ring) < 4:
            continue
        perim = 0.0
        for p0, p1 in zip(ring[:-1], ring[1:]):
            x0_l = float(p0[0] - chunk_x0)
            z0_l = float(-p0[1] - chunk_z0)
            x1_l = float(p1[0] - chunk_x0)
            z1_l = float(-p1[1] - chunk_z0)
            seg_len = math.hypot(x1_l - x0_l, z1_l - z0_l)
            if seg_len < 0.05:
                continue

            idx = len(wall_verts)
            wall_verts.extend(
                [
                    [x0_l, base_y, z0_l],
                    [x1_l, base_y, z1_l],
                    [x1_l, top_y, z1_l],
                    [x0_l, top_y, z0_l],
                ]
            )
            u0 = perim / 4.0
            u1 = (perim + seg_len) / 4.0
            v_top = height / 3.5
            wall_uvs.extend([[u0, 0.0], [u1, 0.0], [u1, v_top], [u0, v_top]])
            wall_faces.extend([[idx, idx + 1, idx + 2], [idx, idx + 2, idx + 3]])
            perim += seg_len

    if wall_verts:
        acc.add(
            np.asarray(wall_verts, dtype=np.float32),
            np.asarray(wall_faces, dtype=np.int32),
            np.asarray(wall_uvs, dtype=np.float32),
        )

    if cap:
        _cap(acc, poly, top_y, chunk_x0, chunk_z0)


def _cap(acc: _MeshAccum, poly: Polygon, top_y: float, chunk_x0: float, chunk_z0: float,
         downward: bool = False) -> None:
    # Constrained triangulation preserves interior courtyards.
    try:
        tri_coll = constrained_delaunay_triangles(poly)
    except Exception:
        return

    roof_verts: list[list[float]] = []
    roof_faces: list[list[int]] = []
    roof_uvs: list[list[float]] = []
    for tri in getattr(tri_coll, "geoms", []):
        if not isinstance(tri, Polygon):
            continue
        coords = list(tri.exterior.coords)
        if len(coords) < 4:
            continue
        a, b, c = coords[0], coords[1], coords[2]
        cross = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(cross) < 1e-6:
            continue
        if (cross < 0.0) != downward:
            b, c = c, b

        idx = len(roof_verts)
        for pt in (a, b, c):
            lx = float(pt[0] - chunk_x0)
            lz = float(-pt[1] - chunk_z0)
            roof_verts.append([lx, top_y, lz])
            roof_uvs.append([lx / 10.0, lz / 10.0])
        roof_faces.append([idx, idx + 1, idx + 2])

    if roof_verts:
        acc.add(
            np.asarray(roof_verts, dtype=np.float32),
            np.asarray(roof_faces, dtype=np.int32),
            np.asarray(roof_uvs, dtype=np.float32),
        )


# Share three detail batches per chunk. Keep hardware off the window shaders.
DETAIL_MATS = {
    name: trimesh.visual.material.PBRMaterial(name='Mat_' + name, baseColorFactor=color,
                                              metallicFactor=metal, roughnessFactor=.62)
    for name, color, metal in (
        ('Arcade', [181, 176, 163, 255], .06),
        ('Plant', [91, 109, 116, 255], .42),
        ('Markings', [255, 215, 93, 255], .08),
    )
}


def _inset(poly: Polygon, depth: float) -> Polygon | None:
    # Don't connect disjoint wings across an alley or bridge a courtyard.
    inner = poly.buffer(-depth, join_style='mitre', mitre_limit=2)
    if not isinstance(inner, Polygon) or inner.area < max(9, poly.area * .29):
        return None
    return inner if poly.covers(inner) else None


def _architecture(b: BuildingFootprint, poly: Polygon, facades: dict[str, _MeshAccum],
                  details: dict[str, _MeshAccum], x0: float, z0: float, stats: Counter) -> None:
    """Keep all additions inside the survey envelope, including the plant room."""
    seed = crc32(b.building_id.encode())
    h = b.height_m
    street = b.top_y - h  # base_y includes the foundation below the DEM
    wall = facades[b.archetype]
    plant, stone = details['Plant'], details['Arcade']

    def volume(batch, shape, bottom, top, cap=True):
        _append_extruded_building(batch, shape, bottom, top, x0, z0, cap)

    bottom = b.base_y
    if h >= 12 and poly.area >= 145:
        shop = _inset(poly, 1.8 + .25 * (seed % 4))
        if shop is not None:
            bottom = street + 4.2
            volume(facades['podium'], shop, b.base_y, bottom, False)
            _cap(stone, poly, bottom, x0, z0, downward=True)
            # Colonnade along the longest frontage, set back from the lot line.
            ring = list(orient(poly, sign=1).exterior.coords)
            a, c = max(zip(ring, ring[1:]), key=lambda edge: math.dist(*edge))
            length = math.dist(a, c)
            dx, dn = (c[0] - a[0]) / length, (c[1] - a[1]) / length
            bays = min(8, max(1, int(length / 5.5)))
            for i in range(bays + 1):
                t = (i + .5) * length / (bays + 1)
                x, n = a[0] + dx*t - dn*.65, a[1] + dn*t + dx*.65
                pier = box(x-.25, n-.25, x+.25, n+.25)
                if poly.covers(pier) and shop.disjoint(pier):
                    volume(stone, pier, b.base_y, bottom, False)
                    stats['piers'] += 1
            stats['arcades'] += 1

    roof = poly
    if h >= 22 and poly.area > 75:
        depth = min(3.6, math.sqrt(poly.area) * (.055 + .012 * (seed % 5)))
        shaft = _inset(poly, depth)
        if shaft is not None:
            level = street + min(h * .38, 10 + 3.4 * (seed % 4))
            volume(facades['podium'], poly, bottom, level)
            bottom, roof = level, shaft
            stats['setbacks'] += 1
            if h >= 56:
                crown = _inset(shaft, depth * .68)
                if crown is not None:
                    level = street + h * (.69 + .04 * ((seed >> 5) % 5))
                    volume(wall, shaft, bottom, level)
                    bottom, roof = level, crown
                    stats['crowns'] += 1

    center = roof.centroid
    if not roof.contains(center):
        center = roof.representative_point()
    radius = center.distance(roof.boundary)
    if h < 6 or radius < 1.55:
        volume(wall, roof, bottom, b.top_y)
        return
    x, n = center.x, center.y
    if radius >= 10 and h > 70 and seed % 4 == 0:
        y = b.top_y - .05
        volume(wall, roof, bottom, y - .65)
        volume(plant, center.buffer(9.5, quad_segs=6), y - .65, y)
        paint = details['Markings']
        ring = center.buffer(8.5, quad_segs=6).difference(center.buffer(7.9, quad_segs=6))
        _cap(paint, ring, b.top_y, x0, z0)
        for rect in (box(x-3,n-4,x-1.8,n+4), box(x+1.8,n-4,x+3,n+4), box(x-1.8,n-.6,x+1.8,n+.6)):
            _cap(paint, rect, b.top_y, x0, z0)
        stats['helipads'] += 1
        return

    # Off-centre lift room and paired fan stacks on a shared mechanical terrace.
    size = min(radius * .92, 8)
    deck = b.top_y - min(h * .14, 2.7 + .55 * (seed % 5))
    volume(wall, roof, bottom, deck)
    room = box(x-size*.72, n-size*.5, x+size*.12, n+size*.5)
    volume(plant, room, deck, b.top_y)
    stats['penthouses'] += 1
    if size >= 3.7 and h >= 18:
        for side in (-1, 1):
            fan = Point(x+size*.52, n+side*size*.29)
            rim = deck + (b.top_y - deck) * .64
            volume(plant, fan.buffer(size*.21, quad_segs=2), deck, rim)
            volume(stone, fan.buffer(size*.17, quad_segs=2), rim, rim+.32)
            stats['cooling_towers'] += 1


def build_all_chunks(
    bbox: tuple[float, float, float, float],
    dem: TerrariumDEM,
    proj: HKProjection,
    roads: list[PreparedRoad],
    trams: list[PreparedPolyline],
    coastlines: list[PreparedPolyline],
    buildings: list[BuildingFootprint],
    chunks_dir: Path,
    models: dict[str, list[trimesh.Trimesh]] | None = None,
) -> list[dict[str, Any]]:
    """Generate chunk_X_Z_lod{0,1,2}.glb files and return manifest chunk entries."""
    models = models or {}
    stats = Counter()
    chunks_dir.mkdir(parents=True, exist_ok=True)
    s, w, n, e = bbox
    x_min, z_max = proj.wgs84_to_local(s, w)
    x_max, z_min = proj.wgs84_to_local(n, e)

    cx_min = math.floor(min(x_min, x_max) / CHUNK_SIZE_M)
    cx_max = math.floor(max(x_min, x_max) / CHUNK_SIZE_M)
    cz_min = math.floor(min(z_min, z_max) / CHUNK_SIZE_M)
    cz_max = math.floor(max(z_min, z_max) / CHUNK_SIZE_M)

    # Spatial bucketing by chunk (cx, cz)
    roads_by_chunk: dict[tuple[int, int], list[PreparedRoad]] = {}
    for rd in roads:
        r_xmin = float(np.min(rd.pts_xyz[:, 0])) - 35
        r_xmax = float(np.max(rd.pts_xyz[:, 0])) + 35
        r_zmin = float(np.min(rd.pts_xyz[:, 2])) - 35
        r_zmax = float(np.max(rd.pts_xyz[:, 2])) + 35
        for cx in range(math.floor(r_xmin / CHUNK_SIZE_M), math.floor(r_xmax / CHUNK_SIZE_M) + 1):
            for cz in range(math.floor(r_zmin / CHUNK_SIZE_M), math.floor(r_zmax / CHUNK_SIZE_M) + 1):
                if cx_min <= cx <= cx_max and cz_min <= cz <= cz_max:
                    roads_by_chunk.setdefault((cx, cz), []).append(rd)

    trams_by_chunk: dict[tuple[int, int], list[PreparedPolyline]] = {}
    for tr in trams:
        for cx in range(
            math.floor(float(np.min(tr.pts_xyz[:, 0])) / CHUNK_SIZE_M),
            math.floor(float(np.max(tr.pts_xyz[:, 0])) / CHUNK_SIZE_M) + 1,
        ):
            for cz in range(
                math.floor(float(np.min(tr.pts_xyz[:, 2])) / CHUNK_SIZE_M),
                math.floor(float(np.max(tr.pts_xyz[:, 2])) / CHUNK_SIZE_M) + 1,
            ):
                if cx_min <= cx <= cx_max and cz_min <= cz <= cz_max:
                    trams_by_chunk.setdefault((cx, cz), []).append(tr)

    coast_by_chunk: dict[tuple[int, int], list[PreparedPolyline]] = {}
    for co in coastlines:
        for cx in range(
            math.floor(float(np.min(co.pts_xyz[:, 0])) / CHUNK_SIZE_M),
            math.floor(float(np.max(co.pts_xyz[:, 0])) / CHUNK_SIZE_M) + 1,
        ):
            for cz in range(
                math.floor(float(np.min(co.pts_xyz[:, 2])) / CHUNK_SIZE_M),
                math.floor(float(np.max(co.pts_xyz[:, 2])) / CHUNK_SIZE_M) + 1,
            ):
                if cx_min <= cx <= cx_max and cz_min <= cz <= cz_max:
                    coast_by_chunk.setdefault((cx, cz), []).append(co)

    buildings_by_chunk: dict[tuple[int, int], list[BuildingFootprint]] = {}
    for b in buildings:
        cent = b.polygon_xz.centroid
        bcx, bcz = proj.chunk_index(cent.x, -cent.y, CHUNK_SIZE_M)
        if cx_min <= bcx <= cx_max and cz_min <= bcz <= cz_max:
            buildings_by_chunk.setdefault((bcx, bcz), []).append(b)

    manifest_chunks: list[dict[str, Any]] = []
    # Compute gradients across chunk boundaries, including the ocean fringe.
    # Without NORMAL, the renderer cannot select the right triplanar projection.
    terrain = {}
    heights = np.empty(((cz_max - cz_min + 1) * 64 + 1, (cx_max - cx_min + 1) * 64 + 1))
    def patch(cx, cz):
        x, z = (cx - cx_min) * 64, (cz - cz_min) * 64
        return np.s_[z:z + 65, x:x + 65]

    for cx in range(cx_min, cx_max + 1):
        for cz in range(cz_min, cz_max + 1):
            c_roads = roads_by_chunk.get((cx, cz), [])
            # Build road segments for terrain carving inside this chunk
            carve_segs: list[tuple[np.ndarray, np.ndarray, float]] = []
            for rd in c_roads:
                if rd.is_bridge:
                    continue
                hw = rd.width_m * 0.5
                for i in range(len(rd.pts_xyz) - 1):
                    carve_segs.append((rd.pts_xyz[i], rd.pts_xyz[i + 1], hw))

            terrain[cx, cz] = _build_terrain_mesh(cx, cz, 65, dem, proj, carve_segs)
            heights[patch(cx, cz)] = terrain[cx, cz][0].vertices[:, 1].reshape(65, 65)

    dz, dx = np.gradient(heights, CHUNK_SIZE_M / 64)
    terrain_normals = np.stack((-dx, np.ones_like(dx), -dz), axis=-1)
    terrain_normals /= np.linalg.norm(terrain_normals, axis=-1, keepdims=True)
    for cx in range(cx_min, cx_max + 1):
        for cz in range(cz_min, cz_max + 1):
            c_roads = roads_by_chunk.get((cx, cz), [])
            c_trams = trams_by_chunk.get((cx, cz), [])
            c_coast = coast_by_chunk.get((cx, cz), [])
            c_blds = buildings_by_chunk.get((cx, cz), [])
            terrain_lod0, t_min_y, t_max_y = terrain.pop((cx, cz))
            terrain_lod0.vertex_normals = terrain_normals[patch(cx, cz)].reshape(-1, 3)

            # Skip pure ocean-only cells
            if t_max_y <= 0.25 and not c_roads and not c_blds and not c_coast:
                continue

            x0 = cx * CHUNK_SIZE_M
            z0 = cz * CHUNK_SIZE_M
            max_bld_y = max((b.top_y for b in c_blds), default=t_max_y)
            bounds_max_y = max(t_max_y, max_bld_y, 5.0)
            bounds_min_y = min(t_min_y, -4.0)
            for b in c_blds:
                for part in models.get(b.building_id, []):
                    bounds_min_y = min(bounds_min_y, float(part.bounds[0, 1]))
                    bounds_max_y = max(bounds_max_y, float(part.bounds[1, 1]))

            lods_map: dict[str, str] = {}
            for lod in (0, 1, 2):
                scene = trimesh.Scene()
                if lod == 0:
                    scene.add_geometry(terrain_lod0, node_name="Terrain", geom_name="Terrain")
                elif lod == 1:
                    t_lod1 = _terrain_lod(terrain_lod0, 2)
                    scene.add_geometry(t_lod1, node_name="Terrain", geom_name="Terrain")
                else:
                    t_lod2 = _terrain_lod(terrain_lod0, 4)
                    scene.add_geometry(t_lod2, node_name="Terrain", geom_name="Terrain")

                # Roads + Sidewalks
                if lod in (0, 1) and c_roads:
                    road_acc = _MeshAccum()
                    sidewalk_acc = _MeshAccum()
                    add_pavement(c_roads, cx, cz, road_acc, sidewalk_acc, lod)
                    rmesh = road_acc.to_trimesh(ROAD_MAT)
                    if rmesh is not None:
                        scene.add_geometry(rmesh, node_name="Roads", geom_name="Roads")
                    if lod == 0:
                        smesh = sidewalk_acc.to_trimesh(SIDEWALK_MAT)
                        if smesh is not None:
                            scene.add_geometry(smesh, node_name="Sidewalks", geom_name="Sidewalks")

                # Tram rails + Seawalls (LOD0)
                if lod == 0 and c_trams:
                    tram_acc = _MeshAccum()
                    for tr in c_trams:
                        for seg in _clip_polyline_to_chunk(tr.pts_xyz, cx, cz, margin_m=4.0):
                            _append_ribbon(tram_acc, seg, half_width=0.14, lateral_offset=-0.53, y_bias=0.0)
                            _append_ribbon(tram_acc, seg, half_width=0.14, lateral_offset=0.53, y_bias=0.0)
                    tmesh = tram_acc.to_trimesh(TRAM_MAT)
                    if tmesh is not None:
                        scene.add_geometry(tmesh, node_name="TramRails", geom_name="TramRails")

                if lod == 0 and c_coast:
                    coast_acc = _MeshAccum()
                    for co in c_coast:
                        hw_c = 2.5 if co.kind == "pier" else 1.2
                        for seg in _clip_polyline_to_chunk(co.pts_xyz, cx, cz, margin_m=6.0):
                            _append_ribbon(coast_acc, seg, half_width=hw_c, y_bias=0.0)
                    cmesh = coast_acc.to_trimesh(SEAWALL_MAT)
                    if cmesh is not None:
                        scene.add_geometry(cmesh, node_name="Coastline", geom_name="Coastline")

                # Buildings grouped by archetype
                if c_blds:
                    bld_accums = {k: _MeshAccum() for k in ARCHETYPE_MATERIALS}
                    details = {k: _MeshAccum() for k in DETAIL_MATS}
                    for i, b in enumerate(c_blds):
                        if lod == 0 and b.building_id in models:
                            for j, mesh in enumerate(models[b.building_id]):
                                name = f'Buildings_Open3DHK_{i}_{j}'
                                local = mesh.copy().apply_translation([-x0, 0, -z0])
                                scene.add_geometry(local, node_name=name, geom_name=name)
                            stats['official'] += 1
                            continue
                        area = b.polygon_xz.area
                        if lod == 1 and area < 25.0:
                            continue
                        if lod == 2 and (b.height_m < 25.0 and area < 400.0):
                            continue
                        tol = 0.35 if lod == 0 else (1.2 if lod == 1 else 2.5)
                        poly_s = b.polygon_xz.simplify(tol, preserve_topology=True)
                        if poly_s.is_empty or not isinstance(poly_s, Polygon) or poly_s.area < 6.0:
                            poly_s = b.polygon_xz
                        if lod == 0:
                            _architecture(b, poly_s, bld_accums, details, x0, z0, stats)
                            stats['procedural'] += 1
                        else:
                            _append_extruded_building(bld_accums[b.archetype], poly_s, b.base_y, b.top_y, x0, z0)

                    for key, acc in details.items():
                        detail = acc.to_trimesh(DETAIL_MATS[key])
                        if detail is not None:
                            name = 'Buildings_' + key
                            scene.add_geometry(detail, node_name=name, geom_name=name)

                    node_names = {
                        "glass_tower": "Buildings_GlassTower",
                        "highrise": "Buildings_Highrise",
                        "podium": "Buildings_Podium",
                        "lowrise": "Buildings_Lowrise",
                    }
                    for arch, acc in bld_accums.items():
                        bmesh = acc.to_trimesh(BUILDING_MATS[arch])
                        if bmesh is not None:
                            nname = node_names[arch]
                            scene.add_geometry(bmesh, node_name=nname, geom_name=nname)

                # trimesh omits normals unless computed before export. Buildings have
                # split wall/roof vertices, so the roof mask gets a sharp +Y boundary.
                for name, geometry in scene.geometry.items():
                    if name.startswith("Buildings_"):
                        # Accumulate with NumPy instead of requiring SciPy on Blender/Python 3.15.
                        if 'vertex_normals' not in geometry._cache.cache:
                            normals = np.zeros_like(geometry.vertices)
                            for corner in geometry.faces.T:
                                np.add.at(normals, corner, geometry.face_normals)
                            geometry.vertex_normals = trimesh.util.unitize(normals)
                        normals = geometry.vertex_normals
                        if not np.isfinite(normals).all() or np.any(np.linalg.norm(normals, axis=1) < .9):
                            raise ValueError(f"Invalid building normals: {cx},{cz} LOD{lod} {name}")
                fname = f"chunk_{cx}_{cz}_lod{lod}.glb"
                out_glb = chunks_dir / fname
                out_glb.write_bytes(scene.export(file_type="glb"))
                lods_map[str(lod)] = f"res://world/chunks/{fname}"

            center_lat, center_lon = proj.local_to_wgs84(x0 + CHUNK_SIZE_M * 0.5, z0 + CHUNK_SIZE_M * 0.5)
            manifest_chunks.append(
                {
                    "id": f"chunk_{cx}_{cz}",
                    "cx": cx,
                    "cz": cz,
                    "mesh_origin": [round(x0, 2), 0.0, round(z0, 2)],
                    "bounds_min": [round(x0, 2), round(bounds_min_y, 2), round(z0, 2)],
                    "bounds_max": [round(x0 + CHUNK_SIZE_M, 2), round(bounds_max_y, 2), round(z0 + CHUNK_SIZE_M, 2)],
                    "district": classify_district(center_lat, center_lon),
                    "lods": lods_map,
                }
            )

    print("LOD0 architecture:", dict(stats))
    return manifest_chunks

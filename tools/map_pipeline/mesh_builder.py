"""Builds 500m x 500m LOD0/LOD1/LOD2 .glb chunks for Godot 4."""

from __future__ import annotations

import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
import trimesh
from shapely import constrained_delaunay_triangles
from shapely.geometry import LineString, MultiLineString, Polygon, box
from shapely.geometry.polygon import orient

from config import CHUNK_SIZE_M, classify_district
from dem import TerrariumDEM, carve_roads_into_grid, smooth_polyline_elevations
from fetch_osm import BuildingFootprint, PolylineFeature, RoadWay
from projection import HKProjection

ARCHETYPE_MATERIALS: dict[str, tuple[str, list[int], float, float]] = {
    "glass_tower": ("Mat_Building_GlassTower", [125, 160, 195, 255], 0.35, 0.25),
    "highrise": ("Mat_Building_Highrise", [185, 188, 195, 255], 0.10, 0.65),
    "podium": ("Mat_Building_Podium", [165, 155, 145, 255], 0.05, 0.78),
    "lowrise": ("Mat_Building_Lowrise", [205, 190, 170, 255], 0.02, 0.85),
}

ROAD_Y_BIAS: dict[str, float] = {
    "motorway": 0.11,
    "trunk": 0.10,
    "primary": 0.09,
    "secondary": 0.08,
    "tertiary": 0.07,
    "residential": 0.06,
    "service": 0.055,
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


def prepare_roads(roads: list[RoadWay], dem: TerrariumDEM, proj: HKProjection) -> list[PreparedRoad]:
    out: list[PreparedRoad] = []
    for r in roads:
        if r.is_tunnel or len(r.points_xz) < 2:
            continue
        ys = smooth_polyline_elevations(r.points_xz, dem, proj, is_bridge=r.is_bridge)
        pts_xyz = np.column_stack([r.points_xz[:, 0], ys + 0.16, r.points_xz[:, 1]]).astype(np.float32)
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


def _trim_polyline_ends(pts: np.ndarray, trim_m: float = 5.0) -> np.ndarray | None:
    """Trim trim_m from both start and end tips of a 3D polyline so sidewalks stop short of junctions."""
    if len(pts) < 2:
        return None
    segs = np.hypot(np.diff(pts[:, 0]), np.diff(pts[:, 2]))
    cum = np.concatenate([[0.0], np.cumsum(segs)])
    total = float(cum[-1])
    if total <= 2.0 * trim_m + 1.5:
        return None
    s_start = trim_m
    s_end = total - trim_m

    def _interp_at(dist_val: float) -> np.ndarray:
        return np.array(
            [
                float(np.interp(dist_val, cum, pts[:, 0])),
                float(np.interp(dist_val, cum, pts[:, 1])),
                float(np.interp(dist_val, cum, pts[:, 2])),
            ],
            dtype=np.float32,
        )

    keep_mask = (cum > s_start) & (cum < s_end)
    mid_pts = pts[keep_mask]
    start_pt = _interp_at(s_start)[None, :]
    end_pt = _interp_at(s_end)[None, :]
    if len(mid_pts) > 0:
        return np.vstack([start_pt, mid_pts, end_pt]).astype(np.float32)
    return np.vstack([start_pt, end_pt]).astype(np.float32)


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

    # 2. Roof cap via Shapely constrained Delaunay triangulation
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
        if cross < 0.0:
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


def build_all_chunks(
    bbox: tuple[float, float, float, float],
    dem: TerrariumDEM,
    proj: HKProjection,
    roads: list[PreparedRoad],
    trams: list[PreparedPolyline],
    coastlines: list[PreparedPolyline],
    buildings: list[BuildingFootprint],
    chunks_dir: Path,
) -> list[dict[str, Any]]:
    """Generate chunk_X_Z_lod{0,1,2}.glb files and return manifest chunk entries."""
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
        r_xmin = float(np.min(rd.pts_xyz[:, 0])) - rd.width_m
        r_xmax = float(np.max(rd.pts_xyz[:, 0])) + rd.width_m
        r_zmin = float(np.min(rd.pts_xyz[:, 2])) - rd.width_m
        r_zmax = float(np.max(rd.pts_xyz[:, 2])) + rd.width_m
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

    for cx in range(cx_min, cx_max + 1):
        for cz in range(cz_min, cz_max + 1):
            c_roads = roads_by_chunk.get((cx, cz), [])
            c_trams = trams_by_chunk.get((cx, cz), [])
            c_coast = coast_by_chunk.get((cx, cz), [])
            c_blds = buildings_by_chunk.get((cx, cz), [])

            # Build road segments for terrain carving inside this chunk
            carve_segs: list[tuple[np.ndarray, np.ndarray, float]] = []
            for rd in c_roads:
                if rd.is_bridge:
                    continue
                hw = rd.width_m * 0.5
                for i in range(len(rd.pts_xyz) - 1):
                    carve_segs.append((rd.pts_xyz[i], rd.pts_xyz[i + 1], hw))

            terrain_lod0, t_min_y, t_max_y = _build_terrain_mesh(cx, cz, 65, dem, proj, carve_segs)

            # Skip pure ocean-only cells
            if t_max_y <= 0.25 and not c_roads and not c_blds and not c_coast:
                continue

            x0 = cx * CHUNK_SIZE_M
            z0 = cz * CHUNK_SIZE_M
            max_bld_y = max((b.top_y for b in c_blds), default=t_max_y)
            bounds_max_y = max(t_max_y, max_bld_y, 5.0)
            bounds_min_y = min(t_min_y, -4.0)

            lods_map: dict[str, str] = {}
            for lod in (0, 1, 2):
                scene = trimesh.Scene()
                if lod == 0:
                    scene.add_geometry(terrain_lod0, node_name="Terrain", geom_name="Terrain")
                elif lod == 1:
                    t_lod1, _, _ = _build_terrain_mesh(cx, cz, 17, dem, proj, carve_segs)
                    scene.add_geometry(t_lod1, node_name="Terrain", geom_name="Terrain")
                else:
                    t_lod2, _, _ = _build_terrain_mesh(cx, cz, 7, dem, proj, [])
                    scene.add_geometry(t_lod2, node_name="Terrain", geom_name="Terrain")

                # Roads + Sidewalks
                if lod in (0, 1) and c_roads:
                    road_acc = _MeshAccum()
                    sidewalk_acc = _MeshAccum()
                    for rd in c_roads:
                        if lod == 1 and not rd.is_arterial:
                            continue
                        clipped_segs = _clip_polyline_to_chunk(rd.pts_xyz, cx, cz, margin_m=8.0)
                        hw = rd.width_m * 0.5
                        road_bias = ROAD_Y_BIAS.get(rd.road_class, 0.06)
                        for seg in clipped_segs:
                            _append_ribbon(road_acc, seg, half_width=hw, y_bias=road_bias, skirt_drop_m=1.5)
                            if (
                                lod == 0
                                and not rd.is_bridge
                                and rd.road_class in {"primary", "secondary", "tertiary", "residential"}
                            ):
                                trimmed = _trim_polyline_ends(seg, trim_m=5.0)
                                if trimmed is not None:
                                    _append_ribbon(
                                        sidewalk_acc,
                                        trimmed,
                                        half_width=1.0,
                                        lateral_offset=-(hw + 1.0),
                                        y_bias=0.01,
                                        skirt_drop_m=1.5,
                                    )
                                    _append_ribbon(
                                        sidewalk_acc,
                                        trimmed,
                                        half_width=1.0,
                                        lateral_offset=(hw + 1.0),
                                        y_bias=0.01,
                                        skirt_drop_m=1.5,
                                    )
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
                            _append_ribbon(tram_acc, seg, half_width=0.14, lateral_offset=-0.53, y_bias=0.08)
                            _append_ribbon(tram_acc, seg, half_width=0.14, lateral_offset=0.53, y_bias=0.08)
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
                    for b in c_blds:
                        area = b.polygon_xz.area
                        if lod == 1 and area < 25.0:
                            continue
                        if lod == 2 and (b.height_m < 25.0 and area < 400.0):
                            continue
                        tol = 0.35 if lod == 0 else (1.2 if lod == 1 else 2.5)
                        poly_s = b.polygon_xz.simplify(tol, preserve_topology=True)
                        if poly_s.is_empty or not isinstance(poly_s, Polygon) or poly_s.area < 6.0:
                            poly_s = b.polygon_xz
                        _append_extruded_building(bld_accums[b.archetype], poly_s, b.base_y, b.top_y, x0, z0)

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

    return manifest_chunks

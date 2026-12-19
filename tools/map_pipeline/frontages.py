"""Bake road-facing anchors from the actual extruded wall quads, not curb guesses."""
import base64
import json
from pathlib import Path

import numpy as np
import shapely as sh
import trimesh

from config import CHUNK_SIZE_M


def bake_supports(world: Path, graph: dict) -> None:
    ground = {}
    walls = []
    for path in sorted((world / 'chunks').glob('chunk_*_lod0.glb')):
        _, x, z, _ = path.stem.split('_')
        offset = np.array([int(x), 0, int(z)]) * CHUNK_SIZE_M
        scene = trimesh.load(path, process=False)
        # Signed decimetres, row-major. The runtime samples the same triangle diagonal.
        heights = scene.geometry['Terrain'].vertices[:, 1]
        ground[f'{x},{z}'] = base64.b64encode(np.rint(heights * 10).astype('<i2')).decode()
        if not (-1500 <= offset[0] <= 3500 and -1000 <= offset[2] <= 1000):
            continue
        for name, mesh in scene.geometry.items():
            if name not in ('Buildings_Podium', 'Buildings_Lowrise', 'Buildings_Highrise', 'Buildings_GlassTower'):
                continue
            # _append_extruded_building: lower-left, lower-right, upper-right.
            f = mesh.triangles + offset
            walls.append(f[(f[:, 0, 1] == f[:, 1, 1]) & (f[:, 2, 1] > f[:, 1, 1])])

    mounts = _road_frontages(np.concatenate(walls), graph) if walls else []
    (world / 'street_supports.json').write_text(json.dumps(
        {'ground': ground, 'mounts': mounts}, separators=(',', ':')) + '\n')


def _road_frontages(walls, graph):
    lines = sh.linestrings(walls[:, :2, ::2])
    index = sh.STRtree(lines)
    mounts = []
    cells = {}
    for edge in graph['edges']:
        if edge['road_class'] not in ('primary', 'secondary', 'tertiary'):
            continue
        pts = np.asarray(edge['waypoints'])
        for start, end in zip(pts[:-1], pts[1:]):
            delta = end - start
            length = np.linalg.norm(delta[::2])
            if length < 7:
                continue
            right = np.array([-delta[2], delta[0]]) / length
            count = max(1, int(length / 22))
            for i in range(count):
                p = start + delta * ((i + .5) / count)
                if not (-650 < p[0] < 3250 and -480 < p[2] < 650 and 1 < p[1] < 36):
                    continue
                for side in (-right, right):
                    hit = _mount(index, lines, walls, p, side)
                    if hit is None:
                        continue
                    x, y, z, nx, nz = hit
                    cell = (int(x // 13), int(z // 13))
                    if any((x-a)**2 + (z-b)**2 < 13**2 for ix in range(cell[0]-1, cell[0]+2)
                           for iz in range(cell[1]-1, cell[1]+2) for a,b in cells.get((ix, iz), [])):
                        continue
                    cells.setdefault(cell, []).append((x, z))
                    mounts.append([round(float(v), 5) for v in hit])
    return mounts


def _mount(index, lines, walls, p, side):
    # Reserve a 4.3 m projection, 6 m vertical envelope and >=5.5 m road clearance.
    road = p[::2]
    ray = sh.LineString([road, road + 23 * side])
    ids = index.query(ray, predicate='intersects')
    y = p[1] + 8.6
    ids = ids[(walls[ids, 0, 1] < y+3) & (walls[ids, 2, 1] > y-3)]
    if not len(ids):
        return None
    j = ids[np.argmin(sh.distance(sh.intersection(lines[ids], ray), sh.Point(road)))]
    a, b, c = walls[j]
    if a[1] > y-3 or c[1] < y+3:
        return None
    anchor = sh.intersection(lines[j], ray)
    if not isinstance(anchor, sh.Point):
        return None
    at = np.array(anchor.coords[0])
    tangent = b[::2] - a[::2]
    normal = np.array([-tangent[1], tangent[0]]) / np.linalg.norm(tangent)
    if normal @ side > -.9 or np.linalg.norm(at-road) < 6:
        return None
    if min(np.linalg.norm(at-q[::2]) for q in (a, b)) < .6:
        return None
    clearance = sh.LineString([at + normal*.4, at + normal*4.35]).buffer(.33)
    other = index.query(clearance, predicate='intersects')
    if np.any((walls[other, 0, 1] < y+3) & (walls[other, 2, 1] > y-3)):
        return None
    return at[0], y, at[1], normal[0], normal[1]

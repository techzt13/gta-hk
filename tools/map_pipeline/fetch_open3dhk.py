"""Discover LandsD resources and load authorized, georeferenced building models.

A catalogue URL is not a downloadable tile. Only explicitly mapped building-only
assets replace footprints; a missing or invalid model leaves the GIS building intact.
"""
from __future__ import annotations

import hashlib
import io
import json
import struct
from pathlib import Path
from urllib.parse import urlsplit

import numpy as np
import requests
import trimesh
from shapely.geometry import box

from fetch_osm import BuildingFootprint
from projection import HKProjection

CATALOG = 'https://data.gov.hk/en-data/api/3/action/package_show'
MAX_BYTES = 128 * 1024 * 1024


def discover() -> list[str]:
    direct = []
    for kind in ('individualised', 'tile-based'):
        dataset = f'hk-landsd-openmap-3d-visualisation-map-{kind}-models'
        try:
            response = requests.get(CATALOG, params={'id': dataset}, timeout=(4, 10))
            response.raise_for_status()
            for item in response.json()['result']['resources']:
                if item['format'].upper() not in ('GLTF', 'GLB', 'OBJ', 'CESIUM3DTILES'):
                    continue
                url = item['url']
                path = urlsplit(url).path.lower()
                model = path.endswith(('.glb', '.gltf', '.obj', '.b3dm', 'tileset.json'))
                print(f"Open3Dhk {kind} {item['format']}: {'resource' if model else 'portal'} {path}")
                if model:
                    direct.append(url)
        except (requests.RequestException, KeyError, ValueError, TypeError) as exc:
            print(f'Open3Dhk {kind}: catalogue unavailable ({type(exc).__name__})')
    return direct


def _download(url: str, cache: Path) -> Path:
    parsed = urlsplit(url)
    if parsed.scheme != 'https' or parsed.hostname not in {
        '3d.map.gov.hk', 'data.map.gov.hk', 'portal.csdi.gov.hk', 'data.gov.hk'
    } or parsed.username or parsed.password:
        raise ValueError('expected a public LandsD HTTPS resource')
    suffix = Path(parsed.path).suffix.lower()
    if suffix not in {'.glb', '.b3dm'}:
        raise ValueError('remote models must be self-contained GLB or b3dm')
    dest = cache / (hashlib.sha256(url.encode()).hexdigest() + suffix)
    if dest.is_file():
        return dest
    cache.mkdir(parents=True, exist_ok=True)
    partial = dest.with_suffix('.part')
    try:
        with requests.get(url, stream=True, timeout=(5, 30), allow_redirects=False) as response:
            if response.status_code != 200:
                raise ValueError(f'HTTP {response.status_code}')
            with partial.open('wb') as f:
                for part in response.iter_content(65536):
                    if f.tell() + len(part) > MAX_BYTES:
                        raise ValueError('oversize model')
                    f.write(part)
        with partial.open('rb') as f:
            if f.read(4) != (b'glTF' if suffix == '.glb' else b'b3dm'):
                raise ValueError('not a model')
        partial.replace(dest)
    finally:
        partial.unlink(missing_ok=True)
    return dest


def _scene(path: Path) -> trimesh.Scene:
    if path.stat().st_size > MAX_BYTES:
        raise ValueError('oversize model')
    if path.suffix.lower() in {'.obj', '.gltf'}:
        return trimesh.load_scene(path, process=False, allow_remote=False)
    data = path.read_bytes()
    if data.startswith(b'b3dm'):
        _, version, length, fj, fb, bj, bb = struct.unpack_from('<4s6I', data)
        if version != 1 or length != len(data):
            raise ValueError('invalid b3dm header')
        # The index supplies the final georeference of the embedded glTF origin,
        # including any RTC_CENTER and ancestor transforms, exactly once.
        data = data[28 + fj + fb + bj + bb:]
    if not data.startswith(b'glTF'):
        raise ValueError('expected glTF 2.0')
    return trimesh.load_scene(io.BytesIO(data), file_type='glb', process=False)


def convert(path: Path, entry: dict, building: BuildingFootprint, proj: HKProjection) -> list[trimesh.Trimesh]:
    """Bake scene hierarchy into world metres; preserve UVs and PBR textures."""
    e, n, elevation = map(float, entry['origin_hk1980'])
    axes = entry['axes']
    if axes not in ('east-up-south', 'east-north-up'):
        raise ValueError('unrecognized axes')
    transform = trimesh.transformations.rotation_matrix(np.radians(float(entry.get('yaw_deg', 0))), [0, 1, 0])
    if axes == 'east-north-up':
        transform = transform @ trimesh.transformations.rotation_matrix(-np.pi / 2, [1, 0, 0])
    transform[:3, 3] = [e - proj.origin_e, elevation, proj.origin_n - n]
    scene = _scene(path)
    scene.apply_transform(transform)
    meshes = scene.dump()
    textured = False
    for mesh in meshes:
        if not isinstance(mesh, trimesh.Trimesh) or mesh.is_empty or not np.isfinite(mesh.vertices).all():
            raise ValueError('invalid geometry')
        if mesh.faces.min() < 0 or mesh.faces.max() >= len(mesh.vertices) or np.any(mesh.area_faces <= 0):
            raise ValueError('invalid triangles')
        material = getattr(mesh.visual, 'material', None)
        if getattr(material, 'baseColorTexture', None) is not None or getattr(material, 'image', None) is not None:
            uv = mesh.visual.uv
            if uv is None or len(uv) != len(mesh.vertices) or not np.isfinite(uv).all():
                raise ValueError('invalid UVs')
            textured = True
    if not textured:
        raise ValueError('no textured surfaces')
    (x0, y0, z0), (x1, y1, z1) = scene.bounds
    extent = box(x0, -z1, x1, -z0)
    target = building.polygon_xz.envelope
    if (extent.intersection(target).area < 0.55 * extent.union(target).area
            or abs(y0 - building.base_y) > 10 or abs(y1 - building.top_y) > max(8, building.height_m * .2)):
        raise ValueError('model does not match footprint / vertical datum')
    return meshes


def fetch_open3dhk(index: Path | None, buildings: list[BuildingFootprint], proj: HKProjection,
                   cache_dir: Path) -> dict[str, list[trimesh.Trimesh]]:
    models = {}
    if index is None:
        return models
    targets = {b.building_id: b for b in buildings}
    for entry in json.loads(index.read_text(encoding='utf-8'))['buildings']:
        bid = str(entry['building_id'])
        if bid not in targets or bid in models:
            continue
        try:
            path = (_download(entry['url'], cache_dir / 'open3dhk') if 'url' in entry
                    else index.parent / entry['file'])
            models[bid] = convert(path, entry, targets[bid], proj)
        except Exception as exc:  # Third-party parsers raise format-specific exceptions.
            print(f'Open3Dhk {bid}: {type(exc).__name__}; keeping procedural footprint')
    return models


if __name__ == '__main__':
    print(f'{len(discover())} direct catalogue resources; see README for placement index')

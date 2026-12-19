"""DEM elevation loader (Mapzen Terrarium z13 tiles) and road corridor carving."""

from __future__ import annotations

import math
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import requests
from PIL import Image

from projection import HKProjection

TERRARIUM_URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
TILE_SIZE = 256


def _latlon_to_tile_float(lat: float, lon: float, zoom: int) -> tuple[float, float]:
    n = float(1 << zoom)
    lat_rad = math.radians(lat)
    xf = (lon + 180.0) / 360.0 * n
    yf = (1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n
    return xf, yf


class TerrariumDEM:
    """Fetches, stitches, and interpolates Terrarium elevation tiles for Hong Kong Island."""

    def __init__(
        self,
        bbox: tuple[float, float, float, float],
        cache_dir: Path,
        zoom: int = 13,
    ) -> None:
        self.bbox = bbox
        self.zoom = zoom
        self.cache_dir = cache_dir / "dem"
        self.cache_dir.mkdir(parents=True, exist_ok=True)

        south, west, north, east = bbox
        xf_min, yf_min = _latlon_to_tile_float(north, west, zoom)
        xf_max, yf_max = _latlon_to_tile_float(south, east, zoom)

        self.tx_min = max(0, int(math.floor(xf_min)) - 1)
        self.tx_max = min((1 << zoom) - 1, int(math.floor(xf_max)) + 1)
        self.ty_min = max(0, int(math.floor(yf_min)) - 1)
        self.ty_max = min((1 << zoom) - 1, int(math.floor(yf_max)) + 1)

        self._grid: np.ndarray = self._load_stitched_grid()

    def _fetch_tile(self, tx: int, ty: int) -> np.ndarray:
        tile_path = self.cache_dir / f"z{self.zoom}_{tx}_{ty}.png"
        if not tile_path.exists():
            url = TERRARIUM_URL.format(z=self.zoom, x=tx, y=ty)
            last_err: Exception | None = None
            for _ in range(3):
                try:
                    resp = requests.get(url, timeout=15)
                    resp.raise_for_status()
                    tile_path.write_bytes(resp.content)
                    last_err = None
                    break
                except Exception as exc:
                    last_err = exc
            if last_err is not None:
                raise RuntimeError(f"Failed fetching DEM tile {url}: {last_err}") from last_err

        rgb = np.asarray(Image.open(tile_path).convert("RGB"), dtype=np.float64)
        elev = (rgb[:, :, 0] * 256.0 + rgb[:, :, 1] + rgb[:, :, 2] / 256.0) - 32768.0
        return elev.astype(np.float32)

    def _load_stitched_grid(self) -> np.ndarray:
        cols = self.tx_max - self.tx_min + 1
        rows = self.ty_max - self.ty_min + 1
        grid = np.zeros((rows * TILE_SIZE, cols * TILE_SIZE), dtype=np.float32)

        coords = [
            (tx, ty)
            for ty in range(self.ty_min, self.ty_max + 1)
            for tx in range(self.tx_min, self.tx_max + 1)
        ]
        with ThreadPoolExecutor(max_workers=6) as pool:
            tiles = list(pool.map(lambda c: (c[0], c[1], self._fetch_tile(c[0], c[1])), coords))

        for tx, ty, arr in tiles:
            r0 = (ty - self.ty_min) * TILE_SIZE
            c0 = (tx - self.tx_min) * TILE_SIZE
            grid[r0 : r0 + TILE_SIZE, c0 : c0 + TILE_SIZE] = arr
        if not np.isfinite(grid).all() or grid.min() <= -32768:
            raise ValueError("Missing Terrarium elevation data")
        return grid

    def sample_latlon(self, lats: np.ndarray | float, lons: np.ndarray | float) -> np.ndarray:
        """Bilinearly sample elevation (meters) at WGS84 coordinates."""
        lats_arr = np.asarray(lats, dtype=np.float64)
        lons_arr = np.asarray(lons, dtype=np.float64)
        scalar = lats_arr.ndim == 0 and lons_arr.ndim == 0
        lats_arr = np.atleast_1d(lats_arr)
        lons_arr = np.atleast_1d(lons_arr)

        n = float(1 << self.zoom)
        xf = (lons_arr + 180.0) / 360.0 * n
        lat_rad = np.radians(lats_arr)
        yf = (1.0 - np.arcsinh(np.tan(lat_rad)) / math.pi) / 2.0 * n

        px = (xf - self.tx_min) * TILE_SIZE - .5
        py = (yf - self.ty_min) * TILE_SIZE - .5

        h, w = self._grid.shape
        px = np.clip(px, 0.0, float(w - 2))
        py = np.clip(py, 0.0, float(h - 2))

        x0 = np.floor(px).astype(np.int32)
        y0 = np.floor(py).astype(np.int32)
        fx = (px - x0).astype(np.float32)
        fy = (py - y0).astype(np.float32)

        v00 = self._grid[y0, x0]
        v10 = self._grid[y0, x0 + 1]
        v01 = self._grid[y0 + 1, x0]
        v11 = self._grid[y0 + 1, x0 + 1]

        out = (
            v00 * (1.0 - fx) * (1.0 - fy)
            + v10 * fx * (1.0 - fy)
            + v01 * (1.0 - fx) * fy
            + v11 * fx * fy
        )
        return out[0] if scalar else out

    def fit_urban_ground(self, xs, zs, bases, proj):
        """Use low CSDI plinths as ground observations, not roof-contaminated DSM.

        A neighbourhood lower quartile rejects towers on elevated podiums. Fade
        out near sparse coverage and retain the original DEM off the urban grid.
        """
        from collections import defaultdict
        buckets = defaultdict(list)
        for x, z, base in zip(xs, zs, bases):
            try:
                y = float(base)
            except (ValueError, TypeError):
                continue
            if .5 <= y < 600:
                buckets[math.floor(x/100), math.floor(z/100)].append((x, z, y))
        if not buckets:
            return
        # Only fit the northern built-up corridor. Real uplands retain relief.
        X, Z = np.meshgrid(np.arange(-1800, 3901, 20), np.arange(-1100, 1001, 20))
        raw = self.sample_local(X.ravel(), Z.ravel(), proj).reshape(X.shape)
        fit = raw.copy()
        confidence = np.zeros_like(raw)
        for (ix, iz) in buckets:
            points = [p for a in range(ix-2, ix+3) for b in range(iz-2, iz+3)
                      for p in buckets.get((a,b), ())]
            x, z, y = np.asarray(points).T
            for i, j in zip(*np.where((X//100 == ix) & (Z//100 == iz))):
                d = np.hypot(x-X[i,j], z-Z[i,j])
                near = y[d < 135]
                if len(near) >= 3:
                    fit[i,j] = np.quantile(near, .25)
                    confidence[i,j] = 1
        # Fill empty blocks (parks and wide boulevards) by normalized convolution.
        def blur(a):
            for _ in range(12):
                for axis in (0, 1):
                    a = (np.roll(a, 1, axis) + 2*a + np.roll(a, -1, axis)) * .25
            return a
        w = blur(confidence)
        model = blur(fit * confidence) / np.maximum(w, 1e-6)
        fade = np.minimum.reduce([X+1800, 3900-X, Z+1100, 1000-Z]) / 250
        w = np.minimum(np.clip(w * 4, 0, 1), np.clip(fade, 0, 1))
        self._urban = np.stack((model, w))

    def sample_local(self, xs: np.ndarray, zs: np.ndarray, proj: HKProjection) -> np.ndarray:
        """Sample DEM heights at local metric coordinates (xs, zs)."""
        lats, lons = proj.local_arrays_to_wgs84(xs, zs)
        raw = self.sample_latlon(lats, lons)
        if not hasattr(self, "_urban"):
            return raw
        u = np.clip((np.asarray(xs)+1800)/20, 0, self._urban.shape[2]-1.000001)
        v = np.clip((np.asarray(zs)+1100)/20, 0, self._urban.shape[1]-1.000001)
        i, j = u.astype(int), v.astype(int)
        f, g = u-i, v-j
        a = self._urban
        model, weight = ((1-g)*((1-f)*a[:,j,i] + f*a[:,j,i+1]) +
                         g*((1-f)*a[:,j+1,i] + f*a[:,j+1,i+1]))
        return raw + weight * (model - raw)


def smooth_polyline_elevations(
    points_xz: np.ndarray,
    dem: TerrariumDEM,
    proj: HKProjection,
    is_bridge: bool = False,
    bridge_clearance_m: float = 5.0,
) -> np.ndarray:
    """Sample DEM heights along a 2D polyline and smooth longitudinal grade."""
    if len(points_xz) == 0:
        return np.empty((0,), dtype=np.float32)
    raw_y = dem.sample_local(points_xz[:, 0], points_xz[:, 1], proj).astype(np.float64)
    raw_y = np.maximum(raw_y, 0.55)
    if len(raw_y) >= 3:
        smoothed = raw_y.copy()
        for _ in range(2):
            interior = 0.25 * smoothed[:-2] + 0.5 * smoothed[1:-1] + 0.25 * smoothed[2:]
            smoothed[1:-1] = interior
        raw_y = smoothed
    if is_bridge:
        raw_y += bridge_clearance_m
    return raw_y.astype(np.float32)


def carve_roads_into_grid(
    xs_grid: np.ndarray,
    zs_grid: np.ndarray,
    heights_grid: np.ndarray,
    road_segments: list[tuple[np.ndarray, np.ndarray, float]],
    embankment_margin_m: float = 9.0,
) -> np.ndarray:
    """Blend terrain grid heights toward nearby surface road segments for clean cut-and-fill.

    road_segments: list of (p0_xyz, p1_xyz, half_width_m) for non-bridge roads.
    """
    if not road_segments:
        return heights_grid

    gx = xs_grid.ravel()
    gz = zs_grid.ravel()
    out_y = heights_grid.ravel().astype(np.float64).copy()

    best_dist = np.full(gx.shape, np.inf, dtype=np.float64)
    best_target_y = out_y.copy()
    best_half_w = np.zeros(gx.shape, dtype=np.float64)

    for p0, p1, half_w in road_segments:
        shoulder_hw = half_w + 5.5
        max_r = shoulder_hw + embankment_margin_m
        minx = min(p0[0], p1[0]) - max_r
        maxx = max(p0[0], p1[0]) + max_r
        minz = min(p0[2], p1[2]) - max_r
        maxz = max(p0[2], p1[2]) + max_r

        mask = (gx >= minx) & (gx <= maxx) & (gz >= minz) & (gz <= maxz)
        if not np.any(mask):
            continue

        vx = p1[0] - p0[0]
        vz = p1[2] - p0[2]
        seg_len_sq = vx * vx + vz * vz
        if seg_len_sq < 1e-6:
            continue

        dx = gx[mask] - p0[0]
        dz = gz[mask] - p0[2]
        t = np.clip((dx * vx + dz * vz) / seg_len_sq, 0.0, 1.0)
        proj_x = p0[0] + t * vx
        proj_z = p0[2] + t * vz
        proj_y = p0[1] + t * (p1[1] - p0[1])

        dist = np.hypot(gx[mask] - proj_x, gz[mask] - proj_z)
        update = (dist <= max_r) & (dist < best_dist[mask])
        if np.any(update):
            idx = np.where(mask)[0][update]
            best_dist[idx] = dist[update]
            best_target_y[idx] = proj_y[update] - 0.16
            best_half_w[idx] = shoulder_hw

    affected = np.isfinite(best_dist)
    if np.any(affected):
        d = best_dist[affected]
        hw = best_half_w[affected]
        t = np.clip((d - hw) / embankment_margin_m, 0.0, 1.0)
        # Smooth cosine blend: 1.0 inside road+sidewalk shoulder, 0.0 beyond embankment_margin_m
        weight = 0.5 * (1.0 + np.cos(math.pi * t))
        out_y[affected] = out_y[affected] * (1.0 - weight) + best_target_y[affected] * weight

    return out_y.reshape(heights_grid.shape).astype(np.float32)

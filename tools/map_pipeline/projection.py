"""HK1980 Grid (EPSG:2326) <-> Godot right-handed metric projection."""

from __future__ import annotations

import math
from typing import Iterable

import numpy as np
from pyproj import Transformer

from config import CHUNK_SIZE_M, ORIGIN_LAT, ORIGIN_LON


class HKProjection:
    """Projects WGS84 (lat, lon) into Godot world meters centered at Central Waterfront.

    Godot axes per docs/INTERFACES.md:
      +X = East
      -Z = North
      +Y = Up
    """

    def __init__(self, origin_lat: float = ORIGIN_LAT, origin_lon: float = ORIGIN_LON) -> None:
        self.origin_lat = origin_lat
        self.origin_lon = origin_lon
        self._to_hk1980 = Transformer.from_crs("EPSG:4326", "EPSG:2326", always_xy=True)
        self._to_wgs84 = Transformer.from_crs("EPSG:2326", "EPSG:4326", always_xy=True)
        self.origin_e, self.origin_n = self._to_hk1980.transform(origin_lon, origin_lat)

    def wgs84_to_local(self, lat: float, lon: float) -> tuple[float, float]:
        """Return (x_east, z_south) in meters relative to Central Waterfront origin."""
        e, n = self._to_hk1980.transform(lon, lat)
        return float(e - self.origin_e), float(self.origin_n - n)

    def wgs84_arrays_to_local(
        self, lats: Iterable[float] | np.ndarray, lons: Iterable[float] | np.ndarray
    ) -> tuple[np.ndarray, np.ndarray]:
        """Vectorized WGS84 -> local (x, z) meter arrays."""
        lats_arr = np.asarray(lats, dtype=np.float64)
        lons_arr = np.asarray(lons, dtype=np.float64)
        es, ns = self._to_hk1980.transform(lons_arr, lats_arr)
        xs = np.asarray(es, dtype=np.float64) - self.origin_e
        zs = self.origin_n - np.asarray(ns, dtype=np.float64)
        return xs, zs

    def local_to_wgs84(self, x: float, z: float) -> tuple[float, float]:
        """Return (lat, lon) in WGS84 from local Godot (x, z) meters."""
        e = self.origin_e + x
        n = self.origin_n - z
        lon, lat = self._to_wgs84.transform(e, n)
        return float(lat), float(lon)

    def local_arrays_to_wgs84(
        self, xs: np.ndarray, zs: np.ndarray
    ) -> tuple[np.ndarray, np.ndarray]:
        """Vectorized local (x, z) -> WGS84 (lats, lons)."""
        es = self.origin_e + np.asarray(xs, dtype=np.float64)
        ns = self.origin_n - np.asarray(zs, dtype=np.float64)
        lons, lats = self._to_wgs84.transform(es, ns)
        return np.asarray(lats, dtype=np.float64), np.asarray(lons, dtype=np.float64)

    @staticmethod
    def chunk_index(x: float, z: float, chunk_size_m: float = CHUNK_SIZE_M) -> tuple[int, int]:
        """Return integer chunk indices (cx, cz)."""
        return math.floor(x / chunk_size_m), math.floor(z / chunk_size_m)

"""Configuration, constants, road specs, and Hong Kong Island districts."""

from __future__ import annotations

import math

# Shared contract constants from docs/INTERFACES.md
ORIGIN_LAT: float = 22.2810
ORIGIN_LON: float = 114.1580
CHUNK_SIZE_M: float = 500.0
OCEAN_LEVEL_Y: float = 0.0
MIN_LAND_Y: float = 0.5

# Region bounding boxes: (south, west, north, east) in WGS84 degrees
REGION_BBOXES: dict[str, tuple[float, float, float, float]] = {
    "central": (22.2680, 114.1380, 22.2900, 114.1920),
    "island": (22.1900, 114.1120, 22.2950, 114.2620),
}

# OSM highway -> (road_width_m, default_lanes, default_speed_kph, is_arterial)
ROAD_SPECS: dict[str, tuple[float, int, int, bool]] = {
    "motorway": (14.0, 3, 80, True),
    "trunk": (13.0, 3, 70, True),
    "primary": (11.0, 2, 50, True),
    "secondary": (9.0, 2, 50, True),
    "tertiary": (7.5, 2, 50, True),
    "unclassified": (6.5, 1, 40, False),
    "residential": (6.0, 1, 30, False),
    "service": (4.5, 1, 20, False),
    "motorway_link": (8.5, 1, 50, True),
    "trunk_link": (8.0, 1, 50, True),
    "primary_link": (7.5, 1, 40, True),
    "secondary_link": (7.0, 1, 40, True),
}

# Representative Hong Kong Island district centroids (lat, lon)
DISTRICT_CENTROIDS: list[tuple[str, float, float]] = [
    ("Kennedy Town", 22.2815, 114.1285),
    ("Sai Ying Pun", 22.2855, 114.1425),
    ("Sheung Wan", 22.2865, 114.1510),
    ("Central", 22.2810, 114.1585),
    ("Admiralty", 22.2790, 114.1650),
    ("Wan Chai", 22.2780, 114.1740),
    ("Causeway Bay", 22.2805, 114.1855),
    ("North Point", 22.2910, 114.2005),
    ("Quarry Bay", 22.2880, 114.2120),
    ("Chai Wan", 22.2645, 114.2365),
    ("Mid-Levels", 22.2785, 114.1515),
    ("Victoria Peak", 22.2710, 114.1455),
    ("Happy Valley", 22.2695, 114.1835),
    ("Aberdeen", 22.2480, 114.1550),
    ("Wong Chuk Hang", 22.2485, 114.1680),
    ("Deep Water Bay", 22.2450, 114.1860),
    ("Repulse Bay", 22.2365, 114.1975),
    ("Stanley", 22.2195, 114.2125),
    ("Shek O", 22.2305, 114.2515),
]


def classify_district(lat: float, lon: float) -> str:
    """Return the nearest Hong Kong Island district name for a WGS84 point."""
    cos_lat = math.cos(math.radians(lat))
    best_name = "Central"
    best_dist_sq = float("inf")
    for name, d_lat, d_lon in DISTRICT_CENTROIDS:
        dlat = lat - d_lat
        dlon = (lon - d_lon) * cos_lat
        dist_sq = dlat * dlat + dlon * dlon
        if dist_sq < best_dist_sq:
            best_dist_sq = dist_sq
            best_name = name
    return best_name

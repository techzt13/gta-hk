"""Exports OSM road network into traffic_graph.json matching docs/INTERFACES.md."""

from __future__ import annotations

import json
from collections import Counter
from pathlib import Path
from typing import Any

import numpy as np

from dem import TerrariumDEM, smooth_polyline_elevations
from fetch_osm import RoadWay
from projection import HKProjection


def build_traffic_graph(
    roads: list[RoadWay],
    dem: TerrariumDEM,
    proj: HKProjection,
) -> dict[str, Any]:
    """Split OSM roads at intersections and output docs/INTERFACES.md traffic_graph schema."""
    node_degree: Counter[int] = Counter()
    for road in roads:
        if len(road.node_ids) < 2:
            continue
        # Endpoints always become graph nodes; interior shared nodes become intersections
        node_degree[road.node_ids[0]] += 2
        node_degree[road.node_ids[-1]] += 2
        for nid in road.node_ids[1:-1]:
            node_degree[nid] += 1

    osm_to_graph_id: dict[int, int] = {}
    graph_nodes: list[dict[str, Any]] = []
    graph_edges: list[dict[str, Any]] = []

    def get_or_create_node(osm_nid: int, xyz: np.ndarray, is_endpoint: bool) -> int:
        if osm_nid in osm_to_graph_id:
            return osm_to_graph_id[osm_nid]
        gid = len(graph_nodes) + 1
        osm_to_graph_id[osm_nid] = gid
        deg = node_degree[osm_nid]
        ntype = "intersection" if deg >= 3 else ("endpoint" if is_endpoint else "junction")
        graph_nodes.append(
            {
                "id": gid,
                "pos": [round(float(xyz[0]), 2), round(float(xyz[1]), 2), round(float(xyz[2]), 2)],
                "type": ntype,
            }
        )
        return gid

    for road in roads:
        if road.is_tunnel:
            continue
        pts_xz = road.points_xz
        if len(pts_xz) < 2:
            continue
        ys = smooth_polyline_elevations(pts_xz, dem, proj, is_bridge=road.is_bridge)
        pts_xyz = np.column_stack([pts_xz[:, 0], ys + 0.18, pts_xz[:, 1]])

        split_indices = [0]
        for i in range(1, len(road.node_ids) - 1):
            if node_degree[road.node_ids[i]] >= 2:
                split_indices.append(i)
        split_indices.append(len(road.node_ids) - 1)

        for a, b in zip(split_indices[:-1], split_indices[1:]):
            if b <= a:
                continue
            from_osm = road.node_ids[a]
            to_osm = road.node_ids[b]
            from_id = get_or_create_node(from_osm, pts_xyz[a], a == 0)
            to_id = get_or_create_node(to_osm, pts_xyz[b], b == len(road.node_ids) - 1)
            if from_id == to_id:
                continue
            waypoints = [
                [round(float(p[0]), 2), round(float(p[1]), 2), round(float(p[2]), 2)]
                for p in pts_xyz[a : b + 1]
            ]
            graph_edges.append(
                {
                    "from": from_id,
                    "to": to_id,
                    "road_class": road.road_class,
                    "lanes": road.lanes,
                    "speed_limit_kph": road.speed_limit_kph,
                    "oneway": road.oneway,
                    "waypoints": waypoints,
                }
            )

    return {
        "nodes": graph_nodes,
        "edges": graph_edges,
    }


def save_traffic_graph(graph: dict[str, Any], out_path: Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", encoding="utf-8") as f:
        json.dump(graph, f, separators=(",", ":"))
        f.write("\n")

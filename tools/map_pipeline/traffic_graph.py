"""Exports OSM road network into traffic_graph.json matching docs/INTERFACES.md."""

from __future__ import annotations

import json
from collections import Counter
from pathlib import Path
from typing import Any

import numpy as np

from profiles import deck_points
from fetch_osm import RoadWay



def build_traffic_graph(
    roads: list[RoadWay],
    heights: dict[int, float],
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
        pts_xyz = np.column_stack((pts_xz[:,0], [heights[i] for i in road.node_ids], pts_xz[:,1]))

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
                for p in deck_points(road, heights, a, b+1)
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


def audit_grades(graph, center=(112.395, -186.005), radius=150.0):
    """Report measured grades after JSON rounding, retaining suspect stations for review."""
    import math
    near = 0
    flagged = []
    nodes = {n['id']: n['pos'] for n in graph['nodes']}
    for edge in graph['edges']:
        points = edge['waypoints']
        if points[0] != nodes[edge['from']] or points[-1] != nodes[edge['to']]:
            raise ValueError(f"Disconnected junction on {edge['from']} -> {edge['to']}")
        for a, b in zip(points, points[1:]):
            length = math.dist(a[::2], b[::2])
            if length < 5:
                continue
            local = max(math.dist(p[::2], center) for p in (a,b)) <= radius
            near += local
            grade = abs(a[1] - b[1]) / length
            if grade > .20:
                flagged.append((local, grade, a, b))
    print(f"Central: {sum(f[0] for f in flagged)}/{near} grades >20%; region: {len(flagged)} flagged")
    for local, grade, a, b in sorted(flagged, reverse=True)[:20]:
        print(f"Review grade {grade:.1%} {a} -> {b}")
    return near, flagged

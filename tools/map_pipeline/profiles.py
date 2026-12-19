"""Distance-based street fitting. One unknown per OSM node, never per way end."""
from heapq import heappop, heappush, heapify
import numpy as np


def _lower_envelope(values, links):
    # Multi-source shortest paths: minimum of all admissible uphill cones.
    result = values.copy()
    heap = [(v, i) for i, v in result.items() if np.isfinite(v)]
    heapify(heap)
    while heap:
        y, i = heappop(heap)
        if y > result[i]:
            continue
        for j, rise in links[i]:
            if result[j] > y + rise:
                result[j] = y + rise
                heappush(heap, (result[j], j))
    return result


def fit_streets(roads, dem, proj):
    coords = {}
    surface = set()
    links = {}
    for r in roads:
        if r.is_tunnel:
            continue
        coords.update(zip(r.node_ids, r.points_xz))
        if not r.is_bridge:
            surface.update(r.node_ids)
        for i, j, length in zip(r.node_ids, r.node_ids[1:], np.linalg.norm(np.diff(r.points_xz, axis=0), axis=1)):
            rise = length * (0.12 if r.is_arterial else 0.18)
            links.setdefault(i, []).append((j, rise))
            links.setdefault(j, []).append((i, rise))
    if not coords:
        return {}
    x, z = np.asarray(list(coords.values())).T
    ground = dict(zip(coords, np.maximum(0.55, dem.sample_local(x, z, proj)).astype(float) + .18))
    # Average lower and upper feasible envelopes. Unlike a forward clamp this
    # is order independent and distributes a bad jump across both approaches.
    low = _lower_envelope(ground, links)
    neg = _lower_envelope({i: -v for i, v in ground.items()}, links)
    fitted = {i: (low[i] - neg[i]) * .5 for i in coords}
    # Bridge-only nodes rise toward a 5 m deck; shared landing nodes stay on
    # the surface. OSM crossings without a common node are never welded.
    return _lower_envelope({i: v + (0 if i in surface else 5) for i, v in fitted.items()}, links)


def deck_points(road, heights, start=0, end=None):
    # Keep original stations for the graph audit. Long two-landing spans need
    # extra crown stations: the graph and GLB both use this same interpolation.
    points = road.points_xz[start:end]
    xyz = np.column_stack((points[:,0], [heights[i] for i in road.node_ids[start:end]], points[:,1]))
    if not road.is_bridge:
        return xyz
    out = []
    for a,b in zip(xyz,xyz[1:]):
        d = np.linalg.norm((b-a)[::2])
        out.append(a)
        if d > 50:
            for t in np.arange(6, d, 6)/d:
                p = a + t*(b-a)
                p[1] = max(p[1], min(a[1]+.12*d*t, b[1]+.12*d*(1-t), min(a[1], b[1])+5))
                out.append(p)
    return np.vstack([*out, xyz[-1]])

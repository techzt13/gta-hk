"""Clip once in world coordinates; adjacent tiles share identical boundary stations."""
import numpy as np
import shapely as sh
from config import CHUNK_SIZE_M


def _triangles(shape):
    triangles = sh.get_parts(sh.constrained_delaunay_triangles(shape.segmentize(6)))
    p = sh.get_coordinates(triangles).reshape(-1, 4, 2)[:, :3]
    u, v = p[:, 1]-p[:, 0], p[:, 2]-p[:, 0]
    cross = u[:, 0]*v[:, 1] - u[:, 1]*v[:, 0]
    p[cross > 0] = p[cross > 0, ::-1]
    return p[abs(cross) > 1e-5].reshape(-1, 2)


def _project(xz, segments):
    a, b = segments[:, 0], segments[:, 1]
    vec = b[:, ::2]-a[:, ::2]
    t = ((xz-a[:, ::2])*vec).sum(axis=1)/np.maximum((vec*vec).sum(axis=1), 1e-10)
    return a + (b-a)*np.clip(t[:, None], 0, 1)


def add_pavement(roads, cx, cz, asphalt, walk, lod):
    origin = np.array([cx, cz])*CHUNK_SIZE_M
    tile = sh.box(*origin, *(origin+CHUNK_SIZE_M))
    for bridge in (False, True):
        batch = sorted((r for r in roads if r.is_bridge == bridge and (not lod or r.is_arterial)),
                       key=lambda r: -r.width_m)
        if not batch:
            continue
        lines = [sh.LineString(r.pts_xyz[:, ::2]) for r in batch]
        shapes = [line.buffer(r.width_m/2, quad_segs=3, cap_style='round')
                  for line, r in zip(lines, batch)]
        tree = sh.STRtree(shapes)
        segs = np.concatenate([np.stack((r.pts_xyz[:-1], r.pts_xyz[1:]), axis=1) for r in batch])
        center = sh.STRtree(sh.linestrings(segs[:, :, ::2]))

        def height(p):
            return _project(p, segs[center.nearest(sh.points(p))])[:, 1]

        def emit(shape, acc, road_index=None):
            if shape.is_empty or shape.area < .001:
                return
            p = _triangles(shape)
            if not len(p):
                return
            y = height(p)
            if road_index is not None:
                line = lines[road_index]
                d = sh.line_locate_point(line, sh.points(p))
                foot = sh.get_coordinates(sh.line_interpolate_point(line, d))
                tan = sh.get_coordinates(sh.line_interpolate_point(line, np.minimum(d+.01, line.length))) - sh.get_coordinates(sh.line_interpolate_point(line, np.maximum(d-.01, 0)))
                tan /= np.maximum(np.linalg.norm(tan, axis=1, keepdims=True), 1e-6)
                side = tan[:, 0]*(p-foot)[:, 1] - tan[:, 1]*(p-foot)[:, 0]
                uv = np.column_stack((.5 + side/batch[road_index].width_m, d*.1))
            else:
                y += .075
                uv = p*.25
            x, z = (p-origin).T
            acc.add(np.column_stack((x,y,z)), np.arange(len(p)).reshape(-1,3), uv)

        # Give each patch of the junction to just one road. A second union for
        # the footway excludes *every* intersecting carriageway, even side roads.
        sidewalks = []
        for i, (shape, line, road) in enumerate(zip(shapes, lines, batch)):
            if not tile.intersects(shape.buffer(2)):
                continue
            patch = shape.intersection(tile)
            for j in sorted(tree.query(patch)):
                if j >= i or patch.is_empty:
                    break
                patch = patch.difference(shapes[j])
            emit(patch, asphalt, i)
            if not bridge and not lod and road.road_class in ('primary','secondary','tertiary','residential'):
                sidewalks.append(line.buffer(road.width_m/2+2, quad_segs=3))
        union = sh.union_all(shapes)
        if sidewalks:
            pavement = sh.union_all(sidewalks)
            emit(pavement.difference(union).intersection(tile), walk)
        # Retaining faces only on real exposed boundaries, never at chunk cuts.
        boundaries = [(union, asphalt, 0, .45 if bridge else 2)]
        if sidewalks:
            boundaries.append((pavement.difference(union), walk, .075, 2))
        for border, acc, lift, drop in boundaries:
            edge = border.boundary.intersection(tile)
            pts, ids = sh.get_coordinates(sh.get_parts(edge.segmentize(6)), return_index=True)
            if len(pts)<2:
                continue
            y = height(pts)+lift
            x,z = (pts-origin).T
            v = np.vstack([np.column_stack((x,y,z)),np.column_stack((x,y-drop,z))])
            a = np.flatnonzero(ids[:-1] == ids[1:]); b = a+len(pts)
            faces = np.vstack((np.column_stack((a,b,b+1)),np.column_stack((a,b+1,a+1))))
            acc.add(v,faces,np.full((len(v),2), .25))

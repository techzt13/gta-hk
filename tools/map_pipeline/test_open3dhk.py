"""Offline regression fixtures, not LandsD data. Run from tools/map_pipeline."""
import json
import struct
import unittest
from collections import Counter
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
import trimesh
from PIL import Image
from shapely.geometry import box, Polygon

from fetch_open3dhk import convert, fetch_open3dhk
from fetch_osm import BuildingFootprint
from mesh_builder import build_all_chunks, _architecture, _MeshAccum, BUILDING_MATS, DETAIL_MATS
from projection import HKProjection


class CityTests(unittest.TestCase):
    def test_textured_placement(self):
        proj = HKProjection()
        b = BuildingFootprint('sample', 'highrise', box(509, -54, 521, -46), 3, 33, 30, '')
        entry = dict(building_id=b.building_id, axes='east-up-south',
                     origin_hk1980=[proj.origin_e + 515, proj.origin_n - 50, 3])
        mesh = trimesh.creation.box(extents=[12, 30, 8])
        mesh.visual = trimesh.visual.TextureVisuals(uv=np.clip(mesh.vertices[:, :2], 0, 1),
                                                  image=Image.new('RGB', (4, 4), 'red'))
        scene = trimesh.Scene(mesh)
        scene.apply_translation([0, 15, 0])
        data = scene.export(file_type='glb')
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name, blob in [('model.glb', data), ('model.b3dm', struct.pack('<4s6I', b'b3dm', 1,
                               28 + len(data), 0, 0, 0, 0) + data)]:
                (root / name).write_bytes(blob)
                part, = convert(root / name, entry, b, proj)
                np.testing.assert_allclose(part.bounds, [[509, 3, 46], [521, 33, 54]])
                self.assertEqual(part.visual.material.baseColorTexture.size, (4, 4))
            index = root / 'index.json'
            index.write_text(json.dumps({'buildings': [dict(entry, file='missing.glb'),
                                                        dict(entry, file='model.glb')]}))
            models = fetch_open3dhk(index, [b], proj, root)
            self.assertEqual(list(models), ['sample'])

            class FlatDEM:
                def sample_local(self, xs, zs, projection):
                    return np.full_like(xs, 3.)

            bbox = (*proj.local_to_wgs84(501, 99), *proj.local_to_wgs84(599, 1))
            build_all_chunks(bbox, FlatDEM(), proj, [], [], [], [b], root, models)
            chunk = trimesh.load_scene(root / 'chunk_1_0_lod0.glb', process=False)
            self.assertNotIn('Buildings_Highrise', chunk.geometry)
            model = chunk.geometry['Buildings_Open3DHK_0_0']
            self.assertEqual(model.visual.material.baseColorTexture.size, (4, 4))
            np.testing.assert_allclose(model.bounds, [[9, 3, 46], [21, 33, 54]])
            far = trimesh.load_scene(root / 'chunk_1_0_lod1.glb', process=False)
            self.assertIn('Buildings_Highrise', far.geometry)
            with self.assertRaises(ValueError):
                convert(root / 'model.glb', dict(entry, origin_hk1980=[0, 0, 0]), b, proj)

    def test_step_geometry(self):
        # Concave and courtyard envelopes exercise the non-rectangular inset path.
        for poly in [box(0, 0, 41, 40), box(0, 0, 50, 50).difference(box(17, 17, 33, 33)),
                     Polygon([(0, 0), (45, 0), (45, 20), (20, 20), (20, 40), (0, 40)])]:
            b = BuildingFootprint('test', 'glass_tower', poly, 1, 130, 127, '')
            stats = Counter()
            facades = {key: _MeshAccum() for key in BUILDING_MATS}
            details = {key: _MeshAccum() for key in DETAIL_MATS}
            _architecture(b, poly, facades, details, 0, 0, stats)
            for key in ('arcades', 'setbacks', 'crowns', 'piers'):
                self.assertGreater(stats[key], 0)
            for key, batch in {**facades, **details}.items():
                mesh = batch.to_trimesh({**BUILDING_MATS, **DETAIL_MATS}[key])
                if mesh is None:
                    continue
                self.assertTrue(np.all(mesh.area_faces > 0))
                self.assertLessEqual(mesh.bounds[1, 1], 130)
                if key == 'Arcade':
                    self.assertTrue(np.any(mesh.face_normals[:, 1] < -.99))


if __name__ == '__main__':
    unittest.main()

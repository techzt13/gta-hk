"""Mesh building blocks in Blender metres, X right, Y forward, Z up."""

from math import cos, pi, sin

import bpy
from mathutils import Vector
from mathutils.geometry import tessellate_polygon


def material(name, color, metal=0.0, rough=0.36, coat=0.0, glow=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    rgb = tuple((int(color[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1,)
    for socket, value in [('Base Color', rgb), ('Metallic', metal), ('Roughness', rough),
                          ('Coat Weight', coat), ('Coat Roughness', 0.14)]:
        shader.inputs[socket].default_value = value
    if glow:
        shader.inputs['Emission Color'].default_value = rgb
        shader.inputs['Emission Strength'].default_value = glow
    mat.diffuse_color = rgb
    return mat


def node(name, parent=None, position=(0, 0, 0), mesh=None):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = position
    return obj


class Part:
    """Batch separate details by material into one mesh per gameplay node."""

    def __init__(self):
        self.vertices = []
        self.faces = []
        self.slots = {}
        self.indices = []

    def add(self, mat, points, faces):
        start = len(self.vertices)
        self.vertices.extend(points)
        slot = self.slots.setdefault(mat, len(self.slots))
        for face in faces:
            self.faces.append(tuple(start + i for i in face))
            self.indices.append(slot)

    def finish(self, name, root, origin=(0, 0, 0)):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([Vector(v) - Vector(origin) for v in self.vertices], [], self.faces)
        for mat in self.slots:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set('material_index', self.indices)
        mesh.update()
        if mesh.validate():
            raise ValueError(f"Invalid geometry on {name}")
        return node(name, root, origin, mesh)

    def loft(self, mat, rings, caps=True):
        """Join equally sampled counterclockwise cross sections along their normal."""
        n = len(rings[0])
        points = [p for ring in rings for p in ring]
        faces = []
        if caps:
            faces.extend([range(n-1, -1, -1), range(len(points)-n, len(points))])
        for j in range(0, len(points)-n, n):
            for i in range(n):
                a, b = j+i, j+(i+1) % n
                faces.append((a, b, b+n, a+n))
        self.add(mat, points, faces)

    def shell(self, mat, sections):
        """Rounded horizontal slices specified as (height, half-width, back, front, radius)."""
        rings = []
        for z, w, back, front, radius in sections:
            ring = []
            for k, (x, y) in enumerate(((w-radius, front-radius), (-w+radius, front-radius),
                                        (-w+radius, back+radius), (w-radius, back+radius))):
                for step in range(4):
                    angle = (k + step/3) * pi/2
                    ring.append((x+radius*cos(angle), y+radius*sin(angle), z))
            rings.append(ring)
        self.loft(mat, rings)

    def box(self, mat, center, size, bevel=0):
        x, y, z = center
        a, b, c = [s/2 for s in size]
        r = min(bevel, a*.85, b*.85, c*.85)
        levels = [(-c, 0), (c, 0)]
        if r:
            levels = [(-c, r), (-c+r, 0), (c-r, 0), (c, r)]
        rings = []
        for h, inset in levels:
            rings.append([(x+u*(a-inset), y+v*(b-inset), z+h)
                          for u, v in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
        self.loft(mat, rings)

    def rod(self, mat, start, end, radius, sides=8, end_radius=None):
        a, b = Vector(start), Vector(end)
        axis = (b-a).normalized()
        u = Vector((0, 1, 0)) if abs(axis.y) < .95 else Vector((1, 0, 0))
        v = axis.cross(u).normalized()
        u = v.cross(axis)
        rings = []
        for point, r in [(a, radius), (b, radius if end_radius is None else end_radius)]:
            rings.append([point + r*(cos(2*pi*i/sides)*u + sin(2*pi*i/sides)*v)
                          for i in range(sides)])
        self.loft(mat, rings)

    def profile(self, mat, x0, x1, outline):
        """Extrude a simple CCW polygon in the YZ plane, including concave wheel cutouts."""
        n = len(outline)
        points = [(x, y, z) for x in (x0, x1) for y, z in outline]
        triangles = tessellate_polygon([[Vector(p) for p in points[:n]]])
        faces = []
        for tri in triangles:
            faces.extend([tuple(reversed(tri)), tuple(i+n for i in tri)])
        for i in range(n):
            j = (i+1) % n
            faces.append((i, j, j+n, i+n))
        self.add(mat, points, faces)

    def label(self, mat, text, center, normal, width, height):
        """Fit a single line of built-in vector lettering to a vertical surface."""
        font = bpy.data.curves.new('Lettering', 'FONT')
        font.body = text
        font.resolution_u = 2
        font.fill_mode = 'FRONT'
        obj = node('Lettering', mesh=font)
        graph = bpy.context.evaluated_depsgraph_get()
        evaluated = obj.evaluated_get(graph)
        mesh = evaluated.to_mesh()
        coords = [v.co for v in mesh.vertices]
        left, right = min(v.x for v in coords), max(v.x for v in coords)
        bottom, top = min(v.y for v in coords), max(v.y for v in coords)
        up = Vector((0, 0, 1))
        along = up.cross(Vector(normal))
        points = [Vector(center) + along * width * ((v.x-left)/(right-left)-.5)
                  + up * height * ((v.y-bottom)/(top-bottom)-.5) for v in coords]
        self.add(mat, points, [tuple(p.vertices) for p in mesh.polygons])
        evaluated.to_mesh_clear()
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.curves.remove(font)

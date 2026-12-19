"""Local Tripo Studio -> Godot. Run: blender -b -P tools/blender_assets/tripo_postprocess.py

Only process staged names. Inputs are Y-up GLBs with one textured mesh. Blender
works in Z-up; +Y is Godot -Z. No add-ons beyond the bundled glTF importer.
"""
import json
import math
from pathlib import Path
import struct
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, Quaternion

ROOT = Path(__file__).resolve().parents[2]
HERO = 'hk_protagonist'
LENGTH = {HERO: 1.78, 'HK_Urban_Taxi': 4.6, 'Green_Minibus': 6.8,
          'JDM_Street_Tuner': 4.5, 'HK_Police_Cruiser': 4.7}
# Lens centers measured as fractions of vehicle length (front X,H; rear X,H).
LENSES = {'HK_Urban_Taxi': (.132, .148, .134, .174),
          'Green_Minibus': (.127, .139, .145, .155),
          'JDM_Street_Tuner': (.135, .148, .131, .158),
          'HK_Police_Cruiser': (.143, .150, .143, .211)}


def positions(mesh):
    points = np.empty((len(mesh.vertices), 3), np.float32)
    mesh.vertices.foreach_get('co', points.ravel())
    return points


def textures(obj, name, work):
    # Reopen resized files: Blender can otherwise reuse the original packed
    # JPEG bytes (image.scale does not reliably set is_dirty).
    for i, mat in enumerate(obj.data.materials):
        mat.name = f'{name}_PBR_{i}'
        for j, node in enumerate(mat.node_tree.nodes):
            if node.type != 'TEX_IMAGE' or not node.image:
                continue
            image = node.image
            color = image.colorspace_settings.name
            limit = 2048 if color == 'sRGB' else 1024
            factor = min(1, limit / max(image.size))
            image.scale(*(max(1, round(n * factor)) for n in image.size))
            path = work / f'{name}_{i}_{j}.jpg'
            image.file_format = 'JPEG'
            image.save(filepath=str(path), quality=85)
            node.image = bpy.data.images.load(str(path))
            node.image.colorspace_settings.name = color
            node.image.pack()
            if not image.users:
                bpy.data.images.remove(image)


def simplify(obj, budget):
    count = len(obj.data.loop_triangles)
    if count <= budget:
        return
    print(f'  collapse {count:,} -> {budget:,}', flush=True)
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new('Triangle budget', 'DECIMATE')
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    mod.ratio = (budget - 8) / count
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.validate(clean_customdata=False)
    obj.data.update()
    if len(obj.data.loop_triangles) > budget:
        raise ValueError('Cannot reach budget without damaging topology')


def fit(obj, rotation, axis, size):
    transform = rotation @ obj.matrix_world
    p = positions(obj.data) @ np.array(transform.to_3x3()).T + np.array(transform.translation)
    lo, hi = p.min(0), p.max(0)
    pivot = (lo + hi) * .5
    pivot[2] = lo[2]
    return Matrix.Scale(size / (hi - lo)[axis], 4) @ Matrix.Translation(-Vector(pivot)) @ rotation


def character(obj, rig, size):
    angle = math.pi  # Studio's unrigged front is glTF +Z.
    if rig:
        joints = {b.name.split(':')[-1]: rig.matrix_world @ b.head_local for b in rig.data.bones}
        if 'LeftToeBase' in joints and 'LeftFoot' in joints:
            direction = (joints['LeftToeBase'] - joints['LeftFoot'] +
                         joints['RightToeBase'] - joints['RightFoot'])
            angle = round(math.atan2(direction.x, direction.y) / (math.pi/2)) * math.pi/2
    adjust = fit(obj, Matrix.Rotation(angle, 4, 'Z'), 2, size)
    obj.name = 'Streetwear'
    if bpy.data.actions:
        # Keep the original local animation tracks and bind transforms intact.
        root = empty('CharacterOrigin', (0, 0, 0))
        for child in list(bpy.context.scene.objects):
            if child != root and child.parent is None:
                child.parent = root
        root.matrix_world = adjust
        return
    # Apply the same basis to the bind mesh and the armature, not the pose.
    mesh_basis = adjust @ obj.matrix_world
    if rig:
        rig.data.transform(adjust @ rig.matrix_world)
        rig.parent = None
        rig.matrix_world = Matrix.Identity(4)
    obj.data.transform(mesh_basis)
    obj.parent = rig
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.matrix_basis = Matrix.Identity(4)
    for node in list(bpy.context.scene.objects):
        if node.type == 'EMPTY' and node.parent_type != 'BONE':
            bpy.data.objects.remove(node, do_unlink=True)
    bpy.context.view_layer.update()
    if rig:
        animate(rig)


def animate(rig):
    """Make in-place clips for Studio's Mixamo T-pose, in bone rest space."""
    bones = {b.name.split(':')[-1]: b for b in rig.pose.bones}
    if not all(k in bones for k in ('LeftArm', 'RightArm', 'Hips', 'LeftUpLeg', 'RightUpLeg')):
        return
    rig.animation_data_create()
    bpy.context.scene.render.fps = 30
    for clip, frames in {'Idle': 90, 'Walk': 26, 'Run': 20, 'Sprint': 16,
                         'Jump': 20, 'Vault': 12, 'Punch': 12, 'DriveIdle': 60}.items():
        action = bpy.data.actions.new(clip)
        action.use_fake_user = True
        rig.animation_data.action = action
        stride = {'Walk': .48, 'Run': .66, 'Sprint': .86}.get(clip, 0)
        seated = clip == 'DriveIdle'
        airborne = clip in ('Jump', 'Vault')
        for frame in range(frames + 1):
            t = 2 * math.pi * frame / frames
            sway = math.sin(t)
            punch = math.sin(t / 2) ** 2 if clip == 'Punch' else 0
            lean = .23 if clip == 'Vault' else stride ** 2 * .30
            def pose(key, pitch=0, roll=0, twist=0):
                b = bones.get(key)
                if b is None:
                    return
                # Studio arms point outwards: lower about +Y, then swing about X.
                q = Quaternion((0, 0, 1), twist) @ Quaternion((1, 0, 0), pitch) @ Quaternion((0, 1, 0), roll)
                rest = b.bone.matrix_local.to_quaternion()
                b.rotation_mode = 'QUATERNION'
                b.rotation_quaternion = rest.inverted() @ q @ rest
                b.keyframe_insert('rotation_quaternion', frame=frame, group=key)
            pose('Spine', -lean + .018 * sway, 0, -.17 * stride * sway + punch * .34)
            pose('Head', lean * .55, 0, -.05 * sway)
            hips = bones['Hips']
            bounce = stride * .047 * (1 + math.cos(2*t)) * .5
            hips.location = hips.bone.matrix_local.to_quaternion().inverted() @ Vector((0, 0, bounce))
            hips.keyframe_insert('location', frame=frame, group='Hips')
            for side, sign in [('Left', -1), ('Right', 1)]:
                swing = sign * sway * stride
                thigh = swing + stride * .19
                knee = -.09 - stride * max(0, -sign * math.cos(t)) * 1.23
                arm = -swing * .82 + .04 * sway
                elbow = .18 + stride ** 2
                if seated:
                    thigh, knee, arm, elbow = 1.40, -1.19, .87, .66
                elif airborne:
                    thigh, knee, arm, elbow = .57 + sign * .49, -.97, .68 - sign * .32, .28
                elif punch and sign == 1:
                    arm, elbow = 1.48 * punch, .18 * (1 - punch)
                pose(side + 'UpLeg', thigh)
                pose(side + 'Leg', knee)
                pose(side + 'Foot', -.65 * (thigh + knee))
                pose(side + 'Arm', arm, sign * (1.48 if seated else 1.39))
                pose(side + 'ForeArm', elbow, -sign * .08)
    rig.animation_data.action = None
    for b in rig.pose.bones:
        b.matrix_basis = Matrix.Identity(4)


def empty(name, pos):
    node = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(node)
    node.location = pos
    return node


def vehicle(obj, name, length):
    obj.name = 'Chassis'
    # Estimate the major axis without biasing the result towards detailed ends.
    obj.data.transform(obj.matrix_world)
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)
    p = positions(obj.data)
    axis = int(np.argmax(np.ptp(p[:, :2], axis=0)))
    along = p[:, axis]
    band = .04 * np.ptp(along)
    # The hood/windscreen end tapers lower than the boot/rear hatch.
    start = np.percentile(p[along < along.min()+band, 2], 97)
    end = np.percentile(p[along > along.max()-band, 2], 97)
    angle = (math.pi/2 if axis == 0 else 0) + (math.pi if start < end else 0)
    obj.data.transform(fit(obj, Matrix.Rotation(angle, 4, 'Z'), 1, length))
    p = positions(obj.data)
    width, _, height = np.ptp(p, axis=0)
    bus = name == 'Green_Minibus'
    empty('DriverSeat', (width * .205, length * (.32 if bus else .051), height * (.43 if bus else .32)))
    # Work on the decimated mesh; splitting faces keeps all per-loop UVs.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.index_update()
    groups = {}
    for side, sign in [('L', -1), ('R', 1)]:
        for axle, direction in [('F', 1), ('R', -1)]:
            contact = p[(p[:, 2] < .015 * length) & (p[:, 0]*sign > .2*width) & (p[:, 1]*direction > .1*length)]
            if len(contact) < 4:
                raise ValueError('Cannot locate tire contact patch')
            lo, hi = np.percentile(contact[:, :2], [2, 98], axis=0)
            x, y = (lo + hi) * .5
            radius = length * (.061 if bus else .075)
            center = Vector((x, y, radius))
            groups['Wheel_' + axle + side] = center
            front = axle == 'F'
            lx, lz = LENSES[name][:2] if front else LENSES[name][2:]
            x, z = sign * lx * length, lz * length
            patch = p[(abs(p[:, 0]-x)<.09) & (abs(p[:, 2]-z)<.055)]
            y = direction * max(patch[:, 1]*direction)
            groups[('Headlight_' if front else 'Taillight_') + side] = Vector((x, y, z))
    slots = {}
    for slot in (['TaxiSign'] if name == 'HK_Urban_Taxi' else ['BeaconRed', 'BeaconBlue'] if name == 'HK_Police_Cruiser' else []):
        mat = obj.data.materials[0].copy()
        mat.name = slot
        slots[slot] = len(obj.data.materials)
        obj.data.materials.append(mat)
    parts = {key: [] for key in groups}
    for face in bm.faces:
        c = face.calc_center_median()
        if slots and c.z > height - .107:
            slot = 'TaxiSign' if 'TaxiSign' in slots else ('BeaconRed' if c.x < 0 else 'BeaconBlue')
            face.material_index = slots[slot]
        for key, center in groups.items():
            d = c - center
            if key.startswith('Wheel'):
                inside = abs(d.x) < .185 and math.hypot(d.y, d.z) < center.z * 1.015
            else:
                inside = abs(d.y) < .13 and (d.x/.155)**2 + (d.z/.067)**2 < 1
            if inside:
                parts[key].append(face)
                break
    for key, faces in parts.items():
        if not faces:
            raise ValueError(f'Missing {key} surface')
        mesh = bpy.data.meshes.new(key)
        # Copy loop layers as well as positions, then prune all other faces.
        keep = {f.index for f in faces}
        part = bm.copy()
        part.faces.index_update()
        bmesh.ops.delete(part, geom=[f for f in part.faces if f.index not in keep], context='FACES')
        part.to_mesh(mesh)
        part.free()
        mesh.materials.append(obj.data.materials[0])
        mesh.transform(Matrix.Translation(-groups[key]))
        node = bpy.data.objects.new(key, mesh)
        node.location = groups[key]
        bpy.context.collection.objects.link(node)
        print(f'  {key}: {len(faces)} faces, {tuple(round(c, 3) for c in node.location)}')
    bmesh.ops.delete(bm, geom=sum(parts.values(), []), context='FACES')
    bm.to_mesh(obj.data)
    bm.free()


def validate(path, budget, joints):
    data = path.read_bytes()
    size = struct.unpack_from('<I', data, 12)[0]
    d = json.loads(data[20:20+size])
    prims = [p for m in d['meshes'] for p in m['primitives']]
    count = sum(d['accessors'][p['indices']]['count']//3 for p in prims)
    if not 0 < count <= budget or len(data) >= 15_000_000:
        raise ValueError(f'Budget exceeded: {count} triangles, {len(data)} bytes')
    if joints and (len(d['skins'][0]['joints']) < joints or 'WEIGHTS_0' not in prims[0]['attributes']):
        raise ValueError('Lost skeleton or weights')
    for p in prims:
        mat = d['materials'][p['material']]
        mr = mat['pbrMetallicRoughness']
        if 'TEXCOORD_0' not in p['attributes'] or not all(k in mr for k in ('baseColorTexture','metallicRoughnessTexture')) or 'normalTexture' not in mat:
            raise ValueError('Lost UVs or PBR channels')
    for image in d['images']:
        if image['mimeType'] != 'image/jpeg':
            raise ValueError('Unexpected image format')
    print(f'{path.name}: {count:,} triangles, {len(data):,} bytes, {joints} bones, {len(d.get("animations", []))} clips', flush=True)


def process(source):
    name = source.stem
    hero = name == HERO
    budget = 25000 if hero else 30000
    target = ROOT / 'game/assets' / ('characters' if hero else 'vehicles') / source.name
    print('Processing', source, flush=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source), disable_bone_shape=True,
                              merge_vertices=True, import_shading='NORMALS' if hero else 'SMOOTH')
    obj, = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    rig = obj.find_armature()
    with tempfile.TemporaryDirectory(prefix='tripo-') as folder:
        work = Path(folder)
        textures(obj, name, work)
        simplify(obj, budget)
        if hero:
            character(obj, rig, LENGTH[name])
        else:
            vehicle(obj, name, LENGTH[name])
        for mesh_obj in bpy.context.scene.objects:
            if mesh_obj.type == 'MESH':
                mesh_obj.data.validate(clean_customdata=False)
                mesh_obj.data.update()
        bpy.context.view_layer.update()
        path = work / source.name
        bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_yup=True,
                                  export_image_format='JPEG', export_image_quality=85,
                                  export_animations=hero, export_animation_mode='ACTIONS',
                                  export_anim_single_armature=True, export_skins=True)
        validate(path, budget, len(rig.data.bones) if rig else 0)
        target.parent.mkdir(exist_ok=True, parents=True)
        path.replace(target)


if __name__ == '__main__':
    for stem in LENGTH:
        source = ROOT / 'incoming_tripo' / (stem + '.glb')
        if source.is_file():
            process(source)
    print('TRIPO_POSTPROCESS_OK')

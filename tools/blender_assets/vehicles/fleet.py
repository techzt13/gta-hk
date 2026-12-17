"""Generate the T004 fleet with Blender's bundled glTF exporter."""

import json
import struct
import sys
import tempfile
from dataclasses import dataclass
from math import cos, pi, sin
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from geometry import Part, material, node

OUTPUT = HERE.parents[2] / "game/assets/vehicles"


@dataclass(frozen=True)
class Vehicle:
    name: str
    paint: str
    plate: str
    half_width: float
    half_length: float
    front: float
    rear: float
    radius: float
    belt: float
    # Window sill and roof extents along the centreline.
    cabin_back: float
    cabin_front: float
    roof_back: float
    roof_front: float
    roof_width: float
    roof_height: float
    seat: tuple


TAXI = Vehicle('HK_Urban_Taxi', 'd81d30', 'HK 1828', .85, 2.35, 1.36, -1.32, .32,
               .97, -1.57, 1.13, -1.13, .57, .685, 1.48, (.39, .39, .55))
BUS = Vehicle('Green_Minibus', 'ffedc8', 'PL 6028', 1.005, 3.5, 2.34, -1.595, .405,
              1.19, -3.39, 3.39, -3.34, 3.03, .935, 2.42, (.58, 2.56, .93))
TUNER = Vehicle('JDM_Street_Tuner', '088db8', 'GT  86', .92, 2.255, 1.31, -1.27, .325,
                .835, -1.67, 1.03, -.89, .28, .68, 1.26, (.41, .18, .42))
POLICE = Vehicle('HK_Police_Cruiser', 'eef3f7', 'AM 8812', .92, 2.425, 1.48, -1.34, .345,
                 1.015, -1.66, 1.23, -1.04, .52, .705, 1.49, (.42, .35, .57))
FLEET = (TAXI, BUS, TUNER, POLICE)


class Palette:
    def __init__(self, spec):
        self.paint = material('Clearcoat', spec.paint, .38, .23, .85)
        self.trim = material('Trim', '222834', .2)
        self.rubber = material('Rubber', '181b21', rough=.74)
        self.chrome = material('Chrome', 'e1eaf3', .89, .19)
        self.glass = material('TintedGlass', '203648', .45, .105, .75)
        self.white = material('Porcelain', 'f9f8ea')
        self.yellow = material('PlateYellow', 'ffb812')
        self.amber = material('Indicator', 'ff8a0a', glow=.5)
        self.low = material('LowBeam', 'fff3cf' if spec is TAXI else 'd9f7ff', glow=3)
        self.stop = material('Brake', 'ff1225', glow=1.6)
        self.red = material('SignalRed', 'd91731', .24, .22, .5)
        self.blue = material('MarineBlue', '1349a9', .26, .22, .5)
        self.green = material('Jade', '008154', .25, .25, .65)
        self.silver = material('Silver', 'c6ced7', .55, .26, .55)
        self.gold = material('Bronze', 'db9847', .72, .29)


def wheels(root, spec, p):
    radius = spec.radius
    half = .13 if spec in (BUS, TUNER) else .108
    rim = radius * (.755 if spec is TUNER else .59)
    finish = p.gold if spec is TUNER else p.chrome
    count = 6 if spec is TUNER else 10
    for side, suffix in ((-1, 'L'), (1, 'R')):
        mesh = Part()
        # Revolve a closed tyre section around local X. The centre stays at the axle.
        rings = []
        for x, r in [(-half, rim), (-half, radius-.03), (-half+.022, radius),
                     (half-.022, radius), (half, radius-.03), (half, rim), (-half, rim)]:
            rings.append([(x, r*cos(i*pi/16), r*sin(i*pi/16)) for i in range(32)])
        mesh.loft(p.rubber, rings, caps=False)

        def disc(mat, a, b, r):
            mesh.rod(mat, (side*a, 0, 0), (side*b, 0, 0), r, 32)

        disc(p.trim, -half, half-.022, rim)
        disc(finish, half-.023, half, rim)
        disc(p.trim, half, half+.002, rim-.014)
        disc(p.silver, half+.002, half+.004, rim*.72)
        for i in range(count):
            a = i * 2*pi/count
            mesh.rod(finish, (side*(half+.008), 0, 0),
                     (side*(half+.008), (rim-.01)*cos(a), (rim-.01)*sin(a)), .021, 6, .014)
        disc(finish, half, half+.03, rim*.34)
        disc(p.trim, half+.03, half+.032, .026)
        for i in range(5):
            a = i * 2*pi/5
            y, z = .044*cos(a), .044*sin(a)
            mesh.rod(p.trim, (side*(half+.03), y, z), (side*(half+.035), y, z), .007, 6)
        x = side * (spec.half_width-half-.02)
        front = mesh.finish('Wheel_F'+suffix, root)
        front.location = (x, spec.front, radius)
        node('Wheel_R'+suffix, root, (x, spec.rear, radius), front.data)


def body(m, s, p):
    w, length, r, belt = s.half_width, s.half_length, s.radius, s.belt
    bottom = .22 if s is BUS else .13 if s is TUNER else .195
    end = length-.13
    outline = [(-end, bottom)]
    for axle in (s.rear, s.front):
        outer = r + .048
        outline.append((axle-outer, bottom))
        arc = [(axle-outer*cos(i*pi/16), r+outer*sin(i*pi/16)) for i in range(17)]
        outline.extend(arc)
        outline.append((axle+outer, bottom))
        for side in (-1, 1):
            x = side*w
            lip = p.trim if s is BUS else p.paint
            for a, b in zip(arc, arc[1:]):
                m.rod(lip, (x, *a), (x, *b), .018, 6)
            # The inboard backing plate must clear the road, even at full tyre contact.
            m.rod(p.trim, (side*(w-.32), axle, r), (side*(w-.31), axle, r), r-.045, 32)
    shoulder = belt - (.075 if s is TUNER else .115)
    outline.extend([(end, bottom), (end, shoulder), (-end, shoulder)])
    m.profile(p.paint, -w, w, outline)
    m.box(p.trim, (0, 0, bottom+.09), (2*w-.63, end*2, .18))
    m.shell(p.paint, [(shoulder, w, -end, end, .055),
                      (belt-.045, w-.018, -end, end, .075),
                      (belt, w-.07, -end+.06, end-.06, .105)])
    for side in (-1, 1):
        mid = (s.front+s.rear)/2
        sill = s.front-s.rear-2*(r+.052)
        m.box(p.trim, (side*w, mid, bottom+.043), (.043, sill, .086), .012)
        m.box(p.chrome if s is TAXI else p.paint, (side*w, mid, bottom+.082),
              (.052, sill, .021))
        if s is TUNER:
            m.box(p.trim, (side*w, mid, bottom), (.135, sill, .033), .01)
        # Door gaps and recessed handles on the belt panel.
        if s is BUS:
            splits = [.92, 1.85, 3.13] if side == -1 else [1.86, 3.13]
        elif s is TUNER:
            splits = [-.74, .85]
        else:
            splits = [-1.13, -.14, .935]
        for y in splits:
            low = bottom+.1
            for axle in (s.front, s.rear):
                if abs(axle-y) < r+.07:
                    low = r + ((r+.065)**2-(axle-y)**2)**.5
            if low < shoulder:
                m.box(p.trim, (side*w, y, (low+shoulder)/2), (.004, .009, shoulder-low))
        for y in splits[:-1]:
            m.box(p.trim, (side*(w+.004), y+.183, shoulder-.049), (.013, .176, .046), .005)
            m.box(p.chrome, (side*(w+.017), y+.183, shoulder-.044), (.025, .145, .021), .008)
        if s is TAXI:
            m.box(p.trim, (side*w, 0, .48), (.025, 1.88, .07))
            m.box(p.chrome, (side*(w+.014), 0, .496), (.008, 1.88, .014))
    # Corner-wrapped bumper sections define the exact length.
    for d in (-1, 1):
        y = d*(length-.15)
        skin = p.trim if s is TAXI else p.paint
        m.shell(skin, [(bottom, w-.095, y-.12, y+.12, .06),
                       (bottom+.065, w-.018, y-.15, y+.15, .115),
                       (bottom+.22, w, y-.15, y+.15, .115),
                       (bottom+.25, w-.018, y-.138, y+.138, .095)])
        m.box(p.chrome if s is TAXI else p.trim, (0, d*(length-.012), bottom+.18),
              (w*1.69, .026, .028 if s is TAXI else .07), .009)
        m.box(p.paint, (0, d*(length-.152), (shoulder+bottom+.21)/2),
              (2*w-.05, .135, shoulder-bottom-.21), .036)
        # White front plate, yellow rear plate.
        m.box(p.trim, (0, d*length, .315), (.56, .035, .145), .012)
        m.box(p.white if d == 1 else p.yellow, (0, d*(length+.019), .315), (.528, .008, .117))
        m.label(p.trim, s.plate, (0, d*(length+.024), .315), (0, d, 0), .42, .084)
    m.rod(p.chrome, (-.52, -length+.18, bottom), (-.52, -length, bottom), .052, 16)
    m.rod(p.trim, (-.52, -length, bottom), (-.52, -length-.002, bottom), .041, 16)

def cabin(m, s, p):
    w, top, base = s.half_width-.064, s.roof_height, s.belt
    roof = s.roof_width
    a, b, c, d = s.cabin_back, s.cabin_front, s.roof_back, s.roof_front
    color = p.silver if s is TAXI else p.paint
    m.shell(color, [(base-.02, w, a, b, .063), (top, roof, c, d, .078)])
    m.shell(p.green if s is BUS else color,
            [(top-.025, roof+.013, c-.018, d+.018, .082),
             (top+.022, roof+.009, c-.012, d+.012, .085),
             (top+(.15 if s is BUS else .061), roof-.07, c+.069, d-.069, .1)])

    def tween(lo, hi, t):
        return lo + (hi-lo)*t

    def height(t):
        return tween(base-.02, top, t)

    for side in (-1, 1):
        panes = [(a+.12, c+.12, -.21, -.21), (-.14, -.14, b-.12, d-.12)]
        if s is BUS:
            cuts = [a+.12, -2.24, -1.2, -.16, .9, 1.86]
            panes = [(l, l, r-.05, r-.05) for l, r in zip(cuts, cuts[1:])]
            panes.append((1.88, 1.88, b-.12, d-.12))
        if s is TUNER:
            panes = [(a+.2, c+.17, -.71, -.52), (-.65, -.46, b-.12, d-.12)]
        for left, left_top, right, right_top in panes:
            for mat, gap, depth in ((p.trim, 0, .006), (p.glass, .023, .009)):
                def edge(t, start):
                    y = tween(left, left_top, t)+gap if start else tween(right, right_top, t)-gap
                    return (side*(tween(w, roof, t)+depth), y, height(t))
                lo, hi = .065+gap, .936-gap
                coords = [edge(lo, True), edge(lo, False), edge(hi, False), edge(hi, True)]
                m.add(mat, coords, [(0, 1, 2, 3) if side == 1 else (3, 2, 1, 0)])
            if s is BUS:
                t = .73
                m.rod(p.trim, edge(t, True), edge(t, False), .018)
        # Door mirrors, including a reflector on the rearward face.
        y, z = b-.34, base+.123
        x = s.half_width
        m.rod(p.trim, (side*(x-.15), y, z-.08), (side*(x+.1), y, z), .032)
        h = .27 if s is BUS else .102
        m.box(p.trim if s in (BUS, POLICE) else p.paint, (side*(x+.094), y, z),
              (.19, .131, h), .032)
        m.box(p.chrome, (side*(x+.094), y-.066, z), (.154, .009, h-.029))

    for direction, low, high in [(1, b, d), (-1, a, c)]:
        def screen(x, t, depth):
            return (x, tween(low, high, t)+depth*direction, height(t))
        for mat, margin, depth in ((p.trim, .076, .005), (p.glass, .1, .008)):
            vertices = []
            for t, sign in ((.05, 1), (.05, -1), (.94, -1), (.94, 1)):
                t += (.017 if t < .5 else -.017) if mat == p.glass else 0
                vertices.append(screen(sign*(tween(w, roof, t)-margin), t, depth))
            m.add(mat, vertices, [(0, 1, 2, 3) if direction == 1 else (3, 2, 1, 0)])
        if direction == 1:
            for start in (-.27, .35):
                m.rod(p.trim, screen(start, .045, .02), screen(start-.16, .15, .02), .009)
                m.rod(p.trim, screen(start-.412, .174, .022), screen(start+.09, .126, .022), .012)
        elif s is not BUS:
            for i in range(6):
                m.rod(p.trim, screen(-.51, .24+i*.094, .012), screen(.51, .24+i*.094, .012), .003, 5)


def lamps_and_grille(root, m, s, p):
    w, length = s.half_width, s.half_length
    z = {TAXI: .686, BUS: .748, POLICE: .718, TUNER: .608}[s]
    grille = w-.435
    if s is TUNER:
        # Exposed intercooler below a narrow upper intake.
        m.box(p.trim, (0, length-.079, .485), (.96, .074, .23), .029)
        for i in range(6):
            m.box(p.silver, (0, length-.039, .419+.026*i), (.803, .018, .012))
        m.box(p.trim, (0, length-.079, .67), (.68, .062, .065), .015)
    else:
        m.box(p.trim, (0, length-.079, z), (grille*2, .058, .236), .022)
        for i in range(5):
            m.box(p.chrome if s is TAXI else p.silver,
                  (0, length-.044, z+.043*(i-2)), (grille*1.94, .018, .013))
        m.rod(p.chrome, (0, length-.059, z), (0, length-.024, z), .055, 8)
        m.rod(p.trim, (0, length-.024, z), (0, length-.022, z), .034, 8)
    for side, suffix in ((-1, 'L'), (1, 'R')):
        for direction, name, lamp in ((1, 'Headlight_', p.low), (-1, 'Taillight_', p.stop)):
            rear = direction == -1
            x = side*(w-.249)
            h = .13 if s is TUNER else .19
            y = direction*(length-.056)
            centre = z
            width = .337
            if s is BUS and rear:
                x, h, width, centre = side*.815, .48, .18, .77
            m.box(p.trim, (x, y, centre), (width+.05, .087, h+.04), .022)
            lens = Part()
            if s is TUNER and rear:
                for offset in (-.087, .087):
                    for mat, rad, depth in [(p.red, .083, .046), (p.stop, .06, .052), (p.red, .034, .056)]:
                        lens.rod(mat, (x+offset, y-.042, centre), (x+offset, y-depth, centre), rad, 24)
            else:
                lens.box(lamp, (x, y+direction*.046, centre), (width, .028, h), .011)
                if s is BUS and rear:
                    lens.box(p.amber, (x, y-.061, centre+.138), (.178, .012, .104))
                    lens.box(p.white, (x, y-.061, centre-.118), (.178, .012, .066))
                else:
                    lens.box(p.amber, (x+side*.14, y+direction*.062, centre), (.046, .012, h))
                    lens.box(p.trim, (x+side*.11, y+direction*.062, centre), (.009, .012, h))
                    lens.box(p.red if rear else p.chrome, (x, y+direction*.062, centre-.022),
                             (.328, .014, .013))
            lens.finish(name+suffix, root, (x, y+direction*.05, centre))
        m.box(p.trim, (side*.554, length-.002, .298), (.34, .028, .103), .009)
        m.box(p.low, (side*.632, length+.014, .298), (.12, .009, .044))


def taxi(m, s, p):
    m.box(p.trim, (0, .06, 1.55), (.51, .236, .043), .012)
    m.shell(p.low, [(1.57, .238, -.035, .155, .028), (1.729, .21, -.02, .14, .026)])
    for side in (-1, 1):
        m.label(p.red, 'TAXI', (0, .06+side*.099, 1.65), (0, side, 0), .349, .108)
        x = side*(s.half_width+.007)
        m.label(p.white, 'TAXI', (x, .371, .569), (side, 0, 0), .35, .056)
        # Hand-drawn 的士 stroke paths, readable from either kerb.
        strokes = [
            [(3, 10), (2, 8)], [(1, 0), (1, 8), (5, 8), (5, 0), (1, 0)],
            [(1, 4), (5, 4)], [(8, 10), (6, 6)], [(7, 8), (11, 8), (10, 0), (8, 0)],
            [(7, 5), (8, 3)], [(13, 6), (23, 6)], [(18, 10), (18, 0)], [(14, 0), (22, 0)]]
        for path in strokes:
            pts = [(x, .37+side*(u-12)*.016, .62+v*.016) for u, v in path]
            for start, end in zip(pts, pts[1:]):
                m.rod(p.white, start, end, .009, 6)
        m.box(p.chrome, (side*s.half_width, 0, .847), (.012, 4.227, .015))


def minibus(m, s, p):
    w = s.half_width
    for side in (-1, 1):
        for h, thick in ((1.027, .054), (.44, .128), (.55, .025)):
            m.box(p.green, (side*w, .39, h), (.016, 2.921, thick))
        m.label(p.green, 'PUBLIC LIGHT BUS   19 SEATS',
                (side*(w+.006), -.11, .897), (side, 0, 0), 1.957, .118)
        m.label(p.green, '28', (side*(w+.006), -2.735, .921), (side, 0, 0), .5, .232)
        for i in range(6):
            m.box(p.trim, (side*w, -2.772, .398+i*.039), (.012, .608, .017))
        m.box(p.green, (side*.944, -.13, 2.404), (.025, 6.246, .066))
    m.box(p.trim, (-w-.022, 1.373, .311), (.057, .84, .207), .014)
    m.box(p.yellow, (-w-.053, 1.373, .238), (.008, .793, .016))
    for y in (.968, 1.78):
        m.box(p.trim, (-w-.01, y, .759), (.026, .048, .864))
    m.box(p.green, (0, -.837, 2.584), (1.426, 2.078, .165), .065)
    for i in range(10):
        m.box(p.trim, (0, -1.62+i*.16, 2.67), (1.11, .059, .011))
    m.box(p.trim, (0, 3.112, 2.212), (1.49, .137, .263), .025)
    m.label(p.amber, '28   CENTRAL', (0, 3.184, 2.212), (0, 1, 0), 1.26, .166)
    m.box(p.trim, (0, -3.384, 2.188), (.58, .063, .289), .017)
    m.label(p.amber, '28', (0, -3.42, 2.188), (0, -1, 0), .37, .208)
    m.label(p.green, 'PUBLIC LIGHT BUS', (0, -3.419, .987), (0, -1, 0), 1.13, .107)


def tuner(m, s, p):
    m.box(p.trim, (0, 1.537, .835), (1.302, .927, .018), .007)
    for side in (-1, 1):
        for i in range(5):
            m.box(p.rubber, (side*.376, 1.29+.096*i, .851), (.352, .049, .022), .008)
        x = side*s.half_width
        for i, mat in enumerate((p.white, p.gold, p.trim)):
            y = -.725+i*.16
            points = [(x+side*.005, v, h) for v, h in
                      [(y, .24), (y+.119, .24), (y+.44, .731), (y+.321, .731)]]
            m.add(mat, points, [(0, 1, 2, 3) if side == 1 else (3, 2, 1, 0)])
        m.box(p.trim, (side*.569, -1.967, .952), (.057, .136, .298), .015)
        m.box(p.trim, (side*.876, -1.967, 1.107), (.029, .37, .14), .012)
    m.box(p.trim, (0, -1.967, 1.098), (1.735, .262, .058), .017)
    for d in (-1, 1):
        m.box(p.trim, (0, d*2.174, .131), (1.808, .181, .044), .017)
    m.rod(p.chrome, (.52, -2.08, .149), (.52, -2.255, .149), .062, 16)
    m.rod(p.trim, (.52, -2.255, .149), (.52, -2.257, .149), .05, 16)


def police(m, s, p):
    for side in (-1, 1):
        x = side*s.half_width
        for h, thick, mat in ((.791, .047, p.red), (.63, .25, p.blue), (.471, .026, p.blue)):
            m.box(mat, (x, 0, h), (.012, 1.944, thick))
        m.label(p.white, 'POLICE', (x+side*.009, .406, .634), (side, 0, 0), .89, .152)
        for j in range(2):
            for i in range(4):
                m.box(p.white, (x+side*.008, -.915+.2*i+.1*j, .58+.099*j), (.008, .1, .1))
        m.box(p.trim, (side*.455, 0, 1.583), (.082, .225, .092), .013)
    m.box(p.trim, (0, 0, 1.632), (1.292, .306, .052), .02)
    for side, color, name in ((-1, 'ff1022', 'BeaconRed'), (1, '1672ff', 'BeaconBlue')):
        beacon = material(name, color, glow=3.5)
        m.box(p.trim, (side*.373, 2.394, .585), (.067, .088, .554), .018)
        m.box(beacon, (side*.25, 2.4, .722), (.145, .033, .059), .01)
        for i in range(4):
            m.box(beacon, (side*(.147+.136*i), 0, 1.714), (.128, .243, .112), .021)
    m.box(p.white, (0, 0, 1.714), (.135, .24, .11))
    m.rod(p.trim, (.37, -.763, 1.539), (.37, -.898, 1.976), .011, 8, .004)
    m.box(p.paint, (0, -2.37, .702), (.934, .087, .245), .017)
    m.label(p.blue, 'POLICE', (0, -2.417, .702), (0, -1, 0), .766, .148)
    m.box(p.trim, (0, 2.41, .511), (.812, .058, .053), .014)


def single_root(glb):
    """Keep Godot from adding a wrapper above the ten named vehicle parts."""
    magic, version, size, length, kind = struct.unpack_from('<4sIII4s', glb)
    if (magic, version, size, kind) != (b'glTF', 2, len(glb), b'JSON'):
        raise ValueError('Expected a GLB 2.0 file')
    doc = json.loads(glb[20:20+length])
    scene, = doc['scenes']
    index, = scene['nodes']
    nodes = doc['nodes']
    root = nodes[index]
    # GODOT_single_root uses node zero. Only reorder our flat, static hierarchy.
    if ('skins' in doc or 'animations' in doc or
            set(root['children']) != set(range(len(nodes))) - {index} or
            any('children' in n for n in nodes if n is not root)):
        raise ValueError('Expected a flat vehicle with no rig or animation')
    doc['nodes'] = [root] + [nodes[i] for i in root['children']]
    root['children'] = list(range(1, len(nodes)))
    scene['nodes'] = [0]
    doc['extensionsUsed'].append('GODOT_single_root')
    payload = json.dumps(doc, separators=(',', ':')).encode()
    payload += b' ' * (-len(payload) % 4)
    header = struct.pack('<4sIII4s', magic, version, size-length+len(payload), len(payload), kind)
    return header + payload + glb[20+length:]


def build(spec, output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = 'METRIC'
    bpy.context.scene.unit_settings.scale_length = 1.0
    root = node(spec.name)
    p, chassis = Palette(spec), Part()
    body(chassis, spec, p)
    cabin(chassis, spec, p)
    lamps_and_grille(root, chassis, spec, p)
    {TAXI: taxi, BUS: minibus, TUNER: tuner, POLICE: police}[spec](chassis, spec, p)
    chassis.finish('Chassis', root)
    wheels(root, spec, p)
    node('DriverSeat', root, spec.seat)
    target = output / (spec.name+'.glb')
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / target.name
        result = bpy.ops.export_scene.gltf(filepath=str(raw), export_format='GLB',
                                           export_yup=True, export_animations=False,
                                           export_texcoords=False, export_cameras=False,
                                           export_lights=False)
        if result != {'FINISHED'}:
            raise RuntimeError(f'Export failed for {spec.name}')
        payload = single_root(raw.read_bytes())
    if not target.exists() or target.read_bytes() != payload:
        pending = target.with_suffix('.glb.tmp')
        pending.write_bytes(payload)
        pending.replace(target)


if __name__ == '__main__':
    output = Path(sys.argv[sys.argv.index('--')+1]).resolve() if '--' in sys.argv else OUTPUT
    output.mkdir(parents=True, exist_ok=True)
    for vehicle in FLEET:
        build(vehicle, output)


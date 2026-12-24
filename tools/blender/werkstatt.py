# Werkstatt: Bausteine für eigene Modelle in Blender (ohne Oberfläche), gebacken zu EINEM Bild je Modell.
# Koordinaten überall wie im Spiel (Godot): x rechts, y hoch, z zum Betrachter. Aufruf siehe modelle.py.
# Jeder Werkstoff rechnet seine fertige Farbe selbst (Maserung, Rost, Schmutz, abgestoßene Kanten, Schatten in Fugen);
# gebacken wird diese Farbe – im Spiel ist das Modell dann ein Mesh mit einem Material und kostet einen Zeichenaufruf.
import bpy, bmesh, math, os, random, time
from mathutils import Vector, Matrix, Euler

random.seed(5)
parts = []  # (Objekt, Teilname)
part = "teil"
origins = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts.clear()
    origins.clear()
    mats.clear()
    p = bpy.context.preferences.addons['cycles'].preferences
    p.compute_device_type = os.environ.get('GERAET', 'CUDA')
    p.get_devices()
    for d in p.devices:
        d.use = d.type == p.compute_device_type
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device = 'GPU'
    s.cycles.samples = 48
    s.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new("w")
    s.world = w


def start(name, origin=(0, 0, 0)):
    """Folgende Teile gehören zum Teilmodell name (eigener Knoten im Spiel), Drehpunkt origin."""
    global part
    part = name
    origins[name] = Vector(origin)


def b(v):  # Godot -> Blender
    return Vector((v[0], -v[2], v[1]))


# ---------------------------------------------------------------- Werkstoffe
mats = {}


def _srgb(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c) + (1.0,)


class N:
    """kleine Hilfe für Knotenbäume"""

    def __init__(self, mat):
        self.t = mat.node_tree
        self.l = self.t.links

    def new(self, kind, **kw):
        n = self.t.nodes.new(kind)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def link(self, a, bb):
        self.l.new(a, bb)

    def noise(self, vec, scale, detail=5.0, rough=0.6):
        n = self.new('ShaderNodeTexNoise')
        n.inputs['Scale'].default_value = scale
        n.inputs['Detail'].default_value = detail
        n.inputs['Roughness'].default_value = rough
        self.link(vec, n.inputs['Vector'])
        return n.outputs['Fac'] if 'Fac' in n.outputs else n.outputs[0]

    def ramp(self, fac, a, bb, lo=0.0, hi=1.0):
        n = self.new('ShaderNodeMapRange')
        n.interpolation_type = 'SMOOTHSTEP'
        n.inputs['From Min'].default_value = a
        n.inputs['From Max'].default_value = bb
        n.inputs['To Min'].default_value = lo
        n.inputs['To Max'].default_value = hi
        self.link(fac, n.inputs['Value'])
        return n.outputs['Result']

    def math(self, op, a, bb):
        n = self.new('ShaderNodeMath', operation=op)
        for i, v in enumerate((a, bb)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                self.link(v, n.inputs[i])
        return n.outputs[0]

    def mix(self, fac, a, bb, mode='MIX'):
        n = self.new('ShaderNodeMix', data_type='RGBA', blend_type=mode)
        if isinstance(fac, (int, float)):
            n.inputs[0].default_value = fac
        else:
            self.link(fac, n.inputs[0])
        for i, v in ((6, a), (7, bb)):
            if isinstance(v, tuple):
                n.inputs[i].default_value = v
            else:
                self.link(v, n.inputs[i])
        return n.outputs[2]

    def attr(self, name):
        n = self.new('ShaderNodeAttribute', attribute_name=name)
        return n

    def scale(self, vec, s):
        n = self.new('ShaderNodeMapping')
        n.inputs['Scale'].default_value = s
        self.link(vec, n.inputs['Vector'])
        return n.outputs[0]

    def edge(self, r=0.02):
        """1 an Außenkanten, 0 auf Flächen"""
        bev = self.new('ShaderNodeBevel', samples=8)
        bev.inputs['Radius'].default_value = r
        geo = self.new('ShaderNodeNewGeometry')
        d = self.new('ShaderNodeVectorMath', operation='DOT_PRODUCT')
        self.link(bev.outputs[0], d.inputs[0])
        self.link(geo.outputs['True Normal'], d.inputs[1])
        return self.ramp(d.outputs['Value'], 0.995, 0.88)

    def finish(self, col, ao=0.75, dist=0.35, dirt=0.35, ground=0.0):
        """Verdeckung (Fugen, Unterseiten) und Staub/Schlamm am unteren Rand einrechnen, als Leuchten ausgeben"""
        a = self.new('ShaderNodeAmbientOcclusion', samples=16)
        a.inputs['Distance'].default_value = dist
        pos = self.attr('wp').outputs['Vector']
        if dirt > 0:
            n = self.noise(pos, 5.0, 6)
            cav = self.math('MULTIPLY', self.ramp(a.outputs['AO'], 0.9, 0.45), self.ramp(n, 0.3, 0.65))
            col = self.mix(self.math('MULTIPLY', cav, dirt), col, _srgb((0.16, 0.12, 0.08)))
        if ground > 0:
            sep = self.new('ShaderNodeSeparateXYZ')
            self.link(pos, sep.inputs[0])
            h = self.math('ADD', sep.outputs['Y'], self.math('MULTIPLY', self.noise(pos, 6.0, 5), 0.35))
            col = self.mix(self.ramp(h, ground + 0.2, 0.12, 0.0, 0.8), col, _srgb((0.27, 0.2, 0.13)))
        shade = self.ramp(a.outputs['AO'], 0.0, 1.0, 1.0 - ao, 1.0)
        rgb = self.new('ShaderNodeCombineColor')
        for i in range(3):
            self.link(shade, rgb.inputs[i])
        col = self.mix(1.0, col, rgb.outputs[0], 'MULTIPLY')
        e = self.new('ShaderNodeEmission')
        self.link(col, e.inputs['Color'])
        o = self.new('ShaderNodeOutputMaterial')
        self.link(e.outputs[0], o.inputs['Surface'])


def _mat(key, build):
    if key in mats:
        return mats[key]
    m = bpy.data.materials.new(str(key)[:60])
    m.use_nodes = True
    m.node_tree.nodes.clear()
    build(N(m))
    mats[key] = m
    return m


def wood(col, wear=0.4, ground=0.0, paint=None):
    """Holz mit Maserung entlang der langen Seite; paint = abblätternde Farbe darüber"""
    def f(n):
        lc = n.attr('lc').outputs['Vector']
        rnd = n.attr('rnd').outputs['Fac']
        fib = n.noise(n.scale(lc, (1.6, 42, 42)), 1.0, 6, 0.65)
        ring = n.noise(n.scale(lc, (0.7, 11, 11)), 1.0, 3)
        dark = tuple(x * 0.45 for x in col)
        lite = tuple(min(1.0, x * 1.3) for x in col)
        c = n.mix(n.ramp(fib, 0.32, 0.68), _srgb(dark), _srgb(lite))
        c = n.mix(n.ramp(ring, 0.35, 0.65, 0.0, 0.5), c, _srgb(tuple(x * 0.7 for x in col)))
        c = n.mix(n.ramp(fib, 0.36, 0.3, 0.0, 0.8), c, _srgb(tuple(x * 0.18 for x in col)))  # Risse
        if paint:
            p = n.math('ADD', n.math('MULTIPLY', fib, 0.55), n.math('MULTIPLY', n.noise(n.attr('wp').outputs['Vector'], 7.0, 6), 0.75))
            c = n.mix(n.ramp(p, 0.74, 0.7), c, _srgb(paint))
        grey = n.mix(n.ramp(n.noise(lc, 3.0, 4), 0.4, 0.7, 0.0, wear), c, _srgb((0.5, 0.47, 0.42)))
        c = n.mix(n.math('MULTIPLY', n.edge(0.012), 0.45), grey, _srgb(tuple(min(1.0, x * 1.5) for x in col)))
        v = n.new('ShaderNodeCombineColor')
        k = n.ramp(rnd, 0.0, 1.0, 0.72, 1.12)
        for i in range(3):
            n.link(k, v.inputs[i])
        n.finish(n.mix(1.0, c, v.outputs[0], 'MULTIPLY'), ground=ground)
    return _mat(('wood', col, wear, ground, paint), f)


def paint(col, rust=0.5, ground=0.0, fade=0.25):
    """lackiertes Blech: verblichen, Rost aus Fugen und Kanten, abgestoßen"""
    def f(n):
        p = n.attr('wp').outputs['Vector']
        big = n.noise(p, 1.7, 5)
        fine = n.noise(p, 26.0, 5)
        c = n.mix(n.ramp(big, 0.35, 0.7, 0.0, fade), _srgb(col), _srgb(tuple(x * 0.55 + 0.32 for x in col)))
        c = n.mix(n.ramp(n.noise(n.scale(p, (9, 0.8, 9)), 1.0, 4), 0.52, 0.75, 0.0, 0.35), c, _srgb(tuple(x * 0.5 for x in col)))  # Läufer
        e = n.edge(0.018)
        spots = n.math('ADD', n.math('MULTIPLY', n.noise(p, 5.5, 7, 0.68), 0.8), n.math('MULTIPLY', e, 0.22))
        r = n.ramp(spots, 0.66 - rust * 0.18, 0.71 - rust * 0.18)
        rc = n.mix(n.ramp(fine, 0.35, 0.65), _srgb((0.2, 0.09, 0.045)), _srgb((0.52, 0.26, 0.11)))
        rim = n.ramp(spots, 0.61 - rust * 0.18, 0.66 - rust * 0.18, 0.0, 0.6)
        c = n.mix(rim, c, _srgb((0.36, 0.2, 0.12)))
        c = n.mix(r, c, rc)
        c = n.mix(n.math('MULTIPLY', e, n.ramp(fine, 0.5, 0.6)), c, _srgb((0.55, 0.54, 0.52)))
        n.finish(c, ground=ground)
    return _mat(('paint', col, rust, ground, fade), f)


def metal(col=(0.45, 0.45, 0.46), rust=0.35, ground=0.0):
    def f(n):
        p = n.attr('wp').outputs['Vector']
        c = n.mix(n.ramp(n.noise(p, 14.0, 6), 0.35, 0.7), _srgb(tuple(x * 0.7 for x in col)), _srgb(tuple(min(1, x * 1.15) for x in col)))
        r = n.ramp(n.noise(p, 7.0, 7, 0.7), 0.7 - rust * 0.25, 0.78 - rust * 0.25, 0.0, 0.85)
        c = n.mix(r, c, _srgb((0.33, 0.17, 0.09)))
        c = n.mix(n.math('MULTIPLY', n.edge(0.01), 0.6), c, _srgb(tuple(min(1, x * 1.6 + 0.06) for x in col)))
        n.finish(c, ground=ground)
    return _mat(('metal', col, rust, ground), f)


def plain(col, vary=0.25, ao=0.7, ground=0.0, edge=0.25, dirt=0.35):
    """Gummi, Kunststoff, Stoff: Grundton mit Flecken, hellere Kanten"""
    def f(n):
        p = n.attr('wp').outputs['Vector']
        c = n.mix(n.ramp(n.noise(p, 6.0, 6), 0.3, 0.7), _srgb(tuple(x * (1 - vary) for x in col)), _srgb(tuple(min(1, x * (1 + vary * 0.5)) for x in col)))
        c = n.mix(n.math('MULTIPLY', n.edge(0.012), edge), c, _srgb(tuple(min(1, x * 1.4 + 0.08) for x in col)))
        n.finish(c, ao=ao, ground=ground, dirt=dirt)
    return _mat(('plain', col, vary, ao, ground, edge, dirt), f)


def cloth(col, stripe=None, ground=0.0):
    """Webstoff, auf Wunsch kariert (stripe = zweite Farbe)"""
    def f(n):
        p = n.attr('wp').outputs['Vector']
        lc = n.attr('lc').outputs['Vector']
        c = n.mix(n.ramp(n.noise(p, 9.0, 6), 0.3, 0.7), _srgb(tuple(x * 0.7 for x in col)), _srgb(tuple(min(1, x * 1.15) for x in col)))
        if stripe:
            sep = n.new('ShaderNodeSeparateXYZ')
            n.link(lc, sep.inputs[0])
            for ax in ('X', 'Z'):
                w = n.math('FRACT', n.math('MULTIPLY', sep.outputs[ax], 6.0), 0)
                c = n.mix(n.math('MULTIPLY', n.math('LESS_THAN', w, 0.4), 0.55), c, _srgb(stripe))
        w = n.new('ShaderNodeTexWave')
        w.inputs['Scale'].default_value = 40
        n.link(lc, w.inputs['Vector'])
        c = n.mix(n.math('MULTIPLY', w.outputs['Fac'], 0.18), c, _srgb(tuple(x * 0.4 for x in col)))
        n.finish(c, ao=0.8, ground=ground)
    return _mat(('cloth', col, stripe, ground), f)


def glass(top=(0.3, 0.36, 0.4), bottom=(0.05, 0.06, 0.07)):
    """Scheibe: gemalter Himmelsverlauf mit schrägem Glanzstreifen und Staub"""
    def f(n):
        p = n.attr('wp').outputs['Vector']
        s = n.new('ShaderNodeSeparateXYZ')
        n.link(p, s.inputs[0])
        d = n.math('ADD', n.math('MULTIPLY', s.outputs['X'], 0.8), n.math('ADD', s.outputs['Y'], n.math('MULTIPLY', s.outputs['Z'], 0.8)))
        st = n.math('FRACT', n.math('MULTIPLY', d, 0.9), 0)
        c = n.mix(n.ramp(s.outputs['Y'], 1.1, 1.8), _srgb(bottom), _srgb(top))
        c = n.mix(n.math('MULTIPLY', n.math('LESS_THAN', n.math('ABSOLUTE', n.math('SUBTRACT', st, 0.5), 0), 0.09), 0.22), c, _srgb((0.7, 0.76, 0.8)))
        c = n.mix(n.ramp(n.noise(p, 8.0, 6), 0.45, 0.8, 0.0, 0.35), c, _srgb((0.4, 0.37, 0.32)))
        n.finish(c, ao=0.5, dirt=0.6)
    return _mat(('glass', top, bottom), f)


# ---------------------------------------------------------------- Formen
def _add(bm, mat, pos=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, long=None, smooth=True, segs=2):
    """bm in Godot-Koordinaten um den Ursprung -> Objekt; lc = eigene Koordinaten, lange Seite auf x (Maserung)"""
    me = bpy.data.meshes.new("m")
    co = [v.co.copy() for v in bm.verts]
    size = [max(c[i] for c in co) - min(c[i] for c in co) for i in range(3)]
    ax = long if long is not None else size.index(max(size))
    order = [ax] + [i for i in range(3) if i != ax]
    off = Vector((random.uniform(0, 50), random.uniform(0, 50), random.uniform(0, 50)))
    m = Matrix.Translation(Vector(pos)) @ Euler(rot).to_matrix().to_4x4()
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.6], offset=bevel, segments=segs, profile=0.6, affect='EDGES', clamp_overlap=True)
    lc = [Vector((v.co[order[0]], v.co[order[1]], v.co[order[2]])) + off for v in bm.verts]
    wp = []
    for v in bm.verts:
        w = m @ v.co
        wp.append(w)
        v.co = b(w)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for fc in bm.faces:
        fc.smooth = smooth
    bm.to_mesh(me)
    bm.free()
    if smooth:
        me.set_sharp_from_angle(angle=math.radians(38))
    a = me.attributes.new('lc', 'FLOAT_VECTOR', 'POINT')
    a.data.foreach_set('vector', [x for v in lc for x in v])
    a = me.attributes.new('wp', 'FLOAT_VECTOR', 'POINT')
    a.data.foreach_set('vector', [x for v in wp for x in v])
    a = me.attributes.new('rnd', 'FLOAT', 'POINT')
    a.data.foreach_set('value', [random.random()] * len(lc))
    me.materials.append(mat)
    o = bpy.data.objects.new(part, me)
    bpy.context.scene.collection.objects.link(o)
    parts.append((o, part))
    return o


def box(size, pos, mat, rot=(0, 0, 0), bevel=0.01, long=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    return _add(bm, mat, pos, rot, min(bevel, min(size) * 0.45), long)


def cyl(r1, r2, h, pos, mat, axis='y', seg=16, bevel=0.0, rot=(0, 0, 0), cap=True):
    """Kegelstumpf, r1 unten (bzw. links/hinten)"""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, segments=seg, radius1=r1, radius2=r2, depth=h)
    turn = {'z': Matrix.Identity(4), 'y': Matrix.Rotation(-math.pi / 2, 4, 'X'), 'x': Matrix.Rotation(math.pi / 2, 4, 'Y')}[axis]
    bm.transform(turn)
    return _add(bm, mat, pos, rot, bevel, {'x': 0, 'y': 1, 'z': 2}[axis])


def ball(size, pos, mat, seg=16, rot=(0, 0, 0), noise=0.0):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(6, seg // 2), radius=1.0)
    for v in bm.verts:
        k = 1.0 + random.uniform(-noise, noise)
        v.co = Vector((v.co.x * size[0] * k, v.co.z * size[1] * k, v.co.y * size[2] * k))
    return _add(bm, mat, pos, rot)


def tube(pts, r, mat, seg=8, closed=False):
    """Rohr/Seil/Draht entlang von Punkten"""
    bm = bmesh.new()
    pts = [Vector(p) for p in pts]
    n = len(pts)
    rings = []
    up = Vector((0, 1, 0))
    for i, p in enumerate(pts):
        a = pts[(i - 1) % n] if closed or i > 0 else p
        c = pts[(i + 1) % n] if closed or i < n - 1 else p
        t = (c - a).normalized()
        s = t.cross(up if abs(t.y) < 0.95 else Vector((1, 0, 0))).normalized()
        u = s.cross(t)
        rr = r[i] if isinstance(r, (list, tuple)) else r
        rings.append([bm.verts.new(p + (s * math.cos(k * math.tau / seg) + u * math.sin(k * math.tau / seg)) * rr) for k in range(seg)])
    m = n if closed else n - 1
    for i in range(m):
        q, w = rings[i], rings[(i + 1) % n]
        for k in range(seg):
            bm.faces.new((q[k], q[(k + 1) % seg], w[(k + 1) % seg], w[k]))
    if not closed:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    return _add(bm, mat, long=0)


def arc(c, r, a0, a1, n, plane='xy'):
    out = []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        u, v = math.cos(a) * r, math.sin(a) * r
        out.append((c[0] + u, c[1] + v, c[2]) if plane == 'xy' else ((c[0] + u, c[1], c[2] + v) if plane == 'xz' else (c[0], c[1] + v, c[2] + u)))
    return out


def profile(pts, depth, pos, mat, rot=(0, 0, 0), bevel=0.01, axis='z', segs=2):
    """Umriss (x, y) um depth in z ausgezogen (mittig); axis 'x': Umriss liegt in (z, y)"""
    bm = bmesh.new()
    f = [bm.verts.new((p[0], p[1], -depth / 2)) for p in pts]
    k = [bm.verts.new((p[0], p[1], depth / 2)) for p in pts]
    bm.faces.new(f)
    bm.faces.new(k)
    n = len(pts)
    for i in range(n):
        bm.faces.new((f[i], f[(i + 1) % n], k[(i + 1) % n], k[i]))
    if axis == 'x':
        for v in bm.verts:
            v.co = Vector((v.co.z, v.co.y, v.co.x))
    return _add(bm, mat, pos, rot, bevel, segs=segs)


def hull(verts, faces, mat, pos=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, smooth=True):
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    return _add(bm, mat, pos, rot, bevel, smooth=smooth)


def sheet(fn, nu, nv, mat, thick=0.0):
    """Tuch: fn(u, v) -> Punkt (0..1), beidseitig (thick > 0)"""
    bm = bmesh.new()
    g = [[bm.verts.new(fn(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu + 1)]
    for i in range(nu):
        for j in range(nv):
            bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
    if thick > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=thick)
    return _add(bm, mat)


def split_log(r, ln, pos, rot, bark, cut):
    """gespaltenes Scheit: Viertelkreis mit Rinde außen, helles Schnittholz innen"""
    seg = 5
    a0 = math.pi * 0.25
    pts = [(0, 0)] + [(math.cos(a0 + k * math.pi * 0.5 / seg) * r, math.sin(a0 + k * math.pi * 0.5 / seg) * r) for k in range(seg + 1)]
    profile(pts, ln, pos, cut, rot, bevel=0.006)
    out = [(p[0] * 1.03, p[1] * 1.03) for p in pts[1:]]
    ins = [(p[0] * 0.95, p[1] * 0.95) for p in reversed(pts[1:])]
    profile(out + ins, ln * 0.995, pos, bark, rot, bevel=0.0)


# ---------------------------------------------------------------- Backen + Ausgeben
def bake(name, res, out_dir, scale=1.0):
    """scale: kleine Dinge (Gewehr) werden vergrößert gebaut, damit Fugen und Kanten passen, und hier verkleinert"""
    t0 = time.time()
    scn = bpy.context.scene
    objs = [o for o, _ in parts]
    names = list(dict.fromkeys(p for _, p in parts))
    for o, p in parts:
        a = o.data.attributes.new('teil', 'INT', 'FACE')
        a.data.foreach_set('value', [names.index(p)] * len(o.data.polygons))
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = "_alles"  # Teilnamen für die fertigen Knoten freihalten
    me = ob.data
    while me.uv_layers:  # Schriftzüge bringen eine eigene, leere Lage mit
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.3, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    img = bpy.data.images.new(name, res, res, alpha=False)
    for m in me.materials:
        nt = m.node_tree
        n = nt.nodes.new('ShaderNodeTexImage')
        n.image = img
        nt.nodes.active = n
    scn.render.bake.margin = 6
    print("  %s: gebaut, UV fertig" % name, flush=True)
    bpy.ops.object.bake(type='EMIT', use_clear=True)
    print("  %s: gebacken nach %.0f s" % (name, time.time() - t0), flush=True)
    # ein Material für alles
    fin = bpy.data.materials.new(name)
    fin.use_nodes = True
    bs = next(x for x in fin.node_tree.nodes if x.type == 'BSDF_PRINCIPLED')
    bs.inputs['Roughness'].default_value = 0.8
    ti = fin.node_tree.nodes.new('ShaderNodeTexImage')
    path = os.path.join(out_dir, name + ".png")
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    ti.image = img
    fin.node_tree.links.new(ti.outputs['Color'], bs.inputs['Base Color'])
    me.materials.clear()
    me.materials.append(fin)
    me.polygons.foreach_set('material_index', [0] * len(me.polygons))
    # wieder in Teilmodelle zerlegen
    tris = 0
    keep = []
    for i, p in enumerate(names):
        c = ob.copy()
        c.data = me.copy()
        c.name = p
        scn.collection.objects.link(c)
        bm = bmesh.new()
        bm.from_mesh(c.data)
        lay = bm.faces.layers.int['teil']
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] != i], context='FACES')
        o = b(origins[p])
        for v in bm.verts:
            v.co = (v.co - o) * scale
        tris += sum(len(f.verts) - 2 for f in bm.faces)
        bm.to_mesh(c.data)
        bm.free()
        for an in ('lc', 'wp', 'rnd', 'teil'):
            c.data.attributes.remove(c.data.attributes[an])
        c.location = o * scale
        keep.append(c)
    bpy.data.objects.remove(ob)
    for o in keep:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, name + ".glb"), export_format='GLB', use_selection=True, export_yup=True, export_apply=False, export_tangents=False, export_image_format='NONE', export_materials='EXPORT', export_animations=False)
    print("MODELL %s: %d Dreiecke, %d Teile, Bild %d" % (name, tris, len(keep), res))

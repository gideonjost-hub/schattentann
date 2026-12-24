# Eigene Modelle fürs Camp (alles selbst gebaut, keine fremden Vorlagen). Koordinaten wie im Spiel: x rechts, y hoch, z vorn.
# Neu backen:  blender --background --factory-startup --python tools/blender/modelle.py -- <name> [<name> …]
# schreibt assets/models/eigen/<name>.glb + .png, danach  Godot --headless --path . --import
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from werkstatt import *
import bpy

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/models/eigen"))
PI = math.pi


def text(s, size, pos, mat, rot=(0, 0, 0), depth=0.004):
    """Schriftzug (Vorderseite +z)"""
    cu = bpy.data.curves.new("t", 'FONT')
    cu.body = s
    cu.size = size
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.extrude = depth
    cu.resolution_u = 2
    o = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.objects.remove(o)
    import werkstatt
    werkstatt._add(bm, mat, pos, rot, smooth=False)


# ================================================================ Pickup (vorne = +x)
def pickup():
    lack = paint((0.16, 0.5, 0.53), 0.42, ground=0.62)
    weiss = paint((0.82, 0.8, 0.72), 0.4, ground=0.62)
    chrom = metal((0.62, 0.62, 0.63), 0.3, ground=0.6)
    stahl = metal((0.3, 0.3, 0.31), 0.5, ground=0.6)
    gummi = plain((0.085, 0.085, 0.09), ground=0.3)
    schwarz = plain((0.05, 0.05, 0.055))
    scheibe = glass()
    licht = plain((0.93, 0.9, 0.78), 0.1, ao=0.3)
    start("karosse")
    FX, RX = 1.5, -1.45  # Achsen

    def bogen(x, r=0.47, n=9):  # Radausschnitt von vorn nach hinten, unten offen
        return [(x + math.cos(a) * r, 0.42 + math.sin(a) * r) for a in [PI * k / n for k in range(n + 1)]]
    # Vorderwagen: zwei Kotflügel mit Radausschnitt, Motorhaube dazwischen
    kot = [(1.0, 0.5), (1.0, 1.17), (2.2, 1.11), (2.32, 1.03), (2.34, 0.58)] + bogen(FX)
    for s in (-1, 1):
        profile(kot, 0.42, (0, 0, s * 0.71), lack, bevel=0.035, segs=3)
        tube([(x, y, s * 0.925) for x, y in bogen(FX, 0.475, 12)], 0.022, lack, 6)
    profile([(1.0, 0.55), (1.0, 1.21), (1.6, 1.215), (2.2, 1.15), (2.3, 1.05), (2.3, 0.6)], 1.02, (0, 0, 0), lack, bevel=0.03, segs=3)
    for s in (-0.3, 0.3):  # Sicken in der Haube
        tube([(1.05, 1.212, s), (1.6, 1.217, s), (2.18, 1.155, s * 0.9)], 0.018, lack, 6)
    # Front: Kühlergrill mit Stegen, runde Scheinwerfer, Blinker
    box((0.05, 0.36, 1.5), (2.325, 0.86, 0), schwarz, bevel=0.01)
    box((0.05, 0.05, 1.62), (2.35, 1.03, 0), weiss, bevel=0.012)
    box((0.05, 0.05, 1.62), (2.35, 0.69, 0), weiss, bevel=0.012)
    for k in range(5):
        box((0.03, 0.022, 0.98), (2.35, 0.75 + k * 0.056, 0), chrom, bevel=0.005)
    text("TALBACH", 0.09, (2.372, 1.03, 0), schwarz, (0, PI / 2, 0), 0.003)
    for s in (-1, 1):
        box((0.045, 0.3, 0.32), (2.34, 0.86, s * 0.64), weiss, bevel=0.015)
        cyl(0.115, 0.115, 0.05, (2.36, 0.88, s * 0.64), chrom, 'x', 20, 0.012)
        cyl(0.095, 0.08, 0.03, (2.385, 0.88, s * 0.64), licht, 'x', 20, 0.006)
        box((0.03, 0.05, 0.14), (2.36, 0.735, s * 0.64), plain((0.85, 0.42, 0.08), ao=0.3), bevel=0.01)
    # Kabine
    profile([(-0.44, 0.48), (-0.44, 1.16), (1.02, 1.16), (1.02, 0.48)], 1.72, (0, 0, 0), lack, bevel=0.025)
    z0, z1 = 0.86, 0.73
    v = []
    for s in (-1, 1):
        v += [(-0.43, 1.15, s * z0), (1.0, 1.15, s * z0), (0.6, 1.72, s * z1), (-0.3, 1.74, s * z1)]
    hull(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], lack, bevel=0.035)
    profile([(-0.36, 1.725), (-0.33, 1.79), (0.1, 1.815), (0.5, 1.795), (0.66, 1.715)], 1.5, (0, 0, 0), weiss, bevel=0.03, segs=3)  # Dach

    def feld(p, q, r, t, mat, k0=0.12, k1=0.88, h0=0.12, h1=0.86, out=0.012):
        """Scheibe in ein schräges Viereck p q (unten) r t (oben) einsetzen"""
        p, q, r, t = (Vector(x) for x in (p, q, r, t))
        nn = (q - p).cross(t - p).normalized() * out

        def at(u, w):
            return p.lerp(q, u).lerp(t.lerp(r, u), w)
        c = [at(k0, h0), at(k1, h0), at(k1, h1), at(k0, h1)]
        hull([x + nn for x in c] + [x - nn for x in c], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], mat, smooth=False)
        tube([x + nn for x in c], 0.014, schwarz, 5, True)
        return at, nn
    at, nn = feld((1.0, 1.15, z0), (1.0, 1.15, -z0), (0.6, 1.72, -z1), (0.6, 1.72, z1), scheibe, 0.06, 0.94, 0.09, 0.9)
    for u in (0.32, 0.7):  # Wischer
        a, c = at(u, 0.07) + nn * 2, at(u + 0.2, 0.36) + nn * 2
        tube([a, c], 0.008, schwarz, 4)
    feld((-0.43, 1.15, -z0), (-0.43, 1.15, z0), (-0.3, 1.74, z1), (-0.3, 1.74, -z1), scheibe, 0.12, 0.88, 0.24, 0.84)
    feld((-0.43, 1.15, z0), (1.0, 1.15, z0), (0.6, 1.72, z1), (-0.3, 1.74, z1), scheibe, 0.09, 0.9, 0.1, 0.84)
    # rechte Tür (feste Seite): Blech, Fuge, Griff, Spiegel; links sitzt die bewegliche Tür
    box((1.04, 0.6, 0.035), (0.5, 0.82, 0.865), lack, bevel=0.012)
    box((1.04, 0.05, 0.02), (0.5, 0.95, 0.888), weiss, bevel=0.006)
    box((0.14, 0.03, 0.03), (0.12, 1.06, 0.895), chrom, bevel=0.008)
    for s in (-1, 1):
        tube([(0.98, 1.17, s * 0.86), (0.98, 1.3, s * 1.0), (0.98, 1.42, s * 1.02)], 0.011, stahl, 6)
        box((0.035, 0.2, 0.15), (0.985, 1.42, s * 1.04), schwarz, bevel=0.015)
        box((0.01, 0.17, 0.12), (0.966, 1.42, s * 1.04), glass((0.55, 0.6, 0.62), (0.3, 0.32, 0.3)), bevel=0.003)
        box((1.42, 0.05, 0.16), (0.28, 0.43, s * 0.88), stahl, bevel=0.012)  # Trittbrett
    # Ladefläche: Seitenwände mit Radkasten, Stirnwand, Heckklappe, Rillenboden
    seite = [(-2.36, 0.56), (-2.36, 1.27), (-0.5, 1.27), (-0.5, 0.5)] + bogen(RX)
    for s in (-1, 1):
        profile(seite, 0.07, (0, 0, s * 0.865), lack, bevel=0.012)
        box((1.92, 0.05, 0.12), (-1.43, 1.285, s * 0.86), lack, bevel=0.02)
        box((1.86, 0.05, 0.02), (-1.43, 1.0, s * 0.905), weiss, bevel=0.006)
        tube([(x, y, s * 0.905) for x, y in bogen(RX, 0.475, 12)], 0.022, lack, 6)
        profile([(RX + math.cos(a) * 0.5, 0.42 + math.sin(a) * 0.5) for a in [PI * k / 10 for k in range(11)]], 0.2, (0, 0, s * 0.74), lack, bevel=0.01)
        box((0.04, 0.2, 0.1), (-2.385, 0.98, s * 0.84), plain((0.62, 0.06, 0.05), ao=0.3), bevel=0.01)
        box((0.04, 0.07, 0.1), (-2.386, 0.85, s * 0.84), licht, bevel=0.008)
    box((0.06, 0.5, 1.68), (-0.53, 1.04, 0), lack, bevel=0.012)
    box((0.06, 0.52, 1.6), (-2.34, 1.0, 0), lack, bevel=0.018)
    box((0.02, 0.22, 1.2), (-2.375, 1.02, 0), lack, bevel=0.01)
    text("TALBACH", 0.13, (-2.39, 1.02, 0), weiss, (0, -PI / 2, 0), 0.003)
    box((1.85, 0.05, 1.66), (-1.43, 0.8, 0), stahl, bevel=0.0)
    for k in range(9):
        box((1.8, 0.018, 0.06), (-1.43, 0.833, -0.64 + k * 0.16), stahl, bevel=0.005)
    # Stoßstangen, Rahmen, Auspuff, Anhängerkupplung, Kennzeichen
    for x, s in ((2.44, 1), (-2.46, -1)):
        profile([(-0.05, -0.08), (-0.05, 0.08), (0.04 * s + 0.0, 0.06), (0.04 * s, -0.06)] if s > 0 else [(0.05, -0.08), (0.05, 0.08), (-0.04, 0.06), (-0.04, -0.06)], 1.86, (x, 0.58, 0), chrom, bevel=0.012)
        box((0.012, 0.11, 0.46), (x + s * 0.05, 0.6, 0.0), plain((0.88, 0.87, 0.82), 0.12), bevel=0.003)
        text("TB  H 417", 0.085, (x + s * 0.058, 0.6, 0.0), schwarz, (0, s * PI / 2, 0), 0.002)
        for z in (-0.55, 0.55):
            box((0.18, 0.06, 0.06), (x - s * 0.12, 0.56, z), stahl, bevel=0.005)
    for s in (-1, 1):
        box((4.5, 0.12, 0.08), (0, 0.5, s * 0.42), stahl, bevel=0.01)
    for x in (FX, RX):
        cyl(0.05, 0.05, 1.5, (x, 0.38, 0), stahl, 'z', 8)
    ball((0.13, 0.13, 0.13), (RX, 0.38, 0.1), stahl, 10)
    tube([(0.8, 0.4, 0.5), (-1.0, 0.36, 0.5), (-1.9, 0.36, 0.62), (-2.42, 0.36, 0.64)], 0.032, metal((0.35, 0.3, 0.26), 0.8), 8)
    box((0.22, 0.05, 0.08), (-2.55, 0.44, 0), stahl, bevel=0.01)
    ball((0.035, 0.035, 0.035), (-2.63, 0.49, 0), chrom, 8)
    tube([(0.95, 1.19, 0.7), (0.93, 1.6, 0.74), (0.86, 2.02, 0.8)], 0.005, stahl, 4)  # Antenne
    for s in (-1, 1):  # Schmutzfänger
        box((0.02, 0.26, 0.24), (RX - 0.5, 0.36, s * 0.8), gummi, bevel=0.004)
    # Ladung: Plane mit Falten über Kisten, Seil, Werkzeugkiste, Ersatzrad
    plane = cloth((0.25, 0.34, 0.2))

    def tuch(u, w):
        x = -2.2 + u * 0.95
        z = -0.1 + w * 0.8
        k = max(abs(u - 0.5), abs(w - 0.5)) * 2
        y = 1.3 - max(0.0, k - 0.62) ** 1.15 * 1.45
        y += 0.03 * math.sin(u * 11 + w * 4) + 0.02 * math.sin(w * 17 - u * 5)
        return (x + 0.03 * math.sin(w * 13), max(y, 0.86), z)
    sheet(tuch, 16, 14, plane, 0.012)
    for zz in (0.12, 0.48):
        tube([tuch(i / 16, (zz + 0.1) / 0.8) for i in range(17)], 0.011, cloth((0.7, 0.64, 0.5)), 5)
    box((0.62, 0.26, 0.3), (-1.75, 0.97, -0.52), paint((0.55, 0.14, 0.09), 0.4), bevel=0.012)
    box((0.62, 0.02, 0.31), (-1.75, 1.08, -0.52), paint((0.45, 0.11, 0.08), 0.4), bevel=0.005)
    tube(arc((-1.75, 1.1, -0.52), 0.09, 0, PI, 8), 0.011, stahl, 6)
    cyl(0.36, 0.36, 0.2, (-0.95, 0.94, 0.42), gummi, 'y', 20, 0.05)
    cyl(0.19, 0.19, 0.205, (-0.95, 0.94, 0.42), weiss, 'y', 16, 0.02)
    # Tür links: Gelenk an der A-Säule (wie camp.gd door)
    start("tuer", (1.04, 0, -0.93))
    box((1.02, 0.62, 0.05), (0.52, 0.83, -0.9), lack, bevel=0.016)
    box((1.02, 0.05, 0.02), (0.52, 0.95, -0.93), weiss, bevel=0.006)
    feld((1.0, 1.15, -0.9), (0.03, 1.15, -0.9), (0.03, 1.69, -0.775), (0.62, 1.69, -0.775), scheibe, 0.05, 0.95, 0.03, 0.95)
    box((0.14, 0.03, 0.03), (0.16, 1.06, -0.94), chrom, bevel=0.008)
    # Rad: Mitte im Ursprung, Achse z, Radkappe nach +z
    for nm, _r in (("reifen", 0), ("felge", 1)):
        start(nm, (6.0 + _r * 2, 0, 0))
        ox = 6.0 + _r * 2
        if _r == 0:
            cyl(0.33, 0.33, 0.25, (ox, 0, 0), gummi, 'z', 28, 0.02)
            cyl(0.38, 0.38, 0.2, (ox, 0, 0), gummi, 'z', 28, 0.045)
            for k in range(28):
                a = math.tau * k / 28
                for s in (-1, 1):
                    box((0.05, 0.022, 0.09), (ox + math.cos(a) * 0.383, math.sin(a) * 0.383, s * 0.052), gummi, (0, 0, a + PI / 2 + s * 0.25), bevel=0.004)
        else:
            for s in (-1, 1):
                cyl(0.225, 0.225, 0.03, (ox, 0, s * 0.125), weiss, 'z', 24, 0.012)
                cyl(0.11, 0.08, 0.05, (ox, 0, s * 0.145), chrom, 'z', 16, 0.012) if s > 0 else cyl(0.08, 0.11, 0.05, (ox, 0, s * 0.145), chrom, 'z', 16, 0.012)
                for k in range(5):
                    a = math.tau * k / 5
                    cyl(0.018, 0.018, 0.02, (ox + math.cos(a) * 0.155, math.sin(a) * 0.155, s * 0.142), stahl, 'z', 6)
    # Kanister (eigener Knoten, wird genommen)
    start("kanister", (6.0, 0, 3.0))
    kan = paint((0.62, 0.13, 0.08), 0.35)
    box((0.16, 0.34, 0.28), (6.0, 0, 3.0), kan, bevel=0.03)
    for s in (-1, 1):
        box((0.015, 0.03, 0.3), (6.0 + s * 0.08, 0, 3.0), kan, (s * 0.85, 0, 0), bevel=0.005)
        box((0.015, 0.03, 0.3), (6.0 + s * 0.08, 0, 3.0), kan, (-s * 0.85, 0, 0), bevel=0.005)
    for k in (-0.045, 0, 0.045):
        tube([(6.0 + k, 0.165, 2.92), (6.0 + k, 0.21, 2.95), (6.0 + k, 0.21, 3.05), (6.0 + k, 0.165, 3.08)], 0.01, kan, 6)
    cyl(0.025, 0.025, 0.06, (6.0, 0.19, 3.12), stahl, 'y', 10, 0.004, rot=(0.5, 0, 0))
    return 2048


# ================================================================ Stromerzeuger (Mitte unten = Ursprung)
def generator():
    start("generator")
    gelb = paint((0.86, 0.62, 0.1), 0.4, ground=0.2)
    rohr = paint((0.13, 0.13, 0.14), 0.35, ground=0.2)
    alu = metal((0.5, 0.5, 0.5), 0.3)
    schwarz = plain((0.06, 0.06, 0.065))
    for z in (-0.27, 0.27):  # Rohrrahmen
        tube([(-0.43, 0.06, z), (-0.43, 0.68, z), (-0.38, 0.75, z), (0.38, 0.75, z), (0.43, 0.68, z), (0.43, 0.06, z), (0.36, 0.03, z), (-0.36, 0.03, z)], 0.02, rohr, 8, True)
    for x, y in ((-0.43, 0.4), (0.43, 0.4), (-0.3, 0.75), (0.3, 0.75), (-0.33, 0.03), (0.33, 0.03)):
        cyl(0.017, 0.017, 0.54, (x, y, 0), rohr, 'z', 8)
    box((0.62, 0.17, 0.46), (0, 0.65, 0), gelb, bevel=0.05)  # Tank
    cyl(0.05, 0.05, 0.05, (0.12, 0.75, 0.05), schwarz, 'y', 14, 0.008)
    cyl(0.03, 0.03, 0.03, (-0.15, 0.735, 0.08), alu, 'y', 12)
    box((0.02, 0.09, 0.3), (0.312, 0.66, 0), schwarz, bevel=0.004)
    # Motor mit Kühlrippen, Seilzug, Vergaser, Auspuff
    box((0.26, 0.24, 0.3), (-0.2, 0.26, 0.0), alu, bevel=0.02)
    for k in range(6):
        box((0.3, 0.012, 0.34), (-0.2, 0.36 + k * 0.03, 0.0), alu, bevel=0.0)
    cyl(0.17, 0.17, 0.07, (-0.2, 0.28, 0.2), gelb, 'z', 20, 0.02)
    for k in range(10):
        a = math.tau * k / 10
        box((0.075, 0.012, 0.012), (-0.2 + math.cos(a) * 0.09, 0.28 + math.sin(a) * 0.09, 0.238), schwarz, (0, 0, a), bevel=0.0)
    cyl(0.04, 0.04, 0.03, (-0.2, 0.28, 0.245), schwarz, 'z', 12, 0.005)
    box((0.09, 0.025, 0.03), (-0.09, 0.4, 0.25), schwarz, bevel=0.01)
    cyl(0.14, 0.14, 0.32, (0.17, 0.27, 0.0), alu, 'x', 18, 0.02)
    for k in range(5):
        cyl(0.147, 0.147, 0.012, (0.07 + k * 0.05, 0.27, 0.0), schwarz, 'x', 18)
    box((0.22, 0.16, 0.13), (-0.2, 0.42, -0.24), metal((0.33, 0.29, 0.26), 0.8), bevel=0.03)
    tube([(-0.28, 0.42, -0.3), (-0.36, 0.44, -0.33), (-0.42, 0.44, -0.34)], 0.02, metal((0.3, 0.26, 0.22), 0.9), 8)
    # Schalttafel mit Steckdosen
    box((0.28, 0.24, 0.05), (0.24, 0.3, 0.26), schwarz, bevel=0.012)
    for x in (0.17, 0.3):
        cyl(0.036, 0.036, 0.025, (x, 0.26, 0.29), plain((0.12, 0.2, 0.42)), 'z', 14, 0.005)
        cyl(0.024, 0.024, 0.03, (x, 0.26, 0.291), schwarz, 'z', 12)
    cyl(0.03, 0.03, 0.02, (0.17, 0.36, 0.29), plain((0.85, 0.84, 0.78)), 'z', 14, 0.004)
    box((0.03, 0.04, 0.02), (0.3, 0.36, 0.29), plain((0.7, 0.1, 0.06)), bevel=0.004)
    tube([(0.17, 0.26, 0.3), (0.18, 0.2, 0.4), (0.26, 0.03, 0.46), (0.45, 0.012, 0.42), (0.62, 0.012, 0.2), (0.66, 0.012, -0.1)], 0.013, plain((0.75, 0.32, 0.06)), 6)
    for x in (-0.3, 0.3):  # Räder / Füße
        cyl(0.09, 0.09, 0.05, (x, 0.09, -0.33), schwarz, 'z', 14, 0.012)
    return 512


# ================================================================ Ausrüstungskiste 1,2 × 0,7 × 0,7 (Mitte im Ursprung)
def kiste():
    start("kiste")
    holz = wood((0.5, 0.36, 0.2), 0.45, ground=-0.35)
    blech = metal((0.24, 0.25, 0.25), 0.55)
    seil = cloth((0.62, 0.54, 0.38))
    for k in range(4):
        y = -0.255 + k * 0.15
        for s in (-1, 1):
            box((1.16, 0.142, 0.03), (0, y, s * 0.325), holz, bevel=0.006)
            box((0.03, 0.142, 0.62), (s * 0.565, y, 0), holz, bevel=0.006)
    box((1.1, 0.03, 0.62), (0, -0.33, 0), holz)
    for s in (-1, 1):
        for x in (-0.5, 0.5):
            box((0.09, 0.62, 0.025), (x, -0.03, s * 0.35), holz, bevel=0.006)
        for x in (-0.42, 0.42):
            box((0.1, 0.05, 0.72), (x, -0.345, 0), holz, bevel=0.006)
    for k in range(5):  # Deckel
        box((1.2, 0.032, 0.138), (0, 0.312, -0.284 + k * 0.142), holz, bevel=0.007)
    for x in (-0.4, 0.4):
        box((0.09, 0.028, 0.7), (x, 0.336, 0), holz, bevel=0.006)
    for x in (-1, 1):
        for z in (-1, 1):
            box((0.12, 0.12, 0.012), (x * 0.545, 0.24, z * 0.366), blech, bevel=0.003)
            box((0.012, 0.12, 0.12), (x * 0.585, 0.24, z * 0.31), blech, bevel=0.003)
        tube([(x * 0.585, 0.12, -0.14), (x * 0.63, 0.04, -0.1), (x * 0.645, 0.0, 0), (x * 0.63, 0.04, 0.1), (x * 0.585, 0.12, 0.14)], 0.015, seil, 7)
        for z in (-0.14, 0.14):
            ball((0.03, 0.03, 0.03), (x * 0.59, 0.12, z), seil, 8)
    for x in (-0.28, 0.28):
        box((0.06, 0.13, 0.014), (x, 0.25, 0.372), blech, bevel=0.003)
        cyl(0.012, 0.012, 0.07, (x, 0.29, 0.38), blech, 'x', 8)
    text("FORST TALBACH", 0.085, (0, 0.03, 0.341), plain((0.08, 0.07, 0.06), dirt=0), depth=0.0005)
    text("Nr. 7", 0.07, (0, -0.1, 0.341), plain((0.08, 0.07, 0.06), dirt=0), depth=0.0005)
    return 1024


# ================================================================ Holzstapel (Mitte am Boden)
def holzstapel():
    start("stapel")
    rinde = wood((0.31, 0.27, 0.225), 0.55)
    schnitt = wood((0.66, 0.5, 0.32), 0.25)
    for z in (-0.42, 0.42):
        box((1.25, 0.08, 0.09), (0, 0.05, z), rinde, bevel=0.01)
    for x in (-0.5, 0.5):
        for z in (-0.68, 0.68):
            cyl(0.03, 0.025, 0.95, (x, 0.44, z), rinde, 'y', 7, rot=(0.06 * (1 if z > 0 else -1), 0, 0))
    y = 0.16
    for row in range(5):
        n = 7 - row % 2 - (1 if row == 4 else 0) * 2
        for i in range(n):
            z = (i - (n - 1) * 0.5) * 0.185
            r = random.uniform(0.085, 0.105)
            jx = random.uniform(-0.05, 0.05)
            if random.random() < 0.35:
                cyl(r * 0.9, r * 0.85, 1.02, (jx, y, z), rinde, 'x', 11, 0.004)
                for s in (-1, 1):
                    cyl(r * 0.8, r * 0.8, 0.01, (jx + s * 0.512, y, z), schnitt, 'x', 11)
            else:
                split_log(r * 1.35, 1.02 + random.uniform(-0.06, 0.04), (jx, y - r * 0.5, z), (0, PI / 2, 0), rinde, schnitt)
        y += 0.145
    # lose Scheite davor
    split_log(0.12, 0.5, (-0.35, 0.02, 0.98), (0, 0.5, 0), rinde, schnitt)
    split_log(0.11, 0.48, (0.2, 0.02, 1.02), (0, 1.9, 0), rinde, schnitt)
    return 1024


# ================================================================ Camp-Kleinkram, jedes Teil eigener Knoten
def camp():
    rinde = wood((0.31, 0.27, 0.225), 0.55, ground=0.0)
    schnitt = wood((0.66, 0.5, 0.32), 0.25)
    brett = wood((0.5, 0.38, 0.24), 0.5)
    eisen = metal((0.2, 0.2, 0.2), 0.5)
    stahl = metal((0.5, 0.5, 0.5), 0.35)
    schwarz = plain((0.07, 0.07, 0.07))
    # Bank: halbierter Stamm auf zwei Klötzen
    start("bank", (0, 0, 0))
    n = 9
    halb = [(math.cos(PI + PI * k / n) * 0.2, math.sin(PI + PI * k / n) * 0.17) for k in range(n + 1)]
    profile(halb, 1.7, (0, 0.44, 0), rinde, (0, PI / 2, 0), 0.008)
    box((1.68, 0.02, 0.37), (0, 0.445, 0), schnitt, bevel=0.006)
    for x in (-0.58, 0.58):
        cyl(0.15, 0.14, 0.3, (x, 0.13, 0), rinde, 'y', 11, 0.01)
    # Hackklotz mit Axt, Spänen, Scheiten
    start("klotz", (5, 0, 0))
    cyl(0.3, 0.27, 0.46, (5, 0.21, 0), rinde, 'y', 16, 0.012)
    cyl(0.255, 0.255, 0.02, (5, 0.44, 0), schnitt, 'y', 16)
    for k in range(14):
        a, r = random.uniform(0, math.tau), random.uniform(0.32, 0.8)
        box((random.uniform(0.05, 0.12), 0.012, 0.03), (5 + math.cos(a) * r, 0.012, math.sin(a) * r), schnitt, (random.uniform(-0.2, 0.2), a * 3, 0.1), bevel=0.002)
    split_log(0.13, 0.36, (5.5, 0.03, 0.25), (0, 0.9, 0), rinde, schnitt)
    split_log(0.12, 0.36, (5.42, 0.03, -0.35), (0, 2.6, 0), rinde, schnitt)
    stiel = [(5.02, 0.5, 0.02), (4.88, 0.62, 0.04), (4.7, 0.76, 0.05), (4.52, 0.93, 0.05), (4.44, 1.03, 0.055)]
    tube(stiel, [0.018, 0.016, 0.016, 0.018, 0.024], wood((0.62, 0.45, 0.26), 0.2), 8)
    profile([(-0.05, -0.02), (-0.045, 0.045), (0.05, 0.03), (0.13, 0.07), (0.135, -0.075), (0.05, -0.03)], 0.03, (5.03, 0.475, 0.02), paint((0.5, 0.1, 0.07), 0.5), (0, 0, -0.85), 0.006)
    # Dreibein mit Kessel (steht über dem Feuer)
    start("dreibein", (10, 0, 0))
    for k in range(3):
        a = math.tau * k / 3 + 0.4
        tube([(10 + math.cos(a) * 0.85, 0, math.sin(a) * 0.85), (10 + math.cos(a) * 0.02, 1.72, math.sin(a) * 0.02), (10 - math.cos(a) * 0.07, 1.88, -math.sin(a) * 0.07)], 0.018, eisen, 7)
    ball((0.05, 0.04, 0.05), (10, 1.72, 0), eisen, 8)
    tube([(10, 1.7, 0), (10, 1.42, 0)], 0.007, eisen, 5)
    tube(arc((10, 1.19, 0), 0.17, 0, PI, 10), 0.008, eisen, 5)
    cyl(0.13, 0.18, 0.13, (10, 1.06, 0), schwarz, 'y', 18, 0.02)
    cyl(0.18, 0.17, 0.12, (10, 1.17, 0), schwarz, 'y', 18, 0.012)
    cyl(0.175, 0.1, 0.03, (10, 1.245, 0), schwarz, 'y', 18, 0.008)
    ball((0.02, 0.02, 0.02), (10, 1.275, 0), eisen, 8)
    # Klappstuhl mit Stoffsitz
    start("stuhl", (15, 0, 0))
    stoff = cloth((0.2, 0.28, 0.2))
    for s in (-1, 1):
        x = 15 + s * 0.26
        tube([(x, 0.02, 0.24), (x, 0.42, -0.22)], 0.013, stahl, 7)
        tube([(x, 0.02, -0.26), (x, 0.42, 0.22)], 0.013, stahl, 7)
        tube([(x, 0.42, -0.22), (x, 0.92, -0.36)], 0.013, stahl, 7)
        box((0.045, 0.025, 0.44), (x, 0.64, -0.02), wood((0.45, 0.3, 0.17), 0.3), bevel=0.008)
        tube([(x, 0.42, 0.22), (x, 0.63, 0.18)], 0.011, stahl, 6)
    for z, y in ((0.24, 0.02), (-0.26, 0.02)):
        tube([(14.74, y, z), (15.26, y, z)], 0.012, stahl, 6)
    sheet(lambda u, w: (14.74 + u * 0.52, 0.43 - math.sin(u * PI) * 0.05, -0.22 + w * 0.44), 6, 5, stoff, 0.01)
    sheet(lambda u, w: (14.74 + u * 0.52, 0.6 + w * 0.3, -0.27 - w * 0.085 - math.sin(u * PI) * 0.045), 6, 4, stoff, 0.01)
    # Petroleumlaterne (Glas leuchtet im Spiel über einen eigenen Lichtpunkt)
    start("laterne", (20, 0, 0))
    rot = paint((0.45, 0.1, 0.07), 0.45)
    cyl(0.085, 0.08, 0.055, (20, 0.03, 0), rot, 'y', 16, 0.01)
    cyl(0.05, 0.035, 0.05, (20, 0.08, 0), rot, 'y', 14, 0.006)
    ball((0.052, 0.07, 0.052), (20, 0.165, 0), plain((0.98, 0.8, 0.5), 0.05, ao=0.0, edge=0, dirt=0), 12)
    cyl(0.05, 0.03, 0.05, (20, 0.255, 0), rot, 'y', 14, 0.006)
    cyl(0.028, 0.04, 0.03, (20, 0.29, 0), rot, 'y', 12, 0.005)
    for s in (-1, 1):
        tube([(20 + s * 0.075, 0.04, 0), (20 + s * 0.092, 0.12, 0), (20 + s * 0.088, 0.22, 0), (20 + s * 0.045, 0.27, 0)], 0.007, rot, 6)
    tube(arc((20, 0.24, 0), 0.095, 0.1, PI - 0.1, 10), 0.004, stahl, 5)
    # Pfosten mit Haken für die Laterne
    start("pfosten", (25, 0, 0))
    cyl(0.055, 0.045, 1.9, (25, 0.9, 0), rinde, 'y', 9, 0.006)
    tube([(25, 1.7, 0), (25.18, 1.78, 0), (25.3, 1.74, 0), (25.31, 1.69, 0)], 0.012, eisen, 6)
    tube([(25.0, 1.45, 0), (25.17, 1.76, 0)], 0.01, eisen, 5)
    # Tisch: Bretterplatte, Emailletasse, Topf, Karte, Büchse
    start("tisch", (30, 0, 0))
    for k in range(5):
        box((1.15, 0.03, 0.13), (30 + random.uniform(-0.01, 0.01), 0.7, -0.27 + k * 0.135), brett, bevel=0.006)
    for x in (-0.42, 0.42):
        box((0.05, 0.04, 0.62), (30 + x, 0.665, 0), brett, bevel=0.006)
        for s in (-1, 1):
            tube([(30 + x, 0.66, -s * 0.24), (30 + x, 0.0, s * 0.28)], 0.022, brett, 6)
    box((0.86, 0.04, 0.04), (30, 0.34, 0), brett, bevel=0.005)
    blau = plain((0.16, 0.24, 0.36), 0.12)
    cyl(0.043, 0.045, 0.085, (30.38, 0.757, 0.12), blau, 'y', 14, 0.004)
    tube(arc((30.43, 0.757, 0.12), 0.026, -PI / 2, PI / 2, 6), 0.006, blau, 5)
    cyl(0.1, 0.11, 0.13, (30.1, 0.78, -0.13), blau, 'y', 18, 0.01)
    cyl(0.112, 0.05, 0.025, (30.1, 0.857, -0.13), blau, 'y', 18, 0.005)
    ball((0.016, 0.016, 0.016), (30.1, 0.88, -0.13), schwarz, 8)
    papier = plain((0.78, 0.73, 0.58), 0.12, dirt=0.2)
    sheet(lambda u, w: (29.5 + u * 0.44 + w * 0.05, 0.719 + 0.006 * math.sin(u * 14) + 0.015 * max(0, u - 0.8), -0.12 + w * 0.32 - u * 0.05), 10, 6, papier, 0.002)
    for k in range(3):
        cyl(0.038, 0.038, 0.1, (29.6 + k * 0.085, 0.765, -0.24 + 0.02 * k), [plain((0.55, 0.2, 0.1), 0.2), metal((0.6, 0.6, 0.58), 0.3), plain((0.3, 0.38, 0.2), 0.2)][k], 'y', 14, 0.004)
    box((0.19, 0.012, 0.024), (29.86, 0.722, 0.2), schwarz, (0, 0.5, 0), bevel=0.004)
    box((0.15, 0.004, 0.028), (29.99, 0.72, 0.13), stahl, (0, 0.5, 0), bevel=0.001)
    # Kühlbox und Wasserkanister
    start("kuehlbox", (35, 0, 0))
    box((0.56, 0.3, 0.34), (35, 0.16, 0), paint((0.2, 0.32, 0.4), 0.15, ground=0.0), bevel=0.03)
    box((0.58, 0.07, 0.36), (35, 0.34, 0), paint((0.82, 0.8, 0.74), 0.15), bevel=0.02)
    tube([(34.72, 0.3, 0.12), (34.68, 0.42, 0), (34.72, 0.3, -0.12)], 0.01, stahl, 6)
    tube([(35.28, 0.3, 0.12), (35.32, 0.42, 0), (35.28, 0.3, -0.12)], 0.01, stahl, 6)
    box((0.05, 0.08, 0.02), (35, 0.31, 0.185), stahl, bevel=0.004)
    kw = plain((0.62, 0.66, 0.6), 0.15, ground=0.05)
    box((0.2, 0.34, 0.28), (35.52, 0.17, 0.02), kw, (0, 0.3, 0), bevel=0.035)
    tube([(35.45, 0.33, 0.0), (35.47, 0.4, 0.0), (35.57, 0.4, 0.04), (35.59, 0.33, 0.04)], 0.014, kw, 6)
    # Wäscheleine: Seil, kariertes Hemd, Decke, Handtuch
    start("leine", (42, 0, 0))
    seil = cloth((0.62, 0.56, 0.44))

    def lh(x):
        return 1.82 - 0.16 * (1 - (x / 2.1) ** 2)
    for s in (-1, 1):
        cyl(0.045, 0.035, 2.0, (42 + s * 2.1, 0.95, 0), rinde, 'y', 8, rot=(0, 0, -s * 0.05))
        tube([(42 + s * 2.15, 1.82, 0), (42 + s * 2.9, 0.02, 0)], 0.006, seil, 4)
    tube([(42 - 2.1 + 4.2 * k / 14, lh(-2.1 + 4.2 * k / 14), 0) for k in range(15)], 0.007, seil, 5)

    def tuch(x0, wd, ln, sw):
        return lambda u, w: (42 + x0 + u * wd, lh(x0 + u * wd) - w * ln, sw * w * math.sin(u * 9 + x0 * 3) * 0.05 + 0.03 * w * math.sin(u * 4))
    sheet(tuch(-1.55, 1.15, 1.05, 1.0), 14, 8, cloth((0.42, 0.13, 0.1), (0.1, 0.1, 0.1)), 0.012)
    sheet(tuch(-0.12, 0.55, 0.72, 0.8), 9, 6, cloth((0.68, 0.64, 0.54)), 0.01)
    hemd = cloth((0.2, 0.28, 0.4), (0.6, 0.58, 0.5))
    sheet(tuch(0.78, 0.55, 0.78, 0.9), 9, 7, hemd, 0.014)
    for x, k in ((0.78, -1), (1.33, 1)):
        sheet(lambda u, w: (42 + x + k * (0.02 + w * 0.17) + (u - 0.5) * 0.17, lh(x) - 0.03 - w * 0.55 - (0.05 * abs(u - 0.5)), 0.02 * math.sin(w * 5) + 0.012), 3, 6, hemd, 0.016)
    for x in (-1.5, -0.98, -0.45, -0.08, 0.38, 0.82, 1.28):
        box((0.014, 0.075, 0.02), (42 + x, lh(x) - 0.005, 0), schnitt, bevel=0.002)
    return 2048


# ================================================================ Bauwagen außen (Koordinaten von cabin.gd)
LEN, WID, HGT, FY, T = 6.4, 2.5, 2.3, 0.6, 0.08
DX, DW, DH = 1.6, 0.9, 1.95
WINS = ((-1.6, 1), (0.1, 1), (-1.5, -1))
WY = FY + 1.45


def wagen():
    start("aussen")
    weiss = wood((0.46, 0.38, 0.28), 0.3, paint=(0.8, 0.78, 0.7))
    rot = wood((0.4, 0.3, 0.22), 0.3, paint=(0.42, 0.11, 0.08))
    gruen = wood((0.4, 0.3, 0.2), 0.3, paint=(0.18, 0.3, 0.22))
    dunkel = paint((0.12, 0.12, 0.125), 0.6, ground=0.25)
    gummi = plain((0.08, 0.08, 0.085), ground=0.25)
    felge = paint((0.42, 0.12, 0.08), 0.45, ground=0.25)
    blech = metal((0.36, 0.37, 0.38), 0.55)
    holz = wood((0.44, 0.33, 0.22), 0.6, ground=0.1)
    # Fahrgestell: Längsträger, Achsen mit Blattfedern, Räder, Deichsel
    for s in (-1, 1):
        box((LEN - 0.3, 0.14, 0.09), (0, FY - 0.19, s * 0.72), dunkel, bevel=0.012)
    for k in range(6):
        box((0.08, 0.1, 1.5), (-2.7 + k * 1.08, FY - 0.18, 0), dunkel, bevel=0.008)
    for x in (-2.2, 2.2):
        cyl(0.045, 0.045, 2.2, (x, 0.38, 0), dunkel, 'z', 10)
        for s in (-1, 1):
            z = s * 1.08
            for k in range(3):
                box((0.8 - k * 0.2, 0.018, 0.07), (x, 0.41 - k * 0.02, s * 0.8), dunkel, bevel=0.003)
            cyl(0.38, 0.38, 0.2, (x, 0.38, z), gummi, 'z', 24, 0.045)
            cyl(0.24, 0.24, 0.205, (x, 0.38, z), felge, 'z', 20, 0.012)
            cyl(0.17, 0.17, 0.215, (x, 0.38, z), dunkel, 'z', 18, 0.01)
            cyl(0.075, 0.06, 0.06, (x, 0.38, z + s * 0.12), felge, 'z', 12, 0.01)
            for k in range(6):
                a = math.tau * k / 6
                cyl(0.015, 0.015, 0.02, (x + math.cos(a) * 0.12, 0.38 + math.sin(a) * 0.12, z + s * 0.112), blech, 'z', 6)
            box((0.24, 0.18, 0.22), (x + 0.47, 0.09, z), holz, bevel=0.012)  # Unterlegkeile
    for s in (-1, 1):
        tube([(-LEN / 2, FY - 0.19, s * 0.62), (-LEN / 2 - 1.25, 0.42, s * 0.04)], 0.04, dunkel, 8)
    cyl(0.05, 0.05, 0.14, (-LEN / 2 - 1.3, 0.42, 0), dunkel, 'y', 10, 0.01)
    cyl(0.03, 0.03, 0.42, (-LEN / 2 - 1.1, 0.21, 0), blech, 'y', 8)
    box((0.22, 0.05, 0.22), (-LEN / 2 - 1.1, 0.03, 0), holz)
    # Eckleisten, Sockel, Traufe
    for x in (-1, 1):
        for z in (-1, 1):
            box((0.09, HGT + 0.04, 0.03), (x * (LEN / 2 - 0.035), FY + HGT / 2, z * (WID / 2 + 0.012)), weiss, bevel=0.006)
            box((0.03, HGT + 0.04, 0.09), (x * (LEN / 2 + 0.012), FY + HGT / 2, z * (WID / 2 - 0.035)), weiss, bevel=0.006)
        box((0.03, 0.12, WID + 0.04), (x * (LEN / 2 + 0.014), FY + HGT - 0.03, 0), weiss, bevel=0.006)
    for z in (-1, 1):
        box((LEN + 0.06, 0.12, 0.03), (0, FY + HGT - 0.03, z * (WID / 2 + 0.014)), weiss, bevel=0.006)
        box((LEN + 0.04, 0.09, 0.025), (0, FY - 0.02, z * (WID / 2 + 0.012)), weiss, bevel=0.005)
    # Dach: Blechstöße als Bögen, Rinne, Ofenrohr mit Hut
    rw, rh, y0 = WID / 2 + 0.12, 0.55, FY + HGT
    for k in range(8):
        x = -LEN / 2 - 0.12 + k * (LEN + 0.24) / 7
        tube([(x, y0 + math.sin(a) * (rh + 0.004), math.cos(a) * (rw + 0.004)) for a in [PI * i / 16 for i in range(17)]], 0.018, blech, 5)
    for s in (-1, 1):
        tube([(-LEN / 2 - 0.15, y0 - 0.01, s * (rw + 0.03)), (LEN / 2 + 0.15, y0 - 0.03, s * (rw + 0.03))], 0.035, blech, 7)
    tube([(LEN / 2 + 0.13, y0 - 0.04, -rw - 0.03), (LEN / 2 + 0.1, y0 - 0.25, -WID / 2 - 0.05), (LEN / 2 + 0.06, 0.35, -WID / 2 - 0.05)], 0.03, blech, 7)
    # Fenster außen: Rahmen, Sprosse, Sims, Läden
    for x, s in WINS:
        z = s * (WID / 2 + 0.02)
        for k in (-1, 1):
            box((0.07, 0.84, 0.045), (x + k * 0.485, WY, z), weiss, bevel=0.008)
            box((1.04, 0.07, 0.045), (x, WY + k * 0.385, z), weiss, bevel=0.008)
            lx = x + k * 0.635
            for j in range(3):
                box((0.075, 0.84, 0.022), (lx - 0.079 + j * 0.079, WY, z), gruen, bevel=0.005)
            for j in (-0.27, 0.27):
                box((0.23, 0.07, 0.02), (lx, WY + j, z + s * 0.018), gruen, bevel=0.004)
            box((0.5, 0.05, 0.018), (lx, WY, z + s * 0.018), gruen, (0, 0, k * 1.16), bevel=0.004)
        box((0.035, 0.76, 0.03), (x, WY, z), weiss, bevel=0.005)
        box((0.86, 0.03, 0.03), (x, WY + 0.08, z), weiss, bevel=0.005)
        box((1.16, 0.045, 0.13), (x, WY - 0.44, z + s * 0.04), weiss, bevel=0.01)
        # innen: Rahmen und Vorhänge
        zi = s * (WID / 2 - T * 2 - 0.012)
        for k in (-1, 1):
            box((0.05, 0.8, 0.03), (x + k * 0.475, WY, zi), holz, bevel=0.006)
            box((1.0, 0.05, 0.03), (x, WY + k * 0.375, zi), holz, bevel=0.006)
        box((0.025, 0.72, 0.022), (x, WY, zi + s * 0.005), holz, bevel=0.004)
        box((1.06, 0.03, 0.09), (x, WY - 0.41, zi - s * 0.03), holz, bevel=0.006)
        tube([(x - 0.62, WY + 0.45, zi - s * 0.05), (x + 0.62, WY + 0.45, zi - s * 0.05)], 0.009, blech, 6)
        vor = cloth((0.5, 0.36, 0.22), (0.62, 0.56, 0.42))
        for k in (-1, 1):
            sheet(lambda u, w: (x + k * (0.6 - u * (0.2 - 0.05 * math.sin(w * PI))), WY + 0.45 - w * 0.86, zi - s * (0.05 + 0.022 * math.sin(u * 22))), 12, 6, vor, 0.006)
    # Türrahmen, Vordach, Lampe, Schild, Stufen
    for k in (-1, 1):
        box((0.08, DH + 0.08, 0.05), (DX + k * (DW / 2 + 0.04), FY + DH / 2 + 0.02, WID / 2 + 0.015), weiss, bevel=0.008)
    box((DW + 0.2, 0.09, 0.05), (DX, FY + DH + 0.05, WID / 2 + 0.015), weiss, bevel=0.008)
    for i in range(3):
        y, z = FY - 0.15 - i * 0.18, WID / 2 + 0.2 + i * 0.3
        for j in (-1, 1):
            box((DW + 0.06, 0.045, 0.14), (DX, y, z + j * 0.077), holz, bevel=0.008)
    for k in (-1, 1):
        box((0.045, 0.16, 1.2), (DX + k * (DW / 2 - 0.06), 0.24, WID / 2 + 0.52), holz, (0.54, 0, 0), bevel=0.006)
    tube([(DX + 0.56, 0.0, WID / 2 + 0.95), (DX + 0.56, 0.95, WID / 2 + 0.95), (DX + 0.56, 1.45, WID / 2 + 0.05)], 0.02, holz, 7)
    box((0.95, 0.24, 0.03), (-0.75, FY + HGT - 0.23, WID / 2 + 0.03), wood((0.36, 0.26, 0.17), 0.2), bevel=0.01)
    creme = plain((0.85, 0.8, 0.64), 0.1, dirt=0.1)
    text("FORSTAMT", 0.1, (-0.75, FY + HGT - 0.175, WID / 2 + 0.048), creme, depth=0.002)
    text("TALBACH  7", 0.085, (-0.75, FY + HGT - 0.285, WID / 2 + 0.048), creme, depth=0.002)
    tube([(2.35, FY + 1.98, WID / 2 + 0.02), (2.35, FY + 2.02, WID / 2 + 0.14), (2.35, FY + 1.95, WID / 2 + 0.2)], 0.012, dunkel, 6)
    cyl(0.11, 0.035, 0.07, (2.35, FY + 1.92, WID / 2 + 0.2), gruen, 'y', 16, 0.006)
    ball((0.035, 0.045, 0.035), (2.35, FY + 1.88, WID / 2 + 0.2), plain((0.95, 0.85, 0.6), 0.05, ao=0.0, dirt=0), 10)
    # Regentonne, Propangas, Besen, Schaufel an der Wand
    fass = paint((0.2, 0.3, 0.38), 0.75, ground=0.2)
    cyl(0.28, 0.28, 0.85, (LEN / 2 - 0.1, 0.43, -WID / 2 - 0.38), fass, 'y', 20, 0.015)
    for y in (0.04, 0.3, 0.58, 0.85):
        cyl(0.293, 0.293, 0.03, (LEN / 2 - 0.1, y, -WID / 2 - 0.38), fass, 'y', 20, 0.008)
    grau = paint((0.42, 0.44, 0.42), 0.5, ground=0.15)
    cyl(0.15, 0.15, 0.45, (-LEN / 2 - 0.32, 0.27, 0.62), grau, 'y', 16, 0.045)
    cyl(0.08, 0.08, 0.09, (-LEN / 2 - 0.32, 0.53, 0.62), grau, 'y', 12, 0.01)
    tube([(2.62, 0.05, WID / 2 + 0.3), (2.66, 1.5, WID / 2 + 0.05)], 0.016, holz, 7)
    box((0.22, 0.3, 0.02), (2.615, 0.14, WID / 2 + 0.29), blech, (-0.16, 0, 0), bevel=0.008)
    tube([(2.86, 0.3, WID / 2 + 0.24), (2.88, 1.55, WID / 2 + 0.05)], 0.013, holz, 7)
    box((0.3, 0.24, 0.05), (2.855, 0.18, WID / 2 + 0.26), wood((0.6, 0.48, 0.26), 0.1), (-0.15, 0, 0), bevel=0.01, long=1)
    # Türblatt: Gelenk links unten, z = Mitte des Blatts
    start("tuer", (12, 0, 0))
    for k in range(6):
        box((DW / 6 - 0.006, DH, 0.035), (12 + (k + 0.5) * DW / 6, DH / 2, 0), gruen, bevel=0.006)
    for s in (-1, 1):
        for y in (0.22, 1.02, DH - 0.2):
            box((DW - 0.06, 0.12, 0.02), (12 + DW / 2, y, s * 0.026), gruen, bevel=0.005)
        box((0.1, 0.96, 0.018), (12 + DW / 2, 0.62, s * 0.026), gruen, (0, 0, -0.78), bevel=0.004)
        box((0.26, 0.3, 0.012), (12 + DW / 2, 1.42, s * 0.02), glass((0.2, 0.24, 0.26), (0.04, 0.05, 0.055)), bevel=0.0)
        for k in (-1, 1):
            box((0.035, 0.36, 0.03), (12 + DW / 2 + k * 0.145, 1.42, s * 0.024), weiss, bevel=0.005)
            box((0.32, 0.035, 0.03), (12 + DW / 2, 1.42 + k * 0.165, s * 0.024), weiss, bevel=0.005)
        box((0.05, 0.2, 0.012), (12 + DW - 0.1, 1.0, s * 0.036), blech, bevel=0.004)
        tube([(12 + DW - 0.1, 1.03, s * 0.036), (12 + DW - 0.1, 1.03, s * 0.08), (12 + DW - 0.22, 1.02, s * 0.085)], 0.011, blech, 6)
        for y in (0.22, DH - 0.2):
            box((0.4, 0.045, 0.008), (12 + 0.2, y, s * 0.04), dunkel, bevel=0.002)
    return 2048


# ================================================================ Bauwagen innen
def einrichtung():
    start("innen")
    BZ = -WID / 2 + T * 2
    kiefer = wood((0.5, 0.34, 0.2), 0.2)
    dunkel = wood((0.3, 0.2, 0.13), 0.15)
    eisen = metal((0.14, 0.135, 0.13), 0.45)
    schwarz = plain((0.06, 0.06, 0.065))
    stahl = metal((0.5, 0.5, 0.5), 0.25)
    creme = plain((0.66, 0.62, 0.5), 0.15)
    papier = plain((0.74, 0.7, 0.58), 0.1, dirt=0.15)
    tinte = plain((0.16, 0.15, 0.14), 0.1, dirt=0)
    # Pritsche: Rahmen, Matratze, Karodecke mit Umschlag, Kissen, darunter Stiefel und Koffer
    zc = BZ + 0.4
    for s in (-1, 1):
        box((1.95, 0.1, 0.035), (-2.15, FY + 0.4, zc + s * 0.375), kiefer, bevel=0.008)
    for x in (-3.07, -1.2):
        box((0.05, 0.62 if x < -2 else 0.46, 0.05), (x, FY + (0.31 if x < -2 else 0.23), BZ + 0.05), dunkel, bevel=0.006)
        box((0.05, 0.62 if x < -2 else 0.46, 0.05), (x, FY + (0.31 if x < -2 else 0.23), BZ + 0.75), dunkel, bevel=0.006)
    box((0.03, 0.2, 0.7), (-3.07, FY + 0.56, zc), kiefer, bevel=0.006)
    box((1.85, 0.13, 0.7), (-2.13, FY + 0.5, zc), cloth((0.6, 0.57, 0.48)), bevel=0.045)
    karo = cloth((0.42, 0.13, 0.1), (0.1, 0.1, 0.1))
    sheet(lambda u, w: (-2.38 + u * 1.2, FY + 0.585 - max(0.0, w - 0.82) * 1.7 + 0.012 * math.sin(u * 13 + w * 5) + 0.008 * math.sin(w * 11), BZ + 0.05 + min(w, 0.84) * 0.86), 18, 14, karo, 0.022)
    sheet(lambda u, w: (-2.5 + u * 0.2, FY + 0.605 + 0.012 * math.sin(w * 9) - max(0.0, w - 0.82) * 1.0, BZ + 0.05 + min(w, 0.84) * 0.86), 4, 12, cloth((0.68, 0.65, 0.56)), 0.018)
    ball((0.21, 0.075, 0.27), (-2.8, FY + 0.63, zc), cloth((0.72, 0.69, 0.6)), 16)
    for x in (-1.5, -1.36):
        ball((0.055, 0.045, 0.14), (x, FY + 0.045, BZ + 0.62), plain((0.2, 0.13, 0.08)), 10)
        cyl(0.055, 0.06, 0.24, (x, FY + 0.16, BZ + 0.54), plain((0.2, 0.13, 0.08)), 'y', 12, 0.01)
    box((0.62, 0.2, 0.42), (-2.35, FY + 0.11, BZ + 0.45), plain((0.32, 0.2, 0.12)), bevel=0.02)
    for x in (-2.55, -2.15):
        box((0.035, 0.205, 0.43), (x, FY + 0.11, BZ + 0.45), schwarz, bevel=0.006)
    # Verbandskasten
    kr = paint((0.8, 0.78, 0.7), 0.1)
    box((0.34, 0.26, 0.1), (-2.85, FY + 1.3, BZ + 0.05), kr, bevel=0.014)
    rk = plain((0.6, 0.09, 0.07), 0.1, dirt=0.1)
    box((0.15, 0.045, 0.012), (-2.85, FY + 1.3, BZ + 0.102), rk, bevel=0.003)
    box((0.045, 0.15, 0.012), (-2.85, FY + 1.3, BZ + 0.102), rk, bevel=0.003)
    box((0.05, 0.02, 0.02), (-2.85, FY + 1.42, BZ + 0.105), stahl, bevel=0.003)
    # Schreibtisch mit Schubladen
    dx, dl, dd = 1.15, 2.5, 0.62
    dz = BZ + dd / 2
    for k in range(4):
        box((dl, 0.04, dd / 4 - 0.003), (dx, FY + 0.755, BZ + (k + 0.5) * dd / 4), kiefer, bevel=0.006)
    box((dl - 0.06, 0.08, 0.025), (dx, FY + 0.7, BZ + dd - 0.05), dunkel, bevel=0.004)
    box((0.5, 0.72, dd - 0.08), (dx - dl / 2 + 0.3, FY + 0.37, dz), dunkel, bevel=0.008)
    for k in range(3):
        box((0.44, 0.2, 0.02), (dx - dl / 2 + 0.3, FY + 0.14 + k * 0.225, BZ + dd - 0.032), kiefer, bevel=0.008)
        tube([(dx - dl / 2 + 0.24, FY + 0.14 + k * 0.225, BZ + dd - 0.02), (dx - dl / 2 + 0.25, FY + 0.14 + k * 0.225, BZ + dd + 0.005), (dx - dl / 2 + 0.35, FY + 0.14 + k * 0.225, BZ + dd + 0.005), (dx - dl / 2 + 0.36, FY + 0.14 + k * 0.225, BZ + dd - 0.02)], 0.007, stahl, 5)
    for z in (BZ + 0.05, BZ + dd - 0.06):
        box((0.055, 0.74, 0.055), (dx + dl / 2 - 0.05, FY + 0.37, z), dunkel, bevel=0.006)
    # Drehstuhl
    cx, cz = 0.9, dz + 0.66
    for k in range(5):
        a = math.tau * k / 5
        tube([(cx, FY + 0.09, cz), (cx + math.cos(a) * 0.24, FY + 0.05, cz + math.sin(a) * 0.24)], 0.016, eisen, 6)
        ball((0.025, 0.025, 0.025), (cx + math.cos(a) * 0.24, FY + 0.026, cz + math.sin(a) * 0.24), schwarz, 8)
    cyl(0.022, 0.022, 0.36, (cx, FY + 0.27, cz), eisen, 'y', 8)
    leder = plain((0.3, 0.17, 0.1), 0.3)
    box((0.44, 0.07, 0.42), (cx, FY + 0.48, cz), leder, bevel=0.028)
    box((0.4, 0.32, 0.055), (cx, FY + 0.82, cz + 0.22), leder, (0.12, 0, 0), bevel=0.024)
    tube([(cx, FY + 0.46, cz + 0.12), (cx, FY + 0.5, cz + 0.25), (cx, FY + 0.72, cz + 0.255)], 0.014, eisen, 6)
    # Funkstation: Gehäuse mit Blende, Skala, Knöpfen, Schlitzen, Mikrofon mit Schwanenhals, Kopfhörer
    ty = FY + 0.775
    oliv = paint((0.2, 0.23, 0.18), 0.12)
    box((0.46, 0.2, 0.3), (0.25, ty + 0.1, BZ + 0.19), oliv, bevel=0.012)
    box((0.43, 0.17, 0.008), (0.25, ty + 0.1, BZ + 0.342), schwarz, bevel=0.002)
    box((0.17, 0.055, 0.008), (0.2, ty + 0.14, BZ + 0.347), plain((0.86, 0.6, 0.24), 0.08, ao=0.2, dirt=0), bevel=0.002)
    for k in range(9):
        box((0.0025, 0.02 if k % 2 else 0.032, 0.002), (0.13 + k * 0.0175, ty + 0.135, BZ + 0.352), tinte, bevel=0)
    for k in range(4):
        r = (0.03, 0.019, 0.019, 0.024)[k]
        cyl(r, r * 0.9, 0.026, (0.09 + k * 0.09, ty + 0.06, BZ + 0.356), stahl if k in (0, 3) else creme, 'z', 14, 0.004)
        box((0.004, r * 0.8, 0.003), (0.09 + k * 0.09, ty + 0.06 + r * 0.4, BZ + 0.37), tinte, bevel=0)
    for k in range(6):
        box((0.3, 0.006, 0.02), (0.25, ty + 0.2, BZ + 0.08 + k * 0.035), schwarz, bevel=0)
    box((0.18, 0.22, 0.16), (-0.1, ty + 0.11, BZ + 0.13), oliv, bevel=0.01)
    cyl(0.068, 0.068, 0.012, (-0.1, ty + 0.11, BZ + 0.212), schwarz, 'z', 18, 0.003)
    for k in range(4):
        box((0.11 - abs(k - 1.5) * 0.02, 0.006, 0.006), (-0.1, ty + 0.074 + k * 0.024, BZ + 0.22), stahl, bevel=0)
    cyl(0.05, 0.042, 0.025, (0.0, ty + 0.012, BZ + 0.48), schwarz, 'y', 16, 0.005)
    tube([(0.0, ty + 0.02, BZ + 0.48), (0.0, ty + 0.13, BZ + 0.48), (0.015, ty + 0.19, BZ + 0.5)], 0.006, stahl, 6)
    ball((0.024, 0.032, 0.024), (0.02, ty + 0.215, BZ + 0.51), schwarz, 12)
    box((0.27, 0.016, 0.2), (0.42, ty + 0.008, BZ + 0.49), papier, (0, 0.15, 0), bevel=0.002)
    for k in range(7):
        box((0.2, 0.001, 0.004), (0.42, ty + 0.0175, BZ + 0.42 + k * 0.023), tinte, (0, 0.15, 0), bevel=0)
    # vier Röhrenmonitore: tiefe Haube, Rahmen um die Mattscheibe, Knöpfe (Schirme setzt das Spiel davor)
    for i in range(4):
        mx, my = 1.45 + (i % 2) * 0.42, ty + 0.17 + (i // 2) * 0.35
        hw, hh = 0.2, 0.165
        v = [(mx - hw, my - hh, BZ + 0.34), (mx + hw, my - hh, BZ + 0.34), (mx + hw, my + hh, BZ + 0.34), (mx - hw, my + hh, BZ + 0.34),
             (mx - hw * 0.72, my - hh * 0.9, BZ + 0.02), (mx + hw * 0.72, my - hh * 0.9, BZ + 0.02), (mx + hw * 0.72, my + hh * 0.7, BZ + 0.02), (mx - hw * 0.72, my + hh * 0.7, BZ + 0.02)]
        hull(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], creme, bevel=0.012)
        for s in (-1, 1):
            box((0.03, 0.33, 0.045), (mx + s * 0.183, my, BZ + 0.352), creme, bevel=0.008)
        box((0.4, 0.03, 0.045), (mx, my + 0.151, BZ + 0.352), creme, bevel=0.008)
        box((0.4, 0.045, 0.045), (mx, my - 0.139, BZ + 0.352), creme, bevel=0.008)
        for k in range(3):
            cyl(0.008, 0.008, 0.01, (mx + 0.08 + k * 0.03, my - 0.142, BZ + 0.378), schwarz, 'z', 8)
        box((0.05, 0.014, 0.002), (mx - 0.12, my - 0.142, BZ + 0.376), plain((0.62, 0.14, 0.08), dirt=0), bevel=0)
    box((0.45, 0.025, 0.16), (1.66, ty + 0.012, BZ + 0.48), creme, (0.04, 0, 0), bevel=0.006)
    for r in range(4):
        for k in range(12):
            box((0.027, 0.012, 0.025), (1.475 + k * 0.0335 + r * 0.004, ty + 0.03, BZ + 0.43 + r * 0.033), plain((0.42, 0.4, 0.34), 0.1), bevel=0.003)
    ta = plain((0.55, 0.16, 0.1), 0.1)
    cyl(0.036, 0.04, 0.09, (2.2, ty + 0.045, BZ + 0.45), ta, 'y', 14, 0.004)
    tube(arc((2.24, ty + 0.045, BZ + 0.45), 0.024, -PI / 2, PI / 2, 6), 0.006, ta, 5)
    # Wandbrett über Funk und Tisch: Bücher, Dosen, Funkgerät-Ersatz
    box((1.0, 0.03, 0.2), (0.9, FY + 1.93, BZ + 0.1), kiefer, bevel=0.006)
    for x in (0.5, 1.3):
        profile([(0, 0), (0, 0.16), (0.16, 0.16)], 0.025, (x, FY + 1.76, BZ + 0.0), dunkel, (0, -PI / 2, 0), 0.004)
    x = 0.45
    for k in range(9):
        w, h = random.uniform(0.025, 0.045), random.uniform(0.17, 0.24)
        box((w, h, 0.15), (x + w / 2, FY + 1.945 + h / 2, BZ + 0.1), plain(random.choice([(0.35, 0.12, 0.08), (0.14, 0.22, 0.18), (0.18, 0.2, 0.32), (0.45, 0.36, 0.2), (0.24, 0.16, 0.12)]), 0.2), (0, 0, 0.0 if k < 8 else -0.2), bevel=0.003, long=1)
        x += w + 0.003
    for k in range(4):
        cyl(0.04, 0.04, 0.11, (1.02 + k * 0.095, FY + 2.0, BZ + 0.1), [ta, stahl, plain((0.3, 0.38, 0.2)), plain((0.7, 0.56, 0.26))][k], 'y', 14, 0.004)
    # Karte des Tals (Funkplan) an der Wand
    box((0.5, 0.4, 0.004), (0.25, FY + 1.42, BZ + 0.004), papier, bevel=0)
    for k in range(4):
        tube([(0.25 + (0.05 + k * 0.045) * math.cos(a) * (1 + 0.18 * math.sin(a * 3 + k)) + 0.04, FY + 1.42 + (0.04 + k * 0.034) * math.sin(a), BZ + 0.0075) for a in [math.tau * j / 22 for j in range(22)]], 0.0016, plain((0.45, 0.33, 0.2), dirt=0), 3, True)
    tube([(0.03, FY + 1.3, BZ + 0.008), (0.12, FY + 1.36, BZ + 0.008), (0.2, FY + 1.34, BZ + 0.008), (0.33, FY + 1.5, BZ + 0.008), (0.46, FY + 1.56, BZ + 0.008)], 0.003, plain((0.5, 0.12, 0.08), dirt=0), 3)
    ball((0.045, 0.03, 0.003), (0.13, FY + 1.5, BZ + 0.007), plain((0.2, 0.32, 0.42), dirt=0), 10)
    for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        ball((0.009, 0.009, 0.006), (0.25 + sx * 0.23, FY + 1.42 + sy * 0.18, BZ + 0.01), rk, 6)
    # Ofen: gusseisern, Füße, Klappe mit Glutschlitzen, Platte, Kessel, Rohr mit Knie und Manschette, Holzkiste
    ox, oz = LEN / 2 - T * 2 - 0.32, WID / 2 - T * 2 - 0.32
    box((0.62, 0.02, 0.62), (ox, FY + 0.01, oz), stahl, bevel=0.004)
    box((0.46, 0.5, 0.46), (ox, FY + 0.38, oz), eisen, bevel=0.03)
    box((0.52, 0.035, 0.52), (ox, FY + 0.645, oz), eisen, bevel=0.012)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cyl(0.022, 0.03, 0.13, (ox + sx * 0.18, FY + 0.07, oz + sz * 0.18), eisen, 'y', 8)
    box((0.02, 0.27, 0.3), (ox - 0.237, FY + 0.4, oz), eisen, bevel=0.012)
    for k in range(4):
        box((0.008, 0.018, 0.2), (ox - 0.249, FY + 0.33 + k * 0.045, oz), plain((1.0, 0.42, 0.1), 0.2, ao=0, edge=0, dirt=0), bevel=0)
    tube([(ox - 0.25, FY + 0.42, oz + 0.12), (ox - 0.29, FY + 0.42, oz + 0.12), (ox - 0.29, FY + 0.36, oz + 0.12)], 0.009, stahl, 6)
    cyl(0.06, 0.06, 2.75, (ox, FY + 0.65 + 1.375, oz), eisen, 'y', 14)
    for y in (0.72, 1.5, 2.28):
        cyl(0.07, 0.07, 0.04, (ox, FY + y, oz), eisen, 'y', 14, 0.006)
    cyl(0.15, 0.03, 0.1, (ox, FY + 3.42, oz), eisen, 'y', 14, 0.004)
    em = plain((0.18, 0.28, 0.3), 0.1)
    ball((0.1, 0.075, 0.1), (ox - 0.12, FY + 0.73, oz - 0.12), em, 14)
    tube(arc((ox - 0.12, FY + 0.76, oz - 0.12), 0.09, 0.2, PI - 0.2, 8), 0.007, schwarz, 5)
    tube([(ox - 0.2, FY + 0.73, oz - 0.16), (ox - 0.26, FY + 0.79, oz - 0.19)], 0.014, em, 6)
    hk = (ox, oz - 0.62)
    for s in (-1, 1):
        box((0.44, 0.3, 0.02), (hk[0], FY + 0.16, hk[1] + s * 0.18), kiefer, bevel=0.005)
        box((0.02, 0.3, 0.36), (hk[0] + s * 0.21, FY + 0.16, hk[1]), kiefer, bevel=0.005)
    rinde = wood((0.31, 0.27, 0.225), 0.55)
    schnitt = wood((0.66, 0.5, 0.32), 0.25)
    for k in range(5):
        split_log(0.07, 0.38, (hk[0], FY + 0.24 + (k % 2) * 0.06, hk[1] - 0.12 + k * 0.06), (0, PI / 2 + 0.1 * (k - 2), 0), rinde, schnitt)
    # Westwand: Hakenleiste mit Wetterjacke, Hut, Seil
    wx = -LEN / 2 + T * 2
    box((0.03, 0.09, 1.0), (wx + 0.015, FY + 1.75, 0.45), kiefer, bevel=0.006)
    for z in (0.1, 0.45, 0.8):
        tube([(wx + 0.03, FY + 1.76, z), (wx + 0.09, FY + 1.74, z), (wx + 0.1, FY + 1.79, z)], 0.009, stahl, 6)
    jacke = cloth((0.34, 0.32, 0.17))
    sheet(lambda u, w: (wx + 0.05 + 0.07 * math.sin(u * PI) + 0.018 * math.sin(u * 16 + w * 2), FY + 1.74 - w * 0.78, 0.45 + (u - 0.5) * (0.2 + 0.34 * min(1.0, w * 3.5))), 16, 10, jacke, 0.03)
    for s in (-1, 1):
        tube([(wx + 0.08, FY + 1.62, 0.45 + s * 0.2), (wx + 0.085, FY + 1.35, 0.45 + s * 0.28), (wx + 0.09, FY + 1.08, 0.45 + s * 0.27)], [0.065, 0.058, 0.05], jacke, 9)
    ball((0.1, 0.07, 0.11), (wx + 0.13, FY + 1.79, 0.8), plain((0.26, 0.18, 0.11)), 12)
    cyl(0.18, 0.18, 0.012, (wx + 0.13, FY + 1.765, 0.8), plain((0.26, 0.18, 0.11)), 'y', 18, 0.004)
    tube([(wx + 0.09 + 0.012 * math.sin(k), FY + 1.58 + 0.17 * math.sin(k * 0.6), 0.1 + 0.085 * math.cos(k * 0.6)) for k in range(32)], 0.011, cloth((0.62, 0.52, 0.34)), 5)
    # Teppich mit Rand, Emailleschirm der Deckenlampe
    box((1.9, 0.014, 0.9), (-0.2, FY + 0.007, 0.22), cloth((0.36, 0.14, 0.1), (0.16, 0.13, 0.12)), bevel=0.0)
    for s in (-1, 1):
        box((0.06, 0.016, 0.9), (-0.2 + s * 0.88, FY + 0.008, 0.22), cloth((0.62, 0.52, 0.34)), bevel=0)
    ly = FY + HGT + 0.15
    cyl(0.17, 0.035, 0.1, (0, ly + 0.09, 0), plain((0.2, 0.32, 0.26), 0.1), 'y', 20, 0.0, cap=False)
    cyl(0.165, 0.03, 0.1, (0, ly + 0.088, 0), plain((0.9, 0.86, 0.72), 0.05, ao=0.2), 'y', 20, 0.0, cap=False)
    tube([(0, ly + 0.13, 0), (0, ly + 0.36, 0)], 0.008, schwarz, 5)
    return 2048


# ================================================================ Gewehr (Koordinaten von items.gd _rifle_model, sechsfach vergrößert gebaut)
def gewehr():
    K = 6.0
    start("gewehr")
    nuss = wood((0.33, 0.215, 0.13), 0.05)
    stahl = metal((0.2, 0.205, 0.215), 0.12)
    bruen = metal((0.13, 0.137, 0.15), 0.08)
    gummi = plain((0.075, 0.07, 0.07))

    def P(*a):
        return tuple(x * K for x in a)
    umriss = [(0.302, -0.1), (0.302, 0.028), (0.2, 0.024), (0.125, 0.016), (0.085, 0.0), (0.045, 0.004), (0.0, 0.012), (-0.3, 0.01), (-0.5, 0.008), (-0.512, -0.006),
              (-0.49, -0.026), (-0.42, -0.034), (-0.2, -0.044), (-0.06, -0.05), (0.02, -0.048), (0.036, -0.066), (0.056, -0.102), (0.09, -0.104), (0.096, -0.076), (0.14, -0.066), (0.2, -0.076)]
    profile([P(*q) for q in umriss], 0.046 * K, (0, 0, 0), nuss, (0, -PI / 2, 0), 0.013 * K, segs=4)
    box(P(0.05, 0.032, 0.012), P(0, 0.004, -0.5), bruen, bevel=0.004 * K)  # Vorderschaftabschluss
    for s in (-1, 1):  # Fischhaut an Griff und Vorderschaft: feine Rillen
        for k in range(7):
            box(P(0.003, 0.0022, 0.05), P(s * 0.0225, -0.05 - k * 0.0068, 0.062), nuss, (0.9, 0, 0), bevel=0)
            box(P(0.003, 0.0022, 0.13), P(s * 0.0226, -0.034 + k * 0.005, -0.34), nuss, (0.03, 0, 0), bevel=0)
    box(P(0.048, 0.132, 0.018), P(0, -0.036, 0.31), gummi, bevel=0.007 * K)
    # Systemhülse, Auswurf, Kammerbahn, Schrauben
    cyl(0.019 * K, 0.019 * K, 0.27 * K, P(0, 0.018, -0.17), stahl, 'z', 18, 0.003 * K)
    cyl(0.013 * K, 0.017 * K, 0.05 * K, P(0, 0.018, -0.01), stahl, 'z', 16, 0.003 * K)
    box(P(0.012, 0.014, 0.075), P(0.014, 0.024, -0.12), gummi, bevel=0.002 * K)
    box(P(0.03, 0.006, 0.26), P(0, 0.037, -0.17), stahl, bevel=0.002 * K)
    for z in (-0.02, -0.26):
        cyl(0.005 * K, 0.005 * K, 0.004 * K, P(0, -0.05 if z > -0.1 else -0.044, z), stahl, 'y', 10)
    # Abzugsbügel und Abzug
    tube([P(0, -0.046, 0.012), P(0, -0.066, 0.008), P(0, -0.074, -0.016), P(0, -0.066, -0.046), P(0, -0.048, -0.056)], 0.0032 * K, bruen, 8)
    tube([P(0, -0.044, -0.024), P(0, -0.056, -0.026), P(0, -0.066, -0.019)], 0.0028 * K, stahl, 6)
    # Lauf mit Kornsockel und Mündung
    cyl(0.0125 * K, 0.0098 * K, 0.6 * K, P(0, 0.022, -0.6), bruen, 'z', 16, rot=(PI, 0, 0))
    cyl(0.0115 * K, 0.0115 * K, 0.028 * K, P(0, 0.022, -0.89), stahl, 'z', 16, 0.002 * K)
    cyl(0.006 * K, 0.006 * K, 0.004 * K, P(0, 0.022, -0.905), gummi, 'z', 12)
    box(P(0.007, 0.012, 0.03), P(0, 0.034, -0.86), bruen, bevel=0.002 * K)
    # Zielfernrohr
    SY, SZ = 0.082, -0.16
    cyl(0.0165 * K, 0.0165 * K, 0.2 * K, P(0, SY, SZ), bruen, 'z', 20)
    cyl(0.026 * K, 0.0165 * K, 0.05 * K, P(0, SY, SZ - 0.125), bruen, 'z', 20)
    cyl(0.026 * K, 0.026 * K, 0.05 * K, P(0, SY, SZ - 0.175), bruen, 'z', 20, 0.002 * K)
    cyl(0.0165 * K, 0.022 * K, 0.025 * K, P(0, SY, SZ + 0.108), bruen, 'z', 20)
    cyl(0.022 * K, 0.022 * K, 0.055 * K, P(0, SY, SZ + 0.145), bruen, 'z', 20, 0.002 * K)
    cyl(0.0236 * K, 0.0236 * K, 0.016 * K, P(0, SY, SZ + 0.176), gummi, 'z', 20, 0.003 * K)
    for k in range(3):
        cyl(0.0228 * K, 0.0228 * K, 0.004 * K, P(0, SY, SZ + 0.13 + k * 0.009), gummi, 'z', 20)
    for a, q in (('y', (0, SY + 0.024, SZ + 0.01)), ('x', (0.024, SY, SZ + 0.01))):
        cyl(0.0105 * K, 0.0105 * K, 0.02 * K, P(*q), stahl, a, 16, 0.002 * K)
    for dz in (-0.065, 0.06):
        box(P(0.014, 0.03, 0.016), P(0, SY - 0.03, SZ + dz), stahl, bevel=0.002 * K)
        cyl(0.0195 * K, 0.0195 * K, 0.014 * K, P(0, SY, SZ + dz), stahl, 'z', 18, 0.002 * K)
        for s in (-1, 1):
            cyl(0.003 * K, 0.003 * K, 0.004 * K, P(s * 0.0195, SY, SZ + dz), gummi, 'x', 8)
    for y, z in ((-0.088, 0.22), (-0.046, -0.42)):
        tube([P(0.009 * math.cos(a), y + 0.009 * math.sin(a), z) for a in [math.tau * k / 12 for k in range(12)]], 0.0018 * K, stahl, 5, True)
    return 1024, 1 / K


for n in sys.argv[sys.argv.index("--") + 1:]:
    reset()
    import werkstatt
    random.seed(sum(map(ord, n)))
    print('  ' + n, flush=True)
    res = globals()[n]()
    os.makedirs(OUT, exist_ok=True)
    bake(n, *(res if isinstance(res, tuple) else (res,))[:1], OUT, *(res if isinstance(res, tuple) else ())[1:])

"""Trailer look-dev in Blender: the nebula as a real volume, lit from inside by its stars, and a camera move through it.

Look-dev only until Nick's rough storyboard arrives (docs/design/desk/ad-handoff.md, 6): no shot production. The
look board (docs/marketing/store/promo/look-*.png) is the reference: the app's own key colours, the night, round
white-hot stars, thin lines. Blender is Nick's Steam copy; run it headless from the repo root:

    B="$HOME/Library/Application Support/Steam/steamapps/common/Blender/Blender.app/Contents/MacOS/Blender"
    "$B" -b --factory-startup -P Tools/promo/blender/lookdev.py -- deep --res 960x540 --samples 64
    "$B" -b --factory-startup -P Tools/promo/blender/lookdev.py -- drop
    "$B" -b --factory-startup -P Tools/promo/blender/lookdev.py -- move --res 640x360 --samples 24 --frames 48

Shots: deep (look A: the bank, near wisps out of focus, a constellation), drop (look D: one gold star lighting the
cloud warm, its lines reaching out), move (deep, pushing in through the near wisps). wheel and orbit (look C) are
scaffolding that doesn't pass yet: see promo.md's look-dev section for why. Writes build/blender/<shot>-
<engine>.png, or build/blender/move/ frames, and prints each render's time. Keep renders small (disk).
"""
import argparse
import math
import os
import sys
import time

import bpy
from mathutils import Quaternion, Vector

ROOT = os.getcwd()
OUT = os.path.join(ROOT, "build", "blender")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ap = argparse.ArgumentParser()
ap.add_argument("shot", nargs="?", default="deep", choices=["deep", "drop", "move", "wheel", "orbit"])
ap.add_argument("--engine", default="cycles", choices=["cycles", "eevee"])
ap.add_argument("--res", default="960x540")
ap.add_argument("--samples", type=int, default=64)
ap.add_argument("--frames", type=int, default=48)
ap.add_argument("--view", default="AgX", choices=["AgX", "Standard", "Filmic"])
ap.add_argument("--tag", default="")
ap.add_argument("--set", action="append", default=[], help="name=value overrides for the shot, e.g. warp=6")
args = ap.parse_args(argv)
SET = {k: float(v) for k, v in (a.split("=") for a in args.set)}


def P(name, default):
    return SET.get(name, default)


def hexlin(h):
    """sRGB hex to linear RGBA, as Blender's shaders want."""
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin((h >> 16) & 255), lin((h >> 8) & 255), lin(h & 255), 1.0)


# The key colours on dark (KeyPaletteTable.swift, the A ring), the promo gold and the night.
KEY = {"1A": 0x0BC7A6, "2A": 0x68C36D, "3A": 0xA8B532, "4A": 0xD6A20A, "5A": 0xF28E42, "6A": 0xFB817A,
       "7A": 0xF37FB0, "8A": 0xDA87DE, "9A": 0xB296FF, "10A": 0x81A8FF, "11A": 0x22B8FB, "12A": 0x0DC1D0}
GOLD, NIGHT = 0xF7B83D, 0x05070D

scene = bpy.context.scene
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob, do_unlink=True)


# ---------------------------------------------------------------- node helpers

def sock(n, name, kind="RGBA", out=False):
    """A Mix node has a float, a vector and a colour socket under the same name; pick by type."""
    for so in (n.outputs if out else n.inputs):
        if so.name == name and so.type == kind:
            return so
    raise KeyError(name)


def node(nt, kind, **inputs):
    n = nt.nodes.new(kind)
    for k, v in inputs.items():
        if k.startswith("_"):
            setattr(n, k[1:], v)
        else:
            n.inputs[k].default_value = v
    return n


def link(nt, a, b):
    nt.links.new(a, b)


def math_node(nt, op, a, b=None, clamp=False):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = op
    n.use_clamp = clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            link(nt, v, n.inputs[i])
    return n.outputs[0]


def map_range(nt, v, f0, f1, t0, t1, smooth=True):
    n = nt.nodes.new("ShaderNodeMapRange")
    n.interpolation_type = "SMOOTHSTEP" if smooth else "LINEAR"
    n.clamp = True
    link(nt, v, n.inputs["Value"])
    n.inputs["From Min"].default_value, n.inputs["From Max"].default_value = f0, f1
    n.inputs["To Min"].default_value, n.inputs["To Max"].default_value = t0, t1
    return n.outputs["Result"]


def noise(nt, vec, scale, detail, rough, w=None):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.noise_dimensions = "3D"
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    if "Normalize" in n:  # older builds
        pass
    link(nt, vec, n.inputs["Vector"])
    return n


# ---------------------------------------------------------------- the sky

def make_world():
    world = bpy.data.worlds.new("Night")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    # Far stars: one in fifty Voronoi cells holds a star, its brightness from the cell's own random colour.
    layers = []
    for scale, keep, gain in ((170, 0.985, 2.2), (420, 0.975, 0.9)):
        v = nt.nodes.new("ShaderNodeTexVoronoi")
        v.voronoi_dimensions = "3D"
        v.inputs["Scale"].default_value = scale
        link(nt, tc.outputs["Generated"], v.inputs["Vector"])
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        link(nt, v.outputs["Color"], sep.inputs["Color"])
        pick = map_range(nt, sep.outputs["Red"], keep, 1.0, 0.0, 1.0, smooth=False)
        dot = map_range(nt, v.outputs["Distance"], 0.0, 0.16, 1.0, 0.0)
        layers.append(math_node(nt, "MULTIPLY", math_node(nt, "MULTIPLY", pick, dot), gain))
    stars = math_node(nt, "ADD", layers[0], layers[1])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "ADD"
    mix.inputs["Factor"].default_value = 1.0
    sock(mix, "A").default_value = hexlin(NIGHT)
    comb = nt.nodes.new("ShaderNodeCombineColor")
    for ch in ("Red", "Green", "Blue"):
        link(nt, stars, comb.inputs[ch])
    link(nt, comb.outputs["Color"], sock(mix, "B"))
    link(nt, sock(mix, "Result", out=True), bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0
    link(nt, bg.outputs["Background"], out.inputs["Surface"])


# ---------------------------------------------------------------- the nebula as a volume

def make_cloud(name, center, half, plane_n, band, ramp, density, glow, seed, fine=0.22, coarse=0.07, cut=0.42, warm=None,
               warp=0.0, rough=0.62, soft=0.45, gamma=1.0):
    """A cloud bank: fBm noise, kept to a soft slab round a tilted plane (so it reads as a bank, as look A's
    does, not a fog), coloured along its length by a ramp of key colours. It glows a little on its own (the
    app's nebula is lit gas) and scatters the stars' light, so a star sits in its own light."""
    bpy.ops.mesh.primitive_cube_add(size=2, location=center)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = half
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    pv = nt.nodes.new("ShaderNodeVolumePrincipled")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    p = geo.outputs["Position"]
    off = nt.nodes.new("ShaderNodeVectorMath")
    off.operation = "ADD"
    off.inputs[1].default_value = (seed * 17.3, seed * 5.1, seed * 11.7)
    link(nt, p, off.inputs[0])
    ps = off.outputs["Vector"]
    n_coarse = noise(nt, ps, coarse, 4, 0.5)
    wv = noise(nt, ps, coarse * 2.2, 3, 0.5)
    wc = nt.nodes.new("ShaderNodeVectorMath")
    wc.operation = "SUBTRACT"
    link(nt, wv.outputs["Color"], wc.inputs[0])
    wc.inputs[1].default_value = (0.5, 0.5, 0.5)
    ws = nt.nodes.new("ShaderNodeVectorMath")
    ws.operation = "MULTIPLY_ADD"
    link(nt, wc.outputs["Vector"], ws.inputs[0])
    ws.inputs[1].default_value = (warp, warp, warp)
    link(nt, ps, ws.inputs[2])
    n_fine = noise(nt, ws.outputs["Vector"], fine, 6, rough)
    # Distance from the bank's plane, warped by the coarse noise so its edges billow.
    rel = nt.nodes.new("ShaderNodeVectorMath")
    rel.operation = "SUBTRACT"
    link(nt, p, rel.inputs[0])
    rel.inputs[1].default_value = center
    dotn = nt.nodes.new("ShaderNodeVectorMath")
    dotn.operation = "DOT_PRODUCT"
    link(nt, rel.outputs["Vector"], dotn.inputs[0])
    dotn.inputs[1].default_value = Vector(plane_n).normalized()
    d = math_node(nt, "ABSOLUTE", dotn.outputs["Value"])
    warp = math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", n_coarse.outputs["Fac"], 0.5), band * 1.6)
    slab = map_range(nt, math_node(nt, "ADD", d, warp), 0.0, band, 1.0, 0.0)
    # The box's own edges fade out too, so no face of the domain ever shows.
    loc = nt.nodes.new("ShaderNodeTexCoord")
    ab = nt.nodes.new("ShaderNodeVectorMath")
    ab.operation = "ABSOLUTE"
    link(nt, loc.outputs["Generated"], ab.inputs[0])
    gen = nt.nodes.new("ShaderNodeVectorMath")  # Generated is 0..1; centre it
    gen.operation = "SUBTRACT"
    link(nt, loc.outputs["Generated"], gen.inputs[0])
    gen.inputs[1].default_value = (0.5, 0.5, 0.5)
    ab2 = nt.nodes.new("ShaderNodeVectorMath")
    ab2.operation = "ABSOLUTE"
    link(nt, gen.outputs["Vector"], ab2.inputs[0])
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    link(nt, ab2.outputs["Vector"], sep.inputs["Vector"])
    edge = math_node(nt, "MAXIMUM", math_node(nt, "MAXIMUM", sep.outputs["X"], sep.outputs["Y"]), sep.outputs["Z"])
    box = map_range(nt, edge, 0.32, 0.5, 1.0, 0.0)
    shape = math_node(nt, "MULTIPLY", slab, box)
    lump = math_node(nt, "ADD", math_node(nt, "MULTIPLY", n_fine.outputs["Fac"], 0.75), math_node(nt, "MULTIPLY", n_coarse.outputs["Fac"], 0.5))
    field = math_node(nt, "POWER", map_range(nt, math_node(nt, "MULTIPLY", lump, shape), cut, cut + soft, 0.0, 1.0), gamma)
    # Colour along the bank (x, warped), through the ramp's key colours.
    sx = nt.nodes.new("ShaderNodeSeparateXYZ")
    link(nt, ps, sx.inputs["Vector"])
    along = math_node(nt, "ADD", math_node(nt, "SUBTRACT", sx.outputs["X"], seed * 17.3 + center[0]),
                      math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", n_coarse.outputs["Fac"], 0.5), half[0] * 0.9))
    t = map_range(nt, along, -half[0], half[0], 0.0, 1.0, smooth=False)
    cr = nt.nodes.new("ShaderNodeValToRGB")
    els = cr.color_ramp.elements
    for i, (pos, key) in enumerate(ramp):
        e = els[i] if i < len(els) else els.new(pos)
        e.position = pos
        e.color = hexlin(KEY[key]) if key in KEY else hexlin(key)
    link(nt, t, cr.inputs["Fac"])
    colour = cr.outputs["Color"]
    if warm:  # look D: warm the cloud near the gold star
        wc, wr = warm
        dv = nt.nodes.new("ShaderNodeVectorMath")
        dv.operation = "DISTANCE"
        link(nt, p, dv.inputs[0])
        dv.inputs[1].default_value = wc
        wf = map_range(nt, dv.outputs["Value"], 0.0, wr, 1.0, 0.0)
        mx = nt.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        link(nt, wf, mx.inputs["Factor"])
        link(nt, colour, sock(mx, "A"))
        sock(mx, "B").default_value = hexlin(GOLD)
        colour = sock(mx, "Result", out=True)
    link(nt, colour, pv.inputs["Color"])
    link(nt, colour, pv.inputs["Emission Color"])
    link(nt, math_node(nt, "MULTIPLY", field, density), pv.inputs["Density"])
    link(nt, math_node(nt, "MULTIPLY", field, glow), pv.inputs["Emission Strength"])
    pv.inputs["Anisotropy"].default_value = 0.35
    pv.inputs["Absorption Color"].default_value = (0.0, 0.0, 0.0, 1)
    link(nt, pv.outputs["Volume"], out.inputs["Volume"])
    ob.data.materials.append(mat)
    ob.visible_shadow = True
    return ob


# ---------------------------------------------------------------- stars and lines

def star_material(name, colour, strength, blend=0.35):
    """White-hot to the key colour at the limb, as the map draws its stars."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = blend
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    link(nt, lw.outputs["Facing"], mx.inputs["Factor"])
    sock(mx, "A").default_value = (1, 1, 1, 1)
    sock(mx, "B").default_value = colour
    link(nt, sock(mx, "Result", out=True), em.inputs["Color"])
    em.inputs["Strength"].default_value = strength
    link(nt, em.outputs["Emission"], out.inputs["Surface"])
    return mat


def add_star(pos, key, r=0.16, light=150.0, strength=24.0, light_r=0.3, blend=0.35):
    colour = hexlin(KEY[key]) if key in KEY else hexlin(key)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=pos, segments=24, ring_count=12)
    ob = bpy.context.active_object
    ob.data.materials.append(star_material(f"star-{key}", colour, strength, blend))
    ob.visible_shadow = False
    if light:
        ld = bpy.data.lights.new(f"light-{key}", "POINT")
        ld.color = colour[:3]
        ld.energy = light
        ld.shadow_soft_size = light_r
        lo = bpy.data.objects.new(f"light-{key}", ld)
        lo.location = pos
        scene.collection.objects.link(lo)
    return ob


def add_line(a, b, key, bend=0.18, radius=0.018, strength=3.0):
    a, b = Vector(a), Vector(b)
    mid = (a + b) / 2
    d = b - a
    side = d.cross(Vector((0, -1, 0))).normalized()  # bend in the picture plane
    mid += side * d.length * bend
    cu = bpy.data.curves.new("line", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 2
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(1)
    p0, p1 = sp.bezier_points
    p0.co, p1.co = a, b
    p0.handle_left_type = p0.handle_right_type = p1.handle_left_type = p1.handle_right_type = "FREE"
    p0.handle_right = a + (mid - a) * 0.66
    p1.handle_left = b + (mid - b) * 0.66
    p0.handle_left, p1.handle_right = a, b
    ob = bpy.data.objects.new("line", cu)
    scene.collection.objects.link(ob)
    colour = hexlin(KEY[key]) if key in KEY else hexlin(key)
    mat = bpy.data.materials.new("line")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = colour
    em.inputs["Strength"].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    link(nt, em.outputs["Emission"], out.inputs["Surface"])
    cu.materials.append(mat)
    ob.visible_shadow = False
    return ob


# ---------------------------------------------------------------- the shots

def camera(loc, look_at, lens=35, focus=None, fstop=0.18, roll=0.0):
    cd = bpy.data.cameras.new("cam")
    cd.lens = lens
    co = bpy.data.objects.new("cam", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = loc
    co.rotation_euler = ((Vector(look_at) - Vector(loc)).to_track_quat("-Z", "Y") @ Quaternion((0, 0, 1), math.radians(roll))).to_euler()
    if focus:
        cd.dof.use_dof = True
        cd.dof.focus_distance = focus
        cd.dof.aperture_fstop = fstop
    return co


def shot_deep():
    make_cloud("bank", (0, 14, 0), (40, 16, 22), (-0.42, 0.15, 1.0), P("band", 12.0),
               [(0.0, "8A"), (0.16, "9A"), (0.36, "10A"), (0.58, "11A"), (0.8, "12A"), (1.0, "1A")],
               density=P("density", 0.14), glow=P("glow", 0.016), seed=1, coarse=P("coarse", 0.05), cut=P("cut", 0.46), warp=P("warp", 14.0),
               fine=P("fine", 0.26), soft=P("soft", 0.25), gamma=P("gamma", 1.6), rough=P("rough", 0.7))
    make_cloud("wisps", (2, -21, -1), (26, 3, 14), (-0.3, 0.0, 1.0), 5.0,
               [(0.0, "10A"), (0.6, "11A"), (1.0, "12A")],
               density=P("wdensity", 0.25), glow=P("wglow", 0.03), seed=4, fine=0.3, cut=P("wcut", 0.5), warp=P("warp", 14.0))
    # The far haze: one more scale, dim, mostly violet and blue, so the bank has something behind it.
    make_cloud("haze", (-4, 48, 4), (70, 12, 40), (-0.2, 0.0, 1.0), P("hband", 22.0),
               [(0.0, "8A"), (0.35, "9A"), (0.7, "10A"), (1.0, "12A")],
               density=P("hdensity", 0.02), glow=P("hglow", 0.006), seed=9, fine=0.09, coarse=0.03, cut=P("hcut", 0.38),
               warp=P("warp", 14.0) * 2, soft=0.5, gamma=1.3)
    c = Vector((0, P("cy", 3), 2.2))
    pts = []
    for i, (ang, rr) in enumerate(((90, 5.6), (162, 6.4), (234, 5.0), (306, 5.4), (18, 6.0))):
        a = math.radians(ang)
        pts.append(c + Vector((math.cos(a) * rr * 1.15, math.sin(a) * 1.5, math.sin(a) * rr * 0.62)))
    keys = ["11A", "10A", "10A", "12A", "12A"]
    if not P("stars", 1):  # --set stars=0: the cloud alone, as a plate (the icon's nebula, Tools/icon/round3_icon.py)
        return camera((0, -30, 0), (0, P("cy", 3), 1.2), lens=P("lens", 35), focus=30 + P("cy", 3) + 0.5, fstop=0.18)
    for i, pt in enumerate(pts):
        add_star(pt, keys[i], r=0.2 if i == 0 else 0.13, light=P("light", 2400) * (1 if i == 0 else 0.4), strength=30 if i == 0 else 18)
    for i in range(5):
        add_line(pts[i], pts[(i + 1) % 5], keys[i], bend=-0.08, radius=P("lr", 0.009), strength=P("ls", 1.6))
    return camera((0, -30, 0), (0, P("cy", 3), 1.2), lens=35, focus=30 + P("cy", 3) + 0.5, fstop=0.18)


def shot_drop():
    """Look D, the drop: one gold star off centre, the cloud behind it lit warm against the cool sky, a few lines
    reaching out. Never a sunburst: lines few and uneven, most of them leaving one side (a radial gold star read
    as religious to Nick, twice)."""
    g = Vector((P("gx", 5.0), 9, 0.8))
    make_cloud("bank", (2, 14, 0), (40, 16, 22), (0.25, 0.2, 1.0), P("band", 13.0),
               [(0.0, "8A"), (0.25, "9A"), (0.55, "10A"), (0.8, "11A"), (1.0, "12A")],
               density=P("density", 0.13), glow=P("glow", 0.014), seed=7, coarse=0.05, fine=0.26, cut=P("cut", 0.46),
               soft=0.25, gamma=1.6, rough=0.7, warp=14.0, warm=(g, P("warm", 10.0)))
    make_cloud("haze", (-4, 48, 4), (70, 12, 40), (-0.2, 0.0, 1.0), 22.0,
               [(0.0, "8A"), (0.35, "9A"), (0.7, "10A"), (1.0, "12A")],
               density=0.02, glow=0.006, seed=9, fine=0.09, coarse=0.03, cut=0.38, warp=28.0, soft=0.5, gamma=1.3)
    add_star(g, GOLD, r=0.3, light=P("glight", 3200), strength=40, light_r=0.6)
    for ang, rr, key in ((168, 15.0, "3A"), (203, 10.5, "2A"), (138, 8.0, "4A"), (238, 12.5, "6A"), (28, 6.5, "5A")):
        a = math.radians(ang)
        p = g + Vector((math.cos(a) * rr * 1.25, math.sin(a) * 2.0, math.sin(a) * rr * 0.7))
        add_star(p, key, r=0.11, light=90, strength=16)
        add_line(g, p, GOLD, bend=0.07, radius=P("lr", 0.009), strength=P("ls", 1.4))
    return camera((0, -26, 0), (1.2, 9, 0.6), lens=35, focus=35.0, fstop=0.22)


def make_wheel_cloud(ri, ro, ramp_keys, density, glow, seed=3, cut=0.42, soft=0.3, gamma=1.5, warp=3.0):
    """The Wheel's cloud: an annulus in the wheel's plane, coloured by angle through the twelve key colours, so
    each key's stars sit in their own colour. Built in local units (scale applied), read in object space."""
    rm, w = (ri + ro) / 2, (ro - ri) / 2
    bpy.ops.mesh.primitive_cube_add(size=2, location=(0, 0, 0))
    ob = bpy.context.active_object
    ob.name = "wheel-cloud"
    ob.scale = (ro + 2, ro + 2, 2.2)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mat = bpy.data.materials.new("wheel-cloud")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    pv = nt.nodes.new("ShaderNodeVolumePrincipled")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    q = tc.outputs["Object"]
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    link(nt, q, sep.inputs["Vector"])
    r = math_node(nt, "SQRT", math_node(nt, "ADD", math_node(nt, "MULTIPLY", sep.outputs["X"], sep.outputs["X"]),
                                        math_node(nt, "MULTIPLY", sep.outputs["Y"], sep.outputs["Y"])))
    off = nt.nodes.new("ShaderNodeVectorMath")
    off.operation = "ADD"
    off.inputs[1].default_value = (seed * 17.3, seed * 5.1, seed * 11.7)
    link(nt, q, off.inputs[0])
    ps = off.outputs["Vector"]
    n_coarse = noise(nt, ps, 0.18, 3, 0.5)
    wv = noise(nt, ps, 0.35, 3, 0.5)
    wc = nt.nodes.new("ShaderNodeVectorMath")
    wc.operation = "SUBTRACT"
    link(nt, wv.outputs["Color"], wc.inputs[0])
    wc.inputs[1].default_value = (0.5, 0.5, 0.5)
    ws = nt.nodes.new("ShaderNodeVectorMath")
    ws.operation = "MULTIPLY_ADD"
    link(nt, wc.outputs["Vector"], ws.inputs[0])
    ws.inputs[1].default_value = (warp, warp, warp)
    link(nt, ps, ws.inputs[2])
    n_fine = noise(nt, ws.outputs["Vector"], 0.7, 6, 0.68)
    wob = math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", n_coarse.outputs["Fac"], 0.5), w * 1.4)
    ring = map_range(nt, math_node(nt, "ABSOLUTE", math_node(nt, "SUBTRACT", math_node(nt, "ADD", r, wob), rm)), 0.0, w, 1.0, 0.0)
    thick = map_range(nt, math_node(nt, "ABSOLUTE", sep.outputs["Z"]), 0.0, 1.1, 1.0, 0.0)
    lump = math_node(nt, "ADD", math_node(nt, "MULTIPLY", n_fine.outputs["Fac"], 0.8), math_node(nt, "MULTIPLY", n_coarse.outputs["Fac"], 0.45))
    field = math_node(nt, "POWER", map_range(nt, math_node(nt, "MULTIPLY", lump, math_node(nt, "MULTIPLY", ring, thick)), cut, cut + soft, 0.0, 1.0), gamma)
    ang = math_node(nt, "ARCTAN2", sep.outputs["Y"], sep.outputs["X"])
    t = math_node(nt, "FRACT", math_node(nt, "ADD", math_node(nt, "DIVIDE", ang, 2 * math.pi), 1.0))
    cr = nt.nodes.new("ShaderNodeValToRGB")
    els = cr.color_ramp.elements
    stops = [(i / 12, ramp_keys[i]) for i in range(12)] + [(1.0, ramp_keys[0])]
    for i, (pos, key) in enumerate(stops):
        e = els[i] if i < len(els) else els.new(pos)
        e.position = pos
        e.color = hexlin(KEY[key])
    link(nt, t, cr.inputs["Fac"])
    link(nt, cr.outputs["Color"], pv.inputs["Color"])
    link(nt, cr.outputs["Color"], pv.inputs["Emission Color"])
    link(nt, math_node(nt, "MULTIPLY", field, density), pv.inputs["Density"])
    link(nt, math_node(nt, "MULTIPLY", field, glow), pv.inputs["Emission Strength"])
    pv.inputs["Anisotropy"].default_value = 0.35
    link(nt, pv.outputs["Volume"], out.inputs["Volume"])
    ob.data.materials.append(mat)
    return ob


def add_circle(radius, key, strength, wire=0.008):
    cu = bpy.data.curves.new("ring", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = wire
    sp = cu.splines.new("POLY")
    n = 160
    sp.points.add(n - 1)
    for i in range(n):
        a = 2 * math.pi * i / n
        sp.points[i].co = (math.cos(a) * radius, math.sin(a) * radius, 0, 1)
    sp.use_cyclic_u = True
    ob = bpy.data.objects.new("ring", cu)
    scene.collection.objects.link(ob)
    mat = bpy.data.materials.new("ring")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = hexlin(KEY[key]) if key in KEY else hexlin(key)
    em.inputs["Strength"].default_value = strength
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    link(nt, em.outputs["Emission"], o.inputs["Surface"])
    cu.materials.append(mat)
    ob.visible_shadow = False
    return ob


WHEEL_TARGET = (P("tx", 3.5), P("ty", -4.5), P("tz", -0.8))


def shot_wheel():
    """Look C, the Wheel: the twelve keys round a ring of cloud, seen low and close so the near side is large and
    bright and the far side recedes. Never a rosary: two rings, stars of varied magnitude (as the Yearly redo),
    faint ring lines with no beads on them, the whole ring never flat-on, and one gold star, not a crown."""
    order = ["12A", "1A", "2A", "3A", "4A", "5A", "6A", "7A", "8A", "9A", "10A", "11A"]
    make_wheel_cloud(4.6, 9.4, order, density=P("density", 0.45), glow=P("glow", 0.06), cut=P("cut", 0.42), gamma=P("gamma", 1.5), warp=P("warp", 5.0))
    minor = [0.09, 0.13, 0.08, 0.11, 0.15, 0.08, 0.10, 0.12, 0.09, 0.14, 0.08, 0.11]
    major = [0.12, 0.09, 0.15, 0.10, 0.08, 0.13, 0.11, 0.17, 0.09, 0.12, 0.10, 0.08]
    for i, key in enumerate(order):
        a = 2 * math.pi * i / 12
        add_star((math.cos(a) * 5.4, math.sin(a) * 5.4, 0), key, r=minor[i] * P("sr", 0.45), light=P("slight", 12) * minor[i] * 10, strength=P("ss", 3.0), blend=0.85)
        if i == 7:  # the first-magnitude star: gold, on the near side
            add_star((math.cos(a) * 8.4, math.sin(a) * 8.4, 0), GOLD, r=0.13, light=P("glight", 500), strength=10, light_r=0.4, blend=0.75)
        else:
            add_star((math.cos(a) * 8.4, math.sin(a) * 8.4, 0), key, r=major[i] * P("sr", 0.45), light=P("slight", 12) * major[i] * 10, strength=P("ss", 3.0) * 1.2, blend=0.85)
    if P("ls", 0.0) > 0:
        add_circle(8.4, "10A", P("ls", 0.0), wire=0.006)
    el, az, dist = math.radians(P("el", 17)), math.radians(P("az", -100)), P("dist", 15)
    loc = (math.cos(az) * math.cos(el) * dist, math.sin(az) * math.cos(el) * dist, math.sin(el) * dist)
    return camera(loc, WHEEL_TARGET, lens=35, focus=dist * 0.75, fstop=0.35, roll=P("roll", 6))


# ---------------------------------------------------------------- render

def setup_render(w, h):
    r = scene.render
    r.resolution_x, r.resolution_y, r.resolution_percentage = w, h, 100
    r.image_settings.file_format = "PNG"
    r.image_settings.color_depth = "8"
    scene.view_settings.view_transform = args.view
    if args.engine == "cycles":
        r.engine = "CYCLES"
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for dv in prefs.devices:
            dv.use = dv.type == "METAL"
        c = scene.cycles
        c.device = "GPU"
        c.samples = args.samples
        c.use_adaptive_sampling = True
        c.use_denoising = True
        c.denoiser = "OPENIMAGEDENOISE"
        c.volume_step_rate = 1.5
        c.volume_max_steps = 256
        c.max_bounces = 4
        c.volume_bounces = 1
        c.use_light_tree = True
    else:
        r.engine = "BLENDER_EEVEE"
        e = scene.eevee
        e.taa_render_samples = args.samples
        e.volumetric_tile_size = "4"
        e.volumetric_samples = 128
        e.volumetric_start, e.volumetric_end = 0.5, 90
        e.use_volumetric_shadows = True
    comp()


def comp():
    """Bloom for the stars and a soft vignette, as the look board's frames have."""
    try:
        ng = bpy.data.node_groups.new("Comp", "CompositorNodeTree")
        ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
        scene.compositing_node_group = ng
        rl = ng.nodes.new("CompositorNodeRLayers")
        gl = ng.nodes.new("CompositorNodeGlare")
        gl.inputs["Type"].default_value = "Bloom"
        gl.inputs["Threshold"].default_value = 1.0
        gl.inputs["Strength"].default_value = P("bloom", 0.9)
        gl.inputs["Size"].default_value = 0.7
        ng.links.new(rl.outputs["Image"], gl.inputs["Image"])
        el = ng.nodes.new("CompositorNodeEllipseMask")
        el.inputs["Size"].default_value = (1.25, 1.15)
        bl = ng.nodes.new("CompositorNodeBlur")
        bl.inputs["Size"].default_value = (240, 240)
        ng.links.new(el.outputs["Mask"], bl.inputs["Image"])
        mr = ng.nodes.new("ShaderNodeMapRange")
        mr.inputs["To Min"].default_value = 0.62
        ng.links.new(bl.outputs["Image"], mr.inputs["Value"])
        mx = ng.nodes.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs["Factor"].default_value = 1.0
        ng.links.new(gl.outputs["Image"], sock(mx, "A"))
        ng.links.new(mr.outputs["Result"], sock(mx, "B"))
        go = ng.nodes.new("NodeGroupOutput")
        ng.links.new(sock(mx, "Result", out=True), go.inputs[0])
        print("COMP ok")
    except Exception as ex:  # the API moved in 5.x; render without rather than fail
        print("COMP failed:", ex)


def render_still(path):
    scene.render.filepath = path
    t = time.time()
    bpy.ops.render.render(write_still=True)
    print(f"RENDERED {os.path.relpath(path, ROOT)} in {time.time() - t:.1f}s")


def main():
    os.makedirs(OUT, exist_ok=True)
    w, h = map(int, args.res.split("x"))
    make_world()
    cam = {"drop": shot_drop, "wheel": shot_wheel, "orbit": shot_wheel}.get(args.shot, shot_deep)()
    setup_render(w, h)
    tag = f"-{args.tag}" if args.tag else ""
    if args.shot not in ("move", "orbit"):
        render_still(os.path.join(OUT, f"{args.shot}-{args.engine}{tag}.png"))
        return
    if args.shot == "orbit":
        # Round the Wheel: a quarter turn's worth of arc would be a ride; this is 40 degrees, eased, rising a little.
        d = os.path.join(OUT, f"orbit-{args.engine}{tag}")
        os.makedirs(d, exist_ok=True)
        el0, az0, dist = math.radians(P("el", 17)), math.radians(P("az", -100)), P("dist", 15)
        total = time.time()
        for f in range(args.frames):
            t = f / max(1, args.frames - 1)
            e = t * t * (3 - 2 * t)
            az, el = az0 + math.radians(40) * e, el0 + math.radians(6) * e
            cam.location = (math.cos(az) * math.cos(el) * dist, math.sin(az) * math.cos(el) * dist, math.sin(el) * dist)
            cam.rotation_euler = ((Vector(WHEEL_TARGET) - cam.location).to_track_quat("-Z", "Y") @ Quaternion((0, 0, 1), math.radians(P("roll", 6)))).to_euler()
            render_still(os.path.join(d, f"{f:04d}.png"))
        print(f"MOVE {args.frames} frames in {time.time() - total:.1f}s")
        return
    # The push in: through the near wisps, easing in and out, a slight drift right and a hair of tilt.
    d = os.path.join(OUT, f"move-{args.engine}{tag}")
    os.makedirs(d, exist_ok=True)
    start, end = Vector((0, -32, 0.4)), Vector((1.4, -15, 0.9))
    target = Vector((0, 3, 1.2))
    total = time.time()
    for f in range(args.frames):
        t = f / max(1, args.frames - 1)
        e = t * t * (3 - 2 * t)
        cam.location = start.lerp(end, e)
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.rotation_euler.y += math.radians(1.2) * e
        cam.data.dof.focus_distance = (target - cam.location).length
        render_still(os.path.join(d, f"{f:04d}.png"))
    print(f"MOVE {args.frames} frames in {time.time() - total:.1f}s")


main()

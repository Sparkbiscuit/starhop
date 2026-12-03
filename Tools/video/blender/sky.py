"""The social cut's sky, rendered: the galaxy of Tools/video/flight.py as a real scene in Nick's Blender.

    B="$HOME/Library/Application Support/Steam/steamapps/common/Blender/Blender.app/Contents/MacOS/Blender"
    "$B" -b --factory-startup -P Tools/video/blender/sky.py -- --frames 75,140,330,500 --res 540x960
    "$B" -b --factory-startup -P Tools/video/blender/sky.py -- --engine cycles --samples 48 --res 1080x1920 --every 2 --part 0

A spiral disc of lit gas (one volume, its arms the flight's arms, coloured round the key wheel), the demo library's
stars on it as real spheres that light the gas round them, the dust of a hundred thousand smaller suns, the map's
lines, the gold hops and the request's route, all drawn on by one clock, and the flight's camera with its focus
pulls and motion blur. The app's own pieces (the Jot sheet, Booth, Request, captions, nameplates, the logo) are not
here: Tools/video/film draws them over these frames, from the same flight.

A still flight ("still": true, from Tools/promo/sets/set_sky.py) has one camera and every line already lit, with
no flashes and no travelling light: a famous set's sky.

Frames are the film's (0-based) and go to <out>/<frame>.png. --frames picks some, --every/--part splits the whole
film across processes. --set name=value tunes the look (see P() calls) without editing.
"""
import argparse
import json
import math
import os
import sys
import time

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.getcwd()
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ap = argparse.ArgumentParser()
ap.add_argument("--flight", default="build/video/flight.json")
ap.add_argument("--out", default="build/video/sky")
ap.add_argument("--engine", default="eevee", choices=["eevee", "cycles"])
ap.add_argument("--res", default="540x960")
ap.add_argument("--samples", type=int, default=32)
ap.add_argument("--frames", default="")
ap.add_argument("--every", type=int, default=1)
ap.add_argument("--part", type=int, default=0)
ap.add_argument("--skip-existing", action="store_true")
ap.add_argument("--set", action="append", default=[])
ap.add_argument("--save", default="")
ap.add_argument("--device", default="auto", help="Cycles' GPU: auto is Metal on a Mac, else OptiX, then CUDA, HIP, oneAPI")
args = ap.parse_args(argv)
SET = {k: float(v) for k, v in (a.split("=") for a in args.set)}


F = json.load(open(os.path.join(ROOT, args.flight)))


def P(name, default):
    """A look setting: --set first, then the flight's own look (a famous set's sky carries its own), then the film's."""
    return SET.get(name, F.get("look", {}).get(name, default))


FPS = F["fps"]
B = F["beats"]
G = F["galaxy"]
scene = bpy.context.scene
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob, do_unlink=True)


def hexlin(h, a=1.0):
    h = h.lstrip("#")

    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(int(h[0:2], 16)), lin(int(h[2:4], 16)), lin(int(h[4:6], 16)), a)


KEYS = [hexlin(h) for h in G["keys"]]
GOLD = hexlin("#F6BE45")
NIGHT = hexlin("#04060C")


# ---------------------------------------------------------------- node helpers

class Nodes:
    """A small builder over a node tree: n.math("MULTIPLY", a, b), n.node(kind, Input=value), n.link(a, b)."""

    def __init__(self, nt):
        self.nt = nt

    def node(self, kind, **inputs):
        n = self.nt.nodes.new(kind)
        for k, v in inputs.items():
            if k.startswith("_"):
                setattr(n, k[1:], v)
            elif hasattr(v, "is_linked") or hasattr(v, "links"):
                self.link(v, n.inputs[k])
            else:
                n.inputs[k].default_value = v
        return n

    def link(self, a, b):
        self.nt.links.new(a, b)

    def math(self, op, a, b=None, c=None, clamp=False):
        n = self.nt.nodes.new("ShaderNodeMath")
        n.operation = op
        n.use_clamp = clamp
        for i, v in enumerate((a, b, c)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                self.link(v, n.inputs[i])
        return n.outputs[0]

    def vmath(self, op, a, b=None, scale=None):
        n = self.nt.nodes.new("ShaderNodeVectorMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (tuple, list)):
                n.inputs[i].default_value = v
            else:
                self.link(v, n.inputs[i])
        if scale is not None:
            n.inputs["Scale"].default_value = scale
        return n.outputs["Value"] if op in ("LENGTH", "DOT_PRODUCT", "DISTANCE") else n.outputs["Vector"]

    def ramp(self, v, f0, f1, t0=0.0, t1=1.0, smooth=True):
        n = self.nt.nodes.new("ShaderNodeMapRange")
        n.interpolation_type = "SMOOTHSTEP" if smooth else "LINEAR"
        n.clamp = True
        for k, x in (("Value", v), ("From Min", f0), ("From Max", f1), ("To Min", t0), ("To Max", t1)):
            if isinstance(x, (int, float)):
                n.inputs[k].default_value = x
            else:
                self.link(x, n.inputs[k])
        return n.outputs["Result"]

    def noise(self, vec, scale, detail, rough, dims="3D"):
        n = self.nt.nodes.new("ShaderNodeTexNoise")
        n.noise_dimensions = dims
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        self.link(vec, n.inputs["Vector"])
        return n

    def attr(self, name, kind="GEOMETRY"):
        n = self.nt.nodes.new("ShaderNodeAttribute")
        n.attribute_type = kind
        n.attribute_name = name
        return n

    def mix_rgb(self, fac, a, b, blend="MIX"):
        n = self.nt.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        n.blend_type = blend
        for sock, v in (("Factor", fac), ("A", a), ("B", b)):
            target = [s for s in n.inputs if s.name == sock and (sock == "Factor" or s.type == "RGBA")][0]
            if isinstance(v, (int, float, tuple, list)):
                target.default_value = v
            else:
                self.link(v, target)
        return [s for s in n.outputs if s.name == "Result" and s.type == "RGBA"][0]

    def wheel(self, t):
        """The key wheel's twelve colours round 0..1, as the Keys view orders them."""
        cr = self.nt.nodes.new("ShaderNodeValToRGB")
        els = cr.color_ramp.elements
        stops = [(i / 12, KEYS[i]) for i in range(12)] + [(1.0, KEYS[0])]
        for i, (pos, col) in enumerate(stops):
            e = els[i] if i < len(els) else els.new(pos)
            e.position = pos
            e.color = col
        self.link(t, cr.inputs["Fac"])
        return cr.outputs["Color"]


def clock_group():
    """One clock for every material: the film's time in seconds, from the frame (a driver Blender evaluates
    without Python, so it runs with scripts off)."""
    ng = bpy.data.node_groups.new("Clock", "ShaderNodeTree")
    ng.interface.new_socket("t", in_out="OUTPUT", socket_type="NodeSocketFloat")
    v = ng.nodes.new("ShaderNodeValue")
    go = ng.nodes.new("NodeGroupOutput")
    ng.links.new(v.outputs[0], go.inputs[0])
    d = v.outputs[0].driver_add("default_value").driver
    d.type = "SCRIPTED"
    d.expression = f"(frame - 1) / {FPS:g}"
    return ng


CLOCK = clock_group()


def clock(n):
    g = n.nt.nodes.new("ShaderNodeGroup")
    g.node_tree = CLOCK
    return g.outputs[0]


def material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.node_tree.nodes.clear()
    return mat, Nodes(mat.node_tree)


# ---------------------------------------------------------------- the night behind it all

def make_world():
    world = bpy.data.worlds.new("Night")
    scene.world = world
    world.use_nodes = True
    n = Nodes(world.node_tree)
    n.nt.nodes.clear()
    tc = n.node("ShaderNodeTexCoord")
    out = n.node("ShaderNodeOutputWorld")
    bg = n.node("ShaderNodeBackground")
    layers = []
    for scale, keep, gain in ((150, 0.988, P("farstars", 2.2)), (380, 0.978, P("farstars", 2.2) * 0.45)):
        v = n.node("ShaderNodeTexVoronoi", _voronoi_dimensions="3D")
        v.inputs["Scale"].default_value = scale
        n.link(tc.outputs["Generated"], v.inputs["Vector"])
        sep = n.node("ShaderNodeSeparateColor")
        n.link(v.outputs["Color"], sep.inputs["Color"])
        pick = n.ramp(sep.outputs["Red"], keep, 1.0, smooth=False)
        dot = n.ramp(v.outputs["Distance"], 0.0, 0.12, 1.0, 0.0)
        layers.append(n.math("MULTIPLY", n.math("MULTIPLY", pick, dot), gain))
    stars = n.math("ADD", layers[0], layers[1])
    col = n.mix_rgb(1.0, NIGHT, n.node("ShaderNodeCombineColor", Red=stars, Green=stars, Blue=stars).outputs[0], "ADD")
    n.link(col, bg.inputs["Color"])
    n.link(bg.outputs["Background"], out.inputs["Surface"])


# ---------------------------------------------------------------- the gas

def make_nebula():
    """The disc's gas as one volume. Its arms are the flight's spiral, billowed and broken by warped noise into
    banks, wisps and voids; dark dust lanes run along their inner edges; hot patches glow on their own while the
    rest only scatters the stars' light; the colour runs round the key wheel, deepened toward the night, and goes
    white-gold at the core."""
    R = G["radius"]
    bpy.ops.mesh.primitive_cube_add(size=2, location=(0, 0, 0))
    ob = bpy.context.active_object
    ob.name = "nebula"
    ob.scale = (R + 2.5, R + 2.5, 2.6)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mat, n = material("nebula")
    out = n.node("ShaderNodeOutputMaterial")
    pv = n.node("ShaderNodeVolumePrincipled")
    pos = n.node("ShaderNodeNewGeometry").outputs["Position"]
    xyz = n.node("ShaderNodeSeparateXYZ")
    n.link(pos, xyz.inputs[0])
    x, y, z = xyz.outputs["X"], xyz.outputs["Y"], xyz.outputs["Z"]
    r = n.math("SQRT", n.math("ADD", n.math("MULTIPLY", x, x), n.math("MULTIPLY", y, y)))
    theta = n.math("ARCTAN2", y, x)
    # Two warps, a slow one that bends the arms and a quicker one that curls the wisps.
    wv = n.noise(pos, P("warpscale", 0.14), 3, 0.5)
    wpos = n.vmath("ADD", pos, n.vmath("SCALE", n.vmath("SUBTRACT", wv.outputs["Color"], (0.5, 0.5, 0.5)), scale=P("warp", 2.6)))
    wv2 = n.noise(n.vmath("SCALE", wpos, scale=1.0), P("curlscale", 0.9), 2, 0.5)
    cpos = n.vmath("ADD", wpos, n.vmath("SCALE", n.vmath("SUBTRACT", wv2.outputs["Color"], (0.5, 0.5, 0.5)), scale=P("curl", 0.55)))
    lnr = n.math("LOGARITHM", n.math("DIVIDE", n.math("MAXIMUM", r, 0.35), G["r0"]), math.e)
    wob = n.math("MULTIPLY", n.math("SUBTRACT", n.noise(wpos, 0.2, 2, 0.5).outputs["Fac"], 0.5), P("armwob", 1.4))
    phase = n.math("MULTIPLY", n.math("ADD", n.math("SUBTRACT", n.math("SUBTRACT", theta, G["phase"]),
                                                     n.math("MULTIPLY", lnr, G["wind"])), wob), G["arms"])
    arm = n.math("POWER", n.math("ADD", n.math("MULTIPLY", n.math("COSINE", phase), 0.5), 0.5), P("sharp", 2.6))
    arm = n.math("ADD", n.math("MULTIPLY", arm, 1 - P("inter", 0.1)), P("inter", 0.1))
    env = n.math("MULTIPLY", n.ramp(r, R + 1.5, R - 3.0), n.ramp(r, 0.5, 2.6))
    h = n.math("ADD", P("thick", 0.23), n.math("MULTIPLY", n.ramp(r, 4.0, 0.0), 0.45))
    # Towers: in places the gas billows up off the disc, two or three times as tall, so the arm has height as well as
    # length and the frame is full top to bottom, not a band across the middle (Nick: "full-height energy").
    tw = n.noise(n.vmath("ADD", wpos, (11.0, 4.0, 0.0)), P("towerscale", 0.3), 2, 0.5).outputs["Fac"]
    towers = n.math("POWER", n.ramp(tw, P("tower0", 0.46), P("tower1", 0.74)), 1.5)
    h = n.math("MULTIPLY", h, n.math("ADD", 1.0, n.math("MULTIPLY", towers, P("tower", 1.2))))
    vz = n.math("EXPONENT", n.math("MULTIPLY", n.math("POWER", n.math("DIVIDE", z, h), 2.0), -1.0))
    # Structure: big banks times fine wisps, cut hard so the gas has edges and the voids between are night.
    banks = n.noise(wpos, P("banks", 0.38), 3, 0.5).outputs["Fac"]
    wn = n.noise(cpos, P("wisps", 2.4), 8, P("rough", 0.66)).outputs["Fac"]
    ridge = n.math("POWER", n.math("SUBTRACT", 1.0, n.math("ABSOLUTE", n.math("SUBTRACT", n.math("MULTIPLY", wn, 2.0), 1.0))), P("ridgepow", 2.5))
    soft_w = n.noise(n.vmath("ADD", cpos, (5.0, 1.0, 3.0)), P("puffs", 0.9), 5, 0.6).outputs["Fac"]
    wisps = n.math("ADD", n.math("MULTIPLY", ridge, P("ridge", 0.75)), n.math("MULTIPLY", soft_w, P("puff", 0.45)))
    lump = n.math("MULTIPLY", n.ramp(banks, P("bank0", 0.36), P("bank1", 0.62)), wisps)
    raw = n.math("MULTIPLY", n.math("MULTIPLY", n.math("MULTIPLY", arm, env), vz), lump)
    gas = n.math("POWER", n.ramp(raw, P("cut", 0.2), P("cut", 0.2) + P("soft", 0.22)), P("gamma", 1.6))
    # Hot patches: where the gas glows on its own (the rest is lit only by the stars in it).
    hot = n.math("POWER", n.ramp(n.noise(n.vmath("ADD", wpos, (3.1, 9.2, 1.7)), P("hotscale", 0.55), 3, 0.5).outputs["Fac"],
                                 P("hot0", 0.5), P("hot1", 0.72)), 2.0)
    # Dark lanes along each arm's inner edge, ragged with their own noise.
    lane_arm = n.math("POWER", n.math("ADD", n.math("MULTIPLY", n.math("COSINE", n.math("SUBTRACT", phase, P("lanephase", 0.75))), 0.5), 0.5), P("lanesharp", 10.0))
    lane_n = n.noise(cpos, P("lanescale", 1.3), 6, 0.62).outputs["Fac"]
    lanes = n.math("MULTIPLY", n.math("MULTIPLY", n.math("MULTIPLY", lane_arm, env), n.math("POWER", vz, 2.0)),
                   n.ramp(lane_n, 0.42, 0.68))
    core = n.math("EXPONENT", n.math("MULTIPLY", n.math("ADD", n.math("DIVIDE", n.math("MULTIPLY", r, r), P("corer", 2.6)),
                                                          n.math("DIVIDE", n.math("MULTIPLY", z, z), 0.35)), -1.0))
    halo = n.math("EXPONENT", n.math("MULTIPLY", n.math("ADD", n.math("DIVIDE", n.math("MULTIPLY", r, r), 14.0),
                                                          n.math("DIVIDE", n.math("MULTIPLY", z, z), 1.6)), -1.0))
    # Round the wheel, with the hue wandering a key or so either way, so neighbouring keys' colours mix in the gas.
    jit = n.math("MULTIPLY", n.math("SUBTRACT", n.noise(n.vmath("ADD", wpos, (7.0, 2.0, 5.0)), P("hueScale", 0.5), 2, 0.5).outputs["Fac"], 0.5), P("hue", 0.16))
    wheel_t = n.math("FRACT", n.math("ADD", n.math("ADD", n.math("DIVIDE", theta, 2 * math.pi), 1.0 + G.get("wheelOffset", 0.0)), jit))
    # The wash, deepened toward the night's blue so no key ever reads as paint.
    wash = n.mix_rgb(P("deep", 0.42), n.wheel(wheel_t), hexlin("#2A3566"))
    col = n.mix_rgb(n.math("MINIMUM", n.math("MULTIPLY", core, 1.4), 1.0), wash, hexlin("#FFE0B0"))
    n.link(col, pv.inputs["Color"])
    n.link(col, pv.inputs["Emission Color"])
    pv.inputs["Absorption Color"].default_value = hexlin("#1A1410")
    dens = n.math("ADD", n.math("ADD", n.math("MULTIPLY", gas, P("density", 0.45)), n.math("MULTIPLY", core, P("coredens", 0.2))),
                  n.math("MULTIPLY", lanes, P("lanedens", 2.2)))
    glow = n.math("ADD", n.math("MULTIPLY", n.math("MULTIPLY", gas, n.math("ADD", P("glowbase", 0.004), n.math("MULTIPLY", hot, P("glowhot", 0.09)))), 1.0),
                  n.math("ADD", n.math("MULTIPLY", core, P("coreglow", 1.8)), n.math("MULTIPLY", halo, P("haloglow", 0.035))))
    n.link(dens, pv.inputs["Density"])
    n.link(glow, pv.inputs["Emission Strength"])
    pv.inputs["Anisotropy"].default_value = P("aniso", 0.35)
    # Lanes absorb more than they scatter: they're silhouettes against the glow behind them.
    lane_share = n.math("DIVIDE", n.math("MULTIPLY", lanes, P("lanedens", 2.2)), n.math("ADD", dens, 1e-4))
    n.link(n.mix_rgb(n.math("MINIMUM", lane_share, 1.0), col, hexlin("#0B0908")), pv.inputs["Color"])
    n.link(pv.outputs["Volume"], out.inputs["Volume"])
    ob.data.materials.append(mat)
    ob.visible_shadow = False
    return ob


# ---------------------------------------------------------------- points: dust and stars

def points_object(name, pos, attrs, radius, mat):
    """A cloud of spheres: a mesh of bare vertices with per-point attributes, turned to points by geometry nodes
    (Cycles draws them as true spheres)."""
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(pos))
    me.vertices.foreach_set("co", np.asarray(pos, dtype=np.float32).ravel())
    for k, (kind, vals) in attrs.items():
        a = me.attributes.new(k, kind, "POINT")
        vals = np.asarray(vals, dtype=np.float32)
        a.data.foreach_set("color" if kind == "FLOAT_COLOR" else "value", vals.ravel())
    a = me.attributes.new("rad", "FLOAT", "POINT")
    a.data.foreach_set("value", np.asarray(radius, dtype=np.float32))
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    ng = bpy.data.node_groups.new(name + "-points", "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    gi, go = ng.nodes.new("NodeGroupInput"), ng.nodes.new("NodeGroupOutput")
    m2p = ng.nodes.new("GeometryNodeMeshToPoints")
    na = ng.nodes.new("GeometryNodeInputNamedAttribute")
    na.data_type = "FLOAT"
    na.inputs["Name"].default_value = "rad"
    sm = ng.nodes.new("GeometryNodeSetMaterial")
    sm.inputs["Material"].default_value = mat
    ng.links.new(gi.outputs[0], m2p.inputs["Mesh"])
    ng.links.new(na.outputs["Attribute"], m2p.inputs["Radius"])
    ng.links.new(m2p.outputs["Points"], sm.inputs["Geometry"])
    ng.links.new(sm.outputs["Geometry"], go.inputs[0])
    mod = ob.modifiers.new("points", "NODES")
    mod.node_group = ng
    ob.visible_shadow = False
    return ob


def make_dust():
    d = np.array(F["dust"], dtype=np.float32)
    mat, n = material("dust")
    out = n.node("ShaderNodeOutputMaterial")
    em = n.node("ShaderNodeEmission")
    t = n.attr("wheel").outputs["Fac"]
    br = n.attr("br").outputs["Fac"]
    # Most of the dust is near white, a little of the wash in it; the brightest are the whitest.
    tint = n.mix_rgb(P("dusttint", 0.45), hexlin("#F2F4FF"), n.wheel(t))
    n.link(tint, em.inputs["Color"])
    near = n.ramp(n.node("ShaderNodeCameraData").outputs["View Distance"], P("dustnear0", 0.25), P("dustnear1", 1.1))
    n.link(n.math("MULTIPLY", n.math("ADD", n.math("POWER", br, 3.0), 0.02), P("dust", 2.2)), em.inputs["Strength"])
    mix = n.node("ShaderNodeMixShader")
    n.link(near, mix.inputs["Fac"])
    n.link(n.node("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
    n.link(em.outputs["Emission"], mix.inputs[2])
    n.link(mix.outputs[0], out.inputs["Surface"])
    mat.cycles.emission_sampling = "NONE"
    rad = (0.0018 + 0.0032 * d[:, 4] ** 0.5) * P("dustsize", 1.0)
    return points_object("dust", d[:, :3], {"wheel": ("FLOAT", d[:, 3]), "br": ("FLOAT", d[:, 4])}, rad, mat)


def flash_expr(n, t, at, peak):
    """A star's flash as a hop lands on it: up in about 40 ms, gone in about a second."""
    dt = n.math("SUBTRACT", t, at)
    on = n.math("GREATER_THAN", dt, 0.0)
    rise = n.math("SUBTRACT", 1.0, n.math("EXPONENT", n.math("DIVIDE", n.math("MAXIMUM", dt, 0.0), -0.04)))
    fall = n.math("EXPONENT", n.math("DIVIDE", n.math("MAXIMUM", dt, 0.0), -0.3))
    return n.math("MULTIPLY", n.math("MULTIPLY", n.math("MULTIPLY", rise, fall), on), peak)


def star_flash_times():
    if F.get("still"):
        # A still (Tools/promo/sets/set_sky.py): nothing lands, so nothing flashes.
        return np.full(len(F["stars"]), -100.0)
    names = {s["name"]: i for i, s in enumerate(F["stars"]) if s["role"] == "cast"}
    at = np.full(len(F["stars"]), -100.0)
    # Each star flashes as a hop lands on it: the run's on the drop, Glasshouse on Mixed In, the route's.
    at[names[F["run"][0]]] = B["drop"]
    for k, t0 in enumerate(B["chase"]):
        at[names[F["run"][k + 1]]] = t0 + B["hopLen"] * 0.9
    at[names["Glasshouse"]] = B["mix"] + 0.3
    route = F["route"]
    for k in range(3):
        at[names[route[k + 1]]] = B["hops"][k] + B["hopLen"] * 0.9
    return at


def make_stars():
    S = F["stars"]
    pos = np.array([s["p"] for s in S], dtype=np.float32)
    col = np.array([hexlin(s["col"]) for s in S], dtype=np.float32)
    br = np.array([s["br"] for s in S], dtype=np.float32)
    cast = np.array([1.0 if s["role"] else 0.0 for s in S], dtype=np.float32)
    mat, n = material("stars")
    out = n.node("ShaderNodeOutputMaterial")
    em = n.node("ShaderNodeEmission")
    lw = n.node("ShaderNodeLayerWeight", Blend=P("starblend", 0.4))
    kc = n.attr("col").outputs["Color"]
    # White-hot at the centre to the key colour at the limb, as the map draws its stars.
    n.link(n.mix_rgb(n.math("POWER", lw.outputs["Facing"], P("starcore", 0.45)), (1, 1, 1, 1), kc), em.inputs["Color"])
    t = clock(n)
    fl = flash_expr(n, t, n.attr("flash").outputs["Fac"], P("flash", 5.0))
    base = n.math("MULTIPLY", n.math("ADD", n.attr("br").outputs["Fac"], n.math("MULTIPLY", n.attr("cast").outputs["Fac"], 0.6)), P("star", 30.0))
    n.link(n.math("MULTIPLY", base, n.math("ADD", 1.0, fl)), em.inputs["Strength"])
    n.link(em.outputs["Emission"], out.inputs["Surface"])
    rad = (0.006 + 0.004 * br + 0.004 * cast) * P("starsize", 1.0)
    attrs = {"col": ("FLOAT_COLOR", col), "br": ("FLOAT", br), "cast": ("FLOAT", cast), "flash": ("FLOAT", star_flash_times())}
    ob = points_object("stars", pos, attrs, rad, mat)
    # The halo: a larger sphere that's only light, brightest through its middle and gone at its rim, so it reads as
    # a soft glow in the star's key colour (the map's star), and the lens blurs it like everything else.
    hm, hn = material("halo")
    hout = hn.node("ShaderNodeOutputMaterial")
    hem = hn.node("ShaderNodeEmission")
    facing = hn.node("ShaderNodeLayerWeight", Blend=0.5).outputs["Facing"]
    fall = hn.math("POWER", hn.math("SUBTRACT", 1.0, facing), P("halopow", 4.0))
    ht = clock(hn)
    hfl = flash_expr(hn, ht, hn.attr("flash").outputs["Fac"], P("haloflash", 3.0))
    hstr = hn.math("MULTIPLY", hn.math("MULTIPLY", fall, hn.math("ADD", hn.attr("br").outputs["Fac"], hn.math("MULTIPLY", hn.attr("cast").outputs["Fac"], 0.8))),
                   hn.math("MULTIPLY", P("halo", 3.2), hn.math("ADD", 1.0, hfl)))
    hn.link(hn.attr("col").outputs["Color"], hem.inputs["Color"])
    hn.link(hstr, hem.inputs["Strength"])
    add = hn.node("ShaderNodeAddShader")
    hn.link(hn.node("ShaderNodeBsdfTransparent").outputs[0], add.inputs[0])
    hn.link(hem.outputs["Emission"], add.inputs[1])
    hn.link(add.outputs[0], hout.inputs["Surface"])
    hm.cycles.emission_sampling = "NONE"
    if hasattr(hm, "surface_render_method"):
        hm.surface_render_method = "BLENDED"
    points_object("halos", pos, attrs, (0.05 + 0.03 * br + 0.018 * cast) * P("halosize", 1.0), hm)
    # Each star lights the gas round it (the look board's "a star sits in its own light"): the story's brighter.
    for s, c, b, k in zip(S, col, br, cast):
        ld = bpy.data.lights.new("l-" + s["name"], "POINT")
        ld.color = tuple(0.15 + 0.85 * v for v in c[:3])
        ld.energy = P("starlight", 9.0) * (0.5 + b) * (2.5 if k else 1.0)
        ld.shadow_soft_size = 0.03
        ld.use_shadow = False
        lo = bpy.data.objects.new("l-" + s["name"], ld)
        lo.location = s["p"]
        scene.collection.objects.link(lo)
    return ob


# ---------------------------------------------------------------- lines: the map, the gold hops, the route

def bezier_pts(a, b, bend, m, lift=0.03):
    a, b = np.array(a), np.array(b)
    d = b - a
    side = np.cross(d, [0, 0, 1.0])
    side = side / max(np.linalg.norm(side), 1e-9)
    c = (a + b) / 2 + side * np.linalg.norm(d) * bend + np.array([0, 0, lift * np.linalg.norm(d)])
    u = np.linspace(0, 1, m)[:, None]
    return (1 - u) ** 2 * a + 2 * (1 - u) * u * c + u ** 2 * b


def tubes(name, segs, radius, mat, sides=6):
    """Thin tubes along polylines, with per-vertex u (0 to 1 along), the time each lights and how long it draws,
    and its two ends' colours: the shader draws them on with the clock."""
    verts, faces, u_attr, on_attr, dur_attr, ca, cb = [], [], [], [], [], [], []
    for pts, on, dur, c0, c1, rad in segs:
        m = len(pts)
        base = len(verts)
        for i in range(m):
            tng = pts[min(i + 1, m - 1)] - pts[max(i - 1, 0)]
            tng = tng / max(np.linalg.norm(tng), 1e-9)
            nrm = np.cross(tng, [0, 0, 1.0])
            if np.linalg.norm(nrm) < 1e-6:
                nrm = np.cross(tng, [0, 1.0, 0])
            nrm /= np.linalg.norm(nrm)
            bnm = np.cross(tng, nrm)
            for k in range(sides):
                a = 2 * math.pi * k / sides
                verts.append(pts[i] + (nrm * math.cos(a) + bnm * math.sin(a)) * rad)
                u_attr.append(i / (m - 1))
                on_attr.append(on)
                dur_attr.append(dur)
                ca.append(c0)
                cb.append(c1)
        for i in range(m - 1):
            for k in range(sides):
                a0 = base + i * sides + k
                a1 = base + i * sides + (k + 1) % sides
                faces.append((a0, a1, a1 + sides, a0 + sides))
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    for k, kind, vals in (("u", "FLOAT", u_attr), ("on", "FLOAT", on_attr), ("dur", "FLOAT", dur_attr),
                          ("ca", "FLOAT_COLOR", ca), ("cb", "FLOAT_COLOR", cb)):
        a = me.attributes.new(k, kind, "POINT")
        a.data.foreach_set("color" if kind == "FLOAT_COLOR" else "value", np.asarray(vals, dtype=np.float32).ravel())
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    ob.visible_shadow = False
    return ob


def line_material(name, strength, dim=None, head=2.5, colour=None, after=None):
    mat, n = material(name)
    out = n.node("ShaderNodeOutputMaterial")
    em = n.node("ShaderNodeEmission")
    t = clock(n)
    u = n.attr("u").outputs["Fac"]
    prog = n.math("DIVIDE", n.math("SUBTRACT", t, n.attr("on").outputs["Fac"]), n.attr("dur").outputs["Fac"], clamp=False)
    prog = n.math("MINIMUM", n.math("MAXIMUM", prog, 0.0), 1.0)
    # Lit behind the head, soft at the head, and a brighter knot of light at the head while it travels.
    soft = 0.06
    lit = n.math("MINIMUM", n.math("MAXIMUM", n.math("DIVIDE", n.math("SUBTRACT", n.math("MULTIPLY", prog, 1 + soft), u), soft), 0.0), 1.0)
    knot = n.math("MULTIPLY", n.math("EXPONENT", n.math("MULTIPLY", n.math("POWER", n.math("DIVIDE", n.math("SUBTRACT", u, prog), 0.05), 2.0), -1.0)),
                  n.math("LESS_THAN", prog, 0.999))
    amt = n.math("ADD", lit, n.math("MULTIPLY", knot, head))
    if dim is not None:
        t0, t1, keep = dim
        amt = n.math("MULTIPLY", amt, n.math("SUBTRACT", 1.0, n.math("MULTIPLY", n.ramp(t, t0, t1), 1 - keep)))
    if after is not None:
        # Once its moment is over, the line settles back to a map line's strength: never a beam left across the sky.
        a0, a1, keep = after
        since = n.math("SUBTRACT", n.math("SUBTRACT", t, n.attr("on").outputs["Fac"]), n.attr("dur").outputs["Fac"])
        k = n.math("MINIMUM", n.math("MAXIMUM", n.math("DIVIDE", n.math("SUBTRACT", since, a0), a1 - a0), 0.0), 1.0)
        amt = n.math("MULTIPLY", amt, n.math("SUBTRACT", 1.0, n.math("MULTIPLY", k, 1 - keep)))
    c = colour if colour is not None else n.mix_rgb(u, n.attr("ca").outputs["Color"], n.attr("cb").outputs["Color"])
    if isinstance(c, tuple):
        em.inputs["Color"].default_value = c
    else:
        n.link(c, em.inputs["Color"])
    n.link(n.math("MULTIPLY", amt, strength), em.inputs["Strength"])
    # Unlit, a line isn't there at all: never a dark tube across the sky.
    mix = n.node("ShaderNodeMixShader")
    n.link(n.math("MINIMUM", amt, 1.0), mix.inputs["Fac"])
    n.link(n.node("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
    n.link(em.outputs["Emission"], mix.inputs[2])
    n.link(mix.outputs[0], out.inputs["Surface"])
    mat.cycles.emission_sampling = "NONE"
    mat.surface_render_method = "BLENDED" if hasattr(mat, "surface_render_method") else None
    return mat


def make_lines():
    S = F["stars"]
    names = {s["name"]: i for i, s in enumerate(S) if s["role"] == "cast"}
    # The film's map draws out from the saved hop; a still has every line already drawn, from anywhere.
    v = np.array(S[names["Velvet Static"]]["p"]) if "Velvet Static" in names else np.zeros(3)
    kinds = {"map": [], "gold": [], "run": [], "route": [], "fork": [], "trail": []}
    for l in F["lines"]:
        a, b = l["a"], l["b"]
        if l["kind"] == "map" and np.linalg.norm(np.array(S[b]["p"]) - v) < np.linalg.norm(np.array(S[a]["p"]) - v):
            a, b = b, a       # the map traces out from the saved hop: each line draws away from it
        pa, pb = S[a]["p"], S[b]["p"]
        bend = 0.12 if l["kind"] in ("map", "fork") else 0.06
        # How high a line arcs over the disc, as a share of its length: a still's route rises as the app's hop does.
        lift = P("maplift", 0.03) if l["kind"] in ("map", "fork") else P("routelift", 0.03)
        # Off each star's rim, as the map's lines leave their cores.
        L = np.linalg.norm(np.array(pb) - np.array(pa))
        trim = min(0.06 / max(L, 1e-3), 0.2)
        pts = bezier_pts(pa, pb, bend, 60, lift)[int(60 * trim): 60 - int(60 * trim)]
        ca, cb = hexlin(S[a]["col"]), hexlin(S[b]["col"])
        dur = l.get("dur", 0.55)
        rad = {"map": P("maplw", 0.0045), "gold": P("goldlw", 0.0045), "run": P("routelw", 0.0045), "route": P("routelw", 0.0045),
               "fork": P("forklw", 0.0055), "trail": P("traillw", 0.0055)}[l["kind"]]
        kinds[l["kind"]].append((pts, l["on"], dur, ca, cb, rad))
    # The map steps back while the app's type is over the sky (Booth on), so only the story's hops stay bright.
    tubes("map-lines", kinds["map"], 0, line_material("map", P("mapline", 3.2), dim=(B["booth"] - 0.4, B["booth"] + 0.3, 0.3)))
    # Mixed In's gold hop settles soon after it lands: by the time Glasshouse rises into Now, its line would otherwise
    # run bright behind Booth's type.
    tubes("mix-hop", kinds["gold"], 0, line_material("gold-mix", P("goldline", 14.0), head=3.0, colour=GOLD, after=(0.2, 0.65, 0.2)))
    # The drop's run and the request's route, in their keys' colours. The run's hops hold a few beats behind the light,
    # then settle, so the stretch it ran glows behind the camera without leaving beams over the rest of the film.
    tubes("run", kinds["run"], 0, line_material("run", P("routeline", 12.0), head=3.5, after=(1.6, 3.4, 0.35)))
    tubes("route", kinds["route"], 0, line_material("route", P("routeline", 12.0), head=3.5))
    # A famous set's forks (Tools/promo/sets/set_sky.py --forks): the same song's next song on the DJ's other nights,
    # one of the crate's threads drawn up between a thread and the lit route, so it reads as another night's way on.
    tubes("fork", kinds["fork"], 0, line_material("fork", P("forkline", 4.0)))
    # With forks leading, the rest of the famous set's route: still lit, a step down, so the forks carry the light.
    tubes("trail", kinds["trail"], 0, line_material("trail", P("trailline", 3.2)))
    return kinds["run"], kinds["route"]


def make_route_light(runs):
    """The light that runs each hop: a small sun, hop by hop, lighting the gas as it goes. `runs` is the drop's run
    and the request's route, each a list of hop segments in order."""
    L = B["hopLen"]
    mat, n = material("head")
    em = n.node("ShaderNodeEmission")
    em.inputs["Color"].default_value = (1, 1, 1, 1)
    em.inputs["Strength"].default_value = P("headglow", 40.0)
    n.link(em.outputs["Emission"], n.node("ShaderNodeOutputMaterial").inputs["Surface"])
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.018, segments=16, ring_count=8)
    head = bpy.context.active_object
    head.name = "route-head"
    head.data.materials.append(mat)
    head.visible_shadow = False
    ld = bpy.data.lights.new("route-light", "POINT")
    ld.energy = 0
    ld.shadow_soft_size = 0.02
    ld.use_shadow = False
    lo = bpy.data.objects.new("route-light", ld)
    scene.collection.objects.link(lo)
    lo.parent = head
    for f in range(F["frames"]):
        t = f / FPS
        # The run under way (or the one nearest), the hop in it, and how far along that hop the light is.
        segs = min(runs, key=lambda r: 0 if r[0][1] <= t <= r[-1][1] + L + 0.15 else min(abs(t - r[0][1]), abs(t - r[-1][1])))
        hops = [g[1] for g in segs]
        n = len(segs)
        k = next((i for i in range(n) if t < hops[i] + L), n - 1)
        u = min(max((t - hops[k]) / L, 0.0), 1.0)
        pts = segs[k][0]
        p = pts[min(int(u * (len(pts) - 1)), len(pts) - 1)]
        visible = hops[0] <= t <= hops[-1] + L + 0.15 and (u > 0 or k == 0)
        head.location = tuple(p)
        head.scale = (1, 1, 1) if visible else (0.001, 0.001, 0.001)
        head.keyframe_insert("location", frame=f + 1)
        head.keyframe_insert("scale", frame=f + 1)
        c = segs[k][3]
        ld.color = tuple(0.5 + 0.5 * v for v in c[:3])
        ld.energy = P("headlight", 30.0) if visible and 0 < u < 1 else 0.0
        ld.keyframe_insert("energy", frame=f + 1)
        ld.keyframe_insert("color", frame=f + 1)


# ---------------------------------------------------------------- the camera

def make_camera():
    cd = bpy.data.cameras.new("cam")
    cd.sensor_fit = "VERTICAL"
    cd.sensor_height = 24.0
    cd.clip_start = 0.01
    cd.clip_end = 200
    cd.dof.use_dof = True
    cd.dof.aperture_blades = 0
    co = bpy.data.objects.new("cam", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.rotation_mode = "QUATERNION"
    near_focus = P("nearfocus", 0.33)
    for f, c in enumerate(F["cams"]):
        fw, up = Vector(c["f"]), Vector(c["up"])
        right = fw.cross(up).normalized()
        up = right.cross(fw).normalized()
        m = Matrix((right, up, -fw)).transposed()
        co.location = c["pos"]
        co.rotation_quaternion = m.to_quaternion()
        cd.lens = 12.0 / math.tan(math.radians(c["fov"]) / 2)
        soft = c["soft"]
        far = max(c["focus"], 0.2) if soft < 1 else 3.0
        cd.dof.focus_distance = far * (1 - soft) + near_focus * soft
        cd.dof.aperture_fstop = P("fstop", 2.2) * (1 - soft) + P("nearfstop", 2.4) * soft
        co.keyframe_insert("location", frame=f + 1)
        co.keyframe_insert("rotation_quaternion", frame=f + 1)
        cd.keyframe_insert("lens", frame=f + 1)
        cd.dof.keyframe_insert("focus_distance", frame=f + 1)
        cd.dof.keyframe_insert("aperture_fstop", frame=f + 1)
    for idb in (co, cd):
        if idb.animation_data and idb.animation_data.action:
            for fc in fcurves(idb.animation_data.action):
                for kp in fc.keyframe_points:
                    kp.interpolation = "LINEAR"
    return co


def fcurves(action):
    """Blender 5's layered actions keep F-curves in channelbags; older ones on the action."""
    if hasattr(action, "fcurves") and len(getattr(action, "fcurves", [])):
        return list(action.fcurves)
    out = []
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            for bag in getattr(strip, "channelbags", []):
                out.extend(bag.fcurves)
    return out


# ---------------------------------------------------------------- render

def setup_render(w, h):
    r = scene.render
    r.resolution_x, r.resolution_y, r.resolution_percentage = w, h, 100
    r.fps = int(FPS)
    r.image_settings.file_format = "PNG"
    r.image_settings.color_depth = "16" if P("depth16", 0) else "8"
    r.dither_intensity = 1.0
    r.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - " + {0: "Base Contrast", 1: "Medium High Contrast", 2: "High Contrast"}[int(P("look", 1))]
    except Exception:
        pass
    scene.view_settings.exposure = P("exposure", 0.0)
    r.use_motion_blur = bool(P("mblur", 1))
    r.motion_blur_shutter = P("shutter", 0.5)
    scene.frame_start, scene.frame_end = 1, F["frames"]
    if args.engine == "cycles":
        r.engine = "CYCLES"
        # The GPU: Metal on Nick's Mac; on a PC (docs/marketing/store/video.md, the PC render) an NVIDIA card's OptiX,
        # else CUDA, HIP or oneAPI. With no GPU it stops rather than crawl on the CPU for days.
        prefs = bpy.context.preferences.addons["cycles"].preferences
        kinds = {"auto": ["METAL"] if sys.platform == "darwin" else ["OPTIX", "CUDA", "HIP", "ONEAPI"]}.get(
            args.device.lower(), [args.device.upper()])
        used = []
        for kind in kinds:
            try:
                prefs.compute_device_type = kind
            except TypeError:
                continue
            prefs.get_devices()
            gpus = [dv for dv in prefs.devices if dv.type == kind]
            if gpus:
                for dv in prefs.devices:
                    dv.use = dv.type == kind
                used = [f"{kind} {dv.name}" for dv in gpus]
                break
        if not used:
            print("NO_GPU: Cycles found no GPU (" + ", ".join(kinds) + ")", flush=True)
            sys.exit(3)
        print("DEVICE " + ", ".join(used), flush=True)
        c = scene.cycles
        c.device = "GPU"
        c.samples = args.samples
        c.use_adaptive_sampling = True
        c.adaptive_threshold = P("noise", 0.02)
        c.use_denoising = True
        c.denoiser = "OPENIMAGEDENOISE"
        c.volume_step_rate = P("steprate", 2.0)
        c.volume_max_steps = 256
        c.max_bounces = 3
        c.volume_bounces = 0
        c.transparent_max_bounces = 4
        c.use_light_tree = True
        c.light_sampling_threshold = 0.01
    else:
        r.engine = "BLENDER_EEVEE"
        e = scene.eevee
        e.taa_render_samples = args.samples
        e.volumetric_tile_size = str(int(P("voltile", 4)))
        e.volumetric_samples = int(P("volsamples", 96))
        e.volumetric_start, e.volumetric_end = 0.05, P("volend", 40)
        e.use_volumetric_shadows = False
    comp()


def comp():
    """Bloom for the stars, so each sits in its own light as the app's do, and a soft vignette."""
    ng = bpy.data.node_groups.new("Comp", "CompositorNodeTree")
    ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    scene.compositing_node_group = ng
    rl = ng.nodes.new("CompositorNodeRLayers")
    gl = ng.nodes.new("CompositorNodeGlare")
    gl.inputs["Type"].default_value = "Bloom"
    gl.inputs["Threshold"].default_value = P("bloomthr", 0.8)
    gl.inputs["Strength"].default_value = P("bloom", 0.8)
    gl.inputs["Size"].default_value = P("bloomsize", 0.75)
    ng.links.new(rl.outputs["Image"], gl.inputs["Image"])
    el = ng.nodes.new("CompositorNodeEllipseMask")
    el.inputs["Size"].default_value = (1.35, 1.0)
    bl = ng.nodes.new("CompositorNodeBlur")
    bl.inputs["Size"].default_value = (220, 220)
    ng.links.new(el.outputs["Mask"], bl.inputs["Image"])
    mr = ng.nodes.new("ShaderNodeMapRange")
    mr.inputs["To Min"].default_value = P("vignette", 0.7)
    ng.links.new(bl.outputs["Image"], mr.inputs["Value"])
    mx = ng.nodes.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    mx.inputs["Factor"].default_value = 1.0
    ng.links.new(gl.outputs["Image"], [s for s in mx.inputs if s.name == "A" and s.type == "RGBA"][0])
    ng.links.new(mr.outputs["Result"], [s for s in mx.inputs if s.name == "B" and s.type == "RGBA"][0])
    go = ng.nodes.new("NodeGroupOutput")
    ng.links.new([s for s in mx.outputs if s.name == "Result" and s.type == "RGBA"][0], go.inputs[0])


def main():
    t0 = time.time()
    make_world()
    make_nebula()
    make_dust()
    make_stars()
    runs = make_lines()
    if not F.get("still"):
        make_route_light(runs)
    make_camera()
    w, h = map(int, args.res.split("x"))
    setup_render(w, h)
    print(f"SCENE built in {time.time() - t0:.1f}s")
    if args.save:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, args.save))
    out = os.path.join(ROOT, args.out)
    os.makedirs(out, exist_ok=True)
    if args.frames:
        todo = [int(v) for v in args.frames.split(",")]
    else:
        todo = [f for f in range(F["frames"]) if f % args.every == args.part]
    total = time.time()
    for f in todo:
        path = os.path.join(out, f"{f:04d}.png")
        if args.skip_existing and os.path.exists(path):
            continue
        scene.frame_set(f + 1)
        scene.render.filepath = path
        t = time.time()
        bpy.ops.render.render(write_still=True)
        print(f"FRAME {f} ({f / FPS:.2f}s) in {time.time() - t:.1f}s", flush=True)
    print(f"DONE {len(todo)} frames in {time.time() - total:.1f}s")


main()

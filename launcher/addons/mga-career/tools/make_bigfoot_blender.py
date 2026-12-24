#!/usr/bin/env python3
"""Build the realistic Bigfoot (a Gigantopithecus-style giant ape walking upright) in Blender.

    python3 tools/make_bigfoot_blender.py OUT_DIR [--faces 18000] [--tex 1024] [--preview]

Runs Blender as a Python module (pip package `bpy`, Blender 5.x), headless. Writes:
    OUT_DIR/bigfoot.glb          textured mesh, Y up, face toward +Z (glTF)
    OUT_DIR/bigfoot-color.png    the one baked texture (fur colour times ambient occlusion)
    OUT_DIR/preview-*.png        with --preview: front, side and three-quarter renders
Then tools/glb_to_ac.py turns bigfoot.glb into Models/bigfoot.ac + bigfoot.png.

How he's made: a skin-modifier skeleton (joints with radii) for an organic body, smoothed,
voxel-remeshed, roughened with a shaggy-fur displacement, cut to about --faces triangles,
unwrapped, and his colour baked from a procedural fur shader (long, mostly vertical strands,
lighter and darker locks, dark bare skin on the face, palms and soles) times ambient occlusion.

The head and jaw follow data/gigantopithecus-jaw.json: a deep lower jaw (corpus about 80 mm
under the tooth row, symphysis about 1.34 times that), a muzzle front only as wide as the
cheek-tooth stretch P4-M2 (bicanine breadth about 50 mm of bone), a cheek-tooth row about
82 mm, a crest on top for the chewing muscles, low brow. Soft tissue and fur are added over
the bone sizes. Body height 2.74 m (9 ft), long arms (fingertips at the knees), a big gut for
a plant diet, 20-inch feet to match the footprints in the hunt's stories.
Original work, GPL-2.0-or-later (fgfs-mga).
"""
import argparse
import json
import math
import os
import sys

import bpy
import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
FACE = (0.0, 0.0, 2.5)    # set from the skeleton: where the head is
JAW = os.path.join(HERE, "..", "data", "gigantopithecus-jaw.json")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ---------------------------------------------------------------- skeleton
# Blender axes: Z up, character faces -Y, +X is his left. Metres. Each joint: (x, y, z, rx, ry)
# rx is the half-width across the body (x), ry the half-depth (front to back).
def skeleton(jaw):
    d = jaw["derived_targets_mm"]
    corpus = d["corpus_height_at_M2"]["value"] / 1000.0          # 0.080
    symph = d["symphysis_length"]["value"] / 1000.0               # 0.107
    bican = d["bicanine_breadth"]["value"] / 1000.0               # 0.0495
    row = d["cheek_tooth_row_P3_M3"]["value"] / 1000.0            # 0.0819
    tissue = 0.022    # skin, muscle and short facial hair over the bone

    J = {}
    E = []

    K = 1.085    # stretch the body to 2.74 m; the head keeps its true size (offsets below)

    def j(name, x, y, z, rx, ry, head=False):
        J[name] = (x, y, z if head else z * K, rx, ry)

    def e(a, b):
        E.append((a, b))

    # trunk: barrel chest, huge shoulders, a big gut for a plant diet, leaning a little forward
    j("pelvis", 0, 0.03, 1.08, 0.33, 0.25)
    j("belly", 0, -0.05, 1.36, 0.42, 0.37)
    j("chest", 0, -0.03, 1.70, 0.49, 0.36)
    j("upchest", 0, 0.00, 1.95, 0.46, 0.31)
    j("neck", 0, -0.06, 2.12, 0.21, 0.20)
    for a, b in (("pelvis", "belly"), ("belly", "chest"), ("chest", "upchest"), ("upchest", "neck")):
        e(a, b)
    for s in (1, -1):
        L = "L" if s > 0 else "R"
        j("sh" + L, s * 0.55, 0.02, 1.98, 0.17, 0.17)
        e("upchest", "sh" + L)
        j("trap" + L, s * 0.27, 0.06, 2.12, 0.15, 0.13)       # muscle mass up toward the head
        e("upchest", "trap" + L)          # the skin modifier needs a tree: no loops
    # head: set low and forward on the shoulders (no long neck), brain case, small crest for the
    # chewing muscles, a heavy low brow, a projecting muzzle and a deep V-shaped lower jaw
    hx, hy, hz = 0.0, -0.14, 2.36 * K
    j("head", hx, hy, hz, 0.17, 0.18, True)
    j("crest", hx, hy + 0.04, hz + 0.10, 0.07, 0.09, True)      # rounded top of the head
    j("brow", hx, hy - 0.14, hz + 0.06, 0.14, 0.055, True)
    j("snout", hx, hy - 0.225, hz - 0.05, (bican + 0.05) / 2 + tissue, 0.075, True)
    tooth_z = hz - 0.09
    jaw_front_y = hy - 0.225
    j("chin", hx, jaw_front_y + 0.01, tooth_z - corpus * 0.55, bican / 2 + tissue, 0.045, True)
    back_y = jaw_front_y + symph * 0.35 + row + 0.045
    for s in (1, -1):
        L = "L" if s > 0 else "R"
        j("jaw" + L, s * (0.075 + tissue), back_y, tooth_z - corpus * 0.6, 0.055, 0.06, True)
        e("chin", "jaw" + L)
        j("ear" + L, s * 0.17, hy + 0.02, hz + 0.02, 0.025, 0.035, True)
        e("head", "ear" + L)
    e("neck", "head"); e("head", "crest"); e("head", "brow"); e("brow", "snout"); e("snout", "chin")
    # arms: long and heavy, hanging a little forward, fingertips at the knees
    for s in (1, -1):
        L = "L" if s > 0 else "R"
        j("elb" + L, s * 0.66, -0.03, 1.42, 0.13, 0.13)
        j("wri" + L, s * 0.68, -0.12, 0.86, 0.085, 0.075)
        j("hand" + L, s * 0.69, -0.14, 0.72, 0.10, 0.055)
        j("fing" + L, s * 0.68, -0.15, 0.54, 0.07, 0.04)
        j("thumb" + L, s * 0.61, -0.20, 0.68, 0.035, 0.035)
        e("sh" + L, "elb" + L); e("elb" + L, "wri" + L); e("wri" + L, "hand" + L)
        e("hand" + L, "fing" + L); e("hand" + L, "thumb" + L)
    # legs: short and thick, mid-stride (his left foot forward); 20-inch feet
    for s, fwd in ((1, -0.13), (-1, 0.11)):
        L = "L" if s > 0 else "R"
        j("hip" + L, s * 0.20, 0.03, 0.98, 0.20, 0.20)
        j("knee" + L, s * 0.22, fwd * 0.6 - 0.03, 0.56, 0.14, 0.14)
        j("ank" + L, s * 0.22, fwd, 0.12, 0.085, 0.085)
        j("heel" + L, s * 0.22, fwd + 0.08, 0.05, 0.07, 0.055)
        j("toe" + L, s * 0.23, fwd - 0.40, 0.045, 0.095, 0.04)
        e("pelvis", "hip" + L); e("hip" + L, "knee" + L); e("knee" + L, "ank" + L)
        e("ank" + L, "heel" + L); e("ank" + L, "toe" + L)
    J["_face"] = (hx, hy, hz, 0, 0)
    return J, E


def build_body(J, E):
    names = [n for n in J if not n.startswith("_")]
    idx = {n: i for i, n in enumerate(names)}
    me = bpy.data.meshes.new("bigfoot")
    me.from_pydata([J[n][:3] for n in names], [(idx[a], idx[b]) for a, b in E], [])
    me.update()
    ob = bpy.data.objects.new("bigfoot", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    sk = ob.modifiers.new("skin", "SKIN")
    sk.use_smooth_shade = True
    sk.branch_smoothing = 0.6
    for n in names:
        sv = me.skin_vertices[0].data[idx[n]]
        sv.radius = (J[n][3], J[n][4])
        sv.use_root = (n == "pelvis")
    sub = ob.modifiers.new("smooth", "SUBSURF")
    sub.levels = 2
    sub.render_levels = 2
    rem = ob.modifiers.new("remesh", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = 0.014
    rem.use_smooth_shade = True
    sm = ob.modifiers.new("relax", "SMOOTH")
    sm.factor = 0.6
    sm.iterations = 4
    apply_all(ob)
    sculpt_face(ob)
    # the face stays smooth skin: fur displacement fades out over the face
    hx, hy, hz = FACE
    vg = ob.vertex_groups.new(name="fur")
    for v in ob.data.vertices:
        dx = (v.co.x - hx) / 0.13
        dy = (v.co.y - (hy - 0.17)) / 0.13
        dz = (v.co.z - (hz - 0.03)) / 0.17
        r = math.sqrt(dx * dx + dy * dy + dz * dz)
        w = min(1.0, max(0.0, (r - 0.9) / 0.5))
        vg.add([v.index], w, "REPLACE")
    # shaggy fur: long locks hanging down (noise stretched along Z), then finer clumps
    t1 = bpy.data.textures.new("locks", "CLOUDS")
    t1.noise_scale = 0.05
    t1.noise_depth = 3
    st = bpy.data.objects.new("lockdir", None)      # stretches the noise 5 times along Z
    st.scale = (1.0, 1.0, 5.0)
    bpy.context.scene.collection.objects.link(st)
    d1 = ob.modifiers.new("locks", "DISPLACE")
    d1.texture = t1
    d1.texture_coords = "OBJECT"
    d1.texture_coords_object = st
    d1.strength = 0.035
    d1.vertex_group = "fur"
    d1.mid_level = 0.5
    t2 = bpy.data.textures.new("clumps", "VORONOI")
    t2.noise_scale = 0.035
    d2 = ob.modifiers.new("clumps", "DISPLACE")
    d2.texture = t2
    d2.texture_coords = "OBJECT"
    d2.strength = 0.012
    d2.mid_level = 0.3
    d2.vertex_group = "fur"
    sm2 = ob.modifiers.new("settle", "SMOOTH")    # takes the spikes out of the locks
    sm2.factor = 0.5
    sm2.iterations = 1
    sm3 = ob.modifiers.new("faceskin", "SMOOTH")   # smooth skin on the face only
    sm3.factor = 1.0
    sm3.iterations = 14
    sm3.vertex_group = "fur"
    sm3.invert_vertex_group = True
    apply_all(ob)
    return ob


def apply_all(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)


def sculpt_face(ob):
    """Shape a gentle ape face into the smooth front of the head: a soft brow, a broad flat nose
    and a full muzzle. Soft bumps only; no deep eye sockets (they read as a frightening gash)."""
    hx, hy, hz = FACE
    front = hy - 0.16

    def bump(v, cx, cz, rad, amount):
        d = math.hypot(abs(v.co.x) - cx, v.co.z - cz) / rad
        if d < 1.0 and v.co.y < hy - 0.02:      # anywhere on the front half of the head
            v.co.y -= amount * (1.0 - d * d) ** 2     # negative amount pushes in

    for v in ob.data.vertices:
        if v.co.z < hz - 0.25 or v.co.z > hz + 0.15 or abs(v.co.x) > 0.16:
            continue
        bump(v, 0.045, hz + 0.05, 0.065, 0.010)      # soft brow over each eye
        bump(v, 0.0, hz - 0.055, 0.05, 0.006)        # broad flat nose
        bump(v, 0.0, hz - 0.10, 0.075, 0.012)        # full, rounded muzzle
        # round, full cheeks (all those blueberries): nothing on the face sits behind a smooth
        # rounded muzzle surface, so no hollow beside the nose can read as a big dark eye
        ex, ey, ez = 0.135, 0.15, 0.115
        cy, cz = hy - 0.075, hz - 0.055
        q = 1.0 - (v.co.x / ex) ** 2 - ((v.co.z - cz) / ez) ** 2
        if q > 0.0 and v.co.y < hy:
            ye = cy - ey * math.sqrt(q)
            if v.co.y > ye:
                v.co.y = ye
        bump(v, 0.085, hz - 0.035, 0.075, 0.040)     # full cheeks: fill the fold beside the nose
        bump(v, 0.070, hz - 0.075, 0.06, 0.022)      # (left hollow, the folds read as a second
        bump(v, 0.060, hz - 0.005, 0.045, 0.012)     # pair of big dark eyes)


def stretch_locks(ob):
    """Pull the fur displacement down a little where it's hanging (arms, flanks), so locks read
    as hanging hair: move each vertex down by a share of its outward offset on side surfaces."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    for v in bm.verts:
        n = v.normal
        side = 1.0 - abs(n.z)
        if side > 0.6 and v.co.z > 0.5:
            v.co.z -= 0.012 * side
    bm.to_mesh(ob.data)
    bm.free()


def add_locks(ob, count, seed=7):
    """Hang tapered locks of hair (three-sided cones, root buried in the body) from the sides
    and undersides: shoulders, back, arms, flanks and thighs. This is what makes him read as
    shaggy instead of a smooth suit. Face, palms, soles and the top of the head get none."""
    import random
    rnd = random.Random(seed)
    from mathutils import Vector
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    uvl = bm.loops.layers.uv.active
    faces = [f for f in bm.faces]
    areas = [f.calc_area() for f in faces]
    total = sum(areas)
    cum = []
    acc = 0.0
    for a in areas:
        acc += a
        cum.append(acc)
    import bisect
    hx, hy, hz = FACE
    made = 0
    tries = 0
    while made < count and tries < count * 20:
        tries += 1
        f = faces[min(len(faces) - 1, bisect.bisect(cum, rnd.random() * total))]
        c = f.calc_center_median()
        n = f.normal
        if n.z > 0.55 or c.z < 0.25:
            continue                       # tops of shoulders and head, feet
        if c.z > hz - 0.26 and c.y < hy - 0.02 and abs(c.x) < 0.16:
            continue                       # the face
        # longer hair on the forearms, shoulders and back, shorter on the legs
        L = rnd.uniform(0.09, 0.15) if c.z < 1.0 else rnd.uniform(0.12, 0.24)
        r = rnd.uniform(0.018, 0.032)
        root = c - n * 0.015
        down = Vector((rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), -1.0)).normalized()
        tip = root + down * L + n * (0.025 + 0.25 * L * max(0.0, -n.z + 0.3))
        # a small triangle at the root, square to the lock
        side = n.cross(down)
        if side.length < 1e-4:
            continue
        side.normalize()
        up2 = down.cross(side).normalized()
        ring = []
        for k in range(3):
            ang = 2 * math.pi * k / 3
            ring.append(bm.verts.new(root + (side * math.cos(ang) + up2 * math.sin(ang)) * r))
        t = bm.verts.new(tip)
        # the lock shows the body's baked colour where it grows (its texture coordinates all
        # point at that spot), so the locks take no room of their own in the texture
        uv = sum((lp[uvl].uv for lp in f.loops), Vector((0.0, 0.0))) / len(f.loops)
        for k in range(3):
            nf = bm.faces.new((ring[k], ring[(k + 1) % 3], t))
            for lp in nf.loops:
                lp[uvl].uv = uv
        made += 1
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    return made


def decimate(ob, faces):
    tri = ob.modifiers.new("tri", "TRIANGULATE")
    apply_all(ob)
    n = len(ob.data.polygons)
    if n > faces:
        dec = ob.modifiers.new("dec", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = faces / n
        dec.use_symmetry = True
        dec.symmetry_axis = "X"
        apply_all(ob)
    # every face wound outward: a flipped face where a lock folded over renders black
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    return n, len(ob.data.polygons)


def unwrap(ob):
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.008, area_weight=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")


# ---------------------------------------------------------------- fur colour
def fur_material(ob, face_at):
    mat = bpy.data.materials.new("fur")
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N = nt.nodes.new
    L = nt.links.new
    out = N("ShaderNodeOutputMaterial")
    bsdf = N("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.9
    L(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tc = N("ShaderNodeTexCoord")
    sep = N("ShaderNodeSeparateXYZ")
    L(tc.outputs["Object"], sep.inputs["Vector"])
    # strands: noise squeezed across, long along Z
    mp = N("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (55.0, 55.0, 5.0)
    L(tc.outputs["Object"], mp.inputs["Vector"])
    strands = N("ShaderNodeTexNoise")
    strands.inputs["Scale"].default_value = 1.0
    strands.inputs["Detail"].default_value = 6.0
    strands.inputs["Roughness"].default_value = 0.65
    L(mp.outputs["Vector"], strands.inputs["Vector"])
    locks = N("ShaderNodeTexNoise")          # big lighter and darker patches
    locks.inputs["Scale"].default_value = 3.0
    locks.inputs["Detail"].default_value = 2.0
    L(tc.outputs["Object"], locks.inputs["Vector"])
    ramp = N("ShaderNodeValToRGB")           # fur colours: dark roots to sun-bleached tips
    ramp.color_ramp.elements[0].position = 0.30
    # colours are linear (Blender); shown as about (0.26, 0.15, 0.08) and (0.62, 0.40, 0.24) in sRGB
    ramp.color_ramp.elements[0].color = (0.052, 0.015, 0.004, 1)
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = (0.27, 0.12, 0.05, 1)    # about (0.56, 0.38, 0.25) sRGB
    mixf = N("ShaderNodeMath"); mixf.operation = "MULTIPLY_ADD"
    mixf.inputs[1].default_value = 0.75
    L(strands.outputs["Fac"], mixf.inputs[0])
    sc = N("ShaderNodeMath"); sc.operation = "MULTIPLY"; sc.inputs[1].default_value = 0.35
    L(locks.outputs["Fac"], sc.inputs[0])
    L(sc.outputs["Value"], mixf.inputs[2])
    L(mixf.outputs["Value"], ramp.inputs["Fac"])
    # bare skin: face front, palms and soles (dark grey-brown, like an orangutan's)
    def band(src, lo0, lo1, hi0, hi1):
        a = N("ShaderNodeMapRange"); a.inputs[1].default_value = lo0; a.inputs[2].default_value = lo1
        b = N("ShaderNodeMapRange"); b.inputs[1].default_value = hi1; b.inputs[2].default_value = hi0
        L(src, a.inputs[0]); L(src, b.inputs[0])
        m = N("ShaderNodeMath"); m.operation = "MULTIPLY"
        L(a.outputs[0], m.inputs[0]); L(b.outputs[0], m.inputs[1])
        return m.outputs[0]
    absx = N("ShaderNodeMath"); absx.operation = "ABSOLUTE"
    L(sep.outputs["X"], absx.inputs[0])
    negy = N("ShaderNodeMath"); negy.operation = "MULTIPLY"; negy.inputs[1].default_value = -1.0
    L(sep.outputs["Y"], negy.inputs[0])
    face = N("ShaderNodeMath"); face.operation = "MULTIPLY"
    hx, hy, hz = face_at
    f1 = band(sep.outputs["Z"], hz - 0.21, hz - 0.15, hz + 0.02, hz + 0.06)   # hairy forehead above the brow
    f2 = band(negy.outputs[0], -hy + 0.10, -hy + 0.14, 5.0, 5.1)
    L(f1, face.inputs[0]); L(f2, face.inputs[1])
    face2 = N("ShaderNodeMath"); face2.operation = "MULTIPLY"
    f3 = band(absx.outputs[0], -1.0, -0.9, 0.065, 0.125)   # hair on the cheeks, like a beard
    L(face.outputs[0], face2.inputs[0]); L(f3, face2.inputs[1])
    soles = band(sep.outputs["Z"], -1.0, -0.9, 0.015, 0.035)
    skin = N("ShaderNodeMath"); skin.operation = "MAXIMUM"; skin.use_clamp = True
    L(face2.outputs[0], skin.inputs[0]); L(soles, skin.inputs[1])
    mixc = N("ShaderNodeMix"); mixc.data_type = "RGBA"
    L(skin.outputs[0], mixc.inputs["Factor"])
    L(ramp.outputs["Color"], mixc.inputs[6])
    mixc.inputs[7].default_value = (0.085, 0.040, 0.022, 1)   # about (0.32, 0.22, 0.16) sRGB, warm leathery brown
    # face details painted on the skin: eyes (brown iris, dark pupil), nostrils, mouth line
    comb = N("ShaderNodeCombineXYZ")
    L(absx.outputs[0], comb.inputs["X"]); L(sep.outputs["Z"], comb.inputs["Z"])

    def spot(cx, cz, r_in, r_out, sx=1.0):
        sc = N("ShaderNodeVectorMath"); sc.operation = "MULTIPLY"
        sc.inputs[1].default_value = (1.0 / sx, 1.0, 1.0)
        L(comb.outputs[0], sc.inputs[0])
        dd = N("ShaderNodeVectorMath"); dd.operation = "DISTANCE"
        dd.inputs[1].default_value = (cx / sx, 0.0, cz)
        L(sc.outputs[0], dd.inputs[0])
        mr = N("ShaderNodeMapRange"); mr.inputs[1].default_value = r_out; mr.inputs[2].default_value = r_in
        L(dd.outputs["Value"], mr.inputs[0])
        m = N("ShaderNodeMath"); m.operation = "MULTIPLY"
        L(mr.outputs[0], m.inputs[0]); L(f2, m.inputs[1])
        return m.outputs[0]

    col = mixc.outputs[2]
    # a smile: the mouth line rises toward its corners (z measured up from a curve z = 4 x^2)
    xsq = N("ShaderNodeMath"); xsq.operation = "MULTIPLY"
    L(absx.outputs[0], xsq.inputs[0]); L(absx.outputs[0], xsq.inputs[1])
    curve = N("ShaderNodeMath"); curve.operation = "MULTIPLY_ADD"
    L(xsq.outputs[0], curve.inputs[0]); curve.inputs[1].default_value = -4.0
    L(sep.outputs["Z"], curve.inputs[2])
    smile = band(curve.outputs[0], hz - 0.118, hz - 0.114, hz - 0.110, hz - 0.106)
    sm_w = band(absx.outputs[0], -1.0, -0.9, 0.035, 0.05)
    smf = N("ShaderNodeMath"); smf.operation = "MULTIPLY"
    L(smile, smf.inputs[0]); L(sm_w, smf.inputs[1])
    smf2 = N("ShaderNodeMath"); smf2.operation = "MULTIPLY"
    L(smf.outputs[0], smf2.inputs[0]); L(f2, smf2.inputs[1])
    for mask, rgb in ((spot(0.0, hz - 0.095, 0.035, 0.060, sx=1.3), (0.15, 0.085, 0.055)),  # lighter muzzle
                      (spot(0.080, hz - 0.045, 0.025, 0.050), (0.14, 0.080, 0.052)),        # lighter cheeks
                      (spot(0.050, hz + 0.010, 0.019, 0.023), (0.10, 0.045, 0.018)),        # warm brown iris
                      (spot(0.050, hz + 0.010, 0.008, 0.011), (0.015, 0.008, 0.004)),       # pupil
                      (spot(0.045, hz + 0.016, 0.0028, 0.0042), (0.80, 0.78, 0.74)),        # catchlight
                      (spot(0.017, hz - 0.066, 0.005, 0.008), (0.03, 0.015, 0.010)),        # nostrils
                      (smf2.outputs[0], (0.035, 0.016, 0.010))):                           # smile
        mx = N("ShaderNodeMix"); mx.data_type = "RGBA"
        L(mask, mx.inputs["Factor"]); L(col, mx.inputs[6])
        mx.inputs[7].default_value = rgb + (1,)
        col = mx.outputs[2]
    L(col, bsdf.inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return mat


def bake(ob, mat, size, outdir):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 16
    sc.render.bake.margin = 16
    # occlusion over a short reach only (6 cm): fur clumps and folds darken, but the face, set
    # back inside his hair, doesn't fill with shadow (that read as a second pair of big eyes)
    if sc.world is None:
        sc.world = bpy.data.worlds.new("bake")
    sc.world.light_settings.distance = 0.06
    nt = mat.node_tree
    imgs = {}
    for kind in ("DIFFUSE", "AO"):
        img = bpy.data.images.new("bake-" + kind, size, size)
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        for n in nt.nodes:
            n.select = False
        node.select = True
        nt.nodes.active = node
        if kind == "DIFFUSE":
            bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True)
        else:
            sc.cycles.samples = 64
            bpy.ops.object.bake(type="AO", use_clear=True)
        imgs[kind] = img
        nt.nodes.remove(node)
    import numpy as np
    c = np.array(imgs["DIFFUSE"].pixels[:]).reshape(size, size, 4)
    a = np.array(imgs["AO"].pixels[:]).reshape(size, size, 4)
    out = c.copy()
    # occlusion darkens the folds, but never past 60%: where the shaggy displacement folds the
    # surface into itself the bake reads fully occluded and would leave black spots
    out[:, :, :3] = c[:, :, :3] * (0.6 + 0.4 * np.clip(a[:, :, :1], 0.0, 1.0))
    # texels no island covers (even after the bake margin) get the average fur colour, so a
    # blurred mipmap far away never mixes black into him
    baked = c[:, :, :3].sum(axis=2) > 0.003
    mean = out[baked][:, :3].mean(axis=0)
    out[~baked, :3] = mean
    out[:, :, 3] = 1.0
    final = bpy.data.images.new("bigfoot-color", size, size)
    final.pixels[:] = out.ravel()
    final.filepath_raw = os.path.join(outdir, "bigfoot-color.png")
    final.file_format = "PNG"
    final.save()
    return final


def textured_material(ob, img):
    mat = bpy.data.materials.new("bigfoot")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.9
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)


def previews(ob, outdir):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 32
    sc.render.resolution_x = 520
    sc.render.resolution_y = 640
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.65, 0.8, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 50
    sc.collection.objects.link(cam)
    sc.camera = cam
    import mathutils
    for name, ang, h, dist, look in (("front", 0, 1.45, 6.5, 1.40), ("side", 90, 1.45, 6.5, 1.40),
                                     ("threequarter", 35, 1.45, 6.5, 1.40), ("head", 20, 2.52, 1.5, 2.50)):
        a = math.radians(ang)
        cam.location = (dist * math.sin(a), -dist * math.cos(a), h)
        d = mathutils.Vector((0, 0, look)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(outdir, f"preview-{name}.png")
        bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("outdir")
    ap.add_argument("--faces", type=int, default=18000)
    ap.add_argument("--tex", type=int, default=2048)
    ap.add_argument("--preview", action="store_true")
    ap.add_argument("--locks", type=int, default=1100)
    a = ap.parse_args(argv)
    os.makedirs(a.outdir, exist_ok=True)
    jaw = json.load(open(JAW))
    reset()
    J, E = skeleton(jaw)
    global FACE
    FACE = J["_face"][:3]
    ob = build_body(J, E)
    stretch_locks(ob)
    before, after = decimate(ob, a.faces - 3 * a.locks)
    unwrap(ob)
    mat = fur_material(ob, J["_face"][:3])
    img = bake(ob, mat, a.tex, a.outdir)       # the body alone, so the locks cast no bake shadow
    locks = add_locks(ob, a.locks)
    after = len(ob.data.polygons)
    textured_material(ob, img)
    dims = ob.dimensions
    print(f"bigfoot: {after} triangles with {locks} locks (body from {before}); {dims.z:.2f} m tall, {dims.x:.2f} m wide, {dims.y:.2f} m deep")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(a.outdir, "bigfoot.glb"), export_format="GLB",
                              use_selection=True, export_yup=True,
                              export_materials="EXPORT", export_image_format="AUTO")
    if a.preview:
        previews(ob, a.outdir)


if __name__ == "__main__":
    main()

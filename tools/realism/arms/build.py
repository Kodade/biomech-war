"""Shared gloves and rig with faction-specific tailoring. Author dimensions in weapon-space mm."""

import os
from itertools import pairwise
from math import cos, radians, sin, tau
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, kdtree
from mathutils import Vector as V

infiltrator = os.getenv("INFILTRATOR") == "1"
variant = "infiltrator" if infiltrator else "resistance"
out = Path(os.environ["OUT"])
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30
X, Y, Z = [V(row) for row in Matrix.Identity(3)]
to_blender = Matrix.Rotation(radians(90), 3, "X")


def rx(a):
    return Matrix.Rotation(radians(a), 3, "X")


# The base shell is fused before binding. Keep tailoring separate for editing.
bones, parts = {}, []


def bone(name, start, end, parent=None):
    bones[name] = (start, end, parent)
    return name


def mix(a, b, t):
    return {a: 1 - t, b: t}


class Surface:
    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.weights = [], [], []

    def loft(self, rows, axis, n=16, folds=False):
        first = len(self.verts)
        for i, (p, w, h, weight) in enumerate(rows):
            d = (rows[min(len(rows) - 1, i + 1)][0] - rows[max(0, i - 1)][0]).normalized()
            v = d.cross(axis).normalized()
            u = v.cross(d)
            for j in range(n):
                a = tau * j / n
                r = 1
                if folds:
                    # Bias-cut fabric bunches diagonally behind the strap.
                    t = i / (len(rows) - 1)
                    f = 34 * t + 2.3 * sin(2 * a + 7 * t) + 1.4 * sin(a - 4 * t)
                    r += (0.064 * sin(f) - 0.096 * max(0, cos(f)) ** 5) * (0.3 + t)
                    r += 0.032 * sin(5 * a + 8 * t) + 0.018 * cos(9 * a - 3 * t)
                self.verts.append(p + r * (u * w * cos(a) + v * h * sin(a)))
                self.weights.append(weight)
                if i:
                    k = first + i * n + j
                    l = first + i * n + (j + 1) % n
                    self.faces.append((k - n, l - n, l, k))
        self.faces.extend(
            [list(reversed(range(first, first + n))), list(range(len(self.verts) - n, len(self.verts)))]
        )

    def bead(self, a, b, r, weight, axis=Y, aspect=1):
        d = b - a
        if abs(d.normalized().dot(axis)) > 0.97:
            axis = X if abs(d.normalized().x) < 0.9 else Z
        self.loft(
            [
                (a + d * t, r * s, r * s * aspect, weight)
                for t, s in [(0, 0.34), (0.14, 0.91), (0.32, 1), (0.78, 0.98), (1, 0.48)]
            ],
            axis,
            5 if self.name == "Flax" else 10,
        )

    def finish(self, fuse=False):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        obj = bpy.data.objects.new(self.name, mesh)
        scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        if fuse:
            # A closed shell avoids detached fingers even in the open pose.
            mesh.remesh_voxel_size = 1.65
            bpy.ops.object.voxel_remesh()
            sm = obj.modifiers.new("Soften", "SMOOTH")
            sm.factor, sm.iterations = 0.74, 4
            bpy.ops.object.modifier_apply(modifier=sm.name)
            dec = obj.modifiers.new("Retopology", "DECIMATE")
            dec.ratio = 0.24
            bpy.ops.object.modifier_apply(modifier=dec.name)
            tree = kdtree.KDTree(len(self.verts))
            for i, p in enumerate(self.verts):
                tree.insert(p, i)
            tree.balance()

            def interpolate(p):
                total = {}
                for _, i, d in tree.find_n(p, 10):
                    for key, value in self.weights[i].items():
                        total[key] = total.get(key, 0) + value / (4 + d * d)
                top = sorted(total.items(), key=lambda pair: -pair[1])[:4]
                return {k: w / sum(v for _, v in top) for k, w in top}

            self.weights = [interpolate(v.co) for v in mesh.vertices]
        # Planar islands share a seamless repeat, with equal density on both arms.
        import bmesh

        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        uv = mesh.uv_layers.new()
        for face in mesh.polygons:
            face.use_smooth = True
            k = max(range(3), key=lambda i: abs(face.normal[i]))
            for loop in face.loop_indices:
                p = mesh.vertices[mesh.loops[loop].vertex_index].co
                uv.data[loop].uv = (p[(k + 1) % 3] / 185, p[(k + 2) % 3] / 185)
        mesh.transform(to_blender.to_4x4() @ Matrix.Scale(0.001, 4))
        groups = {}
        for i, weights in enumerate(self.weights):
            for key, w in weights.items():
                if key not in groups:
                    groups[key] = obj.vertex_groups.new(name=key)
                if w > 0:
                    groups[key].add([i], w, "REPLACE")
        parts.append(obj)


shell = Surface("Glove")
cloth = Surface("Ripstop")
pads = Surface("Suede")
trim = Surface("Binding")
thread = Surface("Flax")
steel = Surface("Oxide")
wear = Surface("Scuff")
wrists = {}
if infiltrator:
    import sys

    sys.path.insert(0, str(Path(__file__).parent))
    from armor import gauntlet

    armor = [Surface(name) for name in ["Seal", "Carapace", "Titanium", "Status"]]


def model_arm(side):
    left = side == "L"
    s = -1 if left else 1
    center = V((0, 6, -213) if left else (0, -82, 102))
    rot = rx(-90 if left else -22)

    def grip(x, y, z):
        return center + rot @ V((s * x, y, z))

    wrist = grip(59, -63, -25) if left else grip(43, -9, 56)
    wrists[side] = wrist
    elbow = V((-218, -216, 16) if left else (199, -271, 274))
    d = (wrist - elbow).normalized()
    u = d.cross(Y).normalized() * s
    v = d.cross(u)
    upper = bone("Upper_" + side, elbow - d * 87, elbow)
    fore = bone("Forearm_" + side, elbow, elbow.lerp(wrist, 0.65), upper)
    twist = bone("Twist_" + side, elbow.lerp(wrist, 0.65), wrist, fore)
    hand = bone("Wrist_" + side, wrist, grip(33, 0, -7), twist)
    H = {hand: 1}
    # Underlayer, heel of palm and arched metacarpals.
    radius = 45 if left else 32
    rows = [
        (elbow - d * 83, 38, 40, {upper: 1}),
        (elbow, 37, 37, mix(upper, fore, 0.5)),
        (elbow.lerp(wrist, 0.5), 33, 30, {fore: 1}),
        (wrist - d * 43, 29, 25, {twist: 1}),
        (wrist - d * 12, 29, 24, mix(twist, hand, 0.27)),
        (wrist, 30, 23, mix(twist, hand, 0.63)),
        (grip(radius, 0, 36), 36, 19, H),
        (grip(radius, 2, 21), 43, 16, H),
        (grip(radius, 1, 5), 44, 15, H),
        (grip(radius, 0, -10), 39, 12, H),
        (grip(radius, 1, -16), 32, 8, H),
    ]
    if left:
        # The forearm enters across the heel, perpendicular to the fingers.
        # Fuse two rounded volumes instead of folding a single sweep back on itself.
        bridge = rows[:6] + [
            (grip(54, -43, -13), 27, 21, H),
            (grip(51, -23, -5), 24, 19, H),
            (grip(49, 1, -3), 18, 14, H),
        ]
        shell.loft(bridge, X, 32)
        rows = [
            (grip(46, -4, 23), 17, 7, H),
            (grip(46, 0, 18), 32, 13, H),
            (grip(45, 0, 10), 41, 16, H),
            (grip(45, 0, 0), 44, 16, H),
            (grip(44, 0, -11), 43, 13, H),
            (grip(42, 0, -18), 37, 9, H),
        ]
    shell.loft(rows, rot @ Y, 32)
    for i, name in enumerate(["Index", "Middle", "Ring", "Little", "Thumb"]):
        y = [32, 10, -11, -31, 0][i]
        r = [9.4, 9.6, 9, 8, 11][i]
        if i == 4:
            path = (
                [(46, 23, 12), (43, 45, 13), (41, 63, -4), (39, 77, -11)]
                if left
                else [(32, 18, 35), (6, 20, 39), (-22, 22, 36), (-30, 20, 10)]
            )
        elif left:
            path = [(43, y, -6), (32, y, -35), (4, y, -40), (-[19, 23, 21, 14][i], y, -38)]
        elif i == 0:
            path = [(32, y, -6), (30, 42, -34), (24, 50, -56), (16, 55, -70)]
        else:
            path = [(30, y, -6), (24, y, -31), (0, y, -34), (-[0, 21, 20, 15][i], y, -29 - i)]
        pts = [grip(*p) for p in path]
        parent = hand
        rings = []
        for j, (a, b) in enumerate(pairwise(pts)):
            joint = bone(f"{name}{j + 1}_{side}", a, b, parent)
            for t, f in [(0, 1.04), (0.24, 1), (0.68, 0.94), (0.89, 0.97)]:
                weight = mix(parent, joint, 0.5) if t == 0 else {joint: 1}
                rings.append((a.lerp(b, t), r * f, r * f * 0.96, weight))
            if j == 0 and i < 4:
                normal = (b - a).cross(rot @ Y).normalized() * s
                pads.bead(
                    a.lerp(b, 0.06) + normal * r * 0.79,
                    a.lerp(b, 0.85) + normal * r * 0.79,
                    r * 0.79,
                    {joint: 1},
                    rot @ Y,
                    0.48,
                )
            parent = joint
        rings.extend(
            [
                (b, r * 0.76, r * 0.75, {parent: 1}),
                (b + (b - a).normalized() * 4, r * 0.32, r * 0.33, {parent: 1}),
            ]
        )
        shell.loft(rings, rot @ (X if left and i == 4 else Y))
    if infiltrator:
        front = (Y + Z - d * (Y + Z).dot(d)).normalized()
        gauntlet(armor, elbow, wrist, fore, twist, upper, front, grip, radius, hand, left)
        return
    # Scalloped reinforcement and stitched diagonal seam across the back.
    for i in range(4):
        y = 30 - 20 * i
        pads.bead(
            grip(radius + 10, y, (9 if left else 22) - abs(y) * 0.22),
            grip(radius + 12, y, -8 + abs(y) * 0.09),
            9.6,
            H,
            rot @ Y,
            0.57,
        )
    for i in range(16):
        a = -31 + i * 4

        def seam(t):
            return grip(radius + 16.2 - 0.004 * t * t, t, 6 + 0.18 * t)

        thread.bead(seam(a), seam(a + 2.6), 0.55, H)
    rows = []
    for i in range(111):
        t = i / 110
        p = (elbow - d * 96).lerp(wrist - d * 37, t)
        w = 54 - 15 * t + 5 * sin(t * 4)
        weight = (
            mix(upper, fore, max(0, min(1, (t - 0.19) * 5)))
            if t < 0.5
            else mix(fore, twist, min(1, (t - 0.5) * 2))
        )
        rows.append((p, w, w * 0.93, weight))
    first = len(cloth.verts)
    cloth.loft(rows, u, 48, True)
    # Follow an actual column of the fold surface with a bias-bound seam.
    column = max(range(48), key=lambda j: (cloth.verts[first + j] - rows[0][0]).dot(Y + Z))
    edge = cloth.verts[first + column :: 48]
    trim.loft([(p, 1.4, 1.3, rows[i][3]) for i, p in enumerate(edge)], u, 8)
    for i in range(0, 108, 2):
        outward = (edge[i] - rows[i][0]).normalized()
        thread.bead(edge[i] + outward * 1.25, edge[i + 1] + outward * 1.25, 0.36, rows[i][3])
    cuff = mix(twist, hand, 0.23)
    for surf, profile in [
        (trim, [(58, 39), (55, 40), (45, 38), (18, 34), (7, 33), (5, 30)]),
        (pads, [(39, 38), (37, 39), (17, 37), (15, 35)]),
        (cloth, [(12, 34), (10, 35), (6, 34), (4, 32)]),
    ]:
        surf.loft([(wrist - d * t, w, w * 0.93, cuff) for t, w in profile], u, 40)
    # Orient hardware toward the camera, with a polished catch and chipped corners.
    front = (Y + Z - d * (Y + Z).dot(d)).normalized()
    across = d.cross(front)

    def buckle(x, y, z=37):
        return wrist + d * (y - 27) + across * x + front * z

    for k in [-1, 1]:
        steel.bead(buckle(k * 14, -13), buckle(k * 14, 13), 2.7, cuff)
        steel.bead(buckle(-16, k * 11), buckle(16, k * 11), 2.6, cuff)
        wear.bead(buckle(k * 13, -11, 39), buckle(k * 14, -6, 39.5), 0.65, cuff)
    steel.bead(buckle(-14, 0, 38), buckle(6, 0, 38), 2, cuff)
    for j in range(44):

        def stitch(a):
            return wrist - d * 19 + 37 * (u * cos(a) + v * 0.93 * sin(a))

        thread.bead(stitch(j * tau / 44), stitch((j + 0.58) * tau / 44), 0.66, cuff)


for side in ("L", "R"):
    model_arm(side)

shell.finish(True)
# Fit a curved, topstitched saddle to the remeshed wrist. Copy its skin weights
# so the applique follows the same twist and flex as the fabric underneath.
base = parts[0]


def saddle(x, y):
    origin = to_blender @ V((-125, y, x)) * 0.001
    hit, p, n, index = base.ray_cast(origin, to_blender @ X)
    assert hit
    vertex = base.data.vertices[base.data.polygons[index].vertices[0]]
    weights = {base.vertex_groups[g.group].name: g.weight for g in vertex.groups}
    return to_blender.transposed() @ (p * 1000 + n * 1.1), weights


def tailoring():
    grid = []
    for j in range(22):
        row = []
        for i in range(13):
            t = j / 21
            y = -17 + 24 * t + (i - 6) * (1.8 + 0.54 * sin(t * 3.14))
            p, w = saddle(-152 - 39 * t + abs(i - 6) * 0.45, y)
            row.append(len(pads.verts))
            pads.verts.append(p)
            pads.weights.append(w)
            if i and j:
                pads.faces.append((grid[-1][i - 1], grid[-1][i], row[i], row[i - 1]))
            if i in [1, 11] and j % 2:
                thread.bead(pads.verts[grid[-1][i]] - 0.35 * X, p - 0.35 * X, 0.53, w)
        grid.append(row)
    return [cloth, pads, trim, thread, steel, wear]


for surface in armor if infiltrator else tailoring():
    surface.finish()


# Bake a seamless diagonal twill height field into tangent normals and ORM.
def bake(size, metal=False):
    y, x = np.mgrid[:size, :size].astype("f") * (tau / size)
    h = 0.5 * np.sin(144 * x + 64 * y) * np.cos(128 * y - 48 * x) + 0.24 * np.sin(16 * x + 32 * y)
    grain = np.random.default_rng(53).normal(0, 0.065, h.shape).astype("f")
    h += grain
    shade = 0.91 + 0.085 * h + 0.03 * np.cos(x * 3 + y * 7)

    if metal:
        # Broken parallel tool marks over mottled, bead-blasted gunmetal.
        mottling = np.cos(x * 3 - y * 7) * np.sin(x * 9 + y * 2)
        score = np.maximum(0, np.cos(41 * x + 67 * y + .1 * mottling)) ** 32
        score *= np.maximum(0, np.sin(x * 7 + y * 3) + 3 * grain)
        h = grain * .9 - score * .36
        shade = .8 + .08 * mottling + grain + score * .42

    def image(name, r, g, b):
        img = bpy.data.images.new(("Alloy" if metal else "") + name, size, size)
        if name != "Twill":
            img.colorspace_settings.name = "Non-Color"
        img.pixels.foreach_set(
            np.stack(np.broadcast_arrays(r, g, b, np.ones_like(h)), axis=-1).astype("f").ravel()
        )
        img.filepath_raw = str(out / (img.name + ".png"))
        img.file_format = "PNG"
        img.save()
        img.pack()
        return img

    dx, dy = [(np.roll(h, 1, k) - np.roll(h, -1, k)) * (size / 4600) for k in [1, 0]]
    length = np.sqrt(1 + dx * dx + dy * dy)
    rough = .51 + grain + .06 * mottling - score * .16 if metal else .78 - .17 * h + grain
    return (
        image("Twill", shade, shade, shade),
        image("Grain", 0.5 + 0.5 * dx / length, 0.5 + 0.5 * dy / length, 0.5 + 0.5 / length),
        image("Weave", 0.96 + 0.09 * h, rough, .64 if metal else 0),
    )


fabric = bake(int(os.getenv("SIZE", "1024")))
if infiltrator:
    alloy = bake(512, metal=True)
settings = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
settings.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
if infiltrator:
    palette = ["252830", "181b20", "535d69", "979997", "f53820"]
else:
    palette = ["292c2d", "555849", "464949", "222526", "998568", "494744", "bcad91"]
for obj, hex_color in zip(parts, palette):
    mat = bpy.data.materials.new(obj.name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    obj.data.materials.append(mat)
    nodes, link = mat.node_tree.nodes, mat.node_tree.links.new
    inputs = nodes["Principled BSDF"].inputs
    rgb = [pow(c / 255, 2.2) for c in bytes.fromhex(hex_color)]
    inputs["Base Color"].default_value = (*rgb, 1)
    if obj.name == "Status":
        inputs["Emission Color"].default_value = (*rgb, 1)
        inputs["Emission Strength"].default_value = .72
        continue
    if obj.name == "Titanium":
        inputs["Metallic"].default_value = .88
        inputs["Roughness"].default_value = .29
        continue
    if obj.name in ("Oxide", "Scuff"):
        inputs["Metallic"].default_value = 0.79
        inputs["Roughness"].default_value = 0.43 if obj.name == "Oxide" else 0.25
        continue

    images = alloy if obj.name == "Carapace" else fabric

    def tex(index, nodes=nodes):
        node = nodes.new("ShaderNodeTexImage")
        node.image = images[index]
        return node.outputs[0]

    color = nodes.new("ShaderNodeMix")
    color.data_type = "RGBA"
    color.blend_type = "MULTIPLY"
    color.inputs[0].default_value = 1
    color.inputs[7].default_value = (*rgb, 1)
    link(tex(0), color.inputs[6])
    link(color.outputs[2], inputs["Base Color"])
    normal = nodes.new("ShaderNodeNormalMap")
    normal.inputs["Strength"].default_value = 0.93 if obj.name == "Ripstop" else 0.54
    link(tex(1), normal.inputs["Color"])
    link(normal.outputs[0], inputs["Normal"])
    split = nodes.new("ShaderNodeSeparateColor")
    link(tex(2), split.inputs[0])
    ao = nodes.new("ShaderNodeGroup")
    ao.node_tree = settings
    link(split.outputs[0], ao.inputs[0])
    link(split.outputs[1], inputs["Roughness"])
    link(split.outputs[2], inputs["Metallic"])

bpy.ops.object.armature_add(enter_editmode=True)
rig = bpy.context.object
rig.name = "Resistance"
edit = rig.data.edit_bones
edit.remove(edit[0])
for name, (a, b, parent) in bones.items():
    bone_data = edit.new(name)
    bone_data.head, bone_data.tail = [to_blender @ p * 0.001 for p in [a, b]]
    if parent:
        bone_data.parent = edit[parent]
bpy.ops.object.mode_set(mode="OBJECT")
for obj in parts:
    obj.parent = rig
    obj.modifiers.new("Deform", "ARMATURE").object = rig

# Weapon-space increments converted to each joint's rest frame.
pose = rig.pose.bones


def turn(name, axis, angle):
    basis = pose[name].bone.matrix_local.to_3x3()
    pose[name].rotation_quaternion = Quaternion(basis.inverted() @ to_blender @ axis, radians(angle))


rig.animation_data_create()
for clip in ["Grip", "Open", "Release", "StraightTrigger", "Magazine", "Twist"]:
    action = bpy.data.actions.new(clip)
    action.use_fake_user = True
    rig.animation_data.action = action
    for frame in (1, 10):
        for p in pose:
            p.matrix_basis = Matrix.Identity(4)
        if frame == 10:
            for side in ("L", "R"):
                left = side == "L"
                if clip == "Open" or (clip == "Release" and left):
                    for i, digit in enumerate(["Index", "Middle", "Ring", "Little"]):
                        for j, angle in enumerate([6, 21, 12] if not left and i == 0 else [13, 50, 17]):
                            turn(f"{digit}{j + 1}_{side}", Z if left else rx(-22) @ Y, -angle + i)
                    turn("Thumb1_" + side, Y if left else rx(-22) @ Y, 24 if left else 30)
                    turn("Thumb2_" + side, Y if left else rx(-22) @ Y, 12)
                if clip == "Twist":
                    turn("Twist_" + side, bones["Twist_" + side][1] - bones["Twist_" + side][0], 24)
            if clip in ("StraightTrigger", "Magazine", "Release"):
                for j, angle in enumerate([4, 22, 18]):
                    turn(f"Index{j + 1}_R", rx(-22) @ Y, -angle)
            if clip == "Open":
                # Clear the grip bevel as the firing palm opens.
                root = pose["Upper_R"]
                root.location = root.bone.matrix_local.to_3x3().inverted() @ to_blender @ X * 0.001
            if clip == "Magazine":
                # Move the entire chain. Counter-rotate at the wrist for a bent elbow.
                w = wrists["L"]
                # Clear the flared magwell lip and the wider floorplate.
                target = V((11.4, -124.6, -56.5)) + rx(105) @ (w - V((0, 6, -213)))
                pivot = bones["Upper_L"][0]
                p = pose["Upper_L"]
                basis = p.bone.matrix_local.to_3x3()
                p.location = (
                    basis.inverted() @ to_blender @ (target - pivot - rx(48) @ (w - pivot)) * 0.001
                )
                turn("Upper_L", X, 48)
                turn("Wrist_L", X, 57)
                for digit in ["Index", "Middle", "Ring", "Little"]:
                    turn(digit + "3_L", Z, 23)
        for p in pose:
            p.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            p.keyframe_insert(data_path="location", frame=frame)
    rig.animation_data.action = None
scene.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=str(out / f"{variant}.blend"))
bpy.ops.export_scene.gltf(
    filepath=str(out / f"{variant}.glb"),
    export_format="GLB",
    export_yup=True,
    export_skins=True,
    export_animations=True,
    export_tangents=True,
    export_animation_mode="ACTIONS",
    export_force_sampling=True,
    export_optimize_animation_size=False,
)

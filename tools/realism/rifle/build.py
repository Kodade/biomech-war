"""Build the local rifle. Blender 4.5, -- <output directory> <1024|2048>."""

import sys
from pathlib import Path
from math import cos, sin, pi, radians
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

folder, size, *variant = sys.argv[sys.argv.index("--") + 1 :]
carbine = variant == ["r6"]
out = Path(folder).resolve()
out.mkdir(parents=True, exist_ok=True)
size = int(size)
assert size in (1024, 2048)
bpy.ops.wm.read_factory_settings(use_empty=True)

# A shared tile for each finish. Bake at 2K before filtering both data maps
# together so the comparison measures resolution with identical weathering.
rng = np.random.default_rng(729)
grain = rng.normal(size=(2048, 2048)).astype("f")
cloud = np.zeros_like(grain)
for n in (16, 64, 256):
    field = rng.normal(size=(n, n)).astype("f")
    for axis in (0, 1):
        t = np.arange(2048) * n / 2048
        weight = (t % 1).astype("f").reshape((-1, 1) if axis == 0 else (1, -1))
        field = (1 - weight) * field.take(t.astype(int), axis) + weight * field.take(
            (t.astype(int) + 1) % n, axis
        )
    cloud += field
height = grain * 0.034 + cloud * 0.23
for i in range(450):
    x, y = rng.integers(2048, size=2)
    length = rng.integers(6, 105)
    u = np.arange(length)
    line = ((y + (u * rng.normal(0, 0.22)).astype(int)) % 2048, (x + u) % 2048)
    height[line] -= 0.18 * np.sin(pi * u / length)
    cloud[line] -= 2
normal = np.stack(
    [np.roll(height, 1, a) - np.roll(height, -1, a) for a in (1, 0)] + [np.ones_like(height)], axis=-1
)
normal /= np.linalg.norm(normal, axis=-1, keepdims=True)


def texture(mat, name, pixels):
    if size == 1024:
        pixels = pixels.reshape(1024, 2, 1024, 2, 3).mean(axis=(1, 3))
    image = bpy.data.images.new(name, size, size, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    rgba = np.ones((size, size, 4), dtype="f")
    rgba[:, :, :3] = pixels.clip(0, 1)
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = str(out / (name + ".png"))
    image.save()
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    return node.outputs["Color"]


def material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    return mat, mat.node_tree.nodes["Principled BSDF"].inputs


finish, shader = material("Field finish")
nodes, link = finish.node_tree.nodes, finish.node_tree.links.new
bump = nodes.new("ShaderNodeNormalMap")
link(texture(finish, "Grain", normal * 0.5 + 0.5), bump.inputs["Color"])
link(bump.outputs[0], shader["Normal"])
# Four horizontal bands, indexed by UV. Base color and local cavity shade
# live in COLOR_0 so small parts do not need their own textures or draws.
poly, paint, steel, wear = range(4)
colors = [(0.045, 0.049, 0.046), (0.092, 0.109, 0.125), (0.125, 0.143, 0.16), (0.42, 0.39, 0.32)]
orm = np.ones_like(normal)
for i, (rough, metal) in enumerate([(0.72, 0.02), (0.46, 0.48), (0.33, 0.82), (0.26, 0.91)]):
    band = slice(i * 512, (i + 1) * 512)
    orm[band, :, 1] = rough + cloud[band] * 0.024 + grain[band] * 0.022
    orm[band, :, 2] = metal
split = nodes.new("ShaderNodeSeparateColor")
link(texture(finish, "Finish", orm), split.inputs[0])
link(split.outputs[1], shader["Roughness"])
link(split.outputs[2], shader["Metallic"])
glass, lens = material("Vapor coat")
glass.surface_render_method = "BLENDED"
glass.use_backface_culling = False
lens["Base Color"].default_value = (0.085, 0.42, 0.54, 1)
lens["Alpha"].default_value = 0.18
lens["Roughness"].default_value = 0.17


# Author in weapon-space millimeters. Each moving assembly is a single mesh
# at the origin. Keep the individual solids disconnected for easy editing.
def blender(p):
    x, y, z = p
    return Vector((x, -z, y)) * 0.001


def attach(name, data=None):
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    return obj


for name, pos, angle in [
    ("GripRight", (0, -82, 102), -22),
    ("GripLeft", (0, 6, -213), -90),
    ("Sight", (0, 82, 10), 0),
    ("Muzzle", (0, 14, -530), 0),
    ("MagWell", (0, -35, -35), 0),
    ("CaseExit", (31, 16, -10), 0),
]:
    if carbine:
        continue
    marker = attach(name)
    marker.location = blender(pos)
    marker.rotation_euler.x = radians(angle)
    marker.empty_display_size = 0.009

parts = {}
assembly = "Receiver"


def solid(points, faces, kind, bevel, segments=2):
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in points]
    for face in faces:
        bm.faces.new([verts[i] for i in face])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel:
        edges = [e for e in bm.edges if e.calc_face_angle() > 0.49]
        bmesh.ops.bevel(
            bm, geom=edges, offset=bevel, segments=segments, affect="EDGES", clamp_overlap=True
        )
    bm.normal_update()
    bm.verts.index_update()
    points, faces, kinds = parts.setdefault(assembly, ([], [], []))
    start = len(points)
    points.extend(blender(v.co) for v in bm.verts)
    for f in bm.faces:
        faces.append([start + v.index for v in f.verts])
        kinds.append(kind)
    bm.free()


def loft(rows, kind, bevel=0.5, segments=2):
    n = len(rows[0])
    faces = [range(n), range((len(rows) - 1) * n, len(rows) * n)]
    for j in range(len(rows) - 1):
        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    solid(sum(rows, []), faces, kind, bevel, segments)


def profile(axis, mid, depth, polygon, kind=paint, bevel=0.55):
    def point(a, u, v):
        return [(a, u, v), (u, a, v), (u, v, a)][axis]

    loft([[point(mid + s * depth / 2, u, v) for u, v in polygon] for s in (-1, 1)], kind, bevel)


def box(pos, dims, kind=paint, bevel=0.6, angle=0, axis="X", segments=2):
    rot = Matrix.Rotation(radians(angle), 3, axis)
    w, h, d = Vector(dims) / 2
    loft(
        [
            [Vector(pos) + rot @ Vector((x, y, z)) for x, y in [(-w, -h), (w, -h), (w, h), (-w, h)]]
            for z in (-d, d)
        ],
        kind,
        bevel,
        segments,
    )


def drum(pos, radius, length, kind=steel, axis=2, n=24, bevel=0.32):
    x, y, z = pos
    u, v = [(y, z), (x, z), (x, y)][axis]
    profile(
        axis,
        pos[axis],
        length,
        [(u + radius * cos(i * 2 * pi / n), v + radius * sin(i * 2 * pi / n)) for i in range(n)],
        kind,
        bevel,
    )


def screw(side, x, y, z, r=3):
    drum((side * x, y, z), r, 1.6, steel, 0, 16, 0.23)
    drum((side * (x + 0.84), y, z), r * 0.51, 0.15, poly, 0, 6, 0.035)


# Upper shell surrounds a recessed carrier. The right wall stops on either
# side of the ejection window. Lower walls and flared lip leave the well open.
if carbine:
    assembly = "UpperReceiver"
box((-5, 14, 20), (38, 43, 220), paint, 5, segments=4)
# Stepped left forging, upper spine and pin bosses catch the key light
# when the player looks along the receiver from behind.
profile(0, -24, 3, [(2, -70), (2, 105), (10, 117), (20, 111), (20, -50), (12, -70)], paint, 1)
box((-19, 30, 21), (8, 7, 204), steel, 1.1, 38, "Z")
box((-15, 34, 23), (4, 4, 199), paint, 0.85, 38, "Z")
box((-25.6, 6, 45), (1.6, 4, 103), steel, 0.75)
for z in (11, 93, 109):
    screw(-1, 25.6, 12, z, 3.1)
for i in range(5):
    box((-25.7, 15, 29 + 4 * i), (1.1, 7, 1.75), steel, 0.48, -26)
for y, h in [(0, 14), (30, 12)]:
    box((17, y, 20), (14, h, 220), paint, 2)
for z, d in [(-66, 48), (76, 108)]:
    box((18, 16, z), (12, 21, d), paint, 1.7)
if carbine:
    assembly = "Bolt"
drum((10, 15, -9), 10, 69, steel)
if carbine:
    assembly = "Receiver"
box((25, 1, -10), (3, 12, 67), steel, 1, -18, "Z")
drum((25, 6, -10), 1.7, 74)
profile(
    0, 0, 39, [(-7, -1), (-7, 126), (-21, 119), (-36, 101), (-38, 64), (-24, 55), (-24, -1)], paint, 2
)
for s in (-1, 1):
    box((s * 18, -24, -35), (6, 35, 74), paint, 1.6)
    box((s * 19, -41, -35), (8, 7, 78), steel, 1.3)
    box((0, -24, -35 + s * 35), (33, 35, 5), paint, 1)
    box((0, -41, -35 + s * 36), (34, 7, 6), steel, 1)
    for y, z in [(-15, 12), (-17, 88), (1, 111), (1, -78)]:
        screw(s, 20 if y < 0 else 24, y, z, 3.9)
    box((s * 22, -20, -42), (3, 23, 35), steel, 1.4)
    for i in range(3):
        box((s * 23.6, -20, -52 + i * 6), (0.45, 12, 2.3), wear, 0.18, -23)
# Selector, witness paint, bolt release paddle, latch and deflector.
drum((-21, -20, 69), 7, 5, steel, 0)
box((-24, -17, 78), (5, 7, 25), poly, 1.7, -17)
for z in (72, 75, 78, 81, 84, 87):
    box((-26.5, -17 + 0.3 * (z - 78), z), (1, 5, 1), steel, 0.22, -17)
for y, z in [(-20, 58), (-10, 64)]:
    drum((-19.7, y, z), 1.45, 0.6, wear, 0, 12, 0.1)
box((-25, 0, -4), (6, 25, 9), steel, 1.4, 12)
for i in range(5):
    box((-28, 5 + i * 1.9, -3), (1, 1, 10), poly, 0.28)
drum((22, -16, 4), 6, 6, steel, 0)
box((25, 14, 31), (11, 21, 13), paint, 2, -24, "Y")
box((0, -52, 34), (15, 6, 66), paint, 2)
box((0, -40, 62), (15, 25, 8), paint, 2, -14)
profile(0, 0, 6, [(-22, 40), (-22, 48), (-38, 43), (-46, 32), (-42, 33), (-36, 38)], steel, 0.8)
box((0, -82, 102), (32, 105, 44), poly, 8, -22, segments=5)
for s in (-1, 1):
    for i in range(11):
        dy = i * 7 - 35
        box((s * 15.6, -82 + dy * 0.927, 102 - dy * 0.375), (1, 2, 24), poly, 0.36, -22)
    for dy in (-41, 41):
        screw(s, 15, -82 + dy * 0.927, 102 - dy * 0.375, 2.75)

# Open handguard and notched dovetail rail.
drum((0, 14, -288), 10.6, 395)
drum((0, 28, -214), 2.6, 246)
for y in (-9, 29):
    box((0, y, -210), (48, 15, 240), paint, 4, segments=3)
for i in range(7):
    box((0, 10, -96 - i * 38), (48, 28, 12), paint, 2)
    for s in (-1, 1):
        screw(s, 23.7, 11, -96 - i * 38, 2.7)
box((0, -18, -210), (23, 6, 221), poly, 2)
box((0, 37, -105), (15, 5, 447), steel, 1)
for i in range(43):
    profile(
        2, 113 - i * 10.4, 6.1, [(-8, 38), (-12, 42), (-9, 45), (9, 45), (12, 42), (8, 38)], paint, 0.45
    )
for z, r, d in [(-338, 15, 16), (-356, 11, 4), (-462, 12, 9), (-474, 15, 13), (-519, 15, 7)]:
    drum((0, 14, z), r, d, steel if d < 10 else paint)
for i in range(6):
    a = i * pi / 3
    box((12 * cos(a), 14 + 12 * sin(a), -498), (5, 7, 39), paint, 1, i * 60, "Z")
drum((0, 14, -522.6), 9, 0.5, poly, 2, 24, 0.15)

# Compact collapsed stock with an open brace and a textured heel.
if carbine:
    assembly = "Buttstock"
drum((0, 12, 166), 15, 84)
for z in (135, 139, 143):
    drum((0, 12, z), 17, 3)
drum((0, 11, 192), 18, 54, poly)
profile(0, 0, 29, [(9, 154), (9, 218), (-54, 218), (-54, 206), (-6, 201), (-6, 154)], poly, 2)
box((0, -27, 181), (19, 11, 79), poly, 3, 39)
box((0, -13, 219), (36, 87, 10), poly, 4)
for y in range(-49, 25, 6):
    box((0, y, 224), (31, 3, 2), poly, 0.8)
for s in (-1, 1):
    box((s * 16, 14, 190), (5, 15, 54), poly, 2)
    screw(s, 19, 14, 205, 5)
    box((s * 14, -3, 177), (4, 8, 36), steel, 1.8)
    for z in range(166, 190, 4):
        box((s * 16, -3, z), (1.2, 6, 2), poly, 0.5)
    drum((s * 15, -33, 211), 5.2, 2, steel, 0)
    drum((s * 16, -33, 211), 3.8, 1, poly, 0)
assembly = "Action"
box((0, 32, 93), (13, 6, 99), steel, 1)
box((0, 34, 136), (64, 10, 13), steel, 2)
box((0, 34, 142), (29, 6, 3), paint, 1)
for i in range(3):
    box((0, 32 + i * 2, 143.5), (23, 1, 0.8), poly, 0.25)
for s in (-1, 1):
    box((s * 27, 33, 132), (15, 11, 21), paint, 2, s * 18, "Y")
    drum((s * 24, 38.5, 131), 3.2, 1.5, steel, 1)
    drum((s * 24, 39.3, 131), 1.65, 0.4, poly, 1, 6, 0.13)
    for i in range(4):
        box((s * (22 + i * 3), 34, 142 - (i - 2)), (1.4, 7, 2), poly, 0.42)

# Sweep the same 0.45 radian bend as the reference, including the stamped ribs.
assembly = "Magazine"


def magazine_point(x, z, a):
    radius = 140 / 0.45
    return (x, -35 - (radius + z) * sin(a), -35 - radius + (radius + z) * cos(a))


def stamping(x, z, w, d, start, end, kind):
    loft(
        [
            [magazine_point(x + dx, z + dz, a) for dx, dz in [(-w, -d), (w, -d), (w, d), (-w, d)]]
            for a in np.linspace(start, end, 17)
        ],
        kind,
        0.65,
    )


stamping(0, 0, 13, 31, 0, 0.45, steel)
for s in (-1, 1):
    for z in (-21, -6, 9, 22):
        stamping(13 * s, z, 1.4, 2.7, 0.048, 0.437, paint)
    box((s * 10, -31, -35), (4, 11, 57), steel, 1)
box((0, -32, -35), (21, 5, 52), poly, 1)
box(magazine_point(0, 0, 0.45), (31, 11, 67), poly, 2, 0.45 * 180 / pi)

# Chamfered reflex hood. Build continuous annular sections around the clear
# aperture so there are no overlapping faces or seams at the corners.
assembly = "Receiver"
if carbine:
    assembly = "Optic"
box((0, 51, 10), (33, 14, 55), steel, 2)
box((0, 61, 10), (40, 10, 60), paint, 2)
# Recessed rubber brightness keys below the aperture. Nothing emissive.
box((0, 59, 39), (28, 10, 4), steel, 1.5)
for s in (-1, 1):
    box((s * 6, 59, 41), (10, 7, 2.5), poly, 1)
    box((s * 6, 59, 42.3), (4, 0.65, 0.25), wear, 0.1)
    drum((s * 16.5, 61, 40), 1.9, 0.65, steel, 2, 16, 0.18)
    drum((s * 16.5, 61, 40.4), 1, 0.2, poly, 2, 6, 0.06)
box((6, 59, 42.3), (0.65, 4, 0.25), wear, 0.1)
for s in (-1, 1):
    for z in (-8, 27):
        screw(s, 17, 51, z, 4)
    box((s * 20, 74, 6), (5, 22, 30), paint, 2)
    drum((s * 23, 75, 6), 9, 5, steel, 0)
    drum((s * 26, 75, 6), 7, 2, poly, 0)
    box((s * 27, 75, 6), (1, 1.3, 9), wear, 0.3)
    if s < 0:
        box((-27, 75, 6), (1, 9, 1.3), wear, 0.3)


def rim(w, h, c):
    return [
        (-w + c, -h),
        (w - c, -h),
        (w, -h + c),
        (w, h - c),
        (w - c, h),
        (-w + c, h),
        (-w, h - c),
        (-w, -h + c),
    ]


def hood(z, depth, outer, inner, kind, bevel):
    points = [(x, y + 82, t) for t in (z - depth / 2, z + depth / 2) for x, y in outer + inner]
    faces = []
    for a, b in [(0, 8), (8, 24), (24, 16), (16, 0)]:
        for i in range(8):
            j = (i + 1) % 8
            faces.append((a + i, a + j, b + j, b + i))
    solid(points, faces, kind, bevel, 3)


hood(10, 54, rim(20, 21, 8), rim(15.5, 16, 6), paint, 1.2)
hood(37, 2, rim(19, 20, 8), rim(15, 15.5, 6), steel, 0.45)
hood(-10, 4, rim(16, 17, 6), rim(14, 14.5, 6), poly, 0.5)
for x in (-16.9, 16.9):
    for y in (74, 90):
        drum((x, y, 38), 1.52, 0.8, wear, 2, 16, 0.18)
        drum((x, y, 38.45), 0.87, 0.2, poly, 2, 6, 0.07)
for x, w in [(-9, 4), (-5, 1.8), (6, 1.1)]:
    box((x, 101.65, 37.68), (w, 0.47, 0.55), wear, 0.15)
assembly = "Lens"
# Single two-sided sheet avoids sorting two transparent surfaces.
pane = [blender((x, y + 82, -10)) for x, y in rim(15, 15, 6)]
parts[assembly] = (pane + [blender((0, 82, -10))], [(i, (i + 1) % 8, 8) for i in range(8)], [0] * 8)

# Project each face in its dominant plane at a fixed density. Orient long faces
# along U to keep all islands inside their finish band.
for name, (points, faces, kinds) in parts.items():
    # The adapter retains the validated AR action, magazine, lens and markers.
    if carbine and name in ("Lens", "Action", "Magazine"):
        continue
    if carbine and name == "Buttstock":
        for p in points:
            p.y = -0.124 + (p.y + 0.124) * 0.56
    if carbine and name == "Optic":
        for p in points:
            p.y = -0.010 + (p.y + 0.010) * 2.1
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    obj = attach(name, mesh)
    if name == "Lens":
        mesh.materials.append(glass)
        coating = mesh.color_attributes.new(name="Coating", type="BYTE_COLOR", domain="POINT")
        for i, value in enumerate(coating.data):
            value.color = (1, 1, 1, 0.18 if i == 8 else 1)
        continue
    mesh.materials.append(bpy.data.materials.new("SharedFinish") if carbine else finish)
    mesh.uv_layers.new()
    tint = mesh.color_attributes.new(name="Cavity", type="BYTE_COLOR", domain="CORNER")
    uv = mesh.uv_layers.active
    tree = BVHTree.FromPolygons(points, faces)
    for face, kind in zip(mesh.polygons, kinds):
        n = face.normal
        axis = max(range(3), key=lambda i: abs(n[i]))
        u, v = (axis + 1) % 3, (axis + 2) % 3
        span = [
            max(points[j][i] for j in face.vertices) - min(points[j][i] for j in face.vertices)
            for i in (u, v)
        ]
        if span[0] < span[1]:
            u, v = v, u
        center = face.center
        # Short hemisphere probes bake only static contact, never the shadow
        # of a removed magazine or a cycling handle.
        tangent = n.orthogonal().normalized()
        bitangent = n.cross(tangent)
        directions = [n * 0.65 + a * 0.76 for a in (tangent, -tangent, bitangent, -bitangent)]
        for index in face.loop_indices:
            p = points[mesh.loops[index].vertex_index]
            uv.data[index].uv = (0.5 + p[u] / 1.2, kind * 0.25 + 0.125 + (p[v] - center[v]) / 1.2)
            origin = p.lerp(center, 0.035) + n * 0.00018
            shade = 1 - 0.13 * sum(tree.ray_cast(origin, d, 0.009)[0] is not None for d in directions)
            color = colors[kind]
            if carbine and name in ("Optic", "UpperReceiver") and kind == paint:
                color = (0.62, 0.185, 0.054)
            tint.data[index].color = (*[c * shade for c in color], 1)
    # Resolve concave end caps before tangent generation.
    obj.modifiers.new("Triangles", "TRIANGULATE")

bpy.ops.export_scene.gltf(
    filepath=str(out / ("r6.glb" if carbine else "ar15.glb")),
    export_format="GLB",
    export_yup=True,
    export_apply=True,
    export_animations=False,
    export_tangents=True,
    export_vertex_color="ACTIVE",
    export_all_vertex_colors=False,
)

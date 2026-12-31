"""Builds the rotating cover's book (`DESIGN.md`, "Rotating Cover") in Blender.

    blender --background --factory-startup --python-exit-code 1 \
        --python scripts/cover-model/build_book.py -- --blend OUT.blend --usd OUT.usdz

One unit is the width of the cover, 112 mm on a real volume. The book stands upright, faces -Y
and is bound on its right (+X), as manga that reads right to left is. It looks the same upside
down, so the app rolls it half a turn for a left-bound title.

Parts, each one object with one material of the same name:
  Front, Spine, Back   the printed outside of the dust jacket, each with its own 0-1 UVs
  Paper                the jacket's plain inside, its flaps and its cut edges
  Board                the card cover under the jacket
  Pages                the leaves
  Gaps                 the dark between the leaves

The app widens or narrows the book for a cover of another shape by moving every point away from
the middle, so nothing but flat paper may lie across x = 0, and Front and Back must stay mapped
straight on from -0.5 to 0.5 (`CoverBookModel` works their UVs out again).
"""
import argparse
import math
import random
import sys

import bpy

MM = 1 / 112
HALF_W = 0.5
HALF_H = 0.75
HALF_D = 7.5 * MM         # A 15 mm volume.
JACKET = 0.28 * MM
BOARD = 0.6 * MM
CORNER = 1.5 * MM         # How tightly the jacket turns at the spine.
BULGE = 0.35 * MM         # The spine is very slightly rounded.
FLAP = 34 * MM
CREASE_AT = 7.5 * MM      # The crease where the cover opens, from the spine.
CREASE_HALF = 1.9 * MM
CREASE_DEPTH = 0.42 * MM
PAGE_INSET = 0.7 * MM     # The covers stand a hair proud of the leaves.
LEAVES = 46
# Where the jacket turns round the cover's fore-edge. The turn itself reaches x = -HALF_W.
FORE_EDGE = -HALF_W + (2 * JACKET + BOARD) / 2


def outline(inset):
    """The jacket's outside, seen from above, as (x, depth) from the front fore-edge round the
    spine to the back fore-edge. Depth is positive toward the reader. `inset` moves inward."""
    d = HALF_D - inset
    r = CORNER - inset
    front = []
    steps = 10
    crease = HALF_W - CREASE_AT
    # The extra point near each end keeps the curves' shading off the flat between them.
    front += [(FORE_EDGE, d), (FORE_EDGE + 0.5 * MM, d), (crease - CREASE_HALF - 0.5 * MM, d)]
    for i in range(steps + 1):
        t = -1 + 2 * i / steps
        front.append((crease + CREASE_HALF * t, d - CREASE_DEPTH * (0.5 + 0.5 * math.cos(math.pi * t))))
    flat = HALF_W - BULGE - CORNER
    turn = [(flat + r * math.sin(a), HALF_D - CORNER + r * math.cos(a))
            for a in (math.pi / 2 * i / 8 for i in range(9))]
    spine = []
    for i in range(1, 12):
        t = -1 + 2 * i / 12
        spine.append((flat + r + BULGE * (1 - t * t), -t * (HALF_D - CORNER)))
    half = front + turn
    return half + spine + [(x, -y) for x, y in reversed(half)]


def fold(sign, inset):
    """The jacket turning round the cover's fore-edge into its flap. `sign` 1 is the front."""
    gap = (2 * JACKET + BOARD) / 2
    r = gap - inset
    mid = HALF_D - gap
    arc = [(FORE_EDGE - r * math.sin(a), sign * (mid + r * math.cos(a)))
           for a in (math.pi * i / 10 for i in range(1, 11))]
    return arc + [(FORE_EDGE + FLAP, sign * (mid - r))]


class Part:
    def __init__(self, name):
        self.name, self.verts, self.faces, self.uvs, self.smooth = name, [], [], [], []

    def quad(self, points, uvs, smooth=True):
        base = len(self.verts)
        self.verts += [(x, -d, z) for x, d, z in points]
        self.faces.append(tuple(range(base, base + 4)))
        self.uvs += uvs
        self.smooth.append(smooth)

    def build(self, material):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        layer = mesh.uv_layers.new(name="st")
        for loop, uv in zip(layer.data, self.uvs):
            loop.uv = uv
        for polygon, smooth in zip(mesh.polygons, self.smooth):
            polygon.use_smooth = smooth
        thing = bpy.data.objects.new(self.name, mesh)
        thing.data.materials.append(material)
        bpy.context.collection.objects.link(thing)
        # Welded so that curves shade smoothly; UVs belong to face corners and survive it.
        bpy.context.view_layer.objects.active = thing
        thing.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=1e-6)
        bpy.ops.object.mode_set(mode="OBJECT")
        thing.select_set(False)
        return thing


def wall(part, a, b, uv_of, flip=False, smooth=True):
    """The upright strip between two points of an outline."""
    points = [(*a, -HALF_H), (*b, -HALF_H), (*b, HALF_H), (*a, HALF_H)]
    if flip:
        points.reverse()
    part.quad(points, [uv_of(x, d, z) for x, d, z in points], smooth)


def sheet(outside, inside, parts, plain, printed):
    """A strip of paper: its outer face, inner face, and the cut edge along top and bottom."""
    for i in range(len(outside) - 1):
        a, b, c, e = outside[i], outside[i + 1], inside[i + 1], inside[i]
        name, uv = printed(a, b)
        wall(parts[name], a, b, uv)
        wall(parts[plain], e, c, lambda x, d, z: (0.5, 0.5), flip=True)
        rim = [(*a, HALF_H), (*b, HALF_H), (*c, HALF_H), (*e, HALF_H)]
        parts[plain].quad(rim, [(0.5, 0.5)] * 4, False)
        parts[plain].quad([(x, d, -z) for x, d, z in reversed(rim)], [(0.5, 0.5)] * 4, False)


def build_parts():
    parts = {name: Part(name) for name in ("Front", "Spine", "Back", "Paper", "Board", "Pages", "Gaps")}
    slope = HALF_D - CORNER * (1 - math.sqrt(0.5))

    def v(z):
        return (z + HALF_H) / (2 * HALF_H)

    def printed(a, b):
        # Everything that faces the reader takes the cover straight on, so the front of the
        # book is the flat cover exactly and nothing stretches round the corners.
        d = (a[1] + b[1]) / 2
        middle = (a[0] + b[0]) / 2
        near_spine = middle > HALF_W - CORNER - BULGE
        if near_spine and abs(d) < slope:
            return "Spine", lambda x, d, z: ((slope - d) / (2 * slope), v(z))
        if d > 0:
            return "Front", lambda x, d, z: (x + HALF_W, v(z))
        return "Back", lambda x, d, z: (HALF_W - x, v(z))

    out = list(reversed(fold(1, 0))) + outline(0) + fold(-1, 0)
    inn = list(reversed(fold(1, JACKET))) + outline(JACKET) + fold(-1, JACKET)

    def jacket(a, b):
        name, uv = printed(a, b)
        # Past the outermost point of the fold it is a flap, which is plain.
        depth = HALF_D - (2 * JACKET + BOARD) / 2
        if (a[0] + b[0]) / 2 < HALF_W / 2 and abs((a[1] + b[1]) / 2) < depth:
            return "Paper", lambda x, d, z: (0.5, 0.5)
        return name, uv

    sheet(out, inn, parts, "Paper", jacket)
    flat = lambda a, b: ("Board", lambda x, d, z: (0.5, 0.5))
    # Reaches into the jacket's fold, so no gap shows at the corners.
    reach = BOARD / 2
    card = [[(FORE_EDGE - reach, line[0][1])] + line + [(FORE_EDGE - reach, line[-1][1])]
            for line in (outline(JACKET * 1.05), outline(JACKET + BOARD))]
    sheet(card[0], card[1], parts, "Board", flat)
    leaves(parts["Pages"], parts["Gaps"])
    return parts


def leaves(part, gaps):
    """Bundles of leaves, no two trimmed quite alike, so the cut edges catch the light."""
    rng = random.Random(7)
    top = HALF_D - 2 * JACKET - BOARD - 0.12 * MM
    back = HALF_W - BULGE - JACKET - BOARD
    each = 2 * top / LEAVES
    for i in range(LEAVES):
        near = top - i * each
        far = near - each * 0.86
        x0 = FORE_EDGE + PAGE_INSET + rng.random() * 0.28 * MM
        x1 = back - max(0, CORNER - (HALF_D - abs(near + far) / 2))
        z = HALF_H - PAGE_INSET - rng.random() * 0.2 * MM
        # The bundles sag into the crease with the cover.
        dip = CREASE_DEPTH * max(0, abs(near) / top - 0.55)
        n, f = near, far
        xs = [x0, HALF_W - CREASE_AT - CREASE_HALF, HALF_W - CREASE_AT, HALF_W - CREASE_AT + CREASE_HALF, x1]
        lows = [0, 0, dip * (1 if near > 0 else -1), 0, 0]
        for j in range(4):
            a, b, p, q = xs[j], xs[j + 1], lows[j], lows[j + 1]
            rim = [(a, n - p, z), (b, n - q, z), (b, f - q, z), (a, f - p, z)]
            uv = [(x + 0.5, 1 - (top - d) / (2 * top)) for x, d, _ in rim]
            part.quad(rim, uv, False)
            part.quad([(x, d, -zz) for x, d, zz in reversed(rim)], list(reversed(uv)), False)
        edge = [(x0, f, -z), (x0, n, -z), (x0, n, z), (x0, f, z)]
        part.quad(edge, [(zz / (2 * HALF_H) + 0.5, 1 - (top - d) / (2 * top)) for _, d, zz in edge], False)
    # Closes the gaps between bundles, a little below their edges.
    low = 1.4 * MM
    x0, z = FORE_EDGE + low, HALF_H - low
    for s in (1, -1):
        cap = [(x0, top, z * s), (back, top, z * s), (back, -top, z * s), (x0, -top, z * s)]
        gaps.quad(cap if s > 0 else cap[::-1], [(0, 0)] * 4, False)
    gaps.quad([(x0, -top, -z), (x0, top, -z), (x0, top, z), (x0, -top, z)], [(0, 0)] * 4, False)


COLORS = {"Front": (0.8, 0.8, 0.8), "Spine": (0.88, 0.855, 0.815), "Back": (0.88, 0.855, 0.815),
          "Paper": (0.90, 0.88, 0.84), "Board": (0.80, 0.77, 0.71), "Pages": (0.86, 0.81, 0.71),
          "Gaps": (0.45, 0.40, 0.32)}


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    built = {}
    for name, part in build_parts().items():
        material = bpy.data.materials.new(name)
        shader = material.node_tree.nodes["Principled BSDF"]
        shader.inputs["Base Color"].default_value = (*COLORS[name], 1)
        shader.inputs["Roughness"].default_value = 0.62 if name in ("Front", "Spine", "Back") else 0.95
        built[name] = part.build(material)
    return built


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--blend")
    args.add_argument("--usd")
    options = args.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    built = build()
    for name, thing in built.items():
        print("PART", name, len(thing.data.vertices), "vertices", len(thing.data.polygons), "faces")
    if options.blend:
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=options.blend, compress=True)
    if options.usd:
        bpy.ops.wm.usd_export(filepath=options.usd, convert_orientation=True, export_global_up_selection="Y",
                              export_global_forward_selection="NEGATIVE_Z", generate_preview_surface=True,
                              export_animation=False, triangulate_meshes=True)


if __name__ == "__main__":
    main()

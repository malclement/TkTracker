"""Generate the native Station room kit and the shared workstation.

Run in background from the project root:
    blender -b --factory-startup --python-exit-code 1 --python Scripts/StationArt/room.py
Append "-- --preview-dir PATH" for optional Cycles previews.

All dimensions are metres. Blender's +Z becomes +Y in the USD stage and
its -Y becomes +Z, toward the viewer. Room floors and seat origins are at 0.
Importing this module does not change Blender's scene.
"""

import argparse
import bpy as b
from math import cos, pi, radians, sin, sqrt, tan
from mathutils import Matrix, Vector
from pathlib import Path
import random
import sys

OUT = Path(__file__).resolve().parents[2] / "Sources/TkTracker/Resources/Station3D"
S = None
palette = {}
geos = {}
key = None
r = random.random
pick = random.choice

brass, gold, dark, ink, cream = "d89047", "f5bd66", "1b2337", "161327", "ffebc6"
navy, oak, walnut, chestnut = "253e54", "a45634", "66352c", "844028"
bookcols = ["325c69", "579c8e", "a63d30", "c17a3e", "704257", "283653", "dbac70", "426977", "df7940"]


def reset(seed=26):
    """Start a new file, retaining no material handles from the previous one."""
    global S, key
    b.ops.wm.read_factory_settings(use_empty=True)
    S = b.context.scene
    geos.clear()
    palette.clear()
    key = None
    random.seed(seed)


def rgb(value):
    def linear(channel):
        c = int(channel, 16) / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return tuple(linear(value[i : i + 2]) for i in [0, 2, 4])


def mat(h):
    """Hex sRGB colors with optional ':strength' for luminous surfaces."""
    if h in palette:
        return palette[h]
    hc, _, emission = h.partition(":")
    m = b.data.materials.new("paint_" + h.replace(":", "_").replace(".", "_"))
    m.diffuse_color = (*rgb(hc), 1)
    m.use_nodes = True
    node = m.node_tree.nodes.get("Principled BSDF")
    node.inputs["Base Color"].default_value = m.diffuse_color
    node.inputs["Roughness"].default_value = 0.74
    if emission:
        node.inputs["Emission Color"].default_value = m.diffuse_color
        node.inputs["Emission Strength"].default_value = float(emission)
    palette[h] = m
    return m


axes = [(x, y, z) for z in [-1, 1] for y in [-1, 1] for x in [-1, 1]]
faces = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (1, 3, 7, 5), (3, 2, 6, 7), (2, 0, 4, 6)]


def group(name, p=(0, 0, 0), angle=0, base=None, bev=0.002):
    """Batch many individual voxels into a single named, movable mesh."""
    global key
    if name in geos:
        raise ValueError(f"Duplicate station part {name}")
    transform = (
        (base if base is not None else Matrix.Identity(4)) @ Matrix.Translation(p) @ Matrix.Rotation(angle, 4, "Z")
    )
    key = name
    geos[key] = ([], [], [], transform, bev)
    return transform


def B(x, y, z, w, d, h, c, rot=None):
    """Box centered at x/y/z, optionally rotated about its own center."""
    verts, polygons, colors, _, _ = geos[key]
    i = len(verts)
    for X, Y, Z in axes:
        a = Vector((X * w / 2, Y * d / 2, Z * h / 2))
        if rot is not None:
            a = rot @ a
        verts.append((a.x + x, a.y + y, a.z + z))
    for face in faces:
        polygons.append(tuple(i + u for u in face))
    colors.extend([c] * 6)


def bar(p, q, w, d, c):
    a = Vector(p)
    b = Vector(q)
    v = b - a
    B(*((a + b) * 0.5), w, d, v.length, c, v.to_track_quat("Z", "Y").to_matrix())


def meshes():
    """Instantiate all parts. Preview bevels are removed for the runtime kit."""
    for name, (verts, fs, ms, t, bev) in geos.items():
        mesh = b.data.meshes.new(name + "_mesh")
        mesh.from_pydata(verts, [], fs)
        mesh.update()
        indices = {color: i for i, color in enumerate(dict.fromkeys(ms))}
        for color in indices:
            mesh.materials.append(mat(color))
        mesh.polygons.foreach_set("material_index", [indices[color] for color in ms])
        obj = b.data.objects.new(name, mesh)
        S.collection.objects.link(obj)
        obj.matrix_world = t
        if bev:
            bevel = obj.modifiers.new("Painted edge", "BEVEL")
            bevel.width = bev
            bevel.segments = 1
            bevel.use_clamp_overlap = True


def write_usdz(name, directory=OUT):
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    for obj in S.objects:
        if obj.type == "MESH":
            obj.modifiers.clear()
    b.ops.wm.usd_export(
        filepath=str(directory / (name + ".usdz")),
        export_lights=False,
        export_cameras=False,
        convert_world_material=False,
        export_custom_properties=False,
        allow_unicode=False,
        convert_orientation=True,
        triangulate_meshes=True,
        root_prim_path="/" + name,
    )


def export(name, directory=OUT):
    meshes()
    write_usdz(name, directory)


def plant(name, at, size, base=None):
    group(name, at, 0, base, 0.001)

    def pot(x, y, z, w, d, h, c):
        B(x * size, y * size, z * size, w * size, d * size, h * size, c)

    for j in range(4):
        pot(
            0,
            0,
            0.035 + j * 0.069,
            0.21 + 0.033 * j,
            0.21 + 0.033 * j,
            0.072,
            ["7d392b", "ab4e31", "c15e36", "e88b4a"][j],
        )
    pot(0, 0, 0.257, 0.337, 0.337, 0.05, "f39b5e")
    pot(0, 0, 0.285, 0.27, 0.27, 0.015, walnut)
    for j in range(15):
        a = j * 2.4
        length = pick([5, 6, 7])
        reach = r() * 0.22 + 0.15
        ht = 0.47 + r() * 0.29
        for k in range(length):
            t = (k + 1) / length
            wd = (0.047 + 0.056 * sin(pi * t)) * (0.8 if k == length - 1 else 1)
            pot(
                cos(a) * t * reach,
                sin(a) * t * reach,
                0.282 + ht * t - 0.28 * t * t,
                wd,
                wd,
                0.107,
                pick(["196453", "185047", "20694b"])
                if t < 0.49
                else pick(["388057", "4b9656", "74ab5c", "87b84f"]),
            )


def platform(theme):
    # Full-depth planked floor and cutaway base.
    group("Platform")
    B(0, 0, -0.17, 5.8, 3.8, 0.26, "202a41")
    B(0, 0, -0.235, 5.83, 3.83, 0.038, brass)
    B(0, 0, -0.068, 5.87, 3.87, 0.08, "58322e")
    if theme == "Glasshouse":
        garden_tile()
    elif theme == "Observatory":
        parquet()
    elif theme in ("Harbor", "Lodge", "Studio", "Loft", "Nook"):
        room_module(theme).floor()
    else:
        planks(theme)
    group("Plinth")
    for s in [-1, 1]:
        B(0, s * 1.9, -0.006, 5.88, 0.065, 0.044, brass)
        B(s * 2.9, 0, -0.006, 0.065, 3.8, 0.044, brass)


def planks(theme):
    group("Floorboards")
    colors = (
        ["ac603d", "b96940", "bb7546", "ae6339", "aa5935", "c07a50"]
        if theme == "ClockHall"
        else ["79403a", "854437", "894443", "80423d", "663b3e", "6d3d37"]
    )
    for n in range(19):
        y = -1.8 + n * 0.2
        x = -2.9
        while x < 2.8999:
            w = min(2.9 - x, pick([0.64, 0.88, 1.02, 1.12, 1.4]) if x > -2.9 else 0.4 + 0.2 * (n * 3 % 5))
            B(x + w / 2, y, -0.021, w - 0.006, 0.197, 0.042, pick(colors))
            if w > 0.52:
                for a in range(2):
                    B(
                        x + 0.09 + (w - 0.18) * r(),
                        y + (r() - 0.5) * 0.135,
                        0.00015,
                        w * 0.11,
                        0.007,
                        0.0004,
                        "9f5034" if theme == "ClockHall" else "5f3840",
                    )
            x += w


def library():
    # Slice of return wall with timber framing, books and brass fittings.
    group("Library")
    B(-2.85, 0, 1.455, 0.14, 3.81, 2.91, "1e3246")
    for j in range(24):
        B(-2.765, -1.79 + 0.15 * j, 1.44, 0.05, 0.143, 2.86, pick(["274552", "29485b", "315062"]))
    for y in [-1.85, -0.46, 1.67]:
        B(-2.728, y, 1.472, 0.18, 0.148, 2.94, walnut)
        B(-2.63, y, 1.47, 0.018, 0.039, 2.84, brass)
    for z in [0.09, 0.81, 2.72, 2.88]:
        B(-2.742, 0, z, 0.276, 3.92, 0.1 if z != 2.72 else 0.2, "82412c")
        B(-2.599, 0, z + 0.025, 0.018, 3.94, 0.022, brass)

    for section, cy, w in [(0, 0.585, 1.84), (1, -1.15, 1.16)]:
        for side in (-1, 1):
            B(-2.578, cy + side * w / 2, 0.83, 0.33, 0.06, 1.66, walnut)
        for j in range(5):
            z = 0.09 + j * 0.392
            B(-2.575, cy, z, 0.37, w, 0.054, oak)
            B(-2.379, cy, z + 0.01, 0.018, w, 0.018, "dc9157")
            if j == 4:
                continue
            pos = cy - w / 2 + 0.065
            while pos < cy + w / 2 - 0.117:
                W = pick([0.052, 0.065, 0.077, 0.082])
                H = 0.205 + r() * 0.115
                B(-2.575, pos + W / 2, z + 0.03 + H / 2, 0.255, W - 0.004, H, pick(bookcols))
                for h in [0.051, H - 0.035]:
                    B(-2.445, pos + W / 2, z + 0.03 + h, 0.009, W * 0.91, 0.012, "dfa366")
                pos += W


def credenza():
    # Bank of low drawers by the window, reading lamp and coffee service.
    group("Credenza", (1.236, 1.344, 0))
    for s in [-1, 1]:
        for j in [-1, 1]:
            B(s * 0.652, j * 0.201, 0.086, 0.084, 0.085, 0.173, walnut)
    B(0, 0, 0.402, 1.433, 0.524, 0.546, "583138")
    for s in [-1, 1]:
        for j in range(3):
            B(s * 0.349, -0.277, 0.232 + j * 0.171, 0.677, 0.046, 0.15, "974c30")
            B(s * 0.349, -0.311, 0.242 + j * 0.171, 0.127, 0.041, 0.025, brass)
    B(0, 0, 0.702, 1.52, 0.621, 0.074, "c47a48")
    for j in range(3):
        B(-0.405, 0, 0.768 + j * 0.063, 0.34, 0.266, 0.055, pick(bookcols))
        B(-0.405, -0.002, 0.771 + j * 0.063, 0.328, 0.271, 0.034, "e1c697")
    B(-0.405, 0, 0.979, 0.128, 0.116, 0.111, "bb7c4c")
    B(-0.405, 0, 1.036, 0.1, 0.09, 0.009, "542d2b")
    group("AmberLamp", (1.715, 1.33, 0.741))
    B(0, 0, 0.025, 0.253, 0.251, 0.051, "82503a")
    B(0, 0, 0.068, 0.186, 0.188, 0.041, brass)
    B(0, 0, 0.27, 0.043, 0.043, 0.373, brass)
    for k in range(4):
        B(0, 0, 0.436 + k * 0.054, 0.38 - k * 0.054, 0.38 - k * 0.054, 0.058, "ffad48:1.75")
    B(0, 0, 0.653, 0.071, 0.071, 0.049, gold)


def clock_hall():
    # Architecture. Windows look through a real opening at the layered evening skyline.
    group("ClockHallWindows")
    for lo, hi in [(-2.90, -2.61), (-0.38, 0.38), (2.61, 2.90)]:
        B((lo + hi) / 2, 1.838, 1.44, hi - lo, 0.19, 2.88, "663834")
        for j in range(26):
            count = 2 if hi - lo > 0.6 and j % 2 == 0 else 1
            for k in range(count):
                w = (hi - lo) / count
                B(
                    lo + w * (k + 0.5),
                    1.729,
                    j * 0.11 + 0.054,
                    w - 0.007,
                    0.035,
                    0.102,
                    pick(["a7543a", "9a4735", "af563a", "a94b32", "bb6440"]),
                )
    for sign in [-1, 1]:
        x = sign * 1.49
        B(x, 1.85, 0.405, 2.25, 0.17, 0.81, navy)
        B(x, 1.85, 2.79, 2.25, 0.17, 0.23, walnut)
        for j in range(9):
            B(x + (j - 4) * 0.24, 1.752, 0.41, 0.224, 0.036, 0.75, "2a4852")
        for z in [0.07, 0.71, 0.785]:
            B(x, 1.69, z, 2.27, 0.13, 0.052, "193545")
        B(x, 1.65, 0.83, 2.42, 0.285, 0.074, "b86841")
        B(x, 1.632, 0.864, 2.42, 0.278, 0.022, "de9959")
        for k in range(7):
            B(x + (k - 3) * 0.365, 1.842, 1.77, 0.047 if k % 3 else 0.092, 0.114, 1.84, "1d3244")
        for z in [0.91, 1.56, 2.21, 2.663]:
            B(x, 1.84, z, 2.26, 0.14, 0.05 if z != 2.21 else 0.092, "243448")
        for k in [-1, 1]:
            B(x + 1.12 * k, 1.745, 1.802, 0.109, 0.195, 1.88, "422736")
            B(x + 1.12 * k, 1.635, 1.8, 0.026, 0.037, 1.88, brass)
        for k in range(-2, 3):
            B(x + k * 0.365 - 0.09, 1.813, 2.464, 0.038, 0.06, 0.444, "263745", Matrix.Rotation(0.437, 3, "Y"))
            B(x + k * 0.365 + 0.09, 1.813, 2.464, 0.038, 0.06, 0.444, "263745", Matrix.Rotation(-0.437, 3, "Y"))
    for z, d, h, c in [
        (2.77, 0.37, 0.18, "773b2d"),
        (2.88, 0.43, 0.075, "b56035"),
        (2.917, 0.43, 0.019, brass),
        (2.641, 0.26, 0.04, brass),
    ]:
        B(0, 1.814, z, 5.93, d, h, c)
    B(0, 1.706, 0.09, 5.78, 0.11, 0.14, navy)
    library()
    # Layered geometric sunset inside each aperture.
    group("Dusk", bev=0)
    for x in [-1.49, 1.49]:
        for j, c in enumerate(
            [
                "ffc189",
                "ffad7d",
                "ffa487",
                "fa9991",
                "e28da6",
                "c885b2",
                "a784c4",
                "8784c8",
                "767acc",
                "697ac7",
                "6d78bb",
            ]
        ):
            B(x, 1.965, 0.893 + j * 0.175, 2.28, 0.018, 0.18, c + ":1.5")
        for j in range(16):
            h = 0.21 + r() * 0.5
            B(x - 0.999 + j * 0.143, 1.94, 0.826 + h / 2, 0.166, 0.021, h, "805579:0.65")
        for j in range(11):
            h = 0.132 + r() * 0.43
            X = x - 0.995 + j * 0.199
            B(X, 1.916, 0.822 + h / 2, 0.198, 0.021, h, "3e375a:0.75")
            for q in range(2):
                for k in range(int(h / 0.077) - 1):
                    if r() > 0.52:
                        B(
                            X + (q - 0.5) * 0.078,
                            1.897,
                            0.92 + 0.077 * k,
                            0.044,
                            0.009,
                            0.032,
                            pick(["ffbd6d:2", "ffe8a6:2", "da8f6c:1.6"]),
                        )
        for j in range(7):
            X = x - 0.76 + r() * 1.5
            z = 1.65 + r() * 0.47
            B(X, 1.943, z, 0.17 + r() * 0.29, 0.01, 0.026, "f6afb1:1.6")
            B(X - 0.04, 1.945, z + 0.018, 0.16, 0.01, 0.028, "f6afb1:1.6")
    # Railway dial in stacked brass and enamel, above the work surface.
    group("RailwayClock", (0, 1.593, 2.20))

    def disc(radius, Y, thick, c):
        n = 21
        for j in range(-n, n + 1):
            half = round(sqrt((n + 0.35) ** 2 - j * j))
            B(0, Y, j * radius / n, 2 * half * radius / n, thick, radius / n * 1.008, c)

    disc(0.396, 0, 0.14, "473040")
    disc(0.37, -0.081, 0.052, brass)
    disc(0.337, -0.118, 0.043, "311f2b")
    disc(0.308, -0.144, 0.026, "ffe6a3:0.45")
    for j in range(12):
        a = j * pi / 6
        B(
            0.261 * sin(a),
            -0.168,
            0.261 * cos(a),
            0.019,
            0.024,
            0.054 if j % 3 == 0 else 0.03,
            ink,
            Matrix.Rotation(a, 3, "Y"),
        )
    for a, length in [(pi / 3, 0.219), (-pi / 3, 0.156)]:
        bar((0, -0.188, 0), (sin(a) * length, -0.188, cos(a) * length), 0.031, 0.027, ink)
    B(0, -0.21, 0, 0.055, 0.04, 0.055, brass)

    plant("UmbrellaTree", (2.395, 1.46, 0), 1.05)
    plant("BookshelfFern", (-2.586, 0.92, 1.686), 0.57)
    plant("Fern", (-2.58, -1.39, 1.686), 0.57)
    credenza()


def workstation():
    # Seat is the local origin. Negative Y points from the person to the monitor.
    D = group("Desk")
    B(0, -0.806, 0.745, 1.66, 0.814, 0.078, "b7693c")
    B(0, -0.806, 0.785, 1.681, 0.833, 0.024, "e39a60")
    B(0, -0.806, 0.697, 1.61, 0.723, 0.049, "64353a")
    for s in [-1, 1]:
        for j in [-1, 1]:
            B(s * 0.728, -0.806 + 0.305 * j, 0.347, 0.081, 0.082, 0.694, "583238")
            B(s * 0.728, -0.806 + 0.305 * j, 0.054, 0.087, 0.089, 0.108, brass)
        B(s * 0.728, -0.806, 0.179, 0.065, 0.69, 0.059, walnut)
        B(s * 0.525, -0.48, 0.621, 0.34, 0.094, 0.112, oak)
        B(s * 0.525, -0.425, 0.62, 0.126, 0.024, 0.021, gold)
    B(0, -1.11, 0.315, 1.467, 0.041, 0.087, walnut)
    B(0, -0.741, 0.80, 1.06, 0.598, 0.009, "284452")
    # Low keyboard and chamfered keycaps, two index marks and return.
    group("Keyboard", (0, -0.557, 0.805), 0, D, 0.001)
    B(0, 0, 0.013, 0.542, 0.182, 0.026, "23303d")
    for j in range(5):
        for k in range(14):
            if j == 4 and 3 <= k <= 9:
                continue
            B(
                (k - 6.5) * 0.037,
                (j - 2) * 0.034,
                0.031,
                0.034,
                0.029,
                0.014,
                ("e47240" if (j, k) in [(0, 0), (2, 13)] else "8da7a2" if k in [0, 13] else "e6d9bb"),
            )
    B(-0.018, 0.068, 0.031, 0.253, 0.03, 0.014, "f7e7c7")
    B(0.38, 0.018, 0.019, 0.082, 0.119, 0.039, "dae4d8")
    B(0.38, 0.001, 0.04, 0.005, 0.075, 0.006, "31434e")
    # Display, centered on its foot. Pixel emblem on the rear, code on the front.
    group("Display", (0, -0.989, 0.806), 0, D, 0.002)
    B(0, 0, 0.017, 0.333, 0.244, 0.034, "222e3d")
    B(0, 0, 0.037, 0.315, 0.225, 0.011, "3e535d")
    B(0, -0.016, 0.185, 0.087, 0.075, 0.298, navy)
    B(0, -0.008, 0.40, 0.87, 0.084, 0.524, dark)
    B(0, -0.056, 0.40, 0.805, 0.023, 0.47, "2e4250")
    B(0, 0.041, 0.406, 0.818, 0.013, 0.462, "091926")
    for j in range(12):
        B((j - 5.5) * 0.053, -0.07, 0.227, 0.028, 0.009, 0.017, ink)
    # The sitter sees the code. The observer sees the matching power
    # state on the rear emblem from every camera stop.
    def emblem(y, color):
        for j, row in enumerate(["1000001", "1100011", "1111111", "1011101", "1111111", "0111110"]):
            for k, pixel in enumerate(row):
                if pixel == "1":
                    B((k - 3) * 0.024, y, 0.418 - j * 0.024 + 0.068, 0.024, 0.008, 0.024, color)

    emblem(-0.072, "49616d")
    group("ScreenContent", (0, -0.989, 0.806), 0, D, 0)
    emblem(-0.080, "63edcc:1.6")
    B(0, 0.05, 0.611, 0.814, 0.009, 0.038, "34505d:0.9")
    for j in range(3):
        B(0.372 - j * 0.034, 0.059, 0.61, 0.019, 0.008, 0.018, ["fe794f:1.6", "ffd574:1.6", "53eed0:1.6"][j])
    for j in range(11):
        # The seated reader faces -Y, so the left margin is at positive X.
        X = 0.335 - (0.021 * (j % 3))
        z = 0.563 - j * 0.034
        B(0.375, 0.054, z, 0.021, 0.005, 0.01, "497e9c:1.2")
        for k in range(3):
            w = 0.041 + r() * 0.13
            B(X - w / 2, 0.055, z, w, 0.005, 0.014, pick(["42e4da:1.1", "e88175:1.2", "f2b667:1.1", "6eacd6:1.2"]))
            X -= w + 0.018
    B(-0.379, 0.043, 0.162, 0.024, 0.01, 0.011, "50e9d2:2")
    # Coffee, notebook and potted plant on the outer corners.
    group("Accessories", (0.656, -0.677, 0.797), 0, D, 0.002)
    B(0, 0, 0.069, 0.154, 0.154, 0.124, "f6cf84")
    B(0, 0, 0.135, 0.158, 0.158, 0.014, cream)
    B(0, 0, 0.144, 0.123, 0.123, 0.006, "532421")
    for z in [0.036, 0.107]:
        B(0.094, 0, z, 0.06, 0.025, 0.02, cream)
    B(0.123, 0, 0.07, 0.02, 0.025, 0.085, cream)
    B(-0.055, -0.311, 0.018, 0.215, 0.258, 0.036, "9e4238")
    B(-0.055, -0.311, 0.039, 0.192, 0.244, 0.016, "ffe7b0")
    B(-0.055, -0.311, 0.051, 0.215, 0.258, 0.013, "de7144")
    B(-0.045, -0.311, 0.061, 0.095, 0.064, 0.007, gold)
    plant("DesktopCactus", (-0.686, -1.072, 0.797), 0.36, D)
    # Low wheeled office chair with leather pads and brass fittings.
    group("Chair", (0, 0, 0), 0, D)
    for n in range(5):
        a = 2 * pi * (n + 0.5) / 5
        B(0.15 * sin(a), 0.15 * cos(a), 0.108, 0.055, 0.289, 0.055, navy, Matrix.Rotation(-a, 3, "Z"))
        B(0.27 * sin(a), 0.27 * cos(a), 0.044, 0.072, 0.077, 0.088, ink)
    B(0, 0, 0.236, 0.098, 0.098, 0.257, "3c495e")
    B(0, 0, 0.31, 0.071, 0.071, 0.241, brass)
    B(0, 0, 0.416, 0.56, 0.52, 0.082, "353644")
    B(0, 0, 0.483, 0.574, 0.548, 0.094, "ad4f33")
    B(0, 0, 0.526, 0.537, 0.504, 0.023, "cc7244")
    B(0, 0.269, 0.713, 0.112, 0.059, 0.504, navy)
    B(0, 0.233, 0.88, 0.567, 0.105, 0.376, "8f422e")
    B(0, 0.224, 1.071, 0.518, 0.103, 0.057, "9a472f")
    B(0, 0.173, 0.878, 0.526, 0.051, 0.343, "ba593b")


def garden_tile():
    """Square ceramic floor in a copper-edged mosaic surround."""
    group("ConservatoryTile", bev=0)
    for i in range(19):
        for j in range(13):
            x = (i - 9) * 5.8 / 19
            y = (j - 6) * 3.8 / 13
            c = pick(["71998a", "689082", "759789", "7c9986", "759589"])
            if i in (0, 18) or j in (0, 12):
                c = "235552"
            B(x, y, -0.022, 5.8 / 19 - 0.005, 3.8 / 13 - 0.005, 0.044, c)
            if i < 18 and j < 12:
                edge = i in (0, 17) or j in (0, 11)
                B(
                    x + 2.9 / 19,
                    y + 1.9 / 13,
                    0.0001,
                    0.079 if edge else 0.042,
                    0.079 if edge else 0.042,
                    0.0004,
                    "dcc490" if edge else "385f59",
                    Matrix.Rotation(pi / 4, 3, "Z"),
                )


def conservatory_wall(prefix, center, angle, bays, seed):
    """The return wall shares the same scale and glazing as the rear nave."""
    width = 1.91 * bays
    transform = group(prefix + "Garden", center, angle, bev=0)
    for n, c in enumerate(
        [
            "e7cd84",
            "f9dd9a",
            "ffe3ac",
            "ffe7c0",
            "dbebe3",
            "b7e5df",
            "9bd7d1",
            "91c7c6",
            "8bbcca",
            "78b3c9",
            "74a8c0",
        ]
    ):
        B(0, 0.134, 0.56 + 0.21 * n, width, 0.023, 0.212, c + ":1.1")
    for n in range(7 * bays):
        x = (n - 3.5 * bays + 0.5) * 0.27
        peak = 0.84 + (sin(n * 0.66 + seed) + 1) * 0.27
        B(x, 0.109, 0.4 + peak / 2, 0.28, 0.017, peak, "6a928d:0.6")
        h = 0.46 + r() * 0.4
        B(x, 0.093, 0.4 + h / 2, 0.281, 0.014, h, "305d5b:0.45")
        if n % 4 == 0:
            B(x, 0.102, 2.38 - r() * 0.3, 0.35, 0.013, 0.028, "fff1c9:1")
    group(prefix + "Glazing", base=transform)
    B(0, 0, 0.24, width, 0.145, 0.49, "264945")
    for j in range(bays * 8):
        B((j - (bays * 8 - 1) / 2) * 0.2386, -0.083, 0.224, 0.228, 0.037, 0.396, "397165")
    for z, d, h, c in [
        (0.067, 0.246, 0.098, "193c3c"),
        (0.48, 0.24, 0.093, "39604d"),
        (0.543, 0.265, 0.039, brass),
        (1.42, 0.099, 0.056, "214a49"),
        (2.16, 0.145, 0.066, "173b3e"),
        (2.79, 0.235, 0.127, "29534b"),
        (2.87, 0.29, 0.041, brass),
        (2.914, 0.286, 0.041, "467360"),
    ]:
        B(0, 0, z, width + 0.13, d, h, c)
    for j in range(bays + 1):
        x = (j - bays / 2) * 1.91
        B(x, 0, 1.435, 0.128, 0.21, 2.87, "183e42")
        B(x, -0.115, 1.44, 0.037, 0.027, 2.78, "609376")
        for z in (0.52, 2.16, 2.667):
            B(x, -0.016, z, 0.185, 0.25, 0.066, brass)
    # Copper-edged fanlights use real radial ribs and mullions.
    for j in range(bays):
        x = (j - (bays - 1) / 2) * 1.91
        for offset in (-0.46, 0, 0.46):
            B(x + offset, -0.004, 1.33, 0.038, 0.086, 1.615, "23504d")
        for i in range(10):
            a, c = pi * i / 10, pi * (i + 1) / 10
            p = (x + 0.87 * cos(a), -0.065, 2.174 + 0.514 * sin(a))
            q = (x + 0.87 * cos(c), -0.065, 2.174 + 0.514 * sin(c))
            bar(p, q, 0.045, 0.052, "184643")
            if i > 0 and i % 2 == 1:
                bar((x, -0.042, 2.17), p, 0.03, 0.032, "224446")
        B(x, -0.089, 2.177, 0.149, 0.092, 0.127, gold)
    return transform


def hanging_vine(name, location, length, base):
    group(name, location, base=base, bev=0)
    for i in range(length):
        x = 0.043 * sin(i * 1.1)
        z = -i * 0.069
        B(x, 0, z, 0.036, 0.035, 0.087, "265642")
        sign = -1 if i % 2 else 1
        c = pick(["21694e", "368359", "478e4d"])
        for j in range(3):
            B(
                x + (0.045 + 0.035 * j) * sign,
                -0.012 * (j + 1),
                z + 0.018 - 0.011 * j,
                0.055,
                0.058,
                0.081 - 0.017 * j,
                c if j < 2 else "8db448",
            )


def flower_box(name, location, width, base, colors):
    group(name, location, base=base, bev=0.001)
    B(0, 0, 0.111, width, 0.302, 0.211, "9e5033")
    B(0, 0, 0.208, width + 0.052, 0.345, 0.051, "cf7744")
    B(0, 0, 0.233, width - 0.041, 0.268, 0.012, "432f2b")
    for i in range(int(width / 0.187)):
        x = -width / 2 + 0.116 + i * 0.187
        y = (r() - 0.5) * 0.133
        h = 0.166 + r() * 0.203
        B(x, y, 0.23 + h / 2, 0.031, 0.033, h, "1c5a48")
        for sign in (-1, 1):
            B(
                x + sign * 0.044,
                y,
                0.248 + h * 0.29,
                0.113,
                0.063,
                0.045,
                pick(["639e56", "488141", "468750"]),
                Matrix.Rotation(-sign * 0.51, 3, "Y"),
            )
        c = pick(colors)
        B(x, y, h + 0.237, 0.116, 0.087, 0.063, c)
        B(x, y - 0.009, h + 0.238, 0.07, 0.092, 0.116, c)
        B(x, y - 0.058, h + 0.238, 0.042, 0.023, 0.043, "ffd289:0.42")


def glasshouse():
    rear = conservatory_wall("Nave", (0, 1.835, 0), 0, 3, 0)
    side = conservatory_wall("Return", (-2.817, 0, 0), pi / 2, 2, 1.58)
    group("CornerJoint")
    B(-2.817, 1.835, 2.935, 0.286, 0.286, 0.014, brass)
    # A central door with paired brass latches and a lower frost panel.
    group("GardenDoors", base=rear)
    for sign in (-1, 1):
        B(0.908 * sign, -0.066, 1.333, 0.078, 0.099, 1.635, "355952")
        B(0.031 * sign, -0.055, 1.34, 0.042, 0.119, 1.693, "214043")
        B(0.093 * sign, -0.144, 1.048, 0.035, 0.044, 0.197, brass)
        B(0.093 * sign, -0.176, 1.062, 0.067, 0.043, 0.049, gold)
    for i, (base, x, n) in enumerate(
        [
            (rear, -2.36, 8),
            (rear, -2.18, 5),
            (rear, -1.13, 9),
            (rear, -0.93, 6),
            (rear, 1.5, 4),
            (rear, 2.24, 10),
            (rear, 2.43, 7),
            (side, -1.39, 6),
            (side, 0.57, 9),
            (side, 1.2, 5),
        ]
    ):
        hanging_vine("Ivy" + str(i), (x, -0.185, 2.817), n, base)
    group("GardenerBench", (0, 0, 0), base=side)
    for z in (0.113, 0.829):
        B(0, -0.214, z, 3.54, 0.456, 0.082, "a75e3b")
        B(0, -0.45, z + 0.023, 3.545, 0.025, 0.026, "edac64")
    for x in (-1.677, -0.443, 0.525, 1.677):
        for y in (-0.352, -0.086):
            B(x, y, 0.427, 0.088, 0.082, 0.85, "193f3c")
    for i in range(9):
        x = -1.394 + i * 0.344
        h = 0.21 + r() * 0.155
        B(x, -0.226, 0.151 + h / 2, 0.211, 0.218, h, pick(["965034", "3a7768", "4f6056"]))
        B(x, -0.226, 0.15 + h, 0.253, 0.251, 0.054, pick(["b96a37", "82a179"]))
    flower_box("Marigolds", (-0.883, -0.249, 0.87), 1.526, side, ["ea8842", "ecb634", "de6247"])
    flower_box("Geraniums", (0.842, -0.249, 0.87), 1.46, side, ["ff8a75", "cc4b39", "f5ddbb"])
    for i, (x, size) in enumerate([(-2.319, 0.92), (-1.36, 0.63), (1.54, 0.8), (2.319, 1.02)]):
        plant("Foliage" + str(i), (x, 1.448, 0), size)
    # Tall split-leaf palms bracket the opening without entering the play area.
    for sign in (-1, 1):
        group("PalmL" if sign < 0 else "PalmR", (sign * 2.319, 1.474, 0), bev=0.001)
        for i in range(5):
            B(0.025 * sin(i * 0.91), 0, 0.365 + i * 0.225, 0.098, 0.106, 0.258, "68452c")
            B(0.025 * sin(i * 0.91), 0, 0.438 + i * 0.225, 0.105, 0.108, 0.043, "c48647")
        for i in range(14):
            a = 2.4 * i
            for k in range(8):
                t = (k + 1) / 8
                w = 0.047 + 0.084 * sin(pi * t)
                B(
                    cos(a) * t * 0.439,
                    sin(a) * t * 0.341,
                    1.283 + t * (0.74 + 0.11 * (i % 3)) - t * t * 0.722,
                    w,
                    w,
                    0.122,
                    ["175641", "1b6240", "327345", "438241", "599947", "88ad4f", "659e48", "92c058"][k],
                )
    # Small amber lamps on real chains.
    for side in (-1, 1):
        group("PendantL" if side < 0 else "PendantR", (side * 1.908, 1.454, 2.847))
        B(0, 0.185, 0, 0.061, 0.41, 0.059, "284b43")
        B(0, 0, -0.226, 0.023, 0.023, 0.414, brass)
        B(0, 0, -0.46, 0.133, 0.131, 0.138, "93623e")
        B(0, 0, -0.554, 0.256, 0.256, 0.063, "387161")
        B(0, 0, -0.604, 0.343, 0.342, 0.05, "1c5949")
        B(0, 0, -0.651, 0.21, 0.21, 0.078, "ffdd95:1.75")


def archive():
    # A brass meridian instrument hangs over the original return bookcase.
    library()
    group("Orrery", (-2.69, 0.559, 2.206), pi / 2)
    B(0, 0, 0, 1.1, 0.066, 0.923, "311e35")
    B(0, -0.048, 0, 1.03, 0.024, 0.848, brass)
    B(0, -0.066, 0, 0.983, 0.024, 0.805, "162942")
    for j in range(28):
        a, b = pi * 2 * j / 28, pi * 2 * (j + 1) / 28
        for k, radius in enumerate((0.338, 0.221)):
            bar(
                (radius * cos(a), -0.093, radius * sin(a)),
                (radius * cos(b), -0.093, radius * sin(b)),
                0.015,
                0.017,
                "ecb968" if k == 0 else "597690",
            )
    for j in range(8):
        a = pi * j / 4
        bar((0.196 * cos(a), -0.11, 0.196 * sin(a)), (0.357 * cos(a), -0.11, 0.357 * sin(a)), 0.022, 0.028, gold)
    B(0, -0.11, 0, 0.148, 0.108, 0.149, "e7b77a:0.46")
    for j in range(12):
        B(0.274 * cos(j * 0.432), -0.124, 0.274 * sin(j * 0.432), 0.039, 0.021, 0.039, "f3dd99")
    plant("TrailingFern", (-2.61, -1.311, 1.686), 0.639)
    # Inset midnight glass and luminous stepped moon.
    group("Observatory")
    for j, c in enumerate(
        [
            "8e66a6",
            "665396",
            "495a91",
            "435999",
            "364c87",
            "253b76",
            "182d64",
            "12234d",
            "131d42",
            "151e3d",
            "141a31",
        ]
    ):
        B(0, 1.955, 0.515 + j * 0.219, 2.32, 0.042, 0.222, c + ":.72")
    for i in range(38):
        x = r() * 2.094 - 1.047
        z = 1.451 + r() * 1.155
        B(x, 1.915, z, 0.012 + r() * 0.016, 0.013, 0.021, pick(["f6ebb4:1.25", "adc8ff:1.2"]))
    for j in range(-9, 10):
        half = round(sqrt(9.25**2 - j * j))
        B(0.512, 1.878, 2.182 + j * 0.023, half * 0.046, 0.041, 0.0233, "fff3bc:1.65")
    for j in range(17):
        h = 0.14 + r() * 0.48
        x = (j - 8) * 0.136
        B(x, 1.855, 0.734 + h / 2, 0.14, 0.026, h, "191d41:.31")
        for k in range(int(h / 0.082) - 1):
            if r() > 0.52:
                B(x, 1.833, 0.821 + k * 0.082, 0.033, 0.016, 0.034, "fa9c60:1.7")
    for x in (-1.06, -0.776, -0.292, 0.292, 0.776, 1.06):
        B(x, 1.761, 1.732, 0.041, 0.092, 2.012, "29233b")
    for z in (0.769, 1.354, 1.831, 2.535, 2.689):
        B(0, 1.744, z, 2.323, 0.132, 0.052, "342743")
    B(0, 1.777, 0.359, 2.38, 0.238, 0.73, "35283e")
    B(0, 1.65, 0.747, 2.366, 0.378, 0.087, "af623b")
    for x in (-0.86, -0.43, 0, 0.43, 0.86):
        B(x, 1.634, 0.375, 0.399, 0.065, 0.492, "5c3541")
        B(x, 1.597, 0.389, 0.361, 0.024, 0.451, "462636")
    for z, h, c in [(2.718, 0.202, "3d2837"), (2.855, 0.113, "804137"), (2.916, 0.041, "c48550")]:
        B(0, 1.75, z, 5.93, 0.516, h, c)
    for side in (-1, 1):
        stacks("WestStacks" if side < 0 else "EastStacks", side * 1.958)
    group("RollingLadder", (1.86, 1.24, 0))
    for sign in (-1, 1):
        bar((sign * 0.203, -0.166, 0.041), (sign * 0.203, 0.225, 2.531), 0.056, 0.06, "e2a261")
        B(sign * 0.203, -0.162, 0.059, 0.068, 0.107, 0.116, "252034")
        B(sign * 0.203, 0.193, 2.43, 0.091, 0.088, 0.087, brass)
    for j in range(9):
        B(0, -0.123 + j * 0.038, 0.227 + j * 0.258, 0.434, 0.084, 0.041, "c48a4f")
    B(0, 0.18, 2.43, 1.758, 0.055, 0.049, brass)
    for i, x in enumerate((-0.895, 0.892)):
        group("Sconce" + str(i), (x, 1.473, 0.804))
        B(0, 0, 0.037, 0.235, 0.232, 0.071, brass)
        B(0, 0, 0.218, 0.048, 0.045, 0.378, "794538")
        B(0, 0, 0.395, 0.246, 0.232, 0.044, brass)
        B(0, 0, 0.506, 0.192, 0.192, 0.19, "ffba6b:1.9")
        B(0, 0, 0.622, 0.243, 0.243, 0.063, "9c6037")
        B(0, 0, 0.677, 0.142, 0.142, 0.056, gold)


def stacks(name, x):
    group(name, (x, 1.744, 0), bev=0.001)
    B(0, 0.09, 1.379, 1.77, 0.164, 2.764, "281e32")
    for sign in (-1, 1):
        B(sign * 0.857, -0.056, 1.376, 0.123, 0.457, 2.752, "683640")
        B(sign * 0.857, -0.291, 1.376, 0.032, 0.024, 2.613, "c0844f")
        for z in (0.069, 0.659, 2.538, 2.658):
            B(sign * 0.857, -0.076, z, 0.172, 0.475, 0.072, brass)
    for j in range(6):
        z = 0.619 + j * 0.399
        B(0, -0.111, z, 1.673, 0.375, 0.052, "864638")
        B(0, -0.305, z + 0.012, 1.646, 0.021, 0.02, "c88855")
        if j == 5:
            continue
        pos = -0.777
        while pos < 0.673:
            w = pick([0.056, 0.072, 0.089, 0.092, 0.112])
            height = 0.207 + r() * 0.135
            B(pos + w / 2, -0.091, z + 0.026 + height / 2, w - 0.004, 0.286, height, pick(bookcols))
            for h in (0.05, height - 0.025):
                B(pos + w / 2, -0.239, z + 0.027 + h, w * 0.908, 0.015, 0.013, "cb9d68")
            pos += w
    B(0, -0.087, 0.299, 1.668, 0.401, 0.604, "522b37")
    for i in range(4):
        for j in range(3):
            px = (i - 1.5) * 0.393
            B(px, -0.313, 0.117 + j * 0.186, 0.372, 0.059, 0.167, "904936")
            B(px, -0.355, 0.126 + j * 0.186, 0.126, 0.024, 0.059, "d99850")
            B(px, -0.369, 0.134 + j * 0.186, 0.087, 0.012, 0.026, "f4e3b5")
    B(0, -0.294, 0.047, 1.678, 0.143, 0.078, "392537")


def parquet():
    """Quarter-turn walnut blocks with an inset brass keyline."""
    group("Parquet", bev=0)
    B(0, 0, -0.024, 5.8, 3.8, 0.045, "553c3a")
    wood = ["975438", "9e5839", "a86242", "975434", "a5603e"]
    for row in range(7):
        for col in range(11):
            x, y = (col - 5) * 0.5, (row - 3) * 0.5
            for k in range(4):
                offset = (k - 1.5) * 0.125
                if (col + row) % 2:
                    B(x, y + offset, -0.012, 0.495, 0.122, 0.024, pick(wood))
                else:
                    B(x + offset, y, -0.012, 0.122, 0.495, 0.024, pick(wood))
    for sign in (-1, 1):
        for offset, width, color in [(0.007, 0.014, brass), (0.068, 0.108, "403434"), (0.131, 0.018, "ce884e")]:
            B(0, sign * (1.75 + offset), -0.012, 5.5 + 2 * (offset + width / 2), width, 0.024, color)
            B(sign * (2.75 + offset), 0, -0.012, width, 3.5 + 2 * (offset - width / 2), 0.024, color)
        for k in range(-5, 6):
            B(k / 2, sign * 1.818, 0, 0.047, 0.047, 0.001, "e3af67", Matrix.Rotation(pi / 4, 3, "Z"))


def alpine_sunset():
    """Five slices of low-relief scenery fit in the depth of the mullions."""
    group("AlpineSky", bev=0)
    colors = [
        "f4b076", "f9a066", "ff905a", "ffa05e", "ffa765", "ffb36b", "ffbc77", "ffa569",
        "f9906a", "e47b73", "c97786", "a67193", "9168a0", "735e99", "53558a", "424e89",
        "34467e", "273c70", "223664",
    ]
    for j, color in enumerate(colors):
        B(0, 1.987, 0.81 + 0.108 * j, 5.78, 0.021, 0.108, color + ":0.82")
    for _ in range(38):
        x, z = (r() - 0.5) * 5.55, 2.34 + 0.38 * r()
        B(x, 1.96, z, 0.013 + 0.013 * r(), 0.009, 0.02, "cfcefd:1.55")
    # Pixel-stepped disk. Thin pale streaks meet the horizon below it.
    for j in range(-10, 11):
        half = round(sqrt(10.47 ** 2 - j * j))
        B(-1.12, 1.95, 2.04 + j * 0.029, half * 0.058, 0.012, 0.029,
          ("ffb65c:1.15" if j < -4 else "ffda84:1.55" if j < 1 else "ffecb4:1.75"))
    for x, z, w in [(-2.31, 2.25, 0.72), (-1.6, 1.93, 0.75), (-0.65, 1.82, 0.83),
                    (0.41, 2.26, 0.85), (1.19, 2.05, 0.35), (2.08, 2.37, 0.94)]:
        B(x, 1.925, z, w, 0.01, 0.026, "ffb589:0.87")
        B(x - w * 0.11, 1.925, z + 0.029, w * 0.57, 0.01, 0.032, "ed988a:0.75")
        B(x + w * 0.13, 1.925, z - 0.061, w * 0.34, 0.01, 0.018, "ffc593:0.9")

    group("BlueRidge", bev=0)
    for layer, (contour, shadow, lit) in enumerate([
        ([18, 30, 21, 26, 19, 16, 20, 17, 26, 20, 32, 24, 21, 29, 22], "655690:0.39", "ba788a:0.48"),
        ([14, 17, 20, 13, 16, 11, 13, 15, 20, 17, 15, 24, 17, 13, 19], "33497f:0.45", "615993:0.41"),
        ([11, 13, 8, 6, 4, 7, 5, 6, 11, 10, 15, 13, 9, 13, 15], "19365a:0.44", "304672:0.38"),
    ]):
        for j in range(140):
            x = (j - 69.5) * 0.041
            k, t = divmod(j, 10)
            levels = round(contour[k] + (contour[k + 1] - contour[k]) * t / 10 + r() - 0.5)
            y = 1.90 - layer * 0.019
            h = levels * 0.041
            B(x, y, 0.724 + h / 2, 0.041, 0.016, h, shadow)
            slope = contour[k + 1] - contour[k]
            if (slope > 0) == (x > -1.12):
                highlight = min(h - 0.04, 0.041 * pick([1, 1, 2, 3]))
                B(x, y - 0.01, 0.724 + h - highlight / 2, 0.041, 0.004, highlight, lit)
    group("ValleyLights", bev=0)
    for j in range(46):
        x = (r() - 0.5) * 5.45
        z = 0.895 + 0.122 * r() + 0.077 * abs(x)
        B(x, 1.84, z, pick([0.019, 0.026, 0.04]), 0.008, 0.018, pick(["e58b58:1.0", "fed68f:1.5"]))


def refractor():
    """A brass telescope pivots over three splayed legs on the map drawers."""
    group("MapDrawers", (1.87, 1.39, 0))
    for sign in (-1, 1):
        for side in (-1, 1):
            B(sign * 0.633, side * 0.199, 0.086, 0.094, 0.085, 0.172, walnut)
    B(0, 0, 0.426, 1.45, 0.537, 0.57, "412937")
    for j in range(4):
        B(0, -0.285, 0.224 + j * 0.132, 1.387, 0.04, 0.119, "914937")
        for sign in (-1, 1):
            B(sign * 0.43, -0.324, 0.235 + j * 0.132, 0.158, 0.038, 0.024, brass)
        B(0, -0.316, 0.222 + j * 0.132, 0.125, 0.022, 0.061, "674338")
        B(0, -0.33, 0.222 + j * 0.132, 0.094, 0.007, 0.033, "f6c580")
    B(0, 0, 0.731, 1.52, 0.605, 0.062, "b56b44")

    # Two bound survey rolls lie under the eyepiece.
    for j in range(2):
        x = -0.628 + j * 0.13
        B(x, 0.042 * j, 0.816, 0.113, 0.453, 0.108, "ecbf83")
        B(x, 0.042 * j - 0.228, 0.816, 0.051, 0.006, 0.051, "8c5338")
        B(x, 0.0, 0.82, 0.122, 0.049, 0.116, "804039")
    group("Refractor", (1.87, 1.39, 0.762))
    for x, y in [(-0.305, -0.148), (0.305, -0.148), (0, 0.205)]:
        bar((x, y, 0), (0, 0, 0.565), 0.052, 0.052, "a25f30")
        bar((x, y, 0), (x * 0.8, y * 0.8, 0.113), 0.067, 0.067, "39404a")
    B(0, 0, 0.54, 0.165, 0.171, 0.118, "303548")
    B(0, 0, 0.627, 0.09, 0.104, 0.15, brass)
    # The optical axis passes through the clear pane, inside the last jamb.
    axis = Vector((0.755, 0.475, 0.54)).normalized()
    pivot = Vector((0, 0, 0.722))
    for lo, hi, size, color in [
        (-0.586, -0.537, 0.112, dark), (-0.537, -0.39, 0.075, gold),
        (-0.39, -0.286, 0.136, navy), (-0.286, 0.365, 0.177, "d08a39"),
        (-0.24, -0.194, 0.202, gold), (-0.082, 0.07, 0.223, "25565a"),
        (0.238, 0.278, 0.21, gold), (0.365, 0.561, 0.229, "226266"),
        (0.394, 0.432, 0.25, gold), (0.561, 0.617, 0.271, brass),
        (0.617, 0.635, 0.205, "86cedc:0.25"),
    ]:
        bar(pivot + axis * lo, pivot + axis * hi, size, size, color)
    B(0, -0.127, 0.722, 0.122, 0.084, 0.115, gold)
    B(0, -0.175, 0.722, 0.065, 0.03, 0.066, walnut)


def observatory():
    alpine_sunset()
    # Copper-clad beams join against the side wall. The center bays are open
    # across the horizon so no horizontal rail divides the sunset.
    group("Panorama")
    B(0, 1.79, 0.4, 5.81, 0.202, 0.8, "153647")
    for i in range(24):
        B((i - 11.5) * 0.24, 1.677, 0.415, 0.231, 0.044, 0.634, "255261")
    for x in [-2.792, -1.78, -0.501, 0.606, 1.702, 2.811]:
        B(x, 1.772, 1.762, 0.081, 0.121, 1.953, "142d3c")
        B(x - 0.015, 1.704, 1.76, 0.016, 0.021, 1.91, "4d736f")
        for z in [0.929, 2.612]:
            B(x, 1.772, z, 0.116, 0.154, 0.08, "bd7940")
        for sign in [-1, 1]:
            if abs(x + sign * 0.24) < 2.89:
                bar((x, 1.769, 2.389), (x + sign * 0.285, 1.769, 2.69), 0.048, 0.07, "1e464c")
    # Return at the cutaway end closes the gap to the scenery layers.
    B(2.861, 1.876, 1.756, 0.119, 0.266, 1.945, "21495a")
    B(2.929, 1.872, 1.755, 0.02, 0.072, 1.924, "cf8646")
    for z, thickness, h, c in [
        (0.07, 0.34, 0.128, "15303e"), (0.692, 0.335, 0.04, brass),
        (0.805, 0.492, 0.087, "9e5537"), (0.856, 0.475, 0.027, "d08b53"),
        (2.661, 0.254, 0.097, "17313f"), (2.738, 0.388, 0.05, "b56340"),
        (2.829, 0.409, 0.133, "295350"), (2.911, 0.45, 0.03, "d48449"),
        (2.934, 0.436, 0.016, "ffb960"),
    ]:
        B(0, 1.775, z, 5.93, thickness, h, c)
    # Chart wall and low bookcase, kept clear of the bays on the left.
    group("ChartWall", (-2.782, -0.086, 0), pi / 2)
    B(0, 0.061, 1.42, 3.766, 0.145, 2.84, "152f42")
    for j in range(25):
        B((j - 12) * 0.148, -0.028, 1.357, 0.142, 0.046, 2.665, "214656")
    for z, d, h, c in [
        (0.076, 0.3, 0.122, "152e3f"), (1.0, 0.28, 0.072, "af5838"),
        (2.648, 0.25, 0.068, brass), (2.777, 0.342, 0.19, "285758"), (2.905, 0.365, 0.064, "d0834e"),
    ]:
        B(0, 0, z, 3.773, d, h, c)
    for x in [-1.766, -1.04, 0.972, 1.797]:
        B(x, -0.077, 1.334, 0.126, 0.164, 2.666, "1c343f")
        B(x, -0.168, 1.35, 0.034, 0.027, 2.625, "b96f46")
    # Stereographic star chart. Three nested orbits and a marked pole.
    group("Planisphere", (-2.696, -0.12, 1.846), pi / 2)
    B(0, 0, 0, 1.782, 0.081, 1.363, "b87244")
    B(0, -0.045, 0, 1.698, 0.026, 1.28, "162141")
    for j in range(36):
        a, t = pi * j / 18, pi * (j + 1) / 18
        for radius, slim, color in [(0.535, 1, "e6b570"), (0.428, 0.62, "6a9caa"), (0.288, 0.61, "6a9caa")]:
            bar((radius * cos(a), -0.065, radius * sin(a) * slim),
                (radius * cos(t), -0.065, radius * sin(t) * slim), 0.013, 0.014, color)
        if j % 3 == 0:
            B(0.587 * cos(a), -0.068, 0.587 * sin(a), 0.034, 0.026, 0.041, gold)
    for x, z, width, color in [(-0.34, 0.166, 0.085, "db8055"), (0.139, -0.158, 0.056, "86c5d6"),
                                (0, 0, 0.141, "ffcc71:1.14"), (0.423, 0.031, 0.064, "f2af74")]:
        B(x, -0.088, z, width, 0.028, width, color)
    for _ in range(32):
        B((r() - 0.5) * 1.58, -0.065, (r() - 0.5) * 1.146, 0.021, 0.013, 0.021, "efe0ac:0.67")

    group("ChartShelves", (-2.56, -0.09, 0), pi / 2)
    for z in [0.09, 0.49, 0.89]:
        B(0, 0, z, 3.53, 0.42, 0.061, "9a5137")
        B(0, -0.218, z + 0.01, 3.53, 0.021, 0.018, "d88b50")
    for x in [-1.73, -0.59, 0.59, 1.73]:
        B(x, 0, 0.463, 0.069, 0.39, 0.925, walnut)
    for x in (-1.162, 0, 1.162):
        for j in range(7):
            h = 0.198 + r() * 0.105
            B(x - 0.419 + j * 0.101, 0, 0.521 + h / 2, 0.096, 0.311, h, pick(bookcols))
            B(x - 0.419 + j * 0.101, -0.161, 0.552 + h * 0.63, 0.078, 0.015, 0.021, gold)
        B(x, -0.028, 0.289, 1.058, 0.349, 0.311, "306166")
        B(x, -0.214, 0.309, 0.168, 0.029, 0.043, brass)
    group("ChartLantern", (-2.516, 0.55, 0.921))
    B(0, 0, 0.037, 0.209, 0.211, 0.074, "66392e")
    B(0, 0, 0.133, 0.042, 0.042, 0.148, gold)
    for j in range(4):
        B(0, 0, 0.208 + j * 0.052, 0.263 - 0.033 * j, 0.263 - 0.033 * j, 0.052, "ffb058:1.57")
    B(0, 0, 0.422, 0.101, 0.101, 0.032, brass)
    plant("ChartFern", (-2.569, -1.436, 0.922), 0.532)
    plant("NorthFern", (-2.166, 1.411, 0), 0.91)
    refractor()


def light(name, kind, point, power, color, size=0.3, aim=None):
    data = b.data.lights.new(name, kind)
    data.energy = power
    data.color = rgb(color)
    obj = b.data.objects.new(name, data)
    S.collection.objects.link(obj)
    obj.location = point
    if kind == "AREA":
        data.shape = "DISK"
        data.size = size
    if kind == "POINT":
        data.shadow_soft_size = size
    if aim is not None:
        obj.rotation_euler = (Vector(aim) - Vector(point)).to_track_quat("-Z", "Y").to_euler()
    return obj


def preview(name, directory):
    """Render a review frame. No preview cameras or lights are exported."""
    directory.mkdir(parents=True, exist_ok=True)
    S.render.engine = "CYCLES"
    S.cycles.samples = 16
    S.cycles.use_denoising = True
    S.cycles.max_bounces = 5
    S.cycles.diffuse_bounces = 3
    S.render.threads_mode = "FIXED"
    S.render.threads = 6
    S.render.image_settings.file_format = "PNG"
    S.view_settings.view_transform = "AgX"
    S.view_settings.look = "AgX - Medium High Contrast"
    S.view_settings.exposure = 0.12
    S.world = b.data.worlds.new("Twilight")
    S.world.use_nodes = True
    world = S.world.node_tree
    sky = world.nodes.get("Background")
    sky.inputs[0].default_value = (*rgb("8da5da"), 1)
    sky.inputs[1].default_value = 0.39
    bg = world.nodes.new("ShaderNodeBackground")
    bg.inputs[0].default_value = (*rgb("172137"), 1)
    mix = world.nodes.new("ShaderNodeMixShader")
    ray = world.nodes.new("ShaderNodeLightPath")
    world.links.new(ray.outputs["Is Camera Ray"], mix.inputs[0])
    world.links.new(sky.outputs[0], mix.inputs[1])
    world.links.new(bg.outputs[0], mix.inputs[2])
    world.links.new(mix.outputs[0], world.nodes.get("World Output").inputs[0])
    if name == "Observatory":
        light("Lantern", "POINT", (-2.286, 0.55, 1.31), 27, "ffa24c", 0.205)
    elif name == "Archive":
        for sign in (-1, 1):
            light("Sconce", "POINT", (0.897 * sign, 1.304, 1.235), 24, "ff983d", 0.185)
        light("Moonlight", "AREA", (0.145, 1.386, 2.214), 80, "8baffe", 1.82, (0, -0.565, 0))
    elif name == "ClockHall":
        light("Glow", "POINT", (1.715, 1.33, 1.104), 21, "ff9c45", 0.18)
        light("Sunset", "AREA", (-1, 1.46, 2.246), 141, "ff9951", 1.8, (-0.7, -0.26, 0.62))
    elif name == "Glasshouse":
        light("Sunrise", "AREA", (-0.81, 1.12, 2.243), 147, "ffdf89", 2.5, (-0.321, -0.26, 0.18))
    light("Key", "AREA", (-2.27, -3.41, 5.6), 311, "ffe4cf", 3.0, (0, 0, 0.45))
    light("Window fill", "AREA", (2.7, -2.16, 4.52), 188, "b2d8ff", 4, (0, 0, 1))
    light("Blue bounce", "AREA", (3.5, 1.1, 3.8), 148, "7998ff", 2, (0, 0, 0.98))
    sun = light("High key", "SUN", (-4.3, -1.7, 7), 1.2, "ffdab5", aim=(0, 0, 0.5))
    sun.data.angle = 0.11
    az, el, scale, look = (21, 22, 7.95, (0, 0, 1.29))
    if name == "Workstation":
        az, el, scale, look = (151, 29, 2.99, (0, -0.561, 0.62))
    camera = b.data.cameras.new(name)
    cam = b.data.objects.new("Camera", camera)
    S.collection.objects.link(cam)
    cam.location = Vector(look) + Vector((sin(radians(az)), -cos(radians(az)), tan(radians(el)))) * 12
    cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
    camera.type = "ORTHO"
    camera.ortho_scale = scale
    S.camera = cam
    S.render.resolution_percentage = 100
    S.render.resolution_x = 1040
    S.render.resolution_y = 752
    S.render.filepath = str(directory / (name + ".png"))
    b.ops.render.render(write_still=True)


def room_module(name):
    import importlib
    return importlib.import_module(name.lower())


def builders():
    return {"ClockHall": clock_hall, "Glasshouse": glasshouse, "Archive": archive,
            "Observatory": observatory, "Workstation": workstation,
            "Studio": lambda: room_module("Studio").studio(),
            "Harbor": lambda: room_module("Harbor").harbor(),
            "Lodge": lambda: room_module("Lodge").lodge(),
            "Loft": lambda: room_module("Loft").loft(),
            "Annex": lambda: room_module("Annex").annex(),
            "Terrace": lambda: room_module("Terrace").terrace(),
            "Nook": lambda: room_module("Nook").nook()}


def main():
    # The additional room modules import this same scene builder.
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    sys.modules["room"] = sys.modules[__name__]
    options = builders()
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--preview-dir", type=Path)
    cli.add_argument("--out", type=Path, default=OUT)
    cli.add_argument("--asset", choices=options)
    args = cli.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else [])
    for name, builder in options.items():
        if args.asset and args.asset != name:
            continue
        reset()
        if name not in ("Workstation", "Terrace", "Annex"):
            platform(name)
        builder()
        meshes()
        if args.preview_dir:
            preview(name, args.preview_dir)
        write_usdz(name, args.out)


if __name__ == "__main__":
    main()

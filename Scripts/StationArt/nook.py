"""Garden sewing room. Blush cotton and cream joinery over pale mint."""

from math import cos, pi, sin
from random import Random

from mathutils import Matrix

import room as r


OAK = "b96a42"
HONEY = "e49d62"
DARK = "63352e"
IVORY = "fff0cf"
MINT = "85c1ad"
SAGE = "427e75"
INK = "243240"
CORAL = "d8514b"


def floor():
    r.group("NookFloor", bev=0)
    rng = Random(442)
    for row in range(14):
        y = (row - 6.5) * 3.8 / 14
        x = -2.9
        while x < 2.899:
            size = 0.56 + (row * 0.45) % 1.12 if x == -2.9 else rng.choice([1.18, 1.32, 1.65])
            w = min(2.90 - x, size)
            color = rng.choice(["c48550", "d59862", "ce8c5a", "dea365", "ce9257"])
            r.B(x + w / 2, y, -0.02, w - 0.004, 3.8 / 14 - 0.005, 0.04, color)
            if w > 0.47:
                for j in range(2):
                    r.B(x + rng.uniform(0.18, w - 0.18), y + rng.uniform(-0.102, 0.102),
                        0.00015, rng.uniform(0.082, 0.35), 0.008, 0.0004, "bd7e4f")
            x += w


def _garden():
    """Shallow pixel scenery, with blossoms on the near side of a picket fence."""
    r.group("NookSky", bev=0)
    rng = Random(248)
    for i, c in enumerate(["fff2b0", "fff0c2", "ffebc1", "f9ecc9", "e5f1da", "c0efea",
                            "9ee6e8", "96dfe7", "87d6e5", "72cce1", "69bdd9", "5ab4d6"]):
        r.B(-0.25, 1.995, 1.498 + i * 0.105, 3.48, 0.022, 0.105, c + ":1.04")
    for x, z, s in [(-0.79, 2.19, 1), (0.25, 2.33, 0.54), (0.51, 2.05, 0.42)]:
        for i, w in enumerate([1.02, 0.69, 0.43, 0.22]):
            r.B(x - i * 0.054 * s, 1.976, z + i * 0.05 * s, w * s, 0.012, 0.05 * s, "fff4d6:1.04")
    for j in range(48):
        x = (j - 23.5) * 0.0725 - 0.25
        for layer, c in enumerate(["91bd98:0.83", "639d72:0.69", "91bc58:0.76"]):
            h = 0.96 - layer * 0.17 + 0.034 * round(4 * cos(j * 0.22 + layer * 2.6) + rng.random())
            r.B(x, 1.961 - 0.013 * layer, 0.855 + h / 2, 0.0726, 0.011, h, c)
    for j in range(21):
        x = (j - 10) * 0.165 - 0.25
        r.B(x, 1.921, 1.26, 0.094, 0.012, 0.651, "ffe9ae:0.93")
        r.B(x, 1.921, 1.605, 0.054, 0.012, 0.043, "fff1be:0.98")
    for z in [1.207, 1.44]:
        r.B(-0.25, 1.911, z, 3.47, 0.008, 0.048, "edbc85:0.9")
    # Sprays of hollyhocks and daisies. A little clear sky above the centre.
    for j in range(27):
        x = -1.86 + j * 0.124
        z = rng.uniform(1.13, 1.49) + 0.41 * (abs(x + 0.25) / 1.61) ** 2
        r.B(x, 1.898, 0.86 + (z - 0.86) / 2, 0.022, 0.01, z - 0.86, "397948:0.68")
        for sign in (-1, 1):
            r.B(x + sign * 0.036, 1.889, z - 0.128 + sign * 0.04, 0.085, 0.006, 0.039,
                "469552:0.8" if sign == 1 else "86b940:0.83")
        col = rng.choice(["ff6381:1.03", "f383ae:0.94", "ffbb35:1.04", "fff5c3:1.16"])
        for dx, dz in ((0, 0.045), (0, -0.045), (-0.045, 0), (0.045, 0)):
            r.B(x + dx, 1.879, z + dz, 0.055, 0.009, 0.055, col)
        r.B(x, 1.869, z, 0.056, 0.008, 0.056, "ffae32:0.83")
    # A branch reaches in from outside the cutaway on the right.
    for j in range(9):
        x = 1.45 - j * 0.097
        z = 2.398 - 0.038 * abs(4 - j)
        r.B(x, 1.9, z, 0.098, 0.023, 0.092, "78444d:0.64")
        for k in range(5):
            r.B(x + rng.uniform(-0.089, 0.089), 1.838 - k * 0.012, z + rng.uniform(-0.096, 0.278),
                0.129, 0.011, 0.104, rng.choice(["fd7894:0.95", "ffb197:1.13", "ef6e91:0.89", "ffcdbe:1.16"]))


def _architecture():
    r.group("NookMint")
    for x, width in [(-2.409, 0.954), (2.189, 1.514)]:
        r.B(x, 1.864, 1.427, width, 0.202, 2.854, MINT)
    r.B(-0.25, 1.864, 0.436, 3.452, 0.169, 0.872, MINT)
    r.B(-0.25, 1.864, 2.743, 3.455, 0.169, 0.248, MINT)
    r.B(-2.816, -0.004, 1.429, 0.203, 3.852, 2.858, "a1d3b6")
    # A skirt of vertical painted tongue and groove panelling.
    for i in range(33):
        r.B((i - 16) * 0.172, 1.751, 0.388, 0.166, 0.06, 0.717, "5f9e8d" if i % 2 else "66a490")
    for i in range(21):
        r.B(-2.699, (i - 10) * 0.178, 0.388, 0.059, 0.172, 0.717, "6aa896")
    r.group("NookWoodFrame")
    for z, h, d, c in [(0.081, 0.151, 0.251, OAK), (0.733, 0.083, 0.28, IVORY),
                       (2.754, 0.132, 0.316, OAK), (2.858, 0.077, 0.377, HONEY),
                       (2.918, 0.044, 0.4, "f0b575")]:
        r.B(0, 1.773, z, 5.93, d, h, c)
        edge = 1.773 - d / 2
        r.B(-2.759, (edge - 1.9815) / 2, z, d, edge + 1.9815, h, c)
    for x, y in [(-2.728, 1.7), (2.825, 1.764), (-2.733, -1.826)]:
        r.B(x, y, 1.418, 0.198, 0.195, 2.836, OAK)
        r.B(x + 0.036, y - 0.084, 1.408, 0.065, 0.04, 2.729, HONEY)
    for sign in (-1, 1):
        r.bar((sign * 2.842, 1.639, 2.125), (sign * 2.152, 1.639, 2.769), 0.128, 0.159, OAK)
        r.bar((-2.648, sign * 1.859, 2.124), (-2.648, sign * 1.238, 2.781), 0.126, 0.146, HONEY)
    for x in (-1.943, 1.443):
        r.B(x, 1.707, 1.734, 0.139, 0.251, 1.885, IVORY)
    for z in (0.829, 2.626):
        r.B(-0.25, 1.695, z, 3.608, 0.216, 0.092, IVORY)
    r.B(-0.25, 1.585, 0.787, 3.668, 0.429, 0.084, HONEY)
    for x in (-0.927, 0.427):
        r.B(x, 1.719, 1.742, 0.053, 0.085, 1.826, "f9e9c9")
    r.B(-0.25, 1.691, 2.152, 3.317, 0.084, 0.054, "f9e9c9")
    # Short scalloped café curtains, hung above the sill.
    r.group("NookTextileShade")
    for sign in (-1, 1):
        for j in range(5):
            x = -0.25 + sign * (1.755 - 0.09 * j)
            y = 1.529 + (j % 2) * 0.049
            end = 0.962 + 0.035 * (j % 2) + 0.053 * j
            r.B(x, y, (2.687 + end) / 2, 0.091, 0.079, 2.687 - end, "ffe9c3" if j % 2 else "ffe0a2")
            r.B(x, y - 0.042, end + 0.107, 0.091, 0.014, 0.042, "e18853")
    for i in range(18):
        x = -0.25 + (i - 8.5) * 0.197
        r.B(x, 1.446, 2.562, 0.198, 0.087, 0.253, "e19641" if i % 2 else "f5b64e")
        r.B(x, 1.446, 2.422, 0.133, 0.087, 0.042, "dd883f" if i % 2 else "eeab47")


def _cot():
    # A built-in reading bed, with the quilt turning over the front edge.
    wall = r.group("NookWoodCot", (-2.681, 0.079, 0), pi / 2)
    for x in (-1.293, 1.293):
        for y in (-0.284, 0.019):
            r.B(x, y, 0.401, 0.101, 0.097, 0.802, "ecb475")
            r.B(x, y, 0.837, 0.122, 0.133, 0.081, OAK)
        r.B(x, -0.119, 0.506, 0.089, 0.442, 0.401, HONEY)
    r.B(0, -0.119, 0.312, 2.657, 0.46, 0.161, OAK)
    for x in (-1.019, -0.353, 0.353, 1.019):
        r.B(x, -0.165, 0.163, 0.549, 0.31, 0.205, "cb8543")
        r.B(x, -0.325, 0.173, 0.175, 0.029, 0.048, DARK)
    r.group("NookTextileCot", base=wall)
    r.B(0, -0.128, 0.453, 2.533, 0.459, 0.176, "f2d8af")
    r.B(0, -0.134, 0.549, 2.538, 0.449, 0.064, "fff4da")
    swatches = [CORAL, IVORY, "f29878", "427f86", "e8a43c", "a6c2a2"]
    for i in range(9):
        x = (i - 4) * 0.183 - 0.131
        for j in range(3):
            c = swatches[(i * 3 + j * 2 + i // 2) % 6]
            r.B(x, -0.276 + j * 0.136, 0.593, 0.183, 0.136, 0.03, c)
        for j in range(2):
            c = swatches[(i * 3 + j + i // 2) % 6]
            r.B(x, -0.353, 0.527 - j * 0.149, 0.183, 0.025, 0.15, c)
            if (i + j) % 2:
                r.B(x, -0.368, 0.527 - j * 0.149, 0.072, 0.004, 0.072, IVORY, Matrix.Rotation(pi / 4, 3, "Y"))
        r.B(x, -0.349, 0.281, 0.183, 0.035, 0.046, "ba4336")
    for x, y, color, angle, width in [(0.873, -0.054, IVORY, 0.22, 0.61), (0.532, -0.165, "31737a", -0.12, 0.446),
                                      (-0.97, -0.086, "eca235", -0.11, 0.474)]:
        tilt = Matrix.Rotation(angle, 3, "Y")
        r.B(x, y, 0.805, width, 0.206, 0.397, color, tilt)
        r.B(x, y, 0.805, width * 0.87, 0.191, 0.459, color, tilt)
        r.B(x, y - 0.096, 0.805, width * 0.827, 0.061, 0.314, color, tilt)
        if color != IVORY:
            r.B(x, y - 0.131, 0.805, 0.117, 0.012, 0.117, "fff2c6", Matrix.Rotation(pi / 4, 3, "Y"))
    # Framed stitch sampler and a pair of small personal snapshots.
    r.group("NookGallery", base=wall)
    for x, z, w, h, c in [(-0.177, 1.841, 1.019, 1.083, "edbc91"),
                           (0.785, 2.021, 0.553, 0.486, "acddcf"), (0.865, 1.438, 0.443, 0.428, "f9cc77")]:
        r.B(x, -0.026, z, w, 0.088, h, DARK)
        r.B(x, -0.071, z, w - 0.081, 0.022, h - 0.081, IVORY)
        r.B(x, -0.088, z, w - 0.181, 0.014, h - 0.181, c)
    for row, line in enumerate(["..xx..xx..", ".xxxxxxxx.", "xxxxxxxxxx", "xxxxxxxxxx",
                                ".xxxxxxxx.", "..xxxxxx..", "...xxxx...", "....xx...."]):
        for i, pixel in enumerate(line):
            if pixel == "x":
                r.B(-0.177 + (i - 4.5) * 0.067, -0.107, 2.067 - row * 0.071, 0.061, 0.013, 0.064, "c93c48")
    for i in range(9):
        r.B(0.785 + (i - 4) * 0.04, -0.113, 1.935, 0.04, 0.013, 0.067 + 0.031 * abs(i - 3), "478787")
    r.B(0.866, -0.106, 1.433, 0.127, 0.014, 0.127, CORAL, Matrix.Rotation(pi / 4, 3, "Y"))
    r.group("NookGlowLamp", (-2.505, -1.087, 1.68))
    r.B(-0.134, 0, 0.267, 0.156, 0.134, 0.17, OAK)
    r.B(-0.071, 0, 0.267, 0.191, 0.046, 0.046, r.brass)
    r.B(0, 0, 0.187, 0.069, 0.07, 0.166, DARK)
    for i, width in enumerate((0.362, 0.324, 0.286, 0.248, 0.209)):
        r.B(0, 0, -0.103 + i * 0.057, width, width, 0.057, "ffc276:1.55")
    r.B(0, 0, -0.145, 0.354, 0.354, 0.023, "b86331")


def _sewing():
    # Sewing table and drawer fronts.
    r.group("NookWoodDesk", (-0.218, 1.449, 0))
    for sign in (-1, 1):
        for side in (-1, 1):
            r.B(sign * 0.963, side * 0.217, 0.351, 0.091, 0.087, 0.702, "e0b171")
        r.B(sign * 0.963, 0, 0.187, 0.081, 0.433, 0.092, OAK)
        r.B(sign * 0.503, -0.021, 0.576, 0.985, 0.496, 0.202, "edb06f")
        r.B(sign * 0.503, -0.278, 0.576, 0.912, 0.029, 0.14, "c87b48")
        r.B(sign * 0.503, -0.303, 0.576, 0.141, 0.043, 0.031, r.brass)
    r.B(0, 0, 0.719, 2.239, 0.652, 0.084, OAK)
    r.B(0, -0.012, 0.772, 2.256, 0.662, 0.03, HONEY)
    r.group("NookSinger", (-0.677, 1.365, 0.787))
    r.B(0, 0, 0.043, 0.816, 0.374, 0.086, INK)
    r.B(0, 0, 0.093, 0.803, 0.362, 0.023, r.brass)
    r.B(0.213, 0, 0.252, 0.183, 0.257, 0.333, INK)
    r.B(0.182, 0, 0.311, 0.183, 0.226, 0.186, INK)
    r.B(-0.033, 0, 0.446, 0.648, 0.209, 0.153, INK)
    r.B(-0.263, 0, 0.391, 0.189, 0.231, 0.206, INK)
    r.B(-0.256, 0, 0.202, 0.026, 0.033, 0.191, r.brass)
    r.B(-0.115, -0.113, 0.441, 0.364, 0.019, 0.026, r.gold)
    r.B(0.213, -0.142, 0.265, 0.061, 0.03, 0.128, r.brass)
    r.B(0.048, 0, 0.598, 0.092, 0.093, 0.166, CORAL)
    for z in (0.534, 0.676):
        r.B(0.048, 0, z, 0.129, 0.134, 0.022, "f8c484")
    for j in range(14):
        angle, end = 2 * pi * j / 14, 2 * pi * (j + 1) / 14
        point = (0.414, 0.17 * cos(angle), 0.437 + 0.17 * sin(angle))
        r.bar(point, (0.414, 0.17 * cos(end), 0.437 + 0.17 * sin(end)), 0.036, 0.041, DARK)
        if not j % 3:
            r.bar(point, (0.414, 0, 0.437), 0.018, 0.021, r.brass)
    r.B(0.367, 0, 0.437, 0.194, 0.068, 0.068, r.brass)
    r.group("NookTextileWork")
    r.B(-0.919, 1.311, 0.902, 0.471, 0.364, 0.021, "ea6858")
    r.B(-0.919, 1.121, 0.712, 0.471, 0.028, 0.396, "e96557")
    for x in (-1.122, -0.718):
        r.B(x, 1.104, 0.719, 0.024, 0.009, 0.379, "fdd58b")
    for j, c in enumerate(["45838c", "efd17c", CORAL, "fff1c4"]):
        r.B(0.305 + j % 2 * 0.039, 1.431, 0.819 + j * 0.064, 0.458, 0.351, 0.064, c)
    r.group("NookPotMug", (0.68, 1.273, 0.787))
    r.B(0, 0, 0.102, 0.182, 0.169, 0.204, "578392")
    r.B(0, 0, 0.204, 0.152, 0.146, 0.004, "5e3827")
    r.B(0, 0, 0.081, 0.186, 0.174, 0.036, IVORY)
    for z in (0.048, 0.169):
        r.B(0.133, 0, z, 0.091, 0.039, 0.031, "578392")
    r.B(0.173, 0, 0.104, 0.031, 0.038, 0.136, "578392")


def _plant(name, origin, scale, pot):
    x, y, z = origin
    r.group("NookPot" + name, (x, y, z))
    for j in range(4):
        width = (0.201 + 0.034 * j) * scale
        r.B(0, 0, (0.036 + j * 0.071) * scale, width, width, 0.072 * scale, pot)
    r.B(0, 0, 0.286 * scale, 0.268 * scale, 0.268 * scale, 0.011 * scale, DARK)
    r.group("NookLeaf" + name, (x, y, z))
    r.B(0, 0, 0.376 * scale, 0.115 * scale, 0.115 * scale, 0.192 * scale, "266152")
    for i in range(10):
        angle = 2.4 * i
        for j in range(4):
            t = (j + 1) / 4
            reach = (0.222 - 0.061 * (i % 3)) * t * scale
            height = (0.301 + (0.51 + 0.085 * (i % 3)) * t - 0.342 * t * t) * scale
            r.B(cos(angle) * reach, sin(angle) * reach, height, 0.084 * scale, 0.087 * scale,
                0.128 * scale, ("266152", "398258", "579f58", "8bb44b")[j])


def _shelves():
    rng = Random(541)
    r.group("NookWoodShelf", (2.151, 1.536, 0))
    r.B(0, 0.163, 1.114, 1.164, 0.058, 2.228, "864229")
    for x in (-0.565, 0.565):
        r.B(x, 0, 1.112, 0.074, 0.422, 2.216, HONEY)
    for z in [0.087, 0.647, 1.222, 1.716, 2.206]:
        r.B(0, -0.024, z, 1.226, 0.474, 0.068, OAK)
        r.B(0, -0.254, z, 1.224, 0.056, 0.034, "f9be70")
    for x in (-0.267, 0.267):
        r.B(x, -0.038, 0.364, 0.496, 0.381, 0.454, "5b9084")
        r.B(x, -0.233, 0.365, 0.449, 0.018, 0.404, "76bba0")
        r.B(x, -0.259, 0.475, 0.062, 0.054, 0.061, r.gold)
    r.group("NookShelfItems", (2.151, 1.536, 0))
    for i in range(9):
        x = (i - 4) * 0.113
        h = rng.uniform(0.314, 0.479)
        r.B(x, -0.039, 0.681 + h / 2, 0.108, 0.339, h, rng.choice(r.bookcols))
        r.B(x, -0.215, 0.81, 0.11, 0.017, 0.046, IVORY)
    for z in [1.316, 1.421]:
        r.B(0.191, -0.049, z, 0.553, 0.322, 0.094, IVORY if z > 1.4 else "ed965c")
    for i, c in enumerate(["dc553e", "efc459", "eee0ad", "5a9c8b", "41778b"]):
        r.B((i - 2) * 0.18, -0.058, 1.923, 0.148, 0.149, 0.292, c)
        for z in (1.768, 2.079):
            r.B((i - 2) * 0.18, -0.058, z, 0.172, 0.173, 0.028, "f4c18c")
    _plant("Shelf", (2.492, 1.452, 2.24), 0.684, "e3cca3")
    _plant("Books", (1.864, 1.453, 1.256), 0.518, "ec9653")
    _plant("Floor", (-1.985, 1.389, 0), 1.218, "b95d38")


def nook():
    _garden()
    _architecture()
    _cot()
    _sewing()
    _shelves()

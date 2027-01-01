"""The selenographer's attic. An enchanted manuscript maps the moonlit keep."""

from math import atan2, cos, hypot, pi, sin, sqrt
from random import Random

from mathutils import Matrix, Vector

import room as r

B = r.B
INK, JADE, WINE, CEDAR, OAK = "241732", "16535a", "722544", "5a2836", "944139"
BRONZE, GILT, IVORY = "bf723e", "efb25e", "ffdeb3"


def floor():
    """Indigo flagstones and a flush, inlaid eight-pointed compass rose."""
    r.group("ConservatoryTile", bev=0)
    B(0, 0, -0.024, 5.79, 3.8, 0.045, "201930")
    for j in range(8):
        for i in range(12):
            x, y = (i - 5.5) * 5.8 / 12, (j - 3.5) * 3.8 / 8
            color = ("484468", "3f3959") if j in (0, 7) or i in (0, 11) else ("615477", "564865")
            B(x, y, -0.012, 5.8 / 12 - 0.007, 3.8 / 8 - 0.007, 0.024, color[(i + j) % 2])

    def inlay(a, b, w, c):
        dx, dy = b[0] - a[0], b[1] - a[1]
        B((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 0, hypot(dx, dy), w, 0.00055, c,
          Matrix.Rotation(atan2(dy, dx), 3, "Z"))

    def at(a, radius):
        return 0.11 + radius * cos(a), -0.274 + radius * sin(a)

    for i in range(48):
        a, t = i * pi / 24, (i + 1) * pi / 24
        inlay(at(a, 1.341), at(t, 1.341), 0.028, "d99a58")
        inlay(at(a, 1.206), at(t, 1.206), 0.016, "e3af67")
        if i % 3 == 0:
            B(*at(a, 1.273), 0, 0.06, 0.06, 0.00068, "ffde91", Matrix.Rotation(pi / 4 + a, 3, "Z"))
        if i % 6 == 0:
            for s in (-1, 1):
                inlay(at(a, 1.14), at(a + s * pi / 8, 0.41), 0.023, "d99854")
            inlay(at(a, 0.47), at(a, 0.882), 0.024, "77c7c1")
    for s in (-1, 1):
        for j in range(8):
            x = 0.108 + s * (1.63 + j * 0.135)
            B(x, -0.274, 0, 0.084, 0.084, 0.00067, "d5975e", Matrix.Rotation(pi / 4, 3, "Z"))


def _night():
    r.group("TowerSky", bev=0)
    rng = Random(53)
    for i, c in enumerate(("f49393", "f47d8b", "ea668a", "ce4f95", "a24497", "79378f", "5d327e",
                           "42256d", "341f5b", "2e1c59", "231a50", "1b1744", "15113e", "16123f")):
        B(0, 1.983, 0.779 + i * 0.152, 5.763, 0.032, 0.152, c + ":1.04")
    for i in range(123):
        x, z = rng.uniform(-2.611, 2.611), rng.uniform(1.405, 2.731)
        s = rng.choice((0.012, 0.016, 0.022, 0.029))
        B(x, 1.958, z, s, 0.01, s, "deebff:1.55")
        if i % 10 == 0:
            B(x, 1.949, z, 0.014, 0.011, 0.108, "ffdf95:1.47")
            B(x, 1.938, z, 0.077, 0.012, 0.014, "ffdf95:1.47")
    # Pixel crescent: carve a second, displaced disk out of the lit one.
    for j in range(-14, 15):
        p = 0.027
        outer = round(sqrt(14.45 ** 2 - j * j))
        cut = sqrt(max(0, 13.42 ** 2 - (j - 4.2) ** 2))
        left, right = -outer, min(outer, round(7 - cut)) if cut else outer
        if right > left:
            B(0.06 + p * (left + right) / 2, 1.93, 2.14 + j * p, (right - left) * p, 0.012, p,
              "ffce81:1.77" if j < -7 else "fff4cc:2.06")
    for x, z, w in [(-0.56, 1.91, 0.756), (0.63, 1.7, 0.841), (1.484, 2.031, 0.412), (-1.84, 1.853, 0.801)]:
        for i in range(3):
            B(x + i * 0.032, 1.913, z + i * 0.042, w * (1 - 0.34 * i), 0.011, 0.042, "c379cf:1.04")
    for layer, ridge in enumerate(((17, 15, 11, 12, 14, 11, 15, 17, 13, 14, 15, 20, 19, 17, 15),
                                   (16, 11, 9, 6, 8, 10, 8, 7, 6, 8, 9, 12, 17, 15, 7))):
        for i in range(112):
            k, t = divmod(i, 8)
            h = round(ridge[k] + t * (ridge[k + 1] - ridge[k]) / 8 + rng.uniform(-0.74, 0.74)) * 0.046
            B((i - 55.5) * 0.051, 1.892 - layer * 0.027, 0.707 + h / 2, 0.051, 0.016, h,
              "60317d:0.91" if not layer else "282254:0.85")
    # A distant citadel, with staggered turrets and a bridge of tiny lamps.
    for x, top, width in [(1.26, 1.53, 0.16), (1.5, 1.762, 0.183), (1.75, 1.928, 0.241),
                          (1.933, 1.653, 0.165), (2.12, 1.811, 0.148)]:
        B(x, 1.842, (top + 0.82) / 2, width, 0.019, top - 0.82, "251949:0.79")
        for j in range(7):
            B(x, 1.841, top + j * 0.045, width * (1.286 - 0.184 * j), 0.015, 0.045, "301b54:0.93")
        for j in range(3):
            B(x + 0.019, 1.823, top - 0.076 - j * 0.111, 0.032, 0.013, 0.061, "ffd073:1.93")
    for i in range(23):
        B(0.347 + i * 0.081, 1.812, 1.056 + i * 0.011, 0.03, 0.012, 0.024, "ffb457:1.44")


def _stonework():
    """A trio of corbelled arches is cut into the rear wall."""
    r.group("TowerCeramicStone")
    B(0, 1.765, 0.428, 5.81, 0.363, 0.856, "493253")
    B(0, 1.796, 2.844, 5.895, 0.379, 0.188, "493253")
    for x, w in [(-2.773, 0.306), (-0.864, 0.182), (0.864, 0.182), (2.773, 0.306)]:
        B(x, 1.793, 1.79, w, 0.407, 1.96, "342943")
        for j in range(8):
            B(x, 1.726, 0.955 + j * 0.24, w + 0.026, 0.35, 0.226, "674463" if j % 3 else "76506e")
        for z in (0.902, 2.159):
            B(x, 1.683, z, w + 0.069, 0.375, 0.056, "c27c60")
    for x, half in [(-1.792, 0.839), (0, 0.786), (1.792, 0.839)]:
        for side in (-1, 1):
            for i, fraction in enumerate((0.07, 0.108, 0.19, 0.305, 0.444, 0.606, 0.784)):
                w = half * fraction
                z = 2.216 + i * 0.082
                B(x + side * (half - w / 2), 1.694, z, w, 0.261, 0.082, "543453")
                B(x + side * (half - w + 0.023), 1.544, z, 0.049, 0.058, 0.084, "edab6f")
    B(-2.835, -0.133, 1.446, 0.186, 3.598, 2.892, "392842")
    for j in range(11):
        for i in range(6):
            B(-2.748, -1.608 + 0.59 * i, 0.129 + j * 0.249, 0.075, 0.574, 0.236,
              ("493254", "56375b", "523257")[(j + i) % 3])
    r.group("TowerWoodVault")
    for z, h, color in [(0.873, 0.099, OAK), (2.796, 0.131, CEDAR), (2.91, 0.06, OAK)]:
        B(0, 1.789, z, 5.916, 0.467, h, color)
    for side in (-1, 1):
        B(2.799 * side, 1.515, 1.736, 0.174, 0.147, 1.875, CEDAR)
    for z, h, color in [(0.105, 0.201, CEDAR), (2.813, 0.134, CEDAR), (2.91, 0.06, OAK)]:
        B(-2.747, -0.178, z, 0.399, 3.493, h, color)
    for y in (-1.818, 1.319):
        B(-2.633, y, 1.419, 0.207, 0.186, 2.83, CEDAR)
        B(-2.516, y, 1.433, 0.032, 0.093, 2.751, OAK)
        for z in (0.232, 0.973, 2.599):
            B(-2.627, y, z, 0.255, 0.237, 0.065, r.brass)
    r.group("TowerFabricVelvet")
    for s in (-1, 1):
        for j in range(6):
            h = 1.83 - 0.108 * j
            B(s * (2.747 - j * 0.066), 1.397 + 0.037 * cos(2 * j), 2.731 - h / 2,
              0.093, 0.106, h, ("701644", "a42552", "bc3955")[j % 3])
            B(s * (2.747 - j * 0.066), 1.333 + 0.037 * cos(2 * j), 2.78 - h, 0.083, 0.036, 0.053, GILT)


def _apothecary():
    r.group("TowerWoodCabinet")
    B(0, 1.484, 0.402, 5.414, 0.569, 0.802, "3d1c2c")
    B(-2.586, -0.216, 0.396, 0.433, 2.92, 0.789, CEDAR)
    for z, h, color in [(0.081, 0.115, CEDAR), (0.798, 0.078, OAK), (0.843, 0.024, BRONZE),
                        (0.87, 0.041, "b95d42")]:
        B(0, 1.408, z, 5.553, 0.615, h, color)
        B(-2.594, -0.321, z, 0.53, 2.838, h, color)
    for j in range(3):
        z = 0.236 + j * 0.208
        for i in range(12):
            x = (i - 5.5) * 0.441
            B(x, 1.192, z, 0.426, 0.096, 0.193, CEDAR if (i + j) % 4 else "703138")
            B(x, 1.137, z, 0.371, 0.022, 0.15, OAK)
            B(x, 1.112, z, 0.096, 0.036, 0.046, r.gold)
        for i in range(6):
            y = -1.444 + i * 0.462
            B(-2.362, y, z, 0.04, 0.429, 0.194, OAK)
            B(-2.332, y, z, 0.024, 0.103, 0.044, r.gold)
    r.group("TowerPaperTomes")
    for x, count in [(-2.189, 4), (0.769, 2), (-0.674, 3)]:
        for i in range(count):
            z, xc = 0.943 + 0.106 * i, x + 0.025 * (-1) ** i
            c = [WINE, "314267", JADE, "992f47"][i]
            B(xc, 1.315, z, 0.412, 0.281, 0.094, c)
            B(xc, 1.302, z, 0.416, 0.268, 0.058, "e3af71")
            for s in (-1, 1):
                B(xc + s * 0.145, 1.168, z, 0.027, 0.023, 0.097, r.gold)

    bottles = [
        (-0.815, 1.33, 1.208, 0.64, "7dfabe"), (-0.202, 1.329, 0.891, 0.89, "4899fd"),
        (0.141, 1.315, 0.891, 1.19, "3de8d1"), (0.425, 1.278, 0.891, 0.56, "fea645"),
        (1.263, 1.346, 0.891, 0.775, "f8b656"), (1.736, 1.338, 0.891, 1.333, "fb3477"),
        (2.133, 1.3, 0.891, 0.666, "c690ff"), (-2.504, 0.429, 0.891, 0.864, "fb3477"),
        (-2.504, 0.788, 0.891, 1.096, "21d3c8"),
    ]
    r.group("TowerGlassPhials")
    for x, y, z, s, _ in bottles:
        for h, w, d, c in [(0.018, 0.218, 0.036, JADE), (0.251, 0.221, 0.047, "53869c"),
                           (0.288, 0.149, 0.034, "84b8c2"), (0.348, 0.095, 0.094, "378296"),
                           (0.413, 0.141, 0.039, r.gold), (0.458, 0.086, 0.052, "bd6a40")]:
            B(x, y, z + h * s, w * s, w * s, d * s, c)
        B(x - 0.072 * s, y - 0.14 * s, z + 0.173 * s, 0.033 * s, 0.014, 0.083 * s, "fff6da")
    r.group("TowerGlowElixirs")
    for x, y, z, s, color in bottles:
        B(x, y, z + 0.126 * s, 0.264 * s, 0.264 * s, 0.188 * s, color + ":1.43")
        B(x, y, z + 0.217 * s, 0.268 * s, 0.268 * s, 0.025 * s, color + ":3.91")

    candles = [(-2.453, -1.185, 0.266), (-2.508, -1.394, 0.394), (-2.537, -0.963, 0.105),
               (-2.514, -0.564, 0.215), (0.878, 1.325, 0.401), (2.361, 1.25, 0.239)]
    r.group("TowerCeramicWax")
    for x, y, h in candles:
        z = 1.103 if x == 0.878 else 0.891
        B(x, y, z + 0.024, 0.183, 0.183, 0.047, r.brass)
        B(x, y, z + h / 2 + 0.045, 0.119, 0.119, h, IVORY)
        B(x + 0.037, y - 0.057, z + h, 0.039, 0.027, 0.102, "ffca91")
        B(x, y, z + h + 0.063, 0.02, 0.02, 0.038, INK)
    r.group("TowerGlowWicks")
    for x, y, h in candles:
        z = (1.103 if x == 0.878 else 0.891) + h
        B(x, y, z + 0.104, 0.068, 0.068, 0.082, "ff8533:4")
        B(x + 0.009, y, z + 0.168, 0.039, 0.039, 0.061, "ffe894:5")


def _astrolabe():
    """A gilded moon dial, anchored between bundles of drying herbs."""
    r.group("TowerMetalDial", (-2.643, -0.258, 1.857), pi / 2)
    for i in range(-12, 13):
        w = sqrt(12.5 ** 2 - i * i) * 0.117
        B(0, 0.019, i * 0.058, w, 0.128, 0.058, "172943" if abs(i) < 10 else "214658")
    for radius, thickness, c in [(0.735, 0.046, BRONZE), (0.625, 0.035, GILT), (0.366, 0.021, r.brass)]:
        for j in range(32):
            a, b = j * pi / 16, (j + 1) * pi / 16
            r.bar((radius * cos(a), -0.065, radius * sin(a)),
                  (radius * cos(b), -0.065, radius * sin(b)), thickness, thickness, c)
    for j in range(16):
        a = j * pi / 8
        B(0.555 * cos(a), -0.082, 0.555 * sin(a), 0.075, 0.05, 0.041, GILT,
          Matrix.Rotation(-a, 3, "Y"))
        if j % 2 == 0:
            for s in (-1, 1):
                b = a + s * pi / 8
                radius = 0.533 if j % 4 == 0 else 0.388
                r.bar((radius * cos(a), -0.115, radius * sin(a)), (0.153 * cos(b), -0.115, 0.153 * sin(b)),
                      0.037, 0.044, r.gold)
    for x, z, c in [(-0.49, 0.387, "e76f51"), (0.237, -0.27, "74d8c0"), (0, 0, "4ddec4")]:
        s = 0.21 if not x else 0.118
        B(x, -0.15, z, s, 0.054, s, GILT, Matrix.Rotation(pi / 4, 3, "Y"))
        B(x, -0.184, z, s * 0.74, 0.055, s * 0.74, c + ":1.47", Matrix.Rotation(pi / 4, 3, "Y"))

    r.group("TowerPlantHerbs")
    for i, y in enumerate([-1.432, -1.103, 0.666, 1.043]):
        z = 2.423 - (i % 3) * 0.112
        B(-2.579, y, (z + 2.832) / 2, 0.023, 0.024, 2.832 - z, BRONZE)
        B(-2.579, y, z, 0.063, 0.124, 0.065, r.brass)
        for j in range(-2, 3):
            yy = y + j * 0.057
            zz = z - 0.366 + abs(j) * 0.061
            r.bar((-2.567, y, z), (-2.56, yy, zz), 0.077, 0.056, ("438263", "5f9471", "95b462")[j % 3])
            B(-2.566, yy, zz, 0.085, 0.064, 0.12, "ae78d2" if i % 2 else "cd5e85")


def _grimoire():
    r.group("TowerBook", (-1.57, 1.34, 1.71))
    for sign in (-1, 1):
        rotation = Matrix.Rotation(-0.31, 3, "X") @ Matrix.Rotation(-sign * 0.175, 3, "Z")

        def page(x, y, z, w, d, h, c):
            p = rotation @ Vector((x * sign, y, z))
            B(*p, w, d, h, c, rotation)

        page(0.231, 0.038, 0, 0.462, 0.043, 0.594, WINE)
        page(0.213, -0.003, 0, 0.419, 0.053, 0.544, "e9ad6b")
        page(0.213, -0.034, 0, 0.417, 0.013, 0.531, "fff3bf")
        for t in (-1, 1):
            page(0.443, 0, t * 0.263, 0.061, 0.049, 0.068, r.gold)
        if sign == -1:
            for j in range(7):
                w = 0.286 if j % 3 else 0.221
                page(0.36 - w / 2, -0.045, 0.121 - j * 0.052, w, 0.011, 0.022, CEDAR)
            page(0.213, -0.045, 0.194, 0.239, 0.012, 0.042, WINE)
            page(0.074, -0.033, -0.314, 0.051, 0.016, 0.129, "c42b49")
        else:
            for j in range(-4, 5):
                page(0.216, -0.046, j * 0.032, 0.031 + (4 - abs(j)) * 0.049, 0.012, 0.032, JADE)
            page(0.216, -0.055, 0, 0.041, 0.016, 0.149, "6cffff:2.55")
            for t in (-1, 1):
                page(0.215, -0.045, t * 0.193, 0.22, 0.013, 0.022, WINE)
    r.group("TowerMotes", (-1.57, 1.235, 1.71), bev=0)
    rng = Random(21)
    for j in range(38):
        x, z = rng.uniform(-0.634, 0.637), rng.uniform(-0.532, 0.523)
        if abs(z) < 0.348 and abs(x) < 0.497:
            x += (0.497 - abs(x)) * (-1 if x < 0 else 1)
        s = rng.uniform(0.013, 0.044)
        B(x, rng.uniform(-0.089, 0.054), z, s, s, s, "56ffd8:3.74" if j % 3 else "ffd564:2.92")


def tower():
    _night()
    _stonework()
    _apothecary()
    _astrolabe()
    _grimoire()

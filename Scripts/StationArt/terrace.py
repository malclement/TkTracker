"""A sun deck for the east edge of the workshop. Distances in Blender metres."""

from math import atan2, cos, hypot, pi, sin
from random import Random

from mathutils import Matrix

import room as r


CEDAR, OAK, HONEY = "783e31", "ad6040", "db9353"
CREAM, SEA, TEAL, INK = "fff0c8", "388e8b", "205956", "203240"
GREEN = ["286543", "43834a", "76a737", "a6bd43"]


def _deck():
    # Continue the cutaway base and brass edging. Keep the centre threshold flush.
    r.group("TerraceWoodBase")
    for x1, z, depth, h, color in [(5.05, -0.17, 3.8, 0.26, "202a41"),
                                  (5.065, -0.235, 3.83, 0.038, r.brass),
                                  (5.085, -0.068, 3.87, 0.08, "58322e")]:
        r.B((2.93 + x1) / 2, 0, z, x1 - 2.93, depth, h, color)
    for y in (-1.9, 1.9):
        r.B(4.015, y, -0.006, 2.15, 0.065, 0.044, r.brass)
    r.B(5.05, 0, -0.006, 0.065, 3.8, 0.044, r.brass)

    rng = Random(107)
    r.group("TerraceFloor", bev=0)
    for j in range(19):
        y = (j - 9) * 0.2
        r.B(3.991, y, -0.021, 2.117, 0.194, 0.042, rng.choice(["c37b4c", "be7042", "d79255", "d08551"]))
        for x in (3.01, 4.97):
            r.B(x, y, 0.0005, 0.023, 0.021, 0.002, "73412f")
        for _ in range(2):
            r.B(rng.uniform(3.31, 4.62), y + rng.uniform(-0.082, 0.082), 0.0003,
                rng.uniform(0.13, 0.59), 0.012, 0.001, "b56a42")


def _pergola():
    r.group("TerraceWoodLattice")
    for x in (3.075, 4.945):
        r.B(x, 1.817, 1.42, 0.147, 0.147, 2.84, CEDAR)
        r.B(x, 1.817, 0.121, 0.179, 0.179, 0.242, TEAL)
        r.B(x, 1.817, 0.25, 0.182, 0.182, 0.044, r.brass)
        r.B(x, 1.664, 2.776, 0.096, 0.625, 0.112, OAK)
    for z, h, c in [(0.92, 0.102, CEDAR), (2.758, 0.16, CEDAR), (2.876, 0.082, HONEY)]:
        r.B(4.01, 1.816, z, 2.126, 0.162, h, c)
    # Thin crossed battens leave the spaces between the diamonds open to the sky.
    for sign in (-1, 1):
        for j in range(-4, 5):
            x0, x1 = max(-0.89, -0.89 - j * 0.36), min(0.89, 0.89 - j * 0.36)
            def point(x):
                return 4.01 + sign * x, 1.823 + sign * 0.017, 1.835 + x + j * 0.36
            r.bar(point(x0), point(x1), 0.044, 0.031, OAK if sign > 0 else "975136")
    r.B(4.60, 1.64, 2.824, 0.087, 0.60, 0.094, OAK)

    r.group("TerraceGlowString")
    def knot(i):
        return 3.073 + 1.87 * i / 12, 1.622, 2.769 - 0.258 * sin(i * pi / 6) ** 2

    for j in range(12):
        r.bar(knot(j), knot(j + 1), 0.017, 0.017, INK)
        if j:
            x, y, z = knot(j)
            r.B(x, y, z - 0.038, 0.039, 0.04, 0.087, INK)
            r.B(x, y, z - 0.107, 0.064, 0.063, 0.072, "ffde82:2.85")

    # The pendant and trailing leaves have separate pivots at their hanging points.
    r.group("TerraceGlowLamp", (4.60, 1.40, 2.79))
    r.B(0, 0, -0.214, 0.023, 0.023, 0.438, INK)
    r.B(0, 0, -0.456, 0.12, 0.12, 0.12, r.brass)
    for j, width in enumerate([0.19, 0.281, 0.362, 0.434]):
        r.B(0, 0, -0.525 - j * 0.039, width, width, 0.043, [TEAL, SEA, TEAL, r.brass][j])
    r.B(0, 0, -0.725, 0.173, 0.173, 0.168, "ffcb6b:2.7")
    r.B(0, 0, -0.82, 0.111, 0.111, 0.033, "ffe697:2.3")


def _terracotta(x, y, base, size):
    for z, width, h, color in [(0.065, 0.88, 0.13, "8e3727"), (0.32, 0.97, 0.39, "bd5030"),
                              (0.63, 1.08, 0.24, "d96538"), (0.81, 1.2, 0.16, "f29556"),
                              (0.89, 1.01, 0.045, "4c3426")]:
        r.B(x, y, base + z * size, width * size, width * size, h * size, color)


def _bench():
    r.group("TerraceWoodBench")
    for x in (3.22, 4.80):
        for y in (1.147, 1.626):
            r.B(x, y, 0.448, 0.102, 0.102, 0.896, TEAL)
    r.B(4.01, 1.39, 0.747, 1.69, 0.545, 0.265, "1b4848")
    for x in (3.62, 4.40):
        r.B(x, 1.106, 0.749, 0.743, 0.046, 0.203, SEA)
        r.B(x, 1.058, 0.746, 0.167, 0.065, 0.041, r.brass)
    for j in range(4):
        r.B(4.01, 1.211 + j * 0.116, 0.168, 1.64, 0.103, 0.052, OAK)
    for j in range(3):
        r.B(4.01, 1.146 + 0.216 * j, 0.929, 1.876, 0.21, 0.10, [HONEY, "d58651", HONEY][j])
    r.B(4.01, 1.693, 1.807, 1.786, 0.074, 0.097, CEDAR)
    for i in range(3):
        r.B(4.173, 1.31, 0.232 + 0.102 * i, 0.766, 0.321, 0.084, OAK)
    for x in (3.84, 4.50):
        r.B(x, 1.138, 0.33, 0.064, 0.047, 0.313, HONEY)
    r.group("TerraceCeramicPots")
    for i, size in enumerate((0.234, 0.179, 0.118)):
        _terracotta(3.396 + i * 0.26, 1.274, 0.194, size)
    _terracotta(3.326, 1.354, 0.979, 0.268)

    # Garden fork, trowel and copper watering can.
    r.group("TerraceMetalTools")
    for x in (3.811, 4.082):
        r.B(x, 1.618, 1.823, 0.058, 0.137, 0.05, r.brass)
        r.B(x, 1.56, 1.733, 0.067, 0.067, 0.274, HONEY)
        r.B(x, 1.56, 1.559, 0.038, 0.043, 0.11, INK)
        r.B(x, 1.56, 1.503, 0.135, 0.048, 0.052, "8da9ac")
    for x in (3.757, 3.811, 3.865):
        r.B(x, 1.56, 1.417, 0.023, 0.033, 0.133, "8da9ac")
    for j, width in enumerate([0.149, 0.109, 0.052]):
        r.B(4.082, 1.56, 1.443 - j * 0.046, width, 0.047, 0.053, "baced2")
    r.B(4.558, 1.30, 1.128, 0.345, 0.271, 0.297, "347e86")
    for z in (1.011, 1.27):
        r.B(4.558, 1.30, z, 0.372, 0.292, 0.041, "68b6a5")
    r.B(4.558, 1.30, 1.293, 0.269, 0.192, 0.015, INK)
    for x in (4.422, 4.694):
        r.B(x, 1.30, 1.373, 0.034, 0.047, 0.21, r.brass)
    r.B(4.558, 1.30, 1.46, 0.292, 0.051, 0.05, r.brass)
    r.bar((4.404, 1.30, 1.08), (4.159, 1.30, 1.33), 0.062, 0.064, "37858e")
    r.bar((4.168, 1.30, 1.321), (4.11, 1.30, 1.379), 0.112, 0.124, r.brass)


def _sling():
    frame = r.group("TerraceWoodChair", (3.69, -0.322, 0), -0.217)
    for side in (-1, 1):
        x = side * 0.43
        r.bar((x, -0.644, 0.021), (x, 0.677, 1.448), 0.077, 0.065, HONEY)
        r.bar((x * 1.148, 0.527, 0.022), (x * 1.148, -0.547, 0.552), 0.066, 0.068, OAK)
        r.bar((x, 0.495, 0.052), (x, 0.152, 0.907), 0.061, 0.064, OAK)
        r.B(side * 0.516, -0.282, 0.417, 0.038, 0.061, 0.061, r.brass)
    for y, z, w in [(0.64, 1.417, 0.90), (-0.53, 0.55, 1.016), (0.511, 0.041, 1.034)]:
        r.B(0, y, z, w, 0.072, 0.069, HONEY)
    r.group("TerraceFabricChair", base=frame)
    for a, b, c, d in [(-0.54, 0.585, -0.021, 0.42), (-0.021, 0.42, 0.636, 1.456)]:
        tilt = Matrix.Rotation(atan2(d - b, c - a), 3, "X")
        for i in range(9):
            r.B((i - 4) * 0.088, (a + c) / 2, (b + d) / 2, 0.088, hypot(c - a, d - b) + 0.009,
                0.028, "167e9e" if i % 2 == 0 else CREAM, tilt)
    # A piped, rolled head cushion.
    r.B(0, 0.454, 1.304, 0.706, 0.161, 0.194, "de5b41", Matrix.Rotation(-0.56, 3, "X"))
    for x in (-0.28, 0.28):
        r.B(x, 0.454, 1.304, 0.031, 0.171, 0.201, "ffbd64", Matrix.Rotation(-0.56, 3, "X"))

    r.group("TerraceWoodTable", (4.622, -0.434, 0), 0.113)
    for x in (-0.202, 0.202):
        for y in (-0.163, 0.163):
            r.B(x, y, 0.261, 0.051, 0.051, 0.522, TEAL)
    r.B(0, 0, 0.518, 0.574, 0.477, 0.074, SEA)
    r.B(0, 0, 0.56, 0.568, 0.471, 0.026, "89cdc2")
    for z, color, h in [(0.58, "b64939", 0.014), (0.608, CREAM, 0.043), (0.637, "e86140", 0.016)]:
        r.B(-0.102, -0.019, z, 0.212, 0.29, h, color, Matrix.Rotation(-0.19, 3, "Z"))
    r.group("TerraceGlassLemonade", (4.76, -0.407, 0.573))
    r.B(0, 0, 0.111, 0.11, 0.11, 0.212, "ffad19")
    for z in (0.014, 0.213):
        r.B(0, 0, z, 0.131, 0.131, 0.032, "efefcf")
    r.bar((0, 0, 0.19), (0.035, 0.021, 0.343), 0.016, 0.017, "e8543d")
    r.B(-0.044, -0.05, 0.228, 0.091, 0.028, 0.091, "ffce33")
    r.B(-0.044, -0.064, 0.228, 0.065, 0.011, 0.065, "fff793")


def _flower(x, y, z, size, petals, eye):
    for j in range(8):
        a = j * pi / 4
        r.B(x + size * cos(a), y - 0.011 * (j % 2), z + size * sin(a), size, 0.049, size, petals[j % 2])
    r.B(x, y - 0.046, z, 1.32 * size, 0.059, 1.32 * size, eye)


def _garden():
    r.group("TerraceCeramicTubs")
    _terracotta(4.62, -1.42, 0, 0.40)
    _terracotta(4.661, 0.584, 0, 0.379)
    r.group("TerracePlantSun", (4.62, -1.42, 0.355))
    for x, y, z, size in [(-0.19, -0.027, 0.436, 0.085), (0.029, 0.107, 0.724, 0.111),
                          (0.194, -0.097, 0.526, 0.094)]:
        r.bar((x * 0.32, y, 0), (x, y, z), 0.039, 0.042, "417942")
        for k in range(3):
            s = (-1) ** k
            h = z * (0.21 + k * 0.202)
            r.bar((x * (0.32 + 0.68 * h / z), y, h), (x + s * 0.137, y + 0.028 * s, h + 0.094),
                  0.074, 0.105, GREEN[k])
        _flower(x, y, z, size, ("ffb526", "ffdc41"), "833726")
    # Broad, arching leaves of a bird's-nest fern.
    r.group("TerracePlantFern", (4.661, 0.584, 0.335))
    for j in range(16):
        a = 2.4 * j
        reach = 0.239 + (j % 4) * 0.046
        height = 0.516 + 0.152 * (j % 3)
        for k in range(6):
            t = (k + 1) / 6
            w = 0.052 + 0.072 * sin(pi * t)
            r.B(cos(a) * reach * t, sin(a) * reach * t, height * t - 0.405 * t * t - 0.015,
                w, w, 0.107, GREEN[min(3, (k + j % 3) // 2)])
    r.group("TerracePlantIvy", (3.24, 1.57, 2.79))
    rng = Random(107)
    for i, height in enumerate([6, 11, 8, 4, 5, 3, 5, 3]):
        x = -0.155 + 0.097 * i
        r.B(x, 0.108, 0, 0.102, 0.30, 0.072, GREEN[i % 3])
        for k in range(3):
            r.B(x + 0.024 * sin(2 * i + k), 0.013 + 0.108 * k, 0.044 + 0.033 * cos(i + 2 * k),
                0.129, 0.137, 0.112, rng.choice(GREEN))
        for j in range(height):
            dx = x + sin(j * 1.1) * 0.052
            y = -0.044 - 0.036 * cos(i + 0.92 * j)
            r.B(dx, y, -j * 0.082, 0.109, 0.11, 0.101, rng.choice(GREEN))
            if j == height - 2 and i % 2 == 0:
                _flower(dx, y - 0.06, -j * 0.082, 0.052, ("cd3972", "ff7193"), CREAM)
    r.group("TerracePlantPoppies", (3.326, 1.354, 1.217))
    for i in range(5):
        x, y, z = 0.093 * (i - 2), sin(i * 2.4) * 0.088, 0.286 + 0.101 * ((i + 1) % 3)
        r.bar((x * 0.35, y * 0.45, 0), (x, y, z), 0.026, 0.028, GREEN[i % 3])
        for s in (-1, 1):
            r.B(x * 0.62 + s * 0.049, y * 0.65, 0.142 + s * 0.046, 0.113, 0.073, 0.056, GREEN[i % 4])
        _flower(x, y, z, 0.053, ("d83642", "ff6648") if i % 2 else ("fff2ce", "ffac85"), "ffbb39")


def terrace():
    _deck()
    _pergola()
    _bench()
    _sling()
    _garden()

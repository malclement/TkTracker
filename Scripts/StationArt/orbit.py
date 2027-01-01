"""Orbital survey lab. The Earth, satellite and stars occupy the window reveal."""

from math import cos, pi, sin, sqrt
from random import Random

from mathutils import Matrix

import room as r

B = r.B
BONE, WHITE, GREY = "bccdd5", "e4f0e9", "8ba6b7"
GASKET, HULL, GUNMETAL = "0e1e33", "283c58", "46627d"
TANGERINE, HONEY = "ef602e", "ffab46"


def floor():
    """Flush ceramic access panels, inset service channels and amber stops."""
    r.group("ConservatoryTile", bev=0)
    B(0, 0, -0.024, 5.80, 3.80, 0.044, "152136")
    for row in range(7):
        y = (row - 3) * 3.8 / 7
        for col in range(10):
            x = (col - 4.5) * 0.58
            edge = row in (0, 6) or col in (0, 9)
            color = ("475f75", "415a73") if edge else ("8aa2b6", "829bb0")
            B(x, y, -0.016, 0.571, 3.8 / 7 - 0.009, 0.032, color[(row + col) % 2])
            if edge:
                if row in (0, 6):
                    B(x, y, 0, 0.51, 0.026, 0.0007, "91b5c5")
                    for s in (-1, 1):
                        B(x + 0.233 * s, y, 0, 0.039, 0.093, 0.0008, HONEY)
                else:
                    B(x, y, 0, 0.026, 0.484, 0.0007, "91b5c5")
            else:
                B(x - 0.191, y - 0.183, 0, 0.096, 0.026, 0.0007, GUNMETAL)
                B(x + 0.191, y + 0.183, 0, 0.096, 0.026, 0.0007, GUNMETAL)


def _earth():
    r.group("OrbitSky", bev=0)
    rng = Random(397)
    # Back to front: cold stars, solar corona, planet, sunlit ice, atmosphere.
    B(0, 1.988, 1.669, 5.749, 0.029, 2.172, "060b23:0.66")
    for i in range(145):
        x, z = rng.uniform(-2.61, 2.61), rng.uniform(1.09, 2.7)
        w = rng.choice((0.011, 0.015, 0.018, 0.024))
        star = rng.choice(("b4d7ff:1.04", "798dcf:0.8", "fde5bd:1.05"))
        B(x, 1.961, z, w, 0.007, w, star)
        if i % 16 == 0:
            B(x, 1.961, z, 0.009, 0.009, 0.089, "c4f6ff:1.45")
            B(x, 1.961, z, 0.071, 0.011, 0.009, "8caffb:1.42")
    # An asymmetrical burst at sunrise. The planet occludes the lower half.
    dawn = -1.13
    for i, (radius, color) in enumerate(((0.467, "271e48:0.92"), (0.353, "714272:1.14"),
                                         (0.26, "ff8a43:1.43"), (0.211, "ffedae:2.51"))):
        for j in range(14):
            h = radius / 14
            half = round(sqrt(radius * radius - (j * h) ** 2) / 0.023) * 0.023
            B(dawn, 1.95 - 0.009 * i, 1.962 + (j + 0.5) * h, 2 * half, 0.007, h, color)
    for i, (w, c) in enumerate(((1.89, "bd646c:1.23"), (1.24, "ff9e61:1.44"), (0.72, "fff6cc:2.1"))):
        B(dawn, 1.920 - 0.004 * i, 2.09, w, 0.003, 0.007 * (i + 1), c)

    # Each column follows a circular horizon. Short, oblique strips suggest
    # islands and cloud cover foreshortened towards the planet's edge.
    step = 0.038
    count = 148
    radius = 7.72
    for j in range(count):
        x = (j - (count - 1) / 2) * step
        height = round((1.917 - radius + sqrt(radius ** 2 - (x + 1.562) ** 2)) / step) * step
        depth = height - 0.556
        ocean = "164297:0.84" if x < 0.27 else "14306c:0.84" if x < 1.5 else "141f48:0.86"
        B(x, 1.904, 0.556 + depth / 2, step, 0.013, depth, ocean)
        light = abs(x - dawn)
        rim = "fff4c9:2.15" if light < 0.52 else "ceffff:1.82" if x < 0.71 else "82dbff:1.32"
        for z, h, c in ((0.097, 0.074, "30478c:0.91"), (0.042, 0.036, "4d9cec:1.4"),
                        (0.0, 0.048, rim), (-0.06, 0.072, "47bff6:1.12"),
                        (-0.154, 0.116, "1684da:1.0")):
            B(x, 1.888, height + z, step, 0.009, h, c)
        if height > 1.21:
            drop = 0.281 + 0.129 * sin(x * 3.4) + 0.077 * cos(x * 6.7) + rng.uniform(-0.02, 0.02)
            band = round((height - drop) / step) * step
            if (j // 6) % 6 not in (0, 4):
                B(x, 1.866, band, step, 0.011, step * rng.choice((1, 2, 3)), "9acdf6:1.02")
        # A long peninsula and offshore fragments recede into night.
        if -2.52 < x < 1.86:
            land = 0.34 + 0.22 * sin(x * 3.9) + 0.132 * cos(x * 8.3) + rng.uniform(-0.045, 0.045)
            if land > 0.261:
                h = min(depth - 0.245, round(land / step) * step)
                B(x, 1.874, 0.563 + h / 2, step, 0.01, h, "16899b:0.82" if x < 0 else "176181:0.84")
                B(x, 1.861, 0.563 + h, step, 0.007, 0.039, "4bcdd3:1.0")
    # Broken banks of vapour. Keep the highest contrast at the rim.
    for center, z, width, phase in [(-1.92, 1.29, 1.552, 0), (-0.46, 1.366, 1.053, 1.5),
                                     (0.27, 1.042, 1.181, 2.3), (1.282, 1.014, 0.66, 3.9)]:
        for i in range(13):
            x = center + (i - 6) * width / 13
            y = z + round((0.112 * sin(i * 0.37 + phase) - 0.012 * i) / step) * step
            w = width * rng.uniform(0.054, 0.18)
            B(x, 1.843 - 0.005 * (i % 4), y, w, 0.004, 0.051, "dcefff:1.02")
            B(x + w * 0.24, 1.808 - 0.004 * (i % 3), y - 0.054, w * 0.76, 0.003, 0.032, "77a8ef:0.94")


def _satellite():
    """One rigid assembly, with space to drift without crossing a mullion."""
    r.group("OrbitSatellite", (1.01, 1.80, 2.095), bev=0)
    tilt = Matrix.Rotation(-0.202, 3, "Y")

    def part(x, y, z, w, d, h, c):
        B(x * cos(0.202) - z * sin(0.202), y, x * sin(0.202) + z * cos(0.202), w, d, h, c, tilt)

    part(0, 0.008, 0, 1.164, 0.017, 0.04, "b8e4ff:1.35")
    for s in (-1, 1):
        cx = s * 0.471
        part(cx, 0, 0, 0.491, 0.024, 0.269, "84a5f8:1.41")
        for i in range(5):
            for j in range(2):
                part(cx + (i - 2) * 0.094, -0.018, (j - 0.5) * 0.124, 0.082, 0.015, 0.111,
                     "5141bb:1.09" if i % 2 else "3454af:1.04")
        part(s * 0.179, -0.013, 0, 0.051, 0.059, 0.122, "dd8f31:1.11")
    part(0, 0, 0.018, 0.302, 0.088, 0.247, "ffa131:1.42")
    part(-0.041, -0.053, 0.035, 0.217, 0.037, 0.168, "fff4dc:1.25")
    part(0.003, -0.077, 0.028, 0.094, 0.023, 0.089, "24518e:0.9")
    part(-0.048, 0, 0.18, 0.076, 0.046, 0.102, "add2ff:1.16")
    part(-0.048, 0, 0.228, 0.267, 0.042, 0.044, "e0ebf8:1.36")
    part(0.023, 0, -0.142, 0.053, 0.037, 0.088, "7fc2ee:1.24")
    part(0.023, 0, -0.199, 0.124, 0.046, 0.066, "b9e8ff:1.43")


def _hull():
    """Chamfered viewport, ribbed pressure seal, docking clamps and overhead conduits."""
    r.group("OrbitMetalSeal")
    B(0, 1.775, 0.308, 5.86, 0.363, 0.616, GASKET)
    B(0, 1.784, 2.746, 5.85, 0.42, 0.193, GASKET)
    for s in (-1, 1):
        B(s * 2.743, 1.792, 1.637, 0.356, 0.42, 2.166, HULL)
        B(s * 2.567, 1.707, 1.685, 0.108, 0.273, 1.968, GASKET)
        for z, k in [(0.594, 1), (2.675, -1)]:
            for j in range(5):
                w = 0.377 - j * 0.077
                B(s * (2.54 - w / 2), 1.736, z + k * (0.046 + 0.076 * j), w, 0.289, 0.083, GASKET)
            r.bar((s * 2.168, 1.57, z), (s * 2.552, 1.57, z + 0.38 * k), 0.077, 0.087, GREY)
    r.group("OrbitPlasticHull")
    B(0, 1.762, 0.601, 5.915, 0.455, 0.115, GREY)
    B(0, 1.743, 2.712, 5.921, 0.392, 0.077, BONE)
    B(0, 1.803, 2.87, 5.925, 0.439, 0.14, WHITE)
    for s in (-1, 1):
        B(s * 2.814, 1.737, 1.719, 0.283, 0.401, 2.143, GREY)
        B(s * 2.813, 1.735, 2.805, 0.29, 0.397, 0.084, GREY)
        for i in range(4):
            B(s * 2.806, 1.519, 0.923 + 0.53 * i, 0.31, 0.118, 0.493, BONE)
        for z in (0.984, 2.44):
            B(s * 2.741, 1.485, z, 0.16, 0.137, 0.16, TANGERINE)
        B(s * 2.599, 1.511, 1.691, 0.121, 0.145, 1.638, GUNMETAL)
        B(s * 2.495, 1.47, 1.708, 0.146, 0.184, 1.545, HULL)
    for j in range(7):
        x = (j - 3) * 0.785
        B(x, 1.537, 2.822, 0.718, 0.15, 0.152, GREY)
        for s in (-1, 1):
            B(x + 0.296 * s, 1.452, 2.823, 0.032, 0.022, 0.052, HULL)
        B(x, 1.435, 2.825, 0.192, 0.057, 0.056, WHITE if j % 3 else TANGERINE)
    r.group("OrbitGlowSeal")
    for s in (-1, 1):
        for j in range(3):
            B(s * 2.423, 1.361, 1.255 + j * 0.46, 0.063, 0.052, 0.409,
              "ff9e33:2.47" if s > 0 else "54e2ff:1.75")
    for x in (-1.48, 0, 1.48):
        B(x, 1.528, 2.706, 1.288, 0.04, 0.024, "71dcff:1.41")

    # The return contains the suit recess and a pair of cyan life-support tanks.
    r.group("OrbitMetalReturn")
    B(-2.844, -0.159, 1.392, 0.19, 3.532, 2.784, GASKET)
    for y in (-1.807, -0.49, 1.09, 1.48):
        B(-2.647, y, 1.397, 0.304, 0.151, 2.794, HULL)
        B(-2.483, y, 1.4, 0.034, 0.08, 2.76, GUNMETAL)
    for z in (0.112, 2.747):
        B(-2.67, -0.181, z, 0.475, 3.47, 0.211, HULL)
    r.group("OrbitPlasticReturn")
    B(-2.697, -0.159, 2.898, 0.494, 3.5, 0.084, BONE)
    for y in (-1.796, -0.487, 1.096):
        for s in (0.328, 2.492):
            B(-2.458, y, s, 0.124, 0.19, 0.288, WHITE)
        B(-2.434, y, 1.429, 0.08, 0.106, 1.792, GREY)
    for y in (-1.37, -0.94):
        for z, width, h, color in [(1.275, 0.329, 1.667, "2699ac"), (2.147, 0.224, 0.112, "6bcfcd"),
                                   (2.274, 0.095, 0.142, TANGERINE), (2.346, 0.185, 0.036, BONE)]:
            B(-2.589, y, z, width, width, h, color)
        for z in (0.477, 0.821, 1.813, 2.066):
            B(-2.589, y, z, 0.357, 0.359, 0.086, WHITE if z > 1 else GUNMETAL)
        B(-2.413, y, 1.35, 0.039, 0.044, 0.646, "81dedf")
    for z in (0.272, 2.59):
        B(-2.529, -1.153, z, 0.368, 1.088, 0.184, GREY)
    for i in range(5):
        B(-2.416, -1.799, 1.119 + 0.087 * i, 0.069, 0.135, 0.033, HULL)
    B(-2.528, 0.315, 2.501, 0.379, 1.321, 0.143, GREY)
    B(-2.528, 0.315, 0.258, 0.379, 1.321, 0.129, GREY)
    r.group("OrbitGlowLocker")
    B(-2.424, 0.315, 2.409, 0.146, 1.193, 0.049, "8cfff6:1.92")
    for y in (-1.37, -0.94):
        B(-2.462, y, 0.376, 0.119, 0.246, 0.032, "65ffe1:1.57")


def _suit():
    """A stored pressure suit, boots resting on the shelf, solar visor down."""
    r.group("OrbitFabricSuit", (-2.553, 0.315, 0), pi / 2)
    B(0, 0.034, 1.233, 0.592, 0.277, 0.598, BONE)
    B(0, 0.03, 1.113, 0.638, 0.307, 0.136, GUNMETAL)
    B(0, 0.03, 1.146, 0.643, 0.322, 0.045, TANGERINE)
    for s in (-1, 1):
        for z, w, h, c in [(0.401, 0.229, 0.161, HULL), (0.511, 0.214, 0.075, GUNMETAL),
                            (0.631, 0.22, 0.166, WHITE), (0.745, 0.238, 0.062, TANGERINE),
                            (0.92, 0.246, 0.287, BONE)]:
            B(s * 0.17, 0, z, w, 0.322 if z > 0.44 else 0.406, h, c)
        for k, (z, w, h, c) in enumerate([(1.505, 0.243, 0.221, WHITE), (1.356, 0.205, 0.08, TANGERINE),
                                           (1.233, 0.196, 0.175, BONE), (1.079, 0.172, 0.135, GUNMETAL),
                                           (0.942, 0.199, 0.145, WHITE)]):
            B(s * (0.368 + k * 0.019), 0, z, w, 0.259, h, c)
    r.group("OrbitPlasticHelmet", (-2.553, 0.315, 0), pi / 2)
    for z, w, d, h, c in [(1.575, 0.446, 0.298, 0.081, GASKET), (1.648, 0.487, 0.314, 0.066, WHITE),
                          (1.831, 0.586, 0.327, 0.309, BONE), (2.023, 0.495, 0.279, 0.087, WHITE),
                          (2.085, 0.354, 0.239, 0.047, GREY)]:
        B(0, 0, z, w, d, h, c)
    for s in (-1, 1):
        B(s * 0.302, 0, 1.829, 0.091, 0.245, 0.163, HULL)
        B(s * 0.329, -0.053, 1.828, 0.054, 0.151, 0.096, TANGERINE)
    B(0, -0.174, 1.824, 0.49, 0.044, 0.251, GASKET)
    B(0, -0.13, 1.363, 0.357, 0.116, 0.212, WHITE)
    B(0, -0.199, 1.363, 0.273, 0.028, 0.125, HULL)
    r.group("OrbitGlassVisor", (-2.553, 0.315, 0), pi / 2)
    B(0, -0.206, 1.84, 0.431, 0.032, 0.161, "d27721")
    B(0, -0.208, 1.772, 0.397, 0.035, 0.048, "914221")
    B(-0.057, -0.225, 1.888, 0.214, 0.015, 0.026, "ffde82")
    B(-0.13, -0.225, 1.852, 0.068, 0.015, 0.036, "fff4be")


def _instruments():
    """Telemetry banks, two recessed displays and a sealed experiment capsule."""
    r.group("OrbitPlasticTelemeters")
    for j in range(6):
        x = (j - 2.5) * 0.839
        B(x, 1.394, 0.276, 0.819, 0.538, 0.552, HULL)
        B(x, 1.142, 0.29, 0.759, 0.067, 0.425, GREY if j in (0, 5) else BONE)
        B(x, 1.391, 0.596, 0.825, 0.584, 0.088, WHITE)
        B(x, 1.131, 0.644, 0.52, 0.064, 0.041, TANGERINE if j in (0, 5) else GUNMETAL)
        B(x, 1.338, 0.648, 0.683, 0.23, 0.044, GASKET)
        if j in (0, 2, 5):
            for i in range(4):
                B(x, 1.104, 0.183 + 0.068 * i, 0.534, 0.013, 0.03, HULL)
        else:
            B(x, 1.103, 0.301, 0.289, 0.014, 0.156, GUNMETAL)
            B(x, 1.098, 0.313, 0.151, 0.019, 0.037, TANGERINE)
    for x in (-1.24, 1.24):
        B(x, 1.509, 0.764, 0.14, 0.066, 0.245, GUNMETAL)
        B(x, 1.475, 1.024, 1.098, 0.145, 0.557, GASKET)
        B(x, 1.442, 1.297, 0.58, 0.111, 0.039, GREY)
    r.group("OrbitGlassScope")
    for x in (-1.24, 1.24):
        B(x, 1.39, 1.026, 1.011, 0.026, 0.463, "073352")
    r.group("OrbitGlowScope", bev=0)
    for i in range(22):
        h = 0.055 + 0.235 * (0.5 + 0.5 * sin(i * 0.56 + 0.58 * cos(i * 1.93)))
        B(-1.686 + i * 0.042, 1.365, 0.879 + h * 0.5, 0.028, 0.009, h,
          "53ffdc:1.28" if i < 15 else "54a6ef:1.42")
    B(-1.24, 1.356, 0.831, 0.923, 0.012, 0.018, "56c2e0:1.47")
    for j in range(28):
        a = j * pi / 14
        B(1.072 + 0.179 * cos(a), 1.358, 1.025 + 0.179 * sin(a), 0.032, 0.016, 0.032, "65e9ff:1.53")
    B(1.072, 1.352, 1.025, 0.457, 0.01, 0.014, "48c5eb:1.47")
    B(1.072, 1.352, 1.025, 0.014, 0.012, 0.427, "48c5eb:1.47")
    B(1.146, 1.349, 1.09, 0.05, 0.026, 0.049, "ff8a36:2.1")
    for j in range(5):
        B(1.471, 1.349, 0.886 + j * 0.064, 0.282 - 0.037 * (j % 3), 0.014, 0.027,
          "ffb844:1.62" if j == 4 else "67ddff:1.34")
    for j in range(6):
        for i in range(5):
            B((j - 2.5) * 0.839 + (i - 2) * 0.121, 1.341, 0.676, 0.074, 0.108, 0.026,
              "72e8ff:1.29" if (i + j) % 3 else "ff9431:1.45")


def orbit():
    _earth()
    _satellite()
    _hull()
    _suit()
    _instruments()

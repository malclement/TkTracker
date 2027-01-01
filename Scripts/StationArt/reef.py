"""Pelagic laboratory. A riveted, cutaway pressure hull above a warm coral shelf."""

from math import cos, pi, sin, sqrt
from random import Random

import room as r


INK, HULL, ENAMEL, FOAM = "152836", "254659", "39727c", "a6d7cd"
COPPER, BRASS, GOLD = "ac5735", "da8e44", "ffc86c"


def floor():
    # Rectangular non-slip deck plates with a narrow double inlay.
    r.group("ConservatoryTile", bev=0)
    rng = Random(247)
    for j in range(8):
        for i in range(10):
            x, y = (i - 4.5) * 0.58, (j - 3.5) * 0.475
            color = rng.choice(["527179", "587982", "516e79", "56767d"])
            if i in (0, 9) or j in (0, 7):
                color = "395666"
            r.B(x, y, -0.02, 0.574, 0.469, 0.04, color)
            for s in (-1, 1):
                r.B(x + s * 0.244, y + s * 0.195, 0.00035, 0.021, 0.021, 0.001, "223c49")
    for s in (-1, 1):
        for d, w, c in [(0, 0.027, r.brass), (0.062, 0.012, "8da8a5")]:
            r.B(0, s * (1.438 + d), 0.001, 4.71 + d * 2, w, 0.002, c)
            r.B(s * (2.342 + d), 0, 0.0011, w, 2.854 + d * 2, 0.002, c)


def _water():
    r.group("ReefSky", bev=0)
    rng = Random(689)
    # The shafts break at each depth band. Separate planes preserve parallax.
    colors = ["10325b", "103b68", "0e4774", "0e557e", "116189", "127193", "147e9b", "178da5",
              "1a9ead", "2fb1b6", "44bfc1", "59cace", "67d6d2", "7dded7", "99ebdc", "b3f6e8"]
    for j, c in enumerate(colors):
        z = 0.716 + j * 0.128
        r.B(0, 1.997, z, 5.57, 0.032, 0.1282, c + ":0.83")
        if j > 1:
            for x, width in [(-1.51, 0.098), (-1.25, 0.251), (0.36, 0.314), (0.66, 0.086), (2.28, 0.147)]:
                r.B(x + (j - 8) * 0.061, 1.972, z, width, 0.008, 0.128, colors[min(15, j + 1)] + ":0.87")
    for j in range(37):
        r.B(rng.uniform(-2.51, 2.48), 1.956, rng.uniform(2.40, 2.63), rng.uniform(0.055, 0.317),
            0.009, 0.023, "b8ffdf:0.91")
    for j in range(60):
        x = (j - 29.5) * 0.091
        for layer, c in enumerate(["145572:0.63", "11415d:0.68", "142f4b:0.53"]):
            h = 0.24 + 0.38 * (x / 2.75) ** 2 + 0.078 * sin(x * 5 + layer) + 0.16 * rng.random()
            h -= 0.115 * layer
            r.B(x, 1.941 - layer * 0.013, 0.695 + h / 2, 0.091, 0.01, max(0.054, h), c)

    # A distant whale shark, built by run-lengths so each band is a continuous strip.
    body = [
        "                           dd             ",
        "  d                       ddd             ",
        "  dd                     ddddd            ",
        "   dd               ddddddddddddddd       ",
        "   ddd         dddddbbbbbbbbbbbbbbdddd    ",
        "    ddd     dddbbbbbbiiibbbiiibbibbbbddd  ",
        "    ddddddddbbbbbiibbbbbbbbbbbbbbbbbbbbdd ",
        "     ddddbbbbbbbbbbbbbbiiibbbbiibbbbdebbd ",
        "    ddd    ddddbaaaaaaaaaaaaaaaaabbbbbbdd ",
        "   ddd         daaaaaaaaaaaddddaaaaaaaad  ",
        "   dd             ddddddddddbbdddddddd    ",
        "  dd                        dbbd          ",
        "  d                          ddbd         ",
        "                               dd         ",
    ]
    swatches = {"d": "103b56:0.76", "b": "185971:0.78", "a": "64b5bb:0.87",
                "i": "59a8b4:0.77", "e": "d4f8e6:1.04"}
    for row, pattern in enumerate(body):
        start = 0
        while start < len(pattern):
            c = pattern[start]
            end = start + 1
            while end < len(pattern) and pattern[end] == c:
                end += 1
            if c != " ":
                r.B(-1.257 + (start + end) * 0.026, 1.893, 2.449 - row * 0.053,
                    (end - start) * 0.052, 0.022, 0.0531, swatches[c])
            start = end

    # Foreground lava shelves and fans of red and lemon coral.
    for x, width, top in [(-2.177, 0.935, 0.978), (-1.506, 0.536, 0.852), (-0.637, 0.663, 0.82),
                           (0.502, 0.624, 0.824), (1.605, 0.871, 0.91), (2.213, 0.881, 1.041)]:
        for i in range(3):
            r.B(x + 0.043 * i, 1.755 - 0.008 * i, top - 0.195 + i * 0.091, width * (1 - 0.21 * i),
                0.15, 0.123, ["172944:0.48", "243756:0.57", "3e5681:0.53"][i])
    for x, z, size, colors in [
        (-2.21, 0.98, 1.07, ["d54469", "ff6673", "ff9e7a"]),
        (-1.62, 0.832, 0.83, ["e2703f", "ff9a47", "ffd86f"]),
        (-0.61, 0.788, 0.55, ["684f9e", "a657c3", "e483dc"]),
        (0.58, 0.794, 0.61, ["c0495a", "ef5870", "ff956d"]),
        (1.56, 0.863, 1.03, ["b74173", "ed536e", "ff9482"]),
        (2.291, 1.014, 0.86, ["d47739", "ffaa4a", "ffda84"]),
    ]:
        for j in range(9):
            h = j * 0.054 * size
            r.B(x, 1.687, z + h, 0.062 * size, 0.039, 0.056 * size, colors[j // 4] + ":0.85")
            if j in (0, 1, 3, 5, 6):
                sign = (1 if j in (0, 5) else -1) * (1 if x > 0 else -1)
                reach = rng.randint(2, 4) + (1 if j < 3 else 0)
                for k in range(reach):
                    dx = sign * (k + 1) * size * 0.047
                    dz = (k // 2) * 0.042 * size
                    r.B(x + dx, 1.682, z + h + dz, 0.059 * size, 0.041, 0.061 * size, colors[0] + ":0.84")
                    if k == reach - 1 or (k == 1 and j < 3):
                        for level in range(1, rng.randint(3, 6)):
                            r.B(x + dx, 1.669, z + h + dz + level * 0.049 * size, 0.053 * size, 0.042,
                                0.051 * size, colors[min(2, level)] + ":0.87")


def _shoal():
    r.group("ReefFish", bev=0)
    # Small yellow butterflyfish and a shoal of striped orange anemonefish.
    for x, z, size, side in [(-1.941, 2.251, 0.88, 1), (-1.551, 2.102, 0.58, 1),
                             (-1.994, 1.891, 0.49, 1), (-1.464, 1.714, 0.82, 1),
                             (-1.066, 1.518, 0.57, 1), (-0.698, 1.67, 0.38, 1),
                             (1.851, 2.176, 0.71, -1), (1.389, 2.279, 0.51, -1),
                             (1.44, 1.937, 0.93, -1), (1.012, 1.725, 0.6, -1),
                             (1.93, 1.777, 0.44, -1), (0.473, 1.456, 0.78, -1),
                             (0.029, 1.374, 0.54, -1), (0.284, 1.166, 0.40, -1)]:
        main, fin = ("ff7c2d", "f64421") if side > 0 else ("ffe272", "ef9e30")
        for i, h in enumerate([4, 2, 3, 4, 5, 5, 4, 3]):
            c = fin if i < 2 else ("fff5df" if i in (3, 6) and side > 0 else main)
            r.B(x + side * (i - 3.5) * size * 0.053, 1.839, z, 0.0531 * size, 0.024,
                h * 0.051 * size, c + ":0.98")
        r.B(x + side * 0.139 * size, 1.819, z + size * 0.029, size * 0.035, 0.02, size * 0.041, "152435:0.5")
        r.B(x + side * 0.019 * size, 1.818, z - size * 0.046, size * 0.078, 0.02, size * 0.066, fin + ":0.8")
    r.group("ReefBubbles", bev=0)
    rng = Random(822)
    for x, z, count in [(-2.334, 1.322, 6), (-0.853, 0.881, 6), (0.876, 0.975, 5), (2.248, 1.327, 6)]:
        for j in range(count):
            w = rng.uniform(0.019, 0.053)
            r.B(x + rng.uniform(-0.09, 0.09), 1.79, z + j * 0.184, w, 0.016, w, "adfef7:1.28")


def _kelp():
    r.group("ReefPlantKelp")
    rng = Random(48)
    for x, z, height in [(-2.45, 0.856, 0.971), (-1.931, 0.81, 0.611), (-1.192, 0.73, 0.412),
                          (-0.242, 0.714, 0.3), (0.937, 0.75, 0.492), (1.959, 0.823, 0.734),
                          (2.49, 0.862, 1.031)]:
        for sign in (-1, 1):
            for j in range(9):
                t = (j + 0.5) / 9
                dx = sign * (0.086 * t + 0.054 * sin(t * pi * 2 + x))
                h = height * (1 if sign > 0 else 0.776)
                r.B(x + dx, 1.736 + 0.031 * sign, z + h * t, 0.087 - 0.041 * t, 0.053, h / 8.53,
                    rng.choice(["12545a", "177267"]) if j < 5 else rng.choice(["2e9b7c", "58b67b", "80ca74"]))


def _hull():
    r.group("ReefEnamelHull")
    r.B(0, 1.806, 0.327, 5.891, 0.353, 0.654, HULL)
    for x in (-2.766, 2.766):
        r.B(x, 1.785, 1.467, 0.374, 0.407, 2.934, HULL)
        r.B(x, 1.557, 1.624, 0.329, 0.068, 2.157, ENAMEL)
        r.B(x, 1.521, 1.698, 0.222, 0.019, 1.779, HULL)
        for j in range(7):
            r.B(x, 1.494, 0.875 + j * 0.264, 0.046, 0.04, 0.049, r.brass)
    for z, h, depth, c in [(2.779, 0.265, 0.425, INK), (2.871, 0.137, 0.491, ENAMEL),
                           (2.758, 0.045, 0.499, r.brass), (0.125, 0.135, 0.462, INK)]:
        r.B(0, 1.754, z, 5.925, depth, h, c)
    # A thick stepped gasket and chamfered corners frame the observation bay.
    for s in (-1, 1):
        r.B(2.59 * s, 1.615, 1.695, 0.095, 0.152, 1.988, r.brass)
        for j in range(5):
            for bottom in (True, False):
                width = 0.048 * (5 - j)
                z = 0.714 + j * 0.047 if bottom else 2.62 - j * 0.047
                r.B(s * (2.58 - width / 2), 1.591, z, width, 0.127, 0.048, INK)
                r.B(s * (2.58 - width), 1.519, z, 0.059, 0.046, 0.056, r.brass)
    for z in (0.703, 2.642):
        r.B(0, 1.647, z, 5.225, 0.172, 0.066, r.brass)
    for j in range(8):
        x = (j - 3.5) * 0.704
        r.B(x, 1.601, 0.374, 0.675, 0.088, 0.464, ENAMEL)
        r.B(x, 1.548, 0.374, 0.591, 0.039, 0.376, HULL)
        if j in (0, 3, 4, 7):
            for k in range(4):
                r.B(x, 1.52, 0.275 + k * 0.067, 0.423, 0.024, 0.034, INK)
        else:
            r.B(x, 1.497, 0.465, 0.161, 0.064, 0.038, r.brass)

    r.group("ReefWoodRail")
    r.B(0, 1.499, 0.638, 5.877, 0.436, 0.103, "a85836")
    r.B(0, 1.493, 0.685, 5.891, 0.445, 0.039, "d1884e")
    r.B(0, 1.268, 0.637, 5.839, 0.024, 0.024, r.brass)
    r.group("ReefGlowBeacons")
    for x in (-2.414, 2.414):
        for z, size, h, c in [(0.749, 0.267, 0.095, INK), (0.839, 0.104, 0.137, BRASS),
                              (0.911, 0.223, 0.053, HULL), (1.04, 0.163, 0.216, "ffb94e:2.08"),
                              (1.177, 0.24, 0.063, HULL), (1.224, 0.135, 0.046, r.brass)]:
            r.B(x, 1.35, z, size, size, h, c)
        for s in (-1, 1):
            r.B(x + s * 0.091, 1.264, 1.038, 0.019, 0.021, 0.236, BRASS)


def _porthole(name, y, z, radius):
    # A stepped double bronze rim, with enamelled bolts on alternate segments.
    r.group("ReefMetalRim" + name)
    for i in range(-10, 11):
        width = 2 * radius * sqrt(1 - (i / 10.5) ** 2)
        for x, scale, c in [(-2.709, 1.174, INK), (-2.673, 1.102, COPPER), (-2.639, 1.022, BRASS),
                            (-2.618, 0.831, INK)]:
            r.B(x, y, z + radius * scale * i / 10.5, 0.03, width * scale, radius * scale / 10.5 + 0.0004, c)
    for i in range(12):
        t = i * pi / 6
        r.B(-2.584, y + cos(t) * radius * 0.926, z + sin(t) * radius * 0.926, 0.067,
            radius * 0.088, radius * 0.088, GOLD)
    r.group("ReefGlassPort" + name)
    for i in range(-10, 11):
        scale = radius * 0.765
        width = 2 * scale * sqrt(1 - (i / 10.5) ** 2)
        r.B(-2.604, y, z + scale * i / 10.5, 0.03, width, scale / 10.5 + 0.0004,
            "1c9ca7:0.68" if i < 0 else "4ad7cb:0.81")
    for j in range(3):
        r.B(-2.582, y + radius * (j * 0.133 - 0.32), z + radius * (0.49 - 0.131 * j),
            0.012, radius * 0.344, radius * 0.065, "b1faee:1.15")


def _bulkhead():
    r.group("ReefEnamelBulkhead")
    r.B(-2.858, -0.039, 1.447, 0.185, 3.784, 2.894, HULL)
    for i in range(12):
        r.B(-2.756, -1.768 + i * 0.294, 1.437, 0.058, 0.285, 2.825, "35616e" if i % 2 else "305866")
    for y in (-1.861, 1.535):
        r.B(-2.727, y, 1.461, 0.277, 0.205, 2.922, INK)
        r.B(-2.576, y, 1.452, 0.053, 0.134, 2.859, ENAMEL)
    for z, h, c in [(0.101, 0.162, INK), (0.812, 0.113, ENAMEL), (2.761, 0.184, INK),
                    (2.881, 0.117, ENAMEL)]:
        r.B(-2.765, -0.223, z, 0.37, 3.462, h, c)
    r.group("ReefMetalPlumbing")
    for z in (0.392, 0.595, 2.566):
        r.B(-2.605, -0.037, z, 0.125, 3.538, 0.123, COPPER)
        for y in (-1.589, -0.773, 0.69, 1.35):
            r.B(-2.605, y, z, 0.161, 0.091, 0.161, BRASS)
    # Handwheel and its spindle on the near return.
    r.B(-2.527, -1.236, 1.145, 0.371, 0.133, 0.132, BRASS)
    for i in range(12):
        a, b = i * pi / 6, (i + 1) * pi / 6
        p = (-2.375, -1.236 + 0.253 * cos(a), 1.145 + 0.253 * sin(a))
        q = (-2.375, -1.236 + 0.253 * cos(b), 1.145 + 0.253 * sin(b))
        r.bar(p, q, 0.056, 0.056, "e45132")
        if i % 3 == 0:
            r.bar((-2.375, -1.236, 1.145), p, 0.038, 0.034, "d7452e")
    _porthole("A", -0.325, 1.676, 0.623)
    _porthole("B", 0.913, 1.766, 0.389)
    r.group("ReefGlowSconce")
    r.B(-2.589, -1.23, 2.264, 0.358, 0.106, 0.097, BRASS)
    r.B(-2.46, -1.23, 2.275, 0.255, 0.329, 0.084, INK)
    r.B(-2.46, -1.23, 2.135, 0.174, 0.218, 0.203, "ffbe62:2.11")
    r.B(-2.46, -1.23, 2.002, 0.214, 0.284, 0.068, BRASS)


def reef():
    _water()
    _shoal()
    _kelp()
    _hull()
    _bulkhead()

"""Snowline at dusk. All positions are in the shared Blender room space."""

from math import pi, sqrt
from random import Random

from mathutils import Matrix

import room as r

B = r.B


def floor():
    """Inset the kilim flush with the surrounding boards, without decals."""
    rng = Random(83)
    r.group("Floorboards", bev=0)
    B(0, 0, -0.024, 5.79, 3.8, 0.044, "523333")
    wood = ("975538", "a35b36", "ad6743", "b46e45", "985135", "935539")
    for row in range(19):
        # The rug replaces twelve full courses of floorboards.
        ranges = [(-2.9, -2.04), (2.36, 2.9)] if 2 <= row < 14 else [(-2.9, 2.9)]
        for x, end in ranges:
            while x < end - 0.001:
                width = rng.choice((0.79, 1.18, 1.45, 1.62))
                if end - x < width + 0.25:
                    width = end - x
                B(x + width / 2, -1.8 + row * 0.2, -0.016, width - 0.006, 0.196, 0.032, rng.choice(wood))
                x += width

    r.group("LodgeKilim", bev=0)
    red, rust, ochre, ivory, blue, wine = "a43131", "c54633", "eda855", "ffe3b2", "153e4c", "681f2b"

    def thread(x, y):
        edge = min(x, 54 - x, y, 29 - y)
        if edge < 3:
            return (wine, ochre, blue)[edge]
        if edge == 3:
            return ivory if (x + y) % 4 < 2 else red
        v = int(abs(y - 14.5))
        u = min(abs(x - c) for c in (11, 27, 43))
        if u + v <= 7:
            return (ochre, ivory, blue, blue, rust, wine, ivory, rust)[u + v]
        if u >= 6 and v >= 7 and 8 - u + abs(v - 8) <= 1:
            return ochre
        return red

    # Coalesce contiguous runs. Every top face is exactly at the floor plane.
    for y in range(30):
        x = 0
        while x < 55:
            color = thread(x, y)
            end = x + 1
            while end < 55 and thread(end, y) == color:
                end += 1
            B(-2.04 + (x + end) * 0.04, -1.46 + y * 0.08, -0.01, (end - x) * 0.08, 0.08, 0.02, color)
            x = end


def snowline():
    """Parallel layers of a pixel landscape behind the timber bay."""
    r.group("LodgeSky", bev=0)
    rng = Random(19)
    for i, c in enumerate(("e9b5b2", "feb998", "ffbd92", "ffad87", "ed999a", "d386a0", "b07ba1",
                           "92759f", "766f9f", "63699f", "535e95", "47568b", "384a81", "324679")):
        B(-0.88, 1.986, 0.83 + i * 0.145, 3.68, 0.032, 0.145, c + ":0.94")
    for j in range(-5, 6):
        w = round(sqrt(5.5 ** 2 - j * j))
        B(-0.339, 1.953, 2.105 + j * 0.035, 0.07 * w, 0.015, 0.035, "ffdfa4:2.1")
    for x, z, w in [(-2.16, 2.34, 0.54), (-0.94, 2.16, 0.62), (0.46, 2.34, 0.54), (-0.03, 1.98, 0.84)]:
        B(x, 1.931, z, w, 0.018, 0.032, "f3a5a9:0.91")
        B(x + 0.074, 1.931, z + 0.033, w * 0.51, 0.018, 0.034, "d99bb4:0.93")
    for layer, ridge in enumerate(((24, 31, 23, 28, 33, 25, 20, 27, 24, 18, 22, 30, 23),
                                   (18, 14, 21, 17, 15, 20, 23, 15, 13, 16, 21, 16, 18))):
        for i in range(84):
            k, t = divmod(i, 7)
            h = round(ridge[k] + (ridge[k + 1] - ridge[k]) * t / 7 + rng.uniform(-0.7, 0.7))
            x, y = -2.6645 + i * 0.043, 1.907 - layer * 0.035
            sunward = ridge[k] > ridge[k + 1]
            color = ("887aa9:0.74" if sunward else "514d89:0.67") if not layer else "374974:0.62"
            B(x, y, 0.798 + h * 0.0215, 0.043, 0.019, h * 0.043, color)
            if h >= (19 if layer else 22):
                snow = min(h - 12, rng.choice((2, 3, 5)) + (2 if sunward else 0))
                color = "ffe4ce:1.04" if sunward and not layer else "b4c6f6:0.89" if not layer else "738fc6:0.72"
                B(x, y - 0.013, 0.798 + (h - snow / 2) * 0.043, 0.043, 0.01, snow * 0.043, color)
    B(-0.88, 1.839, 1.01, 3.62, 0.021, 0.42, "a0b5de:0.82")
    # Snow accumulates on the upper side of each stepped pine bough.
    for i, height in enumerate((0.92, 0.71, 0.48, 0.63, 0.32, 0.42, 0.3, 0.5, 0.41, 0.66, 0.43, 0.82, 0.64)):
        x, y, z = -2.52 + i * 0.272, 1.805 - 0.029 * (i % 2), 1.044 + 0.025 * (i % 3)
        B(x, y, z + height * 0.31, 0.038, 0.015, height * 0.62, "222e52:0.58")
        for j, width in enumerate((0.41, 0.32, 0.28, 0.18, 0.11, 0.05)):
            B(x, y, z + height * (0.23 + j * 0.139), width * height, 0.017, height * 0.14,
              "183659:0.64" if i % 2 else "30537a:0.66")
            B(x, y - 0.01, z + height * (0.284 + j * 0.139), width * height * 0.82,
              0.006, height * 0.032, "d9e7ff:1.0")
    B(-0.88, 1.747, 0.967, 3.64, 0.022, 0.27, "c4d6fa:0.96")


def lodge():
    snowline()
    r.group("LodgeTimber")
    # Half-log wall, corner columns and a projecting window seat.
    B(-2.855, -0.05, 1.405, 0.149, 3.78, 2.81, "492b2b")
    for i in range(15):
        B(-2.765, -0.05, 0.09 + i * 0.184, 0.143, 3.75, 0.176,
          ("915039", "794133", "84462e", "85472d")[i % 4])
    for y in (-1.837, -0.99, 1.255):
        B(-2.698, y, 1.407, 0.218, 0.155, 2.814, "542e27")
        B(-2.584, y, 1.41, 0.018, 0.095, 2.813, "ad6338")
    for z in (0.087, 2.8):
        B(-2.762, -0.05, z, 0.354, 3.792, 0.174, "663127")
        B(-2.578, -0.05, z + 0.025, 0.026, 3.786, 0.034, "c27745")
    B(-2.767, -0.17175, 2.914, 0.366, 3.5565, 0.052, "ad6038")
    B(0, 1.782, 0.383, 5.82, 0.242, 0.766, "68392b")
    for j in range(17):
        B(-2.49 + j * 0.2, 1.641, 0.414, 0.192, 0.087, 0.755, "91583b" if j % 3 else "7d452c")
    for z, h, color in [(0.8, 0.109, "ab6036"), (0.87, 0.043, "d8894b"),
                        (2.77, 0.175, "633528"), (2.9, 0.08, "aa6039")]:
        right = 0.922 if z < 1 else 2.957
        B((right - 2.957) / 2, 1.806, z, right + 2.957, 0.399, h, color)
    for x, w in [(-2.767, 0.297), (-1.816, 0.077), (0.096, 0.077), (0.916, 0.19)]:
        B(x, 1.684, 1.753, w, 0.158, 1.948, "582e2c")
        B(x, 1.594, 1.754, w * 0.49, 0.024, 1.932, "bc7044")
        for z in (0.98, 2.565):
            B(x, 1.683, z, w + 0.033, 0.218, 0.068, r.brass)
    for x, s in [(-2.59, 1), (0.788, -1)]:
        r.bar((x, 1.551, 2.22), (x + 0.446 * s, 1.551, 2.686), 0.098, 0.122, "8c492d")
    B(-1.689, 1.384, 0.224, 1.806, 0.49, 0.444, "6c362b")
    B(-1.689, 1.377, 0.445, 1.858, 0.531, 0.085, "c37a48")
    for x in (-2.136, -1.222):
        B(x, 1.137, 0.243, 0.842, 0.046, 0.303, "975536")
        B(x, 1.108, 0.292, 0.119, 0.025, 0.041, r.brass)
    r.group("LodgePillows")
    B(-1.689, 1.364, 0.533, 1.795, 0.504, 0.107, "246262")
    for x, color, angle in [(-2.335, "d34b32", -0.188), (-1.933, "efb354", 0.123), (-1.043, "bc3d29", 0.11)]:
        rot = Matrix.Rotation(angle, 3, "Y")
        B(x, 1.514, 0.766, 0.359, 0.153, 0.38, color, rot)
        B(x, 1.431, 0.766, 0.145, 0.023, 0.145, "ffe0ac", Matrix.Rotation(pi / 4, 3, "Y"))
    hearth()
    skis()


def hearth():
    rng = Random(31)
    rock = ("927978", "786771", "635960", "a48880", "85737b", "817077")
    cx = 1.83
    r.group("LodgeMasonry")
    B(cx, 1.883, 1.421, 2.141, 0.235, 2.842, "3d3240")
    B(cx, 1.649, 0.688, 1.14, 0.264, 1.076, "271e29")
    B(cx, 1.508, 0.095, 2.115, 0.82, 0.19, "514450")
    for j in range(5):
        B(cx + 0.426 * (j - 2), 1.515, 0.224, 0.416, 0.829, 0.076, "a18679")
    for i in range(14):
        z = 0.342 + 0.18 * i
        side = 0.475 if i % 2 else 0.51
        for sign in (-1, 1):
            B(cx + sign * 0.782, 1.571, z, 0.451, 0.499, 0.18, "453845")
            B(cx + sign * (1.028 - side / 2), 1.538 - rng.random() * 0.039, z, side, 0.501, 0.17, rng.choice(rock))
        if i >= 5:
            n = 3 if i % 2 else 2
            w = 2 * (1.028 - side)
            for j in range(n):
                B(cx + w * ((j + 0.5) / n - 0.5), 1.539 - rng.random() * 0.04, z,
                  w / n - 0.011, 0.495, 0.17, rng.choice(rock))
    r.group("LodgeLogs")
    B(cx, 1.49, 1.396, 2.19, 0.707, 0.15, "7a3928")
    B(cx, 1.49, 1.482, 2.218, 0.725, 0.046, "c07b43")
    for sign in (-1, 1):
        B(cx + sign * 0.74, 1.328, 1.237, 0.135, 0.242, 0.226, "6e382e")
        B(cx + sign * 0.74, 1.19, 1.237, 0.055, 0.038, 0.055, r.brass)
    # Split birch stack between the hearth and the window bench.
    for j in range(4):
        for i in range(6 - j):
            x = -0.512 + 0.214 * i + 0.106 * j
            y = 1.39 + 0.055 * rng.random()
            z = 0.121 + 0.184 * j
            for w, h in ((0.204, 0.117), (0.132, 0.196)):
                B(x, y, z, w, 0.518, h, "6b3529")
                B(x, y - 0.263, z, w * 0.82, 0.013, h * 0.82, "e0a267")
            B(x, y - 0.271, z, 0.066, 0.009, 0.068, "b16a3b")
    for x in (-0.703, 0.742):
        B(x, 1.379, 0.38, 0.069, 0.356, 0.76, "372f36")
    B(0.019, 1.4, 0.024, 1.455, 0.583, 0.048, "322938")
    # Small fir wreath and berry bow above the mantel.
    r.group("LodgeTree")
    for j in range(20):
        a = 2 * pi * j / 20
        x, z = cx + r.cos(a) * 0.353, 2.147 + r.sin(a) * 0.348
        B(x, 1.195, z, 0.168, 0.118, 0.174, "184941" if j % 2 else "255b49")
        B(x + 0.018, 1.129, z + 0.033, 0.092, 0.053, 0.071, "408460")
        if j % 3 == 2:
            B(x - 0.052, 1.12, z - 0.055, 0.049, 0.044, 0.06, "e03824")
    r.group("LodgePillowsBow")
    for side in (-1, 1):
        B(cx + 0.078 * side, 1.127, 1.83, 0.132, 0.064, 0.124, "cc3327")
        B(cx + 0.06 * side, 1.142, 1.719, 0.072, 0.062, 0.182, "a51e23",
          Matrix.Rotation(-side * 0.3, 3, "Y"))
    B(cx, 1.108, 1.833, 0.073, 0.043, 0.094, "ff6440")

    r.group("LodgeGlowFire")
    for i in range(9):
        x = cx + (i - 4) * 0.096
        h = (0.22, 0.42, 0.29, 0.48, 0.69, 0.59, 0.37, 0.43, 0.23)[i]
        B(x, 1.402, 0.352 + h / 2, 0.097, 0.087, h, "ff6022:2.9")
        B(x, 1.333, 0.343 + 0.34 * h, 0.096, 0.082, 0.68 * h, "ffb12b:3.9")
        B(x, 1.26, 0.34 + 0.16 * h, 0.092, 0.083, 0.333 * h, "fff67a:3.4")
    for i in range(6):
        B(cx - 0.373 + i * 0.152, 1.357, rng.uniform(0.82, 1.101), 0.03, 0.03, 0.059, "ffb236:3")
    for sign in (-1, 1):
        B(cx + sign * 0.194, 1.245 + sign * 0.013, 0.348, 0.527, 0.122, 0.107,
          "582825", Matrix.Rotation(sign * 0.186, 3, "Y"))
        B(cx + sign * 0.38, 1.207, 0.363, 0.048, 0.068, 0.198, "252534")


def skis():
    r.group("LodgeSkis")
    B(-2.659, 0.11, 1.538, 0.096, 1.873, 1.948, "3b2930")
    B(-2.599, 0.11, 1.538, 0.041, 1.76, 1.842, "1e4851")
    for z in (0.603, 2.469):
        B(-2.59, 0.11, z, 0.074, 1.963, 0.068, "c6824b")
    for s in (-1, 1):
        rot = Matrix.Rotation(s * 0.592, 3, "X")
        x = -2.513 + s * 0.047
        for depth, h, w, span, color in [(0, 0, 0.176, 2.088, "7a2830"), (0.019, 0, 0.137, 2.083, "dd4234"),
                                         (0.022, 1.05, 0.131, 0.089, "d64e35"), (0.037, 1.112, 0.075, 0.059, "f58943"),
                                         (0.037, 0.795, 0.149, 0.099, "f9daa4"), (0.037, 0.7, 0.149, 0.042, r.gold),
                                         (0.037, -0.89, 0.145, 0.091, "edd59b"), (0.037, -0.38, 0.164, 0.266, r.ink),
                                         (0.068, -0.31, 0.096, 0.086, r.brass)]:
            B(x + depth, 0.11 - r.sin(s * 0.592) * h, 1.53 + r.cos(0.592) * h,
              0.032, w, span, color, rot)
    # Wrought iron lantern on the front post.
    r.group("LodgeGlowLantern")
    B(-2.517, -1.47, 2.22, 0.356, 0.063, 0.07, "3e2931")
    B(-2.417, -1.47, 2.092, 0.029, 0.03, 0.269, r.brass)
    B(-2.487, -1.47, 1.781, 0.211, 0.234, 0.32, "ffae48:2.61")
    for s in (-1, 1):
        for j in (-1, 1):
            B(-2.487 + 0.105 * s, -1.47 + 0.117 * j, 1.78, 0.024, 0.024, 0.325, "422937")
        B(-2.487, -1.47, 1.78 + 0.17 * s, 0.295, 0.285, 0.04, "341f2d")
    B(-2.487, -1.47, 1.996, 0.195, 0.191, 0.065, r.brass)

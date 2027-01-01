"""Morning tide. A cedar atelier looking across a sheltered bay."""

from math import cos, pi, sin, sqrt
from random import Random

import room as r


CEDAR, SHADOW, SUNLIT = "a65732", "562c2b", "d6874d"


def floor():
    """Twelve woven mats. Offset the joins so four corners never meet."""
    r.group("HarborTatami", bev=0)
    # Each tuple is a mat's lower corner and its long axis, on a six by four grid.
    mats = [(0, 0, "x"), (2, 0, "y"), (3, 0, "x"), (5, 0, "y"),
            (0, 1, "y"), (1, 1, "y"), (3, 1, "x"), (2, 2, "x"),
            (4, 2, "y"), (5, 2, "y"), (0, 3, "x"), (2, 3, "x")]
    for col, row, axis in mats:
        across = axis == "x"
        x = (col - 3 + (1 if across else 0.5)) * 0.966
        y = (row - 2 + (0.5 if across else 1)) * 0.95
        length, width = (1.932, 0.95) if across else (1.9, 0.966)

        def lay(u, v, z, w, d, h, color):
            if across:
                r.B(x + u, y + v, z, w, d, h, color)
            else:
                r.B(x - v, y + u, z, d, w, h, color)

        lay(0, 0, -0.02, length - 0.003, width - 0.003, 0.04, "ceaf71" if across else "dbc387")
        for side in (-1, 1):
            # Paired woven indigo bands with a slim inner selvedge.
            lay(0, side * (width / 2 - 0.019), 0.0001, length - 0.003, 0.036, 0.0004, "41514b")
            lay(0, side * (width / 2 - 0.034), 0.00035, length - 0.003, 0.004, 0.0002, "87906a")
        for i in range(19):
            lay((i - 9) * length / 19, 0, 0.0001, 0.013, width - 0.075, 0.0003,
                "d8ba7c" if across else "e5cc8d")


def _bay():
    """Stacked cut-paper silhouettes, from the far sky to the near sail."""
    r.group("HarborSky", bev=0)
    rng = Random(880)
    for i, c in enumerate(("fff0bc", "ffe5b1", "ffdcaf", "f9d5b9", "eedacb", "d4dcd7",
                           "b5e1e2", "95d6dc", "76c9d6", "62bbce", "51acc8", "489abe")):
        r.B(0, 1.997, 1.55 + i * 0.113, 5.79, 0.022, 0.113, c + ":0.94")
    for j in range(-10, 11):
        half = round(sqrt(10.47 ** 2 - j * j))
        r.B(0.69, 1.977, 2.038 + j * 0.034, 2 * half * 0.034, 0.009, 0.034,
            "ff7540:1.04" if j < -5 else "f83f32:1.14")
    for x, z, s in [(-1.12, 2.38, 0.91), (1.68, 2.32, 0.76), (0.17, 1.956, 0.47), (-0.53, 2.09, 0.42)]:
        for i, (offset, width) in enumerate([(0, 1.12), (0.064, 0.74), (-0.052, 0.44), (-0.093, 0.23)]):
            r.B(x + offset * s, 1.968, z + i * 0.046 * s, width * s, 0.005, 0.046 * s,
                "ffdbb4:0.91" if i == 0 else "fff4d8:1.07")
    # Two headlands and the seam of foam tucked under the nearer ridge.
    for layer, (contour, dark, lit) in enumerate([
        ([6, 9, 10, 7, 5, 7, 4, 2, 3, 1, 1, 0, 2, 4, 5, 7, 5, 8, 10], "6186ad", "8ca2bc"),
        ([9, 7, 6, 9, 7, 3, 5, 2, 1, 0, 0, 0, 0, 0, 2, 3, 6, 5, 7], "245777", "387b88"),
    ]):
        for j in range(144):
            k, t = divmod(j, 8)
            h = round(contour[k] + (contour[k + 1] - contour[k]) * t / 8 + rng.uniform(-0.49, 0.49))
            if h > 0:
                x = (j - 71.5) * 0.04
                y = 1.953 - layer * 0.014
                height = h * 0.038
                r.B(x, y, 1.494 + height / 2, 0.04, 0.01, height,
                    (lit if contour[k] > contour[k + 1] else dark) + ":0.79")
    for i, c in enumerate(("1f738d", "23889a", "329ba7", "40afaf", "3db9b6", "48c5bf",
                           "52c9bf", "47b9ba", "3ea8b1", "3499aa", "308998", "287484")):
        r.B(0, 1.95, 1.455 - i * 0.083, 5.79, 0.018, 0.083, c + ":0.87")
    for i in range(89):
        r.B(rng.uniform(-2.51, 2.51), 1.921, rng.uniform(0.53, 1.492), rng.uniform(0.039, 0.25),
            0.005, rng.choice([0.011, 0.02]), rng.choice(["5bcac0:0.82", "e4f9d3:1.09", "1a849a:0.82"]))
    for i in range(29):
        r.B(0.69 + rng.uniform(-0.13, 0.13) * (1 + i / 22), 1.91, 1.485 - i * 0.031,
            rng.uniform(0.064, 0.28), 0.004, 0.018, rng.choice(["ffd47a:1.12", "fff2c2:1.19", "ff986a:0.96"]))
    for x, z, s in [(-0.74, 1.13, 1), (0.07, 1.341, 0.52)]:
        def sail(a, b, w, h, c):
            r.B(x + a * s, 1.88, z + b * s, w * s, 0.013, h * s, c)

        sail(0, 0.31, 0.022, 0.64, "354361:0.61")
        for i in range(13):
            w = (13 - i) * 0.021
            sail(-0.023 - w / 2, 0.112 + i * 0.041, w, 0.041, "fff6da:1.27")
            if i < 10:
                w = (10 - i) * 0.021
                sail(0.023 + w / 2, 0.127 + i * 0.041, w, 0.041, "f3d9b8:1.10")
        sail(0.051, 0.624, 0.102, 0.041, "f04735:0.97")
        sail(-0.01, 0.04, 0.567, 0.05, "313550:0.65")
        sail(-0.01, 0.003, 0.458, 0.028, "913e36:0.77")
        for i in range(4):
            sail(0.049 * (-1) ** i, -0.035 - i * 0.039, 0.36 - i * 0.041, 0.018, "26677e:0.67")
    for x, z in [(-0.31, 2.34), (-0.12, 2.26), (-0.47, 2.24)]:
        for sign in (-1, 1):
            r.B(x + sign * 0.022, 1.89, z, 0.043, 0.009, 0.017, "29314a:0.62")
            r.B(x + sign * 0.061, 1.89, z + 0.018, 0.039, 0.009, 0.017, "29314a:0.62")


def _joinery():
    r.group("HarborCedar")
    # Low sill, overhead lintel and two coffered runs.
    r.B(0, 1.821, 0.281, 5.84, 0.175, 0.562, SHADOW)
    for i in range(40):
        r.B((i - 19.5) * 0.142, 1.72, 0.27, 0.132, 0.039, 0.484, CEDAR if i % 3 else "944829")
    for z, d, h, c in [(0.064, 0.31, 0.102, SHADOW), (0.532, 0.393, 0.082, SHADOW),
                       (0.592, 0.43, 0.061, SUNLIT), (2.714, 0.312, 0.086, SHADOW),
                       (2.828, 0.368, 0.148, CEDAR), (2.921, 0.398, 0.038, SUNLIT)]:
        r.B(0, 1.78, z, 5.93, d, h, c)
    for x in (-2.8, -1.765, 2.26, 2.812):
        r.B(x, 1.752, 1.634, 0.128, 0.195, 2.231, SHADOW)
        r.B(x + 0.015, 1.642, 1.648, 0.076, 0.042, 2.051, CEDAR)
    r.B(2.893, 1.842, 1.62, 0.107, 0.336, 2.158, SHADOW)
    # Transom of fine slats does not bisect the view.
    for j in range(39):
        r.B((j - 19) * 0.102, 1.772, 2.613, 0.019, 0.054, 0.153, CEDAR)
    r.B(0.244, 1.768, 2.533, 3.952, 0.069, 0.041, SHADOW)
    for x, width, n in [(-2.26, 0.97, 5), (2.535, 0.524, 3)]:
        for j in range(n - 1):
            r.B(x - width / 2 + (j + 1) * width / n, 1.72, 1.646, 0.025, 0.049, 2.089, CEDAR)
        for j in range(9):
            r.B(x, 1.714, 0.761 + j * 0.226, width, 0.042, 0.022, CEDAR)
    r.group("HarborPaper")
    for x, width in [(-2.26, 0.97), (2.535, 0.524)]:
        r.B(x, 1.77, 1.646, width, 0.022, 2.089, "f7dca6")
    # An indigo-dyed linen curtain, gathered beside the left slider.
    r.group("HarborLinen")
    for j in range(11):
        shade = ["244060", "41657d", "36576d", "1d344e"][j % 4]
        hem = 1.47 + 0.05 * sin(j * 0.7) + 0.07 * (j % 2)
        r.B(-2.51 + j * 0.103, 1.57 + 0.023 * cos(j * 1.65), (2.689 + hem) / 2,
            0.104, 0.06, 2.689 - hem, shade)
        r.B(-2.51 + j * 0.103, 1.535 + 0.023 * cos(j * 1.65), hem + 0.073,
            0.104, 0.012, 0.024, "e3d8ad")
    # A white rising wave woven into the central folds.
    for j in range(9):
        x = -2.41 + j * 0.103
        y = 1.535 + 0.023 * cos((j + 1) * 1.65)
        for k in range(2):
            r.B(x, y, 1.91 + 0.078 * k + 0.06 * sin(j * 1.24), 0.104, 0.014, 0.037, "ede3c4")


def _alcove():
    # The return is built in its own wall coordinates. The front is local -Y.
    wall = r.group("HarborAlcove", (-2.801, 0, 0), pi / 2)
    r.B(0, 0.038, 1.426, 3.848, 0.138, 2.852, "ccaa76")
    r.B(-0.15, -0.04, 1.488, 2.309, 0.032, 2.39, "ac7253")
    r.B(-0.15, -0.062, 1.498, 2.234, 0.024, 2.314, "e8c995")
    r.group("HarborCabinet", base=wall)
    for x in (-1.84, -1.279, 0.976, 1.749):
        r.B(x, -0.051, 1.33, 0.117, 0.17, 2.658, SHADOW)
        r.B(x, -0.139, 1.38, 0.046, 0.024, 2.603, CEDAR)
    for z, h, c in [(0.081, 0.125, SHADOW), (2.598, 0.086, SUNLIT), (2.731, 0.172, SHADOW),
                    (2.858, 0.092, CEDAR), (2.918, 0.042, SUNLIT)]:
        r.B(0, -0.016, z, 3.924, 0.326, h, c)
    for x in (-1.119, -0.151, 0.81):
        r.B(x, -0.197, 0.215, 0.078, 0.377, 0.43, SHADOW)
    r.B(-0.156, -0.202, 0.411, 2.235, 0.459, 0.096, "74402d")
    r.B(-0.156, -0.202, 0.472, 2.248, 0.464, 0.031, SUNLIT)
    r.B(-0.156, -0.158, 0.047, 2.172, 0.385, 0.054, "905136")
    for x in (-0.63, 0.331):
        r.B(x, -0.197, 0.222, 0.872, 0.344, 0.259, "8c4327")
        r.B(x, -0.382, 0.222, 0.811, 0.031, 0.209, "b2633e")
        r.B(x, -0.41, 0.237, 0.166, 0.039, 0.034, r.brass)
    # Framed silk scroll. A snow line, two ridges and a single vermilion seal.
    r.group("HarborScroll", (-0.161, -0.095, 0), base=wall)
    r.B(0, 0, 1.607, 1.133, 0.051, 1.632, "203945")
    r.B(0, -0.029, 1.607, 1.034, 0.014, 1.535, "997150")
    r.B(0, -0.046, 1.613, 0.932, 0.025, 1.373, "fbe9bf")
    for z in (0.798, 2.422):
        r.B(0, -0.033, z, 1.266, 0.055, 0.043, SHADOW)
        for side in (-1, 1):
            r.B(side * 0.63, -0.033, z, 0.049, 0.059, 0.049, r.gold)
    for i in range(-4, 5):
        r.B(-0.18, -0.068, 2.023 + i * 0.028, round(sqrt(4.5**2 - i * i)) * 0.056,
            0.008, 0.028, "d74933")
    for i in range(24):
        x = (i - 11.5) * 0.038
        height = max(0.06, 0.51 - 0.037 * abs(i - 14))
        r.B(x, -0.079, 1.339 + height / 2, 0.038, 0.009, height, "3e6479" if i < 14 else "284158")
        if height > 0.36:
            cap = 0.045 + 0.013 * (i % 3)
            r.B(x, -0.088, 1.339 + height - cap / 2, 0.038, 0.011, cap, "fff4d8")
        h = 0.06 + 0.01 * abs(i - 16) + 0.06 * cos(i * 0.6)
        r.B(x, -0.099, 1.282 + h / 2, 0.038, 0.011, h, "234952")
    for i, c in enumerate(("548e91", "79a999", "99bfad", "b3cebd")):
        r.B(0, -0.082, 1.25 - i * 0.053, 0.911, 0.008, 0.054, c)
    r.B(0.336, -0.097, 1.017, 0.082, 0.016, 0.079, "bc4534")
    r.group("HarborCeramic", base=wall)
    for x, scale, c in [(-0.884, 0.93, "267677"), (-0.53, 0.6, "f7e1b4"), (0.727, 0.73, "4c7887")]:
        z = 0.487
        for w, h in [(0.179, 0.043), (0.248, 0.053), (0.288, 0.13), (0.209, 0.072), (0.113, 0.092), (0.144, 0.025)]:
            r.B(x, -0.274, z + h * scale / 2, w * scale, w * scale, h * scale, c)
            z += h * scale
        r.B(x, -0.274, z, 0.102 * scale, 0.102 * scale, 0.003, "26414b")
    # Low, ribbed paper lamp set against a dark post at the front of the room.
    r.group("HarborGlow", (-2.59, -1.37, 0))
    r.B(0, 0, 0.069, 0.379, 0.38, 0.138, SHADOW)
    for x in (-0.135, 0.135):
        for y in (-0.135, 0.135):
            r.B(x, y, 0.368, 0.033, 0.033, 0.471, CEDAR)
    for z in (0.614, 1.434):
        r.B(0, 0, z, 0.317, 0.317, 0.061, SHADOW)
        r.B(0, 0, z + 0.029, 0.278, 0.278, 0.014, r.brass)
    for i in range(12):
        w = 0.27 + 0.169 * sin((i + 0.5) * pi / 12)
        r.B(0, 0, 0.676 + i * 0.063, w, w, 0.064, "ffb35e:1.55")
        r.B(0, 0, 0.701 + i * 0.063, w + 0.007, w + 0.007, 0.01, "b56b34")


def _bonsai():
    # A low tokonoma table. The overlapping pads step into the open window.
    r.group("HarborTable", (2.06, 1.389, 0))
    for sign in (-1, 1):
        for side in (-1, 1):
            r.B(sign * 0.577, side * 0.197, 0.257, 0.085, 0.084, 0.514, SHADOW)
        r.B(sign * 0.577, 0, 0.076, 0.139, 0.53, 0.079, CEDAR)
    r.B(0, 0, 0.437, 1.274, 0.452, 0.115, "5b2b26")
    r.B(0, 0, 0.532, 1.402, 0.594, 0.086, "8c4327")
    r.B(0, 0, 0.583, 1.414, 0.601, 0.022, SUNLIT)
    r.group("HarborBasin", (2.108, 1.401, 0.594))
    for x in (-0.257, 0.257):
        r.B(x, 0, 0.04, 0.091, 0.34, 0.08, "133540")
    for i, c in enumerate(("1b4a57", "215b67", "28717a", "347e80")):
        r.B(0, 0, 0.079 + i * 0.044, 0.643 + 0.052 * i, 0.336 + 0.03 * i, 0.045, c)
    r.B(0, 0, 0.238, 0.844, 0.47, 0.064, "2b6068")
    r.B(0, 0, 0.265, 0.758, 0.408, 0.025, "482d29")
    for x, z, w in [(-0.219, 0.292, 0.237), (0, 0.293, 0.265), (0.176, 0.309, 0.239)]:
        r.B(x, 0, z, w, 0.294, 0.062, "678646")
    r.group("HarborBranches", (2.10, 1.397, 0.899))
    for track in [
        [(0.134, 0, 0, 0.149), (0.104, 0, 0.193, 0.124), (-0.172, 0.029, 0.368, 0.091),
         (-0.126, 0.019, 0.522, 0.082), (0.103, 0.012, 0.644, 0.069), (-0.063, 0.007, 0.952, 0.036)],
        [(0.041, 0, 0.189, 0.091), (-0.234, -0.055, 0.261, 0.064), (-0.56, -0.104, 0.213, 0.045),
         (-0.712, -0.12, 0.317, 0.025)],
        [(-0.144, 0.024, 0.493, 0.063), (-0.42, 0, 0.579, 0.057), (-0.453, 0, 0.706, 0.026)],
        [(0.066, 0.016, 0.626, 0.045), (0.325, -0.02, 0.543, 0.048), (0.409, -0.02, 0.637, 0.021)],
    ]:
        for (x, y, z, w), (a, b, c, _) in zip(track, track[1:]):
            r.bar((x, y, z), (a, b, c), w, w, "52312a")
            r.bar((x, y - w * 0.45, z), (a, b - w * 0.45, c), w * 0.34, w * 0.24, "8f4a32")
    r.group("HarborPine", (2.10, 1.397, 0.899))
    rng = Random(551)
    for x, y, z, width in [(-0.719, -0.106, 0.293, 0.715), (-0.47, 0, 0.644, 0.57),
                            (0.408, -0.012, 0.583, 0.532), (-0.14, 0.055, 0.871, 0.771),
                            (0.186, -0.034, 0.796, 0.39)]:
        for k in range(10):
            offset = (k - 4.5) / 10
            levels = round(4.86 - 10.1 * offset * offset + rng.uniform(-0.61, 0.61))
            for j in range(levels):
                col = rng.choice([("143c37", "153832"), ("155144", "1a5542"), ("256a46", "32764a"),
                                  ("558d47", "649946"), ("82ac48", "769d46")][min(j, 4)])
                r.B(x + width * offset, y + rng.uniform(-0.016, 0.016), z + j * 0.045,
                    width / 10, 0.293 - j * 0.032, 0.046, col)


def harbor():
    _bay()
    _joinery()
    _alcove()
    _bonsai()

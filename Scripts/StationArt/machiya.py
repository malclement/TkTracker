"""Snow evening in a Kyoto townhouse. A reading alcove and winter tea service."""

from math import cos, pi, sin, sqrt
from random import Random

import room as r


BEAM, CEDAR, AMBER = "47212b", "7c3528", "b45b34"
PAPER, LACQUER, INK = "ffdfad", "b53226", "241929"
DEEP, SLATE, SNOW = "171f42:0.62", "485e97:0.79", "b6dafe:0.96"


def floor():
    r.group("Floorboards", bev=0)
    rng = Random(546)
    for i in range(16):
        y = (i - 7.5) * 3.8 / 16
        x = -2.9
        while x < 2.899:
            size = 0.507 + (i * 0.58) % 1.53 if x < -2.899 else rng.choice([1.511, 1.655, 1.908])
            w = min(2.90 - x, size)
            color = rng.choice(["8e422e", "9c5133", "87412f", "9b4b32", "914133"])
            r.B(x + w * 0.5, y, -0.02, w - 0.004, 3.8 / 16 - 0.004, 0.04, color)
            if w > 0.72:
                for _ in range(2):
                    r.B(x + rng.uniform(0.31, w - 0.31), y + rng.uniform(-0.09, 0.09), 0.00015,
                        rng.uniform(0.071, 0.591), 0.009, 0.0004, "70312c")
            x += w
    # Red and indigo brocade edging around a low-pile, rush-coloured floor mat.
    r.group("MachiyaFabricMat", bev=0)
    r.B(0.115, -0.244, 0.002, 4.494, 2.784, 0.004, "39263b")
    r.B(0.115, -0.244, 0.004, 4.355, 2.645, 0.002, "9e3430")
    r.B(0.115, -0.244, 0.005, 4.251, 2.541, 0.002, "c8996e")
    for j in range(25):
        r.B(0.115, -0.244 + (j - 12) * 0.101, 0.0061, 4.246, 0.034, 0.0005, "c6956a")
    for side in (-1, 1):
        for j in range(28):
            r.B(0.115 + (j - 13.5) * 0.158, -0.244 + side * 1.356, 0.0042, 0.061, 0.028, 0.001, "d88b55")
        for j in range(16):
            r.B(0.115 + side * 2.211, -0.244 + (j - 7.5) * 0.158, 0.0042, 0.028, 0.061, 0.001, "d88b55")


def _pagoda():
    # Projecting, upswept roof ends read as a single silhouette in evening light.
    x = 0.643
    r.B(x, 1.921, 1.402, 0.095, 0.012, 1.556, DEEP)
    r.B(x, 1.912, 2.22, 0.026, 0.014, 0.438, "b67d50:0.78")
    for k in range(4):
        r.B(x, 1.903, 2.201 + 0.044 * k, 0.112 - 0.015 * k, 0.013, 0.022, "f5b477:0.91")
    for i, width in enumerate([1.267, 1.024, 0.804]):
        z = 0.944 + i * 0.422
        r.B(x, 1.896, z + 0.028, width * 0.589, 0.023, 0.407, "502637:0.7")
        r.B(x, 1.881, z + 0.019, width * 0.464, 0.008, 0.195, "fc8f44:1.55")
        for m in (-2, -1, 0, 1, 2):
            r.B(x + width * m * 0.105, 1.872, z + 0.023, 0.024, 0.01, 0.206, DEEP)
        for h in (-0.098, -0.044, 0.092):
            r.B(x, 1.859, z + h, width * 0.815, 0.017, 0.028, "9c3938:0.86")
        for j in range(29):
            f = abs(j - 14) / 14
            elevation = 0.034 * round(5 * (1 - f) ** 2 + 1.65 * f ** 7)
            xx = x + (j - 14) * width / 29
            r.B(xx, 1.846, z + 0.152 + elevation / 2, width / 29, 0.017, 0.111 + elevation, DEEP)
            r.B(xx, 1.839, z + 0.214 + elevation, width / 29, 0.018, 0.053,
                SNOW if j > 12 else "7fa6db:0.94")
        for side in (-1, 1):
            r.B(x + side * width * 0.475, 1.829, z + 0.248, 0.074, 0.017, 0.085, SNOW)


def _courtyard():
    r.group("MachiyaSky", bev=0)
    rng = Random(883)
    for j, c in enumerate(["e27173", "c15f7a", "955583", "775189", "624c8a", "534680", "453a79",
                           "403773", "343267", "302d60", "282554", "20204a", "1a1b42", "141737"]):
        r.B(-0.209, 1.997, 1.256 + j * 0.111, 3.903, 0.028, 0.112, c + ":0.95")
    for j in range(-6, 7):
        w = round(sqrt(6.43 ** 2 - j * j)) * 0.052
        r.B(-0.42, 1.976, 2.179 + j * 0.026, w, 0.008, 0.0261, "ffe9be:1.36")
    for j in range(76):
        x = (j - 37.5) * 0.051 - 0.21
        for layer, c in enumerate(["41447c:0.84", "30386b:0.75"]):
            height = 0.643 - layer * 0.163 + 0.034 * round(3 * cos(4 * x + 2.1 * layer) + 1.6 * rng.random())
            r.B(x, 1.965 - layer * 0.011, 1.066 + height / 2, 0.051, 0.009, height, c)
    for i, c in enumerate(["233563", "38487c", "4d6297", "526da8", "758eb9", "8caad6", "a6bbe1", "c2d6f4"]):
        r.B(-0.209, 1.94, 0.433 + i * 0.115, 3.903, 0.013, 0.115, c + ":0.83")

    _pagoda()
    # Long machiya windows on the far bank, glowing behind close-set wooden slats.
    r.B(-1.435, 1.923, 1.195, 1.382, 0.019, 0.684, "2c223c:0.68")
    for j in range(3):
        x = -1.911 + j * 0.423
        r.B(x, 1.905, 1.211, 0.365, 0.012, 0.401, "ff9947:1.72")
        for m in (-1, 0, 1):
            r.B(x + m * 0.092, 1.894, 1.21, 0.014, 0.008, 0.413, "83322f:0.75")
    for z in (1.102, 1.322, 1.421):
        r.B(-1.435, 1.883, z, 1.38, 0.011, 0.026, DEEP)
    for j in range(7):
        r.B(-1.435, 1.863, 1.48 + 0.048 * j, 1.63 - 0.152 * j, 0.017, 0.048, DEEP if j < 2 else SLATE)
        r.B(-0.631 - 0.076 * j, 1.847, 1.498 + 0.048 * j, 0.112, 0.012, 0.073, SNOW)
    r.B(-1.435, 1.839, 1.8, 0.756, 0.013, 0.068, SNOW)
    r.B(-1.447, 1.829, 1.558, 1.473, 0.013, 0.051, SNOW)

    # A stone path disappears beneath a vermilion torii.
    for i in range(5):
        r.B(-0.402 + 0.079 * sin(1.05 * i), 1.823, 0.49 + i * 0.094,
            0.403 - i * 0.053, 0.012, 0.047, SLATE)
    for side in (-1, 1):
        x = -0.399 + side * 0.228
        r.B(x, 1.804, 1.172, 0.066, 0.014, 0.651, "dc3e29:1")
        r.B(x, 1.794, 0.876, 0.089, 0.012, 0.117, DEEP)
    for z, width, c in [(1.342, 0.716, "e64024:0.94"), (1.474, 0.809, "db3828:0.92"),
                        (1.532, 0.909, DEEP), (1.568, 0.915, SNOW)]:
        r.B(-0.399, 1.785, z, width, 0.013, 0.044, c)
    # Snow gathers only on the upper surface of the cedar branches.
    for x, z, size in [(-1.971, 0.707, 1.03), (-1.06, 0.784, 0.492), (1.437, 0.703, 0.981),
                       (1.028, 0.624, 0.422), (-1.604, 0.676, 0.316)]:
        r.B(x, 1.804, z + 0.52 * size, 0.077, 0.027, size * 1.207, DEEP)
        for i in range(6):
            w = size * (0.636 - i * 0.095)
            for k, scale in enumerate((1, 0.711, 0.414)):
                r.B(x, 1.791 - k * 0.006, z + (0.26 + 0.18 * i + k * 0.063) * size,
                    w * scale, 0.01, 0.076 * size, [DEEP, "264467:0.9", "85a9dc:0.92"][k])
            r.B(x - w * 0.163, 1.768, z + (0.354 + 0.18 * i) * size,
                w * 0.594, 0.011, 0.05 * size, SNOW)
    for x, z, w in [(-1.887, 0.688, 0.731), (-1.258, 0.759, 0.593), (0.38, 0.748, 0.768),
                     (1.127, 0.655, 0.615), (1.598, 0.608, 0.423)]:
        for i, c in enumerate([SLATE, "718eca:0.9", SNOW]):
            r.B(x, 1.762 - i * 0.006, z + i * 0.055, w * (1 - i * 0.207), 0.009, 0.06, c)
    r.group("MachiyaSnow", bev=0)
    for _ in range(102):
        w = rng.choice([0.013, 0.018, 0.024, 0.031])
        r.B(rng.uniform(-1.96, 1.57), 1.727, rng.uniform(0.555, 2.542), w, 0.01, w, "d4ecff:1.46")


def _screens():
    r.group("MachiyaWoodFrame")
    r.B(0, 1.816, 0.212, 5.888, 0.256, 0.424, CEDAR)
    for j in range(36):
        r.B((j - 17.5) * 0.162, 1.665, 0.219, 0.148, 0.053, 0.361, BEAM)
    for z, h, depth, c in [(0.064, 0.096, 0.421, INK), (0.423, 0.076, 0.417, AMBER),
                           (2.672, 0.081, 0.365, CEDAR), (2.805, 0.181, 0.413, BEAM),
                           (2.917, 0.044, 0.446, AMBER)]:
        r.B(0, 1.781, z, 5.926, depth, h, c)
    for x in (-2.858, -2.073, 1.674, 2.823):
        r.B(x, 1.736, 1.535, 0.133, 0.281, 2.196, BEAM)
        r.B(x + 0.017, 1.584, 1.55, 0.048, 0.027, 2.136, CEDAR)
    for x, width, n in [(-2.467, 0.738, 3), (2.256, 1.087, 5)]:
        for j in range(n - 1):
            r.B(x + width * ((j + 1) / n - 0.5), 1.668, 1.542, 0.027, 0.057, 2.196, CEDAR)
        for j in range(9):
            r.B(x, 1.647, 0.611 + j * 0.234, width, 0.046, 0.028, CEDAR)
        for side in (-1, 1):
            r.B(x + side * width * 0.44, 1.613, 1.58, 0.021, 0.042, 2.114, CEDAR)
    r.group("MachiyaPaperScreens")
    for x, w in [(-2.467, 0.733), (2.246, 1.14)]:
        r.B(x, 1.721, 1.538, w, 0.024, 2.185, "ffba6f:0.47")

    r.group("MachiyaWoodAlcove")
    r.B(-2.855, -0.061, 1.413, 0.174, 3.79, 2.825, "a96847")
    for y in (-1.865, -1.043, 0.958, 1.597):
        r.B(-2.734, y, 1.438, 0.236, 0.133, 2.876, BEAM)
    for z, h, c in [(0.083, 0.127, INK), (0.763, 0.102, BEAM), (2.712, 0.073, CEDAR),
                    (2.816, 0.153, BEAM), (2.916, 0.046, AMBER)]:
        r.B(-2.788, -0.202, z, 0.336, 3.519, h, c)
    for j in range(9):
        r.B(-2.73, -1.795 + j * 0.079, 1.658, 0.078, 0.039, 1.746, CEDAR)
    # A circular moon window looks into the amber light of the adjoining room.
    for i in range(-15, 16):
        extent = 2 * round(sqrt(15.45 ** 2 - i * i)) * 0.052
        r.B(-2.702, -0.019, 1.735 + i * 0.052, 0.079, extent, 0.052, BEAM)
    r.group("MachiyaPaperMoon")
    for i in range(-14, 15):
        w = 2 * round(sqrt(14.4 ** 2 - i * i)) * 0.05
        r.B(-2.646, -0.019, 1.735 + i * 0.05, 0.036, w, 0.05, "ffaf58:0.94")
    r.group("MachiyaWoodMoon")
    for i in range(-4, 5):
        length = 2 * sqrt(0.723 ** 2 - (0.155 * i) ** 2)
        r.B(-2.61, -0.019 + 0.155 * i, 1.735, 0.041, 0.023, length, CEDAR)
    for i in (-2, -1, 0, 1, 2):
        r.B(-2.603, -0.019, 1.735 + 0.252 * i, 0.038, 2 * sqrt(0.721 ** 2 - (0.252 * i) ** 2), 0.028, BEAM)


def _lanterns():
    r.group("MachiyaGlowChochin")
    for x, y, z, s, color in [(2.414, 1.383, 1.961, 1, "ff7433:2.16"), (1.894, 1.417, 2.212, 0.736, "ffca75:2.13")]:
        r.B(x, 1.597, 2.809, 0.076, 0.531, 0.082, CEDAR)
        r.B(x, y, (z + 2.789) / 2, 0.021, 0.021, 2.789 - z, INK)
        for j in range(-6, 7):
            w = (0.438 - 0.0071 * j ** 2) * s
            r.B(x, y, z + j * 0.054 * s, w, w, 0.054 * s, color)
            r.B(x, y, z + (j + 0.481) * 0.054 * s, w + 0.009, w + 0.009, 0.008 * s, "c84126")
        for side in (-1, 1):
            r.B(x, y, z + side * 0.37 * s, 0.205 * s, 0.198 * s, 0.053 * s, INK)
        r.B(x, y, z - 0.434 * s, 0.031, 0.031, 0.114 * s, r.brass)
        r.B(x, y, z - 0.541 * s, 0.056, 0.056, 0.127 * s, LACQUER)
    r.group("MachiyaGlowAndon", (-2.46, -1.284, 1.058))
    r.B(0, 0, 0, 0.184, 0.247, 0.412, "ffca75:1.99")
    for side in (-1, 1):
        r.B(0, 0, side * 0.216, 0.259, 0.302, 0.046, BEAM)
        for j in (-1, 1):
            r.B(side * 0.099, j * 0.13, 0, 0.026, 0.025, 0.416, CEDAR)
    for j in range(-2, 3):
        r.B(0, 0, 0.071 * j, 0.203, 0.265, 0.012, CEDAR)


def _maple():
    r.group("MachiyaWoodChest")
    r.B(-2.626, -0.101, 0.381, 0.497, 3.312, 0.762, BEAM)
    r.B(-2.611, -0.101, 0.789, 0.565, 3.387, 0.06, AMBER)
    for i in range(4):
        for j in range(2):
            y, z = -1.317 + 0.811 * i, 0.248 + j * 0.319
            r.B(-2.367, y, z, 0.045, 0.765, 0.281, CEDAR)
            r.B(-2.332, y, z + 0.014, 0.033, 0.138, 0.045, r.brass)
    r.group("MachiyaCeramicPot")
    for z, width, depth, h, color in [(0.854, 0.416, 0.199, 0.07, "25394a"), (0.917, 0.512, 0.274, 0.092, "336a74"),
                                       (0.966, 0.578, 0.312, 0.043, "548b8b"), (0.992, 0.534, 0.28, 0.028, "382233")]:
        r.B(-2.485, 0.205, z, depth, width, h, color)
    r.group("MachiyaWoodBranches")
    for j in range(10):
        r.B(-2.495, 0.204 - j * 0.036 + 0.074 * sin(j * 0.674), 1.022 + 0.056 * j, 0.076, 0.106 - j * 0.004,
            0.068, "4c2423")
    r.group("MachiyaPlantMaple")
    rng = Random(332)
    for y, z, size in [(-0.339, 1.455, 0.901), (-0.127, 1.601, 1), (0.083, 1.454, 0.816), (0.278, 1.302, 0.66)]:
        r.bar((-2.495, 0.179 - (z - 1.265) * 0.77, z - 0.201), (-2.495, y, z), 0.043, 0.037, "54242b")
        for j in range(19):
            a = j * 2.4
            reach = 0.23 * size * sqrt(j / 19)
            r.B(-2.51 + sin(a) * reach * 0.476, y + cos(a) * reach, z + rng.uniform(-0.018, 0.096),
                0.095, 0.116, 0.087, rng.choice(["bb3623", "df4321", "fb6b28", "ff9934"]))


def _tea():
    # A low lacquered table, two zabuton, and a cast-iron kettle on a reed trivet.
    r.group("MachiyaWoodTea")
    for x in (-0.466, 0.466):
        for y in (1.206, 1.587):
            r.B(x, y, 0.177, 0.079, 0.092, 0.354, BEAM)
    r.B(0, 1.399, 0.359, 1.195, 0.567, 0.066, "652422")
    r.B(0, 1.399, 0.401, 1.227, 0.585, 0.033, "ad462a")
    r.B(-0.182, 1.373, 0.428, 0.323, 0.307, 0.023, "df9a4f")
    r.group("MachiyaMetalKettle")
    for z, size, h, c in [(0.474, 0.204, 0.075, INK), (0.541, 0.255, 0.106, "313244"),
                           (0.608, 0.207, 0.048, INK), (0.646, 0.073, 0.036, r.brass)]:
        r.B(-0.182, 1.373, z, size, size, h, c)
    for j in range(10):
        a, b = j * pi / 10, (j + 1) * pi / 10
        r.bar((-0.182 + 0.135 * cos(a), 1.373, 0.586 + 0.171 * sin(a)),
              (-0.182 + 0.135 * cos(b), 1.373, 0.586 + 0.171 * sin(b)), 0.023, 0.027, r.brass)
    r.bar((-0.092, 1.373, 0.51), (0.039, 1.373, 0.641), 0.066, 0.063, INK)
    r.group("MachiyaCeramicTea")
    for x, y in [(0.183, 1.291), (0.401, 1.479)]:
        r.B(x, y, 0.427, 0.179, 0.179, 0.021, INK)
        r.B(x, y, 0.482, 0.117, 0.117, 0.098, PAPER)
        r.B(x, y, 0.531, 0.139, 0.139, 0.021, "83a49b")
        r.B(x, y, 0.542, 0.112, 0.112, 0.005, "706b24")
    r.group("MachiyaFabricCushions")
    for x, c, accent in [(-1.001, "33466a", "b1c6b7"), (0.952, "a12a32", "f7b264")]:
        r.B(x, 1.396, 0.084, 0.569, 0.552, 0.168, c)
        r.B(x, 1.396, 0.085, 0.578, 0.567, 0.021, accent)
        r.B(x, 1.396, 0.179, 0.464, 0.451, 0.043, c)
        for side in (-1, 1):
            for corner in (-1, 1):
                r.B(x + side * 0.182, 1.396 + corner * 0.175, 0.201, 0.033, 0.031, 0.007, accent)


def machiya():
    _courtyard()
    _screens()
    _lanterns()
    _maple()
    _tea()

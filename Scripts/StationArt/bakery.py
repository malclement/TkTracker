"""A corner pâtisserie with a view over the zinc roofs of Paris."""

from math import pi, radians
from random import Random

from mathutils import Matrix

import room as r

B = r.B


def floor():
    """Warm limestone, green cabochons and a double border of handmade tiles."""
    rng = Random(28)
    r.group("ConservatoryTile", bev=0)
    B(0, 0, -.024, 5.80, 3.80, .042, "9e7957")
    for i in range(14):
        for j in range(9):
            x, y = (i - 6.5) * .38, (j - 4) * .38
            B(x, y, -.015, .373, .373, .03,
              rng.choice(["e0b98b", "e6bf91", "ebc594", "e3bf94", "e9c194"]))
            if i and j:
                B(x - .19, y - .19, -.001, .074, .074, .004, "386358",
                  Matrix.Rotation(pi / 4, 3, "Z"))
    for s in (-1, 1):
        for d, w, c in [(.016, .032, "995b38"), (.064, .064, "346460"),
                        (.105, .018, r.brass), (.152, .076, "366760")]:
            B(0, s * (1.71 + d), -.014, 5.32 + d * 2 + w, w, .028, c)
            B(s * (2.66 + d), 0, -.014, w, 3.42 + d * 2 - w, .028, c)
        B(s * 2.875, 0, -.014, .05, 3.80, .028, "84432a")


def _paris():
    rng = Random(36)
    r.group("BakerySky", bev=0)
    for i, c in enumerate(["ffcb8f", "ffd6a4", "ffdfb4", "ffebc4", "f9e5c4", "f1e4ce",
                           "d5dfd9", "b3d3de", "9bcbe1", "80bfdb", "68b0d7", "539ed0"]):
        B(-.671, 1.989, 1.086 + .149 * i, 4.085, .019, .15, c + ":.95")
    for x, z, w in [(-1.83, 2.134, .808), (.679, 2.22, .774), (-.148, 1.961, .5)]:
        for i, s in enumerate((1, .7, .39)):
            B(x - i * .027, 1.965, z + i * .051, w * s, .016, .052, "fff4da:1.04")

    # Three tapered trusses, a cut-out arch and two observation galleries.
    cx = -.745
    # Keep the spire below the projected valance at the normal camera pitch.
    def height(z):
        return 1.242 + (z - 1.242) * .75

    for s in (-1, 1):
        start = (cx + s * .333, 1.938, 1.242)
        elbow = (cx + s * .157, 1.938, height(1.693))
        tip = (cx + s * .053, 1.938, height(2.017))
        for a, b, w in ((start, elbow, .088), (elbow, tip, .055), (tip, (cx, 1.938, height(2.36)), .041)):
            r.bar(a, b, w, .014, "694651:.9")
        for j, width in enumerate((.042, .07, .114, .148)):
            B(cx + s * (.228 - width / 2), 1.928, height(1.487 + j * .045), width, .016, .047, "694651:.9")
    for z, width, h in [(1.665, .446, .065), (1.982, .249, .055), (2.29, .094, .066), (2.382, .022, .14)]:
        B(cx, 1.926, height(z), width, .016, h * .75, "593c4c:.95")
    for j in range(5):
        B(cx, 1.927, height(1.713 + j * .056), .283 - .043 * j, .014, .013, "805866:.88")

    for i, z in enumerate([1.62, 1.551, 1.424, 1.325, 1.211, 1.297, 1.476, 1.516, 1.655]):
        x = -.67 + (i - 4) * .449
        y = 1.894 - (i % 2) * .035
        B(x, y, (z + 1.03) / 2, .452, .019, z - 1.03,
          ["e4ab86:.95", "e6b492:.95", "fae0aa:1.02"][i % 3])
        for j in range(3):
            B(x, y, z + j * .043, .463 - .085 * j, .021, .046, "526080:.85")
        B(x + .104, y, z + .143, .053, .018, .095, "b67360:.92")
        B(x + .104, y, z + .196, .072, .023, .017, "9e5c55:.85")
        for k in (-1, 0, 1):
            u = x + k * .133
            B(u, y - .016, z + .03, .065, .012, .092, "f3c593:.99")
            B(u, y - .025, z + .031, .042, .009, .063, "4e536c:.9")
            for level in range(int((z - 1.041) / .16)):
                B(u, y - .016, z - .095 - .16 * level, .071, .013, .108,
                  rng.choice(["5d6275:1", "ffcf89:1.23", "595878:.94"]))
        if z > 1.314:
            B(x, y - .021, z - .146, .449, .018, .022, "765563:.93")


def _window():
    r.group("BakeryWoodWindow")
    B(-.67, 1.834, .518, 4.335, .246, 1.036, "346961")
    for x, w in ((-2.782, .274), (1.352, .157)):
        B(x, 1.827, 1.424, w, .255, 2.848, "1e524d")
        B(x, 1.66, 1.402, .062, .08, 2.804, "b87842")
    for x in (-1.566, .11):
        B(x, 1.761, 1.871, .058, .104, 1.67, "224844")
        B(x, 1.707, 1.871, .017, .017, 1.67, "d7904e")
    for z, h, d, c in [(1.04, .091, .299, "8c492d"), (1.095, .031, .308, r.gold),
                        (2.648, .166, .271, "205047"), (2.783, .134, .336, "307369"),
                        (2.859, .04, .377, r.brass), (2.909, .054, .4, "285c53")]:
        B(-.675, 1.779, z, 4.499, d, h, c)

    r.group("BakeryFabricStorefront")
    slope = Matrix.Rotation(radians(24), 3, "X")
    for i in range(15):
        x = -.676 + (i - 7) * .291
        c = "c8332f" if i % 2 == 0 else "ffedbf"
        B(x, 1.486, 2.732, .291, .569, .077, c, slope)
        B(x, 1.24, 2.542, .291, .07, .159, c)
        B(x, 1.24, 2.444, .252, .07, .042, c)
        B(x, 1.24, 2.41, .18, .07, .032, c)


def _croissant(x, y, z, scale):
    for i in range(-3, 4):
        k = abs(i)
        angle = radians(-i * 19)
        w, d, h = (.082 - k * .009) * scale, (.216 - k * .046) * scale, (.168 - k * .038) * scale
        u = x + [0, .068, .117, .144][k] * scale * (-1 if i < 0 else 1)
        v = y + [.054, .035, -.018, -.077][k] * scale
        rot = Matrix.Rotation(angle, 3, "Z")
        B(u, v, z + h / 2, w, d, h, "c56821" if k % 2 else "de8432", rot)
        B(u, v, z + h + .006, w * .89, d * .75, .022 * scale, "ffbe56", rot)


def _boule(x, y, z, scale):
    for j, (w, h, c) in enumerate(((.399, .053, "ba5723"), (.44, .083, "db7624"),
                                  (.38, .077, "ef8b31"), (.277, .042, "ffc16a"))):
        B(x, y, z + ([0, .053, .136, .213][j] + h * .5) * scale, w * scale, .743 * w * scale, h * scale, c)
    for j in (-1, 0, 1):
        B(x + .072 * j * scale, y, z + .26 * scale, .029 * scale, .176 * scale, .013,
          "ffe0a2", Matrix.Rotation(radians(-21), 3, "Z"))


def _pastries():
    r.group("BakeryWoodCounter")
    B(-.644, 1.449, .484, 3.901, .573, .871, "184642")
    for x in (-2.122, -1.138, -.154, .83):
        B(x, 1.167, .487, .891, .108, .678, "386756")
        B(x, 1.12, .487, .828, .044, .607, "245851")
        B(x, 1.101, .507, .041, .018, .237, r.gold)
        for i in range(3):
            for s in (-1, 1):
                B(x + s * .054, 1.101, .473 + i * .058, .034, .019, .107,
                  r.gold, Matrix.Rotation(radians(43 * s), 3, "Y"))
    for z, h, c in ((.1, .065, r.brass), (.879, .044, r.gold), (.945, .083, "865332")):
        B(-.644, 1.437, z, 3.972, .639, h, c)
    r.group("BakeryCeramicMarble")
    B(-.644, 1.444, 1.014, 3.983, .681, .067, "ffe2ae")
    for x in (-1.351, -.304, .727):
        B(x, 1.411, 1.066, .967, .529, .038, "733d27")
        B(x, 1.412, 1.088, .914, .481, .019, "f7dba4")
    r.group("BakeryPastries")
    for i in range(3):
        for j in range(2):
            _croissant(-1.351 + (i - 1) * .301, 1.292 + j * .225, 1.098, .827)
    for i in range(3):
        for j in range(2):
            x, y = -.304 + (i - 1) * .286, 1.297 + .222 * j
            for z, w, h, c in ((1.129, .208, .062, "a94c27"), (1.171, .18, .031, "fff1cf"),
                               (1.202, .157, .036, "fff9df"), (1.247, .077, .064, "eb3832")):
                B(x, y, z, w, .868 * w, h, c)
            B(x, y, 1.287, .056, .056, .022, "51813a")
    _boule(.496, 1.431, 1.098, .944)
    _boule(.945, 1.347, 1.098, .848)
    r.group("BakerySteam", (.945, 1.347, 1.319), bev=0)
    B(-.022, 0, .057, .028, .023, .068, "e4caba")
    B(.009, .002, .142, .032, .027, .067, "f0ddd2")
    B(-.014, .003, .224, .024, .023, .044, "f2e5df")


def _oven():
    rng = Random(23)
    r.group("BakeryMasonry", (2.12, 1.57, 0))
    B(0, .121, 1.389, 1.606, .574, 2.778, "b56b49")
    # Stagger the joints between courses. The arch is a separate inset in front.
    for j in range(16):
        for i in range(-1, 5):
            x = -.799 + (i + .5 * (j % 2)) * .32
            start, end = max(-.799, x), min(.799, x + .32)
            if end > start:
                B((start + end) / 2, -.188, .089 + j * .172, end - start - .014, .087, .158,
                  rng.choice(["ad4829", "bf5431", "c66338", "ba4d30", "cb6240"]))
    for z, h, d, c in [(.119, .189, .714, "803628"), (.878, .122, .758, "984224"),
                        (.977, .085, .879, "e0a267"), (2.373, .047, .75, "82402b"),
                        (2.766, .098, .775, "88412c"), (2.848, .065, .822, "da924f"),
                        (2.905, .049, .842, "522d2c")]:
        B(0, 0, z, 1.647, d, h, c)
    B(0, -.244, .493, 1.167, .118, .578, "562a23")
    for j in range(3):
        for i in range(5 - j):
            x = .208 * (i - (4 - j) / 2)
            B(x, -.269, .312 + .171 * j, .197, .193, .162, "7f3f26")
            B(x, -.369, .312 + .171 * j, .153, .022, .118, "d48b4b")
            B(x, -.384, .312 + .171 * j, .075, .017, .059, "a95c32")
    for i, (z, w, h) in enumerate([(1.316, 1.023, .604), (1.665, .901, .132),
                                   (1.778, .735, .102), (1.858, .492, .082)]):
        B(0, -.263, z, w + .295, .128, h + .198, "e6ad71")
        B(0, -.336, z, w, .069, h + .007, "422426")
    for s in (-1, 1):
        for j in range(4):
            B(s * .585, -.339, 1.13 + .178 * j, .141, .058, .162, "f3c68b")
        for j in range(3):
            B(s * [.491, .363, .208][j], -.344, [1.764, 1.871, 1.945][j],
              .159, .076, .16, "ffd097", Matrix.Rotation(radians(s * (50 - j * 15)), 3, "Y"))
    B(0, -.348, 1.985, .191, .105, .202, "ffcc84")
    r.group("BakeryGlowHearth", (2.12, 1.182, 1.043))
    for j in range(4):
        B(0, .009, .063 + .123 * j, .943 - .057 * j, .015, .125,
          ["ff8731:1.75", "fb5423:1.44", "cd321c:.91", "8f291c:.64"][j])
    for i, height in enumerate([.289, .396, .201, .372, .487, .326, .244, .359, .268]):
        x = .096 * (i - 4)
        B(x, -.012, height * .47, .094, .014, height * .94, "ff8829:1.91")
        B(x + .012, -.012, height, .048, .014, .085, "ff9f3f:1.95")
        B(x, -.031, height * .298, .072, .023, height * .579, "ffd269:2.72")
    r.group("BakeryMetalGrate")
    for z in (1.089, 1.208):
        B(2.12, 1.116, z, 1.005, .045, .029, "512c25")
    for i in range(6):
        B(2.12 + (i - 2.5) * .182, 1.118, 1.156, .031, .047, .25, "432620")
    # A cast wheat sheaf in the lintel.
    B(2.12, 1.305, 2.478, .04, .056, .319, r.gold)
    for s in (-1, 1):
        for i in range(3):
            B(2.12 + s * .081, 1.292, 2.411 + i * .092, .058, .047, .171,
              "ffb95a", Matrix.Rotation(radians(47 * s), 3, "Y"))


def _breads():
    wall = r.group("BakeryWoodShelves", (-2.835, -.018, 0), pi / 2)
    B(0, .025, 1.439, 3.87, .204, 2.878, "a86941")
    for i in range(19):
        B((i - 9) * .192, -.084, 1.409, .181, .055, 2.818, "a55c36" if i % 2 else "b86a3b")
    for x in (-1.797, -.252, 1.474):
        B(x, -.249, 1.425, .103, .384, 2.85, "254f46")
    for z, h, c in [(.068, .136, "386158"), (.784, .097, "35645a"), (1.427, .067, "71412b"),
                     (2.079, .066, "71412b"), (2.773, .101, "34665d"), (2.877, .101, "214d43")]:
        B(-.127, -.279, z, 3.527, .43, h, c)
        B(-.127, -.491, z + .018, 3.528, .025, .024, r.brass)
    B(-.125, -.315, .419, 3.324, .286, .694, "20483f")
    for i in range(4):
        x = -.135 + .793 * (i - 1.5)
        B(x, -.462, .405, .731, .036, .569, "326154")
        B(x, -.491, .646, .175, .035, .042, r.brass)
    r.group("BakeryBaguettes", base=wall)
    for row in (0, 1):
        for i in range(7):
            x = -1.636 + i * .195 if row == 0 else -.031 + i * .205
            z = .839 if row == 0 else 1.467
            tilt = Matrix.Rotation(radians(11), 3, "X")
            B(x, -.295, z + .269, .149, .145, .49, "d57a27", tilt)
            B(x, -.344, z + .516, .122, .13, .071, "ffa638", tilt)
            for k in range(3):
                B(x, -.344 - k * .023, z + .154 + k * .116, .114, .044, .032,
                  "ffe39b", Matrix.Rotation(radians(-23), 3, "Y"))
    for j in range(2):
        for i in range(3):
            _boule(.06 + i * .53, -.291, .836 + j * .231, .912)
            _boule(-1.492 + i * .474, -.293, 1.466 + j * .231, .912)
    r.group("BakeryCeramicJars", base=wall)
    for i in range(7):
        x = -1.502 + i * .452
        h = .413 if i % 2 == 0 else .312
        B(x, -.3, 2.114 + h / 2, .308, .277, h, "ffdfa4" if i % 2 == 0 else "4d9281")
        B(x, -.3, 2.136 + h, .33, .29, .052, "996045")
        B(x, -.3, 2.184 + h, .083, .079, .061, r.gold)
        B(x, -.443, 2.111 + h / 2, .147, .023, .112, "c9643a" if i % 2 == 0 else "ffdc94")


def _flowers():
    r.group("BakeryCeramicPitcher", (-2.212, 1.423, 1.048))
    B(0, 0, .144, .265, .252, .288, "79a49c")
    B(0, 0, .316, .19, .18, .092, "a3cec0")
    B(0, 0, .382, .224, .198, .049, "ffe0a6")
    B(-.192, 0, .209, .134, .052, .041, "a3cec0")
    B(-.192, 0, .083, .134, .052, .041, "a3cec0")
    B(-.244, 0, .146, .045, .052, .136, "a3cec0")
    r.group("BakeryPlantFlowers", (-2.212, 1.423, 1.421))
    for i, (x, y, z) in enumerate([(-.186, .018, .147), (-.109, .053, .304),
                                   (.069, .003, .233), (.203, .052, .142), (-.036, -.115, .108)]):
        r.bar((0, 0, -.04), (x, y, z), .017, .017, "497930")
        B(x, y, z, .168, .083, .084, "ffb425" if i % 2 else "ffef9a")
        B(x, y, z, .084, .083, .168, "ffb425" if i % 2 else "ffef9a")
        B(x, y - .053, z, .072, .037, .073, "9e401e")
    r.group("BakeryGlowOpal", (-2.23, 1.345, 1.992))
    B(0, 0, .434, .018, .019, .548, "543122")
    B(0, 0, .188, .091, .093, .102, r.brass)
    for i, d in enumerate((.192, .268, .328, .268, .192)):
        B(0, 0, (i - 2) * .056, d, d, .056, "ffda91:1.9")
    B(0, 0, -.147, .136, .136, .033, r.gold)


def bakery():
    _paris()
    _window()
    _pastries()
    _oven()
    _breads()
    _flowers()

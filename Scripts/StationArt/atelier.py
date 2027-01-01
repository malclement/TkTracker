"""A painter's attic overlooking a windmill and poppy fields."""

from math import cos, pi, radians, sin
from random import Random

from mathutils import Matrix

import room as r

B = r.B


def floor():
    """Wide, honey-coloured pine planks with occasional knots."""
    rng = Random(137)
    r.group("Floorboards", bev=0)
    B(0, 0, -.024, 5.80, 3.80, .042, "896347")
    for row in range(15):
        y = (row - 7) * .25
        x = -2.9
        while x < 2.899:
            size = min(2.9 - x, 1.724 if x > -2.90 else .516 + .386 * (row % 4))
            B(x + size / 2, y, -.015, size - .006, .243, .03,
              rng.choice(["c08a5e", "c2885b", "c99366", "bc8258", "d0976b", "cb9062"]))
            if size > .59:
                u, v = x + rng.uniform(.26, size - .26), y + rng.uniform(-.054, .054)
                B(u, v, 0, .224, .011, .0005, "ae764d")
                if rng.random() < .38:
                    B(u - .023, v + .019, 0, .065, .027, .0005, "9e6142")
                    B(u + .061, v + .039, 0, .289, .007, .0005, "b67d50")
            x += size


def _fields():
    rng = Random(97)
    r.group("AtelierSky", bev=0)
    cx = -.752
    sky = ["ffdb89", "ffdda4", "ffe5b6", "fff0ca", "ecf0d7", "daebdf", "c4e6e5",
           "afdee9", "9bd4e9", "8bccea", "79bfe3", "6fb5e3", "65abdd", "579cd6"]
    for i, c in enumerate(sky):
        B(cx, 1.997, .981 + i * .135, 3.803, .014, .136, c + ":.86")
    for x, z, w in [(-1.687, 2.161, .784), (-.378, 2.407, .46), (.621, 2.122, .784)]:
        for i, scale in enumerate((1, .71, .35)):
            B(x - .03 * i, 1.977, z + .049 * i, w * scale, .014, .049, "fff6da:1")
        B(x + .126, 1.977, z + .019, .576 * w, .014, .071, "fff6da:1")

    # Offset bands of wooded hills, ripening grain and red flowers.
    for i in range(35):
        x = cx + (i - 17) * .109
        for depth, h, color in [
            (1.956, 1.787 + .087 * cos(i * .331) + .051 * sin(i * .558), "689a91:.84"),
            (1.937, 1.673 + .122 * cos(i * .307 - 2.11), "58865d:.88"),
            (1.916, 1.583 + .069 * sin(i * .405 - 1.1), "ddae49:.93"),
            (1.897, 1.417 + .067 * cos(i * .371), "93aa47:.9"),
        ]:
            B(x, depth, (.939 + h) * .5, .11, .012, h - .939, color)
    for x, z, h in [(-2.234, 1.631, .372), (-2.087, 1.573, .332), (-1.428, 1.571, .289),
                    (.213, 1.616, .286), (.319, 1.635, .39), (.906, 1.609, .237)]:
        for j, width in enumerate((.119, .151, .099, .049)):
            B(x, 1.882, z + (.125 + j * .25) * h, width, .015, .253 * h, "30695e:.87")
    for i in range(13):
        x = cx - .076 + .169 * sin(i * .396)
        B(x, 1.882, 1.59 - i * .048, .057 + .017 * i, .009, .049, "ffe498:.94")
    for i in range(115):
        x = rng.uniform(-2.57, 1.078)
        z = rng.uniform(1.003, 1.391)
        if abs(x - cx) < .202:
            continue
        w = rng.uniform(.023, .056)
        B(x, 1.866, z, w, .009, .73 * w,
          rng.choice(["ea3924:1.04", "ef3926:1.07", "ff5d29:1.08", "fff2c2:1.1", "c22e26:.96"]))

    # Netherlands-style tower mill, its cap just above the turning shaft.
    for i, width in enumerate((.415, .37, .321, .288)):
        B(cx, 1.876, 1.635 + .107 * i, width, .02, .108, "ffebb7:1.02")
    for i, width in enumerate((.427, .346, .241, .123)):
        B(cx, 1.873, 2.031 + i * .043, width, .017, .045, "bc4926:.92")
    B(cx, 1.858, 1.655, .087, .01, .164, "673338:.86")
    for s in (-1, 1):
        B(cx + .081 * s, 1.858, 1.855, .053, .012, .073, "326165:.88")

    r.group("AtelierSails", (cx, 1.846, 1.995), bev=0)
    for i in range(4):
        a = i * pi / 2 + radians(28)
        rotate = Matrix.Rotation(a, 3, "Y")

        def slat(u, v, w, h, color, y=0):
            B(u * cos(a) + v * sin(a), y, v * cos(a) - u * sin(a), w, .009, h, color, rotate)

        slat(0, .219, .034, .44, "542c30:.88")
        slat(.061, .284, .088, .28, "c66732:.95")
        slat(.105, .286, .013, .295, "6c3031:.92", -.01)
        for j in range(5):
            slat(.055, .15 + j * .068, .101, .011, "fbc77e:.97", -.012)
    B(0, -.02, 0, .102, .028, .102, "643737:.95")
    B(0, -.041, 0, .053, .017, .053, "ffd472:1.04")


def _timbers():
    r.group("AtelierWoodAttic")
    B(0, 1.836, .465, 5.858, .232, .93, "b98457")
    B(2.011, 1.854, 1.391, 1.802, .228, 2.782, "ffdfad")
    B(-2.783, 1.853, 1.395, .284, .237, 2.79, "ffe2bb")
    for x in (-2.693, 1.156, 2.83):
        B(x, 1.742, 1.396, .134, .253, 2.792, "955330")
        B(x + .052, 1.614, 1.396, .021, .015, 2.792, "cf8750")
    for x in (-1.602, .109):
        B(x, 1.783, 1.821, .061, .092, 1.781, "774027")
        B(x - .012, 1.73, 1.821, .026, .017, 1.781, "cf8743")
    B(-.745, 1.794, 2.536, 3.801, .083, .043, "975833")
    for z, h, d, c in [(.071, .142, .323, "6f3a2a"), (.88, .091, .314, "9a5131"),
                        (.955, .061, .447, "d88b51"), (2.726, .142, .279, "9e5936"),
                        (2.827, .057, .322, "d78c59"), (2.891, .073, .369, "753a29")]:
        B(0, 1.779, z, 5.917, d, h, c)
    # A shallow roof truss against the rear plane keeps the cutaway unobstructed.
    for sign in (-1, 1):
        r.bar((sign * 2.819, 1.55, 2.007), (sign * 1.609, 1.55, 2.792), .134, .148, "9f562d")
        for t in (.156, .862):
            B(sign * (2.819 - 1.21 * t), 1.474, 2.007 + .785 * t, .055, .04, .055, r.brass)


def _easel():
    r.group("AtelierWoodEasel", (1.956, 1.441, 0))
    for sign in (-1, 1):
        r.bar((sign * .601, -.123, .027), (sign * .13, .008, 1.964), .077, .081, "a76236")
        B(sign * .6, -.115, .034, .119, .144, .068, "62351e")
    r.bar((0, .281, .012), (0, .067, 2.005), .102, .093, "884327")
    B(0, 0, 1.568, .123, .091, 1.915, "be7039")
    B(0, -.075, .741, 1.791, .37, .082, "87422b")
    B(0, -.246, .781, 1.806, .051, .069, "ce8845")
    B(0, -.111, 2.237, .461, .194, .083, "cb7940")
    B(0, -.214, 2.247, .092, .041, .109, r.gold)
    B(0, 0, .339, .994, .064, .071, "864628")
    for i, c in enumerate(["af4121", "efb436", "2e8275", "386195", "faf3d1"]):
        B(-.583 + i * .115, -.264, .824, .099, .062, .034, c)

    # The easel holds a warmer, late-summer study of the very same mill.
    canvas = r.group("AtelierPaperCanvas", (1.956, 1.343, .802), bev=0)
    B(0, 0, .702, 1.689, .094, 1.416, "ffedbe")
    B(0, -.048, .705, 1.588, .017, 1.301, "64b5d3")
    for i, c in enumerate(("ffd87d", "ffc866", "ffac62", "e58552", "dc6d56", "b36072", "855d89", "5a6485")):
        B(0, -.064, .594 + i * .101, 1.58, .013, .102, c)
    for row, w in enumerate((.134, .201, .244, .256, .256, .23, .169, .095)):
        B(-.33, -.082, .902 + row * .032, w, .011, .033, "ffe38d")
    rng = Random(4)
    for i in range(24):
        x = (i - 11.5) * .0658
        for j, (h, c) in enumerate(((.634 + .1 * cos(i * .42), "495f69"),
                                     (.502 + .074 * sin(i * .33), "bd7938"),
                                     (.348 + .079 * cos(i * .42), "667337"))):
            B(x, -.097 - j * .013, (.059 + h) * .5, .066, .012, h - .059, c)
        for k in range(2):
            B(x, -.143, rng.uniform(.089, .286), rng.uniform(.033, .061), .009, .028,
              rng.choice(["f14c2b", "eb4221", "ffb342", "ede29e"]))
    for i in range(7):
        B(.224 - .074 * i + .051 * sin(i * .96), -.153, .499 - .064 * i,
          .057 + .023 * i, .011, .067, "efa74e")
    for i, w in enumerate((.244, .208, .166)):
        B(.194, -.137, .556 + i * .101, w, .016, .102, "ffdf94")
    for i, w in enumerate((.243, .158, .085)):
        B(.194, -.137, .827 + i * .037, w, .016, .038, "9f3628")
    B(.194, -.157, .564, .046, .014, .105, "5e2e2f")
    for i in range(4):
        a = i * pi * .5 + radians(28)
        for dist, w, length in ((.136, .021, .283), (.189, .058, .168)):
            B(.194 + dist * sin(a), -.171, .798 + dist * cos(a),
              w, .013, length, "442d42", Matrix.Rotation(a, 3, "Y"))
    B(.194, -.184, .798, .059, .019, .06, "f9be54")
    return canvas


def _brushes(x, y, z):
    for i, c in enumerate(("b9402c", "286553", "386f95", "e98433", "bf3c47")):
        offset = i - 2
        top = z + (.574 if i % 2 else .521)
        tip = (x + .077 * offset, y + .021 * (i % 2), top)
        r.bar((x + offset * .017, y, z + .119), tip, .018, .018, "b56636")
        r.bar(tip, (tip[0] + .011 * offset, tip[1], top + .057), .035, .024, r.brass)
        r.bar((tip[0] + .011 * offset, tip[1], top + .057),
              (tip[0] + .023 * offset, tip[1], top + .128), .044, .028, c)


def _worktop():
    r.group("AtelierWoodChest", (-.859, 1.435, 0))
    B(0, .031, .431, 3.405, .493, .762, "713928")
    B(0, 0, .817, 3.489, .622, .088, "ac6036")
    B(0, -.014, .879, 3.518, .657, .035, "d88c54")
    for bay in range(3):
        x = (bay - 1) * 1.123
        for row in range(4):
            z = .167 + .174 * row
            B(x, -.231, z, 1.089, .087, .154, "ae5b37" if row % 2 else "b96639")
            for s in (-1, 1):
                B(x + .333 * s, -.294, z, .124, .055, .043, "713326")
                B(x + .333 * s, -.325, z, .119, .016, .043, r.brass)
            B(x, -.285, z, .226, .022, .078, "804027")
            B(x, -.301, z, .179, .012, .043, "ffde95")

    r.group("AtelierCeramicPots")
    for x, y, c in ((-1.785, 1.358, "486779"), (.567, 1.362, "32766e")):
        B(x, y, 1.032, .245, .237, .271, c)
        B(x, y, 1.161, .267, .253, .045, "ffe9bd")
        B(x, y, 1.184, .222, .205, .012, "573623")
    for i, c in enumerate(("d24625", "e6a438", "50864e", "217899", "53476f")):
        x = -1.339 + .211 * i
        B(x, 1.345, .991, .172, .179, .189, "e3d3ad")
        B(x, 1.345, .997, .18, .185, .091, c)
        B(x, 1.345, 1.101, .186, .19, .035, c)
    r.group("AtelierWoodBrushes")
    _brushes(-1.785, 1.358, .897)
    _brushes(.567, 1.362, .897)
    r.group("AtelierPaperPads")
    for i, c in enumerate(("497875", "ac4f2c", "d49a53")):
        B(-.039, 1.328, .932 + i * .079, .567, .385, .064, "ffebbb")
        B(-.039, 1.328, .969 + i * .079, .593, .391, .016, c)


def _flowers():
    r.group("AtelierCeramicVase", (-2.27, 1.412, .898))
    for z, h, w, c in ((.049, .098, .258, "28608c"), (.178, .154, .309, "2f6694"),
                       (.279, .062, .284, "3b80a6"), (.347, .078, .172, "346696"),
                       (.404, .044, .218, "f3e5b3")):
        B(0, 0, z, w, w, h, c)
    r.group("AtelierPlantSunflowers", (-2.27, 1.412, 1.29))
    for i, (x, y, z) in enumerate([(-.221, .059, .301), (.027, .045, .468),
                                   (.196, .023, .287), (-.069, -.087, .209)]):
        r.bar((0, 0, -.024), (x, y, z), .026, .024, "497333")
        B(x * .69, y - .018, z * .522, .154, .057, .074, "689343",
          Matrix.Rotation(radians(36 if i % 2 else -36), 3, "Y"))
        for j in range(8):
            a = j * pi / 4
            B(x + sin(a) * .094, y, z + cos(a) * .094, .061, .043, .091,
              "ffb517" if (i + j) % 2 else "ffda35", Matrix.Rotation(a, 3, "Y"))
        B(x, y - .027, z, .127, .043, .123, "71331c")
        B(x, y - .055, z, .079, .019, .073, "a4561f")
    r.group("AtelierGlowShade", (-2.248, 1.329, 2.094))
    B(0, .207, .578, .086, .503, .056, "6b422d")
    B(0, 0, .356, .02, .02, .448, "462c26")
    B(0, 0, .163, .091, .091, .086, r.brass)
    for i, w in enumerate((.157, .244, .333, .415)):
        B(0, 0, .126 - .039 * i, w, w, .041, "397966")
    B(0, 0, .003, .433, .431, .024, "e7aa65")
    B(0, 0, -.028, .374, .374, .037, "ffe49b:1.75")
    B(0, 0, -.068, .129, .129, .068, "fff6c1:2.08")


def _pinboard():
    """Clip studies and colour tests beside a low drying rack."""
    wall = r.group("AtelierWoodGallery", (-2.846, -.031, 0), pi / 2)
    B(0, .022, 1.422, 3.73, .151, 2.844, "f8dca8")
    for x in (-1.799, 1.567):
        B(x, -.068, 1.434, .118, .225, 2.869, "90512f")
    B(0, -.056, 2.873, 3.836, .276, .12, "915024")
    for x in (-1.649, 1.083):
        B(x, -.231, .422, .078, .396, .836, "854729")
    B(-.274, -.084, .417, 2.691, .063, .762, "6c3823")
    for level in range(5):
        B(-.278, -.262, .114 + level * .177, 2.781, .466, .047, "b37140")
    B(-.278, -.266, .868, 2.862, .492, .062, "d58a45")
    r.group("AtelierPaperStudies", base=wall)
    rng = Random(31)
    for level in range(4):
        for pile in range(3):
            x = -.278 + .867 * (pile - 1)
            for k in range(3):
                B(x + rng.uniform(-.041, .041), -.272, .156 + level * .177 + .035 * k,
                  rng.uniform(.604, .794), .344, .034, rng.choice(["e3b46e", "f9d79c", "ffebc1", "c18254"]))
    for s in (-1, 1):
        a = (s * 1.622, -.149, 2.584)
        r.bar(a, (0, -.148, 2.378), .019, .021, "9e6938")
    for i, (x, height, c) in enumerate([(-1.231, 2.531, "488495"), (-.409, 2.426, "bb4f38"),
                                        (.393, 2.421, "508765"), (1.145, 2.529, "e59b3c")]):
        B(x, -.141, height - .379, .702, .043, .758, "fff1c8")
        B(x, -.173, height - .365, .601, .037, .594, c)
        B(x, -.191, height, .062, .061, .154, "c48042")
        B(x - .099, -.202, height - .224, .155, .025, .132, "ffd179")
        for j in range(10):
            h = .232 + .094 * sin((i + 1) * .35 + j * .56)
            u = x + (j - 4.5) * .059
            B(u, -.211, height - .661 + h / 2, .059, .016, h, "294a4d")
            B(u, -.227, height - .661 + h / 4, .059, .016, h / 2, "47827f" if i % 2 else "df833c")
    for i, c in enumerate(("efe6b8", "436c7d", "a1492d", "ebae69")):
        x = -1.248 + i * .44
        B(x, -.235, 1.192, .378, .094, .578, "78452a")
        B(x, -.288, 1.192, .321, .037, .522, c)
        B(x, -.312, 1.192, .215, .021, .291, "ffa64c" if i % 2 else "437f78")


def atelier():
    _fields()
    _timbers()
    _easel()
    _worktop()
    _flowers()
    _pinboard()

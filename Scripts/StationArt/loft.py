"""Rain on the windows of a small apartment, after office hours."""

from math import pi, radians, sqrt
from random import Random

from mathutils import Matrix

import room as r

B = r.B


def floor():
    """Long oak boards in a staggered three-course pattern."""
    r.group("Floorboards", bev=0)
    rng = Random(87)
    B(0, 0, -.024, 5.80, 3.80, .042, "5d3331")
    for row in range(20):
        y = (row - 9.5) * .19
        x = -2.9
        while x < 2.899:
            size = min(2.9 - x, (1 + row % 3) * .48 if x == -2.9 else 1.44)
            tone = rng.choice(["a66043", "ab674e", "b56c4b", "b36b4d", "b97153", "ae6241"])
            B(x + size / 2, y, -.015, size - .006, .185, .03, tone)
            if size > .65:
                for dy in (-.052, .045):
                    B(x + rng.uniform(.22, size - .22), y + dy, 0, rng.uniform(.09, .34), .007,
                      .0005, rng.choice(["9a5841", "c17c55"]))
            x += size


def _apartments():
    """A second street behind the nearer, individually lit façades."""
    rng = Random(91)
    r.group("LoftSky", bev=0)
    sky = ["a39fc6", "9096c1", "8292bc", "7083b1", "6278a8", "596ca1", "4f6499", "465a91",
           "405488", "394e82", "33497a", "304373", "2c3c6b", "293762", "25345b", "213057"]
    for i, c in enumerate(sky):
        B(0, 1.987, 1.154 + .099 * i, 3.61, .016, .10, c + ":.95")
    for i in range(21):
        x = (i - 10) * .173
        top = rng.uniform(1.75, 2.29)
        B(x, 1.962, (1.11 + top) / 2, .174, .016, top - 1.11, "3a5079:.85")
        if i % 4 == 2:
            B(x, 1.961, top + .059, .048, .015, .118, "3a5079:.85")
        for j in range(4):
            B(x + rng.choice((-.044, .044)), 1.946, top - .052 - j * .075,
              .022, .007, .025, rng.choice(["ffb576:1.04", "87b8e4:.91"]))
    for i, (x, width, top) in enumerate([(-1.555, .5, 2.28), (-1.015, .58, 1.825),
                                        (-.514, .422, 2.084), (.182, .67, 1.604),
                                        (.774, .516, 1.948), (1.42, .78, 2.391)]):
        y = 1.917 - .025 * (i % 2)
        B(x, y, (1.11 + top) / 2, width + .002, .018, top - 1.11,
          ["2c3858:.93", "27385a:.86", "202d4d:.92"][i % 3])
        B(x, y - .004, top, width + .026, .027, .037, "182542:.88")
        B(x + width * .23, y, top + .053, .088, .014, .083, "243052:.91")
        cols = int(width / .128)
        for row in range(int((top - 1.1) / .163)):
            z = top - .108 - .163 * row
            for col in range(cols):
                u = x + (col - (cols - 1) / 2) * (width - .052) / cols
                c = rng.choice(["17233e:.9", "182341:.8", "382f4f:.88", "ffb260:1.36",
                                "ffe2a6:1.48", "75afdc:1.04", "ec945b:1.05"])
                B(u, y - .014, z, .068, .006, .092, c)
                if c[0] == "f":
                    B(u, y - .019, z + .018, .072, .005, .012, "8c5657:.94")
            if i in (0, 4, 5):
                B(x, y - .015, z - .061, width, .018, .016, "132440:.91")
    # Quiet wet highlights on the glass in front of both layers of buildings.
    slope = Matrix.Rotation(radians(13), 3, "Y")
    for i in range(76):
        x, z = rng.uniform(-1.75, 1.75), rng.uniform(1.2, 2.643)
        h = rng.uniform(.036, .107) if i % 3 else .018
        B(x, 1.85, z, .009, .008, h, "7399c2:.98" if i % 4 else "a4c6ea:1.07", slope)


def _walls():
    r.group("LoftWoodWindow")
    B(0, 1.843, .565, 5.84, .19, 1.13, "ad7861")
    for side in (-1, 1):
        B(side * 2.357, 1.845, 1.408, 1.156, .214, 2.816, "e0b48d")
        B(side * 2.88, 1.81, 1.435, .105, .29, 2.87, "784433")
        B(side * 1.784, 1.788, 1.92, .109, .211, 1.612, "6e3935")
        B(side * .766, 1.803, 1.92, .06, .081, 1.612, "322b3b")
        B(side * .752, 1.755, 1.92, .015, .016, 1.612, "99695d")
    B(0, 1.803, 2.36, 3.591, .084, .048, "392d37")
    for z, h, d, c in [(.081, .162, .314, "723c36"), (1.071, .105, .3, "6e3531"),
                        (1.141, .065, .448, "b56a42"), (2.727, .069, .297, "743e32"),
                        (2.803, .088, .303, "ca916a"), (2.891, .088, .365, "824736")]:
        B(0, 1.794, z, 5.924, d, h, c)

    r.group("LoftFabricCurtains")
    B(0, 1.543, 2.768, 4.785, .043, .048, r.brass)
    for s in (-1, 1):
        B(s * 2.421, 1.543, 2.768, .074, .089, .096, r.gold)
        for i in range(7):
            x = s * (1.684 + i * .093)
            y = 1.57 + .05 * (i % 2)
            drop = 2.59 - .035 * (i % 3)
            B(x, y, 2.731 - drop / 2, .101, .067, drop, "486976" if i % 2 else "6f96a1")
            B(x, y - .021, 2.728 - drop + .067, .099, .035, .035, "a9b5b4")
            B(x, 1.55, 2.744, .033, .063, .093, "925b42")


def _sofa():
    r.group("LoftWoodFeet")
    for x in (-1.408, 1.408):
        for y in (1.19, 1.67):
            B(x, y, .103, .093, .107, .206, "673331")
    r.group("LoftFabricSofa")
    B(0, 1.432, .257, 3.085, .601, .228, "ac4029")
    B(0, 1.432, .343, 3.113, .633, .064, "d56137")
    B(0, 1.678, .698, 3.065, .149, .714, "ad4024")
    for i in range(3):
        x = (i - 1) * .895
        B(x, 1.359, .449, .88, .484, .154, "e16a35")
        B(x, 1.352, .502, .868, .478, .077, "ef7b40")
        B(x, 1.105, .472, .844, .012, .017, "ff9950")
        B(x, 1.62, .795, .88, .225, .519, "d95830")
        B(x, 1.623, 1.056, .855, .183, .041, "ec6a35")
        for dx in (-.204, .204):
            B(x + dx, 1.504, .823, .044, .019, .042, "b24227")
    for side in (-1, 1):
        B(side * 1.458, 1.433, .526, .213, .624, .438, "d95931")
        B(side * 1.458, 1.437, .763, .197, .598, .069, "ec703d")
        B(side * 1.458, 1.127, .736, .182, .019, .024, "ff9350")

    r.group("LoftFabricPillows")
    for s, base, trim in [(-1, "23777a", "71bfaa"), (1, "ffe2ae", "d38644")]:
        # Rotating the piping and the inset together keeps the seams registered.
        turn = Matrix.Rotation(-s * radians(13), 3, "Y")

        def patch(dx, dy, dz, w, d, h, c):
            p = turn @ r.Vector((dx, dy, dz))
            B(p.x + s * 1.048, p.y + 1.459, p.z + .791, w, d, h, c, turn)

        patch(0, 0, 0, .48, .171, .448, base)
        patch(0, -.025, 0, .421, .17, .501, base)
        for sign in (-1, 1):
            patch(.165 * sign, -.114, 0, .022, .019, .48, trim)
        for i in range(-2, 3):
            patch(0, -.12, .044 * i, (.025 + .041 * (2 - abs(i))) * 2, .019, .043, trim)
    # Stripes wrap around the seat lip, then split into short tassels.
    r.group("LoftFabricThrow")
    for i, c in enumerate(["225463", "388890", "ffe5ac", "489ea1", "397988", "489ea1", "ffe5ac", "225463"]):
        x = .413 + i * .064
        h = .217 + .013 * (i % 3)
        B(x, 1.298, .557, .064, .39, .03, c)
        B(x, 1.111, .55 - h / 2, .064, .022, h, c)
        B(x, 1.111, .55 - h, .064, .029, .036, "ffc773")
        for dx in (-.016, .016):
            B(x + dx, 1.111, .519 - h, .014, .023, .044, "ffdfb6")


def _cat():
    """A sleeping cream tabby, facing the cutaway rather than the window."""
    r.group("LoftFabricCat", (-.555, 1.3, .541))
    B(-.048, .031, .115, .536, .28, .208, "ffcf89")
    B(-.068, .049, .211, .433, .215, .071, "ffa358")
    for x in (-.217, -.113, -.009):
        B(x, .033, .251, .044, .146, .013, "b85b39")
    B(-.221, -.118, .068, .198, .099, .121, "f99347")
    B(-.086, -.143, .054, .203, .068, .096, "ffd79c")
    for x in (-.263, -.187, -.118):
        B(x, -.17, .08, .022, .014, .057, "ca6638")
    B(.144, -.039, .135, .249, .197, .212, "fff0cf")
    B(.193, -.039, .219, .152, .201, .056, "f89a51")
    for s in (-1, 1):
        x = .144 + .08 * s
        B(x, -.062, .266, .087, .108, .085, "ffab63")
        B(x + s * .017, -.056, .314, .053, .091, .043, "ffb066")
        B(x, -.122, .261, .043, .016, .043, "ee9480")
        B(.144 + s * .062, -.144, .136, .047, .015, .014, "422737")
        B(.144 + s * .081, -.149, .147, .012, .014, .014, "422737")
        B(.144 + s * .054, -.142, .039, .093, .094, .061, "ffe9c2")
    B(.144, -.146, .107, .029, .021, .021, "da7769")


def _lamps():
    r.group("LoftGlowStand", (-1.922, 1.47, 0))
    B(0, 0, .042, .369, .354, .084, "733831")
    B(0, 0, .086, .249, .223, .041, r.brass)
    B(0, 0, .848, .037, .037, 1.533, r.brass)
    for i in range(5):
        d = .538 - .042 * i
        B(0, 0, 1.456 + .074 * i, d, d * .8, .075, "ffd58a:1.93")
    for z, d in ((1.418, .556), (1.794, .392)):
        B(0, 0, z, d, d * .8, .021, "de8946")
    B(.148, -.083, 1.292, .008, .008, .249, r.gold)
    B(.148, -.083, 1.164, .023, .022, .043, r.brass)

    r.group("LoftGlowTable", (-2.552, -1.10, 0))
    B(0, 0, .953, .18, .179, .099, "99604a")
    B(0, 0, 1.025, .09, .087, .083, r.brass)
    for i, d in enumerate([.19, .26, .286, .257, .178]):
        B(0, 0, 1.047 + .04 * i, d, d, .041, "ffad69:2.08")


def _plant():
    r.group("LoftPot", (2.345, 1.443, 0))
    for z, d, h, c in [(.061, .404, .122, "8b5a44"), (.189, .493, .147, "f2bd84"),
                        (.346, .552, .176, "f2bd84"), (.452, .605, .052, "ffdda7"),
                        (.481, .512, .019, "593436")]:
        B(0, 0, z, d, d * .939, h, c)
    B(0, -.264, .33, .525, .045, .05, "ac5d44")
    r.group("LoftPlant", (2.345, 1.443, 0))
    for i, (x, y, z) in enumerate([(-.38, .099, .958), (.361, .037, 1.17), (-.235, -.116, 1.281),
                                   (.32, -.095, 1.59), (-.348, .034, 1.745), (.15, .043, 1.955),
                                   (-.04, .124, 2.235), (.049, -.149, .901)]):
        sign = 1 if x > 0 else -1
        r.bar((0, 0, .468), (x * .66, y, z), .028, .028, "447346")
        color = ["538c4b", "368664", "6fa844", "28785b"][i % 4]
        for j, width in enumerate((.113, .202, .24, .24, .17, .09)):
            B(x * .66 + sign * .052 * j, y, z + [.0, .055, .074, .068, .039, -.012][j],
              .053, width, width * .705, color)
            B(x * .66 + sign * .052 * j, y - width * .5, z + [.0, .055, .074, .068, .039, -.012][j],
              .053, .009, .021, "9dbe5b")


def _gallery():
    """The wall returns along local X. The front of the shelf is local -Y."""
    wall = r.group("LoftWoodGallery", (-2.823, -.061, 0), pi / 2)
    B(0, .029, 1.418, 3.75, .158, 2.836, "ecc397")
    B(0, -.009, 2.876, 3.833, .249, .112, "8c5238")
    B(-1.834, -.024, 1.43, .112, .246, 2.861, "814636")
    B(0, -.058, .07, 3.722, .138, .14, "8c4a34")
    for x in (-1.453, -.087, 1.247):
        B(x, -.24, .085, .087, .245, .17, "65352b")
    B(-.103, -.092, .509, 2.917, .085, .741, "633432")
    for x in (-1.529, -.752, .018, .633, 1.316):
        B(x, -.309, .518, .054, .344, .741, "945438")
    for z in (.153, .512, .875):
        B(-.106, -.279, z, 2.912, .437, .058, "b56b44")

    rng = Random(556)
    r.group("LoftPaperBooks", base=wall)
    for row in range(2):
        for slot, (a, b) in enumerate([(-1.49, -.785), (-.711, -.031), (.05, .6), (.669, 1.278)]):
            z = .182 + .36 * row
            if (slot + row * 2) % 4 == 2:
                for i in range(4):
                    B((a + b) / 2, -.312, z + .036 + i * .067, .41 - i * .027, .27, .053, rng.choice(r.bookcols))
                    B((a + b) / 2, -.313, z + .037 + i * .067, .404 - i * .027, .279, .031, "f3d9ac")
                continue
            x = a
            while x < b - .038:
                w = min(rng.uniform(.042, .089), b - x)
                h = rng.uniform(.194, .292)
                B(x + w / 2, -.312, z + h / 2, w - .005, .264, h, rng.choice(r.bookcols))
                if w > .057:
                    B(x + w / 2, -.449, z + h - .059, w - .005, .013, .018, "f2b66f")
                x += w

    r.group("LoftPaperPrint", base=wall)
    B(-.652, -.088, 1.986, 1.485, .073, 1.251, "73422e")
    B(-.652, -.136, 1.986, 1.388, .041, 1.169, "ffedca")
    B(-.652, -.163, 1.986, 1.198, .021, .972, "f7bb8e")
    # A hand-cut sun above layered hills.
    for i in range(-6, 7):
        B(-.807, -.18, 2.131 + i * .036, .072 * round(sqrt(6.5 ** 2 - i * i)), .013, .036, "dd5940")
    for j, heights in enumerate([[7, 8, 8, 7, 6, 5, 4, 5, 6, 6, 7, 8, 9, 10, 10, 9],
                                 [5, 6, 6, 6, 7, 7, 6, 5, 4, 4, 3, 3, 3, 4, 4, 5],
                                 [3, 2, 2, 2, 2, 2, 2, 3, 3, 4, 5, 5, 6, 6, 6, 5]]):
        for i, h in enumerate(heights):
            B(-.652 + (i - 7.5) * .074, -.193 - j * .016, 1.5 + .025 * h,
              .074, .015, .05 * h, ["a05b49", "446f69", "224957"][j])

    r.group("LoftPaperPhotos", base=wall)
    for i, (x, y, z, s) in enumerate([(.664, -.094, 2.24, .68), (.472, -.094, 1.611, .383),
                                       (.961, -.094, 1.663, .449), (-.191, -.323, 1.108, .404)]):
        B(x, y, z, .888 * s, .072, s, "67362f")
        B(x, y - .045, z, .77 * s, .036, .876 * s, "ffedce")
        B(x, y - .071, z + .041 * s, .658 * s, .018, .668 * s, ["6baab1", "ef8b55", "ad6685", "79936e"][i])
        for sign in (-1, 1):
            u = x + s * sign * .143
            B(u, y - .085, z - .178 * s, s * .276, .018, s * .216, "da7045" if sign == 1 else "37466a")
            B(u, y - .088, z + .034 * s, .217 * s, .019, .236 * s, "ffd499" if sign == 1 else "b86c4d")
            B(u, y - .089, z + .154 * s, .238 * s, .025, .097 * s, "482e32")
            for dx in (-.058, .058):
                B(u + dx * s, y - .105, z + .035 * s, .033 * s, .014, .042 * s, "311e30")


def loft():
    _apartments()
    _walls()
    _sofa()
    _cat()
    _gallery()
    _lamps()
    _plant()

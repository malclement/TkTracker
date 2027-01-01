"""Reading corner and espresso bar, joined to the east edge of any Workshop."""

from math import radians
from random import Random

from mathutils import Matrix

import room as r

B = r.B


def _platform():
    """Continue the common plinth and keep the original brass edge as a threshold."""
    r.group("AnnexPlinth")
    for x, z, width, depth, h, color in [
        (3.99, -.17, 2.12, 3.80, .26, "202a41"),
        (3.9975, -.235, 2.135, 3.83, .038, r.brass),
        (4.01, -.068, 2.15, 3.87, .08, "58322e"),
    ]:
        B(x, 0, z, width, depth, h, color)
    for s in (-1, 1):
        B(4.015, s * 1.9, -.006, 2.15, .065, .044, r.brass)
    B(5.05, 0, -.006, .065, 3.8, .044, r.brass)

    rng = Random(63)
    r.group("AnnexFloor", bev=0)
    B(3.99, 0, -.025, 2.12, 3.8, .044, "633528")
    for i in range(12):
        x = 2.93 + (i + .5) * 2.12 / 12
        y = -1.9
        while y < 1.899:
            size = min(1.9 - y, 1.15 if y > -1.9 else .32 + .314 * (i % 3))
            B(x, y + size / 2, -.014, .172, size - .006, .028,
              rng.choice(["a75c3a", "bd754c", "b57145", "bf8058", "bc7449", "b26941"]))
            if size > .38:
                B(x + rng.uniform(-.05, .05), y + size / 2, 0, .009, .18, .0005, "a15d3b")
            y += size


def _library():
    rng = Random(44)
    r.group("AnnexWoodStacks")
    B(4.018, 1.844, 1.44, 2.115, .214, 2.88, "66392d")
    B(4.014, 1.779, 2.885, 2.145, .372, .105, "8c4c30")
    B(4.014, 1.72, 2.813, 2.145, .328, .048, r.brass)
    for x in (3.034, 4.99):
        B(x, 1.726, 1.4, .124, .258, 2.8, "87422b")
        B(x, 1.589, 1.4, .048, .026, 2.8, "c8804f")
    B(4.014, 1.57, 2.108, 1.966, .41, .083, "a95c32")
    B(4.014, 1.361, 2.111, 1.979, .032, .027, "dc9151")
    B(4.014, 1.597, 2.756, 1.961, .365, .078, "a45d39")
    for x in (3.645, 4.372):
        B(x, 1.573, 2.437, .047, .355, .586, "9e5737")
    r.group("AnnexPaperStacks")
    for a, b in ((3.104, 3.609), (3.685, 4.333), (4.406, 4.909)):
        x = a
        while x < b - .041:
            w = min(rng.uniform(.064, .117), b - x)
            h = rng.uniform(.353, .523)
            y = rng.uniform(1.406, 1.439)
            B(x + w * .5, y + .14, 2.151 + h * .5, w - .005, .28, h,
              rng.choice(["476578", "e49c53", "cb5035", "29565b", "5a9692", "7a4545", "edc089"]))
            B(x + w * .5, y + .14, 2.151 + h, w - .024, .242, .006, "f3d9ac")
            for z in (2.208, 2.073 + h):
                B(x + w * .5, y - .005, z, w - .019, .011, .016, "f5b668")
            x += w

    # A running bond of glazed jade tiles sits between the millwork and the shelf.
    r.group("AnnexTile")
    B(4.01, 1.695, 1.51, 1.85, .087, 1.104, "7da597")
    for row in range(8):
        for i in range(-1, 8):
            x = 3.093 + .23 * (i + .5 * (row % 2))
            left, right = max(3.093, x), min(4.925, x + .23)
            if right > left:
                B((left + right) * .5, 1.642, 1.018 + .138 * row, right - left - .009, .03, .127,
                  rng.choice(["205859", "2e6a62", "30716a", "245c5b", "30716a", "32756a"]))


def _counter():
    r.group("AnnexWoodCounter")
    B(4.014, 1.452, .085, 1.863, .513, .167, "5c3025")
    B(4.014, 1.443, .509, 1.981, .56, .782, "763c2a")
    B(4.014, 1.415, .904, 2.033, .677, .108, "da9665")
    B(4.014, 1.407, .964, 2.06, .703, .032, "f0bb80")
    for i in range(4):
        x = 4.014 + (i - 1.5) * .485
        B(x, 1.143, .488, .467, .058, .676, "a85632")
        B(x, 1.11, .488, .372, .035, .568, "874027")
        for j in range(5):
            B(x + (j - 2) * .074, 1.093, .488, .055, .029, .564, "ad5e34")
        B(x + (.145 if i % 2 == 0 else -.145), 1.051, .713, .055, .086, .057, r.gold)


def _cup(x, y, z, color, side=1, filled=False):
    """The rim lies at z + 0.145. The cup and its handle share the same glaze."""
    B(x, y, z + .018, .12, .114, .036, color)
    B(x, y, z + .078, .154, .143, .107, color)
    B(x, y, z + .135, .166, .154, .019, color)
    B(x, y, z + .145, .132, .122, .004, "65352b" if filled else "72463c")
    for h in (.05, .113):
        B(x + side * .106, y, z + h, .066, .034, .023, color)
    B(x + side * .136, y, z + .081, .023, .034, .081, color)
    if filled:
        B(x + .018, y - .009, z + .148, .051, .03, .003, "f5bb7e")


def _espresso():
    r.group("AnnexCeramicMachine")
    # Stove-enamel body, recessed brew bay and a stepped pressure gauge.
    B(3.866, 1.502, 1.323, .737, .228, .674, "b43725")
    B(3.866, 1.352, 1.021, .771, .49, .08, "d1452a")
    B(3.866, 1.34, 1.559, .765, .46, .225, "ea4c2b")
    B(3.866, 1.346, 1.688, .709, .425, .048, "ff7846")
    B(3.866, 1.378, 1.248, .583, .031, .379, "452e2e")
    for x in (3.541, 4.191):
        B(x, 1.347, 1.253, .096, .299, .416, "c63c26")
        B(x, 1.104, 1.568, .074, .04, .072, "453236")
    B(3.866, 1.09, 1.59, .184, .044, .115, "512f2d")
    B(3.866, 1.09, 1.59, .133, .044, .178, "512f2d")
    B(3.866, 1.059, 1.59, .143, .024, .093, "fff4d1")
    B(3.866, 1.059, 1.59, .101, .025, .139, "fff4d1")
    r.bar((3.865, 1.04, 1.563), (3.824, 1.04, 1.61), .014, .013, "572b2b")

    r.group("AnnexMetalBrewer")
    B(3.866, 1.229, 1.074, .6, .245, .036, "aeb5bd")
    for i in range(9):
        B(3.866 + (i - 4) * .062, 1.22, 1.094, .023, .187, .007, "40434a")
    for x in (3.731, 4.001):
        B(x, 1.235, 1.429, .18, .158, .068, "c4c8bd")
        B(x, 1.235, 1.376, .098, .103, .061, r.brass)
        B(x, 1.235, 1.322, .034, .044, .053, "af9474")
    B(4.001, 1.075, 1.422, .05, .236, .051, "4c332e")
    r.bar((4.194, 1.177, 1.445), (4.293, 1.177, 1.225), .033, .032, "a4aca8")
    r.group("AnnexGlowPilot")
    for x, c in ((3.676, "f8c059:1.55"), (4.056, "70ffd7:1.5")):
        B(x, 1.096, 1.568, .042, .036, .037, c)

    r.group("AnnexCeramicCups")
    _cup(3.736, 1.219, 1.097, "ffe9bc", -1, True)
    for x, y, z, direction, tones in [
        (3.249, 1.335, .98, 1, ["f6bb48", "2c9b9f", "ee743d"]),
        (3.737, 1.335, 1.713, -1, ["fff0cf"]),
        (3.98, 1.336, 1.713, 1, ["ffd572"]),
    ]:
        for i, tone in enumerate(tones):
            _cup(x, y, z + i * .128, tone, direction)


def _pendants():
    for label, x, z in (("West", 3.325, 2.025), ("East", 4.745, 2.235)):
        r.group("AnnexGlow" + label, (x, 1.13, z))
        B(0, .272, 2.865 - z, .068, .641, .066, "68442e")
        B(0, 0, (2.846 - z + .156) / 2, .022, .022, 2.846 - z - .156, "442d2c")
        B(0, 0, .181, .09, .09, .105, r.brass)
        for i, (w, c) in enumerate([(.174, "cc783c"), (.261, "ae572a"), (.339, "934424"),
                                    (.389, "f3aa4d")]):
            B(0, 0, .137 - .037 * i, w, w, .038, c)
        B(0, 0, 0, .335, .335, .057, "ffd783:2.1")
        B(0, 0, -.044, .138, .138, .057, "ffedb9:2.36")


def _basil():
    r.group("AnnexCeramicPot", (4.704, 1.392, .98))
    B(0, 0, .046, .211, .206, .092, "ca743a")
    B(0, 0, .154, .251, .243, .137, "f2dbab")
    B(0, 0, .227, .272, .266, .044, "f1b266")
    B(0, 0, .253, .237, .235, .016, "542e26")
    r.group("AnnexPlantBasil", (4.704, 1.392, 1.23))
    for i, (x, y, z) in enumerate([(-.151, .08, .257), (.098, .112, .493), (.133, -.069, .329),
                                   (-.066, -.105, .414), (-.053, .02, .584), (.012, -.115, .197)]):
        r.bar((0, 0, 0), (x, y, z), .017, .017, "478037")
        for j, s in enumerate((-1, 1)):
            c = ["488445", "699c37", "74b94f", "47854b"][(i + j) % 4]
            for k, d in enumerate((.066, .115, .081)):
                B(x + s * (.025 + .04 * k), y, z - j * .109 + .036 * k, .051, d, .069, c)


def _rug():
    r.group("AnnexFabricRug", (3.99, -.566, 0), bev=0)
    B(0, 0, .009, 1.877, 2.158, .018, "d2a16a")
    B(0, 0, .019, 1.794, 2.071, .008, "efc78d")
    for s in (-1, 1):
        for i in range(-14, 15):
            B(i * .061, s * 1.112, .009, .044, .079 + .009 * (i % 3), .018, "e6ba82")
        B(s * .828, 0, .024, .031, 1.944, .005, "975038")
        B(0, s * .962, .024, 1.68, .042, .005, "975038")
        B(0, s * .868, .024, 1.531, .019, .005, "975038")
        for i in range(-3, 4):
            for j in (-1, 0, 1):
                B(i * .21, s * .758 + j * .04, .025, .154 - .089 * abs(j), .04, .005,
                  "b05c38" if i % 2 else "518177")
    for i in range(-5, 6):
        w = (6 - abs(i)) * .157
        B(0, i * .092, .025, w, .092, .005, "d58a55")
        if abs(i) < 4:
            B(0, i * .092, .029, w - .295, .092, .005, "f3c985")


def _chair():
    chair = r.group("AnnexWoodChair", (4.356, -.214, .028), radians(-19))
    for x in (-.371, .371):
        for y in (-.317, .286):
            r.bar((x, y, 0), (x * .85, y * .85, .274), .09, .084, "794029")
    B(0, 0, .217, .917, .796, .085, "9e5236")
    r.group("AnnexFabricChair", base=chair)
    B(0, 0, .327, .956, .821, .167, "205955")
    B(0, .344, .692, .953, .18, .807, "266d66")
    B(0, .344, 1.107, .869, .151, .058, "33847a")
    B(0, .265, .812, .748, .178, .516, "348479")
    B(0, .26, 1.073, .695, .153, .038, "4c9d88")
    B(0, -.078, .484, .689, .645, .157, "38857b")
    B(0, -.073, .567, .667, .621, .044, "4c9988")
    B(0, -.405, .523, .674, .018, .013, "6db8a0")
    for s in (-1, 1):
        B(s * .415, 0, .584, .157, .804, .373, "23685f")
        B(s * .415, 0, .788, .171, .758, .069, "419180")
        B(s * .418, -.399, .75, .117, .018, .016, "6ab49a")
        B(s * .152, .169, .945, .045, .023, .048, "215f5d")
    tilt = Matrix.Rotation(radians(-13), 3, "Y")
    B(.072, .077, .787, .372, .186, .376, "f5a13e", tilt)
    B(.072, .015, .787, .322, .124, .315, "ffbd55", tilt)
    for i in range(-2, 3):
        B(.072, -.053, .787 + .042 * i, .214 - abs(i) * .074, .013, .043, "fff0bc")
    # Folded wool blanket, striped perpendicularly to the arm.
    r.group("AnnexFabricBlanket", base=chair)
    for i, c in enumerate(["af4329", "e77b40", "ffd896", "be5033", "ffd896", "e77b40", "af4329"]):
        y = -.226 + .053 * i
        h = .387 + .025 * (i % 2)
        B(.41, y, .843, .226, .053, .041, c)
        B(.511, y, .834 - h * .5, .033, .053, h, c)
        B(.512, y, .813 - h, .025, .028, .063, "fce3a6")


def _reading_table():
    r.group("AnnexWoodTable", (3.492, -.879, 0))
    B(0, 0, .067, .453, .374, .083, "83422b")
    B(0, 0, .263, .114, .123, .34, "9e4e30")
    B(0, 0, .418, .382, .317, .054, "713226")
    B(0, 0, .47, .743, .593, .072, "ad6337")
    B(0, 0, .51, .748, .596, .02, "d68e4c")
    r.group("AnnexCeramicTea")
    _cup(3.37, -.735, .52, "ffecbf", -1, True)

    r.group("AnnexPaperBook", (3.591, -.978, .52), radians(-9))
    B(0, 0, .013, .429, .294, .026, "934032")
    for sign in (-1, 1):
        B(sign * .103, 0, .042, .19, .268, .035, "ffdfaa")
        B(sign * .102, 0, .064, .188, .26, .012, "ffefcc")
        for i in range(5):
            if sign < 0 and i < 3:
                continue
            B(sign * .101, .081 - .036 * i, .072, .131 if i % 3 != 1 else .088, .009, .004, "94634c")
    B(-.105, .055, .071, .117, .087, .006, "539488")
    B(0, -.093, .073, .022, .207, .008, "b83e28")


def annex():
    _platform()
    _library()
    _counter()
    _espresso()
    _pendants()
    _basil()
    _rug()
    _chair()
    _reading_table()
    # The renderer moves these as one small wisp above the reading-table mug.
    r.group("AnnexSteam", (3.37, -.735, .665), bev=0)
    B(-.01, 0, .068, .025, .021, .055, "d7cabe")
    B(.019, .008, .14, .033, .023, .06, "e3d8ca")
    B(-.007, .01, .211, .025, .018, .041, "eee4d9")

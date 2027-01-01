"""Midnight recording studio. All dimensions in metres, Blender Z up."""

from math import pi, radians, sqrt
from random import Random

from mathutils import Matrix

import room as r

B = r.B


def floor():
    """Smoked indigo herringbone, flush with the brass perimeter."""
    rng = Random(1977)
    r.group("Parquet", bev=0)
    B(0, 0, -0.024, 5.80, 3.80, 0.044, "181c30")
    boards = ["3c3651", "3e3a54", "37344d", "43405a", "403849", "4b4055"]
    # Each plank covers four cells. Alternating elbows on successive diagonals
    # produce a continuous herringbone without overlapping the perimeter.
    for i in range(-3, 32):
        for j in range(-3, 20):
            k = (i - j) % 8
            if k not in (0, 7):
                continue
            x, y = max(i, 0), max(j, 0)
            a, b = min(i + (4 if k == 0 else 1), 32), min(j + (1 if k == 0 else 4), 20)
            if a > x and b > y:
                B((x + a - 32) * .0875, (y + b - 20) * .0875, -.012,
                  (a - x) * .175 - .004, (b - y) * .175 - .004, .024, rng.choice(boards))
    for sign in (-1, 1):
        for ofs, w, c in [(.008, .016, r.brass), (.053, .074, "253050"), (.095, .01, "8292b7")]:
            B(0, sign * (1.75 + ofs), -.012, 5.6 + 2 * ofs + w, w, .024, c)
            B(sign * (2.8 + ofs), 0, -.012, w, 3.5 + 2 * ofs - w, .024, c)
        B(0, sign * 1.875, -.012, 5.8, .05, .024, "2b263e")


def _disc(x, y, z, radius, depth, color, steps=8):
    """Stepped circular profile with a single span per scanline."""
    pitch = radius / (steps + .5)
    for row in range(-steps, steps + 1):
        half = round(sqrt((steps + .5) ** 2 - row * row))
        B(x, y, z + row * pitch, 2 * half * pitch, depth, pitch * 1.001, color)


def _skyline():
    rng = Random(1986)
    r.group("StudioSky", bev=0)
    sky = ["ff5f89", "ff5a9a", "ed4d96", "df469f", "b53f9f", "9c3d9b", "7c3897",
           "60358e", "452f81", "382a71", "2e2464", "222155", "201d4a", "17183a", "141535"]
    for i, c in enumerate(sky):
        B(0, 1.984, 1.08 + i * .112, 3.69, .02, .113, c + ":.95")
    for _ in range(24):
        B(rng.uniform(-1.76, 1.76), 1.958, rng.uniform(2.16, 2.64), .013, .011, .015, "a7dcff:1.55")
    # Sunset broken up by the haze over the rooftops.
    for i in range(-10, 11):
        half = round(sqrt(10.49 ** 2 - i * i))
        color = "ff5f96:1.22" if i < -4 else "ff916b:1.25" if i < 2 else "ffd294:1.65"
        B(-.38, 1.944, 2.15 + i * .033, half * .066, .012, .032 if i > 0 else .015 + (i + 10) * .0014, color)
    for i in range(18):
        x = -.102 * 17 + .204 * i
        h = rng.uniform(.44, .78)
        B(x, 1.918, 1.05 + h / 2, .205, .016, h, "652782:0.76")
    for i, top in enumerate([1.62, 1.95, 1.7, 1.86, 2.17, 1.77, 1.6, 1.51, 1.42,
                             1.52, 1.78, 1.99, 2.23, 1.86, 1.65, 1.78, 1.63]):
        x = (i - 8) * .214
        y = 1.89 - .025 * (i % 2)
        led = ["52e6f4:1.55", "fe689c:1.67", "a691ff:1.47"][i % 3]
        B(x, y, (1.05 + top) / 2, .215, .015, top - 1.05, ["1b2451:.8", "242050:.9", "36205d:.8"][i % 3])
        if i in (4, 12):
            B(x, y, top + .059, .122, .015, .118, "142549:.95")
            B(x, y, top + .178, .015, .012, .132, led)
            B(x, y - .011, top + .052, .112, .009, .017, led)
            B(x + .081, y - .014, top - .227, .016, .008, .447, led)
        if i % 3:
            B(x, y - .013, top - .016, .211, .009, .021, led)
        for k in range(int((top - 1.23) / .084)):
            for offset in (-.058, 0, .058):
                if rng.random() < .36:
                    B(x + offset, y - .014, top - .095 - .084 * k, .033, .008, .037, led)


def _booth():
    r.group("StudioWoodBooth")
    B(0, 1.835, .526, 5.84, .219, 1.052, "221f35")
    for side in (-1, 1):
        B(side * 2.375, 1.857, 1.414, 1.11, .219, 2.828, "202035")
        for x in (1.813, 2.85):
            B(x * side, 1.762, 1.463, .124, .315, 2.882, "75415a")
        B(side * 1.782, 1.721, 1.899, .067, .311, 1.691, "151a32")
        B(side * .777, 1.791, 1.898, .057, .104, 1.682, "101833")
        B(side * .761, 1.728, 1.898, .017, .026, 1.682, "536990")
    for z, h, d, c in [(.065, .13, .32, "1a1b29"), (.984, .11, .39, "382845"),
                        (1.055, .061, .5, "a85247"), (1.101, .031, .45, "efa963"),
                        (2.697, .115, .265, "1d1b32"), (2.801, .105, .351, "673449"),
                        (2.874, .041, .397, r.brass), (2.917, .041, .416, "323353")]:
        B(0, 1.768, z, 5.92, d, h, c)
    r.group("StudioFoamBassTraps")
    for side in (-1, 1):
        for i in range(9):
            x = side * (1.932 + .1 * i)
            for k in range(3):
                B(x, 1.698 + .013 * (i % 2), 1.318 + .541 * k, .085, .155, .516,
                  ("31375c" if side < 0 else "492e50") if i % 2 else "211f38")
    r.group("StudioGlowTubes")
    for sign, c in [(-1, "35e6fc:1.9"), (1, "ff478d:1.78")]:
        B(sign * 1.84, 1.564, 2.3, .044, .044, .637, c)
        B(sign * 2.346, 1.582, 2.606, .956, .032, .027, c)


def _monitors():
    # A two-way pair, toe-in aligned toward the listening position.
    for side in (-1, 1):
        r.group("StudioSpeakerL" if side < 0 else "StudioSpeakerR",
                (1.565 * side, 1.496, 1.121), -side * radians(11), bev=.001)
        B(0, 0, .42, .521, .382, .84, "101224")
        B(0, -.193, .42, .494, .037, .808, "292c40")
        for s in (-1, 1):
            B(s * .264, 0, .422, .031, .418, .85, "bb6850")
        B(0, 0, .858, .56, .417, .036, "64344a")
        for radius, y, c in [(.218, -.22, "080d1b"), (.189, -.239, "d2702d"), (.164, -.257, "ffca52"),
                             (.126, -.276, "f49b26"), (.068, -.292, "13162e")]:
            _disc(0, y, .304, radius, .022, c, 7)
        _disc(0, -.223, .671, .104, .03, "0b1021", 5)
        _disc(0, -.245, .671, .061, .024, "8295af", 4)
        _disc(0, -.263, .671, .038, .017, "162139", 3)
        B(-.165, -.224, .771, .031, .016, .022, "69f6e2:1.2")
        B(0, -.227, .042, .202, .029, .026, "0e0e1e")


def _mixer():
    r.group("StudioWoodRack")
    B(0, 1.483, .411, 3.817, .569, .802, "382339")
    for side in (-1, 1):
        B(1.587 * side, 1.47, .929, .634, .566, .375, "5b2e3a")
        B(1.587 * side, 1.47, 1.102, .683, .619, .036, "a85d45")
        for j in range(5):
            B(side * 1.579, 1.182, .215 + j * .137, .515, .038, .116, "191f33")
            B(side * 1.579 + .14, 1.155, .217 + j * .137, .112, .025, .037, "439ba0")
    B(0, 1.431, .798, 2.647, .623, .086, "b26447")
    B(0, 1.457, .883, 2.508, .567, .105, "35455e")
    B(0, 1.603, 1.054, 2.489, .194, .24, "1d2033")
    B(0, 1.144, .852, 2.595, .102, .069, "292038")
    rng = Random(148)
    r.group("StudioMixer")
    for i in range(16):
        x = (i - 7.5) * .15
        B(x, 1.333, .939, .025, .222, .009, "101426")
        B(x, 1.34 + rng.uniform(-.082, .082), .959, .097, .043, .033, "f3e7d0")
        for j in range(2):
            B(x, 1.475 + j * .065, .962, .058, .047, .057,
              ["eb7052", "46d1d2", "de77a0", "ffd476"][i // 4] if j == 0 else "191b2a")
    r.group("StudioGlowMeters")
    for side in (-1, 1):
        for i in range(12):
            h = rng.randint(1, 5)
            x = .564 * side + (i - 5.5) * .071
            B(x, 1.491, .989 + h * .014, .052, .025, h * .028, "51e6d4:.74")
            B(x, 1.49, 1.014 + h * .028, .052, .026, .016, "ff9257:1.2" if h > 3 else "94eb95:.7")


def _guitar():
    # A cream pickguard over a stepped coral double-cutaway body.
    base = Matrix.Translation((2.30, 1.433, 1.076)) @ Matrix.Rotation(.178, 4, "Y")
    r.group("StudioGuitar", base=base, bev=.001)
    for j, width in enumerate((.168, .355, .474, .552, .603, .623, .614, .567, .502,
                               .415, .399, .445, .49, .505, .473)):
        z = (j - 6) * .047
        B(0, 0, z, width, .122, .0472, "ed4849" if j < 11 else "ff6b4d")
        if 2 <= j <= 13:
            B(-.043, -.068, z, width * .54, .028, .0473, "ffdfaa")
    for side in (-1, 1):
        B(side * .186, 0, .451, .099, .121, .144 if side < 0 else .099, "f95948")
        B(side * .196, 0, .516 if side < 0 else .466, .061, .125, .087, "ff7157")
    B(0, .002, .873, .119, .091, 1.092, "d28953")
    B(0, -.056, .823, .108, .034, 1.109, "391f36")
    B(.017, -.006, 1.484, .14, .077, .246, "f9b567")
    for j in range(6):
        B(.103, -.012, 1.383 + j * .041, .047, .048, .022, r.cream)
    for j in range(13):
        B(0, -.078, .36 + j * .051 + j * j * .0025, .114, .014, .013, "f4c283")
    for j in range(3):
        B(0, -.093, -.04 + j * .125, .161, .026, .044, "262037")
    for side in (-1, 1):
        B(side * .027, -.111, .688, .008, .009, 1.493, "efc78d")
    for z in (-.127, -.042):
        B(.205, -.077, z, .044, .051, .044, r.gold)


def _vinyl():
    # Local X runs along the return. The records project beyond the absorbers.
    wall = r.group("StudioWoodWall", (-2.823, -.061, 0), pi / 2)
    B(0, 0, 1.421, 3.727, .159, 2.842, "24213c")
    for z, h, c in [(.092, .175, "201d29"), (.997, .076, "a85642"),
                    (2.715, .105, "76394b"), (2.814, .096, r.brass), (2.899, .074, "313855")]:
        B(0, -.033, z, 3.743, .216, h, c)
    r.group("StudioFoamWall", base=wall)
    for i in range(22):
        B((i - 10.5) * .168, -.12, 1.827, .136, .14, 1.606, "34294b" if i % 2 else "243350")
    for j, label in enumerate(["ec4e78", "38dcd5", "f7bb45"]):
        r.group("StudioVinyl" + str(j), ((j - 1) * 1.12, -.213, 1.955), base=wall)
        B(0, 0, 0, 1.016, .075, 1.094, "c78b64")
        B(0, -.044, 0, .955, .03, 1.032, "483652")
        _disc(0, -.075, 0, .439, .045, "0c1022", 12)
        _disc(0, -.098, 0, .336, .011, "293047", 10)
        _disc(0, -.109, 0, .296, .014, "111224", 10)
        _disc(0, -.125, 0, .148, .02, label, 6)
        B(0, -.141, 0, .051, .035, .051, r.cream)
    r.group("StudioWoodCrates", base=wall)
    rng = Random(207)
    for i in range(5):
        x = (i - 2) * .718
        B(x, -.212, .501, .69, .29, .806, "563042")
        B(x, -.354, .53, .622, .061, .643, "18152c")
        for j in range(8):
            h = .46 + .104 * rng.random()
            B(x + (j - 3.5) * .071, -.393, .208 + h / 2, .054, .068, h,
              rng.choice(["377283", "e5855b", "ce5966", "e5b07a", "8b4e75", "364968"]))


def studio():
    _skyline()
    _booth()
    _monitors()
    _mixer()
    _guitar()
    _vinyl()

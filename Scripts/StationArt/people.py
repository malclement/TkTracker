"""Generate the Station's articulated wardrobe and character kit.

    blender -b --factory-startup --python-exit-code 1 --python Scripts/StationArt/people.py

Each mesh has its own anatomical pivot. The USDZ opens as a cast lineup in
rest position. StationActor assembles the same parts into the live poses.
"""

from math import pi
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Matrix

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import room
from room import B, brass, cream, gold, ink


# Skin, highlight, blush, mouth. Hair centre, side, and glint.
SKINS = [
    ("f49c68", "ffc183", "ed735b", "90363e"),
    ("a95531", "ce7748", "bc4937", "51222b"),
    ("e6a668", "ffca95", "ce6d4c", "843a34"),
    ("803e29", "ad5938", "a44234", "421e27"),
    ("d88050", "f9a870", "d45439", "6c293a"),
]
HAIR = [
    ("1e172c", "372238", "563143"),
    ("281b2b", "3c222d", "5c3030"),
    ("863423", "ba4824", "e97436"),
    ("8b8295", "c0b9ba", "e1d9bf"),
    ("452032", "842f32", "b44834"),
    ("984628", "d58342", "f7bb68"),
    ("4d2e67", "744f98", "9873b9"),
]
# Jacket, highlight, cuff, trousers, turned seam, sneakers.
CLOTHES = [
    ("16817a", "28a08b", "13535c", "293551", "475a75", "bb4831"),
    ("dc5425", "f77a31", "ac3922", "282e4c", "465572", "285769"),
    ("d0a97c", "f3d09e", "967067", "565048", "887a6b", "8e3724"),
    ("303d64", "465782", "1f2c51", "756150", "ab8c67", "753d2c"),
    ("1c3455", "355477", "122644", "3a5174", "6b8eb2", "b53738"),
    ("d79727", "f5b546", "984923", "1d2b42", "424e66", "136459"),
    ("ae353e", "dc4951", "77253a", "29314f", "454b67", "80513e"),
    ("e2c89c", "ffedb9", "b89173", "455d8a", "698bb5", "185862"),
    ("226178", "30839a", "223d61", "3c4b6c", "627c9d", "bb5539"),
    ("64935a", "96b25d", "306448", "4f424c", "746471", "753638"),
    ("7b519e", "975dc7", "532d70", "344669", "57698b", "a23448"),
]
# Name, skin, hair, cut, accessories, garment.
CAST = [
    ("Mina", 0, 0, "bun", "phones", "hoodie"),
    ("Alba", 1, 1, "curls", "glasses studs", "jacket"),
    ("Finn", 2, 2, "swept", "glasses beard phones", "jacket"),
    ("Leon", 2, 3, "swept", "beard", "knit"),
    ("Rose", 0, 4, "waves", "studs", "knit"),
    ("Eli", 3, 0, "fade", "glasses beard", "jacket"),
    ("Cleo", 2, 5, "curls", "studs", "hoodie"),
    ("June", 0, 0, "ponytail", "studs", "jacket"),
    ("Hugo", 3, 1, "fade", "phones", "knit"),
    ("Lara", 4, 5, "bob", "glasses", "jacket"),
    ("Kia", 4, 6, "bob", "phones", "hoodie"),
]
SIDES = [(-1, "L"), (1, "R")]


def head(part, skin_id, hair_id, cut, accessories):
    skin, light, blush, lip = SKINS[skin_id]
    hair, mid, glint = HAIR[hair_id]
    part("Head", 0, -.044, 1.15)
    B(0, .009, .246, .49, .453, .377, skin)
    B(0, -.012, .077, .412, .398, .113, skin)
    B(0, -.03, .024, .334, .322, .049, skin)
    B(0, .041, .441, .438, .364, .088, skin)
    for s, _ in SIDES:
        B(s*.253, -.02, .185, .067, .111, .135, skin)
        B(s*.272, -.053, .183, .037, .065, .079, blush)
        B(s*.104, -.232, .321, .103, .027, .026, hair)
        B(s*.161, -.225, .154, .071, .018, .036, blush)
        if "studs" in accessories:
            B(s*.272, -.054, .116, .047, .032, .05, gold)
    B(0, -.241, .166, .046, .048, .045, light)
    B(.003, -.218, .09, .088, .015, .017, lip)
    B(.051, -.219, .105, .018, .014, .017, lip)
    if "beard" in accessories:
        B(0, -.191, .035, .335, .054, .071, mid)
        for s, _ in SIDES:
            B(s*.182, -.088, .056, .064, .255, .09, mid)
            B(s*.222, -.032, .113, .056, .216, .12, hair)
            B(s*.08, -.221, .059, .076, .012, .026, hair)
    B(0, .123, .32, .566, .328, .405, hair)
    B(0, .019, .466, .565, .487, .155, mid)
    B(0, .029, .549, .471, .425, .081, hair)
    if cut in ("curls", "fade"):
        rng = Random(26)
        for i in range(-2, 3):
            for j in range(-2, 3):
                if abs(i) + abs(j) == 4:
                    continue
                z = .494 + rng.random() * (.068 if cut == "curls" else .019)
                B(i*.116, j*.112, z, .146, .15, .13+rng.random()*.069, rng.choice([hair, hair, mid, mid, glint]))
        for s, _ in SIDES:
            B(s*.259, .05, .355, .07, .315, .154, hair)
            B(s*.262, -.105, .305, .058, .059, .119, mid)
    else:
        B(0, .187, .219, .52, .166, .338, hair)
        for s, _ in SIDES:
            B(s*.247, -.053, .337, .081, .256, .23, mid)
            B(s*.257, -.132, .247, .058, .103, .206, hair)
            if cut != "swept":
                B(s*.238, -.154, .159, .05, .074, .125, mid)
        fringe = [.133, .096, .07, .047, .033, .062, .1, .132]
        if cut == "swept":
            fringe = [.098, .066, .025, 0, .021, .045, .081, .084]
            for i in range(4):
                B(-.159+i*.098, -.094, .605-i*.016, .15, .25, .085, [mid, glint, mid, hair][i])
        for j, height in enumerate(fringe):
            x = (j-3.5)*.066
            B(x, -.203, .478-height/2, .072, .118, height+.078, [hair, mid, mid, mid, glint, mid, hair, mid][j])
            if j in [1, 2, 4, 5]:
                B(x, -.267, .478+(j%2)*.025, .064, .014, .024, glint)
        if cut in ("bun", "ponytail"):
            B(0, .178, .59, .189, .176, .093, "ef9556")
            B(0, .236, .697, .303, .269, .185, mid)
            B(0, .242, .779, .216, .213, .093, hair)
            B(.041, .312, .699, .267, .156, .085, glint)
            if cut == "ponytail":
                B(0, .383, .458, .184, .136, .416, mid)
                B(0, .427, .235, .164, .138, .167, hair)
        if cut in ("bob", "waves"):
            for s, _ in SIDES:
                B(s*.253, .052, .197, .11, .38, .293, hair)
                B(s*.285, -.068, .201, .077, .185, .305, mid)
                if cut == "waves":
                    for i in range(4):
                        B(s*(.261+.031*(i%2)), .145, .33-i*.127, .136, .232, .21, [mid, glint, mid, hair][i])
    if "phones" in accessories:
        B(0, .028, .596, .448, .081, .044, "e08b44")
        for s, _ in SIDES:
            B(s*.235, .028, .562, .071, .081, .049, brass)
            B(s*.274, .028, .515, .044, .081, .061, brass)
            B(s*.293, .028, .402, .036, .081, .182, "e08b44")
            B(s*.301, -.004, .243, .095, .194, .204, ink)
            B(s*.352, -.004, .243, .05, .159, .164, gold)
            B(s*.38, -.004, .243, .02, .109, .105, "ce693b")
            B(s*.391, -.004, .243, .008, .048, .048, cream)
    if "glasses" in accessories:
        for s, _ in SIDES:
            for z in [.165, .3]:
                B(s*.117, -.263, z, .19, .021, .021, "211e2a")
            for x in [.032, .202]:
                B(s*x, -.263, .232, .021, .021, .14, "211e2a")
            B(s*.226, -.252, .27, .055, .021, .023, "211e2a")
            B(s*.253, -.15, .269, .019, .215, .026, "211e2a")
        B(0, -.254, .26, .055, .021, .023, ink)

    # A single pivot through the pupils allows a real blink, including the glints.
    part("Eyes", 0, -.044, 1.385)
    for s, _ in SIDES:
        B(s*.105, -.229, 0, .071, .023, .093, ink)
        B(s*.105, -.243, -.024, .047, .009, .029, "422339")
        B(s*.105-.012, -.249, .022, .023, .01, .025, "fff2c4:0.4")


def torso(part, cloth, garment):
    jacket, bright, trim, *_ = cloth
    part("Torso", 0, 0, .69)
    B(0, 0, .216, .43, .328, .431, jacket)
    B(0, 0, .032, .463, .328, .082, trim)
    if garment == "jacket":
        B(0, -.118, .244, .182, .131, .377, "ffe2a1")
        B(0, -.175, .07, .023, .025, .095, brass)
        for s, _ in SIDES:
            B(s*.159, -.138, .223, .15, .089, .339, bright)
            B(s*.169, -.187, .145, .118, .015, .021, trim)
            B(s*.114, -.143, .377, .095, .106, .091, jacket)
            B(s*.104, -.187, .233, .018, .016, .268, "ffd27e")
        B(0, .104, .394, .444, .244, .12, trim)
        B(-.157, -.195, .264, .072, .014, .055, "29475c")
        B(-.157, -.205, .264, .046, .006, .011, "fdd681")
        B(.02, -.2, .066, .044, .036, .035, brass)
    elif garment == "hoodie":
        B(0, -.029, .334, .384, .342, .166, bright)
        B(0, .116, .385, .412, .221, .128, jacket)
        B(0, .194, .348, .349, .156, .103, trim)
        for s, _ in SIDES:
            B(s*.077, -.209, .328, .017, .018, .131, cream)
            B(s*.077, -.21, .263, .025, .024, .036, brass)
    else:
        B(0, 0, .407, .314, .315, .102, trim)
        for n in range(3):
            B(0, -.165, .238 + n*.035, .43, .017, .018, bright)
        B(0, 0, .055, .464, .33, .013, cream)


def limbs(part, cloth, skin_id, garment):
    jacket, bright, trim, pants, seam, sneaker = cloth
    skin, light, *_ = SKINS[skin_id]
    part("Neck", 0, 0, 1.13)
    B(0, 0, 0, .181, .182, .189, skin)
    for s, side in SIDES:
        # Long bones extend down from their joint in the rest pose.
        part("Upper" + side, s*.262, 0, 1.022)
        B(0, 0, -.076, .158, .182, .232, jacket)
        B(0, 0, -.178, .16, .183, .053, trim)
        B(0, 0, -.202, .155, .173, .095, jacket)
        if garment != "jacket":
            B(s*.081, 0, -.067, .011, .078, .073, "f1a450")
            B(s*.087, 0, -.067, .006, .043, .039, "ffe9bc")
        part("Sleeve" + side, s*.262, 0, .816)
        B(0, 0, -.11, .145, .148, .257, bright)
        B(0, 0, -.22, .154, .161, .074, trim)
        if garment == "jacket":
            B(0, 0, -.164, .156, .16, .028, "ffd394")
        part("Palm" + side, s*.262, 0, .566)
        B(0, 0, -.05, .136, .083, .115, skin)
        B(-s*.072, -.013, -.066, .044, .067, .078, light)
        part("Fingers" + side, s*.262, 0, .47)
        for n, length in enumerate([.067, .086, .075, .049]):
            B(s*(n-1.5)*.034, 0, -length/2, .03, .058, length+.006, light)
        part("Thigh" + side, s*.134, 0, .692)
        B(0, 0, -.107, .219, .233, .364, pants)
        part("Shin" + side, s*.134, 0, .418)
        B(0, 0, -.113, .207, .232, .29, pants)
        B(0, 0, -.19, .222, .245, .068, seam)
        part("Shoe" + side, s*.134, -.032, .15)
        B(0, -.05, -.115, .186, .344, .068, cream)
        B(0, -.041, -.043, .18, .318, .08, sneaker)
        B(0, -.175, -.047, .181, .076, .066, "f5ddbb")
        B(0, .012, .02, .177, .167, .079, sneaker)
        for k in range(2):
            B(0, -.095+.047*k, .002, .125, .023, .021, cream)


def build():
    room.reset()
    for i, (name, skin, hair, cut, accessories, garment) in enumerate(CAST):
        # The source kit doubles as a contact sheet. Runtime assembles only
        # the requested parts, sharing the underlying mesh resources.
        def part(piece, x, y, z):
            room.group(name + "_" + piece, (x + (i % 6 - 2.5)*1.12, y + (i//6)*1.72, z))
        head(part, skin, hair, cut, accessories)
        torso(part, CLOTHES[i], garment)
        limbs(part, CLOTHES[i], skin, garment)
    room.meshes()
    # Store each mesh in Y-up local coordinates. Compensate in the Blender
    # parent so the on-disk lineup and the standalone joint share a basis.
    for obj in room.S.objects:
        obj.data.transform(Matrix.Rotation(-pi/2, 4, "X"))
        obj.rotation_euler.x = pi/2


if __name__ == "__main__":
    build()
    room.write_usdz("People")

"""Pack the same metre-scale geometry as the USDZ fallback for Metal.

    blender -b --factory-startup --python-exit-code 1 --python Scripts/StationArt/surfaces.py

Use -- --asset Archive to rebuild one kit, or -- --no-bake --out /tmp/kit
to inspect geometry before computing irradiance. The original source groups are
the draw/animation boundaries. Never batch character joints across a pivot.
"""

import argparse
from enum import IntEnum
from functools import lru_cache
import math
from pathlib import Path
import struct
import sys
import tempfile

from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import people  # noqa: E402 - Blender does not put this script's directory on sys.path.
import room  # noqa: E402


class Surface(IntEnum):
    PAINT = 0
    TIMBER = 1
    FLOOR = 2
    METAL = 3
    CERAMIC = 4
    LEAF = 5
    CLOTH = 6
    SKIN = 7
    HAIR = 8
    PLASTIC = 9
    GLASS = 10
    PAPER = 11
    LEATHER = 12
    SCENERY = 13
    LAMP = 14
    PIXEL = 15


# Perceptual roughness. The narrow swatch variation preserves the artist's
# grain, seams and glaze patterns under a moving highlight, without noise.
ROUGHNESS = {
    Surface.PAINT: 0.53, Surface.TIMBER: 0.57, Surface.FLOOR: 0.39,
    Surface.METAL: 0.29, Surface.CERAMIC: 0.34, Surface.LEAF: 0.56,
    Surface.CLOTH: 0.86, Surface.SKIN: 0.61, Surface.HAIR: 0.48,
    Surface.PLASTIC: 0.43, Surface.GLASS: 0.19, Surface.PAPER: 0.82,
    Surface.LEATHER: 0.55, Surface.SCENERY: 1.0, Surface.LAMP: 0.37,
    Surface.PIXEL: 0.27,
}
FLOORS = {"Parquet", "Floorboards", "ConservatoryTile", "HarborTatami", "LodgeKilim", "NookFloor", "AnnexFloor", "TerraceFloor", "MachiyaFabricMat"}
SKIN = {c for row in people.SKINS for c in row}
HAIR = {c for row in people.HAIR for c in row}
METALS = {
    "Panorama": {"bd7940", "cf8646", "d48449", "ffb960"},
    "EastStacks": {"d99850"}, "WestStacks": {"d99850"},
    "Refractor": {"39404a", "d08a39"}, "Planisphere": {"e6b570"},
    "Orrery": {"ecb968", "597690"}, "Parquet": {"ce884e", "e3af67"},
    "Chair": {"3c495e"}, "ConservatoryTile": {"dcc490"},
}
BUILD = {**room.builders(), "People": people.build}
MODULAR = ("Annex", "Terrace", "Orbit", "Reef", "Bakery", "Atelier", "Machiya", "Tower")


@lru_cache(None)
def family(group, raw):
    """Classify a material by its source part and palette entry, never by hue."""
    c, _, emission = raw.partition(":")
    if c in (room.brass, room.gold) or c in METALS.get(group, ()):
        return Surface.METAL
    if group.startswith(MODULAR):
        part = next(group[len(name):] for name in MODULAR if group.startswith(name))
        if part in {"Sky", "Satellite", "Fish", "Bubbles", "Snow", "Sails"} and emission:
            return Surface.SCENERY
        if part.startswith(("Glow", "Motes")) and emission:
            return Surface.LAMP
        for prefix, kind in (("Wood", Surface.TIMBER), ("Fabric", Surface.CLOTH),
                             ("Ceramic", Surface.CERAMIC), ("Plant", Surface.LEAF),
                             ("Paper", Surface.PAPER), ("Book", Surface.PAPER), ("Metal", Surface.METAL),
                             ("Glass", Surface.GLASS), ("Plinth", Surface.TIMBER),
                             ("Tile", Surface.CERAMIC), ("Plastic", Surface.PLASTIC)):
            if part.startswith(prefix):
                return kind
    if group in {"StudioSky", "HarborSky", "LodgeSky", "NookSky", "LoftSky"} and emission:
        return Surface.SCENERY
    if group.startswith(("StudioGlow", "HarborGlow", "LodgeGlow", "NookGlow", "LoftGlow")) and emission:
        return Surface.LAMP
    if group.startswith(("StudioFoam", "HarborLinen", "HarborTatami", "LodgeKilim", "LodgePillows", "NookTextile", "LoftFabric")):
        return Surface.CLOTH
    if group.startswith(("StudioSpeaker", "StudioVinyl", "StudioMixer")):
        return Surface.PLASTIC
    if group.startswith(("StudioWood", "HarborCedar", "HarborCabinet", "HarborBranches", "LodgeTimber", "LodgeLogs", "LodgeSkis",
                         "HarborTable", "NookWood", "LoftWood")):
        return Surface.TIMBER
    if group.startswith(("HarborPaper", "LoftPaper")):
        return Surface.PAPER
    if group.startswith(("HarborPine", "LodgeTree", "NookLeaf", "LoftPlant")):
        return Surface.LEAF
    if group.startswith(("HarborCeramic", "HarborBasin", "NookPot", "LoftPot")):
        return Surface.CERAMIC
    if "_" in group:  # CAST member + anatomical part
        part = group.split("_", 1)[1]
        if c in SKIN:
            return Surface.SKIN
        if c in HAIR:
            return Surface.HAIR
        if part in ("Eyes", "Head") or part.startswith("Shoe"):
            return Surface.PLASTIC
        return Surface.CLOTH
    if group == "ScreenContent":
        return Surface.PIXEL
    if (group == "Display" and c == "091926") or (group == "Refractor" and c == "86cedc"):
        return Surface.GLASS
    if emission and group in {"AlpineSky", "BlueRidge", "ValleyLights", "Observatory",
                              "Dusk", "NaveGarden", "ReturnGarden"}:
        return Surface.SCENERY
    if emission and group.startswith(("ChartLantern", "AmberLamp", "Sconce", "Pendant")):
        return Surface.LAMP
    if group in FLOORS:
        return Surface.CERAMIC if group == "ConservatoryTile" else Surface.FLOOR
    if group.startswith(("Ivy", "Palm", "Foliage")) or group.endswith(("Fern", "Cactus", "Tree")) \
            or group in ("Geraniums", "Marigolds"):
        if c in {"7d392b", "ab4e31", "c15e36", "e88b4a", "f39b5e", "9e5033", "cf7744"}:
            return Surface.CERAMIC
        if c in {room.walnut, "68452c", "c48647", "432f2b"}:
            return Surface.TIMBER
        return Surface.LEAF
    if group == "Accessories":
        return Surface.CERAMIC if c in ("f6cf84", room.cream, "532421") else Surface.PAPER
    if group == "Chair" and c in {"ad4f33", "cc7244", "8f422e", "9a472f", "ba593b"}:
        return Surface.LEATHER
    if group in ("Chair", "Keyboard", "Display"):
        return Surface.PLASTIC
    if group == "Desk" and c == "284452":
        return Surface.CLOTH
    if c in room.bookcols or c in {"ecbf83", "f6c580", "f4e3b5", "e1c697"}:
        return Surface.PAPER
    if group in {"Desk", "MapDrawers", "RollingLadder", "EastStacks", "WestStacks",
                 "Library", "ChartShelves", "Credenza", "GardenerBench"} or c in (room.walnut, room.oak):
        return Surface.TIMBER
    return Surface.PAINT


@lru_cache(None)
def material(group, raw):
    """Linear albedo, metalness and relative radiance used by the baker."""
    color, _, emission = raw.partition(":")
    return room.rgb(color), float(family(group, raw) == Surface.METAL), float(emission or 0)


@lru_cache(None)
def attributes(group, raw, actor):
    kind = family(group, raw)
    _, metal, power = material(group, raw)
    color = bytes.fromhex(raw[:6])
    rough = ROUGHNESS[kind]
    if group == "LodgeMasonry":
        rough = 0.88
    if kind in (Surface.TIMBER, Surface.FLOOR, Surface.CERAMIC, Surface.METAL, Surface.LEATHER):
        rough += (sum(color) % 11 - 5) * 0.009
    flags = int(kind == Surface.SCENERY) | (2 if actor else 0) | (4 if group in FLOORS else 0)
    return (*color, round(power * 32), round(rough * 255), round(metal * 255), kind, flags)


# TKQ1: little-endian group count, then group key + quad count + quads.
# The UV rectangle follows a,b,c,d winding. First row is the atlas top.
HEADER = struct.Struct("<4sI")
GROUP = struct.Struct("<32sI")
QUAD = struct.Struct("<12f4f4B4B")
NO_UV = (0, 0, 0, 0)


def animation(group, raw, centre):
    """High five flag bits tag complete voxels, never individual corners.
    Centres are in the same Y-up metres as Station.metal's local motion."""
    x, y, z = centre
    if group == "LoftSky" and abs(z + 1.85) < 0.001:
        return 1  # Rain
    if group == "LoftFabricCat":
        return 2
    if group == "LodgeGlowFire" and ":" in raw:
        return 3 if abs(z + 1.357) > 0.001 else 4  # Flame or rising ember
    if group == "StudioGlowMeters":
        return 5
    if group == "HarborSky" and abs(z + 1.88) < 0.001:
        return 6  # Boats
    if group == "NookSky" and 1.865 < -z < 1.905 and y < 2:
        return 7  # Flowers
    if group.startswith(("Ivy", "TerracePlantIvy")):
        return 8
    if group == "ValleyLights" or (group == "Observatory" and abs(z + 1.915) < 0.001):
        return 9
    if group == "RailwayClock" and abs(z + 1.405) < 0.001:
        return 10 if x > 0 else 11
    if group == "TerracePlantSun":
        return 12
    if group == "TerraceGlowLamp":
        return 13
    if group == "AnnexSteam":
        return 14
    if group == "ReefFish":
        return 15
    if group == "ReefBubbles":
        return 16
    if group == "OrbitSatellite":
        return 17
    if group == "BakerySteam":
        return 18
    if group == "BakeryGlowHearth" and z > -1.18:
        return 19  # Flames in front of the fixed oven backing
    if group == "AtelierSails":
        return 20
    if group == "MachiyaSnow":
        return 21
    if group == "TowerBook":
        return 22
    if group == "TowerMotes":
        return 23
    return 0


def pack(name, charts):
    data = bytearray(HEADER.pack(b"TKQ1", len(room.geos)))
    actor = name == "People"
    for group, (verts, faces, colors, transform, _) in room.geos.items():
        key = group.encode("ascii")
        if not 0 < len(key) < 32 or len(colors) != len(faces) or not faces:
            raise ValueError(f"{name}/{group}: invalid group")
        data.extend(GROUP.pack(key, len(faces)))
        # The USD contactsheet transform places whole actors side by side.
        # Animated joints need the original pivot-local mesh, not that layout.
        positions = []
        for vertex in verts:
            x, y, z = vertex if actor else transform @ Vector(vertex)
            positions.append((x, z, -y))
        uvs = charts[group] if charts is not None else [NO_UV] * len(faces)
        if len(uvs) != len(faces):
            raise ValueError(f"{name}/{group}: wrong irradiance chart count")
        for i, (face, color, uv) in enumerate(zip(faces, colors, uvs)):
            if i % 6 == 0:
                # The box builder emits eight corners and six faces per box.
                base = (i // 6) * 8
                centre = [(a + b) * 0.5 for a, b in zip(positions[base], positions[base + 7])]
                motion = animation(group, color, centre)
            if len(uv) != 4 or not all(0 <= v <= 1 for v in uv):
                raise ValueError(f"{name}/{group}: invalid atlas coordinates")
            a, b, c, d = (positions[i] for i in face)
            if not all(map(math.isfinite, (*a, *b, *c, *d))):
                raise ValueError(f"{name}/{group}: invalid position")
            *paint, flags = attributes(group, color, actor)
            data.extend(QUAD.pack(*a, *b, *c, *d, *uv, *paint, flags | (motion << 3)))
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=room.OUT)
    parser.add_argument("--asset", choices=BUILD)
    parser.add_argument("--no-bake", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.out.mkdir(parents=True, exist_ok=True)
    for name, builder in BUILD.items():
        if args.asset and name != args.asset:
            continue
        static = name not in ("People", "Workstation")
        if name != "People":
            room.reset()
            if static and name not in ("Annex", "Terrace"):
                room.platform(name)
        builder()
        with tempfile.TemporaryDirectory(dir=args.out) as temp:
            path = Path(temp)
            charts = None
            if static:
                import irradiance
                charts = (irradiance.coordinates(name, room.geos) if args.no_bake
                          else irradiance.bake(name, room.geos, path))
            binary = pack(name, charts)
            (path / f"{name}.quads").write_bytes(binary)
            for artifact in path.iterdir():
                artifact.replace(args.out / artifact.name)
        print(f"{name}: {len(room.geos)} groups, {len(binary):,} bytes")


if __name__ == "__main__":
    main()

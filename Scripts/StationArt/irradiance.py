"""Static diffuse illumination for the open Workshops rooms, in Blender.

Each original box face owns a padded chart. RGB is incident diffuse light
divided by pi for a white receiver, alpha is the fraction of unblocked sky.
All four channels are straight linear bytes. The renderer applies the live
sky, albedo, metalness and exposure. Lights and occupants are never frozen
into a photograph of the room.
"""

from math import ceil, cos, sin, sqrt
from pathlib import Path
import struct
import zlib

from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np
from room import ROOM_MODULES


SIDE = 1024
PAD = 2
ROOMS = ("Archive", "ClockHall", "Glasshouse", "Observatory", *ROOM_MODULES, "Terrace", "Annex")
FLOORS = ("Parquet", "Floorboards", "ConservatoryTile", "HarborTatami", "LodgeKilim", "NookFloor", "AnnexFloor", "TerraceFloor", "MachiyaFabricMat")
NEUTRAL = (0.5 / SIDE,) * 4


def _charts(name, geos):
    """Allocate only receivers that can face the camera. All faces cast."""
    if name not in ROOMS:
        raise ValueError(f"{name} is not a static workshop")
    charts = []
    for group, (verts, faces, colors, transform, _) in geos.items():
        points = [transform @ Vector(p) for p in verts]
        for i, (a, b, _, d) in enumerate(faces):
            if ":" in colors[i]:
                continue  # Luminous diorama panels and lamps are light sources.
            p = points[a]
            u, v = points[b] - p, points[d] - p
            n = u.cross(v).normalized()
            # Camera always looks from the open corner (+X, -Y, +Z in Blender).
            if max(n.x, -n.y, n.z) < 1e-5:
                continue
            density = 46 if group in FLOORS and n.z > 0.99 else 28
            # The plinth is covered by the floor and its thin border.
            if group == "Platform":
                density = 6
            w, h = max(1, ceil(density * u.length)), max(1, ceil(density * v.length))
            charts.append((w, h, group, i, p, u, v, n))

    # Height-ordered shelves have stable addresses independent of the baker's
    # sample count. Reserve the top rows for neutral UVs on unlit faces.
    x, y, shelf = 0, 2 * PAD + 1, 0
    for w, h, *chart in sorted(charts, key=lambda a: (-a[1], -a[0])):
        if x + w + 2 * PAD > SIDE:
            x, y, shelf = 0, y + shelf, 0
        if max(x + w, y + h) + 2 * PAD > SIDE:
            raise ValueError(f"{name} exceeds {SIDE}px irradiance atlas")
        yield (x + PAD, y + PAD, w, h, *chart)
        x += w + 2 * PAD
        shelf = max(shelf, h + 2 * PAD)


def coordinates(name, geos):
    """UV bounds per geos quad in 00, 10, 11, 01 order, origin top left."""
    bounds = {key: [NEUTRAL] * len(geometry[1]) for key, geometry in geos.items()}
    for x, y, w, h, group, i, *_ in _charts(name, geos):
        bounds[group][i] = ((x + 0.5) / SIDE, (y + 0.5) / SIDE, (x + w - 0.5) / SIDE, (y + h - 0.5) / SIDE)
    return bounds


def _hemispheres(normal, count):
    """Eight low-discrepancy cosine-weighted ray sets about a face normal."""
    rotate = Vector((0, 0, 1)).rotation_difference(normal)
    rings = []
    for phase in range(8):
        rays = []
        for j in range(count):
            angle = 2.399963229728653 * j + phase * 0.7853981633974483
            r = sqrt((j + 0.5) / count)
            rays.append(rotate @ Vector((r * cos(angle), r * sin(angle), sqrt(1 - r * r))))
        rings.append(rays)
    return rings


def _sphere(count):
    """Uniform Fibonacci directions. Adding a normal yields cosine sampling."""
    for j in range(count):
        z = 2 * (j + 0.5) / count - 1
        r = sqrt(1 - z * z)
        angle = j * 2.399963229728653
        yield Vector((r * cos(angle), r * sin(angle), z))


def _scene(geos):
    from surfaces import material

    vertices, polygons, transport = [], [], []
    for group, (verts, faces, colors, transform, _) in geos.items():
        offset = len(vertices)
        vertices.extend(transform @ Vector(p) for p in verts)
        for face, color in zip(faces, colors):
            polygons.append(tuple(offset + k for k in face))
            albedo, metal, watts = material(group, color)
            scale = watts if watts else 1 - metal
            transport.append((*[channel * scale for channel in albedo], bool(watts)))
    return BVHTree.FromPolygons(vertices, polygons), transport


def _integrate(cast, transport, p, rays, bounce_rays, seed):
    """Trace to the first surface, sample the sky or an emitter from there.

    The visibility and diffuse bounce share a finite-range weight. Farther
    geometry fades into the live environment instead of adding it twice.
    Spherical emission already obeys projected solid angle through sampling.
    The second segment samples a cosine distribution about the hit normal.
    """
    r = g = b = blocked = 0.0
    for j, ray in enumerate(rays):
        point, normal, face, distance = cast(p, ray)
        if face is None:
            continue
        red, green, blue, emitter = transport[face]
        weight = 1.0 if emitter else 1 / (1 + (distance / 2.2) ** 2)
        blocked += weight
        if normal.dot(ray) > 0:
            continue  # Overlapping voxels may put the ray origin inside a solid.
        if not emitter:
            if red == green == blue == 0:
                continue
            # A different stratification for the second bounce avoids pairing
            # grazing first rays exclusively with grazing second rays.
            reflected = (normal + bounce_rays[(j * 37 + seed) % len(bounce_rays)]).normalized()
            if reflected.length_squared < 1e-8:
                reflected = normal
            _, _, index, _ = cast(point + normal * 0.0002, reflected)
            if index is None:
                # Broad cool vault, warmer low horizon. Direct illumination
                # is computed live and does not enter this diffuse atlas.
                sky = max(0, reflected.z)
                red *= 0.98 - 0.24 * sky
                green *= 0.91 + 0.02 * sky
                blue *= 0.85 + 0.28 * sky
            else:
                x, y, z, lit = transport[index]
                if not lit:
                    continue
                red *= x
                green *= y
                blue *= z
        r += red * weight
        g += green * weight
        b += blue * weight
    scale = 1 / len(rays)
    return r * scale, g * scale, b * scale, 1 - blocked * scale


def _volume(atlas, cast, transport):
    """Fit diffuse irradiance and visibility as a constant + first-order lobe.

    Six cosine integrals form three opposed pairs. A joint moving through
    the room interpolates four RGBA coefficients in hardware. Axis order is
    Metal Y-up. Keep the samples inside the free area between the furniture.
    Rows 1-4 precede the first padded receiver. The neutral texel is untouched.
    """
    axes = (Vector((1, 0, 0)), Vector((0, 0, 1)), Vector((0, -1, 0)))
    directions = [_hemispheres(axis * side, 64) for axis in axes for side in (1, -1)]
    bounce = tuple(_sphere(131))
    for k in range(9):
        for j in range(6):
            for i in range(14):
                p = Vector((i * 0.35 - 2.275, 0.91 - k * 0.35, 0.13 + j * 0.35))
                index = (k * 6 + j) * 14 + i
                lobes = np.array([_integrate(cast, transport, p, samples[index % 8], bounce, index + offset)
                                  for offset, samples in enumerate(directions)])
                mean = lobes.mean(axis=0)
                linear = (lobes[0::2] - lobes[1::2]) * 0.5
                atlas[1, index] = np.rint(np.clip(mean, 0, 1) * 255)
                atlas[2:5, index] = np.clip(np.rint(linear * 240) + 128, 0, 255)


def _write(path, pixels):
    """RGBA data, intentionally without color transforms or premultiplication."""
    def chunk(key, data):
        return struct.pack(">I", len(data)) + key + data + struct.pack(">I", zlib.crc32(key + data))

    header = struct.pack(">2I5B", SIDE, SIDE, 8, 6, 0, 0, 0)
    rows = b"".join(b"\0" + row.tobytes() for row in pixels)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def bake(name, geos, output_dir):
    """Bake at build time on the CPU. Requires Blender's bundled NumPy."""
    tree, transport = _scene(geos)
    cast = tree.ray_cast
    atlas = np.full((SIDE, SIDE, 4), (0, 0, 0, 255), dtype=np.uint8)
    if name not in ("Annex", "Terrace"):
        _volume(atlas, cast, transport)
    directions = {}
    count = 64
    bounce_rays = tuple(_sphere(2 * count + 1))
    for x, y, w, h, group, i, p, u, v, n in _charts(name, geos):
        key = tuple(round(component, 5) for component in n)
        if key not in directions:
            directions[key] = _hemispheres(n, count)
        rings = directions[key]
        tile = np.empty((h, w, 4), dtype=np.float32)
        du, dv = u / w, v / h
        # A painted grain or tile inlay is 0.3–0.5 mm high. Starting inside
        # that paint would cast a false dark patch as wide as a light texel.
        bias = 0.0007 if group in FLOORS and n.z > 0.99 else 0.0002
        start = p + n * bias + (du + dv) * 0.5
        for row in range(h):
            left = start + dv * row
            for col in range(w):
                seed = (x + col) * 73856093 ^ (y + row) * 19349663 ^ i * 83492791
                seed ^= seed >> 13
                tile[row, col] = _integrate(cast, transport, left + du * col, rings[seed & 7], bounce_rays, seed)
        # Reconstruct the irradiance on each primitive individually. The
        # dilation outside it gives bilinear samples a stable chart boundary.
        for axis, length in enumerate((h, w)):
            if length > 2:
                left = np.take(tile, np.arange(length) - 1, axis=axis, mode="clip")
                right = np.take(tile, np.arange(length) + 1, axis=axis, mode="clip")
                tile = 0.25 * (left + 2 * tile + right)
        raw = np.rint(np.clip(tile, 0, 1) * 255).astype(np.uint8)
        atlas[y - PAD:y + h + PAD, x - PAD:x + w + PAD] = np.pad(raw, ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge")
    _write(Path(output_dir) / (name + ".png"), atlas)
    return coordinates(name, geos)

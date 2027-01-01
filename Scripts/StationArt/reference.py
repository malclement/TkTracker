"""Path trace the native demo roster, camera and material pack with Cycles.

    swift build
    blender -b --factory-startup --python-exit-code 1 --python Scripts/StationArt/reference.py -- --out /tmp/refs

Compare solo rooms with --room NAME --live --live-count 1 --angle -1
--width 860 --height 620 --no-labels. ClockHall, Archive and Glasshouse use
--follow --island 0, 1 and 2 respectively in place of the live and angle flags.
This is a lighting reference. It uses full path visibility, Principled BSDF,
and AgX instead of the real-time shadow, reflection and display operators.
"""

import argparse
from collections import defaultdict
import json
from math import pi
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile

import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from surfaces import HEADER, GROUP, QUAD, Surface, room  # noqa: E402

# Metal +Y is the ceiling, +Z points toward the open edge of the room.
WORLD = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def capture(mood):
    """Reuse the debug target's objects with a tiny demo-only entry point."""
    build = HERE.parents[1] / ".build/debug"
    objects = build / "TkTracker.product/Objects.LinkFileList"
    if not objects.exists():
        raise FileNotFoundError("Run swift build from the repository root before capturing a reference.")
    with tempfile.TemporaryDirectory() as temp:
        pose = Path(temp) / "pose"
        output = Path(temp) / "demo.json"
        files = [p for p in shlex.split(objects.read_text()) if Path(p).name != "Main.swift.o"]
        subprocess.run(["swiftc", "-parse-as-library", "-I", build / "Modules", HERE / "Reference.swift",
                        *files, "-o", pose], check=True)
        subprocess.run([pose, output, mood], check=True)
        return json.loads(output.read_text())


def groups(name):
    data = (room.OUT / (name + ".quads")).read_bytes()
    magic, count = HEADER.unpack_from(data)
    if magic != b"TKQ1":
        raise ValueError(f"{name}: unsupported geometry format")
    offset, result = HEADER.size, {}
    for _ in range(count):
        raw, n = GROUP.unpack_from(data, offset)
        start = offset + GROUP.size
        offset = start + n * QUAD.size
        result[raw.rstrip(b"\0").decode()] = list(QUAD.iter_unpack(data[start:offset]))
    if offset != len(data):
        raise ValueError(f"{name}: wrong geometry length")
    return result


def principled(palette, params, frame):
    if params in palette:
        return palette[params]
    r, g, b, power, roughness, metallic, family, _ = params
    kind = Surface(family)
    color = Vector(room.rgb(bytes((r, g, b)).hex()))
    material = bpy.data.materials.new(kind.name)
    if bpy.app.version < (5, 0, 0):
        material.use_nodes = True
    node = material.node_tree.nodes["Principled BSDF"]
    inputs = node.inputs
    inputs["Base Color"].default_value = (*color, 1)
    inputs["Metallic"].default_value = metallic / 255
    inputs["Roughness"].default_value = roughness / 255
    if kind == Surface.FLOOR:
        inputs["Coat Weight"].default_value = 0.21
        inputs["Coat Roughness"].default_value = 0.29
    if kind == Surface.CLOTH:
        inputs["Sheen Weight"].default_value = 0.11
    if power:
        emission = color * (power / 32)
        if kind == Surface.SCENERY:
            emission = color * (0.34 + power / 32) * Vector(frame["exterior"])
        if kind == Surface.LAMP:
            emission *= 2.8 * frame["practical"]
        if kind == Surface.PIXEL:
            emission *= 1.75
        if kind in (Surface.SCENERY, Surface.LAMP, Surface.PIXEL):
            inputs["Base Color"].default_value = (0, 0, 0, 1)
            inputs["Specular IOR Level"].default_value = 0
        inputs["Emission Color"].default_value = (*emission, 1)
        inputs["Emission Strength"].default_value = 1
    palette[params] = material
    return material


def geometry(frame):
    assets = {name: groups(name) for name in {obj["asset"] for obj in frame["meshes"]}}
    palette = {}
    batches = defaultdict(list)
    for obj in frame["meshes"]:
        source = assets[obj["asset"]]
        transform = WORLD @ Matrix(obj["transform"])
        for group in ([obj["group"]] if "group" in obj else source):
            if group == "ScreenContent" and not obj["powered"]:
                continue
            for quad in source[group]:
                # Split the backdrop from real window mullions, including
                # mixed groups such as the moon and shelves in the Archive.
                batches[quad[-2] in (Surface.SCENERY, Surface.LAMP)].append((transform, quad))
    for luminous, records in batches.items():
        name = "Emitter" if luminous else "Solid"
        vertices, polygons, slots, indices = [], [], {}, []
        for matrix, q in records:
            material = principled(palette, q[16:], frame)
            indices.append(slots.setdefault(material, len(slots)))
            start = len(vertices)
            vertices.extend(matrix @ Vector(q[i:i+3]) for i in range(0, 12, 3))
            polygons.append((start, start + 1, start + 2, start + 3))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], polygons)
        for material in slots:
            mesh.materials.append(material)
        mesh.polygons.foreach_set("material_index", indices)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        obj.visible_shadow = not luminous
        room.S.collection.objects.link(obj)


def lighting(frame):
    scene = room.S
    scene.world = bpy.data.worlds.new("Sky")
    if bpy.app.version < (5, 0, 0):
        scene.world.use_nodes = True
    tree = scene.world.node_tree
    z = tree.nodes.new("ShaderNodeSeparateXYZ")
    texture = tree.nodes.new("ShaderNodeTexCoord")
    tree.links.new(texture.outputs["Generated"], z.inputs["Vector"])
    weight = tree.nodes.new("ShaderNodeMath")
    weight.operation = "MULTIPLY_ADD"
    weight.inputs[1].default_value = 0.5
    weight.inputs[2].default_value = 0.5
    tree.links.new(z.outputs["Z"], weight.inputs[0])
    sky = tree.nodes.new("ShaderNodeMixRGB")
    sky.inputs[1].default_value = (*frame["floor"], 1)
    sky.inputs[2].default_value = (*frame["sky"], 1)
    tree.links.new(weight.outputs[0], sky.inputs[0])
    backdrop = tree.nodes.new("ShaderNodeMixRGB")
    backdrop.inputs[2].default_value = (*room.rgb("111826"), 1)
    tree.links.new(tree.nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"], backdrop.inputs[0])
    tree.links.new(sky.outputs[0], backdrop.inputs[1])
    tree.links.new(backdrop.outputs[0], tree.nodes["Background"].inputs["Color"])
    sun = room.light("Sun", "SUN", WORLD @ Vector(frame["sun"]), 1, "ffffff", aim=(0, 0, 0))
    sun.data.angle = 2 * frame["softness"]
    sun.data.energy = max(frame["radiance"])
    sun.data.color = Vector(frame["radiance"]) / sun.data.energy
    # Match the broad fill on the open corner without per-object gain.
    fill = room.light("Open corner", "SUN", WORLD @ Vector((0.78, 1.15, 0.97)), 1, "ffffff", aim=(0, 0, 0))
    fill.data.angle = 0.8
    fill.data.energy = 1.12 * max(frame["sky"])
    fill.data.color = Vector(frame["sky"]) / max(frame["sky"])
    for fixture in frame["fixtures"]:
        power = Vector(fixture["energy"][:3])
        light = room.light("Lamp", "POINT", WORLD @ Vector(fixture["centre"][:3]),
                           4 * pi * max(power), "ffffff", size=fixture["energy"][3])
        light.data.color = power / max(power)
    # The display is a one-sided area light in the offline reference.
    for obj in frame["meshes"]:
        if obj["asset"] != "Workstation" or not obj["powered"]:
            continue
        model = WORLD @ Matrix(obj["transform"])
        normal = -model.to_3x3().col[2]
        s = normal.length
        centre = model @ Vector((0, 1.21, 0.905))
        panel = room.light("Display", "AREA", centre, pi * 0.225 * s * s,
                           "ffffff", size=0.81 * s, aim=centre + normal)
        panel.data.shape = "RECTANGLE"
        panel.data.size_y = 0.45 * s
        panel.data.color = (0.12 / 0.90, 0.58 / 0.90, 1)


def render(name, frame, args):
    room.reset()
    scene = room.S
    geometry(frame)
    lighting(frame)
    target = WORLD @ Vector(frame["aim"])
    camera = bpy.data.cameras.new(name)
    cam = bpy.data.objects.new("Camera", camera)
    scene.collection.objects.link(cam)
    cam.location = target + (WORLD @ Vector(frame["forward"])) * 12
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    camera.type = "ORTHO"
    camera.ortho_scale = frame["span"]
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = args.samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 4
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.3
    scene.render.image_settings.file_format = "PNG"
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = frame["width"]
    scene.render.resolution_y = frame["height"]
    scene.render.filepath = str(args.out / f"{name}-{args.mood}.png")
    bpy.ops.render.render(write_still=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--asset", metavar="ROOM", help="Render one room from the native room list, e.g. Loft.")
    parser.add_argument("--samples", type=int, default=64)
    parser.add_argument("--mood", choices=("authored", "daylight", "golden", "overcast", "night"), default="authored")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    if not 1 <= args.samples <= 4096:
        parser.error("--samples must be between 1 and 4096")
    args.out = args.out.resolve()
    args.out.mkdir(parents=True, exist_ok=True)
    frames = capture(args.mood)
    if args.asset is not None and args.asset not in frames:
        parser.error("--asset must be one of " + ", ".join(sorted(frames)))
    for name, frame in frames.items():
        if args.asset is None or args.asset == name:
            render(name, frame, args)


if __name__ == "__main__":
    main()

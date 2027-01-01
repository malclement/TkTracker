"""Render the Station cast as a square-per-person PNG strip for the macOS UI.

    blender -b --factory-startup --python-exit-code 1 --python Scripts/StationArt/portraits.py

This imports the actual wardrobe and head geometry without exporting USD.
Column order is shared with StationActor.lookIndex(for:).
"""

from math import radians, tan
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import people
import room

# Art direct each sitting independently. The face must read inside a small circle.
# Background, turn in degrees, camera height.
SITTINGS = {
    "Mina": ("7ec3b8", 15, 1.45),
    "Alba": ("efb96e", -14, 1.388),
    "Finn": ("6b93a6", 12, 1.387),
    "Leon": ("4d6993", -15, 1.386),
    "Rose": ("d48a82", 12, 1.365),
    "Eli": ("67aaa3", 15, 1.375),
    "Cleo": ("627e9f", -15, 1.39),
    "June": ("d1a9bc", -15, 1.45),
    "Hugo": ("e1a071", 14, 1.38),
    "Lara": ("426e79", 12, 1.37),
    "Kia": ("a2b9cf", -12, 1.375),
}
SIZE = 128


def lineup():
    room.reset()
    for i, (name, skin, hair, cut, accessories, garment) in enumerate(people.CAST):
        backdrop, yaw, height = SITTINGS[name]
        x = i - (len(people.CAST) - 1) / 2
        origin = Matrix.Translation((x, 0, -height)) @ Matrix.Rotation(radians(yaw), 4, "Z")

        def part(piece, u, v, w):
            room.group(name + "_" + piece, (u, v, w), base=origin)

        people.head(part, skin, hair, cut, accessories)
        people.torso(part, people.CLOTHES[i], garment)
        people.limbs(part, people.CLOTHES[i], skin, garment)
        room.group(name + "_Backdrop", (x, 0.9, 0), bev=0)
        room.B(0, 0, 0, 1, 0.01, 2, backdrop)
    room.meshes()
    for obj in room.S.objects:
        if not obj.name.endswith("_Backdrop"):
            continue
        # The colour card appears only to the camera. It neither shadows the
        # head nor colours neighbouring portraits through bounced light.
        obj.visible_shadow = obj.visible_diffuse = obj.visible_glossy = False
        card = obj.active_material
        nodes = card.node_tree.nodes
        paint = nodes.new("ShaderNodeEmission")
        paint.inputs["Color"].default_value = card.diffuse_color
        card.node_tree.links.new(paint.outputs[0], nodes["Material Output"].inputs[0])


def render():
    lineup()
    scene = room.S
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("Fill")
    if bpy.app.version < (5, 0, 0):
        scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"]
    sky.inputs["Color"].default_value = (*room.rgb("c5dcff"), 1)
    sky.inputs["Strength"].default_value = 0.59

    for name, point, power, color, size in [
        ("Window", (-3, -6, 3), 3.18, "ffd6ac", 24),
        ("Bounce", (4, -4, 1), 0.89, "c1deff", 45),
        ("Rim", (3, 3, 3), 4.7, "ffb579", 14),
    ]:
        sun = room.light(name, "SUN", point, power, color, aim=(0, 0, 0))
        sun.data.angle = radians(size)

    lens = bpy.data.cameras.new("Portraits")
    lens.type = "ORTHO"
    lens.ortho_scale = len(people.CAST)
    camera = bpy.data.objects.new("Camera", lens)
    scene.collection.objects.link(camera)
    camera.location = Vector((0, -6, 6 * tan(radians(8))))
    camera.rotation_euler = (-camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = SIZE * len(people.CAST)
    scene.render.resolution_y = SIZE
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.filepath = str(room.OUT / "Portraits.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    render()

"""Generate a connected, multi-district American-style city expansion for Unity.

The main highway remains the existing endless road. This asset adds static
service streets, landmarks and neighborhoods along roughly 2.5 km of it.
All measurements are metres; building materials reuse the project's PBR set.
"""

import bpy
import math
import os
from mathutils import Vector, Quaternion


PROJECT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SOURCE_DIR = os.path.join(PROJECT, "BlenderSource")
MODEL_DIR = os.path.join(PROJECT, "Assets", "Game", "City", "Models")
BLEND_PATH = os.path.join(SOURCE_DIR, "American_City_Expansion.blend")
PREVIEW_PATH = os.path.join(SOURCE_DIR, "American_City_Expansion_Preview.png")
ROAD_FBX = os.path.join(MODEL_DIR, "American_District_Roads.fbx")

os.makedirs(SOURCE_DIR, exist_ok=True)
os.makedirs(MODEL_DIR, exist_ok=True)

for obj in list(bpy.context.scene.objects):
    bpy.data.objects.remove(obj, do_unlink=True)
for collection in list(bpy.data.collections):
    bpy.data.collections.remove(collection)

scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.0
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1100
scene.render.resolution_y = 2200
scene.render.resolution_percentage = 65
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"

master_collection = bpy.data.collections.new("American City Expansion")
scene.collection.children.link(master_collection)
model_collection = bpy.data.collections.new("Building Assets | Exported Separately")
master_collection.children.link(model_collection)
road_collection = bpy.data.collections.new("District Roads | Unity Export")
master_collection.children.link(road_collection)
presentation_collection = bpy.data.collections.new("Preview Only")
master_collection.children.link(presentation_collection)


def load_material_library(path, desired_names):
    if not os.path.exists(path):
        return
    with bpy.data.libraries.load(path, link=False) as (source, target):
        available = set(source.materials)
        target.materials = [name for name in desired_names if name in available]


building_material_names = [
    "MAT_Warm_Concrete", "MAT_Weathered_Brick", "MAT_Dark_Aluminum",
    "MAT_Tinted_Glass", "MAT_Cut_Stone", "MAT_Entry_Wood",
    "MAT_Sign_Deep_Green", "MAT_Leaf_Green", "MAT_Warm_Sconce",
    "MAT_Window_Reveal", "MAT_4K_Aged_Plaster",
]
load_material_library(os.path.join(MODEL_DIR, "..", "..", "..", "..", "..", "BlenderSource", "UrbanBuilding01.blend"), building_material_names)
load_material_library(os.path.join(SOURCE_DIR, "UrbanBuilding01.blend"), building_material_names)
load_material_library(os.path.join(SOURCE_DIR, "Noor_Tower.blend"), [
    "Noor_Glass_Deep_Teal", "Noor_Titanium_Platinum", "Noor_Stone_Warm_Limestone",
])


def get_material(name, color, metallic=0.0, roughness=0.7):
    material = bpy.data.materials.get(name)
    if material is not None:
        return material
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1.0)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return material


MAT_CONCRETE = get_material("MAT_Warm_Concrete", (0.61, 0.57, 0.50))
MAT_BRICK = get_material("MAT_Weathered_Brick", (0.43, 0.22, 0.16))
MAT_METAL = get_material("MAT_Dark_Aluminum", (0.115, 0.14, 0.15), 0.72, 0.42)
MAT_GLASS = get_material("MAT_Tinted_Glass", (0.095, 0.16, 0.20), 0.22, 0.2)
MAT_STONE = get_material("MAT_Cut_Stone", (0.43, 0.42, 0.38))
MAT_WOOD = get_material("MAT_Entry_Wood", (0.30, 0.20, 0.12))
MAT_SIGN = get_material("MAT_Sign_Deep_Green", (0.075, 0.16, 0.13), 0.25, 0.5)
MAT_LEAF = get_material("MAT_Leaf_Green", (0.12, 0.20, 0.075))
MAT_LIGHT = get_material("MAT_Warm_Sconce", (1.0, 0.58, 0.25), 0.0, 0.35)
MAT_REVEAL = get_material("MAT_Window_Reveal", (0.09, 0.105, 0.11), 0.28, 0.5)
MAT_ASPHALT = get_material("City_Asphalt_PBR", (0.085, 0.095, 0.105), 0.0, 0.84)
MAT_SIDEWALK = get_material("City_Sidewalk_Concrete", (0.34, 0.35, 0.34))
MAT_MARKING = get_material("City_Road_Marking", (0.86, 0.84, 0.74))
MAT_PARK = get_material("USA_Park_Grass", (0.13, 0.23, 0.12), 0.0, 0.95)


class MeshBuilder:
    def __init__(self, name, material):
        self.name = name
        self.material = material
        self.vertices = []
        self.faces = []
        self.uvs = []

    def box(self, center, dims, tile=2.0, rotation=None):
        cx, cy, cz = center
        dx, dy, dz = dims
        points = [
            (-dx/2, -dy/2, -dz/2), (dx/2, -dy/2, -dz/2),
            (dx/2, dy/2, -dz/2), (-dx/2, dy/2, -dz/2),
            (-dx/2, -dy/2, dz/2), (dx/2, -dy/2, dz/2),
            (dx/2, dy/2, dz/2), (-dx/2, dy/2, dz/2),
        ]
        if rotation is not None:
            points = [tuple(rotation @ Vector(p)) for p in points]
        points = [(p[0] + cx, p[1] + cy, p[2] + cz) for p in points]
        faces = [
            (0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
            (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
        ]
        face_axes = [(0, 1), (0, 1), (0, 2), (1, 2), (0, 2), (1, 2)]
        offset = len(self.vertices)
        self.vertices.extend(points)
        for face, axes in zip(faces, face_axes):
            self.faces.append(tuple(offset + i for i in face))
            self.uvs.append([((points[i][axes[0]] / tile), (points[i][axes[1]] / tile)) for i in face])

    def quad(self, points, tile=2.0):
        offset = len(self.vertices)
        p = [Vector(v) for v in points]
        normal = (p[1] - p[0]).cross(p[2] - p[0])
        axes = (0, 1) if abs(normal.z) >= abs(normal.x) and abs(normal.z) >= abs(normal.y) else ((1, 2) if abs(normal.x) >= abs(normal.y) else (0, 2))
        self.vertices.extend([tuple(v) for v in p])
        self.faces.append(tuple(offset + i for i in range(len(points))))
        self.uvs.append([(v[axes[0]] / tile, v[axes[1]] / tile) for v in p])

    def custom(self, vertices, faces, tile=2.0):
        offset = len(self.vertices)
        converted = [Vector(v) for v in vertices]
        self.vertices.extend([tuple(v) for v in converted])
        for face in faces:
            p = [converted[i] for i in face]
            normal = (p[1] - p[0]).cross(p[2] - p[0])
            axes = (0, 1) if abs(normal.z) >= abs(normal.x) and abs(normal.z) >= abs(normal.y) else ((1, 2) if abs(normal.x) >= abs(normal.y) else (0, 2))
            self.faces.append(tuple(offset + i for i in face))
            self.uvs.append([(v[axes[0]] / tile, v[axes[1]] / tile) for v in p])

    def cylinder(self, center, radius, depth, sides=20, axis="z"):
        cx, cy, cz = center
        verts = []
        for level in (-depth * 0.5, depth * 0.5):
            for i in range(sides):
                angle = math.tau * i / sides
                a, b = radius * math.cos(angle), radius * math.sin(angle)
                if axis == "z": verts.append((cx + a, cy + b, cz + level))
                elif axis == "x": verts.append((cx + level, cy + a, cz + b))
                else: verts.append((cx + a, cy + level, cz + b))
        faces = []
        faces.append(tuple(range(sides - 1, -1, -1)))
        faces.append(tuple(range(sides, sides * 2)))
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((i, j, sides + j, sides + i))
        self.custom(verts, faces, tile=max(1.0, radius * 2.0))

    def object(self, collection, name=None, parent=None, mirror_x=False, mirror_y=False):
        mesh = bpy.data.meshes.new((name or self.name) + "_Mesh")
        vertices = [(-x if mirror_x else x, -y if mirror_y else y, z) for x, y, z in self.vertices]
        reverse_winding = mirror_x != mirror_y
        faces = [tuple(reversed(face)) if reverse_winding else face for face in self.faces]
        uv_values = [list(reversed(uv)) if reverse_winding else uv for uv in self.uvs]
        mesh.from_pydata(vertices, [], faces)
        mesh.materials.append(self.material)
        mesh.uv_layers.new(name="UVMap")
        mesh.update(calc_edges=True)
        for polygon, values in zip(mesh.polygons, uv_values):
            for loop_index, uv in zip(polygon.loop_indices, values):
                mesh.uv_layers.active.data[loop_index].uv = uv
        obj = bpy.data.objects.new(name or self.name, mesh)
        collection.objects.link(obj)
        if parent is not None:
            obj.parent = parent
        return obj


class BuildingAsset:
    def __init__(self, name):
        self.name = name
        self.collection = bpy.data.collections.new(name)
        model_collection.children.link(self.collection)
        self.root = bpy.data.objects.new(name, None)
        self.root.empty_display_type = "CUBE"
        self.root.empty_display_size = 0.5
        self.collection.objects.link(self.root)
        self.buckets = {}

    def bucket(self, material):
        if material.name not in self.buckets:
            self.buckets[material.name] = MeshBuilder("M_" + material.name, material)
        return self.buckets[material.name]

    def box(self, material, center, dims, tile=2.0, rotation=None):
        self.bucket(material).box(center, dims, tile, rotation)

    def custom(self, material, vertices, faces, tile=2.0):
        self.bucket(material).custom(vertices, faces, tile)

    def cylinder(self, material, center, radius, depth, sides=20, axis="z"):
        self.bucket(material).cylinder(center, radius, depth, sides, axis)

    def finish(self):
        for material_name, builder in self.buckets.items():
            builder.object(self.collection, "M_" + material_name, self.root)
        return self.root


def add_window_front(asset, x, y_front, z, width, height, outward=-1):
    d = outward
    asset.box(MAT_REVEAL, (x, y_front + d * 0.035, z), (width + 0.18, 0.07, height + 0.16), tile=1.6)
    asset.box(MAT_GLASS, (x, y_front + d * 0.085, z), (width - 0.16, 0.045, height - 0.16), tile=1.6)
    frame_y = y_front + d * 0.14
    asset.box(MAT_METAL, (x - width/2 + 0.045, frame_y, z), (0.09, 0.10, height), tile=1.0)
    asset.box(MAT_METAL, (x + width/2 - 0.045, frame_y, z), (0.09, 0.10, height), tile=1.0)
    asset.box(MAT_METAL, (x, frame_y, z + height/2 - 0.045), (width, 0.10, 0.09), tile=1.0)
    asset.box(MAT_METAL, (x, frame_y, z - height/2 + 0.045), (width, 0.10, 0.09), tile=1.0)
    asset.box(MAT_METAL, (x, frame_y + d * 0.018, z), (0.045, 0.12, height - 0.12), tile=1.0)
    asset.box(MAT_STONE, (x, y_front + d * 0.19, z - height/2 - 0.08), (width + 0.22, 0.24, 0.12), tile=1.3)


def add_window_side(asset, x_front, y, z, width, height, outward=1):
    d = outward
    asset.box(MAT_REVEAL, (x_front + d * 0.035, y, z), (0.07, width + 0.18, height + 0.16), tile=1.5)
    asset.box(MAT_GLASS, (x_front + d * 0.085, y, z), (0.045, width - 0.16, height - 0.16), tile=1.5)
    frame_x = x_front + d * 0.14
    asset.box(MAT_METAL, (frame_x, y - width/2 + 0.045, z), (0.10, 0.09, height), tile=1.0)
    asset.box(MAT_METAL, (frame_x, y + width/2 - 0.045, z), (0.10, 0.09, height), tile=1.0)
    asset.box(MAT_METAL, (frame_x, y, z + height/2 - 0.045), (0.10, width, 0.09), tile=1.0)
    asset.box(MAT_METAL, (frame_x, y, z - height/2 + 0.045), (0.10, width, 0.09), tile=1.0)


def add_text_mesh(asset, text, location, size, material=MAT_STONE):
    curve = bpy.data.curves.new(asset.name + "_" + text.replace(" ", "_") + "_Text", "FONT")
    curve.body = text
    curve.size = size
    curve.extrude = 0.018
    curve.bevel_depth = 0.006
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    obj = bpy.data.objects.new(curve.name, curve)
    asset.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = (math.radians(90), 0.0, 0.0)
    curve.materials.append(material)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    obj.select_set(False)
    obj.parent = asset.root
    return obj


def create_office_tower():
    asset = BuildingAsset("American_Glass_Office_Tower")
    # Limestone street-level podium and a twenty-floor glazed shaft.
    asset.box(MAT_STONE, (0, 0, 0.35), (30, 26, 0.7), tile=3.0)
    asset.box(MAT_CONCRETE, (0, 0, 3.2), (28, 24, 5.0), tile=3.0)
    asset.box(MAT_STONE, (0, 0, 5.82), (28.6, 24.6, 0.22), tile=2.0)
    y_front = -12.08
    for x in (-11.5, -8.0, -4.5, -1.0, 2.5, 6.0, 9.5):
        add_window_front(asset, x, y_front, 3.05, 2.9, 3.1)
    # Glazed lobby, bronze canopy, and plaza columns.
    for x in (-9, -4.5, 0, 4.5, 9):
        asset.box(MAT_GLASS, (x, -12.25, 2.85), (4.2, 0.08, 4.15), tile=2.0)
        asset.box(MAT_METAL, (x - 2.1, -12.34, 2.85), (0.08, 0.12, 4.3), tile=1.0)
    asset.box(MAT_METAL, (0, -12.75, 5.05), (23, 1.25, 0.22), tile=1.5)
    asset.box(MAT_SIGN, (0, -12.56, 4.15), (8.5, 0.16, 0.70), tile=1.5)

    floor_height = 3.1
    tower_base = 6.0
    floors = 19
    width, depth = 23.0, 19.0
    asset.box(MAT_GLASS, (0, 0, tower_base + floors * floor_height * 0.5), (width, depth, floors * floor_height), tile=3.2)
    # Recessed window bays, floor bands and vertical mullions break the curtain wall into human scale.
    for floor in range(floors):
        z = tower_base + floor * floor_height + 1.58
        for col in range(6):
            x = -9.5 + col * 3.8
            asset.box(MAT_GLASS, (x, -9.59, z), (3.35, 0.075, 2.55), tile=2.2)
            asset.box(MAT_GLASS, (x, 9.59, z), (3.35, 0.075, 2.55), tile=2.2)
        for col in range(5):
            y = -7.6 + col * 3.8
            asset.box(MAT_GLASS, (11.59, y, z), (0.075, 3.35, 2.55), tile=2.2)
            asset.box(MAT_GLASS, (-11.59, y, z), (0.075, 3.35, 2.55), tile=2.2)
        band_z = tower_base + floor * floor_height
        asset.box(MAT_METAL, (0, -9.68, band_z), (23.2, 0.18, 0.12), tile=2.0)
        asset.box(MAT_METAL, (0, 9.68, band_z), (23.2, 0.18, 0.12), tile=2.0)
        asset.box(MAT_METAL, (11.68, 0, band_z), (0.18, 19.2, 0.12), tile=2.0)
        asset.box(MAT_METAL, (-11.68, 0, band_z), (0.18, 19.2, 0.12), tile=2.0)
    for x in (-11.7, -7.8, -3.9, 0, 3.9, 7.8, 11.7):
        asset.box(MAT_METAL, (x, -9.7, tower_base + floors * floor_height * 0.5), (0.16, 0.22, floors * floor_height), tile=1.5)
        asset.box(MAT_METAL, (x, 9.7, tower_base + floors * floor_height * 0.5), (0.16, 0.22, floors * floor_height), tile=1.5)
    for y in (-9.5, -5.7, -1.9, 1.9, 5.7, 9.5):
        asset.box(MAT_METAL, (11.7, y, tower_base + floors * floor_height * 0.5), (0.22, 0.16, floors * floor_height), tile=1.5)
        asset.box(MAT_METAL, (-11.7, y, tower_base + floors * floor_height * 0.5), (0.22, 0.16, floors * floor_height), tile=1.5)
    # Setback crown and screened mechanical penthouse.
    asset.box(MAT_STONE, (0, 0, 67.0), (19.0, 16.0, 3.5), tile=2.0)
    asset.box(MAT_GLASS, (0, 0, 71.2), (15.0, 12.5, 5.2), tile=2.0)
    for x in (-7.0, -3.5, 0.0, 3.5, 7.0):
        asset.box(MAT_METAL, (x, -6.34, 71.2), (0.13, 0.14, 5.3), tile=1.5)
    asset.box(MAT_METAL, (0, 0, 74.0), (17.2, 14.5, 0.2), tile=2.0)
    return asset.finish()


def create_midrise():
    asset = BuildingAsset("American_Brick_Midrise")
    width, depth, height = 20.0, 14.0, 23.6
    asset.box(MAT_STONE, (0, 0, 0.28), (20.8, 14.8, 0.56), tile=2.0)
    asset.box(MAT_BRICK, (0, 0, height * 0.5), (width, depth, height), tile=2.4)
    asset.box(MAT_STONE, (0, 0, 3.55), (20.5, 14.5, 0.24), tile=1.8)
    for z in (6.9, 10.2, 13.5, 16.8, 20.1, 23.55):
        asset.box(MAT_STONE, (0, -7.10, z), (20.3, 0.28, 0.20), tile=1.5)
        asset.box(MAT_STONE, (0, 7.10, z), (20.3, 0.28, 0.20), tile=1.5)
    y_front = -7.05
    for floor in range(6):
        z = 5.1 + floor * 3.15
        for col, x in enumerate((-7.4, -4.0, -0.6, 2.8, 6.2)):
            add_window_front(asset, x, y_front, z, 2.2, 1.92)
            if floor in (1, 3, 5) and col in (1, 3):
                balcony_z = z - 1.12
                asset.box(MAT_STONE, (x, -7.72, balcony_z), (2.95, 1.05, 0.16), tile=1.2)
                asset.box(MAT_METAL, (x, -8.20, balcony_z + 0.52), (2.85, 0.07, 0.07), tile=1.0)
                for post in range(7):
                    px = x - 1.32 + post * 0.44
                    asset.box(MAT_METAL, (px, -8.20, balcony_z + 0.27), (0.045, 0.055, 0.52), tile=1.0)
    for floor in range(6):
        z = 5.1 + floor * 3.15
        for y in (-4.5, -1.5, 1.5, 4.5):
            add_window_side(asset, 10.04, y, z, 1.85, 1.85, outward=1)
            add_window_side(asset, -10.04, y, z, 1.85, 1.85, outward=-1)
    # Storefront and a deep cornice give the block a recognizable American main-street base.
    for x in (-6.8, -2.3, 2.3, 6.8):
        asset.box(MAT_GLASS, (x, -7.18, 1.85), (4.05, 0.09, 2.55), tile=2.2)
        asset.box(MAT_METAL, (x - 2.0, -7.28, 1.85), (0.10, 0.12, 2.65), tile=1.0)
        asset.box(MAT_METAL, (x + 2.0, -7.28, 1.85), (0.10, 0.12, 2.65), tile=1.0)
        asset.box(MAT_METAL, (x, -7.28, 3.12), (4.1, 0.12, 0.09), tile=1.0)
    asset.box(MAT_STONE, (0, 0, 24.0), (21.0, 15.0, 0.48), tile=2.0)
    asset.box(MAT_CONCRETE, (5.8, 3.5, 24.85), (4.2, 4.0, 1.25), tile=1.8)
    return asset.finish()


def create_house():
    asset = BuildingAsset("American_Suburban_House")
    width, depth = 14.0, 11.0
    asset.box(MAT_STONE, (0, 0, 0.20), (14.6, 11.6, 0.4), tile=2.0)
    asset.box(MAT_CONCRETE, (0, 0, 3.25), (width, depth, 6.1), tile=2.2)
    asset.box(MAT_BRICK, (0, -5.57, 1.5), (13.8, 0.22, 2.5), tile=1.5)
    # Gable roof prism, shingled and edged with a contrasting fascia.
    y0, y1 = -6.0, 6.0
    roof_verts = [(-7.3, y0, 6.1), (7.3, y0, 6.1), (0, y0, 9.4), (-7.3, y1, 6.1), (7.3, y1, 6.1), (0, y1, 9.4)]
    roof_faces = [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (2, 1, 4, 5), (0, 3, 4, 1)]
    asset.custom(MAT_BRICK, roof_verts, roof_faces, tile=2.5)
    asset.box(MAT_STONE, (0, -6.08, 6.12), (14.8, 0.24, 0.22), tile=1.4)
    asset.box(MAT_STONE, (0, 6.08, 6.12), (14.8, 0.24, 0.22), tile=1.4)
    for x in (-4.6, 0.0, 4.6):
        add_window_front(asset, x, -5.55, 4.55, 2.0, 1.55)
    for x in (-4.7, 1.0):
        add_window_front(asset, x, -5.60, 2.1, 1.7, 1.65)
    # Recessed garage door, sectional panel lines, and wood entry porch.
    asset.box(MAT_STONE, (4.2, -5.78, 1.65), (4.9, 0.22, 3.15), tile=1.5)
    asset.box(MAT_METAL, (4.2, -5.92, 1.65), (4.5, 0.08, 2.85), tile=1.4)
    for z in (0.55, 1.15, 1.75, 2.35, 2.75):
        asset.box(MAT_STONE, (4.2, -5.99, z), (4.35, 0.045, 0.05), tile=1.0)
    asset.box(MAT_WOOD, (-2.6, -5.72, 1.55), (1.35, 0.12, 2.8), tile=1.2)
    asset.box(MAT_GLASS, (-2.6, -5.80, 1.85), (0.62, 0.04, 1.7), tile=1.0)
    asset.box(MAT_STONE, (-2.6, -6.35, 0.18), (2.0, 1.15, 0.22), tile=1.0)
    asset.box(MAT_CONCRETE, (-2.6, -6.85, 4.35), (4.6, 2.2, 0.20), tile=1.4)
    asset.box(MAT_BRICK, (-2.6, -7.84, 4.05), (0.18, 0.18, 0.55), tile=1.0)
    for x in (-4.55, -0.65):
        asset.box(MAT_STONE, (x, -7.45, 2.05), (0.18, 0.18, 3.9), tile=1.0)
    # Chimney and ridge cap.
    asset.box(MAT_BRICK, (-5.0, 2.6, 8.0), (1.15, 1.2, 3.2), tile=1.2)
    asset.box(MAT_STONE, (-5.0, 2.6, 9.65), (1.42, 1.45, 0.18), tile=1.0)
    return asset.finish()


def create_diner():
    asset = BuildingAsset("American_Route66_Diner")
    asset.box(MAT_STONE, (0, 0, 0.24), (22.5, 13.5, 0.48), tile=2.0)
    asset.box(MAT_CONCRETE, (0, 0, 2.75), (22.0, 13.0, 5.0), tile=2.6)
    asset.box(MAT_BRICK, (0, -6.58, 0.62), (21.7, 0.24, 0.72), tile=1.4)
    asset.box(MAT_STONE, (0, 0, 5.38), (22.8, 13.8, 0.42), tile=2.0)
    # Long glazed front, metal dividers and shaded red/cream awning.
    asset.box(MAT_REVEAL, (0, -6.62, 2.75), (16.8, 0.06, 2.65), tile=2.0)
    asset.box(MAT_GLASS, (0, -6.70, 2.75), (16.45, 0.05, 2.35), tile=2.0)
    for x in (-8.15, -4.9, -1.65, 1.65, 4.9, 8.15):
        asset.box(MAT_METAL, (x, -6.82, 2.75), (0.11, 0.15, 2.65), tile=1.0)
    asset.box(MAT_METAL, (0, -6.83, 4.06), (16.6, 0.15, 0.12), tile=1.0)
    for i in range(12):
        x = -9.9 + i * 1.8
        accent_mat = MAT_BRICK if i % 2 == 0 else MAT_STONE
        asset.box(accent_mat, (x, -7.05, 4.35), (1.74, 1.0, 0.24), tile=1.2)
    asset.box(MAT_SIGN, (0, -6.92, 5.0), (9.6, 0.35, 0.72), tile=1.6)
    asset.box(MAT_METAL, (0, -7.12, 5.0), (9.0, 0.06, 0.52), tile=1.0)
    # Side sign tower with a large circular route badge.
    asset.box(MAT_METAL, (9.35, -6.9, 6.55), (0.22, 0.25, 3.2), tile=1.0)
    asset.box(MAT_SIGN, (9.35, -6.98, 7.35), (2.9, 0.34, 1.25), tile=1.3)
    asset.box(MAT_STONE, (9.35, -7.18, 7.35), (2.55, 0.08, 0.92), tile=1.0)
    for x in (-7.8, -2.6, 2.6, 7.8):
        asset.box(MAT_METAL, (x, -7.0, 5.58), (0.12, 0.24, 0.42), tile=1.0)
    for x, y in ((-7.0, 2.0), (-2.0, 1.4), (3.0, 2.2)):
        asset.box(MAT_METAL, (x, y, 5.75), (1.8, 1.5, 0.55), tile=1.2)
    add_text_mesh(asset, "ROUTE 66", (0, -7.20, 5.0), 0.42, MAT_STONE)
    add_text_mesh(asset, "DINER", (9.35, -7.26, 7.35), 0.44, MAT_SIGN)
    return asset.finish()


def create_gas_station():
    asset = BuildingAsset("American_Service_Station")
    # Compact convenience store with a deep canopy and visible pump islands.
    asset.box(MAT_STONE, (0, 0, 0.22), (15.0, 10.8, 0.44), tile=1.8)
    asset.box(MAT_BRICK, (0, 0, 2.25), (14.4, 10.2, 3.7), tile=2.0)
    asset.box(MAT_STONE, (0, 0, 4.25), (14.9, 10.7, 0.30), tile=1.5)
    asset.box(MAT_GLASS, (0, -5.17, 2.45), (9.2, 0.08, 2.55), tile=2.0)
    for x in (-4.5, -1.5, 1.5, 4.5):
        asset.box(MAT_METAL, (x, -5.28, 2.45), (0.10, 0.12, 2.65), tile=1.0)
    asset.box(MAT_SIGN, (0, -5.35, 3.95), (8.6, 0.28, 0.55), tile=1.2)
    # Canopy, four square columns, fascia and warm recessed lights.
    for x in (-9.5, 9.5):
        for y in (-5.8, 5.8):
            asset.box(MAT_STONE, (x, y, 3.5), (0.48, 0.48, 6.7), tile=1.2)
            asset.box(MAT_METAL, (x, y, 6.82), (0.68, 0.68, 0.18), tile=1.0)
    asset.box(MAT_CONCRETE, (0, 0, 7.05), (22.5, 14.5, 0.58), tile=2.0)
    asset.box(MAT_SIGN, (0, -7.36, 7.08), (22.6, 0.24, 0.55), tile=1.6)
    asset.box(MAT_STONE, (0, 7.36, 7.08), (22.6, 0.24, 0.55), tile=1.6)
    # Dispenser pedestals and hose/monitor shapes are combined into the same low draw-call mesh groups.
    for x in (-5.8, 0.0, 5.8):
        asset.box(MAT_STONE, (x, -1.4, 0.18), (3.0, 5.7, 0.28), tile=1.2)
        asset.box(MAT_METAL, (x, -1.4, 1.30), (0.90, 0.70, 2.05), tile=1.0)
        asset.box(MAT_SIGN, (x, -1.78, 1.73), (0.56, 0.08, 0.38), tile=1.0)
        asset.box(MAT_STONE, (x, -1.78, 1.30), (0.62, 0.08, 0.08), tile=1.0)
        asset.box(MAT_METAL, (x + 0.53, -1.30, 1.32), (0.06, 0.07, 1.35), tile=1.0)
    for x, y in ((-7.0, -4.2), (0.0, -4.2), (7.0, -4.2)):
        asset.box(MAT_LIGHT, (x, y, 6.72), (1.4, 1.2, 0.08), tile=1.0)
    return asset.finish()


def create_warehouse():
    asset = BuildingAsset("American_Industrial_Warehouse")
    width, depth, height = 34.0, 25.0, 11.0
    asset.box(MAT_STONE, (0, 0, 0.28), (35.0, 26.0, 0.56), tile=2.5)
    asset.box(MAT_CONCRETE, (0, 0, height / 2), (width, depth, height), tile=3.0)
    asset.box(MAT_METAL, (0, 0, 10.75), (35.2, 26.2, 0.45), tile=2.0)
    # Closely spaced ribs, high windows and three recessed roll-up loading doors.
    for x in range(-16, 17, 2):
        asset.box(MAT_METAL, (x, -12.58, 5.5), (0.08, 0.18, 10.2), tile=1.0)
        asset.box(MAT_METAL, (x, 12.58, 5.5), (0.08, 0.18, 10.2), tile=1.0)
    for z in (8.6,):
        for x in (-11.0, -5.5, 0.0, 5.5, 11.0):
            asset.box(MAT_GLASS, (x, -12.67, z), (4.4, 0.08, 1.2), tile=1.8)
            asset.box(MAT_METAL, (x, -12.75, z), (0.10, 0.12, 1.32), tile=1.0)
    for x in (-10.5, 0.0, 10.5):
        asset.box(MAT_REVEAL, (x, -12.68, 2.75), (5.8, 0.11, 5.3), tile=1.2)
        asset.box(MAT_METAL, (x, -12.77, 2.75), (5.15, 0.12, 4.65), tile=1.3)
        for z in (0.65, 1.25, 1.85, 2.45, 3.05, 3.65, 4.25):
            asset.box(MAT_STONE, (x, -12.86, z), (5.0, 0.06, 0.055), tile=1.0)
        asset.box(MAT_STONE, (x, -13.0, 0.22), (6.2, 1.2, 0.44), tile=1.2)
        asset.box(MAT_METAL, (x, -13.05, 5.55), (6.0, 1.0, 0.18), tile=1.4)
        for px in (x - 2.6, x + 2.6):
            asset.box(MAT_STONE, (px, -13.10, 4.9), (0.18, 0.20, 1.3), tile=1.0)
    # Office entry and signage on the exposed end wall.
    asset.box(MAT_GLASS, (17.12, 6.8, 3.1), (0.09, 5.2, 5.2), tile=1.8)
    for y in (4.2, 6.8, 9.4):
        asset.box(MAT_METAL, (17.22, y, 3.1), (0.14, 0.10, 5.3), tile=1.0)
    asset.box(MAT_SIGN, (17.28, 6.8, 6.5), (0.22, 5.8, 0.72), tile=1.3)
    add_text_mesh(asset, "RIVERPORT", (17.42, 6.8, 6.5), 0.40, MAT_STONE)
    return asset.finish()


def create_water_tower():
    asset = BuildingAsset("American_Water_Tower")
    # A believable steel-legged municipal water tower used as a distant landmark.
    for x in (-3.0, 3.0):
        for y in (-3.0, 3.0):
            asset.cylinder(MAT_METAL, (x, y, 8.5), 0.18, 17.0, sides=16)
            for z in (3.5, 8.5, 13.5):
                asset.cylinder(MAT_METAL, (x, y, z), 0.27, 0.20, sides=16)
    # Cross-bracing, inclined as rectangular steel members.
    for z0, z1 in ((1.4, 7.8), (8.7, 15.0)):
        for y in (-3.0, 3.0):
            for left_right in (-1, 1):
                p1 = Vector((left_right * 3.0, y, z0))
                p2 = Vector((-left_right * 3.0, y, z1))
                vec = p2 - p1
                quat = Vector((0, 0, 1)).rotation_difference(vec.normalized())
                asset.box(MAT_METAL, tuple((p1 + p2) * 0.5), (0.14, 0.14, vec.length), tile=1.0, rotation=quat)
        for x in (-3.0, 3.0):
            for front_back in (-1, 1):
                p1 = Vector((x, front_back * 3.0, z0))
                p2 = Vector((x, -front_back * 3.0, z1))
                vec = p2 - p1
                quat = Vector((0, 0, 1)).rotation_difference(vec.normalized())
                asset.box(MAT_METAL, tuple((p1 + p2) * 0.5), (0.14, 0.14, vec.length), tile=1.0, rotation=quat)
    asset.cylinder(MAT_STONE, (0, 0, 16.0), 4.2, 0.45, sides=32)
    asset.cylinder(MAT_CONCRETE, (0, 0, 19.8), 3.75, 7.2, sides=48)
    asset.cylinder(MAT_METAL, (0, 0, 23.42), 3.85, 0.35, sides=40)
    asset.cylinder(MAT_STONE, (0, 0, 16.8), 4.3, 0.42, sides=40)
    asset.cylinder(MAT_METAL, (0, 0, 23.85), 3.35, 0.18, sides=36)
    return asset.finish()


assets = {
    "American_Glass_Office_Tower": create_office_tower(),
    "American_Brick_Midrise": create_midrise(),
    "American_Suburban_House": create_house(),
    "American_Route66_Diner": create_diner(),
    "American_Service_Station": create_gas_station(),
    "American_Industrial_Warehouse": create_warehouse(),
    "American_Water_Tower": create_water_tower(),
}


def export_asset(root, path):
    for obj in bpy.context.scene.objects:
        obj.select_set(False)
    root.location = (0, 0, 0)
    root.select_set(True)
    for child in root.children_recursive:
        child.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH", "EMPTY"},
        global_scale=1.0,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        use_tspace=True,
        add_leaf_bones=False,
        path_mode="AUTO",
        embed_textures=False,
    )


for asset_name, root in assets.items():
    export_asset(root, os.path.join(MODEL_DIR, asset_name + ".fbx"))


class RoadBuilder(MeshBuilder):
    def rect(self, x0, x1, z0, z1, y, tile=(1.0, 1.0)):
        self.quad(((x0, z0, y), (x1, z0, y), (x1, z1, y), (x0, z1, y)), tile=1.0)
        if self.uvs:
            scale_x, scale_z = tile
            self.uvs[-1] = [(0, 0), (scale_x, 0), (scale_x, scale_z), (0, scale_z)]

    def intersection_table(self, cx, cz):
        offsets = [-10.0, -9.0, -6.0, 6.0, 9.0, 10.0]
        def h(distance):
            distance = abs(distance)
            if distance <= 6.0: return 0.15
            if distance <= 9.0: return 0.10
            if distance <= 10.0: return 0.10 * (10.0 - distance)
            return 0.0
        def height(dx, dz):
            ax, az = abs(dx), abs(dz)
            hx, hz = h(ax), h(az)
            if ax <= 6.0 and az <= 6.0: return 0.15
            if ax > 6.0 and az <= 6.0: return hx
            if az > 6.0 and ax <= 6.0: return hz
            return min(hx, hz)
        for zi in range(len(offsets) - 1):
            for xi in range(len(offsets) - 1):
                x0, x1 = offsets[xi], offsets[xi + 1]
                z0, z1 = offsets[zi], offsets[zi + 1]
                self.quad(((cx+x0, cz+z0, height(x0,z0)), (cx+x1, cz+z0, height(x1,z0)),
                           (cx+x1, cz+z1, height(x1,z1)), (cx+x0, cz+z1, height(x0,z1))))


road_mesh = RoadBuilder("AmericanDistrict_Asphalt", MAT_ASPHALT)
walk_mesh = RoadBuilder("AmericanDistrict_Sidewalks", MAT_SIDEWALK)
mark_mesh = RoadBuilder("AmericanDistrict_Markings", MAT_MARKING)
park_mesh = RoadBuilder("AmericanDistrict_ParkGround", MAT_PARK)
park_walk_mesh = RoadBuilder("AmericanDistrict_ParkPaths", MAT_SIDEWALK)
park_prop_mesh = RoadBuilder("AmericanDistrict_ParkProps", MAT_METAL)
park_tree_mesh = RoadBuilder("AmericanDistrict_ParkTrees", MAT_LEAF)
park_trunk_mesh = RoadBuilder("AmericanDistrict_ParkTrunks", MAT_BRICK)


def avenue(x, z0, z1):
    road_mesh.rect(x-6, x+6, z0, z1, 0.008, (1, (z1-z0)/16))
    for side in (-1, 1):
        wc = x + side * 7.5
        walk_mesh.box((wc, (z0+z1)/2, 0.05), (3.0, z1-z0, 0.10), tile=10)
        curb = x + side * 6.0
        walk_mesh.box((curb, (z0+z1)/2, 0.075), (0.18, z1-z0, 0.15), tile=10)
    for z in range(int(z0)+6, int(z1)-2, 12):
        mark_mesh.rect(x-0.06, x+0.06, z, z+3.0, 0.024, (1,1))


def cross_street(x0, x1, z):
    road_mesh.rect(x0, x1, z-6, z+6, 0.008, ((x1-x0)/16, 0.75))
    # Pedestrian walks stop at the highway sidewalk line, so they never span its lanes.
    side_start = x0 + 3.0 if x0 > 0 else x0
    side_end = x1 if x1 > 0 else x1 - 3.0
    if x0 < 0 and x1 < 0:
        side_start, side_end = x0, x1 - 3.0
    for side in (-1, 1):
        zc = z + side * 7.5
        walk_mesh.box(((side_start+side_end)/2, zc, 0.05), (side_end-side_start, 3.0, 0.10), tile=8)
        curb_z = z + side * 6.0
        walk_mesh.box(((side_start+side_end)/2, curb_z, 0.075), (side_end-side_start, 0.18, 0.15), tile=8)
    for x in range(int(x0)+6, int(x1)-2, 12):
        mark_mesh.rect(x, x+3.0, z-0.06, z+0.06, 0.024, (1,1))


def connect_region(side, z0, z1, crosses, avenues):
    if side == "east":
        x0, x1 = 6.0, 106.0
    else:
        x0, x1 = -106.0, -6.0
    for x in avenues:
        avenue(x, z0, z1)
    for z in crosses:
        cross_street(x0, x1, z)
        for x in [0.0] + avenues:
            road_mesh.intersection_table(x, z)
        # Main-highway zebra crossings, two local intersections and stop bars.
        for center_x in (0.0, avenues[0], avenues[-1]):
            for side_z in (-11.5, 11.5):
                for stripe in range(7):
                    zc = z + side_z + stripe * 0.82 - 2.46
                    mark_mesh.rect(center_x-5.0, center_x+5.0, zc-0.24, zc+0.24, 0.026, (1,1))
        if side == "east":
            mark_mesh.rect(9.4, 9.85, z-5, z+5, 0.026, (1,1))
        else:
            mark_mesh.rect(-9.85, -9.4, z-5, z+5, 0.026, (1,1))


# Northgate business district: parallel streets, repeated cross streets and visible exits.
connect_region("east", 540.0, 1050.0, [570.0, 720.0, 870.0, 1020.0], [42.0, 96.0])
# Maple Crossing: compact residential blocks and a Route 66 commercial street.
connect_region("west", 1230.0, 1770.0, [1260.0, 1410.0, 1560.0, 1710.0], [-42.0, -96.0])
# A signed, local access spur leads from the west avenue to the service station.
road_mesh.rect(-42.0, -31.0, 1344.0, 1356.0, 0.008, (0.70,0.75))
# Riverport: warehouses and a landscaped municipal park connected to the highway.
connect_region("east", 2050.0, 2600.0, [2080.0, 2230.0, 2380.0, 2530.0], [42.0, 96.0])

# A short side street and marked parking field beside the Route 66 diner.
road_mesh.rect(-42.0, -8.0, 1622.0, 1634.0, 0.008, (2.1,0.75))
road_mesh.rect(-51.0, -31.0, 1595.0, 1615.0, 0.008, (1.25,1.25))
road_mesh.rect(-42.0, -31.0, 1612.0, 1628.0, 0.008, (0.7,1.0))
for slot in range(9):
    x = -49.0 + slot * 2.0
    mark_mesh.rect(x, x+0.10, 1597.0, 1610.0, 0.025, (1,1))
mark_mesh.rect(-49.0, -33.0, 1610.0, 1610.12, 0.025, (1,1))

# Riverport park green, paved loop, footpaths, benches, lamps and mature street trees.
park_mesh.rect(54.0, 84.0, 2392.0, 2518.0, 0.018, (3,12))
park_walk_mesh.rect(60.0, 78.0, 2394.0, 2516.0, 0.025, (2,12))
park_walk_mesh.rect(55.0, 83.0, 2448.0, 2462.0, 0.028, (4,2))
for z in (2410.0, 2434.0, 2476.0, 2500.0):
    for x in (58.0, 80.0):
        park_trunk_mesh.cylinder((x, z, 2.6), 0.22, 5.2, sides=12)
        # Layered oval crowns read as broadleaf shade trees at driving distance.
        park_tree_mesh.cylinder((x, z, 6.1), 2.05, 3.2, sides=16)
        park_tree_mesh.cylinder((x-0.5, z+0.25, 6.3), 1.35, 2.6, sides=14)
        park_tree_mesh.cylinder((x+0.55, z-0.2, 6.25), 1.25, 2.5, sides=14)
for z in (2425.0, 2487.0):
    for x in (58.0, 80.0):
        park_prop_mesh.box((x, z, 0.42), (2.8, 0.42, 0.12), tile=1.0)
        park_prop_mesh.box((x, z-0.16, 0.73), (2.8, 0.12, 0.42), tile=1.0)
        for dx in (-1.15, 1.15):
            park_prop_mesh.box((x+dx, z, 0.20), (0.12, 0.28, 0.44), tile=1.0)
for x in (57.0, 81.0):
    park_prop_mesh.cylinder((x, 2455.0, 3.2), 0.10, 6.4, sides=12)
    park_prop_mesh.box((x, 2455.0, 6.45), (0.42, 0.42, 0.18), tile=1.0)

# Build and export the road, walk, line and park meshes. Unity's configured FBX axis
# conversion mirrors X and makes source-Y negative Unity-Z. Pre-flip X and Y so the
# networks stay on the designed side of the highway and occupy positive Unity-Z.
road_objects = [
    road_mesh.object(road_collection, "AmericanDistrict_Asphalt", mirror_x=True, mirror_y=True),
    walk_mesh.object(road_collection, "AmericanDistrict_Sidewalks", mirror_x=True, mirror_y=True),
    mark_mesh.object(road_collection, "AmericanDistrict_Markings", mirror_x=True, mirror_y=True),
    park_mesh.object(road_collection, "AmericanDistrict_ParkGround", mirror_x=True, mirror_y=True),
    park_walk_mesh.object(road_collection, "AmericanDistrict_ParkPaths", mirror_x=True, mirror_y=True),
    park_prop_mesh.object(road_collection, "AmericanDistrict_ParkProps", mirror_x=True, mirror_y=True),
    park_tree_mesh.object(road_collection, "AmericanDistrict_ParkTrees", mirror_x=True, mirror_y=True),
    park_trunk_mesh.object(road_collection, "AmericanDistrict_ParkTrunks", mirror_x=True, mirror_y=True),
]
for obj in bpy.context.scene.objects:
    obj.select_set(False)
for obj in road_objects:
    obj.select_set(True)
bpy.context.view_layer.objects.active = road_objects[0]
bpy.ops.export_scene.fbx(
    filepath=ROAD_FBX,
    use_selection=True,
    object_types={"MESH"},
    global_scale=1.0,
    apply_unit_scale=True,
    axis_forward="-Z",
    axis_up="Y",
    use_mesh_modifiers=True,
    add_leaf_bones=False,
    path_mode="AUTO",
    embed_textures=False,
)


def set_preview_position(root, x, z):
    root.location = (x, -z, 0.0)


# Place copies of the exported prototypes in the editable Blender overview only.
preview_layout = [
    ("American_Glass_Office_Tower", 68, 650),
    ("American_Brick_Midrise", 20, 650),
    ("American_Brick_Midrise", 68, 800),
    ("American_Suburban_House", -77, 1350),
    ("American_Suburban_House", -60, 1350),
    ("American_Suburban_House", -77, 1490),
    ("American_Suburban_House", -60, 1490),
    ("American_Suburban_House", -77, 1635),
    ("American_Suburban_House", -60, 1635),
    ("American_Route66_Diner", -20, 1635),
    ("American_Service_Station", -20, 1350),
    ("American_Industrial_Warehouse", 69.4, 2155),
    ("American_Industrial_Warehouse", 69.4, 2305),
    ("American_Water_Tower", 111, 2305),
    ("American_Brick_Midrise", 20, 2455),
]
for index, (name, x, z) in enumerate(preview_layout):
    source = assets[name]
    if index == 0:
        set_preview_position(source, x, z)
        continue
    duplicate = source.copy()
    duplicate.data = None
    duplicate.name = name + "_Preview_" + str(index)
    model_collection.objects.link(duplicate)
    for child in source.children_recursive:
        copy = child.copy()
        if child.data is not None:
            copy.data = child.data
        model_collection.objects.link(copy)
        copy.parent = duplicate
        copy.matrix_parent_inverse = child.matrix_parent_inverse.copy()
        copy.location = child.location.copy()
        copy.rotation_euler = child.rotation_euler.copy()
        copy.scale = child.scale.copy()
    set_preview_position(duplicate, x, z)

# The native existing highway is drawn in the overview for context; it is not exported.
preview_road = MeshBuilder("Main_Highway_Preview", MAT_ASPHALT)
preview_road.box((0, -1300, -0.05), (12, 2700, 0.10), tile=18)
preview_road.object(presentation_collection, "Main_Highway_Preview")

world = bpy.data.worlds.new("American City Preview")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.21, 0.25, 0.29, 1.0)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7

camera_data = bpy.data.cameras.new("Expansion_Overview_Camera")
camera = bpy.data.objects.new("Expansion_Overview_Camera", camera_data)
presentation_collection.objects.link(camera)
camera.location = (0.0, -1300.0, 220.0)
camera.rotation_euler = (0.0, 0.0, 0.0)
camera.data.type = "ORTHO"
camera.data.ortho_scale = 2850.0
scene.camera = camera

light_data = bpy.data.lights.new("Overview_Sun", "SUN")
light_data.energy = 2.2
light_data.angle = math.radians(12)
light_obj = bpy.data.objects.new("Overview_Sun", light_data)
presentation_collection.objects.link(light_obj)
light_obj.rotation_euler = (math.radians(24), math.radians(-12), math.radians(-24))

scene.render.filepath = PREVIEW_PATH
scene.render.film_transparent = False
scene.render.resolution_percentage = 55
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
bpy.ops.render.render(write_still=True)

print("Saved Blender source:", BLEND_PATH)
print("Exported district roads:", ROAD_FBX)
print("Exported buildings:", len(assets))
print("Rendered map preview:", PREVIEW_PATH)

import bpy
import math
import os
from mathutils import Vector


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SOURCE_DIR = os.path.join(ROOT, "BlenderSource")
MODEL_DIR = os.path.join(ROOT, "Assets", "Game", "City", "Models")
BLEND_PATH = os.path.join(SOURCE_DIR, "Noor_Tower.blend")
FBX_PATH = os.path.join(MODEL_DIR, "Noor_Tower.fbx")
PREVIEW_PATH = os.path.join(SOURCE_DIR, "Noor_Tower_Preview.png")

os.makedirs(MODEL_DIR, exist_ok=True)
os.makedirs(SOURCE_DIR, exist_ok=True)

# Start from an empty, meter-scaled scene.
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.0
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.render.resolution_x = 1200
scene.render.resolution_y = 1600
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.film_transparent = False
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"

architecture = bpy.data.collections.new("Noor Tower | Architecture")
site = bpy.data.collections.new("Noor Tower | Arrival Plaza")
presentation = bpy.data.collections.new("Presentation | Render Only")
scene.collection.children.link(architecture)
scene.collection.children.link(site)
scene.collection.children.link(presentation)


def make_material(name, color, metallic=0.0, roughness=0.4, emission=None):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission[0], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission[1]
    return mat


glass = make_material("Noor_Glass_Deep_Teal", (0.055, 0.17, 0.23), 0.68, 0.19)
glass_lobby = make_material("Noor_Glass_Lobby", (0.025, 0.085, 0.105), 0.48, 0.2)
titanium = make_material("Noor_Titanium_Champagne", (0.66, 0.42, 0.2), 0.82, 0.28)
silver = make_material("Noor_Titanium_Platinum", (0.57, 0.68, 0.72), 0.82, 0.24)
limestone = make_material("Noor_Stone_Warm_Limestone", (0.58, 0.51, 0.4), 0.08, 0.47)
granite = make_material("Noor_Stone_Dark_Granite", (0.18, 0.22, 0.22), 0.27, 0.34)
water = make_material("Noor_Water_Reflective_Teal", (0.012, 0.13, 0.16), 0.65, 0.12)
lobby_light = make_material("Noor_Lobby_Warm_Light", (0.9, 0.47, 0.16), 0.1, 0.28, ((1.0, 0.28, 0.08), 1.4))


def link_object(obj, collection):
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    collection.objects.link(obj)
    return obj


def mesh_object(name, vertices, faces, material, collection, smooth=True):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if material:
        mesh.materials.append(material)
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    return obj


def radius_at(theta, core, wings, rotation):
    result = core
    for wing_index, wing_length in enumerate(wings):
        direction = rotation + wing_index * (2.0 * math.pi / 3.0)
        delta = (theta - direction + math.pi) % (2.0 * math.pi) - math.pi
        # Three distinct petals that taper back into the central core between wings.
        shape = max(0.0, (math.cos(delta) - 0.48) / 0.52) ** 0.78
        result += wing_length * shape
    return result


def add_loft(name, sections, material, collection, segments=180, cap_bottom=True, cap_top=True):
    vertices = []
    faces = []
    for z, core, wings, rotation in sections:
        for i in range(segments):
            theta = (2.0 * math.pi * i) / segments
            radius = radius_at(theta, core, wings, rotation)
            vertices.append((radius * math.cos(theta), radius * math.sin(theta), z))
    for level in range(len(sections) - 1):
        lower = level * segments
        upper = (level + 1) * segments
        for i in range(segments):
            nxt = (i + 1) % segments
            faces.append((lower + i, lower + nxt, upper + nxt, upper + i))
    if cap_bottom:
        center_index = len(vertices)
        vertices.append((0.0, 0.0, sections[0][0]))
        for i in range(segments):
            faces.append((center_index, (i + 1) % segments, i))
    if cap_top:
        center_index = len(vertices)
        vertices.append((0.0, 0.0, sections[-1][0]))
        last_ring = (len(sections) - 1) * segments
        for i in range(segments):
            nxt = (i + 1) % segments
            faces.append((center_index, last_ring + i, last_ring + nxt))
    return mesh_object(name, vertices, faces, material, collection)


def add_lobed_band(name, z, core, wings, rotation, width, overhang, material, collection, segments=180):
    vertices = []
    faces = []
    z0, z1 = z - width * 0.5, z + width * 0.5
    for side_z, radial_offset in ((z0, overhang), (z1, overhang), (z0, 0.03), (z1, 0.03)):
        for i in range(segments):
            theta = (2.0 * math.pi * i) / segments
            r = radius_at(theta, core, wings, rotation) + radial_offset
            vertices.append((r * math.cos(theta), r * math.sin(theta), side_z))
    outer_bottom, outer_top = 0, segments
    inner_bottom, inner_top = 2 * segments, 3 * segments
    for i in range(segments):
        nxt = (i + 1) % segments
        faces.append((outer_bottom + i, outer_bottom + nxt, outer_top + nxt, outer_top + i))
        faces.append((outer_top + i, outer_top + nxt, inner_top + nxt, inner_top + i))
        faces.append((inner_top + i, inner_top + nxt, inner_bottom + nxt, inner_bottom + i))
        faces.append((inner_bottom + i, inner_bottom + nxt, outer_bottom + nxt, outer_bottom + i))
    return mesh_object(name, vertices, faces, material, collection)


def tier_profile(floor_index, floor_count, base_z, floor_height):
    t = floor_index / floor_count
    tier = floor_index // 3
    wing_base = 14.2 * ((1.0 - t) ** 0.82) + 0.15
    wings = []
    for wing in range(3):
        setback_count = sum(1 for setback in range(1, tier + 1) if (setback - 1) % 3 == wing)
        wings.append(max(0.12, wing_base - setback_count * 1.0))
    core = 7.2 * (1.0 - t) + 3.15
    rotation = math.radians(tier * 2.1)
    z = base_z + floor_index * floor_height
    return (z, core, wings, rotation)


def add_vertical_fins(name, sections, count, width, inner_depth, outer_depth, material, collection):
    vertices = []
    faces = []
    for fin_index in range(count):
        base_angle = (2.0 * math.pi * fin_index) / count
        start = len(vertices)
        half_width = width * 0.5
        for z, core, wings, rotation in sections:
            angle = base_angle + rotation
            center_radius = radius_at(angle, core, wings, rotation)
            angle_delta = half_width / max(center_radius, 1.0)
            # Each course is a slim extruded blade. Its outline follows the spiralling setbacks.
            for theta, radial_offset in (
                (angle - angle_delta, inner_depth),
                (angle - angle_delta, outer_depth),
                (angle + angle_delta, outer_depth),
                (angle + angle_delta, inner_depth),
            ):
                r = radius_at(theta, core, wings, rotation) + radial_offset
                vertices.append((r * math.cos(theta), r * math.sin(theta), z))
        course_count = len(sections)
        for course in range(course_count - 1):
            a = start + course * 4
            b = a + 4
            faces.extend([
                (a, a + 1, b + 1, b),
                (a + 1, a + 2, b + 2, b + 1),
                (a + 2, a + 3, b + 3, b + 2),
                (a + 3, a, b, b + 3),
            ])
        first = start
        last = start + (course_count - 1) * 4
        faces.append((first, first + 3, first + 2, first + 1))
        faces.append((last, last + 1, last + 2, last + 3))
    return mesh_object(name, vertices, faces, material, collection, smooth=False)


def add_torus(name, location, major_radius, minor_radius, material, collection, scale=(1.0, 1.0, 1.0)):
    bpy.ops.mesh.primitive_torus_add(
        major_segments=96,
        minor_segments=12,
        location=location,
        major_radius=major_radius,
        minor_radius=minor_radius,
    )
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    link_object(obj, collection)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


# Arrival forecourt: a raised three-petal stone apron gives the single landmark a believable footprint.
plaza_sections = [
    (0.12, 18.0, [10.2, 10.2, 10.2], 0.0),
    (0.42, 18.0, [10.2, 10.2, 10.2], 0.0),
]
add_loft("Plaza_Three_Petal_Paving", plaza_sections, granite, site, segments=180)
add_lobed_band("Plaza_Perimeter_Stone_Edge", 0.40, 18.0, [10.2] * 3, 0.0, 0.25, 0.42, limestone, site)

# Podium levels move inward as they rise, leaving broad roof terraces around the tower.
add_loft("Podium_Granite_Base", [
    (0.42, 15.0, [9.2] * 3, 0.0),
    (2.3, 15.0, [9.2] * 3, 0.0),
], granite, architecture)
add_loft("Podium_Limestone_Mass", [
    (2.3, 14.1, [8.7] * 3, 0.0),
    (5.3, 13.8, [8.5] * 3, math.radians(0.5)),
    (7.5, 12.8, [7.9] * 3, math.radians(1.0)),
], limestone, architecture)
add_loft("Podium_Upper_Terrace", [
    (7.5, 11.7, [7.2] * 3, math.radians(1.0)),
    (10.0, 11.3, [6.8] * 3, math.radians(1.5)),
], granite, architecture)

for label, z, core, wing, rotation, material in [
    ("Podium_Entry_Cornice", 2.25, 15.0, 9.2, 0.0, titanium),
    ("Podium_Mid_Cornice", 5.32, 13.8, 8.5, math.radians(0.5), silver),
    ("Podium_Roof_Cornice", 7.52, 12.8, 7.9, math.radians(1.0), titanium),
    ("Podium_Lobby_Head", 16.95, 6.25, 11.2, math.radians(0.2), titanium),
]:
    add_lobed_band(label, z, core, [wing] * 3, rotation, 0.34, 0.54, material, architecture)

# High lobby curtain wall and the repeated vertical columns establish the human-scale base.
lobby_base_z = 10.0
lobby_top_z = 17.1
lobby_sections = [
    (lobby_base_z, 6.25, [11.2] * 3, 0.0),
    (lobby_base_z + 1.0, 6.25, [11.2] * 3, 0.0),
    (lobby_top_z, 6.25, [11.2] * 3, math.radians(0.2)),
]
add_loft("Lobby_Glass_CurtainWall", lobby_sections, glass_lobby, architecture, segments=180)
add_vertical_fins("Lobby_Titanium_Mullions", lobby_sections, 48, 0.32, 0.0, 0.36, silver, architecture)
add_lobed_band("Lobby_Entry_Light_Band", 10.35, 6.25, [11.2] * 3, 0.0, 0.18, 0.42, lobby_light, architecture)

# Landmark tower: 44 human-scale floors, three petals around a shared core, with one wing setting back per tier.
floor_count = 44
floor_height = 3.75
tower_base_z = lobby_top_z
tower_sections = [tier_profile(i, floor_count, tower_base_z, floor_height) for i in range(floor_count + 1)]
tower_roof_z = tower_sections[-1][0]
add_loft("Tower_Glass_Facade", tower_sections, glass, architecture, segments=192)
add_vertical_fins("Tower_Champagne_Vertical_Fins", tower_sections, 42, 0.36, 0.02, 0.42, titanium, architecture)

# Projecting bands at every floor and a stronger ledge every third floor articulate the spiral setbacks.
for i, (z, core, wings, rotation) in enumerate(tower_sections[1:-1], start=1):
    is_tier = i % 3 == 0
    add_lobed_band(
        f"Tower_Tier_Overhang_{i:02d}" if is_tier else f"Tower_Floor_Separator_{i:02d}",
        z,
        core,
        wings,
        rotation,
        0.36 if is_tier else 0.18,
        0.82 if is_tier else 0.32,
        titanium if is_tier else silver,
        architecture,
        segments=192,
    )

# Roof crown and fine needle spire.
add_lobed_band("Crown_Roof_Ring", tower_roof_z - 0.06, 3.15, [0.12] * 3, math.radians(20.0), 0.55, 0.72, silver, architecture, segments=144)
spire_sections = [
    (tower_roof_z - 0.05, 2.8, [0.0] * 3, 0.0),
    (tower_roof_z + 5.0, 2.2, [0.0] * 3, 0.0),
    (tower_roof_z + 11.0, 1.25, [0.0] * 3, 0.0),
    (tower_roof_z + 18.0, 0.64, [0.0] * 3, 0.0),
    (tower_roof_z + 25.0, 0.27, [0.0] * 3, 0.0),
    (tower_roof_z + 32.0, 0.035, [0.0] * 3, 0.0),
]
add_loft("Sculpted_Platinum_Spire", spire_sections, silver, architecture, segments=72, cap_bottom=False)
for z, r in ((tower_roof_z + 4.8, 2.25), (tower_roof_z + 10.8, 1.3), (tower_roof_z + 17.8, 0.68)):
    add_torus(f"Spire_Service_Collar_{int(z)}", (0.0, 0.0, z), r, 0.09, titanium, architecture)

# Three shallow reflecting pools occupy the open valleys between the podium wings.
for idx, degrees in enumerate((60.0, 180.0, 300.0), start=1):
    angle = math.radians(degrees)
    radius = 22.5
    x, y = radius * math.cos(angle), radius * math.sin(angle)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=12, radius=1.0, location=(x, y, 0.48))
    pool = bpy.context.object
    pool.name = f"Arrival_Pool_{idx:02d}"
    pool.scale = (4.0, 2.15, 0.09)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    pool.data.materials.append(water)
    link_object(pool, site)
    for polygon in pool.data.polygons:
        polygon.use_smooth = True
    add_torus(f"Arrival_Pool_Rim_{idx:02d}", (x, y, 0.48), 4.0, 0.10, titanium, site, scale=(1.0, 0.54, 1.0))

# A subtle illuminated canopy line gives the ground-level lobby a lived-in scale.
for i in range(36):
    angle = math.radians(i * 10.0)
    z = 9.25
    radius = radius_at(angle, 6.25, [11.2] * 3, 0.0) + 0.62
    x, y = radius * math.cos(angle), radius * math.sin(angle)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, y, z))
    canopy = bpy.context.object
    canopy.name = f"Lobby_Canopy_Light_{i:02d}"
    canopy.scale = (0.62, 0.12, 0.07)
    canopy.rotation_euler[2] = angle
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    canopy.data.materials.append(lobby_light)
    link_object(canopy, architecture)

# Join like materials before export so the landmark stays light enough for an open-world scene.
for collection in (architecture, site):
    for obj in list(collection.objects):
        if obj.type == "MESH":
            bpy.ops.object.select_all(action="DESELECT")
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            obj.select_set(False)

material_groups = {}
for obj in list(architecture.objects) + list(site.objects):
    if obj.type == "MESH" and obj.data.materials:
        material_groups.setdefault(obj.data.materials[0].name, []).append(obj)

for material_name, objects in material_groups.items():
    if len(objects) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.object.join()
    objects[0].name = material_name

# Render-only setup: kept in the .blend, omitted from the FBX export.
world = bpy.data.worlds.new("Noor Tower | Evening Sky") if not bpy.data.worlds else bpy.data.worlds[0]
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.16, 0.22, 0.29, 1.0)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.32


def aim_at(obj, target):
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


bpy.ops.object.camera_add(location=(280.0, -360.0, 238.0))
camera = bpy.context.object
camera.name = "Preview_Camera"
camera.data.lens = 58.0
aim_at(camera, (0.0, 0.0, 106.0))
scene.camera = camera
link_object(camera, presentation)


def area_light(name, location, energy, color, size, target):
    bpy.ops.object.light_add(type="AREA", location=location)
    light = bpy.context.object
    light.name = name
    light.data.energy = energy
    light.data.color = color
    light.data.shape = "DISK"
    light.data.size = size
    aim_at(light, target)
    link_object(light, presentation)
    return light


area_light("Key | Warm Dusk", (130.0, -180.0, 250.0), 210000.0, (1.0, 0.76, 0.52), 120.0, (0.0, 0.0, 105.0))
area_light("Fill | Cool Sky", (-170.0, -30.0, 155.0), 140000.0, (0.44, 0.65, 1.0), 150.0, (0.0, 0.0, 100.0))
area_light("Rim | Late Sun", (10.0, 180.0, 210.0), 250000.0, (1.0, 0.55, 0.29), 110.0, (0.0, 0.0, 110.0))

scene.render.filepath = PREVIEW_PATH
bpy.ops.render.render(write_still=True)

# Save the editable Blender source, then export only architectural/site meshes for Unity.
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
bpy.ops.object.select_all(action="DESELECT")
for obj in list(architecture.objects) + list(site.objects):
    obj.select_set(True)
bpy.context.view_layer.objects.active = bpy.data.objects.get("Tower_Glass_Facade")
bpy.ops.export_scene.fbx(
    filepath=FBX_PATH,
    use_selection=True,
    object_types={"MESH"},
    global_scale=1.0,
    apply_unit_scale=True,
    bake_space_transform=False,
    axis_forward="-Z",
    axis_up="Y",
    add_leaf_bones=False,
    use_mesh_modifiers=True,
    path_mode="AUTO",
    embed_textures=False,
    colors_type="SRGB",
)
print("Saved Blender source:", BLEND_PATH)
print("Exported Unity FBX:", FBX_PATH)
print("Rendered preview:", PREVIEW_PATH)

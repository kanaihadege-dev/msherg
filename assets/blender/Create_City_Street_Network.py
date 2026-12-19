import bpy
import math
import os
from mathutils import Vector


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SOURCE_DIR = os.path.join(ROOT, "BlenderSource")
MODEL_DIR = os.path.join(ROOT, "Assets", "Game", "City", "Models")
BLEND_PATH = os.path.join(SOURCE_DIR, "City_Street_Network.blend")
FBX_PATH = os.path.join(MODEL_DIR, "City_Street_Network.fbx")
PREVIEW_PATH = os.path.join(SOURCE_DIR, "City_Street_Network_Preview.png")
NETWORK_WORLD_Z = 220.0
AVENUE_X = -28.0
CROSS_STREETS_Z = [-180.0, -60.0, 60.0, 180.0]  # world Z: 40, 160, 280, 400

os.makedirs(SOURCE_DIR, exist_ok=True)
os.makedirs(MODEL_DIR, exist_ok=True)

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.0
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1200
scene.render.resolution_y = 850
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"

roads_collection = bpy.data.collections.new("City Street Network | Driveable Meshes")
presentation = bpy.data.collections.new("Preview Only")
scene.collection.children.link(roads_collection)
scene.collection.children.link(presentation)


def make_material(name, color, roughness=0.7, metallic=0.0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1.0)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return material


asphalt = make_material("City_Asphalt_PBR", (0.085, 0.095, 0.105), 0.84)
concrete = make_material("City_Sidewalk_Concrete", (0.34, 0.35, 0.34), 0.78)
markings = make_material("City_Road_Marking", (0.86, 0.84, 0.74), 0.58)


class MeshBuilder:
    def __init__(self, name, material):
        self.name = name
        self.material = material
        self.vertices = []
        self.faces = []
        self.face_uvs = []

    def quad(self, points, uvs=None):
        start = len(self.vertices)
        self.vertices.extend(points)
        self.faces.append((start, start + 1, start + 2, start + 3))
        self.face_uvs.append(uvs or ((0, 0), (1, 0), (1, 1), (0, 1)))

    def rect(self, x0, x1, z0, z1, y, uv=(1.0, 1.0)):
        # Blender Z-up; the road's Unity forward axis becomes Blender Y.
        self.quad(
            ((x0, z0, y), (x1, z0, y), (x1, z1, y), (x0, z1, y)),
            ((0, 0), (uv[0], 0), (uv[0], uv[1]), (0, uv[1])),
        )

    def box(self, x0, x1, z0, z1, y0, y1, uv=(1.0, 1.0)):
        p = [
            (x0, z0, y0), (x1, z0, y0), (x1, z1, y0), (x0, z1, y0),
            (x0, z0, y1), (x1, z0, y1), (x1, z1, y1), (x0, z1, y1),
        ]
        faces = [
            (0, 3, 2, 1), (4, 5, 6, 7),
            (0, 1, 5, 4), (1, 2, 6, 5),
            (2, 3, 7, 6), (3, 0, 4, 7),
        ]
        tex = [
            ((0, 0), (0, 1), (1, 1), (1, 0)),
            ((0, 0), (uv[0], 0), uv, (0, uv[1])),
            ((0, 0), (uv[0], 0), (uv[0], y1 - y0), (0, y1 - y0)),
            ((0, 0), (uv[1], 0), (uv[1], y1 - y0), (0, y1 - y0)),
            ((0, 0), (uv[0], 0), (uv[0], y1 - y0), (0, y1 - y0)),
            ((0, 0), (uv[1], 0), (uv[1], y1 - y0), (0, y1 - y0)),
        ]
        base = len(self.vertices)
        self.vertices.extend(p)
        for face, uvs in zip(faces, tex):
            self.faces.append(tuple(base + i for i in face))
            self.face_uvs.append(uvs)

    def intersection_table(self, cx, cz):
        offsets = [-10.0, -9.0, -6.0, 6.0, 9.0, 10.0]

        def approach_height(distance):
            distance = abs(distance)
            if distance <= 6.0:
                return 0.15
            if distance <= 9.0:
                return 0.10
            if distance <= 10.0:
                return 0.10 * (10.0 - distance)
            return 0.0

        def height(dx, dz):
            ax, az = abs(dx), abs(dz)
            hx, hz = approach_height(ax), approach_height(az)
            if ax <= 6.0 and az <= 6.0:
                return 0.15
            if ax > 6.0 and az <= 6.0:
                return hx
            if az > 6.0 and ax <= 6.0:
                return hz
            return min(hx, hz)

        for zi in range(len(offsets) - 1):
            for xi in range(len(offsets) - 1):
                x0, x1 = offsets[xi], offsets[xi + 1]
                z0, z1 = offsets[zi], offsets[zi + 1]
                points = (
                    (cx + x0, cz + z0, height(x0, z0)),
                    (cx + x1, cz + z0, height(x1, z0)),
                    (cx + x1, cz + z1, height(x1, z1)),
                    (cx + x0, cz + z1, height(x0, z1)),
                )
                self.quad(points, ((0, 0), (abs(x1 - x0) / 4, 0), (abs(x1 - x0) / 4, abs(z1 - z0) / 4), (0, abs(z1 - z0) / 4)))

    def object(self, collection):
        mesh = bpy.data.meshes.new(self.name + "_Mesh")
        # The FBX axis conversion used by the project mirrors X; pre-flip X and
        # reverse each face so Unity receives the intended west-side layout and upward normals.
        mirrored_vertices = [(-x, y, z) for x, y, z in self.vertices]
        mirrored_faces = [tuple(reversed(face)) for face in self.faces]
        mirrored_uvs = [tuple(reversed(face_uv)) for face_uv in self.face_uvs]
        mesh.from_pydata(mirrored_vertices, [], mirrored_faces)
        mesh.update()
        mesh.materials.append(self.material)
        uv_layer = mesh.uv_layers.new(name="UVMap")
        for polygon_index, polygon in enumerate(mesh.polygons):
            face_uvs = mirrored_uvs[polygon_index]
            for loop_index, uv in zip(polygon.loop_indices, face_uvs):
                uv_layer.data[loop_index].uv = uv
        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        return obj


road_mesh = MeshBuilder("CityStreet_Asphalt", asphalt)
walk_mesh = MeshBuilder("CityStreet_Sidewalks", concrete)
mark_mesh = MeshBuilder("CityStreet_Markings", markings)

# A parallel avenue west of the highway, joined to four cross streets.
avenue_z0, avenue_z1 = -205.0, 205.0
road_mesh.rect(AVENUE_X - 6.0, AVENUE_X + 6.0, avenue_z0, avenue_z1, 0.008, uv=(1.0, (avenue_z1 - avenue_z0) / 16.0))

# Sidewalks are flush enough for the existing background collision plane to support a car.
for side in (-1, 1):
    x_center = AVENUE_X + side * 7.5
    walk_mesh.box(x_center - 1.5, x_center + 1.5, avenue_z0, avenue_z1, 0.0, 0.10, uv=(1.0, (avenue_z1 - avenue_z0) / 12.0))
    curb_x = AVENUE_X + side * 6.0
    walk_mesh.box(curb_x - 0.10, curb_x + 0.10, avenue_z0, avenue_z1, 0.0, 0.15, uv=(1.0, (avenue_z1 - avenue_z0) / 12.0))

# Cross streets run from the parallel avenue into the highway, forming four usable T-junctions.
cross_x0, cross_x1 = AVENUE_X, 6.0
cross_length = cross_x1 - cross_x0
for cz in CROSS_STREETS_Z:
    road_mesh.rect(cross_x0, cross_x1, cz - 6.0, cz + 6.0, 0.008, uv=(cross_length / 16.0, 0.75))
    for side in (-1, 1):
        z_center = cz + side * 7.5
        # Stop at the highway's west curb; extending across it would overlap
        # the existing building frontage on the east side.
        walk_mesh.box(cross_x0 - 6.0, -6.0, z_center - 1.5, z_center + 1.5, 0.0, 0.10, uv=(cross_length / 12.0, 1.0))
        curb_z = cz + side * 6.0
        walk_mesh.box(cross_x0 - 6.0, -6.0, curb_z - 0.10, curb_z + 0.10, 0.0, 0.15, uv=(cross_length / 12.0, 1.0))
    # Raised speed-table intersections soften the curb crossing and mask the highway dash at the join.
    road_mesh.intersection_table(0.0, cz)
    road_mesh.intersection_table(AVENUE_X, cz)

# A short driveway leads from the avenue to the tower forecourt and ends at its solid base collider.
driveway_z = 180.0  # world Z 400 after the network root is placed at Z 220
driveway_x0, driveway_x1 = -41.5, -37.0
for i in range(8):
    xa = driveway_x0 + (driveway_x1 - driveway_x0) * i / 8.0
    xb = driveway_x0 + (driveway_x1 - driveway_x0) * (i + 1) / 8.0
    ya = 0.06 + 0.04 * (xa - driveway_x0) / (driveway_x1 - driveway_x0)
    yb = 0.06 + 0.04 * (xb - driveway_x0) / (driveway_x1 - driveway_x0)
    road_mesh.quad(
        ((xa, driveway_z - 4.5, ya), (xb, driveway_z - 4.5, yb), (xb, driveway_z + 4.5, yb), (xa, driveway_z + 4.5, ya)),
        ((0, 0), (0.28, 0), (0.28, 0.56), (0, 0.56)),
    )


def add_zebra_z(z_center, x_center, road_width=10.0, stripe_count=6, stripe_length=0.55):
    spacing = 0.9
    start = z_center - (stripe_count - 1) * spacing * 0.5
    for i in range(stripe_count):
        z = start + i * spacing
        mark_mesh.rect(x_center - road_width * 0.5, x_center + road_width * 0.5, z - stripe_length * 0.5, z + stripe_length * 0.5, 0.022, uv=(1.0, 1.0))


def add_zebra_x(x_center, z_center, road_width=10.0, stripe_count=6, stripe_length=0.55):
    spacing = 0.9
    start = x_center - (stripe_count - 1) * spacing * 0.5
    for i in range(stripe_count):
        x = start + i * spacing
        mark_mesh.rect(x - stripe_length * 0.5, x + stripe_length * 0.5, z_center - road_width * 0.5, z_center + road_width * 0.5, 0.022, uv=(1.0, 1.0))


# Edge lines, center dashes, stop bars and zebra crossings make the junctions readable while driving.
# Centerline dashes on the avenue are hidden by raised tables at each junction.
for z in range(int(avenue_z0) + 3, int(avenue_z1), 8):
    mark_mesh.rect(AVENUE_X - 0.05, AVENUE_X + 0.05, z - 1.3, z + 1.3, 0.025, uv=(1.0, 1.0))

for cz in CROSS_STREETS_Z:
    # Cross street broken centre line from the parallel avenue to the main carriageway.
    for x in range(int(cross_x0) + 3, int(cross_x1), 8):
        mark_mesh.rect(x - 1.3, x + 1.3, cz - 0.05, cz + 0.05, 0.025, uv=(1.0, 1.0))

    # Crosswalks on the highway approaches and both local-road approaches.
    add_zebra_z(cz - 12.0, 0.0, road_width=10.0)
    add_zebra_z(cz + 12.0, 0.0, road_width=10.0)
    add_zebra_x(-12.0, cz, road_width=10.0)
    add_zebra_x(AVENUE_X + 11.0, cz, road_width=10.0)
    add_zebra_z(cz - 12.0, AVENUE_X, road_width=10.0)
    add_zebra_z(cz + 12.0, AVENUE_X, road_width=10.0)

    # Stop bars are offset from the raised tables; the main highway remains open through the junction.
    mark_mesh.rect(-10.7, -10.25, cz - 5.0, cz + 5.0, 0.026, uv=(1.0, 1.0))
    mark_mesh.rect(AVENUE_X + 10.25, AVENUE_X + 10.7, cz - 5.0, cz + 5.0, 0.026, uv=(1.0, 1.0))
    mark_mesh.rect(AVENUE_X - 5.0, AVENUE_X + 5.0, cz - 10.7, cz - 10.25, 0.026, uv=(1.0, 1.0))
    mark_mesh.rect(AVENUE_X - 5.0, AVENUE_X + 5.0, cz + 10.25, cz + 10.7, 0.026, uv=(1.0, 1.0))

# Edge lines on the local avenue and cross streets.
for x in (AVENUE_X - 5.55, AVENUE_X + 5.55):
    mark_mesh.rect(x - 0.05, x + 0.05, avenue_z0, avenue_z1, 0.024, uv=(1.0, 2.0))
for cz in CROSS_STREETS_Z:
    for z in (cz - 5.55, cz + 5.55):
        mark_mesh.rect(cross_x0, cross_x1, z - 0.05, z + 0.05, 0.024, uv=(2.0, 1.0))

road_mesh.object(roads_collection)
walk_mesh.object(roads_collection)
mark_mesh.object(roads_collection)

# A subdued orthographic preview of the accessible road loop, saved with the editable source.
world = bpy.data.worlds.new("City Road Preview")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.20, 0.24, 0.28, 1.0)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.45


def aim_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


bpy.ops.object.camera_add(location=(68.0, -265.0, 300.0))
camera = bpy.context.object
camera.name = "Road_Network_Preview_Camera"
camera.data.type = "ORTHO"
camera.data.ortho_scale = 480.0
aim_at(camera, (-14.0, 0.0, 0.0))
presentation.objects.link(camera)
scene.camera = camera

for name, location, energy, color, size in [
    ("Preview_Key", (120.0, -100.0, 230.0), 110000.0, (1.0, 0.83, 0.67), 140.0),
    ("Preview_Fill", (-130.0, 70.0, 180.0), 80000.0, (0.55, 0.72, 1.0), 160.0),
]:
    bpy.ops.object.light_add(type="AREA", location=location)
    light = bpy.context.object
    light.name = name
    light.data.energy = energy
    light.data.color = color
    light.data.shape = "DISK"
    light.data.size = size
    aim_at(light, (-14.0, 0.0, 0.0))
    presentation.objects.link(light)

scene.render.filepath = PREVIEW_PATH
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

# Export only the three optimized material-group meshes; Unity adds the colliders and prefab.
bpy.ops.object.select_all(action="DESELECT")
for obj in roads_collection.objects:
    obj.select_set(True)
bpy.context.view_layer.objects.active = bpy.data.objects.get("CityStreet_Asphalt")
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
print("Exported street network:", FBX_PATH)
print("Rendered preview:", PREVIEW_PATH)

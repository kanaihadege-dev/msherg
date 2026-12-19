"""Create a detailed, modular urban mixed-use building and export it for Unity.

Units are metres. The source scene is saved separately from Unity's scenes.
"""

import os
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector


PROJECT = r"C:\Users\zein\Saved Games\drive"
UNITY_DIR = os.path.join(PROJECT, "Assets", "Game", "City")
TEXTURE_DIR = os.path.join(UNITY_DIR, "Textures", "Building01")
BUILDING_DIR = os.path.join(UNITY_DIR, "Buildings")
SOURCE_DIR = os.path.join(PROJECT, "BlenderSource")
SOURCE_BLEND = os.path.join(SOURCE_DIR, "UrbanBuilding01.blend")
SOURCE_PREVIEW = os.path.join(SOURCE_DIR, "UrbanBuilding01_Preview.png")
EXPORT_FBX = os.path.join(BUILDING_DIR, "UrbanBuilding01.fbx")

os.makedirs(TEXTURE_DIR, exist_ok=True)
os.makedirs(BUILDING_DIR, exist_ok=True)
os.makedirs(SOURCE_DIR, exist_ok=True)


def _smooth_noise(seed, size, scale):
    rng = np.random.default_rng(seed)
    small_size = max(2, size // scale)
    small = rng.normal(0.0, 1.0, (small_size, small_size)).astype(np.float32)
    expanded = np.repeat(np.repeat(small, scale, axis=0), scale, axis=1)[:size, :size]
    for _ in range(3):
        expanded = (
            expanded
            + np.roll(expanded, 1, axis=0)
            + np.roll(expanded, -1, axis=0)
            + np.roll(expanded, 1, axis=1)
            + np.roll(expanded, -1, axis=1)
        ) / 5.0
    expanded -= expanded.mean()
    expanded /= max(float(expanded.std()), 1e-5)
    return expanded


def _normal_from_height(height, strength=2.0):
    gx, gy = np.gradient(height.astype(np.float32))
    nx = -gx * strength
    ny = -gy * strength
    nz = np.ones_like(nx)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack((nx * inv, ny * inv, nz * inv), axis=-1) * 0.5 + 0.5
    return np.clip(rgb, 0.0, 1.0)


def _save_image(name, rgb, path, non_color=False):
    rgba = np.ones((rgb.shape[0], rgb.shape[1], 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(rgb, 0.0, 1.0)
    image = bpy.data.images.new(name, width=rgb.shape[1], height=rgb.shape[0], alpha=True, float_buffer=False)
    image.colorspace_settings.name = "Non-Color" if non_color else "sRGB"
    image.pixels.foreach_set(np.ascontiguousarray(rgba).ravel())
    image.update()
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    image.pack()
    return image


def _texture_set(key, base, pattern="plaster", size=512, seed=1):
    yy, xx = np.indices((size, size), dtype=np.float32)
    low = _smooth_noise(seed, size, 32)
    mid = _smooth_noise(seed + 17, size, 8)
    fine = _smooth_noise(seed + 31, size, 2)
    noise = 0.52 * low + 0.32 * mid + 0.16 * fine
    height = 0.5 + 0.07 * low + 0.025 * mid + 0.008 * fine

    base_array = np.array(base, dtype=np.float32)[None, None, :]
    if pattern == "brick":
        brick_w = size // 6
        brick_h = size // 12
        row = (yy.astype(np.int32) // brick_h)
        shifted_x = xx.astype(np.int32) + (row % 2) * (brick_w // 2)
        local_x = shifted_x % brick_w
        local_y = yy.astype(np.int32) % brick_h
        mortar = (local_x < max(3, size // 160)) | (local_y < max(3, size // 160))
        cols = (shifted_x // brick_w).astype(np.int32)
        rows = row.astype(np.int32)
        rng = np.random.default_rng(seed + 101)
        variations = rng.uniform(0.82, 1.12, (int(rows.max()) + 1, int(cols.max()) + 1)).astype(np.float32)
        brick_tone = variations[rows, cols]
        top_lip = np.clip(local_y / max(1.0, brick_h * 0.16), 0.5, 1.0)
        bottom_lip = np.clip((brick_h - local_y) / max(1.0, brick_h * 0.2), 0.72, 1.0)
        shade = brick_tone * top_lip * bottom_lip * (1.0 + noise * 0.035)
        brick_rgb = base_array * shade[:, :, None]
        mortar_rgb = np.array([0.34, 0.31, 0.28], dtype=np.float32)[None, None, :] * (1.0 + noise[:, :, None] * 0.04)
        rgb = np.where(mortar[:, :, None], mortar_rgb, brick_rgb)
        height = np.where(mortar, 0.43 + noise * 0.012, 0.59 + shade * 0.04)
    elif pattern == "metal":
        horizontal = _smooth_noise(seed + 43, size, 64)
        scratch = np.sin(yy * 0.42 + noise * 2.2) * 0.02
        shade = 1.0 + noise * 0.045 + horizontal * 0.035 + scratch
        rgb = base_array * shade[:, :, None]
        height = 0.5 + horizontal * 0.024 + fine * 0.004
    elif pattern == "wood":
        grain = np.sin(yy * 0.15 + low * 6.0) * 0.035 + np.sin(yy * 0.43 + mid * 2.0) * 0.012
        shade = 1.0 + grain + noise * 0.025
        rgb = base_array * shade[:, :, None]
        height = 0.5 + grain * 0.45 + fine * 0.006
    elif pattern == "glass":
        vertical = np.clip(1.10 - (yy / max(1, size - 1)) * 0.16, 0.84, 1.10)
        reflection = np.exp(-((xx - size * 0.24) / (size * 0.11)) ** 2) * 0.12
        shade = vertical + reflection + noise * 0.008
        rgb = base_array * shade[:, :, None]
        height = 0.5 + noise * 0.001
    else:
        vertical_stain = np.exp(-((xx - size * 0.63) / (size * 0.045)) ** 2) * (yy / max(1, size - 1)) * 0.065
        stain2 = np.exp(-((xx - size * 0.2) / (size * 0.07)) ** 2) * (yy / max(1, size - 1)) * 0.035
        shade = 1.0 + noise * 0.035 - vertical_stain - stain2
        rgb = base_array * shade[:, :, None]
        height = 0.5 + low * 0.018 + mid * 0.009 + fine * 0.003

    rough_base = {"brick": 0.88, "metal": 0.42, "wood": 0.68, "glass": 0.2}.get(pattern, 0.82)
    rough = np.clip(rough_base + noise * 0.045, 0.08, 0.98)
    rough_rgb = np.repeat(rough[:, :, None], 3, axis=2)
    normal_rgb = _normal_from_height(height, strength=2.1 if pattern in ("brick", "metal") else 1.2)

    paths = {
        "base": os.path.join(TEXTURE_DIR, key + "_BaseColor.png"),
        "rough": os.path.join(TEXTURE_DIR, key + "_Roughness.png"),
        "normal": os.path.join(TEXTURE_DIR, key + "_Normal.png"),
    }
    images = {
        "base": _save_image(key + "_BaseColor", rgb, paths["base"], False),
        "rough": _save_image(key + "_Roughness", rough_rgb, paths["rough"], True),
        "normal": _save_image(key + "_Normal", normal_rgb, paths["normal"], True),
    }
    return paths, images


def _make_material(name, base, pattern, seed, metallic=0.0, normal_strength=0.3):
    paths, images = _texture_set(name, base, pattern, size=512, seed=seed)
    material = bpy.data.materials.new(name)
    material.diffuse_color = (base[0], base[1], base[2], 1.0)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (620, 40)
    principled = nodes.new("ShaderNodeBsdfPrincipled")
    principled.location = (350, 40)
    principled.inputs["Metallic"].default_value = metallic
    principled.inputs["Roughness"].default_value = 0.8
    links.new(principled.outputs["BSDF"], output.inputs["Surface"])

    base_tex = nodes.new("ShaderNodeTexImage")
    base_tex.location = (-500, 160)
    base_tex.image = images["base"]
    base_tex.extension = "REPEAT"
    links.new(base_tex.outputs["Color"], principled.inputs["Base Color"])

    rough_tex = nodes.new("ShaderNodeTexImage")
    rough_tex.location = (-500, -80)
    rough_tex.image = images["rough"]
    rough_tex.extension = "REPEAT"
    links.new(rough_tex.outputs["Color"], principled.inputs["Roughness"])

    normal_tex = nodes.new("ShaderNodeTexImage")
    normal_tex.location = (-500, -330)
    normal_tex.image = images["normal"]
    normal_tex.extension = "REPEAT"
    normal_node = nodes.new("ShaderNodeNormalMap")
    normal_node.location = (-100, -260)
    normal_node.inputs["Strength"].default_value = normal_strength
    links.new(normal_tex.outputs["Color"], normal_node.inputs["Color"])
    links.new(normal_node.outputs["Normal"], principled.inputs["Normal"])
    material["base_color_texture"] = paths["base"]
    material["roughness_texture"] = paths["rough"]
    material["normal_texture"] = paths["normal"]
    return material


def _uv_for_face(face, mesh, tile_size):
    normal = face.normal
    if abs(normal.z) >= abs(normal.x) and abs(normal.z) >= abs(normal.y):
        axes = (0, 1)
    elif abs(normal.x) >= abs(normal.y):
        axes = (1, 2)
    else:
        axes = (0, 2)
    layer = mesh.uv_layers.active
    for loop_index in face.loop_indices:
        vertex_index = mesh.loops[loop_index].vertex_index
        co = mesh.vertices[vertex_index].co
        layer.data[loop_index].uv = (co[axes[0]] / tile_size, co[axes[1]] / tile_size)


def _add_box(name, center, dims, material, bevel=0.025, tile=2.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vert in bm.verts:
        vert.co.x *= dims[0]
        vert.co.y *= dims[1]
        vert.co.z *= dims[2]
    bm.normal_update()
    smallest = min(dims)
    edge_bevel = min(bevel, smallest * 0.22)
    if edge_bevel > 0.001:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=edge_bevel, segments=2, profile=0.5)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    mesh = bpy.data.meshes.new(name + "Mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    mesh.update(calc_edges=True)
    mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        _uv_for_face(face, mesh, tile)
        face.material_index = 0
    obj = bpy.data.objects.new(name, mesh)
    BUILDING_COLLECTION.objects.link(obj)
    obj.location = center
    obj.parent = ROOT
    PARTS.setdefault(material.name, []).append(obj)
    return obj


def _add_window(center_x, z, width, height, front_y=-6.12, balcony=False):
    pane_t = 0.075
    y_glass = front_y
    y_frame = front_y - 0.09
    _add_box("Window_Dark_Reveal", (center_x, front_y + 0.055, z), (width, 0.04, height), MAT_DARK_REVEAL, 0.008, 1.0)
    _add_box("Window_Glass", (center_x, y_glass, z), (width - 0.16, pane_t, height - 0.16), MAT_GLASS, 0.01, 1.8)
    _add_box("Window_Frame_Left", (center_x - width * 0.5 + 0.045, y_frame, z), (0.09, 0.11, height), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Window_Frame_Right", (center_x + width * 0.5 - 0.045, y_frame, z), (0.09, 0.11, height), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Window_Frame_Top", (center_x, y_frame, z + height * 0.5 - 0.045), (width, 0.11, 0.09), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Window_Frame_Bottom", (center_x, y_frame, z - height * 0.5 + 0.045), (width, 0.11, 0.09), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Window_Mullion_Vertical", (center_x, y_frame - 0.018, z), (0.055, 0.12, height - 0.13), MAT_ALUMINUM, 0.008, 1.0)
    _add_box("Window_Mullion_Horizontal", (center_x, y_frame - 0.018, z), (width - 0.12, 0.12, 0.045), MAT_ALUMINUM, 0.008, 1.0)
    _add_box("Window_Sill", (center_x, front_y - 0.13, z - height * 0.5 - 0.07), (width + 0.22, 0.28, 0.12), MAT_STONE, 0.025, 1.5)
    if balcony:
        _make_balcony(center_x, z - height * 0.5 - 0.15, width + 0.62)


def _make_balcony(center_x, slab_z, width):
    y_front = -7.15
    _add_box("Balcony_Slab", (center_x, -6.7, slab_z), (width, 1.35, 0.18), MAT_STONE, 0.025, 1.7)
    rail_bottom = slab_z + 0.12
    rail_top = rail_bottom + 0.98
    _add_box("Balcony_Rail_Top", (center_x, y_front, rail_top), (width, 0.065, 0.075), MAT_ALUMINUM, 0.02, 1.0)
    _add_box("Balcony_Rail_Bottom", (center_x, y_front, rail_bottom + 0.08), (width, 0.065, 0.07), MAT_ALUMINUM, 0.018, 1.0)
    post_count = max(5, int(width / 0.28))
    for idx in range(post_count + 1):
        x = center_x - width * 0.5 + width * idx / post_count
        _add_box("Balcony_Baluster", (x, y_front, (rail_bottom + rail_top) * 0.5), (0.035, 0.055, rail_top - rail_bottom), MAT_ALUMINUM, 0.009, 1.0)
    for side_y in (-6.42,):
        for sign in (-1, 1):
            x = center_x + sign * width * 0.5
            _add_box("Balcony_Side_Rail", (x, side_y, rail_top), (0.06, 0.73, 0.075), MAT_ALUMINUM, 0.018, 1.0)
            for idx in range(3):
                y = side_y - 0.35 + idx * 0.35
                _add_box("Balcony_Side_Baluster", (x, y, (rail_bottom + rail_top) * 0.5), (0.05, 0.04, rail_top - rail_bottom), MAT_ALUMINUM, 0.008, 1.0)


def _add_side_window(y, z, width=1.8, height=1.55):
    x_glass = 9.08
    x_frame = 9.17
    _add_box("Side_Window_Reveal", (9.025, y, z), (0.04, width, height), MAT_DARK_REVEAL, 0.006, 1.0)
    _add_box("Side_Window_Glass", (x_glass, y, z), (0.07, width - 0.16, height - 0.16), MAT_GLASS, 0.008, 1.8)
    _add_box("Side_Window_Frame_A", (x_frame, y - width * 0.5 + 0.045, z), (0.12, 0.09, height), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Side_Window_Frame_B", (x_frame, y + width * 0.5 - 0.045, z), (0.12, 0.09, height), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Side_Window_Frame_Top", (x_frame, y, z + height * 0.5 - 0.045), (0.12, width, 0.09), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Side_Window_Frame_Bottom", (x_frame, y, z - height * 0.5 + 0.045), (0.12, width, 0.09), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Side_Window_Mullion", (x_frame, y, z), (0.13, 0.05, height - 0.12), MAT_ALUMINUM, 0.008, 1.0)


def _combine_by_material():
    global PARTS
    merged = []
    for material_name, objects in list(PARTS.items()):
        if not objects:
            continue
        material = objects[0].data.materials[0]
        vertices = []
        faces = []
        face_uvs = []
        for obj in objects:
            mesh = obj.data
            uv_layer = mesh.uv_layers.active
            offset = len(vertices)
            vertices.extend([tuple(obj.matrix_world @ v.co) for v in mesh.vertices])
            for poly in mesh.polygons:
                faces.append([offset + int(v) for v in poly.vertices])
                face_uvs.append([tuple(uv_layer.data[li].uv) for li in poly.loop_indices])
        combined_mesh = bpy.data.meshes.new("Combined_" + material_name)
        combined_mesh.from_pydata(vertices, [], faces)
        combined_mesh.materials.append(material)
        combined_mesh.uv_layers.new(name="UVMap")
        for poly, uv_values in zip(combined_mesh.polygons, face_uvs):
            for loop_index, uv in zip(poly.loop_indices, uv_values):
                combined_mesh.uv_layers.active.data[loop_index].uv = uv
            poly.material_index = 0
        combined_mesh.validate(clean_customdata=False)
        combined_mesh.update(calc_edges=True)
        combined_obj = bpy.data.objects.new("M_" + material_name, combined_mesh)
        BUILDING_COLLECTION.objects.link(combined_obj)
        combined_obj.parent = ROOT
        for old_obj in objects:
            bpy.data.objects.remove(old_obj, do_unlink=True)
        merged.append(combined_obj)
    PARTS = {}
    return merged


def _look_at(obj, point):
    direction = Vector(point) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


# Replace only Blender's default unsaved startup objects.
for existing in list(bpy.context.scene.objects):
    bpy.data.objects.remove(existing, do_unlink=True)
for collection in list(bpy.data.collections):
    if collection.name == "UrbanBuilding01" or collection.name == "Presentation":
        bpy.data.collections.remove(collection)
for material in list(bpy.data.materials):
    if material.name.startswith("MAT_") or material.name == "Presentation_Ground":
        bpy.data.materials.remove(material)
for image in list(bpy.data.images):
    if image.name.startswith("MAT_") or image.name == "SaveProbe":
        bpy.data.images.remove(image)

BUILDING_COLLECTION = bpy.data.collections.new("UrbanBuilding01")
bpy.context.scene.collection.children.link(BUILDING_COLLECTION)
PRESENTATION_COLLECTION = bpy.data.collections.new("Presentation")
bpy.context.scene.collection.children.link(PRESENTATION_COLLECTION)
ROOT = bpy.data.objects.new("UrbanBuilding01_Root", None)
ROOT.empty_display_type = "CUBE"
ROOT.empty_display_size = 0.35
BUILDING_COLLECTION.objects.link(ROOT)
PARTS = {}

MAT_PLASTER = _make_material("MAT_Warm_Concrete", (0.61, 0.57, 0.50), "plaster", 10, 0.0, 0.22)
MAT_BRICK = _make_material("MAT_Weathered_Brick", (0.43, 0.22, 0.16), "brick", 20, 0.0, 0.42)
MAT_ALUMINUM = _make_material("MAT_Dark_Aluminum", (0.115, 0.14, 0.15), "metal", 30, 0.72, 0.28)
MAT_GLASS = _make_material("MAT_Tinted_Glass", (0.095, 0.16, 0.20), "glass", 40, 0.22, 0.06)
MAT_STONE = _make_material("MAT_Cut_Stone", (0.43, 0.42, 0.38), "plaster", 50, 0.0, 0.2)
MAT_REVEAL = _make_material("MAT_Window_Reveal", (0.09, 0.105, 0.11), "metal", 60, 0.28, 0.18)
MAT_DARK_REVEAL = MAT_REVEAL
MAT_WOOD = _make_material("MAT_Entry_Wood", (0.30, 0.20, 0.12), "wood", 70, 0.0, 0.18)
MAT_SIGN = _make_material("MAT_Sign_Deep_Green", (0.075, 0.16, 0.13), "metal", 80, 0.35, 0.12)
MAT_FOLIAGE = _make_material("MAT_Leaf_Green", (0.12, 0.20, 0.075), "plaster", 90, 0.0, 0.08)
MAT_LIGHT = bpy.data.materials.new("MAT_Warm_Sconce")
MAT_LIGHT.diffuse_color = (1.0, 0.69, 0.34, 1.0)
MAT_LIGHT.use_nodes = True
light_bsdf = MAT_LIGHT.node_tree.nodes.get("Principled BSDF")
light_bsdf.inputs["Base Color"].default_value = (1.0, 0.58, 0.25, 1.0)
light_bsdf.inputs["Emission Color"].default_value = (1.0, 0.47, 0.18, 1.0)
light_bsdf.inputs["Emission Strength"].default_value = 1.1
light_bsdf.inputs["Roughness"].default_value = 0.35

# 18 m by 12 m mixed-use low-rise, built in realistic metre scale.
_add_box("Building_Foundation", (0, 0, 0.20), (18.35, 12.35, 0.40), MAT_STONE, 0.05, 2.0)
_add_box("Building_Main_Mass", (0, 0, 5.15), (18.0, 12.0, 10.30), MAT_PLASTER, 0.035, 2.2)
_add_box("Front_Stone_Plint", (0, -6.12, 0.42), (18.12, 0.30, 0.56), MAT_STONE, 0.025, 1.5)

# Brick corner bays and exposed vertical facade joints.
for x in (-8.20, 8.20):
    _add_box("Front_Brick_Bay", (x, -6.11, 6.95), (1.45, 0.23, 6.30), MAT_BRICK, 0.025, 1.35)
for z in (3.68, 6.90, 10.18):
    _add_box("Front_Floor_Band", (0, -6.15, z), (18.20, 0.28, 0.22), MAT_STONE, 0.022, 1.5)
    _add_box("Right_Floor_Band", (9.08, 0, z), (0.24, 12.10, 0.22), MAT_STONE, 0.02, 1.5)

# Ground floor storefront glazing, aluminum framing, service entrance and canopy.
storefront_centres = (-5.35, -1.80, 1.80, 5.35)
for sx in storefront_centres:
    width, height, zc = 3.05, 2.45, 1.82
    _add_box("Storefront_Reveal", (sx, -6.08, zc), (width - 0.08, 0.05, height), MAT_REVEAL, 0.008, 1.2)
    _add_box("Storefront_Glass", (sx, -6.15, zc), (width - 0.16, 0.075, height - 0.14), MAT_GLASS, 0.01, 2.0)
    _add_box("Storefront_Frame_Left", (sx - width * 0.5 + 0.05, -6.23, zc), (0.10, 0.12, height), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Storefront_Frame_Right", (sx + width * 0.5 - 0.05, -6.23, zc), (0.10, 0.12, height), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Storefront_Frame_Top", (sx, -6.23, zc + height * 0.5 - 0.05), (width, 0.12, 0.10), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Storefront_Frame_Bottom", (sx, -6.23, zc - height * 0.5 + 0.05), (width, 0.12, 0.10), MAT_ALUMINUM, 0.012, 1.0)
    _add_box("Storefront_Mullion", (sx, -6.245, zc), (0.06, 0.13, height - 0.10), MAT_ALUMINUM, 0.008, 1.0)

_add_box("Entry_Door_Leaf", (7.55, -6.16, 1.56), (1.25, 0.10, 2.75), MAT_WOOD, 0.025, 1.2)
_add_box("Entry_Door_Glass", (7.55, -6.225, 1.88), (0.77, 0.035, 1.86), MAT_GLASS, 0.008, 1.0)
_add_box("Entry_Door_Handle", (7.97, -6.30, 1.48), (0.035, 0.04, 0.42), MAT_ALUMINUM, 0.008, 1.0)
_add_box("Shop_Sign_Board", (0, -6.30, 3.18), (12.55, 0.30, 0.66), MAT_SIGN, 0.035, 1.8)
_add_box("Shop_Sign_Inset", (0, -6.475, 3.18), (11.80, 0.035, 0.40), MAT_ALUMINUM, 0.015, 2.0)
_add_box("Store_Canopy", (0, -6.62, 3.54), (13.10, 1.02, 0.18), MAT_ALUMINUM, 0.035, 1.5)
for x in (-5.8, -2.9, 0, 2.9, 5.8):
    _add_box("Canopy_Bracket", (x, -6.39, 3.32), (0.10, 0.30, 0.42), MAT_ALUMINUM, 0.018, 1.0)

# Wall lights and small shop details.
for x in (-5.0, -2.5, 2.5, 5.0):
    _add_box("Sconce_Back", (x, -6.33, 3.82), (0.18, 0.16, 0.34), MAT_ALUMINUM, 0.028, 1.0)
    _add_box("Sconce_Lens", (x, -6.425, 3.81), (0.13, 0.035, 0.20), MAT_LIGHT, 0.02, 1.0)
    _add_box("Sign_Pier", (x, -6.22, 3.19), (0.10, 0.12, 0.70), MAT_STONE, 0.012, 1.0)

# Two upper residential floors: deep-set window panels, cut-stone sills and balconies.
window_centres = (-7.0, -3.5, 0.0, 3.5, 7.0)
for level, zc in enumerate((5.05, 8.28)):
    for idx, x in enumerate(window_centres):
        _add_window(x, zc, 2.15, 1.78, front_y=-6.12, balcony=(level == 0 and idx in (1, 3)))

# Side elevation windows and brick corner return.
_add_box("Right_Brick_Return", (9.08, 0, 6.93), (0.23, 1.50, 6.36), MAT_BRICK, 0.025, 1.35)
for zc in (5.05, 8.28):
    for y in (-3.7, 0.0, 3.7):
        _add_side_window(y, zc, width=1.95, height=1.62)

# A modest side entry, utility cabinet and rainwater downpipe.
_add_box("Side_Service_Door", (9.08, -5.10, 1.45), (0.10, 1.15, 2.65), MAT_WOOD, 0.025, 1.1)
_add_box("Side_Utility_Cabinet", (9.20, -3.20, 1.45), (0.24, 0.75, 1.15), MAT_ALUMINUM, 0.03, 1.0)
_add_box("Front_Downpipe", (-8.82, -6.33, 5.05), (0.13, 0.12, 9.90), MAT_ALUMINUM, 0.018, 1.0)
_add_box("Downpipe_Offset_A", (-8.82, -6.25, 9.88), (0.13, 0.24, 0.16), MAT_ALUMINUM, 0.014, 1.0)
_add_box("Downpipe_Offset_B", (-8.82, -6.25, 0.25), (0.13, 0.24, 0.16), MAT_ALUMINUM, 0.014, 1.0)

# Roof parapet, access housing, ducts and mechanical equipment.
_add_box("Roof_Parapet_Front", (0, -5.98, 10.55), (18.30, 0.36, 0.88), MAT_PLASTER, 0.035, 2.2)
_add_box("Roof_Parapet_Back", (0, 5.98, 10.55), (18.30, 0.36, 0.88), MAT_PLASTER, 0.035, 2.2)
_add_box("Roof_Parapet_Left", (-8.98, 0, 10.55), (0.36, 11.80, 0.88), MAT_PLASTER, 0.035, 2.2)
_add_box("Roof_Parapet_Right", (8.98, 0, 10.55), (0.36, 11.80, 0.88), MAT_PLASTER, 0.035, 2.2)
_add_box("Roof_Access_House", (5.6, 2.6, 11.40), (3.2, 3.0, 1.65), MAT_STONE, 0.035, 1.8)
_add_box("Roof_Access_Door", (5.6, 1.05, 11.45), (0.95, 0.06, 1.45), MAT_ALUMINUM, 0.02, 1.0)
for x, y in ((-5.0, 1.6), (-1.0, 1.4), (3.1, -0.2)):
    _add_box("Roof_HVAC_Case", (x, y, 10.98), (1.75, 1.25, 0.92), MAT_ALUMINUM, 0.055, 1.5)
    _add_box("Roof_HVAC_Top", (x, y, 11.47), (1.83, 1.33, 0.10), MAT_STONE, 0.025, 1.5)
    for vent in range(5):
        _add_box("Roof_HVAC_Grille", (x - 0.55 + vent * 0.275, y - 0.64, 10.99), (0.045, 0.035, 0.58), MAT_REVEAL, 0.008, 1.0)
_add_box("Roof_Vent_Stack", (-7.0, -3.6, 11.05), (0.72, 0.72, 1.05), MAT_ALUMINUM, 0.045, 1.2)
_add_box("Roof_Vent_Cap", (-7.0, -3.6, 11.62), (0.92, 0.92, 0.12), MAT_STONE, 0.025, 1.2)

# Raised front step and two subtle planters add scale at pedestrian level.
_add_box("Entry_Threshold", (7.55, -6.55, 0.18), (1.75, 0.88, 0.18), MAT_STONE, 0.025, 1.2)
for x in (-7.0, 6.1):
    _add_box("Planter_Stone", (x, -6.72, 0.42), (1.55, 0.74, 0.70), MAT_STONE, 0.06, 1.3)
    _add_box("Planter_Soil", (x, -6.72, 0.80), (1.32, 0.50, 0.06), MAT_REVEAL, 0.018, 1.0)
    for idx in range(3):
        _add_box("Planter_Shrub", (x - 0.38 + idx * 0.38, -6.72, 1.03), (0.28, 0.30, 0.52 + (idx % 2) * 0.15), MAT_FOLIAGE, 0.06, 1.0)

# Merge each material into a single mesh object for clean Unity draw calls.
bpy.context.view_layer.update()
PARTS_COUNT_BEFORE_MERGE = sum(len(items) for items in PARTS.values())
BUILDING_MESHES = _combine_by_material()
for mesh_obj in BUILDING_MESHES:
    mesh_obj.parent = ROOT
    mesh_obj.location = (0.0, 0.0, 0.0)
    mesh_obj.rotation_euler = (0.0, 0.0, 0.0)
    mesh_obj.scale = (1.0, 1.0, 1.0)

# Presentation-only ground plane, camera and lighting stay out of the FBX export.
ground_mat = bpy.data.materials.new("Presentation_Ground")
ground_mat.diffuse_color = (0.16, 0.18, 0.19, 1.0)
ground_mat.use_nodes = True
ground_bsdf = ground_mat.node_tree.nodes.get("Principled BSDF")
ground_bsdf.inputs["Base Color"].default_value = (0.16, 0.18, 0.19, 1.0)
ground_bsdf.inputs["Roughness"].default_value = 0.93
ground_mesh = bpy.data.meshes.new("Presentation_Ground_Mesh")
ground_mesh.from_pydata([(-100, -100, -0.045), (100, -100, -0.045), (100, 100, -0.045), (-100, 100, -0.045)], [], [(0, 1, 2, 3)])
ground_mesh.materials.append(ground_mat)
ground_mesh.uv_layers.new(name="UVMap")
ground_obj = bpy.data.objects.new("Presentation_Ground_Not_Exported", ground_mesh)
PRESENTATION_COLLECTION.objects.link(ground_obj)

camera_data = bpy.data.cameras.new("Building_Preview_Camera")
camera = bpy.data.objects.new("Building_Preview_Camera", camera_data)
PRESENTATION_COLLECTION.objects.link(camera)
camera.location = (25.0, -32.0, 19.0)
camera.data.lens = 52
_look_at(camera, (0.0, -0.4, 5.3))
bpy.context.scene.camera = camera

def _area_light(name, location, power, color, size):
    light_data = bpy.data.lights.new(name, type="AREA")
    light_data.energy = power
    light_data.color = color
    light_data.shape = "DISK"
    light_data.size = size
    light_obj = bpy.data.objects.new(name, light_data)
    PRESENTATION_COLLECTION.objects.link(light_obj)
    light_obj.location = location
    _look_at(light_obj, (0.0, 0.0, 4.0))
    return light_obj

_area_light("Key_Softbox", (-15.0, -22.0, 24.0), 14000, (1.0, 0.82, 0.68), 11.0)
_area_light("Cool_Fill", (18.0, -2.0, 15.0), 11000, (0.72, 0.82, 1.0), 9.0)
_area_light("Roof_Rim", (2.0, 12.0, 20.0), 9000, (1.0, 0.88, 0.72), 8.0)
sun_data = bpy.data.lights.new("Daylight_Sun", type="SUN")
sun_data.energy = 2.0
sun_data.color = (1.0, 0.91, 0.80)
sun_data.angle = math.radians(8.0)
sun_obj = bpy.data.objects.new("Daylight_Sun", sun_data)
PRESENTATION_COLLECTION.objects.link(sun_obj)
sun_obj.location = (-20.0, -28.0, 32.0)
_look_at(sun_obj, (0.0, 0.0, 3.0))

world = bpy.data.worlds.new("Building_Preview_World") if not bpy.data.worlds else bpy.data.worlds[0]
bpy.context.scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.21, 0.25, 0.29, 1.0)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.70

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1440
scene.render.resolution_y = 1080
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.resolution_percentage = 75
scene.render.filepath = SOURCE_PREVIEW
scene.render.image_settings.color_mode = "RGBA"
scene.render.film_transparent = False
scene.render.engine = "BLENDER_EEVEE"
scene.render.image_settings.compression = 18
scene.render.resolution_percentage = 75
scene.render.filepath = SOURCE_PREVIEW
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.image_settings.color_depth = "8"
scene.render.resolution_percentage = 75
scene.camera.data.dof.use_dof = False

# Export only the asset root and its merged mesh children.
for obj in bpy.context.scene.objects:
    obj.select_set(False)
ROOT.select_set(True)
for mesh_obj in BUILDING_MESHES:
    mesh_obj.select_set(True)
bpy.context.view_layer.objects.active = ROOT
export_result = "not attempted"
try:
    bpy.ops.export_scene.fbx(
        filepath=EXPORT_FBX,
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
        path_mode="COPY",
        embed_textures=False,
        batch_mode="OFF",
    )
    export_result = "ok"
except Exception as exc:
    export_result = "failed: " + repr(exc)

for obj in bpy.context.scene.objects:
    obj.select_set(False)
ROOT.select_set(True)
bpy.context.view_layer.objects.active = ROOT
bpy.context.scene.render.filepath = SOURCE_PREVIEW
save_result = bpy.ops.wm.save_as_mainfile(filepath=SOURCE_BLEND)

render_result = "not attempted"
try:
    bpy.ops.render.render(write_still=True)
    render_result = "ok"
except Exception as exc:
    render_result = "failed: " + repr(exc)

result = {
    "source_blend": SOURCE_BLEND,
    "fbx": EXPORT_FBX,
    "preview": SOURCE_PREVIEW,
    "export": export_result,
    "render": render_result,
    "mesh_objects": [obj.name for obj in BUILDING_MESHES],
    "parts_before_merge": PARTS_COUNT_BEFORE_MERGE,
    "textures": sorted(os.listdir(TEXTURE_DIR)),
    "saved": save_result == {"FINISHED"},
}

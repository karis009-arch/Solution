"""
Blender 5.3 headless script to build, rig, animate, and export all three
SECTOR-07 horror entities (.blend source files + .glb game assets).

Run via:
  "D:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python tools/build_entities_blender.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler, noise

PROJECT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MODELS_DIR = os.path.join(PROJECT_DIR, "assets", "models")
BLEND_DIR = os.path.join(MODELS_DIR, "blender")
os.makedirs(MODELS_DIR, exist_ok=True)
os.makedirs(BLEND_DIR, exist_ok=True)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_horror_skin_mat(
    name: str,
    base_rgb: tuple,
    roughness: float = 0.56,
    vein_rgb: tuple = None,
    rib_detail: bool = False,
) -> bpy.types.Material:
    """
    Builds a rich procedural 3D horror skin shader (Voronoi muscle fibers, Noise skin
    wrinkles, optional ribcage striations, and wet blood roughness contrast) ready for
    Cycles PBR baking to Albedo + Roughness + Normal maps.
    """
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.08

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")

    # Fine skin grain & sinew noise
    noise_macro = nt.nodes.new("ShaderNodeTexNoise")
    noise_macro.inputs["Scale"].default_value = 6.5
    noise_macro.inputs["Detail"].default_value = 10.0
    noise_macro.inputs["Roughness"].default_value = 0.68

    voronoi = nt.nodes.new("ShaderNodeTexVoronoi")
    voronoi.feature = "DISTANCE_TO_EDGE"
    voronoi.inputs["Scale"].default_value = 22.0

    noise_fine = nt.nodes.new("ShaderNodeTexNoise")
    noise_fine.inputs["Scale"].default_value = 28.0
    noise_fine.inputs["Detail"].default_value = 12.0
    noise_fine.inputs["Roughness"].default_value = 0.75

    # Combine macro skin + Voronoi sinew + fine pores (organic scarred flesh, no stripes)
    mix_ht = nt.nodes.new("ShaderNodeMix")
    mix_ht.data_type = "FLOAT"
    mix_ht.inputs["Factor"].default_value = 0.38

    mix_fine = nt.nodes.new("ShaderNodeMix")
    mix_fine.data_type = "FLOAT"
    mix_fine.inputs["Factor"].default_value = 0.30

    nt.links.new(tex_coord.outputs["Object"], noise_macro.inputs["Vector"])
    nt.links.new(tex_coord.outputs["Object"], voronoi.inputs["Vector"])
    nt.links.new(tex_coord.outputs["Object"], noise_fine.inputs["Vector"])
    nt.links.new(noise_macro.outputs["Fac"], mix_ht.inputs["A"])
    nt.links.new(voronoi.outputs["Distance"], mix_ht.inputs["B"])
    nt.links.new(mix_ht.outputs["Result"], mix_fine.inputs["A"])
    nt.links.new(noise_fine.outputs["Fac"], mix_fine.inputs["B"])

    height_out = mix_fine.outputs["Result"]

    # Base Color Ramp (dark charred crevices -> weathered flesh -> crimson blood stains)
    col_ramp = nt.nodes.new("ShaderNodeValToRGB")
    col_ramp.color_ramp.elements[0].position = 0.20
    vcol = vein_rgb if vein_rgb else (base_rgb[0] * 0.45, base_rgb[1] * 0.45, base_rgb[2] * 0.45)
    col_ramp.color_ramp.elements[0].color = (*vcol, 1.0)
    col_ramp.color_ramp.elements[1].position = 0.72
    col_ramp.color_ramp.elements[1].color = (base_rgb[0] * 1.45, base_rgb[1] * 1.45, base_rgb[2] * 1.45, 1.0)
    nt.links.new(height_out, col_ramp.inputs["Fac"])
    nt.links.new(col_ramp.outputs["Color"], bsdf.inputs["Base Color"])

    # Roughness Ramp (crevices/veins look wet & glossy ~0.24, raised dry skin ~0.78)
    rough_ramp = nt.nodes.new("ShaderNodeValToRGB")
    rough_ramp.color_ramp.elements[0].position = 0.28
    rough_ramp.color_ramp.elements[0].color = (max(0.16, roughness - 0.30),) * 3 + (1.0,)
    rough_ramp.color_ramp.elements[1].position = 0.74
    rough_ramp.color_ramp.elements[1].color = (min(0.92, roughness + 0.22),) * 3 + (1.0,)
    nt.links.new(height_out, rough_ramp.inputs["Fac"])
    nt.links.new(rough_ramp.outputs["Color"], bsdf.inputs["Roughness"])

    # Bump -> BSDF Normal (baked to real Tangent-Space Normal Map!)
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.65
    bump.inputs["Distance"].default_value = 0.03
    nt.links.new(height_out, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_distorted_v2_mat(name: str = "Mat_DistortedSkin_V2") -> bpy.types.Material:
    """
    Reference-accurate desiccated fibrous charcoal/ash flesh shader for ENTITY-001 V2.
    Uses vertically stretched sinew Noise + Voronoi bark-like crevices + fine pores +
    baked Ambient Occlusion for crisp deep eye sockets, ribcage valleys, and spine shadow.
    """
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.04

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    # Stretch slightly along Z so flesh fibers flow vertically like torn tendons
    mapping.inputs["Scale"].default_value = (1.9, 1.9, 0.48)
    nt.links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])

    # Long fibrous muscle striations
    noise_fiber = nt.nodes.new("ShaderNodeTexNoise")
    noise_fiber.noise_type = "RIDGED_MULTIFRACTAL"
    noise_fiber.inputs["Scale"].default_value = 9.5
    noise_fiber.inputs["Detail"].default_value = 12.0
    noise_fiber.inputs["Roughness"].default_value = 0.65
    nt.links.new(mapping.outputs["Vector"], noise_fiber.inputs["Vector"])

    # Cracked organic Voronoi sinew lattice
    voronoi = nt.nodes.new("ShaderNodeTexVoronoi")
    voronoi.feature = "DISTANCE_TO_EDGE"
    voronoi.inputs["Scale"].default_value = 18.0
    nt.links.new(mapping.outputs["Vector"], voronoi.inputs["Vector"])

    # Macro blotching (ashy highs vs necrotic lows, isotropic)
    noise_macro = nt.nodes.new("ShaderNodeTexNoise")
    noise_macro.inputs["Scale"].default_value = 4.2
    noise_macro.inputs["Detail"].default_value = 8.0
    noise_macro.inputs["Roughness"].default_value = 0.62
    nt.links.new(tex_coord.outputs["Object"], noise_macro.inputs["Vector"])

    # Micro skin cracks / pores
    noise_fine = nt.nodes.new("ShaderNodeTexNoise")
    noise_fine.inputs["Scale"].default_value = 42.0
    noise_fine.inputs["Detail"].default_value = 10.0
    noise_fine.inputs["Roughness"].default_value = 0.72
    nt.links.new(tex_coord.outputs["Object"], noise_fine.inputs["Vector"])

    # Combine height layers
    mix_fv = nt.nodes.new("ShaderNodeMix")
    mix_fv.data_type = "FLOAT"
    mix_fv.inputs["Factor"].default_value = 0.42
    nt.links.new(noise_fiber.outputs["Fac"], mix_fv.inputs["A"])
    nt.links.new(voronoi.outputs["Distance"], mix_fv.inputs["B"])

    mix_macro = nt.nodes.new("ShaderNodeMix")
    mix_macro.data_type = "FLOAT"
    mix_macro.inputs["Factor"].default_value = 0.30
    nt.links.new(mix_fv.outputs["Result"], mix_macro.inputs["A"])
    nt.links.new(noise_macro.outputs["Fac"], mix_macro.inputs["B"])

    mix_fine = nt.nodes.new("ShaderNodeMix")
    mix_fine.data_type = "FLOAT"
    mix_fine.inputs["Factor"].default_value = 0.24
    nt.links.new(mix_macro.outputs["Result"], mix_fine.inputs["A"])
    nt.links.new(noise_fine.outputs["Fac"], mix_fine.inputs["B"])

    height_out = mix_fine.outputs["Result"]

    # Reference palette: deep charcoal -> dark slate-plum -> weathered ash-grey highlights
    col_ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = col_ramp.color_ramp
    cr.elements[0].position = 0.16
    cr.elements[0].color = (0.014, 0.014, 0.018, 1.0)
    e_mid = cr.elements.new(0.48)
    e_mid.color = (0.052, 0.049, 0.058, 1.0)
    cr.elements[2].position = 0.80
    cr.elements[2].color = (0.145, 0.142, 0.158, 1.0)
    nt.links.new(height_out, col_ramp.inputs["Fac"])

    # Baked Ambient Occlusion multiplied into Base Color for carved eye sockets, ribs & spine
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 8
    ao.inputs["Distance"].default_value = 0.26
    ao_ramp = nt.nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.18
    ao_ramp.color_ramp.elements[0].color = (0.16, 0.16, 0.20, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.88
    ao_ramp.color_ramp.elements[1].color = (1.12, 1.12, 1.16, 1.0)
    nt.links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    ao_mix = nt.nodes.new("ShaderNodeMix")
    ao_mix.data_type = "RGBA"
    ao_mix.blend_type = "MULTIPLY"
    ao_mix.inputs["Factor"].default_value = 0.92
    nt.links.new(col_ramp.outputs["Color"], ao_mix.inputs["A"])
    nt.links.new(ao_ramp.outputs["Color"], ao_mix.inputs["B"])
    nt.links.new(ao_mix.outputs["Result"], bsdf.inputs["Base Color"])

    # Dry fibrous roughness (cracks ~0.46 subtle sheen, raised desiccated skin ~0.86 matte)
    rough_ramp = nt.nodes.new("ShaderNodeValToRGB")
    rough_ramp.color_ramp.elements[0].position = 0.22
    rough_ramp.color_ramp.elements[0].color = (0.46, 0.46, 0.46, 1.0)
    rough_ramp.color_ramp.elements[1].position = 0.78
    rough_ramp.color_ramp.elements[1].color = (0.86, 0.86, 0.86, 1.0)
    nt.links.new(height_out, rough_ramp.inputs["Fac"])
    nt.links.new(rough_ramp.outputs["Color"], bsdf.inputs["Roughness"])

    # Deep fibrous bump -> baked Tangent-Space Normal Map
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.88
    bump.inputs["Distance"].default_value = 0.022
    nt.links.new(height_out, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def bake_pbr_maps(
    mesh_obj: bpy.types.Object,
    mat: bpy.types.Material,
    prefix: str,
    size: int = 512,
    samples: int = 4,
    normal_strength: float = 1.15,
    metallic: float = 0.08,
) -> None:
    """
    Bakes procedural Albedo, Roughness, and Tangent-Space Normal maps via Cycles CPU,
    packs them, and replaces the shader with glTF-exportable ImageTexture nodes.
    """
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.render.bake.use_selected_to_active = False
    scene.render.bake.margin = 6

    img_col = bpy.data.images.new(f"{prefix}_Albedo", width=size, height=size, alpha=False)
    img_rough = bpy.data.images.new(f"{prefix}_Roughness", width=size, height=size, alpha=False)
    img_rough.colorspace_settings.name = "Non-Color"
    img_norm = bpy.data.images.new(f"{prefix}_Normal", width=size, height=size, alpha=False)
    img_norm.colorspace_settings.name = "Non-Color"

    nt = mat.node_tree
    bake_node = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = bake_node

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj

    bake_node.image = img_col
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})

    bake_node.image = img_rough
    bpy.ops.object.bake(type="ROUGHNESS")

    bake_node.image = img_norm
    bpy.ops.object.bake(type="NORMAL")

    for img in (img_col, img_rough, img_norm):
        img.pack()

    # Rebuild clean glTF-compatible PBR material tree using baked maps
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = metallic
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    t_col = nt.nodes.new("ShaderNodeTexImage")
    t_col.image = img_col
    nt.links.new(t_col.outputs["Color"], bsdf.inputs["Base Color"])

    t_rough = nt.nodes.new("ShaderNodeTexImage")
    t_rough.image = img_rough
    nt.links.new(t_rough.outputs["Color"], bsdf.inputs["Roughness"])

    t_norm = nt.nodes.new("ShaderNodeTexImage")
    t_norm.image = img_norm
    n_map = nt.nodes.new("ShaderNodeNormalMap")
    n_map.inputs["Strength"].default_value = normal_strength
    nt.links.new(t_norm.outputs["Color"], n_map.inputs["Color"])
    nt.links.new(n_map.outputs["Normal"], bsdf.inputs["Normal"])
    print(f"[BAKED] {prefix}: Albedo + Roughness + Normal ({size}x{size}, {samples} spp)")


def make_emissive_mat(name: str, rgb: tuple, strength: float = 5.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Emission Strength"].default_value = strength
    bsdf.inputs["Roughness"].default_value = 0.15
    return mat


def build_skin_mesh_from_graph(
    name: str,
    nodes: list,
    edges: list,
    subdiv: int = 2,
    displace_strength: float = 0.018,
    displace_scale: float = 0.22,
    smooth_iters: int = 3,
) -> bpy.types.Object:
    """
    Creates an organic manifold 3D mesh from a vertex+radius graph using Blender's
    Skin + Subdivision Surface + Displace modifiers, then bakes it cleanly.
    nodes: list of ((x, y, z), (rx, ry))
    edges: list of (idx_a, idx_b)
    """
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    bm_verts = [bm.verts.new(pos) for (pos, _rad) in nodes]
    bm.verts.ensure_lookup_table()
    for a, b in edges:
        bm.edges.new((bm_verts[a], bm_verts[b]))
    bm.to_mesh(mesh)
    bm.free()

    skin_mod = obj.modifiers.new("Skin", "SKIN")
    skin_mod.use_smooth_shade = True
    skin_data = mesh.skin_vertices[0].data
    for i, (_pos, rad) in enumerate(nodes):
        skin_data[i].radius = rad
        skin_data[i].use_root = (i == 0)

    sub_mod = obj.modifiers.new("Subsurf", "SUBSURF")
    sub_mod.levels = subdiv
    sub_mod.render_levels = subdiv

    smooth_mod = obj.modifiers.new("Smooth", "SMOOTH")
    smooth_mod.factor = 0.5
    smooth_mod.iterations = smooth_iters

    if displace_strength > 0.0:
        tex = bpy.data.textures.new(name + "_DispTex", type="CLOUDS")
        tex.noise_scale = displace_scale
        tex.noise_depth = 3
        disp_mod = obj.modifiers.new("Displace", "DISPLACE")
        disp_mod.texture = tex
        disp_mod.strength = displace_strength

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj.data.validate(verbose=False)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()
    obj.select_set(False)
    return obj


def add_symmetric_chain(
    nodes: list,
    edges: list,
    root_idx: int,
    points: list,
    mirror_x: bool = True,
) -> tuple:
    """Appends a chain (and optionally its -X mirror) to the Skin graph."""
    def _append_one(sign: float) -> list:
        prev = root_idx
        created = []
        for (pos, rad) in points:
            idx = len(nodes)
            nodes.append(((pos[0] * sign, pos[1], pos[2]), rad))
            edges.append((prev, idx))
            created.append(idx)
            prev = idx
        return created

    pos_chain = _append_one(1.0)
    neg_chain = _append_one(-1.0) if mirror_x else []
    return pos_chain, neg_chain


def create_eye_sphere(name: str, loc: tuple, scale: tuple, mat: bpy.types.Material, rot: tuple = (0, 0, 0)) -> bpy.types.Object:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return obj


def create_armature(name: str, bone_defs: list) -> bpy.types.Object:
    """
    bone_defs: list of (bone_name, parent_name_or_None, head_xyz, tail_xyz, roll_rad)
    """
    arm_data = bpy.data.armatures.new(name + "_Data")
    arm_obj = bpy.data.objects.new(name, arm_data)
    bpy.context.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = arm_data.edit_bones
    created = {}
    for b_name, parent_name, head, tail, roll in bone_defs:
        b = edit_bones.new(b_name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.align_roll(Vector((0.0, -1.0, 0.0)))
        if abs(roll) > 0.001:
            b.roll += roll
        if parent_name and parent_name in created:
            b.parent = created[parent_name]
        created[b_name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def create_diamond_sigil(name: str, loc: tuple, scale: tuple, mat: bpy.types.Material) -> bpy.types.Object:
    """Creates a crisp faceted glowing diamond sigil (rhombus octahedron) for ENTITY-002."""
    bm = bmesh.new()
    sx, sy, sz = scale
    v_top = bm.verts.new((0.0, 0.0, sz))
    v_bot = bm.verts.new((0.0, 0.0, -sz))
    v_l = bm.verts.new((-sx, 0.0, 0.0))
    v_r = bm.verts.new((sx, 0.0, 0.0))
    v_f = bm.verts.new((0.0, -sy, 0.0))
    v_b = bm.verts.new((0.0, sy, 0.0))
    for tri in (
        (v_top, v_f, v_r), (v_top, v_r, v_b), (v_top, v_b, v_l), (v_top, v_l, v_f),
        (v_bot, v_r, v_f), (v_bot, v_b, v_r), (v_bot, v_l, v_b), (v_bot, v_f, v_l),
    ):
        bm.faces.new(tri)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def make_hollow_v2_mat(name: str = "Mat_HollowVoid_V2") -> bpy.types.Material:
    """
    Deep obsidian/void-charcoal tattered shroud shader with vertically flowing smoky
    indigo-ash striations and strong Baked Ambient Occlusion for pitch-black hood recess.
    """
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.02

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (2.4, 2.4, 0.42)
    nt.links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])

    noise_wisp = nt.nodes.new("ShaderNodeTexNoise")
    noise_wisp.noise_type = "RIDGED_MULTIFRACTAL"
    noise_wisp.inputs["Scale"].default_value = 8.5
    noise_wisp.inputs["Detail"].default_value = 12.0
    noise_wisp.inputs["Roughness"].default_value = 0.70
    nt.links.new(mapping.outputs["Vector"], noise_wisp.inputs["Vector"])

    voronoi = nt.nodes.new("ShaderNodeTexVoronoi")
    voronoi.feature = "DISTANCE_TO_EDGE"
    voronoi.inputs["Scale"].default_value = 20.0
    nt.links.new(mapping.outputs["Vector"], voronoi.inputs["Vector"])

    noise_fine = nt.nodes.new("ShaderNodeTexNoise")
    noise_fine.inputs["Scale"].default_value = 38.0
    noise_fine.inputs["Detail"].default_value = 10.0
    noise_fine.inputs["Roughness"].default_value = 0.75
    nt.links.new(tex_coord.outputs["Object"], noise_fine.inputs["Vector"])

    mix_wv = nt.nodes.new("ShaderNodeMix")
    mix_wv.data_type = "FLOAT"
    mix_wv.inputs["Factor"].default_value = 0.36
    nt.links.new(noise_wisp.outputs["Fac"], mix_wv.inputs["A"])
    nt.links.new(voronoi.outputs["Distance"], mix_wv.inputs["B"])

    mix_fine = nt.nodes.new("ShaderNodeMix")
    mix_fine.data_type = "FLOAT"
    mix_fine.inputs["Factor"].default_value = 0.25
    nt.links.new(mix_wv.outputs["Result"], mix_fine.inputs["A"])
    nt.links.new(noise_fine.outputs["Fac"], mix_fine.inputs["B"])
    height_out = mix_fine.outputs["Result"]

    # Abyssal black -> midnight slate-blue -> cold ash edge highlights
    col_ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = col_ramp.color_ramp
    cr.elements[0].position = 0.20
    cr.elements[0].color = (0.005, 0.006, 0.010, 1.0)
    e_mid = cr.elements.new(0.54)
    e_mid.color = (0.022, 0.027, 0.042, 1.0)
    cr.elements[2].position = 0.84
    cr.elements[2].color = (0.068, 0.082, 0.118, 1.0)
    nt.links.new(height_out, col_ramp.inputs["Fac"])

    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 8
    ao.inputs["Distance"].default_value = 0.30
    ao_ramp = nt.nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.20
    ao_ramp.color_ramp.elements[0].color = (0.08, 0.09, 0.12, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.88
    ao_ramp.color_ramp.elements[1].color = (1.10, 1.12, 1.18, 1.0)
    nt.links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    ao_mix = nt.nodes.new("ShaderNodeMix")
    ao_mix.data_type = "RGBA"
    ao_mix.blend_type = "MULTIPLY"
    ao_mix.inputs["Factor"].default_value = 0.94
    nt.links.new(col_ramp.outputs["Color"], ao_mix.inputs["A"])
    nt.links.new(ao_ramp.outputs["Color"], ao_mix.inputs["B"])
    nt.links.new(ao_mix.outputs["Result"], bsdf.inputs["Base Color"])

    # Very matte tattered shadow cloth/ash (0.68..0.94)
    rough_ramp = nt.nodes.new("ShaderNodeValToRGB")
    rough_ramp.color_ramp.elements[0].position = 0.22
    rough_ramp.color_ramp.elements[0].color = (0.68, 0.68, 0.68, 1.0)
    rough_ramp.color_ramp.elements[1].position = 0.78
    rough_ramp.color_ramp.elements[1].color = (0.94, 0.94, 0.94, 1.0)
    nt.links.new(height_out, rough_ramp.inputs["Fac"])
    nt.links.new(rough_ramp.outputs["Color"], bsdf.inputs["Roughness"])

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.82
    bump.inputs["Distance"].default_value = 0.024
    nt.links.new(height_out, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_mutant_v2_mat(name: str = "Mat_MutantChitin_V2") -> bpy.types.Material:
    """
    Weathered dark slate-charcoal mutated flesh + subtle chitin sheen on raised bone ridges
    matching the lineup sheet, with baked Ambient Occlusion.
    """
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.06

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (1.6, 1.6, 0.85)
    nt.links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])

    noise_fiber = nt.nodes.new("ShaderNodeTexNoise")
    noise_fiber.noise_type = "RIDGED_MULTIFRACTAL"
    noise_fiber.inputs["Scale"].default_value = 8.5
    noise_fiber.inputs["Detail"].default_value = 12.0
    noise_fiber.inputs["Roughness"].default_value = 0.68
    nt.links.new(mapping.outputs["Vector"], noise_fiber.inputs["Vector"])

    voronoi = nt.nodes.new("ShaderNodeTexVoronoi")
    voronoi.feature = "DISTANCE_TO_EDGE"
    voronoi.inputs["Scale"].default_value = 19.0
    nt.links.new(mapping.outputs["Vector"], voronoi.inputs["Vector"])

    noise_fine = nt.nodes.new("ShaderNodeTexNoise")
    noise_fine.inputs["Scale"].default_value = 36.0
    noise_fine.inputs["Detail"].default_value = 10.0
    noise_fine.inputs["Roughness"].default_value = 0.72
    nt.links.new(tex_coord.outputs["Object"], noise_fine.inputs["Vector"])

    mix_fv = nt.nodes.new("ShaderNodeMix")
    mix_fv.data_type = "FLOAT"
    mix_fv.inputs["Factor"].default_value = 0.44
    nt.links.new(noise_fiber.outputs["Fac"], mix_fv.inputs["A"])
    nt.links.new(voronoi.outputs["Distance"], mix_fv.inputs["B"])

    mix_fine = nt.nodes.new("ShaderNodeMix")
    mix_fine.data_type = "FLOAT"
    mix_fine.inputs["Factor"].default_value = 0.25
    nt.links.new(mix_fv.outputs["Result"], mix_fine.inputs["A"])
    nt.links.new(noise_fine.outputs["Fac"], mix_fine.inputs["B"])
    height_out = mix_fine.outputs["Result"]

    # Charcoal crevices -> cool slate-flesh -> pale weathered ash/chitin ridges
    col_ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = col_ramp.color_ramp
    cr.elements[0].position = 0.16
    cr.elements[0].color = (0.015, 0.016, 0.020, 1.0)
    e_mid = cr.elements.new(0.48)
    e_mid.color = (0.056, 0.053, 0.062, 1.0)
    cr.elements[2].position = 0.80
    cr.elements[2].color = (0.162, 0.158, 0.175, 1.0)
    nt.links.new(height_out, col_ramp.inputs["Fac"])

    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 8
    ao.inputs["Distance"].default_value = 0.28
    ao_ramp = nt.nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.18
    ao_ramp.color_ramp.elements[0].color = (0.15, 0.15, 0.19, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.88
    ao_ramp.color_ramp.elements[1].color = (1.14, 1.14, 1.18, 1.0)
    nt.links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    ao_mix = nt.nodes.new("ShaderNodeMix")
    ao_mix.data_type = "RGBA"
    ao_mix.blend_type = "MULTIPLY"
    ao_mix.inputs["Factor"].default_value = 0.92
    nt.links.new(col_ramp.outputs["Color"], ao_mix.inputs["A"])
    nt.links.new(ao_ramp.outputs["Color"], ao_mix.inputs["B"])
    nt.links.new(ao_mix.outputs["Result"], bsdf.inputs["Base Color"])

    # Slight moist sheen in sinew crevices (0.42), matte weathered bone/flesh highs (0.82)
    rough_ramp = nt.nodes.new("ShaderNodeValToRGB")
    rough_ramp.color_ramp.elements[0].position = 0.22
    rough_ramp.color_ramp.elements[0].color = (0.42, 0.42, 0.42, 1.0)
    rough_ramp.color_ramp.elements[1].position = 0.78
    rough_ramp.color_ramp.elements[1].color = (0.82, 0.82, 0.82, 1.0)
    nt.links.new(height_out, rough_ramp.inputs["Fac"])
    nt.links.new(rough_ramp.outputs["Color"], bsdf.inputs["Roughness"])

    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.92
    bump.inputs["Distance"].default_value = 0.024
    nt.links.new(height_out, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def sculpt_entity_002_anatomy(obj: bpy.types.Object) -> None:
    """
    Sculpts ENTITY-002 (THE HOLLOW):
      - Pointed hooded cowl ridge curving over a DEEP pitch-dark faceless cavity
      - Angular gaunt shoulders and narrow hollowed torso mantle
      - Flowing vertical smoky/tattered noise creases stretching downward
    """
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.normal_update()

    for v in bm.verts:
        p = v.co
        x, y, z = p.x, p.y, p.z
        ax = abs(x)
        n = v.normal
        dx = 0.0
        dy = 0.0
        dz = 0.0

        # 1. HOODED HEAD: Deep pitch-dark faceless void cavity + sharp overhanging cowl rim
        if 1.88 <= z <= 2.34:
            if y < -0.02:
                # Carve deep central void recess for the glowing diamond sigil
                fx = ax / 0.068
                fz = (z - 2.09) / 0.115
                fd2 = fx * fx + fz * fz
                front_m = _clamp01((-y - 0.05) / 0.10)
                if fd2 < 3.2:
                    cavity = math.exp(-fd2 * 1.15) * front_m
                    dy += cavity * 0.115  # deep hollowed faceless void
                # Sharp peaked hood brim wrapping around the cavity
                brim = _gauss(math.sqrt(fd2), 1.08, 0.28) * front_m
                dy -= brim * 0.036
            # Slightly sharpen hood peak upward and backward
            if z > 2.18:
                peak_t = _clamp01((z - 2.18) / 0.16)
                dx *= (1.0 - 0.42 * peak_t)
                dy += peak_t * 0.045
                dz += peak_t * _gauss(ax, 0.0, 0.055) * 0.055

        # 2. GAUNT MANTLE & COLLAR FOLDS
        if 1.48 <= z <= 1.92 and ax < 0.28:
            fold_wave = math.sin(ax * 38.0 + z * 4.0)
            fold_m = _gauss(z, 1.72, 0.18)
            dy += fold_wave * fold_m * 0.012
            if y < 0.02 and 1.56 <= z <= 1.84:
                sternum = _gauss(ax, 0.0, 0.035) * _gauss(z, 1.70, 0.11)
                dy += sternum * 0.024

        # 3. VERTICAL TATTERED SMOKE/CLOTH RIPPLES (stronger on lower wisps)
        amp = 0.024
        if z < 0.90:
            amp = 0.032
        elif z > 1.92 and y < -0.05:
            amp = 0.010
        if z < 0.72 and ax > 0.28:  # protect slender clawed fingers
            amp = 0.005

        n1 = noise.noise(Vector((x * 14.0, y * 14.0, z * 3.8)))
        n2 = noise.noise(Vector((x * 28.0 + 4.2, y * 28.0 - 2.1, z * 9.0)))
        ridge = (1.0 - abs(n1)) * 0.65 + (1.0 - abs(n2)) * 0.35
        disp = (ridge - 0.54) * amp

        v.co = Vector((
            x + dx + n.x * disp,
            y + dy + n.y * disp,
            z + dz + n.z * disp,
        ))

    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    mesh.update()


def sculpt_entity_003_anatomy(obj: bpy.types.Object) -> None:
    """
    Sculpts ENTITY-003 (THE MUTANT):
      - Predatory hunched skull with deeply recessed eye sockets, brow, snarling jaw
      - Broad hunched muscular upper back + spine ridges + ribcage furrows
      - Chitinous angular dorsal spider-limb ridges
      - Directional sinew/muscle striations across thighs, front arms, and claws
    """
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.normal_update()

    for v in bm.verts:
        p = v.co
        x, y, z = p.x, p.y, p.z
        ax = abs(x)
        n = v.normal
        dx = 0.0
        dy = 0.0
        dz = 0.0

        # 1. PREDATORY SKULL (centered around (0, -0.46, 1.32))
        if 1.12 <= z <= 1.52 and y < -0.24 and ax < 0.22:
            eye_m = _clamp01((-y - 0.36) / 0.14)
            ex = (ax - 0.056) / 0.034
            ez = (z - 1.325) / 0.030
            ed2 = ex * ex + ez * ez
            if ed2 < 3.6:
                sock = math.exp(-ed2 * 1.15) * eye_m
                dy += sock * 0.072
                dx -= math.copysign(sock * 0.006, x)
            # Heavy predatory brow ridge
            brow = _gauss(z, 1.375, 0.025) * _gauss(ax, 0.052, 0.070) * eye_m
            dy -= brow * 0.034
            dz -= brow * 0.010
            # Snarling jaw taper & cheek hollow
            if z < 1.31:
                jaw_t = _clamp01((1.31 - z) / 0.16)
                cheek = _gauss(ax, 0.070, 0.028) * _gauss(z, 1.24, 0.042) * eye_m
                dy += cheek * 0.028
                dx -= math.copysign(cheek * 0.016, x)
                dx *= (1.0 - 0.26 * jaw_t)
            # Slight central skull crest ridge
            crest = _gauss(ax, 0.0, 0.024) * _gauss(z, 1.43, 0.045)
            dz += crest * 0.022

        # 2. FRONT RIBCAGE & STERNUM (gentle smooth ridges so chest doesn't self-fold)
        if 0.96 <= z <= 1.28 and y < -0.04 and ax < 0.24:
            front_m = _clamp01((-y - 0.06) / 0.14) * _clamp01((0.23 - ax) / 0.06)
            sternum = _gauss(ax, 0.0, 0.026) * _gauss(z, 1.12, 0.12) * front_m
            dy += sternum * 0.020
            rib_zone = _gauss(z, 1.10, 0.12) * _clamp01((ax - 0.022) / 0.032) * _clamp01((0.22 - ax) / 0.05) * front_m
            rib_wave = math.sin((z + ax * 0.40) * 2.0 * math.pi / 0.072)
            rib_disp = (rib_wave * 0.5 + 0.5) ** 1.8 - 0.44
            dy -= rib_disp * rib_zone * 0.020

        # 3. HUNCHED BACK SPINE VERTEBRAE (y > 0.0, z ~ 0.86..1.52)
        if 0.84 <= z <= 1.56 and y > 0.0 and ax < 0.14:
            back_m = _clamp01((y - 0.01) / 0.12)
            sp_env = _gauss(ax, 0.0, 0.032) * _gauss(z, 1.22, 0.28) * back_m
            vb = (math.sin(z * 2.0 * math.pi / 0.072) * 0.5 + 0.5) ** 1.8
            dy += sp_env * (0.026 + 0.030 * vb)

        # 4. ANGULAR CHITINOUS RIDGES ALONG DORSAL SPIDER LIMBS (ax > 0.34, z > 0.90)
        amp = 0.020
        if ax > 0.36 and z > 0.72:
            # Slightly faceted aggressive chitinous profile on spider legs
            amp = 0.014
        elif z < 0.36 and ax > 0.36:  # front claw fingers
            amp = 0.005
        elif z < 0.10:  # feet toes
            amp = 0.005
        elif y < -0.34 and z > 1.24:  # skull
            amp = 0.009

        n1 = noise.noise(Vector((x * 16.0, y * 16.0, z * 9.0)))
        n2 = noise.noise(Vector((x * 34.0 + 2.3, y * 34.0 - 1.5, z * 16.0)))
        ridge = (1.0 - abs(n1)) * 0.66 + (1.0 - abs(n2)) * 0.34
        disp = (ridge - 0.55) * amp

        v.co = Vector((
            x + dx + n.x * disp,
            y + dy + n.y * disp,
            z + dz + n.z * disp,
        ))

    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    mesh.update()


def bind_entity_weights_by_segment(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object, custom_mask_fn=None) -> None:
    """
    Deterministic smooth distance-to-bone-segment skinning (max 4 influences per vertex,
    strict L/R separation, zero missed fingertips/toes, zero heat-weighting failures).
    """
    def _seg_dist(p: Vector, a: Vector, b: Vector) -> float:
        ab = b - a
        l2 = ab.length_squared
        if l2 < 1e-8:
            return (p - a).length
        t = max(0.0, min(1.0, (p - a).dot(ab) / l2))
        return (p - (a + ab * t)).length

    mesh_obj.vertex_groups.clear()
    bones = [(b.name, b.head_local.copy(), b.tail_local.copy()) for b in arm_obj.data.bones]
    vgroups = {name: mesh_obj.vertex_groups.new(name=name) for name, _, _ in bones}

    for v in mesh_obj.data.vertices:
        p = v.co
        candidates = []
        for bname, ha, tb in bones:
            if bname.endswith(".L") and p.x > 0.01:
                continue
            if bname.endswith(".R") and p.x < -0.01:
                continue
            scale = 1.0
            if custom_mask_fn is not None:
                res = custom_mask_fn(bname, p)
                if res is None:
                    continue
                scale = res
            else:
                if bname in ("UpperArm.L", "UpperArm.R", "Forearm.L", "Forearm.R") and abs(p.x) < 0.21:
                    continue
                if bname in ("Thigh.L", "Thigh.R", "Shin.L", "Shin.R") and p.z > 1.46:
                    continue
                if bname in ("Forearm.L", "Forearm.R") and p.z < 1.10 and abs(p.x) > 0.30:
                    scale = 0.45
                elif bname in ("Shin.L", "Shin.R") and p.z < 0.30:
                    scale = 0.55
                elif bname == "Head" and p.z > 2.48:
                    scale = 0.55
            d = _seg_dist(p, ha, tb) * scale
            candidates.append((d, bname))

        if not candidates:
            candidates.append((0.0, bones[0][0]))

        candidates.sort(key=lambda item: item[0])
        top = candidates[:4]
        weights = [(bname, 1.0 / max(1e-4, (d + 0.025) ** 4.0)) for d, bname in top]
        total = sum(w for _, w in weights)
        for bname, w in weights:
            nw = w / total
            if nw > 0.01:
                vgroups[bname].add([v.index], nw, "REPLACE")

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    print(f"[WEIGHTS] Bound {len(mesh_obj.data.vertices)} verts to {len(bones)} bones cleanly")


def bind_mesh_to_armature(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object, use_envelope: bool = False) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    try:
        bpy.ops.object.parent_set(type="ARMATURE_ENVELOPE" if use_envelope else "ARMATURE_AUTO")
    except Exception:
        bpy.ops.object.parent_set(type="ARMATURE_ENVELOPE")

    if len(mesh_obj.vertex_groups) > 0:
        vg_root = mesh_obj.vertex_groups[0]
        unweighted = [v.index for v in mesh_obj.data.vertices if len(v.groups) == 0]
        if unweighted:
            vg_root.add(unweighted, 1.0, "REPLACE")


def bind_accessory_to_bone(obj: bpy.types.Object, arm_obj: bpy.types.Object, bone_name: str) -> None:
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    obj.parent = arm_obj


def push_nla_action(arm_obj: bpy.types.Object, clip_name: str, keyframe_fn) -> None:
    """Records pose keyframes into a named Action and pushes it to an NLA track."""
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    action = bpy.data.actions.new(name=clip_name)
    arm_obj.animation_data.action = action

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "ZXY"
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)

    keyframe_fn(arm_obj)
    for pb in arm_obj.pose.bones:
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
    bpy.ops.object.mode_set(mode="OBJECT")

    track = arm_obj.animation_data.nla_tracks.new()
    track.name = clip_name
    strip = track.strips.new(clip_name, 1, action)
    if hasattr(strip, "action_slot") and hasattr(action, "slots") and len(action.slots) > 0:
        strip.action_slot = action.slots[0]
    arm_obj.animation_data.action = None


def set_bone_rot(arm_obj: bpy.types.Object, bone_name: str, deg_xyz: tuple, frame: int) -> None:
    pb = arm_obj.pose.bones.get(bone_name)
    if pb:
        pb.rotation_euler = tuple(math.radians(a) for a in deg_xyz)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)


def set_bone_loc(arm_obj: bpy.types.Object, bone_name: str, loc_xyz: tuple, frame: int) -> None:
    pb = arm_obj.pose.bones.get(bone_name)
    if pb:
        pb.location = Vector(loc_xyz)
        pb.keyframe_insert(data_path="location", frame=frame)


def export_entity(entity_id: str) -> None:
    blend_path = os.path.join(BLEND_DIR, f"{entity_id}.blend")
    glb_path = os.path.join(MODELS_DIR, f"{entity_id}.glb")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_nla_strips=True,
        export_apply=False,
    )
    print(f"[OK] Exported {blend_path} & {glb_path}")


# ==============================================================================
# ENTITY-001: THE DISTORTED (V2 — Anatomically Sculpted)
# ~2.88m towering gaunt humanoid matching Model Sheet: recessed eye sockets,
# hollow skull-jaw, sharp clavicles, 6-rib chest cage, dorsal spine vertebrae,
# scapulae, pinched waist, hanging sinew strips, ultra-long arms, 4 claws + thumb
# ==============================================================================
def _gauss(x: float, mu: float, sigma: float) -> float:
    d = (x - mu) / sigma
    return math.exp(-0.5 * d * d)


def _clamp01(v: float) -> float:
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def sculpt_entity_001_anatomy(obj: bpy.types.Object) -> None:
    """
    Applies targeted mathematical anatomical sculpting directly to mesh vertices
    (character faces -Y, Z-up, symmetric across X=0):
      - Oval menacing skull with deeply recessed orbital eye sockets, overhanging
        brow ridge, narrow nasal keel, high cheekbones & gaunt hollowed cheeks
      - Sharp clavicles sweeping out from sternum pit to angular shoulders
      - Sunken sternum valley + 6 bold curved diagonal ribcage ridges
      - Pinched gaunt waist flanks + subtle iliac hip ridges
      - Dorsal vertebrae spine ridge + flanked paraspinal hollows + sharp scapulae
      - Directional stringy muscle/tendon striations along limbs and torso
    """
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.normal_update()

    for v in bm.verts:
        p = v.co
        x, y, z = p.x, p.y, p.z
        ax = abs(x)
        n = v.normal

        dx = 0.0
        dy = 0.0
        dz = 0.0

        # 1. HEAD / SKULL / FACE (z ~ 2.46..2.86, y < -0.10)
        if 2.42 <= z <= 2.90 and y < -0.10:
            eye_y_mask = _clamp01((-y - 0.22) / 0.10)
            # Slightly larger oval deep orbital eye sockets around (±0.039, face_front, 2.665)
            ex = (ax - 0.039) / 0.028
            ez = (z - 2.662 + (ax - 0.039) * 0.24) / 0.026
            eye_d2 = ex * ex + ez * ez
            if eye_d2 < 3.6:
                socket_depth = math.exp(-eye_d2 * 1.15) * eye_y_mask
                dy += socket_depth * 0.068  # push deep (+Y) into skull
                dx -= math.copysign(socket_depth * 0.006, x)

            # Sharp overhanging brow ridge framing the dark sockets
            brow_mask = _gauss(z, 2.708, 0.022) * _gauss(ax, 0.042, 0.052) * eye_y_mask
            dy -= brow_mask * 0.028
            dz -= brow_mask * 0.006

            # Narrow gaunt nasal keel & sharp triangular jaw taper
            if z < 2.66:
                jaw_t = _clamp01((2.66 - z) / 0.18)
                keel = _gauss(ax, 0.0, 0.018) * _clamp01((-y - 0.24) / 0.10)
                dy -= keel * 0.026 * (1.0 - jaw_t * 0.20)
                # Protruding high cheekbones right under outer eye sockets
                cheekbone = _gauss(ax, 0.058, 0.022) * _gauss(z, 2.625, 0.022) * eye_y_mask
                dy -= cheekbone * 0.018
                dx += math.copysign(cheekbone * 0.012, x)
                # Deep hollow sunken cheeks below cheekbones
                cheek_hollow = _gauss(ax, 0.052, 0.028) * _gauss(z, 2.572, 0.042) * _clamp01((-y - 0.22) / 0.10)
                dy += cheek_hollow * 0.034
                dx -= math.copysign(cheek_hollow * 0.020, x)
                # Pointed gaunt chin
                if z < 2.55:
                    chin_t = _clamp01((2.55 - z) / 0.11)
                    dx *= (1.0 - 0.34 * chin_t)

            # Slight temporal flatten on skull sides for creepy skeletal profile
            if z > 2.68 and ax > 0.05:
                temple = _gauss(z, 2.72, 0.045) * _clamp01((ax - 0.05) / 0.05)
                dx -= math.copysign(temple * 0.012, x)

        # 2. CLAVICLES (Collarbones) sweeping boldly sternum -> angular high shoulders
        if 2.22 <= z <= 2.48 and y < 0.0 and ax < 0.28:
            clav_z = 2.34 - ax * 0.06
            front_m = _clamp01((-y - 0.02) / 0.10) * _clamp01((0.27 - ax) / 0.07)
            clav_band = _gauss(z, clav_z, 0.021) * _gauss(ax, 0.13, 0.105) * front_m
            dy -= clav_band * 0.044
            dz += clav_band * 0.012
            pit = _gauss(z, clav_z + 0.044, 0.024) * _gauss(ax, 0.095, 0.062) * front_m
            dy += pit * 0.032

        # 3. FRONT TORSO: Sunken Sternum + 6 Bold Curved Diagonal Ribcage Ridges
        if 1.72 <= z <= 2.32 and y < 0.04 and ax < 0.27:
            front_mask = _clamp01((-y + 0.015) / 0.10) * _clamp01((0.26 - ax) / 0.05)
            sternum = _gauss(ax, 0.0, 0.025) * _gauss(z, 2.09, 0.20) * front_mask
            dy += sternum * 0.048
            rib_zone = (
                _gauss(z, 2.01, 0.24)
                * _clamp01((ax - 0.016) / 0.026)
                * _clamp01((0.25 - ax) / 0.05)
                * front_mask
            )
            rib_phase = (z + ax * 0.45) * 2.0 * math.pi / 0.074
            rib_wave = math.sin(rib_phase)
            rib_disp = (rib_wave * 0.5 + 0.5) ** 2.2 - 0.45
            dy -= rib_disp * rib_zone * 0.066
            dx += math.copysign(rib_disp * rib_zone * 0.028, x)

        # 4. GAUNT WAIST & ABDOMEN HOLLOW + TAPERED ILIAC PELVIS
        if 1.36 <= z <= 1.80 and ax < 0.24:
            waist_band = _gauss(z, 1.63, 0.11)
            if y < 0.06:
                ab_hollow = waist_band * _gauss(ax, 0.0, 0.10) * _clamp01((-y + 0.05) / 0.12)
                dy += ab_hollow * 0.040
            flank = waist_band * _clamp01((ax - 0.04) / 0.08)
            dx -= math.copysign(flank * 0.018, x)
            hip_bone = _gauss(z, 1.46, 0.045) * _gauss(ax, 0.110, 0.044) * _clamp01((-y + 0.04) / 0.12)
            dx += math.copysign(hip_bone * 0.020, x)
            dy -= hip_bone * 0.020

        # 5. BACK: Crisp Dorsal Spine Vertebrae + Flanked Troughs + Sharp Scapulae
        if 1.36 <= z <= 2.46 and y > -0.02 and ax < 0.30:
            back_mask = _clamp01((y + 0.01) / 0.10)
            spine_env = _gauss(ax, 0.0, 0.028) * _gauss(z, 1.98, 0.44) * back_mask
            vert_bump = (math.sin(z * 2.0 * math.pi / 0.068) * 0.5 + 0.5) ** 1.8
            dy += spine_env * (0.030 + 0.038 * vert_bump)
            trough = _gauss(ax, 0.058, 0.030) * _gauss(z, 1.98, 0.36) * back_mask
            dy -= trough * 0.030
            scap_x = 0.125 + (z - 2.16) * 0.14
            scap = _gauss(ax, scap_x, 0.048) * _gauss(z, 2.20, 0.12) * back_mask
            dy += scap * 0.042
            dx += math.copysign(scap * 0.016, x)

        # 6. ANGULAR BONY SHOULDER CAPS, ELBOWS & KNEES
        if 2.20 <= z <= 2.44 and ax > 0.24:
            sh_cap = _gauss(z, 2.34, 0.055) * _gauss(ax, 0.32, 0.065)
            dz += sh_cap * 0.016
            dx += math.copysign(sh_cap * 0.016, x)

        if 0.62 <= z <= 0.80 and y < 0.05 and ax > 0.10:
            knee_cap = _gauss(z, 0.72, 0.045) * _clamp01((-y + 0.04) / 0.08)
            dy -= knee_cap * 0.020

        # 7. DIRECTIONAL STRINGY FIBROUS SINEW (stretched vertically along body/limbs)
        amp = 0.020
        if z < 0.48 and ax > 0.30:
            amp = 0.0050
        elif z < 0.10 and ax < 0.32:
            amp = 0.0045
        elif z > 2.45:
            amp = 0.0085

        n1 = noise.noise(Vector((x * 18.0, y * 18.0, z * 5.0)))
        n2 = noise.noise(Vector((x * 36.0 + 3.1, y * 36.0 - 1.7, z * 12.0)))
        ridge = (1.0 - abs(n1)) * 0.68 + (1.0 - abs(n2)) * 0.32
        fiber_disp = (ridge - 0.56) * amp

        v.co = Vector((
            x + dx + n.x * fiber_disp,
            y + dy + n.y * fiber_disp,
            z + dz + n.z * fiber_disp,
        ))

    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    mesh.update()


def build_entity_001() -> None:
    clear_scene()
    # Blender Z-up, character faces -Y (becomes +Z in Godot glTF)
    # Matches ENTITY-001 Model Sheet closely (~2.82m tall, gaunt V-torso, broad sloped shoulders)
    nodes = [
        ((0.0, 0.05, 1.42), (0.125, 0.086)),  # 0: Tapered V-Pelvis (Root)
        ((0.0, 0.08, 1.66), (0.078, 0.060)),  # 1: Ultra-Gaunt Waist
        ((0.0, 0.04, 1.98), (0.188, 0.116)),  # 2: Lower Ribcage
        ((0.0, -0.02, 2.26), (0.228, 0.128)), # 3: Wide Angular Upper Ribcage
        ((0.0, -0.07, 2.40), (0.160, 0.102)), # 4: High Hunched Collar / Trap Bridge
        ((0.0, -0.15, 2.49), (0.062, 0.066)), # 5: Sinewy Neck
        ((0.0, -0.22, 2.57), (0.075, 0.095)), # 6: Narrow Jaw / Lower Face
        ((0.0, -0.23, 2.68), (0.118, 0.140)), # 7: Oval Skull Mid
        ((0.0, -0.21, 2.78), (0.095, 0.115)), # 8: Skull Crown
    ]
    edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (7, 8)]

    # Tall spindly legs with wider grounded ankles & larger splayed clawed feet
    legs_r, legs_l = add_symmetric_chain(nodes, edges, 0, [
        ((0.125, 0.04, 1.32), (0.078, 0.078)), # Hip socket
        ((0.162, 0.05, 1.04), (0.060, 0.062)), # Gaunt thigh
        ((0.195, -0.01, 0.72), (0.050, 0.055)),# Bony knee
        ((0.222, 0.07, 0.40), (0.042, 0.048)), # Lower leg
        ((0.242, 0.05, 0.11), (0.046, 0.056)), # Thick flaring ankle base
    ])
    for ank_idx, sign in ((legs_r[-1], 1.0), (legs_l[-1], -1.0)):
        heel = len(nodes)
        nodes.append(((sign * 0.242, 0.17, 0.038), (0.030, 0.024)))
        edges.append((ank_idx, heel))
        for toe_x, toe_len in ((-0.088, -0.20), (0.0, -0.26), (0.088, -0.19)):
            t1 = len(nodes)
            nodes.append(((sign * (0.242 + toe_x * 0.58), toe_len * 0.52, 0.034), (0.022, 0.017)))
            edges.append((ank_idx, t1))
            t2 = len(nodes)
            nodes.append(((sign * (0.242 + toe_x), toe_len, 0.016), (0.009, 0.007)))
            edges.append((t1, t2))

    # Broad high angular shoulders curving down into gnarled arms + HUGE splayed claws
    arms_r, arms_l = add_symmetric_chain(nodes, edges, 3, [
        ((0.295, -0.04, 2.34), (0.084, 0.078)), # High sharp deltoid-trap bridge
        ((0.382, -0.03, 2.24), (0.064, 0.060)), # Broad angular shoulder peak
        ((0.432, 0.00, 1.86), (0.046, 0.046)),  # Lean upper arm
        ((0.482, 0.03, 1.48), (0.042, 0.042)),  # Knobby elbow
        ((0.525, -0.04, 1.06), (0.035, 0.036)), # Sinewy forearm
        ((0.562, -0.09, 0.72), (0.034, 0.032)), # Slightly flared wrist
    ])
    for wrist_idx, sign in ((arms_r[-1], 1.0), (arms_l[-1], -1.0)):
        palm = len(nodes)
        nodes.append(((sign * 0.578, -0.12, 0.61), (0.044, 0.024)))
        edges.append((wrist_idx, palm))
        finger_specs = (
            (-0.105, 0.44, -0.05),
            (-0.036, 0.54, -0.08),
            (0.036, 0.51, -0.07),
            (0.102, 0.39, -0.03),
        )
        for f_off, f_len, f_fwd in finger_specs:
            k1 = len(nodes)
            nodes.append(((sign * (0.585 + f_off * 0.92), -0.14 + f_fwd * 0.5, 0.60 - f_len * 0.34), (0.016, 0.015)))
            edges.append((palm, k1))
            k2 = len(nodes)
            nodes.append(((sign * (0.605 + f_off * 1.25), -0.20 + f_fwd, 0.60 - f_len * 0.70), (0.011, 0.011)))
            edges.append((k1, k2))
            k3 = len(nodes)
            nodes.append(((sign * (0.545 + f_off * 0.85), -0.26 + f_fwd * 1.25, 0.60 - f_len), (0.0045, 0.0045)))
            edges.append((k2, k3))
        th1 = len(nodes)
        nodes.append(((sign * 0.478, -0.14, 0.52), (0.014, 0.012)))
        edges.append((palm, th1))
        th2 = len(nodes)
        nodes.append(((sign * 0.435, -0.21, 0.38), (0.0050, 0.0050)))
        edges.append((th1, th2))

    # Build clean high-detail Skin mesh (skip random cloud displace — we sculpt exact anatomy!)
    body = build_skin_mesh_from_graph("Distorted_Body", nodes, edges, subdiv=2, displace_strength=0.0, smooth_iters=1)
    sculpt_entity_001_anatomy(body)
    print(f"[SCULPT] entity_001 V2 verts={len(body.data.vertices)}, polys={len(body.data.polygons)}")

    # Re-project clean UVs after sculpting so texel density matches sculpted ridges
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.05, island_margin=0.012)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()

    mat_001 = make_distorted_v2_mat("Mat_DistortedSkin_V2")
    body.data.materials.append(mat_001)
    bake_pbr_maps(body, mat_001, "entity_001", size=1024, samples=8, normal_strength=1.40, metallic=0.04)

    # Sample actual carved socket floor Y so glowing cyan eyes sit PERFECTLY recessed inside the skull!
    def _find_socket_y(tx: float, tz: float) -> float:
        best_y = -0.30
        best_d = 999.0
        for v in body.data.vertices:
            if v.co.y < -0.22:
                d = (v.co.x - tx) ** 2 + (v.co.z - tz) ** 2
                if d < best_d:
                    best_d = d
                    best_y = v.co.y
        return best_y

    eye_ly = _find_socket_y(-0.039, 2.662) - 0.002
    eye_ry = _find_socket_y(0.039, 2.662) - 0.002
    print(f"[EYES] Recessed socket Y: L={eye_ly:.3f}, R={eye_ry:.3f}")
    eye_mat = make_emissive_mat("Mat_ColdBlueEyes", (0.18, 0.72, 1.0), 8.0)
    eye_l = create_eye_sphere("Distorted_Eye_L", (-0.039, eye_ly, 2.662), (0.014, 0.012, 0.014), eye_mat)
    eye_r = create_eye_sphere("Distorted_Eye_R", (0.039, eye_ry, 2.660), (0.014, 0.012, 0.014), eye_mat)

    bones = [
        ("Hips", None, (0, 0.05, 1.40), (0, 0.07, 1.66), 0),
        ("Spine", "Hips", (0, 0.07, 1.66), (0, 0.04, 2.00), 0),
        ("Chest", "Spine", (0, 0.04, 2.00), (0, -0.07, 2.40), 0),
        ("Head", "Chest", (0, -0.07, 2.40), (0, -0.23, 2.83), 0),
        ("UpperArm.R", "Chest", (0.35, -0.03, 2.26), (0.482, 0.03, 1.48), 0),
        ("Forearm.R", "UpperArm.R", (0.482, 0.03, 1.48), (0.562, -0.09, 0.62), 0),
        ("UpperArm.L", "Chest", (-0.35, -0.03, 2.26), (-0.482, 0.03, 1.48), 0),
        ("Forearm.L", "UpperArm.L", (-0.482, 0.03, 1.48), (-0.562, -0.09, 0.62), 0),
        ("Thigh.R", "Hips", (0.125, 0.04, 1.32), (0.195, -0.01, 0.72), 0),
        ("Shin.R", "Thigh.R", (0.195, -0.01, 0.72), (0.242, 0.05, 0.06), 0),
        ("Thigh.L", "Hips", (-0.125, 0.04, 1.32), (-0.195, -0.01, 0.72), 0),
        ("Shin.L", "Thigh.L", (-0.195, -0.01, 0.72), (-0.242, 0.05, 0.06), 0),
    ]
    arm = create_armature("Armature_001", bones)
    bind_entity_weights_by_segment(body, arm)
    bind_accessory_to_bone(eye_l, arm, "Head")
    bind_accessory_to_bone(eye_r, arm, "Head")

    def anim_idle(a):
        # Towering gaunt idle with breathing chest & slight unnatural head twitch
        for f, s, tw in ((1, 0.0, 0.0), (25, 1.0, 0.0), (42, 0.6, 1.0), (50, 0.0, 0.0), (75, -1.0, 0.0), (100, 0.0, 0.0)):
            set_bone_rot(a, "Spine", (4.0 + s * 3.0, 0, s * 3.0), f)
            set_bone_rot(a, "Chest", (4.0, s * 3.0, -s * 2.0), f)
            set_bone_rot(a, "Head", (6.0 + tw * 8.0, s * 10.0 - tw * 16.0, 12.0 + s * 5.0 + tw * 14.0), f)
            set_bone_rot(a, "UpperArm.L", (4.0 + s * 4.0, 0, -8.0), f)
            set_bone_rot(a, "UpperArm.R", (4.0 - s * 4.0, 0, 8.0), f)
            set_bone_rot(a, "Forearm.L", (8.0 + s * 3.0, 0, 0), f)
            set_bone_rot(a, "Forearm.R", (8.0 - s * 3.0, 0, 0), f)

    def anim_walk(a):
        # Model-Sheet WALK: hunched knees, slow stalking stride, long arms dragging forward
        for f, s in ((1, 1.0), (15, 0.0), (29, -1.0), (43, 0.0), (57, 1.0)):
            set_bone_loc(a, "Hips", (0, 0, -0.08 + abs(s) * 0.03), f)
            set_bone_rot(a, "Spine", (16.0, s * 6.0, 0), f)
            set_bone_rot(a, "Chest", (10.0, s * 6.0, 0), f)
            set_bone_rot(a, "Head", (-12.0, -s * 8.0, 14.0), f)
            set_bone_rot(a, "UpperArm.L", (16.0 * s + 18.0, 0, -10.0), f)
            set_bone_rot(a, "UpperArm.R", (-16.0 * s + 18.0, 0, 10.0), f)
            set_bone_rot(a, "Forearm.L", (14.0, 0, 0), f)
            set_bone_rot(a, "Forearm.R", (14.0, 0, 0), f)
            set_bone_rot(a, "Thigh.L", (24.0 * s + 12.0, 0, 0), f)
            set_bone_rot(a, "Thigh.R", (-24.0 * s + 12.0, 0, 0), f)
            set_bone_rot(a, "Shin.L", (-28.0 * max(0.0, -s) - 14.0, 0, 0), f)
            set_bone_rot(a, "Shin.R", (-28.0 * max(0.0, s) - 14.0, 0, 0), f)

    def anim_listen(a):
        # Model-Sheet LISTEN: freezes upright & cocks head sharply sideways to detect sound
        for f, s in ((1, 0.0), (20, 1.0), (45, 0.8), (70, 0.0)):
            set_bone_rot(a, "Spine", (-4.0, s * 6.0, -4.0), f)
            set_bone_rot(a, "Chest", (-4.0, s * 8.0, -6.0), f)
            set_bone_rot(a, "Head", (-8.0, s * 22.0, 34.0 + s * 6.0), f)
            set_bone_rot(a, "UpperArm.L", (10.0, 0, -12.0), f)
            set_bone_rot(a, "UpperArm.R", (10.0, 0, 12.0), f)

    def anim_chase(a):
        # Model-Sheet RUN: deep feral sprint leaning forward, high knees, arms pumping wide
        for f, s in ((1, 1.0), (5, 0.0), (9, -1.0), (13, 0.0), (17, 1.0)):
            set_bone_loc(a, "Hips", (0, 0, abs(s) * 0.08 - 0.14), f)
            set_bone_rot(a, "Spine", (26.0, s * 10.0, 0), f)
            set_bone_rot(a, "Chest", (16.0, s * 12.0, 0), f)
            set_bone_rot(a, "Head", (-28.0, -s * 14.0, 10.0), f)
            set_bone_rot(a, "UpperArm.L", (28.0 * s + 16.0, 0, -14.0), f)
            set_bone_rot(a, "UpperArm.R", (-28.0 * s + 16.0, 0, 14.0), f)
            set_bone_rot(a, "Forearm.L", (22.0 + 10.0 * max(0.0, s), 0, 0), f)
            set_bone_rot(a, "Forearm.R", (22.0 + 10.0 * max(0.0, -s), 0, 0), f)
            set_bone_rot(a, "Thigh.L", (38.0 * s + 14.0, 0, 0), f)
            set_bone_rot(a, "Thigh.R", (-38.0 * s + 14.0, 0, 0), f)
            set_bone_rot(a, "Shin.L", (-48.0 * max(0.0, -s) - 12.0, 0, 0), f)
            set_bone_rot(a, "Shin.R", (-48.0 * max(0.0, s) - 12.0, 0, 0), f)

    def anim_jumpscare(a):
        # Model-Sheet ATTACK: low crouched pounce, WIDE outstretched clawed arms filling the screen
        for f, s in ((1, 0.0), (4, 1.0), (7, -1.0), (10, 1.0), (13, -1.0), (16, 0.0)):
            set_bone_loc(a, "Hips", (0, -0.24, -0.34), f)
            set_bone_rot(a, "Spine", (22.0, s * 8.0, s * 5.0), f)
            set_bone_rot(a, "Chest", (16.0, s * 8.0, 0), f)
            set_bone_rot(a, "Head", (-34.0, s * 16.0, -s * 12.0), f)
            set_bone_rot(a, "UpperArm.L", (48.0, 0, -68.0), f)
            set_bone_rot(a, "UpperArm.R", (48.0, 0, 68.0), f)
            set_bone_rot(a, "Forearm.L", (34.0, 0, 16.0), f)
            set_bone_rot(a, "Forearm.R", (34.0, 0, -16.0), f)
            set_bone_rot(a, "Thigh.L", (52.0, 0, -10.0), f)
            set_bone_rot(a, "Thigh.R", (52.0, 0, 10.0), f)
            set_bone_rot(a, "Shin.L", (-72.0, 0, 0), f)
            set_bone_rot(a, "Shin.R", (-72.0, 0, 0), f)

    push_nla_action(arm, "Idle", anim_idle)
    push_nla_action(arm, "Walk", anim_walk)
    push_nla_action(arm, "Listen", anim_listen)
    push_nla_action(arm, "Chase", anim_chase)
    push_nla_action(arm, "Jumpscare", anim_jumpscare)
    export_entity("entity_001")


def create_tattered_ribbons(name: str, ribbon_defs: list, thickness: float = 0.008) -> bpy.types.Object:
    """
    Builds manifold, thin, billowing tattered cloth/smoke ribbons (no round octopus tubes!)
    with tapered sharp jagged tips and organic flutter curves for ENTITY-002 V3.
    Each ribbon_def: (control_points_xyz, widths_per_pt, twist_rad_per_pt)
    """
    bm = bmesh.new()
    for pts, widths, twists in ribbon_defs:
        # Interpolate smooth curved centerline with 12 segments
        samples = []
        n_seg = len(pts) - 1
        steps = 12
        for s in range(steps + 1):
            u = s / steps * n_seg
            idx = min(n_seg - 1, int(u))
            t = u - idx
            p0 = Vector(pts[idx])
            p1 = Vector(pts[idx + 1])
            pos = p0.lerp(p1, t)
            w = widths[idx] * (1.0 - t) + widths[idx + 1] * t
            tw = twists[idx] * (1.0 - t) + twists[idx + 1] * t
            # Organic fluttering wave ripple along the length
            flutter = math.sin(s * 0.95) * 0.022 * (s / steps)
            pos.x += flutter
            pos.y += math.cos(s * 0.75) * 0.028 * (s / steps)
            samples.append((pos, w, tw))

        # Build thin double-sided ribbon strip (rectangular cross-section tapering to sharp edge)
        rings = []
        for pos, w, tw in samples:
            side = Vector((math.cos(tw), math.sin(tw), 0.0)).normalized()
            nrm = Vector((-math.sin(tw), math.cos(tw), 0.0)).normalized()
            th = thickness * max(0.28, w / max(0.02, widths[0]))
            v_lf = bm.verts.new(pos - side * w - nrm * th)
            v_rf = bm.verts.new(pos + side * w - nrm * th)
            v_rb = bm.verts.new(pos + side * w + nrm * th)
            v_lb = bm.verts.new(pos - side * w + nrm * th)
            rings.append((v_lf, v_rf, v_rb, v_lb))

        for i in range(len(rings) - 1):
            r0 = rings[i]
            r1 = rings[i + 1]
            for j in range(4):
                jn = (j + 1) % 4
                bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
        # Cap ends cleanly
        bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
        bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


# ==============================================================================
# ENTITY-002: THE HOLLOW (V3 — Billowing Tattered Cloak Ribbons & Flared Elbows)
# Slender hooded shadow wraith, peaked hood over deep void, faceted diamond sigil,
# wide flat jagged wind-torn cloth shrouds (no round tentacles!) & flared shadow claws
# ==============================================================================
def build_entity_002() -> None:
    clear_scene()
    nodes = [
        ((0.0, 0.02, 1.16), (0.095, 0.072)),  # 0: Narrow Pelvis
        ((0.0, 0.04, 1.44), (0.068, 0.056)),  # 1: Ultra-Gaunt Waist
        ((0.0, 0.01, 1.72), (0.148, 0.096)),  # 2: Upper Chest / Mantle
        ((0.0, -0.02, 1.89), (0.118, 0.090)), # 3: Collar / Hood Base
        ((0.0, -0.05, 1.99), (0.068, 0.075)), # 4: Recessed Neck
        ((0.0, -0.06, 2.12), (0.135, 0.152)), # 5: Deep Hooded Cowl
        ((0.0, 0.03, 2.31), (0.068, 0.092)),  # 6: Sharp Peaked Hood Tip
    ]
    edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6)]

    # Slender spectral legs visible inside the tattered billowing cloak
    add_symmetric_chain(nodes, edges, 0, [
        ((0.095, 0.02, 1.06), (0.050, 0.052)),
        ((0.110, 0.01, 0.56), (0.030, 0.032)),
        ((0.105, 0.02, 0.08), (0.018, 0.022)),
    ])

    # Flared eerie bent elbows & wide gnarled shadow claws matching reference lineup!
    arms_r, arms_l = add_symmetric_chain(nodes, edges, 2, [
        ((0.23, -0.01, 1.73), (0.056, 0.052)),
        ((0.31, -0.02, 1.62), (0.044, 0.042)),
        ((0.40, 0.02, 1.24), (0.032, 0.032)),  # Bent outward elbow
        ((0.47, -0.09, 0.80), (0.024, 0.024)), # Forward reaching wrist
    ])
    for wrist_idx, sign in ((arms_r[-1], 1.0), (arms_l[-1], -1.0)):
        palm = len(nodes)
        nodes.append(((sign * 0.48, -0.11, 0.70), (0.032, 0.018)))
        edges.append((wrist_idx, palm))
        for f_off, f_len, f_fwd in ((-0.072, 0.34, -0.04), (-0.024, 0.42, -0.07), (0.024, 0.39, -0.06), (0.070, 0.30, -0.03)):
            k1 = len(nodes)
            nodes.append(((sign * (0.485 + f_off * 0.92), -0.13 + f_fwd * 0.5, 0.69 - f_len * 0.36), (0.012, 0.012)))
            edges.append((palm, k1))
            k2 = len(nodes)
            nodes.append(((sign * (0.505 + f_off * 1.25), -0.17 + f_fwd, 0.69 - f_len * 0.72), (0.0082, 0.0082)))
            edges.append((k1, k2))
            k3 = len(nodes)
            nodes.append(((sign * (0.455 + f_off * 0.85), -0.22 + f_fwd * 1.25, 0.69 - f_len), (0.0036, 0.0036)))
            edges.append((k2, k3))
        th = len(nodes)
        nodes.append(((sign * 0.40, -0.16, 0.54), (0.0052, 0.0052)))
        edges.append((palm, th))

    body = build_skin_mesh_from_graph("Hollow_Body", nodes, edges, subdiv=2, displace_strength=0.0, smooth_iters=1)
    sculpt_entity_002_anatomy(body)

    # Wide flat billowing tattered shadow cloak ribbons (tucked narrow INSIDE waist/shoulders, flaring wide below!)
    ribbon_defs = []
    for s in (-1.0, 1.0):
        # Outer sweeping cape wing
        ribbon_defs.append((
            [(s * 0.06, 0.05, 1.44), (s * 0.24, 0.10, 0.96), (s * 0.45, 0.20, 0.46), (s * 0.62, 0.30, 0.10)],
            [0.018, 0.105, 0.070, 0.006],
            [s * 0.25, s * 0.58, s * 0.90, s * 1.12],
        ))
        # Mid-front tattered skirt flap
        ribbon_defs.append((
            [(s * 0.05, 0.00, 1.38), (s * 0.17, 0.04, 0.88), (s * 0.30, 0.11, 0.38), (s * 0.40, 0.18, 0.08)],
            [0.016, 0.082, 0.050, 0.005],
            [s * 0.15, s * 0.40, s * 0.65, s * 0.82],
        ))
        # Back flowing shroud strip
        ribbon_defs.append((
            [(s * 0.04, 0.08, 1.44), (s * 0.14, 0.16, 0.92), (s * 0.24, 0.26, 0.42), (s * 0.30, 0.36, 0.12)],
            [0.016, 0.088, 0.052, 0.006],
            [s * -0.10, s * 0.18, s * 0.44, s * 0.60],
        ))
        # Short floating jagged hip wisp
        ribbon_defs.append((
            [(s * 0.06, 0.03, 1.34), (s * 0.22, 0.06, 0.98), (s * 0.34, 0.12, 0.66)],
            [0.014, 0.056, 0.005],
            [s * 0.35, s * 0.72, s * 1.00],
        ))
        # Spiky upper shoulder mantle shreds (tucked inside upper chest)
        ribbon_defs.append((
            [(s * 0.09, 0.02, 1.80), (s * 0.22, 0.07, 1.60), (s * 0.31, 0.14, 1.38)],
            [0.014, 0.030, 0.004],
            [s * 0.22, s * 0.55, s * 0.85],
        ))

    cloak_obj = create_tattered_ribbons("Hollow_CloakRibbons", ribbon_defs, thickness=0.008)

    # Record ribbon vertex indices before joining so weights lock 100% cleanly to Hips/Chest!
    body_vert_count = len(body.data.vertices)
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    cloak_obj.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    print(f"[SCULPT] entity_002 V3 verts={len(body.data.vertices)}, polys={len(body.data.polygons)} (body={body_vert_count}, cloak={len(body.data.vertices)-body_vert_count})")

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.05, island_margin=0.012)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()

    mat_002 = make_hollow_v2_mat("Mat_HollowVoid_V2")
    body.data.materials.append(mat_002)
    bake_pbr_maps(body, mat_002, "entity_002", size=1024, samples=8, normal_strength=1.35, metallic=0.02)

    best_y = -0.12
    best_d = 999.0
    for i in range(body_vert_count):
        v = body.data.vertices[i]
        if v.co.y < -0.02 and 2.04 < v.co.z < 2.18:
            d = v.co.x ** 2 + (v.co.z - 2.10) ** 2
            if d < best_d:
                best_d = d
                best_y = v.co.y
    sigil_y = best_y - 0.022
    print(f"[SIGIL] Hollow hood floor Y={best_y:.3f} -> sigil Y={sigil_y:.3f}")

    sigil_mat = make_emissive_mat("Mat_HollowSigil", (0.48, 0.88, 1.0), 8.5)
    sigil = create_diamond_sigil("Hollow_DiamondSigil", (0.0, sigil_y, 2.10), (0.025, 0.014, 0.058), sigil_mat)

    bones = [
        ("Hips", None, (0, 0.02, 1.16), (0, 0.04, 1.44), 0),
        ("Chest", "Hips", (0, 0.04, 1.44), (0, -0.02, 1.89), 0),
        ("Head", "Chest", (0, -0.02, 1.89), (0, -0.04, 2.32), 0),
        ("UpperArm.R", "Chest", (0.28, -0.01, 1.66), (0.40, 0.02, 1.24), 0),
        ("Forearm.R", "UpperArm.R", (0.40, 0.02, 1.24), (0.47, -0.09, 0.68), 0),
        ("UpperArm.L", "Chest", (-0.28, -0.01, 1.66), (-0.40, 0.02, 1.24), 0),
        ("Forearm.L", "UpperArm.L", (-0.40, 0.02, 1.24), (-0.47, -0.09, 0.68), 0),
    ]
    arm = create_armature("Armature_002", bones)

    def _mask_002(bname: str, p: Vector):
        ax = abs(p.x)
        if bname in ("UpperArm.L", "UpperArm.R", "Forearm.L", "Forearm.R"):
            if ax < 0.28:
                return None
            if bname.startswith("Forearm") and p.z < 1.22:
                return 0.35
            return 0.85
        if bname == "Head":
            if p.z < 1.82:
                return None
            return 0.55
        if bname == "Hips" and p.z < 1.24 and ax <= 0.28:
            return 0.12
        return 1.0

    # Bind body via clean segment distance, then override ALL cloak ribbon vertices directly
    # so zero billowing shroud vertices can EVER be grabbed by swinging arms!
    bind_entity_weights_by_segment(body, arm, custom_mask_fn=_mask_002)
    vg_hips = body.vertex_groups["Hips"]
    vg_chest = body.vertex_groups["Chest"]
    all_vgs = list(body.vertex_groups)
    for i in range(body_vert_count, len(body.data.vertices)):
        p = body.data.vertices[i].co
        for vg in all_vgs:
            vg.remove([i])
        if p.z >= 1.50:
            vg_chest.add([i], 1.0, "REPLACE")
        elif p.z >= 1.26:
            t = (p.z - 1.26) / 0.24
            vg_chest.add([i], t, "REPLACE")
            vg_hips.add([i], 1.0 - t, "REPLACE")
        else:
            vg_hips.add([i], 1.0, "REPLACE")

    bind_accessory_to_bone(sigil, arm, "Head")

    def anim_stealth(a):
        # Uncanny silent levitation & slow unnatural head-cocking stare
        for f, s, h in ((1, 0.0, 0.0), (35, 1.0, 0.4), (70, 0.0, 1.0), (105, -1.0, -0.5), (140, 0.0, 0.0)):
            set_bone_loc(a, "Hips", (0, 0, 0.05 + s * 0.04), f)
            set_bone_rot(a, "Chest", (4.0, s * 4.0, 0), f)
            set_bone_rot(a, "Head", (3.0, -s * 10.0, h * 22.0), f)
            set_bone_rot(a, "UpperArm.L", (6.0 + s * 4.0, 0, -10.0), f)
            set_bone_rot(a, "UpperArm.R", (6.0 - s * 4.0, 0, 10.0), f)
            set_bone_rot(a, "Forearm.L", (14.0, 0, 0), f)
            set_bone_rot(a, "Forearm.R", (14.0, 0, 0), f)

    def anim_jumpscare(a):
        for f, s in ((1, 0.0), (4, 1.0), (7, -1.0), (10, 1.0), (13, -1.0), (16, 0.0)):
            set_bone_loc(a, "Hips", (0, -0.20, -0.12), f)
            set_bone_rot(a, "Chest", (20.0, 0, s * 8.0), f)
            set_bone_rot(a, "Head", (-18.0, s * 16.0, -s * 14.0), f)
            set_bone_rot(a, "UpperArm.L", (46.0, 0, -68.0), f)
            set_bone_rot(a, "UpperArm.R", (46.0, 0, 68.0), f)
            set_bone_rot(a, "Forearm.L", (32.0, 0, 16.0), f)
            set_bone_rot(a, "Forearm.R", (32.0, 0, -16.0), f)

    push_nla_action(arm, "Stealth", anim_stealth)
    push_nla_action(arm, "Jumpscare", anim_jumpscare)
    export_entity("entity_002")


# ==============================================================================
# ENTITY-003: THE MUTANT (V3 — Muscular Low Crouch + 4 Clawed Dorsal Limbs)
# Wide crouching muscular digitigrade beast: massive clawed front arms +
# 4 angular arching dorsal spider limbs EACH ending in 3 splayed clawed fingers!
# ==============================================================================
def build_entity_003() -> None:
    clear_scene()
    nodes = [
        ((0.0, 0.18, 0.78), (0.145, 0.118)),  # 0: Low Wide Pelvis (Root)
        ((0.0, 0.04, 1.04), (0.195, 0.158)),  # 1: Thick Spine / Ribcage
        ((0.0, -0.15, 1.28), (0.245, 0.188)), # 2: Massive Hunched Muscular Shoulders
        ((0.0, -0.31, 1.33), (0.095, 0.088)), # 3: Thick Forward Craning Neck
        ((0.0, -0.43, 1.32), (0.142, 0.162)), # 4: Larger Predatory Cranium
        ((0.0, -0.50, 1.20), (0.072, 0.092)), # 5: Gaunt Snarling Jaw
    ]
    edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5)]

    # Wide-stance powerful muscular digitigrade legs + BIG splayed 3-toed clawed feet
    legs_r, legs_l = add_symmetric_chain(nodes, edges, 0, [
        ((0.21, 0.14, 0.76), (0.125, 0.120)), # Thick muscular hip
        ((0.36, -0.12, 0.52), (0.088, 0.092)),# Wide crouched knee
        ((0.38, 0.14, 0.25), (0.060, 0.066)), # Elevated muscular hock
        ((0.39, 0.02, 0.09), (0.052, 0.056)), # Strong ankle
    ])
    for foot_idx, sign in ((legs_r[-1], 1.0), (legs_l[-1], -1.0)):
        heel = len(nodes)
        nodes.append(((sign * 0.39, 0.16, 0.038), (0.032, 0.026)))
        edges.append((foot_idx, heel))
        for toe_x, toe_y in ((-0.095, -0.20), (0.0, -0.27), (0.095, -0.19)):
            t1 = len(nodes)
            nodes.append(((sign * (0.39 + toe_x * 0.58), toe_y * 0.50, 0.035), (0.026, 0.020)))
            edges.append((foot_idx, t1))
            t2 = len(nodes)
            nodes.append(((sign * (0.39 + toe_x), toe_y, 0.016), (0.010, 0.008)))
            edges.append((t1, t2))

    # 2 Heavily muscled wide front clawed arms + LARGE splayed predatory hands
    f_r, f_l = add_symmetric_chain(nodes, edges, 2, [
        ((0.32, -0.18, 1.24), (0.114, 0.106)), # Bulky deltoid
        ((0.46, -0.24, 0.92), (0.088, 0.086)), # Thick elbow/bicep
        ((0.54, -0.36, 0.54), (0.060, 0.058)), # Muscular forearm/wrist
    ])
    for wrist_idx, sign in ((f_r[-1], 1.0), (f_l[-1], -1.0)):
        palm = len(nodes)
        nodes.append(((sign * 0.56, -0.40, 0.44), (0.054, 0.030)))
        edges.append((wrist_idx, palm))
        for f_off, f_len, f_fwd in ((-0.092, 0.34, -0.07), (-0.030, 0.42, -0.10), (0.032, 0.39, -0.09), (0.088, 0.30, -0.05)):
            k1 = len(nodes)
            nodes.append(((sign * (0.57 + f_off * 0.92), -0.42 + f_fwd * 0.5, 0.43 - f_len * 0.38), (0.020, 0.017)))
            edges.append((palm, k1))
            k2 = len(nodes)
            nodes.append(((sign * (0.59 + f_off * 1.20), -0.47 + f_fwd, 0.43 - f_len * 0.72), (0.013, 0.012)))
            edges.append((k1, k2))
            k3 = len(nodes)
            nodes.append(((sign * (0.54 + f_off * 0.85), -0.52 + f_fwd * 1.2, 0.43 - f_len), (0.0052, 0.0052)))
            edges.append((k2, k3))
        th1 = len(nodes)
        nodes.append(((sign * 0.47, -0.43, 0.36), (0.016, 0.014)))
        edges.append((palm, th1))
        th2 = len(nodes)
        nodes.append(((sign * 0.43, -0.49, 0.24), (0.0058, 0.0058)))
        edges.append((th1, th2))

    # 4 Muscular Dorsal Spider Limbs EACH ending in a 3-fingered clawed hand (matching lineup!)
    top_r, top_l = add_symmetric_chain(nodes, edges, 2, [
        ((0.20, 0.08, 1.50), (0.068, 0.066)),
        ((0.38, 0.16, 1.90), (0.048, 0.048)),
        ((0.72, 0.06, 1.84), (0.040, 0.040)),
        ((0.92, -0.12, 1.42), (0.028, 0.028)),
        ((0.88, -0.22, 1.12), (0.024, 0.020)), # Dorsal wrist/palm
    ])
    for w_idx, sign in ((top_r[-1], 1.0), (top_l[-1], -1.0)):
        for dx_o, dy_o, dz_l in ((-0.045, -0.04, 0.17), (0.0, -0.07, 0.22), (0.045, -0.03, 0.16)):
            c1 = len(nodes)
            nodes.append(((sign * (0.88 + dx_o), -0.24 + dy_o * 0.5, 1.10 - dz_l * 0.48), (0.011, 0.010)))
            edges.append((w_idx, c1))
            c2 = len(nodes)
            nodes.append(((sign * (0.84 + dx_o * 0.8), -0.27 + dy_o, 1.10 - dz_l), (0.0040, 0.0040)))
            edges.append((c1, c2))

    low_r, low_l = add_symmetric_chain(nodes, edges, 1, [
        ((0.22, 0.14, 1.28), (0.062, 0.060)),
        ((0.44, 0.18, 1.56), (0.044, 0.044)),
        ((0.76, 0.08, 1.48), (0.036, 0.036)),
        ((0.95, -0.10, 1.06), (0.025, 0.025)),
        ((0.92, -0.20, 0.78), (0.022, 0.018)), # Dorsal wrist/palm
    ])
    for w_idx, sign in ((low_r[-1], 1.0), (low_l[-1], -1.0)):
        for dx_o, dy_o, dz_l in ((-0.042, -0.04, 0.16), (0.0, -0.07, 0.21), (0.042, -0.03, 0.15)):
            c1 = len(nodes)
            nodes.append(((sign * (0.92 + dx_o), -0.22 + dy_o * 0.5, 0.76 - dz_l * 0.48), (0.010, 0.009)))
            edges.append((w_idx, c1))
            c2 = len(nodes)
            nodes.append(((sign * (0.88 + dx_o * 0.8), -0.25 + dy_o, 0.76 - dz_l), (0.0038, 0.0038)))
            edges.append((c1, c2))

    body = build_skin_mesh_from_graph("Mutant_Body", nodes, edges, subdiv=2, displace_strength=0.0, smooth_iters=1)
    sculpt_entity_003_anatomy(body)
    print(f"[SCULPT] entity_003 V3 verts={len(body.data.vertices)}, polys={len(body.data.polygons)}")

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.05, island_margin=0.012)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()

    mat_003 = make_mutant_v2_mat("Mat_MutantChitin_V2")
    body.data.materials.append(mat_003)
    bake_pbr_maps(body, mat_003, "entity_003", size=1024, samples=8, normal_strength=1.42, metallic=0.06)

    def _find_mutant_socket_y(tx: float, tz: float) -> float:
        best_y = -0.46
        best_d = 999.0
        for v in body.data.vertices:
            if v.co.y < -0.34 and v.co.z > 1.20:
                d = (v.co.x - tx) ** 2 + (v.co.z - tz) ** 2
                if d < best_d:
                    best_d = d
                    best_y = v.co.y
        return best_y

    eye_ly = _find_mutant_socket_y(-0.056, 1.325) - 0.002
    eye_ry = _find_mutant_socket_y(0.056, 1.325) - 0.002
    print(f"[EYES] Mutant recessed socket Y: L={eye_ly:.3f}, R={eye_ry:.3f}")
    eye_mat = make_emissive_mat("Mat_MutantBlueEyes", (0.22, 0.78, 1.0), 8.2)
    eye_l = create_eye_sphere("Mutant_Eye_L", (-0.056, eye_ly, 1.325), (0.018, 0.014, 0.016), eye_mat)
    eye_r = create_eye_sphere("Mutant_Eye_R", (0.056, eye_ry, 1.325), (0.018, 0.014, 0.016), eye_mat)

    bones = [
        ("Hips", None, (0, 0.18, 0.78), (0, 0.04, 1.04), 0),
        ("Chest", "Hips", (0, 0.04, 1.04), (0, -0.15, 1.30), 0),
        ("Head", "Chest", (0, -0.15, 1.30), (0, -0.47, 1.32), 0),
        ("FrontArm.R", "Chest", (0.32, -0.18, 1.24), (0.46, -0.24, 0.92), 0),
        ("FrontFore.R", "FrontArm.R", (0.46, -0.24, 0.92), (0.54, -0.38, 0.40), 0),
        ("FrontArm.L", "Chest", (-0.32, -0.18, 1.24), (-0.46, -0.24, 0.92), 0),
        ("FrontFore.L", "FrontArm.L", (-0.46, -0.24, 0.92), (-0.54, -0.38, 0.40), 0),
        ("DorsalTop.R", "Chest", (0.20, 0.08, 1.50), (0.82, -0.02, 1.76), 0),
        ("DorsalTop.L", "Chest", (-0.20, 0.08, 1.50), (-0.82, -0.02, 1.76), 0),
        ("DorsalLow.R", "Chest", (0.22, 0.14, 1.28), (0.86, 0.00, 1.40), 0),
        ("DorsalLow.L", "Chest", (-0.22, 0.14, 1.28), (-0.86, 0.00, 1.40), 0),
    ]
    arm = create_armature("Armature_003", bones)

    def _poly_dist(p: Vector, pts: list) -> float:
        best = 999.0
        for i in range(len(pts) - 1):
            a = Vector(pts[i])
            b = Vector(pts[i + 1])
            ab = b - a
            l2 = ab.length_squared
            t = 0.0 if l2 < 1e-8 else max(0.0, min(1.0, (p - a).dot(ab) / l2))
            d = (p - (a + ab * t)).length
            if d < best:
                best = d
        return best

    _top_pts = [(0.20, 0.08, 1.50), (0.38, 0.16, 1.90), (0.72, 0.06, 1.84), (0.92, -0.12, 1.42), (0.88, -0.22, 1.12), (0.84, -0.29, 0.88)]
    _low_pts = [(0.22, 0.14, 1.28), (0.44, 0.18, 1.56), (0.76, 0.08, 1.48), (0.95, -0.10, 1.06), (0.92, -0.20, 0.78), (0.88, -0.27, 0.55)]

    def _mask_003(bname: str, p: Vector):
        ax = abs(p.x)
        # Lock ONLY actual feet/toes (y > -0.32) to Hips — NEVER trap front hand fingertips (y <= -0.32)!
        if p.z < 0.14 and p.y > -0.32 and ax < 0.48:
            return 0.05 if bname == "Hips" else None

        mp = Vector((ax, p.y, p.z))
        if bname in ("DorsalTop.L", "DorsalTop.R", "DorsalLow.L", "DorsalLow.R"):
            if ax < 0.16 or p.y < -0.44:
                return None
            if p.z < 0.90 and ax < 0.56:
                return None  # protect wider hind legs & thighs
            if p.z < 0.54 and ax < 0.72:
                return None  # never steal front hands
            dt = _poly_dist(mp, _top_pts)
            dl = _poly_dist(mp, _low_pts)
            is_top = bname.startswith("DorsalTop")
            if is_top and dl < dt:
                return None
            if (not is_top) and dt <= dl:
                return None
            return 0.16 if ax > 0.30 else 0.75
        if bname in ("FrontArm.L", "FrontArm.R", "FrontFore.L", "FrontFore.R"):
            if ax > 0.74 or p.y > -0.06 or ax < 0.22 or p.z > 1.44:
                return None
            if p.z < 0.82 and p.y > -0.22 and ax < 0.44:
                return None  # protect crouched hind knees cleanly without clipping inner elbows!
            if p.z < 0.34 and p.y > -0.32:
                return None  # protect feet & ankles
            if bname.startswith("FrontFore") and p.z < 0.68 and ax > 0.36:
                return 0.22
            return 0.68
        if bname == "Head":
            if p.y > -0.26:
                return None
            return 0.45
        if bname == "Hips" and p.z < 0.86 and ax < 0.46 and p.y > -0.30:
            return 0.22
        return 1.0

    bind_entity_weights_by_segment(body, arm, custom_mask_fn=_mask_003)
    bind_accessory_to_bone(eye_l, arm, "Head")
    bind_accessory_to_bone(eye_r, arm, "Head")

    def anim_idle(a):
        # Predatory crouched breath, head scanning, staggered 4 dorsal spider-limb twitch
        for f, s in ((1, 0.0), (20, 1.0), (40, 0.0), (60, -1.0), (80, 0.0)):
            set_bone_loc(a, "Hips", (0, 0, s * 0.03), f)
            set_bone_rot(a, "Chest", (8.0 + s * 4.0, s * 4.0, 0), f)
            set_bone_rot(a, "Head", (-6.0 + s * 6.0, s * 16.0, s * 5.0), f)
            set_bone_rot(a, "FrontArm.L", (14.0 + s * 6.0, 0, -12.0), f)
            set_bone_rot(a, "FrontArm.R", (14.0 - s * 6.0, 0, 12.0), f)
            set_bone_rot(a, "FrontFore.L", (18.0, 0, 0), f)
            set_bone_rot(a, "FrontFore.R", (18.0, 0, 0), f)
            set_bone_rot(a, "DorsalTop.L", (s * 12.0, 0, -s * 10.0), f)
            set_bone_rot(a, "DorsalTop.R", (-s * 12.0, 0, s * 10.0), f)
            set_bone_rot(a, "DorsalLow.L", (-s * 14.0, 0, -s * 8.0), f)
            set_bone_rot(a, "DorsalLow.R", (s * 14.0, 0, s * 8.0), f)

    def anim_climb(a):
        # Fast 6-limbed ceiling/vent scramble, reaching wide & outward
        for f, s in ((1, 1.0), (7, 0.0), (13, -1.0), (19, 0.0), (25, 1.0)):
            set_bone_rot(a, "Chest", (12.0, s * 10.0, 0), f)
            set_bone_rot(a, "Head", (-18.0, -s * 12.0, 0), f)
            set_bone_rot(a, "FrontArm.L", (24.0 * s + 18.0, 0, -18.0), f)
            set_bone_rot(a, "FrontArm.R", (-24.0 * s + 18.0, 0, 18.0), f)
            set_bone_rot(a, "FrontFore.L", (20.0, 0, 0), f)
            set_bone_rot(a, "FrontFore.R", (20.0, 0, 0), f)
            set_bone_rot(a, "DorsalTop.L", (24.0 * s, 0, -14.0), f)
            set_bone_rot(a, "DorsalTop.R", (-24.0 * s, 0, 14.0), f)
            set_bone_rot(a, "DorsalLow.L", (-24.0 * s, 0, -12.0), f)
            set_bone_rot(a, "DorsalLow.R", (24.0 * s, 0, 12.0), f)

    def anim_jumpscare(a):
        # Ferocious 6-limbed wide pounce forward
        for f, s in ((1, 0.0), (4, 1.0), (7, -1.0), (10, 1.0), (13, -1.0), (16, 0.0)):
            set_bone_loc(a, "Hips", (0, -0.22, 0.06), f)
            set_bone_rot(a, "Chest", (22.0, s * 10.0, 0), f)
            set_bone_rot(a, "Head", (-20.0, s * 16.0, -s * 12.0), f)
            set_bone_rot(a, "FrontArm.L", (46.0, 0, -68.0), f)
            set_bone_rot(a, "FrontArm.R", (46.0, 0, 68.0), f)
            set_bone_rot(a, "FrontFore.L", (32.0, 0, 16.0), f)
            set_bone_rot(a, "FrontFore.R", (32.0, 0, -16.0), f)
            set_bone_rot(a, "DorsalTop.L", (34.0, 0, -36.0), f)
            set_bone_rot(a, "DorsalTop.R", (34.0, 0, 36.0), f)

    push_nla_action(arm, "Idle", anim_idle)
    push_nla_action(arm, "Climb", anim_climb)
    push_nla_action(arm, "Jumpscare", anim_jumpscare)
    export_entity("entity_003")


if __name__ == "__main__":
    only = None
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        if "--only" in args:
            i = args.index("--only")
            if i + 1 < len(args):
                only = args[i + 1].strip().lower()

    if only in (None, "entity_001", "001"):
        build_entity_001()
    if only in (None, "entity_002", "002"):
        build_entity_002()
    if only in (None, "entity_003", "003"):
        build_entity_003()
    print(f"=== BUILT & EXPORTED ({only or 'ALL 3 ENTITIES'}) SUCCESSFULLY ===")

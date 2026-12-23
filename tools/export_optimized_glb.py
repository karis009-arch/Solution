"""
Exports Web/Mobile-optimized .glb files from the high-poly .blend sources WITHOUT
overwriting the .blend files (so high-poly sculpting sources stay 100% intact!).

Applies non-destructive DECIMATE (COLLAPSE) preserving UVs, vertex groups (skinning),
baked 1024x1024 PBR textures, and all 16 skeletal animation clips.

Run via:
  "D:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python-exit-code 1 --python tools/export_optimized_glb.py
"""

import os
import bpy

PROJECT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MODELS_DIR = os.path.join(PROJECT_DIR, "assets", "models")
BLEND_DIR = os.path.join(MODELS_DIR, "blender")

TARGETS = [
    ("entity_001", "Distorted_Body", 0.26),
    ("entity_002", "Hollow_Body",    0.28),
    ("entity_003", "Mutant_Body",    0.24),
]

for eid, body_name, ratio in TARGETS:
    blend_path = os.path.join(BLEND_DIR, f"{eid}.blend")
    glb_path = os.path.join(MODELS_DIR, f"{eid}.glb")
    old_mb = os.path.getsize(glb_path) / (1024 * 1024) if os.path.exists(glb_path) else 0.0

    bpy.ops.wm.open_mainfile(filepath=blend_path)
    body = bpy.data.objects.get(body_name)
    if body is None:
        raise RuntimeError(f"Missing {body_name} in {blend_path}")

    v_before = len(body.data.vertices)
    p_before = len(body.data.polygons)

    # Temporarily switch to REST pose and put DECIMATE BEFORE Armature modifier so weights stay clean!
    arm_obj = body.parent
    if arm_obj and arm_obj.type == "ARMATURE":
        arm_obj.data.pose_position = "REST"

    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body

    dec = body.modifiers.new("WebDecimate", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = ratio
    dec.use_collapse_triangulate = False

    # Move DECIMATE above Armature modifier before applying (Blender 5.3 compatible)
    bpy.ops.object.modifier_move_to_index(modifier=dec.name, index=0)
    bpy.ops.object.modifier_apply(modifier=dec.name)
    body.data.validate(verbose=False)

    v_after = len(body.data.vertices)
    p_after = len(body.data.polygons)

    if arm_obj and arm_obj.type == "ARMATURE":
        arm_obj.data.pose_position = "POSE"

    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_nla_strips=True,
        export_apply=False,
    )
    new_mb = os.path.getsize(glb_path) / (1024 * 1024)
    print(f"[OPTIMIZED] {eid}: verts {v_before} -> {v_after} ({v_after/v_before*100:.0f}%), polys {p_before} -> {p_after}, GLB {old_mb:.2f} MB -> {new_mb:.2f} MB")

print("=== ALL 3 OPTIMIZED GLBS EXPORTED (.blend sources untouched!) ===")

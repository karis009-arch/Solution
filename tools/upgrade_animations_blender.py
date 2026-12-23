"""
Upgrades skeletal animations inside existing SECTOR-07 .blend files WITHOUT modifying
their sculpted meshes, UVs, or baked 1024x1024 PBR textures — then re-exports .glb.

Adds real 3D horror animation principles:
  - Weight shift (X sway, pelvic roll, contrapposto Y twist, double-bounce Z)
  - Overlapping action / follow-through (Spine -> Chest -> Head -> Arm -> Forearm phase lag)
  - Asymmetric uncanny stillness + sudden sharp snap-twitches
  - Anticipation recoil -> explosive lunge -> trembling claw-rake Jumpscares
  - Alternating 6-limbed arachnid tripod gait for ENTITY-003

Run via:
  "D:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python-exit-code 1 --python tools/upgrade_animations_blender.py
"""

import math
import os
import sys
import bpy
from mathutils import Vector

PROJECT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MODELS_DIR = os.path.join(PROJECT_DIR, "assets", "models")
BLEND_DIR = os.path.join(MODELS_DIR, "blender")


def clear_all_animations(arm_obj: bpy.types.Object) -> None:
    if arm_obj.animation_data:
        for tr in list(arm_obj.animation_data.nla_tracks):
            arm_obj.animation_data.nla_tracks.remove(tr)
        arm_obj.animation_data.action = None
    for act in list(bpy.data.actions):
        if act.users == 0:
            bpy.data.actions.remove(act)


def set_bezier_auto(action: bpy.types.Action, linear_ranges: dict = None) -> None:
    """Applies smooth AUTO_CLAMPED Bezier handles (or sharp LINEAR for snap-twitches)."""
    fcurves = []
    if hasattr(action, "fcurves"):
        fcurves = list(action.fcurves)
    if hasattr(action, "layers"):
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    fcurves.extend(bag.fcurves)
    seen = set()
    for fc in fcurves:
        if id(fc) in seen:
            continue
        seen.add(id(fc))
        for kp in fc.keyframe_points:
            kp.interpolation = "BEZIER"
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"
            if linear_ranges:
                f = kp.co[0]
                for (f0, f1) in linear_ranges.get("snaps", []):
                    if f0 <= f <= f1:
                        kp.interpolation = "LINEAR"
                        break


def set_rot(arm_obj: bpy.types.Object, bone: str, deg_xyz: tuple, frame: int) -> None:
    pb = arm_obj.pose.bones.get(bone)
    if pb:
        pb.rotation_euler = tuple(math.radians(a) for a in deg_xyz)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)


def set_loc(arm_obj: bpy.types.Object, bone: str, loc_xyz: tuple, frame: int) -> None:
    pb = arm_obj.pose.bones.get(bone)
    if pb:
        pb.location = Vector(loc_xyz)
        pb.keyframe_insert(data_path="location", frame=frame)


def push_clip(arm_obj: bpy.types.Object, clip_name: str, keyframe_fn, snaps: list = None) -> None:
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
    set_bezier_auto(action, {"snaps": snaps} if snaps else None)

    for pb in arm_obj.pose.bones:
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
    bpy.ops.object.mode_set(mode="OBJECT")

    track = arm_obj.animation_data.nla_tracks.new()
    track.name = clip_name
    strip = track.strips.new(clip_name, 1, action)
    if hasattr(strip, "action_slot") and hasattr(action, "slots") and len(action.slots) > 0:
        strip.action_slot = action.slots[0]
    strip.extrapolation = "NOTHING"
    arm_obj.animation_data.action = None


def save_and_export(entity_id: str) -> None:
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
    print(f"[ANIM-OK] Saved & exported {entity_id} -> {glb_path}")


# ==============================================================================
# ENTITY-001: THE DISTORTED — Weight-shifted stalk, snap-twitch, visceral lunge
# ==============================================================================
def upgrade_entity_001() -> None:
    bpy.ops.wm.open_mainfile(filepath=os.path.join(BLEND_DIR, "entity_001.blend"))
    bpy.context.scene.render.fps = 24
    arm = bpy.data.objects["Armature_001"]
    clear_all_animations(arm)

    # Fix finger/thumb weight leak onto Shin/Thigh!
    # In entity_001 V3, legs/toes sit at |x| <= 0.33 while arms/palms/fingers/thumbs sit at |x| >= 0.40.
    body = bpy.data.objects.get("Distorted_Body")
    if body:
        vgs = {n: body.vertex_groups[n] for n in body.vertex_groups.keys()}
        fixed_fingers = 0
        fixed_legs = 0
        for v in body.data.vertices:
            p = v.co
            ax = abs(p.x)
            side = "L" if p.x < 0.0 else "R"
            if ax >= 0.36 and p.z < 2.26:
                # Pure arm / hand / finger / thumb vertex -> 100% locked to same-side arm bones!
                for vg in vgs.values():
                    vg.remove([v.index])
                t_up = max(0.0, min(1.0, (p.z - 1.38) / 0.20))
                if t_up >= 0.99:
                    vgs[f"UpperArm.{side}"].add([v.index], 1.0, "REPLACE")
                elif t_up <= 0.01:
                    vgs[f"Forearm.{side}"].add([v.index], 1.0, "REPLACE")
                else:
                    vgs[f"UpperArm.{side}"].add([v.index], t_up, "REPLACE")
                    vgs[f"Forearm.{side}"].add([v.index], 1.0 - t_up, "REPLACE")
                fixed_fingers += 1
            elif ax < 0.36 and p.z < 1.36:
                # Pure leg / ankle / toe vertex -> strip any stray arm/forearm leak
                for arm_bn in ("UpperArm.L", "UpperArm.R", "Forearm.L", "Forearm.R"):
                    if arm_bn in vgs:
                        vgs[arm_bn].remove([v.index])
                fixed_legs += 1
        print(f"[WEIGHT-CLEAN] entity_001 locked arm/finger verts={fixed_fingers}, cleaned leg verts={fixed_legs}")

    def anim_idle(a):
        # Smooth, heavy, continuous periodic breathing + swaying (zero jerky snaps or loop hitch!)
        steps = 24
        dur = 96
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            br = math.sin(t)
            sw = math.sin(t - 0.6)
            sub = math.sin(2.0 * t + 0.5) * 0.30
            set_loc(a, "Hips", (sw * 0.036, math.sin(t) * 0.012, br * 0.018 - 0.015), f)
            set_rot(a, "Hips", (1.5 + br * 1.5, sw * 2.6, -sw * 2.0), f)
            set_rot(a, "Spine", (5.5 + br * 3.8 + sub * 1.2, -sw * 3.4, sw * 2.4), f)
            set_rot(a, "Chest", (6.0 + br * 4.4, -sw * 4.6, -sw * 1.8 + sub * 1.6), f)
            # Slow eerie creeping head drift lagging naturally behind chest
            head_lag = math.sin(t - 1.15)
            set_rot(a, "Head", (6.0 + head_lag * 5.0 + sub * 2.5, head_lag * 14.0, 10.0 + math.sin(t * 2.0 - 0.4) * 5.0), f)
            set_rot(a, "UpperArm.L", (5.5 + math.sin(t - 0.5) * 5.0, -sw * 3.0, -9.0 - br * 2.0), f)
            set_rot(a, "UpperArm.R", (7.5 + math.sin(t - 1.8) * 5.0, sw * 3.0, 9.5 + br * 2.0), f)
            set_rot(a, "Forearm.L", (10.0 + math.sin(t - 1.1) * 6.0, 0.0, 2.5), f)
            set_rot(a, "Forearm.R", (12.0 + math.sin(t - 2.3) * 6.0, 0.0, -2.5), f)
            set_rot(a, "Thigh.L", (2.5 + br * 1.2, 0.0, -1.5 + sw * 1.6), f)
            set_rot(a, "Thigh.R", (2.5 + br * 1.2, 0.0, 1.5 + sw * 1.6), f)
            set_rot(a, "Shin.L", (-4.5 - br * 1.5, 0.0, 0.0), f)
            set_rot(a, "Shin.R", (-4.5 - br * 1.5, 0.0, 0.0), f)

    def anim_walk(a):
        # Silky periodic stalking stride: continuous X sway, double-bounce, contrapposto, forearm drag
        steps = 16
        dur = 48
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            s = math.sin(t)
            c = math.cos(t)
            bob = -0.055 + math.cos(2.0 * t) * 0.042
            set_loc(a, "Hips", (c * 0.058, 0.0, bob), f)
            set_rot(a, "Hips", (4.0, s * 8.5, -c * 4.5), f)
            set_rot(a, "Spine", (14.0 + math.cos(2.0 * t - 0.5) * 2.5, -s * 7.0, c * 3.5), f)
            set_rot(a, "Chest", (11.0 + math.cos(2.0 * t - 0.9) * 2.5, -s * 9.0, c * 2.5), f)
            set_rot(a, "Head", (-13.0 + math.cos(2.0 * t - 1.3) * 2.5, math.sin(t - 0.6) * 9.0, 10.0 - c * 4.5), f)
            set_rot(a, "UpperArm.L", (-20.0 * s + 15.0, 0.0, -9.5 - max(0.0, -s) * 3.5), f)
            set_rot(a, "UpperArm.R", (20.0 * s + 15.0, 0.0, 9.5 + max(0.0, s) * 3.5), f)
            set_rot(a, "Forearm.L", (16.0 - math.sin(t - 0.7) * 14.0, 0.0, 0.0), f)
            set_rot(a, "Forearm.R", (16.0 + math.sin(t - 0.7) * 14.0, 0.0, 0.0), f)
            set_rot(a, "Thigh.L", (26.0 * s + 9.0, 0.0, -2.0), f)
            set_rot(a, "Thigh.R", (-26.0 * s + 9.0, 0.0, 2.0), f)
            set_rot(a, "Shin.L", (-18.0 - 18.0 * max(0.0, math.sin(t - 0.9)), 0.0, 0.0), f)
            set_rot(a, "Shin.R", (-18.0 - 18.0 * max(0.0, -math.sin(t - 0.9)), 0.0, 0.0), f)

    def anim_listen(a):
        # Smooth ominous head-cock & lean-in (zero jarring jump cut!)
        steps = 18
        dur = 72
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            lk = 0.5 - 0.5 * math.cos(t)
            tr = math.sin(t * 4.0) * 0.12 * lk
            set_loc(a, "Hips", (-lk * 0.030, -lk * 0.032, -lk * 0.015), f)
            set_rot(a, "Hips", (-lk * 2.5, lk * 4.5, lk * 2.0), f)
            set_rot(a, "Spine", (-4.5 * lk, lk * 7.5, -lk * 5.0), f)
            set_rot(a, "Chest", (-3.5 * lk, lk * 10.0, -lk * 6.5), f)
            set_rot(a, "Head", (-9.0 * lk + tr * 8.0, lk * 24.0, lk * 32.0 + tr * 10.0), f)
            set_rot(a, "UpperArm.L", (10.0 * lk, 0.0, -12.0 * lk - 6.0), f)
            set_rot(a, "UpperArm.R", (8.0 * lk, 0.0, 15.0 * lk + 6.0), f)
            set_rot(a, "Forearm.L", (18.0 * lk, 0.0, 5.0 * lk), f)
            set_rot(a, "Forearm.R", (13.0 * lk, 0.0, -6.0 * lk), f)

    def anim_chase(a):
        # Smooth high-energy feral sprint with exact 2π periodicity
        steps = 12
        dur = 20
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            s = math.sin(t)
            c = math.cos(t)
            bob = -0.10 + math.cos(2.0 * t) * 0.10
            set_loc(a, "Hips", (c * 0.068, -0.04, bob), f)
            set_rot(a, "Hips", (12.0, s * 13.0, -c * 5.5), f)
            set_rot(a, "Spine", (24.0 + math.cos(2.0 * t - 0.4) * 3.5, -s * 11.0, c * 4.5), f)
            set_rot(a, "Chest", (16.0 + math.cos(2.0 * t - 0.8) * 3.5, -s * 13.0, c * 3.5), f)
            set_rot(a, "Head", (-30.0 - math.cos(2.0 * t - 1.1) * 3.5, math.sin(t - 0.5) * 14.0, 5.0 - c * 8.0), f)
            set_rot(a, "UpperArm.L", (-36.0 * s + 20.0, 0.0, -16.0 - abs(s) * 5.0), f)
            set_rot(a, "UpperArm.R", (36.0 * s + 20.0, 0.0, 16.0 + abs(s) * 5.0), f)
            set_rot(a, "Forearm.L", (26.0 - math.sin(t - 0.65) * 20.0, 0.0, 7.0), f)
            set_rot(a, "Forearm.R", (26.0 + math.sin(t - 0.65) * 20.0, 0.0, -7.0), f)
            set_rot(a, "Thigh.L", (44.0 * s + 14.0, 0.0, -4.0), f)
            set_rot(a, "Thigh.R", (-44.0 * s + 14.0, 0.0, 4.0), f)
            set_rot(a, "Shin.L", (-24.0 - 34.0 * max(0.0, math.sin(t - 0.9)), 0.0, 0.0), f)
            set_rot(a, "Shin.R", (-24.0 - 34.0 * max(0.0, -math.sin(t - 0.9)), 0.0, 0.0), f)

    def anim_loom(a):
        # Doorway Looming: stands ominously tall filling frame, long arms bracing wide doorframe edges!
        steps = 20
        dur = 80
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            br = math.sin(t)
            sw = math.sin(t - 0.7)
            set_loc(a, "Hips", (sw * 0.024, -0.04, 0.04 + br * 0.014), f)
            set_rot(a, "Hips", (-2.0, sw * 2.0, -sw * 1.5), f)
            set_rot(a, "Spine", (8.0 + br * 3.0, -sw * 2.5, sw * 2.0), f)
            set_rot(a, "Chest", (10.0 + br * 3.5, -sw * 3.5, -sw * 1.5), f)
            set_rot(a, "Head", (12.0 + math.sin(t - 1.1) * 4.0, math.sin(t - 0.8) * 10.0, 6.0 + sw * 6.0), f)
            # Arms raised wide to grip/brace left & right doorframe edges
            set_rot(a, "UpperArm.L", (46.0 + br * 2.5, -18.0, -56.0), f)
            set_rot(a, "UpperArm.R", (46.0 + br * 2.5, 18.0, 56.0), f)
            set_rot(a, "Forearm.L", (34.0 - br * 2.0, 0.0, 26.0), f)
            set_rot(a, "Forearm.R", (34.0 - br * 2.0, 0.0, -26.0), f)
            set_rot(a, "Thigh.L", (4.0, 0.0, -3.0), f)
            set_rot(a, "Thigh.R", (4.0, 0.0, 3.0), f)
            set_rot(a, "Shin.L", (-6.0, 0.0, 0.0), f)
            set_rot(a, "Shin.R", (-6.0, 0.0, 0.0), f)

    def anim_jumpscare(a):
        # 3-beat visceral horror lunge: ANTICIPATION (1-4) -> EXPLOSIVE POUNCE (5-8) -> CLAW RAKE & SNAP (9-28)
        set_loc(a, "Hips", (0.0, 0.22, -0.32), 1)
        set_rot(a, "Spine", (-8.0, 0.0, 0.0), 1)
        set_rot(a, "Chest", (-10.0, 0.0, 0.0), 1)
        set_rot(a, "Head", (12.0, 0.0, 18.0), 1)
        set_rot(a, "UpperArm.L", (-24.0, 0.0, -42.0), 1)
        set_rot(a, "UpperArm.R", (-24.0, 0.0, 42.0), 1)
        set_rot(a, "Forearm.L", (52.0, 0.0, 22.0), 1)
        set_rot(a, "Forearm.R", (52.0, 0.0, -22.0), 1)
        set_rot(a, "Thigh.L", (58.0, 0.0, -14.0), 1)
        set_rot(a, "Thigh.R", (58.0, 0.0, 14.0), 1)
        set_rot(a, "Shin.L", (-78.0, 0.0, 0.0), 1)
        set_rot(a, "Shin.R", (-78.0, 0.0, 0.0), 1)

        # Coiled deeper at frame 4
        set_loc(a, "Hips", (0.0, 0.30, -0.42), 4)
        set_rot(a, "Spine", (-14.0, -8.0, -4.0), 4)
        set_rot(a, "Chest", (-12.0, -6.0, 0.0), 4)
        set_rot(a, "Head", (18.0, 10.0, -20.0), 4)
        set_rot(a, "UpperArm.L", (-36.0, 0.0, -56.0), 4)
        set_rot(a, "UpperArm.R", (-36.0, 0.0, 56.0), 4)

        # Frame 7: EXPLOSIVE LUNGE forward + arms blast WIDE
        set_loc(a, "Hips", (0.0, -0.34, -0.18), 7)
        set_rot(a, "Spine", (28.0, 8.0, 4.0), 7)
        set_rot(a, "Chest", (20.0, 10.0, 0.0), 7)
        set_rot(a, "Head", (-38.0, -12.0, 14.0), 7)
        set_rot(a, "UpperArm.L", (56.0, -18.0, -78.0), 7)
        set_rot(a, "UpperArm.R", (56.0, 18.0, 78.0), 7)
        set_rot(a, "Forearm.L", (24.0, 0.0, 12.0), 7)
        set_rot(a, "Forearm.R", (24.0, 0.0, -12.0), 7)
        set_rot(a, "Thigh.L", (34.0, 0.0, -8.0), 7)
        set_rot(a, "Thigh.R", (34.0, 0.0, 8.0), 7)
        set_rot(a, "Shin.L", (-48.0, 0.0, 0.0), 7)
        set_rot(a, "Shin.R", (-48.0, 0.0, 0.0), 7)

        # Frames 10..28: Violent claw rake inward + rapid asymmetric horror snaps
        for f, s, r in ((10, 1.0, 0.0), (13, -1.0, 1.0), (16, 1.0, 0.3), (19, -0.8, 1.0), (22, 0.9, 0.2), (25, -0.7, 0.9), (28, 0.2, 0.4)):
            set_loc(a, "Hips", (s * 0.045, -0.36 - r * 0.05, -0.22 + r * 0.04), f)
            set_rot(a, "Spine", (26.0 + r * 6.0, s * 10.0, s * 7.0), f)
            set_rot(a, "Chest", (18.0 + r * 6.0, -s * 12.0, -s * 5.0), f)
            set_rot(a, "Head", (-34.0 + s * 12.0, s * 22.0, -s * 24.0), f)
            set_rot(a, "UpperArm.L", (64.0 + r * 14.0, 14.0 * r, -56.0 + r * 18.0), f)
            set_rot(a, "UpperArm.R", (64.0 + (1.0 - r) * 14.0, -14.0 * (1.0 - r), 56.0 - (1.0 - r) * 18.0), f)
            set_rot(a, "Forearm.L", (40.0 + r * 18.0, 0.0, 26.0), f)
            set_rot(a, "Forearm.R", (40.0 + (1.0 - r) * 18.0, 0.0, -26.0), f)

    push_clip(arm, "Idle", anim_idle)
    push_clip(arm, "Walk", anim_walk)
    push_clip(arm, "Listen", anim_listen)
    push_clip(arm, "Chase", anim_chase)
    push_clip(arm, "Loom", anim_loom)
    push_clip(arm, "Jumpscare", anim_jumpscare, snaps=[(4, 28)])
    save_and_export("entity_001")


# ==============================================================================
# ENTITY-002: THE HOLLOW — Uncanny floating figure-8, sudden snaps, glitch lunge
# ==============================================================================
def upgrade_entity_002() -> None:
    bpy.ops.wm.open_mainfile(filepath=os.path.join(BLEND_DIR, "entity_002.blend"))
    bpy.context.scene.render.fps = 24
    arm = bpy.data.objects["Armature_002"]
    clear_all_animations(arm)

    def anim_stealth(a):
        # Silky zero-gravity Lissajous levitation + smooth eerie gliding head tilt (zero jarring jumps!)
        steps = 24
        dur = 120
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            sx = math.sin(t)
            sz = math.cos(t)
            h_tilt = math.sin(t - 0.8) * 18.0 + math.sin(2.0 * t + 0.4) * 6.0
            set_loc(a, "Hips", (sx * 0.052, sz * 0.028, 0.055 + sz * 0.052), f)
            set_rot(a, "Hips", (sz * 3.5, sx * 4.5, -sx * 3.0), f)
            set_rot(a, "Chest", (5.0 - sz * 4.5, -sx * 5.5, sx * 2.5), f)
            set_rot(a, "Head", (3.5 + math.sin(t - 1.2) * 5.0, math.sin(t - 0.9) * 14.0, h_tilt), f)
            set_rot(a, "UpperArm.L", (8.0 + math.sin(t - 0.7) * 8.0, -sx * 5.0, -10.0 - max(0.0, sx) * 6.0), f)
            set_rot(a, "UpperArm.R", (8.0 - math.cos(t - 0.7) * 8.0, sz * 5.0, 10.0 + max(0.0, -sx) * 6.0), f)
            set_rot(a, "Forearm.L", (16.0 - math.sin(t - 1.5) * 10.0, 0.0, 6.0), f)
            set_rot(a, "Forearm.R", (16.0 + math.cos(t - 1.5) * 10.0, 0.0, -6.0), f)

    def anim_drift(a):
        # Silent Drift: smooth weightless forward-tilted glide with trailing spectral arms
        steps = 20
        dur = 80
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            s = math.sin(t)
            c = math.cos(t)
            set_loc(a, "Hips", (s * 0.065, -0.05 + c * 0.02, 0.12 + c * 0.055), f)
            set_rot(a, "Hips", (12.0 + c * 2.0, s * 6.0, -s * 4.5), f)
            set_rot(a, "Chest", (8.0 + s * 3.0, -s * 5.0, s * 3.0), f)
            set_rot(a, "Head", (-12.0 + c * 4.0, math.sin(t - 0.7) * 10.0, s * 8.0), f)
            set_rot(a, "UpperArm.L", (-14.0 + s * 6.0, -6.0, -14.0 - max(0.0, s) * 6.0), f)
            set_rot(a, "UpperArm.R", (-14.0 - s * 6.0, 6.0, 14.0 + max(0.0, -s) * 6.0), f)
            set_rot(a, "Forearm.L", (22.0 + c * 8.0, 0.0, 8.0), f)
            set_rot(a, "Forearm.R", (22.0 - c * 8.0, 0.0, -8.0), f)

    def anim_peek(a):
        # Doorway Peeking: leans torso far sideways while head & cyan optic peer around doorframe
        steps = 20
        dur = 96
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            p = 0.5 - 0.5 * math.cos(t)
            set_loc(a, "Hips", (-0.08 - p * 0.08, 0.02, 0.04 + math.sin(t) * 0.02), f)
            set_rot(a, "Hips", (2.0, -10.0 * p, 14.0 * p), f)
            set_rot(a, "Chest", (4.0, -8.0 * p, 16.0 * p), f)
            set_rot(a, "Head", (2.0 + math.sin(t) * 3.0, 18.0 * p, 18.0 * p), f)
            set_rot(a, "UpperArm.L", (16.0 * p, 0.0, -18.0 - p * 8.0), f)
            set_rot(a, "UpperArm.R", (4.0, 0.0, 10.0), f)
            set_rot(a, "Forearm.L", (24.0 * p, 0.0, 12.0), f)
            set_rot(a, "Forearm.R", (14.0, 0.0, -6.0), f)

    def anim_glitch(a):
        # Twitch / Static Glitch: eerie rapid oscillating wave-distortion shimmer (loopable)
        steps = 16
        dur = 32
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            w1 = math.sin(t * 2.0)
            w2 = math.sin(t * 3.0 + 0.7)
            set_loc(a, "Hips", (w1 * 0.045, w2 * 0.025, 0.06 + math.cos(t) * 0.03), f)
            set_rot(a, "Hips", (w2 * 4.0, w1 * 8.0, -w1 * 5.0), f)
            set_rot(a, "Chest", (6.0 + w1 * 6.0, -w2 * 10.0, w1 * 7.0), f)
            set_rot(a, "Head", (w2 * 8.0, w1 * 18.0, -w2 * 22.0), f)
            set_rot(a, "UpperArm.L", (14.0 + w1 * 16.0, 0.0, -18.0 - abs(w2) * 14.0), f)
            set_rot(a, "UpperArm.R", (14.0 - w2 * 16.0, 0.0, 18.0 + abs(w1) * 14.0), f)
            set_rot(a, "Forearm.L", (22.0 + w2 * 14.0, 0.0, 10.0), f)
            set_rot(a, "Forearm.R", (22.0 - w1 * 14.0, 0.0, -10.0), f)

    def anim_jumpscare(a):
        # Vacuum recoil (1-4) -> silent glide slam (5-7) -> jagged twitching claw-reach (8-26)
        set_loc(a, "Hips", (0.0, 0.24, 0.14), 1)
        set_rot(a, "Chest", (-10.0, 0.0, 0.0), 1)
        set_rot(a, "Head", (14.0, 0.0, -16.0), 1)
        set_rot(a, "UpperArm.L", (-18.0, 0.0, -34.0), 1)
        set_rot(a, "UpperArm.R", (-18.0, 0.0, 34.0), 1)

        set_loc(a, "Hips", (0.0, 0.30, 0.18), 4)
        set_rot(a, "Chest", (-14.0, 6.0, 0.0), 4)
        set_rot(a, "Head", (20.0, -12.0, 22.0), 4)

        set_loc(a, "Hips", (0.0, -0.34, -0.06), 7)
        set_rot(a, "Chest", (26.0, -6.0, 4.0), 7)
        set_rot(a, "Head", (-26.0, 10.0, -18.0), 7)
        set_rot(a, "UpperArm.L", (58.0, -12.0, -76.0), 7)
        set_rot(a, "UpperArm.R", (58.0, 12.0, 76.0), 7)
        set_rot(a, "Forearm.L", (24.0, 0.0, 16.0), 7)
        set_rot(a, "Forearm.R", (24.0, 0.0, -16.0), 7)

        for f, s in ((10, 1.0), (12, -1.0), (15, 0.9), (18, -0.9), (21, 1.0), (23, -0.7), (26, 0.2)):
            set_loc(a, "Hips", (s * 0.04, -0.36 - abs(s) * 0.04, -0.08 + s * 0.03), f)
            set_rot(a, "Chest", (24.0, s * 10.0, -s * 8.0), f)
            set_rot(a, "Head", (-22.0 + s * 10.0, s * 22.0, -s * 30.0), f)
            set_rot(a, "UpperArm.L", (64.0 + s * 10.0, 10.0, -58.0 + s * 10.0), f)
            set_rot(a, "UpperArm.R", (64.0 - s * 10.0, -10.0, 58.0 + s * 10.0), f)
            set_rot(a, "Forearm.L", (38.0 + s * 14.0, 0.0, 26.0), f)
            set_rot(a, "Forearm.R", (38.0 - s * 14.0, 0.0, -26.0), f)

    push_clip(arm, "Stealth", anim_stealth)
    push_clip(arm, "Drift", anim_drift)
    push_clip(arm, "Peek", anim_peek)
    push_clip(arm, "Glitch", anim_glitch)
    push_clip(arm, "Jumpscare", anim_jumpscare, snaps=[(4, 26)])
    save_and_export("entity_002")


# ==============================================================================
# ENTITY-003: THE MUTANT — Staggered 6-limb twitches, tripod climb, 6-limb pounce
# ==============================================================================
def upgrade_entity_003() -> None:
    bpy.ops.wm.open_mainfile(filepath=os.path.join(BLEND_DIR, "entity_003.blend"))
    bpy.context.scene.render.fps = 24
    arm = bpy.data.objects["Armature_003"]
    clear_all_animations(arm)

    # Full deterministic anatomical limb re-binding for entity_003 (zero cross-limb leaks anywhere!)
    body = bpy.data.objects.get("Mutant_Body")
    if body:
        def _seg_d(p: Vector, pts: list) -> float:
            best = 999.0
            for i in range(len(pts) - 1):
                a, b = Vector(pts[i]), Vector(pts[i + 1])
                ab = b - a
                l2 = ab.length_squared
                t = 0.0 if l2 < 1e-8 else max(0.0, min(1.0, (p - a).dot(ab) / l2))
                d = (p - (a + ab * t)).length
                if d < best:
                    best = d
            return best

        _leg_pts = [(0.21, 0.14, 0.76), (0.36, -0.12, 0.52), (0.38, 0.14, 0.25), (0.39, 0.02, 0.09), (0.39, -0.25, 0.02)]
        _arm_pts = [(0.32, -0.18, 1.24), (0.46, -0.24, 0.92), (0.54, -0.36, 0.54), (0.56, -0.45, 0.28)]
        _top_pts = [(0.20, 0.08, 1.50), (0.38, 0.16, 1.90), (0.72, 0.06, 1.84), (0.92, -0.12, 1.42), (0.88, -0.22, 1.12), (0.84, -0.29, 0.88)]
        _low_pts = [(0.22, 0.14, 1.28), (0.44, 0.18, 1.56), (0.76, 0.08, 1.48), (0.95, -0.10, 1.06), (0.92, -0.20, 0.78), (0.88, -0.27, 0.55)]
        _torso_pts = [(0.0, 0.18, 0.78), (0.0, 0.04, 1.04), (0.0, -0.15, 1.28)]
        _head_pts = [(0.0, -0.31, 1.33), (0.0, -0.43, 1.32), (0.0, -0.50, 1.20)]

        vgs = {n: body.vertex_groups[n] for n in body.vertex_groups.keys()}
        for v in body.data.vertices:
            p = v.co
            side = "L" if p.x < 0.0 else "R"
            mp = Vector((abs(p.x), p.y, p.z))
            dists = {
                "leg": _seg_d(mp, _leg_pts),
                "arm": _seg_d(mp, _arm_pts) + (0.08 if abs(p.x) > 0.74 else 0.0),
                "top": _seg_d(mp, _top_pts),
                "low": _seg_d(mp, _low_pts),
                "torso": _seg_d(mp, _torso_pts),
                "head": _seg_d(mp, _head_pts),
            }
            best = min(dists, key=dists.get)
            for vg in vgs.values():
                vg.remove([v.index])
            if best == "leg":
                vgs["Hips"].add([v.index], 1.0, "REPLACE")
            elif best == "arm":
                t_up = max(0.0, min(1.0, (p.z - 0.84) / 0.20))
                if t_up >= 0.99:
                    vgs[f"FrontArm.{side}"].add([v.index], 1.0, "REPLACE")
                elif t_up <= 0.01:
                    vgs[f"FrontFore.{side}"].add([v.index], 1.0, "REPLACE")
                else:
                    vgs[f"FrontArm.{side}"].add([v.index], t_up, "REPLACE")
                    vgs[f"FrontFore.{side}"].add([v.index], 1.0 - t_up, "REPLACE")
            elif best == "top":
                if abs(p.x) < 0.28:
                    t_c = max(0.0, min(1.0, (0.28 - abs(p.x)) / 0.14))
                    vgs["Chest"].add([v.index], t_c, "REPLACE")
                    vgs[f"DorsalTop.{side}"].add([v.index], 1.0 - t_c, "REPLACE")
                else:
                    vgs[f"DorsalTop.{side}"].add([v.index], 1.0, "REPLACE")
            elif best == "low":
                if abs(p.x) < 0.28:
                    t_c = max(0.0, min(1.0, (0.28 - abs(p.x)) / 0.14))
                    vgs["Chest"].add([v.index], t_c, "REPLACE")
                    vgs[f"DorsalLow.{side}"].add([v.index], 1.0 - t_c, "REPLACE")
                else:
                    vgs[f"DorsalLow.{side}"].add([v.index], 1.0, "REPLACE")
            elif best == "head":
                vgs["Head"].add([v.index], 1.0, "REPLACE")
            else:
                t_h = max(0.0, min(1.0, (1.06 - p.z) / 0.26))
                if t_h >= 0.99:
                    vgs["Hips"].add([v.index], 1.0, "REPLACE")
                elif t_h <= 0.01:
                    vgs["Chest"].add([v.index], 1.0, "REPLACE")
                else:
                    vgs["Hips"].add([v.index], t_h, "REPLACE")
                    vgs["Chest"].add([v.index], 1.0 - t_h, "REPLACE")
        print(f"[WEIGHT-CLEAN] Fully rebound {len(body.data.vertices)} verts on entity_003 by exact anatomical polyline")

    def anim_idle(a):
        # Silky continuous periodic breath + sway + independent flowing 4 dorsal spider limbs (exact loop!)
        steps = 24
        dur = 96
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            br = math.sin(t)
            sw = math.cos(t)  # EXACT 2π period -> zero seam hitch!
            set_loc(a, "Hips", (sw * 0.032, br * 0.018, br * 0.030 - 0.01), f)
            set_rot(a, "Hips", (br * 2.2, sw * 3.8, -sw * 2.2), f)
            set_rot(a, "Chest", (8.0 + math.sin(t - 0.4) * 5.5, -sw * 5.0, sw * 2.5), f)
            set_rot(a, "Head", (-6.0 + math.sin(t - 0.9) * 5.5, math.sin(t + 0.6) * 16.0, sw * 8.0), f)
            # Front clawed arms flowing smoothly out of phase
            set_rot(a, "FrontArm.L", (14.0 + math.sin(t + 0.3) * 9.0, 0.0, -13.0 - br * 3.5), f)
            set_rot(a, "FrontArm.R", (14.0 + math.sin(t + 2.9) * 9.0, 0.0, 13.0 + br * 3.5), f)
            set_rot(a, "FrontFore.L", (20.0 + math.sin(t - 0.5) * 9.0, 0.0, 0.0), f)
            set_rot(a, "FrontFore.R", (20.0 + math.sin(t + 2.1) * 9.0, 0.0, 0.0), f)
            # Each dorsal spider limb breathes on its own staggered phase (smooth organic wave!)
            set_rot(a, "DorsalTop.L", (math.sin(t + 0.0) * 14.0, 0.0, -math.cos(t + 0.2) * 11.0), f)
            set_rot(a, "DorsalTop.R", (math.sin(t + 1.6) * 14.0, 0.0, math.cos(t + 1.4) * 11.0), f)
            set_rot(a, "DorsalLow.L", (math.sin(t + 3.1) * 16.0, 0.0, -math.sin(t + 2.4) * 10.0), f)
            set_rot(a, "DorsalLow.R", (math.sin(t + 4.7) * 16.0, 0.0, math.sin(t + 4.2) * 10.0), f)

    def anim_climb(a):
        # Smooth fast alternating 6-limbed arachnid tripod gait (exact 2π loop!)
        steps = 12
        dur = 24
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            s = math.sin(t)
            c = math.cos(t)
            set_loc(a, "Hips", (c * 0.042, s * 0.022, abs(s) * 0.032), f)
            set_rot(a, "Hips", (4.0, s * 6.5, -c * 3.5), f)
            set_rot(a, "Chest", (12.0 + c * 3.5, -s * 10.5, c * 4.5), f)
            set_rot(a, "Head", (-18.0 + s * 5.0, s * 12.0, -c * 7.0), f)
            set_rot(a, "FrontArm.L", (26.0 * s + 18.0, 0.0, -18.0 - max(0.0, s) * 8.0), f)
            set_rot(a, "FrontArm.R", (-26.0 * s + 18.0, 0.0, 18.0 + max(0.0, -s) * 8.0), f)
            set_rot(a, "FrontFore.L", (24.0 - math.sin(t - 0.6) * 14.0, 0.0, 0.0), f)
            set_rot(a, "FrontFore.R", (24.0 + math.sin(t - 0.6) * 14.0, 0.0, 0.0), f)
            set_rot(a, "DorsalTop.R", (28.0 * s, 0.0, 16.0 + max(0.0, s) * 9.0), f)
            set_rot(a, "DorsalLow.L", (28.0 * s, 0.0, -16.0 - max(0.0, s) * 9.0), f)
            set_rot(a, "DorsalTop.L", (-28.0 * s, 0.0, -16.0 - max(0.0, -s) * 9.0), f)
            set_rot(a, "DorsalLow.R", (-28.0 * s, 0.0, 16.0 + max(0.0, -s) * 9.0), f)

    def anim_ambush(a):
        # Ambush / Drop Prep: tightly coiled spider crouch poised to drop from above
        steps = 20
        dur = 64
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            br = math.sin(t)
            set_loc(a, "Hips", (math.sin(t * 0.5) * 0.015 if False else math.cos(t) * 0.015, 0.14, -0.14 + br * 0.022), f)
            set_rot(a, "Hips", (8.0 + br * 2.0, math.cos(t) * 3.0, 0.0), f)
            set_rot(a, "Chest", (20.0 + br * 3.5, math.sin(t) * 4.0, 0.0), f)
            set_rot(a, "Head", (12.0 + math.sin(t - 0.5) * 4.0, math.sin(t) * 10.0, 0.0), f)
            set_rot(a, "FrontArm.L", (34.0 + br * 4.0, 0.0, -32.0), f)
            set_rot(a, "FrontArm.R", (34.0 + br * 4.0, 0.0, 32.0), f)
            set_rot(a, "FrontFore.L", (46.0 - br * 5.0, 0.0, 16.0), f)
            set_rot(a, "FrontFore.R", (46.0 - br * 5.0, 0.0, -16.0), f)
            # All 4 dorsal limbs pulled tightly coiled above back ready to spring!
            set_rot(a, "DorsalTop.L", (-24.0 + math.sin(t) * 6.0, 0.0, 18.0), f)
            set_rot(a, "DorsalTop.R", (-24.0 + math.cos(t) * 6.0, 0.0, -18.0), f)
            set_rot(a, "DorsalLow.L", (-18.0 + math.cos(t + 1.0) * 7.0, 0.0, 14.0), f)
            set_rot(a, "DorsalLow.R", (-18.0 + math.sin(t + 1.0) * 7.0, 0.0, -14.0), f)

    def anim_peep(a):
        # Ceiling Peep: head & front clawed arms reaching down scanning out of overhead vent shaft!
        steps = 20
        dur = 80
        for i in range(steps + 1):
            f = 1 + int(round(i * dur / steps))
            t = (i / steps) * 2.0 * math.pi
            sc = math.sin(t)
            br = math.cos(t)
            set_loc(a, "Hips", (sc * 0.025, -0.06, br * 0.020), f)
            set_rot(a, "Chest", (16.0 + br * 3.0, sc * 8.0, 0.0), f)
            set_rot(a, "Head", (14.0 + br * 4.0, sc * 26.0, -sc * 10.0), f)
            set_rot(a, "FrontArm.L", (52.0 + sc * 8.0, 0.0, -24.0 - max(0.0, sc) * 10.0), f)
            set_rot(a, "FrontArm.R", (52.0 - sc * 8.0, 0.0, 24.0 + max(0.0, -sc) * 10.0), f)
            set_rot(a, "FrontFore.L", (16.0 + br * 10.0, 0.0, 10.0), f)
            set_rot(a, "FrontFore.R", (16.0 - br * 10.0, 0.0, -10.0), f)
            # Dorsal limbs braced wide gripping the vent frame!
            set_rot(a, "DorsalTop.L", (-14.0 + br * 5.0, 0.0, -28.0), f)
            set_rot(a, "DorsalTop.R", (-14.0 - br * 5.0, 0.0, 28.0), f)
            set_rot(a, "DorsalLow.L", (-10.0 - br * 6.0, 0.0, -24.0), f)
            set_rot(a, "DorsalLow.R", (-10.0 + br * 6.0, 0.0, 24.0), f)

    def anim_jumpscare(a):
        # Coiled spider crouch (1-4) -> 6-LIMB EXPLOSIVE POUNCE (5-7) -> ALL-LIMB FRENZY (8-28)
        set_loc(a, "Hips", (0.0, 0.24, -0.18), 1)
        set_rot(a, "Chest", (-8.0, 0.0, 0.0), 1)
        set_rot(a, "Head", (12.0, 0.0, 0.0), 1)
        set_rot(a, "FrontArm.L", (-20.0, 0.0, -28.0), 1)
        set_rot(a, "FrontArm.R", (-20.0, 0.0, 28.0), 1)
        set_rot(a, "DorsalTop.L", (-28.0, 0.0, 18.0), 1)
        set_rot(a, "DorsalTop.R", (-28.0, 0.0, -18.0), 1)
        set_rot(a, "DorsalLow.L", (-24.0, 0.0, 14.0), 1)
        set_rot(a, "DorsalLow.R", (-24.0, 0.0, -14.0), 1)

        set_loc(a, "Hips", (0.0, 0.32, -0.24), 4)
        set_rot(a, "Chest", (-14.0, -6.0, 0.0), 4)
        set_rot(a, "Head", (18.0, 10.0, -14.0), 4)

        # Frame 7: ALL 6 LIMBS EXPLODE WIDE TOWARD CAMERA (eyes locked forward!)
        set_loc(a, "Hips", (0.0, -0.32, 0.10), 7)
        set_rot(a, "Chest", (20.0, 8.0, 0.0), 7)
        set_rot(a, "Head", (6.0, -10.0, 8.0), 7)
        set_rot(a, "FrontArm.L", (56.0, -16.0, -76.0), 7)
        set_rot(a, "FrontArm.R", (56.0, 16.0, 76.0), 7)
        set_rot(a, "FrontFore.L", (24.0, 0.0, 16.0), 7)
        set_rot(a, "FrontFore.R", (24.0, 0.0, -16.0), 7)
        set_rot(a, "DorsalTop.L", (42.0, 0.0, -44.0), 7)
        set_rot(a, "DorsalTop.R", (42.0, 0.0, 44.0), 7)
        set_rot(a, "DorsalLow.L", (34.0, 0.0, -38.0), 7)
        set_rot(a, "DorsalLow.R", (34.0, 0.0, 38.0), 7)

        for f, s, r in ((10, 1.0, 0.0), (13, -1.0, 1.0), (16, 1.0, 0.4), (19, -0.9, 1.0), (22, 0.8, 0.2), (25, -0.8, 0.9), (28, 0.2, 0.5)):
            set_loc(a, "Hips", (s * 0.04, -0.34 - r * 0.04, 0.08 + r * 0.04), f)
            set_rot(a, "Chest", (18.0 + r * 4.0, s * 10.0, -s * 5.0), f)
            set_rot(a, "Head", (8.0 + s * 6.0, s * 16.0, -s * 16.0), f)
            set_rot(a, "FrontArm.L", (58.0 + r * 12.0, 8.0, -72.0 + r * 14.0), f)
            set_rot(a, "FrontArm.R", (58.0 + (1.0 - r) * 12.0, -8.0, 72.0 - (1.0 - r) * 14.0), f)
            set_rot(a, "FrontFore.L", (38.0 + r * 18.0, 0.0, 24.0), f)
            set_rot(a, "FrontFore.R", (38.0 + (1.0 - r) * 18.0, 0.0, -24.0), f)
            set_rot(a, "DorsalTop.L", (40.0 + s * 18.0, 0.0, -38.0 + r * 14.0), f)
            set_rot(a, "DorsalTop.R", (40.0 - s * 18.0, 0.0, 38.0 - r * 14.0), f)
            set_rot(a, "DorsalLow.L", (32.0 - s * 20.0, 0.0, -34.0 + (1.0 - r) * 16.0), f)
            set_rot(a, "DorsalLow.R", (32.0 + s * 20.0, 0.0, 34.0 - (1.0 - r) * 16.0), f)

    push_clip(arm, "Idle", anim_idle)
    push_clip(arm, "Climb", anim_climb)
    push_clip(arm, "Ambush", anim_ambush)
    push_clip(arm, "Peep", anim_peep)
    push_clip(arm, "Jumpscare", anim_jumpscare, snaps=[(4, 28)])
    save_and_export("entity_003")


if __name__ == "__main__":
    only = None
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        if "--only" in args:
            i = args.index("--only")
            if i + 1 < len(args):
                only = args[i + 1].strip().lower()
    if only in (None, "entity_001", "001"):
        upgrade_entity_001()
    if only in (None, "entity_002", "002"):
        upgrade_entity_002()
    if only in (None, "entity_003", "003"):
        upgrade_entity_003()
    print("=== ALL ANIMATIONS UPGRADED & EXPORTED SUCCESSFULLY ===")

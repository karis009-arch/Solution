# 3D Entity Model & Blender Animation Guide (`res://assets/models/`)

Each entity lives directly inside the real-time 3D facility (`EntityActor3D`, [entity_actor_3d.gd](../../scripts/systems/entity_actor_3d.gd)), with its own appearance, hunting AI, and animation states.

## Drop-In `.glb` / `.gltf` File Names

Export your Blender models as `.glb` (or `.gltf`) and place them here:

| Entity | Behavior & Ability | Accepted File Paths |
|---|---|---|
| **ENTITY-001: THE DISTORTED** | Slow patrol, fast chase (**Detects Sound**) | `assets/models/entity_001.glb` or `distorted.glb` |
| **ENTITY-002: THE HOLLOW** | Silent movement (**Shadow Camouflage**) | `assets/models/entity_002.glb` or `hollow.glb` |
| **ENTITY-003: THE MUTANT** | Multi-armed climber (**Overhead Vent Ambush**) | `assets/models/entity_003.glb` or `mutant.glb` |

When a `.glb` file is missing, Godot automatically uses a tailored procedural 3D rig (elongated limbs for 001, faceless void silhouette for 002, 4-armed beast for 003).

## Blender Animation Clip Names (`AnimationPlayer`)

`EntityActor3D` automatically searches your `.glb`'s `AnimationPlayer` and switches clips by keyword:

| Game State | Clip Name Keywords Matched |
|---|---|
| Normal Patrol | `idle`, `walk`, `patrol` |
| Sound Chase (`001`) | `chase`, `run`, `sprint` |
| Stealth (`002`) | `stealth`, `stalk`, `idle` |
| Ceiling Ambush (`003`) | `climb`, `crawl`, `hang`, `idle` |
| Breach | `jumpscare`, `attack`, `scream` |

## Blender Export Checklist
1. Face character toward **+Z** (`Y-up` glTF standard).
2. Enable **Embed Textures / Copy** so PBR materials export inside the `.glb`.
3. Push all NLA/Action tracks so they export inside the `.glb`'s `AnimationPlayer`.
4. No manual scaling needed — `EntityActor3D` computes the merged `AABB` and auto-scales the character cleanly.

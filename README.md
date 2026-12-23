# Solution — SECTOR-07 3D Survival Horror

[![Play Online](https://img.shields.io/badge/Play%20Online-GitHub%20Pages-00c8a0?style=for-the-badge)](https://karis009-arch.github.io/Solution/)
[![Download Windows](https://img.shields.io/badge/Download-Windows%20.exe-1f6feb?style=for-the-badge)](https://github.com/karis009-arch/Solution/releases/tag/v1.2.0)
[![Release](https://img.shields.io/badge/Version-v1.2.0-f59e0b?style=for-the-badge)](https://github.com/karis009-arch/Solution/releases/tag/v1.2.0)

**Solution** is a full 3D FNAF-style sci-fi survival horror portfolio game built in **Godot 4.8 (GDScript)** with custom-sculpted, rigged, and Cycles PBR-baked 3D entities from **Blender 5.3**.

> **Play directly in your browser (PC & Mobile):** https://karis009-arch.github.io/Solution/ *(click/tap once to enable Web Audio)*
>
> **Desktop download (`Forward+`):** [Solution.exe — Releases v1.2.0](https://github.com/karis009-arch/Solution/releases/tag/v1.2.0)

![Solution 3D Entities Showcase](docs/showcase_entities.png)

> Survive five escalating night shifts (`12:00 AM → 06:00 AM`) inside Sub-Level 07 by managing backup power, acoustic noise levels, blast doors, UV surveillance flashes, chained vent bulkheads, and a volatile power substation.

---

## Key Features

- **Full 3D Office & 12-Camera Live CCTV Network**
  - Interactive 3D security office with animated blast doors, volumetric hallway spotlights, spinning desk fan, ballast-stuttering fluorescent lighting, emergency crimson beacon, and hollow overhead vent shaft.
  - Real-time 3D CCTV tablet sharing the live `World3D` via `SubViewport` across **10 containment rooms (`CAM_01–CAM_10`) + 2 chained vent ducts (`VENT_02`, `VENT_01`)** with CRT scanlines, static tear bars, signal dropouts, UV Flash, and tactical Audio Lure.
  - Newly expanded sectors dressed with low-poly sci-fi props: **Deep Containment Vault (`CAM_07`)** with breached stasis pods (BFS farthest spawn), **West Quarantine Wing (`CAM_08`)**, **East Reactor Bay (`CAM_09`)**, and **Upper Duct Relay (`CAM_10`)**.
- **Chained Vent Defense (`VENT_02 → VENT_01 → OVERHEAD_VENT`)**
  - Seal the inter-duct steel bulkhead (`[B]` or quick button) between `VENT_02` and `VENT_01`, or seal the ceiling hatch (`[V]`). When blocked, vent-crawling entities slam against the gate and **retreat back to their previous room**.
- **Three Distinct Entities (16 Skeletal Animation Clips)**
  - **ENTITY-001 // THE DISTORTED** *(West Door)* — Sound-tracking humanoid (`Idle`, `Walk`, `Listen`, `Chase`, `Loom`, `Jumpscare`). Uses a probabilistic **Audio Lure (`3.0s` cooldown)** with minimap `[IN RANGE]` highlights — higher AI levels are harder to trick.
  - **ENTITY-002 // THE HOLLOW** *(East Door)* — Silent shadow wraith with rising particle smoke (`Stealth`, `Drift`, `Peek`, `Glitch`, `Jumpscare`). Dims room lights and interferes with CCTV feeds; expose it with UV Flash or Right Light.
  - **ENTITY-003 // THE MUTANT** *(Overhead Vent)* — Multi-armed digitigrade climber (`Idle`, `Climb`, `Ambush`, `Peep`, `Jumpscare`). Crawls through `VENT_02` and `VENT_01` to ambush from directly above your desk, with dynamic side-branching patrol routes.
- **Mobile Touch Controls & Fullscreen Support**
  - Smooth touch swipe-to-look (`InputEventScreenDrag`) + tap-to-interact 3D wall buttons, enlarged touch HUD targets, and a **`FULLSCREEN [F11]`** toggle on both Menu and HUD.
- **Settings Menu & Quality Presets (`LOW / MEDIUM / HIGH`)**
  - Persisted in `SaveManager`: **Master / SFX / Ambient** volume sliders, **Look Sensitivity**, and live-switching graphics quality presets (`LOW`, `MEDIUM`, `HIGH`) accessible from both the Title Screen (`04 // SETTINGS`) and Pause Menu (`[ESC]`).
- **Procedural Horror Audio Engine**
  - Zero-dependency `AudioStreamWAV` synthesis: heavy scraping footsteps, static bursts, metallic vent skitters/clanks, UV flash crackle, per-entity Jumpscare stingers, **room-specific CCTV ambience** (reactor hum, duct wind, cryo glass resonance), and a **dynamic heartbeat loop + pulsing threat vignette**.
- **Gameplay Depth & Progression (Night 1–5)**
  - **BFS Farthest Spawn:** All three entities start at `CAM_07` (graph distance `5` from the office).
  - **`CAM_06` Substation Surge Event:** On Night 2+ and Custom Night, tripping surges increase power drain until you open `CAM_06` and hit **`[R] REBOOT`** (`+4%` emergency reserve).
  - **Expanded Night Summary:** Tracks Grade (`S+ / S / A / B / C`), Battery left, Total & Vent Blocks, Audio Lure success (`followed/total`), and Reboots.
  - Includes **True Ending (`Night 5 — Sector-07 Secured`)** and **Secret Ending (`Custom Night 20/20/20 — Apex Warden`)**.

---

## Controls

| Action | Key / Input |
|---|---|
| Look Around / Check Ceiling Vent | `Mouse`, `A / D`, or `Touch Swipe` |
| Open / Close CCTV Monitor | `Space` |
| Toggle West / East Blast Door | `Q` / `E` (or click/tap 3D wall buttons) |
| Toggle West / East UV Light | `F` / `G` (or click/tap 3D wall buttons) |
| Seal / Open Overhead Vent | `V` (or click/tap desk button) |
| Seal / Open Inter-Vent Gate (`V2 ↔ V1`) | `B` (HUD & CCTV Map button) |
| Reboot Tripped Substation (`CAM_06`) | `R` (while viewing `CAM_06`) |
| Toggle Fullscreen | `F11` (or Menu / HUD button) |
| Pause & Quick Settings | `Esc` |

---

## WebGL2 & Mobile Optimization Engineering

Designed around deliberate **trade-offs** to keep single-threaded WebGL2 and mobile browsers smooth while preserving horror atmosphere:

- **Mesh Decimation (`.glb` only, high-poly `.blend` kept intact):** Reduced total exported entity vertex count from `74,273 → 19,065` verts (`~3.9×` lighter CPU skinning) via `tools/export_optimized_glb.py`, preserving silhouettes, claws, and baked PBR normal/roughness maps.
- **Zero-Copy Web CRT Shader:** Native Desktop uses full `cctv_crt.gdshader` (barrel curvature + chromatic aberration). Web automatically swaps to `cctv_crt_web.gdshader` with **no `hint_screen_texture` backbuffer blit**.
- **Shadow & Pass Elimination:** Disabled all `8` real-time shadow maps on WebGL2 (avoiding `36+` OmniLight cube-shadow passes per frame on browsers), hid inactive CCTV rooms and the office when the tablet is fully up, and set `PROCESS_MODE_DISABLED` on off-screen entities.
- **Reduced Allocations & VRAM:** Cached `StyleBoxFlat` styles and procedural `NoiseTexture2D` maps, throttled HUD/CCTV UI redraws, and enabled **ETC2/ASTC** VRAM texture compression for mobile WebGL2.

---

## Tech Stack & Project Structure

- **Engine:** Godot 4.8 (`Forward+` Desktop, `GL Compatibility / WebGL2` Web)
- **Language:** GDScript (event-driven via `EventBus` autoload)
- **3D Pipeline:** Blender 5.3 headless Python (`tools/build_entities_blender.py`, `tools/upgrade_animations_blender.py`, `tools/export_optimized_glb.py`) → `1024×1024` Cycles PBR Baking → `.glb`
- **CI/CD:** GitHub Actions (`.github/workflows/deploy.yml`) auto-builds WebGL2 to GitHub Pages on `main`, and publishes `Solution.exe` + `Solution_Web.zip` on `v*` tags.

```text
assets/models/           # Optimized .glb entities & baked PBR maps (blender/ ignored by Godot)
docs/                    # Portfolio showcase renders (excluded from game exports)
scenes/                  # main_menu.tscn, game.tscn
shaders/                 # cctv_crt.gdshader (PC), cctv_crt_web.gdshader (WebGL2 zero-copy)
scripts/
  autoload/              # audio_manager.gd, event_bus.gd, save_manager.gd
  resources/             # room_data.gd, specimen_data.gd
  systems/               # game_controller.gd, specimen_agent.gd, power_system.gd,
                         # facility_3d.gd, facility_map.gd, entity_actor_3d.gd
  ui/                    # main_menu.gd, security_monitor.gd, office_camera_3d.gd, ui_theme.gd
tools/                   # Blender 5.3 Python model, PBR bake, animation & GLB optimization scripts
```

---

*Built as a Game Development, Technical Art & 3D Horror Pipeline Portfolio Project.*

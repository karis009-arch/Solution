# Solution — SECTOR-07 3D Survival Horror

[![Play Online](https://img.shields.io/badge/Play%20Online-GitHub%20Pages-00c8a0?style=for-the-badge)](https://karis009-arch.github.io/Solution/)
[![Download Windows](https://img.shields.io/badge/Download-Windows%20.exe-1f6feb?style=for-the-badge)](https://github.com/karis009-arch/Solution/releases/tag/v1.0.0)

**Solution** is a full 3D FNAF-style sci-fi survival horror portfolio game built in **Godot 4.8 (GDScript)** with custom-sculpted, rigged, and Cycles PBR-baked 3D entities from **Blender 5.3**.

> **Play directly in your browser:** https://karis009-arch.github.io/Solution/ *(click inside the game canvas once to enable Web Audio)*
>
> **Desktop download (`Forward+`):** [Solution.exe on Releases v1.0.0](https://github.com/karis009-arch/Solution/releases/tag/v1.0.0)

> Survive five escalating night shifts (`12:00 AM → 06:00 AM`) inside Sub-Level 07 by managing backup power, noise levels, blast doors, UV surveillance flashes, and an overhead ventilation hatch.

---

## Key Features

- **Full 3D Office & Live CCTV Tablet**
  - Interactive 3D security office with animated blast doors, volumetric hallway spotlights, hollow ceiling vent shaft, spinning desk fan, ballast-stuttering fluorescent lighting, and emergency crimson beacon.
  - Real-time 3D CCTV monitor sharing the live `World3D` via `SubViewport`, complete with CRT scanlines, static tear bars, signal-interruption dropouts, UV Flash, and tactical Audio Lure.
- **Three Distinct Entities (16 Skeletal Animation Clips)**
  - **ENTITY-001 // THE DISTORTED** *(West Door)* — Sound-tracking humanoid (`Idle`, `Walk`, `Listen`, `Chase`, `Loom`, `Jumpscare`). Keep noise low or distract it back with the camera Audio Lure.
  - **ENTITY-002 // THE HOLLOW** *(East Door)* — Silent shadow wraith with rising particle smoke (`Stealth`, `Drift`, `Peek`, `Glitch`, `Jumpscare`). Dims room lights and interferes with CCTV feeds; expose it with UV Flash or Right Light.
  - **ENTITY-003 // THE MUTANT** *(Overhead Vent)* — Multi-armed digitigrade climber (`Idle`, `Climb`, `Ambush`, `Peep`, `Jumpscare`). Scales vents to ambush from directly above your desk.
- **Procedural Horror Audio Engine**
  - Zero-dependency `AudioStreamWAV` synthesis: heavy scraping footsteps, choppy static bursts, metallic vent clanks/skitters, UV flash crackle, ambient drone, and per-entity signature Jumpscare stingers.
- **Night 1–5 Progression & Multiple Endings**
  - Tuned 3m 48s shifts (`38s/hour`) with progressive AI curves, battery scaling, door-reaction grace windows, and saved best performance grades (`S+ / S / A / B / C`).
  - Includes **True Ending (`Night 5 — Sector-07 Secured`)** and **Secret Ending (`Custom Night 20/20/20 — Apex Warden`)**.

---

## Controls

| Action | Key / Input |
|---|---|
| Look Around / Look UP at Vent | `Mouse` or `A / D` |
| Open / Close CCTV Monitor | `Space` |
| Toggle West / East Blast Door | `Q` / `E` (or click 3D wall buttons) |
| Toggle West / East UV Light | `F` / `G` (or click 3D wall buttons) |
| Seal / Open Overhead Vent | `V` (or click desk button) |
| Pause Menu | `Esc` |

---

## Tech Stack & Pipeline

- **Engine:** Godot 4.8 (`Forward+` for Desktop, `GL Compatibility / WebGL2` override for Web)
- **Language:** GDScript (event-driven architecture via `EventBus` autoload)
- **3D Pipeline:** Blender 5.3 headless Python generator (`tools/build_entities_blender.py` & `tools/upgrade_animations_blender.py`) → `1024×1024` Cycles CPU PBR Baking (`Albedo`, `Roughness`, `Normal`, baked `AO`) → `.glb`
- **Runtime Material Polish:** Godot `detail_normal` + cellular `detail_albedo` micro-grit layer and rim-light separation
- **Audio:** Procedural `AudioStreamWAV` synthesizer (`scripts/autoload/audio_manager.gd`)
- **Save System:** Persistent progression & best grades via `ConfigFile` (`scripts/autoload/save_manager.gd`)

---

## Project Structure

```text
assets/models/           # Exported .glb entities & baked PBR maps (blender/ ignored by Godot)
scenes/                  # main_menu.tscn, game.tscn
scripts/
  autoload/              # audio_manager.gd, event_bus.gd, save_manager.gd
  resources/             # room_data.gd, specimen_data.gd
  systems/               # game_controller.gd, specimen_agent.gd, power_system.gd,
                         # facility_3d.gd, facility_map.gd, entity_actor_3d.gd
  ui/                    # main_menu.gd, security_monitor.gd, office_camera_3d.gd, ui_theme.gd
tools/                   # Blender 5.3 Python model, PBR bake & animation scripts
```

---

## Exporting for Web (itch.io / GitHub Pages / Netlify)

`export_presets.cfg` is pre-configured for **single-threaded WebGL2** (`thread_support=false`), so it runs smoothly on **itch.io**, **GitHub Pages**, **Netlify**, and **Vercel** without requiring COOP/COEP headers.

1. In Godot 4.8, go to **Editor → Manage Export Templates** and install the `4.8-stable` templates.
2. Go to **Project → Export…**, select the **Web** preset, and click **Export Project** (`builds/web/index.html`).
3. Zip the contents inside `builds/web/` (making sure `index.html` is at the root of the zip).
4. **Publish on itch.io:** Create a new project → *Kind of project: HTML* → upload the `.zip` → check *"This file will be played in the browser"* → set viewport to `1280 × 720`.
5. **Or Windows Desktop:** Select the **Windows Desktop** preset → click **Export Project** (`builds/windows/Solution.exe`, PCK embedded).

---

## Notes on Rendering

- **Desktop (`Forward+`):** ACES Filmic Tonemapping, SSAO, HDR Glow, and Volumetric Fog.
- **Web (`GL Compatibility / WebGL2`):** Automatically selected via `renderer/rendering_method.web="gl_compatibility"` in `project.godot`. Volumetric fog and SSAO gracefully degrade while PBR normal/roughness/detail maps, dynamic lights, shadows, particles, and ACES tonemapping remain active.

---

*Built as a Game Development & 3D Horror Pipeline Portfolio Project.*

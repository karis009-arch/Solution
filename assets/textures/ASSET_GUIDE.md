# Asset Replacement Guide (SECTOR-07)

Place `.png`, `.webp`, or `.jpg` images at the paths below. The game automatically loads any file it finds and falls back to procedural graphics for any missing asset.

## Office (`assets/textures/office/`)
- `office_bg.png` — `1800 × 720` panoramic office background (left door at x=90..265, right door at x=1535..1710)
- `door_left.png` — `175 × 420` steel blast door shutter (left)
- `door_right.png` — `175 × 420` steel blast door shutter (right)

## Security Cameras (`assets/textures/cameras/`)
- `cam_01.png` — Cryo Containment (`780 × 560` or 16:9)
- `cam_02.png` — Bio-Lab Corridor
- `cam_03.png` — Server Core
- `cam_04.png` — West Airlock Hall
- `cam_05.png` — East Ventilation
- `cam_06.png` — Power Substation

## Specimens (`assets/textures/specimens/`)
- `<id>_cam.png` — Transparent PNG shown on CCTV (`stalker_cam.png`, `echo_cam.png`, `volt_cam.png`)
- `<id>_door.png` — Transparent PNG shown outside the office doorway when the hallway light is on
- `<id>_jumpscare.png` — Jumpscare graphic (`stalker_jumpscare.png`, `echo_jumpscare.png`, `volt_jumpscare.png`)

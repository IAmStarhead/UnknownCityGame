# Spawn location defect — 2026-12-01

## Symptom

The player appeared inside the blue low-lying surface when the imported `realistic_city.glb` map loaded. This was reproduced in the Godot WebAssembly/Chromium preview and confirmed against the imported map's collision geometry.

## Findings

- `CityGenerator` imports the city at scale `0.01` and offset `(-1318.13, 0.154, 796.47)`.
- At world origin, the highest collision surface is about `y=0.2`; at `(x=0, z=-250)`, the paved city surface is about `y=8.0`.
- The main scene originally placed the player at `(0, 0, 0)`, below the nearby paved area.
- The successful browser import reported 111 mesh nodes and 103 static trimesh colliders; the previous screenshot visibly placed the player in the low blue area.

## Change

On successful imported-city load, `CityGenerator` now moves the player to `IMPORTED_CITY_SPAWN = (0, 8.3, -250)`, just above the tested paved surface. The fallback-city path keeps its original origin spawn, so running without the imported map does not place the player outside the fallback geometry.

The smoke test now distinguishes imported-city and fallback-city layouts and checks the imported-map spawn is grounded and within 0.5 m of its configured marker.

## Verification

- GDScript formatting and lint: pass.
- Godot headless smoke: imported map and colliders pass; player is grounded at imported-city spawn (0.29 m from marker); jump, grapple, and main scene checks pass.
- The full legacy smoke command still exits nonzero because its animation assertion requires fixed `unarmed_*` names while the selected native model is Batman. This is unrelated to spawn and should be updated separately to validate the controller's clip aliases.
- Chromium/SwiftShader visual capture after the production spawn logic was synced into the temporary web-review copy: `screenshots/browser-preview-map-spawn-fixed-2026-12-01.png`. The player is visibly on the paved surface with the city in the foreground.
- For this browser-only capture, a temporary texture-reference hint was added only in `/tmp/unknowncity-webreview/project` to stage the GLB's 94 extracted image files; no such temporary list was added to the repository.

## Handoff

The spawn defect is fixed for the imported map and has a regression check. The new screenshot is the visual confirmation. Remaining separate items: stale animation-name expectations in the smoke test and the browser review's temporary loose-texture staging workaround.

# Free asset sources and licenses

The optional prototype asset bundle is downloaded into the git-ignored `assets_heavy/` directory with `python tools/install_free_assets.py`. The installer pins GitHub blob object IDs and verifies each downloaded Git object hash before use.

## Player model and animation

- **Player model:** `player_base.glb`, made with MPFB2 / MakeHuman. The source project identifies the model as **CC0 1.0** and describes it as a 1.75 m, Y-up, +Z-facing character with a 53-bone `mixamorig` rig. Source and asset credits: [sthak34-sudo/UIC-campus-game — CREDITS.md](https://github.com/sthak34-sudo/UIC-campus-game/blob/main/CREDITS.md).
- **Animation clips:** `player_anims_cc0.glb`, from Quaternius' **Universal Animation Library (Standard)**, **CC0 1.0**, retargeted by the source project onto the same character skeleton. Source: [Quaternius Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html).
- The installer removes unsupported KTX2 texture references, keeps the highest model LOD, assigns simple blue-suit/skin/hair material colors, and generates `player_godot.glb` by combining the matching mesh and animation channels for Godot's native glTF importer. The source mesh and animation clips remain CC0 assets.

## City environment

- **City Builder:** Kenney, including the road tiles and low-rise buildings used by the prototype. **CC0 / public domain**. Original pack: [Kenney City Builder](https://kenney.nl/assets/city-builder). The source mirror includes the [CC0 license notice](https://github.com/RezLala/Render3DLibrary/blob/main/Props/KenneyCityBuilder/LICENSE.txt).
- **City Kit Commercial:** Kenney, including office buildings and skyscrapers. **CC0 1.0**, including personal, educational, and commercial use. Original pack: [Kenney City Kit Commercial](https://kenney.nl/assets/city-kit-commercial). The source mirror includes the [CC0 license notice](https://github.com/RezLala/Render3DLibrary/blob/main/Props/KenneyCityKitCommercial/LICENSE.txt).
- Asset mirror used by the pinned downloader: [RezLala/Render3DLibrary](https://github.com/RezLala/Render3DLibrary).

Attribution is not required under CC0; sources are recorded here for provenance and courtesy.

## Additional characters and imported city (provided in `main`)

- **Hatch Batman** (`hatch_batman.glb`): model by nitwit.friends, Sketchfab page labels it CC BY 4.0. Credit: [Hatch Batman](https://sketchfab.com/3d-models/hatch-batman-d5bf95c4f6ca4752aedc462307c46f5c). The runtime scales it for the player capsule and adds an original procedural grapple bracer; model page describes a game rig but does not promise licensed Batman IP or a separated cape mesh.
- **80's mystery biker** (`80s_mystery_biker.glb`): model page by thomasdonovan26 labels it CC BY 4.0 and states that it is a re-upload from Steam Workshop, re-rigged with AccuRig. Credit: [80's mystery biker](https://sketchfab.com/3d-models/80s-mystery-biker-98464f40e6bb48ffa424be880f217a8b); original Workshop link listed on its page: [item 316129751](https://steamcommunity.com/sharedfiles/filedetails/?id=316129751). Rights in the original Workshop asset are not independently confirmed.
- **Realistic city** (`realistic_city.glb`): city by Pasha with collaborator Katydid; Sketchfab page labels it CC BY 4.0. Credit: [Realistic city](https://sketchfab.com/3d-models/realistic-city-8dbfd6fc44c046c68853d9c95cc2918c). Imported scale/position and generated static collision meshes are project-side changes.

CC BY attribution and modifications must be preserved in distributed builds. A platform license label is not independent verification of third-party character rights.

## Grappling physics

- The spring-and-damper tether model in `scripts/player/grapple_tool.gd` is adapted from [OverlordDestro/DestroHook](https://github.com/OverlordDestro/DestroHook), a Godot 4.3 3D spring-based grappling add-on. The source project is MIT-licensed; its license notice is preserved at `third_party/destrohook/LICENSE`. This project keeps its own player controller, raycast, rope drawing, and controls, while adapting the source spring/damping force calculation for this CharacterBody3D. The original addon documents reel-in/out and jump thrust; our wheel controls shorten/lengthen the rope and Space releases with retained swing momentum plus a small launch impulse.

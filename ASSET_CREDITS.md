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

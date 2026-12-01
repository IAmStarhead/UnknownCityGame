# UnknownCityGame

The active prototype is migrating to **Godot 4.7**. `project.godot` at the repository root is the new project entry point; `main.py` and `src/` are retained only as legacy Ursina reference code during the migration.

## Windows setup

1. Install Godot 4.7 (standard build, not .NET required) and open this repository's `project.godot`.
2. Install Python 3.10+ if it is not already available; Python is used only by the pinned asset installer.
3. In PowerShell, from the repository root, prepare the ignored CC0 asset bundle:

   ```powershell
   python tools/install_free_assets.py
   ```

   This writes the original GLBs under `assets_heavy/` and combines the player mesh and 16 animation clips into `assets_heavy/characters/player_godot.glb`, which Godot imports as a single animated character scene.
4. Let Godot finish importing assets, then press **F6** to run `scenes/main.tscn` or **F5** to run the project.

The project's location may contain Cyrillic characters; the Godot migration is intended to run without asking users to move their checkout. Heavy assets are not tracked in Git and need to be installed in each fresh checkout.

## Godot headless smoke check

After the editor has imported the project, with Godot's executable available on `PATH`:

```powershell
godot --headless --path . --script res://tests/godot_smoke_test.gd
```

The test writes `runtime_check_report_godot.txt`. It checks scene loading, animation aliases for the active human model, grounded spawn on the imported map (or fallback-city geometry), camera roll, jump input, and grapple raycast. Headless checks do not assess visual quality or target-hardware performance; inspect the scene in the editor as well. The sandbox WebAssembly/Chromium experiment and its limitations are documented in `reports/godot_environment_integration_2026-12-01.md`.

## Legacy Ursina prototype

The old Python entry point remains available for reference only:

```powershell
python -m pip install -r requirements.txt
python main.py
```

Do not use its `runtime_check_report.txt` to validate the Godot migration; use the Godot smoke report instead.

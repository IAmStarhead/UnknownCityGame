# UnknownCityGame

## Run on Windows (PowerShell)

From the repository folder:

```powershell
python -m pip install -r requirements.txt
python tools/install_free_assets.py
python main.py
```

The project can start without `assets_heavy/`, but it will show a temporary
primitive placeholder instead of the human GLB. The placeholder is not the
intended final character. The asset installer downloads the pinned CC0 character,
animation, and city files into the ignored `assets_heavy/` directory.

## Automated runtime check

Run this from the repository folder after installing dependencies (and, for the
full character/animation check, after installing assets):

```powershell
python tools/self_check.py
```

It writes `runtime_check_report.txt` in the repository root. The report checks
GLB loading, required animation clips, sampled movement of the character's
skeleton joints, animation-state mappings, city setup, camera roll, jump physics,
and grapple raycasts. It reports missing optional assets as warnings and exits
with an error code for failed runtime checks. This is not a visual-quality test:
inspect the character and animation poses in a game window as well.

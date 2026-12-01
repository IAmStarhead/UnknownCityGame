"""Headless runtime self-check; writes a plain-text report for this checkout.

Run from the project root with ``python tools/self_check.py``. This verifies
asset loading, animation state wiring and sampled joint movement, basic city
construction, camera roll, jump physics, and grapple raycasts. It cannot replace
visual playtesting in a real game window.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import importlib.metadata
import platform
from pathlib import Path
import sys


ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

BODY_PATH = ROOT / "assets_heavy" / "characters" / "player_base.glb"
ANIMATION_PATH = ROOT / "assets_heavy" / "characters" / "player_anims_cc0.glb"
REQUIRED_CLIPS = {
    "unarmed_idle", "unarmed_walk", "unarmed_run", "unarmed_jump", "fall", "land",
}
ANIMATION_STATES = {
    "idle": "unarmed_idle",
    "walk": "unarmed_walk",
    "run": "unarmed_run",
    "jump": "unarmed_jump",
    "fall": "fall",
    "land": "land",
    "grapple": "jump",
}
JOINT_NAMES = (
    "mixamorig:Hips", "mixamorig:Spine", "mixamorig:LeftUpLeg",
    "mixamorig:RightUpLeg", "mixamorig:LeftArm", "mixamorig:RightArm",
)


class SelfCheck:
    def __init__(self):
        self.entries: list[tuple[str, str]] = []

    def record(self, level: str, message: str) -> None:
        self.entries.append((level, message))
        print(f"[{level}] {message}")

    def pass_(self, message: str) -> None:
        self.record("PASS", message)

    def warn(self, message: str) -> None:
        self.record("WARN", message)

    def fail(self, message: str) -> None:
        self.record("FAIL", message)

    def report(self) -> str:
        failures = sum(level == "FAIL" for level, _ in self.entries)
        warnings = sum(level == "WARN" for level, _ in self.entries)
        overall = "FAIL" if failures else "WARN" if warnings else "PASS"
        lines = [
            "UnknownCityGame — automated runtime self-check",
            f"Generated (UTC): {datetime.now(timezone.utc).isoformat(timespec='seconds')}",
            f"Overall: {overall} | failures: {failures} | warnings: {warnings}",
            f"Python: {sys.version.split()[0]} | OS: {platform.platform()}",
            "",
            "Checks:",
        ]
        lines.extend(f"[{level}] {message}" for level, message in self.entries)
        lines.extend([
            "",
            "Limits:",
            "- Headless checks verify runtime wiring and that animation clips move sampled joints.",
            "- They cannot judge whether the character, animation style, camera framing, or city looks good.",
            "- Review those visually in a real game window; this report does not claim visual approval.",
        ])
        return "\n".join(lines) + "\n"


def _file_info(path: Path) -> str:
    if not path.is_file():
        return f"missing: {path.relative_to(ROOT)}"
    return f"present: {path.relative_to(ROOT)} ({path.stat().st_size:,} bytes)"


def _matrix_snapshot(joints, actor) -> tuple[float, ...]:
    values = []
    for joint in joints:
        matrix = joint.getMat(actor)
        values.extend(matrix.getCell(row, col) for row in range(4) for col in range(4))
    return tuple(values)


def _animation_checks(check: SelfCheck, character, application) -> None:
    if not character.has_human_model:
        check.warn("Human GLB is not active: only the temporary primitive fallback is available.")
        if character.load_error:
            check.warn(f"Human model loader error: {character.load_error}")
        elif not BODY_PATH.is_file():
            check.warn(f"Human model file is missing: {BODY_PATH}")
        check.warn("Install assets with: python tools/install_free_assets.py")
        return

    actor = character.actor
    available = set(actor.getAnimNames())
    missing = sorted(REQUIRED_CLIPS - available)
    if missing:
        check.fail(f"Required animation clips are missing: {', '.join(missing)}")
        return
    check.pass_(f"Human model loaded with {len(available)} animation clips; all required clips are present.")

    joints = []
    for name in JOINT_NAMES:
        joint = actor.exposeJoint(None, "modelRoot", name)
        if not joint.isEmpty():
            joints.append(joint)
    if len(joints) < 4:
        check.fail(f"Animation test could expose only {len(joints)} of {len(JOINT_NAMES)} expected joints.")
        return

    # Pose three distinct points in each cycle and compare sampled skeleton
    # transforms. This detects clips that are named/loaded but don't animate.
    actor.stop()
    scores = []
    for clip_name in sorted(REQUIRED_CLIPS):
        control = actor.getAnimControl(clip_name)
        if control is None or control.getNumFrames() < 2 or control.getFrameRate() <= 0:
            check.fail(f"Clip {clip_name!r} has invalid frame data.")
            continue
        frames = sorted({0, control.getNumFrames() // 2, control.getNumFrames() - 1})
        snapshots = []
        for frame in frames:
            actor.pose(clip_name, frame)
            application.base.taskMgr.step()
            snapshots.append(_matrix_snapshot(joints, actor))
        motion = sum(
            abs(before - after)
            for first, second in zip(snapshots, snapshots[1:])
            for before, after in zip(first, second)
        )
        duration = control.getNumFrames() / control.getFrameRate()
        scores.append((clip_name, motion))
        if motion <= 0.05:
            check.fail(f"Clip {clip_name!r} has no measurable sampled joint motion (score {motion:.4f}).")
        else:
            check.pass_(
                f"Animation {clip_name}: {control.getNumFrames()} frames, "
                f"{duration:.2f}s, sampled joint motion {motion:.3f}."
            )

    if scores and all(score > 0.05 for _, score in scores):
        check.pass_("All required clips visibly change sampled skeleton joint transforms in the headless pose test.")

    # Verify each game state selects the intended clip, including the grapple
    # state mapping to the available jump pose until a dedicated grapple clip exists.
    mapping_errors = []
    for state, expected_clip in ANIMATION_STATES.items():
        character.play(state)
        active = actor.getCurrentAnim()
        if active != expected_clip:
            mapping_errors.append(f"{state}->{active!r}, expected {expected_clip!r}")
    if mapping_errors:
        check.fail("Animation state mapping failed: " + "; ".join(mapping_errors))
    else:
        check.pass_("Idle, movement, jump, fall, land, and grapple states select the expected clips.")


def run_checks(check: SelfCheck) -> None:
    check.record("INFO", f"Character asset: {_file_info(BODY_PATH)}")
    check.record("INFO", f"Animation asset: {_file_info(ANIMATION_PATH)}")
    try:
        gltf_version = importlib.metadata.version("panda3d-gltf")
        check.pass_(f"panda3d-gltf installed ({gltf_version}).")
    except importlib.metadata.PackageNotFoundError:
        check.warn("panda3d-gltf package metadata not found; GLB loading may fail in this Python environment.")

    try:
        from ursina import Entity, Ursina, application, camera, time
        # Ursina normally resolves relative asset paths against sys.argv[0].
        # For this tool that would be tools/, but game code expects repo root.
        application.asset_folder = ROOT
        from src.player.character import CharacterVisual
        from src.player.controller import PlayerController
        from src.world.test_city import create_test_city

        app = Ursina(window_type="none", editor_ui_enabled=False, development_mode=False)
    except Exception as error:
        check.fail(f"Could not initialize the headless Ursina runtime: {type(error).__name__}: {error}")
        return

    try:
        # An isolated visual keeps the game's controller from changing states
        # while the animation pose test samples clips.
        visual_parent = Entity(name="self_check_character_root")
        visual = CharacterVisual(parent=visual_parent)
        _animation_checks(check, visual, application)

        city = create_test_city()
        buildings = [entity for entity in city if entity.name.startswith("building_")]
        asset_buildings = [entity for entity in buildings if getattr(entity, "uses_asset_model", False)]
        if len(buildings) == 18:
            check.pass_(f"Test city created {len(buildings)} buildings and {len(city)} world entities.")
        else:
            check.fail(f"Expected 18 city buildings, found {len(buildings)}.")
        if len(asset_buildings) == len(buildings):
            check.pass_(f"All {len(buildings)} city buildings are backed by GLB files.")
        else:
            check.warn(
                f"City building models backed by GLB files: {len(asset_buildings)}/{len(buildings)}; "
                "the rest use fallback geometry."
            )

        player = PlayerController()
        if player.grounded:
            check.pass_("Player starts grounded on the test-city surface.")
        else:
            check.fail("Player did not detect the test-city ground at spawn.")

        yaw_rolls = []
        for yaw in (0, 45, 90, 180, 270, 359):
            player.yaw = yaw
            player.camera_pitch = 32
            player._update_camera(1 / 60)
            yaw_rolls.append(abs(float(camera.rotation_z)))
        max_roll = max(yaw_rolls, default=0)
        if max_roll < 0.01:
            check.pass_(f"Camera roll stayed level across 6 yaw angles (maximum {max_roll:.4f} degrees).")
        else:
            check.fail(f"Camera developed roll while orbiting (maximum {max_roll:.3f} degrees).")
        player.yaw = 0
        player.camera_pitch = 12
        player._update_camera(1 / 60)

        if player.grounded:
            start_y = player.y
            player.input("space")
            for _ in range(8):
                time.dt = 1 / 60
                player.update()
            if player.y > start_y + 0.25 and player.velocity.y > 0:
                check.pass_(f"Jump physics advanced the player upward to y={player.y:.2f}.")
            else:
                check.fail("Jump input did not produce upward motion.")
        else:
            check.warn("Jump test skipped because the player did not start grounded.")

        # Put a temporary broad collider on the camera ray so this checks the
        # grapple input/raycast path deterministically, independent of city layout.
        test_target = Entity(
            name="self_check_grapple_target", model="cube", collider="box",
            position=camera.world_position + camera.forward * 7,
            scale=(3, 3, 3),
        )
        player._fire_grapple()
        if player.is_grappling and player.grapple_point is not None:
            check.pass_("Grapple raycast acquired a test surface and created an anchor point.")
        else:
            check.fail("Grapple raycast did not acquire the test surface.")
        player._release_grapple()
        test_target.disable()

        # This test is automated but deliberately does not assert aesthetics.
        check.warn("Visual presentation remains ungraded: inspect the human model and poses in an actual window.")
        visual_parent.disable()
    except Exception as error:
        check.fail(f"Runtime check raised {type(error).__name__}: {error}")
    finally:
        try:
            app.destroy()
        except Exception:
            pass


def main() -> int:
    parser = argparse.ArgumentParser(description="Run UnknownCityGame's headless runtime self-check")
    parser.add_argument(
        "--output", type=Path, default=ROOT / "runtime_check_report.txt",
        help="report path (default: runtime_check_report.txt in the project root)",
    )
    args = parser.parse_args()

    check = SelfCheck()
    run_checks(check)
    report = check.report()
    output = args.output if args.output.is_absolute() else ROOT / args.output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(report, encoding="utf-8")
    print(f"\nReport written to: {output}")
    return 1 if any(level == "FAIL" for level, _ in check.entries) else 0


if __name__ == "__main__":
    raise SystemExit(main())

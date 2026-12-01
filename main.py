"""Entry point for the UnknownCityGame graybox prototype."""

import argparse
import os
import sys


def input(key):
    """Capture the mouse on click and quit cleanly with Escape."""
    from ursina import application, mouse

    if key == "left mouse down":
        mouse.locked = True
        mouse.visible = False
    elif key == "escape":
        mouse.locked = False
        mouse.visible = True
        if application.base:
            application.base.userExit()


def _parse_args():
    parser = argparse.ArgumentParser(description="UnknownCityGame prototype")
    parser.add_argument(
        "--screenshot", action="store_true",
        help="save one rendered frame to screenshots/last_frame.png and exit",
    )
    args, unknown = parser.parse_known_args()
    if unknown:
        print(f"Ignoring unknown arguments: {' '.join(unknown)}")
    # Ursina/Panda3D also inspect argv; keep our custom switch from reaching them.
    sys.argv = [sys.argv[0]]
    return args


def main():
    args = _parse_args()

    from ursina import Text, Ursina, application, color, mouse, window, invoke
    from panda3d.core import Filename, PNMImage

    from src.player.controller import PlayerController
    from src.world.test_city import create_test_city

    app = Ursina(title="UnknownCityGame — Graybox Prototype", size=(1280, 720), borderless=False)
    window.fps_counter.enabled = True
    window.color = color.rgb(135, 206, 235)

    create_test_city()
    PlayerController(position=(0, 0, 0))
    Text(
        text="Click to capture mouse   WASD move   Shift sprint   Space jump   Esc quit",
        origin=(-0.5, 0), position=(-0.48, 0.46), scale=0.8,
        background=True, color=color.white,
    )

    if args.screenshot:
        def save_screenshot_and_quit():
            output_path = os.path.join(os.path.dirname(__file__), "screenshots", "last_frame.png")
            os.makedirs(os.path.dirname(output_path), exist_ok=True)
            image = PNMImage()
            if not app.win.getScreenshot(image):
                raise RuntimeError("Panda3D could not capture the rendered frame")
            if not image.write(Filename.fromOsSpecific(os.path.abspath(output_path))):
                raise RuntimeError(f"Could not save screenshot to {output_path}")
            print(f"Screenshot saved: {output_path}")
            app.userExit()

        # Let Ursina render the initial scene before grabbing the back buffer.
        invoke(save_screenshot_and_quit, delay=0.75)

    app.run()


if __name__ == "__main__":
    main()

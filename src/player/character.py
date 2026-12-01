"""Asset-backed human character with an articulated primitive fallback."""

from pathlib import Path

from ursina import Entity, Vec3, color, time


_ROOT = Path(__file__).resolve().parents[2]
_BODY_PATH = _ROOT / "assets_heavy" / "characters" / "player_base.glb"
_ANIMATION_PATH = _ROOT / "assets_heavy" / "characters" / "player_anims_cc0.glb"


class CharacterVisual(Entity):
    """Render an actual human GLB when installed, otherwise a simple placeholder."""

    def __init__(self, parent):
        super().__init__(
            parent=parent, name="player_visual", model=None,
            add_to_scene_entities=False,
        )
        self.actor = None
        self.animation_root = None
        self.animations = set()
        self.current_state = None
        self._parts = {}

        if _BODY_PATH.is_file() and _ANIMATION_PATH.is_file():
            try:
                self._load_animated_human()
            except Exception as error:
                print(f"Could not load CC0 human model ({error}); using primitive fallback.")
                self._make_fallback_person()
        else:
            self._make_fallback_person()
            print(
                "CC0 human assets are not installed. Run "
                "python tools/install_free_assets.py for the human model and animations."
            )

    @property
    def has_human_model(self):
        return self.actor is not None

    def _load_animated_human(self):
        from direct.actor.Actor import Actor
        from ursina import application

        self.actor = Actor(str(_BODY_PATH))
        self.actor.reparentTo(self)
        # The CC0 source has a separate animation-only GLB. The asset installer
        # adds the joint declaration Panda3D's Actor loader requires.
        self.animation_root = application.base.loader.loadModel(str(_ANIMATION_PATH))
        for anim_path in self.animation_root.findAllMatches("**/+AnimBundleNode"):
            clip_name = anim_path.node().getBundle().getName()
            self.actor.loadAnims({clip_name: anim_path})
            self.animations.add(clip_name)

        self.actor.bindAllAnims()
        self._play_clip("unarmed_idle", loop=True)

    def _make_fallback_person(self):
        """Build a recognizable person silhouette while downloaded assets are absent."""
        skin = color.rgb32(184, 132, 93)
        suit = color.rgb32(36, 74, 120)
        trousers = color.rgb32(33, 43, 58)
        dark = color.rgb32(28, 28, 31)

        def part(name, model, position, scale, tint, origin_y=0):
            entity = Entity(
                parent=self, name=name, model=model, position=position,
                scale=scale, color=tint, origin_y=origin_y,
                add_to_scene_entities=False,
            )
            self._parts[name] = entity
            return entity

        part("torso", "cube", (0, 1.12, 0), (0.52, 0.7, 0.28), suit)
        part("head", "sphere", (0, 1.66, 0), (0.29, 0.34, 0.29), skin)
        part("hair", "sphere", (0, 1.79, -0.015), (0.29, 0.18, 0.29), dark)
        part("left_arm", "cube", (-0.37, 1.12, 0), (0.19, 0.68, 0.2), suit, origin_y=0.42)
        part("right_arm", "cube", (0.37, 1.12, 0), (0.19, 0.68, 0.2), suit, origin_y=0.42)
        part("left_hand", "sphere", (-0.37, 0.77, 0), (0.16, 0.17, 0.16), skin)
        part("right_hand", "sphere", (0.37, 0.77, 0), (0.16, 0.17, 0.16), skin)
        part("left_leg", "cube", (-0.15, 0.39, 0), (0.22, 0.76, 0.23), trousers, origin_y=0.45)
        part("right_leg", "cube", (0.15, 0.39, 0), (0.22, 0.76, 0.23), trousers, origin_y=0.45)
        part("left_boot", "cube", (-0.15, 0.05, 0.08), (0.24, 0.16, 0.38), dark)
        part("right_boot", "cube", (0.15, 0.05, 0.08), (0.24, 0.16, 0.38), dark)

    def play(self, state):
        if state == self.current_state:
            return
        self.current_state = state
        clips = {
            "idle": "unarmed_idle",
            "walk": "unarmed_walk",
            "run": "unarmed_run",
            "jump": "unarmed_jump",
            "fall": "fall",
            "grapple": "jump",
            "land": "land",
        }
        clip = clips.get(state, "unarmed_idle")
        if self.actor:
            self._play_clip(clip, loop=state != "land")

    def _play_clip(self, clip_name, loop=True):
        if not self.actor or clip_name not in self.animations:
            return
        if loop:
            self.actor.loop(clip_name)
        else:
            self.actor.play(clip_name)

    def update_fallback(self, state, phase):
        if self.actor:
            return
        swing = 0
        if state in ("walk", "run"):
            swing = (1 if state == "run" else 0.65) * __import__("math").sin(phase)
        elif state == "jump":
            swing = 0.55
        elif state == "grapple":
            swing = 0.9
        for key, entity in self._parts.items():
            if key == "left_leg":
                entity.rotation_x = swing * 34
            elif key == "right_leg":
                entity.rotation_x = -swing * 34
            elif key == "left_arm":
                entity.rotation_x = -swing * 32
            elif key == "right_arm":
                entity.rotation_x = swing * 32

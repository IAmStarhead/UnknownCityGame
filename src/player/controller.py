"""Third-person movement, jump, inertia, and CC0 grapple controller."""

from math import cos, radians, sin

from ursina import (
    Entity, Text, Vec3, camera, color, held_keys, mouse, raycast, scene, time,
)
from ursina.collider import BoxCollider

from src.player.character import CharacterVisual


class PlayerController(Entity):
    def __init__(self, position=(0, 0, 0)):
        # Keep movement/collision on a stable root; the articulated Actor is visual-only.
        super().__init__(name="player", model=None, position=position)
        self.collider = BoxCollider(self, center=(0, 0.9, 0), size=(0.78, 1.8, 0.68))

        self.walk_speed = 5.0
        self.sprint_speed = 9.0
        self.ground_acceleration = 34.0
        self.air_acceleration = 8.0
        self.ground_friction = 18.0
        self.air_drag = 0.8
        self.jump_speed = 13.0
        self.gravity = 38.0
        self.velocity = Vec3(0, 0, 0)
        self.grounded = self._ground_hit() is not None
        self._land_timer = 0.0

        self.yaw = 0.0
        self.camera_pitch = 12.0
        self.mouse_sensitivity = 90.0
        self.camera_distance = 8.0
        self.camera_target_height = 1.2
        self.camera_min_distance = 2.5
        self.camera_smoothness = 8.0
        self._camera_ready = False

        self.character = CharacterVisual(parent=self)
        self._animation_phase = 0.0
        self._current_state = "idle"

        self.is_grappling = False
        self.grapple_point = None
        self.grapple_range = 78.0
        self.grapple_acceleration = 58.0
        self.grapple_max_speed = 27.0
        self.rope = Entity(
            name="grapple_rope", parent=scene, model="cube",
            color=color.rgb32(220, 205, 160), scale=(0.035, 0.035, 1),
            enabled=False,
        )
        self.reticle = Text(
            parent=camera.ui, text="+", origin=(0, 0), position=(0, 0),
            scale=1.15, color=color.rgb32(22, 30, 40),
        )

        camera.fov = 80
        self._update_camera(0)

    def update(self):
        dt = min(time.dt, 0.05)
        if mouse.locked:
            self.yaw += mouse.velocity[0] * self.mouse_sensitivity
            self.camera_pitch = max(
                5, min(60, self.camera_pitch - mouse.velocity[1] * self.mouse_sensitivity)
            )

        was_grounded = self.grounded
        ground_hit = self._ground_hit()
        self.grounded = ground_hit is not None and self.velocity.y <= 0
        if self.grounded:
            self.y = ground_hit.world_point.y
            self.velocity.y = 0
            if not was_grounded:
                self._land_timer = 0.4
        elif self._land_timer > 0:
            self._land_timer = max(0, self._land_timer - dt)

        self._update_motion(dt)
        self._move_horizontal(self.velocity.x * dt, self.velocity.z * dt)

        # Gravity remains active during a grapple; the cable contributes a strong
        # pull while the velocity integration preserves swing momentum.
        if self.is_grappling and self.grapple_point is not None:
            hand = self.world_position + Vec3(0, 1.25, 0)
            to_anchor = self.grapple_point - hand
            distance = to_anchor.length()
            if distance < 1.35:
                self._release_grapple()
            elif distance > 0:
                self.velocity += to_anchor.normalized() * self.grapple_acceleration * dt
                speed = self.velocity.length()
                if speed > self.grapple_max_speed:
                    self.velocity = self.velocity.normalized() * self.grapple_max_speed

        self.velocity.y -= self.gravity * dt
        previous_y = self.y
        self.y += self.velocity.y * dt

        landing_hit = self._ground_hit()
        if landing_hit and self.velocity.y <= 0 and self.y <= landing_hit.world_point.y + 0.03:
            self.y = landing_hit.world_point.y
            self.velocity.y = 0
            if not self.grounded:
                self._land_timer = 0.4
            self.grounded = True
        elif self.y < previous_y or self.velocity.y > 0:
            self.grounded = False

        if self.y < -25:
            self.position = (0, 0, 0)
            self.velocity = Vec3(0, 0, 0)
            self._release_grapple()
            self.grounded = True

        self._update_rope()
        self._update_character_state(dt)
        self._update_camera(dt)

    def input(self, key):
        if key == "space":
            if self.is_grappling:
                self._release_grapple(launch=True)
            elif self.grounded:
                self.velocity.y = self.jump_speed
                self.grounded = False
                self._land_timer = 0
                self._set_state("jump")
            return True

        if key in ("e", "right mouse down"):
            if self.is_grappling:
                self._release_grapple()
            else:
                self._fire_grapple()
            return True
        return False

    def _update_motion(self, dt):
        forward = Vec3(sin(radians(self.yaw)), 0, cos(radians(self.yaw)))
        right = Vec3(forward.z, 0, -forward.x)
        move = forward * (held_keys["w"] - held_keys["s"])
        move += right * (held_keys["d"] - held_keys["a"])

        horizontal = Vec3(self.velocity.x, 0, self.velocity.z)
        if move.length() > 0:
            direction = move.normalized()
            top_speed = self.sprint_speed if held_keys["shift"] else self.walk_speed
            target = direction * top_speed
            accel = self.ground_acceleration if self.grounded else self.air_acceleration
            horizontal = self._move_towards(horizontal, target, accel * dt)
        elif self.grounded:
            horizontal = self._move_towards(horizontal, Vec3(0, 0, 0), self.ground_friction * dt)
        else:
            horizontal *= max(0, 1 - self.air_drag * dt)

        self.velocity.x = horizontal.x
        self.velocity.z = horizontal.z

    @staticmethod
    def _move_towards(current, target, max_delta):
        difference = target - current
        length = difference.length()
        if length <= max_delta or length == 0:
            return target
        return current + difference * (max_delta / length)

    def _ground_hit(self):
        hit = raycast(
            self.world_position + Vec3(0, 0.18, 0), Vec3(0, -1, 0),
            distance=0.5, ignore=[self],
        )
        return hit if hit.hit else None

    def _move_horizontal(self, dx, dz):
        for delta, axis in ((dx, Vec3(1, 0, 0)), (dz, Vec3(0, 0, 1))):
            distance = abs(delta)
            if distance < 1e-6:
                continue
            direction = axis if delta > 0 else -axis
            allowed = distance
            for height in (0.35, 1.25):
                hit = raycast(
                    self.world_position + Vec3(0, height, 0), direction,
                    distance=distance + 0.43, ignore=[self],
                )
                if hit.hit:
                    allowed = min(allowed, max(0, hit.distance - 0.43))
            self.position += direction * allowed
            if allowed + 1e-4 < distance:
                if axis.x:
                    self.velocity.x = 0
                else:
                    self.velocity.z = 0

    def _fire_grapple(self):
        origin = camera.world_position
        direction = camera.forward.normalized()
        hit = raycast(origin, direction, distance=self.grapple_range, ignore=[self])
        if not hit.hit:
            return
        self.is_grappling = True
        self.grapple_point = Vec3(hit.world_point)
        self.rope.enabled = True
        self._set_state("grapple")

    def _release_grapple(self, launch=False):
        if launch:
            self.velocity.y = max(self.velocity.y, self.jump_speed * 0.9)
            self.velocity += camera.forward.normalized() * 4.5
            self.grounded = False
        self.is_grappling = False
        self.grapple_point = None
        self.rope.enabled = False

    def _update_rope(self):
        if not self.is_grappling or self.grapple_point is None:
            return
        start = self.world_position + Vec3(0, 1.25, 0)
        line = self.grapple_point - start
        length = line.length()
        if length <= 0.05:
            return
        self.rope.position = start + line * 0.5
        self.rope.look_at(self.grapple_point)
        self.rope.scale = (0.035, 0.035, length)

    def _update_character_state(self, dt):
        speed = Vec3(self.velocity.x, 0, self.velocity.z).length()
        if self.is_grappling:
            state = "grapple"
        elif not self.grounded:
            state = "jump" if self.velocity.y > 0 else "fall"
        elif self._land_timer > 0:
            state = "land"
        elif speed > 1.0:
            state = "run" if held_keys["shift"] or speed > self.walk_speed * 0.82 else "walk"
        else:
            state = "idle"

        self._set_state(state)
        self._animation_phase += dt * (13 if state == "run" else 8)
        self.character.update_fallback(state, self._animation_phase)

    def _set_state(self, state):
        if state != self._current_state:
            self._current_state = state
            self.character.play(state)

    def _update_camera(self, dt):
        target = self.world_position + Vec3(0, self.camera_target_height, 0)
        yaw = radians(self.yaw)
        pitch = radians(self.camera_pitch)
        horizontal_distance = cos(pitch) * self.camera_distance
        desired = target + Vec3(
            -sin(yaw) * horizontal_distance,
            sin(pitch) * self.camera_distance,
            -cos(yaw) * horizontal_distance,
        )

        offset = desired - target
        if offset.length() > 0:
            hit = raycast(target, offset.normalized(), distance=offset.length(), ignore=[self])
            if hit.hit:
                safe_distance = max(self.camera_min_distance, hit.distance - 0.45)
                desired = target + offset.normalized() * safe_distance

        if not self._camera_ready:
            camera.position = desired
            self._camera_ready = True
        else:
            blend = min(1, self.camera_smoothness * dt)
            camera.position += (desired - camera.position) * blend
        # Set orbit orientation directly instead of look_at: look_at introduces
        # unwanted roll when the camera target moves around the player.
        camera.rotation = Vec3(self.camera_pitch, self.yaw, 0)

        speed = self.velocity.length()
        target_fov = 80 + min(15, max(0, speed - 10) * 0.8)
        camera.fov += (target_fov - camera.fov) * min(1, 6 * dt)

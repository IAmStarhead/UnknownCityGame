"""Small third-person, raycast-based graybox player controller."""

from math import radians, sin, cos

from ursina import Entity, Vec3, application, camera, color, held_keys, mouse, raycast, time


class PlayerController(Entity):
    def __init__(self, position=(0, 0, 0)):
        super().__init__(
            name="player", model="cube", color=color.rgb(52, 112, 155),
            scale=(0.75, 1.8, 0.65), origin_y=-0.5,
            position=position, collider="box",
        )
        self.walk_speed = 5.0
        self.sprint_speed = 9.0
        self.jump_speed = 7.0
        self.gravity = 20.0
        self.vertical_speed = 0.0
        self.yaw = 0.0
        self.camera_pitch = 24.0
        self.mouse_sensitivity = 120.0
        self.camera_distance = 7.0
        self.camera_target_height = 1.15
        self.camera_smoothness = 8.0
        self._camera_ready = False

        if application.base and application.base.win:
            mouse.locked = True
            mouse.visible = False
        camera.fov = 80
        self._position_camera(snap=True)

    def update(self):
        dt = min(time.dt, 0.05)
        self.yaw += mouse.velocity[0] * self.mouse_sensitivity
        self.camera_pitch = max(5, min(60, self.camera_pitch - mouse.velocity[1] * self.mouse_sensitivity))

        forward = Vec3(sin(radians(self.yaw)), 0, cos(radians(self.yaw)))
        right = Vec3(forward.z, 0, -forward.x)
        move = Vec3(0, 0, 0)
        move += forward * (held_keys["w"] - held_keys["s"])
        move += right * (held_keys["d"] - held_keys["a"])
        if move.length() > 0:
            move = move.normalized()
            speed = self.sprint_speed if held_keys["shift"] else self.walk_speed
            self._move_with_wall_checks(move * speed * dt)

        grounded = self._ground_hit() is not None
        if grounded and self.vertical_speed < 0:
            self.vertical_speed = 0
        if grounded and held_keys["space"]:
            self.vertical_speed = self.jump_speed
        self.vertical_speed -= self.gravity * dt
        self.y += self.vertical_speed * dt

        ground_hit = self._ground_hit()
        if ground_hit and self.vertical_speed <= 0 and self.y <= ground_hit.world_point.y + 0.03:
            self.y = ground_hit.world_point.y
            self.vertical_speed = 0

        self._position_camera()

    def _ground_hit(self):
        return raycast(
            self.world_position + Vec3(0, 0.12, 0), Vec3(0, -1, 0),
            distance=0.28, ignore=[self],
        )

    def _move_with_wall_checks(self, displacement):
        distance = displacement.length()
        direction = displacement.normalized()
        # Check from the torso and near the shoulders to avoid clipping at corners.
        for height in (0.35, 1.25):
            hit = raycast(
                self.world_position + Vec3(0, height, 0), direction,
                distance=distance + 0.48, ignore=[self],
            )
            if hit.hit:
                return
        self.position += displacement

    def _position_camera(self, snap=False):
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
        hit = raycast(target, offset.normalized(), distance=offset.length(), ignore=[self])
        if hit.hit:
            desired = hit.world_point + offset.normalized() * 0.25

        if snap or not self._camera_ready:
            camera.position = desired
            self._camera_ready = True
        else:
            blend = min(1, self.camera_smoothness * time.dt)
            camera.position += (desired - camera.position) * blend
        camera.look_at(target)

class_name PlayerController
extends CharacterBody3D

const CHARACTER_SCENE_PATHS := [
	"res://assets_heavy/characters/player_godot.glb",
	"res://assets_heavy/characters/player_base.glb",
]
const STATE_CLIPS := {
	"idle": "unarmed_idle",
	"walk": "unarmed_walk",
	"run": "unarmed_run",
	"jump": "unarmed_jump",
	"fall": "fall",
	"land": "land",
	"grapple": "unarmed_jump",
}

@export var walk_speed := 5.0
@export var sprint_speed := 9.0
@export var ground_acceleration := 34.0
@export var air_acceleration := 8.0
@export var ground_friction := 18.0
@export var air_drag := 0.8
@export var jump_speed := 13.0
@export var gravity := 28.0
@export var grapple_max_speed := 27.0
@export var grapple_acceleration := 58.0
@export var mouse_sensitivity := 0.0025
@export var camera_distance := 8.0

var animation_player: AnimationPlayer
var current_animation_state := ""
var yaw := 0.0
var pitch := deg_to_rad(-12.0)
var landing_timer := 0.0
var human_model_loaded := false
var character_asset_status := "not_loaded"

@onready var visual_root: Node3D = $VisualRoot
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var grapple: GrappleTool = $Grapple


func _ready() -> void:
	add_to_group("player")
	gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", gravity))
	spring_arm.spring_length = camera_distance
	spring_arm.add_excluded_object(get_rid())
	camera.current = true
	_load_character()
	visual_root.rotation.y = PI
	_update_camera_rotation()
	_play_state("idle")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			grapple.toggle()
			get_viewport().set_input_as_handled()

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_E:
			grapple.toggle()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_SPACE:
			if grapple.is_active:
				grapple.release(true)
			elif is_on_floor():
				velocity.y = jump_speed
				landing_timer = 0.0
				_play_state("jump")
			get_viewport().set_input_as_handled()

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * mouse_sensitivity
		pitch = clamp(
			pitch - event.relative.y * mouse_sensitivity, deg_to_rad(-60.0), deg_to_rad(5.0)
		)
		_update_camera_rotation()


func _physics_process(delta: float) -> void:
	var was_on_floor := is_on_floor()
	_apply_horizontal_input(delta)

	if grapple.is_active:
		var pull := grapple.pull_direction(global_position)
		if pull.length_squared() > 0.0:
			velocity += pull * grapple_acceleration * delta
			velocity = velocity.limit_length(grapple_max_speed)

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()

	if is_on_floor() and not was_on_floor:
		landing_timer = 0.35
	elif landing_timer > 0.0:
		landing_timer = maxf(0.0, landing_timer - delta)

	grapple.update_rope()
	_update_animation()
	_update_camera_fov(delta)


func _apply_horizontal_input(delta: float) -> void:
	var input_axis := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A):
		input_axis.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		input_axis.x += 1.0
	if Input.is_physical_key_pressed(KEY_W):
		input_axis.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		input_axis.y += 1.0
	input_axis = input_axis.normalized()

	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var desired := right * input_axis.x - forward * input_axis.y
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)

	if desired.length_squared() > 0.0:
		desired = (
			desired.normalized() * (sprint_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed)
		)
		var acceleration := ground_acceleration if is_on_floor() else air_acceleration
		horizontal = horizontal.move_toward(desired, acceleration * delta)
		visual_root.rotation.y = atan2(desired.x, desired.z)
	elif is_on_floor():
		horizontal = horizontal.move_toward(Vector3.ZERO, ground_friction * delta)
	else:
		horizontal *= maxf(0.0, 1.0 - air_drag * delta)

	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _load_character() -> void:
	for character_path in CHARACTER_SCENE_PATHS:
		if not ResourceLoader.exists(character_path):
			continue
		var packed := load(character_path) as PackedScene
		if packed == null:
			push_warning("Godot could not import character GLB: %s" % character_path)
			continue

		var imported_character := packed.instantiate()
		visual_root.add_child(imported_character)
		animation_player = _find_animation_player(imported_character)
		human_model_loaded = true

		if animation_player != null and not animation_player.get_animation_list().is_empty():
			character_asset_status = "animated"
			_configure_animations()
			print(
				"Godot human character loaded; animations: ", animation_player.get_animation_list()
			)
			return

		character_asset_status = "mesh_only"
		animation_player = null
		var warning := "Human mesh loaded from %s without its animation library." % character_path
		warning += " Run python tools/install_free_assets.py to build the combined Godot GLB."
		push_warning(warning)
		return

	character_asset_status = "fallback"
	push_warning(
		(
			"No Godot-importable player GLB found. Run python tools/install_free_assets.py, "
			+ "then let Godot reimport the assets."
		)
	)
	_make_fallback_character()


func _configure_animations() -> void:
	for animation_name in animation_player.get_animation_list():
		var animation := animation_player.get_animation(animation_name)
		if animation == null:
			continue
		animation.loop_mode = Animation.LOOP_NONE
		var simple_name := str(animation_name)
		var slash_index := simple_name.rfind("/")
		if slash_index >= 0:
			simple_name = simple_name.substr(slash_index + 1)
		if (
			simple_name
			in ["idle", "unarmed_idle", "walk", "unarmed_walk", "run", "unarmed_run", "fall"]
		):
			animation.loop_mode = Animation.LOOP_LINEAR


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _make_fallback_character() -> void:
	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.27
	torso_mesh.height = 0.85
	torso.mesh = torso_mesh
	torso.position.y = 1.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.12, 0.27, 0.48)
	torso.material_override = material
	visual_root.add_child(torso)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.17
	head_mesh.height = 0.34
	head.mesh = head_mesh
	head.position.y = 1.57
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.72, 0.49, 0.34)
	head.material_override = skin
	visual_root.add_child(head)


func _update_camera_rotation() -> void:
	camera_pivot.rotation = Vector3(pitch, yaw, 0.0)


func _update_camera_fov(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var target_fov := 75.0 + clampf((speed - 10.0) * 0.8, 0.0, 15.0)
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, 6.0 * delta))


func _update_animation() -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var state := "idle"
	if grapple.is_active:
		state = "grapple"
	elif not is_on_floor():
		state = "jump" if velocity.y > 0.0 else "fall"
	elif landing_timer > 0.0:
		state = "land"
	elif horizontal_speed > 1.0:
		state = (
			"run"
			if Input.is_key_pressed(KEY_SHIFT) or horizontal_speed > walk_speed * 0.82
			else "walk"
		)
	_play_state(state)


func _play_state(state: String) -> void:
	if state == current_animation_state:
		return
	current_animation_state = state
	if animation_player == null:
		return

	var clip := _clip_for_state(state)
	var selected := _find_animation_name(clip)
	if selected.is_empty():
		push_warning("Missing animation clip '%s' for state '%s'." % [clip, state])
		return
	animation_player.play(selected, 0.16)


func _clip_for_state(state: String) -> String:
	return str(STATE_CLIPS.get(state, "unarmed_idle"))


func _find_animation_name(wanted: String) -> String:
	if animation_player.has_animation(wanted):
		return wanted
	for animation_name in animation_player.get_animation_list():
		if str(animation_name).ends_with("/" + wanted):
			return str(animation_name)
	return ""

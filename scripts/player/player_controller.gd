class_name PlayerController
extends CharacterBody3D

const CHARACTER_OPTIONS := [
	{
		"label": "BATMAN",
		"paths":
		[
			"res://hatch_batman.glb",
			"res://assets_heavy/incoming_from_main/hatch_batman.glb",
		],
	},
	{
		"label": "BIKER",
		"paths":
		[
			"res://80s_mystery_biker.glb",
			"res://assets_heavy/incoming_from_main/80s_mystery_biker.glb",
		],
	},
	{
		"label": "HERO",
		"paths":
		[
			"res://assets_heavy/characters/player_godot.glb",
			"res://assets_heavy/characters/player_base.glb",
		],
	},
]
const STATE_CLIP_ALIASES := {
	"idle": ["unarmed_idle", "idle", "stand"],
	"walk": ["unarmed_walk", "walk", "Walking"],
	"run": ["unarmed_run", "run", "Running"],
	"jump": ["unarmed_jump", "jump", "jumpUp", "jumpDown"],
	"fall": ["fall", "jumpDown"],
	"land": ["land", "jumpDown"],
	"grapple": ["unarmed_jump", "jumpDown", "jump"],
}

@export var walk_speed := 5.0
@export var sprint_speed := 9.0
@export var ground_acceleration := 34.0
@export var air_acceleration := 8.0
@export var ground_friction := 18.0
@export var air_drag := 0.8
@export var jump_speed := 13.0
@export var gravity := 28.0
@export var mouse_sensitivity := 0.0025
@export var camera_distance := 8.0

var animation_player: AnimationPlayer
var current_animation_state := ""
var active_character_index := -1
var active_character_label := ""
var active_character_root: Node3D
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
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			if grapple.is_aiming:
				grapple.fire()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			grapple.set_aiming(event.pressed)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			grapple.reel(-1.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			grapple.reel(1.0)
			get_viewport().set_input_as_handled()

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_E:
			grapple.toggle()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_C:
			_cycle_character()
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

	grapple.apply_tether_physics(delta)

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


func _cycle_character() -> void:
	var next_index := (active_character_index + 1) % CHARACTER_OPTIONS.size()
	_load_character(next_index)


func _load_character(start_index := 0) -> void:
	for child in visual_root.get_children():
		child.queue_free()
	animation_player = null
	active_character_root = null
	current_animation_state = ""
	human_model_loaded = false
	character_asset_status = "not_loaded"
	active_character_label = ""

	for offset in range(CHARACTER_OPTIONS.size()):
		var option_index := (start_index + offset) % CHARACTER_OPTIONS.size()
		var option: Dictionary = CHARACTER_OPTIONS[option_index]
		for character_path in option["paths"]:
			if not ResourceLoader.exists(character_path):
				continue
			var packed := load(character_path) as PackedScene
			if packed == null:
				push_warning("Godot could not import character GLB: %s" % character_path)
				continue
			var imported_character := packed.instantiate() as Node3D
			if imported_character == null:
				continue

			active_character_index = option_index
			active_character_label = str(option["label"])
			active_character_root = imported_character
			visual_root.add_child(imported_character)
			if active_character_label == "BATMAN":
				imported_character.scale = Vector3.ONE * 0.6
			elif active_character_label == "BIKER":
				imported_character.scale = Vector3.ONE * 1.3

			var skeleton := _find_skeleton(imported_character)
			if skeleton != null:
				_attach_grapple_bracer(skeleton)
			animation_player = _find_animation_player(imported_character)
			human_model_loaded = true

			if _has_playable_animation(animation_player):
				character_asset_status = "animated"
				_configure_animations()
			else:
				character_asset_status = "mesh_only"
				animation_player = null
				push_warning(
					(
						"%s has no usable locomotion clips; loaded as a static mesh for now."
						% active_character_label
					)
				)
			print(
				"Character loaded: ",
				active_character_label,
				" from ",
				character_path,
				"; animation status: ",
				character_asset_status
			)
			_play_state("idle")
			return

	active_character_index = -1
	active_character_label = "FALLBACK"
	character_asset_status = "fallback"
	push_warning("No importable character GLB found; showing the fallback model.")
	_make_fallback_character()


func _has_playable_animation(candidate: AnimationPlayer) -> bool:
	if candidate == null:
		return false
	for animation_name in candidate.get_animation_list():
		var animation := candidate.get_animation(animation_name)
		if animation != null and animation.length > 0.02 and animation.get_track_count() > 0:
			return true
	return false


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
			simple_name.to_lower()
			in [
				"idle",
				"stand",
				"unarmed_idle",
				"walk",
				"walking",
				"unarmed_walk",
				"run",
				"running",
				"unarmed_run",
				"left strafe",
				"right strafe",
				"walk strafe left",
				"walk strafe right",
				"fall",
			]
		):
			if animation.length > 0.02:
				animation.loop_mode = Animation.LOOP_LINEAR


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _attach_grapple_bracer(skeleton: Skeleton3D) -> void:
	var bone_index := -1
	for bone_candidate in [
		"mixamorig_LeftForeArm_09",
		"mixamorig:LeftForeArm_09",
		"mixamorig:LeftForeArm",
		"CC_Base_L_Forearm_053",
		"LeftForeArm",
	]:
		bone_index = skeleton.find_bone(bone_candidate)
		if bone_index >= 0:
			break
	if bone_index < 0:
		push_warning("No left forearm bone found; grapple bracer was not attached.")
		return

	var attachment := BoneAttachment3D.new()
	attachment.name = "OriginalGrappleBracerAttachment"
	attachment.bone_name = skeleton.get_bone_name(bone_index)
	skeleton.add_child(attachment)

	var cuff := MeshInstance3D.new()
	cuff.name = "BracerCuff"
	var cuff_mesh := CylinderMesh.new()
	cuff_mesh.top_radius = 0.065
	cuff_mesh.bottom_radius = 0.075
	cuff_mesh.height = 0.2
	cuff_mesh.radial_segments = 8
	cuff.mesh = cuff_mesh
	var dark_metal := StandardMaterial3D.new()
	dark_metal.albedo_color = Color(0.08, 0.11, 0.14)
	dark_metal.metallic = 0.75
	dark_metal.roughness = 0.35
	cuff.material_override = dark_metal
	attachment.add_child(cuff)

	var housing := MeshInstance3D.new()
	housing.name = "BracerLauncherHousing"
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(0.13, 0.08, 0.16)
	housing.mesh = housing_mesh
	housing.position = Vector3(0.0, 0.035, -0.055)
	var housing_material := StandardMaterial3D.new()
	housing_material.albedo_color = Color(0.17, 0.22, 0.27)
	housing_material.metallic = 0.6
	housing_material.roughness = 0.32
	housing.material_override = housing_material
	attachment.add_child(housing)

	var indicator := MeshInstance3D.new()
	indicator.name = "BracerIndicator"
	var indicator_mesh := BoxMesh.new()
	indicator_mesh.size = Vector3(0.035, 0.018, 0.025)
	indicator.mesh = indicator_mesh
	indicator.position = Vector3(0.0, 0.082, -0.055)
	var indicator_material := StandardMaterial3D.new()
	indicator_material.albedo_color = Color(0.1, 0.78, 0.9)
	indicator_material.emission_enabled = true
	indicator_material.emission = Color(0.05, 0.4, 0.5)
	indicator.material_override = indicator_material
	attachment.add_child(indicator)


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
	if animation_player == null:
		return ""
	var aliases: Array = STATE_CLIP_ALIASES.get(state, ["unarmed_idle", "stand"])
	for alias in aliases:
		var candidate := _find_animation_name(str(alias))
		if candidate.is_empty():
			continue
		var animation := animation_player.get_animation(candidate)
		if animation != null and animation.length > 0.02:
			return candidate
	return ""


func _find_animation_name(wanted: String) -> String:
	if animation_player == null:
		return ""
	if animation_player.has_animation(wanted):
		return wanted
	var wanted_lower := wanted.to_lower()
	for animation_name in animation_player.get_animation_list():
		var name := str(animation_name)
		var simple_name := name.get_slice("/", name.get_slice_count("/") - 1)
		if simple_name.to_lower() == wanted_lower:
			return name
	return ""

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
	"idle": ["unarmed_idle", "idle", "stand", "procedural_idle"],
	"walk": ["unarmed_walk", "walk", "Walking", "procedural_walk"],
	"run": ["unarmed_run", "run", "Running", "procedural_run"],
	"jump": ["unarmed_jump", "jump", "jumpUp", "procedural_jump", "jumpDown"],
	"fall": ["fall", "procedural_fall", "jumpDown"],
	"land": ["land", "procedural_idle", "jumpDown"],
	"grapple":
	["procedural_grapple", "grapple", "swing", "flying", "unarmed_jump", "jumpDown", "jump"],
	"wall_crawl": ["procedural_wall_crawl", "wall_crawl", "climb", "procedural_walk"],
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
@export var aim_camera_distance := 2.4
@export var aim_fov := 62.0
@export var camera_blend_speed := 10.0
@export var wall_crawl_speed := 3.4
@export var wall_stick_speed := 2.0
@export var wall_probe_distance := 1.1
@export var wall_clearance := 0.55
@export var wall_follow_gain := 10.0
@export var wall_jump_push := 7.0

var animation_player: AnimationPlayer
var current_animation_state := ""
var active_character_index := -1
var active_character_label := ""
var active_character_root: Node3D
var yaw := 0.0
var pitch := deg_to_rad(-12.0)
var landing_timer := 0.0
var is_wall_crawling := false
var wall_normal := Vector3.ZERO
var wall_surface_distance := 0.0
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
			elif is_wall_crawling:
				velocity = wall_normal * wall_jump_push + Vector3.UP * jump_speed * 0.75
				is_wall_crawling = false
				landing_timer = 0.0
				_play_state("jump")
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
	var crawling := _update_wall_crawl(Input.is_physical_key_pressed(KEY_Q))
	if crawling:
		velocity = _wall_crawl_velocity()
	else:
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


func _update_wall_crawl(requested: bool) -> bool:
	if grapple.is_active or not requested:
		is_wall_crawling = false
		return false

	var probe_direction := -wall_normal if is_wall_crawling else Vector3(-sin(yaw), 0.0, -cos(yaw))
	var start := global_position + Vector3.UP * 1.0
	var end := start + probe_direction.normalized() * wall_probe_distance
	var query := PhysicsRayQueryParameters3D.create(start, end)
	query.collision_mask = 1
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.3:
		is_wall_crawling = false
		return false

	wall_normal = hit["normal"]
	if wall_normal.dot(-probe_direction) < 0.0:
		wall_normal = -wall_normal
	wall_surface_distance = start.distance_to(hit["position"])
	is_wall_crawling = true
	return true


func _wall_crawl_velocity() -> Vector3:
	var horizontal := (
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	)
	var vertical := (
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	)
	var wall_right := Vector3.UP.cross(wall_normal).normalized()
	var movement := wall_right * horizontal + Vector3.UP * vertical
	if movement.length_squared() > 1.0:
		movement = movement.normalized()
	if movement.length_squared() > 0.001:
		visual_root.rotation.y = atan2(-wall_normal.x, -wall_normal.z)
	var clearance_error := wall_clearance - wall_surface_distance
	var wall_correction := clampf(
		clearance_error * wall_follow_gain, -wall_stick_speed, wall_stick_speed
	)
	return movement * wall_crawl_speed + wall_normal * wall_correction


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
			if skeleton != null and active_character_label == "BATMAN":
				_attach_grapple_bracer(skeleton)
			animation_player = _find_animation_player(imported_character)
			if animation_player == null and skeleton != null:
				animation_player = AnimationPlayer.new()
				animation_player.root_node = NodePath("..")
				imported_character.add_child(animation_player)
			var has_native_animation := _has_playable_animation(animation_player)
			if skeleton != null and animation_player != null:
				_add_procedural_animations(skeleton, animation_player)
			human_model_loaded = true

			if has_native_animation:
				character_asset_status = "animated"
				_configure_animations()
			elif skeleton != null and animation_player != null:
				character_asset_status = "procedural"
				_configure_animations()
			else:
				character_asset_status = "mesh_only"
				animation_player = null
				push_warning(
					"%s has no skeleton; loaded as a static mesh." % active_character_label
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


func _add_procedural_animations(skeleton: Skeleton3D, target: AnimationPlayer) -> void:
	var animation_root: Node = target.get_node_or_null(target.root_node)
	if animation_root == null:
		animation_root = target.get_parent()
	if animation_root == null:
		return
	var skeleton_path := animation_root.get_path_to(skeleton)
	var bone_candidates := {
		"hips": ["mixamorig_Hips_00", "mixamorig:Hips", "CC_Base_Hip_03"],
		"left_thigh":
		[
			"mixamorig_LeftUpLeg_015",
			"mixamorig_LeftUpLeg",
			"mixamorig:LeftUpLeg",
			"CC_Base_L_Thigh_05"
		],
		"right_thigh":
		[
			"mixamorig_RightUpLeg_020",
			"mixamorig_RightUpLeg",
			"mixamorig:RightUpLeg",
			"CC_Base_R_Thigh_020"
		],
		"left_calf": ["mixamorig_LeftLeg_016", "mixamorig:LeftLeg", "CC_Base_L_Calf_06"],
		"right_calf": ["mixamorig_RightLeg_021", "mixamorig:RightLeg", "CC_Base_R_Calf_023"],
		"left_upper_arm": ["mixamorig_LeftArm_08", "mixamorig:LeftArm", "CC_Base_L_Upperarm_052"],
		"right_upper_arm":
		["mixamorig_RightArm_012", "mixamorig:RightArm", "CC_Base_R_Upperarm_076"],
		"left_forearm":
		["mixamorig_LeftForeArm_09", "mixamorig:LeftForeArm", "CC_Base_L_Forearm_053"],
		"right_forearm":
		["mixamorig_RightForeArm_013", "mixamorig:RightForeArm", "CC_Base_R_Forearm_079"],
	}
	var role_bones: Dictionary = {}
	for role in bone_candidates:
		for candidate in bone_candidates[role]:
			var bone_index := skeleton.find_bone(candidate)
			if bone_index >= 0:
				role_bones[role] = bone_index
				break
	if role_bones.is_empty():
		return

	var poses := {
		"procedural_idle": {"base": {}, "sway": {"hips": 0.025}},
		"procedural_walk":
		{
			"base": {},
			"sway":
			{
				"left_thigh": 0.62,
				"right_thigh": -0.62,
				"left_calf": 0.32,
				"right_calf": -0.32,
				"left_upper_arm": -0.3,
				"right_upper_arm": 0.3,
				"hips": 0.04,
			},
		},
		"procedural_run":
		{
			"base": {},
			"sway":
			{
				"left_thigh": 0.9,
				"right_thigh": -0.9,
				"left_calf": 0.5,
				"right_calf": -0.5,
				"left_upper_arm": -0.52,
				"right_upper_arm": 0.52,
				"hips": 0.06,
			},
		},
		"procedural_jump":
		{
			"base":
			{
				"left_thigh": 0.42,
				"right_thigh": 0.42,
				"left_calf": -0.35,
				"right_calf": -0.35,
				"left_upper_arm": -0.55,
				"right_upper_arm": -0.55,
			},
			"sway": {"left_thigh": 0.08, "right_thigh": -0.08},
		},
		"procedural_fall":
		{
			"base":
			{
				"left_thigh": 0.35,
				"right_thigh": -0.2,
				"left_calf": -0.3,
				"right_calf": -0.15,
				"left_upper_arm": -0.8,
				"right_upper_arm": -0.8,
			},
			"sway": {"left_thigh": 0.08, "right_thigh": -0.08},
		},
		"procedural_grapple":
		{
			"base":
			{
				"left_thigh": 0.3,
				"right_thigh": -0.25,
				"left_calf": -0.25,
				"right_calf": -0.2,
				"left_upper_arm": -1.0,
				"right_upper_arm": -0.35,
				"left_forearm": -0.45,
				"right_forearm": -0.2,
			},
			"sway": {"left_thigh": 0.12, "right_thigh": -0.12, "hips": 0.08},
		},
		"procedural_wall_crawl":
		{
			"base":
			{
				"left_thigh": 0.35,
				"right_thigh": -0.35,
				"left_calf": -0.3,
				"right_calf": -0.3,
				"left_upper_arm": -0.55,
				"right_upper_arm": -0.55,
				"left_forearm": -0.25,
				"right_forearm": -0.25,
			},
			"sway":
			{
				"left_thigh": 0.22,
				"right_thigh": -0.22,
				"left_upper_arm": 0.3,
				"right_upper_arm": -0.3,
			},
		},
	}
	var axes := {
		"left_upper_arm": Vector3.BACK,
		"right_upper_arm": Vector3.FORWARD,
	}
	var library := AnimationLibrary.new()
	for animation_name in poses:
		var animation := Animation.new()
		animation.length = 1.0
		animation.loop_mode = Animation.LOOP_LINEAR
		var base_angles: Dictionary = poses[animation_name]["base"]
		var sway_angles: Dictionary = poses[animation_name]["sway"]
		for role in role_bones:
			var bone_index: int = role_bones[role]
			var bone_name := skeleton.get_bone_name(bone_index)
			var track := animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(track, NodePath("%s:%s" % [skeleton_path, bone_name]))
			var axis: Vector3 = axes.get(role, Vector3.RIGHT)
			for key_index in range(5):
				var phase := TAU * float(key_index) / 4.0 + PI * 0.5
				var angle := float(base_angles.get(role, 0.0))
				angle += float(sway_angles.get(role, 0.0)) * sin(phase)
				var rotation := Quaternion(axis, angle)
				animation.track_insert_key(track, float(key_index) * 0.25, rotation)
		library.add_animation(animation_name, animation)
	if target.has_animation_library("Procedural"):
		target.remove_animation_library("Procedural")
	target.add_animation_library("Procedural", library)


func _configure_animations() -> void:
	for animation_name in animation_player.get_animation_list():
		var animation := animation_player.get_animation(animation_name)
		if animation == null:
			continue
		var simple_name := str(animation_name)
		var slash_index := simple_name.rfind("/")
		if slash_index >= 0:
			simple_name = simple_name.substr(slash_index + 1)
		if simple_name.begins_with("procedural_"):
			animation.loop_mode = Animation.LOOP_LINEAR
			continue
		animation.loop_mode = Animation.LOOP_NONE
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
	cuff_mesh.top_radius = 0.055
	cuff_mesh.bottom_radius = 0.065
	cuff_mesh.height = 0.16
	cuff_mesh.radial_segments = 8
	cuff.mesh = cuff_mesh
	var dark_metal := StandardMaterial3D.new()
	dark_metal.albedo_color = Color(0.08, 0.11, 0.14)
	dark_metal.metallic = 0.75
	dark_metal.roughness = 0.35
	cuff.material_override = dark_metal
	attachment.add_child(cuff)

	var glove_shell := MeshInstance3D.new()
	glove_shell.name = "GrappleGloveShell"
	var glove_mesh := BoxMesh.new()
	glove_mesh.size = Vector3(0.12, 0.07, 0.2)
	glove_shell.mesh = glove_mesh
	glove_shell.position = Vector3(0.0, 0.0, -0.06)
	glove_shell.material_override = dark_metal
	attachment.add_child(glove_shell)

	var housing := MeshInstance3D.new()
	housing.name = "BracerLauncherHousing"
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(0.095, 0.055, 0.13)
	housing.mesh = housing_mesh
	housing.position = Vector3(0.0, 0.045, -0.055)
	var housing_material := StandardMaterial3D.new()
	housing_material.albedo_color = Color(0.17, 0.22, 0.27)
	housing_material.metallic = 0.6
	housing_material.roughness = 0.32
	housing.material_override = housing_material
	attachment.add_child(housing)

	var muzzle := MeshInstance3D.new()
	muzzle.name = "GrappleMuzzle"
	var muzzle_mesh := CylinderMesh.new()
	muzzle_mesh.top_radius = 0.022
	muzzle_mesh.bottom_radius = 0.03
	muzzle_mesh.height = 0.12
	muzzle_mesh.radial_segments = 8
	muzzle.mesh = muzzle_mesh
	muzzle.rotation.x = PI * 0.5
	muzzle.position = Vector3(0.0, 0.05, -0.13)
	muzzle.material_override = dark_metal
	attachment.add_child(muzzle)

	var indicator := MeshInstance3D.new()
	indicator.name = "BracerIndicator"
	var indicator_mesh := BoxMesh.new()
	indicator_mesh.size = Vector3(0.03, 0.015, 0.03)
	indicator.mesh = indicator_mesh
	indicator.position = Vector3(0.0, 0.075, -0.055)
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
	var base_fov := aim_fov if grapple.is_aiming else 75.0
	var target_fov := base_fov + clampf((speed - 10.0) * 0.8, 0.0, 15.0)
	var target_distance := aim_camera_distance if grapple.is_aiming else camera_distance
	var blend := minf(1.0, camera_blend_speed * delta)
	camera.fov = lerpf(camera.fov, target_fov, blend)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_distance, blend)


func _update_animation() -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var state := "idle"
	if grapple.is_active:
		state = "grapple"
	elif is_wall_crawling:
		state = "wall_crawl"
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
	var animation := animation_player.get_animation(selected)
	if animation != null:
		animation.loop_mode = (
			Animation.LOOP_LINEAR
			if state in ["idle", "walk", "run", "fall", "grapple", "wall_crawl"]
			else Animation.LOOP_NONE
		)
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

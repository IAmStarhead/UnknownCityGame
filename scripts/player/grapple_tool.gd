class_name GrappleTool
extends Node3D

# Spring-and-damper grapple math adapted from DestroHook by Lord Destro.
# MIT license and attribution: res://third_party/destrohook/LICENSE
@export var maximum_range := 78.0
@export var minimum_rope_length := 0.9
@export var rope_reel_speed := 9.0
@export var auto_reel_speed := 12.0
@export var arrival_distance := 2.0
@export var spring_stiffness := 16.0
@export var spring_damping := 1.8
@export var maximum_tether_speed := 26.0
@export var launch_speed := 8.0
@export var launch_vertical_speed := 7.5
@export var anchor_release_distance := 1.1

var player: CharacterBody3D
var camera: Camera3D
var anchor_point := Vector3.ZERO
var rope_rest_length := 0.0
var is_active := false
var is_aiming := false
var rope_mesh: ImmediateMesh
var rope_instance: MeshInstance3D
var rope_material: StandardMaterial3D


func _ready() -> void:
	player = get_parent() as CharacterBody3D
	camera = player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	rope_mesh = ImmediateMesh.new()
	rope_instance = MeshInstance3D.new()
	rope_instance.mesh = rope_mesh
	rope_material = StandardMaterial3D.new()
	rope_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rope_material.albedo_color = Color(0.88, 0.79, 0.57)
	rope_instance.material_override = rope_material
	add_child(rope_instance)
	rope_instance.visible = false


func toggle() -> void:
	if is_active:
		release(false)
	else:
		fire()


func set_aiming(aiming: bool) -> void:
	is_aiming = aiming


func fire() -> void:
	if camera == null or player == null:
		return
	var start := camera.global_position
	var finish := start + (-camera.global_transform.basis.z) * maximum_range
	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	anchor_point = hit["position"]
	var distance := player.global_position.distance_to(anchor_point)
	# Start with the cable partly reeled, so the spring gives an immediate,
	# tunable pull instead of teleporting the character to the anchor.
	rope_rest_length = maxf(minimum_rope_length, distance * (2.0 / 3.0))
	is_active = true
	rope_instance.visible = true


func reel(amount: float) -> void:
	if not is_active:
		return
	rope_rest_length = clampf(rope_rest_length + amount, minimum_rope_length, maximum_range)


func apply_tether_physics(delta: float) -> void:
	if not is_active or player == null:
		return
	var offset := anchor_point - player.global_position
	var distance := offset.length()
	if distance <= arrival_distance:
		release(true)
		return
	var pull_direction := offset / distance
	# Winch continuously while attached. The old spring-only cable went slack
	# when distance reached its initial rest length, leaving the player suspended.
	rope_rest_length = maxf(minimum_rope_length, rope_rest_length - auto_reel_speed * delta)
	var extension := distance - rope_rest_length
	if extension <= 0.0:
		return

	# DestroHook's spring/damper model: tension grows with cable stretch;
	# damping removes radial bounce while leaving tangential swing momentum.
	var spring_force := spring_stiffness * extension * 2.0
	var damping_force := -player.velocity.dot(pull_direction) * spring_damping
	var tension := maxf(0.0, spring_force + damping_force)
	player.velocity += pull_direction * tension * delta
	player.velocity = player.velocity.limit_length(maximum_tether_speed)


func pull_direction(player_position: Vector3) -> Vector3:
	if not is_active:
		return Vector3.ZERO
	var offset := anchor_point - (player_position + Vector3.UP * 1.25)
	if offset.length() < anchor_release_distance:
		release(false)
		return Vector3.ZERO
	return offset.normalized()


func release(launch: bool) -> void:
	if launch and player != null and camera != null:
		var direction := pull_direction(player.global_position)
		var tangent := -camera.global_transform.basis.z
		if direction.length_squared() > 0.001:
			tangent = player.velocity.slide(direction).normalized()
		if tangent.length_squared() < 0.001:
			tangent = -camera.global_transform.basis.z
		player.velocity += tangent * launch_speed
		player.velocity.y = maxf(player.velocity.y, launch_vertical_speed)
	is_active = false
	is_aiming = false
	if rope_instance != null:
		rope_instance.visible = false
		rope_mesh.clear_surfaces()


func update_rope() -> void:
	if not is_active or rope_mesh == null or camera == null or player == null:
		return
	var hand_position := player.global_position + Vector3.UP * 1.25
	var launcher := player.find_child("GrappleMuzzle", true, false) as Node3D
	if launcher != null:
		hand_position = launcher.global_position
	rope_mesh.clear_surfaces()
	rope_mesh.surface_begin(Mesh.PRIMITIVE_LINES, rope_material)
	rope_mesh.surface_add_vertex(rope_instance.to_local(hand_position))
	rope_mesh.surface_add_vertex(rope_instance.to_local(anchor_point))
	rope_mesh.surface_end()

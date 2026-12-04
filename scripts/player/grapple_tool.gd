class_name GrappleTool
extends Node3D

# Spring-and-damper grapple math adapted from DestroHook by Lord Destro.
# MIT license and attribution: res://third_party/destrohook/LICENSE
@export var maximum_range := 78.0
@export var minimum_rope_length := 0.9
@export var rope_reel_speed := 9.0
@export var auto_reel_speed := 12.0
@export var arrival_distance := 1.0
@export var wall_arrival_distance := 0.8
@export var ground_arrival_distance := 1.2
@export var spring_stiffness := 16.0
@export var spring_damping := 1.8
@export var maximum_tether_speed := 26.0
@export var launch_speed := 4.5
@export var launch_vertical_speed := 3.5

var player: CharacterBody3D
var camera: Camera3D
var anchor_point := Vector3.ZERO
var anchor_normal := Vector3.UP
var anchor_collider: Object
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
	anchor_normal = hit["normal"].normalized()
	anchor_collider = hit["collider"]
	var distance := _rope_pivot().distance_to(anchor_point)
	# Match the rope's current span at attachment. The winch then shortens it,
	# and tension only exists while the cable is stretched beyond that length.
	rope_rest_length = maxf(minimum_rope_length, distance)
	is_active = true
	rope_instance.visible = true


func reel(amount: float) -> void:
	if not is_active:
		return
	rope_rest_length = clampf(rope_rest_length + amount, minimum_rope_length, maximum_range)


func apply_tether_physics(delta: float) -> void:
	if not is_active or player == null:
		return
	_retarget_blocked_anchor()
	var offset := anchor_point - _rope_pivot()
	var distance := offset.length()
	var surface_arrival_distance := _surface_arrival_distance()
	if distance <= surface_arrival_distance:
		if absf(anchor_normal.y) < 0.3:
			var into_wall_speed := player.velocity.dot(anchor_normal)
			if into_wall_speed < 0.0:
				player.velocity -= anchor_normal * into_wall_speed
		release(false)
		return
	var pull_direction := offset / distance

	# A one-way line constraint: the winch can shorten the free span, but the
	# line never pushes when it is slack. Spring tension acts only on extension;
	# its force is radial, so the player's tangential swing speed is preserved.
	rope_rest_length = maxf(minimum_rope_length, rope_rest_length - auto_reel_speed * delta)
	var extension := distance - rope_rest_length
	if extension <= 0.0:
		return
	var radial_speed := player.velocity.dot(pull_direction)
	var spring_force := spring_stiffness * extension
	var damping_force := -radial_speed * spring_damping
	var tension := maxf(0.0, spring_force + damping_force)
	player.velocity += pull_direction * tension * delta
	player.velocity = player.velocity.limit_length(maximum_tether_speed)


func _rope_pivot() -> Vector3:
	return player.global_position + Vector3.UP * 0.9


func _surface_arrival_distance() -> float:
	if absf(anchor_normal.y) < 0.3:
		return wall_arrival_distance
	if anchor_normal.y > 0.7:
		return ground_arrival_distance
	return arrival_distance


func _retarget_blocked_anchor() -> void:
	var start := _rope_pivot()
	var to_anchor := anchor_point - start
	if to_anchor.length_squared() < 0.001:
		return
	var query := PhysicsRayQueryParameters3D.create(start, anchor_point)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var obstruction := get_world_3d().direct_space_state.intersect_ray(query)
	if obstruction.is_empty() or obstruction["collider"] == anchor_collider:
		return
	# If something blocks the shot path, make that nearer surface the anchor.
	# This preserves world collision instead of ghosting the player through it.
	anchor_point = obstruction["position"]
	anchor_normal = obstruction["normal"].normalized()
	anchor_collider = obstruction["collider"]
	rope_rest_length = minf(rope_rest_length, start.distance_to(anchor_point))


func pull_direction(player_position: Vector3) -> Vector3:
	if not is_active:
		return Vector3.ZERO
	var offset := anchor_point - (player_position + Vector3.UP * 0.9)
	return offset.normalized() if offset.length_squared() > 0.001 else Vector3.ZERO


func release(launch: bool) -> void:
	if launch and player != null and camera != null:
		var direction := pull_direction(player.global_position)
		var tangent := (
			player.velocity.slide(direction) if direction.length_squared() > 0.001 else Vector3.ZERO
		)
		if tangent.length_squared() < 0.001:
			tangent = (-camera.global_transform.basis.z).slide(direction)
		if absf(anchor_normal.y) < 0.3:
			tangent = tangent.slide(anchor_normal)
		if tangent.length_squared() < 0.001:
			tangent = Vector3.UP.cross(anchor_normal)
		if tangent.length_squared() < 0.001:
			tangent = Vector3.UP
		player.velocity += tangent.normalized() * launch_speed
		if absf(anchor_normal.y) >= 0.3:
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

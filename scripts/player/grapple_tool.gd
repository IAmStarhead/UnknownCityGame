class_name GrappleTool
extends Node3D

@export var maximum_range := 78.0
@export var launch_speed := 4.5
@export var launch_vertical_speed := 11.7
@export var anchor_release_distance := 1.35

var player: CharacterBody3D
var camera: Camera3D
var anchor_point := Vector3.ZERO
var is_active := false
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
	is_active = true
	rope_instance.visible = true


func pull_direction(player_position: Vector3) -> Vector3:
	if not is_active:
		return Vector3.ZERO
	var hand_position := player_position + Vector3.UP * 1.25
	var offset := anchor_point - hand_position
	if offset.length() < anchor_release_distance:
		release(false)
		return Vector3.ZERO
	return offset.normalized()


func release(launch: bool) -> void:
	if launch and player != null and camera != null:
		player.velocity.y = maxf(player.velocity.y, launch_vertical_speed)
		player.velocity += (-camera.global_transform.basis.z).normalized() * launch_speed
	is_active = false
	if rope_instance != null:
		rope_instance.visible = false
		rope_mesh.clear_surfaces()


func update_rope() -> void:
	if not is_active or rope_mesh == null or camera == null or player == null:
		return
	var hand_position := player.global_position + Vector3.UP * 1.25
	rope_mesh.clear_surfaces()
	rope_mesh.surface_begin(Mesh.PRIMITIVE_LINES, rope_material)
	rope_mesh.surface_add_vertex(rope_instance.to_local(hand_position))
	rope_mesh.surface_add_vertex(rope_instance.to_local(anchor_point))
	rope_mesh.surface_end()

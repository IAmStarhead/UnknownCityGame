class_name CityGenerator
extends Node3D

const CITY_ROOT := "res://assets_heavy/city"
const IMPORTED_CITY_PATHS := [
	"res://realistic_city.glb",
	"res://assets_heavy/incoming_from_main/realistic_city.glb",
]
const IMPORTED_CITY_SCALE := 0.01
const IMPORTED_CITY_OFFSET := Vector3(-1318.13, 0.154, 796.47)
# Spawn on the imported map's paved surface, beyond its low shoreline/water area.
const IMPORTED_CITY_SPAWN := Vector3(0.0, 8.3, -250.0)
const ROAD_X := [-35.0, -21.0, -7.0, 7.0, 21.0, 35.0]
const PLOTS := [
	Vector2(-28, -28),
	Vector2(-14, -28),
	Vector2(14, -28),
	Vector2(28, -28),
	Vector2(-28, -14),
	Vector2(-14, -14),
	Vector2(14, -14),
	Vector2(28, -14),
	Vector2(-28, 14),
	Vector2(-14, 14),
	Vector2(14, 14),
	Vector2(28, 14),
	Vector2(-28, 28),
	Vector2(-14, 28),
	Vector2(14, 28),
	Vector2(28, 28),
	Vector2(-42, -7),
	Vector2(42, 7),
]
const BUILDING_HEIGHTS := [
	8.0,
	11.0,
	14.0,
	10.0,
	18.0,
	13.0,
	9.0,
	17.0,
	12.0,
	22.0,
	10.0,
	16.0,
	20.0,
	8.0,
	14.0,
	19.0,
	11.0,
	16.0
]
const HOUSE_MODELS := [
	"building-small-a.glb",
	"building-small-b.glb",
	"building-small-c.glb",
	"building-small-d.glb",
	"building-garage.glb",
]
const TOWER_MODELS := [
	"building_a.glb",
	"building_c.glb",
	"building_e.glb",
	"skyscraper_a.glb",
	"skyscraper_b.glb",
]


func _ready() -> void:
	if _load_imported_city():
		var player := get_node_or_null("../Player") as Node3D
		if player != null:
			player.global_position = IMPORTED_CITY_SPAWN
		return
	_build_ground()
	_build_roads()
	_build_sidewalks()
	_build_buildings()


func _load_imported_city() -> bool:
	for city_path in IMPORTED_CITY_PATHS:
		if not ResourceLoader.exists(city_path):
			continue
		var packed := load(city_path) as PackedScene
		if packed == null:
			push_warning("Could not import city GLB: %s" % city_path)
			continue
		var imported_city := packed.instantiate() as Node3D
		if imported_city == null:
			continue
		imported_city.name = "ImportedRealisticCity"
		imported_city.scale = Vector3.ONE * IMPORTED_CITY_SCALE
		imported_city.position = IMPORTED_CITY_OFFSET
		add_child(imported_city)

		var mesh_nodes: Array[MeshInstance3D] = []
		_collect_imported_mesh_instances(imported_city, mesh_nodes)
		if mesh_nodes.is_empty():
			imported_city.queue_free()
			continue

		var collision_count := 0
		var water_surface_count := 0
		for mesh_instance in mesh_nodes:
			if mesh_instance.mesh == null:
				continue
			if _is_water_surface(mesh_instance):
				mesh_instance.visible = false
				water_surface_count += 1
				continue
			var shape := mesh_instance.mesh.create_trimesh_shape()
			if shape == null:
				continue
			var static_body := StaticBody3D.new()
			static_body.name = "ImportedCityStaticCollision"
			static_body.collision_layer = 1
			static_body.collision_mask = 1
			add_child(static_body)
			var collision := CollisionShape3D.new()
			collision.shape = shape
			static_body.add_child(collision)
			static_body.global_transform = mesh_instance.global_transform
			collision_count += 1

		print(
			"Imported realistic city: ",
			city_path,
			"; mesh nodes: ",
			mesh_nodes.size(),
			"; static trimesh colliders: ",
			collision_count,
			"; water surfaces hidden: ",
			water_surface_count
		)
		return true
	return false


func _is_water_surface(mesh_instance: MeshInstance3D) -> bool:
	if mesh_instance.mesh == null:
		return false
	for surface_index in range(mesh_instance.mesh.get_surface_count()):
		var material := mesh_instance.get_active_material(surface_index)
		if material == null:
			continue
		var material_label := material.resource_name.to_lower()
		if material_label.contains("water") or material_label.contains("pool"):
			return true
	return false


func _collect_imported_mesh_instances(root: Node, result: Array[MeshInstance3D]) -> void:
	if root is MeshInstance3D:
		result.append(root)
	for child in root.get_children():
		_collect_imported_mesh_instances(child, result)


func _build_ground() -> void:
	_add_static_box("Ground", Vector3(0, -0.1, 0), Vector3(112, 0.2, 112), Color(0.34, 0.37, 0.39))


func _build_roads() -> void:
	var straight := CITY_ROOT + "/roads/road-straight.glb"
	var intersection := CITY_ROOT + "/roads/road-intersection.glb"
	var lights := CITY_ROOT + "/roads/road-straight-lightposts.glb"
	var midpoints: Array[float] = []
	for index in range(ROAD_X.size() - 1):
		midpoints.append((ROAD_X[index] + ROAD_X[index + 1]) * 0.5)

	for x in ROAD_X:
		for z in ROAD_X:
			_add_road_asset(intersection, Vector3(x, 0.015, z), Vector3(5.5, 1.0, 5.5), 0.0)
		for segment_index in range(midpoints.size()):
			var z: float = midpoints[segment_index]
			var use_lights := (
				segment_index == 2
				and (is_equal_approx(x, -35.0) or is_equal_approx(x, 35.0))
				and ResourceLoader.exists(lights)
			)
			_add_road_asset(
				lights if use_lights else straight,
				Vector3(x, 0.015, z),
				Vector3(5.5, 4.0 if use_lights else 1.0, 14.0),
				0.0
			)

	for z in ROAD_X:
		for segment_index in range(midpoints.size()):
			var x: float = midpoints[segment_index]
			var use_lights := (
				segment_index == 2
				and (is_equal_approx(z, -35.0) or is_equal_approx(z, 35.0))
				and ResourceLoader.exists(lights)
			)
			_add_road_asset(
				lights if use_lights else straight,
				Vector3(x, 0.016, z),
				Vector3(5.5, 4.0 if use_lights else 1.0, 14.0),
				PI * 0.5
			)

	if not ResourceLoader.exists(intersection):
		for x in ROAD_X:
			_add_visual_box(
				"FallbackRoadX",
				Vector3(x, 0.012, 0),
				Vector3(5.5, 0.025, 108),
				Color(0.24, 0.25, 0.27)
			)
		for z in ROAD_X:
			_add_visual_box(
				"FallbackRoadZ",
				Vector3(0, 0.014, z),
				Vector3(108, 0.025, 5.5),
				Color(0.24, 0.25, 0.27)
			)


func _add_road_asset(
	resource_path: String, position: Vector3, asset_scale: Vector3, rotation_y: float
) -> void:
	if not ResourceLoader.exists(resource_path):
		return
	var packed := load(resource_path) as PackedScene
	if packed == null:
		return
	var road := packed.instantiate() as Node3D
	if road == null:
		return
	road.name = "RoadTile"
	road.position = position
	road.rotation.y = rotation_y
	road.scale = asset_scale
	add_child(road)


func _build_sidewalks() -> void:
	var gaps := [-31.8, -24.2, -17.8, -10.2, 10.2, 17.8, 24.2, 31.8]
	for x in gaps:
		_add_static_box(
			"Sidewalk", Vector3(x, 0.045, 0), Vector3(1.1, 0.08, 108), Color(0.55, 0.56, 0.57)
		)
	for z in gaps:
		_add_static_box(
			"Sidewalk", Vector3(0, 0.045, z), Vector3(108, 0.08, 1.1), Color(0.55, 0.56, 0.57)
		)


func _build_buildings() -> void:
	for index in range(PLOTS.size()):
		var plot: Vector2 = PLOTS[index]
		var height: float = BUILDING_HEIGHTS[index]
		var width := 8.5 if index % 3 == 0 else 8.2
		var depth := 8.5 if index % 2 == 0 else 8.2
		var model_list: Array = HOUSE_MODELS if height <= 14.0 else TOWER_MODELS
		var filename: String = model_list[index % model_list.size()]
		var category := "suburban" if height <= 14.0 else "commercial"
		var model_path := "%s/buildings/%s/%s" % [CITY_ROOT, category, filename]
		_spawn_building(index + 1, Vector3(plot.x, 0, plot.y), width, height, depth, model_path)


func _spawn_building(
	index: int,
	position: Vector3,
	max_width: float,
	height: float,
	max_depth: float,
	model_path: String
) -> void:
	var building := StaticBody3D.new()
	building.name = "Building_%02d" % index
	building.position = position
	building.collision_layer = 1
	building.collision_mask = 1
	add_child(building)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(max_width, height, max_depth)
	collision.shape = shape
	collision.position.y = height * 0.5
	building.add_child(collision)

	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			var visual := packed.instantiate() as Node3D
			if visual != null:
				building.add_child(visual)
				var bounds := _measure_bounds(visual)
				if bounds.size.x > 0.001 and bounds.size.y > 0.001 and bounds.size.z > 0.001:
					var factor := minf(
						max_width / bounds.size.x,
						minf(height / bounds.size.y, max_depth / bounds.size.z)
					)
					visual.scale = Vector3.ONE * factor
					visual.position = Vector3(
						-bounds.get_center().x * factor,
						-bounds.position.y * factor,
						-bounds.get_center().z * factor
					)
					return

	var fallback := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(max_width, height, max_depth)
	fallback.mesh = box
	fallback.position.y = height * 0.5
	var facade := StandardMaterial3D.new()
	facade.albedo_color = Color(0.48 + float(index % 4) * 0.035, 0.5, 0.52)
	fallback.material_override = facade
	building.add_child(fallback)
	push_warning("City asset unavailable; using a collidable fallback for %s." % model_path)


func _measure_bounds(root: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root, meshes)
	var found := false
	var bounds := AABB()
	var inverse := root.global_transform.affine_inverse()
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		var source := mesh_instance.get_aabb()
		var local_transform := inverse * mesh_instance.global_transform
		for corner_index in range(8):
			var corner := source.position
			if (corner_index & 1) != 0:
				corner.x += source.size.x
			if (corner_index & 2) != 0:
				corner.y += source.size.y
			if (corner_index & 4) != 0:
				corner.z += source.size.z
			var point: Vector3 = local_transform * corner
			if not found:
				bounds = AABB(point, Vector3.ZERO)
				found = true
			else:
				bounds = bounds.expand(point)
	return bounds


func _collect_mesh_instances(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		_collect_mesh_instances(child, result)


func _add_static_box(node_name: String, center: Vector3, box_size: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	add_child(body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box_size
	collision.shape = shape
	body.add_child(collision)
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	mesh_instance.material_override = material
	body.add_child(mesh_instance)


func _add_visual_box(node_name: String, center: Vector3, box_size: Vector3, tint: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	mesh_instance.position = center
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	mesh_instance.material_override = material
	add_child(mesh_instance)

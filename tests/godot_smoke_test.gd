extends SceneTree

var entries: Array[String] = []
var failures := 0
var warnings := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var main_resource := load("res://scenes/main.tscn") as PackedScene
	if main_resource == null:
		_record("FAIL", "Could not load res://scenes/main.tscn")
		_write_report()
		quit(1)
		return

	var main := main_resource.instantiate()
	root.add_child(main)
	await process_frame
	for frame in 12:
		await physics_frame

	var player := main.get_node_or_null("Player") as PlayerController
	var city := main.get_node_or_null("City")
	if city != null and city.get_node_or_null("ImportedRealisticCity") != null:
		if player != null:
			_check_imported_city_spawn(player)
		else:
			_record("FAIL", "Imported city loaded but PlayerController is missing.")

	if player == null:
		_record("FAIL", "Main scene has no PlayerController at node Main/Player")
	else:
		_record("PASS", "Main scene and PlayerController instantiate.")
		_check_player(player)
		await _check_grapple(player)
		await _check_grapple_occlusion(player)
		await _check_biker_animation(player)
		await _check_wall_crawl(player)

	if city == null:
		_record("FAIL", "Main scene has no City node.")
	elif city.get_node_or_null("ImportedRealisticCity") != null:
		_record("PASS", "Imported city model and collision geometry instantiated.")
	else:
		var buildings := 0
		var bodies := 0
		for child in city.get_children():
			if child.name.begins_with("Building_"):
				buildings += 1
				if child is StaticBody3D and child.get_child_count() > 0:
					bodies += 1
		if buildings == 18 and bodies == 18:
			_record("PASS", "Fallback city generated %d collidable building bodies." % bodies)
		else:
			_record(
				"FAIL",
				(
					"Expected 18 collidable fallback buildings; found %d buildings, %d bodies."
					% [buildings, bodies]
				)
			)

	_write_report()
	quit(1 if failures > 0 else 0)


func _check_imported_city_spawn(player: PlayerController) -> void:
	var spawn_error := player.global_position.distance_to(CityGenerator.IMPORTED_CITY_SPAWN)
	if spawn_error <= 0.5 and player.is_on_floor():
		_record(
			"PASS",
			"Player spawns grounded on imported city pavement (offset %.2f m)." % spawn_error
		)
	else:
		_record(
			"FAIL",
			(
				"Player missed imported-city ground spawn: position %s, floor=%s."
				% [player.global_position, player.is_on_floor()]
			)
		)


func _check_player(player: PlayerController) -> void:
	if player.human_model_loaded:
		_record("PASS", "Human character GLB instantiated.")
		if player.animation_player == null:
			_record("FAIL", "Character scene has no AnimationPlayer.")
		else:
			var required_states := ["idle", "walk", "run", "jump", "fall", "land"]
			var resolved_clips: Array[String] = []
			var missing_states: Array[String] = []
			for state in required_states:
				var clip := player._clip_for_state(state)
				if clip.is_empty():
					missing_states.append(state)
				elif clip not in resolved_clips:
					resolved_clips.append(clip)
			if missing_states.is_empty():
				_record(
					"PASS",
					(
						"Playable animation aliases resolved for states: %s."
						% ", ".join(required_states)
					)
				)
				_check_animation_tracks(player, resolved_clips)
			else:
				_record(
					"FAIL", "No usable animation alias for states: %s" % ", ".join(missing_states)
				)
	else:
		_record("WARN", "Human GLB did not load; gameplay is using the fallback silhouette.")

	var character_skeleton := _find_skeleton(player)
	if character_skeleton != null:
		if character_skeleton.find_child("OriginalGrappleBracerAttachment", true, false) != null:
			_record("PASS", "Grapple bracer is attached to the character skeleton.")
		else:
			_record("FAIL", "Character skeleton is missing the grapple bracer attachment.")
		for state in ["grapple", "wall_crawl"]:
			if not player._clip_for_state(state).is_empty():
				_record("PASS", "Animation alias resolved for %s." % state)
			else:
				_record("FAIL", "No animation alias resolved for %s." % state)

	player.grapple.is_aiming = true
	player._update_camera_fov(1.0)
	if is_equal_approx(player.spring_arm.spring_length, player.aim_camera_distance):
		_record("PASS", "Aiming pulls the spring-arm camera into the zoomed distance.")
	else:
		_record("FAIL", "Aiming did not apply the configured camera zoom.")
	player.grapple.is_aiming = false
	player._update_camera_fov(1.0)

	if absf(player.camera_pivot.rotation.z) < 0.0001:
		_record("PASS", "Camera orbit has zero roll at startup.")
	else:
		_record(
			"FAIL", "Camera orbit has non-zero roll: %.4f rad." % player.camera_pivot.rotation.z
		)
	var camera_to_hero := (
		(player.global_position + Vector3.UP - player.camera.global_position).normalized()
	)
	var camera_alignment := (-player.camera.global_transform.basis.z).normalized().dot(
		camera_to_hero
	)
	if (
		player.camera.global_position.y > player.camera_pivot.global_position.y
		and camera_alignment > 0.85
	):
		_record("PASS", "Camera is behind/above the hero and aimed at the character.")
	else:
		_record(
			"FAIL",
			(
				"Camera framing is wrong: height %.2f, aim dot %.3f."
				% [player.camera.global_position.y, camera_alignment]
			)
		)

	if player.is_on_floor():
		_record("PASS", "CharacterBody3D starts on the city floor.")
	else:
		_record("WARN", "Player is not yet grounded; the physics server may need more frames.")

	var jump := InputEventKey.new()
	jump.keycode = KEY_SPACE
	jump.pressed = true
	player._unhandled_input(jump)
	if is_equal_approx(player.velocity.y, player.jump_speed):
		_record("PASS", "Jump input sets the configured upward velocity.")
	else:
		_record(
			"FAIL",
			"Jump input did not set upward velocity; current y speed %.3f." % player.velocity.y
		)


func _check_animation_tracks(player: PlayerController, required: Array) -> void:
	var moving_clips := [
		player._clip_for_state("walk"),
		player._clip_for_state("run"),
		player._clip_for_state("jump"),
		player._clip_for_state("fall"),
	]
	var skeleton := _find_skeleton(player)
	if skeleton == null:
		_record("FAIL", "The imported character has no Skeleton3D node.")
		return
	var bone_index := -1
	for bone_name in [
		"mixamorig:LeftUpLeg", "mixamorig_LeftUpLeg_015", "mixamorig_LeftUpLeg", "LeftUpLeg"
	]:
		bone_index = skeleton.find_bone(bone_name)
		if bone_index >= 0:
			break
	if bone_index < 0:
		_record("FAIL", "Could not find the left upper-leg bone for animation sampling.")
		return

	for clip in required:
		var actual_name := _resolve_clip(player.animation_player, clip)
		if actual_name.is_empty():
			continue
		var animation := player.animation_player.get_animation(actual_name)
		if animation == null or animation.get_track_count() == 0 or animation.length <= 0.05:
			_record("FAIL", "Animation '%s' has no usable tracks/duration." % clip)
			continue
		if clip not in moving_clips:
			continue
		player.animation_player.play(actual_name, 0.0)
		player.animation_player.seek(0.0, true)
		var start_rotation := skeleton.get_bone_pose_rotation(bone_index)
		var start_position := skeleton.get_bone_pose_position(bone_index)
		player.animation_player.seek(animation.length * 0.5, true)
		var middle_rotation := skeleton.get_bone_pose_rotation(bone_index)
		var middle_position := skeleton.get_bone_pose_position(bone_index)
		var motion := 1.0 - absf(start_rotation.dot(middle_rotation))
		motion += start_position.distance_to(middle_position)
		if motion <= 0.0001:
			_record("FAIL", "Animation '%s' did not change the sampled skeleton pose." % clip)
		else:
			_record("PASS", "Animation '%s' changes the sampled leg pose (%.4f)." % [clip, motion])


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _resolve_clip(animation_player: AnimationPlayer, wanted: String) -> String:
	for animation_name in animation_player.get_animation_list():
		if str(animation_name) == wanted or str(animation_name).ends_with("/" + wanted):
			return str(animation_name)
	return ""


func _check_grapple(player: PlayerController) -> void:
	var target := StaticBody3D.new()
	target.name = "SelfCheckGrappleTarget"
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3, 3, 3)
	shape_node.shape = shape
	target.add_child(shape_node)
	root.add_child(target)
	target.global_position = (
		player.camera.global_position + (-player.camera.global_transform.basis.z) * 7.0
	)
	await physics_frame
	player.grapple.fire()
	if player.grapple.is_active:
		_record("PASS", "Grapple raycast acquired a temporary test collider.")
		var initial_rope_length := player.grapple.rope_rest_length
		var measured_span := player.grapple.anchor_point.distance_to(
			player.global_position + Vector3.UP * 0.9
		)
		if is_equal_approx(initial_rope_length, measured_span):
			_record("PASS", "Grapple attaches at the current cable span without a fake snap-in.")
		else:
			_record("FAIL", "Grapple initial rope length does not match its actual span.")
		player.velocity = Vector3.RIGHT * 5.0
		player.grapple.apply_tether_physics(1.0 / 60.0)
		if absf(player.velocity.x - 5.0) < 0.001:
			_record("PASS", "Grapple tension preserves velocity tangent to the cable.")
		else:
			_record("FAIL", "Grapple tension incorrectly removed tangential momentum.")
		if player.grapple.rope_rest_length < initial_rope_length:
			_record("PASS", "Grapple winch automatically reels in the cable.")
		else:
			_record("FAIL", "Grapple winch did not shorten the cable.")
		player.grapple.anchor_point = player.global_position + Vector3.UP * 0.5
		player.grapple.apply_tether_physics(1.0 / 60.0)
		if not player.grapple.is_active:
			_record("PASS", "Grapple releases on arrival instead of leaving the hero suspended.")
		else:
			_record("FAIL", "Grapple stayed attached after reaching its arrival distance.")
	else:
		_record("FAIL", "Grapple raycast did not acquire the temporary test collider.")
	player.grapple.release(false)
	target.queue_free()


func _check_grapple_occlusion(player: PlayerController) -> void:
	var wall := StaticBody3D.new()
	wall.name = "SelfCheckGrappleBlocker"
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 2.0, 0.2)
	collision.shape = shape
	wall.add_child(collision)
	root.add_child(wall)
	await physics_frame
	var start := player.global_position + Vector3.UP * 0.9
	wall.global_position = start + Vector3(0.0, 0.0, -0.9)
	await physics_frame
	start = player.global_position + Vector3.UP * 0.9

	player.grapple.anchor_point = start + Vector3(0.0, 0.0, -5.0)
	player.grapple.anchor_collider = null
	player.grapple.rope_rest_length = 5.0
	player.grapple._retarget_blocked_anchor()
	if player.grapple.anchor_collider == wall:
		_record("PASS", "Grapple flight retargets to a nearer blocking surface.")
	else:
		_record("FAIL", "Grapple flight ignores a blocking surface.")
	if player.grapple.anchor_point.distance_to(start) < 1.1:
		_record("PASS", "Grapple blocker target stays on the near side of the wall.")
	else:
		_record("FAIL", "Grapple blocker target remains beyond the wall.")
	wall.queue_free()
	player.grapple.anchor_collider = null
	player.grapple.anchor_point = Vector3.ZERO


func _check_biker_animation(player: PlayerController) -> void:
	player._load_character(1)
	await process_frame
	if player.active_character_label != "BIKER":
		_record("WARN", "Biker GLB is unavailable; its T-pose regression check was skipped.")
		player._load_character(0)
		await process_frame
		return

	if player.character_asset_status == "procedural" and player.animation_player != null:
		_record("PASS", "Biker's unusable imported clips are replaced by procedural animation.")
	else:
		_record("FAIL", "Biker has no playable procedural animation.")
	var skeleton := _find_skeleton(player)
	if skeleton == null:
		_record("FAIL", "Biker has no Skeleton3D for its T-pose repair.")
	else:
		var thigh_index := skeleton.find_bone("CC_Base_L_Thigh_05")
		var walk_clip := player._clip_for_state("walk")
		if thigh_index >= 0 and not walk_clip.is_empty():
			player.animation_player.play(walk_clip, 0.0)
			player.animation_player.seek(0.0, true)
			var start_rotation := skeleton.get_bone_pose_rotation(thigh_index)
			player.animation_player.seek(0.5, true)
			var middle_rotation := skeleton.get_bone_pose_rotation(thigh_index)
			if 1.0 - absf(start_rotation.dot(middle_rotation)) > 0.0001:
				_record("PASS", "Biker's procedural walk changes its sampled leg pose.")
			else:
				_record("FAIL", "Biker's procedural walk does not change its sampled leg pose.")
		else:
			_record("FAIL", "Could not sample Biker's procedural walk on the left thigh.")
		if skeleton.find_child("OriginalGrappleBracerAttachment", true, false) == null:
			_record("PASS", "Batman-only grapple bracer is not attached to Biker.")
		else:
			_record("FAIL", "Batman grapple bracer was incorrectly attached to Biker.")

	player._load_character(0)
	await process_frame


func _check_wall_crawl(player: PlayerController) -> void:
	var wall := StaticBody3D.new()
	wall.name = "SelfCheckWall"
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.2)
	collision.shape = box
	wall.add_child(collision)
	root.add_child(wall)
	wall.global_position = player.global_position + Vector3(0.0, 1.0, -0.55)
	await physics_frame

	if player._update_wall_crawl(true):
		_record("PASS", "Wall-crawl probe detects a nearby vertical surface.")
		var crawl_velocity := player._wall_crawl_velocity()
		if crawl_velocity.dot(player.wall_normal) > 0.0:
			_record("PASS", "Wall-follow controller corrects outward to preserve body clearance.")
		else:
			_record("FAIL", "Wall-follow controller pushes the hero into the wall.")
		player._update_animation()
		if player.current_animation_state == "wall_crawl":
			_record("PASS", "Wall-crawl state selects its dedicated animation.")
		else:
			_record("FAIL", "Wall-crawl state did not select its animation.")
	else:
		_record("FAIL", "Wall-crawl probe missed the nearby test surface.")

	player._update_wall_crawl(false)
	wall.queue_free()


func _has_clip(animation_names: Array, wanted: String) -> bool:
	for animation_name in animation_names:
		if str(animation_name) == wanted or str(animation_name).ends_with("/" + wanted):
			return true
	return false


func _record(level: String, message: String) -> void:
	entries.append("[%s] %s" % [level, message])
	print(entries[-1])
	if level == "FAIL":
		failures += 1
	elif level == "WARN":
		warnings += 1


func _write_report() -> void:
	var overall := "FAIL" if failures > 0 else "WARN" if warnings > 0 else "PASS"
	var lines := [
		"UnknownCityGame — Godot 4 runtime self-check",
		"Engine: %s" % Engine.get_version_info(),
		"OS: %s" % OS.get_name(),
		"Overall: %s | failures: %d | warnings: %d" % [overall, failures, warnings],
		"",
		"Checks:",
	]
	lines.append_array(entries)
	lines.append("")
	lines.append(
		"Limit: headless only; visual presentation and animation quality need manual review."
	)
	var report := FileAccess.open("res://runtime_check_report_godot.txt", FileAccess.WRITE)
	if report != null:
		report.store_string("\n".join(lines) + "\n")
		print("Report written: res://runtime_check_report_godot.txt")
	else:
		push_error("Could not write Godot runtime self-check report.")

extends SceneTree
## Phase 2 acceptance tests: landmarks, navmesh, humanoid actions, camera, timeline,
## Core-First StageDirector Undo/Redo, live Beat playback, MCP tools and resources.

const EXPECTED_LOCATION_IDS := ["loc_city_alley_01", "loc_cozy_cafe_01", "loc_living_room_01", "loc_office_01"]
const EXPECTED_ACTIONS := [
	"idle", "stand", "walk_to", "enter", "exit", "run", "wave", "point", "talk",
	"talk_seated", "sit", "sit_idle", "stand_up", "lean_back", "arms_crossed",
	"hands_on_hips", "nod_yes", "nod_no", "look_around", "think", "bow", "shrug",
	"clap", "reach", "wait", "walk_slow", "look_at",
]
const BONE_NAMES := [
	"Hips", "Spine", "Head", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg",
	"RightLowerLeg", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
]


func _fail(message: String) -> void:
	push_error("FAIL: " + message)
	quit(1)


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	if not _test_location_catalog():
		return
	if not await _test_navigation_and_collision():
		return
	if not _test_humanoid_actions():
		return
	if not _test_anchor_and_lighting():
		return
	if not _test_camera_director():
		return
	if not _test_beat_timeline():
		return
	if not await _test_stage_director():
		return
	if not await _test_mcp_stage_tools():
		return
	print("PASS: test_phase2_direction")
	quit(0)


func _wait_frames(count: int) -> void:
	for i in range(count):
		await process_frame
		await physics_frame


func _anchor_by_id(location: Dictionary, anchor_id: String) -> Dictionary:
	for anchor in location.get("anchors", []):
		if anchor is Dictionary and str(anchor.get("id", "")) == anchor_id:
			return anchor
	return {}


func _vec3(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func _walkable_anchors(location: Dictionary) -> Array:
	var out: Array = []
	for anchor in location.get("anchors", []):
		if anchor is Dictionary and AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
			out.append(anchor)
	return out


func _test_location_catalog() -> bool:
	var catalog := LocationCatalog.new()
	if not _require(catalog.get_all_location_ids() == EXPECTED_LOCATION_IDS, "LocationCatalog did not find the four expected locations"):
		return false
	if not _require(catalog.list_locations().size() == 4, "LocationCatalog.list_locations must return 4 entries"):
		return false
	for loc_id in EXPECTED_LOCATION_IDS:
		var loc := catalog.get_location(loc_id)
		if not _require(not loc.is_empty(), "Missing location metadata: " + loc_id):
			return false
		var validation := catalog.validate_location(loc)
		if not _require(bool(validation.get("ok", false)), "Location validation failed for %s: %s" % [loc_id, str(validation.get("error", ""))]):
			return false
		if not _require(str(loc.get("license", "")) == "CC0-1.0", "Location license must be CC0-1.0: " + loc_id):
			return false
		if not _require(str(loc.get("source", "")) == "procedural, max-animation-maker", "Location source mismatch: " + loc_id):
			return false
		if not _require(loc.get("lighting_presets", []) == ["morning", "sunset", "night"], "Location lighting_presets must be exactly morning/sunset/night: " + loc_id):
			return false
		var anchors: Array = loc.get("anchors", [])
		if not _require(anchors.size() >= 8, "Location must have at least 8 anchors: " + loc_id):
			return false
		var kinds: Dictionary = {}
		for anchor in anchors:
			var kind := str(anchor.get("kind", ""))
			kinds[kind] = int(kinds.get(kind, 0)) + 1
			if not _require(str(anchor.get("id", "")) != "", "Anchor with empty id in " + loc_id):
				return false
			var pos := _vec3(anchor.get("position", [0, 0, 0]))
			var fwd := _vec3(anchor.get("forward", [0, 0, 0]))
			if not _require(absf(fwd.y) < 0.001 and absf(Vector2(fwd.x, fwd.z).length() - 1.0) < 0.02, "Anchor forward must be a unit horizontal vector: " + str(anchor.get("id", ""))):
				return false
			if AnchorSystem.is_walkable_kind(kind):
				if not _require(absf(pos.y) < 0.001, "Walkable anchor must be at y=0: " + str(anchor.get("id", ""))):
					return false
			if kind == "look_target":
				if not _require(anchor.get("supported_actions", []) == ["look_at"], "look_target supported_actions must be exactly [look_at]"):
					return false
			if kind == "lean_surface":
				if not _require(anchor.has("contact_offset") and float(anchor["contact_offset"]) >= 0.28, "lean_surface needs contact_offset >= 0.28: " + str(anchor.get("id", ""))):
					return false
			if kind == "sit":
				if not _require(anchor.has("seat_height") and float(anchor["seat_height"]) > 0.0, "sit anchor needs seat_height: " + str(anchor.get("id", ""))):
					return false
		for needed in ["doorway", "lean_surface", "sit", "stand", "look_target"]:
			if not _require(kinds.has(needed), "Location %s is missing anchor kind %s" % [loc_id, needed]):
				return false
		if not _require(int(kinds.get("doorway", 0)) >= 1 and int(kinds.get("lean_surface", 0)) >= 1, "Location needs >=1 doorway and lean_surface: " + loc_id):
			return false
		if not _require(int(kinds.get("sit", 0)) >= 2 and int(kinds.get("stand", 0)) >= 2 and int(kinds.get("look_target", 0)) >= 1, "Location anchor kind minimums not met: " + loc_id):
			return false
	var summary := catalog.list_locations()
	if not _require(summary[0].has("id") and summary[0].has("name") and summary[0].has("style") and summary[0].has("lighting_presets") and summary[0].has("anchor_count"), "Location summary keys missing"):
		return false
	var bad := catalog.get_location("loc_cozy_cafe_01")
	bad.erase("anchors")
	if not _require(not bool(catalog.validate_location(bad).get("ok", true)), "Invalid location without anchors must be rejected"):
		return false
	print("  location catalog + schema OK")
	return true


func _test_navigation_and_collision() -> bool:
	var catalog := LocationCatalog.new()
	var manager := SceneManager.new()
	root.add_child(manager)
	await _wait_frames(2)
	for loc_id in EXPECTED_LOCATION_IDS:
		var loc := catalog.get_location(loc_id)
		var load_res := manager.load_location(loc)
		if not _require(bool(load_res.get("ok", false)), "SceneManager.load_location failed for %s: %s" % [loc_id, str(load_res.get("error", ""))]):
			return false
		await _wait_frames(8)
		if not _require(manager.is_navigation_ready(), "Navigation was not baked/registered for " + loc_id):
			return false
		var map := manager.get_navigation_map()
		if not _require(map.is_valid(), "Navigation map RID is invalid for " + loc_id):
			return false
		NavigationServer3D.map_force_update(map)
		var region := manager.get_node("Location").find_child("NavigationRegion3D", true, false) as NavigationRegion3D
		if not _require(region != null and region.navigation_mesh != null and region.navigation_mesh.get_polygon_count() > 0, "NavigationRegion3D has no baked NavMesh for " + loc_id):
			return false
		var doorway := {}
		for anchor in loc.get("anchors", []):
			if str(anchor.get("kind", "")) == "doorway":
				doorway = anchor
				break
		if not _require(not doorway.is_empty(), "No doorway anchor in " + loc_id):
			return false
		var door_pos := _vec3(doorway.get("position", [0, 0, 0]))
		for anchor in _walkable_anchors(loc):
			var aid := str(anchor.get("id", ""))
			var pos := _vec3(anchor.get("position", [0, 0, 0]))
			var path := NavigationServer3D.map_get_path(
				map,
				Vector3(door_pos.x, 0.15, door_pos.z),
				Vector3(pos.x, 0.15, pos.z),
				true
			)
			if not _require(path.size() >= 2, "No NavMesh path from doorway to %s in %s" % [aid, loc_id]):
				return false
			var last: Vector3 = path[path.size() - 1]
			var gap := Vector2(last.x - pos.x, last.z - pos.z).length()
			if not _require(gap <= 0.4, "NavMesh path to %s in %s ends too far from anchor (%.2fm)" % [aid, loc_id, gap]):
				return false
			var sphere := SphereShape3D.new()
			sphere.radius = 0.28
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = sphere
			query.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, 0.9, pos.z))
			query.collision_mask = 1
			query.collide_with_bodies = true
			query.collide_with_areas = false
			var hits := manager.get_world_3d().direct_space_state.intersect_shape(query, 32)
			if not _require(hits.is_empty(), "Walkable anchor %s in %s overlaps StaticBody geometry: %s" % [aid, loc_id, str(hits)]):
				return false
		print("  navmesh + collision clearance OK: ", loc_id)
	manager.queue_free()
	await _wait_frames(1)
	return true


func _make_test_skeleton() -> Skeleton3D:
	var skel := Skeleton3D.new()
	skel.name = "GeneralSkeleton"
	var parent_map := {
		"Hips": "",
		"Spine": "Hips",
		"Head": "Spine",
		"LeftUpperLeg": "Hips",
		"RightUpperLeg": "Hips",
		"LeftLowerLeg": "LeftUpperLeg",
		"RightLowerLeg": "RightUpperLeg",
		"LeftUpperArm": "Spine",
		"RightUpperArm": "Spine",
		"LeftLowerArm": "LeftUpperArm",
		"RightLowerArm": "RightUpperArm",
	}
	for bone_name in BONE_NAMES:
		var idx := skel.add_bone(bone_name)
		var parent_name := str(parent_map.get(bone_name, ""))
		if not parent_name.is_empty():
			skel.set_bone_parent(idx, skel.find_bone(parent_name))
		var y := 1.0
		if bone_name == "Head":
			y = 1.65
		elif bone_name == "Spine":
			y = 1.3
		elif bone_name.ends_with("LowerLeg"):
			y = 0.45
		elif bone_name.ends_with("Leg"):
			y = 0.85
		skel.set_bone_rest(idx, Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.0)))
	skel.reset_bone_poses()
	return skel


func _test_humanoid_actions() -> bool:
	if not _require(HumanoidActions.get_action_names() == EXPECTED_ACTIONS, "HumanoidActions.ACTION_NAMES does not match the required 27 actions"):
		return false
	if not _require(HumanoidActions.get_clip_names().size() >= 20, "HumanoidActions must expose at least 20 real procedural clips"):
		return false
	for action in HumanoidActions.get_action_names():
		if not _require(HumanoidActions.has_clip(action), "Action has no clip mapping: " + str(action)):
			return false
	for mapping in ["walk_to", "enter", "exit"]:
		if not _require(HumanoidActions.get_clip_name(mapping) == "walk", "%s must map to the walk clip" % mapping):
			return false
	if not _require(HumanoidActions.get_clip_name("talk_seated") != "", "talk_seated must map to a seated talk clip"):
		return false
	if not _require(HumanoidActions.get_clip_name("look_at") in ["look_at", "look", "idle"], "look_at must map to a look/idle clip"):
		return false
	var holder := Node3D.new()
	root.add_child(holder)
	var skel := _make_test_skeleton()
	holder.add_child(skel)
	var player := HumanoidActions.ensure_library(holder)
	if not _require(player != null, "HumanoidActions.ensure_library returned null"):
		return false
	if not _require(player.get_animation_list().size() >= 20, "Generated AnimationLibrary has fewer than 20 clips"):
		return false
	var lib := player.get_animation_library(HumanoidActions.LIB_NAME)
	if not _require(lib != null, "humanoid_actions AnimationLibrary missing"):
		return false
	for clip_name in HumanoidActions.get_clip_names():
		var anim := lib.get_animation(str(clip_name))
		if not _require(anim != null and anim.get_track_count() > 0, "Empty procedural clip: " + str(clip_name)):
			return false
	for action in HumanoidActions.get_action_names():
		if not _require(HumanoidActions.play_action(holder, str(action), 0.1), "HumanoidActions.play_action failed for " + str(action)):
			return false
	holder.queue_free()
	print("  humanoid action library OK (27 actions, %d clips)" % HumanoidActions.get_clip_names().size())
	return true


func _test_anchor_and_lighting() -> bool:
	var catalog := LocationCatalog.new()
	var loc := catalog.get_location("loc_cozy_cafe_01")
	var anchors := AnchorSystem.new(loc)
	if not _require(not anchors.get_anchor("stand_center").is_empty(), "AnchorSystem.get_anchor failed"):
		return false
	if not _require(anchors.resolve_position("stand_center").is_equal_approx(Vector3(0.8, 0.0, 0.6)), "AnchorSystem.resolve_position mismatch"):
		return false
	if not _require(is_equal_approx(anchors.yaw_for_anchor("stand_center"), 0.0), "Facing -Z must yield yaw 0"):
		return false
	if not _require(absf(abs(anchors.yaw_for_anchor("wall_near_window")) - PI) < 0.01, "Facing +Z must yield yaw PI"):
		return false
	if not _require(absf(anchors.yaw_for_anchor("wall_right_lean") - PI * 0.5) < 0.01, "Facing -X must yield yaw PI/2"):
		return false
	if not _require(str(anchors.nearest_walkable_anchor(Vector3(0.8, 0.0, 0.6)).get("id", "")) == "stand_center", "nearest_walkable_anchor mismatch"):
		return false
	if not _require(AnchorSystem.is_walkable_kind("doorway") and not AnchorSystem.is_walkable_kind("look_target"), "AnchorSystem.is_walkable_kind mismatch"):
		return false
	if not _require(bool(anchors.validate_look_at("camera", ["sara"]).get("ok", false)), "validate_look_at rejected camera"):
		return false
	var look_bad := anchors.validate_look_at("nowhere", ["sara"])
	if not _require(not bool(look_bad.get("ok", true)) and (look_bad.get("valid_values", []) as Array).has("camera"), "validate_look_at must return valid values on error"):
		return false

	if not _require(LightingPresets.get_preset_names() == ["morning", "sunset", "night"], "LightingPresets preset names mismatch"):
		return false
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	var colors: Dictionary = {}
	for preset in LightingPresets.get_preset_names():
		if not _require(LightingPresets.apply_preset(env, sun, str(preset)), "LightingPresets.apply_preset failed for " + str(preset)):
			return false
		if not _require(env.fog_enabled and env.ambient_light_energy > 0.0 and sun.light_energy > 0.0, "Lighting preset did not configure fog/ambient/sun: " + str(preset)):
			return false
		colors[preset] = sun.light_color.to_html(false)
	if not _require(colors["morning"] != colors["sunset"] and colors["sunset"] != colors["night"], "Lighting presets must produce distinct light colors"):
		return false
	if not _require(not LightingPresets.apply_preset(env, sun, "noon"), "Invalid lighting preset must be rejected"):
		return false
	print("  anchor system + lighting presets OK")
	return true


func _test_camera_director() -> bool:
	var cam_dir := CameraDirector.new()
	var actors := {
		"sara": {"position": Vector3(0.0, 0.0, 0.0), "height": 1.65, "forward": Vector3(0.0, 0.0, -1.0)},
		"ali": {"position": Vector3(1.8, 0.0, 0.5), "height": 1.8, "forward": Vector3(0.0, 0.0, 1.0)},
	}
	var positions: Dictionary = {}
	for shot in CameraDirector.SHOTS:
		var beat_camera := {"shot": shot, "subject": "sara", "movement": "static"}
		if shot == "over_the_shoulder":
			beat_camera["over_actor"] = "ali"
		var cam := cam_dir.compute_camera(beat_camera, actors, {}, null)
		if not _require(bool(cam.get("ok", false)), "CameraDirector failed for shot " + str(shot) + ": " + str(cam.get("error", ""))):
			return false
		if not _require(cam.get("position") is Vector3 and cam.get("look_at") is Vector3 and float(cam.get("fov", 0.0)) > 0.0, "Camera result missing position/look_at/fov for " + str(shot)):
			return false
		if not _require(is_finite((cam["position"] as Vector3).x) and is_finite((cam["look_at"] as Vector3).length()), "Non-finite camera result for " + str(shot)):
			return false
		positions[shot] = cam["position"]
	if not _require(positions["wide"] != positions["close_up"] and positions["medium"] != positions["close_up"], "Different shots must yield different camera positions"):
		return false
	var two := cam_dir.compute_camera({"shot": "two_shot", "subject": "sara", "movement": "static"}, actors, {}, null)
	if not _require(bool(two.get("ok", false)) and str(two.get("second_actor", "")) == "ali", "two_shot must use both principal actors"):
		return false
	var bad_ots := cam_dir.compute_camera({"shot": "over_the_shoulder", "subject": "sara", "movement": "static"}, actors, {}, null)
	if not _require(not bool(bad_ots.get("ok", true)), "over_the_shoulder without over_actor must fail"):
		return false
	var bad_shot := cam_dir.compute_camera({"shot": "fisheye", "subject": "sara", "movement": "static"}, actors, {}, null)
	if not _require(not bool(bad_shot.get("ok", true)) and (bad_shot.get("valid_values", []) as Array).has("wide"), "Invalid shot must return valid shot values"):
		return false
	var base := cam_dir.compute_camera({"shot": "medium", "subject": "sara", "movement": "static"}, actors, {}, null)
	var base_distance := (base["position"] as Vector3).distance_to(base["look_at"] as Vector3)
	for movement in CameraDirector.CAMERA_MOVEMENTS:
		var move_t := 0.25 if movement == "pan" else 0.5
		var moved := cam_dir.apply_movement(base, str(movement), move_t)
		if not _require(bool(moved.get("ok", false)), "apply_movement failed for " + str(movement)):
			return false
		if not _require(moved.get("position") is Vector3 and moved.get("look_at") is Vector3, "apply_movement missing vectors for " + str(movement)):
			return false
		if movement == "static":
			if not _require((moved["position"] as Vector3).is_equal_approx(base["position"]) and (moved["look_at"] as Vector3).is_equal_approx(base["look_at"]), "static movement must not change the camera"):
				return false
		elif movement == "slow_dolly_in":
			var d_in := (moved["position"] as Vector3).distance_to(base["look_at"] as Vector3)
			if not _require(d_in < base_distance, "slow_dolly_in must move closer to the target"):
				return false
		elif movement == "slow_dolly_out":
			var d_out := (moved["position"] as Vector3).distance_to(base["look_at"] as Vector3)
			if not _require(d_out > base_distance, "slow_dolly_out must move away from the target"):
				return false
		elif movement == "pan":
			if not _require(not (moved["look_at"] as Vector3).is_equal_approx(base["look_at"]), "pan must shift the look-at target"):
				return false
	for movement in CameraDirector.CAMERA_MOVEMENTS:
		for t in [0.0, 0.5, 1.0]:
			var mv := cam_dir.apply_movement(base, str(movement), float(t))
			if not _require(bool(mv.get("ok", false)) and is_finite((mv["position"] as Vector3).x), "apply_movement invalid at t=%s for %s" % [str(t), str(movement)]):
				return false
	var bad_move := cam_dir.apply_movement(base, "teleport", 0.5)
	if not _require(not bool(bad_move.get("ok", true)) and (bad_move.get("valid_values", []) as Array).has("pan"), "Invalid camera movement must return valid_values"):
		return false
	print("  camera director 5 shots + 5 movements OK")
	return true


func _test_beat_timeline() -> bool:
	var catalog := LocationCatalog.new()
	var location := catalog.get_location("loc_cozy_cafe_01")
	var project := ProjectSerializer.new().create_default_project("Timeline Test")
	if not _require(bool(BeatTimeline.validate_setup(project, location, {"location_id": "loc_cozy_cafe_01"}).get("ok", false)), "Valid setup must pass validation"):
		return false
	var bad_preset := BeatTimeline.validate_setup(project, location, {"location_id": "loc_cozy_cafe_01", "lighting_preset": "noon"})
	if not _require(not bool(bad_preset.get("ok", true)) and bad_preset.get("valid_values", []) == BeatTimeline.LIGHTING_PRESETS, "Invalid lighting_preset must return valid presets"):
		return false
	var bad_loc := BeatTimeline.validate_setup(project, location, {"location_id": "loc_office_01"})
	if not _require(not bool(bad_loc.get("ok", true)), "Location mismatch must fail validation"):
		return false
	var bad_cast := BeatTimeline.validate_setup(project, location, {
		"location_id": "loc_cozy_cafe_01",
		"cast": [{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "look_window"}],
	})
	if not _require(not bool(bad_cast.get("ok", true)) and (bad_cast.get("valid_values", []) as Array).has("door_entrance"), "Non-walkable spawn_anchor must fail with valid walkable anchors"):
		return false
	var bad_dup := BeatTimeline.validate_setup(project, location, {
		"location_id": "loc_cozy_cafe_01",
		"cast": [
			{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
			{"actor_id": "sara", "character_id": "char_ali_01", "spawn_anchor": "stand_center"},
		],
	})
	if not _require(not bool(bad_dup.get("ok", true)), "Duplicate actor_id must fail validation"):
		return false
	var bad_space := BeatTimeline.validate_setup(project, location, {
		"location_id": "loc_cozy_cafe_01",
		"cast": [{"actor_id": "bad actor", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"}],
	})
	if not _require(not bool(bad_space.get("ok", true)), "actor_id with whitespace must fail validation"):
		return false

	project["location_id"] = "loc_cozy_cafe_01"
	project["lighting_preset"] = "sunset"
	project["cast"] = [
		{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
		{"actor_id": "ali", "character_id": "char_ali_01", "spawn_anchor": "wall_near_window"},
	]
	var beat1_patch := {
		"title": "Ali leans by the window",
		"duration_sec": 4.0,
		"camera": {"shot": "medium", "subject": "ali", "movement": "slow_dolly_in"},
		"actions": [
			{"actor_id": "ali", "action": "lean_back", "target_anchor": "wall_near_window", "expression": "sad"},
			{"actor_id": "sara", "action": "walk_to", "target_anchor": "table_01_chair_a", "expression": "neutral"},
		],
		"dialogue": null,
	}
	var r1 := BeatTimeline.upsert_beat(project, beat1_patch, location)
	if not _require(bool(r1.get("ok", false)) and str(r1.get("data", {}).get("beat_id", "")) == "beat_01" and bool(r1.get("data", {}).get("created", false)), "beat_01 creation failed: " + str(r1.get("error", ""))):
		return false
	var r2 := BeatTimeline.upsert_beat(project, {
		"title": "Sara greets Ali",
		"duration_sec": 3.5,
		"camera": {"shot": "over_the_shoulder", "subject": "sara", "over_actor": "ali", "movement": "static"},
		"actions": [
			{"actor_id": "sara", "action": "wave", "look_at": "ali", "expression": "happy"},
			{"actor_id": "ali", "action": "lean_back", "look_at": "sara", "expression": "surprised"},
		],
		"dialogue": {"actor_id": "sara", "text": "You're early for once!", "emotion": "cheerful"},
	}, location)
	if not _require(bool(r2.get("ok", false)) and str(r2.get("data", {}).get("beat_id", "")) == "beat_02", "beat_02 creation failed: " + str(r2.get("error", ""))):
		return false
	var edit := BeatTimeline.upsert_beat(project, {"beat_id": "beat_01", "title": "Ali leans by the window (updated)"}, location)
	if not _require(bool(edit.get("ok", false)) and not bool(edit.get("data", {}).get("created", true)) and is_equal_approx(float(project["beats"][0]["duration_sec"]), 4.0) and str(project["beats"][0]["title"]) == "Ali leans by the window (updated)", "Beat edit did not merge/preserve fields"):
		return false
	if not _require(str(project["beats"][1]["camera"]["over_actor"]) == "ali", "OTS over_actor not stored"):
		return false
	if not _require(project["beats"][1]["dialogue"] is Dictionary and str(project["beats"][1]["dialogue"]["text"]) == "You're early for once!", "Dialogue dictionary was not stored as provided"):
		return false

	# Insertion position + next sequential id.
	var insert_project := project.duplicate(true)
	var insert_res := BeatTimeline.upsert_beat(insert_project, {
		"title": "Inserted Beat",
		"duration_sec": 1.0,
		"camera": {"shot": "wide", "subject": "sara", "movement": "static"},
		"actions": [],
	}, location, 0)
	if not _require(bool(insert_res.get("ok", false)) and str(insert_project["beats"][0]["id"]) == "beat_03" and str(insert_project["beats"][1]["id"]) == "beat_01", "Beat insertion at position/next id failed"):
		return false

	var beat_count_before := (project["beats"] as Array).size()
	var invalid_patches: Array = [
		{"duration_sec": 0.2, "camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": []},
		{"duration_sec": 121.0, "camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": []},
		{"camera": {"shot": "medium", "subject": "nobody", "movement": "static"}, "actions": []},
		{"camera": {"shot": "fisheye", "subject": "sara", "movement": "static"}, "actions": []},
		{"camera": {"shot": "medium", "subject": "sara", "movement": "zoom"}, "actions": []},
		{"camera": {"shot": "over_the_shoulder", "subject": "sara", "movement": "static"}, "actions": []},
		{"camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": [{"actor_id": "ghost", "action": "wave"}]},
		{"camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": [{"actor_id": "sara", "action": "moonwalk"}]},
		{"camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": [{"actor_id": "sara", "action": "wave", "target_anchor": "no_such_anchor"}]},
		{"camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": [{"actor_id": "sara", "action": "sit", "target_anchor": "stand_center"}]},
		{"camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": [{"actor_id": "sara", "action": "wave", "look_at": "nowhere"}]},
		{"camera": {"shot": "medium", "subject": "sara", "movement": "static"}, "actions": [{"actor_id": "sara", "action": "wave", "expression": "tired"}]},
	]
	for bad_patch in invalid_patches:
		var bad_res := BeatTimeline.upsert_beat(project, bad_patch, location)
		if not _require(not bool(bad_res.get("ok", true)), "Invalid beat patch should be rejected: " + str(bad_patch)):
			return false
	if not _require((project["beats"] as Array).size() == beat_count_before, "Failed beat validations must not mutate the project"):
		return false
	var bad_anchor_res := BeatTimeline.upsert_beat(project, {
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "wave", "target_anchor": "no_such_anchor"}],
	}, location)
	if not _require(not bool(bad_anchor_res.get("ok", true)) and (bad_anchor_res.get("valid_values", []) as Array).has("door_entrance"), "Invalid anchor_id error must include valid anchor values"):
		return false

	var cam_res := BeatTimeline.set_camera_shot(project, "beat_01", {"shot": "close_up", "movement": "pan"}, location)
	if not _require(bool(cam_res.get("ok", false)) and str(project["beats"][0]["camera"]["shot"]) == "close_up" and str(project["beats"][0]["camera"]["subject"]) == "ali", "set_camera_shot must merge only camera fields"):
		return false
	var cam_bad := BeatTimeline.set_camera_shot(project, "beat_999", {"shot": "wide"}, location)
	if not _require(not bool(cam_bad.get("ok", true)) and (cam_bad.get("valid_values", []) as Array).has("beat_01"), "set_camera_shot on unknown beat must list valid beat ids"):
		return false
	if not _require(str(project["beats"][0]["title"]) == "Ali leans by the window (updated)" and (project["beats"][0]["actions"] as Array).size() == 2, "set_camera_shot must not mutate other beat fields"):
		return false

	var summary := BeatTimeline.build_scene_summary(project, location, {"door_entrance": "sara", "wall_near_window": "ali"})
	if not _require(summary.contains("Cozy Cafe") and summary.contains("sara@door_entrance") and summary.contains("beat_01") and summary.contains("medium") == false, "Scene summary missing expected compact content"):
		return false
	if not _require(summary.contains("Beat") and summary.contains("4.0s") and summary.contains("actions"), "Scene summary must list beats, durations and action counts"):
		return false
	print("  BeatTimeline setup/beat/camera validation OK")
	return true


func _test_stage_director() -> bool:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var director := StageDirector.new(core, engine)
	var stage := Node3D.new()
	root.add_child(stage)
	director.attach_stage_root(stage)

	var bad_setup := director.setup_scene({
		"location_id": "loc_cozy_cafe_01",
		"cast": [{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "does_not_exist"}],
	}, "mcp")
	if not _require(not bool(bad_setup.get("ok", true)) and (bad_setup.get("valid_values", []) as Array).has("door_entrance"), "StageDirector setup must return valid anchors on bad spawn_anchor"):
		return false
	if not _require(core.command_bus.get_history().undo_count() == 0, "Failed setup must not add Undo history"):
		return false

	var setup_res := director.setup_scene({
		"location_id": "loc_cozy_cafe_01",
		"lighting_preset": "sunset",
		"cast": [
			{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
			{"actor_id": "ali", "character_id": "char_ali_01", "spawn_anchor": "wall_near_window"},
		],
	}, "mcp")
	if not _require(bool(setup_res.get("ok", false)), "StageDirector setup_scene failed: " + str(setup_res.get("error", ""))):
		return false
	if not _require(core.command_bus.get_history().undo_count() == 1, "Setup command must go through CommandBus history"):
		return false
	var commands := core.command_bus.get_history().get_undo_summary()
	if not _require(not commands.is_empty() and str(commands[commands.size() - 1].get("command_name", "")) == "setup_scene" and str(commands[commands.size() - 1].get("source", "")) == "mcp", "Setup command metadata/source mismatch"):
		return false
	if not _require(str(core.project_state.get("location_id", "")) == "loc_cozy_cafe_01" and str(core.project_state.get("lighting_preset", "")) == "sunset", "setup_scene did not update project state"):
		return false
	if not _require(director.scene_manager.location.get("id", "") == "loc_cozy_cafe_01", "setup_scene did not load the 3D location"):
		return false
	if not _require(FileAccess.file_exists(StageDirector.PROJECT_PATH), "Project was not saved to user://projects/current.studio.json"):
		return false
	if not _require(director.scene_manager.get_actor_ids().size() == 2, "setup_scene did not spawn cast actors"):
		return false
	for cast_entry in core.project_state.get("cast", []):
		var aid := str(cast_entry["actor_id"])
		var node := director.scene_manager.get_actor_node(aid)
		var anchor_id := str(cast_entry["spawn_anchor"])
		var pos := director.anchor_system.resolve_position(anchor_id)
		if not _require(node != null and node.position.is_equal_approx(pos) and absf(node.position.y) < 0.001, "Spawned actor is not on its anchor floor point: " + aid):
			return false
		var expected_fwd := director.anchor_system.resolve_forward(anchor_id)
		var actual_fwd := node.global_transform.basis * Vector3(0.0, 0.0, -1.0)
		actual_fwd.y = 0.0
		if not _require(actual_fwd.normalized().dot(expected_fwd) > 0.999, "Spawned actor does not face anchor forward: " + aid):
			return false

	# Setup Undo/Redo restores project state and scene/cast.
	var undo_setup := core.command_bus.undo()
	if not _require(bool(undo_setup.get("ok", false)) and str(core.project_state.get("location_id", "")) == "" and director.scene_manager.location.is_empty() and director.scene_manager.get_actor_ids().is_empty(), "Undo setup must restore empty project and clear the scene"):
		return false
	var redo_setup := core.command_bus.redo()
	if not _require(bool(redo_setup.get("ok", false)) and str(core.project_state.get("location_id", "")) == "loc_cozy_cafe_01" and director.scene_manager.get_actor_ids().size() == 2, "Redo setup must restore location and cast actors"):
		return false
	await _wait_frames(6)

	var beat1_res := director.add_or_update_beat({
		"title": "Ali leans by the window",
		"duration_sec": 4.0,
		"camera": {"shot": "medium", "subject": "ali", "movement": "slow_dolly_in"},
		"actions": [
			{"actor_id": "ali", "action": "lean_back", "target_anchor": "wall_near_window", "expression": "sad"},
			{"actor_id": "sara", "action": "walk_to", "target_anchor": "table_01_chair_a", "expression": "neutral"},
		],
		"dialogue": null,
	}, "mcp")
	if not _require(bool(beat1_res.get("ok", false)) and str(beat1_res.get("data", {}).get("beat_id", "")) == "beat_01", "add_or_update_beat beat_01 failed: " + str(beat1_res.get("error", ""))):
		return false
	var beat2_res := director.add_or_update_beat({
		"title": "Sara greets Ali",
		"duration_sec": 3.5,
		"camera": {"shot": "over_the_shoulder", "subject": "sara", "over_actor": "ali", "movement": "static"},
		"actions": [
			{"actor_id": "sara", "action": "wave", "look_at": "ali", "expression": "happy"},
			{"actor_id": "ali", "action": "lean_back", "look_at": "sara", "expression": "surprised"},
		],
		"dialogue": {"actor_id": "sara", "text": "You're early for once!", "emotion": "cheerful"},
	}, "mcp")
	if not _require(bool(beat2_res.get("ok", false)) and str(beat2_res.get("data", {}).get("beat_id", "")) == "beat_02", "add_or_update_beat beat_02 failed: " + str(beat2_res.get("error", ""))):
		return false
	if not _require((core.project_state.get("beats", []) as Array).size() == 2, "Two beats were not persisted in project_state"):
		return false

	var forbidden_beat := director.add_or_update_beat({
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "wave", "target_anchor": "bad_anchor"}],
	}, "mcp")
	if not _require(not bool(forbidden_beat.get("ok", true)) and (forbidden_beat.get("valid_values", []) as Array).has("door_entrance"), "Invalid Beat anchor must return valid anchor values"):
		return false

	var beats_before_undo := (core.project_state.get("beats", []) as Array).size()
	var undo_beat := core.command_bus.undo()
	if not _require(bool(undo_beat.get("ok", false)) and (core.project_state.get("beats", []) as Array).size() == beats_before_undo - 1 and str(core.project_state.get("location_id", "")) == "loc_cozy_cafe_01", "Undo beat must restore project_state and keep scene"):
		return false
	var redo_beat := core.command_bus.redo()
	if not _require(bool(redo_beat.get("ok", false)) and (core.project_state.get("beats", []) as Array).size() == beats_before_undo and str(core.project_state.get("location_id", "")) == "loc_cozy_cafe_01", "Redo beat must restore project_state and scene"):
		return false
	if not _require(director.scene_manager.get_actor_ids().size() == 2, "Beat Undo/Redo must keep the stage actors in sync"):
		return false

	var cam_res := director.set_camera_shot({
		"beat_id": "beat_02", "shot": "over_the_shoulder", "subject": "sara",
		"over_actor": "ali", "movement": "pan",
	}, "ui")
	if not _require(bool(cam_res.get("ok", false)) and str(core.project_state["beats"][1]["camera"]["movement"]) == "pan", "set_camera_shot failed: " + str(cam_res.get("error", ""))):
		return false
	var undo_cam := core.command_bus.undo()
	if not _require(bool(undo_cam.get("ok", false)) and str(core.project_state["beats"][1]["camera"]["movement"]) == "static", "Undo set_camera_shot did not restore camera"):
		return false
	var redo_cam := core.command_bus.redo()
	if not _require(bool(redo_cam.get("ok", false)) and str(core.project_state["beats"][1]["camera"]["movement"]) == "pan", "Redo set_camera_shot did not reapply camera"):
		return false
	core.command_bus.undo()

	var occupancy := director.get_anchors_with_occupancy()
	var door_occ := ""
	var wall_occ := ""
	for anchor in occupancy:
		if str(anchor.get("id", "")) == "door_entrance":
			door_occ = str(anchor.get("occupied_by", ""))
		elif str(anchor.get("id", "")) == "wall_near_window":
			wall_occ = str(anchor.get("occupied_by", ""))
	if not _require(door_occ == "sara" and wall_occ == "ali", "Anchor occupancy is not derived from the current cast"):
		return false
	var summary_text := director.get_scene_summary_text()
	if not _require(summary_text.contains("Cozy Cafe") and summary_text.contains("beat_02") and summary_text.contains("Cast:"), "get_scene_summary_text is incomplete"):
		return false

	# Execute the two-Beat example sequence deterministically.
	var beat1: Dictionary = core.project_state["beats"][0]
	var beat2: Dictionary = core.project_state["beats"][1]
	var prep1 := director.prepare_beat(beat1)
	if not _require(bool(prep1.get("ok", false)) and (prep1.get("action_results", []) as Array).size() == 2, "prepare_beat(beat_01) failed"):
		return false
	for action_res in prep1.get("action_results", []):
		if not _require(bool(action_res.get("ok", false)), "Beat 1 action failed: " + str(action_res.get("error", ""))):
			return false
	var ali_node := director.scene_manager.get_actor_node("ali")
	var sara_node := director.scene_manager.get_actor_node("sara")
	var wall_anchor := director.anchor_system.get_anchor("wall_near_window")
	var chair_anchor := director.anchor_system.get_anchor("table_01_chair_a")
	var wall_pos := director.anchor_system.resolve_position("wall_near_window")
	var chair_pos := director.anchor_system.resolve_position("table_01_chair_a")
	if not _require(ali_node != null and ali_node.position.is_equal_approx(wall_pos) and absf(ali_node.position.y) < 0.001, "Ali did not finish at wall_near_window"):
		return false
	if not _require(sara_node != null and sara_node.position.is_equal_approx(chair_pos) and absf(sara_node.position.y) < 0.001, "Sara did not finish at table_01_chair_a"):
		return false
	var ali_fwd := ali_node.global_transform.basis * Vector3(0.0, 0.0, -1.0)
	ali_fwd.y = 0.0
	if not _require(ali_fwd.normalized().dot(director.anchor_system.resolve_forward("wall_near_window")) > 0.999, "Ali is not facing wall anchor forward"):
		return false
	var wall_inner_z := -3.0
	var clearance_to_wall := absf(ali_node.position.z - wall_inner_z)
	if not _require(clearance_to_wall >= 0.28 and clearance_to_wall >= float(wall_anchor.get("contact_offset", 0.28)) - 0.001, "Ali's body is inside/too close to the wall"):
		return false
	var sphere := SphereShape3D.new()
	sphere.radius = 0.28
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, Vector3(ali_node.position.x, 0.9, ali_node.position.z))
	query.collision_mask = 1
	var hits := director.scene_manager.get_world_3d().direct_space_state.intersect_shape(query, 16)
	if not _require(hits.is_empty(), "Ali's final body overlaps wall geometry after lean_back"):
		return false
	if not _require(str(wall_anchor.get("kind", "")) == "lean_surface" and str(chair_anchor.get("kind", "")) == "sit", "Expected example anchors are missing"):
		return false

	var prep2 := director.prepare_beat(beat2)
	if not _require(bool(prep2.get("ok", false)) and (prep2.get("action_results", []) as Array).size() == 2, "prepare_beat(beat_02) failed"):
		return false
	for action_res in prep2.get("action_results", []):
		if not _require(bool(action_res.get("ok", false)), "Beat 2 action failed: " + str(action_res.get("error", ""))):
			return false
	var cam2: Dictionary = prep2.get("camera", {})
	if not _require(bool(cam2.get("ok", false)) and str(cam2.get("shot", "")) == "over_the_shoulder" and str(cam2.get("over_actor", "")) == "ali", "Beat 2 OTS camera was not computed"):
		return false
	if not _require((cam2.get("position") as Vector3).is_finite() and (cam2.get("look_at") as Vector3).is_finite(), "Beat 2 camera has invalid coordinates"):
		return false
	var stage_camera := director.scene_manager.get_camera()
	if not _require(stage_camera.position.distance_to(cam2.get("position") as Vector3) < 0.05, "prepare_beat did not move the stage camera"):
		return false
	if not _require(director.scene_manager.get_actor_node("sara").position.is_equal_approx(chair_pos), "Beat 2 unexpectedly displaced Sara from the chair"):
		return false

	# Live playback signal path with a fast one-Beat project.
	var core2 := StudioCore.new()
	var engine2 := CharacterEngine.new(core2)
	var director2 := StageDirector.new(core2, engine2)
	var stage2 := Node3D.new()
	root.add_child(stage2)
	director2.attach_stage_root(stage2)
	if not _require(bool(director2.setup_scene({
		"location_id": "loc_cozy_cafe_01",
		"lighting_preset": "morning",
		"cast": [{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"}],
	}, "ui").get("ok", false)), "Playback setup failed"):
		return false
	if not _require(bool(director2.add_or_update_beat({
		"title": "Wave",
		"duration_sec": 0.5,
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "wave", "expression": "happy"}],
	}, "ui").get("ok", false)), "Playback beat creation failed"):
		return false
	await _wait_frames(4)
	director2.playback_speed_scale = 2.0
	var started_ids: Array[String] = []
	var finished_flag := [false]
	director2.beat_started.connect(func(beat_id: String) -> void: started_ids.append(beat_id))
	director2.playback_finished.connect(func() -> void: finished_flag[0] = true)
	director2.play_project()
	for _i in range(80):
		if finished_flag[0]:
			break
		await create_timer(0.05).timeout
	if not _require(finished_flag[0], "play_project did not emit playback_finished"):
		return false
	if not _require(started_ids.size() == 1 and started_ids[0] == "beat_01", "play_project did not emit beat_started for beat_01"):
		return false
	director2.stop_playback()
	stage2.queue_free()
	stage.queue_free()
	await _wait_frames(1)
	print("  StageDirector commands + Undo/Redo + 2-Beat example + playback OK")
	return true


func _test_mcp_stage_tools() -> bool:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var guard := MCPSecurityGuard.new()
	var director := StageDirector.new(core, engine)
	var stage := Node3D.new()
	root.add_child(stage)
	director.attach_stage_root(stage)
	var registry := MCPToolRegistry.new(engine, guard, director)
	var resources := MCPResources.new(engine, director, director.location_catalog)

	for tool_name in ["list_locations_and_actions", "setup_scene", "add_or_update_beat", "set_camera_shot"]:
		if not _require(guard.is_tool_allowed(tool_name), "MCPSecurityGuard must allow " + tool_name):
			return false
	if not _require(not guard.is_tool_allowed("shell_exec") and not guard.is_tool_allowed("eval_gdscript"), "MCPSecurityGuard must reject dangerous tools"):
		return false
	if not _require(registry.get_mcp_tools().size() == 9, "MCP registry must expose 9 semantic tools in Phase 2"):
		return false
	var tool_names: Array = []
	for tool in registry.get_mcp_tools():
		tool_names.append(str(tool.get("name", "")))
	for tool_name in ["list_locations_and_actions", "setup_scene", "add_or_update_beat", "set_camera_shot"]:
		if not _require(tool_name in tool_names, "Missing MCP tool schema: " + tool_name):
			return false

	var legacy_resources := MCPResources.new(engine)
	if not _require(bool(legacy_resources.read_resource("studio://characters/library").get("ok", false)), "Legacy MCPResources(engine) constructor must keep working"):
		return false
	var legacy_registry := MCPToolRegistry.new(engine, guard)
	if not _require(legacy_registry.get_mcp_tools().size() == 9, "Legacy MCPToolRegistry(engine, guard) constructor must keep working"):
		return false

	var listed := registry.call_tool("list_locations_and_actions", {})
	if not _require(bool(listed.get("ok", false)), "list_locations_and_actions failed"):
		return false
	var list_data: Dictionary = listed.get("data", {})
	if not _require((list_data.get("locations", []) as Array).size() == 4 and (list_data.get("actions", []) as Array).size() == 27, "list_locations_and_actions returned wrong locations/actions"):
		return false
	if not _require(list_data.get("shots", []) == BeatTimeline.SHOTS and list_data.get("camera_movements", []) == BeatTimeline.CAMERA_MOVEMENTS and list_data.get("expressions", []) == BeatTimeline.EXPRESSIONS and list_data.get("lighting_presets", []) == BeatTimeline.LIGHTING_PRESETS, "list_locations_and_actions enum lists mismatch"):
		return false
	if not _require(list_data.has("current_scene"), "list_locations_and_actions missing current_scene"):
		return false

	var denied := registry.call_tool("shell_exec", {"command": "ls"})
	if not _require(not bool(denied.get("ok", true)), "MCP registry allowed dangerous shell_exec"):
		return false
	var bad_setup := registry.call_tool("setup_scene", {
		"location_id": "loc_cozy_cafe_01",
		"cast": [{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "nope"}],
	}, "mcp")
	if not _require(not bool(bad_setup.get("ok", true)) and (bad_setup.get("valid_values", []) as Array).has("door_entrance"), "MCP setup_scene bad anchor must return valid_values"):
		return false
	var bad_location := registry.call_tool("setup_scene", {"location_id": "loc_missing"}, "mcp")
	if not _require(not bool(bad_location.get("ok", true)) and (bad_location.get("valid_values", []) as Array).has("loc_cozy_cafe_01"), "MCP setup_scene bad location must return valid location ids"):
		return false

	var setup := registry.call_tool("setup_scene", {
		"location_id": "loc_cozy_cafe_01",
		"lighting_preset": "night",
		"cast": [
			{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
			{"actor_id": "ali", "character_id": "char_ali_01", "spawn_anchor": "wall_near_window"},
		],
	}, "mcp")
	if not _require(bool(setup.get("ok", false)), "MCP setup_scene failed: " + str(setup.get("error", ""))):
		return false
	await _wait_frames(6)
	var beat := registry.call_tool("add_or_update_beat", {
		"title": "Sara greets Ali",
		"duration_sec": 2.5,
		"camera": {"shot": "over_the_shoulder", "subject": "sara", "over_actor": "ali", "movement": "static"},
		"actions": [
			{"actor_id": "sara", "action": "wave", "look_at": "ali", "expression": "happy"},
			{"actor_id": "ali", "action": "lean_back", "look_at": "sara", "expression": "surprised"},
		],
	}, "mcp")
	if not _require(bool(beat.get("ok", false)) and str(beat.get("data", {}).get("beat_id", "")) == "beat_01", "MCP add_or_update_beat failed: " + str(beat.get("error", ""))):
		return false
	var beat_bad := registry.call_tool("add_or_update_beat", {
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "wave", "target_anchor": "no_such_anchor"}],
	}, "mcp")
	if not _require(not bool(beat_bad.get("ok", true)) and (beat_bad.get("valid_values", []) as Array).has("stand_center"), "MCP bad anchor error must list valid anchors"):
		return false
	var camera_res := registry.call_tool("set_camera_shot", {
		"beat_id": "beat_01", "shot": "two_shot", "subject": "sara", "movement": "pan",
	}, "mcp")
	if not _require(bool(camera_res.get("ok", false)) and str(core.project_state["beats"][0]["camera"]["shot"]) == "two_shot", "MCP set_camera_shot failed: " + str(camera_res.get("error", ""))):
		return false
	var bad_camera := registry.call_tool("set_camera_shot", {"beat_id": "beat_999", "shot": "wide"}, "mcp")
	if not _require(not bool(bad_camera.get("ok", true)) and (bad_camera.get("valid_values", []) as Array).has("beat_01"), "MCP bad beat_id must list valid beats"):
		return false
	var undo_count_before := core.command_bus.get_history().undo_count()
	var undo_res := registry.call_tool("undo_last_action", {"direction": "undo"}, "mcp")
	if not _require(bool(undo_res.get("ok", false)) and core.command_bus.get_history().undo_count() == undo_count_before - 1, "MCP undo_last_action failed for stage command"):
		return false
	var redo_res := registry.call_tool("undo_last_action", {"direction": "redo"}, "mcp")
	if not _require(bool(redo_res.get("ok", false)) and str(core.project_state["beats"][0]["camera"]["shot"]) == "two_shot", "MCP undo_last_action redo failed for stage command"):
		return false

	var res_list := resources.list_resources()
	var uris: Array = []
	for res_entry in res_list:
		uris.append(str(res_entry.get("uri", "")))
	for uri in ["studio://scene/summary", "studio://locations/current/anchors"]:
		if not _require(uri in uris, "MCPResources missing resource: " + uri):
			return false
	var summary := resources.read_resource("studio://scene/summary")
	if not _require(bool(summary.get("ok", false)), "Reading studio://scene/summary failed"):
		return false
	var summary_content: Dictionary = (summary.get("contents", []) as Array)[0]
	if not _require(str(summary_content.get("mimeType", "")) == "text/plain" and str(summary_content.get("text", "")).contains("Scene:") and str(summary_content.get("text", "")).contains("Beats ("), "Scene summary resource content mismatch"):
		return false
	var anchor_res := resources.read_resource("studio://locations/current/anchors")
	if not _require(bool(anchor_res.get("ok", false)), "Reading studio://locations/current/anchors failed"):
		return false
	var anchor_content: Dictionary = (anchor_res.get("contents", []) as Array)[0]
	if not _require(str(anchor_content.get("mimeType", "")) == "application/json", "Anchors resource mimeType mismatch"):
		return false
	var anchor_json = JSON.parse_string(str(anchor_content.get("text", "{}")))
	if not _require(anchor_json is Dictionary and (anchor_json.get("anchors", []) as Array).size() == 10, "Anchors resource JSON mismatch"):
		return false
	var occupied_found := false
	for anchor in anchor_json.get("anchors", []):
		if anchor is Dictionary and anchor.has("occupied_by"):
			if str(anchor.get("occupied_by", "")) == "sara" or str(anchor.get("occupied_by", "")) == "ali":
				occupied_found = true
	if not _require(occupied_found, "Anchors resource must include occupied_by values"):
		return false
	stage.queue_free()
	await _wait_frames(1)
	print("  MCP stage tools + resources + security OK")
	return true

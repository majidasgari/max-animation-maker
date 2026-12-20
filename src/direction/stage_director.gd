class_name StageDirector
extends RefCounted
## Core-First scene director: semantic setup, Beat timeline, camera and playback orchestration.

signal project_changed(project: Dictionary)
signal scene_loaded(location_id: String)
signal beat_started(beat_id: String)
signal playback_finished

const PROJECT_PATH := "user://projects/current.studio.json"
const PROJECT_ALLOWED_ROOT := "user://projects/"
const CHARACTER_STARTER_DIR := "res://assets/starter_characters/"
const CHARACTER_USER_DIR := "user://characters/"

var studio_core: StudioCore
var character_engine: CharacterEngine
var location_catalog: LocationCatalog
var scene_manager: SceneManager
var anchor_system: AnchorSystem = AnchorSystem.new()
var action_executor: ActionExecutor
var camera_director: CameraDirector

var playback_speed_scale: float = 1.0

var _stage_root: Node3D = null
var _is_playing: bool = false
var _playback_generation: int = 0


class SetupSceneCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_project: Dictionary = {}
	var before_state: Dictionary = {}
	var after_state: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "ui") -> void:
		command_name = "setup_scene"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)
		metadata = {"location_id": str(args.get("location_id", ""))}

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_setup_candidate(args)
		if not bool(built.get("ok", false)):
			return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", [])}
		candidate_project = (built.get("project", {}) as Dictionary).duplicate(true)
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "data": {}}
		if candidate_project.is_empty():
			var built := director_ref._build_setup_candidate(args)
			if not bool(built.get("ok", false)):
				return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", []), "data": {}}
			candidate_project = (built.get("project", {}) as Dictionary).duplicate(true)
		before_state = director_ref.studio_core.project_state.duplicate(true)
		after_state = candidate_project.duplicate(true)
		director_ref.studio_core.project_state = after_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {
			"ok": true,
			"error": "",
			"data": {
				"project": director_ref.studio_core.project_state.duplicate(true),
				"scene": {
					"location_id": str(after_state.get("location_id", "")),
					"lighting_preset": str(after_state.get("lighting_preset", "")),
					"cast_count": (after_state.get("cast", []) as Array).size(),
				},
			},
		}

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		director_ref.studio_core.project_state = before_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


class AddOrUpdateBeatCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_project: Dictionary = {}
	var before_state: Dictionary = {}
	var after_state: Dictionary = {}
	var beat_result: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "ui") -> void:
		command_name = "add_or_update_beat"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)
		metadata = {"beat_id": str(args.get("beat_id", args.get("id", "")))}

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var location := director_ref._current_location_dict()
		if location.is_empty():
			return {
				"ok": false,
				"error": "No location selected. Call setup_scene first.",
				"valid_values": director_ref.location_catalog.get_all_location_ids(),
			}
		var candidate := director_ref.studio_core.project_state.duplicate(true)
		var place_value: Variant = null
		if args.has("position"):
			place_value = args.get("position")
		elif args.has("place"):
			place_value = args.get("place")
		var res := BeatTimeline.upsert_beat(candidate, args, location, place_value)
		if not bool(res.get("ok", false)):
			return {"ok": false, "error": str(res.get("error", "")), "valid_values": res.get("valid_values", [])}
		candidate_project = candidate
		beat_result = res.get("data", {})
		metadata["beat_id"] = str(beat_result.get("beat_id", ""))
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "data": {}}
		if candidate_project.is_empty():
			var check := validate()
			if not bool(check.get("ok", false)):
				return {"ok": false, "error": str(check.get("error", "")), "valid_values": check.get("valid_values", []), "data": {}}
		before_state = director_ref.studio_core.project_state.duplicate(true)
		after_state = candidate_project.duplicate(true)
		director_ref.studio_core.project_state = after_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": "", "data": beat_result.duplicate(true)}

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		director_ref.studio_core.project_state = before_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


class SetCameraShotCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_project: Dictionary = {}
	var before_state: Dictionary = {}
	var after_state: Dictionary = {}
	var camera_result: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "ui") -> void:
		command_name = "set_camera_shot"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)
		metadata = {"beat_id": str(args.get("beat_id", ""))}

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var location := director_ref._current_location_dict()
		if location.is_empty():
			return {
				"ok": false,
				"error": "No location selected. Call setup_scene first.",
				"valid_values": director_ref.location_catalog.get_all_location_ids(),
			}
		var beat_id := str(args.get("beat_id", "")).strip_edges()
		if beat_id.is_empty():
			return {"ok": false, "error": "Parameter 'beat_id' is required.", "valid_values": []}
		var patch := director_ref._extract_camera_patch(args)
		var candidate := director_ref.studio_core.project_state.duplicate(true)
		var res := BeatTimeline.set_camera_shot(candidate, beat_id, patch, location)
		if not bool(res.get("ok", false)):
			return {"ok": false, "error": str(res.get("error", "")), "valid_values": res.get("valid_values", [])}
		candidate_project = candidate
		camera_result = res.get("data", {})
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "data": {}}
		if candidate_project.is_empty():
			var check := validate()
			if not bool(check.get("ok", false)):
				return {"ok": false, "error": str(check.get("error", "")), "valid_values": check.get("valid_values", []), "data": {}}
		before_state = director_ref.studio_core.project_state.duplicate(true)
		after_state = candidate_project.duplicate(true)
		director_ref.studio_core.project_state = after_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": "", "data": camera_result.duplicate(true)}

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		director_ref.studio_core.project_state = before_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


func _init(p_core: StudioCore = null, p_engine: CharacterEngine = null, p_catalog: LocationCatalog = null) -> void:
	studio_core = p_core if p_core != null else StudioCore.new()
	character_engine = p_engine if p_engine != null else CharacterEngine.new(studio_core)
	location_catalog = p_catalog if p_catalog != null else LocationCatalog.new()
	scene_manager = SceneManager.new()
	scene_manager.name = "StageSceneManager"
	action_executor = ActionExecutor.new(scene_manager)
	camera_director = CameraDirector.new()
	anchor_system = AnchorSystem.new()


func attach_stage_root(stage_root: Node3D) -> void:
	if stage_root == null:
		return
	_stage_root = stage_root
	if scene_manager.get_parent() != stage_root:
		if scene_manager.get_parent() != null:
			scene_manager.get_parent().remove_child(scene_manager)
		stage_root.add_child(scene_manager)
	var loc_id := str(studio_core.project_state.get("location_id", ""))
	if not loc_id.is_empty() and str(scene_manager.location.get("id", "")) != loc_id:
		_apply_project_to_scene()


func get_stage_root() -> Node3D:
	return _stage_root


func list_locations_and_actions() -> Dictionary:
	var loc_id := str(studio_core.project_state.get("location_id", ""))
	var loc := _current_location_dict()
	var current_scene := {
		"location_id": loc_id,
		"location_name": str(loc.get("name", "")),
		"lighting_preset": str(studio_core.project_state.get("lighting_preset", "")),
		"cast": (studio_core.project_state.get("cast", []) as Array).duplicate(true),
		"beat_count": (studio_core.project_state.get("beats", []) as Array).size(),
		"scene_summary": get_scene_summary_text(),
	}
	var payload := {
		"locations": location_catalog.list_locations(),
		"actions": HumanoidActions.get_action_names(),
		"shots": BeatTimeline.SHOTS.duplicate(),
		"camera_movements": BeatTimeline.CAMERA_MOVEMENTS.duplicate(),
		"expressions": BeatTimeline.EXPRESSIONS.duplicate(),
		"lighting_presets": BeatTimeline.LIGHTING_PRESETS.duplicate(),
		"current_scene": current_scene,
	}
	var out := {"ok": true, "error": "", "data": payload}
	for key in payload.keys():
		out[key] = payload[key]
	return out


func setup_scene(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(SetupSceneCommand.new(self, args, source))


func add_or_update_beat(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(AddOrUpdateBeatCommand.new(self, args, source))


func set_camera_shot(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(SetCameraShotCommand.new(self, args, source))


func get_scene_summary_text() -> String:
	var loc := _current_location_dict()
	var occupancy := _occupancy_map()
	return BeatTimeline.build_scene_summary(studio_core.project_state, loc, occupancy)


func get_anchors_with_occupancy() -> Array[Dictionary]:
	var loc := _current_location_dict()
	var out: Array[Dictionary] = []
	if loc.is_empty() or not (loc.get("anchors", []) is Array):
		return out
	var occupancy := _occupancy_map()
	for anchor in loc.get("anchors", []):
		if anchor is Dictionary:
			var item: Dictionary = (anchor as Dictionary).duplicate(true)
			item["occupied_by"] = str(occupancy.get(str(anchor.get("id", "")), ""))
			out.append(item)
	return out


func prepare_beat(beat: Dictionary) -> Dictionary:
	if beat.is_empty():
		return {"ok": false, "error": "Beat is empty."}
	var actors := _current_actor_nodes()
	var cam := camera_director.compute_camera(beat.get("camera", {}), actors, _current_location_dict(), scene_manager)
	if bool(cam.get("ok", false)):
		_apply_camera_pose(cam["position"], cam["look_at"], cam["fov"])
	var action_results: Array[Dictionary] = []
	for action in beat.get("actions", []):
		if not (action is Dictionary):
			continue
		var actor_id := str(action.get("actor_id", ""))
		var node := scene_manager.get_actor_node(actor_id)
		if node == null:
			action_results.append({"ok": false, "error": "Actor '%s' is not on stage." % actor_id, "valid_values": scene_manager.get_actor_ids()})
			continue
		action_results.append(action_executor.apply_action_immediate(node, action, anchor_system))
	return {
		"ok": true,
		"error": "",
		"beat_id": str(beat.get("id", "")),
		"camera": cam,
		"action_results": action_results,
		"occupancy": get_anchors_with_occupancy(),
	}


func play_project() -> void:
	if _is_playing:
		return
	if scene_manager.get_tree() == null:
		playback_finished.emit()
		return
	_apply_project_to_scene()
	var beats: Array = studio_core.project_state.get("beats", []) if studio_core.project_state.get("beats", []) is Array else []
	if beats.is_empty():
		playback_finished.emit()
		return
	_is_playing = true
	_playback_generation += 1
	var generation := _playback_generation
	_play_all_async(generation)


func stop_playback() -> void:
	var was_playing := _is_playing
	_is_playing = false
	_playback_generation += 1
	action_executor.cancel_all_actions()
	if was_playing:
		playback_finished.emit()


func is_playing() -> bool:
	return _is_playing


func _play_all_async(generation: int) -> void:
	var beats: Array = studio_core.project_state.get("beats", []) if studio_core.project_state.get("beats", []) is Array else []
	for beat in beats:
		if generation != _playback_generation:
			return
		if not (beat is Dictionary):
			continue
		await _play_beat_async(beat, generation)
	if generation == _playback_generation:
		_is_playing = false
		playback_finished.emit()


func _play_beat_async(beat: Dictionary, generation: int) -> void:
	var beat_id := str(beat.get("id", ""))
	beat_started.emit(beat_id)
	var tree := scene_manager.get_tree()
	if tree == null:
		return
	var actors := _current_actor_nodes()
	var beat_camera: Dictionary = beat.get("camera", {}) if beat.get("camera", {}) is Dictionary else {}
	var cam := camera_director.compute_camera(beat_camera, actors, _current_location_dict(), scene_manager)
	if bool(cam.get("ok", false)):
		_apply_camera_pose(cam["position"], cam["look_at"], cam["fov"])
	for action in beat.get("actions", []):
		if not (action is Dictionary):
			continue
		var actor_id := str(action.get("actor_id", ""))
		var node := scene_manager.get_actor_node(actor_id)
		if node != null:
			action_executor.start_action_async(node, action, anchor_system, float(beat.get("duration_sec", 3.0)))
	var duration := maxf(float(beat.get("duration_sec", 3.0)) / maxf(playback_speed_scale, 0.05), 0.05)
	var movement := str(beat_camera.get("movement", "static"))
	var start_ms := Time.get_ticks_msec()
	while true:
		if generation != _playback_generation:
			return
		var elapsed := float(Time.get_ticks_msec() - start_ms) / 1000.0
		var t := clampf(elapsed / duration, 0.0, 1.0)
		if bool(cam.get("ok", false)):
			var moved := camera_director.apply_movement(cam, movement, t)
			if bool(moved.get("ok", false)):
				_apply_camera_pose(moved["position"], moved["look_at"], moved["fov"])
		if t >= 1.0:
			break
		await tree.process_frame


func _apply_camera_pose(position_value: Vector3, look_at_value: Vector3, fov: float) -> void:
	var cam := scene_manager.get_camera()
	if cam == null:
		return
	cam.fov = clampf(fov, 20.0, 90.0)
	if cam.is_inside_tree():
		cam.look_at_from_position(position_value, look_at_value, Vector3.UP)
	else:
		cam.position = position_value
		var direction := look_at_value - position_value
		if direction.length_squared() > 0.0001:
			cam.basis = Basis.looking_at(direction.normalized(), Vector3.UP)


func _build_setup_candidate(args: Dictionary) -> Dictionary:
	var loc_id := str(args.get("location_id", "")).strip_edges()
	if loc_id.is_empty():
		return {
			"ok": false,
			"error": "Parameter 'location_id' is required.",
			"valid_values": location_catalog.get_all_location_ids(),
		}
	if not location_catalog.has_location(loc_id):
		return {
			"ok": false,
			"error": "Unknown location_id '%s'. Valid: %s" % [loc_id, ", ".join(location_catalog.get_all_location_ids())],
			"valid_values": location_catalog.get_all_location_ids(),
		}
	var location := location_catalog.get_location(loc_id)
	var patch: Dictionary = {"location_id": loc_id}
	if args.has("lighting_preset"):
		patch["lighting_preset"] = args.get("lighting_preset")
	else:
		var current_preset := str(studio_core.project_state.get("lighting_preset", ""))
		patch["lighting_preset"] = current_preset if current_preset in BeatTimeline.LIGHTING_PRESETS else BeatTimeline.LIGHTING_PRESETS[0]
	if args.has("cast"):
		patch["cast"] = args.get("cast")
	else:
		if loc_id == str(studio_core.project_state.get("location_id", "")):
			patch["cast"] = studio_core.project_state.get("cast", [])
		else:
			patch["cast"] = []
	var validation := BeatTimeline.validate_setup(studio_core.project_state, location, patch)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(validation.get("error", "")),
			"valid_values": validation.get("valid_values", []),
		}
	var normalised_cast: Array = []
	for entry in patch.get("cast", []):
		if entry is Dictionary:
			normalised_cast.append({
				"actor_id": str(entry.get("actor_id", "")),
				"character_id": str(entry.get("character_id", "")),
				"spawn_anchor": str(entry.get("spawn_anchor", "")),
			})
	var candidate := studio_core.project_state.duplicate(true)
	candidate["location_id"] = loc_id
	candidate["lighting_preset"] = str(patch.get("lighting_preset", BeatTimeline.LIGHTING_PRESETS[0]))
	candidate["cast"] = normalised_cast
	return {"ok": true, "error": "", "valid_values": [], "project": candidate, "location": location}


func _extract_camera_patch(args: Dictionary) -> Dictionary:
	if args.get("camera", null) is Dictionary:
		return (args["camera"] as Dictionary).duplicate(true)
	var patch: Dictionary = {}
	for key in ["shot", "subject", "movement", "over_actor"]:
		if args.has(key):
			patch[key] = args[key]
	return patch


func _current_location_dict() -> Dictionary:
	var loc_id := str(studio_core.project_state.get("location_id", ""))
	if loc_id.is_empty() or location_catalog == null:
		return {}
	return location_catalog.get_location(loc_id)


func _apply_project_to_scene() -> Dictionary:
	if scene_manager == null:
		return {"ok": false, "error": "SceneManager is missing."}
	var loc_id := str(studio_core.project_state.get("location_id", "")).strip_edges()
	if loc_id.is_empty():
		scene_manager.clear_location()
		anchor_system = AnchorSystem.new()
		scene_manager.apply_lighting("morning")
		return {"ok": true, "location_id": "", "actor_count": 0}
	var loc := _current_location_dict()
	if loc.is_empty():
		scene_manager.clear_location()
		anchor_system = AnchorSystem.new()
		return {"ok": false, "error": "Unknown location: %s" % loc_id}
	var loaded_ok := true
	if str(scene_manager.location.get("id", "")) != loc_id:
		var load_res := scene_manager.load_location(loc)
		loaded_ok = bool(load_res.get("ok", false))
		if not loaded_ok:
			anchor_system = AnchorSystem.new(loc)
			return {"ok": false, "error": str(load_res.get("error", ""))}
		anchor_system = AnchorSystem.new(loc)
		scene_loaded.emit(loc_id)
	else:
		anchor_system = AnchorSystem.new(loc)
	var preset := str(studio_core.project_state.get("lighting_preset", ""))
	if preset not in BeatTimeline.LIGHTING_PRESETS:
		preset = BeatTimeline.LIGHTING_PRESETS[0]
	scene_manager.apply_lighting(preset)

	var cast: Array = studio_core.project_state.get("cast", []) if studio_core.project_state.get("cast", []) is Array else []
	var desired_ids: Array = []
	for entry in cast:
		if entry is Dictionary:
			desired_ids.append(str(entry.get("actor_id", "")))
	for existing_id in scene_manager.get_actor_ids():
		if str(existing_id) not in desired_ids:
			scene_manager.remove_actor(str(existing_id))
	for entry in cast:
		if not (entry is Dictionary):
			continue
		var actor_id := str(entry.get("actor_id", ""))
		var character_id := str(entry.get("character_id", ""))
		var spawn_anchor := str(entry.get("spawn_anchor", ""))
		var existing := scene_manager.get_actor_node(actor_id)
		if existing != null and str(existing.get_meta("character_id", "")) == character_id:
			scene_manager.move_actor_to_anchor(actor_id, spawn_anchor)
		else:
			var recipe := _load_character_recipe(character_id)
			scene_manager.spawn_actor(actor_id, recipe, spawn_anchor)
	return {"ok": loaded_ok, "location_id": loc_id, "actor_count": scene_manager.get_actor_ids().size()}


func _load_character_recipe(character_id: String) -> Dictionary:
	var candidates := [
		CHARACTER_STARTER_DIR + character_id + ".char.json",
		CHARACTER_USER_DIR + character_id + ".char.json",
	]
	for path in candidates:
		var recipe := _read_json(path)
		if not recipe.is_empty():
			return recipe
	if character_engine != null:
		for entry in character_engine.list_library():
			if str(entry.get("id", "")) == character_id:
				var found := _read_json(str(entry.get("path", "")))
				if not found.is_empty():
					return found
	return CharacterRecipeSchema.create_default_recipe(character_id, character_id)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


func _save_project() -> Dictionary:
	var res := studio_core.serializer.save_project_file(
		PROJECT_PATH,
		studio_core.project_state,
		PackedStringArray([PROJECT_ALLOWED_ROOT])
	)
	if not bool(res.get("ok", false)):
		push_warning("StageDirector failed to save project: %s" % str(res.get("error", "")))
	return res


func _occupancy_map() -> Dictionary:
	var out: Dictionary = {}
	var loc := _current_location_dict()
	if loc.is_empty():
		return out
	for anchor in loc.get("anchors", []):
		if not (anchor is Dictionary):
			continue
		var aid := str(anchor.get("id", ""))
		for actor_id in scene_manager.get_actor_ids():
			if scene_manager.get_actor_anchor(str(actor_id)) == aid:
				var label := str(actor_id)
				if out.has(aid) and not str(out[aid]).is_empty():
					out[aid] = "%s,%s" % [str(out[aid]), label]
				else:
					out[aid] = label
	return out


func _current_actor_nodes() -> Dictionary:
	var actors: Dictionary = {}
	for actor_id in scene_manager.get_actor_ids():
		var node := scene_manager.get_actor_node(str(actor_id))
		if node != null:
			actors[str(actor_id)] = node
	return actors

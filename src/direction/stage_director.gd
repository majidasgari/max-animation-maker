class_name StageDirector
extends RefCounted
## Core-First scene director: semantic setup, Beat timeline, camera and playback orchestration.

signal project_changed(project: Dictionary)
signal scene_loaded(location_id: String)
signal beat_started(beat_id: String)
signal playback_finished
signal render_progress(job_id: String, fraction: float, label: String)
signal render_finished(job_id: String, result: Dictionary)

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
var audio_tts: AudioTTSManager
var video_exporter: VideoExporter
var render_viewport: SubViewport = null

var _stage_root: Node3D = null
var _is_playing: bool = false
var _playback_generation: int = 0
var _render_jobs: Dictionary = {}
var _render_job_counter: int = 0
var _dialogue_player: AudioStreamPlayer = null
var _music_player: AudioStreamPlayer = null
var _dialogue_actor_id: String = ""
var _dialogue_viseme_track: Dictionary = {}
var _viseme_track_cache: Dictionary = {}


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



class AddDialogueCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_project: Dictionary = {}
	var before_state: Dictionary = {}
	var result_data: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "ui") -> void:
		command_name = "add_dialogue"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)
		metadata = {"beat_id": str(args.get("beat_id", args.get("id", "")))}

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_dialogue_candidate(args)
		if not bool(built.get("ok", false)):
			return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", [])}
		candidate_project = (built.get("project", {}) as Dictionary).duplicate(true)
		result_data = (built.get("data", {}) as Dictionary).duplicate(true)
		metadata["beat_id"] = str(result_data.get("beat_id", ""))
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "data": {}}
		if candidate_project.is_empty():
			var check := validate()
			if not bool(check.get("ok", false)):
				return {"ok": false, "error": str(check.get("error", "")), "valid_values": check.get("valid_values", []), "data": {}}
		before_state = director_ref.studio_core.project_state.duplicate(true)
		director_ref.studio_core.project_state = candidate_project.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": "", "data": result_data.duplicate(true)}

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		director_ref.studio_core.project_state = before_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


class ReorderOrDeleteBeatCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_project: Dictionary = {}
	var before_state: Dictionary = {}
	var result_data: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "ui") -> void:
		command_name = "reorder_or_delete_beat"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)
		metadata = {"beat_id": str(args.get("beat_id", "")), "operation": str(args.get("operation", ""))}

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_reorder_candidate(args)
		if not bool(built.get("ok", false)):
			return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", [])}
		candidate_project = (built.get("project", {}) as Dictionary).duplicate(true)
		result_data = (built.get("data", {}) as Dictionary).duplicate(true)
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "data": {}}
		if candidate_project.is_empty():
			var check := validate()
			if not bool(check.get("ok", false)):
				return {"ok": false, "error": str(check.get("error", "")), "valid_values": check.get("valid_values", []), "data": {}}
		before_state = director_ref.studio_core.project_state.duplicate(true)
		director_ref.studio_core.project_state = candidate_project.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": "", "data": result_data.duplicate(true)}

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		director_ref.studio_core.project_state = before_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


class SetActorAnchorCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_project: Dictionary = {}
	var before_state: Dictionary = {}
	var result_data: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "ui") -> void:
		command_name = "set_actor_anchor"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)
		metadata = {"actor_id": str(args.get("actor_id", "")), "anchor_id": str(args.get("anchor_id", ""))}

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_anchor_candidate(args)
		if not bool(built.get("ok", false)):
			return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", [])}
		candidate_project = (built.get("project", {}) as Dictionary).duplicate(true)
		result_data = (built.get("data", {}) as Dictionary).duplicate(true)
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "data": {}}
		if candidate_project.is_empty():
			var check := validate()
			if not bool(check.get("ok", false)):
				return {"ok": false, "error": str(check.get("error", "")), "valid_values": check.get("valid_values", []), "data": {}}
		before_state = director_ref.studio_core.project_state.duplicate(true)
		director_ref.studio_core.project_state = candidate_project.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": "", "data": result_data.duplicate(true)}

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		director_ref.studio_core.project_state = before_state.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


class SetMusicCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_project: Dictionary = {}
	var before_state: Dictionary = {}
	var result_data: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "ui") -> void:
		command_name = "set_music"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_music_candidate(args)
		if not bool(built.get("ok", false)):
			return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", [])}
		candidate_project = (built.get("project", {}) as Dictionary).duplicate(true)
		result_data = (built.get("data", {}) as Dictionary).duplicate(true)
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "data": {}}
		if candidate_project.is_empty():
			var check := validate()
			if not bool(check.get("ok", false)):
				return {"ok": false, "error": str(check.get("error", "")), "valid_values": check.get("valid_values", []), "data": {}}
		before_state = director_ref.studio_core.project_state.duplicate(true)
		director_ref.studio_core.project_state = candidate_project.duplicate(true)
		director_ref._apply_project_to_scene()
		director_ref._save_project()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": "", "data": result_data.duplicate(true)}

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
	audio_tts = AudioTTSManager.new()
	audio_tts.name = "AudioTTSManager"
	scene_manager.add_child(audio_tts)
	video_exporter = VideoExporter.new()
	video_exporter.name = "VideoExporter"
	scene_manager.add_child(video_exporter)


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



func add_dialogue(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(AddDialogueCommand.new(self, args, source))


func reorder_or_delete_beat(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(ReorderOrDeleteBeatCommand.new(self, args, source))


func set_actor_anchor(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(SetActorAnchorCommand.new(self, args, source))


func set_music(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(SetMusicCommand.new(self, args, source))


func set_render_viewport(viewport: SubViewport) -> void:
	render_viewport = viewport


func get_render_job(job_id: String) -> Dictionary:
	if not _render_jobs.has(job_id):
		return {
			"ok": false,
			"error": "Unknown render job id '%s'." % job_id,
			"valid_values": _render_jobs.keys(),
		}
	var job: Dictionary = _render_jobs[job_id]
	var out := {
		"ok": true,
		"job_id": job_id,
		"status": str(job.get("status", "rendering")),
		"progress": float(job.get("progress", 0.0)),
		"error": str(job.get("error", "")),
	}
	if not str(job.get("output_path", "")).is_empty():
		out["output_path"] = str(job.get("output_path", ""))
	if job.has("result") and job.get("result") is Dictionary:
		out["result"] = (job.get("result") as Dictionary).duplicate(true)
	return out


func render_video(args: Dictionary, source: String = "mcp") -> Dictionary:
	var job_id := str(args.get("job_id", "")).strip_edges()
	if not job_id.is_empty():
		return get_render_job(job_id)
	if video_exporter == null:
		return {"ok": false, "error": "VideoExporter is not initialized.", "valid_values": []}
	var size := VideoExporter.parse_resolution(args.get("resolution", "720p"))
	if size == Vector2i.ZERO:
		return {
			"ok": false,
			"error": "Invalid resolution '%s'. Valid: %s or [width, height]." % [str(args.get("resolution", "")), ", ".join(VideoExporter.RESOLUTIONS.keys())],
			"valid_values": VideoExporter.RESOLUTIONS.keys(),
		}
	var fps_value: Variant = args.get("fps", 30)
	var fps := int(fps_value) if (fps_value is int or fps_value is float) else -1
	if fps not in VideoExporter.FPS_OPTIONS:
		return {
			"ok": false,
			"error": "Invalid fps '%s'. Valid: %s" % [str(fps_value), ", ".join(VideoExporter.FPS_OPTIONS.map(func(v): return str(v)))],
			"valid_values": VideoExporter.FPS_OPTIONS.duplicate(),
		}
	var quality := str(args.get("quality", "standard")).strip_edges().to_lower()
	if quality not in VideoExporter.QUALITY_PRESETS:
		return {
			"ok": false,
			"error": "Invalid quality '%s'. Valid: %s" % [quality, ", ".join(VideoExporter.QUALITY_PRESETS)],
			"valid_values": VideoExporter.QUALITY_PRESETS.duplicate(),
		}
	var output_path := str(args.get("output_path", "")).strip_edges()
	if output_path.is_empty():
		var output_name := str(args.get("output_name", "")).strip_edges()
		if output_name.is_empty():
			output_name = "movie_%d" % Time.get_ticks_msec()
		if output_name.get_file() != output_name or output_name.contains("..") or output_name.begins_with("."):
			return {
				"ok": false,
				"error": "output_name must be a simple file name without path separators.",
				"valid_values": [],
			}
		if not output_name.to_lower().ends_with(".mp4"):
			output_name += ".mp4"
		output_path = VideoExporter.RENDERS_ROOT + output_name
	if not ProjectSerializer.new().is_safe_path(output_path, PackedStringArray([VideoExporter.RENDERS_ROOT])):
		return {
			"ok": false,
			"error": "Output path must stay under user://renders/: %s" % output_path,
			"valid_values": [VideoExporter.RENDERS_ROOT],
		}
	var beats: Variant = studio_core.project_state.get("beats", [])
	if not (beats is Array) or (beats as Array).is_empty():
		return {"ok": false, "error": "Project has no Beats to render.", "valid_values": []}
	if DisplayServer.get_name() == "headless":
		return {
			"ok": false,
			"error": "Video rendering requires a display; headless mode has no renderable stage viewport.",
			"valid_values": [],
		}
	if render_viewport == null or not is_instance_valid(render_viewport):
		return {
			"ok": false,
			"error": "No render viewport is available. Call set_render_viewport() from the Stage UI first.",
			"valid_values": [],
		}
	_render_job_counter += 1
	var new_job_id := "render_%d_%d" % [Time.get_ticks_msec(), _render_job_counter]
	_render_jobs[new_job_id] = {
		"status": "rendering",
		"progress": 0.0,
		"output_path": output_path,
		"error": "",
		"source": source,
	}
	var opts := {
		"resolution": size,
		"fps": fps,
		"quality": quality,
		"output_path": output_path,
		"source": source,
	}
	_run_render_job(new_job_id, opts)
	return {
		"ok": true,
		"error": "",
		"status": "rendering",
		"job_id": new_job_id,
		"progress": 0.0,
		"output_path": output_path,
	}


func play_from_beat(beat_id: String) -> Dictionary:
	var beats: Array = studio_core.project_state.get("beats", []) if studio_core.project_state.get("beats", []) is Array else []
	var beat_ids: Array = []
	var start_index := -1
	for i in range(beats.size()):
		if beats[i] is Dictionary:
			var id := str(beats[i].get("id", ""))
			beat_ids.append(id)
			if id == beat_id:
				start_index = i
	if start_index < 0:
		return {
			"ok": false,
			"error": "Unknown beat_id '%s'. Valid: %s" % [beat_id, ", ".join(beat_ids)],
			"valid_values": beat_ids,
		}
	if _is_playing:
		stop_playback()
	if scene_manager.get_tree() == null:
		playback_finished.emit()
		return {"ok": false, "error": "Stage is not attached to the scene tree."}
	_apply_project_to_scene()
	_is_playing = true
	_playback_generation += 1
	var generation := _playback_generation
	_play_all_async(generation, start_index)
	return {"ok": true, "error": "", "beat_id": beat_id, "index": start_index}


func build_voice_profile(actor_id: String, overrides: Dictionary = {}) -> Dictionary:
	var profile: Dictionary = {}
	var cast: Array = studio_core.project_state.get("cast", []) if studio_core.project_state.get("cast", []) is Array else []
	for entry in cast:
		if entry is Dictionary and str(entry.get("actor_id", "")) == actor_id:
			var recipe := _load_character_recipe(str(entry.get("character_id", "")))
			if recipe.get("voice_profile", null) is Dictionary:
				profile = (recipe.get("voice_profile") as Dictionary).duplicate(true)
			break
	for key in overrides.keys():
		var value: Variant = overrides.get(key)
		if value == null:
			continue
		if value is String and str(value).strip_edges().is_empty():
			continue
		profile[key] = value
	return profile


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
	_stop_dialogue_playback(true)
	_stop_music_playback()
	if was_playing:
		playback_finished.emit()


func is_playing() -> bool:
	return _is_playing


func _play_all_async(generation: int, start_index: int = 0) -> void:
	var beats: Array = studio_core.project_state.get("beats", []) if studio_core.project_state.get("beats", []) is Array else []
	_start_music_playback()
	for index in range(clampi(start_index, 0, maxi(beats.size() - 1, 0)), beats.size()):
		if generation != _playback_generation:
			_stop_dialogue_playback(true)
			_stop_music_playback()
			return
		var beat: Variant = beats[index]
		if not (beat is Dictionary):
			continue
		await _play_beat_async(beat, generation)
	if generation == _playback_generation:
		_stop_dialogue_playback(true)
		_stop_music_playback()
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
	_start_dialogue_playback(beat)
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
		_update_dialogue_lipsync(elapsed)
		if t >= 1.0:
			break
		await tree.process_frame
	_stop_dialogue_playback(true)


func _start_dialogue_playback(beat: Dictionary) -> void:
	_stop_dialogue_playback(true)
	var dialogue: Variant = beat.get("dialogue", null)
	if not (dialogue is Dictionary):
		return
	var dlg: Dictionary = dialogue
	var raw_path := str(dlg.get("audio_cache_path", "")).strip_edges()
	if raw_path.is_empty():
		return
	if not FileAccess.file_exists(raw_path):
		return
	var actor_id := str(dlg.get("actor_id", "")).strip_edges()
	if actor_id.is_empty() or scene_manager.get_actor_node(actor_id) == null:
		return
	var stream := _load_audio_stream(raw_path)
	if stream == null:
		return
	_dialogue_actor_id = actor_id
	if not _viseme_track_cache.has(raw_path):
		_viseme_track_cache[raw_path] = LipsyncDriver.generate_viseme_track(raw_path, 30)
	_dialogue_viseme_track = _viseme_track_cache.get(raw_path, {})
	_dialogue_player = AudioStreamPlayer.new()
	_dialogue_player.name = "DialoguePlayer"
	_dialogue_player.stream = stream
	_dialogue_player.volume_db = 0.0
	scene_manager.add_child(_dialogue_player)
	_dialogue_player.play()


func _stop_dialogue_playback(apply_neutral: bool) -> void:
	if _dialogue_player != null and is_instance_valid(_dialogue_player):
		_dialogue_player.stop()
		_dialogue_player.queue_free()
	_dialogue_player = null
	if apply_neutral and not _dialogue_actor_id.is_empty():
		var actor_node := scene_manager.get_actor_node(_dialogue_actor_id)
		if actor_node != null:
			LipsyncDriver.apply_viseme(actor_node, "X", 0.0)
	_dialogue_actor_id = ""
	_dialogue_viseme_track = {}


func _update_dialogue_lipsync(elapsed: float) -> void:
	if _dialogue_actor_id.is_empty():
		return
	var actor_node := scene_manager.get_actor_node(_dialogue_actor_id)
	if actor_node == null:
		return
	var frames: Array = _dialogue_viseme_track.get("frames", []) if _dialogue_viseme_track.get("frames", []) is Array else []
	if frames.is_empty():
		return
	var audio_time := elapsed
	if _dialogue_player != null and is_instance_valid(_dialogue_player):
		if _dialogue_player.playing:
			var reported := _dialogue_player.get_playback_position()
			audio_time = reported if reported > 0.0 else elapsed
		else:
			audio_time = 9999.0
	var track_fps := int(_dialogue_viseme_track.get("fps", 30))
	var frame_index := clampi(int(audio_time * float(track_fps)), 0, frames.size() - 1)
	if audio_time > float(_dialogue_viseme_track.get("duration_sec", 0.0)) + 0.05:
		LipsyncDriver.apply_viseme(actor_node, "X", 0.0)
		return
	var frame: Variant = frames[frame_index]
	if frame is Dictionary:
		LipsyncDriver.apply_viseme(actor_node, str(frame.get("viseme", "X")), float(frame.get("weight", 0.0)))


func _start_music_playback() -> void:
	_stop_music_playback()
	var music: Variant = studio_core.project_state.get("music", null)
	if not (music is Dictionary):
		return
	var asset := str((music as Dictionary).get("asset", "")).strip_edges()
	if asset.is_empty() or not FileAccess.file_exists(asset):
		return
	var stream := _load_audio_stream(asset)
	if stream == null:
		return
	_set_audio_loop(stream)
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.stream = stream
	var volume := clampf(float((music as Dictionary).get("volume", 0.35)), 0.0, 1.0)
	_music_player.volume_db = linear_to_db(maxf(volume, 0.0001)) if volume > 0.0 else -80.0
	scene_manager.add_child(_music_player)
	_music_player.play()


func _stop_music_playback() -> void:
	if _music_player != null and is_instance_valid(_music_player):
		_music_player.stop()
		_music_player.queue_free()
	_music_player = null


func _load_audio_stream(path: String) -> AudioStream:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var ext := path.get_extension().to_lower()
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var loaded = load(path)
		if loaded is AudioStream:
			return (loaded as AudioStream).duplicate() as AudioStream
	var stream: AudioStream = null
	match ext:
		"wav":
			stream = AudioStreamWAV.load_from_file(path)
		"ogg":
			stream = AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			stream = AudioStreamMP3.load_from_file(path)
	return stream


func _set_audio_loop(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = maxi(int(round(wav.get_length() * float(wav.mix_rate))), 1)
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true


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


func _build_dialogue_candidate(args: Dictionary) -> Dictionary:
	var location := _current_location_dict()
	if location.is_empty():
		return {
			"ok": false,
			"error": "No location selected. Call setup_scene first.",
			"valid_values": location_catalog.get_all_location_ids(),
		}
	var beat_id := str(args.get("beat_id", args.get("id", ""))).strip_edges()
	if beat_id.is_empty():
		return {"ok": false, "error": "Parameter 'beat_id' is required.", "valid_values": []}
	var candidate := studio_core.project_state.duplicate(true)
	var patch := args.duplicate(true)
	patch["beat_id"] = beat_id
	if patch.get("dialogue", null) is Dictionary:
		var nested: Dictionary = (patch["dialogue"] as Dictionary).duplicate(true)
		nested["beat_id"] = beat_id
		patch = nested
	var first := BeatTimeline.set_dialogue(candidate, patch, location)
	if not bool(first.get("ok", false)):
		return first
	var first_beat: Dictionary = (first.get("data", {}) as Dictionary).get("beat", {})
	var dialogue: Dictionary = first_beat.get("dialogue", {}) if first_beat.get("dialogue", null) is Dictionary else {}
	var actor_id := str(dialogue.get("actor_id", ""))
	var overrides: Dictionary = {"emotion": str(dialogue.get("emotion", "neutral"))}
	if dialogue.has("voice_id"):
		overrides["voice_id"] = dialogue.get("voice_id")
	if dialogue.has("speed"):
		overrides["speed"] = dialogue.get("speed")
	if dialogue.has("pitch"):
		overrides["pitch"] = dialogue.get("pitch")
	var profile := build_voice_profile(actor_id, overrides)
	var synth := audio_tts.synthesize(str(dialogue.get("text", "")), profile)
	if not bool(synth.get("ok", false)):
		return {
			"ok": false,
			"error": "Voice synthesis failed for actor '%s': %s" % [actor_id, str(synth.get("error", "unknown TTS error"))],
			"valid_values": synth.get("valid_values", []),
		}
	var second := BeatTimeline.set_dialogue(candidate, {
		"beat_id": beat_id,
		"audio_cache_path": str(synth.get("path", "")),
	}, location)
	if not bool(second.get("ok", false)):
		return second
	var beat: Dictionary = (second.get("data", {}) as Dictionary).get("beat", {})
	var audio_duration := float(synth.get("duration_sec", 0.0))
	var current_duration := float(beat.get("duration_sec", 0.0))
	var needed := audio_duration + 0.4
	if needed > current_duration:
		if needed > 120.0:
			return {
				"ok": false,
				"error": "Audio duration %.2fs would push this Beat past the 120s maximum." % audio_duration,
				"valid_values": [0.5, 120.0],
			}
		beat["duration_sec"] = needed
		var beats: Array = candidate.get("beats", [])
		for i in range(beats.size()):
			if beats[i] is Dictionary and str(beats[i].get("id", "")) == beat_id:
				beats[i]["duration_sec"] = needed
				beat = beats[i]
				break
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"project": candidate,
		"data": {
			"beat_id": beat_id,
			"beat": beat.duplicate(true),
			"audio": {
				"path": str(synth.get("path", "")),
				"duration_sec": audio_duration,
				"cached": bool(synth.get("cached", false)),
				"backend": str(synth.get("backend", "")),
			},
		},
	}


func _build_reorder_candidate(args: Dictionary) -> Dictionary:
	var beat_id := str(args.get("beat_id", "")).strip_edges()
	var operation := str(args.get("operation", "")).strip_edges()
	var new_index := -1
	if args.has("new_index") and args.get("new_index") != null:
		var raw_index: Variant = args.get("new_index")
		if raw_index is int:
			new_index = raw_index
		elif raw_index is float and is_equal_approx(raw_index, floor(raw_index)):
			new_index = int(raw_index)
		else:
			return {
				"ok": false,
				"error": "Parameter 'new_index' must be an integer.",
				"valid_values": ["delete", "move_up", "move_down", "move_to"],
			}
	var candidate := studio_core.project_state.duplicate(true)
	var res := BeatTimeline.reorder_or_delete(candidate, beat_id, operation, new_index)
	if not bool(res.get("ok", false)):
		return res
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"project": candidate,
		"data": res.get("data", {}),
	}


func _build_anchor_candidate(args: Dictionary) -> Dictionary:
	var location := _current_location_dict()
	if location.is_empty():
		return {
			"ok": false,
			"error": "No location selected. Call setup_scene first.",
			"valid_values": location_catalog.get_all_location_ids(),
		}
	var actor_id := str(args.get("actor_id", "")).strip_edges()
	var anchor_id := str(args.get("anchor_id", "")).strip_edges()
	var candidate := studio_core.project_state.duplicate(true)
	var res := BeatTimeline.set_actor_anchor(candidate, actor_id, anchor_id, location)
	if not bool(res.get("ok", false)):
		return res
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"project": candidate,
		"data": res.get("data", {}),
	}


func _build_music_candidate(args: Dictionary) -> Dictionary:
	var patch: Dictionary = {}
	if args.get("music", null) is Dictionary:
		patch = (args.get("music") as Dictionary).duplicate(true)
	else:
		for key in ["asset", "volume"]:
			if args.has(key):
				patch[key] = args.get(key)
	if patch.is_empty():
		return {
			"ok": false,
			"error": "Music patch must include asset and/or volume.",
			"valid_values": ["asset", "volume"],
		}
	var candidate := studio_core.project_state.duplicate(true)
	var res := BeatTimeline.set_music(candidate, patch)
	if not bool(res.get("ok", false)):
		return res
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"project": candidate,
		"data": res.get("data", {}),
	}


func _run_render_job(job_id: String, opts: Dictionary) -> void:
	var progress_cb := func(fraction: float, label: String) -> void:
		if not _render_jobs.has(job_id):
			return
		var job: Dictionary = _render_jobs[job_id]
		if str(job.get("status", "")) != "rendering":
			return
		job["progress"] = clampf(fraction, 0.0, 1.0)
		job["label"] = label
		render_progress.emit(job_id, clampf(fraction, 0.0, 1.0), label)
	var yield_cb := func():
		if scene_manager != null:
			var tree := scene_manager.get_tree()
			if tree != null:
				await tree.process_frame
	var merged := opts.duplicate(true)
	merged["progress_cb"] = progress_cb
	merged["yield_cb"] = yield_cb
	merged["viewport"] = render_viewport
	var result: Dictionary = await video_exporter.render_project_async(self, merged)
	if not _render_jobs.has(job_id):
		return
	var job: Dictionary = _render_jobs[job_id]
	if bool(result.get("ok", false)):
		job["status"] = "done"
		job["progress"] = 1.0
		job["output_path"] = str(result.get("output_path", job.get("output_path", "")))
		job["error"] = ""
	else:
		job["status"] = "error"
		job["error"] = str(result.get("error", "Render failed."))
	job["result"] = result.duplicate(true)
	render_finished.emit(job_id, result.duplicate(true))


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

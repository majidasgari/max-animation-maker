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
const LOCATION_USER_ROOT := "user://locations/"
const LOCATION_SOURCE := "procedural, max-animation-maker"
const LOCATION_LICENSE := "CC0-1.0"
const ANCHOR_EDIT_KINDS := ["sit", "lean_surface", "stand", "look_target"]
const PLACE_SOURCES := ["local", "auto"]
const CLOUD_DISABLED_ERROR := "Cloud module is disabled. Enable it in Settings to allow optional cloud asset generation."
const CLOUD_KINDS := ["prop", "character"]
const CLOUD_SOURCE_MODES := ["local", "cloud"]
const CLOUD_CONFIRM_HINT := "for confirmation resend with confirm_cost_usd"

var studio_core: StudioCore
var character_engine: CharacterEngine
var location_catalog: LocationCatalog
var scene_manager: SceneManager
var asset_catalog: AssetCatalog
var polyhaven_client: PolyHavenClient
var cloud_provider: CloudAssetProvider
var asset_cache: AssetCache
var motion_library: MotionLibrary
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

class BuildRoomLayoutCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var candidate_location: Dictionary = {}
	var candidate_layout: Dictionary = {}
	var candidate_slug: String = ""
	var candidate_path: String = ""
	var output: Dictionary = {}
	var previous_exists: bool = false
	var previous_text: String = ""

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "mcp") -> void:
		command_name = "build_room_layout"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_room_layout_candidate(args)
		if not bool(built.get("ok", false)):
			return {
				"ok": false,
				"error": str(built.get("error", "")),
				"valid_values": built.get("valid_values", []),
			}
		candidate_location = (built.get("location", {}) as Dictionary).duplicate(true)
		candidate_layout = (built.get("layout", {}) as Dictionary).duplicate(true)
		candidate_slug = str(built.get("slug", ""))
		candidate_path = str(built.get("path", ""))
		output = (built.get("output", {}) as Dictionary).duplicate(true)
		metadata = {"location_id": str(candidate_location.get("id", "")), "name": str(candidate_location.get("name", ""))}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": [], "data": {}}
		if candidate_location.is_empty():
			var built = validate()
			if not bool(built.get("ok", false)):
				return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", []), "data": {}}
		previous_exists = FileAccess.file_exists(candidate_path)
		previous_text = director_ref._read_text_file(candidate_path) if previous_exists else ""
		var write_result := director_ref._write_location_file(candidate_path, candidate_location)
		if not bool(write_result.get("ok", false)):
			return {"ok": false, "error": str(write_result.get("error", "")), "valid_values": [], "data": {}}
		director_ref.location_catalog.refresh()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		var result := output.duplicate(true)
		result["ok"] = true
		result["error"] = ""
		result["location_id"] = str(candidate_location.get("id", ""))
		result["name"] = str(candidate_location.get("name", ""))
		result["slug"] = candidate_slug
		result["scene_path"] = str(candidate_location.get("scene_path", ""))
		result["path"] = candidate_path
		return result

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		var restored := director_ref._restore_location_file(candidate_path, previous_exists, previous_text)
		director_ref.location_catalog.refresh()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		if not bool(restored.get("ok", false)):
			return restored
		return {"ok": true, "error": ""}


class PlacePropCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var target_location_id: String = ""
	var candidate_location: Dictionary = {}
	var candidate_path: String = ""
	var candidate_output: Dictionary = {}
	var previous_exists: bool = false
	var previous_text: String = ""

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "mcp") -> void:
		command_name = "search_and_place_prop"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var checked := director_ref._validate_place_prop_args(args)
		if not bool(checked.get("ok", false)):
			return {
				"ok": false,
				"error": str(checked.get("error", "")),
				"valid_values": checked.get("valid_values", []),
			}
		target_location_id = str(checked.get("location_id", ""))
		metadata = {"location_id": target_location_id}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": [], "data": {}}
		if candidate_location.is_empty():
			var checked = validate()
			if not bool(checked.get("ok", false)):
				return {"ok": false, "error": str(checked.get("error", "")), "valid_values": checked.get("valid_values", []), "data": {}}
			var built := director_ref._build_place_prop_candidate(args, target_location_id)
			if not bool(built.get("ok", false)):
				return {"ok": false, "error": str(built.get("error", "")), "valid_values": built.get("valid_values", []), "data": {}}
			candidate_location = (built.get("location", {}) as Dictionary).duplicate(true)
			candidate_path = str(built.get("path", ""))
			candidate_output = (built.get("output", {}) as Dictionary).duplicate(true)
		previous_exists = FileAccess.file_exists(candidate_path)
		previous_text = director_ref._read_text_file(candidate_path) if previous_exists else ""
		var write_result := director_ref._write_location_file(candidate_path, candidate_location)
		if not bool(write_result.get("ok", false)):
			return {"ok": false, "error": str(write_result.get("error", "")), "valid_values": [], "data": {}}
		director_ref.location_catalog.refresh()
		var apply_ok := true
		var apply_error := ""
		if str(director_ref.studio_core.project_state.get("location_id", "")) == target_location_id:
			var applied := director_ref._apply_project_to_scene()
			apply_ok = bool(applied.get("ok", false))
			apply_error = str(applied.get("error", ""))
		if not apply_ok:
			director_ref._restore_location_file(candidate_path, previous_exists, previous_text)
			director_ref.location_catalog.refresh()
			if str(director_ref.studio_core.project_state.get("location_id", "")) == target_location_id:
				director_ref._apply_project_to_scene()
			return {"ok": false, "error": "Could not refresh generated scene: %s" % apply_error, "valid_values": [], "data": {}}
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		var result := candidate_output.duplicate(true)
		result["ok"] = true
		result["error"] = ""
		result["location_id"] = target_location_id
		return result

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		var restored := director_ref._restore_location_file(candidate_path, previous_exists, previous_text)
		director_ref.location_catalog.refresh()
		if str(director_ref.studio_core.project_state.get("location_id", "")) == target_location_id:
			director_ref._apply_project_to_scene()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		if not bool(restored.get("ok", false)):
			return restored
		return {"ok": true, "error": ""}


class AddAnchorCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var target_location_id: String = ""
	var overlay_before: Array = []
	var overlay_after: Array = []
	var candidate_output: Dictionary = {}
	var anchor: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "mcp") -> void:
		command_name = "add_anchor"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_add_anchor_candidate(args)
		if not bool(built.get("ok", false)):
			return {
				"ok": false,
				"error": str(built.get("error", "")),
				"valid_values": built.get("valid_values", []),
			}
		target_location_id = str(built.get("location_id", ""))
		overlay_before = (built.get("overlay_before", []) as Array).duplicate(true)
		overlay_after = (built.get("overlay_after", []) as Array).duplicate(true)
		anchor = (built.get("anchor", {}) as Dictionary).duplicate(true)
		candidate_output = (built.get("output", {}) as Dictionary).duplicate(true)
		metadata = {"location_id": target_location_id, "anchor_id": str(anchor.get("id", "")), "kind": str(anchor.get("kind", ""))}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": [], "data": {}}
		if anchor.is_empty():
			var checked = validate()
			if not bool(checked.get("ok", false)):
				return {"ok": false, "error": str(checked.get("error", "")), "valid_values": checked.get("valid_values", []), "data": {}}
		var saved := director_ref.location_catalog.save_anchor_overlay(target_location_id, overlay_after)
		if not bool(saved.get("ok", false)):
			return {"ok": false, "error": str(saved.get("error", "")), "valid_values": [], "data": {}}
		director_ref.location_catalog.refresh()
		if str(director_ref.studio_core.project_state.get("location_id", "")) == target_location_id:
			director_ref._apply_project_to_scene()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		var result := candidate_output.duplicate(true)
		result["ok"] = true
		result["error"] = ""
		result["location_id"] = target_location_id
		return result

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		if overlay_before.is_empty():
			director_ref.location_catalog.delete_anchor_overlay(target_location_id)
		else:
			director_ref.location_catalog.save_anchor_overlay(target_location_id, overlay_before)
		director_ref.location_catalog.refresh()
		if str(director_ref.studio_core.project_state.get("location_id", "")) == target_location_id:
			director_ref._apply_project_to_scene()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


class RemoveAnchorCommand extends StudioCommand:
	var director_ref: StageDirector
	var args: Dictionary
	var target_location_id: String = ""
	var overlay_before: Array = []
	var overlay_after: Array = []
	var candidate_output: Dictionary = {}

	func _init(p_director: StageDirector, p_args: Dictionary, p_source: String = "mcp") -> void:
		command_name = "remove_anchor"
		source = p_source
		director_ref = p_director
		args = p_args.duplicate(true)

	func validate() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": []}
		var built := director_ref._build_remove_anchor_candidate(args)
		if not bool(built.get("ok", false)):
			return {
				"ok": false,
				"error": str(built.get("error", "")),
				"valid_values": built.get("valid_values", []),
			}
		target_location_id = str(built.get("location_id", ""))
		overlay_before = (built.get("overlay_before", []) as Array).duplicate(true)
		overlay_after = (built.get("overlay_after", []) as Array).duplicate(true)
		candidate_output = (built.get("output", {}) as Dictionary).duplicate(true)
		metadata = {"location_id": target_location_id, "anchor_id": str(args.get("anchor_id", ""))}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null.", "valid_values": [], "data": {}}
		if candidate_output.is_empty():
			var checked = validate()
			if not bool(checked.get("ok", false)):
				return {"ok": false, "error": str(checked.get("error", "")), "valid_values": checked.get("valid_values", []), "data": {}}
		if overlay_after.is_empty():
			director_ref.location_catalog.delete_anchor_overlay(target_location_id)
		else:
			var saved := director_ref.location_catalog.save_anchor_overlay(target_location_id, overlay_after)
			if not bool(saved.get("ok", false)):
				return {"ok": false, "error": str(saved.get("error", "")), "valid_values": [], "data": {}}
		director_ref.location_catalog.refresh()
		if str(director_ref.studio_core.project_state.get("location_id", "")) == target_location_id:
			director_ref._apply_project_to_scene()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		var result := candidate_output.duplicate(true)
		result["ok"] = true
		result["error"] = ""
		result["location_id"] = target_location_id
		return result

	func undo() -> Dictionary:
		if director_ref == null:
			return {"ok": false, "error": "StageDirector is null."}
		if overlay_before.is_empty():
			director_ref.location_catalog.delete_anchor_overlay(target_location_id)
		else:
			director_ref.location_catalog.save_anchor_overlay(target_location_id, overlay_before)
		director_ref.location_catalog.refresh()
		if str(director_ref.studio_core.project_state.get("location_id", "")) == target_location_id:
			director_ref._apply_project_to_scene()
		director_ref.project_changed.emit(director_ref.studio_core.project_state.duplicate(true))
		return {"ok": true, "error": ""}


func _init(p_core: StudioCore = null, p_engine: CharacterEngine = null, p_catalog: LocationCatalog = null) -> void:
	studio_core = p_core if p_core != null else StudioCore.new()
	character_engine = p_engine if p_engine != null else CharacterEngine.new(studio_core)
	location_catalog = p_catalog if p_catalog != null else LocationCatalog.new()
	asset_catalog = AssetCatalog.new()
	polyhaven_client = PolyHavenClient.new()
	cloud_provider = CloudHttpProvider.new()
	asset_cache = AssetCache.new()
	motion_library = MotionLibrary.new(asset_cache)
	scene_manager = SceneManager.new()
	scene_manager.asset_catalog = asset_catalog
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


func build_room_layout(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(BuildRoomLayoutCommand.new(self, args, source))


func search_and_place_prop(args: Dictionary, source: String = "mcp") -> Dictionary:
	var source_value := str(args.get("source", "auto")).strip_edges().to_lower()
	if source_value == "cloud" or args.has("confirm_cost_usd"):
		return create_cloud_asset(args, source)
	return studio_core.command_bus.dispatch(PlacePropCommand.new(self, args, source))


func set_cloud_provider(provider: CloudAssetProvider) -> void:
	cloud_provider = provider if provider != null else CloudHttpProvider.new()


func get_cloud_provider() -> CloudAssetProvider:
	return cloud_provider


func is_cloud_enabled() -> bool:
	return cloud_provider != null and cloud_provider.is_enabled()


func create_cloud_asset(args: Dictionary, source: String = "mcp") -> Dictionary:
	if not is_cloud_enabled():
		return {
			"ok": false,
			"error": CLOUD_DISABLED_ERROR,
			"disabled": true,
			"valid_values": [],
		}
	var query := str(args.get("query", "")).strip_edges()
	if query.is_empty():
		return {"ok": false, "error": "Parameter 'query' is required.", "valid_values": []}
	var kind := str(args.get("kind", "prop")).strip_edges().to_lower()
	if kind.is_empty():
		kind = "prop"
	if kind not in CLOUD_KINDS:
		return {
			"ok": false,
			"error": "Unsupported cloud asset kind '%s'." % kind,
			"valid_values": CLOUD_KINDS.duplicate(),
		}
	var source_mode := str(args.get("source_mode", "")).strip_edges().to_lower()
	if not source_mode.is_empty() and source_mode not in CLOUD_SOURCE_MODES:
		return {
			"ok": false,
			"error": "Unsupported source_mode '%s'." % source_mode,
			"valid_values": CLOUD_SOURCE_MODES.duplicate(),
		}
	if args.has("place") and not (args.get("place") is Dictionary):
		return {"ok": false, "error": "Parameter 'place' must be an object.", "valid_values": []}
	var style := str(args.get("style", "")).strip_edges()
	var auto_rig := bool(args.get("auto_rig", false))

	if source_mode != "cloud":
		var filters: Dictionary = {}
		if not style.is_empty():
			filters["style"] = style
		if args.has("max_size") and args.get("max_size") != null:
			var max_size := float(args.get("max_size", 0.0))
			if max_size > 0.0:
				filters["max_size"] = max_size
		var local := asset_catalog.search(query, filters)
		if not bool(local.get("ok", false)):
			return {
				"ok": false,
				"error": "Asset catalog search failed: %s" % str(local.get("error", "unknown catalog error")),
				"valid_values": [],
			}
		var local_items: Array = local.get("items", []) if local.get("items", []) is Array else []
		for item_variant in local_items:
			if not (item_variant is Dictionary):
				continue
			var item: Dictionary = item_variant
			if _is_cloud_catalog_item(item):
				# Cloud-created assets are handled by the permanent cache path below
				# so repeated calls report via:"cache" instead of local_catalog.
				continue
			return _place_cloud_choice(str(item.get("id", "")), "local_catalog", item, args, source, kind)

	var cache_options := {"style": style, "auto_rig": auto_rig}
	var cached := asset_cache.find_by_query(kind, query, cache_options)
	if not cached.is_empty() and not FileAccess.file_exists(str(cached.get("path", ""))):
		cached = {}
	if not cached.is_empty():
		var entry_id := str(cached.get("id", ""))
		var used := asset_cache.mark_used(entry_id)
		if not used.is_empty():
			cached = used
		var cached_item := _catalog_item_from_cache_entry(cached)
		if cached_item.is_empty():
			return {"ok": false, "error": "Could not prepare cached asset metadata for '%s'." % entry_id, "valid_values": []}
		var cached_upsert := asset_catalog.upsert(cached_item)
		if not bool(cached_upsert.get("ok", false)):
			return {
				"ok": false,
				"error": "Could not refresh cached asset '%s' in the catalog: %s" % [entry_id, str(cached_upsert.get("error", ""))],
				"valid_values": [],
			}
		var cached_choice := _place_cloud_choice(entry_id, "cache", cached_item, args, source, kind)
		if bool(cached_choice.get("ok", false)):
			cached_choice["entry_id"] = entry_id
			cached_choice["cost_usd"] = 0.0
			if cached.has("metadata") and cached.get("metadata") is Dictionary:
				cached_choice["metadata"] = (cached.get("metadata") as Dictionary).duplicate(true)
				var cached_metadata: Dictionary = cached_choice["metadata"]
				if cached_metadata.has("has_blendshapes"):
					cached_choice["has_blendshapes"] = bool(cached_metadata.get("has_blendshapes"))
			if not bool(cached_choice.get("warnings", []).is_empty()):
				cached_choice["message"] = " ".join(_string_array(cached_choice.get("warnings", [])))
			return cached_choice
		return cached_choice

	if source_mode == "local":
		return {
			"ok": false,
			"error": "No local catalog or cached asset matched query '%s'." % query,
			"valid_values": asset_catalog.get_all_metadata().keys(),
		}
	if cloud_provider == null:
		return {"ok": false, "error": CLOUD_DISABLED_ERROR, "disabled": true, "valid_values": []}

	var estimate_options := {"kind": kind, "style": style, "auto_rig": auto_rig}
	var estimate := cloud_provider.estimate_prop_cost(query, estimate_options)
	if not bool(estimate.get("ok", false)):
		return {
			"ok": false,
			"error": str(estimate.get("error", "Cloud prop cost estimate failed.")),
			"valid_values": [],
		}
	var estimated_cost := float(estimate.get("estimated_usd", 0.0))
	var currency := str(estimate.get("currency", "USD"))
	var confirmation := _validate_cloud_confirmation(args, estimated_cost, currency)
	if not bool(confirmation.get("ok", false)):
		return confirmation
	# Validate the destination only after explicit confirmation: the estimate
	# flow must work without a selected layout, but no paid call is made unless
	# the confirmed asset can actually be placed.
	var target := _resolve_layout_target_location(args)
	if not bool(target.get("ok", false)):
		return target

	var generated := cloud_provider.generate_prop(query, estimate_options)
	if not bool(generated.get("ok", false)):
		return {
			"ok": false,
			"error": str(generated.get("error", "Cloud prop generation failed.")),
			"valid_values": [],
		}
	var glb_path := str(generated.get("glb_path", "")).strip_edges()
	var format_value := str(generated.get("format", "glb")).strip_edges().to_lower()
	if format_value.is_empty():
		format_value = "glb"
	if format_value != "glb":
		return {"ok": false, "error": "Cloud prop provider returned unsupported format '%s'." % format_value, "valid_values": ["glb"]}
	if glb_path.is_empty() or not FileAccess.file_exists(glb_path):
		return {"ok": false, "error": "Cloud prop provider returned a missing GLB file.", "valid_values": []}
	var entry_id := asset_cache.fingerprint(kind, query, cache_options)
	var destination := asset_cache.asset_file_path(entry_id)
	var copied := _copy_to_library(glb_path, destination)
	if not bool(copied.get("ok", false)):
		return {"ok": false, "error": str(copied.get("error", "Could not store the generated GLB.")), "valid_values": []}

	var metadata: Dictionary = {}
	if generated.get("metadata", null) is Dictionary:
		metadata = (generated.get("metadata") as Dictionary).duplicate(true)
	var warnings := _string_array(metadata.get("warnings", []))
	if metadata.has("has_blendshapes") and not bool(metadata.get("has_blendshapes")):
		if not _warnings_contain(warnings, "blendshapes"):
			warnings.append("Model has a skeleton but no facial BlendShapes.")
	var has_blendshapes_value: Variant = metadata.get("has_blendshapes", null)
	var license := str(metadata.get("license", "")).strip_edges()
	if license.is_empty():
		license = "UNSPECIFIED"
	var entry_source := str(metadata.get("source", "cloud")).strip_edges()
	if entry_source.is_empty():
		entry_source = "cloud"
	var bounding_box := _cloud_bounding_box(metadata, destination)
	var cost_value := maxf(float(generated.get("cost_usd", estimated_cost)), 0.0)
	var entry: Dictionary = {
		"id": entry_id,
		"kind": kind,
		"name": str(metadata.get("name", query)),
		"query": query,
		"provider": cloud_provider.get_id(),
		"style": style,
		"license": license,
		"source": entry_source,
		"path": destination,
		"format": "glb",
		"bounding_box": bounding_box,
		"metadata": metadata.duplicate(true),
		"cost_usd": cost_value,
		"created_at": Time.get_datetime_string_from_system(),
		"usage_count": 1,
		"last_used_at": Time.get_datetime_string_from_system(),
		"auto_rig": auto_rig,
	}
	var stored := asset_cache.store_entry(entry)
	if str(stored.get("id", "")).is_empty():
		return {
			"ok": false,
			"error": "Could not store the generated asset in user://library/: %s" % str(stored.get("error", "")),
			"valid_values": [],
		}
	var entry_anchors: Array = []
	if metadata.get("anchors", null) is Array:
		entry_anchors = (metadata.get("anchors") as Array).duplicate(true)
	var catalog_item: Dictionary = {
		"id": entry_id,
		"name": str(entry.get("name", query)),
		"category": kind,
		"style": style,
		"tags": [kind, "cloud", cloud_provider.get_id()],
		"bounding_box": bounding_box,
		"path": destination,
		"license": license,
		"source": entry_source,
		"anchors": entry_anchors,
	}
	var upserted := asset_catalog.upsert(catalog_item)
	if not bool(upserted.get("ok", false)):
		return {
			"ok": false,
			"error": "Generated asset was cached as '%s' but could not be added to the catalog: %s" % [entry_id, str(upserted.get("error", ""))],
			"valid_values": [],
			"entry_id": entry_id,
		}
	var placed_result := _place_cloud_choice(entry_id, "cloud_created", catalog_item, args, source, kind)
	if not bool(placed_result.get("ok", false)):
		placed_result["entry_id"] = entry_id
		placed_result["cost_usd"] = cost_value
		return placed_result
	var result := placed_result.duplicate(true)
	result["via"] = "cloud_created"
	result["cost_usd"] = cost_value
	result["entry_id"] = entry_id
	result["license"] = license
	result["source"] = entry_source
	result["metadata"] = metadata.duplicate(true)
	if has_blendshapes_value != null:
		result["has_blendshapes"] = bool(has_blendshapes_value)
	var placement_warnings := _string_array(result.get("warnings", []))
	for warning in warnings:
		if warning not in placement_warnings:
			placement_warnings.append(warning)
	result["warnings"] = placement_warnings
	if not placement_warnings.is_empty():
		result["message"] = " ".join(placement_warnings)
	return result


func generate_cloud_motion(args: Dictionary, source: String = "mcp") -> Dictionary:
	if not is_cloud_enabled():
		return {
			"ok": false,
			"error": CLOUD_DISABLED_ERROR,
			"disabled": true,
			"valid_values": [],
		}
	var prompt := str(args.get("prompt", "")).strip_edges()
	if prompt.is_empty():
		return {"ok": false, "error": "Parameter 'prompt' is required.", "valid_values": []}
	var duration_sec := 0.0
	if args.has("duration_sec") and args.get("duration_sec") != null:
		var raw_duration: Variant = args.get("duration_sec")
		if not (raw_duration is int or raw_duration is float):
			return {"ok": false, "error": "Parameter 'duration_sec' must be a number.", "valid_values": []}
		duration_sec = float(raw_duration)
		if duration_sec <= 0.0:
			return {"ok": false, "error": "Parameter 'duration_sec' must be positive.", "valid_values": []}
	var display_name := str(args.get("name", prompt)).strip_edges()
	if display_name.is_empty():
		display_name = prompt
	var cache_options := {"style": "", "auto_rig": false}
	var cached := asset_cache.find_by_query("motion", prompt, cache_options)
	if not cached.is_empty() and not FileAccess.file_exists(str(cached.get("path", ""))):
		cached = {}
	if not cached.is_empty():
		var cached_id := str(cached.get("id", ""))
		var used_cached := asset_cache.mark_used(cached_id)
		if not used_cached.is_empty():
			cached = used_cached
		var cached_mapping := motion_library.map_to_humanoid(cached)
		if not bool(cached_mapping.get("ok", false)):
			return {
				"ok": false,
				"error": str(cached_mapping.get("error", "Could not map the cached motion to the humanoid skeleton.")),
				"via": "cache",
				"motion_id": cached_id,
				"valid_values": cached_mapping.get("available_bones", []),
			}
		return _cloud_motion_result("cache", cached, cached_mapping, 0.0)
	if cloud_provider == null:
		return {"ok": false, "error": CLOUD_DISABLED_ERROR, "disabled": true, "valid_values": []}
	var estimate_options: Dictionary = {"duration_sec": duration_sec, "name": display_name}
	var estimate := cloud_provider.estimate_motion_cost(prompt, estimate_options)
	if not bool(estimate.get("ok", false)):
		return {
			"ok": false,
			"error": str(estimate.get("error", "Cloud motion cost estimate failed.")),
			"valid_values": [],
		}
	var estimated_cost := float(estimate.get("estimated_usd", 0.0))
	var currency := str(estimate.get("currency", "USD"))
	var confirmation := _validate_cloud_confirmation(args, estimated_cost, currency)
	if not bool(confirmation.get("ok", false)):
		return confirmation
	var generated := cloud_provider.generate_motion(prompt, estimate_options)
	if not bool(generated.get("ok", false)):
		return {
			"ok": false,
			"error": str(generated.get("error", "Cloud motion generation failed.")),
			"valid_values": [],
		}
	var motion_path := str(generated.get("motion_path", "")).strip_edges()
	var format_value := str(generated.get("format", "glb")).strip_edges().to_lower()
	if format_value.is_empty():
		var path_extension := motion_path.get_extension().to_lower()
		format_value = path_extension if path_extension in ["bvh", "glb"] else "glb"
	if format_value not in ["bvh", "glb"]:
		return {"ok": false, "error": "Cloud motion provider returned unsupported format '%s'." % format_value, "valid_values": ["bvh", "glb"]}
	if motion_path.is_empty() or not FileAccess.file_exists(motion_path):
		return {"ok": false, "error": "Cloud motion provider returned a missing motion file.", "valid_values": []}
	var entry_id := asset_cache.fingerprint("motion", prompt, cache_options)
	var destination := asset_cache.motion_file_path(entry_id, format_value)
	var copied := _copy_to_library(motion_path, destination)
	if not bool(copied.get("ok", false)):
		return {"ok": false, "error": str(copied.get("error", "Could not store the generated motion.")), "valid_values": []}
	var metadata: Dictionary = {}
	if generated.get("metadata", null) is Dictionary:
		metadata = (generated.get("metadata") as Dictionary).duplicate(true)
	var warnings := _string_array(metadata.get("warnings", []))
	var license := str(metadata.get("license", "")).strip_edges()
	if license.is_empty():
		license = "UNSPECIFIED"
	var entry_source := str(metadata.get("source", "cloud")).strip_edges()
	if entry_source.is_empty():
		entry_source = "cloud"
	var cost_value := maxf(float(generated.get("cost_usd", estimated_cost)), 0.0)
	var entry: Dictionary = {
		"id": entry_id,
		"kind": "motion",
		"name": display_name,
		"query": prompt,
		"provider": cloud_provider.get_id(),
		"style": "",
		"license": license,
		"source": entry_source,
		"path": destination,
		"format": format_value,
		"bounding_box": [0.0, 0.0, 0.0],
		"metadata": metadata.duplicate(true),
		"cost_usd": cost_value,
		"created_at": Time.get_datetime_string_from_system(),
		"usage_count": 1,
		"last_used_at": Time.get_datetime_string_from_system(),
		"duration_sec": duration_sec,
	}
	var stored := asset_cache.store_entry(entry)
	if str(stored.get("id", "")).is_empty():
		return {
			"ok": false,
			"error": "Could not store the generated motion in the motion library: %s" % str(stored.get("error", "")),
			"valid_values": [],
		}
	var mapping := motion_library.map_to_humanoid(stored)
	if not bool(mapping.get("ok", false)):
		return {
			"ok": false,
			"error": str(mapping.get("error", "Could not map the generated motion to the humanoid skeleton.")),
			"via": "cloud_created",
			"motion_id": entry_id,
			"format": format_value,
			"cost_usd": cost_value,
			"license": license,
			"source": entry_source,
			"warnings": warnings,
			"valid_values": mapping.get("available_bones", []),
		}
	var result := _cloud_motion_result("cloud_created", stored, mapping, cost_value)
	var combined_warnings := _string_array(result.get("warnings", []))
	for warning in warnings:
		if warning not in combined_warnings:
			combined_warnings.append(warning)
	result["warnings"] = combined_warnings
	if not combined_warnings.is_empty():
		result["message"] = " ".join(combined_warnings)
	return result


func add_anchor(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(AddAnchorCommand.new(self, args, source))


func remove_anchor(args: Dictionary, source: String = "mcp") -> Dictionary:
	return studio_core.command_bus.dispatch(RemoveAnchorCommand.new(self, args, source))


func set_render_viewport(viewport: SubViewport) -> void:
	render_viewport = viewport


func capture_viewport_snapshot(include_annotations: bool = false) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {"ok": false, "error": VisualCritic.SNAPSHOT_DISPLAY_ERROR}
	if render_viewport == null or not is_instance_valid(render_viewport):
		return {
			"ok": false,
			"error": "No render viewport is available. Call set_render_viewport() from the Stage UI first.",
		}
	var snapshot := VisualCritic.capture_snapshot(render_viewport)
	if not bool(snapshot.get("ok", false)):
		return snapshot
	snapshot["mime"] = "image/jpeg"
	if include_annotations:
		var beats: Array = studio_core.project_state.get("beats", []) if studio_core.project_state.get("beats", []) is Array else []
		snapshot["annotations"] = {
			"location_id": str(studio_core.project_state.get("location_id", "")),
			"beat_count": beats.size(),
			"scene_summary": get_scene_summary_text(),
		}
	return snapshot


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
		if not ProjectSerializer.is_safe_process_argument(output_name):
			return {
				"ok": false,
				"error": "output_name contains characters that are unsafe for the render process.",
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
	if not ProjectSerializer.is_safe_process_argument(output_path):
		return {
			"ok": false,
			"error": "Output path contains characters that are unsafe for the render process.",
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


func _build_room_layout_candidate(args: Dictionary) -> Dictionary:
	var display_name := str(args.get("name", "")).strip_edges()
	if display_name.is_empty():
		return {"ok": false, "error": "Parameter 'name' is required.", "valid_values": ["name"]}
	var layout: Dictionary = {
		"room_size": args.get("room_size", LayoutDSL.DEFAULT_ROOM_SIZE.duplicate()),
		"style": args.get("style", LayoutDSL.DEFAULT_STYLE),
		"wall_color": args.get("wall_color", LayoutDSL.DEFAULT_WALL_COLOR),
		"floor_color": args.get("floor_color", LayoutDSL.DEFAULT_FLOOR_COLOR),
		"ceiling_color": args.get("ceiling_color", LayoutDSL.DEFAULT_CEILING_COLOR),
		"doors": args.get("doors", [{"wall": "north", "offset": 0.5, "width": LayoutDSL.DEFAULT_DOOR_WIDTH}]) if args.has("doors") else [{"wall": "north", "offset": 0.5, "width": LayoutDSL.DEFAULT_DOOR_WIDTH}],
		"windows": args.get("windows", []) if args.has("windows") else [],
		"props": args.get("props", []) if args.has("props") else [],
	}
	layout = LayoutDSL.normalize_layout(layout)
	var validation := LayoutDSL.validate_layout(layout)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(validation.get("error", "")),
			"valid_values": validation.get("valid_values", []),
		}
	var metadata := asset_catalog.get_all_metadata()
	if metadata.is_empty() and not (layout.get("props", []) as Array).is_empty():
		return {
			"ok": false,
			"error": "Asset catalog is unavailable. Ensure Python 3 and tools/catalog/catalog_cli.py are available. %s" % asset_catalog.last_error,
			"valid_values": [],
		}
	var solved := ConstraintSolver.solve(layout, metadata)
	if not bool(solved.get("ok", false)):
		return {
			"ok": false,
			"error": str(solved.get("error", "")),
			"valid_values": solved.get("valid_values", []),
		}
	var placement_validation := LayoutDSL.validate_layout_placement(layout, solved)
	if not bool(placement_validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(placement_validation.get("error", "")),
			"valid_values": placement_validation.get("valid_values", []),
		}
	var slug := _unique_location_slug(display_name)
	var location_id := "loc_" + slug
	var presets: Variant = args.get("lighting_presets", ["morning", "sunset", "night"])
	if not (presets is Array):
		return {
			"ok": false,
			"error": "Parameter 'lighting_presets' must be an array.",
			"valid_values": BeatTimeline.LIGHTING_PRESETS.duplicate(),
		}
	var location: Dictionary = {
		"schema_version": LocationCatalog.SCHEMA_VERSION,
		"id": location_id,
		"name": display_name,
		"scene_path": "generated://" + slug,
		"style": str(layout.get("style", LayoutDSL.DEFAULT_STYLE)),
		"license": LOCATION_LICENSE,
		"source": LOCATION_SOURCE,
		"lighting_presets": (presets as Array).duplicate(),
		"anchors": (solved.get("anchors", []) as Array).duplicate(true),
		"layout": layout.duplicate(true),
	}
	var location_validation := location_catalog.validate_location(location)
	if not bool(location_validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(location_validation.get("error", "")),
			"valid_values": location_validation.get("valid_values", []),
		}
	var path := _location_user_path(slug)
	var compact_anchors: Array = []
	for anchor in location.get("anchors", []):
		if anchor is Dictionary:
			compact_anchors.append({
				"id": str(anchor.get("id", "")),
				"kind": str(anchor.get("kind", "")),
				"label": str(anchor.get("label", "")),
			})
	var placements: Array = solved.get("placements", []) if solved.get("placements", []) is Array else []
	return {
		"ok": true,
		"location": location,
		"layout": layout,
		"slug": slug,
		"path": path,
		"output": {
			"location_id": location_id,
			"name": display_name,
			"anchors_count": (solved.get("anchors", []) as Array).size(),
			"anchors": compact_anchors,
			"props_count": placements.size(),
			"placements": placements,
			"warnings": (solved.get("warnings", []) as Array).duplicate(),
		},
	}


func _unique_location_slug(display_name: String) -> String:
	var base := LayoutDSL.slugify(display_name)
	if base.is_empty():
		base = "room"
	var candidate := base
	var suffix := 2
	while location_catalog.has_location("loc_" + candidate) or FileAccess.file_exists(_location_user_path(candidate)):
		candidate = "%s_%d" % [base, suffix]
		suffix += 1
	return candidate


func _location_user_path(slug: String) -> String:
	return LOCATION_USER_ROOT + slug + "/" + slug + ".location.json"


func _write_location_file(path: String, location: Dictionary) -> Dictionary:
	var serializer := ProjectSerializer.new()
	if not serializer.is_safe_path(path, PackedStringArray([LOCATION_USER_ROOT])) or not path.ends_with(".location.json"):
		return {"ok": false, "error": "Location path must stay under user://locations/: %s" % path}
	var directory := path.get_base_dir()
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write location file: %s" % path}
	file.store_string(JSON.stringify(location, "\t"))
	file.close()
	return {"ok": true, "error": "", "path": path}


func _restore_location_file(path: String, existed: bool, text: String) -> Dictionary:
	var serializer := ProjectSerializer.new()
	if not serializer.is_safe_path(path, PackedStringArray([LOCATION_USER_ROOT])) or not path.ends_with(".location.json"):
		return {"ok": false, "error": "Location path must stay under user://locations/: %s" % path}
	if existed:
		var directory := path.get_base_dir()
		if not directory.is_empty():
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return {"ok": false, "error": "Could not restore location file: %s" % path}
		file.store_string(text)
		file.close()
		return {"ok": true, "error": ""}
	if FileAccess.file_exists(path):
		var remove_err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if remove_err != OK:
			return {"ok": false, "error": "Could not remove generated location file: %s" % path}
	var directory := path.get_base_dir()
	if not directory.is_empty() and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
		var dir := DirAccess.open(directory)
		if dir != null:
			var children := dir.get_files()
			if children.is_empty():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	return {"ok": true, "error": ""}


func _read_text_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


func _required_layout_location_ids() -> Array:
	var out: Array = []
	for location_id in location_catalog.get_all_location_ids():
		var location := location_catalog.get_location(str(location_id))
		if location.get("layout", null) is Dictionary:
			out.append(str(location_id))
	return out


func _validate_place_prop_args(args: Dictionary) -> Dictionary:
	var query := str(args.get("query", "")).strip_edges()
	if query.is_empty():
		return {"ok": false, "error": "Parameter 'query' is required.", "valid_values": []}
	var source := str(args.get("source", "auto")).strip_edges().to_lower()
	if source not in PLACE_SOURCES:
		return {"ok": false, "error": "Unsupported prop source '%s'." % source, "valid_values": PLACE_SOURCES.duplicate()}
	if args.has("place") and not (args.get("place") is Dictionary):
		return {"ok": false, "error": "Parameter 'place' must be an object.", "valid_values": []}
	return _resolve_layout_target_location(args)


func _resolve_layout_target_location(args: Dictionary) -> Dictionary:
	var target_id := str(args.get("location_id", "")).strip_edges()
	if target_id.is_empty():
		target_id = str(studio_core.project_state.get("location_id", "")).strip_edges()
	if target_id.is_empty():
		return {
			"ok": false,
			"error": "No target location. Call setup_scene or pass location_id of a Layout DSL location.",
			"valid_values": _required_layout_location_ids(),
		}
	if not location_catalog.has_location(target_id):
		return {
			"ok": false,
			"error": "Unknown location_id '%s'." % target_id,
			"valid_values": location_catalog.get_all_location_ids(),
		}
	var location := location_catalog.get_location(target_id)
	if not (location.get("layout", null) is Dictionary):
		return {
			"ok": false,
			"error": "Location '%s' has no Layout DSL layout. Call build_room_layout first or pass location_id of a generated location." % target_id,
			"valid_values": _required_layout_location_ids(),
		}
	if not str(location.get("scene_path", "")).begins_with("generated://"):
		return {
			"ok": false,
			"error": "Location '%s' is not a generated Layout DSL location." % target_id,
			"valid_values": _required_layout_location_ids(),
		}
	return {"ok": true, "location_id": target_id}


func _build_place_prop_candidate(args: Dictionary, target_location_id: String) -> Dictionary:
	var location := location_catalog.get_location(target_location_id)
	if location.is_empty():
		return {"ok": false, "error": "Unknown location_id '%s'." % target_location_id, "valid_values": location_catalog.get_all_location_ids()}
	var layout: Dictionary = (location.get("layout", {}) as Dictionary).duplicate(true)
	var resolved := _resolve_place_asset(args)
	if not bool(resolved.get("ok", false)):
		return resolved
	var asset_id := str(resolved.get("asset_id", ""))
	var item: Dictionary = resolved.get("item", {}) if resolved.get("item", null) is Dictionary else {}
	var prop_id := _unique_prop_id(layout, asset_id)
	var prop: Dictionary = {"asset": asset_id, "id": prop_id}
	var place: Dictionary = args.get("place", {}) if args.get("place", null) is Dictionary else {}
	for key in ["against_wall", "near", "facing", "offset", "position", "rotation_deg"]:
		if place.has(key):
			prop[key] = place[key]
	if not (layout.get("props", null) is Array):
		layout["props"] = []
	(layout.get("props", []) as Array).append(prop)
	layout = LayoutDSL.normalize_layout(layout)
	var layout_validation := LayoutDSL.validate_layout(layout)
	if not bool(layout_validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(layout_validation.get("error", "")),
			"valid_values": layout_validation.get("valid_values", []),
		}
	var metadata := asset_catalog.get_all_metadata()
	if not metadata.has(asset_id):
		return {"ok": false, "error": "Asset '%s' is missing from the catalog." % asset_id, "valid_values": metadata.keys()}
	var solved := ConstraintSolver.solve(layout, metadata)
	if not bool(solved.get("ok", false)):
		return {
			"ok": false,
			"error": str(solved.get("error", "")),
			"valid_values": solved.get("valid_values", []),
		}
	var placement_validation := LayoutDSL.validate_layout_placement(layout, solved)
	if not bool(placement_validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(placement_validation.get("error", "")),
			"valid_values": placement_validation.get("valid_values", []),
		}
	var placed_found := false
	for placement_variant in solved.get("placements", []):
		if placement_variant is Dictionary and str(placement_variant.get("id", "")) == prop_id:
			placed_found = true
			break
	if not placed_found:
		return {
			"ok": false,
			"error": "The solver could not fit '%s' into the target room without overlap or blocking a doorway." % asset_id,
			"valid_values": [],
		}
	var anchors: Array = solved.get("anchors", []) if solved.get("anchors", []) is Array else []
	location["layout"] = layout.duplicate(true)
	location["anchors"] = anchors.duplicate(true)
	var location_validation := location_catalog.validate_location(location)
	if not bool(location_validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(location_validation.get("error", "")),
			"valid_values": location_validation.get("valid_values", []),
		}
	var scene_path := str(location.get("scene_path", ""))
	if not scene_path.begins_with("generated://"):
		return {"ok": false, "error": "Generated location scene_path is invalid.", "valid_values": []}
	var slug := scene_path.substr("generated://".length())
	var path := _location_user_path(slug)
	var placed_info := {
		"id": prop_id,
		"asset": asset_id,
		"source": str(item.get("source", "")),
		"license": str(item.get("license", "")),
		"style": str(item.get("style", "")),
	}
	return {
		"ok": true,
		"location": location,
		"path": path,
		"output": {
			"placed": placed_info,
			"warnings": (solved.get("warnings", []) as Array).duplicate(),
			"anchors_count": anchors.size(),
		},
	}


func _resolve_place_asset(args: Dictionary) -> Dictionary:
	var requested_id := str(args.get("asset_id", "")).strip_edges()
	if not requested_id.is_empty():
		var got: Dictionary = asset_catalog.get(requested_id)
		if not bool(got.get("ok", false)):
			return {
				"ok": false,
				"error": str(got.get("error", "Unknown asset '%s'." % requested_id)),
				"valid_values": asset_catalog.get_all_metadata().keys(),
			}
		return {"ok": true, "asset_id": requested_id, "item": got.get("item", {})}
	var filters: Dictionary = {}
	if args.has("style"):
		filters["style"] = str(args.get("style", ""))
	if args.has("category"):
		filters["category"] = str(args.get("category", ""))
	if args.has("max_size") and args.get("max_size") != null:
		filters["max_size"] = float(args.get("max_size", 0.0))
	var query := str(args.get("query", ""))
	var local := asset_catalog.search(query, filters)
	if not bool(local.get("ok", false)):
		return {"ok": false, "error": str(local.get("error", "Asset catalog search failed.")), "valid_values": []}
	var local_items: Array = local.get("items", []) if local.get("items", []) is Array else []
	if not local_items.is_empty():
		var chosen: Dictionary = local_items[0]
		return {"ok": true, "asset_id": str(chosen.get("id", "")), "item": chosen}
	var source := str(args.get("source", "auto")).strip_edges().to_lower()
	if source != "auto":
		return {
			"ok": false,
			"error": "No local catalog asset matched query '%s'." % query,
			"valid_values": asset_catalog.get_all_metadata().keys(),
		}
	var online := polyhaven_client.search_assets(query, "models")
	if not bool(online.get("ok", false)):
		return {
			"ok": false,
			"error": "Poly Haven search failed: %s" % str(online.get("error", "unknown network error")),
			"valid_values": [],
		}
	var online_items: Array = online.get("items", []) if online.get("items", []) is Array else []
	if online_items.is_empty():
		return {"ok": false, "error": "Poly Haven returned no models for query '%s'." % query, "valid_values": []}
	var selected: Dictionary = online_items[0]
	var polyhaven_id := str(selected.get("id", ""))
	if polyhaven_id.is_empty():
		return {"ok": false, "error": "Poly Haven returned an item without an id.", "valid_values": []}
	var files := polyhaven_client.get_files(polyhaven_id, "models")
	if not bool(files.get("ok", false)):
		return {"ok": false, "error": "Poly Haven files lookup failed: %s" % str(files.get("error", "")), "valid_values": []}
	var downloaded := polyhaven_client.download_asset(
		polyhaven_id,
		str(files.get("file_url", files.get("url", ""))),
		"",
		files.get("include", []) if files.get("include", []) is Array else []
	)
	if not bool(downloaded.get("ok", false)):
		return {"ok": false, "error": "Poly Haven download failed: %s" % str(downloaded.get("error", "")), "valid_values": []}
	var dimensions: Variant = selected.get("dimensions_mm", null)
	var bounding_box := [0.5, 0.5, 0.5]
	if dimensions is Array and (dimensions as Array).size() == 3:
		bounding_box = PolyHavenClient.dimensions_mm_to_godot_bounding_box(dimensions)
	var tags: Array = []
	if selected.get("tags", null) is Array:
		tags.append_array(selected.get("tags"))
	if selected.get("categories", null) is Array:
		tags.append_array(selected.get("categories"))
	var item: Dictionary = {
		"id": polyhaven_id,
		"name": str(selected.get("name", polyhaven_id)),
		"category": "prop",
		"style": "realistic",
		"tags": tags,
		"bounding_box": bounding_box,
		"license": PolyHavenClient.LICENSE,
		"source": PolyHavenClient.SOURCE_PREFIX + polyhaven_id,
		"path": str(downloaded.get("path", "")),
		"anchors": [],
	}
	if dimensions is Array and (dimensions as Array).size() == 3:
		item["dimensions_mm"] = (dimensions as Array).duplicate()
	var upserted := asset_catalog.upsert(item)
	if not bool(upserted.get("ok", false)):
		return {"ok": false, "error": "Could not store the Poly Haven asset in the catalog: %s" % str(upserted.get("error", "")), "valid_values": []}
	return {"ok": true, "asset_id": polyhaven_id, "item": upserted.get("item", item)}


func _unique_prop_id(layout: Dictionary, asset_id: String) -> String:
	var base := LayoutDSL.slugify(asset_id)
	if base.is_empty():
		base = "prop"
	var used: Dictionary = {}
	if layout.get("props", null) is Array:
		for prop in layout.get("props", []):
			if prop is Dictionary:
				used[str(prop.get("id", ""))] = true
	var candidate := base
	var suffix := 2
	while used.has(candidate):
		candidate = "%s_%d" % [base, suffix]
		suffix += 1
	return candidate


func _place_cloud_choice(asset_id: String, via: String, item: Dictionary, args: Dictionary, source: String, kind: String) -> Dictionary:
	var target := _resolve_layout_target_location(args)
	if not bool(target.get("ok", false)):
		return target
	var query := str(args.get("query", "")).strip_edges()
	var place_args: Dictionary = {
		"query": query,
		"asset_id": asset_id,
		"location_id": str(target.get("location_id", "")),
	}
	if args.get("place", null) is Dictionary:
		place_args["place"] = (args.get("place") as Dictionary).duplicate(true)
	var placed := studio_core.command_bus.dispatch(PlacePropCommand.new(self, place_args, source))
	if not bool(placed.get("ok", false)):
		return {
			"ok": false,
			"error": str(placed.get("error", "Could not place the asset in the target location.")),
			"valid_values": placed.get("valid_values", []),
		}
	var warnings: Array = []
	if placed.get("warnings", null) is Array:
		warnings = (placed.get("warnings") as Array).duplicate()
	return {
		"ok": true,
		"via": via,
		"cost_usd": 0.0,
		"asset_id": asset_id,
		"kind": kind,
		"placed": (placed.get("placed", {}) as Dictionary).duplicate(true) if placed.get("placed", null) is Dictionary else {},
		"location_id": str(placed.get("location_id", target.get("location_id", ""))),
		"anchors_count": int(placed.get("anchors_count", 0)),
		"warnings": warnings,
		"license": str(item.get("license", "")),
		"source": str(item.get("source", "")),
		"style": str(item.get("style", "")),
	}


func _catalog_item_from_cache_entry(entry: Dictionary) -> Dictionary:
	var entry_id := str(entry.get("id", "")).strip_edges()
	if entry_id.is_empty():
		return {}
	var metadata: Dictionary = entry.get("metadata", {}) if entry.get("metadata", null) is Dictionary else {}
	var anchors: Array = []
	if metadata.get("anchors", null) is Array:
		anchors = (metadata.get("anchors") as Array).duplicate(true)
	var kind := str(entry.get("kind", "prop"))
	var bounding_box: Array = [0.5, 0.5, 0.5]
	if entry.get("bounding_box", null) is Array and (entry.get("bounding_box") as Array).size() == 3:
		bounding_box = (entry.get("bounding_box") as Array).duplicate()
	return {
		"id": entry_id,
		"name": str(entry.get("name", entry_id)),
		"category": kind,
		"style": str(entry.get("style", "")),
		"tags": [kind, "cloud", str(entry.get("provider", ""))],
		"bounding_box": bounding_box,
		"path": str(entry.get("path", "")),
		"license": str(entry.get("license", "")),
		"source": str(entry.get("source", "")),
		"anchors": anchors,
	}


func _is_cloud_catalog_item(item: Dictionary) -> bool:
	var tags: Variant = item.get("tags", [])
	if tags is Array and "cloud" in (tags as Array):
		return true
	var source := str(item.get("source", "")).strip_edges().to_lower()
	if source.begins_with("cloud"):
		return true
	var asset_id := str(item.get("id", "")).strip_edges()
	if not asset_id.is_empty():
		var cached := asset_cache.get_entry(asset_id)
		if not cached.is_empty() and str(cached.get("kind", "")) != "motion":
			return true
	return false


func _validate_cloud_confirmation(args: Dictionary, estimated_cost: float, currency: String) -> Dictionary:
	var provided: Variant = null
	if args.has("confirm_cost_usd") and args.get("confirm_cost_usd") != null:
		var raw: Variant = args.get("confirm_cost_usd")
		if raw is int or raw is float:
			provided = float(raw)
	var confirmed := provided != null and absf(float(provided) - estimated_cost) <= 0.000001
	if confirmed:
		return {"ok": true, "error": "", "valid_values": []}
	var message := "Estimated cost is $%.4f %s. To approve, %s set to %.4f." % [
		estimated_cost, currency, CLOUD_CONFIRM_HINT, estimated_cost
	]
	return {
		"ok": false,
		"needs_confirmation": true,
		"estimated_cost_usd": estimated_cost,
		"currency": currency,
		"message": message,
		"error": message,
		"valid_values": [],
	}


func _copy_to_library(source_path: String, destination: String) -> Dictionary:
	var serializer := ProjectSerializer.new()
	if not serializer.is_safe_path(destination, PackedStringArray([AssetCache.ROOT])):
		return {"ok": false, "error": "Library destination is outside %s." % AssetCache.ROOT}
	var looks_like_project_path := source_path.begins_with("user://") or source_path.begins_with("res://")
	if looks_like_project_path:
		if not serializer.is_safe_path(source_path, PackedStringArray(["user://", "res://"])):
			return {"ok": false, "error": "Provider output path is outside the allowed project/user roots."}
	elif not source_path.is_absolute_path() or source_path.contains("..") or source_path.contains("\\") or source_path.contains("\u0000"):
		return {"ok": false, "error": "Provider output path is unsafe."}
	if not FileAccess.file_exists(source_path):
		return {"ok": false, "error": "Provider output file was not found: %s" % source_path}
	if source_path == destination:
		return {"ok": true, "error": "", "path": destination}
	var bytes := FileAccess.get_file_as_bytes(source_path)
	if bytes.is_empty():
		return {"ok": false, "error": "Provider output file is empty: %s" % source_path}
	if bytes.size() > 512 * 1024 * 1024:
		return {"ok": false, "error": "Provider output file exceeds the 512 MB library safety limit."}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(destination.get_base_dir()))
	var file := FileAccess.open(destination, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write library file: %s" % destination}
	file.store_buffer(bytes)
	file.close()
	return {"ok": true, "error": "", "path": destination}


func _cloud_bounding_box(metadata: Dictionary, glb_path: String) -> Array:
	var metadata_box: Variant = metadata.get("bounding_box", null)
	if metadata_box is Array and (metadata_box as Array).size() == 3:
		var candidate := [
			float((metadata_box as Array)[0]),
			float((metadata_box as Array)[1]),
			float((metadata_box as Array)[2]),
		]
		if candidate[0] > 0.0 and candidate[1] > 0.0 and candidate[2] > 0.0:
			return candidate
	var metadata_aabb: Variant = metadata.get("aabb", null)
	if metadata_aabb is Dictionary and (metadata_aabb as Dictionary).get("size", null) is Array:
		var size_value: Array = (metadata_aabb as Dictionary).get("size")
		if size_value.size() == 3 and float(size_value[0]) > 0.0 and float(size_value[1]) > 0.0 and float(size_value[2]) > 0.0:
			return [float(size_value[0]), float(size_value[1]), float(size_value[2])]
	var computed := _compute_glb_aabb(glb_path)
	if computed.size() == 3:
		return computed
	return [0.5, 0.5, 0.5]


func _compute_glb_aabb(path: String) -> Array:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		return []
	var scene: Node = document.generate_scene(state)
	if scene == null:
		return []
	var collected := _collect_node_aabb(scene, Transform3D.IDENTITY)
	scene.free()
	if not bool(collected.get("found", false)):
		return []
	var box: AABB = collected.get("aabb", AABB())
	if box.size.x <= 0.0001 or box.size.y <= 0.0001 or box.size.z <= 0.0001:
		return []
	return [box.size.x, box.size.y, box.size.z]


func _collect_node_aabb(node: Node, parent_transform: Transform3D) -> Dictionary:
	var transform := parent_transform
	if node is Node3D:
		transform = parent_transform * (node as Node3D).transform
	var found := false
	var combined := AABB()
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var box: AABB = transform * mesh_instance.get_aabb()
			combined = box
			found = true
	for child in node.get_children():
		var child_result := _collect_node_aabb(child, transform)
		if bool(child_result.get("found", false)):
			var child_box: AABB = child_result.get("aabb", AABB())
			if found:
				combined = combined.merge(child_box)
			else:
				combined = child_box
				found = true
	return {"found": found, "aabb": combined}


func _cloud_motion_result(via: String, entry: Dictionary, mapping: Dictionary, cost_value: float) -> Dictionary:
	var warnings: Array = []
	var metadata: Dictionary = entry.get("metadata", {}) if entry.get("metadata", null) is Dictionary else {}
	if metadata.get("warnings", null) is Array:
		for warning in metadata.get("warnings", []):
			if str(warning) not in warnings:
				warnings.append(str(warning))
	if mapping.get("warnings", null) is Array:
		for warning in mapping.get("warnings", []):
			if str(warning) not in warnings:
				warnings.append(str(warning))
	var entry_id := str(entry.get("id", ""))
	var result: Dictionary = {
		"ok": true,
		"error": "",
		"via": via,
		"motion_id": entry_id,
		"id": entry_id,
		"format": str(entry.get("format", mapping.get("format", "glb"))),
		"clips": mapping.get("clips", []),
		"cost_usd": cost_value,
		"license": str(entry.get("license", "")),
		"source": str(entry.get("source", "")),
		"warnings": warnings,
		"source_path": str(mapping.get("source_path", entry.get("path", ""))),
		"metadata": metadata.duplicate(true),
	}
	if not warnings.is_empty():
		result["message"] = " ".join(warnings)
	return result


func _warnings_contain(warnings: Array, token: String) -> bool:
	var wanted := token.strip_edges().to_lower()
	for warning_value in warnings:
		if str(warning_value).to_lower().contains(wanted):
			return true
	return false


func _string_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		for item in value:
			out.append(str(item))
	return out


func _build_add_anchor_candidate(args: Dictionary) -> Dictionary:
	var target_result := _anchor_location_target(args)
	if not bool(target_result.get("ok", false)):
		return target_result
	var location_id := str(target_result.get("location_id", ""))
	var location: Dictionary = target_result.get("location", {})
	var kind := str(args.get("kind", "")).strip_edges().to_lower()
	if kind not in ANCHOR_EDIT_KINDS:
		return {
			"ok": false,
			"error": "Unsupported anchor kind '%s'." % kind,
			"valid_values": ANCHOR_EDIT_KINDS.duplicate(),
		}
	var position_value: Variant = args.get("position", null)
	if not (position_value is Array) or (position_value as Array).size() != 3:
		return {"ok": false, "error": "Anchor position must be a 3-number array [x,y,z].", "valid_values": []}
	for value in position_value:
		if not _is_number(value):
			return {"ok": false, "error": "Anchor position must contain numbers.", "valid_values": []}
	var position_array: Array = (position_value as Array).duplicate()
	var forward_array: Array = []
	if args.has("forward") and args.get("forward") != null:
		var forward_value: Variant = args.get("forward")
		if not (forward_value is Array) or (forward_value as Array).size() != 3:
			return {"ok": false, "error": "Anchor forward must be a 3-number array [x,0,z].", "valid_values": []}
		for value in forward_value:
			if not _is_number(value):
				return {"ok": false, "error": "Anchor forward must contain numbers.", "valid_values": []}
		forward_array = (forward_value as Array).duplicate()
	else:
		forward_array = _compute_anchor_forward(kind, position_array, location)
	var overlay_before := location_catalog.read_anchor_overlay(location_id)
	var anchor_index := _next_user_anchor_number(location)
	var anchor_id := "user_%d" % anchor_index
	var label := str(args.get("label", "")).strip_edges()
	if label.is_empty():
		label = _default_anchor_label(kind, anchor_index)
	var anchor: Dictionary = {
		"id": anchor_id,
		"label": label,
		"kind": kind,
		"position": position_array,
		"forward": forward_array,
		"supported_actions": _default_anchor_actions(kind),
	}
	if kind == "sit":
		anchor["seat_height"] = float(args.get("seat_height", 0.46))
	elif kind == "lean_surface":
		anchor["contact_offset"] = float(args.get("contact_offset", 0.36))
	var candidate_location := location.duplicate(true)
	var anchors: Array = candidate_location.get("anchors", []) if candidate_location.get("anchors", []) is Array else []
	anchors.append(anchor.duplicate(true))
	candidate_location["anchors"] = anchors
	var validation := location_catalog.validate_location(candidate_location)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(validation.get("error", "")),
			"valid_values": validation.get("valid_values", []),
		}
	var overlay_after: Array = overlay_before.duplicate(true)
	overlay_after.append(anchor.duplicate(true))
	var compact: Array = []
	for entry in anchors:
		if entry is Dictionary:
			compact.append({
				"id": str(entry.get("id", "")),
				"kind": str(entry.get("kind", "")),
				"label": str(entry.get("label", "")),
			})
	return {
		"ok": true,
		"location_id": location_id,
		"overlay_before": overlay_before,
		"overlay_after": overlay_after,
		"anchor": anchor,
		"output": {
			"anchor": anchor.duplicate(true),
			"anchors_count": anchors.size(),
			"anchors": compact,
		},
	}


func _build_remove_anchor_candidate(args: Dictionary) -> Dictionary:
	var target_result := _anchor_location_target(args)
	if not bool(target_result.get("ok", false)):
		return target_result
	var location_id := str(target_result.get("location_id", ""))
	var location: Dictionary = target_result.get("location", {})
	var anchor_id := str(args.get("anchor_id", "")).strip_edges()
	if anchor_id.is_empty():
		return {"ok": false, "error": "Parameter 'anchor_id' is required.", "valid_values": []}
	var overlay_before := location_catalog.read_anchor_overlay(location_id)
	var overlay_after: Array = []
	var valid_user_ids: Array = []
	var found := false
	for anchor in overlay_before:
		if not (anchor is Dictionary):
			continue
		var current_id := str(anchor.get("id", ""))
		valid_user_ids.append(current_id)
		if current_id == anchor_id:
			found = true
			continue
		overlay_after.append((anchor as Dictionary).duplicate(true))
	if not found:
		return {
			"ok": false,
			"error": "Anchor '%s' is not a user anchor of location '%s'." % [anchor_id, location_id],
			"valid_values": valid_user_ids,
		}
	var candidate_location := location.duplicate(true)
	var anchors: Array = []
	for anchor in location.get("anchors", []):
		if anchor is Dictionary and str(anchor.get("id", "")) != anchor_id:
			anchors.append((anchor as Dictionary).duplicate(true))
	candidate_location["anchors"] = anchors
	var validation := location_catalog.validate_location(candidate_location)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(validation.get("error", "")),
			"valid_values": validation.get("valid_values", []),
		}
	return {
		"ok": true,
		"location_id": location_id,
		"overlay_before": overlay_before,
		"overlay_after": overlay_after,
		"output": {
			"removed_anchor_id": anchor_id,
			"anchors_count": anchors.size(),
		},
	}


func _anchor_location_target(args: Dictionary) -> Dictionary:
	var target_id := str(args.get("location_id", "")).strip_edges()
	if target_id.is_empty():
		target_id = str(studio_core.project_state.get("location_id", "")).strip_edges()
	if target_id.is_empty():
		return {
			"ok": false,
			"error": "No location selected. Call setup_scene first.",
			"valid_values": location_catalog.get_all_location_ids(),
		}
	if not location_catalog.has_location(target_id):
		return {
			"ok": false,
			"error": "Unknown location_id '%s'." % target_id,
			"valid_values": location_catalog.get_all_location_ids(),
		}
	return {"ok": true, "location_id": target_id, "location": location_catalog.get_location(target_id)}


func _next_user_anchor_number(location: Dictionary) -> int:
	var highest := 0
	for anchor in location.get("anchors", []):
		if not (anchor is Dictionary):
			continue
		var anchor_id := str(anchor.get("id", ""))
		if anchor_id.begins_with("user_"):
			var suffix := anchor_id.substr(5)
			if suffix.is_valid_int():
				highest = maxi(highest, int(suffix))
	return highest + 1


func _default_anchor_label(kind: String, number: int) -> String:
	match kind:
		"sit":
			return "User Seat %d" % number
		"lean_surface":
			return "User Leaning Spot %d" % number
		"look_target":
			return "User Look Target %d" % number
	return "User Standing Spot %d" % number


func _default_anchor_actions(kind: String) -> Array:
	match kind:
		"sit":
			return ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"]
		"lean_surface":
			return ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"]
		"look_target":
			return ["look_at"]
	var excluded := ["sit", "sit_idle", "talk_seated", "stand_up", "lean_back", "enter", "exit"]
	var standing: Array = []
	for action in HumanoidActions.ACTION_NAMES:
		if str(action) not in excluded:
			standing.append(str(action))
	return standing


func suggest_anchor_forward(kind: String, position: Array, location: Dictionary = {}) -> Array:
	var target_location := location if not location.is_empty() else _current_location_dict()
	return _compute_anchor_forward(kind, position, target_location)


func _compute_anchor_forward(kind: String, position: Array, location: Dictionary) -> Array:
	var pos := Vector3.ZERO
	if position.size() >= 3:
		pos = Vector3(float(position[0]), 0.0, float(position[2]))
	var bounds := _room_bounds_for_location(location)
	var has_bounds := bounds.size.x > 0.01 and bounds.size.z > 0.01
	if kind == "lean_surface" and has_bounds:
		var north_distance := absf(pos.z - bounds.position.z)
		var south_distance := absf(pos.z - (bounds.position.z + bounds.size.z))
		var west_distance := absf(pos.x - bounds.position.x)
		var east_distance := absf(pos.x - (bounds.position.x + bounds.size.x))
		var nearest := north_distance
		var direction := Vector3(0.0, 0.0, 1.0)
		if south_distance < nearest:
			nearest = south_distance
			direction = Vector3(0.0, 0.0, -1.0)
		if west_distance < nearest:
			nearest = west_distance
			direction = Vector3(1.0, 0.0, 0.0)
		if east_distance < nearest:
			direction = Vector3(-1.0, 0.0, 0.0)
		return [direction.x, 0.0, direction.z]
	if has_bounds:
		var center := bounds.position + bounds.size * 0.5
		var toward := Vector3(center.x - pos.x, 0.0, center.z - pos.z)
		if toward.length_squared() > 0.0001:
			toward = toward.normalized()
			return [toward.x, 0.0, toward.z]
	var fallback := Vector3(-pos.x, 0.0, -pos.z)
	if fallback.length_squared() < 0.0001:
		return [0.0, 0.0, -1.0]
	fallback = fallback.normalized()
	return [fallback.x, 0.0, fallback.z]


func _room_bounds_for_location(location: Dictionary) -> AABB:
	if location.get("layout", null) is Dictionary:
		var layout: Dictionary = location.get("layout")
		var room: Array = layout.get("room_size", []) if layout.get("room_size", []) is Array else []
		if room.size() == 3:
			var width := float(room[0])
			var height := float(room[1])
			var depth := float(room[2])
			return AABB(Vector3(-width * 0.5, 0.0, -depth * 0.5), Vector3(width, height, depth))
	var current_id := str(studio_core.project_state.get("location_id", ""))
	if scene_manager != null and scene_manager.has_room_bounds() and str(location.get("id", "")) == current_id:
		return scene_manager.get_room_bounds()
	return AABB()


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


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
		scene_manager.location = loc.duplicate(true)
		scene_manager.anchor_system = AnchorSystem.new(loc)
		anchor_system = AnchorSystem.new(loc)
		scene_loaded.emit(loc_id)
	else:
		var generated_scene := str(loc.get("scene_path", "")).begins_with("generated://")
		var layout_changed := generated_scene and JSON.stringify(scene_manager.location.get("layout", {}), "", true) != JSON.stringify(loc.get("layout", {}), "", true)
		if layout_changed:
			var reload_res := scene_manager.load_location(loc)
			if not bool(reload_res.get("ok", false)):
				anchor_system = AnchorSystem.new(loc)
				return {"ok": false, "error": str(reload_res.get("error", ""))}
			scene_loaded.emit(loc_id)
		scene_manager.location = loc.duplicate(true)
		scene_manager.anchor_system = AnchorSystem.new(loc)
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

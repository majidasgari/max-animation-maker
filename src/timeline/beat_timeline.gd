class_name BeatTimeline
extends RefCounted
## Pure screenplay timeline operations on the studio project dictionary.
## All state mutations are validated here before being applied through the CommandBus.

const SHOTS := ["wide", "medium", "close_up", "over_the_shoulder", "two_shot"]
const CAMERA_MOVEMENTS := ["static", "slow_dolly_in", "slow_dolly_out", "pan"]
const EXPRESSIONS := ["neutral", "happy", "sad", "angry", "surprised", "serious"]
const LIGHTING_PRESETS := ["morning", "sunset", "night"]
const DIALOGUE_EMOTIONS := ["neutral", "cheerful", "sad", "angry", "surprised", "serious"]
const DIALOGUE_MAX_CHARS := 2000
const MUSIC_DEFAULTS := {"asset": "", "volume": 0.35}
const MUSIC_ALLOWED_ROOTS := ["res://assets/audio/", "user://audio_cache/"]

const WALKABLE_KINDS := ["doorway", "stand", "sit", "lean_surface"]


static func validate_setup(project: Dictionary, location_dict: Dictionary, patch: Dictionary) -> Dictionary:
	if not (patch is Dictionary):
		return _err("Setup patch must be a dictionary.")

	var requested_location := str(patch.get("location_id", project.get("location_id", ""))).strip_edges()
	if requested_location.is_empty():
		return _err("Parameter 'location_id' is required.", _location_ids(location_dict))
	var location := _resolve_location(location_dict, requested_location)
	if location.is_empty():
		return _err(
			"Unknown location_id '%s'. Valid: %s" % [requested_location, ", ".join(_location_ids(location_dict))],
			_location_ids(location_dict)
		)

	var preset := ""
	if patch.has("lighting_preset"):
		preset = str(patch.get("lighting_preset", ""))
		if preset not in LIGHTING_PRESETS:
			return _err(
				"Invalid lighting_preset '%s'. Valid: %s" % [preset, ", ".join(LIGHTING_PRESETS)],
				LIGHTING_PRESETS
			)
	else:
		preset = str(project.get("lighting_preset", ""))
		if preset not in LIGHTING_PRESETS:
			preset = LIGHTING_PRESETS[0]

	var cast_value: Variant = null
	if patch.has("cast"):
		cast_value = patch.get("cast")
	elif requested_location == str(project.get("location_id", "")):
		cast_value = project.get("cast", [])
	else:
		cast_value = []
	if not (cast_value is Array):
		return _err("Parameter 'cast' must be an array of cast entries.")
	var cast_res := _validate_cast(cast_value as Array, location)
	if not bool(cast_res.get("ok", false)):
		return cast_res

	return _ok()


static func upsert_beat(
	project: Dictionary,
	patch: Dictionary,
	location_dict: Dictionary,
	place: Variant = null
) -> Dictionary:
	if not (patch is Dictionary):
		return _err("Beat patch must be a dictionary.")
	var location_id := str(project.get("location_id", "")).strip_edges()
	if location_id.is_empty():
		return _err("No location selected. Call setup_scene first.", _location_ids(location_dict))
	var location := _resolve_location(location_dict, location_id)
	if location.is_empty():
		return _err("Current location metadata is unavailable for '%s'." % location_id, _location_ids(location_dict))

	var beats_value: Variant = project.get("beats", [])
	if not (beats_value is Array):
		return _err("Project beats must be an array.")
	var beats: Array = (beats_value as Array).duplicate(true)
	var cast: Array = project.get("cast", []) if project.get("cast", []) is Array else []
	var actor_ids := _actor_ids_from_cast(cast)
	var anchor_ids := _anchor_ids(location)

	var edit_id := str(patch.get("beat_id", patch.get("id", ""))).strip_edges()
	var edit_index := -1
	if not edit_id.is_empty():
		for i in range(beats.size()):
			if beats[i] is Dictionary and str(beats[i].get("id", "")) == edit_id:
				edit_index = i
				break

	var insert_index := -1
	if edit_index < 0:
		if place != null:
			var parsed_place: Variant = _as_int(place)
			if parsed_place == null:
				return _err("Parameter 'place' must be an integer insertion index.", range(0, beats.size() + 1))
			if parsed_place < 0 or parsed_place > beats.size():
				return _err(
					"Insertion index %d is out of range 0..%d." % [parsed_place, beats.size()],
					range(0, beats.size() + 1)
				)
			insert_index = parsed_place

	# ── Build the candidate beat (merge for edit, defaults for create) ──
	var beat: Dictionary
	var is_edit := edit_index >= 0
	if is_edit:
		beat = (beats[edit_index] as Dictionary).duplicate(true)
	else:
		beat = {
			"id": _next_beat_id(beats),
			"title": "",
			"duration_sec": 3.0,
			"camera": _default_camera(actor_ids),
			"actions": [],
			"dialogue": null,
		}

	if patch.has("title"):
		if not (patch.get("title") is String):
			return _err("Beat 'title' must be a string.")
		beat["title"] = str(patch.get("title"))
	if patch.has("duration_sec"):
		var dur_val: Variant = patch.get("duration_sec")
		if not _is_number(dur_val):
			return _err("Beat 'duration_sec' must be a number in [0.5, 120].", [0.5, 120.0])
		beat["duration_sec"] = float(dur_val)
	if patch.has("camera"):
		var camera_patch: Variant = patch.get("camera")
		if not (camera_patch is Dictionary):
			return _err("Beat 'camera' must be a dictionary with a valid shot/subject/movement.")
		var merged_camera: Dictionary = beat.get("camera", {}).duplicate(true) if beat.get("camera", {}) is Dictionary else {}
		for ck in (camera_patch as Dictionary).keys():
			merged_camera[ck] = (camera_patch as Dictionary)[ck]
		beat["camera"] = merged_camera
	if patch.has("actions"):
		if not (patch.get("actions") is Array):
			return _err("Beat 'actions' must be an array of action objects.")
		beat["actions"] = (patch.get("actions") as Array).duplicate(true)
	if patch.has("dialogue"):
		var dialog: Variant = patch.get("dialogue")
		if dialog != null and not (dialog is Dictionary):
			return _err("Beat 'dialogue' must be null or a dictionary.")
		beat["dialogue"] = dialog.duplicate(true) if dialog is Dictionary else null

	var validation := _validate_beat(project, beat, location)
	if not bool(validation.get("ok", false)):
		return validation

	# Normalise action dictionaries to the documented schema and verify each action.
	var normalised := _normalise_actions(beat.get("actions", []), actor_ids, location, anchor_ids)
	if not bool(normalised.get("ok", false)):
		return normalised
	beat["actions"] = normalised.get("actions", [])
	var title_check := _validate_beat(project, beat, location)
	if not bool(title_check.get("ok", false)):
		return title_check
	if not _is_number(beat.get("duration_sec")):
		return _err("Beat 'duration_sec' must be a number in [0.5, 120].", [0.5, 120.0])

	if is_edit:
		beats[edit_index] = beat
	else:
		if insert_index >= 0:
			beats.insert(insert_index, beat)
		else:
			beats.append(beat)

	project["beats"] = beats
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"data": {
			"beat_id": str(beat.get("id", "")),
			"created": not is_edit,
			"beat": beat.duplicate(true),
		},
	}


static func set_camera_shot(
	project: Dictionary,
	beat_id: String,
	camera_patch: Dictionary,
	location_dict: Dictionary
) -> Dictionary:
	var location_id := str(project.get("location_id", "")).strip_edges()
	if location_id.is_empty():
		return _err("No location selected. Call setup_scene first.", _location_ids(location_dict))
	var location := _resolve_location(location_dict, location_id)
	if location.is_empty():
		return _err("Current location metadata is unavailable for '%s'." % location_id, _location_ids(location_dict))

	var beats_value: Variant = project.get("beats", [])
	if not (beats_value is Array):
		return _err("Project beats must be an array.")
	var beats: Array = beats_value as Array
	var index := -1
	var beat_ids: Array = []
	for i in range(beats.size()):
		if beats[i] is Dictionary:
			var bid := str(beats[i].get("id", ""))
			beat_ids.append(bid)
			if bid == beat_id:
				index = i
	if index < 0:
		return _err("Unknown beat_id '%s'. Valid: %s" % [beat_id, ", ".join(beat_ids)], beat_ids)

	if not (camera_patch is Dictionary):
		return _err("Camera patch must be a dictionary.")
	var patch: Dictionary = camera_patch
	if camera_patch.has("camera") and camera_patch.get("camera") is Dictionary:
		patch = camera_patch.get("camera")
	var beat: Dictionary = (beats[index] as Dictionary).duplicate(true)
	var merged: Dictionary = beat.get("camera", {}).duplicate(true) if beat.get("camera", {}) is Dictionary else {}
	for key in ["shot", "subject", "movement", "over_actor"]:
		if patch.has(key):
			merged[key] = patch[key]
	beat["camera"] = merged
	var validation := _validate_beat(project, beat, location, true)
	if not bool(validation.get("ok", false)):
		return validation
	var cast: Array = project.get("cast", []) if project.get("cast", []) is Array else []
	var normalised := _normalise_actions(beat.get("actions", []), _actor_ids_from_cast(cast), location, _anchor_ids(location))
	if not bool(normalised.get("ok", false)):
		return normalised
	beats[index] = beat
	project["beats"] = beats
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"data": {"beat_id": beat_id, "beat": beat.duplicate(true)},
	}


static func ensure_optional_defaults(project: Dictionary) -> Dictionary:
	if not (project.get("music", null) is Dictionary):
		project["music"] = MUSIC_DEFAULTS.duplicate(true)
	else:
		var music: Dictionary = project["music"]
		if not music.has("asset"):
			music["asset"] = ""
		if not music.has("volume"):
			music["volume"] = 0.35
	return project


static func set_dialogue(project: Dictionary, patch: Dictionary, location_dict: Dictionary) -> Dictionary:
	if not (patch is Dictionary):
		return _err("Dialogue patch must be a dictionary.")
	var beat_id := str(patch.get("beat_id", patch.get("id", ""))).strip_edges()
	if beat_id.is_empty():
		return _err("Parameter 'beat_id' is required.", _beat_ids(project))
	if not (project.get("beats", []) is Array):
		return _err("Project beats must be an array.")
	var beats: Array = (project.get("beats", []) as Array).duplicate(true)
	var beat_index := -1
	var beat_ids := _beat_ids(project)
	for i in range(beats.size()):
		if beats[i] is Dictionary and str(beats[i].get("id", "")) == beat_id:
			beat_index = i
			break
	if beat_index < 0:
		return _err("Unknown beat_id '%s'. Valid: %s" % [beat_id, ", ".join(beat_ids)], beat_ids)
	var beat: Dictionary = beats[beat_index]
	var cast: Array = project.get("cast", []) if project.get("cast", []) is Array else []
	var actor_ids := _actor_ids_from_cast(cast)
	var previous: Dictionary = beat.get("dialogue", {}) if beat.get("dialogue", null) is Dictionary else {}
	var merged: Dictionary = previous.duplicate(true)
	for key in ["actor_id", "text", "emotion", "audio_cache_path", "voice_id", "speed", "pitch"]:
		if patch.has(key):
			merged[key] = patch.get(key)

	var actor_id := str(merged.get("actor_id", "")).strip_edges()
	if actor_id.is_empty():
		return _err("Dialogue 'actor_id' is required. Valid actor_ids: %s" % ", ".join(actor_ids), actor_ids)
	if actor_id not in actor_ids:
		return _err(
			"Dialogue actor_id '%s' is not in the cast. Valid actor_ids: %s" % [actor_id, ", ".join(actor_ids)],
			actor_ids
		)
	if not (merged.get("text") is String):
		return _err("Dialogue 'text' is required and must be a string.")
	var text := str(merged.get("text", ""))
	if text.strip_edges().is_empty():
		return _err("Dialogue 'text' must be a non-empty string.")
	if text.length() > DIALOGUE_MAX_CHARS:
		return _err(
			"Dialogue 'text' is too long (%d characters). Maximum: %d." % [text.length(), DIALOGUE_MAX_CHARS],
			[DIALOGUE_MAX_CHARS]
		)
	var emotion := str(merged.get("emotion", "neutral")).strip_edges()
	if emotion.is_empty():
		emotion = "neutral"
	if emotion not in DIALOGUE_EMOTIONS:
		return _err(
			"Invalid dialogue emotion '%s'. Valid: %s" % [emotion, ", ".join(DIALOGUE_EMOTIONS)],
			DIALOGUE_EMOTIONS
		)
	merged["emotion"] = emotion

	if merged.has("audio_cache_path"):
		if not (merged.get("audio_cache_path") is String):
			return _err("Dialogue 'audio_cache_path' must be a string.")
		var raw_path := str(merged.get("audio_cache_path", "")).strip_edges()
		if not raw_path.is_empty():
			var serializer := ProjectSerializer.new()
			var path_ok := false
			if raw_path.begins_with("res://") or raw_path.begins_with("user://"):
				path_ok = serializer.is_safe_path(raw_path, PackedStringArray(MUSIC_ALLOWED_ROOTS))
			else:
				# Schema-compatible project-relative cache paths (e.g. "audio/beat_02.wav")
				# are allowed only when they are safe and cannot escape the project.
				path_ok = not raw_path.begins_with("/") and serializer.is_safe_path(raw_path)
			if not path_ok:
				return _err(
					"Dialogue audio_cache_path must stay under user://audio_cache/, res://assets/audio/, or a safe project-relative audio path: %s" % raw_path,
					MUSIC_ALLOWED_ROOTS
				)
			if not ProjectSerializer.is_safe_process_argument(raw_path):
				return _err(
					"Dialogue audio_cache_path contains characters that are unsafe for the render process: %s" % raw_path,
					MUSIC_ALLOWED_ROOTS
				)
			merged["audio_cache_path"] = raw_path
		else:
			merged["audio_cache_path"] = ""
	merged["actor_id"] = actor_id
	merged["text"] = text
	if merged.has("voice_id"):
		merged["voice_id"] = str(merged.get("voice_id", ""))
	if merged.has("speed"):
		if not _is_number(merged.get("speed")):
			return _err("Dialogue 'speed' must be a number in [0.25, 4].")
		merged["speed"] = clampf(float(merged.get("speed")), 0.25, 4.0)
	if merged.has("pitch"):
		if not _is_number(merged.get("pitch")):
			return _err("Dialogue 'pitch' must be a number in [0, 99].", [0, 99])
		merged["pitch"] = clampf(float(merged.get("pitch")), 0.0, 99.0)

	# The location parameter is accepted for signature parity with other timeline helpers;
	# dialogue does not depend on anchor geometry, only on cast membership.
	var _unused_location: Dictionary = location_dict
	beat["dialogue"] = merged
	beats[beat_index] = beat
	project["beats"] = beats
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"data": {"beat_id": beat_id, "beat": beat.duplicate(true)},
	}


static func reorder_or_delete(
	project: Dictionary,
	beat_id: String,
	operation: String,
	new_index: int = -1
) -> Dictionary:
	var operations := ["delete", "move_up", "move_down", "move_to"]
	if operation not in operations:
		return _err(
			"Invalid operation '%s'. Valid: %s" % [operation, ", ".join(operations)],
			operations
		)
	var beat_ids := _beat_ids(project)
	if not (project.get("beats", []) is Array):
		return _err("Project beats must be an array.")
	var beats: Array = (project.get("beats", []) as Array).duplicate(true)
	var index := beat_ids.find(beat_id)
	if index < 0:
		var valid: Array = beat_ids.duplicate()
		valid.append_array(operations)
		return _err("Unknown beat_id '%s'. Valid: %s" % [beat_id, ", ".join(beat_ids)], valid)
	var out_index := index
	match operation:
		"delete":
			beats.remove_at(index)
			out_index = -1
		"move_up":
			if index > 0:
				var tmp: Variant = beats[index - 1]
				beats[index - 1] = beats[index]
				beats[index] = tmp
				out_index = index - 1
		"move_down":
			if index < beats.size() - 1:
				var tmp2: Variant = beats[index + 1]
				beats[index + 1] = beats[index]
				beats[index] = tmp2
				out_index = index + 1
		"move_to":
			var valid_range: Array = []
			for i in range(beats.size()):
				valid_range.append(i)
			if new_index < 0 or new_index >= beats.size():
				return _err(
					"new_index %d is out of range 0..%d." % [new_index, beats.size() - 1],
					valid_range
				)
			if new_index != index:
				var moved: Variant = beats[index]
				beats.remove_at(index)
				beats.insert(new_index, moved)
				out_index = new_index
	project["beats"] = beats
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"data": {
			"beat_id": beat_id,
			"operation": operation,
			"index": out_index,
			"beat_ids": _beat_ids(project),
		},
	}


static func set_actor_anchor(project: Dictionary, actor_id: String, anchor_id: String, location: Dictionary) -> Dictionary:
	var cast: Array = project.get("cast", []) if project.get("cast", []) is Array else []
	var cast_res := _validate_cast(cast, location)
	if not bool(cast_res.get("ok", false)):
		return cast_res
	var actor_ids := _actor_ids_from_cast(cast)
	var walkable_ids := _walkable_anchor_ids(location)
	if actor_id not in actor_ids:
		return _err(
			"Unknown actor_id '%s'. Valid actor_ids: %s" % [actor_id, ", ".join(actor_ids)],
			actor_ids
		)
	var anchor := _find_anchor(location, anchor_id)
	if anchor.is_empty():
		return _err(
			"Unknown anchor_id '%s'. Valid walkable anchors: %s" % [anchor_id, ", ".join(walkable_ids)],
			walkable_ids
		)
	if not AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
		return _err(
			"Anchor '%s' is not walkable (kind=%s). Valid walkable anchors: %s" % [
				anchor_id, str(anchor.get("kind", "")), ", ".join(walkable_ids)
			],
			walkable_ids
		)
	var updated_cast: Array = cast.duplicate(true)
	for entry in updated_cast:
		if entry is Dictionary and str(entry.get("actor_id", "")) == actor_id:
			entry["spawn_anchor"] = anchor_id
	project["cast"] = updated_cast
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"data": {"actor_id": actor_id, "anchor_id": anchor_id, "cast": updated_cast.duplicate(true)},
	}


static func set_music(project: Dictionary, patch: Dictionary) -> Dictionary:
	if not (patch is Dictionary):
		return _err("Music patch must be a dictionary.")
	var current: Dictionary = project.get("music", {}).duplicate(true) if project.get("music", null) is Dictionary else MUSIC_DEFAULTS.duplicate(true)
	if not current.has("asset"):
		current["asset"] = ""
	if not current.has("volume"):
		current["volume"] = 0.35
	for key in ["asset", "volume"]:
		if patch.has(key):
			current[key] = patch.get(key)
	var asset := str(current.get("asset", "")).strip_edges()
	if asset.is_empty():
		current["asset"] = ""
	else:
		if not (current.get("asset") is String):
			return _err("Music 'asset' must be a string path.")
		var allowed := PackedStringArray(MUSIC_ALLOWED_ROOTS)
		if not ProjectSerializer.new().is_safe_path(asset, allowed):
			return _err(
				"Music asset must stay under res://assets/audio/ or user://audio_cache/: %s" % asset,
				MUSIC_ALLOWED_ROOTS
			)
		if not ProjectSerializer.is_safe_process_argument(asset):
			return _err(
				"Music asset path contains characters that are unsafe for the render process: %s" % asset,
				MUSIC_ALLOWED_ROOTS
			)
		if not FileAccess.file_exists(asset):
			return _err("Music asset file not found: %s" % asset, MUSIC_ALLOWED_ROOTS)
		current["asset"] = asset
	if not _is_number(current.get("volume")):
		return _err("Music 'volume' must be a number in [0, 1].", [0.0, 1.0])
	var volume := float(current.get("volume"))
	if volume < 0.0 or volume > 1.0:
		return _err("Music 'volume' must be a number in [0, 1].", [0.0, 1.0])
	current["volume"] = volume
	project["music"] = current
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
		"data": {"music": current.duplicate(true)},
	}



static func build_scene_summary(project: Dictionary, location_dict: Dictionary, occupancy: Dictionary = {}) -> String:
	var location_id := str(project.get("location_id", "")).strip_edges()
	var location: Dictionary = location_dict if not location_dict.is_empty() else {}
	if not location.is_empty() and location.has("locations") and location.get("locations") is Dictionary:
		location = _resolve_location(location_dict, location_id)
	if location.is_empty() and not location_id.is_empty():
		location = _resolve_location(location_dict, location_id)

	var loc_name := str(location.get("name", "Unknown Location"))
	var loc_display := loc_name
	if not location_id.is_empty():
		loc_display += " [%s]" % location_id
	else:
		loc_display = "(no location selected)"
	var anchors: Array = location.get("anchors", []) if location.get("anchors", []) is Array else []
	var occ := _normalise_occupancy(occupancy)
	var occupied_ids: Array[String] = []
	var free_ids: Array[String] = []
	for anchor in anchors:
		if not (anchor is Dictionary):
			continue
		var aid := str(anchor.get("id", ""))
		if occ.has(aid) and not str(occ[aid]).is_empty():
			occupied_ids.append("%s(%s)" % [aid, str(occ[aid])])
		else:
			free_ids.append(aid)
	var cast: Array = project.get("cast", []) if project.get("cast", []) is Array else []
	var cast_parts: Array[String] = []
	for entry in cast:
		if entry is Dictionary:
			cast_parts.append("%s@%s" % [str(entry.get("actor_id", "?")), str(entry.get("spawn_anchor", "?"))])
	var lines: Array[String] = []
	lines.append(
		"Scene: %s | lighting: %s | anchors: %d (%d occupied / %d free)" % [
			loc_display,
			str(project.get("lighting_preset", "unset")),
			anchors.size(),
			occupied_ids.size(),
			free_ids.size(),
		]
	)
	lines.append("Cast: %s" % ("none" if cast_parts.is_empty() else ", ".join(cast_parts)))
	lines.append(
		"Occupied: %s | Free: %s" % [
			"none" if occupied_ids.is_empty() else ", ".join(occupied_ids),
			"none" if free_ids.is_empty() else ", ".join(free_ids),
		]
	)
	var beats: Array = project.get("beats", []) if project.get("beats", []) is Array else []
	var beat_parts: Array[String] = []
	for beat in beats:
		if not (beat is Dictionary):
			continue
		var camera: Dictionary = beat.get("camera", {}) if beat.get("camera", {}) is Dictionary else {}
		var actions: Array = beat.get("actions", []) if beat.get("actions", []) is Array else []
		var title := str(beat.get("title", "")).strip_edges()
		var beat_line := "%s '%s' %.1fs %s/%d actions" % [
			str(beat.get("id", "?")),
			title if not title.is_empty() else "(untitled)",
			float(beat.get("duration_sec", 0.0)),
			str(camera.get("shot", "?")),
			actions.size(),
		]
		var dialogue: Variant = beat.get("dialogue", null)
		if dialogue is Dictionary:
			var dlg_text := str(dialogue.get("text", "")).replace("\n", " ").strip_edges()
			if dlg_text.length() > 40:
				dlg_text = dlg_text.substr(0, 40) + "…"
			var voice_path := str(dialogue.get("audio_cache_path", "")).strip_edges()
			var voice_ok := not voice_path.is_empty() and (FileAccess.file_exists(voice_path) or ResourceLoader.exists(voice_path))
			beat_line += " | dlg: %s \"%s\" [voice %s]" % [
				str(dialogue.get("actor_id", "?")),
				dlg_text,
				"ok" if voice_ok else "missing",
			]
		beat_parts.append(beat_line)
	lines.append("Beats (%d): %s" % [beats.size(), "none" if beat_parts.is_empty() else "; ".join(beat_parts)])
	return "\n".join(lines)


# ── Validation helpers ───────────────────────────────────────────────────

static func _validate_cast(cast: Array, location: Dictionary) -> Dictionary:
	var actor_ids: Array = []
	var walkable_ids := _walkable_anchor_ids(location)
	for i in range(cast.size()):
		var entry: Variant = cast[i]
		if not (entry is Dictionary):
			return _err("Cast entry %d must be an object with actor_id, character_id, spawn_anchor." % i)
		var actor_id := str((entry as Dictionary).get("actor_id", "")).strip_edges()
		if actor_id.is_empty() or actor_id.contains(" ") or actor_id.contains("\t") or actor_id.contains("\n"):
			return _err("Cast entry %d has an invalid actor_id (must be non-empty without whitespace)." % i)
		if actor_id in actor_ids:
			return _err("Duplicate actor_id '%s' in cast." % actor_id)
		actor_ids.append(actor_id)
		var character_id := str((entry as Dictionary).get("character_id", "")).strip_edges()
		if character_id.is_empty():
			return _err("Cast entry '%s' is missing character_id." % actor_id)
		var spawn_anchor := str((entry as Dictionary).get("spawn_anchor", "")).strip_edges()
		var anchor := _find_anchor(location, spawn_anchor)
		if anchor.is_empty():
			return _err(
				"Unknown spawn_anchor '%s' for actor '%s'. Valid walkable anchors: %s" % [
					spawn_anchor, actor_id, ", ".join(walkable_ids)
				],
				walkable_ids
			)
		if not AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
			return _err(
				"Anchor '%s' is not walkable (kind=%s). Valid walkable anchors: %s" % [
					spawn_anchor, str(anchor.get("kind", "")), ", ".join(walkable_ids)
				],
				walkable_ids
			)
	return _ok()


static func _validate_beat(project: Dictionary, beat: Dictionary, location: Dictionary, camera_only: bool = false) -> Dictionary:
	var cast: Array = project.get("cast", []) if project.get("cast", []) is Array else []
	var actor_ids := _actor_ids_from_cast(cast)
	var anchor_ids := _anchor_ids(location)
	var walkable_ids := _walkable_anchor_ids(location)

	if not camera_only:
		if not (beat.get("title", "") is String):
			return _err("Beat 'title' must be a string.")
		var dur_val: Variant = beat.get("duration_sec", null)
		if not _is_number(dur_val) or float(dur_val) < 0.5 or float(dur_val) > 120.0:
			return _err("Beat 'duration_sec' must be a number in [0.5, 120].", [0.5, 120.0])
		if not (beat.get("actions", []) is Array):
			return _err("Beat 'actions' must be an array.")
		var dialog: Variant = beat.get("dialogue", null)
		if dialog != null and not (dialog is Dictionary):
			return _err("Beat 'dialogue' must be null or a dictionary.")

	var camera_value: Variant = beat.get("camera", null)
	if not (camera_value is Dictionary):
		return _err("Beat 'camera' must be a dictionary with shot, subject and movement.")
	var camera: Dictionary = camera_value
	var shot := str(camera.get("shot", ""))
	if shot not in SHOTS:
		return _err("Invalid camera.shot '%s'. Valid: %s" % [shot, ", ".join(SHOTS)], SHOTS)
	var movement := str(camera.get("movement", ""))
	if movement not in CAMERA_MOVEMENTS:
		return _err("Invalid camera.movement '%s'. Valid: %s" % [movement, ", ".join(CAMERA_MOVEMENTS)], CAMERA_MOVEMENTS)
	var subject := str(camera.get("subject", ""))
	if subject.is_empty():
		return _err("camera.subject is required and must be an existing actor_id. Valid: %s" % ", ".join(actor_ids), actor_ids)
	if subject not in actor_ids:
		return _err(
			"Camera subject '%s' is not in the cast. Valid actor_ids: %s" % [subject, ", ".join(actor_ids)],
			actor_ids
		)
	if shot == "over_the_shoulder":
		var over_actor := str(camera.get("over_actor", ""))
		if over_actor.is_empty():
			return _err("camera.over_actor is required for over_the_shoulder. Valid actor_ids: %s" % ", ".join(actor_ids), actor_ids)
		if over_actor not in actor_ids:
			return _err(
				"camera.over_actor '%s' is not in the cast. Valid actor_ids: %s" % [over_actor, ", ".join(actor_ids)],
				actor_ids
			)
	elif camera.has("over_actor") and not str(camera.get("over_actor", "")).is_empty():
		var over_actor_any := str(camera.get("over_actor", ""))
		if over_actor_any not in actor_ids:
			return _err(
				"camera.over_actor '%s' is not in the cast. Valid actor_ids: %s" % [over_actor_any, ", ".join(actor_ids)],
				actor_ids
			)
	return _ok()


static func _normalise_actions(
	actions_value: Variant,
	actor_ids: Array,
	location: Dictionary,
	anchor_ids: Array
) -> Dictionary:
	if not (actions_value is Array):
		return _err("Beat 'actions' must be an array of action objects.")
	var out: Array = []
	for i in range((actions_value as Array).size()):
		var entry: Variant = (actions_value as Array)[i]
		if not (entry is Dictionary):
			return _err("Action %d must be an object." % i)
		var action_dict: Dictionary = entry
		var actor_id := str(action_dict.get("actor_id", "")).strip_edges()
		if actor_id not in actor_ids:
			return _err(
				"Action %d references unknown actor_id '%s'. Valid actor_ids: %s" % [i, actor_id, ", ".join(actor_ids)],
				actor_ids
			)
		var action_name := str(action_dict.get("action", "")).strip_edges()
		if action_name not in HumanoidActions.ACTION_NAMES:
			return _err(
				"Action %d has invalid action '%s'. Valid actions: %s" % [i, action_name, ", ".join(HumanoidActions.ACTION_NAMES)],
				HumanoidActions.ACTION_NAMES
			)
		var clean := {"actor_id": actor_id, "action": action_name}
		if action_dict.has("target_anchor"):
			var target_id := str(action_dict.get("target_anchor", "")).strip_edges()
			var anchor := _find_anchor(location, target_id)
			if anchor.is_empty():
				return _err(
					"Action %d target_anchor '%s' does not exist. Valid anchor_ids: %s" % [i, target_id, ", ".join(anchor_ids)],
					anchor_ids
				)
			var supported: Array = anchor.get("supported_actions", []) if anchor.get("supported_actions", []) is Array else []
			if action_name not in supported:
				return _err(
					"Action '%s' is not supported by anchor '%s'. Supported actions: %s" % [
						action_name, target_id, ", ".join(supported)
					],
					supported
				)
			clean["target_anchor"] = target_id
		if action_dict.has("look_at"):
			var look_value := str(action_dict.get("look_at", ""))
			var look_res := AnchorSystem.new(location).validate_look_at(look_value, actor_ids)
			if not bool(look_res.get("ok", false)):
				return look_res
			clean["look_at"] = look_value
		if action_dict.has("expression"):
			var expression := str(action_dict.get("expression", "")).strip_edges()
			if expression not in EXPRESSIONS:
				return _err(
					"Invalid expression '%s'. Valid: %s" % [expression, ", ".join(EXPRESSIONS)],
					EXPRESSIONS
				)
			clean["expression"] = expression
		out.append(clean)
	return {"ok": true, "error": "", "valid_values": [], "actions": out}


# ── Small helpers ────────────────────────────────────────────────────────

static func _resolve_location(location_dict: Dictionary, location_id: String) -> Dictionary:
	if location_dict.is_empty():
		return {}
	if location_dict.has("id") and location_dict.has("anchors"):
		return location_dict if str(location_dict.get("id", "")) == location_id else {}
	if location_dict.get("locations", null) is Dictionary:
		var map: Dictionary = location_dict["locations"]
		if map.get(location_id, null) is Dictionary:
			return map[location_id]
	var direct: Variant = location_dict.get(location_id, null)
	if direct is Dictionary and (direct as Dictionary).has("anchors"):
		return direct
	return {}


static func _location_ids(location_dict: Dictionary) -> Array:
	if location_dict.is_empty():
		return []
	if location_dict.has("id") and location_dict.has("anchors"):
		return [str(location_dict.get("id", ""))]
	if location_dict.get("locations", null) is Dictionary:
		return (location_dict["locations"] as Dictionary).keys()
	var ids: Array = []
	for key in location_dict.keys():
		var val: Variant = location_dict[key]
		if val is Dictionary and (val as Dictionary).has("anchors"):
			ids.append(str(key))
	return ids


static func _anchor_ids(location: Dictionary) -> Array:
	var ids: Array = []
	if location.get("anchors", []) is Array:
		for anchor in location["anchors"]:
			if anchor is Dictionary:
				ids.append(str(anchor.get("id", "")))
	return ids


static func _walkable_anchor_ids(location: Dictionary) -> Array:
	var ids: Array = []
	if location.get("anchors", []) is Array:
		for anchor in location["anchors"]:
			if anchor is Dictionary and AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
				ids.append(str(anchor.get("id", "")))
	return ids


static func _find_anchor(location: Dictionary, anchor_id: String) -> Dictionary:
	if location.get("anchors", []) is Array:
		for anchor in location["anchors"]:
			if anchor is Dictionary and str(anchor.get("id", "")) == anchor_id:
				return anchor
	return {}


static func _beat_ids(project: Dictionary) -> Array:
	var ids: Array = []
	var beats: Variant = project.get("beats", [])
	if beats is Array:
		for beat in beats:
			if beat is Dictionary:
				ids.append(str(beat.get("id", "")))
	return ids


static func _actor_ids_from_cast(cast: Array) -> Array:
	var ids: Array = []
	for entry in cast:
		if entry is Dictionary:
			var aid := str(entry.get("actor_id", ""))
			if not aid.is_empty() and aid not in ids:
				ids.append(aid)
	return ids


static func _default_camera(actor_ids: Array) -> Dictionary:
	var subject := str(actor_ids[0]) if not actor_ids.is_empty() else ""
	return {"shot": "wide", "subject": subject, "movement": "static"}


static func _next_beat_id(beats: Array) -> String:
	var max_num := 0
	var pattern := RegEx.new()
	pattern.compile("^beat_([0-9]+)$")
	for beat in beats:
		if not (beat is Dictionary):
			continue
		var m := pattern.search(str(beat.get("id", "")))
		if m != null:
			max_num = maxi(max_num, int(m.get_string(1)))
	return "beat_%02d" % (max_num + 1)


static func _normalise_occupancy(occupancy: Dictionary) -> Dictionary:
	var src: Variant = occupancy
	if occupancy.get("occupancy", null) is Dictionary:
		src = occupancy["occupancy"]
	if not (src is Dictionary):
		return {}
	var out: Dictionary = {}
	for key in (src as Dictionary).keys():
		var val: Variant = (src as Dictionary)[key]
		var label := ""
		if val is Dictionary:
			label = str((val as Dictionary).get("occupied_by", (val as Dictionary).get("actor_id", "")))
		elif val is Array:
			var parts: Array[String] = []
			for item in val:
				parts.append(str(item))
			label = ",".join(parts)
		else:
			label = str(val)
		if not label.is_empty():
			out[str(key)] = label
	return out


static func _is_number(value: Variant) -> bool:
	if value == null:
		return false
	var t := typeof(value)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		return is_finite(float(value))
	return false


static func _as_int(value: Variant) -> Variant:
	if value is int:
		return value
	if value is float and is_finite(value) and is_equal_approx(float(value), floor(float(value))):
		return int(value)
	return null


static func _ok() -> Dictionary:
	return {"ok": true, "error": "", "valid_values": []}


static func _err(message: String, valid_values: Array = []) -> Dictionary:
	return {"ok": false, "error": message, "valid_values": valid_values.duplicate()}

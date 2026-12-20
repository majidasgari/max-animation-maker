class_name BeatTimeline
extends RefCounted
## Pure screenplay timeline operations on the studio project dictionary.
## All state mutations are validated here before being applied through the CommandBus.

const SHOTS := ["wide", "medium", "close_up", "over_the_shoulder", "two_shot"]
const CAMERA_MOVEMENTS := ["static", "slow_dolly_in", "slow_dolly_out", "pan"]
const EXPRESSIONS := ["neutral", "happy", "sad", "angry", "surprised", "serious"]
const LIGHTING_PRESETS := ["morning", "sunset", "night"]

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
		beat_parts.append(
			"%s '%s' %.1fs %s/%d actions" % [
				str(beat.get("id", "?")),
				title if not title.is_empty() else "(untitled)",
				float(beat.get("duration_sec", 0.0)),
				str(camera.get("shot", "?")),
				actions.size(),
			]
		)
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

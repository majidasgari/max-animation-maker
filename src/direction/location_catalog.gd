class_name LocationCatalog
extends RefCounted
## Discovers and validates landmark metadata under res://assets/starter_locations/.

const STARTER_ROOT := "res://assets/starter_locations/"
const USER_ROOT := "user://locations/"
const ANCHORS_ROOT := "user://locations/anchors/"
const SCHEMA_VERSION := "1.0"
const ANCHOR_KINDS := ["doorway", "lean_surface", "sit", "stand", "look_target"]
const ALLOWED_LICENSES := ["CC0-1.0", "MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause"]
const REQUIRED_TOP_KEYS := [
	"schema_version", "id", "name", "scene_path", "style", "license", "source",
	"lighting_presets", "anchors",
]

var _locations: Dictionary = {}
var _generated: Dictionary = {}
var _loaded: bool = false
var load_errors: Array[String] = []


func _init() -> void:
	refresh()


func refresh() -> void:
	_locations.clear()
	_generated.clear()
	load_errors.clear()
	_loaded = true
	_scan_root(STARTER_ROOT)
	_scan_root(USER_ROOT)


func _scan_root(root: String) -> void:
	var root_abs := ProjectSettings.globalize_path(root)
	if not DirAccess.dir_exists_absolute(root_abs):
		return
	var dir := DirAccess.open(root)
	if dir == null:
		return
	dir.list_dir_begin()
	var slug := dir.get_next()
	while not slug.is_empty():
		if dir.current_is_dir() and not slug.begins_with(".") and slug != "anchors":
			var folder := root + slug + "/"
			var fdir := DirAccess.open(folder)
			if fdir != null:
				fdir.list_dir_begin()
				var fname := fdir.get_next()
				while not fname.is_empty():
					if not fdir.current_is_dir() and fname.ends_with(".location.json"):
						var path := folder + fname
						var parsed := _read_json(path)
						var val := validate_location(parsed)
						if bool(val.get("ok", false)):
							var lid := str(parsed.get("id", ""))
							if not _locations.has(lid):
								var merged := _merge_anchor_overlay(lid, parsed, path)
								_locations[lid] = merged
								_generated[lid] = str(parsed.get("scene_path", "")).begins_with("generated://")
						else:
							load_errors.append("%s: %s" % [path, str(val.get("error", ""))])
					fname = fdir.get_next()
				fdir.list_dir_end()
		slug = dir.get_next()
	dir.list_dir_end()


func _merge_anchor_overlay(location_id: String, location: Dictionary, source_path: String) -> Dictionary:
	var overlay := read_anchor_overlay(location_id)
	if overlay.is_empty():
		return location
	var merged := location.duplicate(true)
	var anchors: Array = merged.get("anchors", []) if merged.get("anchors", []) is Array else []
	var by_id: Dictionary = {}
	for i in range(anchors.size()):
		if anchors[i] is Dictionary:
			by_id[str(anchors[i].get("id", ""))] = i
	for anchor in overlay:
		if not (anchor is Dictionary):
			load_errors.append("%s: overlay anchor is not an object." % source_path)
			continue
		var anchor_id := str(anchor.get("id", ""))
		if anchor_id.is_empty():
			load_errors.append("%s: overlay anchor has an empty id." % source_path)
			continue
		if by_id.has(anchor_id):
			anchors[int(by_id[anchor_id])] = anchor
		else:
			by_id[anchor_id] = anchors.size()
			anchors.append(anchor)
	merged["anchors"] = anchors
	var validation := validate_location(merged)
	if not bool(validation.get("ok", false)):
		load_errors.append("%s: anchor overlay is invalid: %s" % [source_path, str(validation.get("error", ""))])
		return location
	return merged


func list_locations() -> Array[Dictionary]:
	_ensure_loaded()
	var ids := get_all_location_ids()
	var out: Array[Dictionary] = []
	for lid in ids:
		var loc: Dictionary = _locations[lid]
		out.append({
			"id": str(loc.get("id", lid)),
			"name": str(loc.get("name", "")),
			"style": str(loc.get("style", "")),
			"lighting_presets": (loc.get("lighting_presets", []) as Array).duplicate(),
			"anchor_count": (loc.get("anchors", []) as Array).size(),
			"generated": bool(_generated.get(lid, false)),
		})
	return out


func get_location(location_id: String) -> Dictionary:
	_ensure_loaded()
	if _locations.has(location_id):
		return (_locations[location_id] as Dictionary).duplicate(true)
	return {}


func get_all_location_ids() -> Array:
	_ensure_loaded()
	var ids: Array = _locations.keys()
	ids.sort()
	return ids


func has_location(location_id: String) -> bool:
	_ensure_loaded()
	return _locations.has(location_id)


func validate_location(dict: Dictionary) -> Dictionary:
	if dict.is_empty():
		return _err("Location metadata is empty.")
	for key in REQUIRED_TOP_KEYS:
		if not dict.has(key):
			return _err("Location is missing required key '%s'." % key)
	if str(dict.get("schema_version", "")) != SCHEMA_VERSION:
		return _err("Unsupported location schema_version (expected '%s')." % SCHEMA_VERSION, [SCHEMA_VERSION])
	for key in ["id", "name", "scene_path", "style", "license", "source"]:
		if not (dict.get(key) is String) or str(dict.get(key, "")).strip_edges().is_empty():
			return _err("Location field '%s' must be a non-empty string." % key)
	var scene_path := str(dict.get("scene_path", ""))
	if scene_path.begins_with("generated://"):
		var slug := scene_path.substr("generated://".length())
		if not LayoutDSL.is_safe_id(slug):
			return _err("Generated location scene_path must be 'generated://<slug>' with a safe slug.")
		if not dict.has("layout") or not (dict.get("layout") is Dictionary):
			return _err("Generated locations require a valid Layout DSL 'layout' object.")
		var layout_validation := LayoutDSL.validate_layout(dict.get("layout", {}))
		if not bool(layout_validation.get("ok", false)):
			return _err(
				"Generated location layout is invalid: %s" % str(layout_validation.get("error", "")),
				layout_validation.get("valid_values", [])
			)
	elif not scene_path.begins_with("res://") or scene_path.contains(".."):
		return _err("Location scene_path must be a safe res:// path or generated://<slug>.")
	elif not ResourceLoader.exists(scene_path) and not FileAccess.file_exists(scene_path):
		return _err("Location scene_path does not exist: %s" % scene_path)
	var license := str(dict.get("license", ""))
	if license not in ALLOWED_LICENSES:
		return _err("Unsupported location license '%s'." % license, ALLOWED_LICENSES)
	if not (dict.get("lighting_presets") is Array):
		return _err("Location lighting_presets must be an array.")
	var presets := _string_array(dict.get("lighting_presets", []))
	if presets.is_empty():
		return _err("Location lighting_presets must not be empty.", BeatTimeline.LIGHTING_PRESETS)
	for preset in presets:
		if preset not in BeatTimeline.LIGHTING_PRESETS:
			return _err("Unknown lighting preset '%s'." % preset, BeatTimeline.LIGHTING_PRESETS)
	if not (dict.get("anchors") is Array):
		return _err("Location anchors must be an array.")
	var anchors: Array = dict.get("anchors", [])
	if anchors.is_empty():
		return _err("Location must define at least one semantic anchor.")
	var seen_ids: Dictionary = {}
	for i in range(anchors.size()):
		if not (anchors[i] is Dictionary):
			return _err("Anchor %d must be an object." % i)
		var anchor: Dictionary = anchors[i]
		for key in ["id", "label", "kind", "position", "forward", "supported_actions"]:
			if not anchor.has(key):
				return _err("Anchor %d is missing required key '%s'." % [i, key])
		var aid := str(anchor.get("id", "")).strip_edges()
		if aid.is_empty():
			return _err("Anchor %d has an empty id." % i)
		if seen_ids.has(aid):
			return _err("Duplicate anchor id '%s'." % aid)
		seen_ids[aid] = true
		if not (anchor.get("label") is String) or str(anchor.get("label", "")).strip_edges().is_empty():
			return _err("Anchor '%s' has an empty label." % aid)
		var kind := str(anchor.get("kind", ""))
		if kind not in ANCHOR_KINDS:
			return _err("Anchor '%s' has invalid kind '%s'." % [aid, kind], ANCHOR_KINDS)
		var pos: Variant = _vector3(anchor.get("position", null))
		if pos == null:
			return _err("Anchor '%s' position must be a 3-number array." % aid)
		var fwd: Variant = _vector3(anchor.get("forward", null))
		if fwd == null:
			return _err("Anchor '%s' forward must be a 3-number array." % aid)
		var fx := float(fwd[0])
		var fy := float(fwd[1])
		var fz := float(fwd[2])
		var horiz := sqrt(fx * fx + fz * fz)
		if absf(fy) > 0.01 or horiz < 0.98 or horiz > 1.02:
			return _err("Anchor '%s' forward must be a unit horizontal vector." % aid)
		if AnchorSystem.is_walkable_kind(kind) and absf(float(pos[1])) > 0.001:
			return _err("Walkable anchor '%s' must sit on the floor (position.y = 0)." % aid)
		if not (anchor.get("supported_actions") is Array):
			return _err("Anchor '%s' supported_actions must be an array." % aid)
		var actions := _string_array(anchor.get("supported_actions", []))
		if actions.is_empty():
			return _err("Anchor '%s' supported_actions must not be empty." % aid)
		var seen_actions: Dictionary = {}
		for action in actions:
			if action not in HumanoidActions.ACTION_NAMES:
				return _err("Anchor '%s' references unknown action '%s'." % [aid, action], HumanoidActions.ACTION_NAMES)
			if seen_actions.has(action):
				return _err("Anchor '%s' has duplicate supported action '%s'." % [aid, action])
			seen_actions[action] = true
		if kind == "look_target":
			if actions.size() != 1 or actions[0] != "look_at":
				return _err("look_target anchor '%s' must support exactly ['look_at']." % aid)
		if kind == "doorway":
			for required in ["enter", "exit", "walk_to", "stand"]:
				if required not in actions:
					return _err("doorway anchor '%s' must support '%s'." % [aid, required])
		if kind == "stand":
			for required in ["stand", "walk_to"]:
				if required not in actions:
					return _err("stand anchor '%s' must support '%s'." % [aid, required])
		if kind == "sit":
			for required in ["sit", "talk_seated", "stand_up", "walk_to"]:
				if required not in actions:
					return _err("sit anchor '%s' must support '%s'." % [aid, required])
			if anchor.has("seat_height"):
				if not _is_number(anchor.get("seat_height")) or float(anchor.get("seat_height")) <= 0.0:
					return _err("sit anchor '%s' seat_height must be a positive number." % aid)
		if kind == "lean_surface":
			for required in ["lean_back", "walk_to", "stand"]:
				if required not in actions:
					return _err("lean_surface anchor '%s' must support '%s'." % [aid, required])
			if anchor.has("contact_offset") and (not _is_number(anchor.get("contact_offset")) or float(anchor.get("contact_offset")) <= 0.0):
				return _err("lean_surface anchor '%s' contact_offset must be a positive number." % aid)
	return {"ok": true, "error": "", "valid_values": []}


func read_anchor_overlay(location_id: String) -> Array:
	if not _is_safe_overlay_id(location_id):
		return []
	var path := ANCHORS_ROOT + location_id + ".json"
	if not FileAccess.file_exists(path):
		return []
	var parsed: Variant = _read_json_value(path)
	if parsed is Array:
		return (parsed as Array).duplicate(true)
	if parsed is Dictionary and (parsed as Dictionary).get("anchors", null) is Array:
		return ((parsed as Dictionary).get("anchors") as Array).duplicate(true)
	return []


func save_anchor_overlay(location_id: String, anchors: Array) -> Dictionary:
	if not _is_safe_overlay_id(location_id):
		return {"ok": false, "error": "Unsafe location id for anchor overlay: %s" % location_id}
	var path := ANCHORS_ROOT + location_id + ".json"
	if anchors.is_empty():
		return delete_anchor_overlay(location_id)
	var serializer := ProjectSerializer.new()
	if not serializer.is_safe_path(path, PackedStringArray([USER_ROOT])):
		return {"ok": false, "error": "Anchor overlay path is outside user://locations/."}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ANCHORS_ROOT))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write anchor overlay: %s" % path}
	file.store_string(JSON.stringify({
		"schema_version": SCHEMA_VERSION,
		"location_id": location_id,
		"anchors": anchors,
	}, "\t"))
	file.close()
	return {"ok": true, "error": "", "path": path}


func delete_anchor_overlay(location_id: String) -> Dictionary:
	if not _is_safe_overlay_id(location_id):
		return {"ok": false, "error": "Unsafe location id for anchor overlay: %s" % location_id}
	var path := ANCHORS_ROOT + location_id + ".json"
	if FileAccess.file_exists(path):
		var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if err != OK:
			return {"ok": false, "error": "Could not remove anchor overlay: %s" % path}
	return {"ok": true, "error": ""}


func _is_safe_overlay_id(value: String) -> bool:
	if value.is_empty() or value.length() > 128:
		return false
	if value.contains("/") or value.contains("\\") or value.contains(".."):
		return false
	for i in range(value.length()):
		var c := value.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45
		if not ok:
			return false
	return true


func _read_json_value(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


func _ensure_loaded() -> void:
	if not _loaded:
		refresh()


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


func _vector3(value: Variant) -> Variant:
	if not (value is Array) or (value as Array).size() != 3:
		return null
	var out: Array = value
	for v in out:
		if not _is_number(v):
			return null
	return out


func _string_array(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for item in value:
			out.append(str(item))
	return out


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


func _err(message: String, valid_values: Array = []) -> Dictionary:
	return {"ok": false, "error": message, "valid_values": valid_values.duplicate()}

class_name AssetCache
extends RefCounted
## Permanent local library for generated cloud assets and motions (Phase 5).
##
## Layout:
##   user://library/index.json                     ({schema_version:"1.0", entries:{...}})
##   user://library/assets/<entry_id>/model.glb
##   user://library/motions/<entry_id>/motion.<ext>
##
## Entry lookup is deterministic: a short sha256 fingerprint over
## `kind|normalized query|style|auto_rig` becomes the entry id, so repeating the
## same request never calls a paid provider twice.

const ROOT := "user://library/"
const INDEX_PATH := "user://library/index.json"
const SCHEMA_VERSION := "1.0"
const KINDS := ["prop", "character", "motion"]
const FINGERPRINT_LENGTH := 16

var _index: Dictionary = {}
var _loaded: bool = false
var _serializer: ProjectSerializer = ProjectSerializer.new()


func load_index() -> Dictionary:
	_index = {"schema_version": SCHEMA_VERSION, "entries": {}}
	if FileAccess.file_exists(INDEX_PATH):
		if _serializer.is_safe_path(INDEX_PATH, PackedStringArray([ROOT])):
			var file := FileAccess.open(INDEX_PATH, FileAccess.READ)
			if file != null:
				var parsed: Variant = JSON.parse_string(file.get_as_text())
				file.close()
				if parsed is Dictionary:
					var entries_value: Variant = (parsed as Dictionary).get("entries", {})
					if entries_value is Dictionary:
						for key in (entries_value as Dictionary).keys():
							var entry_value: Variant = (entries_value as Dictionary)[key]
							if not (entry_value is Dictionary):
								continue
							var entry_id := str(key)
							if not is_safe_id(entry_id):
								continue
							var entry: Dictionary = (entry_value as Dictionary).duplicate(true)
							entry["id"] = entry_id
							if not _entry_is_safe(entry):
								continue
							_index["entries"][entry_id] = entry
	_loaded = true
	return _index.duplicate(true)


func fingerprint(kind: String, query: String, options: Dictionary = {}) -> String:
	var kind_value := kind.strip_edges().to_lower()
	var query_value := query.strip_edges().to_lower()
	var style_value := str(options.get("style", "")).strip_edges().to_lower()
	var auto_rig := bool(options.get("auto_rig", false))
	var source := "%s|%s|%s|%s" % [kind_value, query_value, style_value, "true" if auto_rig else "false"]
	return source.sha256_text().substr(0, FINGERPRINT_LENGTH)


func entry_id_for(kind: String, query: String, options: Dictionary = {}) -> String:
	return fingerprint(kind, query, options)


func find_by_query(kind: String, query: String, options: Dictionary = {}) -> Dictionary:
	var entry_id := fingerprint(kind, query, options)
	var entry := get_entry(entry_id)
	if entry.is_empty():
		return {}
	if str(entry.get("kind", "")) != kind.strip_edges().to_lower():
		return {}
	return entry


func get_entry(entry_id: String) -> Dictionary:
	_ensure_loaded()
	if not is_safe_id(entry_id):
		return {}
	var entries: Dictionary = _index.get("entries", {})
	if not entries.has(entry_id):
		return {}
	var entry: Variant = entries[entry_id]
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}


func store_entry(entry: Dictionary) -> Dictionary:
	_ensure_loaded()
	var stored := _normalize_entry(entry)
	if stored.is_empty():
		return {"ok": false, "error": "Entry must contain a safe 'id' and a valid 'kind'."}
	if not _entry_path_is_safe(str(stored.get("path", ""))):
		return {"ok": false, "error": "Entry path must stay under user://library/."}
	if not entries_section_ready():
		return {"ok": false, "error": "Could not prepare the asset library index."}
	var entries: Dictionary = _index.get("entries", {})
	entries[str(stored.get("id", ""))] = stored.duplicate(true)
	_index["entries"] = entries
	var written := _write_index()
	if not bool(written.get("ok", false)):
		return written
	return stored.duplicate(true)


func mark_used(entry_id: String) -> Dictionary:
	_ensure_loaded()
	if not is_safe_id(entry_id):
		return {}
	var entries: Dictionary = _index.get("entries", {})
	if not entries.has(entry_id) or not (entries[entry_id] is Dictionary):
		return {}
	var entry: Dictionary = entries[entry_id]
	entry["usage_count"] = int(entry.get("usage_count", 0)) + 1
	entry["last_used_at"] = Time.get_datetime_string_from_system()
	entries[entry_id] = entry
	_index["entries"] = entries
	var written := _write_index()
	if not bool(written.get("ok", false)):
		return {}
	return (entry as Dictionary).duplicate(true)


func get_motion_library() -> Array:
	return list_entries("motion")


func list_entries(kind: String = "") -> Array:
	_ensure_loaded()
	var entries: Dictionary = _index.get("entries", {})
	var out: Array = []
	var wanted := kind.strip_edges().to_lower()
	for key in entries.keys():
		var entry_value: Variant = entries[key]
		if not (entry_value is Dictionary):
			continue
		if not wanted.is_empty() and str((entry_value as Dictionary).get("kind", "")) != wanted:
			continue
		out.append((entry_value as Dictionary).duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_created := str(a.get("created_at", ""))
		var b_created := str(b.get("created_at", ""))
		if a_created == b_created:
			return str(a.get("id", "")) < str(b.get("id", ""))
		return a_created < b_created
	)
	return out


func asset_file_path(entry_id: String) -> String:
	if not is_safe_id(entry_id):
		return ""
	return ROOT + "assets/" + entry_id + "/model.glb"


func motion_file_path(entry_id: String, extension: String) -> String:
	if not is_safe_id(entry_id):
		return ""
	var clean_ext := extension.strip_edges().to_lower().trim_prefix(".")
	if clean_ext not in ["bvh", "glb"]:
		return ""
	return ROOT + "motions/" + entry_id + "/motion." + clean_ext


func entry_directory(kind: String, entry_id: String) -> String:
	if not is_safe_id(entry_id):
		return ""
	var clean_kind := kind.strip_edges().to_lower()
	match clean_kind:
		"prop", "character":
			return ROOT + "assets/" + entry_id + "/"
		"motion":
			return ROOT + "motions/" + entry_id + "/"
	return ""


func entries_section_ready() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	if not _serializer.is_safe_path(ROOT, PackedStringArray([ROOT])):
		return false
	if not _index.has("entries") or not (_index.get("entries") is Dictionary):
		_index["entries"] = {}
	_index["schema_version"] = SCHEMA_VERSION
	return true


static func is_safe_id(value: String) -> bool:
	if value.is_empty() or value.length() > 128:
		return false
	for i in range(value.length()):
		var c := value.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45
		if not ok:
			return false
	return true


func _ensure_loaded() -> void:
	if not _loaded:
		load_index()


func _normalize_entry(entry: Dictionary) -> Dictionary:
	var entry_id := str(entry.get("id", "")).strip_edges()
	if not is_safe_id(entry_id):
		return {}
	var kind := str(entry.get("kind", "")).strip_edges().to_lower()
	if kind not in KINDS:
		return {}
	var now := Time.get_datetime_string_from_system()
	var created_at := str(entry.get("created_at", "")).strip_edges()
	if created_at.is_empty():
		created_at = now
	var bounding_box: Array = [0.0, 0.0, 0.0]
	var raw_box: Variant = entry.get("bounding_box", null)
	if raw_box is Array and (raw_box as Array).size() == 3:
		bounding_box = [
			_float_or_zero((raw_box as Array)[0]),
			_float_or_zero((raw_box as Array)[1]),
			_float_or_zero((raw_box as Array)[2]),
		]
	var metadata: Dictionary = {}
	if entry.get("metadata", null) is Dictionary:
		metadata = (entry.get("metadata") as Dictionary).duplicate(true)
	var stored: Dictionary = {
		"id": entry_id,
		"kind": kind,
		"name": str(entry.get("name", entry_id)),
		"query": str(entry.get("query", "")),
		"provider": str(entry.get("provider", "")),
		"style": str(entry.get("style", "")),
		"license": str(entry.get("license", "")),
		"source": str(entry.get("source", "")),
		"path": str(entry.get("path", "")),
		"format": str(entry.get("format", "")),
		"bounding_box": bounding_box,
		"metadata": metadata,
		"cost_usd": maxf(_float_or_zero(entry.get("cost_usd", 0.0)), 0.0),
		"created_at": created_at,
		"usage_count": maxi(int(entry.get("usage_count", 0)), 0),
		"last_used_at": str(entry.get("last_used_at", "")),
	}
	# Preserve extra metadata fields such as auto_rig without weakening the core schema.
	for key in entry.keys():
		if not stored.has(key):
			stored[key] = entry[key]
	return stored


func _entry_is_safe(entry: Dictionary) -> bool:
	var kind := str(entry.get("kind", "")).strip_edges().to_lower()
	if kind not in KINDS:
		return false
	var path := str(entry.get("path", ""))
	if not path.is_empty() and not _entry_path_is_safe(path):
		return false
	return true


func _entry_path_is_safe(path: String) -> bool:
	if path.is_empty():
		return true
	return _serializer.is_safe_path(path, PackedStringArray([ROOT]))


func _write_index() -> Dictionary:
	if not entries_section_ready():
		return {"ok": false, "error": "Could not prepare the asset library index."}
	var temp_path := INDEX_PATH + ".tmp"
	var text := JSON.stringify(_index, "\t")
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write temporary library index."}
	file.store_string(text)
	file.close()
	var rename_err := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temp_path),
		ProjectSettings.globalize_path(INDEX_PATH)
	)
	if rename_err != OK:
		if FileAccess.file_exists(temp_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
		return {"ok": false, "error": "Could not atomically replace user://library/index.json (code %d)." % rename_err}
	return {"ok": true, "error": ""}


func _float_or_zero(value: Variant) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and str(value).strip_edges().is_valid_float():
		return float(str(value))
	return 0.0

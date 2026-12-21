class_name ProjectSerializer
extends RefCounted
## Validates and serializes *.studio.json and *.char.json with path-traversal protection.

const SUPPORTED_SCHEMA_VERSION := "1.0"
const SUPPORTED_ENGINES := ["humanizer", "vrm", "glb"]


func is_safe_path(path: String, allowed_roots: PackedStringArray = PackedStringArray()) -> bool:
	if path.is_empty():
		return false
	if path.contains("\u0000") or path.contains("\\"):
		return false

	var normalized := path.simplify_path()
	for segment in normalized.split("/"):
		if segment == "..":
			return false

	if allowed_roots.is_empty():
		return true

	var abs_target := _resolve_path(normalized)
	for raw_root in allowed_roots:
		var abs_root := _resolve_path(raw_root.simplify_path())
		if abs_root.is_empty():
			continue
		if not abs_root.ends_with("/"):
			abs_root += "/"
		if abs_target == abs_root.trim_suffix("/") or abs_target.begins_with(abs_root):
			return true
	return false


static func is_safe_process_argument(value: String) -> bool:
	# Paths/text handed to OS.execute* on this Godot build are parsed by the
	# host command runner. Reject shell metacharacters that could break out of
	# the argument quoting or start command substitution.
	if value.contains("\u0000"):
		return false
	var forbidden := ["\"", "'", "`", "$", ";", "|", "&", "<", ">", "(", ")", "{", "}", "[", "]", "*", "?", "!", "#", "~", "\n", "\r"]
	for token in forbidden:
		if value.contains(token):
			return false
	return true


func _resolve_path(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p).simplify_path()
	return p.simplify_path()


func create_default_project(project_name: String = "Untitled Studio Project") -> Dictionary:
	return {
		"schema_version": SUPPORTED_SCHEMA_VERSION,
		"project_name": project_name,
		"fps": 30,
		"resolution": [1280, 720],
		"location_id": "",
		"lighting_preset": "studio_default",
		"cast": [],
		"beats": [],
		"music": {"asset": "", "volume": 0.35},
	}


func validate_project_dict(data: Dictionary) -> Dictionary:
	if str(data.get("schema_version", "")) != SUPPORTED_SCHEMA_VERSION:
		return {"ok": false, "error": "Unsupported or missing schema_version."}
	var pname := str(data.get("project_name", "")).strip_edges()
	if pname.is_empty():
		return {"ok": false, "error": "project_name must be a non-empty string."}

	var fps := int(data.get("fps", 0))
	if fps < 1 or fps > 120:
		return {"ok": false, "error": "fps must be between 1 and 120."}

	var res = data.get("resolution", null)
	if not (res is Array) or res.size() != 2 or int(res[0]) <= 0 or int(res[1]) <= 0:
		return {"ok": false, "error": "resolution must be a 2-element array of positive integers."}

	if not (data.get("cast", null) is Array):
		return {"ok": false, "error": "cast must be an Array."}
	if not (data.get("beats", null) is Array):
		return {"ok": false, "error": "beats must be an Array."}

	return {"ok": true, "error": ""}


func validate_character_recipe(data: Dictionary) -> Dictionary:
	if str(data.get("schema_version", "")) != SUPPORTED_SCHEMA_VERSION:
		return {"ok": false, "error": "Unsupported or missing schema_version."}
	if str(data.get("id", "")).strip_edges().is_empty():
		return {"ok": false, "error": "Character id must be a non-empty string."}
	if str(data.get("name", "")).strip_edges().is_empty():
		return {"ok": false, "error": "Character name must be a non-empty string."}
	var engine := str(data.get("engine", ""))
	if engine not in SUPPORTED_ENGINES:
		return {
			"ok": false,
			"error": "Unsupported engine '%s'. Valid: %s" % [engine, ", ".join(SUPPORTED_ENGINES)],
			"valid_values": SUPPORTED_ENGINES,
		}
	return {"ok": true, "error": ""}


func serialize_project(data: Dictionary) -> String:
	return JSON.stringify(data, "\t")


func deserialize_project(json_text: String) -> Dictionary:
	var parsed = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		return {"ok": false, "error": "Invalid JSON object.", "data": {}}
	var validation := validate_project_dict(parsed)
	if not bool(validation.get("ok", false)):
		return {"ok": false, "error": str(validation.get("error", "")), "data": {}}
	return {"ok": true, "error": "", "data": parsed}


func save_project_file(path: String, data: Dictionary, allowed_roots: PackedStringArray = PackedStringArray()) -> Dictionary:
	if not is_safe_path(path, allowed_roots):
		return {"ok": false, "error": "Rejected unsafe or out-of-bounds path: %s" % path}
	var validation := validate_project_dict(data)
	if not bool(validation.get("ok", false)):
		return validation

	var dir_path := path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(_resolve_path(dir_path))

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Failed to open file for writing: %s" % path}
	file.store_string(serialize_project(data))
	file.close()
	return {"ok": true, "error": "", "path": path}


func load_project_file(path: String, allowed_roots: PackedStringArray = PackedStringArray()) -> Dictionary:
	if not is_safe_path(path, allowed_roots):
		return {"ok": false, "error": "Rejected unsafe or out-of-bounds path: %s" % path, "data": {}}
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Project file not found: %s" % path, "data": {}}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Failed to open file for reading: %s" % path, "data": {}}
	var text := file.get_as_text()
	file.close()
	return deserialize_project(text)

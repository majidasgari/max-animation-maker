class_name AssetCatalog
extends RefCounted
## SQLite-backed local asset catalog wrapper (Phase 4).
## The database lives in user://catalog/library.sqlite and is initialized and
## queried through tools/catalog/catalog_cli.py using synchronous OS.execute.

const DB_PATH := "user://catalog/library.sqlite"
const CLI_PATH := "res://tools/catalog/catalog_cli.py"
const SEED_PATH := "res://assets/catalog/starter_catalog.json"

var last_error: String = ""
var _initialized: bool = false
var _init_result: Dictionary = {}


func ensure_initialized() -> Dictionary:
	if _initialized:
		return {"ok": true, "error": ""}
	_init_result = _run_cli("init", ["--seed", _resolve_seed_path()])
	_initialized = bool(_init_result.get("ok", false))
	if not bool(_init_result.get("ok", false)):
		last_error = str(_init_result.get("error", "Asset catalog initialization failed."))
	else:
		last_error = ""
	return {"ok": bool(_init_result.get("ok", false)), "error": last_error}


func search(query: String, filters: Dictionary = {}) -> Dictionary:
	var init_res := ensure_initialized()
	if not bool(init_res.get("ok", false)):
		return {"ok": false, "items": [], "error": str(init_res.get("error", ""))}
	var params: Dictionary = {"query": query}
	var style_value := str(filters.get("style", "")).strip_edges()
	if not style_value.is_empty():
		params["style"] = style_value
	if filters.has("max_size") and filters.get("max_size") != null:
		var max_size := float(filters.get("max_size", 0.0))
		if max_size > 0.0:
			params["max_size"] = max_size
	var category_value := str(filters.get("category", "")).strip_edges()
	if not category_value.is_empty():
		params["category"] = category_value
	var temp_path := "user://catalog/search_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var temp_abs := ProjectSettings.globalize_path(temp_path)
	DirAccess.make_dir_recursive_absolute(temp_abs.get_base_dir())
	var temp_file := FileAccess.open(temp_path, FileAccess.WRITE)
	if temp_file == null:
		return {"ok": false, "items": [], "error": "Could not write temporary catalog search file."}
	temp_file.store_string(JSON.stringify(params))
	temp_file.close()
	var result := _run_cli("search", ["--params-file", temp_abs])
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(temp_abs)
	if not bool(result.get("ok", false)):
		return {"ok": false, "items": [], "error": str(result.get("error", "Catalog search failed."))}
	var items: Array = result.get("items", []) if result.get("items", []) is Array else []
	return {"ok": true, "items": items, "error": ""}


@warning_ignore("native_method_override")
func get(asset_id: StringName) -> Variant:
	return _lookup_asset(str(asset_id))


func _get(property: StringName) -> Variant:
	# GDScript statically binds calls typed as AssetCatalog to the native
	# Object.get(). This virtual forwards missing property lookups to the
	# asset catalog, so `catalog.get("chair_simple")` works exactly like the
	# public API even from typed variables.
	var key := str(property)
	if key.begins_with("_"):
		return null
	return _lookup_asset(key)


func _lookup_asset(raw_id: String) -> Dictionary:
	var safe_id := raw_id.strip_edges()
	if safe_id.is_empty():
		return {"ok": false, "item": {}, "error": "Asset id is required."}
	if not _looks_like_asset_id(safe_id):
		return {"ok": false, "item": {}, "error": "Asset id contains unsupported characters."}
	var init_res := ensure_initialized()
	if not bool(init_res.get("ok", false)):
		return {"ok": false, "item": {}, "error": str(init_res.get("error", ""))}
	var result := _run_cli("get", ["--id", safe_id])
	if not bool(result.get("ok", false)):
		return {"ok": false, "item": {}, "error": str(result.get("error", "Asset not found.")), "valid_values": result.get("valid_values", [])}
	var item: Dictionary = result.get("item", {}) if result.get("item", null) is Dictionary else {}
	return {"ok": true, "item": item, "error": ""}


func _looks_like_asset_id(value: String) -> bool:
	if value.is_empty() or value.length() > 128:
		return false
	for i in range(value.length()):
		var c := value.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45
		if not ok:
			return false
	return true


func upsert(item: Dictionary) -> Dictionary:
	var init_res := ensure_initialized()
	if not bool(init_res.get("ok", false)):
		return {"ok": false, "error": str(init_res.get("error", "")), "item": {}}
	if str(item.get("id", "")).strip_edges().is_empty():
		return {"ok": false, "error": "Asset 'id' is required.", "item": {}}
	var temp_path := "user://catalog/upsert_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var temp_abs := ProjectSettings.globalize_path(temp_path)
	DirAccess.make_dir_recursive_absolute(temp_abs.get_base_dir())
	var temp_file := FileAccess.open(temp_path, FileAccess.WRITE)
	if temp_file == null:
		return {"ok": false, "error": "Could not write temporary catalog upsert file.", "item": {}}
	temp_file.store_string(JSON.stringify(item))
	temp_file.close()
	var result := _run_cli("upsert", ["--json-file", temp_abs])
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(temp_abs)
	if not bool(result.get("ok", false)):
		return {"ok": false, "error": str(result.get("error", "Catalog upsert failed.")), "item": {}}
	var stored: Dictionary = result.get("item", {}) if result.get("item", null) is Dictionary else {}
	return {"ok": true, "error": "", "item": stored}


func get_all_metadata() -> Dictionary:
	var result := search("", {})
	if not bool(result.get("ok", false)):
		last_error = str(result.get("error", "Catalog metadata query failed."))
		return {}
	var out: Dictionary = {}
	for entry in result.get("items", []):
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		var asset_id := str(item.get("id", ""))
		if asset_id.is_empty():
			continue
		out[asset_id] = item.duplicate(true)
	return out


func _run_cli(subcommand: String, extra_args: Array) -> Dictionary:
	var cli_abs := _resolve_cli_path()
	if cli_abs.is_empty():
		return {"ok": false, "error": "Catalog CLI not found: %s" % CLI_PATH}
	var python := OS.get_environment("STUDIO_PYTHON").strip_edges()
	if python.is_empty():
		python = "python3"
	if not ProjectSerializer.is_safe_process_argument(python):
		return {"ok": false, "error": "STUDIO_PYTHON contains characters that are unsafe for the process runner."}
	var args := PackedStringArray([cli_abs, subcommand, "--db", _absolute(DB_PATH)])
	for arg in extra_args:
		args.append(str(arg))
	var output: Array = []
	var code := OS.execute(python, args, output, true)
	var text := ""
	for line in output:
		text += str(line)
	var parsed: Variant = _parse_output(text)
	if parsed is Dictionary:
		var result: Dictionary = parsed
		if not bool(result.get("ok", false)):
			last_error = str(result.get("error", "Catalog command failed."))
		return result
	if code != 0:
		return {
			"ok": false,
			"error": "Catalog CLI failed (exit %d) using Python '%s'. Install Python 3 or set STUDIO_PYTHON. %s" % [code, python, text.strip_edges()],
		}
	return {"ok": false, "error": "Catalog CLI returned invalid JSON using Python '%s'." % python}


func _parse_output(text: String) -> Variant:
	var stripped := text.strip_edges()
	if stripped.is_empty():
		return null
	var direct = JSON.parse_string(stripped)
	if direct is Dictionary:
		return direct
	for line in stripped.split("\n", false):
		var candidate: Variant = JSON.parse_string(str(line).strip_edges())
		if candidate is Dictionary:
			return candidate
	return null


func _resolve_cli_path() -> String:
	var exe_dir := OS.get_executable_path().get_base_dir()
	var candidates := [
		exe_dir.path_join("tools/catalog/catalog_cli.py"),
		exe_dir.path_join("catalog_cli.py"),
		_absolute(CLI_PATH),
	]
	for candidate in candidates:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


func _resolve_seed_path() -> String:
	var exe_dir := OS.get_executable_path().get_base_dir()
	var candidates := [
		exe_dir.path_join("assets/catalog/starter_catalog.json"),
		exe_dir.path_join("catalog/starter_catalog.json"),
		_absolute(SEED_PATH),
	]
	for candidate in candidates:
		if FileAccess.file_exists(candidate):
			return candidate
	return _absolute(SEED_PATH)


func _absolute(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path

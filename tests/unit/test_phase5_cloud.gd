extends SceneTree
## Phase 5 acceptance tests: optional cloud module disabled by default,
## Library-First + explicit cost confirmation, permanent asset cache,
## auto-rig BlendShapes warnings, text-to-motion + humanoid mapping, HTTP
## provider URL/response fixtures and headless UI instantiation.

const USER_LOCATIONS_ROOT := "user://locations/"
const USER_ANCHORS_ROOT := "user://locations/anchors/"
const USER_LIBRARY_ROOT := "user://library/"
const USER_LIBRARY_INDEX := "user://library/index.json"
const CLOUD_CACHE_ROOT := "user://cloud_cache/"
const CATALOG_DB := "user://catalog/library.sqlite"
const SETTINGS_PATH := "user://studio_settings.cfg"


class FakeCloudProvider extends CloudAssetProvider:
	var enabled: bool = true
	var glb_path: String = ""
	var bvh_path: String = ""
	var prop_cost: float = 0.05
	var motion_cost: float = 0.02
	var has_blendshapes: Variant = true
	var estimate_prop_calls: int = 0
	var generate_prop_calls: int = 0
	var estimate_motion_calls: int = 0
	var generate_motion_calls: int = 0
	var last_prop_options: Dictionary = {}
	var last_motion_options: Dictionary = {}

	func get_id() -> String:
		return "fake"

	func is_enabled() -> bool:
		return enabled

	func is_configured() -> bool:
		return true

	func get_config_errors() -> Array[String]:
		var errors: Array[String] = []
		return errors

	func estimate_prop_cost(_query: String, _options: Dictionary = {}) -> Dictionary:
		estimate_prop_calls += 1
		return {"ok": true, "estimated_usd": prop_cost, "currency": "USD", "source": "fake_estimate", "error": ""}

	func generate_prop(query: String, options: Dictionary = {}) -> Dictionary:
		generate_prop_calls += 1
		last_prop_options = options.duplicate(true)
		var metadata: Dictionary = {
			"name": query,
			"license": "CC0-1.0",
			"source": "fake-cloud-provider",
			"provider_id": "fake",
			"warnings": [],
		}
		if has_blendshapes != null:
			metadata["has_blendshapes"] = has_blendshapes
		return {
			"ok": true,
			"glb_path": glb_path,
			"format": "glb",
			"metadata": metadata,
			"cost_usd": prop_cost,
			"error": "",
		}

	func estimate_motion_cost(_prompt: String, _options: Dictionary = {}) -> Dictionary:
		estimate_motion_calls += 1
		return {"ok": true, "estimated_usd": motion_cost, "currency": "USD", "source": "fake_estimate", "error": ""}

	func generate_motion(_prompt: String, options: Dictionary = {}) -> Dictionary:
		generate_motion_calls += 1
		last_motion_options = options.duplicate(true)
		return {
			"ok": true,
			"motion_path": bvh_path,
			"format": "bvh",
			"metadata": {
				"license": "CC0-1.0",
				"source": "fake-cloud-provider",
				"provider_id": "fake",
				"warnings": [],
			},
			"cost_usd": motion_cost,
			"error": "",
		}


class FixtureHttpProvider extends CloudHttpProvider:
	var queued_responses: Array = []
	var requests: Array = []

	func _http_request_sync(
		method: int,
		url: String,
		headers: PackedStringArray,
		body: String,
		timeout_ms: int,
		max_bytes: int
	) -> Dictionary:
		requests.append({
			"method": method,
			"url": url,
			"headers": headers,
			"body": body,
			"timeout_ms": timeout_ms,
			"max_bytes": max_bytes,
		})
		if queued_responses.is_empty():
			return {"ok": false, "status": 0, "body": PackedByteArray(), "error": "No fixture response queued."}
		var response: Variant = queued_responses.pop_front()
		if response is Dictionary:
			return (response as Dictionary).duplicate(true)
		return {"ok": false, "status": 0, "body": PackedByteArray(), "error": "Invalid fixture response."}


var _core: StudioCore
var _engine: CharacterEngine
var _director: StageDirector
var _stage: Node3D
var _provider: FakeCloudProvider
var _run_token: String = ""
var _temp_dir: String = ""
var _fake_glb_path: String = ""
var _fake_bvh_path: String = ""
var _room1_id: String = ""
var _room2_id: String = ""
var _candelabra_query: String = ""
var _candelabra_id: String = ""
var _cleaned: bool = false

var _created_locations: Array = []
var _created_cloud_files: Array = []

var _settings_existed: bool = false
var _settings_bytes: PackedByteArray = PackedByteArray()
var _catalog_db_existed: bool = false
var _catalog_db_bytes: PackedByteArray = PackedByteArray()
var _catalog_root_existed: bool = false
var _library_existed: bool = false
var _library_index_existed: bool = false
var _library_index_bytes: PackedByteArray = PackedByteArray()
var _locations_root_existed: bool = false
var _cloud_cache_root_existed: bool = false


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	_run_token = "%d" % OS.get_process_id()
	_capture_user_state()
	CloudHttpProvider.new().save_settings({"enabled": false})
	_temp_dir = "user://phase5_test_%s/" % _run_token
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_temp_dir))
	_fake_glb_path = _temp_dir + "fake_prop.glb"
	_fake_bvh_path = _temp_dir + "fake_motion.bvh"
	if not _require(_make_test_glb(_fake_glb_path), "Could not build the small test GLB fixture"):
		return
	if not _require(_write_test_bvh(_fake_bvh_path), "Could not write the test BVH fixture"):
		return
	if not _test_cache_fingerprints():
		return
	_setup_director()
	if not _test_disabled_module():
		return
	if not await _test_ui_headless_disabled():
		return
	if not _test_cloud_http_provider():
		return
	if not _test_library_first_and_confirmation():
		return
	if not _test_cache_second_call_and_auto_rig():
		return
	if not _test_motion_library():
		return
	if not _test_mcp_routing():
		return
	if not await _test_ui_enabled_with_fake():
		return
	_cleanup_user_state()
	print("PASS: test_phase5_cloud")
	quit(0)


func _fail(message: String) -> void:
	_cleanup_user_state()
	push_error("FAIL: " + message)
	quit(1)


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame
		await physics_frame


func _setup_director() -> void:
	_core = StudioCore.new()
	_engine = CharacterEngine.new(_core)
	_director = StageDirector.new(_core, _engine)
	_stage = Node3D.new()
	root.add_child(_stage)
	_director.attach_stage_root(_stage)
	_director.asset_catalog.ensure_initialized()


func _capture_user_state() -> void:
	_settings_existed = FileAccess.file_exists(SETTINGS_PATH)
	if _settings_existed:
		_settings_bytes = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	_catalog_db_existed = FileAccess.file_exists(CATALOG_DB)
	if _catalog_db_existed:
		_catalog_db_bytes = FileAccess.get_file_as_bytes(CATALOG_DB)
	_catalog_root_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://catalog"))
	_library_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(USER_LIBRARY_ROOT))
	if _library_existed:
		_library_index_existed = FileAccess.file_exists(USER_LIBRARY_INDEX)
		if _library_index_existed:
			_library_index_bytes = FileAccess.get_file_as_bytes(USER_LIBRARY_INDEX)
	_locations_root_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(USER_LOCATIONS_ROOT))
	_cloud_cache_root_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(CLOUD_CACHE_ROOT))


func _cleanup_user_state() -> void:
	if _cleaned:
		return
	_cleaned = true
	for entry_variant in _created_locations:
		if not (entry_variant is Dictionary):
			continue
		var entry: Dictionary = entry_variant
		var location_id := str(entry.get("id", ""))
		var slug := str(entry.get("slug", ""))
		if not location_id.is_empty():
			var overlay_path := USER_ANCHORS_ROOT + location_id + ".json"
			if FileAccess.file_exists(overlay_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(overlay_path))
		if not slug.is_empty():
			var file_path := USER_LOCATIONS_ROOT + slug + "/" + slug + ".location.json"
			if FileAccess.file_exists(file_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))
			_remove_empty_dir(USER_LOCATIONS_ROOT + slug)
	if not _library_existed:
		_remove_tree(USER_LIBRARY_ROOT)
	else:
		var current_index := _read_json(USER_LIBRARY_INDEX)
		var entries: Dictionary = current_index.get("entries", {}) if current_index.get("entries", null) is Dictionary else {}
		for key in entries.keys():
			var entry_variant: Variant = entries[key]
			if not (entry_variant is Dictionary):
				continue
			var entry: Dictionary = entry_variant
			var provider_id := str(entry.get("provider", ""))
			var query := str(entry.get("query", ""))
			if provider_id == "fake" or query.contains(_run_token):
				var path := str(entry.get("path", ""))
				if not path.is_empty() and path.begins_with(USER_LIBRARY_ROOT):
					_remove_tree(path.get_base_dir())
		_restore_file(USER_LIBRARY_INDEX, _library_index_existed, _library_index_bytes)
		_remove_empty_dir(USER_LIBRARY_ROOT + "assets")
		_remove_empty_dir(USER_LIBRARY_ROOT + "motions")
	for file_path_variant in _created_cloud_files:
		var cloud_file := str(file_path_variant)
		if FileAccess.file_exists(cloud_file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(cloud_file))
		var cloud_parent := cloud_file.get_base_dir()
		if not cloud_parent.is_empty() and cloud_parent.begins_with(CLOUD_CACHE_ROOT):
			_remove_empty_dir(cloud_parent)
	if not _cloud_cache_root_existed:
		_remove_tree(CLOUD_CACHE_ROOT)
	else:
		_remove_empty_dir(CLOUD_CACHE_ROOT + "assets")
		_remove_empty_dir(CLOUD_CACHE_ROOT + "motions")
	if not _locations_root_existed:
		_remove_empty_dir(USER_LOCATIONS_ROOT + "anchors")
		_remove_empty_dir(USER_LOCATIONS_ROOT)
	if FileAccess.file_exists(CATALOG_DB):
		if _catalog_db_existed:
			var file := FileAccess.open(CATALOG_DB, FileAccess.WRITE)
			if file != null:
				file.store_buffer(_catalog_db_bytes)
				file.close()
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(CATALOG_DB))
	if not _catalog_root_existed:
		_remove_empty_dir("user://catalog")
	if not _temp_dir.is_empty():
		_remove_tree(_temp_dir)
	_restore_file(SETTINGS_PATH, _settings_existed, _settings_bytes)
	if _stage != null and is_instance_valid(_stage):
		_stage.queue_free()


func _restore_file(path: String, existed: bool, bytes: PackedByteArray) -> void:
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_buffer(bytes)
			file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _remove_tree(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(absolute)
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		if not name.begins_with("."):
			if dir.current_is_dir():
				_remove_tree(path + name + "/")
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + name))
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(absolute)


func _remove_empty_dir(path: String) -> void:
	if path.is_empty() or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	if dir.get_files().is_empty() and dir.get_directories().is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}


func _make_test_glb(path: String) -> bool:
	var node_root := Node3D.new()
	node_root.name = "CloudProbe"
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Box"
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.8, 0.4)
	mesh_instance.mesh = box
	node_root.add_child(mesh_instance)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var append_error := document.append_from_scene(node_root, state)
	var write_error := -1
	if append_error == OK:
		write_error = document.write_to_filesystem(state, ProjectSettings.globalize_path(path))
	node_root.free()
	return append_error == OK and write_error == OK and FileAccess.file_exists(path)


func _bvh_text() -> String:
	return "HIERARCHY\nROOT Hips\n{\n OFFSET 0 0 0\n CHANNELS 6 Xposition Yposition Zposition Zrotation Xrotation Yrotation\n JOINT Spine\n {\n  OFFSET 0 0.3 0\n  CHANNELS 3 Zrotation Xrotation Yrotation\n  JOINT Head\n  {\n   OFFSET 0 0.2 0\n   CHANNELS 3 Zrotation Xrotation Yrotation\n   End Site { OFFSET 0 0.1 0 }\n  }\n }\n}\nMOTION\nFrames: 3\nFrame Time: 0.0333333\n0 0 0 0 0 0 0 0 0 0 0 0\n0 0 0 0 5 0 0 2 0 0 1 0\n0 0 0 0 10 0 0 4 0 0 2 0\n"


func _write_test_bvh(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(_bvh_text())
	file.close()
	return FileAccess.file_exists(path)


func _json_response(payload: Dictionary) -> Dictionary:
	return {
		"ok": true,
		"status": 200,
		"body": JSON.stringify(payload).to_utf8_buffer(),
		"error": "",
	}


func _test_cache_fingerprints() -> bool:
	var cache := AssetCache.new()
	var first := cache.fingerprint("prop", "  Bronze Dragon Candelabra  ", {"style": "Stylized", "auto_rig": false})
	var second := cache.fingerprint("prop", "bronze dragon candelabra", {"style": "stylized"})
	if not _require(first == second and first.length() == AssetCache.FINGERPRINT_LENGTH, "AssetCache fingerprint must normalize kind/query/style/auto_rig"):
		return false
	if not _require(first != cache.fingerprint("character", "bronze dragon candelabra", {"style": "stylized"}), "Fingerprint must differ per kind"):
		return false
	if not _require(first != cache.fingerprint("prop", "bronze dragon candelabra", {"style": "stylized", "auto_rig": true}), "Fingerprint must differ when auto_rig changes"):
		return false
	var unsafe_path := cache.store_entry({
		"id": "phase5_unsafe_" + _run_token,
		"kind": "prop",
		"name": "Unsafe",
		"query": "unsafe",
		"path": "user://library/../escape.glb",
		"license": "CC0-1.0",
		"source": "test",
	})
	if not _require(str(unsafe_path.get("id", "")).is_empty() and not bool(unsafe_path.get("ok", true)), "AssetCache.store_entry must reject paths outside user://library/"):
		return false
	var unsafe_id := cache.store_entry({"id": "../bad", "kind": "prop", "name": "Bad", "path": ""})
	if not _require(str(unsafe_id.get("id", "")).is_empty(), "AssetCache.store_entry must reject unsafe entry ids"):
		return false
	print("  AssetCache fingerprint normalized/short sha256 + unsafe path rejection OK")
	return true


func _test_disabled_module() -> bool:
	var room1 := _build_simple_room("P5 Room One " + _run_token)
	if not _require(bool(room1.get("ok", false)), "Simple room 1 build failed: " + str(room1.get("error", ""))):
		return false
	var room2 := _build_simple_room("P5 Room Two " + _run_token)
	if not _require(bool(room2.get("ok", false)), "Simple room 2 build failed: " + str(room2.get("error", ""))):
		return false
	_room1_id = str(room1.get("location_id", ""))
	_room2_id = str(room2.get("location_id", ""))
	_created_locations.append({"id": _room1_id, "slug": str(room1.get("slug", ""))})
	_created_locations.append({"id": _room2_id, "slug": str(room2.get("slug", ""))})
	var setup := _director.setup_scene({"location_id": _room1_id}, "test")
	if not _require(bool(setup.get("ok", false)), "setup_scene for cloud test room failed: " + str(setup.get("error", ""))):
		return false
	if not _require(not _director.is_cloud_enabled(), "Default StageDirector must have the cloud module disabled"):
		return false
	if not _require(_director.get_cloud_provider() is CloudHttpProvider, "Default cloud provider must be CloudHttpProvider"):
		return false

	var blocked_asset := _director.create_cloud_asset({"query": "cloud only " + _run_token, "location_id": _room1_id}, "test")
	if not _require(
		not bool(blocked_asset.get("ok", true))
		and bool(blocked_asset.get("disabled", false))
		and str(blocked_asset.get("error", "")).contains("Cloud module is disabled"),
		"create_cloud_asset must fail clearly when the cloud module is disabled"
	):
		return false
	var blocked_motion := _director.generate_cloud_motion({"prompt": "disabled motion " + _run_token}, "test")
	if not _require(
		not bool(blocked_motion.get("ok", true))
		and bool(blocked_motion.get("disabled", false))
		and str(blocked_motion.get("error", "")).contains("Cloud module is disabled"),
		"generate_cloud_motion must fail clearly when the cloud module is disabled"
	):
		return false

	var local_before := _layout_props(_room1_id).size()
	var local_placed := _director.search_and_place_prop({
		"query": "crate",
		"location_id": _room1_id,
		"source": "local",
		"place": {"position": [-2.0, 1.0]},
	}, "test")
	if not _require(bool(local_placed.get("ok", false)), "Local search_and_place_prop must keep working while cloud is disabled: " + str(local_placed.get("error", ""))):
		return false
	if not _require(str(local_placed.get("placed", {}).get("asset", "")) == "crate", "Local prop placement must still choose the crate"):
		return false
	if not _require(_layout_props(_room1_id).size() == local_before + 1, "Local placement must still update the layout while cloud is disabled"):
		return false

	var disabled_fake := FakeCloudProvider.new()
	disabled_fake.enabled = false
	disabled_fake.glb_path = _fake_glb_path
	disabled_fake.bvh_path = _fake_bvh_path
	_director.set_cloud_provider(disabled_fake)
	var fake_blocked := _director.create_cloud_asset({"query": "provider off " + _run_token, "location_id": _room1_id}, "test")
	if not _require(not bool(fake_blocked.get("ok", true)) and bool(fake_blocked.get("disabled", false)), "Disabled injected provider must still be rejected before validation"):
		return false
	var fake_motion_blocked := _director.generate_cloud_motion({"prompt": "provider off " + _run_token}, "test")
	if not _require(not bool(fake_motion_blocked.get("ok", true)) and bool(fake_motion_blocked.get("disabled", false)), "Disabled motion provider must be rejected"):
		return false
	if not _require(
		disabled_fake.estimate_prop_calls == 0
		and disabled_fake.generate_prop_calls == 0
		and disabled_fake.estimate_motion_calls == 0
		and disabled_fake.generate_motion_calls == 0,
		"Disabled cloud paths must never call the provider"
	):
		return false
	print("  Disabled cloud module: clear errors, local placement intact, zero provider calls OK")
	return true


func _test_ui_headless_disabled() -> bool:
	var ui_core := StudioCore.new()
	var ui_engine := CharacterEngine.new(ui_core)
	var ui_director := StageDirector.new(ui_core, ui_engine)
	var ui_stage := Node3D.new()
	root.add_child(ui_stage)
	ui_director.attach_stage_root(ui_stage)
	if not _require(not ui_director.is_cloud_enabled(), "Fresh director must default to cloud disabled for UI"):
		return false
	var view_script: GDScript = load("res://src/ui/stage_viewport/stage_viewport.gd")
	var view = view_script.new()
	view.call("configure", ui_director)
	root.add_child(view)
	await _wait_frames(1)
	var cloud_button := view.get("_cloud_button") as Button
	var cloud_hint := view.get("_cloud_hint_label") as Label
	var cloud_prompt := view.get("_cloud_prompt_input") as LineEdit
	if not _require(cloud_button != null and cloud_button.disabled, "StageViewport cloud button must be disabled when the module is off"):
		return false
	if not _require(cloud_hint != null and cloud_hint.visible, "StageViewport must show a visible disabled-cloud guidance label"):
		return false
	if not _require(cloud_prompt != null and not cloud_prompt.editable, "StageViewport cloud prompt must be read-only when disabled"):
		return false
	root.remove_child(view)
	view.queue_free()
	await _wait_frames(1)

	var app_scene := load("res://src/ui/app_shell.tscn") as PackedScene
	var app := app_scene.instantiate()
	root.add_child(app)
	await _wait_frames(2)
	var cloud_check := app.get("_cloud_enabled_check") as CheckBox
	if not _require(cloud_check != null and not cloud_check.button_pressed, "AppShell cloud settings must default to disabled"):
		return false
	if not _require(app.get("_cloud_image_base_url_input") != null and app.get("_cloud_mesh_base_url_input") != null, "AppShell settings dialog must include cloud URL fields"):
		return false
	app.queue_free()
	ui_stage.queue_free()
	await _wait_frames(1)
	print("  Headless AppShell/StageViewport cloud UI instantiate cleanly and disable by default OK")
	return true


func _test_cloud_http_provider() -> bool:
	var defaults: Dictionary = CloudHttpProvider.DEFAULT_SETTINGS.duplicate(true)
	CloudHttpProvider.new().save_settings(defaults)
	var provider := CloudHttpProvider.new()
	if not _require(not provider.is_enabled(), "CloudHttpProvider must be disabled by default"):
		return false
	if not _require(not provider.is_configured(), "CloudHttpProvider without configuration must report is_configured() == false"):
		return false
	var errors := provider.get_config_errors()
	if not _require(_errors_contain(errors, "mesh_base_url") and _errors_contain(errors, "image_base_url"), "get_config_errors must name the missing cloud URLs"):
		return false
	var props_estimate := provider.estimate_prop_cost("anything")
	if not _require(
		bool(props_estimate.get("ok", false))
		and absf(float(props_estimate.get("estimated_usd", 0.0)) - 0.05) < 0.000001
		and str(props_estimate.get("currency", "")) == "USD"
		and str(props_estimate.get("source", "")) == "configured_estimate",
		"estimate_prop_cost must return the configured prop_cost_usd value"
	):
		return false
	var motion_estimate := provider.estimate_motion_cost("anything")
	if not _require(
		bool(motion_estimate.get("ok", false))
		and absf(float(motion_estimate.get("estimated_usd", 0.0)) - 0.02) < 0.000001
		and str(motion_estimate.get("source", "")) == "configured_estimate",
		"estimate_motion_cost must return the configured motion_cost_usd value"
	):
		return false

	var partial: Dictionary = defaults.duplicate(true)
	partial["enabled"] = true
	partial["image_base_url"] = "https://images.example.test/v1"
	partial["image_api_key"] = "dummy-image-key-should-not-leak"
	partial["image_model"] = "img-model"
	CloudHttpProvider.new().save_settings(partial)
	var partial_provider := CloudHttpProvider.new()
	if not _require(not partial_provider.is_configured(), "Partially configured cloud provider must not be considered configured"):
		return false
	var started_ms := Time.get_ticks_msec()
	var prop_error := partial_provider.generate_prop("unconfigured prop")
	var motion_error := partial_provider.generate_motion("unconfigured motion")
	var elapsed_ms := Time.get_ticks_msec() - started_ms
	if not _require(
		not bool(prop_error.get("ok", true))
		and not bool(motion_error.get("ok", true))
		and str(prop_error.get("error", "")).contains("not configured")
		and str(motion_error.get("error", "")).contains("not configured")
		and elapsed_ms < 3000,
		"Unconfigured estimate/generate paths must fail clearly without hanging"
	):
		return false
	if not _require(
		not str(prop_error.get("error", "")).contains("dummy-image-key-should-not-leak")
		and not str(motion_error.get("error", "")).contains("dummy-image-key-should-not-leak"),
		"Provider errors must never expose API keys"
	):
		return false

	var full: Dictionary = defaults.duplicate(true)
	full["enabled"] = true
	full["image_base_url"] = "https://images.example.test/v1"
	full["image_api_key"] = "dummy-image-key-secret"
	full["image_model"] = "img-model"
	full["mesh_base_url"] = "https://mesh.example.test/v1/generate"
	full["mesh_api_key"] = "dummy-mesh-key-secret"
	full["mesh_model"] = "mesh-model"
	full["rig_base_url"] = "https://rig.example.test/v1/rig"
	full["rig_api_key"] = "dummy-rig-key-secret"
	full["motion_base_url"] = "https://motion.example.test/v1/generate"
	full["motion_api_key"] = "dummy-motion-key-secret"
	full["motion_model"] = "motion-model"
	CloudHttpProvider.new().save_settings(full)
	var configured := CloudHttpProvider.new()
	if not _require(configured.is_configured(), "Fully configured CloudHttpProvider must report is_configured() == true"):
		return false
	if not _require(configured.get_motion_config_errors().is_empty(), "Fully configured motion endpoint must have no config errors"):
		return false

	var image_request := configured.build_image_request("bronze dragon candelabra")
	if not _require(
		bool(image_request.get("ok", false))
		and str(image_request.get("url", "")) == "https://images.example.test/v1/images/generations"
		and str(image_request.get("body", {}).get("model", "")) == "img-model"
		and str(image_request.get("body", {}).get("prompt", "")) == "bronze dragon candelabra"
		and str(image_request.get("body", {}).get("size", "")) == "1024x1024"
		and str(image_request.get("body", {}).get("response_format", "")) == "b64_json",
		"Image request URL/body contract mismatch"
	):
		return false
	var mesh_request := configured.build_mesh_request("aW1hZ2U=")
	if not _require(
		bool(mesh_request.get("ok", false))
		and str(mesh_request.get("url", "")) == "https://mesh.example.test/v1/generate"
		and str(mesh_request.get("body", {}).get("image_base64", "")) == "aW1hZ2U="
		and str(mesh_request.get("body", {}).get("format", "")) == "glb"
		and str(mesh_request.get("body", {}).get("model", "")) == "mesh-model",
		"Mesh request URL/body contract mismatch"
	):
		return false
	var rig_request := configured.build_rig_request("Z2xi")
	if not _require(
		bool(rig_request.get("ok", false))
		and str(rig_request.get("url", "")) == "https://rig.example.test/v1/rig"
		and str(rig_request.get("body", {}).get("glb_base64", "")) == "Z2xi"
		and str(rig_request.get("body", {}).get("target_profile", "")) == "SkeletonProfileHumanoid",
		"Rig request URL/body contract mismatch"
	):
		return false
	var motion_request := configured.build_motion_request("slow bow")
	if not _require(
		bool(motion_request.get("ok", false))
		and str(motion_request.get("url", "")) == "https://motion.example.test/v1/generate"
		and str(motion_request.get("body", {}).get("prompt", "")) == "slow bow"
		and str(motion_request.get("body", {}).get("model", "")) == "motion-model"
		and str(motion_request.get("body", {}).get("format", "")) == "glb",
		"Motion request URL/body contract mismatch"
	):
		return false

	var parsed_image := configured.parse_image_response({"data": [{"b64_json": "aGVsbG8="}]})
	if not _require(bool(parsed_image.get("ok", false)) and str(parsed_image.get("image_base64", "")) == "aGVsbG8=", "Image b64_json fixture parsing failed"):
		return false
	var parsed_image_url := configured.parse_image_response({"data": [{"url": "https://cdn.example.test/image.png"}]})
	if not _require(bool(parsed_image_url.get("ok", false)) and str(parsed_image_url.get("image_url", "")) == "https://cdn.example.test/image.png", "Image URL fixture parsing failed"):
		return false
	var parsed_mesh := configured.parse_mesh_response({"glb_base64": "Z2x0Zg=="})
	if not _require(bool(parsed_mesh.get("ok", false)) and str(parsed_mesh.get("glb_base64", "")) == "Z2x0Zg==", "Mesh glb_base64 fixture parsing failed"):
		return false
	var parsed_mesh_url := configured.parse_mesh_response({"data": {"glb_url": "https://cdn.example.test/model.glb"}})
	if not _require(bool(parsed_mesh_url.get("ok", false)) and str(parsed_mesh_url.get("glb_url", "")) == "https://cdn.example.test/model.glb", "Mesh glb_url fixture parsing failed"):
		return false
	var parsed_bad_mesh := configured.parse_mesh_response({"unexpected": true})
	if not _require(not bool(parsed_bad_mesh.get("ok", true)), "Mesh response without GLB payload must fail clearly"):
		return false
	var parsed_rig := configured.parse_rig_response({"glb_base64": "Z2x0Zg==", "has_blendshapes": false})
	if not _require(
		bool(parsed_rig.get("ok", false))
		and parsed_rig.get("has_blendshapes", null) == false,
		"Rig response has_blendshapes:false fixture parsing failed"
	):
		return false
	var parsed_motion := configured.parse_motion_response({"motion_base64": "YnZo", "format": "bvh"})
	if not _require(
		bool(parsed_motion.get("ok", false))
		and str(parsed_motion.get("format", "")) == "bvh"
		and str(parsed_motion.get("motion_base64", "")) == "YnZo",
		"Motion bvh fixture parsing failed"
	):
		return false
	var parsed_motion_url := configured.parse_motion_response({"motion_url": "https://cdn.example.test/motion.glb", "format": "glb"})
	if not _require(bool(parsed_motion_url.get("ok", false)) and str(parsed_motion_url.get("motion_url", "")) == "https://cdn.example.test/motion.glb", "Motion URL fixture parsing failed"):
		return false
	if not _require(CloudHttpProvider.is_allowed_url("https://api.example.test/x") and CloudHttpProvider.is_allowed_url("http://127.0.0.1:9000/x") and not CloudHttpProvider.is_allowed_url("http://api.example.test/x"), "Cloud URL policy must allow HTTPS/loopback and reject public HTTP"):
		return false
	if not _require(configured.decode_base64("aGVsbG8=").get("ok", false) and int(configured.decode_base64("aGVsbG8=").get("bytes", PackedByteArray()).size()) == 5, "Base64 decode helper must return the decoded bytes"):
		return false

	var fixture := FixtureHttpProvider.new()
	var glb_bytes := FileAccess.get_file_as_bytes(_fake_glb_path)
	fixture.queued_responses.append(_json_response({"data": [{"b64_json": Marshalls.raw_to_base64("fake-image-bytes".to_utf8_buffer())}]}))
	fixture.queued_responses.append(_json_response({"glb_base64": Marshalls.raw_to_base64(glb_bytes)}))
	fixture.queued_responses.append(_json_response({"glb_base64": Marshalls.raw_to_base64(glb_bytes), "has_blendshapes": false}))
	fixture.queued_responses.append(_json_response({"motion_base64": Marshalls.raw_to_base64(_bvh_text().to_utf8_buffer()), "format": "bvh"}))
	var fixture_prop := fixture.generate_prop("bronze dragon candelabra", {"auto_rig": true})
	if not _require(bool(fixture_prop.get("ok", false)), "Fixture HTTP prop pipeline failed: " + str(fixture_prop.get("error", ""))):
		return false
	var fixture_metadata: Dictionary = fixture_prop.get("metadata", {})
	if not _require(
		fixture_metadata.get("has_blendshapes", null) == false
		and _array_has_text(fixture_metadata.get("warnings", []), "BlendShapes")
		and str(fixture_metadata.get("license", "")) == "CC0-1.0"
		and FileAccess.file_exists(str(fixture_prop.get("glb_path", ""))),
		"Fixture auto-rig response must surface BlendShapes=false warnings and store a valid GLB"
	):
		return false
	_created_cloud_files.append(str(fixture_prop.get("glb_path", "")))
	var fixture_motion := fixture.generate_motion("slow bow", {"duration_sec": 2.5})
	if not _require(
		bool(fixture_motion.get("ok", false))
		and str(fixture_motion.get("format", "")) == "bvh"
		and FileAccess.file_exists(str(fixture_motion.get("motion_path", ""))),
		"Fixture HTTP motion pipeline failed: " + str(fixture_motion.get("error", ""))
	):
		return false
	_created_cloud_files.append(str(fixture_motion.get("motion_path", "")))
	if not _require(fixture.requests.size() == 4, "Image->Mesh->Rig->Motion pipeline must issue exactly four requests"):
		return false
	if not _require(
		str(fixture.requests[0].get("url", "")) == "https://images.example.test/v1/images/generations"
		and str(fixture.requests[1].get("url", "")) == "https://mesh.example.test/v1/generate"
		and str(fixture.requests[2].get("url", "")) == "https://rig.example.test/v1/rig"
		and str(fixture.requests[3].get("url", "")) == "https://motion.example.test/v1/generate",
		"Fixture pipeline must call the configured endpoints in order"
	):
		return false
	var mesh_body: Dictionary = JSON.parse_string(str(fixture.requests[1].get("body", "{}")))
	if not _require(str(mesh_body.get("image_base64", "")) == Marshalls.raw_to_base64("fake-image-bytes".to_utf8_buffer()), "Mesh request must receive the generated image base64"):
		return false
	CloudHttpProvider.new().save_settings(defaults)
	print("  CloudHttpProvider config errors, cost estimates, URL/response fixtures and full pipeline OK")
	return true


func _errors_contain(errors: Array[String], token: String) -> bool:
	for error in errors:
		if error.contains(token):
			return true
	return false


func _array_has_text(values: Variant, token: String) -> bool:
	if not (values is Array):
		return false
	for value in values:
		if str(value).contains(token):
			return true
	return false


func _test_library_first_and_confirmation() -> bool:
	_provider = FakeCloudProvider.new()
	_provider.glb_path = _fake_glb_path
	_provider.bvh_path = _fake_bvh_path
	_director.set_cloud_provider(_provider)
	if not _director.is_cloud_enabled():
		return _require(false, "Injected enabled provider must enable cloud paths")

	var before_local := _layout_props(_room1_id).size()
	var local := _director.create_cloud_asset({"query": "crate", "location_id": _room1_id}, "test")
	if not _require(
		bool(local.get("ok", false))
		and str(local.get("via", "")) == "local_catalog"
		and absf(float(local.get("cost_usd", -1.0))) < 0.000001
		and str(local.get("placed", {}).get("asset", "")) == "crate",
		"Library-First local catalog hit must place the local asset for free: " + str(local.get("error", ""))
	):
		return false
	if not _require(_provider.estimate_prop_calls == 0 and _provider.generate_prop_calls == 0, "Local catalog hit must not call the cloud provider"):
		return false
	if not _require(_layout_props(_room1_id).size() == before_local + 1, "Local catalog cloud request must place one prop"):
		return false

	_candelabra_query = "unique bronze dragon candelabra " + _run_token
	var props_before := _layout_props(_room1_id).size()
	var estimate_result := _director.create_cloud_asset({
		"query": _candelabra_query,
		"location_id": _room1_id,
		"style": "stylized",
	}, "test")
	if not _require(
		not bool(estimate_result.get("ok", true))
		and bool(estimate_result.get("needs_confirmation", false))
		and absf(float(estimate_result.get("estimated_cost_usd", 0.0)) - 0.05) < 0.000001
		and str(estimate_result.get("message", "")).contains("for confirmation resend with confirm_cost_usd"),
		"Unknown query without confirm_cost_usd must return needs_confirmation and estimated cost"
	):
		return false
	if not _require(_provider.estimate_prop_calls == 1 and _provider.generate_prop_calls == 0, "Unconfirmed request must call estimate once and never generate"):
		return false
	if not _require(_layout_props(_room1_id).size() == props_before, "Unconfirmed request must not modify the layout"):
		return false

	var wrong_confirm := _director.create_cloud_asset({
		"query": _candelabra_query,
		"location_id": _room1_id,
		"style": "stylized",
		"confirm_cost_usd": 0.04,
	}, "test")
	if not _require(not bool(wrong_confirm.get("ok", true)) and bool(wrong_confirm.get("needs_confirmation", false)) and _provider.generate_prop_calls == 0, "Wrong confirm_cost_usd must be rejected without generating"):
		return false
	if not _require(_provider.estimate_prop_calls == 2, "Wrong confirmation must re-estimate without generating"):
		return false

	var created := _director.create_cloud_asset({
		"query": _candelabra_query,
		"location_id": _room1_id,
		"style": "stylized",
		"confirm_cost_usd": 0.05,
	}, "test")
	if not _require(bool(created.get("ok", false)), "Confirmed cloud creation failed: " + str(created.get("error", ""))):
		return false
	if not _require(
		str(created.get("via", "")) == "cloud_created"
		and absf(float(created.get("cost_usd", 0.0)) - 0.05) < 0.000001
		and str(created.get("license", "")) == "CC0-1.0"
		and str(created.get("source", "")) == "fake-cloud-provider"
		and _provider.generate_prop_calls == 1
		and _provider.estimate_prop_calls == 3,
		"Confirmed request must generate exactly once with license/source/cost metadata"
	):
		return false
	_candelabra_id = str(created.get("entry_id", ""))
	if not _require(not _candelabra_id.is_empty(), "Cloud creation must return an entry_id"):
		return false
	if not _require(str(created.get("placed", {}).get("asset", "")) == _candelabra_id, "Cloud-created prop must be placed via the command pipeline"):
		return false
	if not _require(_layout_props(_room1_id).size() == props_before + 1, "Cloud-created prop must be persisted in the layout"):
		return false
	if not _require(_provider.last_prop_options.get("kind", "") == "prop" and _provider.last_prop_options.get("style", "") == "stylized" and _provider.last_prop_options.get("auto_rig", true) == false, "Provider must receive kind/style/auto_rig options"):
		return false
	var library_path := AssetCache.new().asset_file_path(_candelabra_id)
	if not _require(FileAccess.file_exists("user://library/assets/%s/model.glb" % _candelabra_id), "Generated GLB must be copied into user://library/assets/<entry_id>/model.glb"):
		return false
	if not _require(created.get("metadata", {}).get("has_blendshapes", null) == true, "Normal fake provider metadata must keep has_blendshapes=true"):
		return false
	var entry := _director.asset_cache.get_entry(_candelabra_id)
	if not _require(
		not entry.is_empty()
		and str(entry.get("kind", "")) == "prop"
		and str(entry.get("path", "")) == library_path
		and str(entry.get("license", "")) == "CC0-1.0"
		and str(entry.get("source", "")) == "fake-cloud-provider"
		and int(entry.get("usage_count", 0)) >= 1,
		"Asset cache entry must contain the permanent file path, license/source and usage count"
	):
		return false
	var bbox: Array = entry.get("bounding_box", [])
	if not _require(
		bbox.size() == 3
		and absf(float(bbox[0]) - 0.6) < 0.001
		and absf(float(bbox[1]) - 0.8) < 0.001
		and absf(float(bbox[2]) - 0.4) < 0.001,
		"Cloud asset bounding_box must come from the real GLB AABB"
	):
		return false
	var index := _read_json(USER_LIBRARY_INDEX)
	if not _require(
		str(index.get("schema_version", "")) == "1.0"
		and index.get("entries", null) is Dictionary
		and (index.get("entries") as Dictionary).has(_candelabra_id),
		"user://library/index.json must use schema_version 1.0 and contain the entry"
	):
		return false
	var catalog_get: Variant = _director.asset_catalog.get(_candelabra_id)
	if not _require(
		catalog_get is Dictionary
		and bool((catalog_get as Dictionary).get("ok", false))
		and str(((catalog_get as Dictionary).get("item", {}) as Dictionary).get("path", "")) == library_path
		and "cloud" in (((catalog_get as Dictionary).get("item", {}) as Dictionary).get("tags", []) as Array),
		"Cloud asset must be upserted into the SQLite catalog with the real path and cloud tag"
	):
		return false
	var history := _core.command_bus.get_history().get_undo_summary()
	if not _require(
		not history.is_empty() and str(history[history.size() - 1].get("command_name", "")) == "search_and_place_prop",
		"Cloud placement must flow through the CommandBus"
	):
		return false
	var props_after := _layout_props(_room1_id).size()
	var undo := _core.command_bus.undo()
	if not _require(bool(undo.get("ok", false)) and _layout_props(_room1_id).size() == props_after - 1, "Undo must remove the cloud prop from the location layout"):
		return false
	if not _require(FileAccess.file_exists(library_path), "Undo must keep the permanent cached GLB file"):
		return false
	var redo := _core.command_bus.redo()
	if not _require(bool(redo.get("ok", false)) and _layout_props(_room1_id).size() == props_after, "Redo must restore the cloud prop placement"):
		return false

	var calls_before_local_only := _provider.estimate_prop_calls
	var local_only := _director.create_cloud_asset({
		"query": "another unknown " + _run_token,
		"location_id": _room1_id,
		"source_mode": "local",
	}, "test")
	if not _require(not bool(local_only.get("ok", true)) and str(local_only.get("error", "")).contains("No local catalog or cached"), "source_mode:local must stop before any cloud provider call"):
		return false
	if not _require(_provider.estimate_prop_calls == calls_before_local_only, "source_mode:local must not estimate"):
		return false
	print("  Library-First local hit + needs_confirmation gate + persistent GLB/catalog/CommandBus Undo/Redo OK")
	return true


func _test_cache_second_call_and_auto_rig() -> bool:
	var room1_props_before := _layout_props(_room1_id).size()
	var setups := _director.setup_scene({"location_id": _room2_id}, "test")
	if not _require(bool(setups.get("ok", false)), "setup_scene for second layout failed: " + str(setups.get("error", ""))):
		return false
	var calls_before := _provider.generate_prop_calls
	var estimates_before := _provider.estimate_prop_calls
	var room2_before := _layout_props(_room2_id).size()
	var cached := _director.create_cloud_asset({
		"query": _candelabra_query,
		"location_id": _room2_id,
		"style": "stylized",
		"confirm_cost_usd": 0.05,
	}, "test")
	if not _require(
		bool(cached.get("ok", false))
		and str(cached.get("via", "")) == "cache"
		and str(cached.get("entry_id", "")) == _candelabra_id
		and absf(float(cached.get("cost_usd", -1.0))) < 0.000001,
		"Second identical query in a second layout must hit the permanent cache for free: " + str(cached.get("error", ""))
	):
		return false
	if not _require(
		_provider.generate_prop_calls == calls_before and _provider.estimate_prop_calls == estimates_before,
		"Cache hit must not call generate or estimate again"
	):
		return false
	if not _require(_layout_props(_room2_id).size() == room2_before + 1 and _layout_props(_room1_id).size() == room1_props_before, "Cache hit must place the prop in the second layout only"):
		return false
	var entry := _director.asset_cache.get_entry(_candelabra_id)
	if not _require(int(entry.get("usage_count", 0)) >= 2, "Cache hit must increment usage_count"):
		return false
	if not _require(FileAccess.file_exists(str(entry.get("path", ""))), "Cached file must still exist after the second call"):
		return false
	var fresh_cache := AssetCache.new()
	var fresh_found := fresh_cache.find_by_query("prop", _candelabra_query, {"style": "stylized", "auto_rig": false})
	if not _require(not fresh_found.is_empty() and str(fresh_found.get("id", "")) == _candelabra_id, "A fresh AssetCache must find the entry through index.json"):
		return false

	_provider.has_blendshapes = false
	var auto_rig_query := "winged stone gargoyle statue " + _run_token
	var auto_estimate := _director.create_cloud_asset({
		"query": auto_rig_query,
		"location_id": _room2_id,
		"style": "stylized",
		"auto_rig": true,
	}, "test")
	if not _require(not bool(auto_estimate.get("ok", true)) and bool(auto_estimate.get("needs_confirmation", false)), "Auto-rig request must still require cost confirmation"):
		return false
	var auto_created := _director.create_cloud_asset({
		"query": auto_rig_query,
		"location_id": _room2_id,
		"style": "stylized",
		"auto_rig": true,
		"confirm_cost_usd": 0.05,
	}, "test")
	if not _require(bool(auto_created.get("ok", false)), "Auto-rig cloud creation failed: " + str(auto_created.get("error", ""))):
		return false
	if not _require(
		auto_created.get("metadata", null) is Dictionary
		and (auto_created.get("metadata") as Dictionary).get("has_blendshapes", null) == false
		and _array_has_text(auto_created.get("warnings", []), "BlendShapes")
		and str(auto_created.get("message", "")).contains("BlendShapes"),
		"has_blendshapes:false must surface warnings, message and metadata flag"
	):
		return false
	if not _require(_provider.last_prop_options.get("auto_rig", false) == true, "Provider must receive auto_rig:true"):
		return false
	var auto_entry := _director.asset_cache.get_entry(str(auto_created.get("entry_id", "")))
	if not _require(
		not auto_entry.is_empty()
		and auto_entry.get("metadata", null) is Dictionary
		and (auto_entry.get("metadata") as Dictionary).get("has_blendshapes", null) == false,
		"Cached metadata must retain has_blendshapes:false"
	):
		return false
	_provider.has_blendshapes = true
	print("  Cache second call across layouts (zero new calls) + Auto-Rig BlendShapes warning OK")
	return true


func _test_motion_library() -> bool:
	var prompt := "slow ceremonial bow " + _run_token
	var estimate := _director.generate_cloud_motion({"prompt": prompt, "duration_sec": 2.5}, "test")
	if not _require(
		not bool(estimate.get("ok", true))
		and bool(estimate.get("needs_confirmation", false))
		and absf(float(estimate.get("estimated_cost_usd", 0.0)) - 0.02) < 0.000001
		and str(estimate.get("message", "")).contains("for confirmation resend with confirm_cost_usd"),
		"Motion request without confirm_cost_usd must return needs_confirmation"
	):
		return false
	if not _require(_provider.generate_motion_calls == 0 and _provider.estimate_motion_calls == 1, "Unconfirmed motion request must estimate once and not generate"):
		return false
	var wrong := _director.generate_cloud_motion({"prompt": prompt, "confirm_cost_usd": 0.01, "duration_sec": 2.5}, "test")
	if not _require(not bool(wrong.get("ok", true)) and bool(wrong.get("needs_confirmation", false)) and _provider.generate_motion_calls == 0, "Wrong motion confirm_cost_usd must be rejected"):
		return false
	var created := _director.generate_cloud_motion({"prompt": prompt, "confirm_cost_usd": 0.02, "duration_sec": 2.5, "name": "Ceremonial Bow"}, "test")
	if not _require(bool(created.get("ok", false)), "Confirmed motion generation failed: " + str(created.get("error", ""))):
		return false
	var motion_id := str(created.get("motion_id", ""))
	if not _require(
		not motion_id.is_empty()
		and str(created.get("via", "")) == "cloud_created"
		and str(created.get("format", "")) == "bvh"
		and (created.get("clips", []) as Array).size() == 1
		and str(created.get("license", "")) == "CC0-1.0"
		and _provider.generate_motion_calls == 1
		and _provider.last_motion_options.get("duration_sec", 0.0) == 2.5,
		"Motion generation must return mapped clips, format, license and cost metadata"
	):
		return false
	var motion_path := "user://library/motions/%s/motion.bvh" % motion_id
	if not _require(FileAccess.file_exists(motion_path), "Generated BVH must be stored under user://library/motions/<id>/motion.bvh"):
		return false
	var motion_entry := _director.asset_cache.get_entry(motion_id)
	if not _require(
		not motion_entry.is_empty()
		and str(motion_entry.get("kind", "")) == "motion"
		and str(motion_entry.get("format", "")) == "bvh"
		and str(motion_entry.get("path", "")) == motion_path,
		"Motion entry must be stored in the permanent library"
	):
		return false
	if not _require(_library_has_motion(motion_id), "AssetCache.get_motion_library must include the new motion"):
		return false
	var clip: Animation = (created.get("clips", []) as Array)[0]
	var track_paths := _animation_track_paths(clip)
	if not _require(
		track_paths.has("Skeleton3D:Hips")
		and track_paths.has("Skeleton3D:Spine")
		and track_paths.has("Skeleton3D:Head"),
		"BVH clip must map Hips/Spine/Head onto standard humanoid track paths"
	):
		return false
	var cached := _director.generate_cloud_motion({"prompt": prompt}, "test")
	if not _require(
		bool(cached.get("ok", false))
		and str(cached.get("via", "")) == "cache"
		and str(cached.get("motion_id", "")) == motion_id
		and absf(float(cached.get("cost_usd", -1.0))) < 0.000001
		and _provider.generate_motion_calls == 1,
		"Second identical motion prompt must hit the cache with no new generation"
	):
		return false
	var used_entry := _director.asset_cache.get_entry(motion_id)
	if not _require(int(used_entry.get("usage_count", 0)) >= 2, "Motion cache hit must increment usage_count"):
		return false

	var invalid_bvh := _temp_dir + "invalid_bvh.bvh"
	var invalid_text := "HIERARCHY\nROOT Joint_A\n{\n OFFSET 0 0 0\n CHANNELS 3 Zrotation Xrotation Yrotation\n JOINT Joint_B\n {\n  OFFSET 0 1 0\n  CHANNELS 3 Zrotation Xrotation Yrotation\n  End Site { OFFSET 0 0.5 0 }\n }\n}\nMOTION\nFrames: 2\nFrame Time: 0.0333333\n0 0 0 0 0 0\n10 0 0 5 0 0\n"
	var invalid_file := FileAccess.open(invalid_bvh, FileAccess.WRITE)
	if invalid_file == null:
		return _require(false, "Could not write the invalid BVH fixture")
	invalid_file.store_string(invalid_text)
	invalid_file.close()
	var mapped_invalid := MotionLibrary.new().map_to_humanoid({
		"id": "invalid_bvh",
		"kind": "motion",
		"name": "invalid",
		"path": invalid_bvh,
		"format": "bvh",
		"license": "CC0-1.0",
		"source": "test",
	})
	if not _require(
		not bool(mapped_invalid.get("ok", true))
		and str(mapped_invalid.get("error", "")).contains("Joint_A")
		and str(mapped_invalid.get("error", "")).contains("Joint_B"),
		"Unmappable BVH bones must fail with a clear error listing the available bone names"
	):
		return false

	var glb_entry := {
		"id": "glb_motion_probe",
		"kind": "motion",
		"name": "GLB motion probe",
		"path": "res://addons/humanizer/data/animations/animations.glb",
		"format": "glb",
		"license": "CC0-1.0",
		"source": "probe",
		"metadata": {},
	}
	var mapped_glb := MotionLibrary.new().map_to_humanoid(glb_entry)
	if not _require(bool(mapped_glb.get("ok", false)) and (mapped_glb.get("clips", []) as Array).size() >= 2, "GLB motion mapping must extract playable clips from AnimationPlayer: " + str(mapped_glb.get("error", ""))):
		return false
	var glb_has_hips := false
	for clip_variant in mapped_glb.get("clips", []):
		var animation: Animation = clip_variant
		for track_path in _animation_track_paths(animation):
			if track_path.contains(":Hips"):
				glb_has_hips = true
			if not _require(not track_path.contains("mixamorig"), "GLB bone tracks must be renamed to standard humanoid names"):
				return false
	if not _require(glb_has_hips, "GLB motion mapping must produce at least one Hips track"):
		return false
	print("  Text-to-motion cost gate + cache + BVH/GLB humanoid mapping and clear unmappable error OK")
	return true


func _library_has_motion(motion_id: String) -> bool:
	for entry in _director.asset_cache.get_motion_library():
		if entry is Dictionary and str(entry.get("id", "")) == motion_id:
			return true
	return false


func _animation_track_paths(animation: Animation) -> Array:
	var out: Array = []
	for track_index in range(animation.get_track_count()):
		out.append(str(animation.track_get_path(track_index)))
	return out


func _test_mcp_routing() -> bool:
	var guard := MCPSecurityGuard.new()
	var registry := MCPToolRegistry.new(_engine, guard, _director)
	if not _require(registry.get_all_mcp_tools().size() == 14 and registry.get_mcp_tools().size() == 9 and MCPSecurityGuard.ALLOWED_TOOLS.size() == 14, "Phase 5 must not add MCP tools (still 14 total / 9 legacy)"):
		return false
	var search_tool: Dictionary = {}
	for tool_variant in registry.get_all_mcp_tools():
		if tool_variant is Dictionary and str((tool_variant as Dictionary).get("name", "")) == "search_and_place_prop":
			search_tool = tool_variant
			break
	var tool_props: Dictionary = (search_tool.get("inputSchema", {}) as Dictionary).get("properties", {})
	if not _require(
		not search_tool.is_empty()
		and str(search_tool.get("description", "")).contains("cloud")
		and "cloud" in (tool_props.get("source", {}) as Dictionary).get("enum", [])
		and tool_props.has("confirm_cost_usd"),
		"search_and_place_prop schema/description must document source:cloud and confirm_cost_usd"
	):
		return false

	var generate_before := _provider.generate_prop_calls
	var estimate_before := _provider.estimate_prop_calls
	var local_mcp := registry.call_tool("search_and_place_prop", {
		"query": "stool",
		"location_id": _room2_id,
		"source": "local",
	}, "mcp")
	if not _require(bool(local_mcp.get("ok", false)), "Existing local MCP search_and_place_prop flow must stay intact: " + str(local_mcp.get("error", ""))):
		return false
	if not _require(_provider.generate_prop_calls == generate_before and _provider.estimate_prop_calls == estimate_before, "MCP source:local must not touch the cloud provider"):
		return false

	var mcp_query := "mcp cloud bust " + _run_token
	var mcp_estimate := registry.call_tool("search_and_place_prop", {
		"query": mcp_query,
		"location_id": _room2_id,
		"source": "cloud",
	}, "mcp")
	if not _require(
		not bool(mcp_estimate.get("ok", true))
		and bool(mcp_estimate.get("needs_confirmation", false))
		and _provider.generate_prop_calls == generate_before,
		"MCP source:cloud without confirm_cost_usd must route to create_cloud_asset and stop at confirmation"
	):
		return false
	if not _require(_provider.estimate_prop_calls == estimate_before + 1, "MCP cloud estimate must call provider.estimate_prop_cost once"):
		return false
	var mcp_created := registry.call_tool("search_and_place_prop", {
		"query": mcp_query,
		"location_id": _room2_id,
		"source": "cloud",
		"confirm_cost_usd": 0.05,
	}, "mcp")
	if not _require(
		bool(mcp_created.get("ok", false))
		and str(mcp_created.get("via", "")) == "cloud_created"
		and _provider.generate_prop_calls == generate_before + 1,
		"MCP source:cloud with the matching confirm_cost_usd must generate once: " + str(mcp_created.get("error", ""))
	):
		return false
	print("  MCP 14 tools unchanged + search_and_place_prop cloud routing with cost confirmation OK")
	return true


func _test_ui_enabled_with_fake() -> bool:
	var ui_core := StudioCore.new()
	var ui_engine := CharacterEngine.new(ui_core)
	var ui_director := StageDirector.new(ui_core, ui_engine)
	var fake := FakeCloudProvider.new()
	fake.glb_path = _fake_glb_path
	fake.bvh_path = _fake_bvh_path
	ui_director.set_cloud_provider(fake)
	var ui_stage := Node3D.new()
	root.add_child(ui_stage)
	ui_director.attach_stage_root(ui_stage)
	if not _require(ui_director.is_cloud_enabled(), "Injected fake must enable cloud UI"):
		return false
	var view_script: GDScript = load("res://src/ui/stage_viewport/stage_viewport.gd")
	var view = view_script.new()
	view.call("configure", ui_director)
	root.add_child(view)
	await _wait_frames(1)
	var cloud_button := view.get("_cloud_button") as Button
	var cloud_prompt := view.get("_cloud_prompt_input") as LineEdit
	var cloud_generate := view.get("_cloud_generate_button") as Button
	if not _require(
		cloud_button != null
		and not cloud_button.disabled
		and cloud_prompt != null
		and cloud_prompt.editable
		and cloud_generate != null
		and not cloud_generate.disabled,
		"StageViewport cloud controls must become enabled when the cloud module is on"
	):
		return false
	root.remove_child(view)
	view.queue_free()
	ui_stage.queue_free()
	await _wait_frames(1)
	print("  StageViewport cloud controls enable with an injected provider OK")
	return true


func _build_simple_room(display_name: String) -> Dictionary:
	return _director.build_room_layout({
		"name": display_name,
		"room_size": [6.0, 3.0, 5.0],
		"style": "stylized",
		"doors": [{"wall": "north", "offset": 0.5, "width": 1.0}],
		"windows": [{"wall": "east", "offset": 0.5, "width": 1.2}],
		"props": [],
	}, "test")


func _layout_props(location_id: String) -> Array:
	var location := _director.location_catalog.get_location(location_id)
	var layout: Variant = location.get("layout", null)
	if layout is Dictionary and (layout as Dictionary).get("props", null) is Array:
		return (layout as Dictionary).get("props")
	return []

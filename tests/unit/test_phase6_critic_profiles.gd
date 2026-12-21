extends SceneTree
## Phase 6 acceptance tests: Visual Critic snapshots/review loop, 15th MCP tool,
## performance profiles, VideoExporter profile lifecycle and final security hardening.

const SETTINGS_PATH := "user://studio_settings.cfg"
const RENDERS_ROOT := "user://renders/"
const CAFE := "loc_cozy_cafe_01"


class FakeLLM extends OpenAICompatibleLLMClient:
	var calls: Array = []
	var responses: Array = []
	var configured: bool = true

	func is_configured() -> bool:
		return configured

	func chat_completion(messages: Array, tools: Array = []) -> Dictionary:
		calls.append({"messages": messages.duplicate(true), "tools": tools.duplicate(true)})
		if responses.is_empty():
			return {"ok": true, "message": {"content": "{\"issues\":[],\"tool_calls\":[]}"}, "usage": {}}
		var response: Variant = responses.pop_front()
		if response is Dictionary:
			return (response as Dictionary).duplicate(true)
		return {"ok": false, "error": "Invalid fake LLM response."}


class FakeRegistry extends MCPToolRegistry:
	var calls: Array = []

	func _init() -> void:
		super._init()

	func call_tool(tool_name: String, arguments: Dictionary = {}, source: String = "mcp") -> Dictionary:
		calls.append({"name": tool_name, "arguments": arguments.duplicate(true), "source": source})
		return {"ok": true, "tool": tool_name, "arguments": arguments.duplicate(true)}


var _settings_existed: bool = false
var _settings_backup: PackedByteArray = PackedByteArray()
var _temp_files: Array[String] = []
var _cleaned: bool = false
var _run_token: String = ""


func _fail(message: String) -> void:
	push_error("FAIL: " + message)
	_cleanup()
	quit(1)


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true


func _init() -> void:
	call_deferred("_run_test")


func _cleanup() -> void:
	if _cleaned:
		return
	_cleaned = true
	for path in _temp_files:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if _settings_existed:
		var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
		if file != null:
			file.store_buffer(_settings_backup)
			file.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


func _run_test() -> void:
	_run_token = "%d_%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id()]
	_settings_existed = FileAccess.file_exists(SETTINGS_PATH)
	if _settings_existed:
		_settings_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	if not _test_snapshot_encoding_and_errors():
		return
	if not await _test_visual_critic_review():
		return
	if not _test_mcp_tools_and_schema_security():
		return
	if not _test_performance_profiles():
		return
	if not await _test_video_exporter_profile_restore():
		return
	if not await _test_security_hardening():
		return
	if not await _test_settings_ui():
		return
	print("PASS: test_phase6_critic_profiles")
	_cleanup()
	quit(0)


func _test_snapshot_encoding_and_errors() -> bool:
	var image := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.18, 0.42, 0.71, 1.0))
	var encoded := VisualCritic.encode_snapshot_image(image)
	if not _require(bool(encoded.get("ok", false)), "VisualCritic.encode_snapshot_image must encode a valid JPEG: " + str(encoded.get("error", ""))):
		return false
	if not _require(int(encoded.get("width", 0)) == 512 and int(encoded.get("height", 0)) == 288, "Snapshot dimensions must be 512x288"):
		return false
	if not _require(int(encoded.get("size_bytes", 0)) > 0 and int(encoded.get("size_bytes", 0)) <= VisualCritic.MAX_SNAPSHOT_BYTES, "Snapshot size must be positive and within the 512KB cap"):
		return false
	var raw := Marshalls.base64_to_raw(str(encoded.get("jpeg_base64", "")))
	if not _require(raw.size() == int(encoded.get("size_bytes", -1)) and raw.size() >= 4, "Snapshot base64 must decode to the reported byte size"):
		return false
	if not _require(int(raw[0]) == 0xFF and int(raw[1]) == 0xD8 and int(raw[2]) == 0xFF, "Snapshot payload must have a JPEG magic header"):
		return false
	var decoded := Image.new()
	if not _require(decoded.load_jpg_from_buffer(raw) == OK and decoded.get_size() == VisualCritic.SNAPSHOT_SIZE, "Encoded snapshot must decode as a 512x288 JPEG"):
		return false
	var empty_encoding := VisualCritic.encode_snapshot_image(Image.new())
	if not _require(not bool(empty_encoding.get("ok", true)), "Empty image encoding must fail clearly"):
		return false
	if DisplayServer.get_name() == "headless":
		var null_snapshot := VisualCritic.capture_snapshot(null)
		if not _require(not bool(null_snapshot.get("ok", true)) and str(null_snapshot.get("error", "")) == VisualCritic.SNAPSHOT_DISPLAY_ERROR, "Headless capture_snapshot must return the clear desktop-window error"):
			return false
		var viewport := SubViewport.new()
		var viewport_snapshot := VisualCritic.capture_snapshot(viewport)
		viewport.queue_free()
		if not _require(not bool(viewport_snapshot.get("ok", true)) and str(viewport_snapshot.get("error", "")) == VisualCritic.SNAPSHOT_DISPLAY_ERROR, "Headless capture_snapshot with a viewport must still fail clearly"):
			return false
	print("  VisualCritic 512x288 JPEG encoding, size cap and headless errors OK")
	return true


func _snapshot_from_color(color: Color) -> Dictionary:
	var image := Image.create(512, 288, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return VisualCritic.encode_snapshot_image(image)


func _test_visual_critic_review() -> bool:
	var snapshot_a := _snapshot_from_color(Color(0.2, 0.4, 0.8, 1.0))
	var snapshot_b := _snapshot_from_color(Color(0.8, 0.3, 0.1, 1.0))
	var context := {"scene_summary": "cafe medium shot", "beat_id": "beat_01", "camera": {"shot": "medium"}}
	var fake := FakeLLM.new()

	VisualCritic.save_settings(false, 2)
	var disabled := await VisualCritic.new().review(snapshot_a, context, fake, 2)
	if not _require(bool(disabled.get("ok", false)) and bool(disabled.get("skipped", false)) and str(disabled.get("reason", "")) == "disabled", "Disabled Visual Critic must be skipped"):
		return false
	if not _require(fake.calls.is_empty(), "Disabled Visual Critic must not call the LLM"):
		return false

	VisualCritic.save_settings(true, 2)
	fake.configured = false
	var unconfigured := await VisualCritic.new().review(snapshot_a, context, fake, 2)
	if not _require(not bool(unconfigured.get("ok", true)) and str(unconfigured.get("error", "")).contains("configured"), "Unconfigured LLM must return a clear error without crashing"):
		return false
	fake.configured = true

	var critic := VisualCritic.new()
	var registry := FakeRegistry.new()
	critic.configure(registry)
	critic.snapshot_provider = func() -> Dictionary:
		return snapshot_b
	fake.calls.clear()
	fake.responses = [
		{"ok": true, "message": {"content": JSON.stringify({
			"issues": [{"type": "bad_framing", "description": "Camera is too far away."}],
			"tool_calls": [{"name": "set_camera_shot", "arguments": {"beat_id": "beat_01", "shot": "close_up"}}],
		})}},
		{"ok": true, "message": {"content": JSON.stringify({"issues": [], "tool_calls": []})}},
	]
	var reviewed := await critic.review(snapshot_a, context, fake, 5)
	if not _require(bool(reviewed.get("ok", false)), "Visual Critic review failed: " + str(reviewed.get("error", ""))):
		return false
	if not _require(int(reviewed.get("rounds", 0)) == 2, "Visual Critic must clamp to at most 2 correction rounds"):
		return false
	if not _require((reviewed.get("applied", []) as Array).size() == 1, "Visual Critic must report one applied correction"):
		return false
	if not _require(registry.calls.size() == 1 and str(registry.calls[0].get("source", "")) == "visual_critic", "Visual Critic must apply tools through MCPToolRegistry.call_tool with source visual_critic"):
		return false
	if not _require(str(registry.calls[0].get("name", "")) == "set_camera_shot", "Visual Critic must apply the allowed tool from the response"):
		return false
	if not _require(fake.calls.size() == 2, "Visual Critic must call the LLM exactly twice for two rounds"):
		return false
	var first_tools: Array = fake.calls[0].get("tools", [])
	var tool_names: Array = []
	for tool in first_tools:
		if tool is Dictionary and tool.get("function", null) is Dictionary:
			tool_names.append(str((tool["function"] as Dictionary).get("name", "")))
	if not _require(tool_names.size() == 3 and "set_camera_shot" in tool_names and "add_or_update_beat" in tool_names and "list_locations_and_actions" in tool_names, "Visual Critic tools must be limited to the three stage tools"):
		return false
	var first_user_content: Variant = (fake.calls[0].get("messages", []) as Array)[1].get("content", null)
	if not _require(first_user_content is Array and (first_user_content as Array).size() == 2, "Visual Critic must send OpenAI-compatible multimodal content parts"):
		return false
	if not _require(str(((first_user_content as Array)[1] as Dictionary).get("type", "")) == "image_url", "Second content part must be image_url"):
		return false
	var first_image_url := str((((first_user_content as Array)[1] as Dictionary).get("image_url", {}) as Dictionary).get("url", ""))
	if not _require(first_image_url.begins_with("data:image/jpeg;base64,"), "Image content must be a base64 JPEG data URL"):
		return false
	var second_user_content: Variant = (fake.calls[1].get("messages", []) as Array)[1].get("content", null)
	var second_image_url := str((((second_user_content as Array)[1] as Dictionary).get("image_url", {}) as Dictionary).get("url", ""))
	if not _require(second_image_url.ends_with(str(snapshot_b.get("jpeg_base64", ""))), "Visual Critic must refresh the snapshot after applying a correction"):
		return false

	fake.responses = [{"ok": true, "message": {"content": "not valid json"}}]
	var invalid_response := await critic.review(snapshot_a, context, fake, 2)
	if not _require(bool(invalid_response.get("ok", false)) and str(invalid_response.get("error", "")).is_empty() and (invalid_response.get("applied", []) as Array).is_empty(), "Invalid LLM JSON must not crash or error"):
		return false
	if not _require((invalid_response.get("warnings", []) as Array).size() >= 1, "Invalid LLM JSON should be reported as a warning"):
		return false

	var registry_calls_before := registry.calls.size()
	fake.responses = [{"ok": true, "message": {"content": JSON.stringify({"issues": [], "tool_calls": [{"name": "render_video", "arguments": {}}]})}}]
	var rejected := await critic.review(snapshot_a, context, fake, 2)
	if not _require(bool(rejected.get("ok", false)) and registry.calls.size() == registry_calls_before, "A disallowed Visual Critic tool must be rejected without calling the registry"):
		return false
	if not _require((rejected.get("rejected", []) as Array).size() == 1 and str(((rejected.get("rejected", []) as Array)[0] as Dictionary).get("name", "")) == "render_video", "Rejected tool must be recorded in the result"):
		return false

	fake.responses = [{"ok": true, "message": {"content": JSON.stringify({"issues": [], "tool_calls": []})}}]
	var clean := await critic.review(snapshot_a, context, fake, 2)
	if not _require(bool(clean.get("ok", false)) and int(clean.get("rounds", 0)) == 1 and (clean.get("applied", []) as Array).is_empty(), "A clean frame must finish in one round with no applied tools"):
		return false

	var huge_bytes := PackedByteArray()
	huge_bytes.resize(VisualCritic.MAX_SNAPSHOT_BYTES + 16)
	huge_bytes.fill(1)
	var huge_snapshot := {"ok": true, "jpeg_base64": Marshalls.raw_to_base64(huge_bytes)}
	var huge_result := await critic.review(huge_snapshot, context, fake, 2)
	if not _require(not bool(huge_result.get("ok", true)) and str(huge_result.get("error", "")).contains("size"), "Oversized snapshots must be rejected before any LLM call"):
		return false

	print("  VisualCritic disabled/LLM config/two-round MCP corrections/snapshot refresh/rejections/size cap OK")
	return true


func _test_mcp_tools_and_schema_security() -> bool:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var guard := MCPSecurityGuard.new()
	var director := StageDirector.new(core, engine)
	var registry := MCPToolRegistry.new(engine, guard, director)
	if not _require(registry.get_all_mcp_tools().size() == 15 and registry.get_mcp_tools().size() == 9, "get_all_mcp_tools must expose 15 tools while legacy get_mcp_tools stays at 9"):
		return false
	if not _require(registry.get_openai_tools().size() == 15 and MCPSecurityGuard.ALLOWED_TOOLS.size() == 15, "OpenAI schemas and ALLOWED_TOOLS must expose 15 tools"):
		return false
	if not _require(guard.is_tool_allowed("capture_viewport_snapshot"), "capture_viewport_snapshot must be in ALLOWED_TOOLS"):
		return false
	var legacy_names: Array = []
	for tool in registry.get_mcp_tools():
		legacy_names.append(str(tool.get("name", "")))
	if not _require("capture_viewport_snapshot" not in legacy_names, "capture_viewport_snapshot must not be added to the legacy get_mcp_tools list"):
		return false
	var snapshot_tool: Dictionary = {}
	for tool in registry.get_all_mcp_tools():
		if str(tool.get("name", "")) == "capture_viewport_snapshot":
			snapshot_tool = tool
			break
	if not _require(not snapshot_tool.is_empty() and snapshot_tool.has("inputSchema"), "capture_viewport_snapshot schema must exist"):
		return false

	var headless_snapshot := registry.call_tool("capture_viewport_snapshot", {})
	if not _require(not bool(headless_snapshot.get("ok", true)) and str(headless_snapshot.get("error", "")) == VisualCritic.SNAPSHOT_DISPLAY_ERROR, "capture_viewport_snapshot must return the clear headless error without crashing"):
		return false
	var annotated_snapshot := registry.call_tool("capture_viewport_snapshot", {"include_annotations": true})
	if not _require(not bool(annotated_snapshot.get("ok", true)) and str(annotated_snapshot.get("error", "")) == VisualCritic.SNAPSHOT_DISPLAY_ERROR, "capture_viewport_snapshot include_annotations must also fail cleanly in headless"):
		return false

	var extra_field := registry.call_tool("create_or_update_character", {"name": "Schema Attack", "external_file": "/etc/passwd"})
	if not _require(not bool(extra_field.get("ok", true)) and (extra_field.get("valid_values", []) as Array).has("name"), "MCP schema validation must reject unknown fields such as external_file and list allowed keys"):
		return false
	var bad_type := registry.call_tool("create_or_update_character", {"morphology": {"gender": "male"}})
	if not _require(not bool(bad_type.get("ok", true)), "MCP schema validation must reject wrong argument types"):
		return false
	var bad_enum := registry.call_tool("create_or_update_character", {"expression": "sleepy"})
	if not _require(not bool(bad_enum.get("ok", true)) and (bad_enum.get("valid_values", []) as Array).has("happy"), "MCP schema validation must reject invalid enums and return valid_values"):
		return false
	var valid_character := registry.call_tool("create_or_update_character", {"name": "Phase 6 Schema Valid"})
	if not _require(bool(valid_character.get("ok", false)), "MCP schema validation must accept valid arguments: " + str(valid_character.get("error", ""))):
		return false
	print("  MCP 15th tool, legacy 9-tool list, headless snapshot error and JSON-schema enforcement OK")
	return true


func _test_performance_profiles() -> bool:
	if not _require(PerformanceProfiles.PROFILES == ["live", "export"], "Performance profiles must be live and export"):
		return false
	var viewport := SubViewport.new()
	var environment := Environment.new()
	var sun := DirectionalLight3D.new()
	viewport.scaling_3d_scale = 0.5
	viewport.msaa_3d = Viewport.MSAA_8X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	environment.ssao_enabled = true
	environment.glow_enabled = true
	environment.volumetric_fog_enabled = true
	environment.fog_enabled = false
	sun.shadow_enabled = false
	sun.directional_shadow_max_distance = 5.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL

	var live := PerformanceProfiles.apply_profile(viewport, environment, sun, "live")
	if not _require(bool(live.get("ok", false)), "live profile must apply"):
		return false
	if not _require(is_equal_approx(viewport.scaling_3d_scale, 0.85) and viewport.msaa_3d == Viewport.MSAA_DISABLED and viewport.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED, "live profile must set viewport scale/MSAA/FXAA"):
		return false
	if not _require(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, 18.0) and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "live profile must set lightweight shadows"):
		return false
	if not _require(not environment.ssao_enabled and not environment.glow_enabled and not environment.volumetric_fog_enabled and environment.fog_enabled, "live profile must disable SSAO/glow/volumetric fog and keep cheap fog"):
		return false

	var export_settings := PerformanceProfiles.get_profile_settings("export")
	if not _require(bool(export_settings.get("ssao_enabled", false)) and bool(export_settings.get("glow_enabled", false)), "export profile settings must request SSAO and glow"):
		return false
	var exported := PerformanceProfiles.apply_profile(viewport, environment, sun, "export")
	if not _require(bool(exported.get("ok", false)), "export profile must apply"):
		return false
	if not _require(is_equal_approx(viewport.scaling_3d_scale, 1.0) and viewport.msaa_3d == Viewport.MSAA_4X and viewport.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA, "export profile must set full viewport scale/MSAA/FXAA"):
		return false
	if not _require(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, 45.0) and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "export profile must set high-quality shadows"):
		return false
	if not _require(environment.ssao_enabled == PerformanceProfiles.supports_ssao(), "SSAO must only be enabled on renderers that support it (Godot 4.7 Mobile warns if enabled)"):
		return false
	if not _require(environment.glow_enabled and not environment.volumetric_fog_enabled and environment.fog_enabled, "export profile must enable glow without heavy volumetric fog"):
		return false

	var restored := PerformanceProfiles.apply_profile(viewport, environment, sun, "live")
	if not _require(bool(restored.get("ok", false)) and is_equal_approx(viewport.scaling_3d_scale, 0.85) and is_equal_approx(sun.directional_shadow_max_distance, 18.0) and not environment.glow_enabled, "Applying live again must restore every export value"):
		return false
	var invalid := PerformanceProfiles.apply_profile(viewport, environment, sun, "ultra")
	if not _require(not bool(invalid.get("ok", true)) and (invalid.get("valid_values", []) as Array).has("export"), "Invalid performance profile must return valid_values"):
		return false
	if not _require(PerformanceProfiles.get_profile_settings("ultra").is_empty(), "Unknown profile settings must be empty"):
		return false
	if not _require(bool(PerformanceProfiles.save_preview_profile("export").get("ok", false)) and PerformanceProfiles.get_saved_preview_profile() == "export", "Preview profile must persist in studio settings"):
		return false
	PerformanceProfiles.save_preview_profile("live")
	viewport.queue_free()
	print("  PerformanceProfiles live/export numeric values, reversibility, SSAO renderer gate and settings persistence OK")
	return true


func _test_video_exporter_profile_restore() -> bool:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var director := StageDirector.new(core, engine)
	var stage := Node3D.new()
	root.add_child(stage)
	director.attach_stage_root(stage)
	var setup := director.setup_scene({
		"location_id": CAFE,
		"cast": [
			{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
		],
	}, "test")
	if not _require(bool(setup.get("ok", false)), "Phase 6 setup_scene failed: " + str(setup.get("error", ""))):
		return false
	var beat := director.add_or_update_beat({
		"title": "Profile restore beat",
		"duration_sec": 1.0,
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "idle"}],
	}, "test")
	if not _require(bool(beat.get("ok", false)), "Phase 6 beat creation failed: " + str(beat.get("error", ""))):
		return false
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 180)
	root.add_child(viewport)
	director.set_render_viewport(viewport)
	var output_path := "%sphase6_profile_%s.mp4" % [RENDERS_ROOT, _run_token]
	_temp_files.append(output_path)
	var frame_provider := func(frame_index: int) -> Image:
		var image := Image.create(160, 90, false, Image.FORMAT_RGBA8)
		image.fill(Color(float(frame_index) / 24.0, 0.25, 0.55, 1.0))
		return image
	var exporter := director.video_exporter
	var result: Dictionary = await exporter.render_project_async(director, {
		"resolution": Vector2i(160, 90),
		"fps": 24,
		"quality": "draft",
		"output_path": output_path,
		"frame_provider": frame_provider,
	})
	if not _require(bool(result.get("ok", false)), "Synthetic VideoExporter render failed: " + str(result.get("error", ""))):
		return false
	if not _require(str(result.get("profile_applied", "")) == "export" and str(result.get("profile_restored", "")) == "live", "VideoExporter result must report profile_applied export and profile_restored live"):
		return false
	if not _require(FileAccess.file_exists(output_path) and FileAccess.get_file_as_bytes(output_path).size() > 1000, "Synthetic VideoExporter render must create a real MP4"):
		return false
	if not _require(is_equal_approx(viewport.scaling_3d_scale, 0.85) and viewport.msaa_3d == Viewport.MSAA_DISABLED and viewport.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED, "Viewport must return to live profile after rendering"):
		return false
	var environment := director.scene_manager.get_environment()
	var sun := director.scene_manager.get_sun()
	if not _require(not environment.glow_enabled and not environment.volumetric_fog_enabled and is_equal_approx(sun.directional_shadow_max_distance, 18.0), "Environment and sun must return to live profile after rendering"):
		return false
	VisualCritic.save_settings(true, 2)
	var agent_registry := MCPToolRegistry.new(engine, MCPSecurityGuard.new(), director)
	var agent := DirectorAgent.new()
	agent.configure(FakeLLM.new(), agent_registry, engine)
	var agent_result: Dictionary = await agent.run_visual_critic("beat_01")
	if not _require(not bool(agent_result.get("ok", true)) and str(agent_result.get("error", "")) == VisualCritic.SNAPSHOT_DISPLAY_ERROR, "DirectorAgent.run_visual_critic must return the clear headless viewport error"):
		return false
	agent.free()
	VisualCritic.save_settings(false, 2)
	viewport.queue_free()
	stage.queue_free()
	await process_frame
	print("  VideoExporter applies export profile, renders with a synthetic frame provider, and restores live viewport/environment/sun OK")
	return true


func _test_settings_ui() -> bool:
	var app_scene := load("res://src/ui/app_shell.tscn") as PackedScene
	if not _require(app_scene != null, "AppShell scene must load for the settings UI check"):
		return false
	var app: Node = app_scene.instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	var critic_check: Variant = app.get("_visual_critic_check")
	var profile_option: Variant = app.get("_performance_profile_option")
	if not _require(critic_check is CheckBox and not (critic_check as CheckBox).button_pressed, "AppShell must expose the disabled-by-default Visual Critic checkbox"):
		app.queue_free()
		return false
	if not _require(str((critic_check as CheckBox).text) == "Enable Visual Critic (max 2 retries)", "Visual Critic checkbox must use the documented label"):
		app.queue_free()
		return false
	if not _require(profile_option is OptionButton and (profile_option as OptionButton).item_count == 2 and str((profile_option as OptionButton).get_item_metadata(0)) == "live" and str((profile_option as OptionButton).get_item_metadata(1)) == "export", "AppShell must expose the Live/Export performance profile selector"):
		app.queue_free()
		return false
	app.queue_free()
	await process_frame
	print("  AppShell settings UI exposes the disabled-by-default Visual Critic checkbox and live/export profile selector OK")
	return true


func _test_security_hardening() -> bool:
	var server := MCPHttpServer.new()
	var huge_body := ("POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Length: %d\r\n\r\n" % (MCPHttpServer.MAX_REQUEST_BODY_BYTES + 1)).to_utf8_buffer()
	var body_result := server._try_parse_http_request(huge_body)
	if not _require(bool(body_result.get("complete", false)) and not bool(body_result.get("ok", true)) and int(body_result.get("status", 0)) == 413, "HTTP parser must reject oversized Content-Length with 413"):
		return false
	var huge_header := ("POST /mcp HTTP/1.1\r\nX-Large: %s\r\n\r\n" % "a".repeat(MCPHttpServer.MAX_HEADER_BYTES + 16)).to_utf8_buffer()
	var header_result := server._try_parse_http_request(huge_header)
	if not _require(bool(header_result.get("complete", false)) and not bool(header_result.get("ok", true)) and int(header_result.get("status", 0)) == 431, "HTTP parser must reject oversized headers with 431"):
		return false
	var duplicate_length := "POST /mcp HTTP/1.1\r\nContent-Length: 2\r\nContent-Length: 3\r\n\r\n{}".to_utf8_buffer()
	var duplicate_result := server._try_parse_http_request(duplicate_length)
	if not _require(not bool(duplicate_result.get("ok", true)) and int(duplicate_result.get("status", 0)) == 400, "HTTP parser must reject duplicate Content-Length headers"):
		return false
	var chunked := "POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n".to_utf8_buffer()
	var chunked_result := server._try_parse_http_request(chunked)
	if not _require(not bool(chunked_result.get("ok", true)) and int(chunked_result.get("status", 0)) == 400, "HTTP parser must reject unsupported chunked transfer encoding"):
		return false
	var valid_request := "POST /mcp HTTP/1.1\r\nContent-Length: 2\r\n\r\n{}".to_utf8_buffer()
	var valid_result := server._try_parse_http_request(valid_request)
	if not _require(bool(valid_result.get("ok", false)) and str(valid_result.get("method", "")) == "POST" and str(valid_result.get("path", "")) == "/mcp", "HTTP parser must still accept a valid POST /mcp request"):
		return false
	server.free()

	var rate_guard := MCPSecurityGuard.new()
	rate_guard.max_requests_per_minute = 2
	if not _require(bool(rate_guard.check_rate_limit(1000).get("ok", false)) and bool(rate_guard.check_rate_limit(1001).get("ok", false)) and not bool(rate_guard.check_rate_limit(1002).get("ok", true)), "Rate limiting must reject the request after the per-minute limit"):
		return false

	var nested := MCPSecurityGuard.sanitize_for_log({"items": [{"api_key": "sk-hidden", "token": "tok-hidden", "safe": "ok"}]})
	var nested_item: Dictionary = (nested.get("items", []) as Array)[0]
	if not _require(str(nested_item.get("api_key", "")) == "[REDACTED]" and str(nested_item.get("token", "")) == "[REDACTED]" and str(nested_item.get("safe", "")) == "ok", "sanitize_for_log must recurse into arrays and redact nested secrets"):
		return false

	if not _require(not OpenAICompatibleLLMClient.is_allowed_endpoint_url("http://example.com/v1") and OpenAICompatibleLLMClient.is_allowed_endpoint_url("https://api.example.com/v1") and OpenAICompatibleLLMClient.is_allowed_endpoint_url("http://127.0.0.1:1234/v1"), "LLM client must reject non-local HTTP and allow HTTPS or loopback HTTP"):
		return false
	var payload := OpenAICompatibleLLMClient.build_chat_payload("flash-test", [
		{"role": "user", "content": [{"type": "text", "text": "hello"}]},
	], [])
	if not _require(payload.get("messages", [])[0].get("content", null) is Array, "OpenAI payload builder must pass array content through unchanged"):
		return false
	var llm := OpenAICompatibleLLMClient.new()
	llm.base_url = "http://example.com/v1"
	llm.api_key = "test-key"
	llm.model = "flash-test"
	var blocked := await llm.chat_completion([], [])
	llm.free()
	if not _require(not bool(blocked.get("ok", true)) and str(blocked.get("error", "")).contains("https://"), "chat_completion must refuse non-local plain HTTP before any network request"):
		return false

	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var traversal_delete := engine.delete_character("../../phase6_escape")
	if not _require(not bool(traversal_delete.get("ok", true)), "delete_character must reject path traversal ids"):
		return false
	if not _require(not CharacterRecipeSchema.is_safe_id("../bad") and CharacterRecipeSchema.is_safe_id("char_safe_01"), "Character recipe ids must be restricted to lowercase letters, digits and underscores"):
		return false
	var unsafe_recipe := CharacterRecipeSchema.create_default_recipe("../bad", "Unsafe")
	if not _require(not bool(CharacterRecipeSchema.validate(unsafe_recipe).get("ok", true)), "Character recipe validation must reject unsafe ids"):
		return false

	var manager := AudioTTSManager.new()
	var original_tts := manager.get_settings()
	manager.save_settings({"piper_command": "piper;rm -rf /", "piper_model": "model.onnx"})
	if not _require(not manager.is_backend_available("piper"), "Piper command with shell metacharacters must be rejected"):
		manager.save_settings(original_tts)
		manager.free()
		return false
	manager.save_settings(original_tts)
	manager.free()
	print("  HTTP body/header limits, duplicate/chunked guards, recursive log redaction, LLM HTTPS policy, path traversal and piper argument safety OK")
	return true

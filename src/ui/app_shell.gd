extends Control
## Main Studio Application Shell wiring StudioCore, CharacterEngine, MCPHttpServer, DirectorAgent & UI.

const CHARACTER_STUDIO_SCENE := preload("res://src/ui/character_studio/character_studio.tscn")
const STAGE_VIEW_SCENE := preload("res://src/ui/stage_viewport/stage_viewport.tscn")
const CHAT_SIDEBAR_SCENE := preload("res://src/ui/chat_sidebar/chat_sidebar.tscn")

var _core: StudioCore
var _char_engine: CharacterEngine
var _stage_director: StageDirector
var _mcp_guard: MCPSecurityGuard
var _mcp_registry: MCPToolRegistry
var _mcp_resources: MCPResources
var _mcp_server: MCPHttpServer
var _llm_client: OpenAICompatibleLLMClient
var _director_agent: DirectorAgent

var _char_studio: Control
var _stage_view: Control
var _chat_sidebar: Control
var _mode_char_btn: Button
var _mode_stage_btn: Button
var _character_only_buttons: Array[Control] = []

var _undo_btn: Button
var _redo_btn: Button
var _chat_toggle_btn: Button
var _mcp_status_label: Label
var _fps_label: Label
var _file_dialog: FileDialog
var _settings_dialog: AcceptDialog

var _url_input: LineEdit
var _key_input: LineEdit
var _model_input: LineEdit
var _port_input: LineEdit
var _token_input: LineEdit
var _tts_backend_option: OptionButton
var _tts_voice_input: LineEdit
var _tts_speed_input: LineEdit
var _tts_pitch_input: LineEdit
var _tts_model_input: LineEdit
var _tts_api_voice_input: LineEdit
var _tts_piper_command_input: LineEdit
var _tts_piper_model_input: LineEdit
var _cloud_enabled_check: CheckBox
var _cloud_provider_input: LineEdit
var _cloud_image_base_url_input: LineEdit
var _cloud_image_api_key_input: LineEdit
var _cloud_image_model_input: LineEdit
var _cloud_mesh_base_url_input: LineEdit
var _cloud_mesh_api_key_input: LineEdit
var _cloud_mesh_model_input: LineEdit
var _cloud_rig_base_url_input: LineEdit
var _cloud_rig_api_key_input: LineEdit
var _cloud_motion_base_url_input: LineEdit
var _cloud_motion_api_key_input: LineEdit
var _cloud_motion_model_input: LineEdit
var _cloud_timeout_input: LineEdit
var _cloud_prop_cost_input: LineEdit
var _cloud_motion_cost_input: LineEdit
var _cloud_output_license_input: LineEdit
var _cloud_max_download_input: LineEdit
var _visual_critic_check: CheckBox
var _performance_profile_option: OptionButton


func _ready() -> void:
	theme = StudioTheme.build_theme()
	_init_backend()
	_build_ui()
	_switch_mode(true)
	_wire_signals()
	_start_mcp_server()
	get_tree().root.files_dropped.connect(_on_files_dropped)


func _process(_delta: float) -> void:
	if _fps_label != null:
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.ctrl_pressed:
			if k.keycode == KEY_Z and k.shift_pressed:
				_core.command_bus.redo()
				get_viewport().set_input_as_handled()
			elif k.keycode == KEY_Z:
				_core.command_bus.undo()
				get_viewport().set_input_as_handled()
			elif k.keycode == KEY_Y:
				_core.command_bus.redo()
				get_viewport().set_input_as_handled()
			elif k.keycode == KEY_S:
				_save_current_character()
				get_viewport().set_input_as_handled()


func _init_backend() -> void:
	_core = StudioCore.new()
	_char_engine = CharacterEngine.new(_core)

	_llm_client = OpenAICompatibleLLMClient.new()
	_llm_client.name = "LLMClient"
	add_child(_llm_client)

	_stage_director = StageDirector.new(_core, _char_engine)

	_mcp_guard = MCPSecurityGuard.new()
	_mcp_registry = MCPToolRegistry.new(_char_engine, _mcp_guard, _stage_director)
	_mcp_resources = MCPResources.new(_char_engine, _stage_director, _stage_director.location_catalog)
	_mcp_resources.cost_tracker = Callable(_llm_client, "get_usage_summary")

	_mcp_server = MCPHttpServer.new()
	_mcp_server.name = "MCPHttpServer"
	add_child(_mcp_server)
	_mcp_server.configure(_mcp_registry, _mcp_resources, _mcp_guard, 18765)

	_director_agent = DirectorAgent.new()
	_director_agent.name = "DirectorAgent"
	add_child(_director_agent)
	_director_agent.configure(_llm_client, _mcp_registry, _char_engine)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = StudioTheme.BG_CANVAS
	add_child(bg)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 0)
	add_child(root_vbox)

	# ── Sleek 52px Top Studio Bar ──
	var header := PanelContainer.new()
	header.custom_minimum_size = Vector2(0, 52)
	header.add_theme_stylebox_override("panel", StudioTheme.make_header_style())
	root_vbox.add_child(header)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	header.add_child(hbox)

	var brand_icon := TextureRect.new()
	brand_icon.texture = load("res://icon.svg")
	brand_icon.custom_minimum_size = Vector2(26, 26)
	brand_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brand_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hbox.add_child(brand_icon)

	var title := Label.new()
	title.text = "Max Animation Maker"
	title.add_theme_font_size_override("font_size", 15)
	hbox.add_child(title)

	var phase_badge := PanelContainer.new()
	phase_badge.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(StudioTheme.GOLD))
	hbox.add_child(phase_badge)
	var phase_lbl := Label.new()
	phase_lbl.text = "3D Studio"
	phase_lbl.add_theme_font_size_override("font_size", 11)
	phase_lbl.add_theme_color_override("font_color", StudioTheme.GOLD)
	phase_badge.add_child(phase_lbl)

	_mode_char_btn = Button.new()
	_mode_char_btn.text = "Character Studio"
	_mode_char_btn.pressed.connect(func() -> void: _switch_mode(false))
	StudioTheme.apply_pill_state(_mode_char_btn, true)
	hbox.add_child(_mode_char_btn)

	_mode_stage_btn = Button.new()
	_mode_stage_btn.text = "Stage"
	_mode_stage_btn.pressed.connect(func() -> void: _switch_mode(true))
	StudioTheme.apply_pill_state(_mode_stage_btn, false)
	hbox.add_child(_mode_stage_btn)

	hbox.add_child(VSeparator.new())

	var rand_btn := Button.new()
	rand_btn.text = "Randomize"
	rand_btn.icon = load("res://assets/icons/dice.svg")
	rand_btn.pressed.connect(func() -> void: _char_engine.randomize_character())
	hbox.add_child(rand_btn)
	_character_only_buttons.append(rand_btn)

	_undo_btn = Button.new()
	_undo_btn.text = "Undo"
	_undo_btn.icon = load("res://assets/icons/undo.svg")
	_undo_btn.disabled = true
	_undo_btn.pressed.connect(func() -> void: _core.command_bus.undo())
	hbox.add_child(_undo_btn)

	_redo_btn = Button.new()
	_redo_btn.text = "Redo"
	_redo_btn.icon = load("res://assets/icons/redo.svg")
	_redo_btn.disabled = true
	_redo_btn.pressed.connect(func() -> void: _core.command_bus.redo())
	hbox.add_child(_redo_btn)

	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.icon = load("res://assets/icons/save.svg")
	save_btn.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	save_btn.pressed.connect(_save_current_character)
	hbox.add_child(save_btn)
	_character_only_buttons.append(save_btn)

	var import_btn := Button.new()
	import_btn.text = "Import .VRM/.GLB"
	import_btn.icon = load("res://assets/icons/import.svg")
	import_btn.pressed.connect(_open_import_dialog)
	hbox.add_child(import_btn)
	_character_only_buttons.append(import_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# Status Pills
	var mcp_badge := PanelContainer.new()
	mcp_badge.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(StudioTheme.SUCCESS))
	hbox.add_child(mcp_badge)
	_mcp_status_label = Label.new()
	_mcp_status_label.text = "MCP: Starting..."
	_mcp_status_label.add_theme_font_size_override("font_size", 11)
	_mcp_status_label.add_theme_color_override("font_color", StudioTheme.SUCCESS)
	mcp_badge.add_child(_mcp_status_label)

	var rend_badge := PanelContainer.new()
	rend_badge.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_CARD, StudioTheme.BORDER_SUBTLE, 12, 1, 8, 3))
	hbox.add_child(rend_badge)
	var rend_lbl := Label.new()
	rend_lbl.text = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "mobile")).capitalize()
	rend_lbl.add_theme_font_size_override("font_size", 11)
	rend_lbl.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	rend_badge.add_child(rend_lbl)

	var fps_badge := PanelContainer.new()
	fps_badge.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_CARD, StudioTheme.BORDER_SUBTLE, 12, 1, 8, 3))
	hbox.add_child(fps_badge)
	_fps_label = Label.new()
	_fps_label.text = "-- FPS"
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	fps_badge.add_child(_fps_label)

	_chat_toggle_btn = Button.new()
	_chat_toggle_btn.text = "AI Chat"
	_chat_toggle_btn.icon = load("res://assets/icons/chat.svg")
	StudioTheme.apply_pill_state(_chat_toggle_btn, true)
	_chat_toggle_btn.pressed.connect(_toggle_chat_sidebar)
	hbox.add_child(_chat_toggle_btn)

	var settings_btn := Button.new()
	settings_btn.icon = load("res://assets/icons/settings.svg")
	settings_btn.tooltip_text = "API & MCP Settings"
	settings_btn.pressed.connect(_open_settings_dialog)
	hbox.add_child(settings_btn)

	# ── Main Workspace Body ──
	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 0)
	root_vbox.add_child(body_hbox)

	_char_studio = CHARACTER_STUDIO_SCENE.instantiate()
	_char_studio.call("configure", _char_engine)
	_char_studio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_studio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_char_studio.connect("import_requested", _open_import_dialog)
	body_hbox.add_child(_char_studio)

	_stage_view = STAGE_VIEW_SCENE.instantiate()
	_stage_view.call("configure", _stage_director)
	_stage_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_view.visible = false
	_stage_view.connect("visual_critic_requested", _on_visual_critic_requested)
	body_hbox.add_child(_stage_view)

	_chat_sidebar = CHAT_SIDEBAR_SCENE.instantiate()
	_chat_sidebar.call("configure", _director_agent)
	_chat_sidebar.connect("settings_requested", _open_settings_dialog)
	body_hbox.add_child(_chat_sidebar)

	_build_file_dialog()
	_build_settings_dialog()


func _build_file_dialog() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.title = "Import .VRM or .GLB Character"
	_file_dialog.filters = PackedStringArray(["*.vrm ; VRM Avatar", "*.glb, *.gltf ; glTF 2.0 Model"])
	_file_dialog.file_selected.connect(func(path: String) -> void:
		_char_engine.import_external_model(path)
	)
	add_child(_file_dialog)


func _build_settings_dialog() -> void:
	_settings_dialog = AcceptDialog.new()
	_settings_dialog.title = "Studio AI, MCP, TTS & Cloud Settings"
	_settings_dialog.ok_button_text = "Save Settings"
	_settings_dialog.min_size = Vector2i(540, 560)

	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(500, 400)
	_settings_dialog.add_child(tabs)

	var vbox := VBoxContainer.new()
	vbox.name = "AI & MCP"
	vbox.add_theme_constant_override("separation", 10)
	tabs.add_child(vbox)

	_url_input = _add_setting_field(vbox, "OpenAI-Compatible Base URL", _llm_client.base_url, false)
	_key_input = _add_setting_field(vbox, "API Key (stored locally outside repo)", _llm_client.api_key, true)
	_model_input = _add_setting_field(vbox, "Flash Model ID", _llm_client.model, false)
	_port_input = _add_setting_field(vbox, "Local MCP Port (127.0.0.1)", str(_mcp_server.bind_port), false)
	_token_input = _add_setting_field(vbox, "Optional MCP Bearer Token", _mcp_guard.auth_token, true)

	var tts_box := VBoxContainer.new()
	tts_box.name = "Text-to-Speech"
	tts_box.add_theme_constant_override("separation", 8)
	tabs.add_child(tts_box)

	var backend_label := Label.new()
	backend_label.text = "TTS Backend"
	backend_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	tts_box.add_child(backend_label)
	_tts_backend_option = OptionButton.new()
	for backend_name in AudioTTSManager.BACKENDS:
		_tts_backend_option.add_item(str(backend_name))
	tts_box.add_child(_tts_backend_option)

	_tts_voice_input = _add_setting_field(tts_box, "Voice (espeak voice, e.g. en-us)", "", false)
	_tts_speed_input = _add_setting_field(tts_box, "Speed (0.25 .. 4.0)", "", false)
	_tts_pitch_input = _add_setting_field(tts_box, "Pitch (0 .. 99)", "", false)
	_tts_model_input = _add_setting_field(tts_box, "TTS Model (OpenAI-compatible audio API)", "", false)
	_tts_api_voice_input = _add_setting_field(tts_box, "TTS API Voice (e.g. alloy)", "", false)
	_tts_piper_command_input = _add_setting_field(tts_box, "Piper Command (optional local binary)", "", false)
	_tts_piper_model_input = _add_setting_field(tts_box, "Piper Model Path (.onnx)", "", false)

	var cloud_scroll := ScrollContainer.new()
	cloud_scroll.name = "Cloud (Optional)"
	cloud_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(cloud_scroll)
	var cloud_box := VBoxContainer.new()
	cloud_box.add_theme_constant_override("separation", 8)
	cloud_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cloud_scroll.add_child(cloud_box)

	var cloud_note := Label.new()
	cloud_note.text = "Optional paid cloud providers. Disabled by default; Library-First and explicit cost confirmation always apply. API keys stay in user://studio_settings.cfg."
	cloud_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cloud_note.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	cloud_note.add_theme_font_size_override("font_size", 11)
	cloud_box.add_child(cloud_note)
	_cloud_enabled_check = CheckBox.new()
	_cloud_enabled_check.text = "Enable optional cloud asset generation (paid APIs)"
	cloud_box.add_child(_cloud_enabled_check)
	_cloud_provider_input = _add_setting_field(cloud_box, "Provider ID (default: http)", "http", false)
	_cloud_image_base_url_input = _add_setting_field(cloud_box, "Image API Base URL (OpenAI-compatible)", "", false)
	_cloud_image_api_key_input = _add_setting_field(cloud_box, "Image API Key (secret)", "", true)
	_cloud_image_model_input = _add_setting_field(cloud_box, "Image Model", "", false)
	_cloud_mesh_base_url_input = _add_setting_field(cloud_box, "Mesh (Image-to-3D) Endpoint URL", "", false)
	_cloud_mesh_api_key_input = _add_setting_field(cloud_box, "Mesh API Key (secret)", "", true)
	_cloud_mesh_model_input = _add_setting_field(cloud_box, "Mesh Model", "", false)
	_cloud_rig_base_url_input = _add_setting_field(cloud_box, "Auto-Rig Endpoint URL (optional)", "", false)
	_cloud_rig_api_key_input = _add_setting_field(cloud_box, "Auto-Rig API Key (secret, optional)", "", true)
	_cloud_motion_base_url_input = _add_setting_field(cloud_box, "Text-to-Motion Endpoint URL (optional)", "", false)
	_cloud_motion_api_key_input = _add_setting_field(cloud_box, "Motion API Key (secret, optional)", "", true)
	_cloud_motion_model_input = _add_setting_field(cloud_box, "Motion Model", "", false)
	_cloud_timeout_input = _add_setting_field(cloud_box, "Timeout (seconds)", "120", false)
	_cloud_prop_cost_input = _add_setting_field(cloud_box, "Estimated prop cost (USD)", "0.05", false)
	_cloud_motion_cost_input = _add_setting_field(cloud_box, "Estimated motion cost (USD)", "0.02", false)
	_cloud_output_license_input = _add_setting_field(cloud_box, "Declared output license (e.g. CC0-1.0)", "CC0-1.0", false)
	_cloud_max_download_input = _add_setting_field(cloud_box, "Max download size (MB)", "80", false)

	var critic_perf_scroll := ScrollContainer.new()
	critic_perf_scroll.name = "Critic & Performance"
	critic_perf_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(critic_perf_scroll)
	var critic_perf_box := VBoxContainer.new()
	critic_perf_box.add_theme_constant_override("separation", 8)
	critic_perf_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	critic_perf_scroll.add_child(critic_perf_box)

	var critic_note := Label.new()
	critic_note.text = "Visual Critic is optional and disabled by default. When enabled and run, it sends a 512x288 JPEG viewport snapshot to the configured Flash model and allows at most two corrections through set_camera_shot/add_or_update_beat/list_locations_and_actions."
	critic_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	critic_note.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	critic_note.add_theme_font_size_override("font_size", 11)
	critic_perf_box.add_child(critic_note)
	_visual_critic_check = CheckBox.new()
	_visual_critic_check.text = "Enable Visual Critic (max 2 retries)"
	critic_perf_box.add_child(_visual_critic_check)

	var profile_label := Label.new()
	profile_label.text = "Preview Performance Profile (Live / Export)"
	profile_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	critic_perf_box.add_child(profile_label)
	_performance_profile_option = OptionButton.new()
	_performance_profile_option.add_item("Live Preview (Laptop Friendly)")
	_performance_profile_option.set_item_metadata(0, "live")
	_performance_profile_option.add_item("Export Quality")
	_performance_profile_option.set_item_metadata(1, "export")
	critic_perf_box.add_child(_performance_profile_option)

	var profile_note := Label.new()
	profile_note.text = "Live Preview uses 0.85 internal 3D scale, lightweight shadows and no SSAO/glow. Export Quality is applied automatically while rendering MP4 and the viewport returns to Live afterwards."
	profile_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	profile_note.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	profile_note.add_theme_font_size_override("font_size", 11)
	critic_perf_box.add_child(profile_note)

	_settings_dialog.confirmed.connect(func() -> void:
		_llm_client.save_settings(_url_input.text, _key_input.text, _model_input.text)
		_mcp_guard.auth_token = _token_input.text.strip_edges()
		var new_port := int(_port_input.text.strip_edges())
		if new_port >= 1024 and new_port <= 65535 and new_port != _mcp_server.bind_port:
			_mcp_server.bind_port = new_port
			_start_mcp_server()
		_save_tts_settings()
		_save_cloud_settings()
		_save_critic_performance_settings()
	)
	add_child(_settings_dialog)


func _populate_tts_settings() -> void:
	if _tts_backend_option == null:
		return
	var settings: Dictionary = _stage_director.audio_tts.get_settings()
	for i in range(_tts_backend_option.item_count):
		if _tts_backend_option.get_item_text(i) == str(settings.get("backend", "espeak")):
			_tts_backend_option.select(i)
			break
	_tts_voice_input.text = str(settings.get("voice", "en-us"))
	_tts_speed_input.text = str(settings.get("speed", 1.0))
	_tts_pitch_input.text = str(settings.get("pitch", 50))
	_tts_model_input.text = str(settings.get("model", ""))
	_tts_api_voice_input.text = str(settings.get("api_voice", "alloy"))
	_tts_piper_command_input.text = str(settings.get("piper_command", ""))
	_tts_piper_model_input.text = str(settings.get("piper_model", ""))


func _save_tts_settings() -> void:
	if _tts_backend_option == null:
		return
	var backend := "espeak"
	if _tts_backend_option.item_count > 0 and _tts_backend_option.selected >= 0:
		backend = _tts_backend_option.get_item_text(_tts_backend_option.selected)
	var speed_text := _tts_speed_input.text.strip_edges()
	var pitch_text := _tts_pitch_input.text.strip_edges()
	var speed := speed_text.to_float() if speed_text.is_valid_float() else 1.0
	var pitch := int(pitch_text) if pitch_text.is_valid_int() else 50
	_stage_director.audio_tts.save_settings({
		"backend": backend,
		"voice": _tts_voice_input.text.strip_edges(),
		"speed": speed,
		"pitch": pitch,
		"model": _tts_model_input.text.strip_edges(),
		"api_voice": _tts_api_voice_input.text.strip_edges(),
		"piper_command": _tts_piper_command_input.text.strip_edges(),
		"piper_model": _tts_piper_model_input.text.strip_edges(),
	})


func _cloud_settings_for_ui() -> Dictionary:
	if _stage_director == null:
		return CloudHttpProvider.DEFAULT_SETTINGS.duplicate(true)
	var provider := _stage_director.get_cloud_provider()
	if provider is CloudHttpProvider:
		return (provider as CloudHttpProvider).get_settings()
	return CloudHttpProvider.DEFAULT_SETTINGS.duplicate(true)


func _populate_cloud_settings() -> void:
	if _cloud_enabled_check == null:
		return
	var settings := _cloud_settings_for_ui()
	_cloud_enabled_check.button_pressed = bool(settings.get("enabled", false))
	_cloud_provider_input.text = str(settings.get("provider", "http"))
	_cloud_image_base_url_input.text = str(settings.get("image_base_url", ""))
	_cloud_image_api_key_input.text = str(settings.get("image_api_key", ""))
	_cloud_image_model_input.text = str(settings.get("image_model", ""))
	_cloud_mesh_base_url_input.text = str(settings.get("mesh_base_url", ""))
	_cloud_mesh_api_key_input.text = str(settings.get("mesh_api_key", ""))
	_cloud_mesh_model_input.text = str(settings.get("mesh_model", ""))
	_cloud_rig_base_url_input.text = str(settings.get("rig_base_url", ""))
	_cloud_rig_api_key_input.text = str(settings.get("rig_api_key", ""))
	_cloud_motion_base_url_input.text = str(settings.get("motion_base_url", ""))
	_cloud_motion_api_key_input.text = str(settings.get("motion_api_key", ""))
	_cloud_motion_model_input.text = str(settings.get("motion_model", ""))
	_cloud_timeout_input.text = str(settings.get("timeout_sec", 120.0))
	_cloud_prop_cost_input.text = str(settings.get("prop_cost_usd", 0.05))
	_cloud_motion_cost_input.text = str(settings.get("motion_cost_usd", 0.02))
	_cloud_output_license_input.text = str(settings.get("output_license", "CC0-1.0"))
	_cloud_max_download_input.text = str(settings.get("max_download_mb", 80.0))


func _save_cloud_settings() -> void:
	if _cloud_enabled_check == null or _stage_director == null:
		return
	var license := _cloud_output_license_input.text.strip_edges()
	if license.is_empty():
		license = "CC0-1.0"
	var patch: Dictionary = {
		"enabled": _cloud_enabled_check.button_pressed,
		"provider": _cloud_provider_input.text.strip_edges() if not _cloud_provider_input.text.strip_edges().is_empty() else "http",
		"image_base_url": _cloud_image_base_url_input.text.strip_edges(),
		"image_api_key": _cloud_image_api_key_input.text.strip_edges(),
		"image_model": _cloud_image_model_input.text.strip_edges(),
		"mesh_base_url": _cloud_mesh_base_url_input.text.strip_edges(),
		"mesh_api_key": _cloud_mesh_api_key_input.text.strip_edges(),
		"mesh_model": _cloud_mesh_model_input.text.strip_edges(),
		"rig_base_url": _cloud_rig_base_url_input.text.strip_edges(),
		"rig_api_key": _cloud_rig_api_key_input.text.strip_edges(),
		"motion_base_url": _cloud_motion_base_url_input.text.strip_edges(),
		"motion_api_key": _cloud_motion_api_key_input.text.strip_edges(),
		"motion_model": _cloud_motion_model_input.text.strip_edges(),
		"timeout_sec": _parse_float_or(_cloud_timeout_input.text, 120.0),
		"prop_cost_usd": _parse_float_or(_cloud_prop_cost_input.text, 0.05),
		"motion_cost_usd": _parse_float_or(_cloud_motion_cost_input.text, 0.02),
		"output_license": license,
		"max_download_mb": _parse_float_or(_cloud_max_download_input.text, 80.0),
	}
	var provider := _stage_director.get_cloud_provider()
	if provider is CloudHttpProvider:
		(provider as CloudHttpProvider).save_settings(patch)
		(provider as CloudHttpProvider).load_settings()
	else:
		var writer := CloudHttpProvider.new()
		writer.save_settings(patch)
	if _stage_view != null and _stage_view.has_method("refresh_cloud_ui"):
		_stage_view.call("refresh_cloud_ui")


func _populate_critic_performance_settings() -> void:
	if _visual_critic_check == null:
		return
	var critic_settings := VisualCritic.get_settings()
	_visual_critic_check.button_pressed = bool(critic_settings.get("enabled", false))
	var saved_profile := PerformanceProfiles.get_saved_preview_profile()
	if _performance_profile_option != null:
		for i in range(_performance_profile_option.item_count):
			if str(_performance_profile_option.get_item_metadata(i)) == saved_profile:
				_performance_profile_option.select(i)
				break


func _save_critic_performance_settings() -> void:
	if _visual_critic_check != null:
		var existing := VisualCritic.get_settings()
		VisualCritic.save_settings(_visual_critic_check.button_pressed, int(existing.get("max_retries", VisualCritic.MAX_RETRIES)))
	var selected_profile := PerformanceProfiles.get_saved_preview_profile()
	if _performance_profile_option != null and _performance_profile_option.selected >= 0:
		selected_profile = str(_performance_profile_option.get_item_metadata(_performance_profile_option.selected))
	PerformanceProfiles.save_preview_profile(selected_profile)
	_apply_performance_profile(selected_profile)


func _apply_performance_profile(profile: String) -> void:
	if _char_studio != null and _char_studio.has_method("apply_performance_profile"):
		_char_studio.call("apply_performance_profile", profile)
	if _stage_view != null and _stage_view.has_method("apply_performance_profile"):
		_stage_view.call("apply_performance_profile", profile)


func _parse_float_or(text_value: String, fallback: float) -> float:
	var cleaned := text_value.strip_edges()
	if cleaned.is_valid_float():
		return float(cleaned)
	return fallback


func _add_setting_field(parent: VBoxContainer, label_text: String, initial: String, is_secret: bool) -> LineEdit:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	parent.add_child(lbl)
	var le := LineEdit.new()
	le.text = initial
	le.secret = is_secret
	parent.add_child(le)
	return le


func _wire_signals() -> void:
	_core.command_bus.get_history().history_changed.connect(func(can_u: bool, can_r: bool, _uc: int, _rc: int) -> void:
		_undo_btn.disabled = not can_u
		_redo_btn.disabled = not can_r
	)
	_mcp_server.server_started.connect(func(host: String, port: int) -> void:
		_mcp_status_label.text = "MCP: %s:%d" % [host, port]
	)
	_mcp_server.server_error.connect(func(_msg: String) -> void:
		_mcp_status_label.text = "MCP: Offline"
	)


func _start_mcp_server() -> void:
	var res := _mcp_server.start_server()
	if bool(res.get("ok", false)):
		_mcp_status_label.text = "MCP: %s:%d" % [str(res["host"]), int(res["port"])]


func _save_current_character() -> void:
	var vp: SubViewport = _char_studio.call("get_stage_viewport")
	_char_engine.save_active_character("", "", "ui", vp)


func _open_import_dialog() -> void:
	_file_dialog.popup_centered_ratio(0.6)


func _open_settings_dialog() -> void:
	_url_input.text = _llm_client.base_url
	_key_input.text = _llm_client.api_key
	_model_input.text = _llm_client.model
	_port_input.text = str(_mcp_server.bind_port)
	_token_input.text = _mcp_guard.auth_token
	_populate_tts_settings()
	_populate_cloud_settings()
	_populate_critic_performance_settings()
	_settings_dialog.popup_centered()


func _switch_mode(show_stage: bool) -> void:
	if _char_studio != null:
		_char_studio.visible = not show_stage
	if _stage_view != null:
		_stage_view.visible = show_stage
	for control in _character_only_buttons:
		control.visible = not show_stage
	if _mode_char_btn != null:
		StudioTheme.apply_pill_state(_mode_char_btn, not show_stage)
	if _mode_stage_btn != null:
		StudioTheme.apply_pill_state(_mode_stage_btn, show_stage)


func _toggle_chat_sidebar() -> void:
	_chat_sidebar.visible = not _chat_sidebar.visible
	StudioTheme.apply_pill_state(_chat_toggle_btn, _chat_sidebar.visible)


func _on_visual_critic_requested(beat_id: String) -> void:
	if _director_agent == null:
		_stage_view.call("show_visual_critic_result", {"ok": false, "error": "DirectorAgent is not initialized."})
		return
	var result: Dictionary = await _director_agent.run_visual_critic(beat_id)
	_stage_view.call("show_visual_critic_result", result)


func _on_files_dropped(files: PackedStringArray) -> void:
	if files.size() == 1:
		var ext := files[0].get_extension().to_lower()
		if ext in ["vrm", "glb", "gltf"]:
			_char_engine.import_external_model(files[0])

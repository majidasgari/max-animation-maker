extends Control
## Minimal Phase 2 Stage mode: live 3D location, cast, Beat HUD and Play/Stop.

var stage_director: StageDirector

var _stage_viewport: SubViewport
var _world_root: Node3D
var _play_btn: Button
var _location_label: Label
var _beat_label: Label
var _hint_label: Label
var _current_beat_id: String = ""


func configure(p_director: StageDirector) -> void:
	stage_director = p_director


func _ready() -> void:
	if stage_director == null:
		stage_director = StageDirector.new()
	theme = StudioTheme.build_theme()
	_build_ui()
	_build_stage()
	_wire_signals()
	_refresh_header()
	var beats: Array = _project_beats()
	_play_btn.disabled = beats.is_empty()
	call_deferred("_attach_stage")


func _build_ui() -> void:
	var main_vbox := VBoxContainer.new()
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.add_theme_constant_override("separation", 0)
	add_child(main_vbox)

	var top_bar := PanelContainer.new()
	top_bar.custom_minimum_size = Vector2(0, 48)
	top_bar.add_theme_stylebox_override("panel", StudioTheme.make_header_style())
	main_vbox.add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 12)
	top_bar.add_child(top_hbox)

	_location_label = Label.new()
	_location_label.text = "No location selected"
	_location_label.add_theme_font_size_override("font_size", 14)
	top_hbox.add_child(_location_label)

	top_hbox.add_child(VSeparator.new())

	_beat_label = Label.new()
	_beat_label.text = "Beat: —"
	_beat_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	top_hbox.add_child(_beat_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer)

	_play_btn = Button.new()
	_play_btn.text = "Play"
	_play_btn.icon = load("res://assets/icons/sparkle.svg")
	_play_btn.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	_play_btn.pressed.connect(_on_play_pressed)
	top_hbox.add_child(_play_btn)

	var viewport_wrap := SubViewportContainer.new()
	viewport_wrap.name = "StageViewportContainer"
	viewport_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport_wrap.stretch = true
	main_vbox.add_child(viewport_wrap)

	_stage_viewport = SubViewport.new()
	_stage_viewport.name = "StageViewport"
	_stage_viewport.own_world_3d = true
	_stage_viewport.msaa_3d = Viewport.MSAA_2X
	_stage_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport_wrap.add_child(_stage_viewport)

	var bottom_bar := PanelContainer.new()
	bottom_bar.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_PANEL, StudioTheme.BORDER_SUBTLE, 0, 1, 14, 6))
	main_vbox.add_child(bottom_bar)
	_hint_label = Label.new()
	_hint_label.text = "Semantic stage: ask the AI Chat or an MCP client to setup_scene, add_or_update_beat and play the Beat sequence."
	_hint_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	_hint_label.add_theme_font_size_override("font_size", 11)
	bottom_bar.add_child(_hint_label)


func _build_stage() -> void:
	_world_root = Node3D.new()
	_world_root.name = "StageWorld"
	_stage_viewport.add_child(_world_root)


func _attach_stage() -> void:
	if stage_director != null and _world_root != null:
		stage_director.attach_stage_root(_world_root)
		_refresh_header()


func _wire_signals() -> void:
	if stage_director == null:
		return
	stage_director.project_changed.connect(_on_project_changed)
	stage_director.scene_loaded.connect(_on_scene_loaded)
	stage_director.beat_started.connect(_on_beat_started)
	stage_director.playback_finished.connect(_on_playback_finished)


func _project_beats() -> Array:
	if stage_director == null or stage_director.studio_core == null:
		return []
	var beats: Variant = stage_director.studio_core.project_state.get("beats", [])
	return beats if beats is Array else []


func _refresh_header() -> void:
	if stage_director == null or _location_label == null:
		return
	var project: Dictionary = stage_director.studio_core.project_state if stage_director.studio_core != null else {}
	var loc_id := str(project.get("location_id", ""))
	var loc: Dictionary = stage_director.location_catalog.get_location(loc_id) if not loc_id.is_empty() else {}
	if loc.is_empty():
		_location_label.text = "Stage — no location selected"
	else:
		_location_label.text = "%s  •  %s" % [
			str(loc.get("name", loc_id)),
			str(project.get("lighting_preset", "morning")).capitalize(),
		]
	if _current_beat_id.is_empty():
		_beat_label.text = "Beat: —"
	else:
		_beat_label.text = "Beat: %s" % _beat_title(_current_beat_id)
	if _play_btn != null:
		_play_btn.text = "Stop" if stage_director.is_playing() else "Play"
		if not stage_director.is_playing():
			_play_btn.disabled = _project_beats().is_empty()


func _beat_title(beat_id: String) -> String:
	for beat in _project_beats():
		if beat is Dictionary and str(beat.get("id", "")) == beat_id:
			var title := str(beat.get("title", "")).strip_edges()
			return title if not title.is_empty() else beat_id
	return beat_id


func _on_play_pressed() -> void:
	if stage_director == null:
		return
	if stage_director.is_playing():
		stage_director.stop_playback()
	else:
		if _project_beats().is_empty():
			return
		_play_btn.text = "Stop"
		_play_btn.disabled = false
		stage_director.play_project()


func _on_project_changed(_project: Dictionary) -> void:
	_refresh_header()


func _on_scene_loaded(_location_id: String) -> void:
	_refresh_header()


func _on_beat_started(beat_id: String) -> void:
	_current_beat_id = beat_id
	_beat_label.text = "Beat: %s" % _beat_title(beat_id)
	_play_btn.text = "Stop"
	_play_btn.disabled = false


func _on_playback_finished() -> void:
	_current_beat_id = ""
	_beat_label.text = "Beat: —"
	_play_btn.text = "Play"
	_play_btn.disabled = _project_beats().is_empty()

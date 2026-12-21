extends Control
## Phase 3 Stage mode: 3D viewport, Quick Properties, Smart Snap, card timeline and MP4 export.

const TIMELINE_SCENE := preload("res://src/ui/beat_timeline_ui/beat_timeline_ui.tscn")
const SNAP_RADIUS := 1.6
const SNAP_MARKER_COLOR := Color(0.31, 0.55, 1.0, 0.55)
const SNAP_HIGHLIGHT_COLOR := Color(1.0, 0.72, 0.27, 0.95)

signal visual_critic_requested(beat_id: String)
const USER_ANCHOR_KINDS := ["sit", "lean_surface", "stand", "look_target"]
const USER_ANCHOR_LABELS := ["Sit", "Lean", "Stand", "Look"]
const USER_ANCHOR_COLOR := Color(0.92, 0.35, 0.62, 0.78)

var stage_director: StageDirector

var _stage_viewport: SubViewport
var _viewport_wrap: SubViewportContainer
var _world_root: Node3D
var _snap_markers_root: Node3D
var _user_anchor_markers_root: Node3D
var _user_anchor_markers: Dictionary = {}
var _anchor_kind_option: OptionButton
var _add_anchor_toggle: Button
var _user_anchor_list: VBoxContainer
var _anchor_mode: bool = false
var _anchor_kind_index: int = 0
var _snap_markers: Dictionary = {}
var _snap_anchor_ids: Array = []
var _highlight_anchor_id: String = ""
var _dragging_actor_id: String = ""
var _dragging: bool = false
var _drag_previous_anchor: String = ""
var _drag_point: Vector3 = Vector3.ZERO
var _drag_ray_origin: Vector3 = Vector3.ZERO
var _drag_ray_dir: Vector3 = Vector3(0.0, -1.0, 0.0)

var _top_bar_height: float = 84.0
var _play_btn: Button
var _export_btn: Button
var _location_option: OptionButton
var _light_buttons: Dictionary = {}
var _beat_label: Label
var _progress_bar: ProgressBar
var _output_label: Label
var _render_status_label: Label
var _playback_btn_text: String = "Play"
var _current_beat_id: String = ""
var _selected_beat_id: String = ""
var _timeline_ui: Control
var _quick_content: VBoxContainer
var _quick_status: Label
var _current_render_job_id: String = ""

# Optional cloud asset dialog (Phase 5).
var _cloud_button: Button
var _critic_btn: Button
var _cloud_hint_label: Label
var _cloud_dialog: AcceptDialog
var _cloud_guidance_label: Label
var _cloud_prompt_input: LineEdit
var _cloud_kind_option: OptionButton
var _cloud_style_input: LineEdit
var _cloud_auto_rig_check: CheckBox
var _cloud_estimate_button: Button
var _cloud_generate_button: Button
var _cloud_status_label: Label
var _cloud_estimated_cost_usd: float = 0.0
var _cloud_estimate_prompt: String = ""
var _cloud_estimate_kind: String = ""
var _cloud_estimate_style: String = ""
var _cloud_estimated_auto_rig: bool = false
var _motion_prompt_input: LineEdit
var _motion_generate_button: Button
var _motion_status_label: Label
var _motion_pending_cost_usd: float = 0.0
var _motion_pending_prompt: String = ""

# Quick Properties widgets (rebuilt for the selected Beat).
var _shot_option: OptionButton
var _movement_option: OptionButton
var _subject_option: OptionButton
var _action_actor_option: OptionButton
var _action_name_option: OptionButton
var _action_anchor_option: OptionButton
var _action_expression_option: OptionButton
var _action_list: VBoxContainer
var _dialogue_actor_option: OptionButton
var _dialogue_text: TextEdit
var _dialogue_emotion_option: OptionButton
var _dialogue_status: Label
var _music_asset_input: LineEdit
var _music_volume_slider: HSlider


func configure(p_director: StageDirector) -> void:
	stage_director = p_director


func _ready() -> void:
	if stage_director == null:
		stage_director = StageDirector.new()
	theme = StudioTheme.build_theme()
	_build_ui()
	_build_stage()
	_wire_signals()
	_refresh_all()
	call_deferred("_attach_stage")


func _build_ui() -> void:
	var main_vbox := VBoxContainer.new()
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.add_theme_constant_override("separation", 0)
	add_child(main_vbox)

	var top_bar := PanelContainer.new()
	top_bar.custom_minimum_size = Vector2(0, _top_bar_height)
	top_bar.add_theme_stylebox_override("panel", StudioTheme.make_header_style())
	main_vbox.add_child(top_bar)
	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 4)
	top_bar.add_child(top_vbox)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 8)
	top_vbox.add_child(top_hbox)

	var loc_label := Label.new()
	loc_label.text = "Location"
	loc_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	loc_label.add_theme_font_size_override("font_size", 11)
	top_hbox.add_child(loc_label)
	_location_option = OptionButton.new()
	_location_option.custom_minimum_size = Vector2(190, 0)
	_location_option.item_selected.connect(_on_location_selected)
	top_hbox.add_child(_location_option)

	for preset in ["morning", "sunset", "night"]:
		var btn := Button.new()
		btn.text = str(preset).capitalize()
		btn.tooltip_text = "Apply %s lighting" % str(preset)
		btn.pressed.connect(func() -> void: _on_lighting_pressed(str(preset)))
		top_hbox.add_child(btn)
		_light_buttons[str(preset)] = btn

	top_hbox.add_child(VSeparator.new())

	_play_btn = Button.new()
	_play_btn.text = "Play"
	_play_btn.icon = load("res://assets/icons/sparkle.svg")
	_play_btn.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	_play_btn.pressed.connect(_on_play_pressed)
	top_hbox.add_child(_play_btn)

	_export_btn = Button.new()
	_export_btn.text = "Export MP4"
	_export_btn.tooltip_text = "Render the timeline to user://renders/ with FFmpeg"
	_export_btn.pressed.connect(_on_export_pressed)
	top_hbox.add_child(_export_btn)

	_cloud_button = Button.new()
	_cloud_button.text = "Cloud Asset (Optional)"
	_cloud_button.tooltip_text = "Optional paid cloud asset generation (Library-First, disabled by default)"
	_cloud_button.pressed.connect(_open_cloud_dialog)
	top_hbox.add_child(_cloud_button)

	_critic_btn = Button.new()
	_critic_btn.text = "Visual Critic"
	_critic_btn.tooltip_text = "Run the optional Visual Critic on the selected Beat (requires desktop window, configured Flash API, and enabled in Settings)"
	_critic_btn.pressed.connect(_on_visual_critic_pressed)
	top_hbox.add_child(_critic_btn)

	_cloud_hint_label = Label.new()
	_cloud_hint_label.text = "Cloud: off"
	_cloud_hint_label.tooltip_text = "Cloud module is disabled. Enable it in Settings > Cloud (Optional)."
	_cloud_hint_label.add_theme_font_size_override("font_size", 10)
	_cloud_hint_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	top_hbox.add_child(_cloud_hint_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer)

	_beat_label = Label.new()
	_beat_label.text = "Beat: —"
	_beat_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	top_hbox.add_child(_beat_label)

	var progress_hbox := HBoxContainer.new()
	progress_hbox.add_theme_constant_override("separation", 8)
	top_vbox.add_child(progress_hbox)
	_render_status_label = Label.new()
	_render_status_label.text = "Render: idle"
	_render_status_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	_render_status_label.add_theme_font_size_override("font_size", 11)
	progress_hbox.add_child(_render_status_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(190, 0)
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = true
	_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_hbox.add_child(_progress_bar)
	_output_label = Label.new()
	_output_label.text = ""
	_output_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	_output_label.add_theme_font_size_override("font_size", 11)
	_output_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_output_label.custom_minimum_size = Vector2(320, 0)
	_output_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_hbox.add_child(_output_label)

	var center_hbox := HBoxContainer.new()
	center_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_hbox.add_theme_constant_override("separation", 0)
	main_vbox.add_child(center_hbox)

	_viewport_wrap = SubViewportContainer.new()
	_viewport_wrap.name = "StageViewportContainer"
	_viewport_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_wrap.stretch = true
	_viewport_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport_wrap.gui_input.connect(_on_viewport_gui_input)
	center_hbox.add_child(_viewport_wrap)

	_stage_viewport = SubViewport.new()
	_stage_viewport.name = "StageViewport"
	_stage_viewport.own_world_3d = true
	_stage_viewport.msaa_3d = Viewport.MSAA_2X
	_stage_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_wrap.add_child(_stage_viewport)

	var quick_scroll := ScrollContainer.new()
	quick_scroll.custom_minimum_size = Vector2(330, 0)
	quick_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center_hbox.add_child(quick_scroll)
	var quick_panel := PanelContainer.new()
	quick_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_panel.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_PANEL, StudioTheme.BORDER_SUBTLE, 0, 1, 12, 10))
	quick_scroll.add_child(quick_panel)
	_quick_content = VBoxContainer.new()
	_quick_content.add_theme_constant_override("separation", 8)
	quick_panel.add_child(_quick_content)

	var timeline_panel := PanelContainer.new()
	timeline_panel.custom_minimum_size = Vector2(0, 196)
	timeline_panel.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_CANVAS, StudioTheme.BORDER_SUBTLE, 0, 1, 0, 0))
	main_vbox.add_child(timeline_panel)
	_timeline_ui = TIMELINE_SCENE.instantiate()
	_timeline_ui.call("configure", stage_director)
	_timeline_ui.connect("beat_selected", _on_beat_selected)
	timeline_panel.add_child(_timeline_ui)
	_build_cloud_dialog()


func _build_cloud_dialog() -> void:
	_cloud_dialog = AcceptDialog.new()
	_cloud_dialog.title = "Cloud Asset (Optional)"
	_cloud_dialog.ok_button_text = "Close"
	_cloud_dialog.min_size = Vector2i(560, 520)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	_cloud_dialog.add_child(content)

	_cloud_guidance_label = Label.new()
	_cloud_guidance_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cloud_guidance_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	_cloud_guidance_label.text = "Cloud module is disabled. Enable it in Settings > Cloud (Optional) to create unique props, characters or motions from a text prompt."
	content.add_child(_cloud_guidance_label)

	var query_label := Label.new()
	query_label.text = "PROMPT (PROP OR CHARACTER)"
	query_label.add_theme_font_size_override("font_size", 11)
	query_label.add_theme_color_override("font_color", StudioTheme.GOLD)
	content.add_child(query_label)
	_cloud_prompt_input = LineEdit.new()
	_cloud_prompt_input.placeholder_text = "e.g. bronze dragon-shaped candelabra"
	content.add_child(_cloud_prompt_input)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	content.add_child(row)
	_cloud_kind_option = OptionButton.new()
	_cloud_kind_option.add_item("prop")
	_cloud_kind_option.add_item("character")
	row.add_child(_cloud_kind_option)
	_cloud_auto_rig_check = CheckBox.new()
	_cloud_auto_rig_check.text = "Auto-rig skeleton (optional)"
	row.add_child(_cloud_auto_rig_check)

	var style_label := Label.new()
	style_label.text = "STYLE (OPTIONAL)"
	style_label.add_theme_font_size_override("font_size", 10)
	style_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	content.add_child(style_label)
	_cloud_style_input = LineEdit.new()
	_cloud_style_input.placeholder_text = "e.g. stylized"
	content.add_child(_cloud_style_input)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	_cloud_estimate_button = Button.new()
	_cloud_estimate_button.text = "Estimate"
	_cloud_estimate_button.tooltip_text = "Check the local catalog and permanent cache first; otherwise show the estimated cost without generating."
	_cloud_estimate_button.pressed.connect(_on_cloud_estimate_pressed)
	buttons.add_child(_cloud_estimate_button)
	_cloud_generate_button = Button.new()
	_cloud_generate_button.text = "Generate & Place"
	_cloud_generate_button.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	_cloud_generate_button.pressed.connect(_on_cloud_generate_pressed)
	buttons.add_child(_cloud_generate_button)

	_cloud_status_label = Label.new()
	_cloud_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cloud_status_label.add_theme_font_size_override("font_size", 11)
	_cloud_status_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	content.add_child(_cloud_status_label)

	content.add_child(HSeparator.new())
	var motion_label := Label.new()
	motion_label.text = "TEXT-TO-MOTION (OPTIONAL)"
	motion_label.add_theme_font_size_override("font_size", 11)
	motion_label.add_theme_color_override("font_color", StudioTheme.GOLD)
	content.add_child(motion_label)
	_motion_prompt_input = LineEdit.new()
	_motion_prompt_input.placeholder_text = "e.g. slow ceremonial bow"
	content.add_child(_motion_prompt_input)
	_motion_generate_button = Button.new()
	_motion_generate_button.text = "Generate Motion"
	_motion_generate_button.pressed.connect(_on_cloud_motion_pressed)
	content.add_child(_motion_generate_button)
	_motion_status_label = Label.new()
	_motion_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_motion_status_label.add_theme_font_size_override("font_size", 11)
	_motion_status_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	content.add_child(_motion_status_label)

	add_child(_cloud_dialog)
	_refresh_cloud_ui()


func _build_stage() -> void:
	_world_root = Node3D.new()
	_world_root.name = "StageWorld"
	_stage_viewport.add_child(_world_root)
	_snap_markers_root = Node3D.new()
	_snap_markers_root.name = "SnapMarkers"
	_world_root.add_child(_snap_markers_root)
	_user_anchor_markers_root = Node3D.new()
	_user_anchor_markers_root.name = "UserAnchorMarkers"
	_world_root.add_child(_user_anchor_markers_root)


func _attach_stage() -> void:
	if stage_director != null and _world_root != null:
		stage_director.attach_stage_root(_world_root)
		stage_director.set_render_viewport(_stage_viewport)
		apply_performance_profile(PerformanceProfiles.get_saved_preview_profile())
		_refresh_all()


func apply_performance_profile(profile: String) -> Dictionary:
	if _stage_viewport == null:
		return {"ok": false, "error": "Stage viewport is not ready."}
	var environment: Environment = null
	var sun: DirectionalLight3D = null
	if stage_director != null and stage_director.scene_manager != null:
		environment = stage_director.scene_manager.get_environment()
		sun = stage_director.scene_manager.get_sun()
	return PerformanceProfiles.apply_profile(_stage_viewport, environment, sun, profile)


func _wire_signals() -> void:
	if stage_director == null:
		return
	stage_director.project_changed.connect(_on_project_changed)
	stage_director.scene_loaded.connect(_on_scene_loaded)
	stage_director.beat_started.connect(_on_beat_started)
	stage_director.playback_finished.connect(_on_playback_finished)
	stage_director.render_progress.connect(_on_render_progress)
	stage_director.render_finished.connect(_on_render_finished)


# ── Header / shared refresh ───────────────────────────────────────────────

func _project() -> Dictionary:
	if stage_director == null or stage_director.studio_core == null:
		return {}
	return stage_director.studio_core.project_state


func _project_beats() -> Array:
	var beats: Variant = _project().get("beats", [])
	return beats if beats is Array else []


func _refresh_all() -> void:
	_refresh_location_options()
	_refresh_header()
	_refresh_timeline_selection()
	_rebuild_quick_panel()
	_refresh_user_anchor_markers()
	_refresh_cloud_ui()


func _refresh_location_options() -> void:
	if _location_option == null or stage_director == null:
		return
	var project := _project()
	_location_option.set_block_signals(true)
	_location_option.clear()
	var current_id := str(project.get("location_id", ""))
	var ids: Array = []
	for entry in stage_director.location_catalog.list_locations():
		if entry is Dictionary:
			_location_option.add_item(str(entry.get("name", entry.get("id", ""))))
			var idx := _location_option.item_count - 1
			_location_option.set_item_metadata(idx, str(entry.get("id", "")))
			ids.append(str(entry.get("id", "")))
			if str(entry.get("id", "")) == current_id:
				_location_option.select(idx)
	if current_id.is_empty():
		_location_option.add_item("— Select location —")
		_location_option.set_item_metadata(_location_option.item_count - 1, "")
		_location_option.select(_location_option.item_count - 1)
	_location_option.set_block_signals(false)
	var active_preset := str(project.get("lighting_preset", ""))
	for preset in _light_buttons.keys():
		StudioTheme.apply_pill_state(_light_buttons[preset], str(preset) == active_preset)


func _refresh_header() -> void:
	if stage_director == null or _play_btn == null:
		return
	if _current_beat_id.is_empty():
		_beat_label.text = "Beat: —"
	else:
		_beat_label.text = "Beat: %s" % _beat_title(_current_beat_id)
	_play_btn.text = "Stop" if stage_director.is_playing() else "Play"
	if not stage_director.is_playing():
		_play_btn.disabled = _project_beats().is_empty()
	if _export_btn != null:
		_export_btn.disabled = _project_beats().is_empty() or stage_director.is_playing() or not _current_render_job_id.is_empty()


func _beat_title(beat_id: String) -> String:
	for beat in _project_beats():
		if beat is Dictionary and str(beat.get("id", "")) == beat_id:
			var title := str(beat.get("title", "")).strip_edges()
			return title if not title.is_empty() else beat_id
	return beat_id


func _get_beat(beat_id: String) -> Dictionary:
	for beat in _project_beats():
		if beat is Dictionary and str(beat.get("id", "")) == beat_id:
			return beat
	return {}


func _refresh_timeline_selection() -> void:
	if not _selected_beat_id.is_empty() and _get_beat(_selected_beat_id).is_empty():
		_selected_beat_id = ""
	if _timeline_ui != null and not _selected_beat_id.is_empty():
		_timeline_ui.call("select_beat", _selected_beat_id)


# ── Top bar actions ───────────────────────────────────────────────────────

func _on_location_selected(index: int) -> void:
	if stage_director == null:
		return
	var location_id := str(_location_option.get_item_metadata(index))
	if location_id.is_empty():
		return
	var result := stage_director.setup_scene({"location_id": location_id}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Location failed: %s" % str(result.get("error", "")))


func _on_lighting_pressed(preset: String) -> void:
	if stage_director == null:
		return
	var location_id := str(_project().get("location_id", ""))
	if location_id.is_empty():
		_set_status("Select a location before changing lighting.")
		return
	var result := stage_director.setup_scene({"location_id": location_id, "lighting_preset": preset}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Lighting failed: %s" % str(result.get("error", "")))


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


func _on_export_pressed() -> void:
	if stage_director == null:
		return
	var result := stage_director.render_video({"resolution": "720p", "fps": 30, "quality": "standard"}, "ui")
	if bool(result.get("ok", false)):
		_current_render_job_id = str(result.get("job_id", ""))
		_progress_bar.value = 0.0
		_output_label.text = str(result.get("output_path", ""))
		_render_status_label.text = "Render: starting"
		_refresh_header()
	else:
		_set_status("Export failed: %s" % str(result.get("error", "")))


func _on_visual_critic_pressed() -> void:
	if _critic_btn != null:
		_critic_btn.disabled = true
		_critic_btn.text = "Critic..."
	var beat_id := _selected_beat_id
	if beat_id.is_empty() and not _project_beats().is_empty():
		beat_id = str((_project_beats()[0] as Dictionary).get("id", ""))
	visual_critic_requested.emit(beat_id)


func show_visual_critic_result(result: Dictionary) -> void:
	if _critic_btn != null:
		_critic_btn.disabled = false
		_critic_btn.text = "Visual Critic"
	if bool(result.get("skipped", false)) and str(result.get("reason", "")) == "disabled":
		_set_status("Visual Critic is disabled. Enable it in Settings > Critic & Performance.")
		return
	if not bool(result.get("ok", false)):
		_set_status("Visual Critic failed: %s" % str(result.get("error", "Unknown error.")))
		return
	var issue_count := (result.get("issues", []) as Array).size()
	var applied_count := (result.get("applied", []) as Array).size()
	var rounds := int(result.get("rounds", 0))
	if issue_count == 0:
		_set_status("Visual Critic: no framing issues found (rounds: %d)." % rounds)
	else:
		_set_status("Visual Critic: %d issue(s), %d correction(s) applied (rounds: %d)." % [issue_count, applied_count, rounds])


# ── Optional Cloud Asset section (Phase 5) ───────────────────────────────

func refresh_cloud_ui() -> void:
	_refresh_cloud_ui()


func _refresh_cloud_ui() -> void:
	var enabled := stage_director != null and stage_director.is_cloud_enabled()
	if _cloud_button != null:
		_cloud_button.disabled = not enabled
		_cloud_button.tooltip_text = (
			"Optional paid cloud asset generation (Library-First, explicit cost confirmation)"
			if enabled
			else "Cloud module is disabled. Enable it in Settings > Cloud (Optional)."
		)
	if _cloud_hint_label != null:
		_cloud_hint_label.visible = not enabled
		_cloud_hint_label.text = "Cloud: off"
	if _cloud_guidance_label != null:
		_cloud_guidance_label.visible = not enabled
	if _cloud_prompt_input != null:
		_cloud_prompt_input.editable = enabled
	if _cloud_kind_option != null:
		_cloud_kind_option.disabled = not enabled
	if _cloud_style_input != null:
		_cloud_style_input.editable = enabled
	if _cloud_auto_rig_check != null:
		_cloud_auto_rig_check.disabled = not enabled
	if _cloud_estimate_button != null:
		_cloud_estimate_button.disabled = not enabled
	if _cloud_generate_button != null:
		_cloud_generate_button.disabled = not enabled
	if _motion_prompt_input != null:
		_motion_prompt_input.editable = enabled
	if _motion_generate_button != null:
		_motion_generate_button.disabled = not enabled


func _open_cloud_dialog() -> void:
	if _cloud_dialog == null:
		return
	if stage_director == null or not stage_director.is_cloud_enabled():
		_refresh_cloud_ui()
		_cloud_status_label.text = StageDirector.CLOUD_DISABLED_ERROR if stage_director != null else "Cloud module is disabled."
		return
	_refresh_cloud_ui()
	_cloud_dialog.popup_centered(Vector2i(560, 520))


func _cloud_prompt_style() -> String:
	return _cloud_style_input.text.strip_edges() if _cloud_style_input != null else ""


func _cloud_prompt_kind() -> String:
	if _cloud_kind_option == null or _cloud_kind_option.item_count == 0:
		return "prop"
	return _cloud_kind_option.get_item_text(_cloud_kind_option.selected)


func _cloud_estimate_matches(prompt: String, kind: String, style: String, auto_rig: bool) -> bool:
	return (
		not _cloud_estimate_prompt.is_empty()
		and _cloud_estimate_prompt == prompt
		and _cloud_estimate_kind == kind
		and _cloud_estimate_style == style
		and _cloud_estimated_auto_rig == auto_rig
	)


func _on_cloud_estimate_pressed() -> void:
	if stage_director == null:
		return
	if not stage_director.is_cloud_enabled():
		_cloud_status_label.text = StageDirector.CLOUD_DISABLED_ERROR
		return
	var prompt := _cloud_prompt_input.text.strip_edges()
	if prompt.is_empty():
		_cloud_status_label.text = "Enter a prompt first."
		return
	var kind := _cloud_prompt_kind()
	var style := _cloud_prompt_style()
	var auto_rig := _cloud_auto_rig_check.button_pressed
	var args: Dictionary = {"query": prompt, "kind": kind, "auto_rig": auto_rig}
	if not style.is_empty():
		args["style"] = style
	var result := stage_director.create_cloud_asset(args, "ui")
	_cloud_estimated_cost_usd = 0.0
	_cloud_estimate_prompt = ""
	_cloud_estimate_kind = ""
	_cloud_estimate_style = ""
	_cloud_estimated_auto_rig = false
	if bool(result.get("ok", false)):
		var via := str(result.get("via", ""))
		if via == "local_catalog":
			_cloud_status_label.text = "Found in the local catalog (no cost). Placed as '%s'." % str(result.get("placed", {}).get("id", ""))
		elif via == "cache":
			_cloud_status_label.text = "Found in the permanent cache (no cost). Placed as '%s'." % str(result.get("placed", {}).get("id", ""))
		else:
			_cloud_status_label.text = "Generated and placed (cost $%.4f)." % float(result.get("cost_usd", 0.0))
			_show_cloud_warnings(result)
		return
	if bool(result.get("needs_confirmation", false)):
		_cloud_estimated_cost_usd = float(result.get("estimated_cost_usd", 0.0))
		_cloud_estimate_prompt = prompt
		_cloud_estimate_kind = kind
		_cloud_estimate_style = style
		_cloud_estimated_auto_rig = auto_rig
		_cloud_status_label.text = "Estimated cost: $%.4f USD. Press 'Generate & Place' to confirm and generate." % _cloud_estimated_cost_usd
		return
	_cloud_status_label.text = "Estimate failed: %s" % str(result.get("error", "unknown error"))


func _on_cloud_generate_pressed() -> void:
	if stage_director == null:
		return
	if not stage_director.is_cloud_enabled():
		_cloud_status_label.text = StageDirector.CLOUD_DISABLED_ERROR
		return
	var prompt := _cloud_prompt_input.text.strip_edges()
	if prompt.is_empty():
		_cloud_status_label.text = "Enter a prompt first."
		return
	var kind := _cloud_prompt_kind()
	var style := _cloud_prompt_style()
	var auto_rig := _cloud_auto_rig_check.button_pressed
	var args: Dictionary = {"query": prompt, "kind": kind, "auto_rig": auto_rig}
	if not style.is_empty():
		args["style"] = style
	if _cloud_estimate_matches(prompt, kind, style, auto_rig):
		args["confirm_cost_usd"] = _cloud_estimated_cost_usd
	var result := stage_director.create_cloud_asset(args, "ui")
	if bool(result.get("ok", false)):
		var via := str(result.get("via", ""))
		if via == "local_catalog":
			_cloud_status_label.text = "Placed from the local catalog (cost $0)."
		elif via == "cache":
			_cloud_status_label.text = "Placed from the permanent cache (cost $0)."
		else:
			_cloud_status_label.text = "Generated and placed for $%.4f (license: %s)." % [
				float(result.get("cost_usd", 0.0)), str(result.get("license", ""))
			]
		_cloud_estimate_prompt = ""
		_cloud_estimated_cost_usd = 0.0
		_show_cloud_warnings(result)
	elif bool(result.get("needs_confirmation", false)):
		_cloud_estimated_cost_usd = float(result.get("estimated_cost_usd", 0.0))
		_cloud_estimate_prompt = prompt
		_cloud_estimate_kind = kind
		_cloud_estimate_style = style
		_cloud_estimated_auto_rig = auto_rig
		_cloud_status_label.text = "Cost confirmation required: $%.4f USD. Press 'Generate & Place' again to confirm." % _cloud_estimated_cost_usd
	elif bool(result.get("disabled", false)):
		_cloud_status_label.text = str(result.get("error", "Cloud module is disabled."))
	else:
		_cloud_status_label.text = "Generation failed: %s" % str(result.get("error", "unknown error"))


func _show_cloud_warnings(result: Dictionary) -> void:
	var warnings: Variant = result.get("warnings", [])
	if warnings is Array and not (warnings as Array).is_empty():
		var text := ""
		for warning in warnings:
			if not text.is_empty():
				text += " "
			text += str(warning)
		_cloud_status_label.text += " " + text


func _on_cloud_motion_pressed() -> void:
	if stage_director == null:
		return
	if not stage_director.is_cloud_enabled():
		_motion_status_label.text = StageDirector.CLOUD_DISABLED_ERROR
		return
	var prompt := _motion_prompt_input.text.strip_edges()
	if prompt.is_empty():
		_motion_status_label.text = "Enter a motion prompt first."
		return
	var args: Dictionary = {"prompt": prompt}
	if not _motion_pending_prompt.is_empty() and _motion_pending_prompt == prompt:
		args["confirm_cost_usd"] = _motion_pending_cost_usd
	var result := stage_director.generate_cloud_motion(args, "ui")
	if bool(result.get("ok", false)):
		_motion_pending_prompt = ""
		_motion_pending_cost_usd = 0.0
		var via := str(result.get("via", ""))
		_motion_status_label.text = "Motion %s (%s, %d clip(s), cost $%.4f, license %s)." % [
			"loaded from cache" if via == "cache" else "generated",
			str(result.get("format", "")),
			(result.get("clips", []) as Array).size(),
			float(result.get("cost_usd", 0.0)),
			str(result.get("license", "")),
		]
		var warnings: Variant = result.get("warnings", [])
		if warnings is Array and not (warnings as Array).is_empty():
			_motion_status_label.text += " " + " ".join(warnings)
	elif bool(result.get("needs_confirmation", false)):
		_motion_pending_cost_usd = float(result.get("estimated_cost_usd", 0.0))
		_motion_pending_prompt = prompt
		_motion_status_label.text = "Cost confirmation required: $%.4f USD. Press 'Generate Motion' again to confirm." % _motion_pending_cost_usd
	elif bool(result.get("disabled", false)):
		_motion_status_label.text = str(result.get("error", "Cloud module is disabled."))
	else:
		_motion_status_label.text = "Motion failed: %s" % str(result.get("error", "unknown error"))


func _on_render_progress(job_id: String, fraction: float, label: String) -> void:
	if job_id != _current_render_job_id:
		return
	_progress_bar.value = clampf(fraction, 0.0, 1.0)
	_render_status_label.text = "Render: %s" % label


func _on_render_finished(job_id: String, result: Dictionary) -> void:
	if job_id != _current_render_job_id:
		return
	_current_render_job_id = ""
	if bool(result.get("ok", false)):
		_progress_bar.value = 1.0
		_render_status_label.text = "Render: done"
		_output_label.text = str(result.get("output_path", ""))
	else:
		_render_status_label.text = "Render: error"
		_set_status("Render failed: %s" % str(result.get("error", "")))
	_refresh_header()


func _set_status(text_value: String) -> void:
	if _quick_status != null:
		_quick_status.text = text_value
	if _render_status_label != null and not text_value.is_empty():
		_render_status_label.text = text_value


# ── Timeline / project events ─────────────────────────────────────────────

func _on_beat_selected(beat_id: String) -> void:
	_selected_beat_id = beat_id
	_rebuild_quick_panel()


func _on_project_changed(_project: Dictionary) -> void:
	_cancel_drag()
	_refresh_all()


func _on_scene_loaded(_location_id: String) -> void:
	_cancel_drag()
	_refresh_all()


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
	_refresh_header()


# ── Quick Properties panel ────────────────────────────────────────────────

func _rebuild_quick_panel() -> void:
	if _quick_content == null:
		return
	for child in _quick_content.get_children():
		_quick_content.remove_child(child)
		child.queue_free()
	_shot_option = null
	_movement_option = null
	_subject_option = null
	_action_actor_option = null
	_action_name_option = null
	_action_anchor_option = null
	_action_expression_option = null
	_action_list = null
	_dialogue_actor_option = null
	_dialogue_text = null
	_dialogue_emotion_option = null
	_dialogue_status = null
	_music_asset_input = null
	_music_volume_slider = null
	_anchor_kind_option = null
	_add_anchor_toggle = null
	_user_anchor_list = null

	var title := Label.new()
	title.text = "QUICK PROPERTIES"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	_quick_content.add_child(title)
	_quick_status = Label.new()
	_quick_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quick_status.add_theme_font_size_override("font_size", 11)
	_quick_status.add_theme_color_override("font_color", StudioTheme.DANGER)
	_quick_content.add_child(_quick_status)
	_build_anchor_section()

	var beat := _get_beat(_selected_beat_id)
	if beat.is_empty():
		var hint := Label.new()
		hint.text = "Select a Beat card below to edit its camera, actions and dialogue."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
		_quick_content.add_child(hint)
		_build_music_section()
		return

	var cast_ids := _cast_ids()
	var beat_title := Label.new()
	beat_title.text = "%s — %s" % [_selected_beat_id, str(beat.get("title", "")).strip_edges()]
	beat_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	beat_title.add_theme_font_size_override("font_size", 14)
	_quick_content.add_child(beat_title)

	# Camera
	_quick_content.add_child(_section_label("CAMERA"))
	var camera: Dictionary = beat.get("camera", {}) if beat.get("camera", {}) is Dictionary else {}
	_shot_option = _make_option(BeatTimeline.SHOTS, str(camera.get("shot", "medium")), "Shot")
	_movement_option = _make_option(BeatTimeline.CAMERA_MOVEMENTS, str(camera.get("movement", "static")), "Movement")
	_subject_option = _make_option(cast_ids, str(camera.get("subject", "")), "Subject")
	var camera_btn := Button.new()
	camera_btn.text = "Apply Camera"
	camera_btn.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	camera_btn.pressed.connect(_on_apply_camera)
	_quick_content.add_child(camera_btn)

	# Actions
	_quick_content.add_child(_section_label("ACTIONS"))
	_action_list = VBoxContainer.new()
	_action_list.add_theme_constant_override("separation", 4)
	_quick_content.add_child(_action_list)
	var actions: Array = beat.get("actions", []) if beat.get("actions", []) is Array else []
	if actions.is_empty():
		var none_label := Label.new()
		none_label.text = "No actions."
		none_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
		none_label.add_theme_font_size_override("font_size", 11)
		_action_list.add_child(none_label)
	for i in range(actions.size()):
		if not (actions[i] is Dictionary):
			continue
		var action: Dictionary = actions[i]
		var row := HBoxContainer.new()
		var action_label := Label.new()
		action_label.text = "%s · %s%s%s" % [
			str(action.get("actor_id", "?")),
			str(action.get("action", "?")),
			(" @ " + str(action.get("target_anchor", ""))) if action.has("target_anchor") else "",
			(" · " + str(action.get("expression", ""))) if action.has("expression") else "",
		]
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_label.add_theme_font_size_override("font_size", 11)
		row.add_child(action_label)
		var remove_btn := Button.new()
		remove_btn.text = "Remove"
		remove_btn.add_theme_font_size_override("font_size", 10)
		remove_btn.pressed.connect(func() -> void: _on_remove_action(i))
		row.add_child(remove_btn)
		_action_list.add_child(row)

	var add_form := VBoxContainer.new()
	add_form.add_theme_constant_override("separation", 4)
	_quick_content.add_child(add_form)
	_action_actor_option = _make_option(cast_ids, str(cast_ids[0]) if not cast_ids.is_empty() else "", "Actor")
	_action_name_option = _make_option(HumanoidActions.ACTION_NAMES, "wave", "Action")
	var anchor_ids := _walkable_anchor_ids()
	_action_anchor_option = _make_option(["none"] + anchor_ids, "none", "Anchor (optional)")
	_action_expression_option = _make_option(["none"] + BeatTimeline.EXPRESSIONS, "none", "Expression (optional)")
	var add_action_btn := Button.new()
	add_action_btn.text = "+ Add Action"
	add_action_btn.pressed.connect(_on_add_action)
	add_form.add_child(add_action_btn)

	# Dialogue
	_quick_content.add_child(_section_label("DIALOGUE"))
	var dialogue: Dictionary = beat.get("dialogue", {}) if beat.get("dialogue", {}) is Dictionary else {}
	_dialogue_actor_option = _make_option(cast_ids, str(dialogue.get("actor_id", cast_ids[0] if not cast_ids.is_empty() else "")), "Speaking actor")
	_dialogue_text = TextEdit.new()
	_dialogue_text.custom_minimum_size = Vector2(0, 64)
	_dialogue_text.text = str(dialogue.get("text", ""))
	_dialogue_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_quick_content.add_child(_dialogue_text)
	_dialogue_emotion_option = _make_option(BeatTimeline.DIALOGUE_EMOTIONS, str(dialogue.get("emotion", "neutral")), "Emotion")
	var voice_btn := Button.new()
	voice_btn.text = "Generate Voice"
	voice_btn.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	voice_btn.pressed.connect(_on_generate_voice)
	_quick_content.add_child(voice_btn)
	_dialogue_status = Label.new()
	_dialogue_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_status.add_theme_font_size_override("font_size", 11)
	_dialogue_status.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	if dialogue is Dictionary and not dialogue.is_empty():
		_dialogue_status.text = "Cached audio: %s" % str(dialogue.get("audio_cache_path", ""))
	_quick_content.add_child(_dialogue_status)

	_build_music_section()


func _build_anchor_section() -> void:
	_quick_content.add_child(_section_label("ANCHORS"))
	var location_id := str(_project().get("location_id", ""))
	if stage_director == null or location_id.is_empty():
		var hint := Label.new()
		hint.text = "Select a location to edit semantic anchors."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
		_quick_content.add_child(hint)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_quick_content.add_child(row)
	_anchor_kind_option = OptionButton.new()
	_anchor_kind_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for label_text in USER_ANCHOR_LABELS:
		_anchor_kind_option.add_item(str(label_text))
	_anchor_kind_option.select(clampi(_anchor_kind_index, 0, USER_ANCHOR_KINDS.size() - 1))
	_anchor_kind_option.item_selected.connect(func(index: int) -> void:
		_anchor_kind_index = index
	)
	row.add_child(_anchor_kind_option)
	_add_anchor_toggle = Button.new()
	_add_anchor_toggle.toggle_mode = true
	_add_anchor_toggle.text = "Add Anchor (Click Scene)" if not _anchor_mode else "Cancel Anchor Placement"
	_add_anchor_toggle.button_pressed = _anchor_mode
	_add_anchor_toggle.tooltip_text = "Click the floor/scene to add the selected anchor kind. Undo/Redo is supported."
	_add_anchor_toggle.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	_add_anchor_toggle.pressed.connect(_on_add_anchor_toggled)
	row.add_child(_add_anchor_toggle)

	_user_anchor_list = VBoxContainer.new()
	_user_anchor_list.add_theme_constant_override("separation", 4)
	_quick_content.add_child(_user_anchor_list)
	var user_anchors := _user_anchors()
	if user_anchors.is_empty():
		var none_label := Label.new()
		none_label.text = "No user anchors yet."
		none_label.add_theme_font_size_override("font_size", 10)
		none_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
		_user_anchor_list.add_child(none_label)
	else:
		for anchor in user_anchors:
			var anchor_row := HBoxContainer.new()
			var anchor_label := Label.new()
			anchor_label.text = "%s · %s" % [str(anchor.get("label", "")), str(anchor.get("kind", ""))]
			anchor_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			anchor_label.add_theme_font_size_override("font_size", 10)
			anchor_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			anchor_row.add_child(anchor_label)
			var remove_btn := Button.new()
			remove_btn.text = "Remove"
			remove_btn.add_theme_font_size_override("font_size", 9)
			var remove_id := str(anchor.get("id", ""))
			remove_btn.pressed.connect(func() -> void: _on_remove_user_anchor(remove_id))
			anchor_row.add_child(remove_btn)
			_user_anchor_list.add_child(anchor_row)


func _user_anchors() -> Array:
	var out: Array = []
	if stage_director == null or stage_director.anchor_system == null:
		return out
	for anchor in stage_director.anchor_system.location.get("anchors", []):
		if anchor is Dictionary and str(anchor.get("id", "")).begins_with("user_"):
			out.append(anchor)
	return out


func _on_add_anchor_toggled() -> void:
	if stage_director == null or _add_anchor_toggle == null:
		return
	if not _add_anchor_toggle.button_pressed:
		_anchor_mode = false
		_add_anchor_toggle.text = "Add Anchor (Click Scene)"
		return
	if str(_project().get("location_id", "")).is_empty():
		_add_anchor_toggle.button_pressed = false
		_anchor_mode = false
		_set_status("Select a location before adding anchors.")
		return
	_anchor_mode = true
	_add_anchor_toggle.text = "Cancel Anchor Placement"
	_set_status("Anchor placement active: click the floor/scene.")


func _on_remove_user_anchor(anchor_id: String) -> void:
	if stage_director == null or anchor_id.is_empty():
		return
	_anchor_mode = false
	var result := stage_director.remove_anchor({"anchor_id": anchor_id}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Remove anchor failed: %s" % str(result.get("error", "")))


func _current_anchor_kind() -> String:
	if USER_ANCHOR_KINDS.is_empty():
		return "stand"
	return str(USER_ANCHOR_KINDS[clampi(_anchor_kind_index, 0, USER_ANCHOR_KINDS.size() - 1)])


func _handle_anchor_click(local_pos: Vector2) -> void:
	if stage_director == null:
		return
	var kind := _current_anchor_kind()
	var ray := _mouse_ray(local_pos)
	if ray.is_empty():
		_set_status("Could not project the camera ray.")
		return
	var origin: Vector3 = ray.get("origin", Vector3.ZERO)
	var direction: Vector3 = ray.get("direction", Vector3.FORWARD)
	var point := Vector3.ZERO
	if kind == "look_target":
		var hit := _raycast_scene(origin, direction)
		if not hit.is_empty():
			point = hit.get("position", Vector3.ZERO)
		else:
			var floor_hit: Variant = _intersect_floor_plane(origin, direction)
			if floor_hit == null:
				_set_status("Click an object surface or the floor for a look target.")
				return
			point = (floor_hit as Vector3) + Vector3(0.0, 1.2, 0.0)
	else:
		var floor_hit: Variant = _intersect_floor_plane(origin, direction)
		if floor_hit == null:
			_set_status("Click the floor (y=0) to place this anchor.")
			return
		point = floor_hit
	if stage_director.scene_manager.has_room_bounds():
		var room_bounds: AABB = stage_director.scene_manager.get_room_bounds()
		if point.x < room_bounds.position.x - 0.05 or point.x > room_bounds.position.x + room_bounds.size.x + 0.05:
			_set_status("Anchor point is outside the room.")
			return
		if point.z < room_bounds.position.z - 0.05 or point.z > room_bounds.position.z + room_bounds.size.z + 0.05:
			_set_status("Anchor point is outside the room.")
			return
	var position_array := [point.x, point.y, point.z]
	var forward := stage_director.suggest_anchor_forward(kind, position_array)
	_anchor_mode = false
	if _add_anchor_toggle != null:
		_add_anchor_toggle.button_pressed = false
		_add_anchor_toggle.text = "Add Anchor (Click Scene)"
	var result := stage_director.add_anchor({
		"kind": kind,
		"position": position_array,
		"forward": forward,
	}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Add anchor failed: %s" % str(result.get("error", "")))
	else:
		var anchor: Dictionary = result.get("anchor", {}) if result.get("anchor", null) is Dictionary else {}
		_set_status("Added anchor: %s" % str(anchor.get("id", "")))


func _intersect_floor_plane(origin: Vector3, direction: Vector3) -> Variant:
	if absf(direction.y) < 0.0001:
		return null
	var distance := -origin.y / direction.y
	if distance <= 0.0:
		return null
	return origin + direction * distance


func _raycast_scene(origin: Vector3, direction: Vector3) -> Dictionary:
	if _world_root == null or not _world_root.is_inside_tree():
		return {}
	var space_state := _world_root.get_world_3d().direct_space_state
	if space_state == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 80.0, 1)
	return space_state.intersect_ray(query)


func _refresh_user_anchor_markers() -> void:
	if _user_anchor_markers_root == null:
		return
	for marker_id in _user_anchor_markers.keys():
		var marker: Variant = _user_anchor_markers[marker_id]
		if marker != null and is_instance_valid(marker):
			(marker as Node).queue_free()
	_user_anchor_markers.clear()
	for anchor in _user_anchors():
		var pos := Vector3.ZERO
		var position_value: Variant = anchor.get("position", [0.0, 0.0, 0.0])
		if position_value is Array and (position_value as Array).size() >= 3:
			pos = Vector3(float(position_value[0]), float(position_value[1]), float(position_value[2]))
		var marker := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.09
		sphere.height = 0.18
		sphere.radial_segments = 12
		sphere.rings = 6
		marker.mesh = sphere
		marker.position = pos + Vector3(0.0, 0.08 if str(anchor.get("kind", "")) != "look_target" else 0.0, 0.0)
		marker.name = "UserAnchor_%s" % str(anchor.get("id", ""))
		var mat := StandardMaterial3D.new()
		mat.albedo_color = USER_ANCHOR_COLOR
		mat.emission_enabled = true
		mat.emission = Color(0.75, 0.16, 0.42)
		mat.emission_energy_multiplier = 0.8
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		marker.material_override = mat
		_user_anchor_markers_root.add_child(marker)
		_user_anchor_markers[str(anchor.get("id", ""))] = marker


func _build_music_section() -> void:
	_quick_content.add_child(_section_label("MUSIC"))
	var music: Dictionary = _project().get("music", {}) if _project().get("music", null) is Dictionary else {}
	_music_asset_input = LineEdit.new()
	_music_asset_input.text = str(music.get("asset", ""))
	_music_asset_input.placeholder_text = "res://assets/audio/ambient_loop.wav"
	_quick_content.add_child(_music_asset_input)
	_music_volume_slider = HSlider.new()
	_music_volume_slider.min_value = 0.0
	_music_volume_slider.max_value = 1.0
	_music_volume_slider.step = 0.05
	_music_volume_slider.value = float(music.get("volume", 0.35))
	_quick_content.add_child(_music_volume_slider)
	var apply_music := Button.new()
	apply_music.text = "Apply Music"
	apply_music.pressed.connect(_on_apply_music)
	_quick_content.add_child(apply_music)


func _section_label(text_value: String) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", StudioTheme.GOLD)
	return label


func _make_option(values: Array, selected_value: String, label_text: String) -> OptionButton:
	var caption := Label.new()
	caption.text = label_text
	caption.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	caption.add_theme_font_size_override("font_size", 10)
	_quick_content.add_child(caption)
	var option := OptionButton.new()
	for value in values:
		option.add_item(str(value))
		if str(value) == selected_value:
			option.select(option.item_count - 1)
	if option.item_count > 0 and option.selected < 0:
		option.select(0)
	_quick_content.add_child(option)
	return option


func _cast_ids() -> Array:
	var ids: Array = []
	var cast: Array = _project().get("cast", []) if _project().get("cast", []) is Array else []
	for entry in cast:
		if entry is Dictionary:
			ids.append(str(entry.get("actor_id", "")))
	return ids


func _walkable_anchor_ids() -> Array:
	var ids: Array = []
	if stage_director == null or stage_director.anchor_system == null:
		return ids
	var location: Dictionary = stage_director.anchor_system.location
	for anchor in location.get("anchors", []):
		if anchor is Dictionary and AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
			ids.append(str(anchor.get("id", "")))
	return ids


func _on_apply_camera() -> void:
	if _selected_beat_id.is_empty():
		return
	var shot := _shot_option.get_item_text(_shot_option.selected)
	var movement := _movement_option.get_item_text(_movement_option.selected)
	var subject := _subject_option.get_item_text(_subject_option.selected) if _subject_option.item_count > 0 else ""
	var result := stage_director.set_camera_shot({
		"beat_id": _selected_beat_id,
		"shot": shot,
		"movement": movement,
		"subject": subject,
	}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Camera failed: %s" % str(result.get("error", "")))


func _on_add_action() -> void:
	var beat := _get_beat(_selected_beat_id)
	if beat.is_empty():
		return
	var actions: Array = (beat.get("actions", []) as Array).duplicate(true) if beat.get("actions", []) is Array else []
	var action: Dictionary = {
		"actor_id": _action_actor_option.get_item_text(_action_actor_option.selected),
		"action": _action_name_option.get_item_text(_action_name_option.selected),
	}
	var anchor_choice := _action_anchor_option.get_item_text(_action_anchor_option.selected)
	if anchor_choice != "none":
		action["target_anchor"] = anchor_choice
	var expression_choice := _action_expression_option.get_item_text(_action_expression_option.selected)
	if expression_choice != "none":
		action["expression"] = expression_choice
	actions.append(action)
	var result := stage_director.add_or_update_beat({"beat_id": _selected_beat_id, "actions": actions}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Action failed: %s" % str(result.get("error", "")))


func _on_remove_action(index: int) -> void:
	var beat := _get_beat(_selected_beat_id)
	if beat.is_empty():
		return
	var actions: Array = (beat.get("actions", []) as Array).duplicate(true) if beat.get("actions", []) is Array else []
	if index < 0 or index >= actions.size():
		return
	actions.remove_at(index)
	var result := stage_director.add_or_update_beat({"beat_id": _selected_beat_id, "actions": actions}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Remove action failed: %s" % str(result.get("error", "")))


func _on_generate_voice() -> void:
	if _selected_beat_id.is_empty():
		return
	if _dialogue_text == null:
		return
	var text := _dialogue_text.text.strip_edges()
	if text.is_empty():
		if _dialogue_status != null:
			_dialogue_status.text = "Enter dialogue text first."
		return
	var result := stage_director.add_dialogue({
		"beat_id": _selected_beat_id,
		"actor_id": _dialogue_actor_option.get_item_text(_dialogue_actor_option.selected),
		"text": text,
		"emotion": _dialogue_emotion_option.get_item_text(_dialogue_emotion_option.selected),
	}, "ui")
	if bool(result.get("ok", false)):
		var data: Dictionary = result.get("data", {})
		var audio: Dictionary = data.get("audio", {}) if data.get("audio", null) is Dictionary else {}
		if _dialogue_status != null:
			_dialogue_status.text = "Voice ready (%.2fs, %s): %s" % [
				float(audio.get("duration_sec", 0.0)),
				"cached" if bool(audio.get("cached", false)) else str(audio.get("backend", "")),
				str(audio.get("path", "")),
			]
	else:
		if _dialogue_status != null:
			_dialogue_status.text = "Voice failed: %s" % str(result.get("error", ""))
		_set_status("Voice failed: %s" % str(result.get("error", "")))


func _on_apply_music() -> void:
	if stage_director == null or _music_asset_input == null:
		return
	var result := stage_director.set_music({
		"asset": _music_asset_input.text.strip_edges(),
		"volume": _music_volume_slider.value,
	}, "ui")
	if not bool(result.get("ok", false)):
		_set_status("Music failed: %s" % str(result.get("error", "")))


# ── Smart Snap ────────────────────────────────────────────────────────────

func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _anchor_mode:
				_handle_anchor_click(mb.position)
				accept_event()
				return
			var ray := _mouse_ray(mb.position)
			var actor_id := _pick_actor(ray.get("origin", Vector3.ZERO), ray.get("direction", Vector3.FORWARD))
			if not actor_id.is_empty():
				_begin_actor_drag(actor_id)
				accept_event()
		elif _dragging:
			_finish_actor_drag()
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var ray := _mouse_ray(mm.position)
		_update_drag_plane(ray.get("origin", Vector3.ZERO), ray.get("direction", Vector3.FORWARD))
		accept_event()


func _mouse_ray(local_pos: Vector2) -> Dictionary:
	var camera := _stage_viewport.get_camera_3d() if _stage_viewport != null else null
	if camera == null and stage_director != null:
		camera = stage_director.scene_manager.get_camera()
	if camera == null or _viewport_wrap == null:
		return {}
	var wrap_size := _viewport_wrap.size
	if wrap_size.x <= 0.0 or wrap_size.y <= 0.0:
		return {}
	var vp_pos := Vector2(
		local_pos.x / wrap_size.x * float(_stage_viewport.size.x),
		local_pos.y / wrap_size.y * float(_stage_viewport.size.y)
	)
	# The camera can be in another viewport; use its global projection matrices and its own viewport size safely.
	if camera.is_inside_tree() and camera.get_viewport() != null and camera.get_viewport() != _stage_viewport:
		var cam_vp := camera.get_viewport()
		vp_pos = Vector2(
			local_pos.x / wrap_size.x * float(cam_vp.get_visible_rect().size.x),
			local_pos.y / wrap_size.y * float(cam_vp.get_visible_rect().size.y)
		)
	return {
		"origin": camera.project_ray_origin(vp_pos),
		"direction": camera.project_ray_normal(vp_pos),
	}


func _pick_actor(ray_origin: Vector3, ray_direction: Vector3) -> String:
	if stage_director == null:
		return ""
	var best_id := ""
	var best_distance := 0.55
	for actor_id in stage_director.scene_manager.get_actor_ids():
		var node := stage_director.scene_manager.get_actor_node(str(actor_id))
		if node == null:
			continue
		var feet := node.global_position if node.is_inside_tree() else node.position
		var bottom := feet + Vector3(0.0, 0.25, 0.0)
		var top := feet + Vector3(0.0, float(node.get_meta("height", 1.65)), 0.0)
		var segment := top - bottom
		var segment_length_sq := maxf(segment.length_squared(), 0.001)
		var center := (bottom + top) * 0.5
		var along := (center - ray_origin).dot(ray_direction)
		if along < 0.0:
			continue
		var closest_ray := ray_origin + ray_direction * along
		var segment_t := clampf((closest_ray - bottom).dot(segment) / segment_length_sq, 0.0, 1.0)
		var closest_actor := bottom + segment * segment_t
		var distance := closest_ray.distance_to(closest_actor)
		if distance < best_distance:
			best_distance = distance
			best_id = str(actor_id)
	return best_id


func _begin_actor_drag(actor_id: String) -> void:
	_dragging = true
	_dragging_actor_id = actor_id
	_drag_previous_anchor = stage_director.scene_manager.get_actor_anchor(actor_id)
	_show_snap_markers()


func _update_drag_plane(ray_origin: Vector3, ray_direction: Vector3) -> void:
	if not _dragging or ray_direction.y >= -0.0001:
		return
	var distance := -ray_origin.y / ray_direction.y
	if distance <= 0.0:
		return
	_drag_ray_origin = ray_origin
	_drag_ray_dir = ray_direction
	_drag_point = ray_origin + ray_direction * distance
	_drag_point.y = 0.0
	var node := stage_director.scene_manager.get_actor_node(_dragging_actor_id)
	if node != null:
		node.position = _drag_point
	var snap := compute_snap(_drag_point, _snap_anchor_ids)
	_highlight_snap_marker(str(snap.get("anchor_id", "")))


func _finish_actor_drag() -> void:
	if not _dragging:
		return
	var actor_id := _dragging_actor_id
	var previous_anchor := _drag_previous_anchor
	var drop_point := _drag_point
	var snap := compute_snap(drop_point, _snap_anchor_ids)
	# Clear drag state BEFORE dispatching the command: the command emits
	# project_changed synchronously and must not see us as still dragging.
	_dragging = false
	_dragging_actor_id = ""
	_drag_previous_anchor = ""
	_drag_point = Vector3.ZERO
	_clear_snap_markers()
	if drop_point != Vector3.ZERO and bool(snap.get("ok", false)):
		var anchor_id := str(snap.get("anchor_id", ""))
		if anchor_id != previous_anchor:
			var result := stage_director.set_actor_anchor({"actor_id": actor_id, "anchor_id": anchor_id}, "ui")
			if not bool(result.get("ok", false)):
				_restore_actor_anchor(actor_id, previous_anchor)
			return
	_restore_actor_anchor(actor_id, previous_anchor)


func _cancel_drag() -> void:
	if _dragging and not _dragging_actor_id.is_empty():
		_restore_actor_anchor(_dragging_actor_id, _drag_previous_anchor)
	_clear_snap_state()


func _restore_actor_anchor(actor_id: String, anchor_id: String) -> void:
	if actor_id.is_empty() or anchor_id.is_empty():
		return
	stage_director.scene_manager.move_actor_to_anchor(actor_id, anchor_id)


func _clear_snap_state() -> void:
	_dragging = false
	_dragging_actor_id = ""
	_drag_previous_anchor = ""
	_drag_point = Vector3.ZERO
	_clear_snap_markers()


func _show_snap_markers() -> void:
	_clear_snap_markers()
	_snap_anchor_ids = _walkable_anchor_ids()
	if stage_director == null:
		return
	var location: Dictionary = stage_director.anchor_system.location
	for anchor_id in _snap_anchor_ids:
		var anchor: Dictionary = stage_director.anchor_system.get_anchor(str(anchor_id))
		if anchor.is_empty():
			continue
		var position_value: Variant = anchor.get("position", [0.0, 0.0, 0.0])
		var pos := Vector3(0.0, 0.0, 0.0)
		if position_value is Array and (position_value as Array).size() >= 3:
			pos = Vector3(float(position_value[0]), float(position_value[1]), float(position_value[2]))
		var marker := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.10
		sphere.height = 0.20
		sphere.radial_segments = 12
		sphere.rings = 6
		marker.mesh = sphere
		marker.position = pos + Vector3(0.0, 0.10, 0.0)
		marker.name = "Snap_%s" % str(anchor_id)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = SNAP_MARKER_COLOR
		mat.emission_enabled = true
		mat.emission = Color(0.2, 0.45, 1.0)
		mat.emission_energy_multiplier = 0.8
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		marker.material_override = mat
		_snap_markers_root.add_child(marker)
		_snap_markers[str(anchor_id)] = marker
	if stage_director != null:
		var _unused_location: Dictionary = location


func _highlight_snap_marker(anchor_id: String) -> void:
	if anchor_id == _highlight_anchor_id:
		return
	if not _highlight_anchor_id.is_empty() and _snap_markers.has(_highlight_anchor_id):
		_set_marker_color(_snap_markers[_highlight_anchor_id], SNAP_MARKER_COLOR)
	_highlight_anchor_id = anchor_id
	if not anchor_id.is_empty() and _snap_markers.has(anchor_id):
		_set_marker_color(_snap_markers[anchor_id], SNAP_HIGHLIGHT_COLOR)


func _set_marker_color(marker: Node, color: Color) -> void:
	if marker == null or not is_instance_valid(marker):
		return
	var mi := marker as MeshInstance3D
	if mi == null:
		return
	var mat := mi.material_override as StandardMaterial3D
	if mat == null:
		return
	mat.albedo_color = color
	mat.emission = Color(color.r, color.g, color.b)


func _clear_snap_markers() -> void:
	_highlight_anchor_id = ""
	for id in _snap_markers.keys():
		var marker: Variant = _snap_markers[id]
		if marker != null and is_instance_valid(marker):
			(marker as Node).queue_free()
	_snap_markers.clear()


func compute_snap(point: Vector3, anchor_ids: Array) -> Dictionary:
	if stage_director == null:
		return {
			"ok": false,
			"anchor_id": "",
			"distance": INF,
			"threshold": SNAP_RADIUS,
			"valid_values": anchor_ids.duplicate(),
		}
	return compute_snap_with_system(point, anchor_ids, stage_director.anchor_system)


static func compute_snap_with_system(point: Vector3, anchor_ids: Array, system: AnchorSystem) -> Dictionary:
	var best := {
		"ok": false,
		"anchor_id": "",
		"distance": INF,
		"threshold": SNAP_RADIUS,
		"valid_values": anchor_ids.duplicate(),
	}
	if system == null:
		return best
	var best_distance := SNAP_RADIUS
	for id in anchor_ids:
		var anchor_id := str(id)
		var anchor := system.get_anchor(anchor_id)
		if anchor.is_empty() or not AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
			continue
		var target := system.resolve_position(anchor_id)
		var distance := Vector2(target.x - point.x, target.z - point.z).length()
		if distance <= best_distance:
			best_distance = distance
			best = {
				"ok": true,
				"anchor_id": anchor_id,
				"distance": distance,
				"threshold": SNAP_RADIUS,
				"position": target,
				"kind": str(anchor.get("kind", "")),
				"valid_values": anchor_ids.duplicate(),
			}
	return best

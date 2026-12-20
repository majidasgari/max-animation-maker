extends PanelContainer
## Readable screenplay Beat card with Play-from-here, Duplicate, Delete and drag-to-reorder.

signal play_requested(beat_id: String)
signal duplicate_requested(beat_id: String)
signal delete_requested(beat_id: String)
signal card_selected(beat_id: String)
signal reorder_requested(beat_id: String, target_index: int)

var beat: Dictionary = {}
var beat_id: String = ""
var card_index: int = -1
var cast_ids: Array = []
var selected: bool = false


func setup(p_beat: Dictionary, p_cast: Array, p_index: int, p_selected: bool) -> void:
	beat = p_beat.duplicate(true)
	beat_id = str(beat.get("id", ""))
	card_index = p_index
	cast_ids = p_cast.duplicate()
	selected = p_selected
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func set_selected(value: bool) -> void:
	selected = value
	apply_style()


func apply_style() -> void:
	add_theme_stylebox_override(
		"panel",
		StudioTheme.make_box(
			StudioTheme.BG_CARD,
			StudioTheme.ACCENT if selected else StudioTheme.BORDER_SUBTLE,
			10,
			2 if selected else 1,
			12,
			10
		)
	)


func _build() -> void:
	apply_style()
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var drag_handle := Label.new()
	drag_handle.text = "⋮⋮"
	drag_handle.tooltip_text = "Drag to reorder this Beat"
	drag_handle.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	drag_handle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_child(drag_handle)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 5)
	root.add_child(content)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)

	var id_badge := PanelContainer.new()
	id_badge.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(StudioTheme.ACCENT))
	header.add_child(id_badge)
	var id_label := Label.new()
	id_label.text = beat_id
	id_label.add_theme_font_size_override("font_size", 11)
	id_label.add_theme_color_override("font_color", StudioTheme.ACCENT)
	id_badge.add_child(id_label)

	var title := str(beat.get("title", "")).strip_edges()
	var title_label := Label.new()
	title_label.text = title if not title.is_empty() else "(untitled)"
	title_label.add_theme_font_size_override("font_size", 14)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)

	var duration_label := Label.new()
	duration_label.text = "%.1fs" % float(beat.get("duration_sec", 0.0))
	duration_label.add_theme_color_override("font_color", StudioTheme.GOLD)
	header.add_child(duration_label)

	var camera: Dictionary = beat.get("camera", {}) if beat.get("camera", {}) is Dictionary else {}
	var camera_line := Label.new()
	camera_line.text = "Shot: %s  •  Move: %s  •  Subject: %s" % [
		str(camera.get("shot", "?")),
		str(camera.get("movement", "?")),
		str(camera.get("subject", "?")),
	]
	camera_line.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	camera_line.add_theme_font_size_override("font_size", 11)
	content.add_child(camera_line)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 4)
	content.add_child(chips)
	for action in beat.get("actions", []):
		if not (action is Dictionary):
			continue
		var action_text := "%s: %s" % [str(action.get("actor_id", "?")), str(action.get("action", "?"))]
		if action.has("target_anchor"):
			action_text += " @ " + str(action.get("target_anchor", ""))
		if action.has("expression"):
			action_text += " · " + str(action.get("expression", ""))
		chips.add_child(_make_chip(action_text, StudioTheme.SUCCESS))
	if (beat.get("actions", []) as Array).is_empty():
		chips.add_child(_make_chip("no actions", StudioTheme.TEXT_MUTED))

	var dialogue: Variant = beat.get("dialogue", null)
	if dialogue is Dictionary:
		var dlg: Dictionary = dialogue
		var dlg_text := str(dlg.get("text", "")).strip_edges()
		if dlg_text.length() > 90:
			dlg_text = dlg_text.substr(0, 90) + "…"
		var dlg_line := Label.new()
		var voice_mark := "voice ok" if not str(dlg.get("audio_cache_path", "")).is_empty() else "no voice"
		dlg_line.text = "Dialogue: %s — \"%s\"  [%s]" % [
			str(dlg.get("actor_id", "?")),
			dlg_text,
			voice_mark,
		]
		dlg_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlg_line.add_theme_color_override("font_color", StudioTheme.GOLD)
		dlg_line.add_theme_font_size_override("font_size", 11)
		content.add_child(dlg_line)

	var initials_row := HBoxContainer.new()
	initials_row.add_theme_constant_override("separation", 4)
	content.add_child(initials_row)
	var badge_actors: Array = []
	for action in beat.get("actions", []):
		if action is Dictionary:
			var aid := str(action.get("actor_id", ""))
			if not aid.is_empty() and aid not in badge_actors:
				badge_actors.append(aid)
	if dialogue is Dictionary:
		var d_aid := str((dialogue as Dictionary).get("actor_id", ""))
		if not d_aid.is_empty() and d_aid not in badge_actors:
			badge_actors.append(d_aid)
	for aid in badge_actors:
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(StudioTheme.GOLD))
		badge.tooltip_text = str(aid)
		var initial := Label.new()
		initial.text = _initials(str(aid))
		initial.add_theme_font_size_override("font_size", 10)
		initial.add_theme_color_override("font_color", StudioTheme.GOLD)
		badge.add_child(initial)
		initials_row.add_child(badge)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_child(buttons)

	var play_btn := Button.new()
	play_btn.text = "Play from here"
	play_btn.tooltip_text = "Play the timeline starting at this Beat"
	play_btn.pressed.connect(func() -> void: play_requested.emit(beat_id))
	buttons.add_child(play_btn)

	var duplicate_btn := Button.new()
	duplicate_btn.text = "Duplicate"
	duplicate_btn.pressed.connect(func() -> void: duplicate_requested.emit(beat_id))
	buttons.add_child(duplicate_btn)

	var delete_btn := Button.new()
	delete_btn.text = "Delete"
	delete_btn.add_theme_color_override("font_color", StudioTheme.DANGER)
	delete_btn.pressed.connect(func() -> void: delete_requested.emit(beat_id))
	buttons.add_child(delete_btn)


func _make_chip(text_value: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(color))
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", color)
	chip.add_child(label)
	return chip


func _initials(actor_id: String) -> String:
	var parts := actor_id.split("_", false)
	if parts.size() >= 2:
		return (str(parts[0]).substr(0, 1) + str(parts[1]).substr(0, 1)).to_upper()
	return actor_id.substr(0, 2).to_upper()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			card_selected.emit(beat_id)
			accept_event()


func _get_drag_data(_at_position: Vector2) -> Variant:
	var preview := PanelContainer.new()
	preview.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(StudioTheme.ACCENT))
	var label := Label.new()
	label.text = "Move %s" % beat_id
	preview.add_child(label)
	set_drag_preview(preview)
	return {"beat_id": beat_id, "from_index": card_index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("beat_id") and str(data.get("beat_id", "")) != beat_id


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	reorder_requested.emit(str(data.get("beat_id", "")), card_index)

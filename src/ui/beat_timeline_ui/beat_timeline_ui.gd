extends PanelContainer
## Scrollable card-based screenplay timeline (no keyframes).

signal beat_selected(beat_id: String)

const BeatCardScript := preload("res://src/ui/beat_timeline_ui/beat_card.gd")

var stage_director: StageDirector
var _list: VBoxContainer
var _empty_label: Label
var _status_label: Label
var _selected_beat_id: String = ""
var _cards: Dictionary = {}
var _wired: bool = false


func configure(p_director: StageDirector) -> void:
	stage_director = p_director
	if is_inside_tree():
		_wire_signals()
		_rebuild()


func _ready() -> void:
	if stage_director == null:
		stage_director = StageDirector.new()
	if theme == null:
		theme = StudioTheme.build_theme()
	add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_PANEL, StudioTheme.BORDER_SUBTLE, 0, 1, 8, 8))
	_build_ui()
	_wire_signals()
	_rebuild()


func get_selected_beat_id() -> String:
	return _selected_beat_id


func select_beat(beat_id: String) -> void:
	_selected_beat_id = beat_id
	for id in _cards.keys():
		var card: PanelContainer = _cards[id]
		card.call("set_selected", str(id) == beat_id)
	beat_selected.emit(beat_id)


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)
	var title := Label.new()
	title.text = "TIMELINE"
	title.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	title.add_theme_font_size_override("font_size", 11)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	_status_label.add_theme_font_size_override("font_size", 11)
	header.add_child(_status_label)
	var add_btn := Button.new()
	add_btn.text = "+ Add Beat"
	add_btn.pressed.connect(_on_add_beat)
	header.add_child(add_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 130)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	_empty_label = Label.new()
	_empty_label.text = "No Beats yet. Use + Add Beat, the AI Chat, or an MCP client."
	_empty_label.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	_empty_label.visible = false
	root.add_child(_empty_label)


func _wire_signals() -> void:
	if _wired or stage_director == null:
		return
	_wired = true
	stage_director.project_changed.connect(_on_project_changed)


func _project_data() -> Dictionary:
	if stage_director == null or stage_director.studio_core == null:
		return {}
	return stage_director.studio_core.project_state


func _project_beats() -> Array:
	var beats: Variant = _project_data().get("beats", [])
	return beats if beats is Array else []


func _rebuild() -> void:
	if _list == null:
		return
	for id in _cards.keys():
		if is_instance_valid(_cards[id]):
			var old_card: Node = _cards[id]
			if old_card.get_parent() == _list:
				_list.remove_child(old_card)
			old_card.queue_free()
	_cards.clear()
	var beats := _project_beats()
	var cast: Array = _project_data().get("cast", []) if _project_data().get("cast", []) is Array else []
	var cast_ids: Array = []
	for entry in cast:
		if entry is Dictionary:
			cast_ids.append(str(entry.get("actor_id", "")))
	if beats.is_empty():
		_empty_label.visible = true
		_status_label.text = ""
		_selected_beat_id = ""
		return
	_empty_label.visible = false
	if not _selected_beat_id.is_empty():
		var still_exists := false
		for beat in beats:
			if beat is Dictionary and str(beat.get("id", "")) == _selected_beat_id:
				still_exists = true
				break
		if not still_exists:
			_selected_beat_id = ""
	for i in range(beats.size()):
		if not (beats[i] is Dictionary):
			continue
		var beat: Dictionary = beats[i]
		var card: PanelContainer = BeatCardScript.new()
		card.call("setup", beat, cast_ids, i, str(beat.get("id", "")) == _selected_beat_id)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_child(card)
		var beat_id := str(beat.get("id", ""))
		_cards[beat_id] = card
		card.connect("play_requested", _on_play_from_beat)
		card.connect("duplicate_requested", _on_duplicate_beat)
		card.connect("delete_requested", _on_delete_beat)
		card.connect("card_selected", select_beat)
		card.connect("reorder_requested", _on_reorder_beat)
	_status_label.text = "%d Beat%s" % [beats.size(), "" if beats.size() == 1 else "s"]


func _on_project_changed(_project: Dictionary) -> void:
	_rebuild()


func _on_add_beat() -> void:
	if stage_director == null:
		return
	var result := stage_director.add_or_update_beat({
		"title": "New Beat",
		"duration_sec": 3.0,
	}, "ui")
	if not bool(result.get("ok", false)):
		_status_label.text = "Add failed: %s" % str(result.get("error", ""))
	else:
		_status_label.text = ""
		var beat_id := str((result.get("data", {}) as Dictionary).get("beat_id", ""))
		if not beat_id.is_empty():
			select_beat(beat_id)


func _on_play_from_beat(beat_id: String) -> void:
	if stage_director == null:
		return
	var res := stage_director.play_from_beat(beat_id)
	if not bool(res.get("ok", false)):
		_status_label.text = "Play failed: %s" % str(res.get("error", ""))


func _on_duplicate_beat(beat_id: String) -> void:
	if stage_director == null:
		return
	var beats := _project_beats()
	var source: Dictionary = {}
	var source_index := -1
	for i in range(beats.size()):
		if beats[i] is Dictionary and str(beats[i].get("id", "")) == beat_id:
			source = (beats[i] as Dictionary).duplicate(true)
			source_index = i
			break
	if source.is_empty():
		return
	source.erase("id")
	var title := str(source.get("title", "")).strip_edges()
	source["title"] = ("%s (copy)" % title) if not title.is_empty() else "Copy"
	source["position"] = source_index + 1
	var result := stage_director.add_or_update_beat(source, "ui")
	if not bool(result.get("ok", false)):
		_status_label.text = "Duplicate failed: %s" % str(result.get("error", ""))


func _on_delete_beat(beat_id: String) -> void:
	if stage_director == null:
		return
	var result := stage_director.reorder_or_delete_beat({"beat_id": beat_id, "operation": "delete"}, "ui")
	if not bool(result.get("ok", false)):
		_status_label.text = "Delete failed: %s" % str(result.get("error", ""))


func _on_reorder_beat(beat_id: String, target_index: int) -> void:
	if stage_director == null:
		return
	var result := stage_director.reorder_or_delete_beat({
		"beat_id": beat_id,
		"operation": "move_to",
		"new_index": target_index,
	}, "ui")
	if not bool(result.get("ok", false)):
		_status_label.text = "Reorder failed: %s" % str(result.get("error", ""))

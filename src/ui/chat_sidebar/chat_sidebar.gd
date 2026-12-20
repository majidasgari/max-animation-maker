extends PanelContainer
## Modern collapsible AI Character Director sidebar with styled bubbles and token/cost display.

signal settings_requested

const QUICK_PROMPTS := [
	"Make a tall 45-year-old man in a dark suit with a serious expression",
	"Young cheerful woman with short bob hair and casual jeans",
	"Play wave animation and smile",
]

var director_agent: DirectorAgent
var _chat_feed: VBoxContainer
var _scroll: ScrollContainer
var _input_edit: TextEdit
var _send_btn: Button
var _cost_label: Label
var _thinking_label: Label


func configure(p_agent: DirectorAgent) -> void:
	director_agent = p_agent


func _ready() -> void:
	theme = StudioTheme.build_theme()
	custom_minimum_size = Vector2(340, 0)
	add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_PANEL, StudioTheme.BORDER_SUBTLE, 0, 0, 14, 14))
	_build_ui()
	_connect_agent()
	_add_system_welcome()


func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	var icon_rect := TextureRect.new()
	icon_rect.texture = load("res://assets/icons/sparkle.svg")
	icon_rect.custom_minimum_size = Vector2(18, 18)
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hdr.add_child(icon_rect)

	var title := Label.new()
	title.text = "AI Character Director"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	hdr.add_child(title)

	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.pressed.connect(_clear_chat)
	hdr.add_child(clear_btn)

	var cfg_btn := Button.new()
	cfg_btn.icon = load("res://assets/icons/settings.svg")
	cfg_btn.tooltip_text = "LLM & MCP Settings"
	cfg_btn.pressed.connect(func() -> void: settings_requested.emit())
	hdr.add_child(cfg_btn)

	vbox.add_child(HSeparator.new())

	# Scrollable Chat Feed
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	_chat_feed = VBoxContainer.new()
	_chat_feed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_feed.add_theme_constant_override("separation", 8)
	_scroll.add_child(_chat_feed)

	# Quick Prompt Chips
	var chips_lbl := Label.new()
	chips_lbl.text = "QUICK PROMPTS"
	chips_lbl.add_theme_font_size_override("font_size", 10)
	chips_lbl.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	vbox.add_child(chips_lbl)

	var chips_vbox := VBoxContainer.new()
	chips_vbox.add_theme_constant_override("separation", 4)
	vbox.add_child(chips_vbox)
	for prompt in QUICK_PROMPTS:
		var pbtn := Button.new()
		pbtn.text = prompt
		pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pbtn.clip_text = true
		pbtn.add_theme_font_size_override("font_size", 11)
		pbtn.pressed.connect(func() -> void: _submit_text(prompt))
		chips_vbox.add_child(pbtn)

	# Thinking indicator
	_thinking_label = Label.new()
	_thinking_label.text = "Director is thinking..."
	_thinking_label.visible = false
	_thinking_label.add_theme_color_override("font_color", StudioTheme.GOLD)
	vbox.add_child(_thinking_label)

	# Input Area
	_input_edit = TextEdit.new()
	_input_edit.placeholder_text = "Describe a character or edit (e.g., 'Make him taller with red hair')..."
	_input_edit.custom_minimum_size = Vector2(0, 68)
	_input_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	vbox.add_child(_input_edit)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	vbox.add_child(footer)

	var cost_badge := PanelContainer.new()
	cost_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost_badge.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_INPUT, StudioTheme.BORDER_SUBTLE, 8, 1, 10, 6))
	footer.add_child(cost_badge)
	_cost_label = Label.new()
	_cost_label.text = "Tokens: 0  |  $0.0000"
	_cost_label.add_theme_font_size_override("font_size", 11)
	_cost_label.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	cost_badge.add_child(_cost_label)

	_send_btn = Button.new()
	_send_btn.text = "Send"
	_send_btn.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	_send_btn.pressed.connect(func() -> void: _submit_text(_input_edit.text))
	footer.add_child(_send_btn)


func _connect_agent() -> void:
	if director_agent == null:
		return
	director_agent.assistant_reply.connect(func(txt: String, tool_logs: Array[String]) -> void:
		_add_bubble(txt, false, tool_logs)
	)
	director_agent.agent_error.connect(func(err: String) -> void:
		_add_bubble("⚠ " + err, false, [])
	)
	director_agent.busy_changed.connect(func(busy: bool) -> void:
		_thinking_label.visible = busy
		_send_btn.disabled = busy
	)
	director_agent.cost_updated.connect(func(usage: Dictionary) -> void:
		_cost_label.text = "Tokens: %d  |  $%.4f" % [int(usage.get("total_tokens", 0)), float(usage.get("estimated_usd", 0.0))]
	)


func _submit_text(raw: String) -> void:
	var txt := raw.strip_edges()
	if txt.is_empty():
		return
	_input_edit.text = ""
	_add_bubble(txt, true, [])
	if director_agent != null:
		director_agent.send_user_message(txt)


func _clear_chat() -> void:
	for c in _chat_feed.get_children():
		c.queue_free()
	if director_agent != null:
		director_agent.clear_history()
	_add_system_welcome()


func _add_system_welcome() -> void:
	_add_bubble(
		"Ready to sculpt characters! Describe the look, age, outfit, or mood you want — every AI edit supports Undo/Redo.",
		false,
		[]
	)


func _add_bubble(text: String, is_user: bool, tool_logs: Array[String]) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StudioTheme.make_chat_bubble_style(is_user))
	_chat_feed.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	if not tool_logs.is_empty():
		var badges_row := HFlowContainer.new()
		badges_row.add_theme_constant_override("h_separation", 4)
		badges_row.add_theme_constant_override("v_separation", 4)
		vbox.add_child(badges_row)
		for tlog in tool_logs:
			var bp := PanelContainer.new()
			var ok := tlog.begins_with("✓")
			bp.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(StudioTheme.SUCCESS if ok else StudioTheme.DANGER))
			var bl := Label.new()
			bl.text = tlog
			bl.add_theme_font_size_override("font_size", 10)
			bl.add_theme_color_override("font_color", StudioTheme.SUCCESS if ok else StudioTheme.DANGER)
			bp.add_child(bl)
			badges_row.add_child(bp)

	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl)

	call_deferred("_scroll_to_bottom")


func _scroll_to_bottom() -> void:
	if _scroll != null:
		var vbar := _scroll.get_v_scroll_bar()
		if vbar != null:
			_scroll.scroll_vertical = int(vbar.max_value)

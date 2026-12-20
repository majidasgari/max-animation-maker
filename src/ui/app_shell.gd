extends Control
## Unified Phase 0 Showcase Shell switching between Humanizer and VRM smoke tests.

const HUMANIZER_SCENE := preload("res://src/ui/phase0/humanizer_smoke_test.tscn")
const VRM_SCENE := preload("res://src/ui/phase0/vrm_smoke_test.tscn")

var _core: StudioCore = StudioCore.new()
var _fps_label: Label
var _renderer_label: Label
var _history_label: Label
var _tab_humanizer_btn: Button
var _tab_vrm_btn: Button
var _content_host: Control
var _humanizer_view: Control
var _vrm_view: Control


func _ready() -> void:
	_build_shell_ui()
	_core.command_bus.get_history().history_changed.connect(_on_history_changed)
	_switch_to_humanizer()


func _process(_delta: float) -> void:
	if _fps_label != null:
		_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()


func _build_shell_ui() -> void:
	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_vbox)

	var header := PanelContainer.new()
	root_vbox.add_child(header)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	header.add_child(hbox)

	var title := Label.new()
	title.text = "Max Animation Maker — Phase 0"
	title.add_theme_font_size_override("font_size", 16)
	hbox.add_child(title)

	_tab_humanizer_btn = Button.new()
	_tab_humanizer_btn.text = "1. Humanizer (Parametric + Walk)"
	_tab_humanizer_btn.toggle_mode = true
	_tab_humanizer_btn.pressed.connect(_switch_to_humanizer)
	hbox.add_child(_tab_humanizer_btn)

	_tab_vrm_btn = Button.new()
	_tab_vrm_btn.text = "2. VRM (Runtime + BlendShapes)"
	_tab_vrm_btn.toggle_mode = true
	_tab_vrm_btn.pressed.connect(_switch_to_vrm)
	hbox.add_child(_tab_vrm_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	_history_label = Label.new()
	_history_label.text = "Undo: 0 | Redo: 0"
	hbox.add_child(_history_label)

	_renderer_label = Label.new()
	_renderer_label.text = "Renderer: %s" % str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "mobile"))
	hbox.add_child(_renderer_label)

	_fps_label = Label.new()
	_fps_label.text = "FPS: --"
	hbox.add_child(_fps_label)

	_content_host = Control.new()
	_content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_content_host)


func _switch_to_humanizer() -> void:
	_tab_humanizer_btn.button_pressed = true
	_tab_vrm_btn.button_pressed = false
	if _humanizer_view == null:
		_humanizer_view = HUMANIZER_SCENE.instantiate()
		_humanizer_view.set("command_bus", _core.command_bus)
		_humanizer_view.set_anchors_preset(Control.PRESET_FULL_RECT)
		_content_host.add_child(_humanizer_view)
	_humanizer_view.visible = true
	if _vrm_view != null:
		_vrm_view.visible = false


func _switch_to_vrm() -> void:
	_tab_humanizer_btn.button_pressed = false
	_tab_vrm_btn.button_pressed = true
	if _vrm_view == null:
		_vrm_view = VRM_SCENE.instantiate()
		_vrm_view.set("command_bus", _core.command_bus)
		_vrm_view.set_anchors_preset(Control.PRESET_FULL_RECT)
		_content_host.add_child(_vrm_view)
	_vrm_view.visible = true
	if _humanizer_view != null:
		_humanizer_view.visible = false


func _on_history_changed(_cu: bool, _cr: bool, uc: int, rc: int) -> void:
	if _history_label != null:
		_history_label.text = "Undo: %d | Redo: %d" % [uc, rc]

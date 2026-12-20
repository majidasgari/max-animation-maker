extends Control
## Phase 0 Smoke Test 1: Humanizer runtime sliders + humanoid animation via CommandBus.

class SetHumanizerMacroCommand extends StudioCommand:
	var live: Live_Humanizer
	var human_config: HumanConfig
	var macro_key: String
	var new_val: float
	var prev_val: float

	func _init(p_live: Live_Humanizer, p_config: HumanConfig, p_key: String, p_new_val: float, p_prev_val: float = -1.0) -> void:
		command_name = "set_humanizer_macro"
		source = "phase0_humanizer_ui"
		live = p_live
		human_config = p_config
		macro_key = p_key
		new_val = clampf(p_new_val, 0.0, 1.0)
		prev_val = p_prev_val
		metadata = {"macro": macro_key, "value": new_val}

	func validate() -> Dictionary:
		if live == null or human_config == null:
			return {"ok": false, "error": "Humanizer is not initialized.", "valid_values": []}
		if macro_key not in HumanizerMacroService.macro_options:
			return {
				"ok": false,
				"error": "Unknown macro '%s'." % macro_key,
				"valid_values": HumanizerMacroService.macro_options,
			}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if prev_val < 0.0:
			prev_val = float(human_config.targets.get("macro", {}).get(macro_key, 0.5))
		live.set_targets({macro_key: new_val})
		return {"ok": true, "error": "", "data": {"macro": macro_key, "value": new_val}}

	func undo() -> Dictionary:
		if live != null and is_instance_valid(live):
			live.set_targets({macro_key: prev_val})
		return {"ok": true, "error": ""}


const MACRO_SLIDERS := [
	{"key": "gender", "label": "Gender (F -> M)", "min": 0.0, "max": 1.0, "default": 0.5},
	{"key": "age", "label": "Age (Young -> Old)", "min": 0.25, "max": 1.0, "default": 0.35},
	{"key": "height", "label": "Height", "min": 0.0, "max": 1.0, "default": 0.5},
	{"key": "weight", "label": "Weight", "min": 0.0, "max": 1.0, "default": 0.5},
	{"key": "muscle", "label": "Muscle", "min": 0.0, "max": 1.0, "default": 0.5},
	{"key": "proportions", "label": "Proportions", "min": 0.0, "max": 1.0, "default": 0.5},
]

var command_bus: CommandBus
var _stage_root: Node3D
var _orbit_cam: Phase0OrbitCamera
var _live_humanizer: Live_Humanizer
var _human_config: HumanConfig
var _char_body: CharacterBody3D
var _sliders: Dictionary = {}
var _status_label: Label
var _undo_btn: Button
var _redo_btn: Button
var _move_btn: Button
var _is_moving: bool = true
var _suppress_slider_signal: bool = false


func _ready() -> void:
	if command_bus == null:
		command_bus = CommandBus.new()
	command_bus.get_history().history_changed.connect(_on_history_changed)
	_build_ui()
	_setup_stage()
	call_deferred("_init_character")


func _build_ui() -> void:
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(hbox)

	var vp_container := SubViewportContainer.new()
	vp_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vp_container.stretch = true
	vp_container.gui_input.connect(_on_viewport_gui_input)
	hbox.add_child(vp_container)

	var vp := SubViewport.new()
	vp.name = "HumanizerViewport"
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp_container.add_child(vp)

	_stage_root = Node3D.new()
	_stage_root.name = "HumanizerStage"
	vp.add_child(_stage_root)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(330, 0)
	hbox.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	var title := Label.new()
	title.text = "Humanizer (Parametric + Walk)"
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text = "Initializing Humanizer..."
	vbox.add_child(_status_label)

	var cam_row := HBoxContainer.new()
	vbox.add_child(cam_row)
	var body_btn := Button.new()
	body_btn.text = "Focus Body"
	body_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_btn.pressed.connect(func() -> void: _orbit_cam.focus_body())
	cam_row.add_child(body_btn)

	var face_btn := Button.new()
	face_btn.text = "Focus Face"
	face_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face_btn.pressed.connect(func() -> void: _orbit_cam.focus_face())
	cam_row.add_child(face_btn)

	_move_btn = Button.new()
	_move_btn.text = "Animation: Walk / Move (ON)"
	_move_btn.pressed.connect(_toggle_motion)
	vbox.add_child(_move_btn)

	var hist_row := HBoxContainer.new()
	vbox.add_child(hist_row)
	_undo_btn = Button.new()
	_undo_btn.text = "Undo"
	_undo_btn.disabled = true
	_undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_undo_btn.pressed.connect(_on_undo_pressed)
	hist_row.add_child(_undo_btn)

	_redo_btn = Button.new()
	_redo_btn.text = "Redo"
	_redo_btn.disabled = true
	_redo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_redo_btn.pressed.connect(_on_redo_pressed)
	hist_row.add_child(_redo_btn)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Defaults"
	reset_btn.pressed.connect(_reset_defaults)
	vbox.add_child(reset_btn)

	vbox.add_child(HSeparator.new())

	for spec in MACRO_SLIDERS:
		var key: String = spec["key"]
		var row := VBoxContainer.new()
		var lbl := Label.new()
		lbl.text = "%s: %.2f" % [spec["label"], spec["default"]]
		row.add_child(lbl)

		var slider := HSlider.new()
		slider.min_value = float(spec["min"])
		slider.max_value = float(spec["max"])
		slider.step = 0.01
		slider.value = float(spec["default"])

		var drag_start_val := float(spec["default"])
		slider.drag_started.connect(func() -> void:
			drag_start_val = slider.value
		)
		slider.value_changed.connect(func(v: float) -> void:
			lbl.text = "%s: %.2f" % [spec["label"], v]
			if _suppress_slider_signal or _live_humanizer == null:
				return
			_live_humanizer.set_targets({key: v})
		)
		slider.drag_ended.connect(func(changed: bool) -> void:
			if changed and not _suppress_slider_signal and _live_humanizer != null:
				var cmd := SetHumanizerMacroCommand.new(_live_humanizer, _human_config, key, slider.value, drag_start_val)
				command_bus.dispatch(cmd)
		)
		row.add_child(slider)
		vbox.add_child(row)
		_sliders[key] = slider


func _setup_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.13, 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.7, 0.8)
	env.ambient_light_energy = 0.75
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_stage_root.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	key_light.light_energy = 1.25
	key_light.shadow_enabled = true
	_stage_root.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-20.0, -135.0, 0.0)
	fill_light.light_energy = 0.45
	_stage_root.add_child(fill_light)

	var floor_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.5
	cyl.bottom_radius = 1.6
	cyl.height = 0.06
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.17, 0.2, 0.27)
	floor_mat.roughness = 0.85
	cyl.material = floor_mat
	floor_mesh.mesh = cyl
	floor_mesh.position = Vector3(0.0, -0.03, 0.0)
	_stage_root.add_child(floor_mesh)

	_orbit_cam = Phase0OrbitCamera.new()
	_stage_root.add_child(_orbit_cam)
	_orbit_cam.focus_body()


func _init_character() -> void:
	if HumanizerRegistry.equipment.is_empty():
		HumanizerRegistry.load_all()

	_human_config = HumanConfig.new_default()
	_human_config.set_targets({
		"gender": 0.5,
		"age": 0.35,
		"height": 0.5,
		"weight": 0.5,
		"muscle": 0.5,
		"proportions": 0.5,
	})
	_equip_starter_slot(&"hair")
	_equip_starter_slot(&"torsoclothes")
	_equip_starter_slot(&"legsclothes")
	_equip_starter_slot(&"feetclothes")

	_live_humanizer = Live_Humanizer.new()
	await _live_humanizer.load_config_async(_human_config)

	_char_body = _live_humanizer.get_CharacterBody3D(false)
	_char_body.name = "Phase0Human"
	_stage_root.add_child(_char_body)
	# Keep character grounded on the stage without falling if no StaticBody3D floor is used.
	_char_body.set_physics_process(false)
	_apply_motion_state()

	_status_label.text = "Ready: %d equipment items loaded. Rig: %s" % [
		HumanizerRegistry.equipment.size(),
		_human_config.rig,
	]


func _equip_starter_slot(slot_name: StringName) -> void:
	var candidates := HumanizerRegistry.filter_equipment({&"slot": slot_name})
	if not candidates.is_empty():
		_human_config.add_equipment(HumanizerEquipment.new(candidates[0].resource_name))


func _toggle_motion() -> void:
	_is_moving = not _is_moving
	_apply_motion_state()


func _apply_motion_state() -> void:
	if _move_btn != null:
		_move_btn.text = "Animation: Walk / Move (%s)" % ("ON" if _is_moving else "OFF")
	if _char_body == null or not is_instance_valid(_char_body):
		return
	if "moving" in _char_body:
		_char_body.set("moving", _is_moving)
	var anim_tree := _char_body.get_node_or_null("AnimationTree") as AnimationTree
	if anim_tree != null:
		anim_tree.active = false
		anim_tree.advance_expression_base_node = _char_body.get_path()
		anim_tree.active = true


func _reset_defaults() -> void:
	if _live_humanizer == null:
		return
	for spec in MACRO_SLIDERS:
		var key: String = spec["key"]
		var def_val := float(spec["default"])
		command_bus.dispatch(SetHumanizerMacroCommand.new(_live_humanizer, _human_config, key, def_val))
	_sync_sliders_from_config()


func _sync_sliders_from_config() -> void:
	if _human_config == null:
		return
	_suppress_slider_signal = true
	var macros: Dictionary = _human_config.targets.get("macro", {})
	for key in _sliders.keys():
		(_sliders[key] as HSlider).value = float(macros.get(key, 0.5))
	_suppress_slider_signal = false


func _on_undo_pressed() -> void:
	command_bus.undo()
	_sync_sliders_from_config()


func _on_redo_pressed() -> void:
	command_bus.redo()
	_sync_sliders_from_config()


func _on_history_changed(can_undo: bool, can_redo: bool, _uc: int, _rc: int) -> void:
	if _undo_btn != null:
		_undo_btn.disabled = not can_undo
	if _redo_btn != null:
		_redo_btn.disabled = not can_redo


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _orbit_cam != null:
		_orbit_cam.handle_viewport_input(event)

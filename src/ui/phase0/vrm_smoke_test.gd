extends Control
## Phase 0 Smoke Test 2: Runtime VRM loading + BlendShape control via CommandBus.

const SAMPLE_VRM_PATH := "res://assets/starter_characters/samples/Godette_vrm_v4.vrm"

class SetBlendShapeCommand extends StudioCommand:
	var meshes: Array[MeshInstance3D]
	var shape_name: String
	var new_weight: float
	var prev_weight: float

	func _init(p_meshes: Array[MeshInstance3D], p_shape: String, p_new_weight: float, p_prev_weight: float = -1.0) -> void:
		command_name = "set_vrm_blendshape"
		source = "phase0_vrm_ui"
		meshes = p_meshes
		shape_name = p_shape
		new_weight = clampf(p_new_weight, 0.0, 1.0)
		prev_weight = p_prev_weight
		metadata = {"shape_name": shape_name, "weight": new_weight}

	func validate() -> Dictionary:
		if shape_name.is_empty():
			return {"ok": false, "error": "BlendShape name cannot be empty.", "valid_values": []}
		if meshes.is_empty():
			return {"ok": false, "error": "No meshes hold BlendShape '%s'." % shape_name, "valid_values": []}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		if prev_weight < 0.0:
			var idx0 := meshes[0].find_blend_shape_by_name(shape_name)
			prev_weight = meshes[0].get_blend_shape_value(idx0) if idx0 >= 0 else 0.0
		for mesh in meshes:
			var idx := mesh.find_blend_shape_by_name(shape_name)
			if idx >= 0:
				mesh.set_blend_shape_value(idx, new_weight)
		return {"ok": true, "error": "", "data": {"shape_name": shape_name, "weight": new_weight}}

	func undo() -> Dictionary:
		for mesh in meshes:
			if is_instance_valid(mesh):
				var idx := mesh.find_blend_shape_by_name(shape_name)
				if idx >= 0:
					mesh.set_blend_shape_value(idx, prev_weight)
		return {"ok": true, "error": ""}


var command_bus: CommandBus
var _stage_root: Node3D
var _orbit_cam: Phase0OrbitCamera
var _vrm_root: Node3D
var _blendshape_map: Dictionary = {} # shape_name -> Array[MeshInstance3D]
var _sliders: Dictionary = {} # shape_name -> HSlider
var _status_label: Label
var _sliders_box: VBoxContainer
var _undo_btn: Button
var _redo_btn: Button
var _suppress_slider_signal: bool = false


func _ready() -> void:
	if command_bus == null:
		command_bus = CommandBus.new()
	command_bus.get_history().history_changed.connect(_on_history_changed)
	_build_ui()
	_setup_stage()
	_load_vrm_file(SAMPLE_VRM_PATH)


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
	vp.name = "VRMViewport"
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp_container.add_child(vp)

	_stage_root = Node3D.new()
	_stage_root.name = "VRMStage"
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
	title.text = "VRM Runtime + BlendShapes"
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text = "Loading VRM..."
	vbox.add_child(_status_label)

	var cam_row := HBoxContainer.new()
	vbox.add_child(cam_row)
	var face_btn := Button.new()
	face_btn.text = "Focus Face"
	face_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face_btn.pressed.connect(func() -> void: _orbit_cam.focus_face())
	cam_row.add_child(face_btn)

	var body_btn := Button.new()
	body_btn.text = "Focus Body"
	body_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_btn.pressed.connect(func() -> void: _orbit_cam.focus_body())
	cam_row.add_child(body_btn)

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
	reset_btn.text = "Reset BlendShapes"
	reset_btn.pressed.connect(_reset_blendshapes)
	vbox.add_child(reset_btn)

	vbox.add_child(HSeparator.new())

	_sliders_box = VBoxContainer.new()
	_sliders_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_sliders_box)

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(0.75, 0.8, 0.9)
	hint.text = "Tip: Drag with left mouse to orbit, scroll to zoom. You can also drop any .vrm file onto the window."
	vbox.add_child(hint)


func _setup_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.13, 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_stage_root.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	key_light.light_energy = 1.2
	key_light.shadow_enabled = true
	_stage_root.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-20.0, -135.0, 0.0)
	fill_light.light_energy = 0.45
	_stage_root.add_child(fill_light)

	var floor_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.4
	cyl.bottom_radius = 1.5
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
	_orbit_cam.focus_face()


func load_external_vrm(path: String) -> void:
	_load_vrm_file(path)


func _load_vrm_file(path: String) -> void:
	if _vrm_root != null and is_instance_valid(_vrm_root):
		_vrm_root.queue_free()
		_vrm_root = null

	var gltf := GLTFDocument.new()
	var vrm_ext: GLTFDocumentExtension = preload("res://addons/vrm/vrm_extension.gd").new()
	gltf.register_gltf_document_extension(vrm_ext, true)

	var state := GLTFState.new()
	var err := gltf.append_from_file(path, state, 8)
	if err != OK:
		gltf.unregister_gltf_document_extension(vrm_ext)
		_status_label.text = "ERROR loading VRM (%d): %s" % [err, path.get_file()]
		return

	var generated := gltf.generate_scene(state)
	gltf.unregister_gltf_document_extension(vrm_ext)
	if generated == null or not (generated is Node3D):
		_status_label.text = "ERROR: Generated scene is invalid."
		return

	_vrm_root = generated as Node3D
	_stage_root.add_child(_vrm_root)
	_collect_blendshapes(_vrm_root)
	_rebuild_blendshape_sliders()
	_status_label.text = "Loaded: %s (%d BlendShapes)" % [path.get_file(), _blendshape_map.size()]


func _collect_blendshapes(node: Node) -> void:
	_blendshape_map.clear()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var count := mi.get_blend_shape_count()
			for i in range(count):
				var sname := str(mi.mesh.get_blend_shape_name(i))
				if not _blendshape_map.has(sname):
					_blendshape_map[sname] = [] as Array[MeshInstance3D]
				(_blendshape_map[sname] as Array[MeshInstance3D]).append(mi)
		for child in cur.get_children():
			stack.append(child)


func _rebuild_blendshape_sliders() -> void:
	for child in _sliders_box.get_children():
		child.queue_free()
	_sliders.clear()

	var names := _blendshape_map.keys()
	names.sort_custom(func(a: String, b: String) -> bool:
		return _priority_score(a) > _priority_score(b)
	)
	var shown := mini(names.size(), 10)
	for i in range(shown):
		var sname := str(names[i])
		var row := VBoxContainer.new()
		var lbl := Label.new()
		lbl.text = "%s: 0.00" % sname
		row.add_child(lbl)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		var meshes: Array[MeshInstance3D] = _blendshape_map[sname]
		var initial_val := meshes[0].get_blend_shape_value(meshes[0].find_blend_shape_by_name(sname))
		slider.value = initial_val
		lbl.text = "%s: %.2f" % [sname, initial_val]
		var drag_start_val := initial_val
		slider.drag_started.connect(func() -> void:
			drag_start_val = slider.value
		)
		slider.value_changed.connect(func(v: float) -> void:
			lbl.text = "%s: %.2f" % [sname, v]
			if _suppress_slider_signal:
				return
			for m in meshes:
				var idx := m.find_blend_shape_by_name(sname)
				if idx >= 0:
					m.set_blend_shape_value(idx, v)
		)
		slider.drag_ended.connect(func(changed: bool) -> void:
			if changed and not _suppress_slider_signal:
				var cmd := SetBlendShapeCommand.new(meshes, sname, slider.value, drag_start_val)
				command_bus.dispatch(cmd)
		)
		row.add_child(slider)
		_sliders_box.add_child(row)
		_sliders[sname] = slider


func _priority_score(sname: String) -> int:
	var low := sname.to_lower()
	for kw in ["joy", "happy", "smile", "angry", "sorrow", "sad", "fun", "surprised", "blink", "aa", "oh"]:
		if low.contains(kw):
			return 10
	return 1


func _reset_blendshapes() -> void:
	for sname in _sliders.keys():
		var meshes: Array[MeshInstance3D] = _blendshape_map[sname]
		command_bus.dispatch(SetBlendShapeCommand.new(meshes, str(sname), 0.0))
	_sync_sliders_from_meshes()


func _sync_sliders_from_meshes() -> void:
	_suppress_slider_signal = true
	for sname in _sliders.keys():
		var meshes: Array[MeshInstance3D] = _blendshape_map[sname]
		var idx := meshes[0].find_blend_shape_by_name(str(sname))
		if idx >= 0:
			(_sliders[sname] as HSlider).value = meshes[0].get_blend_shape_value(idx)
	_suppress_slider_signal = false


func _on_undo_pressed() -> void:
	command_bus.undo()
	_sync_sliders_from_meshes()


func _on_redo_pressed() -> void:
	command_bus.redo()
	_sync_sliders_from_meshes()


func _on_history_changed(can_undo: bool, can_redo: bool, _uc: int, _rc: int) -> void:
	if _undo_btn != null:
		_undo_btn.disabled = not can_undo
	if _redo_btn != null:
		_redo_btn.disabled = not can_redo


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _orbit_cam != null:
		_orbit_cam.handle_viewport_input(event)

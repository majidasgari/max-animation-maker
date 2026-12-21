extends Control
## BG3-style Character Studio UI with modern Dark Studio Theme, 3D stage & floating preview dock.

signal import_requested

const TABS := [
	{"id": "body", "label": "Body", "icon": "res://assets/icons/body.svg", "face_cam": false},
	{"id": "face", "label": "Face", "icon": "res://assets/icons/face.svg", "face_cam": true},
	{"id": "skin", "label": "Skin & Eyes", "icon": "res://assets/icons/palette.svg", "face_cam": true},
	{"id": "hair", "label": "Hair", "icon": "res://assets/icons/hair.svg", "face_cam": true},
	{"id": "outfit", "label": "Outfit", "icon": "res://assets/icons/outfit.svg", "face_cam": false},
	{"id": "gallery", "label": "Gallery", "icon": "res://assets/icons/gallery.svg", "face_cam": false},
]

const BODY_SECTIONS := [
	{
		"title": "Core & Gender",
		"open": true,
		"sliders": [
			{"key": "gender", "label": "Gender (Female - Male)", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "age", "label": "Age (Young - Mature)", "min": 0.22, "max": 1.0, "group": "morph"},
			{"key": "height", "label": "Height", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "weight", "label": "Weight", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "muscle", "label": "Overall Muscle", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "proportions", "label": "Body Proportions", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "african", "label": "Heritage: African", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "asian", "label": "Heritage: Asian", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "caucasian", "label": "Heritage: Caucasian", "min": 0.0, "max": 1.0, "group": "morph"},
		],
	},
	{
		"title": "Chest & Bust",
		"open": true,
		"sliders": [
			{"key": "cupsize", "label": "Bust / Cup Size", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "firmness", "label": "Bust Firmness", "min": 0.0, "max": 1.0, "group": "morph"},
			{"key": "breast_height", "label": "Bust Height", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "breast_spacing", "label": "Bust Spacing", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "pectoral_muscle", "label": "Pectoral Muscle", "min": 0.0, "max": 1.0, "group": "body"},
		],
	},
	{
		"title": "Hips, Pelvis & Glutes",
		"open": true,
		"sliders": [
			{"key": "hip_width", "label": "Hip Width", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "hip_circumference", "label": "Hip / Pelvis Size", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "hip_depth", "label": "Hip Depth", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "buttocks_volume", "label": "Glutes / Buttocks Volume", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "waist_to_hip", "label": "Waist-to-Hip Length", "min": 0.0, "max": 1.0, "group": "body"},
		],
	},
	{
		"title": "Shoulders, Torso & Waist",
		"open": false,
		"sliders": [
			{"key": "shoulder_width", "label": "Shoulder Width", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "torso_vshape", "label": "Torso V-Shape", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "chest_width", "label": "Ribcage / Chest Width", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "waist_size", "label": "Waist Circumference", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "stomach_tone", "label": "Abdominal Tone", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "neck_thickness", "label": "Neck Thickness", "min": 0.0, "max": 1.0, "group": "body"},
		],
	},
	{
		"title": "Arms & Legs",
		"open": false,
		"sliders": [
			{"key": "upper_arm_muscle", "label": "Upper Arm Muscle", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "upper_arm_size", "label": "Upper Arm Size", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "thigh_size", "label": "Thigh Width", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "thigh_muscle", "label": "Thigh Muscle", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "calf_size", "label": "Calf Size", "min": 0.0, "max": 1.0, "group": "body"},
			{"key": "leg_length", "label": "Leg Length", "min": 0.0, "max": 1.0, "group": "body"},
		],
	},
]

const FACE_SECTIONS := [
	{
		"title": "Eyes & Brows",
		"open": true,
		"sliders": [
			{"key": "eye_size", "label": "Eye Size"},
			{"key": "eye_height", "label": "Eye Opening"},
			{"key": "eye_depth", "label": "Eye Depth"},
			{"key": "eye_slant", "label": "Eye Outer Tilt"},
			{"key": "brow_height", "label": "Brow Height"},
			{"key": "brow_angle", "label": "Brow Arch / Angle"},
			{"key": "brow_depth", "label": "Brow Ridge Depth"},
		],
	},
	{
		"title": "Nose",
		"open": true,
		"sliders": [
			{"key": "nose_length", "label": "Nose Length"},
			{"key": "nose_width", "label": "Nose Width"},
			{"key": "nose_depth", "label": "Nose Projection"},
			{"key": "nose_bridge", "label": "Nose Bridge Curve"},
			{"key": "nose_tip_angle", "label": "Nose Tip Tilt"},
			{"key": "nostril_width", "label": "Nostril Width"},
		],
	},
	{
		"title": "Cheeks, Jaw & Chin",
		"open": true,
		"sliders": [
			{"key": "cheekbones", "label": "Cheekbones Prominence"},
			{"key": "cheek_volume", "label": "Cheek Fullness"},
			{"key": "jaw_width", "label": "Jaw Width"},
			{"key": "jaw_drop", "label": "Jawline Drop"},
			{"key": "chin_prominence", "label": "Chin Prominence"},
			{"key": "chin_height", "label": "Chin Height"},
			{"key": "chin_cleft", "label": "Chin Cleft"},
		],
	},
	{
		"title": "Mouth & Lips",
		"open": false,
		"sliders": [
			{"key": "mouth_width", "label": "Mouth Width"},
			{"key": "upper_lip_volume", "label": "Upper Lip Fullness"},
			{"key": "lower_lip_volume", "label": "Lower Lip Fullness"},
			{"key": "mouth_corners", "label": "Mouth Corners"},
			{"key": "mouth_depth", "label": "Mouth Depth"},
		],
	},
	{
		"title": "Head & Forehead",
		"open": false,
		"sliders": [
			{"key": "head_width", "label": "Head Width"},
			{"key": "head_height", "label": "Head Height"},
			{"key": "face_fullness", "label": "Face Fullness"},
			{"key": "forehead_height", "label": "Forehead Height"},
		],
	},
	{
		"title": "Ears",
		"open": false,
		"sliders": [
			{"key": "ear_size", "label": "Ear Size"},
			{"key": "ear_wing", "label": "Ear Angle / Wing"},
			{"key": "ear_pointed", "label": "Pointed / Elf Ears"},
		],
	},
]

const SILHOUETTE_PRESETS := [
	{"id": "feminine", "label": "Feminine"},
	{"id": "curvy_female", "label": "Curvy"},
	{"id": "balanced", "label": "Balanced"},
	{"id": "athletic_male", "label": "Athletic M"},
	{"id": "broad_male", "label": "Broad M"},
]

const SKIN_SWATCHES := ["#F5CEB8", "#E3B298", "#D09878", "#B87C5C", "#8C583E", "#5C3827"]
const EYE_SWATCHES := ["#4A6B53", "#3D5E8C", "#5E432F", "#707887", "#2B323A", "#8A5A2B"]
const PUPIL_SWATCHES := ["#06060A", "#24120B", "#0B1D42", "#0B3B24", "#6E0D16", "#B8860B", "#3B135C"]
const HAIR_SWATCHES := ["#1D1715", "#3A261C", "#6E472B", "#B78B4C", "#8E3323", "#A4ABB6"]
const OUTFIT_SWATCHES := ["#FFFFFF", "#2D4F7A", "#272E3B", "#5B2936", "#2E5A44", "#4A3F6B", "#7A5230"]

var character_engine: CharacterEngine
var _orbit_cam: StudioOrbitCamera
var _stage_viewport: SubViewport
var _stage_root: Node3D
var _character_anchor: Node3D
var _studio_environment: Environment
var _studio_key_light: DirectionalLight3D

var _name_input: LineEdit
var _engine_badge: Label
var _status_toast: Label
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}
var _active_tab: String = "body"

var _morph_sliders: Dictionary = {}
var _body_detail_sliders: Dictionary = {}
var _face_sliders: Dictionary = {}
var _pupil_slider: HSlider
var _color_pickers: Dictionary = {}
var _equip_buttons: Dictionary = {} # slot_key -> Dictionary(equip_id -> Button)
var _equip_sections: Dictionary = {} # slot_key -> {"body": Control, "toggle": Button, "title": String}
var _gallery_list: VBoxContainer
var _save_name_input: LineEdit
var _anim_buttons: Dictionary = {}
var _expr_buttons: Dictionary = {}

var _suppress_ui_sync: bool = false


func configure(p_engine: CharacterEngine) -> void:
	character_engine = p_engine


func _ready() -> void:
	if character_engine == null:
		character_engine = CharacterEngine.new()
	theme = StudioTheme.build_theme()
	_build_ui()
	_setup_3d_stage()
	_connect_engine()
	_switch_tab("body")
	call_deferred("_start_engine")


func _start_engine() -> void:
	character_engine.attach_stage(_character_anchor)
	_populate_equipment_tabs()
	_refresh_gallery()
	character_engine.ensure_initial_character_built()
	_sync_ui_from_recipe(character_engine.active_recipe)


func get_stage_viewport() -> SubViewport:
	return _stage_viewport


func apply_performance_profile(profile: String) -> Dictionary:
	if _stage_viewport == null:
		return {"ok": false, "error": "Character Studio viewport is not ready."}
	return PerformanceProfiles.apply_profile(_stage_viewport, _studio_environment, _studio_key_light, profile)


func _connect_engine() -> void:
	character_engine.recipe_changed.connect(_on_recipe_changed)
	character_engine.preview_changed.connect(_on_preview_changed)
	character_engine.library_changed.connect(_refresh_gallery)
	character_engine.status_message.connect(func(msg: String) -> void:
		if _status_toast != null:
			_status_toast.text = msg
	)


func _build_ui() -> void:
	var main_hbox := HBoxContainer.new()
	main_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_hbox.add_theme_constant_override("separation", 0)
	add_child(main_hbox)

	# ── Left Inspector Panel ──
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(380, 0)
	left_panel.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_PANEL, StudioTheme.BORDER_SUBTLE, 0, 0, 14, 14))
	main_hbox.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 12)
	left_panel.add_child(left_vbox)

	# Character Identity Header Card
	var id_card := PanelContainer.new()
	id_card.add_theme_stylebox_override("panel", StudioTheme.make_card_style(12, 10))
	left_vbox.add_child(id_card)
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 8)
	id_card.add_child(id_row)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Character Name..."
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_submitted.connect(func(txt: String) -> void:
		character_engine.update_recipe_patch({"name": txt})
	)
	id_row.add_child(_name_input)

	var badge_panel := PanelContainer.new()
	badge_panel.add_theme_stylebox_override("panel", StudioTheme.make_badge_style(StudioTheme.ACCENT))
	id_row.add_child(badge_panel)
	_engine_badge = Label.new()
	_engine_badge.text = "HUMANIZER"
	_engine_badge.add_theme_font_size_override("font_size", 11)
	_engine_badge.add_theme_color_override("font_color", StudioTheme.ACCENT_HOVER)
	badge_panel.add_child(_engine_badge)

	# Category Tab Grid (2 rows of 3 modern pills)
	var tab_grid := GridContainer.new()
	tab_grid.columns = 3
	tab_grid.add_theme_constant_override("h_separation", 6)
	tab_grid.add_theme_constant_override("v_separation", 6)
	left_vbox.add_child(tab_grid)

	for spec in TABS:
		var tid: String = spec["id"]
		var tbtn := Button.new()
		tbtn.text = spec["label"]
		tbtn.icon = load(spec["icon"])
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.pressed.connect(func() -> void: _switch_tab(tid))
		tab_grid.add_child(tbtn)
		_tab_buttons[tid] = tbtn

	# Scrollable Tab Content
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vbox.add_child(scroll)

	var pages_host := VBoxContainer.new()
	pages_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages_host.add_theme_constant_override("separation", 10)
	scroll.add_child(pages_host)

	_build_body_tab(pages_host)
	_build_face_tab(pages_host)
	_build_skin_tab(pages_host)
	_build_hair_tab(pages_host)
	_build_outfit_tab(pages_host)
	_build_gallery_tab(pages_host)

	# ── Center 3D Viewport + Floating Preview Dock ──
	var vp_wrapper := Control.new()
	vp_wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_wrapper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_hbox.add_child(vp_wrapper)

	var vp_container := SubViewportContainer.new()
	vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp_container.stretch = true
	vp_container.gui_input.connect(_on_viewport_gui_input)
	vp_wrapper.add_child(vp_container)

	_stage_viewport = SubViewport.new()
	_stage_viewport.name = "CharacterStudioViewport"
	_stage_viewport.own_world_3d = true
	_stage_viewport.msaa_3d = Viewport.MSAA_2X
	vp_container.add_child(_stage_viewport)

	_stage_root = Node3D.new()
	_stage_root.name = "StudioStage"
	_stage_viewport.add_child(_stage_root)

	# Top-left Viewport Status & Camera Pills
	var vp_top_hbox := HBoxContainer.new()
	vp_top_hbox.position = Vector2(14, 14)
	vp_top_hbox.add_theme_constant_override("separation", 8)
	vp_wrapper.add_child(vp_top_hbox)

	var toast_panel := PanelContainer.new()
	toast_panel.add_theme_stylebox_override("panel", StudioTheme.make_floating_dock_style())
	vp_top_hbox.add_child(toast_panel)
	_status_toast = Label.new()
	_status_toast.text = "Initializing Character Studio..."
	_status_toast.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	toast_panel.add_child(_status_toast)

	var cam_body_btn := Button.new()
	cam_body_btn.text = "Body Cam"
	StudioTheme.apply_pill_state(cam_body_btn, false)
	cam_body_btn.pressed.connect(func() -> void: _orbit_cam.focus_body())
	vp_top_hbox.add_child(cam_body_btn)

	var cam_face_btn := Button.new()
	cam_face_btn.text = "Face Cam"
	StudioTheme.apply_pill_state(cam_face_btn, false)
	cam_face_btn.pressed.connect(func() -> void: _orbit_cam.focus_face())
	vp_top_hbox.add_child(cam_face_btn)

	# Bottom Floating Glass Preview Dock
	var dock_anchor := CenterContainer.new()
	dock_anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock_anchor.offset_top = -104
	dock_anchor.offset_bottom = -14
	dock_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp_wrapper.add_child(dock_anchor)

	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", StudioTheme.make_floating_dock_style())
	dock_anchor.add_child(dock)

	var dock_vbox := VBoxContainer.new()
	dock_vbox.add_theme_constant_override("separation", 8)
	dock.add_child(dock_vbox)

	var anim_row := HBoxContainer.new()
	anim_row.add_theme_constant_override("separation", 6)
	dock_vbox.add_child(anim_row)
	var anim_lbl := Label.new()
	anim_lbl.text = "MOTION"
	anim_lbl.custom_minimum_size = Vector2(78, 0)
	anim_lbl.add_theme_font_size_override("font_size", 11)
	anim_lbl.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	anim_row.add_child(anim_lbl)
	for anim_id in ["idle", "walk", "wave", "sit", "talk"]:
		var btn := Button.new()
		btn.text = anim_id.capitalize()
		btn.pressed.connect(func() -> void: character_engine.preview_character(anim_id, ""))
		anim_row.add_child(btn)
		_anim_buttons[anim_id] = btn

	var expr_row := HBoxContainer.new()
	expr_row.add_theme_constant_override("separation", 6)
	dock_vbox.add_child(expr_row)
	var expr_lbl := Label.new()
	expr_lbl.text = "MOOD"
	expr_lbl.custom_minimum_size = Vector2(78, 0)
	expr_lbl.add_theme_font_size_override("font_size", 11)
	expr_lbl.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
	expr_row.add_child(expr_lbl)
	for expr_id in ["neutral", "happy", "sad", "angry", "surprised"]:
		var btn := Button.new()
		btn.text = expr_id.capitalize()
		btn.pressed.connect(func() -> void: character_engine.preview_character("", expr_id))
		expr_row.add_child(btn)
		_expr_buttons[expr_id] = btn


func _build_body_tab(parent: VBoxContainer) -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages["body"] = page

	# Quick Silhouette Presets Card
	var preset_card := PanelContainer.new()
	preset_card.add_theme_stylebox_override("panel", StudioTheme.make_card_style(12, 10))
	page.add_child(preset_card)
	var preset_vbox := VBoxContainer.new()
	preset_vbox.add_theme_constant_override("separation", 8)
	preset_card.add_child(preset_vbox)
	var p_lbl := Label.new()
	p_lbl.text = "SILHOUETTE PRESETS"
	p_lbl.add_theme_font_size_override("font_size", 11)
	p_lbl.add_theme_color_override("font_color", StudioTheme.GOLD)
	preset_vbox.add_child(p_lbl)
	var p_flow := HFlowContainer.new()
	p_flow.add_theme_constant_override("h_separation", 6)
	p_flow.add_theme_constant_override("v_separation", 6)
	preset_vbox.add_child(p_flow)
	var presets := CharacterRecipeSchema.get_body_presets()
	for pspec in SILHOUETTE_PRESETS:
		var pid: String = pspec["id"]
		var pbtn := Button.new()
		pbtn.text = pspec["label"]
		StudioTheme.apply_pill_state(pbtn, false)
		pbtn.pressed.connect(func() -> void:
			if presets.has(pid):
				character_engine.update_recipe_patch(presets[pid], "ui")
		)
		p_flow.add_child(pbtn)

	for sec in BODY_SECTIONS:
		var sec_body := _add_accordion_section(page, sec["title"], bool(sec["open"]))
		for spec in sec["sliders"]:
			var key: String = spec["key"]
			var grp: String = spec["group"]
			var slider := _add_slider_card(sec_body, spec["label"], float(spec["min"]), float(spec["max"]), func(v: float, before: Dictionary, is_commit: bool) -> void:
				var patch := {"morphology": {key: v}} if grp == "morph" else {"morphology": {"body_details": {key: v}}}
				if is_commit:
					character_engine.update_recipe_patch(patch, "ui", before)
				else:
					character_engine.apply_live_preview_no_history(patch)
			)
			if grp == "morph":
				_morph_sliders[key] = slider
			else:
				_body_detail_sliders[key] = slider


func _build_face_tab(parent: VBoxContainer) -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages["face"] = page

	for sec in FACE_SECTIONS:
		var sec_body := _add_accordion_section(page, sec["title"], bool(sec["open"]))
		for spec in sec["sliders"]:
			var key: String = spec["key"]
			_face_sliders[key] = _add_slider_card(sec_body, spec["label"], 0.0, 1.0, func(v: float, before: Dictionary, is_commit: bool) -> void:
				var patch := {"morphology": {"face": {key: v}}}
				if is_commit:
					character_engine.update_recipe_patch(patch, "ui", before)
				else:
					character_engine.apply_live_preview_no_history(patch)
			)


func _add_accordion_section(parent: VBoxContainer, title_text: String, initially_open: bool) -> VBoxContainer:
	var wrapper := VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 6)
	parent.add_child(wrapper)

	var toggle_btn := Button.new()
	toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle_btn.text = ("▾  " if initially_open else "▸  ") + title_text
	toggle_btn.add_theme_stylebox_override("normal", StudioTheme.make_box(StudioTheme.BG_CARD_ALT, StudioTheme.BORDER_SUBTLE, 8, 1, 12, 8))
	toggle_btn.add_theme_stylebox_override("hover", StudioTheme.make_box(StudioTheme.BG_HOVER, StudioTheme.BORDER_BRIGHT, 8, 1, 12, 8))
	toggle_btn.add_theme_color_override("font_color", StudioTheme.TEXT_PRIMARY)
	wrapper.add_child(toggle_btn)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.visible = initially_open
	wrapper.add_child(body)

	toggle_btn.pressed.connect(func() -> void:
		body.visible = not body.visible
		toggle_btn.text = ("▾  " if body.visible else "▸  ") + title_text
	)
	return body


func _build_skin_tab(parent: VBoxContainer) -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages["skin"] = page

	_color_pickers["skin_tone"] = _add_color_card(page, "Skin Tone", SKIN_SWATCHES, func(hex: String) -> void:
		character_engine.update_recipe_patch({"appearance": {"skin_tone": hex}})
	)
	_color_pickers["eye_color"] = _add_color_card(page, "Eye Color", EYE_SWATCHES, func(hex: String) -> void:
		character_engine.update_recipe_patch({"appearance": {"eye_color": hex}})
	)
	_pupil_slider = _add_slider_card(page, "Pupil Size", 0.15, 0.85, func(v: float, before: Dictionary, is_commit: bool) -> void:
		var patch := {"appearance": {"pupil_size": v}}
		if is_commit:
			character_engine.update_recipe_patch(patch, "ui", before)
		else:
			character_engine.apply_live_preview_no_history(patch)
	)
	_color_pickers["pupil_color"] = _add_color_card(page, "Pupil Color", PUPIL_SWATCHES, func(hex: String) -> void:
		character_engine.update_recipe_patch({"appearance": {"pupil_color": hex}})
	)
	_color_pickers["hair_color"] = _add_color_card(page, "Hair & Brow Color", HAIR_SWATCHES, func(hex: String) -> void:
		var c := Color.from_string(hex, Color.BLACK)
		var brow_hex := "#" + (c * 0.8).to_html(false).to_upper()
		character_engine.update_recipe_patch({"appearance": {"hair_color": hex, "eyebrow_color": brow_hex}})
	)


func _build_hair_tab(parent: VBoxContainer) -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages["hair"] = page


func _build_outfit_tab(parent: VBoxContainer) -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages["outfit"] = page


func _build_gallery_tab(parent: VBoxContainer) -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	parent.add_child(page)
	_tab_pages["gallery"] = page

	var save_card := PanelContainer.new()
	save_card.add_theme_stylebox_override("panel", StudioTheme.make_card_style())
	page.add_child(save_card)
	var save_vbox := VBoxContainer.new()
	save_vbox.add_theme_constant_override("separation", 8)
	save_card.add_child(save_vbox)

	var save_title := Label.new()
	save_title.text = "Save Current Character"
	save_title.add_theme_color_override("font_color", StudioTheme.GOLD)
	save_vbox.add_child(save_title)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 6)
	save_vbox.add_child(save_row)
	_save_name_input = LineEdit.new()
	_save_name_input.placeholder_text = "Character Name..."
	_save_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(_save_name_input)

	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.icon = load("res://assets/icons/save.svg")
	save_btn.add_theme_stylebox_override("normal", StudioTheme.make_primary_button_style())
	save_btn.pressed.connect(func() -> void:
		var cname := _save_name_input.text.strip_edges()
		if cname.is_empty():
			cname = str(character_engine.active_recipe.get("name", "Custom Character"))
		character_engine.save_active_character(cname, "", "ui", _stage_viewport)
	)
	save_row.add_child(save_btn)

	var imp_btn := Button.new()
	imp_btn.text = "Import External .VRM / .GLB"
	imp_btn.icon = load("res://assets/icons/import.svg")
	imp_btn.pressed.connect(func() -> void: import_requested.emit())
	save_vbox.add_child(imp_btn)

	_gallery_list = VBoxContainer.new()
	_gallery_list.add_theme_constant_override("separation", 8)
	page.add_child(_gallery_list)


func _populate_equipment_tabs() -> void:
	var catalog := character_engine.get_catalog()
	var reg: GDScript = load("res://addons/humanizer/scripts/services/registry.gd")
	var reg_equip: Dictionary = reg.equipment if reg != null else {}

	var hair_page: VBoxContainer = _tab_pages["hair"]
	for c in hair_page.get_children():
		c.queue_free()
	var hair_search := _add_search_box(hair_page, "Search hairstyles...", ["hair", "eyebrows", "eyelashes"])
	hair_page.add_child(hair_search)
	_add_equipment_accordion(hair_page, "Hairstyles", "hair", catalog.get("hair", []), true, true, reg_equip)
	_add_equipment_accordion(hair_page, "Eyebrows", "eyebrows", catalog.get("eyebrows", []), false, false, reg_equip)
	_add_equipment_accordion(hair_page, "Eyelashes", "eyelashes", ["natural", "full"], true, false, reg_equip)

	var outfit_page: VBoxContainer = _tab_pages["outfit"]
	for c in outfit_page.get_children():
		c.queue_free()
	var outfit_search := _add_search_box(outfit_page, "Search outfits, dresses, shoes, glasses...", ["top", "dress", "bottom", "shoes", "hat", "glasses", "accessories"])
	outfit_page.add_child(outfit_search)
	_add_equipment_accordion(outfit_page, "Tops & Jackets", "top", catalog.get("top", []), true, true, reg_equip)
	_add_equipment_accordion(outfit_page, "Dresses & Full Outfits", "dress", catalog.get("dress", []), true, true, reg_equip)
	_color_pickers["top_color"] = _add_color_card(outfit_page, "Top / Dress Tint", OUTFIT_SWATCHES, func(hex: String) -> void:
		character_engine.update_recipe_patch({"equipment_colors": {"top": hex}})
	)
	_add_equipment_accordion(outfit_page, "Bottoms & Pants", "bottom", catalog.get("bottom", []), true, true, reg_equip)
	_color_pickers["bottom_color"] = _add_color_card(outfit_page, "Bottom Tint", OUTFIT_SWATCHES, func(hex: String) -> void:
		character_engine.update_recipe_patch({"equipment_colors": {"bottom": hex}})
	)
	_add_equipment_accordion(outfit_page, "Shoes & Boots", "shoes", catalog.get("shoes", []), true, false, reg_equip)
	_add_equipment_accordion(outfit_page, "Hats & Helmets", "hat", catalog.get("hat", []), true, false, reg_equip)
	_add_equipment_accordion(outfit_page, "Glasses & Eyewear", "glasses", catalog.get("glasses", []), true, false, reg_equip)
	_add_equipment_accordion(outfit_page, "Accessories & Jewellery (Multi-Equip)", "accessories", catalog.get("accessory", []), true, false, reg_equip, true)


func _add_search_box(_parent: VBoxContainer, placeholder: String, target_slots: Array) -> LineEdit:
	var search := LineEdit.new()
	search.placeholder_text = placeholder
	search.clear_button_enabled = true
	search.text_changed.connect(func(q: String) -> void:
		_filter_equipment_slots(target_slots, q.strip_edges().to_lower())
	)
	return search


func _filter_equipment_slots(target_slots: Array, query: String) -> void:
	for skey in target_slots:
		if not _equip_buttons.has(skey):
			continue
		var btn_map: Dictionary = _equip_buttons[skey]
		var visible_count := 0
		for eq_id in btn_map.keys():
			var btn: Button = btn_map[eq_id]
			var sid := str(eq_id)
			var matches := query.is_empty() or sid.is_empty() or sid.to_lower().contains(query) or btn.text.to_lower().contains(query)
			btn.visible = matches
			if matches and not sid.is_empty():
				visible_count += 1
		if _equip_sections.has(skey):
			var sec: Dictionary = _equip_sections[skey]
			var body: Control = sec["body"]
			var toggle_btn: Button = sec["toggle"]
			var base_title: String = sec["title"]
			if not query.is_empty() and visible_count > 0:
				body.visible = true
			toggle_btn.text = "%s  %s (%d)" % ["▾" if body.visible else "▸", base_title, visible_count]


func _add_equipment_accordion(parent: VBoxContainer, title_text: String, slot_key: String, items: Array, allow_none: bool, initially_open: bool, reg_equip: Dictionary, multi_select: bool = false) -> void:
	var wrapper := VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 6)
	parent.add_child(wrapper)

	var toggle_btn := Button.new()
	toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle_btn.text = "%s  %s (%d)" % ["▾" if initially_open else "▸", title_text, items.size()]
	toggle_btn.add_theme_stylebox_override("normal", StudioTheme.make_box(StudioTheme.BG_CARD_ALT, StudioTheme.BORDER_SUBTLE, 8, 1, 12, 8))
	toggle_btn.add_theme_stylebox_override("hover", StudioTheme.make_box(StudioTheme.BG_HOVER, StudioTheme.BORDER_BRIGHT, 8, 1, 12, 8))
	toggle_btn.add_theme_color_override("font_color", StudioTheme.TEXT_PRIMARY)
	wrapper.add_child(toggle_btn)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StudioTheme.make_card_style())
	card.visible = initially_open
	wrapper.add_child(card)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	card.add_child(grid)

	toggle_btn.pressed.connect(func() -> void:
		card.visible = not card.visible
		toggle_btn.text = "%s  %s (%d)" % ["▾" if card.visible else "▸", title_text, items.size()]
	)
	_equip_sections[slot_key] = {"body": card, "toggle": toggle_btn, "title": title_text}

	var btn_map: Dictionary = {}
	var all_choices: Array = []
	if allow_none:
		all_choices.append("")
	all_choices.append_array(items)

	for item_id in all_choices:
		var sid := str(item_id)
		var btn := Button.new()
		var label_txt := "Clear All" if (multi_select and sid.is_empty()) else "None"
		if not sid.is_empty():
			if reg_equip.has(sid) and not str(reg_equip[sid].display_name).strip_edges().is_empty():
				label_txt = _pretty_equip_name(str(reg_equip[sid].display_name))
			else:
				label_txt = _pretty_equip_name(sid)
		btn.text = label_txt
		btn.tooltip_text = label_txt if sid.is_empty() else "%s (%s)" % [label_txt, sid]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.pressed.connect(func() -> void:
			if multi_select:
				if sid.is_empty():
					character_engine.update_recipe_patch({"equipment": {"accessories": [], "accessory": ""}})
					return
				var cur_arr: Array = character_engine.active_recipe.get("equipment", {}).get("accessories", [])
				var next_list: Array[String] = []
				for a in cur_arr:
					next_list.append(str(a))
				var legacy_acc := str(character_engine.active_recipe.get("equipment", {}).get("accessory", ""))
				if not legacy_acc.is_empty() and legacy_acc not in next_list:
					next_list.append(legacy_acc)
				if sid in next_list:
					next_list.erase(sid)
				else:
					next_list.append(sid)
				character_engine.update_recipe_patch({"equipment": {"accessories": next_list, "accessory": ""}})
				return
			var patch := {"equipment": {slot_key: sid}}
			if slot_key == "dress" and not sid.is_empty():
				patch["equipment"]["top"] = ""
				patch["equipment"]["bottom"] = ""
				patch["equipment_colors"] = {"top": "#FFFFFF"}
			elif slot_key == "top":
				patch["equipment"]["dress"] = ""
				patch["equipment_colors"] = {"top": "#FFFFFF"}
			elif slot_key == "bottom":
				patch["equipment"]["dress"] = ""
				patch["equipment_colors"] = {"bottom": "#FFFFFF"}
			elif slot_key == "shoes":
				patch["equipment_colors"] = {"shoes": "#FFFFFF"}
			character_engine.update_recipe_patch(patch)
		)
		grid.add_child(btn)
		btn_map[sid] = btn
	_equip_buttons[slot_key] = btn_map


func _pretty_equip_name(raw: String) -> String:
	var s := raw
	for p in ["Hair-", "Shirt-", "Pants-", "Hat-", "Dress-", "Shoes-", "Glasses-", "Acc-"]:
		s = s.trim_prefix(p)
	return s.replace("_", " ").strip_edges()


func _add_slider_card(parent: VBoxContainer, label_text: String, min_v: float, max_v: float, on_change: Callable) -> HSlider:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StudioTheme.make_card_style(12, 9))
	parent.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	top_row.add_child(lbl)

	var val_badge := PanelContainer.new()
	val_badge.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_INPUT, StudioTheme.BORDER_SUBTLE, 6, 1, 7, 2))
	top_row.add_child(val_badge)
	var val_lbl := Label.new()
	val_lbl.text = "0.50"
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.add_theme_color_override("font_color", StudioTheme.ACCENT_HOVER)
	val_badge.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 0.01
	slider.value = clampf(0.5, min_v, max_v)
	slider.custom_minimum_size = Vector2(0, 20)

	var drag_before: Dictionary = {}
	slider.drag_started.connect(func() -> void:
		drag_before = character_engine.active_recipe.duplicate(true)
	)
	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		if _suppress_ui_sync:
			return
		on_change.call(v, drag_before, false)
	)
	slider.drag_ended.connect(func(changed: bool) -> void:
		if changed and not _suppress_ui_sync:
			on_change.call(slider.value, drag_before, true)
	)
	vbox.add_child(slider)
	return slider


func _add_color_card(parent: VBoxContainer, label_text: String, swatches: Array, on_color: Callable) -> ColorPickerButton:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StudioTheme.make_card_style(12, 9))
	parent.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", StudioTheme.TEXT_SECONDARY)
	top_row.add_child(lbl)

	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(44, 24)
	picker.edit_alpha = false
	picker.color_changed.connect(func(c: Color) -> void:
		if not _suppress_ui_sync:
			on_color.call("#" + c.to_html(false).to_upper())
	)
	top_row.add_child(picker)

	var swatch_row := HBoxContainer.new()
	swatch_row.add_theme_constant_override("separation", 6)
	vbox.add_child(swatch_row)
	for hex in swatches:
		var sbtn := Button.new()
		sbtn.custom_minimum_size = Vector2(26, 22)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c := Color.from_string(str(hex), Color.WHITE)
		sbtn.add_theme_stylebox_override("normal", StudioTheme.make_box(c, StudioTheme.BORDER_BRIGHT, 6, 1, 0, 0))
		sbtn.add_theme_stylebox_override("hover", StudioTheme.make_box(c, Color.WHITE, 6, 2, 0, 0))
		sbtn.pressed.connect(func() -> void:
			picker.color = c
			on_color.call(str(hex))
		)
		swatch_row.add_child(sbtn)

	return picker


func _refresh_gallery() -> void:
	if _gallery_list == null:
		return
	for c in _gallery_list.get_children():
		c.queue_free()

	var lib := character_engine.list_library()
	var active_id := str(character_engine.active_recipe.get("id", ""))
	for entry in lib:
		var cid := str(entry["id"])
		var card := PanelContainer.new()
		var border_col := StudioTheme.ACCENT if cid == active_id else StudioTheme.BORDER_SUBTLE
		card.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.BG_CARD, border_col, 10, 1, 10, 8))
		_gallery_list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var thumb_path := str(entry.get("thumbnail", ""))
		if not thumb_path.is_empty() and FileAccess.file_exists(thumb_path):
			var img := Image.load_from_file(ProjectSettings.globalize_path(thumb_path))
			if img != null and not img.is_empty():
				var tex_rect := TextureRect.new()
				tex_rect.texture = ImageTexture.create_from_image(img)
				tex_rect.custom_minimum_size = Vector2(44, 44)
				tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				row.add_child(tex_rect)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_v)
		var name_l := Label.new()
		name_l.text = str(entry["name"])
		info_v.add_child(name_l)
		var meta_l := Label.new()
		meta_l.text = "%s • %s" % [str(entry["engine"]).to_upper(), "Starter" if bool(entry["builtin"]) else "Saved"]
		meta_l.add_theme_font_size_override("font_size", 11)
		meta_l.add_theme_color_override("font_color", StudioTheme.TEXT_MUTED)
		info_v.add_child(meta_l)

		var load_btn := Button.new()
		load_btn.text = "Load"
		load_btn.pressed.connect(func() -> void: character_engine.load_character_by_id(cid))
		row.add_child(load_btn)

		var dup_btn := Button.new()
		dup_btn.text = "Copy"
		dup_btn.pressed.connect(func() -> void: character_engine.duplicate_character(cid))
		row.add_child(dup_btn)

		if not bool(entry["builtin"]):
			var del_btn := Button.new()
			del_btn.text = "Del"
			del_btn.add_theme_color_override("font_color", StudioTheme.DANGER)
			del_btn.pressed.connect(func() -> void: character_engine.delete_character(cid))
			row.add_child(del_btn)


func _switch_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for tid in _tab_pages.keys():
		(_tab_pages[tid] as Control).visible = (tid == tab_id)
	for tid in _tab_buttons.keys():
		StudioTheme.apply_pill_state(_tab_buttons[tid], tid == tab_id)
	if _orbit_cam != null:
		for spec in TABS:
			if spec["id"] == tab_id:
				if bool(spec["face_cam"]):
					_orbit_cam.focus_face()
				else:
					_orbit_cam.focus_body()
				break


func _on_recipe_changed(recipe: Dictionary) -> void:
	_sync_ui_from_recipe(recipe)


func _sync_ui_from_recipe(recipe: Dictionary) -> void:
	_suppress_ui_sync = true
	if _name_input != null:
		_name_input.text = str(recipe.get("name", ""))
	if _save_name_input != null and _save_name_input.text.is_empty():
		_save_name_input.text = str(recipe.get("name", ""))
	if _engine_badge != null:
		_engine_badge.text = str(recipe.get("engine", "humanizer")).to_upper()

	var morph: Dictionary = recipe.get("morphology", {})
	for k in _morph_sliders.keys():
		var def_val := 0.33 if k in ["african", "asian", "caucasian"] else 0.5
		(_morph_sliders[k] as HSlider).value = float(morph.get(k, def_val))

	var body_det: Dictionary = morph.get("body_details", {})
	for bk in _body_detail_sliders.keys():
		(_body_detail_sliders[bk] as HSlider).value = float(body_det.get(bk, 0.5))

	var face: Dictionary = morph.get("face", {})
	for fk in _face_sliders.keys():
		(_face_sliders[fk] as HSlider).value = float(face.get(fk, 0.5))

	var app: Dictionary = recipe.get("appearance", {})
	if _color_pickers.has("skin_tone"):
		(_color_pickers["skin_tone"] as ColorPickerButton).color = Color.from_string(str(app.get("skin_tone", "#D9A88F")), Color.WHITE)
	if _color_pickers.has("eye_color"):
		(_color_pickers["eye_color"] as ColorPickerButton).color = Color.from_string(str(app.get("eye_color", "#4A6B53")), Color.WHITE)
	if _pupil_slider != null:
		_pupil_slider.value = float(app.get("pupil_size", 0.45))
	if _color_pickers.has("pupil_color"):
		(_color_pickers["pupil_color"] as ColorPickerButton).color = Color.from_string(str(app.get("pupil_color", "#06060A")), Color.BLACK)
	if _color_pickers.has("hair_color"):
		(_color_pickers["hair_color"] as ColorPickerButton).color = Color.from_string(str(app.get("hair_color", "#2B1E17")), Color.WHITE)

	var eq_colors: Dictionary = recipe.get("equipment_colors", {})
	if _color_pickers.has("top_color"):
		(_color_pickers["top_color"] as ColorPickerButton).color = Color.from_string(str(eq_colors.get("top", "#35537A")), Color.WHITE)
	if _color_pickers.has("bottom_color"):
		(_color_pickers["bottom_color"] as ColorPickerButton).color = Color.from_string(str(eq_colors.get("bottom", "#252B36")), Color.WHITE)

	var equip: Dictionary = recipe.get("equipment", {})
	for slot_key in _equip_buttons.keys():
		var btn_map: Dictionary = _equip_buttons[slot_key]
		if slot_key == "accessories":
			var worn: Array = []
			var accessories_value: Variant = equip.get("accessories", [])
			if accessories_value is Array:
				for a in accessories_value:
					worn.append(str(a))
			var leg_a := str(equip.get("accessory", ""))
			if not leg_a.is_empty() and leg_a not in worn:
				worn.append(leg_a)
			for eq_id in btn_map.keys():
				var sid := str(eq_id)
				var is_active := worn.is_empty() if sid.is_empty() else (sid in worn)
				StudioTheme.apply_pill_state(btn_map[eq_id], is_active)
		else:
			var active_val := str(equip.get(slot_key, ""))
			for eq_id in btn_map.keys():
				StudioTheme.apply_pill_state(btn_map[eq_id], str(eq_id) == active_val)

	_suppress_ui_sync = false
	_on_preview_changed(character_engine.active_animation, character_engine.active_expression)


func _on_preview_changed(anim_name: String, expr_name: String) -> void:
	for aid in _anim_buttons.keys():
		StudioTheme.apply_pill_state(_anim_buttons[aid], aid == anim_name)
	for eid in _expr_buttons.keys():
		StudioTheme.apply_pill_state(_expr_buttons[eid], eid == expr_name)


func _setup_3d_stage() -> void:
	var env := Environment.new()
	_studio_environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0D1017")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.74, 0.85)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_stage_root.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	_studio_key_light = key_light
	key_light.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	key_light.light_energy = 1.25
	key_light.light_color = Color("#FFF6EB")
	key_light.shadow_enabled = true
	_stage_root.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-18.0, -135.0, 0.0)
	fill_light.light_energy = 0.50
	fill_light.light_color = Color("#9EC5FF")
	_stage_root.add_child(fill_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-15.0, 175.0, 0.0)
	rim_light.light_energy = 0.45
	rim_light.light_color = Color("#E5B567")
	_stage_root.add_child(rim_light)

	var pedestal := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.15
	cyl.bottom_radius = 1.25
	cyl.height = 0.06
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color("#18202E")
	pmat.roughness = 0.7
	pmat.metallic = 0.15
	cyl.material = pmat
	pedestal.mesh = cyl
	pedestal.position = Vector3(0.0, -0.03, 0.0)
	_stage_root.add_child(pedestal)

	_character_anchor = Node3D.new()
	_character_anchor.name = "CharacterAnchor"
	_stage_root.add_child(_character_anchor)

	_orbit_cam = StudioOrbitCamera.new()
	_stage_root.add_child(_orbit_cam)
	_orbit_cam.focus_body()
	apply_performance_profile(PerformanceProfiles.get_saved_preview_profile())


func _on_viewport_gui_input(event: InputEvent) -> void:
	if _orbit_cam != null:
		_orbit_cam.handle_viewport_input(event)

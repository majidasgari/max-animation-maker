class_name HumanizerAdapter
extends RefCounted
## Clean adapter over NitroxNova/humanizer for Character Recipe <-> Live_Humanizer.

const BODY_DETAIL_TARGET_PAIRS := {
	"breast_height": {"neg": ["breast-trans-down"], "pos": ["breast-trans-up"]},
	"breast_spacing": {"neg": ["breast-dist-decr"], "pos": ["breast-dist-incr"]},
	"pectoral_muscle": {"neg": ["torso-muscle-pectoral-decr"], "pos": ["torso-muscle-pectoral-incr"]},
	"shoulder_width": {"neg": ["measure-shoulder-dist-decr"], "pos": ["measure-shoulder-dist-incr"]},
	"torso_vshape": {"neg": ["torso-vshape-decr"], "pos": ["torso-vshape-incr"]},
	"chest_width": {"neg": ["torso-scale-horiz-decr"], "pos": ["torso-scale-horiz-incr"]},
	"waist_size": {"neg": ["measure-waist-circ-decr"], "pos": ["measure-waist-circ-incr"]},
	"stomach_tone": {"neg": ["stomach-tone-decr"], "pos": ["stomach-tone-incr"]},
	"neck_thickness": {"neg": ["measure-neck-circ-decr"], "pos": ["measure-neck-circ-incr"]},
	"hip_width": {"neg": ["hip-scale-horiz-decr"], "pos": ["hip-scale-horiz-incr"]},
	"hip_circumference": {"neg": ["measure-hips-circ-decr"], "pos": ["measure-hips-circ-incr"]},
	"hip_depth": {"neg": ["hip-scale-depth-decr"], "pos": ["hip-scale-depth-incr"]},
	"buttocks_volume": {"neg": ["buttocks-volume-decr"], "pos": ["buttocks-volume-incr"]},
	"waist_to_hip": {"neg": ["measure-waisttohip-dist-decr"], "pos": ["measure-waisttohip-dist-incr"]},
	"upper_arm_muscle": {"neg": ["l-upperarm-muscle-decr", "r-upperarm-muscle-decr"], "pos": ["l-upperarm-muscle-incr", "r-upperarm-muscle-incr"]},
	"upper_arm_size": {"neg": ["measure-upperarm-circ-decr"], "pos": ["measure-upperarm-circ-incr"]},
	"thigh_size": {"neg": ["l-upperleg-scale-horiz-decr", "r-upperleg-scale-horiz-decr"], "pos": ["l-upperleg-scale-horiz-incr", "r-upperleg-scale-horiz-incr"]},
	"thigh_muscle": {"neg": ["l-upperleg-muscle-decr", "r-upperleg-muscle-decr"], "pos": ["l-upperleg-muscle-incr", "r-upperleg-muscle-incr"]},
	"calf_size": {"neg": ["measure-calf-circ-decr"], "pos": ["measure-calf-circ-incr"]},
	"leg_length": {"neg": ["upperlegs-height-decr"], "pos": ["upperlegs-height-incr"]},
}

const FACE_TARGET_PAIRS := {
	"head_width": {"neg": ["head-scale-horiz-decr"], "pos": ["head-scale-horiz-incr"]},
	"head_height": {"neg": ["head-scale-vert-decr"], "pos": ["head-scale-vert-incr"]},
	"face_fullness": {"neg": ["head-fat-decr"], "pos": ["head-fat-incr"]},
	"forehead_height": {"neg": ["forehead-scale-vert-decr"], "pos": ["forehead-scale-vert-incr"]},
	"eye_size": {"neg": ["l-eye-scale-decr", "r-eye-scale-decr"], "pos": ["l-eye-scale-incr", "r-eye-scale-incr"]},
	"eye_height": {"neg": ["l-eye-height1-decr", "r-eye-height1-decr"], "pos": ["l-eye-height1-incr", "r-eye-height1-incr"]},
	"eye_depth": {"neg": ["l-eye-push1-in", "r-eye-push1-in"], "pos": ["l-eye-push1-out", "r-eye-push1-out"]},
	"eye_slant": {"neg": ["l-eye-corner2-down", "r-eye-corner2-down"], "pos": ["l-eye-corner2-up", "r-eye-corner2-up"]},
	"brow_height": {"neg": ["eyebrows-trans-down"], "pos": ["eyebrows-trans-up"]},
	"brow_angle": {"neg": ["eyebrows-angle-down"], "pos": ["eyebrows-angle-up"]},
	"brow_depth": {"neg": ["eyebrows-trans-backward"], "pos": ["eyebrows-trans-forward"]},
	"nose_length": {"neg": ["nose-scale-vert-decr"], "pos": ["nose-scale-vert-incr"]},
	"nose_width": {"neg": ["nose-scale-horiz-decr"], "pos": ["nose-scale-horiz-incr"]},
	"nose_depth": {"neg": ["nose-scale-depth-decr"], "pos": ["nose-scale-depth-incr"]},
	"nose_bridge": {"neg": ["nose-curve-concave"], "pos": ["nose-curve-convex"]},
	"nose_tip_angle": {"neg": ["nose-point-down"], "pos": ["nose-point-up"]},
	"nostril_width": {"neg": ["nose-nostrils-width-decr"], "pos": ["nose-nostrils-width-incr"]},
	"cheekbones": {"neg": ["l-cheek-bones-decr", "r-cheek-bones-decr"], "pos": ["l-cheek-bones-incr", "r-cheek-bones-incr"]},
	"cheek_volume": {"neg": ["l-cheek-volume-decr", "r-cheek-volume-decr"], "pos": ["l-cheek-volume-incr", "r-cheek-volume-incr"]},
	"jaw_width": {"neg": ["chin-width-decr"], "pos": ["chin-width-incr"]},
	"jaw_drop": {"neg": ["chin-jaw-drop-decr"], "pos": ["chin-jaw-drop-incr"]},
	"chin_prominence": {"neg": ["chin-prominent-decr"], "pos": ["chin-prominent-incr"]},
	"chin_height": {"neg": ["chin-height-decr"], "pos": ["chin-height-incr"]},
	"chin_cleft": {"neg": ["chin-cleft-decr"], "pos": ["chin-cleft-incr"]},
	"mouth_width": {"neg": ["mouth-scale-horiz-decr"], "pos": ["mouth-scale-horiz-incr"]},
	"upper_lip_volume": {"neg": ["mouth-upperlip-volume-decr"], "pos": ["mouth-upperlip-volume-incr"]},
	"lower_lip_volume": {"neg": ["mouth-lowerlip-volume-decr"], "pos": ["mouth-lowerlip-volume-incr"]},
	"mouth_corners": {"neg": ["mouth-angles-down"], "pos": ["mouth-angles-up"]},
	"mouth_depth": {"neg": ["mouth-scale-depth-decr"], "pos": ["mouth-scale-depth-incr"]},
	"ear_size": {"neg": ["l-ear-scale-decr", "r-ear-scale-decr"], "pos": ["l-ear-scale-incr", "r-ear-scale-incr"]},
	"ear_wing": {"neg": ["l-ear-wing-decr", "r-ear-wing-decr"], "pos": ["l-ear-wing-incr", "r-ear-wing-incr"]},
	"ear_pointed": {"neg": ["l-ear-shape-triangle", "r-ear-shape-triangle"], "pos": ["l-ear-shape-pointed", "r-ear-shape-pointed"]},
}

const EXPRESSION_TARGETS := {
	"neutral": {},
	"happy": {
		"mouth-angles-up": 0.75,
		"l-cheek-bones-incr": 0.35,
		"r-cheek-bones-incr": 0.35,
		"eyebrows-trans-up": 0.25,
	},
	"sad": {
		"mouth-angles-down": 0.70,
		"eyebrows-trans-up": 0.25,
		"eyebrows-trans-backward": 0.25,
	},
	"angry": {
		"eyebrows-trans-down": 0.65,
		"eyebrows-trans-forward": 0.45,
		"mouth-angles-down": 0.40,
		"nose-flaring-incr": 0.45,
	},
	"surprised": {
		"eyebrows-trans-up": 0.85,
		"mouth-scale-vert-incr": 0.60,
		"l-eye-height1-incr": 0.50,
		"r-eye-height1-incr": 0.50,
	},
	"serious": {
		"eyebrows-trans-down": 0.35,
		"eyebrows-trans-forward": 0.25,
		"mouth-angles-down": 0.15,
	},
}

const EYEBALL_BASE_TEX := "res://humanizer/material/LeftEye-LowPolyEyeball/eyeball_albedo.image.res"
const EYEBALL_IRIS_TEX := "res://humanizer/material/LeftEye-LowPolyEyeball/overlay_iris_albedo.image.res"
const SKIN_FEMALE_TEX := "res://humanizer/material/Body-Default/female_uncolored.image.res"
const SKIN_MALE_TEX := "res://humanizer/material/Body-Default/male_uncolored.image.res"
const SKIN_NORMAL_TEX := "res://humanizer/material/Body-Default/skin_male_african_middleage_NRM.image.res"

static var _registry_ready: bool = false
static var _eye_tex_cache: Dictionary = {} # hex -> ImageTexture


static func ensure_registry_loaded() -> void:
	var reg: GDScript = load("res://addons/humanizer/scripts/services/registry.gd")
	if _registry_ready and not reg.equipment.is_empty():
		return
	var os_path: GDScript = load("res://addons/humanizer/scripts/utils/os_path.gd")
	if reg.equipment.is_empty():
		reg._get_rigs()
		reg.load_all()
		var any_zips := false
		for folder in ProjectSettings.get_setting("addons/humanizer/asset_import_paths"):
			for file_path in os_path.get_files_recursive(folder):
				if file_path.get_extension() == "zip":
					ProjectSettings.load_resource_pack(file_path)
					any_zips = true
		if any_zips:
			reg.load_all()
	_registry_ready = not reg.equipment.is_empty()


static func get_catalog() -> Dictionary:
	ensure_registry_loaded()
	var reg: GDScript = load("res://addons/humanizer/scripts/services/registry.gd")

	var hair_list: Array[String] = []
	var top_list: Array[String] = []
	var bottom_list: Array[String] = []
	var dress_list: Array[String] = []
	var shoes_list: Array[String] = []
	var hat_list: Array[String] = []
	var glasses_list: Array[String] = []
	var accessory_list: Array[String] = []
	var eyebrow_ids: Array[String] = []

	for equip_name in reg.equipment.keys():
		var ename := str(equip_name)
		var etype = reg.equipment[equip_name]
		var slots: Array = etype.slots
		if "hair" in slots:
			hair_list.append(ename)
		elif "torsoclothes" in slots and "legsclothes" in slots:
			dress_list.append(ename)
		elif "torsoclothes" in slots:
			top_list.append(ename)
		elif "legsclothes" in slots:
			bottom_list.append(ename)
		elif "feetclothes" in slots:
			shoes_list.append(ename)
		elif "headclothes" in slots:
			hat_list.append(ename)
		elif "glasses" in slots:
			glasses_list.append(ename)
		elif "accessory" in slots or ename.begins_with("Acc-") or _has_slot_prefix(slots, "acc_"):
			accessory_list.append(ename)
		elif ename.begins_with("LeftEyebrow-"):
			eyebrow_ids.append(ename.trim_prefix("LeftEyebrow-"))

	hair_list.sort()
	top_list.sort()
	bottom_list.sort()
	dress_list.sort()
	shoes_list.sort()
	hat_list.sort()
	glasses_list.sort()
	accessory_list.sort()
	eyebrow_ids.sort()

	return {
		"hair": hair_list,
		"eyebrows": eyebrow_ids,
		"eyelashes": ["", "natural", "full"],
		"top": top_list,
		"bottom": bottom_list,
		"dress": dress_list,
		"shoes": shoes_list,
		"hat": hat_list,
		"glasses": glasses_list,
		"accessory": accessory_list,
		"morphology_sliders": CharacterRecipeSchema.MORPHOLOGY_KEYS,
		"body_detail_sliders": CharacterRecipeSchema.BODY_DETAIL_KEYS,
		"face_sliders": CharacterRecipeSchema.FACE_KEYS,
		"expressions": EXPRESSION_TARGETS.keys(),
		"animations": RigNormalizer.PREVIEW_ANIMATIONS,
	}


static func build_character_async(recipe: Dictionary, expression_name: String = "neutral") -> Dictionary:
	ensure_registry_loaded()
	var reg: GDScript = load("res://addons/humanizer/scripts/services/registry.gd")
	var cfg_script: GDScript = load("res://addons/humanizer/scripts/resources/human_config.gd")
	var equip_script: GDScript = load("res://addons/humanizer/scripts/resources/equipment.gd")
	var live_script: GDScript = load("res://addons/humanizer/scripts/core/live_humanizer.gd")

	var cfg = cfg_script.new_default()
	cfg.rig = str(ProjectSettings.get_setting("addons/humanizer/default_skeleton", "game_engine-RETARGETED"))

	var equip_dict: Dictionary = recipe.get("equipment", {})
	_equip_if_valid(cfg, reg, equip_script, str(equip_dict.get("hair", "")))
	var dress_id := str(equip_dict.get("dress", ""))
	if not dress_id.is_empty():
		_equip_if_valid(cfg, reg, equip_script, dress_id)
	else:
		_equip_if_valid(cfg, reg, equip_script, str(equip_dict.get("top", "")))
		_equip_if_valid(cfg, reg, equip_script, str(equip_dict.get("bottom", "")))
	_equip_if_valid(cfg, reg, equip_script, str(equip_dict.get("shoes", "")))
	_equip_if_valid(cfg, reg, equip_script, str(equip_dict.get("hat", "")))
	_equip_if_valid(cfg, reg, equip_script, str(equip_dict.get("glasses", "")))
	_equip_if_valid(cfg, reg, equip_script, str(equip_dict.get("accessory", "")))
	var acc_list = equip_dict.get("accessories", [])
	if acc_list is Array:
		for acc_id in acc_list:
			_equip_if_valid(cfg, reg, equip_script, str(acc_id))
	_equip_if_valid(cfg, reg, equip_script, "Teeth-base")

	var brow_id := str(equip_dict.get("eyebrows", ""))
	if not brow_id.is_empty():
		_equip_if_valid(cfg, reg, equip_script, "LeftEyebrow-" + brow_id)
		_equip_if_valid(cfg, reg, equip_script, "RightEyebrow-" + brow_id)

	var lash_mode := str(equip_dict.get("eyelashes", "natural"))
	if lash_mode == "natural":
		_equip_if_valid(cfg, reg, equip_script, "LeftEyelash")
		_equip_if_valid(cfg, reg, equip_script, "RightEyelash")
	elif lash_mode == "full":
		_equip_if_valid(cfg, reg, equip_script, "LeftEyelash-False")
		_equip_if_valid(cfg, reg, equip_script, "RightEyelash-False")

	var target_input := _build_target_dict(recipe, expression_name)
	cfg.set_targets(target_input)

	var live = live_script.new()
	await live.load_config_async(cfg)

	var char_body: CharacterBody3D = live.get_CharacterBody3D(false)
	char_body.set_script(null)
	char_body.set_physics_process(false)
	if live.skeleton_changed.is_connected(live.update_skeleton_node):
		live.skeleton_changed.disconnect(live.update_skeleton_node)
	var old_tree := char_body.get_node_or_null("AnimationTree")
	if old_tree != null:
		char_body.remove_child(old_tree)
		old_tree.queue_free()
	apply_colors_fast(char_body, recipe)
	_attach_spring_bones_if_supported(char_body)

	return {
		"ok": true,
		"node": char_body,
		"live": live,
		"config": cfg,
	}


static func apply_morphology_fast(live: Variant, recipe: Dictionary, expression_name: String = "neutral") -> void:
	if live == null or not is_instance_valid(live):
		return
	var target_input := _build_target_dict(recipe, expression_name)
	live.set_targets(target_input)
	if live.physics_body != null and is_instance_valid(live.physics_body):
		var skel := RigNormalizer.find_skeleton(live.physics_body)
		if skel != null:
			live.adjust_skeleton(skel)
			var avatar := live.physics_body.get_node_or_null("Avatar") as MeshInstance3D
			if avatar != null:
				avatar.skin = skel.create_skin_from_rest_transforms()


static func apply_colors_fast(char_node: Node, recipe: Dictionary) -> void:
	if char_node == null or not is_instance_valid(char_node):
		return
	var avatar := char_node.get_node_or_null("Avatar") as MeshInstance3D
	if avatar == null or avatar.mesh == null:
		return

	var app: Dictionary = recipe.get("appearance", {})
	var morph: Dictionary = recipe.get("morphology", {})
	var gender := float(morph.get("gender", 0.5))
	var eq_colors: Dictionary = recipe.get("equipment_colors", {})
	var equip: Dictionary = recipe.get("equipment", {})

	var skin_col := Color.from_string(str(app.get("skin_tone", "#D9A88F")), Color("#D9A88F"))
	var hair_col := Color.from_string(str(app.get("hair_color", "#2B1E17")), Color("#2B1E17"))
	var brow_col := Color.from_string(str(app.get("eyebrow_color", "#241913")), hair_col * 0.8)
	var eye_hex := str(app.get("eye_color", "#4A6B53"))
	var eye_col := Color.from_string(eye_hex, Color("#4A6B53"))
	var pupil_size := clampf(float(app.get("pupil_size", 0.45)), 0.15, 0.85)
	var pupil_hex := str(app.get("pupil_color", "#06060A"))
	var pupil_col := Color.from_string(pupil_hex, Color("#06060A"))
	pupil_col.a = 1.0
	var eye_tex := _get_composited_eye_texture(eye_hex, eye_col, pupil_size, pupil_hex, pupil_col)
	var skin_tex := load(SKIN_FEMALE_TEX if gender < 0.5 else SKIN_MALE_TEX) as Texture2D
	var skin_nrm := load(SKIN_NORMAL_TEX) as Texture2D

	var top_name := str(equip.get("top", ""))
	var bot_name := str(equip.get("bottom", ""))
	var dress_name := str(equip.get("dress", ""))
	var shoes_name := str(equip.get("shoes", ""))
	var hair_name := str(equip.get("hair", ""))

	for i in range(avatar.mesh.get_surface_count()):
		var sname := str(avatar.mesh.surface_get_name(i))
		var mat := avatar.mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null:
			continue
		if sname == "Body-Default":
			if skin_tex != null:
				mat.albedo_texture = skin_tex
			if skin_nrm != null:
				mat.normal_enabled = true
				mat.normal_texture = skin_nrm
				mat.normal_scale = 0.22
			mat.albedo_color = skin_col
			mat.roughness = 0.62
		elif sname == hair_name or sname.begins_with("Hair-"):
			mat.albedo_color = Color(hair_col.r, hair_col.g, hair_col.b, 1.0)
		elif sname.begins_with("LeftEyebrow-") or sname.begins_with("RightEyebrow-"):
			mat.albedo_color = brow_col
		elif sname.begins_with("LeftEye-") or sname.begins_with("RightEye-"):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color = Color.WHITE
			if eye_tex != null:
				mat.albedo_texture = eye_tex
			mat.roughness = 0.22
			mat.metallic = 0.0
			mat.metallic_specular = 0.45
		elif (sname == top_name or sname == dress_name) and eq_colors.has("top"):
			var top_hex := str(eq_colors["top"]).to_upper()
			mat.albedo_color = Color.WHITE if top_hex == "#FFFFFF" else Color.from_string(top_hex, Color.WHITE)
		elif sname == bot_name and eq_colors.has("bottom"):
			var bot_hex := str(eq_colors["bottom"]).to_upper()
			mat.albedo_color = Color.WHITE if bot_hex == "#FFFFFF" else Color.from_string(bot_hex, Color.WHITE)
		elif sname == shoes_name and eq_colors.has("shoes"):
			var sh_hex := str(eq_colors["shoes"]).to_upper()
			mat.albedo_color = Color.WHITE if sh_hex == "#FFFFFF" else Color.from_string(sh_hex, Color.WHITE)


static func _get_composited_eye_texture(eye_hex: String, eye_col: Color, pupil_size: float = 0.45, pupil_hex: String = "#06060A", pupil_col: Color = Color(0.02, 0.02, 0.04, 1.0)) -> Texture2D:
	var snapped_pupil := snappedf(clampf(pupil_size, 0.15, 0.85), 0.02)
	var key := "%s_%s_%.2f" % [eye_hex.to_upper(), pupil_hex.to_upper(), snapped_pupil]
	if _eye_tex_cache.has(key):
		return _eye_tex_cache[key]
	if _eye_tex_cache.size() > 64:
		_eye_tex_cache.clear()
	var base_tex := load(EYEBALL_BASE_TEX) as Texture2D
	if base_tex == null:
		return null
	var iris_tex := load(EYEBALL_IRIS_TEX) as Texture2D
	if iris_tex == null:
		return base_tex

	var base_img := base_tex.get_image()
	var iris_img := iris_tex.get_image()
	if base_img == null or iris_img == null:
		return base_tex

	var out_img := base_img.duplicate() as Image
	if out_img.is_compressed():
		out_img.decompress()
	out_img.clear_mipmaps()
	var iris_dup := iris_img.duplicate() as Image
	if iris_dup.is_compressed():
		iris_dup.decompress()
	iris_dup.clear_mipmaps()

	const TEX_SIZE := 512
	if out_img.get_width() != TEX_SIZE or out_img.get_height() != TEX_SIZE:
		out_img.resize(TEX_SIZE, TEX_SIZE, Image.INTERPOLATE_BILINEAR)
	if iris_dup.get_width() != TEX_SIZE or iris_dup.get_height() != TEX_SIZE:
		iris_dup.resize(TEX_SIZE, TEX_SIZE, Image.INTERPOLATE_BILINEAR)
	if out_img.get_format() != Image.FORMAT_RGBA8:
		out_img.convert(Image.FORMAT_RGBA8)
	if iris_dup.get_format() != Image.FORMAT_RGBA8:
		iris_dup.convert(Image.FORMAT_RGBA8)

	# Normalized centers & radii measured from overlay_iris_albedo.image.res and eyeball front poles.
	var ur_center := Vector2(0.7051 * TEX_SIZE, 0.2969 * TEX_SIZE)
	var ll_center := Vector2(0.2920 * TEX_SIZE, 0.7026 * TEX_SIZE)
	var ur_r := 0.1162 * TEX_SIZE
	var ll_r := 0.1147 * TEX_SIZE

	var vivid_eye := eye_col.lerp(eye_col.lightened(0.25), 0.35)
	var limbal_col := Color(eye_col.r * 0.18, eye_col.g * 0.18, eye_col.b * 0.18, 1.0)
	var p_col := Color(pupil_col.r, pupil_col.g, pupil_col.b, 1.0)
	var pupil_ratio := lerpf(0.26, 0.64, snapped_pupil)

	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var bc := out_img.get_pixel(x, y)
			var sclera := Color(minf(bc.r * 1.45, 0.94), minf(bc.g * 1.45, 0.92), minf(bc.b * 1.45, 0.91), 1.0)

			var d_ur := p.distance_to(ur_center) / ur_r
			var d_ll := p.distance_to(ll_center) / ll_r
			var rn := minf(d_ur, d_ll)
			if rn > 1.04:
				out_img.set_pixel(x, y, sclera)
				continue

			var active_center := ur_center if d_ur <= d_ll else ll_center
			var active_r := ur_r if d_ur <= d_ll else ll_r
			var rel := (p - active_center) / active_r

			var ic := iris_dup.get_pixel(x, y)
			var fib := clampf((ic.r - 0.10) * 2.1 + 0.30, 0.18, 1.30)
			var col := Color(
				clampf(vivid_eye.r * fib, 0.0, 1.0),
				clampf(vivid_eye.g * fib, 0.0, 1.0),
				clampf(vivid_eye.b * fib, 0.0, 1.0),
				1.0
			)

			# Outer limbal ring darkening.
			if rn > 0.78:
				var limb_t := clampf((rn - 0.78) / 0.22, 0.0, 1.0)
				col = col.lerp(limbal_col, limb_t * 0.65)

			# Crisp anti-aliased pupil in chosen pupil color.
			if rn < pupil_ratio + 0.04:
				var pup_t := 1.0 - smoothstep(pupil_ratio - 0.02, pupil_ratio + 0.04, rn)
				col = col.lerp(p_col, pup_t)

			# Studio catchlights (primary upper-left + secondary lower-right).
			var d_c1 := rel.distance_to(Vector2(-0.25, -0.22))
			if d_c1 < 0.12:
				var c1_t := (1.0 - smoothstep(0.06, 0.12, d_c1)) * 0.88
				col = col.lerp(Color.WHITE, c1_t)
			var d_c2 := rel.distance_to(Vector2(0.22, 0.20))
			if d_c2 < 0.06:
				var c2_t := (1.0 - smoothstep(0.03, 0.06, d_c2)) * 0.45
				col = col.lerp(Color.WHITE, c2_t)

			var edge_alpha := 1.0 - smoothstep(0.96, 1.04, rn)
			out_img.set_pixel(x, y, sclera.lerp(col, edge_alpha))

	out_img.generate_mipmaps()
	var final_tex := ImageTexture.create_from_image(out_img)
	_eye_tex_cache[key] = final_tex
	return final_tex


static func _has_slot_prefix(slots: Array, prefix: String) -> bool:
	for s in slots:
		if str(s).begins_with(prefix):
			return true
	return false


static func _build_target_dict(recipe: Dictionary, expression_name: String) -> Dictionary:
	var out: Dictionary = {}
	var morph: Dictionary = recipe.get("morphology", {})
	var gender := float(morph.get("gender", 0.5))
	for k in CharacterRecipeSchema.MORPHOLOGY_KEYS:
		var val := float(morph.get(k, 0.33 if k in ["african", "asian", "caucasian"] else 0.5))
		if k == "cupsize" and gender > 0.55:
			# Scale cupsize smoothly down for male silhouettes unless explicitly feminine/androgynous.
			val = lerpf(val, 0.0, clampf((gender - 0.55) / 0.25, 0.0, 1.0))
		out[k] = val

	var body_det: Dictionary = morph.get("body_details", {})
	_apply_pair_map(BODY_DETAIL_TARGET_PAIRS, body_det, out)

	var face: Dictionary = morph.get("face", {})
	_apply_pair_map(FACE_TARGET_PAIRS, face, out)

	# Zero out all expression targets first, then apply active expression.
	for expr_dict in EXPRESSION_TARGETS.values():
		for tname in expr_dict.keys():
			out[tname] = float(out.get(tname, 0.0))

	var active_expr: Dictionary = EXPRESSION_TARGETS.get(expression_name.to_lower(), {})
	for tname in active_expr.keys():
		out[tname] = clampf(float(out.get(tname, 0.0)) + float(active_expr[tname]), 0.0, 1.0)

	return out


static func _apply_pair_map(pair_map: Dictionary, values: Dictionary, out: Dictionary) -> void:
	for key in pair_map.keys():
		var val := clampf(float(values.get(key, 0.5)), 0.0, 1.0)
		var neg_w := maxf(0.0, (0.5 - val) * 2.0)
		var pos_w := maxf(0.0, (val - 0.5) * 2.0)
		var pair: Dictionary = pair_map[key]
		for tname in pair["neg"]:
			out[tname] = neg_w
		for tname in pair["pos"]:
			out[tname] = pos_w


static func _equip_if_valid(cfg: Variant, reg: GDScript, equip_script: GDScript, equip_id: String) -> void:
	if equip_id.is_empty():
		return
	if equip_id in reg.equipment:
		cfg.add_equipment(equip_script.new(equip_id))


static func _attach_spring_bones_if_supported(char_body: Node3D) -> void:
	if not ClassDB.class_exists("SpringBoneSimulator3D"):
		return
	var skel := RigNormalizer.find_skeleton(char_body)
	if skel == null:
		return
	var secondary_bones := ["hair", "ponytail", "braid", "skirt", "coat"]
	var has_secondary := false
	for b in range(skel.get_bone_count()):
		var bname := skel.get_bone_name(b).to_lower()
		for kw in secondary_bones:
			if bname.contains(kw):
				has_secondary = true
				break
		if has_secondary:
			break
	if has_secondary:
		var sim: Object = ClassDB.instantiate("SpringBoneSimulator3D")
		if sim is Node:
			sim.name = "StudioSpringBones"
			skel.add_child(sim)

class_name CharacterRecipeSchema
extends RefCounted
## Validates, creates, merges, and randomizes *.char.json Character Recipes.

const SCHEMA_VERSION := "1.0"
const SUPPORTED_ENGINES := ["humanizer", "vrm", "glb"]

const MORPHOLOGY_KEYS := [
	"gender",
	"age",
	"height",
	"weight",
	"muscle",
	"proportions",
	"cupsize",
	"firmness",
	"african",
	"asian",
	"caucasian",
]

const BODY_DETAIL_KEYS := [
	"breast_height",
	"breast_spacing",
	"pectoral_muscle",
	"shoulder_width",
	"torso_vshape",
	"chest_width",
	"waist_size",
	"stomach_tone",
	"neck_thickness",
	"hip_width",
	"hip_circumference",
	"hip_depth",
	"buttocks_volume",
	"waist_to_hip",
	"upper_arm_muscle",
	"upper_arm_size",
	"thigh_size",
	"thigh_muscle",
	"calf_size",
	"leg_length",
]

const FACE_KEYS := [
	"head_width",
	"head_height",
	"face_fullness",
	"forehead_height",
	"eye_size",
	"eye_height",
	"eye_depth",
	"eye_slant",
	"brow_height",
	"brow_angle",
	"brow_depth",
	"nose_length",
	"nose_width",
	"nose_depth",
	"nose_bridge",
	"nose_tip_angle",
	"nostril_width",
	"cheekbones",
	"cheek_volume",
	"jaw_width",
	"jaw_drop",
	"chin_prominence",
	"chin_height",
	"chin_cleft",
	"mouth_width",
	"upper_lip_volume",
	"lower_lip_volume",
	"mouth_corners",
	"mouth_depth",
	"ear_size",
	"ear_wing",
	"ear_pointed",
]


static func create_default_recipe(char_id: String = "char_custom_01", char_name: String = "New Character") -> Dictionary:
	var body_details: Dictionary = {}
	for bk in BODY_DETAIL_KEYS:
		body_details[bk] = 0.5
	var face: Dictionary = {}
	for fk in FACE_KEYS:
		face[fk] = 0.5

	return {
		"schema_version": SCHEMA_VERSION,
		"id": char_id,
		"name": char_name,
		"engine": "humanizer",
		"base_model": "humanizer_default",
		"external_file": "",
		"tags": ["custom"],
		"morphology": {
			"gender": 0.5,
			"age": 0.35,
			"height": 0.5,
			"weight": 0.5,
			"muscle": 0.5,
			"proportions": 0.5,
			"cupsize": 0.5,
			"firmness": 0.5,
			"african": 0.33,
			"asian": 0.33,
			"caucasian": 0.34,
			"body_details": body_details,
			"face": face,
		},
		"appearance": {
			"skin_tone": "#D9A88F",
			"eye_color": "#4A6B53",
			"pupil_size": 0.45,
			"pupil_color": "#06060A",
			"hair_color": "#2B1E17",
			"eyebrow_color": "#241913",
			"freckles": 0.0,
		},
		"equipment": {
			"hair": "Hair-Short01",
			"eyebrows": "002",
			"eyelashes": "natural",
			"top": "Shirt-MakeHumanTShirt",
			"bottom": "Pants-SkinnyJeans",
			"dress": "",
			"shoes": "Shoes-01",
			"hat": "",
			"glasses": "",
			"accessory": "",
			"accessories": [],
		},
		"equipment_colors": {
			"top": "#35537A",
			"bottom": "#252B36",
			"shoes": "#2B2624",
		},
		"voice_profile": {
			"provider": "local_piper",
			"voice_id": "en_US-amy-medium",
			"pitch": 1.0,
			"speed": 1.0,
		},
	}


static func get_body_presets() -> Dictionary:
	return {
		"feminine": {
			"morphology": {
				"gender": 0.05,
				"cupsize": 0.65,
				"firmness": 0.65,
				"muscle": 0.30,
				"weight": 0.38,
				"proportions": 0.62,
				"body_details": {
					"shoulder_width": 0.30,
					"torso_vshape": 0.32,
					"waist_size": 0.28,
					"hip_width": 0.72,
					"hip_circumference": 0.72,
					"buttocks_volume": 0.70,
					"chest_width": 0.36,
					"neck_thickness": 0.35,
					"pectoral_muscle": 0.40,
					"upper_arm_muscle": 0.35,
					"thigh_size": 0.58,
				},
				"face": {
					"jaw_width": 0.35,
					"cheekbones": 0.65,
					"brow_depth": 0.38,
					"upper_lip_volume": 0.62,
					"lower_lip_volume": 0.64,
					"chin_prominence": 0.44,
				},
			},
		},
		"curvy_female": {
			"morphology": {
				"gender": 0.0,
				"cupsize": 0.88,
				"firmness": 0.60,
				"weight": 0.55,
				"muscle": 0.35,
				"proportions": 0.65,
				"body_details": {
					"shoulder_width": 0.32,
					"torso_vshape": 0.35,
					"waist_size": 0.25,
					"hip_width": 0.88,
					"hip_circumference": 0.88,
					"hip_depth": 0.78,
					"buttocks_volume": 0.88,
					"thigh_size": 0.72,
					"neck_thickness": 0.36,
				},
				"face": {
					"jaw_width": 0.36,
					"cheekbones": 0.68,
					"upper_lip_volume": 0.68,
					"lower_lip_volume": 0.70,
				},
			},
		},
		"balanced": {
			"morphology": {
				"gender": 0.5,
				"cupsize": 0.5,
				"firmness": 0.5,
				"muscle": 0.5,
				"weight": 0.5,
				"height": 0.5,
				"proportions": 0.5,
				"body_details": {
					"shoulder_width": 0.5,
					"torso_vshape": 0.5,
					"waist_size": 0.5,
					"hip_width": 0.5,
					"hip_circumference": 0.5,
					"hip_depth": 0.5,
					"buttocks_volume": 0.5,
					"chest_width": 0.5,
					"pectoral_muscle": 0.5,
					"neck_thickness": 0.5,
					"upper_arm_muscle": 0.5,
					"thigh_size": 0.5,
				},
			},
		},
		"athletic_male": {
			"morphology": {
				"gender": 0.95,
				"cupsize": 0.0,
				"firmness": 0.5,
				"muscle": 0.78,
				"weight": 0.45,
				"height": 0.75,
				"proportions": 0.60,
				"body_details": {
					"shoulder_width": 0.80,
					"torso_vshape": 0.82,
					"pectoral_muscle": 0.80,
					"waist_size": 0.38,
					"stomach_tone": 0.78,
					"hip_width": 0.36,
					"hip_circumference": 0.38,
					"buttocks_volume": 0.45,
					"upper_arm_muscle": 0.78,
					"thigh_muscle": 0.75,
					"neck_thickness": 0.68,
				},
				"face": {
					"jaw_width": 0.72,
					"brow_depth": 0.65,
					"chin_prominence": 0.65,
				},
			},
		},
		"broad_male": {
			"morphology": {
				"gender": 1.0,
				"cupsize": 0.0,
				"firmness": 0.5,
				"muscle": 0.88,
				"weight": 0.72,
				"height": 0.88,
				"proportions": 0.55,
				"body_details": {
					"shoulder_width": 0.92,
					"torso_vshape": 0.85,
					"chest_width": 0.85,
					"pectoral_muscle": 0.88,
					"neck_thickness": 0.82,
					"upper_arm_size": 0.84,
					"upper_arm_muscle": 0.88,
					"thigh_size": 0.78,
					"hip_width": 0.45,
				},
				"face": {
					"jaw_width": 0.82,
					"brow_depth": 0.74,
					"chin_prominence": 0.72,
					"head_width": 0.62,
				},
			},
		},
	}


static func is_safe_id(value: String) -> bool:
	if value.is_empty() or value.length() > 128:
		return false
	for i in range(value.length()):
		var c := value.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 97 and c <= 122) or c == 95
		if not ok:
			return false
	return true


static func sanitize_id(raw_name: String) -> String:
	var s := raw_name.strip_edges().to_lower()
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
		elif ch == " " or ch == "-":
			out += "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	out = out.strip_edges()
	if out.is_empty():
		out = "character_%d" % int(Time.get_unix_time_from_system())
	if not out.begins_with("char_"):
		out = "char_" + out
	return out


static func validate(recipe: Dictionary, catalog: Dictionary = {}) -> Dictionary:
	if str(recipe.get("schema_version", "")) != SCHEMA_VERSION:
		return {"ok": false, "error": "Unsupported or missing schema_version (expected '1.0').", "valid_values": [SCHEMA_VERSION]}
	if str(recipe.get("id", "")).strip_edges().is_empty():
		return {"ok": false, "error": "Character 'id' must be non-empty.", "valid_values": []}
	if not is_safe_id(str(recipe.get("id", "")).strip_edges()):
		return {"ok": false, "error": "Character 'id' may only contain lowercase letters, digits and underscores.", "valid_values": []}
	if str(recipe.get("name", "")).strip_edges().is_empty():
		return {"ok": false, "error": "Character 'name' must be non-empty.", "valid_values": []}
	var engine := str(recipe.get("engine", "humanizer"))
	if engine not in SUPPORTED_ENGINES:
		return {
			"ok": false,
			"error": "Unsupported engine '%s'." % engine,
			"valid_values": SUPPORTED_ENGINES,
		}

	if not catalog.is_empty() and engine == "humanizer":
		var equip: Dictionary = recipe.get("equipment", {})
		for slot_key in ["hair", "top", "bottom", "dress", "shoes", "hat", "glasses", "accessory", "eyelashes"]:
			var val := str(equip.get(slot_key, ""))
			if val.is_empty():
				continue
			var valid_list: Array = catalog.get(slot_key, [])
			if not valid_list.is_empty() and val not in valid_list:
				return {
					"ok": false,
					"error": "Invalid %s '%s'." % [slot_key, val],
					"valid_values": valid_list,
				}
		var valid_acc: Array = catalog.get("accessory", [])
		var acc_arr = equip.get("accessories", [])
		if not valid_acc.is_empty() and acc_arr is Array:
			for acc_item in acc_arr:
				var acc_s := str(acc_item)
				if not acc_s.is_empty() and acc_s not in valid_acc:
					return {
						"ok": false,
						"error": "Invalid accessory '%s'." % acc_s,
						"valid_values": valid_acc,
					}
	return {"ok": true, "error": "", "valid_values": []}


static func merge_patch(base_recipe: Dictionary, patch: Dictionary) -> Dictionary:
	var out: Dictionary = base_recipe.duplicate(true)
	if patch.has("name") and not str(patch["name"]).strip_edges().is_empty():
		out["name"] = str(patch["name"]).strip_edges()
	if patch.has("id") and not str(patch["id"]).strip_edges().is_empty():
		out["id"] = sanitize_id(str(patch["id"]))
	if patch.has("engine"):
		out["engine"] = str(patch["engine"])
	if patch.has("external_file"):
		out["external_file"] = str(patch["external_file"])
	if patch.has("tags") and patch["tags"] is Array:
		out["tags"] = (patch["tags"] as Array).duplicate()

	var morph: Dictionary = out.get("morphology", {})
	var patch_morph: Dictionary = patch.get("morphology", {})
	for k in MORPHOLOGY_KEYS:
		if patch_morph.has(k):
			var min_v := 0.20 if k == "age" else 0.0
			morph[k] = clampf(float(patch_morph[k]), min_v, 1.0)

	var body_det: Dictionary = morph.get("body_details", {})
	var patch_body: Dictionary = {}
	if patch_morph.has("body_details") and patch_morph["body_details"] is Dictionary:
		patch_body = patch_morph["body_details"]
	elif patch.has("body_details") and patch["body_details"] is Dictionary:
		patch_body = patch["body_details"]
	for bk in BODY_DETAIL_KEYS:
		if patch_body.has(bk):
			body_det[bk] = clampf(float(patch_body[bk]), 0.0, 1.0)
	morph["body_details"] = body_det

	var face: Dictionary = morph.get("face", {})
	var patch_face: Dictionary = {}
	if patch_morph.has("face") and patch_morph["face"] is Dictionary:
		patch_face = patch_morph["face"]
	elif patch.has("face") and patch["face"] is Dictionary:
		patch_face = patch["face"]
	for fk in FACE_KEYS:
		if patch_face.has(fk):
			face[fk] = clampf(float(patch_face[fk]), 0.0, 1.0)
	morph["face"] = face
	out["morphology"] = morph

	var app: Dictionary = out.get("appearance", {})
	var patch_app: Dictionary = patch.get("appearance", {})
	for ak in ["skin_tone", "eye_color", "pupil_color", "hair_color", "eyebrow_color"]:
		if patch_app.has(ak):
			app[ak] = _normalize_hex(str(patch_app[ak]), str(app.get(ak, "#FFFFFF")))
	if patch_app.has("pupil_size"):
		app["pupil_size"] = clampf(float(patch_app["pupil_size"]), 0.15, 0.85)
	if patch_app.has("freckles"):
		app["freckles"] = clampf(float(patch_app["freckles"]), 0.0, 1.0)
	out["appearance"] = app

	var equip: Dictionary = out.get("equipment", {})
	var patch_equip: Dictionary = patch.get("equipment", {})
	for ek in ["hair", "eyebrows", "eyelashes", "top", "bottom", "dress", "shoes", "hat", "glasses", "accessory"]:
		if patch_equip.has(ek):
			equip[ek] = str(patch_equip[ek])
	if patch_equip.has("accessories") and patch_equip["accessories"] is Array:
		var clean_acc: Array[String] = []
		for item in patch_equip["accessories"]:
			var s := str(item).strip_edges()
			if not s.is_empty() and s not in clean_acc:
				clean_acc.append(s)
		equip["accessories"] = clean_acc
	out["equipment"] = equip

	var eq_colors: Dictionary = out.get("equipment_colors", {})
	var patch_eq_colors: Dictionary = patch.get("equipment_colors", {})
	for ck in ["top", "bottom", "shoes"]:
		if patch_eq_colors.has(ck):
			eq_colors[ck] = _normalize_hex(str(patch_eq_colors[ck]), str(eq_colors.get(ck, "#FFFFFF")))
	out["equipment_colors"] = eq_colors

	return out


static func randomize_recipe(base_recipe: Dictionary, catalog: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out: Dictionary = base_recipe.duplicate(true)
	out["engine"] = "humanizer"

	var is_female := rng.randf() < 0.5
	var morph: Dictionary = out.get("morphology", {})
	morph["gender"] = snappedf(rng.randf_range(0.0, 0.20) if is_female else rng.randf_range(0.80, 1.0), 0.01)
	morph["age"] = snappedf(rng.randf_range(0.24, 0.70), 0.01)
	morph["height"] = snappedf(rng.randf_range(0.32, 0.65) if is_female else rng.randf_range(0.55, 0.90), 0.01)
	morph["weight"] = snappedf(rng.randf_range(0.30, 0.65), 0.01)
	morph["muscle"] = snappedf(rng.randf_range(0.20, 0.55) if is_female else rng.randf_range(0.45, 0.85), 0.01)
	morph["proportions"] = snappedf(rng.randf_range(0.38, 0.78), 0.01)
	morph["cupsize"] = snappedf(rng.randf_range(0.35, 0.85) if is_female else 0.0, 0.01)
	morph["firmness"] = snappedf(rng.randf_range(0.40, 0.75), 0.01)

	var body_det: Dictionary = morph.get("body_details", {})
	for bk in BODY_DETAIL_KEYS:
		body_det[bk] = snappedf(rng.randf_range(0.35, 0.65), 0.01)
	if is_female:
		body_det["shoulder_width"] = snappedf(rng.randf_range(0.25, 0.45), 0.01)
		body_det["waist_size"] = snappedf(rng.randf_range(0.22, 0.45), 0.01)
		body_det["hip_width"] = snappedf(rng.randf_range(0.60, 0.88), 0.01)
		body_det["hip_circumference"] = snappedf(rng.randf_range(0.60, 0.85), 0.01)
		body_det["buttocks_volume"] = snappedf(rng.randf_range(0.58, 0.86), 0.01)
	else:
		body_det["shoulder_width"] = snappedf(rng.randf_range(0.65, 0.92), 0.01)
		body_det["torso_vshape"] = snappedf(rng.randf_range(0.60, 0.88), 0.01)
		body_det["pectoral_muscle"] = snappedf(rng.randf_range(0.58, 0.88), 0.01)
		body_det["hip_width"] = snappedf(rng.randf_range(0.30, 0.50), 0.01)
	morph["body_details"] = body_det

	var face: Dictionary = morph.get("face", {})
	for fk in FACE_KEYS:
		face[fk] = snappedf(rng.randf_range(0.28, 0.72), 0.01)
	face["ear_pointed"] = 0.5
	morph["face"] = face
	out["morphology"] = morph

	var skin_palette := ["#F1C7B1", "#E2B298", "#D49B7C", "#B87C5C", "#8C583E", "#5C3827"]
	var hair_palette := ["#1D1715", "#3A261C", "#6E472B", "#B78B4C", "#8E3323", "#A4ABB6"]
	var eye_palette := ["#3D5A47", "#3D5E8C", "#5E432F", "#6B7280", "#2C353D"]
	var top_palette := ["#2F4B73", "#6B2D38", "#2E5A44", "#4A3F6B", "#262B34", "#9A6330"]
	var bot_palette := ["#1F242D", "#2E3B4E", "#3D352E", "#1A1D24"]

	var app: Dictionary = out.get("appearance", {})
	app["skin_tone"] = skin_palette[rng.randi_range(0, skin_palette.size() - 1)]
	app["hair_color"] = hair_palette[rng.randi_range(0, hair_palette.size() - 1)]
	app["eye_color"] = eye_palette[rng.randi_range(0, eye_palette.size() - 1)]
	app["pupil_size"] = snappedf(rng.randf_range(0.35, 0.56), 0.01)
	app["pupil_color"] = "#06060A"
	out["appearance"] = app

	var equip: Dictionary = out.get("equipment", {})
	for slot_key in ["hair", "eyebrows", "top", "bottom", "shoes"]:
		var choices: Array = catalog.get(slot_key, [])
		if not choices.is_empty():
			equip[slot_key] = str(choices[rng.randi_range(0, choices.size() - 1)])
	equip["dress"] = ""
	equip["glasses"] = ""
	equip["accessory"] = ""
	equip["accessories"] = []
	equip["eyelashes"] = "natural" if is_female else ""
	equip["hat"] = ""
	out["equipment"] = equip

	var eq_colors: Dictionary = out.get("equipment_colors", {})
	eq_colors["top"] = top_palette[rng.randi_range(0, top_palette.size() - 1)]
	eq_colors["bottom"] = bot_palette[rng.randi_range(0, bot_palette.size() - 1)]
	out["equipment_colors"] = eq_colors
	return out


static func _normalize_hex(raw: String, fallback: String) -> String:
	var c := Color.from_string(raw, Color(-1, -1, -1, -1))
	if c.r < 0.0:
		return fallback
	return "#" + c.to_html(false).to_upper()

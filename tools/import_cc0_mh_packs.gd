extends SceneTree
## Headless CC0 MakeHuman pack converter for max-animation-maker (zero Blender).
## Reads extracted MakeHuman packs from assets/humanizer_data/_mh2_cache/<pack_name>/
## and writes Godot-ready Humanizer resource packs into assets/humanizer_data/Community_*.zip.

const CACHE_DIR := "res://assets/humanizer_data/_mh2_cache"
const OUTPUT_DIR := "res://assets/humanizer_data"
const STAGE_ROOT := "user://_cc0_pack_stage"

const GROUP_MAP := {
	"hair": "Community_Hair_CC0.zip",
	"dress": "Community_Clothes_CC0.zip",
	"top": "Community_Clothes_CC0.zip",
	"bottom": "Community_Clothes_CC0.zip",
	"hat": "Community_Clothes_CC0.zip",
	"shoes": "Community_Footwear_CC0.zip",
	"glasses": "Community_Accessories_CC0.zip",
	"accessory": "Community_Accessories_CC0.zip",
}

const SKIP_KEYWORDS := [
	"eyebrow", "eyelash", "teeth", "tongue", "eyeball", "lowpolyeye", "highpolyeye",
	"proxy", "genital", "pubic", "nail", "skin_", "nude", "nipple", "anatomy",
]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var cache_abs := ProjectSettings.globalize_path(CACHE_DIR)
	if not DirAccess.dir_exists_absolute(cache_abs):
		printerr("Cache dir not found: ", cache_abs)
		quit(1)
		return

	var stage_abs := ProjectSettings.globalize_path(STAGE_ROOT)
	_remove_dir_recursive(stage_abs)
	DirAccess.make_dir_recursive_absolute(stage_abs)

	var mhclo_files: Array[String] = []
	_find_files_recursive(cache_abs, ".mhclo", mhclo_files)
	print("Found ", mhclo_files.size(), " .mhclo files in ", cache_abs)

	var counts := {
		"hair": 0, "dress": 0, "top": 0, "bottom": 0,
		"hat": 0, "shoes": 0, "glasses": 0, "accessory": 0,
		"skipped": 0, "failed": 0,
	}
	var used_ids: Dictionary = {}

	for mhclo_abs in mhclo_files:
		var rel := mhclo_abs.trim_prefix(cache_abs + "/")
		var pack_name := rel.get_slice("/", 0)
		var lower_rel := rel.to_lower()
		var skip := false
		for kw in SKIP_KEYWORDS:
			if lower_rel.contains(kw):
				skip = true
				break
		if skip:
			counts["skipped"] += 1
			continue

		var mhclo := MHCLO.new()
		mhclo.parse_file(mhclo_abs)
		if mhclo.vertex_data.is_empty() or mhclo.obj_file_name.is_empty():
			counts["failed"] += 1
			continue

		var base_dir := mhclo_abs.get_base_dir()
		var obj_abs := _resolve_file_ci(base_dir, mhclo.obj_file_name)
		if obj_abs.is_empty():
			counts["failed"] += 1
			continue

		var obj_data := _parse_obj(obj_abs)
		if not bool(obj_data.get("ok", false)):
			counts["failed"] += 1
			continue
		var vert_count := int(obj_data.get("raw_vert_count", 0))
		if vert_count <= 0 or vert_count != mhclo.vertex_data.size():
			# Some community assets have minor vertex count mismatches; skip unsafe ones.
			counts["failed"] += 1
			continue

		mhclo.mh2gd_index = obj_data["mh2gd_index"]
		mhclo.uv_array = obj_data["uv_array"]
		mhclo.index_array = obj_data["index_array"]
		mhclo.custom0_array = obj_data["custom0_array"]

		var cat_info := _classify_asset(pack_name, rel, mhclo)
		var cat: String = cat_info["category"]
		var slots: Array[String] = cat_info["slots"]
		var prefix: String = cat_info["prefix"]

		var raw_stem := mhclo_abs.get_file().get_basename()
		var equip_id := _make_unique_id(prefix + _sanitize_token(raw_stem), used_ids)
		var disp := mhclo.display_name.strip_edges()
		if disp.is_empty():
			disp = _prettify_name(raw_stem)

		var group_zip: String = GROUP_MAP.get(cat, "Community_Clothes_CC0.zip")
		var zip_stage := stage_abs.path_join(group_zip.get_basename())
		var equip_dir := zip_stage.path_join("humanizer/equipment").path_join(equip_id)
		var mat_dir := zip_stage.path_join("humanizer/material").path_join(equip_id)
		DirAccess.make_dir_recursive_absolute(equip_dir)
		DirAccess.make_dir_recursive_absolute(mat_dir)

		# Convert materials (.mhmat) -> StandardMaterial3D .res with embedded PortableCompressedTexture2D.
		var mat_paths: Dictionary = {}
		var mhmat_files: Array[String] = []
		_find_files_in_dir(base_dir, ".mhmat", mhmat_files)
		for mhmat_abs in mhmat_files:
			var mat := _mhmat_to_material(mhmat_abs, cat == "hair")
			if mat != null:
				var mname := mhmat_abs.get_file().get_basename()
				var mat_out_abs := mat_dir.path_join(mname + ".res")
				var err := ResourceSaver.save(mat, mat_out_abs)
				if err == OK:
					mat_paths[mname] = "res://humanizer/material/%s/%s.res" % [equip_id, mname]

		if mat_paths.is_empty():
			var fallback_mat := StandardMaterial3D.new()
			fallback_mat.resource_name = "default"
			fallback_mat.albedo_color = Color(0.75, 0.75, 0.75) if cat != "hair" else Color(0.9, 0.9, 0.9)
			var mat_out_abs := mat_dir.path_join("default.res")
			if ResourceSaver.save(fallback_mat, mat_out_abs) == OK:
				mat_paths["default"] = "res://humanizer/material/%s/default.res" % equip_id

		var def_mat := mhclo.default_material.get_file().get_basename()
		if def_mat.is_empty() or not mat_paths.has(def_mat):
			def_mat = str(mat_paths.keys()[0])

		var equip_type := HumanizerEquipmentType.new()
		equip_type.resource_name = equip_id
		equip_type.display_name = disp
		equip_type.path = "res://humanizer/equipment/" + equip_id
		equip_type.default_material = def_mat
		equip_type.material_override = ""
		equip_type.textures = mat_paths
		equip_type.overlays = {}
		if cat == "accessory":
			equip_type.slots = ["acc_" + equip_id] as Array[String]
		else:
			equip_type.slots = slots

		var res_err := ResourceSaver.save(equip_type, equip_dir.path_join(equip_id + ".res"))
		var mhclo_err := ResourceSaver.save(mhclo, equip_dir.path_join(equip_id + ".mhclo.res"))
		if res_err == OK and mhclo_err == OK:
			counts[cat] += 1
		else:
			counts["failed"] += 1

	# Pack each stage folder into its Community_*.zip in OUTPUT_DIR.
	var out_abs := ProjectSettings.globalize_path(OUTPUT_DIR)
	var unique_zips: Dictionary = {}
	for z in GROUP_MAP.values():
		unique_zips[z] = true
	for zip_name in unique_zips.keys():
		var zip_stage := stage_abs.path_join(str(zip_name).get_basename())
		if DirAccess.dir_exists_absolute(zip_stage):
			var dest_zip := out_abs.path_join(str(zip_name))
			_pack_dir_to_zip(zip_stage, dest_zip)
			print("Packed ", dest_zip)

	_remove_dir_recursive(stage_abs)
	print("CC0_IMPORT_SUMMARY ", JSON.stringify(counts))
	quit(0)


func _classify_asset(pack_name: String, rel_path: String, mhclo: MHCLO) -> Dictionary:
	var p := (pack_name + " " + rel_path + " " + " ".join(mhclo.tags)).to_lower()
	if pack_name.contains("hair") or "hair" in mhclo.tags or p.contains("scalp"):
		return {"category": "hair", "slots": ["hair"] as Array[String], "prefix": "Hair-"}
	if pack_name.contains("Glasses") or p.contains("glasses") or p.contains("goggle") or p.contains("eyewear") or p.contains("sunglass"):
		return {"category": "glasses", "slots": ["glasses"] as Array[String], "prefix": "Glasses-"}
	if pack_name.contains("Footwear") or p.contains("shoe") or p.contains("boot") or p.contains("sneaker") or p.contains("heel") or p.contains("sandal") or p.contains("slipper") or p.contains("sock"):
		return {"category": "shoes", "slots": ["feetclothes"] as Array[String], "prefix": "Shoes-"}
	if pack_name.contains("jewelery") or p.contains("necklace") or p.contains("earring") or p.contains("bracelet") or p.contains("ring") or p.contains("belt") or p.contains("cape") or p.contains("cloak") or p.contains("scarf") or p.contains("shield") or p.contains("watch") or p.contains("pendant") or p.contains("amulet") or p.contains("sword") or p.contains("axe") or p.contains("weapon") or p.contains("dagger") or p.contains("spear") or p.contains("hammer") or p.contains("bow") or p.contains("quiver") or p.contains("glove") or p.contains("mask") or p.contains("beard") or p.contains("moustache") or p.contains("mustache") or p.contains("bracer") or p.contains("pauldron") or p.contains("wing") or p.contains("tail"):
		return {"category": "accessory", "slots": ["accessory"] as Array[String], "prefix": "Acc-"}
	if p.contains("hat") or p.contains("helmet") or p.contains("cap") or p.contains("hood") or p.contains("crown") or p.contains("beanie") or p.contains("bandana") or p.contains("beret"):
		return {"category": "hat", "slots": ["headclothes"] as Array[String], "prefix": "Hat-"}
	if pack_name.contains("dresses") or p.contains("dress") or p.contains("gown") or p.contains("robe") or p.contains("jumpsuit") or p.contains("overall") or p.contains("tunic_full") or p.contains("swimsuit"):
		return {"category": "dress", "slots": ["torsoclothes", "legsclothes"] as Array[String], "prefix": "Dress-"}
	if p.contains("pant") or p.contains("jean") or p.contains("short") or p.contains("skirt") or p.contains("trouser") or p.contains("legging") or p.contains("kilt") or p.contains("brief") or p.contains("underwear"):
		return {"category": "bottom", "slots": ["legsclothes"] as Array[String], "prefix": "Pants-"}
	return {"category": "top", "slots": ["torsoclothes"] as Array[String], "prefix": "Shirt-"}


func _parse_obj(obj_abs: String) -> Dictionary:
	var f := FileAccess.open(obj_abs, FileAccess.READ)
	if f == null:
		return {"ok": false}
	var raw_verts := PackedVector3Array()
	var raw_uvs: Array[Vector2] = []
	var faces: Array = []

	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("v "):
			var parts := line.split(" ", false)
			if parts.size() >= 4:
				raw_verts.append(Vector3(float(parts[1]), float(parts[2]), float(parts[3])))
		elif line.begins_with("vt "):
			var parts := line.split(" ", false)
			if parts.size() >= 3:
				raw_uvs.append(Vector2(float(parts[1]), float(parts[2])))
		elif line.begins_with("f "):
			var parts := line.split(" ", false)
			if parts.size() < 4:
				continue
			var face_pts: Array = []
			for i in range(1, parts.size()):
				var segs := parts[i].split("/", false)
				var vi := int(segs[0])
				if vi < 0:
					vi = raw_verts.size() + vi
				else:
					vi -= 1
				var ti := 0
				if segs.size() >= 2 and not segs[1].is_empty():
					ti = int(segs[1])
					if ti < 0:
						ti = raw_uvs.size() + ti
					else:
						ti -= 1
				if vi < 0 or vi >= raw_verts.size():
					face_pts.clear()
					break
				if ti < 0 or ti >= raw_uvs.size():
					ti = 0
				face_pts.append([vi, ti])
			if face_pts.size() >= 3:
				faces.append(face_pts)
	f.close()

	if raw_verts.is_empty() or faces.is_empty():
		return {"ok": false}
	if raw_uvs.is_empty():
		raw_uvs.append(Vector2.ZERO)

	var unique_pairs: Dictionary = {}
	var gd2mh: Array[int] = []
	var uv_arr := PackedVector2Array()
	var custom0 := PackedFloat32Array()
	var idx_arr := PackedInt32Array()

	for face in faces:
		var tri_ids: Array[int] = []
		for pt in face:
			var key := "%d/%d" % [pt[0], pt[1]]
			var gid := -1
			if unique_pairs.has(key):
				gid = int(unique_pairs[key])
			else:
				gid = gd2mh.size()
				unique_pairs[key] = gid
				gd2mh.append(int(pt[0]))
				uv_arr.append(raw_uvs[int(pt[1])])
				custom0.append(float(pt[0]))
			tri_ids.append(gid)
		# Fan triangulation matching Humanizer ObjToMesh winding.
		for k in range(1, tri_ids.size() - 1):
			idx_arr.append(tri_ids[k + 1])
			idx_arr.append(tri_ids[k])
			idx_arr.append(tri_ids[0])

	var mh2gd: Array = []
	mh2gd.resize(raw_verts.size())
	for gid in range(gd2mh.size()):
		var mid := gd2mh[gid]
		if mh2gd[mid] == null:
			mh2gd[mid] = []
		(mh2gd[mid] as Array).append(gid)

	return {
		"ok": true,
		"raw_vert_count": raw_verts.size(),
		"mh2gd_index": mh2gd,
		"uv_array": uv_arr,
		"index_array": idx_arr,
		"custom0_array": custom0,
	}


func _mhmat_to_material(mhmat_abs: String, is_hair: bool) -> StandardMaterial3D:
	var f := FileAccess.open(mhmat_abs, FileAccess.READ)
	if f == null:
		return null
	var mat := StandardMaterial3D.new()
	mat.resource_name = mhmat_abs.get_file().get_basename()
	var base_dir := mhmat_abs.get_base_dir()

	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line.begins_with("diffuseColor "):
			var p := line.split_floats(" ", false)
			if p.size() >= 4:
				mat.albedo_color = Color(p[1], p[2], p[3], 1.0)
		elif line.begins_with("shininess "):
			var p := line.split_floats(" ", false)
			if p.size() >= 2:
				mat.roughness = clampf(1.0 - p[1] * 0.5, 0.15, 0.95)
		elif line.begins_with("transparent "):
			var val := line.get_slice(" ", 1).strip_edges().to_lower()
			if val == "true":
				if is_hair:
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					mat.alpha_scissor_threshold = 0.35
				else:
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		elif line.begins_with("backfaceCull "):
			var val := line.get_slice(" ", 1).strip_edges().to_lower()
			if val == "false":
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif line.begins_with("diffuseTexture "):
			var tex := _load_portable_texture(_resolve_file_ci(base_dir, line.substr(15).strip_edges()), false, false)
			if tex != null:
				mat.albedo_texture = tex
		elif line.begins_with("normalmapTexture "):
			var tex := _load_portable_texture(_resolve_file_ci(base_dir, line.substr(17).strip_edges()), true, false)
			if tex != null:
				mat.normal_texture = tex
				mat.normal_enabled = true
		elif line.begins_with("bumpTexture "):
			var tex := _load_portable_texture(_resolve_file_ci(base_dir, line.substr(12).strip_edges()), true, true)
			if tex != null:
				mat.normal_texture = tex
				mat.normal_enabled = true
		elif line.begins_with("aomapTexture "):
			var tex := _load_portable_texture(_resolve_file_ci(base_dir, line.substr(13).strip_edges()), false, false)
			if tex != null:
				mat.ao_texture = tex
				mat.ao_enabled = true
		elif line.begins_with("normalmapIntensity "):
			var p := line.split_floats(" ", false)
			if p.size() >= 2:
				mat.normal_scale = clampf(p[1], 0.0, 2.0)
	f.close()

	if is_hair:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if mat.albedo_texture != null and mat.albedo_texture.get_image() != null:
			if mat.albedo_texture.get_image().detect_alpha() != Image.ALPHA_NONE:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.35
	return mat


func _load_portable_texture(img_abs: String, is_normal: bool, is_bump: bool) -> PortableCompressedTexture2D:
	if img_abs.is_empty() or not FileAccess.file_exists(img_abs):
		return null
	var img := Image.load_from_file(img_abs)
	if img == null or img.is_empty():
		return null
	var max_dim := maxi(img.get_width(), img.get_height())
	if max_dim > 512:
		var scale := 512.0 / float(max_dim)
		img.resize(maxi(1, int(img.get_width() * scale)), maxi(1, int(img.get_height() * scale)), Image.INTERPOLATE_BILINEAR)
	if is_bump:
		img.bump_map_to_normal_map()
		is_normal = true
	img.generate_mipmaps(is_normal)
	var ptex := PortableCompressedTexture2D.new()
	ptex.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	return ptex


func _pack_dir_to_zip(src_dir_abs: String, dest_zip_abs: String) -> void:
	if FileAccess.file_exists(dest_zip_abs):
		DirAccess.remove_absolute(dest_zip_abs)
	var packer := ZIPPacker.new()
	if packer.open(dest_zip_abs) != OK:
		printerr("Failed to open zip for writing: ", dest_zip_abs)
		return
	var files: Array[String] = []
	_find_all_files_recursive(src_dir_abs, files)
	for fpath in files:
		var rel := fpath.trim_prefix(src_dir_abs + "/")
		var bytes := FileAccess.get_file_as_bytes(fpath)
		packer.start_file(rel)
		packer.write_file(bytes)
		packer.close_file()
	packer.close()


func _resolve_file_ci(base_dir: String, rel_name: String) -> String:
	var clean := rel_name.strip_edges().replace("\\", "/")
	if clean.is_empty():
		return ""
	var direct := base_dir.path_join(clean)
	if FileAccess.file_exists(direct):
		return direct
	var fname := clean.get_file().to_lower()
	var da := DirAccess.open(base_dir)
	if da != null:
		da.list_dir_begin()
		var entry := da.get_next()
		while not entry.is_empty():
			if not da.current_is_dir() and entry.to_lower() == fname:
				da.list_dir_end()
				return base_dir.path_join(entry)
			entry = da.get_next()
		da.list_dir_end()
	return ""


func _find_files_recursive(dir_abs: String, ext: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_abs)
	if da == null:
		return
	da.list_dir_begin()
	var entry := da.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full := dir_abs.path_join(entry)
			if da.current_is_dir():
				_find_files_recursive(full, ext, out)
			elif entry.to_lower().ends_with(ext):
				out.append(full)
		entry = da.get_next()
	da.list_dir_end()


func _find_all_files_recursive(dir_abs: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_abs)
	if da == null:
		return
	da.list_dir_begin()
	var entry := da.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full := dir_abs.path_join(entry)
			if da.current_is_dir():
				_find_all_files_recursive(full, out)
			else:
				out.append(full)
		entry = da.get_next()
	da.list_dir_end()


func _find_files_in_dir(dir_abs: String, ext: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_abs)
	if da == null:
		return
	da.list_dir_begin()
	var entry := da.get_next()
	while not entry.is_empty():
		if not da.current_is_dir() and entry.to_lower().ends_with(ext):
			out.append(dir_abs.path_join(entry))
		entry = da.get_next()
	da.list_dir_end()


func _sanitize_token(raw: String) -> String:
	var out := ""
	for i in range(raw.length()):
		var ch := raw[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	return out.strip_edges()


func _prettify_name(raw: String) -> String:
	return raw.replace("_", " ").replace("-", " ").strip_edges().capitalize()


func _make_unique_id(base_id: String, used: Dictionary) -> String:
	var candidate := base_id
	var n := 2
	while used.has(candidate):
		candidate = "%s_%d" % [base_id, n]
		n += 1
	used[candidate] = true
	return candidate


func _remove_dir_recursive(dir_abs: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_abs):
		return
	var da := DirAccess.open(dir_abs)
	if da == null:
		return
	da.list_dir_begin()
	var entry := da.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full := dir_abs.path_join(entry)
			if da.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		entry = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(dir_abs)

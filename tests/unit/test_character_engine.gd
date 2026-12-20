extends SceneTree


func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	quit(1)


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	# 1. Schema validation & merge_patch
	var default_rec := CharacterRecipeSchema.create_default_recipe("char_test_01", "Test Hero")
	if not bool(CharacterRecipeSchema.validate(default_rec).get("ok", false)):
		_fail("Default recipe failed validation")
		return

	var patched := CharacterRecipeSchema.merge_patch(default_rec, {
		"name": "Hero Updated",
		"morphology": {"height": 0.9, "age": 0.75},
		"face": {"jaw_width": 0.8},
		"equipment": {"hair": "Hair-Short02"},
	})
	if str(patched["name"]) != "Hero Updated" or not is_equal_approx(float(patched["morphology"]["height"]), 0.9):
		_fail("merge_patch failed on name/morphology")
		return
	if not is_equal_approx(float(patched["morphology"]["face"]["jaw_width"]), 0.8):
		_fail("merge_patch failed on face")
		return

	# 2. CharacterEngine library + CommandBus Undo/Redo + Save round-trip
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var stage := Node3D.new()
	root.add_child(stage)
	engine.attach_stage(stage)

	var lib := engine.list_library()
	if lib.size() < 4:
		stage.queue_free()
		_fail("Expected at least 4 starter characters in library, got %d" % lib.size())
		return

	var load_res := engine.load_character_by_id("char_sara_01")
	if not bool(load_res.get("ok", false)):
		stage.queue_free()
		_fail("Failed to load starter char_sara_01")
		return

	# Wait for async character build to finish (up to 15s)
	for _w in range(150):
		if engine.get_active_node() != null:
			break
		await create_timer(0.1).timeout
	if engine.get_active_node() == null:
		stage.queue_free()
		_fail("Timed out waiting for char_sara_01 to build")
		return

	var upd := engine.update_recipe_patch({
		"morphology": {
			"gender": 0.05,
			"height": 0.88,
			"muscle": 0.72,
			"cupsize": 0.75,
			"firmness": 0.65,
			"body_details": {
				"hip_width": 0.82,
				"waist_size": 0.28,
				"shoulder_width": 0.34,
				"buttocks_volume": 0.78,
			},
			"face": {
				"upper_lip_volume": 0.70,
				"ear_pointed": 0.85,
				"nose_bridge": 0.65,
			},
		},
		"appearance": {"hair_color": "#8E3323", "eye_color": "#3D6A9E"},
	})
	if not bool(upd.get("ok", false)):
		stage.queue_free()
		_fail("update_recipe_patch failed: " + str(upd.get("error", "")))
		return
	if not is_equal_approx(float(engine.active_recipe["morphology"]["height"]), 0.88):
		stage.queue_free()
		_fail("Active recipe height did not update")
		return
	if not is_equal_approx(float(engine.active_recipe["morphology"]["body_details"]["hip_width"]), 0.82):
		stage.queue_free()
		_fail("Active recipe body_details.hip_width did not update")
		return

	# Verify realistic eye & skin textures on Avatar surfaces (prevent solid-blue eyeball regression)
	var avatar := engine.get_active_node().get_node_or_null("Avatar") as MeshInstance3D
	if avatar != null and avatar.mesh != null:
		var checked_eye := false
		var checked_skin := false
		for si in range(avatar.mesh.get_surface_count()):
			var sname := str(avatar.mesh.surface_get_name(si))
			var mat := avatar.mesh.surface_get_material(si) as StandardMaterial3D
			if mat == null:
				continue
			if sname.begins_with("LeftEye-") or sname.begins_with("RightEye-"):
				checked_eye = true
				if mat.albedo_texture == null or not mat.albedo_color.is_equal_approx(Color.WHITE):
					stage.queue_free()
					_fail("LeftEye material missing albedo_texture or has non-white albedo_color")
					return
				var eye_img := mat.albedo_texture.get_image()
				if eye_img != null and not eye_img.is_empty():
					var ew := eye_img.get_width()
					var eh := eye_img.get_height()
					var ur_p := eye_img.get_pixel(int(0.7051 * ew), int(0.2969 * eh))
					var ll_p := eye_img.get_pixel(int(0.2920 * ew), int(0.7026 * eh))
					var sclera_p := eye_img.get_pixel(ew / 2, eh / 2)
					if ur_p.r > 0.12 or ur_p.g > 0.12 or ur_p.b > 0.12:
						stage.queue_free()
						_fail("UR eye pupil center not dark enough: %s" % str(ur_p))
						return
					if ll_p.r > 0.12 or ll_p.g > 0.12 or ll_p.b > 0.12:
						stage.queue_free()
						_fail("LL eye pupil center not dark enough: %s" % str(ll_p))
						return
					if sclera_p.r < 0.60 or sclera_p.g < 0.60:
						stage.queue_free()
						_fail("Eye sclera too dark: %s" % str(sclera_p))
						return
			elif sname == "Body-Default":
				checked_skin = true
				if mat.albedo_texture == null:
					stage.queue_free()
					_fail("Body-Default skin material missing albedo_texture")
					return
		if not checked_eye or not checked_skin:
			stage.queue_free()
			_fail("Did not find both LeftEye and Body-Default surfaces on Avatar")
			return

	# Undo & verify revert
	core.command_bus.undo()
	if is_equal_approx(float(engine.active_recipe["morphology"]["height"]), 0.88):
		stage.queue_free()
		_fail("Undo did not revert height")
		return
	core.command_bus.redo()
	if not is_equal_approx(float(engine.active_recipe["morphology"]["height"]), 0.88):
		stage.queue_free()
		_fail("Redo did not restore height")
		return

	# Save & reload round-trip
	var save_res := engine.save_active_character("Sara Test Save", "char_phase1_test_tmp")
	if not bool(save_res.get("ok", false)):
		stage.queue_free()
		_fail("save_active_character failed: " + str(save_res.get("error", "")))
		return
	var saved_path := str(save_res["data"]["path"])
	if not FileAccess.file_exists(saved_path):
		stage.queue_free()
		_fail("Saved character file missing at " + saved_path)
		return

	# Test all 5 preview animations & expressions on Humanizer AND verify real bone pose motion
	var h_node := engine.get_active_node()
	var h_skel := RigNormalizer.find_skeleton(h_node)
	if h_node == null or h_skel == null:
		stage.queue_free()
		_fail("Humanizer active node or skeleton missing")
		return
	if h_node.get_node_or_null("AnimationTree") != null:
		stage.queue_free()
		_fail("Competing AnimationTree was not removed from Humanizer node")
		return

	for anim in RigNormalizer.PREVIEW_ANIMATIONS:
		var pres := engine.preview_character(anim, "happy")
		if not bool(pres.get("ok", false)):
			stage.queue_free()
			_fail("Preview failed for Humanizer animation: " + anim)
			return
		var player := h_node.get_node_or_null("StudioPreviewPlayer") as AnimationPlayer
		if player == null or not player.is_playing():
			stage.queue_free()
			_fail("StudioPreviewPlayer is not playing for: " + anim)
			return
		player.advance(0.15)
		player.advance(0.15)
		player.advance(0.15)
		var check_bone := "LeftUpperLeg" if anim in ["walk", "sit"] else "RightUpperArm"
		var b_idx := h_skel.find_bone(check_bone)
		if b_idx < 0:
			stage.queue_free()
			_fail("Missing bone %s on Humanizer skeleton" % check_bone)
			return
		var rest_q := h_skel.get_bone_rest(b_idx).basis.get_rotation_quaternion()
		var pose_q := h_skel.get_bone_pose_rotation(b_idx)
		if pose_q.angle_to(rest_q) < 0.05:
			stage.queue_free()
			_fail("Bone %s did not animate during '%s' (angle=%.4f)" % [check_bone, anim, pose_q.angle_to(rest_q)])
			return

		# Anatomical 3D global pose & arm anti-clipping checks
		var hips_p := h_skel.get_bone_global_pose(h_skel.find_bone("Hips")).origin
		var l_knee_p := h_skel.get_bone_global_pose(h_skel.find_bone("LeftLowerLeg")).origin
		var l_foot_p := h_skel.get_bone_global_pose(h_skel.find_bone("LeftFoot")).origin
		var l_elbow_p := h_skel.get_bone_global_pose(h_skel.find_bone("LeftLowerArm")).origin
		var r_elbow_p := h_skel.get_bone_global_pose(h_skel.find_bone("RightLowerArm")).origin
		var l_hand_p := h_skel.get_bone_global_pose(h_skel.find_bone("LeftHand")).origin
		var r_hand_p := h_skel.get_bone_global_pose(h_skel.find_bone("RightHand")).origin
		var head_p := h_skel.get_bone_global_pose(h_skel.find_bone("Head")).origin
		var spine_p := h_skel.get_bone_global_pose(h_skel.find_bone("Spine")).origin
		if l_elbow_p.x <= 0.10 or r_elbow_p.x >= -0.10:
			stage.queue_free()
			_fail("Elbows clipped into torso in '%s': l_x=%.3f r_x=%.3f" % [anim, l_elbow_p.x, r_elbow_p.x])
			return
		if l_hand_p.x - r_hand_p.x <= 0.14:
			stage.queue_free()
			_fail("Hands crossed/clipped in '%s': l_x=%.3f r_x=%.3f" % [anim, l_hand_p.x, r_hand_p.x])
			return
		if anim == "sit":
			if l_knee_p.z <= hips_p.z + 0.20:
				stage.queue_free()
				_fail("Sit knees not forward (+Z): knee.z=%.3f hips.z=%.3f" % [l_knee_p.z, hips_p.z])
				return
			if l_foot_p.y >= l_knee_p.y - 0.20:
				stage.queue_free()
				_fail("Sit shins not pointing down: foot.y=%.3f knee.y=%.3f" % [l_foot_p.y, l_knee_p.y])
				return
			if l_hand_p.z <= hips_p.z + 0.08 or r_hand_p.z <= hips_p.z + 0.08:
				stage.queue_free()
				_fail("Sit hands not in front of torso: l=%.3f r=%.3f hips=%.3f" % [l_hand_p.z, r_hand_p.z, hips_p.z])
				return
		elif anim == "wave":
			if r_hand_p.y <= head_p.y - 0.15:
				stage.queue_free()
				_fail("Wave right hand not raised near head: r_hand.y=%.3f head.y=%.3f" % [r_hand_p.y, head_p.y])
				return
		elif anim == "talk":
			if l_hand_p.z <= spine_p.z + 0.10 or r_hand_p.z <= spine_p.z + 0.10:
				stage.queue_free()
				_fail("Talk hands not in front of chest: l=%.3f r=%.3f spine=%.3f" % [l_hand_p.z, r_hand_p.z, spine_p.z])
				return

	# 2b. Verify pupil_size + pupil_color + mipmaps & expanded CC0 hair/wardrobe catalog
	var small_eye := HumanizerAdapter._get_composited_eye_texture("#3D6A9E", Color("#3D6A9E"), 0.20).get_image()
	var large_eye := HumanizerAdapter._get_composited_eye_texture("#3D6A9E", Color("#3D6A9E"), 0.80).get_image()
	if not small_eye.has_mipmaps() or not large_eye.has_mipmaps():
		stage.queue_free()
		_fail("Expected composited eye textures to have mipmaps generated")
		return
	var custom_pupil_img := HumanizerAdapter._get_composited_eye_texture("#3D6A9E", Color("#3D6A9E"), 0.50, "#AA1122", Color("#AA1122")).get_image()
	var cp_px := custom_pupil_img.get_pixel(int(0.7051 * custom_pupil_img.get_width()), int(0.2969 * custom_pupil_img.get_height()))
	if cp_px.r < 0.50 or cp_px.g > 0.20:
		stage.queue_free()
		_fail("Custom pupil_color #AA1122 did not tint pupil center: %s" % str(cp_px))
		return
	var small_dark := 0
	var large_dark := 0
	var cx_eye := int(0.7051 * small_eye.get_width())
	var cy_eye := int(0.2969 * small_eye.get_height())
	for dy in range(-36, 37, 2):
		for dx in range(-36, 37, 2):
			if small_eye.get_pixel(cx_eye + dx, cy_eye + dy).r < 0.08:
				small_dark += 1
			if large_eye.get_pixel(cx_eye + dx, cy_eye + dy).r < 0.08:
				large_dark += 1
	if large_dark <= small_dark:
		stage.queue_free()
		_fail("Expected larger pupil_size to produce more dark pupil pixels (%d vs %d)" % [large_dark, small_dark])
		return

	var cat := engine.get_catalog()
	var hair_cnt: int = (cat.get("hair", []) as Array).size()
	var wardrobe_cnt: int = (
		(cat.get("top", []) as Array).size()
		+ (cat.get("bottom", []) as Array).size()
		+ (cat.get("dress", []) as Array).size()
		+ (cat.get("shoes", []) as Array).size()
		+ (cat.get("hat", []) as Array).size()
		+ (cat.get("glasses", []) as Array).size()
		+ (cat.get("accessory", []) as Array).size()
	)
	if hair_cnt < 20 or wardrobe_cnt < 60:
		stage.queue_free()
		_fail("Expected expanded CC0 catalog (hair>=20, wardrobe>=60), got hair=%d wardrobe=%d" % [hair_cnt, wardrobe_cnt])
		return
	if "Acc-crudesword" not in cat.get("accessory", []) or "Shirt-crudesword" in cat.get("top", []):
		stage.queue_free()
		_fail("Expected Acc-crudesword in accessory catalog and not in top catalog")
		return

	# Smoke-test equipping community hair + dress + glasses
	var comm_hair := ""
	for h_id in cat["hair"]:
		if not str(h_id).begins_with("Hair-Short") and not str(h_id).begins_with("Hair-Bob") and not str(h_id).begins_with("Hair-Afro") and not str(h_id).begins_with("Hair-Braid") and not str(h_id).begins_with("Hair-Long") and not str(h_id).begins_with("Hair-Ponytail"):
			comm_hair = str(h_id)
			break
	var comm_dress := str(cat["dress"][0])
	var comm_glasses := str(cat["glasses"][0])
	var prev_node := engine.get_active_node()
	var comm_res := engine.update_recipe_patch({
		"equipment": {
			"hair": comm_hair,
			"dress": comm_dress,
			"top": "",
			"bottom": "",
			"glasses": comm_glasses,
		},
		"equipment_colors": {"top": "#FFFFFF"},
	})
	if not bool(comm_res.get("ok", false)):
		stage.queue_free()
		_fail("Failed to equip community hair/dress/glasses: " + str(comm_res.get("error", "")))
		return
	for _w2 in range(60):
		if engine.get_active_node() != null and engine.get_active_node() != prev_node:
			break
		await create_timer(0.1).timeout
	var comm_node := engine.get_active_node()
	if comm_node == null or comm_node == prev_node:
		stage.queue_free()
		_fail("Timed out rebuilding character with community hair/dress/glasses")
		return
	var comm_avatar := comm_node.get_node_or_null("Avatar") as MeshInstance3D
	var found_dress_surf := false
	if comm_avatar != null and comm_avatar.mesh != null:
		for si in range(comm_avatar.mesh.get_surface_count()):
			if str(comm_avatar.mesh.surface_get_name(si)) == comm_dress:
				found_dress_surf = true
				var dmat := comm_avatar.mesh.surface_get_material(si) as StandardMaterial3D
				if dmat == null or dmat.albedo_texture == null:
					stage.queue_free()
					_fail("Community dress '%s' missing albedo_texture" % comm_dress)
					return
	if not found_dress_surf:
		stage.queue_free()
		_fail("Community dress surface '%s' not found on Avatar" % comm_dress)
		return

	# Smoke-test equipping top + TWO simultaneous accessories (e.g. sword + another accessory)
	var acc_list: Array = cat.get("accessory", [])
	var second_acc := ""
	for a_id in acc_list:
		if str(a_id) != "Acc-crudesword":
			second_acc = str(a_id)
			break
	var prev_node2 := engine.get_active_node()
	var multi_res := engine.update_recipe_patch({
		"equipment": {
			"dress": "",
			"top": "Shirt-MakeHumanTShirt",
			"accessories": ["Acc-crudesword", second_acc],
		},
	})
	if not bool(multi_res.get("ok", false)):
		stage.queue_free()
		_fail("Failed to equip top + multi-accessories: " + str(multi_res.get("error", "")))
		return
	for _w3 in range(60):
		if engine.get_active_node() != null and engine.get_active_node() != prev_node2:
			break
		await create_timer(0.1).timeout
	var multi_node := engine.get_active_node()
	if multi_node == null or multi_node == prev_node2:
		stage.queue_free()
		_fail("Timed out rebuilding character with top + multi-accessories")
		return
	var multi_avatar := multi_node.get_node_or_null("Avatar") as MeshInstance3D
	var has_shirt := false
	var has_acc1 := false
	var has_acc2 := false
	if multi_avatar != null and multi_avatar.mesh != null:
		for si in range(multi_avatar.mesh.get_surface_count()):
			var sn := str(multi_avatar.mesh.surface_get_name(si))
			if sn == "Shirt-MakeHumanTShirt":
				has_shirt = true
			elif sn == "Acc-crudesword":
				has_acc1 = true
			elif sn == second_acc:
				has_acc2 = true
	if not (has_shirt and has_acc1 and has_acc2):
		stage.queue_free()
		_fail("Multi-equip failed: shirt=%s sword=%s second_acc(%s)=%s" % [has_shirt, has_acc1, second_acc, has_acc2])
		return

	# 3. Test VRM import + all 5 preview animations + expression
	var vrm_res := engine.import_external_model("res://assets/starter_characters/samples/Godette_vrm_v4.vrm")
	if not bool(vrm_res.get("ok", false)):
		stage.queue_free()
		_fail("import_external_model failed for Godette VRM")
		return
	await create_timer(0.4).timeout
	for anim in RigNormalizer.PREVIEW_ANIMATIONS:
		var pres_vrm := engine.preview_character(anim, "surprised")
		if not bool(pres_vrm.get("ok", false)):
			stage.queue_free()
			_fail("Preview failed for VRM animation: " + anim)
			return

	# Cleanup temp saved character
	engine.delete_character("char_phase1_test_tmp")
	stage.queue_free()
	print("PASS: test_character_engine")
	quit(0)

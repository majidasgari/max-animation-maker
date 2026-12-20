extends SceneTree


class TestHumanizerMacroCommand extends StudioCommand:
	var live: Variant
	var cfg: Variant
	var key: String
	var new_val: float
	var prev_val: float

	func _init(p_live: Variant, p_cfg: Variant, p_key: String, p_val: float) -> void:
		command_name = "test_humanizer_macro"
		source = "headless_test"
		live = p_live
		cfg = p_cfg
		key = p_key
		new_val = p_val

	func execute() -> Dictionary:
		prev_val = float(cfg.targets.get("macro", {}).get(key, 0.5))
		live.set_targets({key: new_val})
		return {"ok": true, "error": "", "data": {"key": key, "value": new_val}}

	func undo() -> Dictionary:
		live.set_targets({key: prev_val})
		return {"ok": true, "error": ""}


func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	quit(1)


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var registry_script: GDScript = load("res://addons/humanizer/scripts/services/registry.gd")
	var os_path_script: GDScript = load("res://addons/humanizer/scripts/utils/os_path.gd")
	var human_config_script: GDScript = load("res://addons/humanizer/scripts/resources/human_config.gd")
	var live_humanizer_script: GDScript = load("res://addons/humanizer/scripts/core/live_humanizer.gd")

	if registry_script.equipment.is_empty():
		registry_script._get_rigs()
		registry_script.load_all()
		var any_zips := false
		for folder in ProjectSettings.get_setting("addons/humanizer/asset_import_paths"):
			for file_path in os_path_script.get_files_recursive(folder):
				if file_path.get_extension() == "zip":
					ProjectSettings.load_resource_pack(file_path)
					any_zips = true
		if any_zips:
			registry_script.load_all()

	if registry_script.equipment.is_empty():
		_fail("HumanizerRegistry.equipment is empty")
		return

	var cfg = human_config_script.new_default()
	var live = live_humanizer_script.new()
	await live.load_config_async(cfg)

	var body: CharacterBody3D = live.get_CharacterBody3D(false)
	if body == null:
		_fail("get_CharacterBody3D returned null")
		return
	root.add_child(body)

	var skel := body.get_node_or_null("GeneralSkeleton") as Skeleton3D
	if skel == null or skel.get_bone_count() < 20:
		body.queue_free()
		_fail("GeneralSkeleton missing or has insufficient bones")
		return
	if skel.find_bone("Hips") < 0 or skel.find_bone("Head") < 0:
		body.queue_free()
		_fail("GeneralSkeleton does not match SkeletonProfileHumanoid (missing Hips/Head)")
		return

	var avatar := body.get_node_or_null("Avatar") as MeshInstance3D
	if avatar == null or avatar.mesh == null or avatar.mesh.get_surface_count() == 0:
		body.queue_free()
		_fail("Avatar MeshInstance3D missing mesh surfaces")
		return

	# Apply >= 5 macro parameter changes through CommandBus and verify Undo.
	var bus := CommandBus.new()
	var changes := {
		"gender": 0.9,
		"age": 0.75,
		"height": 0.85,
		"weight": 0.25,
		"muscle": 0.80,
	}
	for k in changes.keys():
		var res := bus.dispatch(TestHumanizerMacroCommand.new(live, cfg, k, float(changes[k])))
		if not bool(res.get("ok", false)):
			body.queue_free()
			_fail("CommandBus failed for macro '%s'" % k)
			return
		var actual := float(cfg.targets.get("macro", {}).get(k, -1.0))
		if not is_equal_approx(actual, float(changes[k])):
			body.queue_free()
			_fail("Macro '%s' did not update to expected value" % k)
			return

	# Undo last change ('muscle') and verify revert.
	var undo_res := bus.undo()
	if not bool(undo_res.get("ok", false)):
		body.queue_free()
		_fail("Undo failed")
		return
	var muscle_after_undo := float(cfg.targets.get("macro", {}).get("muscle", -1.0))
	if is_equal_approx(muscle_after_undo, 0.80):
		body.queue_free()
		_fail("Macro 'muscle' did not revert after undo")
		return

	body.queue_free()
	print("PASS: test_phase0_humanizer")
	quit(0)

extends SceneTree


func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	quit(1)


func _init() -> void:
	var ser := ProjectSerializer.new()

	# 1. Default project & round-trip JSON serialization
	var proj := ser.create_default_project("Phase 0 Test Project")
	var valid_res := ser.validate_project_dict(proj)
	if not bool(valid_res.get("ok", false)):
		_fail("Default project failed validation: " + str(valid_res.get("error", "")))
		return

	var json_str := ser.serialize_project(proj)
	var parsed_res := ser.deserialize_project(json_str)
	if not bool(parsed_res.get("ok", false)):
		_fail("Deserialize failed: " + str(parsed_res.get("error", "")))
		return
	var loaded: Dictionary = parsed_res.get("data", {})
	if str(loaded.get("project_name", "")) != "Phase 0 Test Project":
		_fail("Round-trip project_name mismatch")
		return

	# 2. Invalid project schema rejection
	var bad_proj := proj.duplicate(true)
	bad_proj["fps"] = 999
	if bool(ser.validate_project_dict(bad_proj).get("ok", true)):
		_fail("Expected invalid fps=999 to be rejected")
		return

	# 3. Character recipe validation
	var recipe := {
		"schema_version": "1.0",
		"id": "char_test_01",
		"name": "Test Character",
		"engine": "humanizer",
	}
	if not bool(ser.validate_character_recipe(recipe).get("ok", false)):
		_fail("Valid character recipe failed validation")
		return
	recipe["engine"] = "blender_raw"
	if bool(ser.validate_character_recipe(recipe).get("ok", true)):
		_fail("Invalid character engine should be rejected")
		return

	# 4. Path traversal & sandbox negative security tests
	var allowed := PackedStringArray(["user://test_phase0_tmp"])
	if ser.is_safe_path("user://test_phase0_tmp/../../etc/passwd", allowed):
		_fail("Path traversal with .. was not rejected")
		return
	if ser.is_safe_path("/tmp/outside_project.studio.json", allowed):
		_fail("Out-of-bounds absolute path was not rejected")
		return

	var save_bad := ser.save_project_file("user://test_phase0_tmp/../evil.studio.json", proj, allowed)
	if bool(save_bad.get("ok", true)):
		_fail("save_project_file should reject path traversal")
		return

	# 5. Save and load inside allowed root
	var safe_path := "user://test_phase0_tmp/demo.studio.json"
	var save_ok := ser.save_project_file(safe_path, proj, allowed)
	if not bool(save_ok.get("ok", false)):
		_fail("save_project_file failed for valid path: " + str(save_ok.get("error", "")))
		return
	var load_ok := ser.load_project_file(safe_path, allowed)
	if not bool(load_ok.get("ok", false)):
		_fail("load_project_file failed for valid path: " + str(load_ok.get("error", "")))
		return

	# Cleanup temp file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(safe_path))

	print("PASS: test_project_serializer")
	quit(0)

extends SceneTree

const SAMPLE_VRM_PATH := "res://assets/starter_characters/samples/Godette_vrm_v4.vrm"


class TestSetBlendShapeCommand extends StudioCommand:
	var mesh: MeshInstance3D
	var shape_idx: int
	var new_weight: float
	var prev_weight: float

	func _init(p_mesh: MeshInstance3D, p_idx: int, p_weight: float) -> void:
		command_name = "test_set_blendshape"
		source = "headless_test"
		mesh = p_mesh
		shape_idx = p_idx
		new_weight = p_weight

	func execute() -> Dictionary:
		prev_weight = mesh.get_blend_shape_value(shape_idx)
		mesh.set_blend_shape_value(shape_idx, new_weight)
		return {"ok": true, "error": "", "data": {"weight": new_weight}}

	func undo() -> Dictionary:
		mesh.set_blend_shape_value(shape_idx, prev_weight)
		return {"ok": true, "error": ""}


func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	quit(1)


func _init() -> void:
	var gltf := GLTFDocument.new()
	var vrm_ext: GLTFDocumentExtension = preload("res://addons/vrm/vrm_extension.gd").new()
	gltf.register_gltf_document_extension(vrm_ext, true)

	var state := GLTFState.new()
	var err := gltf.append_from_file(SAMPLE_VRM_PATH, state, 8)
	if err != OK:
		gltf.unregister_gltf_document_extension(vrm_ext)
		_fail("append_from_file failed with code %d" % err)
		return

	var scene := gltf.generate_scene(state)
	gltf.unregister_gltf_document_extension(vrm_ext)
	if scene == null or not (scene is Node3D):
		_fail("generate_scene did not return a Node3D")
		return

	var target_mesh: MeshInstance3D = null
	var target_idx := -1
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.get_blend_shape_count() > 0:
				target_mesh = mi
				target_idx = 0
				break
		for c in cur.get_children():
			stack.append(c)

	if target_mesh == null or target_idx < 0:
		scene.free()
		_fail("No MeshInstance3D with BlendShapes found in VRM sample")
		return

	var bus := CommandBus.new()
	var orig := target_mesh.get_blend_shape_value(target_idx)
	var next_val := 0.85 if not is_equal_approx(orig, 0.85) else 0.25

	var res := bus.dispatch(TestSetBlendShapeCommand.new(target_mesh, target_idx, next_val))
	if not bool(res.get("ok", false)):
		scene.free()
		_fail("CommandBus failed to apply BlendShape")
		return
	if not is_equal_approx(target_mesh.get_blend_shape_value(target_idx), next_val):
		scene.free()
		_fail("BlendShape value did not update")
		return

	var undo_res := bus.undo()
	if not bool(undo_res.get("ok", false)) or not is_equal_approx(target_mesh.get_blend_shape_value(target_idx), orig):
		scene.free()
		_fail("Undo did not restore original BlendShape weight")
		return

	scene.free()
	print("PASS: test_phase0_vrm_runtime")
	quit(0)

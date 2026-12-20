class_name VRMAdapter
extends RefCounted
## Runtime importer and unified BlendShape expression driver for VRM/GLB models.

const EXPRESSION_KEYWORDS := {
	"neutral": [],
	"happy": ["joy", "happy", "smile", "fun"],
	"sad": ["sorrow", "sad"],
	"angry": ["angry"],
	"surprised": ["surprised", "surprise", "shock"],
	"serious": ["angry", "blink"],
}


static func load_model(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "error": "External model path is empty.", "node": null, "blendshapes": []}
	var ext := path.get_extension().to_lower()
	if ext not in ["vrm", "glb", "gltf"]:
		return {"ok": false, "error": "Unsupported external model format: .%s" % ext, "node": null, "blendshapes": []}

	var gltf := GLTFDocument.new()
	var vrm_ext: GLTFDocumentExtension = null
	if ext == "vrm":
		vrm_ext = preload("res://addons/vrm/vrm_extension.gd").new()
		gltf.register_gltf_document_extension(vrm_ext, true)

	var state := GLTFState.new()
	var err := gltf.append_from_file(path, state, 8)
	if err != OK:
		if vrm_ext != null:
			gltf.unregister_gltf_document_extension(vrm_ext)
		return {"ok": false, "error": "Failed to load model (%d): %s" % [err, path], "node": null, "blendshapes": []}

	var generated := gltf.generate_scene(state)
	if vrm_ext != null:
		gltf.unregister_gltf_document_extension(vrm_ext)
	if generated == null or not (generated is Node3D):
		return {"ok": false, "error": "Generated scene is not a Node3D.", "node": null, "blendshapes": []}

	var root := generated as Node3D
	var shapes := collect_blendshapes(root)
	return {
		"ok": true,
		"error": "",
		"node": root,
		"blendshapes": shapes.keys(),
	}


static func collect_blendshapes(root: Node) -> Dictionary:
	var out: Dictionary = {}
	if root == null:
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var count := mi.get_blend_shape_count()
			for i in range(count):
				var sname := str(mi.mesh.get_blend_shape_name(i))
				if not out.has(sname):
					out[sname] = []
				(out[sname] as Array).append(mi)
		for c in cur.get_children():
			stack.append(c)
	return out


static func apply_expression(root: Node, expression_name: String) -> void:
	if root == null:
		return
	var shapes := collect_blendshapes(root)
	# Reset all known expression shapes first.
	for sname in shapes.keys():
		var low := str(sname).to_lower()
		for kws in EXPRESSION_KEYWORDS.values():
			for kw in kws:
				if low.contains(kw):
					_set_shape_weight(shapes[sname], str(sname), 0.0)
					break

	var key := expression_name.to_lower().strip_edges()
	var target_kws: Array = EXPRESSION_KEYWORDS.get(key, [])
	if target_kws.is_empty():
		return

	var target_weight := 0.55 if key == "serious" else 0.85
	for kw in target_kws:
		var matched := false
		for sname in shapes.keys():
			if str(sname).to_lower().contains(str(kw)):
				_set_shape_weight(shapes[sname], str(sname), target_weight)
				matched = true
				break
		if matched and key != "serious":
			break


static func _set_shape_weight(meshes: Array, shape_name: String, weight: float) -> void:
	for m in meshes:
		if m is MeshInstance3D and is_instance_valid(m):
			var mi := m as MeshInstance3D
			var idx := mi.find_blend_shape_by_name(shape_name)
			if idx >= 0:
				mi.set_blend_shape_value(idx, weight)

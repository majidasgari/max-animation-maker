extends SceneTree
## Generates/regenerates the Phase 4 procedural CC0 starter-kit catalog.
## Geometry lives in src/layout/kit_models.gd; this tool measures each built
## model's real mesh AABB and writes assets/catalog/starter_catalog.json.

const OUT_JSON := "res://assets/catalog/starter_catalog.json"
const OUT_CREDITS := "res://assets/catalog/CREDITS.md"
const SCHEMA_VERSION := "1.0"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://assets/catalog")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var items: Array = []
	for asset_id in KitModels.get_asset_ids():
		var definition := KitModels.get_definition(str(asset_id))
		var node := KitModels.build_prop(str(asset_id))
		var aabb := _compute_aabb(node)
		var bbox := [aabb.size.x, aabb.size.y, aabb.size.z]
		items.append({
			"id": str(asset_id),
			"name": str(definition.get("name", str(asset_id))),
			"category": str(definition.get("category", "prop")),
			"style": KitModels.STYLE,
			"tags": (definition.get("tags", []) as Array).duplicate(),
			"bounding_box": [snappedf(float(bbox[0]), 0.001), snappedf(float(bbox[1]), 0.001), snappedf(float(bbox[2]), 0.001)],
			"license": KitModels.LICENSE,
			"source": KitModels.SOURCE,
			"path": "procedural://kit_models/%s" % str(asset_id),
			"anchors": (definition.get("anchors", []) as Array).duplicate(true),
		})
		node.free()
	var catalog := {
		"schema_version": SCHEMA_VERSION,
		"style": KitModels.STYLE,
		"license": KitModels.LICENSE,
		"source": KitModels.SOURCE,
		"generated_by": "tools/generate_starter_kit.gd",
		"items": items,
	}
	var file := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s" % OUT_JSON)
		quit(1)
		return
	file.store_string(JSON.stringify(catalog, "\t"))
	file.close()
	_write_credits(items)
	print("Generated %d starter kit items under assets/catalog/." % items.size())
	quit(0)


func _write_credits(items: Array) -> void:
	var lines: Array[String] = [
		"# Starter Kit Credits",
		"",
		"Every model in `starter_catalog.json` is generated at runtime from the in-house primitive mesh builder in `src/layout/kit_models.gd`. No external mesh, texture, or model file is bundled.",
		"",
		"- **License:** `CC0-1.0` for all items",
		"- **Source:** `procedural, max-animation-maker`",
		"- **Style:** `stylized`",
		"- **Regenerate metadata:** `godot4 --headless --path . --script res://tools/generate_starter_kit.gd`",
		"",
		"| Asset id | Name | Category | Bounding box (m) |",
		"| --- | --- | --- | --- |",
	]
	for item in items:
		var bbox: Array = item.get("bounding_box", [0.0, 0.0, 0.0])
		lines.append("| `%s` | %s | %s | %.3f × %.3f × %.3f |" % [
			str(item.get("id", "")), str(item.get("name", "")), str(item.get("category", "")),
			float(bbox[0]), float(bbox[1]), float(bbox[2]),
		])
	lines.append("")
	lines.append("Poly Haven models downloaded through the optional Phase 4 client remain CC0-1.0 and are credited to their original Poly Haven authors in the local asset catalog (`source: https://polyhaven.com/a/<id>`).")
	var file := FileAccess.open(OUT_CREDITS, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(lines))
		file.close()


func _compute_aabb(root: Node3D) -> AABB:
	var accum: Array = [false, AABB()]
	_accumulate(root, Transform3D.IDENTITY, accum)
	return accum[1] as AABB if bool(accum[0]) else AABB()


func _accumulate(node: Node, parent_transform: Transform3D, accum: Array) -> void:
	var node_transform := parent_transform
	if node is Node3D:
		node_transform = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var world_aabb := node_transform * mesh_instance.mesh.get_aabb()
			if bool(accum[0]):
				accum[1] = (accum[1] as AABB).merge(world_aabb)
			else:
				accum[0] = true
				accum[1] = world_aabb
	for child in node.get_children():
		_accumulate(child, node_transform, accum)

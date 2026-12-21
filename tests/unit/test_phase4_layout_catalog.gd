extends SceneTree
## Phase 4 acceptance tests: Layout DSL, spatial solver, generated rooms,
## SQLite asset catalog, Poly Haven fixtures/client safety, MCP tools and
## user anchor overlays with full Undo/Redo.

const KIT_IDS := [
	"table_wood", "desk_wood", "chair_simple", "chair_office", "stool", "sofa",
	"bookshelf", "shelf_unit", "cabinet", "lamp_floor", "lamp_table", "rug_rect",
	"plant_pot", "crate",
]
const USER_LOCATIONS_ROOT := "user://locations/"
const USER_ANCHORS_ROOT := "user://locations/anchors/"
const CATALOG_DB := "user://catalog/library.sqlite"

var _core: StudioCore
var _engine: CharacterEngine
var _director: StageDirector
var _stage: Node3D
var _location_id: String = ""
var _run_token: String = ""

var _db_existed: bool = false
var _db_backup: PackedByteArray = PackedByteArray()
var _catalog_root_existed: bool = false
var _locations_root_existed: bool = false
var _anchors_root_existed: bool = false
var _created_locations: Array = []
var _temp_databases: Array = []
var _cleaned: bool = false


func _fail(message: String) -> void:
	_cleanup_user_state()
	push_error("FAIL: " + message)
	quit(1)


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	_capture_user_state()
	_run_token = "%d" % OS.get_process_id()
	if not _test_layout_dsl():
		return
	if not _test_asset_catalog():
		return
	if not _test_solver():
		return
	if not _test_polyhaven():
		return
	_setup_director()
	if not _test_build_room_and_command_bus():
		return
	if not await _test_room_builder_and_navigation():
		return
	if not await _test_stage_props_and_anchors():
		return
	if not await _test_process_argument_safety():
		return
	if not _test_mcp_phase4():
		return
	_cleanup_user_state()
	print("PASS: test_phase4_layout_catalog")
	quit(0)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame
		await physics_frame


func _capture_user_state() -> void:
	_db_existed = FileAccess.file_exists(CATALOG_DB)
	if _db_existed:
		_db_backup = FileAccess.get_file_as_bytes(CATALOG_DB)
	_catalog_root_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://catalog"))
	_locations_root_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(USER_LOCATIONS_ROOT))
	_anchors_root_existed = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(USER_ANCHORS_ROOT))


func _cleanup_user_state() -> void:
	if _cleaned:
		return
	_cleaned = true
	for entry in _created_locations:
		if not (entry is Dictionary):
			continue
		var location_id := str((entry as Dictionary).get("id", ""))
		var slug := str((entry as Dictionary).get("slug", ""))
		if not location_id.is_empty():
			var overlay_path := USER_ANCHORS_ROOT + location_id + ".json"
			if FileAccess.file_exists(overlay_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(overlay_path))
		if not slug.is_empty():
			var file_path := USER_LOCATIONS_ROOT + slug + "/" + slug + ".location.json"
			if FileAccess.file_exists(file_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))
			var directory := USER_LOCATIONS_ROOT + slug
			if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
				var dir := DirAccess.open(directory)
				if dir != null and dir.get_files().is_empty():
					DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	for temp_db in _temp_databases:
		var path := str(temp_db)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if _db_existed:
		var file := FileAccess.open(CATALOG_DB, FileAccess.WRITE)
		if file != null:
			file.store_buffer(_db_backup)
			file.close()
	elif FileAccess.file_exists(CATALOG_DB):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CATALOG_DB))
	if not _anchors_root_existed and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(USER_ANCHORS_ROOT)):
		var anchors_dir := DirAccess.open(USER_ANCHORS_ROOT)
		if anchors_dir != null and anchors_dir.get_files().is_empty():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(USER_ANCHORS_ROOT))
	if not _locations_root_existed and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(USER_LOCATIONS_ROOT)):
		var locations_dir := DirAccess.open(USER_LOCATIONS_ROOT)
		if locations_dir != null and locations_dir.get_files().is_empty() and locations_dir.get_directories().is_empty():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(USER_LOCATIONS_ROOT))
	if not _catalog_root_existed and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://catalog")):
		var catalog_dir := DirAccess.open("user://catalog")
		if catalog_dir != null and catalog_dir.get_files().is_empty() and catalog_dir.get_directories().is_empty():
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://catalog"))
	if _stage != null and is_instance_valid(_stage):
		_stage.queue_free()


func _track_location(location_id: String, slug: String) -> void:
	_created_locations.append({"id": location_id, "slug": slug})


func _detective_layout() -> Dictionary:
	return {
		"room_size": [7.0, 3.0, 5.5],
		"style": "stylized",
		"wall_color": "#D9D2C6",
		"floor_color": "#6B4A32",
		"ceiling_color": "#EDE8DF",
		"doors": [{"wall": "north", "offset": 0.5, "width": 1.0}],
		"windows": [{"wall": "east", "offset": 0.5, "width": 1.2}],
		"props": [
			{"asset": "table_wood", "id": "table_01", "against_wall": "south", "facing": "north", "offset": 0.5},
			{"asset": "chair_simple", "id": "chair_a", "near": "table_01", "facing": "table_01", "offset": 0.2},
			{"asset": "chair_simple", "id": "chair_b", "near": "table_01", "facing": "table_01", "offset": 0.8},
			{"asset": "bookshelf", "id": "shelf_01", "against_wall": "west", "facing": "east", "offset": 0.25},
		],
	}


func _build_args(display_name: String) -> Dictionary:
	var layout := _detective_layout()
	return {
		"name": display_name,
		"room_size": layout.get("room_size"),
		"style": layout.get("style"),
		"wall_color": layout.get("wall_color"),
		"floor_color": layout.get("floor_color"),
		"ceiling_color": layout.get("ceiling_color"),
		"doors": layout.get("doors"),
		"windows": layout.get("windows"),
		"props": layout.get("props"),
	}


func _anchor_by_id(location: Dictionary, anchor_id: String) -> Dictionary:
	for anchor in location.get("anchors", []):
		if anchor is Dictionary and str(anchor.get("id", "")) == anchor_id:
			return anchor
	return {}


func _anchors_of_kind(location: Dictionary, kind: String) -> Array:
	var out: Array = []
	for anchor in location.get("anchors", []):
		if anchor is Dictionary and str(anchor.get("kind", "")) == kind:
			out.append(anchor)
	return out


func _vec3(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func _valid_anchor_catalog_actions(anchor: Dictionary) -> bool:
	var actions: Array = anchor.get("supported_actions", [])
	if actions.is_empty():
		return false
	for action in actions:
		if str(action) not in HumanoidActions.ACTION_NAMES:
			return false
	return true


func _test_layout_dsl() -> bool:
	var layout := _detective_layout()
	var valid := LayoutDSL.validate_layout(layout)
	if not _require(bool(valid.get("ok", false)), "Detective office Layout DSL must validate: " + str(valid.get("error", ""))):
		return false
	if not _require(LayoutDSL.validate_layout(LayoutDSL.normalize_layout(layout)).get("ok", false), "Normalized Layout DSL must validate"):
		return false
	var too_small := layout.duplicate(true)
	too_small["room_size"] = [2.0, 3.0, 5.0]
	var small_res := LayoutDSL.validate_layout(too_small)
	if not _require(not bool(small_res.get("ok", true)) and not (small_res.get("valid_values", []) as Array).is_empty(), "Room smaller than 2.5m must fail with valid_values"):
		return false
	var bad_wall := layout.duplicate(true)
	bad_wall["doors"] = [{"wall": "up", "offset": 0.5, "width": 1.0}]
	var wall_res := LayoutDSL.validate_layout(bad_wall)
	if not _require(not bool(wall_res.get("ok", true)) and "north" in (wall_res.get("valid_values", []) as Array), "Invalid wall enum must list valid wall values"):
		return false
	var bad_offset := layout.duplicate(true)
	bad_offset["doors"] = [{"wall": "north", "offset": 1.4, "width": 1.0}]
	if not _require(not bool(LayoutDSL.validate_layout(bad_offset).get("ok", true)), "Door offset outside 0..1 must be rejected"):
		return false
	var bad_width := layout.duplicate(true)
	bad_width["windows"] = [{"wall": "east", "offset": 0.5, "width": 0.0}]
	if not _require(not bool(LayoutDSL.validate_layout(bad_width).get("ok", true)), "Zero window width must be rejected"):
		return false
	var missing_asset := layout.duplicate(true)
	missing_asset["props"] = [{"id": "table_01", "against_wall": "south"}]
	if not _require(not bool(LayoutDSL.validate_layout(missing_asset).get("ok", true)), "Prop without asset must be rejected"):
		return false
	var duplicate_id := layout.duplicate(true)
	duplicate_id["props"] = [
		{"asset": "table_wood", "id": "same"},
		{"asset": "chair_simple", "id": "same"},
	]
	if not _require(not bool(LayoutDSL.validate_layout(duplicate_id).get("ok", true)), "Duplicate prop ids must be rejected"):
		return false
	var unsafe_id := layout.duplicate(true)
	unsafe_id["props"] = [{"asset": "table_wood", "id": "Bad-ID"}]
	if not _require(not bool(LayoutDSL.validate_layout(unsafe_id).get("ok", true)), "Unsafe prop ids must be rejected"):
		return false
	var not_array := layout.duplicate(true)
	not_array["props"] = "table"
	if not _require(not bool(LayoutDSL.validate_layout(not_array).get("ok", true)), "Props must be an array"):
		return false
	var normalized := LayoutDSL.normalize_layout({"room_size": [6.0, 3.0, 5.0], "props": [{"asset": "table_wood"}]})
	if not _require(str((normalized.get("props", [])[0] as Dictionary).get("id", "")) == "table_wood", "normalize_layout must assign a safe prop id"):
		return false
	print("  Layout DSL validation/normalization OK")
	return true


func _test_asset_catalog() -> bool:
	var catalog := AssetCatalog.new()
	var initialized := catalog.ensure_initialized()
	if not _require(bool(initialized.get("ok", false)), "AssetCatalog.ensure_initialized failed: " + str(initialized.get("error", "")) + " " + catalog.last_error):
		return false
	var second := catalog.ensure_initialized()
	if not _require(bool(second.get("ok", false)), "AssetCatalog.ensure_initialized must be idempotent"):
		return false
	var direct_cli_db := "user://catalog/phase4_cli_%s.sqlite" % _run_token
	_temp_databases.append(direct_cli_db)
	var cli_abs := ProjectSettings.globalize_path("res://tools/catalog/catalog_cli.py")
	var seed_abs := ProjectSettings.globalize_path("res://assets/catalog/starter_catalog.json")
	var cli_python := OS.get_environment("STUDIO_PYTHON").strip_edges()
	if cli_python.is_empty():
		cli_python = "python3"
	var first_cli := _run_cli_json([cli_abs, "init", "--db", ProjectSettings.globalize_path(direct_cli_db), "--seed", seed_abs], cli_python)
	if not _require(bool(first_cli.get("ok", false)) and bool(first_cli.get("changed", false)), "catalog_cli.py init must seed a fresh DB"):
		return false
	var second_cli := _run_cli_json([cli_abs, "init", "--db", ProjectSettings.globalize_path(direct_cli_db), "--seed", seed_abs], cli_python)
	if not _require(bool(second_cli.get("ok", false)) and not bool(second_cli.get("changed", true)) and int(second_cli.get("asset_count", 0)) >= 14, "catalog_cli.py init must be idempotent"):
		return false

	var found := catalog.search("chair", {"style": "stylized", "max_size": 0.6, "category": "seating"})
	if not _require(bool(found.get("ok", false)), "AssetCatalog.search failed: " + str(found.get("error", ""))):
		return false
	var found_ids: Array = []
	for item_variant in found.get("items", []):
		var item: Dictionary = item_variant
		var bbox: Array = item.get("bounding_box", [0.0, 0.0, 0.0])
		found_ids.append(str(item.get("id", "")))
		if not _require(str(item.get("style", "")) == "stylized" and str(item.get("category", "")) == "seating" and maxf(float(bbox[0]), float(bbox[2])) <= 0.6001, "AssetCatalog search filters must be hard filters"):
			return false
	if not _require("chair_simple" in found_ids, "chair_simple must match query=chair, style=stylized, category=seating, max_size=0.6"):
		return false
	var tables := catalog.search("table", {"style": "stylized", "category": "tables"})
	if not _require(bool(tables.get("ok", false)) and _contains_item_id(tables, "table_wood") and _contains_item_id(tables, "desk_wood"), "AssetCatalog category/query search must find both tables"):
		return false
	var wooden_chairs := catalog.search("wooden chair", {"style": "stylized", "category": "seating"})
	if not _require(bool(wooden_chairs.get("ok", false)) and _contains_item_id(wooden_chairs, "chair_simple"), "AssetCatalog search should tolerate simple word-form variants like wooden/wood"):
		return false
	var realistic := catalog.search("", {"style": "realistic"})
	if not _require(bool(realistic.get("ok", false)), "AssetCatalog style-only search must work"):
		return false
	for item_variant in realistic.get("items", []):
		if not _require(str((item_variant as Dictionary).get("style", "")) == "realistic", "Realistic style filter returned a non-realistic item"):
			return false
	var empty := catalog.search("definitely_no_such_asset_token_xyz")
	if not _require(bool(empty.get("ok", false)) and (empty.get("items", []) as Array).is_empty(), "Unmatched query must return zero items"):
		return false

	var metadata := catalog.get_all_metadata()
	if not _require(metadata.size() >= 14, "AssetCatalog.get_all_metadata must return the whole starter kit"):
		return false
	for asset_id in KIT_IDS:
		if not _require(metadata.has(asset_id), "Starter kit metadata missing: " + str(asset_id)):
			return false
	var table_meta: Dictionary = metadata.get("table_wood", {})
	var table_bbox: Array = table_meta.get("bounding_box", [])
	if not _require(table_bbox.size() == 3 and absf(float(table_bbox[0]) - 1.4) < 0.01 and absf(float(table_bbox[2]) - 0.8) < 0.01, "Starter kit bounding_box must be the real AABB"):
		return false
	if not _require(str(table_meta.get("license", "")) == "CC0-1.0" and not str(table_meta.get("source", "")).is_empty(), "Starter kit metadata must include license/source"):
		return false
	var typed_get: Variant = catalog.get("chair_simple")
	if not _require(typed_get is Dictionary and bool((typed_get as Dictionary).get("ok", false)) and str(((typed_get as Dictionary).get("item", {}) as Dictionary).get("name", "")) == "Simple Chair", "AssetCatalog.get must work from a statically typed variable"):
		return false
	var missing_get: Variant = catalog.get("phase4_missing_" + _run_token)
	if not _require(missing_get is Dictionary and not bool((missing_get as Dictionary).get("ok", true)), "AssetCatalog.get must report missing assets"):
		return false
	var injection_marker := "/tmp/phase4_catalog_injection_%s" % _run_token
	if FileAccess.file_exists(injection_marker):
		DirAccess.remove_absolute(injection_marker)
	var injection_query := "\"; touch %s; echo \"" % injection_marker
	var injection_search := catalog.search(injection_query)
	if not _require(bool(injection_search.get("ok", false)) and not FileAccess.file_exists(injection_marker), "AssetCatalog search must pass untrusted query via request file, never shell arguments"):
		return false
	var injection_get: Variant = catalog.get("x\"; touch %s; echo \"" % injection_marker)
	if not _require(injection_get is Dictionary and not bool((injection_get as Dictionary).get("ok", true)) and not FileAccess.file_exists(injection_marker), "AssetCatalog.get must reject unsafe ids without executing shell"):
		return false
	if FileAccess.file_exists(injection_marker):
		DirAccess.remove_absolute(injection_marker)

	var test_asset_id := "phase4_test_asset_" + _run_token
	var test_item := {
		"id": test_asset_id,
		"name": "Phase4 Test Asset",
		"category": "test_only",
		"style": "stylized",
		"tags": ["phase4", "test", "lamp"],
		"bounding_box": [0.3, 0.5, 0.3],
		"path": "procedural://test/phase4",
		"license": "CC0-1.0",
		"source": "procedural, max-animation-maker",
		"anchors": [{"kind": "look_target", "look_height": 0.4}],
	}
	var upserted := catalog.upsert(test_item)
	if not _require(bool(upserted.get("ok", false)), "AssetCatalog.upsert failed: " + str(upserted.get("error", ""))):
		return false
	var test_search := catalog.search("phase4 test", {"category": "test_only", "style": "stylized", "max_size": 0.5})
	if not _require(_contains_item_id(test_search, test_asset_id), "Upserted asset must be searchable with category/style/max_size filters"):
		return false
	print("  AssetCatalog SQLite init/search/filter/get_all_metadata + Python CLI idempotence OK")
	return true


func _contains_item_id(result: Dictionary, asset_id: String) -> bool:
	if not (result.get("items", []) is Array):
		return false
	for item_variant in result.get("items", []):
		if item_variant is Dictionary and str((item_variant as Dictionary).get("id", "")) == asset_id:
			return true
	return false


func _run_cli_json(args: Array, python: String) -> Dictionary:
	var output: Array = []
	var code := OS.execute(python, PackedStringArray(args), output, true)
	var text := ""
	for line in output:
		text += str(line)
	for line in text.strip_edges().split("\n", false):
		var parsed: Variant = JSON.parse_string(str(line).strip_edges())
		if parsed is Dictionary:
			return parsed
	return {"ok": false, "error": "CLI did not return JSON (exit %d): %s" % [code, text.strip_edges()]}


func _test_solver() -> bool:
	var layout := _detective_layout()
	var catalog := AssetCatalog.new()
	var metadata := catalog.get_all_metadata()
	var solved := ConstraintSolver.solve(layout, metadata)
	if not _require(bool(solved.get("ok", false)), "ConstraintSolver.solve failed: " + str(solved.get("error", ""))):
		return false
	var bounds: Array = solved.get("bounds", [])
	if not _require(bounds == [7.0, 3.0, 5.5], "Solver bounds must be [w,h,d]"):
		return false
	var placements: Array = solved.get("placements", [])
	if not _require(placements.size() == 4, "Detective office must produce four placements"):
		return false
	var ids: Array = []
	for placement_variant in placements:
		var placement: Dictionary = placement_variant
		ids.append(str(placement.get("id", "")))
		var aabb: Dictionary = placement.get("aabb", {})
		var minimum: Array = aabb.get("min", [0.0, 0.0, 0.0])
		var maximum: Array = aabb.get("max", [0.0, 0.0, 0.0])
		if not _require(float(minimum[0]) >= -3.5 + 0.049 and float(maximum[0]) <= 3.5 - 0.049 and float(minimum[2]) >= -2.75 + 0.049 and float(maximum[2]) <= 2.75 - 0.049, "Prop AABB must stay inside the room with 0.05m wall clearance: " + str(placement.get("id", ""))):
			return false
	if not _require("table_01" in ids and "chair_a" in ids and "chair_b" in ids and "shelf_01" in ids, "Solver placements are missing expected detective-office props"):
		return false
	for i in range(placements.size()):
		for j in range(i + 1, placements.size()):
			if not _require(not _aabb_overlap(placements[i].get("aabb", {}), placements[j].get("aabb", {})), "Two placement AABBs overlap: %s / %s" % [str((placements[i] as Dictionary).get("id", "")), str((placements[j] as Dictionary).get("id", ""))]):
				return false
	var corridors: Array = solved.get("corridors", [])
	if not _require(corridors.size() == 1 and absf(float((corridors[0] as Dictionary).get("width", 0.0)) - 0.9) < 0.001, "Solver must reserve a 0.9m doorway corridor"):
		return false
	for corridor_variant in corridors:
		var corridor: Dictionary = corridor_variant
		var start: Array = corridor.get("start", [0.0, 0.0])
		var end: Array = corridor.get("end", [0.0, 0.0])
		for placement_variant in placements:
			if not _require(not _aabb_intersects_corridor(placement_variant.get("aabb", {}), Vector2(float(start[0]), float(start[1])), Vector2(float(end[0]), float(end[1])), float(corridor.get("width", 0.9)) * 0.5), "A prop occupies the doorway corridor"):
				return false

	var anchors: Array = solved.get("anchors", [])
	var kinds: Dictionary = {}
	var anchor_ids: Dictionary = {}
	for anchor_variant in anchors:
		var anchor: Dictionary = anchor_variant
		var anchor_id := str(anchor.get("id", ""))
		var kind := str(anchor.get("kind", ""))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if not _require(not anchor_ids.has(anchor_id), "Duplicate solver anchor id: " + anchor_id):
			return false
		anchor_ids[anchor_id] = true
		var forward: Array = anchor.get("forward", [0.0, 0.0, 0.0])
		var horizontal := Vector2(float(forward[0]), float(forward[2])).length()
		if not _require(absf(float(forward[1])) < 0.001 and absf(horizontal - 1.0) < 0.025, "Anchor forward must be a unit horizontal vector: " + anchor_id):
			return false
		if not _require(_valid_anchor_catalog_actions(anchor), "Anchor contains unsupported actions: " + anchor_id):
			return false
	if not _require(int(kinds.get("doorway", 0)) == 1, "Detective office must have exactly one doorway anchor"):
		return false
	if not _require(int(kinds.get("sit", 0)) == 2, "Detective office must have two sit anchors"):
		return false
	if not _require(int(kinds.get("lean_surface", 0)) >= 1 and int(kinds.get("stand", 0)) >= 2 and int(kinds.get("look_target", 0)) >= 1, "Solver anchor minimums not met"):
		return false
	var warning_count := 0
	for warning in solved.get("warnings", []):
		if not str(warning).is_empty():
			warning_count += 1
	if not _require(warning_count == 0, "Detective office scenario should solve without collision warnings"):
		return false
	var placement_check := LayoutDSL.validate_layout_placement(layout, solved)
	if not _require(bool(placement_check.get("ok", false)), "LayoutDSL.validate_layout_placement must accept the solver output: " + str(placement_check.get("error", ""))):
		return false
	var broken_solver := solved.duplicate(true)
	var broken_placements: Array = broken_solver.get("placements", [])
	(broken_placements[1] as Dictionary)["aabb"] = ((broken_placements[0] as Dictionary).get("aabb", {}) as Dictionary).duplicate(true)
	var broken_check := LayoutDSL.validate_layout_placement(layout, broken_solver)
	if not _require(not bool(broken_check.get("ok", true)), "validate_layout_placement must reject overlapping final AABBs"):
		return false

	var bad_style := layout.duplicate(true)
	bad_style["style"] = "realistic"
	var style_result := ConstraintSolver.solve(bad_style, metadata)
	if not _require(not bool(style_result.get("ok", true)), "Solver must respect the requested style"):
		return false
	var unknown_asset := layout.duplicate(true)
	unknown_asset["props"] = [{"asset": "missing_asset_xyz", "id": "table_01"}]
	var unknown_result := ConstraintSolver.solve(unknown_asset, metadata)
	if not _require(not bool(unknown_result.get("ok", true)) and "chair_simple" in (unknown_result.get("valid_values", []) as Array), "Unknown asset must return catalog asset ids in valid_values"):
		return false
	var collision_layout := layout.duplicate(true)
	collision_layout["props"] = [
		{"asset": "table_wood", "id": "table_a", "position": [0.0, 0.0]},
		{"asset": "table_wood", "id": "table_b", "position": [0.0, 0.0]},
	]
	var collision_result := ConstraintSolver.solve(collision_layout, metadata)
	if not _require(bool(collision_result.get("ok", false)) and (collision_result.get("placements", []) as Array).size() == 2, "Overlapping desired positions must be relocated or dropped, never overlap"):
		return false
	var collision_placements: Array = collision_result.get("placements", [])
	if not _require(not _aabb_overlap(collision_placements[0].get("aabb", {}), collision_placements[1].get("aabb", {})), "Relocated props still overlap"):
		return false
	if not _require(not (collision_result.get("warnings", []) as Array).is_empty(), "Relocation/drop must be reported in warnings"):
		return false
	print("  ConstraintSolver detective office: 4 placements, no overlap, 1 corridor, anchors=%d, warnings=0" % anchors.size())
	return true


func _aabb_overlap(a: Dictionary, b: Dictionary) -> bool:
	var a_min: Array = a.get("min", [0.0, 0.0, 0.0])
	var a_max: Array = a.get("max", [0.0, 0.0, 0.0])
	var b_min: Array = b.get("min", [0.0, 0.0, 0.0])
	var b_max: Array = b.get("max", [0.0, 0.0, 0.0])
	return float(a_min[0]) < float(b_max[0]) - 0.0001 and float(a_max[0]) > float(b_min[0]) + 0.0001 and float(a_min[2]) < float(b_max[2]) - 0.0001 and float(a_max[2]) > float(b_min[2]) + 0.0001


func _aabb_intersects_corridor(aabb: Dictionary, start: Vector2, end: Vector2, corridor_half_width: float) -> bool:
	var minimum: Array = aabb.get("min", [0.0, 0.0, 0.0])
	var maximum: Array = aabb.get("max", [0.0, 0.0, 0.0])
	var center := Vector2((float(minimum[0]) + float(maximum[0])) * 0.5, (float(minimum[2]) + float(maximum[2])) * 0.5)
	var half := Vector2((float(maximum[0]) - float(minimum[0])) * 0.5, (float(maximum[2]) - float(minimum[2])) * 0.5)
	var delta := end - start
	var length := delta.length()
	if length < 0.0001:
		return false
	var direction := delta / length
	var perpendicular := Vector2(-direction.y, direction.x)
	var corridor_center := (start + end) * 0.5
	var offset := corridor_center - center
	var axes := [Vector2(1.0, 0.0), Vector2(0.0, 1.0), direction, perpendicular]
	for axis_variant in axes:
		var axis: Vector2 = axis_variant
		var distance := absf(offset.dot(axis))
		var radius_a := absf(axis.x) * half.x + absf(axis.y) * half.y
		var radius_b := absf(axis.dot(direction)) * length * 0.5 + absf(axis.dot(perpendicular)) * corridor_half_width
		if distance > radius_a + radius_b - 0.0001:
			return false
	return true


func _test_polyhaven() -> bool:
	var assets_file := FileAccess.open("res://tests/fixtures/polyhaven_assets_models.json", FileAccess.READ)
	if not _require(assets_file != null, "Missing Poly Haven assets fixture"):
		return false
	var assets_raw: Variant = JSON.parse_string(assets_file.get_as_text())
	assets_file.close()
	if not _require(assets_raw is Dictionary, "Poly Haven assets fixture must be a JSON object"):
		return false
	var items := PolyHavenClient.parse_assets_response(assets_raw, "wooden table", "models")
	if not _require(items.size() == 1, "Parsed Poly Haven search fixture must match wooden table"):
		return false
	var item: Dictionary = items[0]
	if not _require(str(item.get("id", "")) == "wooden_table_02" and str(item.get("source_url", "")) == "https://polyhaven.com/a/wooden_table_02" and str(item.get("license", "")) == "CC0-1.0", "Parsed Poly Haven item fields mismatch"):
		return false
	if not _require(item.get("dimensions_mm", null) is Array and (item.get("dimensions_mm", []) as Array).size() == 3, "Parsed Poly Haven item must keep dimensions_mm"):
		return false
	var dimensions: Array = item.get("dimensions_mm", [])
	var mapped := PolyHavenClient.dimensions_mm_to_godot_bounding_box(dimensions)
	if not _require(absf(float(mapped[0]) - float(dimensions[0]) / 1000.0) < 0.0001 and absf(float(mapped[1]) - float(dimensions[2]) / 1000.0) < 0.0001 and absf(float(mapped[2]) - float(dimensions[1]) / 1000.0) < 0.0001, "Poly Haven Blender [x,y,z] dimensions must map to Godot [x,z,y]"):
		return false

	var files_file := FileAccess.open("res://tests/fixtures/polyhaven_files_wooden_table_02.json", FileAccess.READ)
	if not _require(files_file != null, "Missing Poly Haven files fixture"):
		return false
	var files_raw: Variant = JSON.parse_string(files_file.get_as_text())
	files_file.close()
	if not _require(files_raw is Dictionary, "Poly Haven files fixture must be a JSON object"):
		return false
	var model_files := PolyHavenClient.parse_files_response(files_raw, "models")
	if not _require(bool(model_files.get("ok", false)) and str(model_files.get("format", "")) == "gltf" and str(model_files.get("resolution", "")) == "2k", "Poly Haven glTF 2k URL selection failed"):
		return false
	if not _require(str(model_files.get("file_url", "")).ends_with("wooden_table_02_2k.gltf") and (model_files.get("include", []) as Array).size() == 4, "Poly Haven glTF primary/include URLs mismatch"):
		return false
	var glb_priority := PolyHavenClient.parse_files_response({
		"glb": {"2k": {"url": "https://dl.polyhaven.org/test/model.glb", "size": 10}},
		"gltf": {"2k": {"url": "https://dl.polyhaven.org/test/model.gltf", "size": 5}},
	}, "models")
	if not _require(bool(glb_priority.get("ok", false)) and str(glb_priority.get("format", "")) == "glb" and str(glb_priority.get("file_url", "")).ends_with(".glb"), "glb must be preferred over gltf"):
		return false

	var texture_file := FileAccess.open("res://tests/fixtures/polyhaven_files_aerial_asphalt_01.json", FileAccess.READ)
	if not _require(texture_file != null, "Missing Poly Haven texture fixture"):
		return false
	var texture_raw: Variant = JSON.parse_string(texture_file.get_as_text())
	texture_file.close()
	var texture_files := PolyHavenClient.parse_files_response(texture_raw, "textures")
	if not _require(bool(texture_files.get("ok", false)) and str(texture_files.get("file_url", "")).contains("aerial_asphalt_01_diff_2k.jpg"), "Poly Haven texture URL extraction failed"):
		return false
	var hdri_file := FileAccess.open("res://tests/fixtures/polyhaven_files_kloofendal_48d_partly_cloudy_puresky.json", FileAccess.READ)
	if not _require(hdri_file != null, "Missing Poly Haven HDRI fixture"):
		return false
	var hdri_raw: Variant = JSON.parse_string(hdri_file.get_as_text())
	hdri_file.close()
	var hdri_files := PolyHavenClient.parse_files_response(hdri_raw, "hdris")
	if not _require(bool(hdri_files.get("ok", false)) and str(hdri_files.get("file_url", "")).ends_with(".hdr"), "Poly Haven HDRI URL extraction failed"):
		return false

	var client := PolyHavenClient.new()
	client.cache_root = "user://catalog/phase4_ph_cache_%s/" % _run_token
	client.base_url = "http://127.0.0.1:1"
	client.timeout_ms = 600
	var started := Time.get_ticks_msec()
	var offline := client.get_files("wooden_table_02", "models")
	var elapsed := Time.get_ticks_msec() - started
	if not _require(not bool(offline.get("ok", true)) and not str(offline.get("error", "")).is_empty() and elapsed < 5000, "Offline/bad Poly Haven URL must fail fast with a clear error"):
		return false
	var bad_download := client.download_asset("wooden_table_02", "https://evil.example/model.glb", "user://catalog/phase4_ph_cache_%s/x/" % _run_token)
	if not _require(not bool(bad_download.get("ok", true)), "Poly Haven download must reject non-polyhaven URLs"):
		return false
	var bad_dest := client.download_asset("wooden_table_02", "https://dl.polyhaven.org/file.glb", "user://outside/")
	if not _require(not bool(bad_dest.get("ok", true)), "Poly Haven download must reject destinations outside user://catalog/polyhaven/"):
		return false
	var bad_type := client.search_assets("chair", "audio")
	if not _require(not bool(bad_type.get("ok", true)) and (bad_type.get("valid_values", []) as Array).has("models"), "Invalid Poly Haven asset type must list valid values"):
		return false
	print("  PolyHavenClient fixtures (glb/gltf, textures, HDRI) + offline/path safety OK")
	return true


func _setup_director() -> void:
	_core = StudioCore.new()
	_engine = CharacterEngine.new(_core)
	_director = StageDirector.new(_core, _engine)
	_stage = Node3D.new()
	root.add_child(_stage)
	_director.attach_stage_root(_stage)


func _test_build_room_and_command_bus() -> bool:
	var args := _build_args("P4 Detective Office " + _run_token)
	var built := _director.build_room_layout(args, "test")
	if not _require(bool(built.get("ok", false)), "build_room_layout failed: " + str(built.get("error", ""))):
		return false
	var location_id := str(built.get("location_id", ""))
	var slug := str(built.get("slug", ""))
	var path := str(built.get("path", ""))
	_location_id = location_id
	_track_location(location_id, slug)
	if not _require(location_id.begins_with("loc_") and not slug.is_empty() and FileAccess.file_exists(path), "Generated location file/path/id missing"):
		return false
	if not _require(FileAccess.file_exists(path) and not FileAccess.file_exists(path.get_basename() + ".tscn"), "Generated location must be JSON-only (no .tscn)"):
		return false
	var location := _director.location_catalog.get_location(location_id)
	if not _require(not location.is_empty() and _director.location_catalog.validate_location(location).get("ok", false), "Generated location must validate through LocationCatalog"):
		return false
	if not _require(str(location.get("license", "")) == "CC0-1.0" and str(location.get("source", "")) == "procedural, max-animation-maker" and str(location.get("scene_path", "")) == "generated://" + slug, "Generated location license/source/scene_path mismatch"):
		return false
	if not _require(location.get("layout", null) is Dictionary and (location.get("layout", {}) as Dictionary).get("room_size", []) == [7.0, 3.0, 5.5], "Generated location must store its Layout DSL"):
		return false
	if not _require(int(built.get("anchors_count", 0)) == (location.get("anchors", []) as Array).size() and int(built.get("props_count", 0)) == 4 and (built.get("warnings", []) as Array).is_empty(), "build_room_layout summary/counts mismatch"):
		return false
	if not _require(int(built.get("anchors_count", 0)) >= 6, "build_room_layout must return solved anchors"):
		return false
	var location_summary := _director.location_catalog.list_locations()
	var found_summary := false
	for summary_variant in location_summary:
		var summary: Dictionary = summary_variant
		if str(summary.get("id", "")) == location_id:
			found_summary = true
			if not _require(bool(summary.get("generated", false)), "LocationCatalog.list_locations must mark generated locations"):
				return false
	if not _require(found_summary, "Generated location must appear in LocationCatalog.list_locations"):
		return false
	var history := _core.command_bus.get_history().get_undo_summary()
	if not _require(not history.is_empty() and str(history[history.size() - 1].get("command_name", "")) == "build_room_layout", "build_room_layout must run through CommandBus"):
		return false

	var undo := _core.command_bus.undo()
	if not _require(bool(undo.get("ok", false)) and not FileAccess.file_exists(path) and not _director.location_catalog.has_location(location_id), "Undo build_room_layout must remove the generated location file and refresh the catalog"):
		return false
	var redo := _core.command_bus.redo()
	if not _require(bool(redo.get("ok", false)) and FileAccess.file_exists(path) and _director.location_catalog.has_location(location_id), "Redo build_room_layout must restore the generated location"):
		return false
	if not _require(_director.location_catalog.validate_location(_director.location_catalog.get_location(location_id)).get("ok", false), "Redone generated location must still validate"):
		return false
	print("  build_room_layout CommandBus + file/catalog Undo/Redo OK (%s)" % location_id)
	return true


func _test_room_builder_and_navigation() -> bool:
	var location := _director.location_catalog.get_location(_location_id)
	var layout: Dictionary = location.get("layout", {})
	var metadata := _director.asset_catalog.get_all_metadata()
	var solved := ConstraintSolver.solve(layout, metadata)
	if not _require(bool(solved.get("ok", false)), "Solver failed before RoomBuilder test"):
		return false
	var built := RoomBuilder.build_room(layout, solved)
	if not _require(bool(built.get("ok", false)), "RoomBuilder.build_room failed: " + str(built.get("error", ""))):
		return false
	var generated_root := built.get("root", null) as Node3D
	if not _require(generated_root != null, "RoomBuilder must return a Node3D root"):
		return false
	if not _require(generated_root.get_node_or_null("NavigationRegion3D") is NavigationRegion3D and generated_root.find_child("Floor", true, false) != null, "Generated room must contain NavigationRegion3D and Floor"):
		return false
	var prop_nodes := generated_root.find_children("Prop_*", "StaticBody3D", true, false)
	if not _require(prop_nodes.size() == 4, "Generated room must include four collidable prop bodies"):
		return false
	if not _require(generated_root.find_children("*", "CollisionShape3D", true, false).size() >= 8, "Generated room must build static collision shapes for floor/walls/props"):
		return false
	generated_root.free()

	var setup := _director.setup_scene({
		"location_id": _location_id,
		"lighting_preset": "sunset",
		"cast": [{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_1"}],
	}, "test")
	if not _require(bool(setup.get("ok", false)), "setup_scene on generated location failed: " + str(setup.get("error", ""))):
		return false
	await _wait_frames(8)
	if not _require(_director.scene_manager.is_navigation_ready(), "Generated location NavMesh was not baked/registered"):
		return false
	var nav_region := _director.scene_manager.get_node("Location").find_child("NavigationRegion3D", true, false) as NavigationRegion3D
	if not _require(nav_region != null and nav_region.navigation_mesh != null and nav_region.navigation_mesh.get_polygon_count() > 0, "Generated NavigationRegion3D has no baked polygons"):
		return false
	var door_position := _director.anchor_system.resolve_position("door_1")
	var sit_anchors := _anchors_of_kind(location, "sit")
	if not _require(sit_anchors.size() == 2, "Generated room must expose two sit anchors"):
		return false
	for sit_variant in sit_anchors:
		var sit_anchor: Dictionary = sit_variant
		var sit_position := _vec3(sit_anchor.get("position", [0.0, 0.0, 0.0]))
		var path := _director.scene_manager.compute_path(door_position, sit_position)
		if not _require(path.size() >= 2, "No NavMesh path from door_1 to " + str(sit_anchor.get("id", ""))):
			return false
	var lean_anchors := _anchors_of_kind(location, "lean_surface")
	if not _require(not lean_anchors.is_empty(), "Generated room must expose a lean anchor"):
		return false
	var chair_id := str((sit_anchors[0] as Dictionary).get("id", ""))
	var lean_id := str((lean_anchors[0] as Dictionary).get("id", ""))
	var sit_beat := _director.add_or_update_beat({
		"title": "Generated chair test",
		"duration_sec": 1.5,
		"camera": {"shot": "wide", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "sit", "target_anchor": chair_id}],
	}, "test")
	if not _require(bool(sit_beat.get("ok", false)), "add_or_update_beat on generated sit anchor failed: " + str(sit_beat.get("error", ""))):
		return false
	var sit_prepare := _director.prepare_beat(_core.project_state.get("beats", [])[0])
	if not _require(bool(sit_prepare.get("ok", false)), "prepare_beat on generated sit anchor failed"):
		return false
	var sit_results: Array = sit_prepare.get("action_results", [])
	if not _require(sit_results.size() == 1 and bool((sit_results[0] as Dictionary).get("ok", false)) and str((sit_results[0] as Dictionary).get("anchor_kind", "")) == "sit" and int((sit_results[0] as Dictionary).get("seat_height", 0.0) * 100.0) > 0, "Generated sit action failed"):
		return false
	var actor_node := _director.scene_manager.get_actor_node("sara")
	var chair_position := _director.anchor_system.resolve_position(chair_id)
	if not _require(actor_node != null and actor_node.position.distance_to(Vector3(chair_position.x, 0.0, chair_position.z)) < 0.05, "Character did not end on the generated chair anchor"):
		return false
	var lean_beat := _director.add_or_update_beat({
		"title": "Generated lean test",
		"duration_sec": 1.5,
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "lean_back", "target_anchor": lean_id}],
	}, "test")
	if not _require(bool(lean_beat.get("ok", false)), "add_or_update_beat on generated lean anchor failed: " + str(lean_beat.get("error", ""))):
		return false
	var lean_prepare := _director.prepare_beat(_core.project_state.get("beats", [])[1])
	if not _require(bool(lean_prepare.get("ok", false)), "prepare_beat on generated lean anchor failed"):
		return false
	var lean_results: Array = lean_prepare.get("action_results", [])
	if not _require(lean_results.size() == 1 and bool((lean_results[0] as Dictionary).get("ok", false)) and str((lean_results[0] as Dictionary).get("anchor_kind", "")) == "lean_surface", "Generated lean action failed"):
		return false
	print("  RoomBuilder + generated NavMesh + doorway-to-chair paths + sit/lean actions OK")
	return true


func _test_stage_props_and_anchors() -> bool:
	var before_location := _director.location_catalog.get_location(_location_id)
	var before_props := (before_location.get("layout", {}).get("props", []) as Array).size()
	var placed := _director.search_and_place_prop({
		"query": "crate",
		"asset_id": "crate",
		"location_id": _location_id,
		"place": {"position": [2.0, -1.0]},
		"source": "local",
	}, "test")
	if not _require(bool(placed.get("ok", false)), "search_and_place_prop local failed: " + str(placed.get("error", ""))):
		return false
	var placed_info: Dictionary = placed.get("placed", {})
	if not _require(str(placed_info.get("asset", "")) == "crate" and str(placed_info.get("id", "")) == "crate" and str(placed_info.get("license", "")) == "CC0-1.0" and str(placed_info.get("source", "")) == "procedural, max-animation-maker", "Placed prop metadata mismatch"):
		return false
	var after_location := _director.location_catalog.get_location(_location_id)
	var after_props := (after_location.get("layout", {}).get("props", []) as Array).size()
	if not _require(after_props == before_props + 1, "search_and_place_prop must add one prop to layout.props"):
		return false
	if not _require(int(placed.get("anchors_count", 0)) == (after_location.get("anchors", []) as Array).size(), "search_and_place_prop anchors_count mismatch"):
		return false
	if not _require(_director.location_catalog.validate_location(after_location).get("ok", false), "Location after placing a prop must validate"):
		return false
	var placed_solve := ConstraintSolver.solve(after_location.get("layout", {}), _director.asset_catalog.get_all_metadata())
	if not _require(bool(placed_solve.get("ok", false)), "Saved layout after prop placement must solve"):
		return false
	var solve_placements: Array = placed_solve.get("placements", [])
	for i in range(solve_placements.size()):
		for j in range(i + 1, solve_placements.size()):
			if not _require(not _aabb_overlap((solve_placements[i] as Dictionary).get("aabb", {}), (solve_placements[j] as Dictionary).get("aabb", {})), "Placed prop overlaps an existing prop"):
				return false
	var history := _core.command_bus.get_history().get_undo_summary()
	if not _require(not history.is_empty() and str(history[history.size() - 1].get("command_name", "")) == "search_and_place_prop", "search_and_place_prop must use CommandBus"):
		return false
	var undo_place := _core.command_bus.undo()
	if not _require(bool(undo_place.get("ok", false)) and ((_director.location_catalog.get_location(_location_id).get("layout", {}).get("props", []) as Array).size() == before_props), "Undo search_and_place_prop must restore the old location layout"):
		return false
	var redo_place := _core.command_bus.redo()
	if not _require(bool(redo_place.get("ok", false)) and ((_director.location_catalog.get_location(_location_id).get("layout", {}).get("props", []) as Array).size() == before_props + 1), "Redo search_and_place_prop must restore the prop"):
		return false
	await _wait_frames(4)
	var no_layout_error := _director.search_and_place_prop({
		"query": "chair",
		"asset_id": "chair_simple",
		"location_id": "loc_cozy_cafe_01",
		"source": "local",
	}, "test")
	if not _require(not bool(no_layout_error.get("ok", true)) and (no_layout_error.get("valid_values", []) as Array).has(_location_id) and str(no_layout_error.get("error", "")).contains("build_room_layout"), "Placing into a non-layout location must list layout location ids and guide to build_room_layout"):
		return false
	var bad_asset := _director.search_and_place_prop({
		"query": "nothing",
		"asset_id": "phase4_nonexistent_asset",
		"location_id": _location_id,
		"source": "local",
	}, "test")
	if not _require(not bool(bad_asset.get("ok", true)) and (bad_asset.get("valid_values", []) as Array).has("chair_simple"), "Unknown asset_id must list catalog asset ids"):
		return false

	var add_anchor := _director.add_anchor({
		"kind": "stand",
		"position": [1.2, 0.0, -0.6],
	}, "test")
	if not _require(bool(add_anchor.get("ok", false)), "add_anchor failed: " + str(add_anchor.get("error", ""))):
		return false
	var added_anchor: Dictionary = add_anchor.get("anchor", {})
	var anchor_id := str(added_anchor.get("id", ""))
	if not _require(anchor_id.begins_with("user_") and str(added_anchor.get("kind", "")) == "stand", "add_anchor must create a user_<n> anchor with the requested kind"):
		return false
	var forward: Array = added_anchor.get("forward", [0.0, 0.0, 0.0])
	if not _require(absf(Vector2(float(forward[0]), float(forward[2])).length() - 1.0) < 0.01 and absf(float(forward[1])) < 0.001, "add_anchor must compute a unit horizontal forward"):
		return false
	var overlay_path := USER_ANCHORS_ROOT + _location_id + ".json"
	if not _require(FileAccess.file_exists(overlay_path), "add_anchor must write the anchor overlay file"):
		return false
	if not _require(not _anchor_by_id(_director.location_catalog.get_location(_location_id), anchor_id).is_empty(), "LocationCatalog must merge the overlay anchor"):
		return false
	var add_history := _core.command_bus.get_history().get_undo_summary()
	if not _require(not add_history.is_empty() and str(add_history[add_history.size() - 1].get("command_name", "")) == "add_anchor", "add_anchor must use CommandBus"):
		return false
	var undo_anchor := _core.command_bus.undo()
	if not _require(bool(undo_anchor.get("ok", false)) and not FileAccess.file_exists(overlay_path) and _anchor_by_id(_director.location_catalog.get_location(_location_id), anchor_id).is_empty(), "Undo add_anchor must remove the overlay and refresh catalog"):
		return false
	var redo_anchor := _core.command_bus.redo()
	if not _require(bool(redo_anchor.get("ok", false)) and FileAccess.file_exists(overlay_path) and not _anchor_by_id(_director.location_catalog.get_location(_location_id), anchor_id).is_empty(), "Redo add_anchor must restore the overlay"):
		return false
	var bad_kind := _director.add_anchor({"kind": "doorway", "position": [0.0, 0.0, 0.0]}, "test")
	if not _require(not bool(bad_kind.get("ok", true)) and "stand" in (bad_kind.get("valid_values", []) as Array), "Unsupported editable anchor kind must return valid_values"):
		return false
	var bad_forward := _director.add_anchor({"kind": "stand", "position": [0.0, 0.0, 0.0], "forward": [2.0, 0.0, 0.0]}, "test")
	if not _require(not bool(bad_forward.get("ok", true)), "Non-unit anchor forward must be rejected"):
		return false
	var remove_base := _director.remove_anchor({"anchor_id": "door_1"}, "test")
	if not _require(not bool(remove_base.get("ok", true)), "remove_anchor must refuse generated anchors not present in the overlay"):
		return false
	var remove_anchor := _director.remove_anchor({"anchor_id": anchor_id}, "test")
	if not _require(bool(remove_anchor.get("ok", false)) and not FileAccess.file_exists(overlay_path) and _anchor_by_id(_director.location_catalog.get_location(_location_id), anchor_id).is_empty(), "remove_anchor must delete the overlay anchor"):
		return false
	var undo_remove := _core.command_bus.undo()
	if not _require(bool(undo_remove.get("ok", false)) and FileAccess.file_exists(overlay_path) and not _anchor_by_id(_director.location_catalog.get_location(_location_id), anchor_id).is_empty(), "Undo remove_anchor must restore the overlay"):
		return false
	var redo_remove := _core.command_bus.redo()
	if not _require(bool(redo_remove.get("ok", false)) and not FileAccess.file_exists(overlay_path), "Redo remove_anchor must remove the overlay again"):
		return false
	var persistent_anchor := _director.add_anchor({
		"kind": "look_target",
		"position": [1.5, 1.5, 0.5],
		"label": "Phase 4 Test Look Target",
	}, "test")
	if not _require(bool(persistent_anchor.get("ok", false)), "Persistent user look_target anchor failed: " + str(persistent_anchor.get("error", ""))):
		return false
	print("  search_and_place_prop + add_anchor/remove_anchor overlays + Undo/Redo OK")
	return true


func _test_process_argument_safety() -> bool:
	if not _require(ProjectSerializer.is_safe_process_argument("user://audio_cache/voice_1.wav"), "Normal audio paths must be process-safe"):
		return false
	var marker := "/tmp/phase4_process_injection_%s" % _run_token
	if FileAccess.file_exists(marker):
		DirAccess.remove_absolute(marker)
	var malicious_text := "Hello \"; touch %s; echo \"" % marker
	var tts := AudioTTSManager.new()
	var tts_dir := "user://audio_cache/phase4_tts_%s/" % _run_token
	var tts_result := tts.synthesize(malicious_text, {"provider": "espeak", "voice_id": "en-us"}, tts_dir)
	if not _require(bool(tts_result.get("ok", false)) and not FileAccess.file_exists(marker), "espeak TTS must pass dialogue text via stdin and never execute injected shell commands"):
		tts.free()
		return false
	var tts_path := str(tts_result.get("path", ""))
	if not tts_path.is_empty() and FileAccess.file_exists(tts_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tts_path))
	var tts_dir_abs := ProjectSettings.globalize_path(tts_dir)
	if DirAccess.dir_exists_absolute(tts_dir_abs):
		DirAccess.remove_absolute(tts_dir_abs)
	var malicious_voice := "en-us\"; touch %s; echo \"" % marker
	var voice_result := tts.synthesize("Hello", {"provider": "espeak", "voice_id": malicious_voice}, tts_dir)
	if not _require(not bool(voice_result.get("ok", true)) and not FileAccess.file_exists(marker), "Unsafe espeak voice names must be rejected"):
		tts.free()
		return false
	tts.free()

	var location := _director._current_location_dict()
	var project := _core.project_state.duplicate(true)
	var audio_patch := {
		"beat_id": "beat_01",
		"actor_id": "sara",
		"text": "Hello",
		"audio_cache_path": "user://audio_cache/x\"; touch %s; echo \".wav" % marker,
	}
	var dialogue_check := BeatTimeline.set_dialogue(project, audio_patch, location)
	if not _require(not bool(dialogue_check.get("ok", true)) and not FileAccess.file_exists(marker), "Beat dialogue audio paths must reject shell-unsafe characters"):
		return false
	var render_check := _director.render_video({"output_name": "x\"; touch %s; echo \"" % marker}, "test")
	if not _require(not bool(render_check.get("ok", true)) and not FileAccess.file_exists(marker), "render_video must reject shell-unsafe output names"):
		return false
	var exporter := VideoExporter.new()
	var provider := func(_frame_index: int) -> Image:
		return Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var exporter_check: Dictionary = await exporter.render_frames_async(
		provider, 1, 24, Vector2i(64, 64), "user://renders/x\"; touch %s; echo \".mp4" % marker
	)
	if not _require(not bool(exporter_check.get("ok", true)) and not FileAccess.file_exists(marker), "VideoExporter must reject shell-unsafe output paths even when called directly"):
		return false
	if FileAccess.file_exists(marker):
		DirAccess.remove_absolute(marker)
	print("  process argument safety (espeak stdin, dialogue/render paths) OK")
	return true


func _test_mcp_phase4() -> bool:
	var guard := MCPSecurityGuard.new()
	var registry := MCPToolRegistry.new(_engine, guard, _director)
	var resources := MCPResources.new(_engine, _director, _director.location_catalog)
	if not _require(MCPSecurityGuard.ALLOWED_TOOLS.size() == 14, "MCPSecurityGuard must allow exactly 14 Phase 4 tools"):
		return false
	if not _require(registry.get_all_mcp_tools().size() == 14 and registry.get_mcp_tools().size() == 9, "get_all_mcp_tools must expose 14 tools while get_mcp_tools stays at 9"):
		return false
	if not _require(registry.get_openai_tools().size() == 14, "OpenAI tool schemas must expose 14 tools"):
		return false
	for tool_name in ["build_room_layout", "search_and_place_prop"]:
		if not _require(guard.is_tool_allowed(tool_name), "MCPSecurityGuard must allow " + tool_name):
			return false
	if not _require(not guard.is_tool_allowed("shell_exec") and not guard.is_tool_allowed("eval_gdscript"), "MCPSecurityGuard must reject dangerous tools"):
		return false

	var listed := registry.call_tool("list_locations_and_actions", {}, "mcp")
	if not _require(bool(listed.get("ok", false)), "MCP list_locations_and_actions failed"):
		return false
	var listed_data: Dictionary = listed.get("data", {}) if listed.get("data", null) is Dictionary else listed
	var listed_locations: Array = listed_data.get("locations", [])
	var listed_our_location := false
	for item_variant in listed_locations:
		if item_variant is Dictionary and str((item_variant as Dictionary).get("id", "")) == _location_id:
			listed_our_location = true
			if not _require(bool((item_variant as Dictionary).get("generated", false)), "MCP location summary must mark generated locations"):
				return false
	if not _require(listed_our_location, "MCP list_locations_and_actions must include generated/user locations"):
		return false

	var anchor_resource := resources.read_resource("studio://locations/current/anchors")
	if not _require(bool(anchor_resource.get("ok", false)), "Reading studio://locations/current/anchors failed"):
		return false
	var contents: Array = anchor_resource.get("contents", [])
	var anchor_text := str((contents[0] as Dictionary).get("text", "{}")) if not contents.is_empty() else "{}"
	var parsed_anchors: Variant = JSON.parse_string(anchor_text)
	if not _require(parsed_anchors is Dictionary, "Anchor resource must be JSON"):
		return false
	var resource_has_user_anchor := false
	for anchor_variant in (parsed_anchors as Dictionary).get("anchors", []):
		if anchor_variant is Dictionary and str((anchor_variant as Dictionary).get("id", "")).begins_with("user_"):
			resource_has_user_anchor = true
			break
	if not _require(resource_has_user_anchor, "studio://locations/current/anchors must include user overlay anchors"):
		return false

	var invalid_layout := registry.call_tool("build_room_layout", {
		"name": "P4 MCP Invalid " + _run_token,
		"props": [{"asset": "phase4_missing_asset_for_mcp"}],
	}, "mcp")
	if not _require(not bool(invalid_layout.get("ok", true)) and (invalid_layout.get("valid_values", []) as Array).has("chair_simple"), "MCP build_room_layout invalid asset must list catalog ids"):
		return false
	var mcp_room_name := "P4 MCP Room " + _run_token
	var mcp_room := registry.call_tool("build_room_layout", _build_args(mcp_room_name), "mcp")
	if not _require(bool(mcp_room.get("ok", false)), "MCP build_room_layout failed: " + str(mcp_room.get("error", ""))):
		return false
	var mcp_location_id := str(mcp_room.get("location_id", ""))
	var mcp_slug := str(mcp_room.get("slug", ""))
	_track_location(mcp_location_id, mcp_slug)
	if not _require(mcp_location_id != _location_id and FileAccess.file_exists(str(mcp_room.get("path", ""))), "MCP build_room_layout must create a second unique location"):
		return false
	var mcp_place := registry.call_tool("search_and_place_prop", {
		"query": "stool",
		"asset_id": "stool",
		"location_id": mcp_location_id,
		"place": {"against_wall": "east", "facing": "west", "offset": 0.25},
		"source": "local",
	}, "mcp")
	if not _require(bool(mcp_place.get("ok", false)), "MCP search_and_place_prop failed: " + str(mcp_place.get("error", ""))):
		return false
	if not _require(str(mcp_place.get("placed", {}).get("asset", "")) == "stool" and ((_director.location_catalog.get_location(mcp_location_id).get("layout", {}).get("props", []) as Array).size() == 5), "MCP search_and_place_prop did not persist the prop"):
		return false
	var invalid_location := registry.call_tool("search_and_place_prop", {
		"query": "chair",
		"asset_id": "chair_simple",
		"location_id": "loc_cozy_cafe_01",
		"source": "local",
	}, "mcp")
	if not _require(not bool(invalid_location.get("ok", true)) and (invalid_location.get("valid_values", []) as Array).has(_location_id), "MCP search_and_place_prop on non-layout location must list layout location ids"):
		return false
	var unknown_location := registry.call_tool("search_and_place_prop", {
		"query": "chair",
		"asset_id": "chair_simple",
		"location_id": "loc_phase4_does_not_exist",
		"source": "local",
	}, "mcp")
	if not _require(not bool(unknown_location.get("ok", true)) and (unknown_location.get("valid_values", []) as Array).has(_location_id), "MCP unknown location must list valid location ids"):
		return false
	var listed_again := registry.call_tool("list_locations_and_actions", {}, "mcp")
	var again_data: Dictionary = listed_again.get("data", {}) if listed_again.get("data", null) is Dictionary else listed_again
	var found_mcp_room := false
	for item_variant in again_data.get("locations", []):
		if item_variant is Dictionary and str((item_variant as Dictionary).get("id", "")) == mcp_location_id:
			found_mcp_room = true
			break
	if not _require(found_mcp_room, "MCP list_locations_and_actions must list newly built generated locations"):
		return false
	print("  MCP 14 tools + sync build_room_layout/search_and_place_prop + valid_values + overlay anchors resource OK")
	return true

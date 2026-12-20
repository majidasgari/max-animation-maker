extends SceneTree
## Generates the four procedural Phase 2 landmark scenes and their semantic metadata.
## All geometry, materials, collision shapes, and anchors are authored in-house (CC0-1.0).

const OUT_ROOT := "res://assets/starter_locations/"
const SOURCE := "procedural, max-animation-maker"
const LICENSE := "CC0-1.0"

const STAND_ACTIONS := [
	"stand", "walk_to", "talk", "wave", "point", "idle", "run", "walk_slow",
	"arms_crossed", "hands_on_hips", "nod_yes", "nod_no", "look_around", "think",
	"bow", "shrug", "clap", "reach", "wait", "look_at",
]

var _materials: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_build_cozy_cafe()
	_build_living_room()
	_build_city_alley()
	_build_office()
	print("Generated 4 starter locations under ", OUT_ROOT)
	quit(0)


# ── Scene construction helpers ────────────────────────────────────────────

func _new_location_scene(slug: String) -> Dictionary:
	var root := Node3D.new()
	root.name = _pascal(slug)
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion3D"
	root.add_child(region)
	region.owner = root
	var navmesh := NavigationMesh.new()
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	navmesh.geometry_collision_mask = 1
	navmesh.cell_size = 0.1
	navmesh.cell_height = 0.1
	navmesh.agent_height = 1.8
	navmesh.agent_radius = 0.28
	navmesh.agent_max_climb = 0.25
	navmesh.agent_max_slope = 45.0
	navmesh.region_min_size = 2.0
	region.navigation_mesh = navmesh
	return {"root": root, "region": region, "navmesh": navmesh}


func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html(true)
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.82
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.15
		mat.metallic = 0.0
	_materials[key] = mat
	return mat


func _static_box(
	parent: Node,
	owner: Node,
	node_name: String,
	center: Vector3,
	size: Vector3,
	color: Color,
	with_mesh: bool = true,
	with_collision: bool = true
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	parent.add_child(body)
	body.owner = owner
	if with_mesh:
		var mi := MeshInstance3D.new()
		mi.name = node_name + "Mesh"
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = _mat(color)
		mi.mesh = mesh
		body.add_child(mi)
		mi.owner = owner
	if with_collision:
		var cs := CollisionShape3D.new()
		cs.name = node_name + "Shape"
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		cs.owner = owner
	return body


func _furniture_body(
	parent: Node,
	owner: Node,
	node_name: String,
	x: float,
	z: float,
	width: float,
	depth: float,
	height: float,
	parts: Array
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(x, 0.0, z)
	parent.add_child(body)
	body.owner = owner
	var cs := CollisionShape3D.new()
	cs.name = node_name + "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, height, depth)
	cs.shape = shape
	cs.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(cs)
	cs.owner = owner
	var idx := 0
	for part in parts:
		var mi := MeshInstance3D.new()
		mi.name = "%sPart%d" % [node_name, idx]
		var mesh := BoxMesh.new()
		mesh.size = part["size"]
		mesh.material = _mat(part["color"])
		mi.mesh = mesh
		mi.position = part["pos"]
		body.add_child(mi)
		mi.owner = owner
		idx += 1
	return body


func _room_shell(scene: Dictionary, width: float, depth: float, height: float, floor_c: Color, wall_c: Color, ceiling_c: Color) -> void:
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	_static_box(region, owner, "Floor", Vector3(0.0, -0.1, 0.0), Vector3(width, 0.2, depth), floor_c)
	_static_box(region, owner, "Ceiling", Vector3(0.0, height + 0.08, 0.0), Vector3(width + 0.4, 0.16, depth + 0.4), ceiling_c)
	_static_box(region, owner, "Wall_Back", Vector3(0.0, height * 0.5, -depth * 0.5 - 0.1), Vector3(width + 0.2, height, 0.2), wall_c)
	_static_box(region, owner, "Wall_Front", Vector3(0.0, height * 0.5, depth * 0.5 + 0.1), Vector3(width + 0.2, height, 0.2), wall_c)
	_static_box(region, owner, "Wall_Left", Vector3(-width * 0.5 - 0.1, height * 0.5, 0.0), Vector3(0.2, height, depth), wall_c)
	_static_box(region, owner, "Wall_Right", Vector3(width * 0.5 + 0.1, height * 0.5, 0.0), Vector3(0.2, height, depth), wall_c)


func _door_front(scene: Dictionary, door_x: float, depth: float, color: Color, frame_color: Color) -> void:
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	var wall_face := depth * 0.5
	_static_box(region, owner, "Door_Leaf", Vector3(door_x, 1.04, wall_face - 0.045), Vector3(0.96, 2.08, 0.07), color)
	_static_box(region, owner, "Door_HingePost", Vector3(door_x - 0.56, 1.1, wall_face - 0.055), Vector3(0.11, 2.2, 0.1), frame_color)
	_static_box(region, owner, "Door_LatchPost", Vector3(door_x + 0.56, 1.1, wall_face - 0.055), Vector3(0.11, 2.2, 0.1), frame_color)
	_static_box(region, owner, "Door_Lintel", Vector3(door_x, 2.23, wall_face - 0.055), Vector3(1.23, 0.12, 0.1), frame_color)
	# Small handle marker (visual only, part of the door body volume is already solid).
	_static_box(region, owner, "Door_Handle", Vector3(door_x + 0.34, 1.02, wall_face - 0.095), Vector3(0.06, 0.16, 0.05), Color("#D8B25C"), true, false)


func _window_back(scene: Dictionary, node_name: String, center_x: float, center_y: float, depth: float, width: float, height: float, frame_color: Color) -> void:
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	var z := -depth * 0.5 + 0.055
	_static_box(region, owner, node_name + "_Top", Vector3(center_x, center_y + height * 0.5, z), Vector3(width + 0.16, 0.09, 0.11), frame_color)
	_static_box(region, owner, node_name + "_Bottom", Vector3(center_x, center_y - height * 0.5, z), Vector3(width + 0.16, 0.09, 0.11), frame_color)
	_static_box(region, owner, node_name + "_Left", Vector3(center_x - width * 0.5, center_y, z), Vector3(0.09, height, 0.11), frame_color)
	_static_box(region, owner, node_name + "_Right", Vector3(center_x + width * 0.5, center_y, z), Vector3(0.09, height, 0.11), frame_color)
	_static_box(region, owner, node_name + "_Mullion", Vector3(center_x, center_y, z), Vector3(0.055, height, 0.1), frame_color)
	_static_box(region, owner, node_name + "_Glass", Vector3(center_x, center_y, z), Vector3(width - 0.08, height - 0.08, 0.045), Color(0.58, 0.78, 0.9, 0.32))


func _window_side(scene: Dictionary, node_name: String, side: int, center_z: float, center_y: float, width: float, height: float, room_width: float, frame_color: Color) -> void:
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	var x := side * (room_width * 0.5 - 0.055)
	_static_box(region, owner, node_name + "_Top", Vector3(x, center_y + height * 0.5, center_z), Vector3(0.11, 0.09, width + 0.16), frame_color)
	_static_box(region, owner, node_name + "_Bottom", Vector3(x, center_y - height * 0.5, center_z), Vector3(0.11, 0.09, width + 0.16), frame_color)
	_static_box(region, owner, node_name + "_L", Vector3(x, center_y, center_z - width * 0.5), Vector3(0.11, height, 0.09), frame_color)
	_static_box(region, owner, node_name + "_R", Vector3(x, center_y, center_z + width * 0.5), Vector3(0.11, height, 0.09), frame_color)
	_static_box(region, owner, node_name + "_Mullion", Vector3(x, center_y, center_z), Vector3(0.1, height, 0.055), frame_color)
	_static_box(region, owner, node_name + "_Glass", Vector3(x, center_y, center_z), Vector3(0.045, height - 0.08, width - 0.08), Color(0.58, 0.78, 0.9, 0.32))


func _anchor(id: String, label: String, kind: String, pos: Array, forward: Array, actions: Array, extra: Dictionary = {}) -> Dictionary:
	var a := {
		"id": id,
		"label": label,
		"kind": kind,
		"position": pos,
		"forward": forward,
		"supported_actions": actions,
	}
	for k in extra.keys():
		a[k] = extra[k]
	return a


func _save_location(slug: String, id: String, display_name: String, scene: Dictionary, anchors: Array) -> void:
	var root: Node = scene["root"]
	var dir_path := OUT_ROOT + slug + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var scene_path := dir_path + slug + ".tscn"
	var json_path := dir_path + slug + ".location.json"
	var packed := PackedScene.new()
	var pack_err := packed.pack(root)
	if pack_err != OK:
		push_error("Failed to pack %s: %d" % [slug, pack_err])
	var save_err := ResourceSaver.save(packed, scene_path)
	if save_err != OK:
		push_error("Failed to save %s: %d" % [scene_path, save_err])
	var data := {
		"schema_version": "1.0",
		"id": id,
		"name": display_name,
		"scene_path": scene_path,
		"style": "stylized_realistic",
		"license": LICENSE,
		"source": SOURCE,
		"lighting_presets": ["morning", "sunset", "night"],
		"anchors": anchors,
	}
	var f := FileAccess.open(json_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
	root.free()


func _pascal(slug: String) -> String:
	var out := ""
	for part in slug.split("_"):
		if part.length() > 0:
			out += part.substr(0, 1).to_upper() + part.substr(1)
	return out


# ── 1. Cozy Cafe ─────────────────────────────────────────────────────────

func _build_cozy_cafe() -> void:
	var scene := _new_location_scene("cozy_cafe")
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	var w := 8.0
	var d := 6.0
	var h := 3.0
	_room_shell(scene, w, d, h, Color("#8A6042"), Color("#D2B48C"), Color("#E8DCC6"))
	# Wainscoting strips on the interior walls.
	_static_box(region, owner, "Wainscot_Back", Vector3(0, 0.45, -d * 0.5 + 0.04), Vector3(w, 0.9, 0.06), Color("#7B4B32"), true, false)
	_static_box(region, owner, "Wainscot_Left", Vector3(-w * 0.5 + 0.04, 0.45, 0), Vector3(0.06, 0.9, d), Color("#7B4B32"), true, false)
	_static_box(region, owner, "Wainscot_Right", Vector3(w * 0.5 - 0.04, 0.45, 0), Vector3(0.06, 0.9, d), Color("#7B4B32"), true, false)
	_door_front(scene, 0.0, d, Color("#5C3320"), Color("#382217"))
	_window_back(scene, "BackWindow", 0.5, 1.85, d, 1.8, 1.1, Color("#4A2C1D"))

	# Espresso counter along the left wall.
	_furniture_body(region, owner, "EspressoCounter", -3.45, 0.2, 1.0, 3.2, 0.96, [
		{"pos": Vector3(0.0, 0.48, 0.0), "size": Vector3(0.96, 0.84, 3.1), "color": Color("#5E3A26")},
		{"pos": Vector3(0.0, 0.91, 0.0), "size": Vector3(1.02, 0.08, 3.22), "color": Color("#D8BC8F")},
		{"pos": Vector3(0.46, 0.5, -0.5), "size": Vector3(0.06, 0.55, 1.0), "color": Color("#4A2C1D")},
	])
	# Coffee machine on the counter.
	_furniture_body(region, owner, "CoffeeMachine", -3.42, 1.1, 0.55, 0.50, 1.22, [
		{"pos": Vector3(0.0, 0.13, 0.0), "size": Vector3(0.55, 0.26, 0.5), "color": Color("#353B43")},
		{"pos": Vector3(0.0, 0.34, -0.1), "size": Vector3(0.4, 0.2, 0.3), "color": Color("#7B858F")},
		{"pos": Vector3(0.0, 0.18, 0.26), "size": Vector3(0.15, 0.12, 0.05), "color": Color("#B8C4CE")},
	])
	# Window table (left of centre) with one chair.
	_furniture_body(region, owner, "Table_01", -1.2, -1.9, 1.15, 0.9, 0.76, [
		{"pos": Vector3(0.0, 0.72, 0.0), "size": Vector3(1.15, 0.07, 0.9), "color": Color("#8B5A36")},
		{"pos": Vector3(-0.48, 0.35, -0.35), "size": Vector3(0.08, 0.7, 0.08), "color": Color("#603A24")},
		{"pos": Vector3(0.48, 0.35, -0.35), "size": Vector3(0.08, 0.7, 0.08), "color": Color("#603A24")},
		{"pos": Vector3(-0.48, 0.35, 0.35), "size": Vector3(0.08, 0.7, 0.08), "color": Color("#603A24")},
		{"pos": Vector3(0.48, 0.35, 0.35), "size": Vector3(0.08, 0.7, 0.08), "color": Color("#603A24")},
		{"pos": Vector3(0.0, 0.79, 0.0), "size": Vector3(0.28, 0.06, 0.22), "color": Color("#E8DCC6")},
	])
	_furniture_body(region, owner, "Table_01_Chair_A", -1.2, -0.25, 0.44, 0.42, 0.9, [
		{"pos": Vector3(0.0, 0.45, 0.0), "size": Vector3(0.44, 0.06, 0.42), "color": Color("#A8583F")},
		{"pos": Vector3(0.0, 0.7, 0.19), "size": Vector3(0.44, 0.5, 0.06), "color": Color("#8E4632")},
		{"pos": Vector3(-0.18, 0.22, -0.16), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
		{"pos": Vector3(0.18, 0.22, -0.16), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
		{"pos": Vector3(-0.18, 0.22, 0.16), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
		{"pos": Vector3(0.18, 0.22, 0.16), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
	])
	# Counter chair facing the espresso bar (-X).
	_furniture_body(region, owner, "CounterChair_A", -1.55, 0.65, 0.44, 0.44, 0.9, [
		{"pos": Vector3(0.0, 0.45, 0.0), "size": Vector3(0.44, 0.06, 0.44), "color": Color("#B06A45")},
		{"pos": Vector3(0.19, 0.7, 0.0), "size": Vector3(0.06, 0.5, 0.44), "color": Color("#8E4632")},
		{"pos": Vector3(-0.17, 0.22, -0.17), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
		{"pos": Vector3(-0.17, 0.22, 0.17), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
		{"pos": Vector3(0.17, 0.22, -0.17), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
		{"pos": Vector3(0.17, 0.22, 0.17), "size": Vector3(0.06, 0.44, 0.06), "color": Color("#54301F")},
	])
	# Lounge armchair facing +Z.
	_furniture_body(region, owner, "LoungeChair_A", 2.7, -1.75, 0.86, 0.82, 0.9, [
		{"pos": Vector3(0.0, 0.45, 0.0), "size": Vector3(0.86, 0.1, 0.7), "color": Color("#466A76")},
		{"pos": Vector3(0.0, 0.7, -0.32), "size": Vector3(0.86, 0.5, 0.16), "color": Color("#385661")},
		{"pos": Vector3(-0.36, 0.6, 0.0), "size": Vector3(0.14, 0.3, 0.82), "color": Color("#385661")},
		{"pos": Vector3(0.36, 0.6, 0.0), "size": Vector3(0.14, 0.3, 0.82), "color": Color("#385661")},
		{"pos": Vector3(0.0, 0.2, 0.0), "size": Vector3(0.7, 0.4, 0.62), "color": Color("#314A54")},
	])
	# Small wall shelf / display near the counter.
	_furniture_body(region, owner, "MenuBoard", -3.94, 0.2, 0.08, 1.1, 0.9, [
		{"pos": Vector3(0.06, 0.78, 0.0), "size": Vector3(0.08, 0.72, 1.0), "color": Color("#2B2F32")},
		{"pos": Vector3(0.11, 0.78, 0.31), "size": Vector3(0.02, 0.4, 0.12), "color": Color("#EBDCB8")},
		{"pos": Vector3(0.11, 0.78, 0.05), "size": Vector3(0.02, 0.4, 0.12), "color": Color("#EBDCB8")},
		{"pos": Vector3(0.11, 0.78, -0.21), "size": Vector3(0.02, 0.4, 0.12), "color": Color("#EBDCB8")},
	])

	var anchors := [
		_anchor("door_entrance", "Front Entrance Door", "doorway", [0.0, 0.0, 2.4], [0.0, 0.0, -1.0], ["enter", "exit", "walk_to", "stand"]),
		_anchor("wall_near_window", "Wall Below the Front Window", "lean_surface", [0.5, 0.0, -2.64], [0.0, 0.0, 1.0], ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"], {"contact_offset": 0.36}),
		_anchor("wall_right_lean", "Right Wall by the Counter", "lean_surface", [3.64, 0.0, 1.2], [-1.0, 0.0, 0.0], ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"], {"contact_offset": 0.36}),
		_anchor("table_01_chair_a", "Window Table Chair A", "sit", [-1.2, 0.0, -0.95], [0.0, 0.0, -1.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("counter_chair_a", "Counter Chair A", "sit", [-2.4, 0.0, 0.65], [-1.0, 0.0, 0.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("lounge_chair_a", "Lounge Armchair", "sit", [2.7, 0.0, -0.9], [0.0, 0.0, 1.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("stand_center", "Center Floor", "stand", [0.8, 0.0, 0.6], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("stand_counter", "Counter Standing Spot", "stand", [-2.0, 0.0, 1.9], [-1.0, 0.0, 0.0], STAND_ACTIONS),
		_anchor("look_window", "Front Window", "look_target", [0.5, 1.85, -2.91], [0.0, 0.0, -1.0], ["look_at"]),
		_anchor("look_menu_board", "Cafe Menu Board", "look_target", [-3.86, 1.7, 0.2], [-1.0, 0.0, 0.0], ["look_at"]),
	]
	_save_location("cozy_cafe", "loc_cozy_cafe_01", "Cozy Cafe", scene, anchors)


# ── 2. Living Room ───────────────────────────────────────────────────────

func _build_living_room() -> void:
	var scene := _new_location_scene("living_room")
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	var w := 7.0
	var d := 5.5
	var h := 2.9
	_room_shell(scene, w, d, h, Color("#745139"), Color("#9AA58F"), Color("#EDE7DC"))
	_door_front(scene, -2.2, d, Color("#6B4C34"), Color("#3E2A1E"))
	_window_back(scene, "BackWindow", 1.8, 1.6, d, 1.7, 1.25, Color("#D8D2C4"))
	_window_side(scene, "RightWindow", 1, -0.8, 1.95, 1.4, 0.85, w, Color("#D8D2C4"))
	# Rug (visual base only) under the coffee table.
	_static_box(region, owner, "Rug", Vector3(0.0, 0.015, -0.25), Vector3(3.3, 0.03, 2.2), Color("#A95444"), true, false)

	# Sofa along the back wall (facing +Z).
	_furniture_body(region, owner, "Sofa", 0.0, -1.9, 3.2, 0.95, 0.86, [
		{"pos": Vector3(0.0, 0.32, 0.05), "size": Vector3(3.1, 0.34, 0.8), "color": Color("#3F5F78")},
		{"pos": Vector3(0.0, 0.68, -0.32), "size": Vector3(3.2, 0.55, 0.2), "color": Color("#34506A")},
		{"pos": Vector3(-1.52, 0.55, 0.0), "size": Vector3(0.18, 0.45, 0.9), "color": Color("#34506A")},
		{"pos": Vector3(1.52, 0.55, 0.0), "size": Vector3(0.18, 0.45, 0.9), "color": Color("#34506A")},
		{"pos": Vector3(-0.75, 0.55, -0.2), "size": Vector3(0.6, 0.4, 0.14), "color": Color("#C18B4D")},
		{"pos": Vector3(0.75, 0.55, -0.2), "size": Vector3(0.6, 0.4, 0.14), "color": Color("#C18B4D")},
	])
	# Coffee table.
	_furniture_body(region, owner, "CoffeeTable", 0.0, 0.0, 1.35, 0.75, 0.48, [
		{"pos": Vector3(0.0, 0.44, 0.0), "size": Vector3(1.35, 0.08, 0.75), "color": Color("#7A5234")},
		{"pos": Vector3(-0.55, 0.22, -0.28), "size": Vector3(0.08, 0.42, 0.08), "color": Color("#5A3A24")},
		{"pos": Vector3(0.55, 0.22, -0.28), "size": Vector3(0.08, 0.42, 0.08), "color": Color("#5A3A24")},
		{"pos": Vector3(-0.55, 0.22, 0.28), "size": Vector3(0.08, 0.42, 0.08), "color": Color("#5A3A24")},
		{"pos": Vector3(0.55, 0.22, 0.28), "size": Vector3(0.08, 0.42, 0.08), "color": Color("#5A3A24")},
		{"pos": Vector3(0.25, 0.5, 0.0), "size": Vector3(0.28, 0.08, 0.22), "color": Color("#E9E0D1")},
	])
	# Armchair near the right window (faces -X).
	_furniture_body(region, owner, "Armchair", 2.6, 1.0, 0.86, 0.86, 0.9, [
		{"pos": Vector3(0.0, 0.45, 0.0), "size": Vector3(0.74, 0.1, 0.84), "color": Color("#8C4C46")},
		{"pos": Vector3(0.32, 0.7, 0.0), "size": Vector3(0.16, 0.5, 0.86), "color": Color("#743D39")},
		{"pos": Vector3(0.0, 0.6, -0.36), "size": Vector3(0.86, 0.3, 0.14), "color": Color("#743D39")},
		{"pos": Vector3(0.0, 0.6, 0.36), "size": Vector3(0.86, 0.3, 0.14), "color": Color("#743D39")},
	])
	# TV console + TV on the left wall.
	_furniture_body(region, owner, "TVConsole", -3.18, 0.2, 0.55, 1.5, 0.55, [
		{"pos": Vector3(0.0, 0.47, 0.0), "size": Vector3(0.55, 0.08, 1.5), "color": Color("#4A3525")},
		{"pos": Vector3(0.0, 0.25, 0.0), "size": Vector3(0.45, 0.4, 1.35), "color": Color("#3A2A1F")},
	])
	_static_box(region, owner, "TV_Screen", Vector3(-3.43, 1.35, 0.2), Vector3(0.07, 0.78, 1.35), Color("#141A20"))
	# Sideboard near the door.
	_furniture_body(region, owner, "Sideboard", -3.2, 2.05, 0.45, 0.85, 0.82, [
		{"pos": Vector3(0.0, 0.4, 0.0), "size": Vector3(0.45, 0.72, 0.85), "color": Color("#6A4A32")},
		{"pos": Vector3(0.0, 0.79, 0.0), "size": Vector3(0.5, 0.05, 0.9), "color": Color("#8A6243")},
	])

	var anchors := [
		_anchor("door_entrance", "Living Room Entrance", "doorway", [-2.2, 0.0, 2.25], [0.0, 0.0, -1.0], ["enter", "exit", "walk_to", "stand"]),
		_anchor("wall_right_lean", "Right Wall by the Window", "lean_surface", [3.14, 0.0, -0.8], [-1.0, 0.0, 0.0], ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"], {"contact_offset": 0.36}),
		_anchor("sofa_seat_a", "Sofa Seat A", "sit", [0.0, 0.0, -0.95], [0.0, 0.0, 1.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("armchair_seat_a", "Armchair Seat", "sit", [1.75, 0.0, 1.0], [-1.0, 0.0, 0.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("stand_center", "Center Living Room", "stand", [0.4, 0.0, 1.1], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("stand_tv", "In Front of the TV", "stand", [-2.35, 0.0, 0.2], [-1.0, 0.0, 0.0], STAND_ACTIONS),
		_anchor("stand_window", "Corner by the Window", "stand", [2.25, 0.0, -2.05], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("look_window", "Back Window", "look_target", [1.8, 1.6, -d * 0.5 + 0.09], [0.0, 0.0, -1.0], ["look_at"]),
		_anchor("look_tv", "Television Screen", "look_target", [-3.39, 1.35, 0.2], [-1.0, 0.0, 0.0], ["look_at"]),
	]
	_save_location("living_room", "loc_living_room_01", "Living Room", scene, anchors)


# ── 3. City Alley ────────────────────────────────────────────────────────

func _build_city_alley() -> void:
	var scene := _new_location_scene("city_alley")
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	var w := 5.0
	var d := 10.0
	var h := 4.2
	_room_shell(scene, w, d, h, Color("#484D53"), Color("#8B5040"), Color("#333941"))
	_door_front(scene, 0.0, d, Color("#3A464F"), Color("#222B31"))
	# Add brick bands and roof beams for a stylised covered alley.
	for i in range(4):
		_static_box(region, owner, "RoofBeam_%d" % i, Vector3(0, h - 0.1, -3.4 + float(i) * 2.25), Vector3(w, 0.16, 0.22), Color("#2A2F35"), true, false)
	_static_box(region, owner, "AlleyGraffiti_Mural", Vector3(-w * 0.5 + 0.055, 2.1, 1.8), Vector3(0.03, 1.2, 2.4), Color("#D86A4A"), true, false)
	_static_box(region, owner, "AlleyGraffiti_Swirl", Vector3(-w * 0.5 + 0.07, 2.3, 1.3), Vector3(0.02, 0.55, 1.1), Color("#E7C35B"), true, false)
	_static_box(region, owner, "NeonSign", Vector3(w * 0.5 - 0.055, 2.35, -0.5), Vector3(0.06, 0.5, 1.15), Color("#E0577D"))
	_static_box(region, owner, "NeonSign_Core", Vector3(w * 0.5 - 0.09, 2.35, -0.5), Vector3(0.02, 0.25, 0.82), Color("#FFD2E0"), true, false)
	_window_side(scene, "AlleyWindow", 1, 2.9, 2.1, 1.2, 1.0, w, Color("#2C3339"))

	# Dumpster / bins against left wall.
	_furniture_body(region, owner, "Dumpster", -1.75, 2.9, 0.95, 1.35, 1.15, [
		{"pos": Vector3(0.0, 0.52, 0.0), "size": Vector3(0.95, 0.95, 1.35), "color": Color("#3D6048")},
		{"pos": Vector3(0.0, 1.03, 0.0), "size": Vector3(1.0, 0.12, 1.4), "color": Color("#2C4735")},
		{"pos": Vector3(0.44, 0.72, -0.45), "size": Vector3(0.06, 0.35, 0.38), "color": Color("#243B2C")},
	])
	# Wooden bench on the right, facing -X.
	_furniture_body(region, owner, "AlleyBench", 1.95, -1.65, 0.55, 1.3, 0.9, [
		{"pos": Vector3(0.0, 0.44, 0.0), "size": Vector3(0.55, 0.07, 1.3), "color": Color("#7B5638")},
		{"pos": Vector3(0.24, 0.7, 0.0), "size": Vector3(0.08, 0.55, 1.3), "color": Color("#5D3F28")},
		{"pos": Vector3(-0.18, 0.21, -0.52), "size": Vector3(0.08, 0.42, 0.1), "color": Color("#3D3A37")},
		{"pos": Vector3(-0.18, 0.21, 0.52), "size": Vector3(0.08, 0.42, 0.1), "color": Color("#3D3A37")},
		{"pos": Vector3(0.18, 0.21, -0.52), "size": Vector3(0.08, 0.42, 0.1), "color": Color("#3D3A37")},
		{"pos": Vector3(0.18, 0.21, 0.52), "size": Vector3(0.08, 0.42, 0.1), "color": Color("#3D3A37")},
	])
	# Crate / stoop on the left, facing +X.
	_furniture_body(region, owner, "AlleyCrate", -1.95, -2.45, 0.65, 0.8, 0.9, [
		{"pos": Vector3(0.0, 0.45, 0.0), "size": Vector3(0.65, 0.9, 0.8), "color": Color("#5A4B3C")},
		{"pos": Vector3(0.0, 0.93, 0.0), "size": Vector3(0.7, 0.08, 0.85), "color": Color("#755F49")},
	])
	_furniture_body(region, owner, "Planter", 1.95, 3.5, 0.65, 0.75, 0.7, [
		{"pos": Vector3(0.0, 0.25, 0.0), "size": Vector3(0.65, 0.5, 0.75), "color": Color("#6D5A4A")},
		{"pos": Vector3(0.0, 0.66, 0.0), "size": Vector3(0.45, 0.3, 0.55), "color": Color("#3C6847")},
	])
	_static_box(region, owner, "StreetLamp", Vector3(0.0, 2.1, 1.5), Vector3(0.08, 4.2, 0.08), Color("#3A3E42"), true, false)

	var anchors := [
		_anchor("alley_door", "Alley Entrance Door", "doorway", [0.0, 0.0, 4.35], [0.0, 0.0, -1.0], ["enter", "exit", "walk_to", "stand"]),
		_anchor("wall_brick_lean", "Brick Wall by the Mural", "lean_surface", [-2.14, 0.0, -0.5], [1.0, 0.0, 0.0], ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"], {"contact_offset": 0.36}),
		_anchor("wall_right_lean", "Right Brick Wall", "lean_surface", [2.14, 0.0, 1.4], [-1.0, 0.0, 0.0], ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"], {"contact_offset": 0.36}),
		_anchor("bench_seat_a", "Alley Bench Seat", "sit", [1.1, 0.0, -1.65], [-1.0, 0.0, 0.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("stoop_seat_a", "Crate Seat", "sit", [-1.1, 0.0, -2.45], [1.0, 0.0, 0.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("stand_center", "Alley Center", "stand", [0.0, 0.0, 0.8], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("stand_front", "Front Standing Spot", "stand", [0.9, 0.0, 3.0], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("stand_back", "Back Alley Spot", "stand", [-0.6, 0.0, -3.6], [0.0, 0.0, 1.0], STAND_ACTIONS),
		_anchor("look_mural", "Alley Mural", "look_target", [-w * 0.5 + 0.085, 2.0, 1.8], [-1.0, 0.0, 0.0], ["look_at"]),
		_anchor("look_neon", "Neon Sign", "look_target", [w * 0.5 - 0.09, 2.35, -0.5], [1.0, 0.0, 0.0], ["look_at"]),
	]
	_save_location("city_alley", "loc_city_alley_01", "City Alley", scene, anchors)


# ── 4. Office ────────────────────────────────────────────────────────────

func _build_office() -> void:
	var scene := _new_location_scene("office")
	var region: NavigationRegion3D = scene["region"]
	var owner: Node = scene["root"]
	var w := 8.0
	var d := 6.0
	var h := 3.0
	_room_shell(scene, w, d, h, Color("#47535E"), Color("#B9C2CA"), Color("#E3E7EA"))
	_door_front(scene, -2.7, d, Color("#6B4E35"), Color("#3F3B38"))
	_window_back(scene, "BackWindow_A", -1.5, 1.65, d, 1.7, 1.2, Color("#53616C"))
	_window_back(scene, "BackWindow_B", 1.7, 1.65, d, 1.7, 1.2, Color("#53616C"))
	# Whiteboard on the left wall.
	_furniture_body(region, owner, "Whiteboard", -3.93, 0.3, 0.08, 1.8, 1.35, [
		{"pos": Vector3(0.06, 0.82, 0.0), "size": Vector3(0.08, 0.92, 1.8), "color": Color("#F0F2F3")},
		{"pos": Vector3(0.11, 0.82, 0.4), "size": Vector3(0.02, 0.55, 0.45), "color": Color("#5A8FCC")},
		{"pos": Vector3(0.11, 0.82, -0.35), "size": Vector3(0.02, 0.35, 0.4), "color": Color("#D46A5F")},
	])
	# Desk A (left) and desk B (right), with chairs facing -Z.
	for desk in [
		{"name": "Desk_A", "x": -1.5, "z": -1.9, "accent": Color("#6E8BA6")},
		{"name": "Desk_B", "x": 1.7, "z": -1.9, "accent": Color("#7A9A7C")},
	]:
		_furniture_body(region, owner, desk["name"], float(desk["x"]), float(desk["z"]), 2.0, 1.0, 0.76, [
			{"pos": Vector3(0.0, 0.72, 0.0), "size": Vector3(2.0, 0.08, 1.0), "color": Color("#D7C4A6")},
			{"pos": Vector3(-0.9, 0.36, -0.42), "size": Vector3(0.08, 0.68, 0.08), "color": Color("#6D6F70")},
			{"pos": Vector3(0.9, 0.36, -0.42), "size": Vector3(0.08, 0.68, 0.08), "color": Color("#6D6F70")},
			{"pos": Vector3(-0.9, 0.36, 0.42), "size": Vector3(0.08, 0.68, 0.08), "color": Color("#6D6F70")},
			{"pos": Vector3(0.9, 0.36, 0.42), "size": Vector3(0.08, 0.68, 0.08), "color": Color("#6D6F70")},
			{"pos": Vector3(0.0, 0.42, -0.38), "size": Vector3(1.0, 0.28, 0.12), "color": Color("#5D646A")},
			{"pos": Vector3(0.55, 0.78, -0.1), "size": Vector3(0.55, 0.36, 0.06), "color": Color("#1D242B")},
			{"pos": Vector3(0.2, 0.77, 0.18), "size": Vector3(0.38, 0.04, 0.16), "color": Color("#333B43")},
			{"pos": Vector3(-0.4, 0.76, 0.1), "size": Vector3(0.28, 0.02, 0.2), "color": desk["accent"]},
		])
	var chair_offsets := [
		{"name": "DeskChair_A", "x": -1.5, "z": -0.25},
		{"name": "DeskChair_B", "x": 1.7, "z": -0.25},
	]
	for ch in chair_offsets:
		_furniture_body(region, owner, ch["name"], float(ch["x"]), float(ch["z"]), 0.5, 0.5, 0.96, [
			{"pos": Vector3(0.0, 0.47, 0.0), "size": Vector3(0.48, 0.08, 0.48), "color": Color("#344657")},
			{"pos": Vector3(0.0, 0.74, 0.22), "size": Vector3(0.46, 0.5, 0.07), "color": Color("#2A3948")},
			{"pos": Vector3(0.0, 0.2, 0.0), "size": Vector3(0.12, 0.4, 0.12), "color": Color("#1F2832")},
			{"pos": Vector3(0.0, 0.04, 0.0), "size": Vector3(0.46, 0.08, 0.46), "color": Color("#1F2832")},
		])
	# Bookshelf and filing cabinet on the side walls.
	_furniture_body(region, owner, "Bookshelf", -3.55, 2.05, 0.6, 1.35, 2.05, [
		{"pos": Vector3(0.0, 1.02, 0.0), "size": Vector3(0.6, 2.0, 1.35), "color": Color("#5D4633")},
		{"pos": Vector3(0.24, 0.55, 0.0), "size": Vector3(0.08, 0.45, 1.1), "color": Color("#8C6B4B")},
		{"pos": Vector3(0.24, 1.05, 0.0), "size": Vector3(0.08, 0.45, 1.1), "color": Color("#8C6B4B")},
		{"pos": Vector3(0.24, 1.55, 0.0), "size": Vector3(0.08, 0.45, 1.1), "color": Color("#8C6B4B")},
	])
	_furniture_body(region, owner, "FilingCabinet", 3.7, 2.25, 0.55, 0.95, 1.25, [
		{"pos": Vector3(0.0, 0.63, 0.0), "size": Vector3(0.55, 1.2, 0.95), "color": Color("#7A858E")},
		{"pos": Vector3(-0.2, 0.85, 0.0), "size": Vector3(0.05, 0.12, 0.35), "color": Color("#4C555D")},
		{"pos": Vector3(-0.2, 0.52, 0.0), "size": Vector3(0.05, 0.12, 0.35), "color": Color("#4C555D")},
		{"pos": Vector3(-0.2, 0.19, 0.0), "size": Vector3(0.05, 0.12, 0.35), "color": Color("#4C555D")},
	])
	# Water cooler in front corner.
	_furniture_body(region, owner, "WaterCooler", 3.35, 2.55, 0.45, 0.45, 1.2, [
		{"pos": Vector3(0.0, 0.55, 0.0), "size": Vector3(0.42, 1.0, 0.42), "color": Color("#D8DEE2")},
		{"pos": Vector3(0.0, 1.16, 0.0), "size": Vector3(0.34, 0.32, 0.34), "color": Color("#8FBDD8")},
	])

	var anchors := [
		_anchor("office_door", "Office Entrance", "doorway", [-2.7, 0.0, 2.35], [0.0, 0.0, -1.0], ["enter", "exit", "walk_to", "stand"]),
		_anchor("wall_side_lean", "Right Wall by the Window", "lean_surface", [3.64, 0.0, 0.3], [-1.0, 0.0, 0.0], ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"], {"contact_offset": 0.36}),
		_anchor("desk_chair_a", "Desk A Chair", "sit", [-1.5, 0.0, -0.95], [0.0, 0.0, -1.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("desk_chair_b", "Desk B Chair", "sit", [1.7, 0.0, -0.95], [0.0, 0.0, -1.0], ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"], {"seat_height": 0.46}),
		_anchor("stand_center", "Center Office", "stand", [0.0, 0.0, 0.7], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("stand_whiteboard", "Whiteboard Standing Spot", "stand", [-2.7, 0.0, 0.3], [1.0, 0.0, 0.0], STAND_ACTIONS),
		_anchor("stand_window", "Window Standing Spot", "stand", [0.0, 0.0, -0.65], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("stand_door", "Door Standing Spot", "stand", [0.7, 0.0, 2.0], [0.0, 0.0, -1.0], STAND_ACTIONS),
		_anchor("look_whiteboard", "Whiteboard", "look_target", [-3.84, 1.7, 0.3], [-1.0, 0.0, 0.0], ["look_at"]),
		_anchor("look_window", "Back Office Window", "look_target", [0.1, 1.65, -d * 0.5 + 0.09], [0.0, 0.0, -1.0], ["look_at"]),
	]
	_save_location("office", "loc_office_01", "Office", scene, anchors)

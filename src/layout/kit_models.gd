class_name KitModels
extends RefCounted
## In-house CC0 procedural starter kit (Phase 4).
## Every model is built from primitives, faces -Z at rotation 0 and has its
## footprint centred on the origin with the lowest vertex at y=0.

const STYLE := "stylized"
const LICENSE := "CC0-1.0"
const SOURCE := "procedural, max-animation-maker"

const DEFINITIONS := {
	"table_wood": {
		"name": "Wooden Table", "category": "tables",
		"tags": ["table", "wood", "dining", "desk", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 0.75}],
	},
	"desk_wood": {
		"name": "Wooden Desk", "category": "tables",
		"tags": ["desk", "wood", "office", "table", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 0.78}],
	},
	"chair_simple": {
		"name": "Simple Chair", "category": "seating",
		"tags": ["chair", "wood", "seat", "stylized"],
		"anchors": [{"kind": "sit", "seat_height": 0.46}],
	},
	"chair_office": {
		"name": "Office Chair", "category": "seating",
		"tags": ["chair", "office", "swivel", "seat", "stylized"],
		"anchors": [{"kind": "sit", "seat_height": 0.47}],
	},
	"stool": {
		"name": "Stool", "category": "seating",
		"tags": ["stool", "seat", "bar", "stylized"],
		"anchors": [{"kind": "sit", "seat_height": 0.45}],
	},
	"sofa": {
		"name": "Sofa", "category": "seating",
		"tags": ["sofa", "couch", "seat", "lounge", "stylized"],
		"anchors": [{"kind": "sit", "seat_height": 0.45}],
	},
	"bookshelf": {
		"name": "Bookshelf", "category": "storage",
		"tags": ["bookshelf", "books", "shelf", "storage", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 1.35}],
	},
	"shelf_unit": {
		"name": "Shelf Unit", "category": "storage",
		"tags": ["shelf", "storage", "unit", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 1.15}],
	},
	"cabinet": {
		"name": "Cabinet", "category": "storage",
		"tags": ["cabinet", "cupboard", "storage", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 1.0}],
	},
	"lamp_floor": {
		"name": "Floor Lamp", "category": "lighting",
		"tags": ["lamp", "floor", "light", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 1.45}],
	},
	"lamp_table": {
		"name": "Table Lamp", "category": "lighting",
		"tags": ["lamp", "table", "light", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 0.5}],
	},
	"rug_rect": {
		"name": "Rectangular Rug", "category": "decor",
		"tags": ["rug", "carpet", "floor", "decor", "stylized"],
		"anchors": [],
	},
	"plant_pot": {
		"name": "Potted Plant", "category": "decor",
		"tags": ["plant", "pot", "green", "decor", "stylized"],
		"anchors": [{"kind": "look_target", "look_height": 0.8}],
	},
	"crate": {
		"name": "Wooden Crate", "category": "storage",
		"tags": ["crate", "box", "wood", "storage", "stylized"],
		"anchors": [],
	},
}

static var _materials: Dictionary = {}


static func get_asset_ids() -> Array:
	var ids: Array = DEFINITIONS.keys()
	ids.sort()
	return ids


static func get_definition(asset_id: String) -> Dictionary:
	return (DEFINITIONS.get(asset_id, {}) as Dictionary).duplicate(true)


static func build_prop(asset_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Kit_%s" % asset_id
	root.set_meta("asset_id", asset_id)
	var known := DEFINITIONS.has(asset_id)
	match asset_id:
		"table_wood":
			_build_table(root, false)
		"desk_wood":
			_build_table(root, true)
		"chair_simple":
			_build_chair_simple(root)
		"chair_office":
			_build_chair_office(root)
		"stool":
			_build_stool(root)
		"sofa":
			_build_sofa(root)
		"bookshelf":
			_build_bookshelf(root)
		"shelf_unit":
			_build_shelf_unit(root)
		"cabinet":
			_build_cabinet(root)
		"lamp_floor":
			_build_lamp(root, true)
		"lamp_table":
			_build_lamp(root, false)
		"rug_rect":
			_add_box(root, "Rug", Vector3(0.0, 0.01, 0.0), Vector3(2.0, 0.02, 1.2), Color("#8B3A3A"))
			_add_box(root, "RugBorderA", Vector3(0.0, 0.022, 0.51), Vector3(1.84, 0.004, 0.08), Color("#D2A24C"))
			_add_box(root, "RugBorderB", Vector3(0.0, 0.022, -0.51), Vector3(1.84, 0.004, 0.08), Color("#D2A24C"))
		"plant_pot":
			_build_plant(root)
		"crate":
			_build_crate(root)
		_:
			_add_box(root, "Placeholder", Vector3(0.0, 0.25, 0.0), Vector3(0.5, 0.5, 0.5), Color("#8C8C8C"))
			root.set_meta("placeholder", true)
	var bounds := _compute_aabb(root)
	_normalise(root, bounds)
	root.set_meta("known", known)
	return root


static func _build_table(root: Node3D, desk: bool) -> void:
	var top_size := Vector3(1.4, 0.06, 0.7 if desk else 0.8)
	_add_box(root, "Top", Vector3(0.0, 0.72, 0.0), top_size, Color("#8B5A36"))
	for x in [-0.6, 0.6]:
		for z in [-0.27 if desk else -0.32, 0.27 if desk else 0.32]:
			_add_box(root, "Leg_%s_%s" % [str(x), str(z)], Vector3(x, 0.345, z), Vector3(0.08, 0.69, 0.08), Color("#5F3B24"))
	if desk:
		_add_box(root, "Drawer", Vector3(0.35, 0.55, -0.08), Vector3(0.45, 0.22, 0.5), Color("#76502F"))
		_add_box(root, "DrawerPull", Vector3(0.35, 0.55, -0.34), Vector3(0.16, 0.035, 0.025), Color("#D2A24C"))
		_add_box(root, "DeskPad", Vector3(-0.25, 0.755, 0.05), Vector3(0.55, 0.01, 0.35), Color("#334B44"))
	else:
		_add_box(root, "Runner", Vector3(0.0, 0.753, 0.0), Vector3(1.0, 0.006, 0.32), Color("#D9C7A6"))


static func _build_chair_simple(root: Node3D) -> void:
	_add_box(root, "Seat", Vector3(0.0, 0.42, 0.0), Vector3(0.45, 0.06, 0.44), Color("#A35B38"))
	_add_box(root, "Backrest", Vector3(0.0, 0.675, 0.19), Vector3(0.45, 0.45, 0.055), Color("#7E4228"))
	for x in [-0.18, 0.18]:
		for z in [-0.18, 0.18]:
			_add_box(root, "Leg_%s_%s" % [str(x), str(z)], Vector3(x, 0.21, z), Vector3(0.055, 0.42, 0.055), Color("#54301F"))


static func _build_chair_office(root: Node3D) -> void:
	_add_cylinder(root, "Base", Vector3(0.0, 0.035, 0.0), 0.27, 0.27, 0.07, Color("#252D36"), 20)
	_add_cylinder(root, "Post", Vector3(0.0, 0.28, 0.0), 0.035, 0.035, 0.44, Color("#6E7B86"), 12)
	_add_box(root, "Seat", Vector3(0.0, 0.52, 0.0), Vector3(0.52, 0.09, 0.52), Color("#344657"))
	_add_box(root, "Backrest", Vector3(0.0, 0.77, 0.22), Vector3(0.5, 0.44, 0.07), Color("#2A3948"))
	_add_box(root, "ArmrestL", Vector3(-0.275, 0.66, 0.0), Vector3(0.06, 0.05, 0.34), Color("#1F2832"))
	_add_box(root, "ArmrestR", Vector3(0.275, 0.66, 0.0), Vector3(0.06, 0.05, 0.34), Color("#1F2832"))


static func _build_stool(root: Node3D) -> void:
	_add_cylinder(root, "Seat", Vector3(0.0, 0.42, 0.0), 0.2, 0.2, 0.06, Color("#A35B38"), 20)
	_add_cylinder(root, "Post", Vector3(0.0, 0.2, 0.0), 0.035, 0.045, 0.4, Color("#6B442B"), 12)
	_add_cylinder(root, "FootRing", Vector3(0.0, 0.18, 0.0), 0.15, 0.15, 0.025, Color("#C69B5A"), 20)
	_add_cylinder(root, "Base", Vector3(0.0, 0.025, 0.0), 0.18, 0.18, 0.05, Color("#4F3324"), 20)


static func _build_sofa(root: Node3D) -> void:
	_add_box(root, "Base", Vector3(0.0, 0.17, 0.0), Vector3(1.8, 0.34, 0.8), Color("#3F5F78"))
	_add_box(root, "Seat", Vector3(0.0, 0.4, -0.06), Vector3(1.66, 0.14, 0.62), Color("#527D99"))
	_add_box(root, "Back", Vector3(0.0, 0.64, 0.31), Vector3(1.8, 0.42, 0.18), Color("#34506A"))
	_add_box(root, "ArmL", Vector3(-0.86, 0.5, 0.0), Vector3(0.08, 0.36, 0.78), Color("#34506A"))
	_add_box(root, "ArmR", Vector3(0.86, 0.5, 0.0), Vector3(0.08, 0.36, 0.78), Color("#34506A"))
	_add_box(root, "CushionL", Vector3(-0.43, 0.56, 0.18), Vector3(0.58, 0.3, 0.12), Color("#C18B4D"))
	_add_box(root, "CushionR", Vector3(0.43, 0.56, 0.18), Vector3(0.58, 0.3, 0.12), Color("#C18B4D"))


static func _build_bookshelf(root: Node3D) -> void:
	_add_box(root, "SideL", Vector3(-0.375, 0.95, 0.0), Vector3(0.05, 1.9, 0.35), Color("#5D4633"))
	_add_box(root, "SideR", Vector3(0.375, 0.95, 0.0), Vector3(0.05, 1.9, 0.35), Color("#5D4633"))
	_add_box(root, "Top", Vector3(0.0, 1.875, 0.0), Vector3(0.8, 0.05, 0.35), Color("#6F5139"))
	_add_box(root, "Bottom", Vector3(0.0, 0.025, 0.0), Vector3(0.8, 0.05, 0.35), Color("#6F5139"))
	_add_box(root, "Back", Vector3(0.0, 0.95, 0.15), Vector3(0.8, 1.85, 0.04), Color("#4C392B"))
	for y in [0.48, 0.96, 1.44]:
		_add_box(root, "Shelf_%s" % str(y), Vector3(0.0, y, 0.0), Vector3(0.72, 0.04, 0.32), Color("#7A5B3E"))
	var colors := [Color("#A84A3A"), Color("#446B8A"), Color("#C99B48"), Color("#4F7A5C"), Color("#75517E")]
	var indexes := 0
	for shelf_y in [0.54, 1.02, 1.5]:
		for j in range(4):
			var x := -0.27 + float(j) * 0.18
			var h := 0.24 + float((j + indexes) % 3) * 0.035
			_add_box(root, "Book_%d_%d" % [int(round(shelf_y * 10.0)), j], Vector3(x, shelf_y + h * 0.5, -0.02), Vector3(0.11, h, 0.22), colors[(j + indexes) % colors.size()])
		indexes += 1


static func _build_shelf_unit(root: Node3D) -> void:
	_add_box(root, "Back", Vector3(0.0, 0.6, 0.14), Vector3(0.9, 1.2, 0.04), Color("#6B5540"))
	for x in [-0.43, 0.43]:
		_add_box(root, "Side_%s" % str(x), Vector3(x, 0.6, 0.0), Vector3(0.04, 1.2, 0.35), Color("#5A4634"))
	for y in [0.02, 0.4, 0.8, 1.18]:
		_add_box(root, "Shelf_%s" % str(y), Vector3(0.0, y, 0.0), Vector3(0.9, 0.04, 0.35), Color("#7B6045"))
	_add_box(root, "Basket", Vector3(-0.2, 0.57, -0.02), Vector3(0.34, 0.26, 0.25), Color("#A67C52"))
	_add_box(root, "Box", Vector3(0.22, 0.56, 0.0), Vector3(0.3, 0.22, 0.24), Color("#6A8A7D"))


static func _build_cabinet(root: Node3D) -> void:
	_add_box(root, "Body", Vector3(0.0, 0.45, 0.0), Vector3(0.9, 0.9, 0.45), Color("#7A5A3D"))
	_add_box(root, "Top", Vector3(0.0, 0.94, 0.0), Vector3(0.94, 0.06, 0.49), Color("#8F6C4B"))
	_add_box(root, "DoorL", Vector3(-0.22, 0.46, -0.23), Vector3(0.4, 0.78, 0.035), Color("#674A32"))
	_add_box(root, "DoorR", Vector3(0.22, 0.46, -0.23), Vector3(0.4, 0.78, 0.035), Color("#674A32"))
	_add_cylinder(root, "KnobL", Vector3(-0.06, 0.5, -0.265), 0.022, 0.022, 0.03, Color("#D2A24C"), 10)
	_add_cylinder(root, "KnobR", Vector3(0.06, 0.5, -0.265), 0.022, 0.022, 0.03, Color("#D2A24C"), 10)


static func _build_lamp(root: Node3D, floor_lamp: bool) -> void:
	if floor_lamp:
		_add_cylinder(root, "Base", Vector3(0.0, 0.02, 0.0), 0.17, 0.17, 0.04, Color("#3D444B"), 20)
		_add_cylinder(root, "Pole", Vector3(0.0, 0.72, 0.0), 0.018, 0.018, 1.36, Color("#7A858F"), 10)
		_add_cylinder(root, "Shade", Vector3(0.0, 1.48, 0.0), 0.09, 0.18, 0.24, Color("#F2DCA6"), 20, true)
	else:
		_add_cylinder(root, "Base", Vector3(0.0, 0.02, 0.0), 0.11, 0.12, 0.04, Color("#3D444B"), 16)
		_add_cylinder(root, "Stem", Vector3(0.0, 0.21, 0.0), 0.025, 0.025, 0.34, Color("#B18A4D"), 10)
		_add_cylinder(root, "Shade", Vector3(0.0, 0.47, 0.0), 0.07, 0.15, 0.18, Color("#F2DCA6"), 18, true)


static func _build_plant(root: Node3D) -> void:
	_add_cylinder(root, "Pot", Vector3(0.0, 0.16, 0.0), 0.2, 0.16, 0.32, Color("#8A5A3B"), 18)
	_add_cylinder(root, "Soil", Vector3(0.0, 0.315, 0.0), 0.175, 0.175, 0.02, Color("#4A382A"), 18)
	_add_sphere(root, "LeavesA", Vector3(0.0, 0.56, 0.0), 0.22, 0.46, Color("#3E7048"), 14, 8)
	_add_sphere(root, "LeavesB", Vector3(0.11, 0.7, 0.03), 0.16, 0.34, Color("#4F8457"), 12, 6)
	_add_sphere(root, "LeavesC", Vector3(-0.12, 0.64, -0.02), 0.15, 0.3, Color("#35623F"), 12, 6)


static func _build_crate(root: Node3D) -> void:
	_add_box(root, "Body", Vector3(0.0, 0.275, 0.0), Vector3(0.5, 0.5, 0.5), Color("#6D5138"))
	for x in [-0.235, 0.235]:
		for z in [-0.235, 0.235]:
			_add_box(root, "Post_%s_%s" % [str(x), str(z)], Vector3(x, 0.275, z), Vector3(0.08, 0.55, 0.08), Color("#8C6A48"))
	_add_box(root, "BandTop", Vector3(0.0, 0.5, 0.0), Vector3(0.55, 0.05, 0.55), Color("#8C6A48"))
	_add_box(root, "BandBottom", Vector3(0.0, 0.03, 0.0), Vector3(0.55, 0.06, 0.55), Color("#8C6A48"))
	_add_box(root, "DiagonalA", Vector3(0.0, 0.275, -0.256), Vector3(0.52, 0.06, 0.025), Color("#7C5C3E"))
	_add_box(root, "DiagonalB", Vector3(0.0, 0.275, 0.256), Vector3(0.52, 0.06, 0.025), Color("#7C5C3E"))


static func _add_box(root: Node3D, node_name: String, center: Vector3, size: Vector3, color: Color, emissive: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color, emissive)
	instance.mesh = mesh
	instance.position = center
	root.add_child(instance)
	return instance


static func _add_cylinder(root: Node3D, node_name: String, center: Vector3, top_radius: float, bottom_radius: float, height: float, color: Color, segments: int = 16, emissive: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.material = _material(color, emissive)
	instance.mesh = mesh
	instance.position = center
	root.add_child(instance)
	return instance


static func _add_sphere(root: Node3D, node_name: String, center: Vector3, radius: float, height: float, color: Color, radial_segments: int = 12, rings: int = 6) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = radial_segments
	mesh.rings = rings
	mesh.material = _material(color, false)
	instance.mesh = mesh
	instance.position = center
	root.add_child(instance)
	return instance


static func _material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(true), "em" if emissive else "mat"]
	if _materials.has(key) and _materials[key] != null:
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.82
	if emissive:
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = 0.6
	_materials[key] = mat
	return mat


static func _compute_aabb(root: Node3D) -> AABB:
	var accum: Array = [false, AABB()]
	_accumulate_aabb(root, Transform3D.IDENTITY, accum)
	return accum[1] as AABB if bool(accum[0]) else AABB(Vector3(-0.25, 0.0, -0.25), Vector3(0.5, 0.5, 0.5))


static func _accumulate_aabb(node: Node, parent_transform: Transform3D, accum: Array) -> void:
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
		_accumulate_aabb(child, node_transform, accum)


static func _normalise(root: Node3D, bounds: AABB) -> void:
	var offset := Vector3(
		-(bounds.position.x + bounds.size.x * 0.5),
		-bounds.position.y,
		-(bounds.position.z + bounds.size.z * 0.5)
	)
	for child in root.get_children():
		if child is Node3D:
			(child as Node3D).position += offset
	root.set_meta("bounding_box", [bounds.size.x, bounds.size.y, bounds.size.z])
	root.set_meta("normalised", true)

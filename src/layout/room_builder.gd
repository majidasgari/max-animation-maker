class_name RoomBuilder
extends RefCounted
## Builds a runtime Node3D room from Layout DSL + ConstraintSolver placements.
## No .tscn file or resource import is required; the generated root contains a
## NavigationRegion3D with a freshly configured (unbaked) NavigationMesh.

const WALL_THICKNESS := 0.2
const DOOR_HEIGHT := 2.1
const WINDOW_BOTTOM := 0.9
const WINDOW_TOP := 2.1
const FRAME_THICKNESS := 0.12
const DOOR_POST_WIDTH := 0.05
const GLASS_COLOR := Color(0.58, 0.78, 0.9, 0.32)

var _serial: int = 0
var _materials: Dictionary = {}
var _region: NavigationRegion3D
var _room_size: Array = [0.0, 0.0, 0.0]
var _layout: Dictionary = {}


static func build_room(layout: Dictionary, solver_result: Dictionary) -> Dictionary:
	var builder := RoomBuilder.new()
	return builder._build_room(layout, solver_result)


func _build_room(layout: Dictionary, solver_result: Dictionary) -> Dictionary:
	if layout.is_empty():
		return {"ok": false, "error": "Layout is empty."}
	var validation := LayoutDSL.validate_layout(layout)
	if not bool(validation.get("ok", false)):
		return {"ok": false, "error": str(validation.get("error", "")), "valid_values": validation.get("valid_values", [])}
	if solver_result.is_empty() or not bool(solver_result.get("ok", false)):
		return {"ok": false, "error": "Solver result is missing or not ok.", "valid_values": []}
	var normalized := LayoutDSL.normalize_layout(layout)
	_layout = normalized
	_room_size = normalized.get("room_size", [0.0, 0.0, 0.0])
	_serial = 0
	_region = null
	var root := Node3D.new()
	root.name = "GeneratedRoom"
	root.set_meta("generated", true)
	root.set_meta("layout_style", str(normalized.get("style", "stylized")))
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion3D"
	root.add_child(region)
	region.navigation_mesh = _make_navigation_mesh()
	_region = region

	var colors := {
		"floor": LayoutDSL.parse_color(normalized.get("floor_color", LayoutDSL.DEFAULT_FLOOR_COLOR), Color("#6B4A32")),
		"wall": LayoutDSL.parse_color(normalized.get("wall_color", LayoutDSL.DEFAULT_WALL_COLOR), Color("#D9D2C6")),
		"ceiling": LayoutDSL.parse_color(normalized.get("ceiling_color", LayoutDSL.DEFAULT_CEILING_COLOR), Color("#EDE8DF")),
	}
	_build_shell(colors)
	_build_walls(colors)
	var placements: Array = solver_result.get("placements", []) if solver_result.get("placements", []) is Array else []
	for i in range(placements.size()):
		if placements[i] is Dictionary:
			_build_prop(placements[i], i)
	return {"ok": true, "root": root, "error": ""}


func _make_navigation_mesh() -> NavigationMesh:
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
	return navmesh


func _build_shell(colors: Dictionary) -> void:
	var width := float(_room_size[0])
	var height := float(_room_size[1])
	var depth := float(_room_size[2])
	_add_static_box("Floor", Vector3(0.0, -0.1, 0.0), Vector3(width, 0.2, depth), colors["floor"])
	_add_static_box("Ceiling", Vector3(0.0, height + 0.08, 0.0), Vector3(width + 0.4, 0.16, depth + 0.4), colors["ceiling"])


func _build_walls(colors: Dictionary) -> void:
	var width := float(_room_size[0])
	var height := float(_room_size[1])
	var depth := float(_room_size[2])
	for wall in ["north", "south", "west", "east"]:
		var wall_length := width if wall == "north" or wall == "south" else depth
		var openings: Array = _wall_openings(wall)
		openings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("start", 0.0)) < float(b.get("start", 0.0)))
		var cursor := 0.0
		for opening in openings:
			var start := clampf(float(opening.get("start", 0.0)), 0.0, wall_length)
			var end := clampf(float(opening.get("end", 0.0)), 0.0, wall_length)
			if start > cursor + 0.001:
				_add_wall_slab(wall, cursor, start, 0.0, height, colors["wall"])
			if str(opening.get("kind", "")) == "door":
				_add_wall_slab(wall, start, end, DOOR_HEIGHT, height, colors["wall"])
				_add_door_frame(wall, opening)
			else:
				_add_wall_slab(wall, start, end, 0.0, WINDOW_BOTTOM, colors["wall"])
				_add_wall_slab(wall, start, end, WINDOW_TOP, height, colors["wall"])
				_add_window_frame(wall, opening)
			cursor = maxf(cursor, end)
		if cursor < wall_length - 0.001:
			_add_wall_slab(wall, cursor, wall_length, 0.0, height, colors["wall"])


func _wall_openings(wall: String) -> Array:
	var out: Array = []
	for tag in ["doors", "windows"]:
		var entries: Array = _layout.get(tag, []) if _layout.get(tag, []) is Array else []
		for entry_variant in entries:
			if not (entry_variant is Dictionary):
				continue
			var entry: Dictionary = entry_variant
			if str(entry.get("wall", "")).strip_edges().to_lower() != wall:
				continue
			var wall_length := float(_room_size[0]) if wall == "north" or wall == "south" else float(_room_size[2])
			var center := float(entry.get("offset", 0.5)) * wall_length
			var default_width := LayoutDSL.DEFAULT_DOOR_WIDTH if tag == "doors" else LayoutDSL.DEFAULT_WINDOW_WIDTH
			var width := float(entry.get("width", default_width))
			out.append({
				"kind": "door" if tag == "doors" else "window",
				"start": center - width * 0.5,
				"end": center + width * 0.5,
				"width": width,
			})
	return out


func _add_wall_slab(wall: String, start: float, end: float, bottom: float, top: float, color: Color) -> void:
	if end - start <= 0.001 or top - bottom <= 0.001:
		return
	var width := float(_room_size[0])
	var depth := float(_room_size[2])
	var center: Vector3
	var size: Vector3
	if wall == "north" or wall == "south":
		var z_sign := -1.0 if wall == "north" else 1.0
		center = Vector3(-width * 0.5 + (start + end) * 0.5, (bottom + top) * 0.5, z_sign * (depth * 0.5 + WALL_THICKNESS * 0.5))
		size = Vector3(end - start, top - bottom, WALL_THICKNESS)
	else:
		var x_sign := -1.0 if wall == "west" else 1.0
		center = Vector3(x_sign * (width * 0.5 + WALL_THICKNESS * 0.5), (bottom + top) * 0.5, -depth * 0.5 + (start + end) * 0.5)
		size = Vector3(WALL_THICKNESS, top - bottom, end - start)
	_add_static_box("Wall_%s_%d" % [wall, _next_serial()], center, size, color)


func _wall_point(wall: String, along: float, y: float, inside_offset: float) -> Vector3:
	var width := float(_room_size[0])
	var depth := float(_room_size[2])
	match wall:
		"north":
			return Vector3(-width * 0.5 + along, y, -depth * 0.5 + inside_offset)
		"south":
			return Vector3(-width * 0.5 + along, y, depth * 0.5 - inside_offset)
		"west":
			return Vector3(-width * 0.5 + inside_offset, y, -depth * 0.5 + along)
		"east":
			return Vector3(width * 0.5 - inside_offset, y, -depth * 0.5 + along)
	return Vector3.ZERO


func _wall_frame_size(wall: String, along: float, height: float, thickness: float) -> Vector3:
	if wall == "north" or wall == "south":
		return Vector3(along, height, thickness)
	return Vector3(thickness, height, along)


func _add_door_frame(wall: String, opening: Dictionary) -> void:
	var start := float(opening.get("start", 0.0))
	var end := float(opening.get("end", 0.0))
	var frame_color := Color("#4A3A2E")
	var post_width := DOOR_POST_WIDTH
	_add_static_box(
		"DoorFrame_%d" % _next_serial(),
		_wall_point(wall, start + post_width * 0.5, DOOR_HEIGHT * 0.5, 0.015),
		_wall_frame_size(wall, post_width, DOOR_HEIGHT, FRAME_THICKNESS),
		frame_color
	)
	_add_static_box(
		"DoorFrame_%d" % _next_serial(),
		_wall_point(wall, end - post_width * 0.5, DOOR_HEIGHT * 0.5, 0.015),
		_wall_frame_size(wall, post_width, DOOR_HEIGHT, FRAME_THICKNESS),
		frame_color
	)
	_add_static_box(
		"DoorFrame_%d" % _next_serial(),
		_wall_point(wall, (start + end) * 0.5, DOOR_HEIGHT + 0.04, 0.015),
		_wall_frame_size(wall, end - start, 0.08, FRAME_THICKNESS),
		frame_color
	)


func _add_window_frame(wall: String, opening: Dictionary) -> void:
	var start := float(opening.get("start", 0.0))
	var end := float(opening.get("end", 0.0))
	var frame_color := Color("#D4CEC2")
	var frame_width := 0.06
	var window_height := WINDOW_TOP - WINDOW_BOTTOM
	var center_y := (WINDOW_TOP + WINDOW_BOTTOM) * 0.5
	_add_static_box(
		"WindowFrame_%d" % _next_serial(),
		_wall_point(wall, start + frame_width * 0.5, center_y, 0.02),
		_wall_frame_size(wall, frame_width, window_height, FRAME_THICKNESS),
		frame_color
	)
	_add_static_box(
		"WindowFrame_%d" % _next_serial(),
		_wall_point(wall, end - frame_width * 0.5, center_y, 0.02),
		_wall_frame_size(wall, frame_width, window_height, FRAME_THICKNESS),
		frame_color
	)
	_add_static_box(
		"WindowFrame_%d" % _next_serial(),
		_wall_point(wall, (start + end) * 0.5, WINDOW_BOTTOM + frame_width * 0.5, 0.02),
		_wall_frame_size(wall, end - start, frame_width, FRAME_THICKNESS),
		frame_color
	)
	_add_static_box(
		"WindowFrame_%d" % _next_serial(),
		_wall_point(wall, (start + end) * 0.5, WINDOW_TOP - frame_width * 0.5, 0.02),
		_wall_frame_size(wall, end - start, frame_width, FRAME_THICKNESS),
		frame_color
	)
	_add_static_box(
		"WindowMullion_%d" % _next_serial(),
		_wall_point(wall, (start + end) * 0.5, center_y, 0.02),
		_wall_frame_size(wall, 0.045, window_height - frame_width * 2.0, FRAME_THICKNESS * 0.8),
		frame_color
	)
	var glass_width := maxf(end - start - frame_width * 2.2, 0.05)
	var glass_height := maxf(window_height - frame_width * 2.2, 0.05)
	_add_visual_box(
		"WindowGlass_%d" % _next_serial(),
		_wall_point(wall, (start + end) * 0.5, center_y, 0.01),
		_wall_frame_size(wall, glass_width, glass_height, 0.025),
		GLASS_COLOR
	)


func _build_prop(placement: Dictionary, index: int) -> void:
	var asset := str(placement.get("asset", ""))
	var prop_id := str(placement.get("id", "prop_%d" % (index + 1)))
	var box := _placement_box(placement)
	var position_value: Array = placement.get("position", [0.0, 0.0]) if placement.get("position", []) is Array else [0.0, 0.0]
	var body := StaticBody3D.new()
	body.name = "Prop_%s" % prop_id
	body.position = Vector3(float(position_value[0]), 0.0, float(position_value[1]))
	body.rotation.y = -deg_to_rad(float(placement.get("rotation_deg", 0.0)))
	body.set_meta("asset_id", asset)
	body.set_meta("prop_id", prop_id)
	_region.add_child(body)
	var collider := CollisionShape3D.new()
	collider.name = "PropShape"
	var shape := BoxShape3D.new()
	shape.size = box
	collider.shape = shape
	collider.position = Vector3(0.0, box.y * 0.5, 0.0)
	body.add_child(collider)
	var visual := _make_prop_visual(asset, placement, box)
	if visual != null:
		visual.name = "Visual"
		body.add_child(visual)


func _make_prop_visual(asset: String, placement: Dictionary, box: Vector3) -> Node3D:
	if KitModels.DEFINITIONS.has(asset):
		return KitModels.build_prop(asset)
	var path := str(placement.get("path", ""))
	if not path.is_empty():
		var loaded := _load_external_model(path)
		if loaded != null:
			return loaded
	return _placeholder_box(box)


func _load_external_model(path: String) -> Node3D:
	var extension := path.get_extension().to_lower()
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var resource: Resource = load(path)
		if resource is PackedScene:
			var instance := (resource as PackedScene).instantiate()
			if instance is Node3D:
				return instance as Node3D
			if instance != null:
				instance.free()
		return null
	if (extension == "glb" or extension == "gltf") and FileAccess.file_exists(path):
		var absolute := ProjectSettings.globalize_path(path)
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var error := document.append_from_file(absolute, state)
		if error != OK:
			return null
		var scene := document.generate_scene(state)
		if scene is Node3D:
			return scene as Node3D
		if scene != null:
			scene.free()
	return null


func _placeholder_box(box: Vector3) -> Node3D:
	var root := Node3D.new()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "PlaceholderMesh"
	var mesh := BoxMesh.new()
	mesh.size = box
	mesh.material = _mat(Color("#8C8C8C"))
	mesh_instance.mesh = mesh
	mesh_instance.position = Vector3(0.0, box.y * 0.5, 0.0)
	root.add_child(mesh_instance)
	return root


func _placement_box(placement: Dictionary) -> Vector3:
	var box_value: Variant = placement.get("bounding_box", null)
	if box_value is Array and (box_value as Array).size() == 3:
		return Vector3(maxf(float(box_value[0]), 0.01), maxf(float(box_value[1]), 0.01), maxf(float(box_value[2]), 0.01))
	var aabb: Variant = placement.get("aabb", null)
	if aabb is Dictionary:
		var size_value: Variant = (aabb as Dictionary).get("size", null)
		if size_value is Array and (size_value as Array).size() == 3:
			return Vector3(maxf(float(size_value[0]), 0.01), maxf(float(size_value[1]), 0.01), maxf(float(size_value[2]), 0.01))
	return Vector3(0.5, 0.5, 0.5)


func _add_static_box(node_name: String, center: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	_region.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name + "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(color)
	mesh_instance.mesh = mesh
	body.add_child(mesh_instance)
	var collider := CollisionShape3D.new()
	collider.name = node_name + "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	return body


func _add_visual_box(node_name: String, center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.position = center
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(color)
	instance.mesh = mesh
	_region.add_child(instance)
	return instance


func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html(true)
	if _materials.has(key) and _materials[key] != null:
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	if color.a < 0.99:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 0.15
	_materials[key] = material
	return material


func _next_serial() -> int:
	_serial += 1
	return _serial

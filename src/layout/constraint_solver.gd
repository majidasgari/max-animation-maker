class_name ConstraintSolver
extends RefCounted
## Pure Phase 4 spatial solver: Layout DSL + catalog metadata -> placements + anchors.
##
## The solver keeps every final placement inside the room (0.05m wall clearance),
## prevents any footprint overlap and reserves a 0.9m-wide clear corridor from
## each door to the room centre. It never mutates the layout dictionary.

const WALL_GAP := 0.05
const DOOR_CORRIDOR_WIDTH := 0.9
const DOOR_ANCHOR_INSET := 0.6
const SIT_ANCHOR_OFFSET := 0.35
const LEAN_CONTACT_OFFSET := 0.36
const LEAN_MIN_SEGMENT := 0.9
const LEAN_WALL_MARGIN := 0.15
const LEAN_PROP_MARGIN := 0.2
const STAND_MIN_WALL_CLEARANCE := 0.4
const STAND_MIN_PROP_CLEARANCE := 0.4
const STAND_MIN_SPACING := 0.5
const STAND_MAX_COUNT := 3
const STAND_ACCESS_CLEARANCE := 0.28
const NEAR_GAP := 0.08
const NEAR_SIT_GAP := 0.25
const FREE_GRID_STEP := 0.3
const RESOLVE_EPSILON := 0.0001


static func solve(layout: Dictionary, catalog_meta: Dictionary) -> Dictionary:
	var normalized := LayoutDSL.normalize_layout(layout)
	var layout_check := LayoutDSL.validate_layout(normalized)
	if not bool(layout_check.get("ok", false)):
		return _error(str(layout_check.get("error", "")), layout_check.get("valid_values", []))
	var room: Array = normalized.get("room_size", [])
	var width := float(room[0])
	var height := float(room[1])
	var depth := float(room[2])
	var layout_style := str(normalized.get("style", "")).strip_edges().to_lower()
	var props: Array = normalized.get("props", [])
	var asset_ids: Array = catalog_meta.keys()
	asset_ids.sort()

	var props_by_id: Dictionary = {}
	for prop in props:
		props_by_id[str(prop.get("id", ""))] = prop

	# Catalog metadata + style compatibility.
	for prop in props:
		var asset := str(prop.get("asset", ""))
		if not catalog_meta.has(asset) or not (catalog_meta.get(asset) is Dictionary):
			return _error("Unknown asset '%s'. Add it to the catalog first." % asset, asset_ids)
		var meta: Dictionary = catalog_meta.get(asset)
		var box_value: Variant = meta.get("bounding_box", null)
		if not (box_value is Array) or (box_value as Array).size() != 3:
			return _error("Catalog metadata for '%s' is missing bounding_box [x,y,z]." % asset, ["bounding_box"])
		for axis in range(3):
			if not _is_number((box_value as Array)[axis]) or float((box_value as Array)[axis]) <= 0.0:
				return _error("Catalog bounding_box for '%s' must contain positive numbers." % asset, ["bounding_box"])
		var asset_style := str(meta.get("style", "")).strip_edges().to_lower()
		if not layout_style.is_empty() and not asset_style.is_empty() and asset_style != layout_style:
			var matching: Array = []
			for candidate_id in asset_ids:
				var candidate_meta: Variant = catalog_meta.get(candidate_id)
				if candidate_meta is Dictionary and str(candidate_meta.get("style", "")).strip_edges().to_lower() == layout_style:
					matching.append(candidate_id)
			return _error(
				"Asset '%s' has style '%s' but the layout style is '%s'." % [asset, asset_style, layout_style],
				matching
			)

	var desired: Dictionary = _resolve_desired_poses(normalized, props_by_id, catalog_meta)
	if desired.has("error"):
		return {"ok": false, "error": str(desired.get("error", "")), "valid_values": desired.get("valid_values", [])}
	var corridors := _door_corridors(normalized)
	var order := _dependency_order(props, props_by_id)
	if order.has("error"):
		return {"ok": false, "error": str(order.get("error", "")), "valid_values": props_by_id.keys()}
	var warnings: Array[String] = []
	var placements: Array = []
	var placed_by_id: Dictionary = {}
	var dropped: Dictionary = {}
	var dropped_dependencies: Dictionary = {}

	for prop_id_variant in order.get("order", []):
		var prop_id := str(prop_id_variant)
		if not props_by_id.has(prop_id):
			continue
		var prop: Dictionary = props_by_id[prop_id]
		var meta: Dictionary = catalog_meta.get(str(prop.get("asset", "")), {})
		var pose: Dictionary = desired.get(prop_id, {})
		var drops: Array = []
		for dependency_key in ["near", "facing"]:
			if not prop.has(dependency_key):
				continue
			var dependency_value: Variant = prop.get(dependency_key)
			if not (dependency_value is String):
				continue
			var dependency_id := str(dependency_value).strip_edges()
			if dependency_id in props_by_id and dropped.has(dependency_id):
				drops.append(dependency_id)
		if not drops.is_empty():
			dropped[prop_id] = true
			dropped_dependencies[prop_id] = true
			warnings.append(
				"Prop '%s' was dropped because its reference '%s' could not be placed." % [prop_id, ", ".join(drops)]
			)
			continue
		var box := _box(meta)
		var rotation := float(pose.get("rotation", 180.0))
		var center := Vector2(float(pose.get("x", 0.0)), float(pose.get("z", 0.0)))
		if not _position_is_valid(center, rotation, box, room, placements, corridors):
			var relocated := _find_relocation(center, rotation, box, room, placements, corridors, prop)
			if relocated.is_empty():
				dropped[prop_id] = true
				warnings.append("Prop '%s' (%s) was dropped: no overlap-free space inside the room." % [prop_id, str(prop.get("asset", ""))])
				continue
			center = Vector2(float(relocated.get("x", center.x)), float(relocated.get("z", center.y)))
			warnings.append(
				"Prop '%s' (%s) was moved from (%.2f, %.2f) to (%.2f, %.2f) to prevent overlap or clear a doorway corridor." % [
					prop_id, str(prop.get("asset", "")), float(pose.get("x", 0.0)), float(pose.get("z", 0.0)),
					center.x, center.y,
				]
			)
		var placement := _make_placement(prop, meta, center, rotation)
		placements.append(placement)
		placed_by_id[prop_id] = placement

	var anchors_result := generate_anchors(normalized, placements, catalog_meta)
	var generated_anchors: Array = anchors_result.get("anchors", [])
	for warning in anchors_result.get("warnings", []):
		warnings.append(str(warning))
	if not dropped_dependencies.is_empty():
		# Dependents of dropped props may already have been skipped; nothing to do here.
		pass
	return {
		"ok": true,
		"error": "",
		"placements": placements,
		"anchors": generated_anchors,
		"warnings": warnings,
		"bounds": [width, height, depth],
		"corridors": corridors,
	}


static func generate_anchors(layout: Dictionary, placements: Array, catalog_meta: Dictionary) -> Dictionary:
	var normalized := LayoutDSL.normalize_layout(layout)
	var room: Array = normalized.get("room_size", [])
	if room.size() != 3:
		return {"anchors": [], "warnings": ["Layout room_size is invalid."]}
	var width := float(room[0])
	var depth := float(room[2])
	var used_ids: Dictionary = {}
	var anchors: Array = []
	var warnings: Array = []
	var props_by_id: Dictionary = {}
	for prop in normalized.get("props", []):
		if prop is Dictionary:
			props_by_id[str(prop.get("id", ""))] = prop

	# Doorways.
	for i in range((normalized.get("doors", []) as Array).size()):
		var door: Dictionary = normalized.get("doors", [])[i]
		var wall := str(door.get("wall", "north"))
		var offset := float(door.get("offset", 0.5))
		var point := _point_on_wall(width, depth, wall, offset)
		var inward: Array = LayoutDSL.wall_inward(wall)
		var position_value := [
			point.x + float(inward[0]) * DOOR_ANCHOR_INSET,
			0.0,
			point.y + float(inward[2]) * DOOR_ANCHOR_INSET,
		]
		_add_anchor(anchors, used_ids, {
			"id": "door_%d" % (i + 1),
			"label": "Door %d (%s wall)" % [i + 1, _wall_title(wall)],
			"kind": "doorway",
			"position": position_value,
			"forward": inward,
			"supported_actions": ["enter", "exit", "walk_to", "stand"],
		})

	# Seats and look targets carried by catalog metadata hints.
	for placement_variant in placements:
		if not (placement_variant is Dictionary):
			continue
		var placement: Dictionary = placement_variant
		var asset := str(placement.get("asset", ""))
		var meta: Dictionary = catalog_meta.get(asset, {}) if catalog_meta.get(asset, null) is Dictionary else {}
		var hints := _anchor_hints(meta)
		var prop_id := str(placement.get("id", ""))
		var center := Vector2(float((placement.get("position", [0.0, 0.0]) as Array)[0]), float((placement.get("position", [0.0, 0.0]) as Array)[1]))
		var forward_arr: Array = placement.get("forward", [0.0, 0.0, 1.0]) if placement.get("forward", null) is Array else [0.0, 0.0, 1.0]
		var forward := Vector2(float(forward_arr[0]), float(forward_arr[2]))
		if forward.length_squared() < 0.0001:
			forward = Vector2(0.0, 1.0)
		forward = forward.normalized()
		var display_name := str(meta.get("name", _humanize(asset)))
		for hint_variant in hints:
			var hint: Dictionary = hint_variant
			var kind := str(hint.get("kind", ""))
			if kind == "sit":
				var seat_height := float(hint.get("seat_height", 0.46))
				var seat_position := center + forward * SIT_ANCHOR_OFFSET
				_add_anchor(anchors, used_ids, {
					"id": "%s_sit" % prop_id,
					"label": "%s Seat" % display_name,
					"kind": "sit",
					"position": [seat_position.x, 0.0, seat_position.y],
					"forward": [forward.x, 0.0, forward.y],
					"seat_height": seat_height,
					"supported_actions": ["sit", "sit_idle", "talk_seated", "stand_up", "walk_to", "look_at"],
				})
			elif kind == "look_target":
				var look_height := float(hint.get("look_height", -1.0))
				if look_height <= 0.0:
					var box_height := float((placement.get("bounding_box", [0.5, 0.5, 0.5]) as Array)[1])
					look_height = clampf(box_height * 0.65, 0.5, 1.6)
				var look_forward := _toward_room_center(center, forward)
				_add_anchor(anchors, used_ids, {
					"id": "%s_look" % prop_id,
					"label": "Look at %s" % display_name,
					"kind": "look_target",
					"position": [center.x, look_height, center.y],
					"forward": [look_forward.x, 0.0, look_forward.y],
					"supported_actions": ["look_at"],
				})

	# Window look targets.
	for i in range((normalized.get("windows", []) as Array).size()):
		var window: Dictionary = normalized.get("windows", [])[i]
		var wall := str(window.get("wall", "north"))
		var offset := float(window.get("offset", 0.5))
		var inner_point := _point_on_wall(width, depth, wall, offset)
		var inward: Array = LayoutDSL.wall_inward(wall)
		var window_forward := Vector2(float(inward[0]), float(inward[2])).normalized()
		_add_anchor(anchors, used_ids, {
			"id": "window_%d_look" % (i + 1),
			"label": "Window %d (%s wall)" % [i + 1, _wall_title(wall)],
			"kind": "look_target",
			"position": [inner_point.x, 1.5, inner_point.y],
			"forward": [window_forward.x, 0.0, window_forward.y],
			"supported_actions": ["look_at"],
		})

	# Lean surfaces on sufficiently long free wall segments.
	var lean_count := 0
	for wall in ["north", "south", "east", "west"]:
		var segments := _free_wall_segments(normalized, placements, wall)
		var anchor_index := 0
		for segment in segments:
			var length := float(segment.get("end", 0.0)) - float(segment.get("start", 0.0))
			if length < LEAN_MIN_SEGMENT:
				continue
			anchor_index += 1
			var along := (float(segment.get("start", 0.0)) + float(segment.get("end", 0.0))) * 0.5
			var wall_length := LayoutDSL.wall_length_for(room, wall)
			var offset_ratio := along / maxf(wall_length, 0.001)
			var point := _point_on_wall(width, depth, wall, offset_ratio)
			var inward: Array = LayoutDSL.wall_inward(wall)
			_add_anchor(anchors, used_ids, {
				"id": "wall_%s_lean_%d" % [wall, anchor_index],
				"label": "%s Wall Lean Spot %d" % [_wall_title(wall), anchor_index],
				"kind": "lean_surface",
				"position": [
					point.x + float(inward[0]) * LEAN_CONTACT_OFFSET,
					0.0,
					point.y + float(inward[2]) * LEAN_CONTACT_OFFSET,
				],
				"forward": inward,
				"contact_offset": LEAN_CONTACT_OFFSET,
				"supported_actions": ["lean_back", "walk_to", "stand", "idle", "arms_crossed", "look_at"],
			})
			lean_count += 1
	if lean_count == 0:
		warnings.append("No free wall segment was long enough to generate a lean_surface anchor.")

	# Accessible standing spots.
	var stand_positions := _find_stand_positions(normalized, placements)
	if stand_positions.size() < 2:
		warnings.append("Only %d free standing spot(s) could be generated; at least two are required." % stand_positions.size())
	for i in range(stand_positions.size()):
		var point: Vector2 = stand_positions[i]
		_add_anchor(anchors, used_ids, {
			"id": "stand_%d" % (i + 1),
			"label": "Free Floor Spot %d" % (i + 1),
			"kind": "stand",
			"position": [point.x, 0.0, point.y],
			"forward": [0.0, 0.0, 1.0],
			"supported_actions": _stand_actions(),
		})
	return {"anchors": anchors, "warnings": warnings}


static func _resolve_desired_poses(layout: Dictionary, props_by_id: Dictionary, catalog_meta: Dictionary) -> Dictionary:
	var room: Array = layout.get("room_size", [])
	if room.size() != 3:
		return {"error": "Layout room_size is invalid.", "valid_values": []}
	var width := float(room[0])
	var depth := float(room[2])
	var poses: Dictionary = {}
	var remaining: Array = props_by_id.keys()
	var guard := 0
	while not remaining.is_empty():
		guard += 1
		if guard > props_by_id.size() + 2:
			break
		var progressed := false
		for id_variant in remaining.duplicate():
			var prop_id := str(id_variant)
			var prop: Dictionary = props_by_id[prop_id]
			var ready := true
			for dependency in _prop_dependencies(prop, props_by_id):
				if not poses.has(dependency):
					ready = false
					break
			if not ready:
				continue
			var pose := _desired_pose(prop, poses, catalog_meta, width, depth, props_by_id)
			poses[prop_id] = pose
			remaining.erase(prop_id)
			progressed = true
		if not progressed:
			return {
				"error": "Circular near/facing references between props: %s" % ", ".join(remaining),
				"valid_values": remaining.duplicate(),
			}
	if not remaining.is_empty():
		return {"error": "Could not resolve all prop references.", "valid_values": remaining.duplicate()}
	return poses


static func _desired_pose(
	prop: Dictionary,
	poses: Dictionary,
	catalog_meta: Dictionary,
	width: float,
	depth: float,
	props_by_id: Dictionary
) -> Dictionary:
	var asset := str(prop.get("asset", ""))
	var meta: Dictionary = catalog_meta.get(asset, {})
	var box := _box(meta)
	var against_wall := str(prop.get("against_wall", "")).strip_edges().to_lower()
	var facing_value: Variant = prop.get("facing", null)
	var facing_id := ""
	var facing_azimuth: Variant = null
	if facing_value is String:
		var facing_text := str(facing_value).strip_edges()
		if facing_text in LayoutDSL.WALLS:
			facing_azimuth = LayoutDSL.WALL_AZIMUTH[facing_text]
		elif props_by_id.has(facing_text):
			facing_id = facing_text
		elif facing_text.is_valid_float():
			facing_azimuth = float(facing_text)
	elif facing_value is int or facing_value is float:
		facing_azimuth = float(facing_value)
	var near_id := str(prop.get("near", "")).strip_edges()
	var has_position := prop.has("position")
	var explicit_rotation := prop.has("rotation_deg")
	var rotation_guess := 180.0
	if explicit_rotation:
		rotation_guess = fposmod(float(prop.get("rotation_deg", 0.0)), 360.0)
	elif facing_azimuth != null:
		rotation_guess = fposmod(float(facing_azimuth), 360.0)
	elif not against_wall.is_empty():
		rotation_guess = LayoutDSL.default_azimuth_for_wall(against_wall)

	var center := Vector2.ZERO
	var against_wall_offset := 0.5
	if has_position:
		var position_value: Array = prop.get("position", [0.0, 0.0])
		center = Vector2(float(position_value[0]), float(position_value[1]))
	elif not against_wall.is_empty():
		against_wall_offset = float(prop.get("offset", 0.5))
		center = _against_wall_center(width, depth, against_wall, against_wall_offset, rotation_guess, box)
	elif not near_id.is_empty():
		var target_pose: Dictionary = poses.get(near_id, {})
		var target_center := Vector2(float(target_pose.get("x", 0.0)), float(target_pose.get("z", 0.0)))
		var target_rotation := float(target_pose.get("rotation", 180.0))
		var target_prop: Dictionary = props_by_id.get(near_id, {})
		var target_meta: Dictionary = catalog_meta.get(str(target_prop.get("asset", "")), {})
		var target_box := _box(target_meta)
		var side := Vector2(-target_center.x, -target_center.y)
		if side.length_squared() < 0.0001:
			side = Vector2(0.0, 1.0)
		side = side.normalized()
		if facing_azimuth == null and facing_id.is_empty():
			rotation_guess = LayoutDSL.forward_to_azimuth([-side.x, 0.0, -side.y])
		var forward_world := Vector2(sin(deg_to_rad(rotation_guess)), -cos(deg_to_rad(rotation_guess)))
		if facing_azimuth == null and facing_id.is_empty():
			forward_world = -side
		var target_extents: Array = _rotated_extents(target_box, target_rotation)
		var candidate_extents: Array = _rotated_extents(box, rotation_guess)
		var target_half := Vector2(float(target_extents[0]) * 0.5, float(target_extents[1]) * 0.5)
		var candidate_half := Vector2(float(candidate_extents[0]) * 0.5, float(candidate_extents[1]) * 0.5)
		var direction_axis := forward_world if (facing_azimuth != null or explicit_rotation) else side
		if facing_id.is_empty() and facing_azimuth == null and not explicit_rotation:
			direction_axis = side
		var support_target := absf(direction_axis.x) * target_half.x + absf(direction_axis.y) * target_half.y
		var support_candidate := absf(direction_axis.x) * candidate_half.x + absf(direction_axis.y) * candidate_half.y
		var gap := NEAR_SIT_GAP if not _sit_hints(_anchor_hints(meta)).is_empty() else NEAR_GAP
		var distance := support_target + support_candidate + gap
		var perpendicular := Vector2(-direction_axis.y, direction_axis.x)
		# `offset` chooses a slot along the target's side: 0.3 and 0.7 spread chairs apart.
		var target_full_span := 2.0 * (absf(perpendicular.x) * target_half.x + absf(perpendicular.y) * target_half.y)
		var lateral := (float(prop.get("offset", 0.5)) - 0.5) * target_full_span
		if facing_azimuth == null and not explicit_rotation:
			center = target_center + side * distance + perpendicular * lateral
		elif not near_id.is_empty():
			center = target_center - forward_world * distance + perpendicular * lateral
	else:
		var free_index := 0
		for key in props_by_id.keys():
			if str(key) == str(prop.get("id", "")):
				break
			free_index += 1
		center = _free_center(free_index, width, depth)

	var final_rotation := rotation_guess
	if not explicit_rotation:
		if not facing_id.is_empty():
			var target_pose: Dictionary = poses.get(facing_id, {})
			var target_center := Vector2(float(target_pose.get("x", 0.0)), float(target_pose.get("z", 0.0)))
			var delta := target_center - center
			if delta.length_squared() > 0.0001:
				final_rotation = LayoutDSL.forward_to_azimuth([delta.x, 0.0, delta.y])
		elif facing_azimuth == null and not against_wall.is_empty():
			final_rotation = LayoutDSL.default_azimuth_for_wall(against_wall)
		elif facing_azimuth == null and not near_id.is_empty():
			var target_pose: Dictionary = poses.get(near_id, {})
			var target_center := Vector2(float(target_pose.get("x", 0.0)), float(target_pose.get("z", 0.0)))
			var delta := target_center - center
			if delta.length_squared() > 0.0001:
				final_rotation = LayoutDSL.forward_to_azimuth([delta.x, 0.0, delta.y])
		elif facing_azimuth == null:
			final_rotation = 180.0
	if not against_wall.is_empty() and not has_position:
		center = _against_wall_center(width, depth, against_wall, against_wall_offset, final_rotation, box)
	return {"x": center.x, "z": center.y, "rotation": fposmod(final_rotation, 360.0)}


static func _against_wall_center(width: float, depth: float, wall: String, offset: float, rotation: float, box: Array) -> Vector2:
	var extents: Array = _rotated_extents(box, rotation)
	var half_along_normal: float = float(extents[1]) * 0.5 if wall == "north" or wall == "south" else float(extents[0]) * 0.5
	var wall_length := width if wall == "north" or wall == "south" else depth
	var along := (-wall_length * 0.5) + clampf(offset, 0.0, 1.0) * wall_length
	match wall:
		"north":
			return Vector2(along, -depth * 0.5 + half_along_normal + WALL_GAP)
		"south":
			return Vector2(along, depth * 0.5 - half_along_normal - WALL_GAP)
		"west":
			return Vector2(-width * 0.5 + half_along_normal + WALL_GAP, along)
		"east":
			return Vector2(width * 0.5 - half_along_normal - WALL_GAP, along)
	return Vector2(along, 0.0)


static func _free_center(index: int, width: float, depth: float) -> Vector2:
	# Deterministic spiral slots for props without a relation; collision relocation
	# still reserves the final free spot.
	var offsets := [
		Vector2(0.0, 0.0), Vector2(1.1, 0.0), Vector2(-1.1, 0.0),
		Vector2(0.0, 1.1), Vector2(0.0, -1.1),
		Vector2(1.1, 1.1), Vector2(-1.1, 1.1), Vector2(1.1, -1.1), Vector2(-1.1, -1.1),
		Vector2(2.2, 0.0), Vector2(-2.2, 0.0), Vector2(0.0, 2.2), Vector2(0.0, -2.2),
	]
	var chosen: Vector2 = offsets[index % offsets.size()]
	if index >= offsets.size():
		chosen *= 1.0 + float(index / offsets.size()) * 0.5
	var x := clampf(chosen.x, -width * 0.5 + 0.5, width * 0.5 - 0.5)
	var z := clampf(chosen.y, -depth * 0.5 + 0.5, depth * 0.5 - 0.5)
	return Vector2(x, z)


static func _prop_dependencies(prop: Dictionary, props_by_id: Dictionary) -> Array:
	var dependencies: Array = []
	if prop.has("near") and prop.get("near") is String:
		var target := str(prop.get("near", ""))
		if props_by_id.has(target):
			dependencies.append(target)
	if prop.has("facing") and prop.get("facing") is String:
		var facing := str(prop.get("facing", ""))
		if not (facing in LayoutDSL.WALLS) and props_by_id.has(facing):
			dependencies.append(facing)
	return dependencies


static func _dependency_order(props: Array, props_by_id: Dictionary) -> Dictionary:
	var order: Array = []
	var visiting: Dictionary = {}
	var visited: Dictionary = {}
	var error := ""
	# Explicit DFS stack (GDScript lambdas cannot recurse directly).
	order.clear()
	visiting.clear()
	visited.clear()
	var roots: Array = []
	for prop in props:
		roots.append(str(prop.get("id", "")))
	for root_variant in roots:
		var root := str(root_variant)
		var stack: Array = [{"id": root, "expanded": false}]
		while not stack.is_empty():
			var frame: Dictionary = stack.pop_back()
			var current_id := str(frame.get("id", ""))
			if bool(frame.get("expanded", false)):
				visiting.erase(current_id)
				if not visited.has(current_id):
					visited[current_id] = true
					order.append(current_id)
				continue
			if visited.has(current_id):
				continue
			if visiting.has(current_id):
				error = "Circular near/facing references between props."
				break
			visiting[current_id] = true
			stack.append({"id": current_id, "expanded": true})
			var prop: Dictionary = props_by_id.get(current_id, {})
			var deps := _prop_dependencies(prop, props_by_id)
			for i in range(deps.size() - 1, -1, -1):
				var dependency_id := str(deps[i])
				if not visited.has(dependency_id):
					stack.append({"id": dependency_id, "expanded": false})
		if not error.is_empty():
			break
		visiting.clear()
	if not error.is_empty():
		return {"error": error, "order": []}
	if order.size() != props_by_id.size():
		return {"error": "Circular near/facing references between props.", "order": []}
	return {"order": order}


static func _door_corridors(layout: Dictionary) -> Array:
	var room: Array = layout.get("room_size", [0, 0, 0])
	var width := float(room[0])
	var depth := float(room[2])
	var corridors: Array = []
	var doors: Array = layout.get("doors", [])
	for i in range(doors.size()):
		var door: Dictionary = doors[i]
		var wall := str(door.get("wall", "north"))
		var offset := float(door.get("offset", 0.5))
		var point := _point_on_wall(width, depth, wall, offset)
		corridors.append({
			"wall": wall,
			"door_index": i,
			"start": [point.x, point.y],
			"end": [0.0, 0.0],
			"width": DOOR_CORRIDOR_WIDTH,
		})
	return corridors


static func _position_is_valid(
	center: Vector2,
	rotation: float,
	box: Array,
	room: Array,
	placements: Array,
	corridors: Array
) -> bool:
	var width := float(room[0])
	var depth := float(room[2])
	var extents: Array = _rotated_extents(box, rotation)
	var half_x: float = float(extents[0]) * 0.5
	var half_z: float = float(extents[1]) * 0.5
	if center.x - half_x < -width * 0.5 + WALL_GAP - RESOLVE_EPSILON:
		return false
	if center.x + half_x > width * 0.5 - WALL_GAP + RESOLVE_EPSILON:
		return false
	if center.y - half_z < -depth * 0.5 + WALL_GAP - RESOLVE_EPSILON:
		return false
	if center.y + half_z > depth * 0.5 - WALL_GAP + RESOLVE_EPSILON:
		return false
	for placement_variant in placements:
		if not (placement_variant is Dictionary):
			continue
		var aabb: Dictionary = placement_variant.get("aabb", {})
		var minimum: Array = aabb.get("min", [0, 0, 0])
		var maximum: Array = aabb.get("max", [0, 0, 0])
		if center.x + half_x > float(minimum[0]) + RESOLVE_EPSILON and center.x - half_x < float(maximum[0]) - RESOLVE_EPSILON:
			if center.y + half_z > float(minimum[2]) + RESOLVE_EPSILON and center.y - half_z < float(maximum[2]) - RESOLVE_EPSILON:
				return false
	for corridor_variant in corridors:
		if not (corridor_variant is Dictionary):
			continue
		var corridor: Dictionary = corridor_variant
		var start_arr: Array = corridor.get("start", [0.0, 0.0])
		var end_arr: Array = corridor.get("end", [0.0, 0.0])
		var start := Vector2(float(start_arr[0]), float(start_arr[1]))
		var end := Vector2(float(end_arr[0]), float(end_arr[1]))
		if _aabb_intersects_corridor(center, Vector2(half_x, half_z), start, end, float(corridor.get("width", DOOR_CORRIDOR_WIDTH)) * 0.5):
			return false
	return true


static func _find_relocation(
	desired: Vector2,
	rotation: float,
	box: Array,
	room: Array,
	placements: Array,
	corridors: Array,
	prop: Dictionary
) -> Dictionary:
	var width := float(room[0])
	var depth := float(room[2])
	var extents: Array = _rotated_extents(box, rotation)
	var half_x: float = float(extents[0]) * 0.5
	var half_z: float = float(extents[1]) * 0.5
	if prop.has("against_wall") and not prop.has("position"):
		var wall := str(prop.get("against_wall", "north"))
		var offset := float(prop.get("offset", 0.5))
		var wall_length := width if wall == "north" or wall == "south" else depth
		var candidates: Array = []
		for step in range(1, 51):
			for sign_value in [-1.0, 1.0]:
				var candidate_offset: float = offset + float(sign_value) * float(step) * 0.02
				if candidate_offset < 0.0 or candidate_offset > 1.0:
					continue
				var center := _against_wall_center(width, depth, wall, candidate_offset, rotation, box)
				candidates.append(center)
		for candidate_variant in candidates:
			var candidate: Vector2 = candidate_variant
			if _position_is_valid(candidate, rotation, box, room, placements, corridors):
				return {"x": candidate.x, "z": candidate.y}
	# Deterministic grid fallback preserving the requested rotation.
	var candidates: Array = []
	var x: float = -width * 0.5 + half_x + WALL_GAP
	while x <= width * 0.5 - half_x - WALL_GAP + 0.0001:
		var z: float = -depth * 0.5 + half_z + WALL_GAP
		while z <= depth * 0.5 - half_z - WALL_GAP + 0.0001:
			candidates.append(Vector2(x, z))
			z += FREE_GRID_STEP
		x += FREE_GRID_STEP
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(desired) < b.distance_squared_to(desired))
	for candidate_variant in candidates:
		var candidate: Vector2 = candidate_variant
		if _position_is_valid(candidate, rotation, box, room, placements, corridors):
			return {"x": candidate.x, "z": candidate.y}
	return {}


static func _make_placement(prop: Dictionary, meta: Dictionary, center: Vector2, rotation: float) -> Dictionary:
	var box := _box(meta)
	var extents: Array = _rotated_extents(box, rotation)
	var half_x: float = float(extents[0]) * 0.5
	var half_z: float = float(extents[1]) * 0.5
	var minimum := [center.x - half_x, 0.0, center.y - half_z]
	var maximum := [center.x + half_x, float(box[1]), center.y + half_z]
	var aabb := {
		"min": minimum,
		"max": maximum,
		"position": [minimum[0], minimum[1], minimum[2]],
		"size": [maximum[0] - minimum[0], maximum[1] - minimum[1], maximum[2] - minimum[2]],
	}
	var forward: Array = LayoutDSL.azimuth_to_forward(rotation)
	return {
		"id": str(prop.get("id", "")),
		"asset": str(prop.get("asset", "")),
		"position": [center.x, center.y],
		"rotation_deg": rotation,
		"forward": forward,
		"bounding_box": box.duplicate(),
		"aabb": aabb,
		"name": str(meta.get("name", _humanize(str(prop.get("asset", ""))))),
		"style": str(meta.get("style", "")),
		"license": str(meta.get("license", "")),
		"source": str(meta.get("source", "")),
		"path": str(meta.get("path", "")),
		"against_wall": str(prop.get("against_wall", "")),
	}


static func _find_stand_positions(layout: Dictionary, placements: Array) -> Array:
	var room: Array = layout.get("room_size", [0, 0, 0])
	var width := float(room[0])
	var depth := float(room[2])
	var candidates: Array = []
	var x := -width * 0.5 + STAND_MIN_WALL_CLEARANCE
	while x <= width * 0.5 - STAND_MIN_WALL_CLEARANCE + 0.0001:
		var z := -depth * 0.5 + STAND_MIN_WALL_CLEARANCE
		while z <= depth * 0.5 - STAND_MIN_WALL_CLEARANCE + 0.0001:
			var point := Vector2(x, z)
			if _stand_point_is_free(point, placements):
				candidates.append(point)
			z += 0.3
		x += 0.3
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
	var chosen: Array = []
	for candidate_variant in candidates:
		var candidate: Vector2 = candidate_variant
		var too_close := false
		for existing in chosen:
			if candidate.distance_to(existing) < STAND_MIN_SPACING:
				too_close = true
				break
		if too_close:
			continue
		if not _line_is_accessible(candidate, Vector2.ZERO, placements):
			continue
		chosen.append(candidate)
		if chosen.size() >= STAND_MAX_COUNT:
			break
	if chosen.size() < 2:
		# Fallback: accept clear candidates when the straight line to centre is
		# blocked (for example a room without a door corridor).
		for candidate_variant in candidates:
			var candidate: Vector2 = candidate_variant
			var too_close := false
			for existing in chosen:
				if candidate.distance_to(existing) < STAND_MIN_SPACING:
					too_close = true
					break
			if too_close:
				continue
			chosen.append(candidate)
			if chosen.size() >= STAND_MAX_COUNT:
				break
	return chosen


static func _stand_point_is_free(point: Vector2, placements: Array) -> bool:
	for placement_variant in placements:
		if not (placement_variant is Dictionary):
			continue
		var aabb: Dictionary = placement_variant.get("aabb", {})
		var minimum: Array = aabb.get("min", [0, 0, 0])
		var maximum: Array = aabb.get("max", [0, 0, 0])
		var dx := maxf(maxf(float(minimum[0]) - point.x, 0.0), point.x - float(maximum[0]))
		var dz := maxf(maxf(float(minimum[2]) - point.y, 0.0), point.y - float(maximum[2]))
		if sqrt(dx * dx + dz * dz) < STAND_MIN_PROP_CLEARANCE - RESOLVE_EPSILON:
			return false
	return true


static func _line_is_accessible(from_point: Vector2, to_point: Vector2, placements: Array) -> bool:
	var delta := to_point - from_point
	var distance := delta.length()
	if distance < 0.001:
		return _stand_point_is_free(from_point, placements)
	var steps := maxi(int(ceil(distance / 0.1)), 1)
	for i in range(steps + 1):
		var point := from_point.lerp(to_point, float(i) / float(steps))
		for placement_variant in placements:
			if not (placement_variant is Dictionary):
				continue
			var aabb: Dictionary = placement_variant.get("aabb", {})
			var minimum: Array = aabb.get("min", [0, 0, 0])
			var maximum: Array = aabb.get("max", [0, 0, 0])
			var dx := maxf(maxf(float(minimum[0]) - point.x, 0.0), point.x - float(maximum[0]))
			var dz := maxf(maxf(float(minimum[2]) - point.y, 0.0), point.y - float(maximum[2]))
			if sqrt(dx * dx + dz * dz) < STAND_ACCESS_CLEARANCE - RESOLVE_EPSILON:
				return false
	return true


static func _free_wall_segments(layout: Dictionary, placements: Array, wall: String) -> Array:
	var room: Array = layout.get("room_size", [0, 0, 0])
	var width := float(room[0])
	var height := float(room[1])
	if height <= 0.0:
		return []
	var depth := float(room[2])
	var length := LayoutDSL.wall_length_for(room, wall)
	var blocks: Array = []
	for collection_key in ["doors", "windows"]:
		var entries: Array = layout.get(collection_key, []) if layout.get(collection_key, []) is Array else []
		for entry_variant in entries:
			if not (entry_variant is Dictionary):
				continue
			var entry: Dictionary = entry_variant
			if str(entry.get("wall", "")) != wall:
				continue
			var center := float(entry.get("offset", 0.5)) * length
			var half := float(entry.get("width", 1.0)) * 0.5 + LEAN_WALL_MARGIN
			blocks.append([center - half, center + half])
	for placement_variant in placements:
		if not (placement_variant is Dictionary):
			continue
		var placement: Dictionary = placement_variant
		var aabb: Dictionary = placement.get("aabb", {})
		var minimum: Array = aabb.get("min", [0, 0, 0])
		var maximum: Array = aabb.get("max", [0, 0, 0])
		var min_x := float(minimum[0])
		var max_x := float(maximum[0])
		var min_z := float(minimum[2])
		var max_z := float(maximum[2])
		var blocks_wall := false
		match wall:
			"north":
				blocks_wall = min_z <= -depth * 0.5 + 0.7
				if blocks_wall:
					blocks.append([min_x + width * 0.5 - LEAN_PROP_MARGIN, max_x + width * 0.5 + LEAN_PROP_MARGIN])
			"south":
				blocks_wall = max_z >= depth * 0.5 - 0.7
				if blocks_wall:
					blocks.append([min_x + width * 0.5 - LEAN_PROP_MARGIN, max_x + width * 0.5 + LEAN_PROP_MARGIN])
			"west":
				blocks_wall = min_x <= -width * 0.5 + 0.7
				if blocks_wall:
					blocks.append([min_z + depth * 0.5 - LEAN_PROP_MARGIN, max_z + depth * 0.5 + LEAN_PROP_MARGIN])
			"east":
				blocks_wall = max_x >= width * 0.5 - 0.7
				if blocks_wall:
					blocks.append([min_z + depth * 0.5 - LEAN_PROP_MARGIN, max_z + depth * 0.5 + LEAN_PROP_MARGIN])
	blocks.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var merged: Array = []
	for block_variant in blocks:
		var block: Array = block_variant
		var start := clampf(float(block[0]), 0.0, length)
		var end := clampf(float(block[1]), 0.0, length)
		if end <= start:
			continue
		if merged.is_empty() or start > float(merged[merged.size() - 1][1]) + 0.0001:
			merged.append([start, end])
		else:
			merged[merged.size() - 1][1] = maxf(float(merged[merged.size() - 1][1]), end)
	var segments: Array = []
	var cursor := 0.0
	for block_variant in merged:
		var block: Array = block_variant
		if float(block[0]) - cursor >= LEAN_MIN_SEGMENT:
			segments.append({"start": cursor, "end": float(block[0])})
		cursor = maxf(cursor, float(block[1]))
	if length - cursor >= LEAN_MIN_SEGMENT:
		segments.append({"start": cursor, "end": length})
	return segments


static func _aabb_intersects_corridor(center: Vector2, half: Vector2, start: Vector2, end: Vector2, corridor_half_width: float) -> bool:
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
		if distance > radius_a + radius_b - RESOLVE_EPSILON:
			return false
	return true


static func _point_on_wall(width: float, depth: float, wall: String, offset: float) -> Vector2:
	var wall_length := width if wall == "north" or wall == "south" else depth
	var along := (-wall_length * 0.5) + clampf(offset, 0.0, 1.0) * wall_length
	match wall:
		"north":
			return Vector2(along, -depth * 0.5)
		"south":
			return Vector2(along, depth * 0.5)
		"west":
			return Vector2(-width * 0.5, along)
		"east":
			return Vector2(width * 0.5, along)
	return Vector2(along, 0.0)


static func _toward_room_center(center: Vector2, fallback: Vector2) -> Vector2:
	var target := Vector2.ZERO - center
	if target.length_squared() < 0.0001:
		target = fallback
	target.y = target.y
	if target.length_squared() < 0.0001:
		return Vector2(0.0, 1.0)
	return target.normalized()


static func _anchor_hints(meta: Dictionary) -> Array:
	var raw: Variant = meta.get("anchors", [])
	if raw is Dictionary:
		raw = [raw]
	if not (raw is Array):
		return []
	var hints: Array = []
	for item in raw:
		if item is String:
			var kind := _normalize_hint_kind(str(item))
			if not kind.is_empty():
				hints.append({"kind": kind})
		elif item is Dictionary:
			var kind := _normalize_hint_kind(str(item.get("kind", item.get("type", item.get("hint", "")))))
			if kind.is_empty():
				continue
			var hint: Dictionary = (item as Dictionary).duplicate(true)
			hint["kind"] = kind
			hints.append(hint)
	return hints


static func _sit_hints(hints: Array) -> Array:
	var out: Array = []
	for hint in hints:
		if hint is Dictionary and str(hint.get("kind", "")) == "sit":
			out.append(hint)
	return out


static func _normalize_hint_kind(value: String) -> String:
	match value.strip_edges().to_lower():
		"sit", "seat", "chair":
			return "sit"
		"look_target", "look", "look_at":
			return "look_target"
		"lean_surface", "lean":
			return "lean_surface"
		"stand", "standing":
			return "stand"
		"doorway", "door":
			return "doorway"
	return ""


static func _rotated_extents(box: Array, rotation_deg: float) -> Array:
	var width := float(box[0])
	var depth := float(box[2])
	var rad := deg_to_rad(rotation_deg)
	var c := absf(cos(rad))
	var s := absf(sin(rad))
	return [c * width + s * depth, s * width + c * depth]


static func _box(meta: Dictionary) -> Array:
	var box: Variant = meta.get("bounding_box", [0.5, 0.5, 0.5])
	if box is Array and (box as Array).size() == 3:
		return [maxf(float(box[0]), 0.01), maxf(float(box[1]), 0.01), maxf(float(box[2]), 0.01)]
	return [0.5, 0.5, 0.5]


static func _add_anchor(anchors: Array, used_ids: Dictionary, anchor: Dictionary) -> void:
	var desired_id := str(anchor.get("id", "anchor"))
	var final_id := desired_id
	var suffix := 1
	while used_ids.has(final_id):
		suffix += 1
		final_id = "%s_%d" % [desired_id, suffix]
	anchor["id"] = final_id
	used_ids[final_id] = true
	anchors.append(anchor)


static func _stand_actions() -> Array:
	var excluded := ["sit", "sit_idle", "talk_seated", "stand_up", "lean_back", "enter", "exit"]
	var out: Array = []
	for action in HumanoidActions.ACTION_NAMES:
		if str(action) not in excluded:
			out.append(str(action))
	return out


static func _wall_title(wall: String) -> String:
	match wall:
		"north":
			return "North"
		"south":
			return "South"
		"east":
			return "East"
		"west":
			return "West"
	return wall.capitalize()


static func _humanize(value: String) -> String:
	var text := value.replace("_", " ").strip_edges()
	var words := text.split(" ", false)
	var out: Array = []
	for word in words:
		out.append(str(word).capitalize())
	return " ".join(out)


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


static func _error(message: String, valid_values: Array = []) -> Dictionary:
	return {
		"ok": false,
		"error": message,
		"valid_values": valid_values.duplicate(),
		"placements": [],
		"anchors": [],
		"warnings": [],
		"bounds": [],
	}

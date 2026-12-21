class_name LayoutDSL
extends RefCounted
## Fixed Layout DSL schema for procedural rooms (Phase 4).
##
## Coordinates are in metres, Y-up, floor at y=0 and the room centre at the origin.
## north is z=-d/2, south z=+d/2, west x=-w/2 and east x=+w/2.
## door/window `offset` is a 0..1 ratio along the wall (0.5 = wall centre) and
## prop `facing` is a wall direction, a prop id, or an azimuth in degrees
## (0=north, 90=east, 180=south, 270=west).

const SCHEMA_VERSION := "1.0"
const WALLS := ["north", "south", "east", "west"]
const WALL_DIRECTIONS := {
	"north": [0.0, 0.0, -1.0],
	"south": [0.0, 0.0, 1.0],
	"east": [1.0, 0.0, 0.0],
	"west": [-1.0, 0.0, 0.0],
}
const WALL_INWARD := {
	"north": [0.0, 0.0, 1.0],
	"south": [0.0, 0.0, -1.0],
	"east": [-1.0, 0.0, 0.0],
	"west": [1.0, 0.0, 0.0],
}
const WALL_AZIMUTH := {"north": 0.0, "east": 90.0, "south": 180.0, "west": 270.0}
const MIN_DIMENSION := 2.5
const MAX_DIMENSION := 15.0
const MIN_DOOR_WIDTH := 0.4
const MAX_DOOR_WIDTH := 4.0
const MIN_WINDOW_WIDTH := 0.3
const MAX_WINDOW_WIDTH := 6.0
const DEFAULT_ROOM_SIZE := [6.0, 3.0, 5.0]
const DEFAULT_STYLE := "stylized"
const DEFAULT_WALL_COLOR := "#D9D2C6"
const DEFAULT_FLOOR_COLOR := "#6B4A32"
const DEFAULT_CEILING_COLOR := "#EDE8DF"
const DEFAULT_DOOR_WIDTH := 1.0
const DEFAULT_WINDOW_WIDTH := 1.2
const PLACEMENT_WALL_GAP := 0.05


static func validate_layout(layout: Dictionary) -> Dictionary:
	if layout.is_empty():
		return _err("Layout is empty.")
	if not (layout.get("room_size", null) is Array) or (layout.get("room_size", []) as Array).size() != 3:
		return _err("Layout room_size must be a 3-number array [w,h,d].", [DEFAULT_ROOM_SIZE])
	var room: Array = layout.get("room_size", [])
	var room_size: Array = []
	for i in range(3):
		if not _is_number(room[i]):
			return _err("Layout room_size[%d] must be a number." % i, [DEFAULT_ROOM_SIZE])
		var v := float(room[i])
		if v < MIN_DIMENSION or v > MAX_DIMENSION:
			return _err(
				"Layout room_size[%d] must be between %.1f and %.1f metres." % [i, MIN_DIMENSION, MAX_DIMENSION],
				[MIN_DIMENSION, MAX_DIMENSION]
			)
		room_size.append(v)
	if layout.has("style") and (not (layout.get("style") is String) or str(layout.get("style", "")).strip_edges().is_empty()):
		return _err("Layout style must be a non-empty string.", [DEFAULT_STYLE])
	for key in ["wall_color", "floor_color", "ceiling_color"]:
		if layout.has(key) and not _is_hex_color(layout.get(key)):
			return _err("Layout %s must be a hex colour such as #D9D2C6." % key, ["#D9D2C6"])
	for collection_key in ["doors", "windows"]:
		if layout.has(collection_key) and not (layout.get(collection_key) is Array):
			return _err("Layout %s must be an array." % collection_key)
	if not (layout.get("props", null) is Array):
		return _err("Layout props must be an array.")
	var room_w := float(room_size[0])
	var room_h := float(room_size[1])
	var room_d := float(room_size[2])

	var openings_by_wall: Dictionary = {}
	for collection_key in ["doors", "windows"]:
		var entries: Array = layout.get(collection_key, []) if layout.get(collection_key, []) is Array else []
		for i in range(entries.size()):
			if not (entries[i] is Dictionary):
				return _err("Layout %s[%d] must be an object." % [collection_key, i])
			var entry: Dictionary = entries[i]
			var wall := str(entry.get("wall", "")).strip_edges().to_lower()
			if wall not in WALLS:
				return _err("Layout %s[%d] has invalid wall '%s'." % [collection_key, i, wall], WALLS)
			if not _is_number(entry.get("offset", null)):
				return _err("Layout %s[%d] offset must be a number between 0 and 1." % [collection_key, i], [0.0, 1.0])
			var offset := float(entry.get("offset", 0.0))
			if offset < 0.0 or offset > 1.0:
				return _err("Layout %s[%d] offset must be between 0 and 1." % [collection_key, i], [0.0, 1.0])
			var width_default := DEFAULT_DOOR_WIDTH if collection_key == "doors" else DEFAULT_WINDOW_WIDTH
			var width_value: Variant = entry.get("width", width_default)
			if not _is_number(width_value):
				return _err("Layout %s[%d] width must be a number." % [collection_key, i], [width_default])
			var width := float(width_value)
			var min_width := MIN_DOOR_WIDTH if collection_key == "doors" else MIN_WINDOW_WIDTH
			var max_width := MAX_DOOR_WIDTH if collection_key == "doors" else MAX_WINDOW_WIDTH
			if width < min_width or width > max_width:
				return _err(
					"Layout %s[%d] width must be between %.2f and %.2f metres." % [collection_key, i, min_width, max_width],
					[min_width, max_width]
				)
			if collection_key == "doors" and room_h < 2.1:
				return _err("Layout room is too low for a 2.1m door.", [2.1, MAX_DIMENSION])
			var wall_length := wall_length_for(room_size, wall)
			var center := offset * wall_length
			if center - width * 0.5 < -0.0001 or center + width * 0.5 > wall_length + 0.0001:
				return _err(
					"Layout %s[%d] with offset %.2f and width %.2f does not fit on the %s wall (%.2fm)." % [collection_key, i, offset, width, wall, wall_length],
					[0.0, 1.0]
				)
			var tag := "door" if collection_key == "doors" else "window"
			if not openings_by_wall.has(wall):
				openings_by_wall[wall] = []
			openings_by_wall[wall].append({"start": center - width * 0.5, "end": center + width * 0.5, "kind": tag})
	if room_h > 0.0:
		for wall in openings_by_wall.keys():
			var sorted_openings: Array = openings_by_wall[wall]
			sorted_openings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("start", 0.0)) < float(b.get("start", 0.0)))
			var cursor := -1.0
			for entry in sorted_openings:
				if float(entry.get("start", 0.0)) < cursor - 0.0001:
					return _err("Layout doors/windows overlap on the %s wall." % str(wall), WALLS)
				cursor = float(entry.get("end", 0.0))

	var props: Array = layout.get("props", [])
	var seen_ids: Dictionary = {}
	for i in range(props.size()):
		if not (props[i] is Dictionary):
			return _err("Layout props[%d] must be an object." % i)
		var prop: Dictionary = props[i]
		var asset_value: Variant = prop.get("asset", "")
		if not (asset_value is String) or str(asset_value).strip_edges().is_empty():
			return _err("Layout props[%d] must have a non-empty asset string." % i)
		var asset := str(asset_value).strip_edges()
		if asset.length() > 128 or asset.contains("\n") or asset.contains("\r"):
			return _err("Layout props[%d] asset id is invalid." % i)
		var prop_id_value: Variant = prop.get("id", "")
		if not (prop_id_value is String) or not is_safe_id(str(prop_id_value)):
			return _err(
				"Layout props[%d] id must be a safe [a-z0-9_]+ string." % i,
				["table_01", "chair_a"]
			)
		var prop_id := str(prop_id_value)
		if seen_ids.has(prop_id):
			return _err("Layout has duplicate prop id '%s'." % prop_id, seen_ids.keys())
		seen_ids[prop_id] = true
		if prop.has("against_wall"):
			var wall_value := str(prop.get("against_wall", "")).strip_edges().to_lower()
			if wall_value not in WALLS:
				return _err("Layout prop '%s' has invalid against_wall '%s'." % [prop_id, wall_value], WALLS)
		if prop.has("near"):
			var near_value: Variant = prop.get("near", "")
			if not (near_value is String) or str(near_value).strip_edges().is_empty():
				return _err("Layout prop '%s' near must be a prop id string." % prop_id)
		if prop.has("facing"):
			var facing_value: Variant = prop.get("facing", "")
			if facing_value is String:
				var facing_text := str(facing_value).strip_edges()
				if not (facing_text in WALLS) and not is_safe_id(facing_text):
					return _err("Layout prop '%s' facing must be a wall, prop id or degrees." % prop_id, WALLS)
				if is_safe_id(facing_text) and not (facing_text in WALLS) and not seen_ids.has(facing_text):
					# A forward reference is resolved after all ids are collected.
					pass
			elif not _is_number(facing_value):
				return _err("Layout prop '%s' facing must be a wall, prop id or degrees." % prop_id, WALLS)
		if prop.has("position"):
			var pos_value: Variant = prop.get("position", null)
			if not (pos_value is Array) or (pos_value as Array).size() != 2 or not _is_number((pos_value as Array)[0]) or not _is_number((pos_value as Array)[1]):
				return _err("Layout prop '%s' position must be [x,z] numbers." % prop_id)
		if prop.has("offset"):
			if not _is_number(prop.get("offset", null)):
				return _err("Layout prop '%s' offset must be between 0 and 1." % prop_id, [0.0, 1.0])
			var prop_offset := float(prop.get("offset"))
			if prop_offset < 0.0 or prop_offset > 1.0:
				return _err("Layout prop '%s' offset must be between 0 and 1." % prop_id, [0.0, 1.0])
		if prop.has("rotation_deg") and not _is_number(prop.get("rotation_deg", null)):
			return _err("Layout prop '%s' rotation_deg must be a number." % prop_id)
	# Resolve prop references only after all ids are known.
	for i in range(props.size()):
		var prop: Dictionary = props[i]
		var prop_id := str(prop.get("id", ""))
		for reference_key in ["near", "facing"]:
			if not prop.has(reference_key):
				continue
			var reference_value: Variant = prop.get(reference_key)
			if not (reference_value is String):
				continue
			var reference := str(reference_value).strip_edges()
			if reference in WALLS:
				continue
			if not seen_ids.has(reference):
				return _err(
					"Layout prop '%s' %s references unknown prop '%s'." % [prop_id, reference_key, reference],
					seen_ids.keys()
				)
			if reference == prop_id:
				return _err("Layout prop '%s' cannot reference itself." % prop_id, seen_ids.keys())
	return {"ok": true, "error": "", "valid_values": []}


static func validate_layout_placement(layout: Dictionary, solver_result: Dictionary) -> Dictionary:
	var layout_check := validate_layout(layout)
	if not bool(layout_check.get("ok", false)):
		return layout_check
	if solver_result.is_empty():
		return _err("Solver result is empty.")
	if not bool(solver_result.get("ok", false)):
		return _err("Solver result is not ok: %s" % str(solver_result.get("error", "")))
	if not (solver_result.get("placements", null) is Array):
		return _err("Solver result placements must be an array.")
	var room: Array = layout.get("room_size", [])
	var room_w := float(room[0])
	var room_h := float(room[1])
	var room_d := float(room[2])
	var placements: Array = solver_result.get("placements", [])
	var seen: Dictionary = {}
	for i in range(placements.size()):
		if not (placements[i] is Dictionary):
			return _err("Placement %d must be an object." % i)
		var placement: Dictionary = placements[i]
		var prop_id := str(placement.get("id", ""))
		if not is_safe_id(prop_id):
			return _err("Placement %d has an unsafe or empty id." % i, ["table_01", "chair_a"])
		if seen.has(prop_id):
			return _err("Duplicate placement id '%s'." % prop_id, seen.keys())
		seen[prop_id] = true
		if not (placement.get("asset") is String) or str(placement.get("asset", "")).strip_edges().is_empty():
			return _err("Placement '%s' has no asset." % prop_id)
		var aabb: Variant = placement.get("aabb", null)
		if not (aabb is Dictionary):
			return _err("Placement '%s' is missing its final aabb." % prop_id)
		var minimum: Variant = (aabb as Dictionary).get("min", null)
		var maximum: Variant = (aabb as Dictionary).get("max", null)
		if not (minimum is Array) or (minimum as Array).size() != 3 or not (maximum is Array) or (maximum as Array).size() != 3:
			return _err("Placement '%s' aabb must have min/max 3-number arrays." % prop_id)
		for j in range(3):
			if not _is_number((minimum as Array)[j]) or not _is_number((maximum as Array)[j]):
				return _err("Placement '%s' aabb values must be numbers." % prop_id)
		var min_x := float((minimum as Array)[0])
		var min_y := float((minimum as Array)[1])
		var min_z := float((minimum as Array)[2])
		var max_x := float((maximum as Array)[0])
		var max_y := float((maximum as Array)[1])
		var max_z := float((maximum as Array)[2])
		if min_x < -room_w * 0.5 + PLACEMENT_WALL_GAP - 0.0001 or max_x > room_w * 0.5 - PLACEMENT_WALL_GAP + 0.0001:
			return _err("Placement '%s' is too close to/inside an east/west wall." % prop_id)
		if min_z < -room_d * 0.5 + PLACEMENT_WALL_GAP - 0.0001 or max_z > room_d * 0.5 - PLACEMENT_WALL_GAP + 0.0001:
			return _err("Placement '%s' is too close to/inside a north/south wall." % prop_id)
		if min_y < -0.0001 or max_y > room_h + 0.0001:
			return _err("Placement '%s' does not fit the room height." % prop_id)
	for i in range(placements.size()):
		var a: Dictionary = (placements[i] as Dictionary).get("aabb", {})
		var a_min: Array = a.get("min", [0.0, 0.0, 0.0])
		var a_max: Array = a.get("max", [0.0, 0.0, 0.0])
		for j in range(i + 1, placements.size()):
			var b: Dictionary = (placements[j] as Dictionary).get("aabb", {})
			var b_min: Array = b.get("min", [0.0, 0.0, 0.0])
			var b_max: Array = b.get("max", [0.0, 0.0, 0.0])
			var overlap_x := float(a_min[0]) < float(b_max[0]) - 0.0001 and float(a_max[0]) > float(b_min[0]) + 0.0001
			var overlap_z := float(a_min[2]) < float(b_max[2]) - 0.0001 and float(a_max[2]) > float(b_min[2]) + 0.0001
			if overlap_x and overlap_z:
				return _err("Placements '%s' and '%s' overlap." % [str((placements[i] as Dictionary).get("id", "")), str((placements[j] as Dictionary).get("id", ""))], seen.keys())
	return {"ok": true, "error": "", "valid_values": []}


static func normalize_layout(layout: Dictionary) -> Dictionary:
	var out: Dictionary = layout.duplicate(true)
	if not out.has("room_size"):
		out["room_size"] = DEFAULT_ROOM_SIZE.duplicate()
	if not out.has("style") or not (out.get("style") is String) or str(out.get("style", "")).strip_edges().is_empty():
		out["style"] = DEFAULT_STYLE
	if not out.has("wall_color"):
		out["wall_color"] = DEFAULT_WALL_COLOR
	if not out.has("floor_color"):
		out["floor_color"] = DEFAULT_FLOOR_COLOR
	if not out.has("ceiling_color"):
		out["ceiling_color"] = DEFAULT_CEILING_COLOR
	if not out.has("doors"):
		out["doors"] = [{"wall": "north", "offset": 0.5, "width": DEFAULT_DOOR_WIDTH}]
	if not out.has("windows"):
		out["windows"] = []
	if not out.has("props"):
		out["props"] = []
	for collection_key in ["doors", "windows"]:
		var entries: Array = out.get(collection_key, [])
		for i in range(entries.size()):
			if entries[i] is Dictionary:
				var entry: Dictionary = entries[i]
				if not entry.has("offset"):
					entry["offset"] = 0.5
				if not entry.has("width"):
					entry["width"] = DEFAULT_DOOR_WIDTH if collection_key == "doors" else DEFAULT_WINDOW_WIDTH
	var props: Array = out.get("props", [])
	var declared_ids: Dictionary = {}
	for prop in props:
		if prop is Dictionary and prop.has("id") and prop.get("id") is String:
			declared_ids[str(prop.get("id"))] = true
	var used_ids: Dictionary = {}
	for i in range(props.size()):
		if not (props[i] is Dictionary):
			continue
		var prop: Dictionary = props[i]
		var safe_text := str(prop.get("asset", "prop"))
		if not prop.has("id") or not (prop.get("id") is String) or str(prop.get("id", "")).strip_edges().is_empty():
			var base := slugify(safe_text)
			if base.is_empty():
				base = "prop"
			var candidate := base
			var suffix := 1
			while declared_ids.has(candidate) or used_ids.has(candidate):
				suffix += 1
				candidate = "%s_%d" % [base, suffix]
			prop["id"] = candidate
		used_ids[str(prop.get("id", ""))] = true
		if prop.has("against_wall") and not prop.has("offset"):
			prop["offset"] = 0.5
	return out


static func wall_length_for(room_size: Array, wall: String) -> float:
	if room_size.size() < 3:
		return 0.0
	return float(room_size[0]) if wall == "north" or wall == "south" else float(room_size[2])


static func direction_forward(direction: String) -> Array:
	return (WALL_DIRECTIONS.get(direction, [0.0, 0.0, -1.0]) as Array).duplicate()


static func wall_inward(wall: String) -> Array:
	return (WALL_INWARD.get(wall, [0.0, 0.0, 1.0]) as Array).duplicate()


static func azimuth_to_forward(azimuth_deg: float) -> Array:
	var rad := deg_to_rad(azimuth_deg)
	return [sin(rad), 0.0, -cos(rad)]


static func forward_to_azimuth(forward: Array) -> float:
	if forward.size() < 3:
		return 180.0
	var value := rad_to_deg(atan2(float(forward[0]), -float(forward[2])))
	return fposmod(value, 360.0)


static func default_azimuth_for_wall(wall: String) -> float:
	# Furniture against a wall faces into the room.
	match wall:
		"north":
			return 180.0
		"south":
			return 0.0
		"west":
			return 90.0
		"east":
			return 270.0
	return 180.0


static func is_safe_id(value: String) -> bool:
	if value.is_empty() or value.length() > 64:
		return false
	for i in range(value.length()):
		var c := value.unicode_at(i)
		if not ((c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95):
			return false
	return true


static func slugify(value: String) -> String:
	var raw := value.strip_edges().to_lower()
	var out := ""
	var last_underscore := false
	for i in range(raw.length()):
		var c := raw.unicode_at(i)
		var is_letter := c >= 97 and c <= 122
		var is_digit := c >= 48 and c <= 57
		if is_letter or is_digit:
			out += raw.substr(i, 1)
			last_underscore = false
		elif not last_underscore and not out.is_empty():
			out += "_"
			last_underscore = true
	out = out.trim_suffix("_")
	if out.length() > 48:
		out = out.substr(0, 48).trim_suffix("_")
	return out


static func parse_color(value: Variant, fallback: Color = Color.WHITE) -> Color:
	var text := str(value).strip_edges()
	if _is_hex_color(text):
		return Color.from_string(text, fallback)
	return fallback


static func _is_hex_color(value: Variant) -> bool:
	if not (value is String):
		return false
	var text := str(value).strip_edges()
	if text.begins_with("#"):
		text = text.substr(1)
	if text.length() not in [3, 6, 8]:
		return false
	for i in range(text.length()):
		var c := text.unicode_at(i)
		var is_digit := c >= 48 and c <= 57
		var is_lower := c >= 97 and c <= 102
		var is_upper := c >= 65 and c <= 70
		if not (is_digit or is_lower or is_upper):
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


static func _err(message: String, valid_values: Array = []) -> Dictionary:
	return {"ok": false, "error": message, "valid_values": valid_values.duplicate()}

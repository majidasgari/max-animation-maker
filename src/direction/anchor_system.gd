class_name AnchorSystem
extends RefCounted
## Semantic anchor lookup and transform helpers for a single location dictionary.
##
## Phase 2 anchor contract (fixed across starter locations and generated locations):
## - position: floor point (y=0) where the character root is placed.
## - forward: unit horizontal facing vector; yaw_for_anchor() aligns Godot's default -Z with it.
## - doorway: floor point in front of a door; supports enter, exit, walk_to, stand.
## - stand: standing floor point; supports stand/walk_to plus standing social actions.
## - sit: floor point in front of the chair (not inside the chair); root stays on y=0,
##   the seated clip lowers the hips toward seat_height and the backrest is along -forward.
## - lean_surface: standing floor point contact_offset metres in front of a wall
##   (default 0.28); the wall is behind the character along -forward.
## - look_target: geometric look point on an object (not a standing point); only look_at.
## Walkable kinds are doorway/stand/sit/lean_surface. A character body radius of 0.28 m
## is used for clearance and NavMesh agent configuration.

const WALKABLE_KINDS := ["doorway", "stand", "sit", "lean_surface"]


func _init(location_dict: Dictionary = {}) -> void:
	location = location_dict

var location: Dictionary = {}


func get_anchor(anchor_id: String) -> Dictionary:
	if location.get("anchors", []) is Array:
		for anchor in location["anchors"]:
			if anchor is Dictionary and str(anchor.get("id", "")) == anchor_id:
				return anchor
	return {}


func resolve_position(anchor_id: String) -> Vector3:
	var anchor := get_anchor(anchor_id)
	if anchor.is_empty():
		return Vector3.ZERO
	return _to_vec3(anchor.get("position", [0, 0, 0]))


func resolve_forward(anchor_id: String) -> Vector3:
	var anchor := get_anchor(anchor_id)
	if anchor.is_empty():
		return Vector3(0.0, 0.0, -1.0)
	var f := _to_vec3(anchor.get("forward", [0, 0, -1]))
	f.y = 0.0
	if f.length_squared() < 0.0001:
		return Vector3(0.0, 0.0, -1.0)
	return f.normalized()


func yaw_for_anchor(anchor_id: String) -> float:
	var f := resolve_forward(anchor_id)
	# Godot humanoids face -Z by default; rotate Y so local -Z aligns with anchor forward.
	return atan2(-f.x, -f.z)


func nearest_walkable_anchor(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := INF
	if location.get("anchors", []) is Array:
		for anchor in location["anchors"]:
			if not (anchor is Dictionary):
				continue
			if not is_walkable_kind(str(anchor.get("kind", ""))):
				continue
			var p := _to_vec3(anchor.get("position", [0, 0, 0]))
			var d := Vector2(p.x - pos.x, p.z - pos.z).length_squared()
			if d < best_dist:
				best_dist = d
				best = anchor
	return best


static func is_walkable_kind(kind: String) -> bool:
	return kind in WALKABLE_KINDS


func validate_look_at(value: String, actor_ids: Array) -> Dictionary:
	var anchor_ids: Array = []
	if location.get("anchors", []) is Array:
		for anchor in location["anchors"]:
			if anchor is Dictionary:
				anchor_ids.append(str(anchor.get("id", "")))
	var valid: Array = []
	for actor_id in actor_ids:
		valid.append(str(actor_id))
	for anchor_id in anchor_ids:
		valid.append(str(anchor_id))
	valid.append("camera")
	if value == "camera" or value in actor_ids or value in anchor_ids:
		return {"ok": true, "error": "", "valid_values": []}
	return {
		"ok": false,
		"error": "Invalid look_at '%s'. Valid: %s" % [value, ", ".join(valid)],
		"valid_values": valid,
	}


func get_anchor_ids() -> Array:
	var ids: Array = []
	if location.get("anchors", []) is Array:
		for anchor in location["anchors"]:
			if anchor is Dictionary:
				ids.append(str(anchor.get("id", "")))
	return ids


static func _to_vec3(value: Variant) -> Vector3:
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO

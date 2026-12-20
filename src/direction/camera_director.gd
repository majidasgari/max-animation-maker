class_name CameraDirector
extends RefCounted
## Computes deterministic shot cameras and gentle camera moves from actor head positions.

const DEFAULT_ACTOR_HEIGHT := 1.65
const SHOTS := ["wide", "medium", "close_up", "over_the_shoulder", "two_shot"]
const CAMERA_MOVEMENTS := ["static", "slow_dolly_in", "slow_dolly_out", "pan"]


func compute_camera(
	beat_camera: Dictionary,
	actors: Dictionary,
	location_dict: Dictionary,
	world: Node3D = null
) -> Dictionary:
	var shot := str(beat_camera.get("shot", "medium"))
	if shot not in SHOTS:
		return _err("Invalid shot '%s'." % shot, SHOTS, [])
	var movement := str(beat_camera.get("movement", "static"))
	if movement not in CAMERA_MOVEMENTS:
		return _err("Invalid camera movement '%s'." % movement, CAMERA_MOVEMENTS, [])
	var subject_id := str(beat_camera.get("subject", "")).strip_edges()
	if subject_id.is_empty():
		return _err("Camera subject is missing.", actors.keys(), actors.keys())
	var subject := _actor_info(actors, subject_id)
	if subject.is_empty():
		return _err(
			"Unknown camera subject '%s'. Valid actor_ids: %s" % [subject_id, ", ".join(actors.keys())],
			actors.keys(), actors.keys()
		)

	var feet: Vector3 = subject["position"]
	var head: Vector3 = subject["head_position"]
	var height: float = float(subject["height"])
	var forward: Vector3 = subject["forward"]
	var up := Vector3.UP
	var fov := 42.0
	var position := feet + forward * 2.4 + up * height * 0.8
	var look_at := feet + up * height * 0.65
	var extra := {"subject": subject_id}
	var bounds: Variant = _room_bounds(world)

	match shot:
		"wide":
			position = feet + forward * 4.6 + up * maxf(height * 0.85, 1.25)
			look_at = feet + up * height * 0.55
			fov = 48.0
		"medium":
			position = feet + forward * 2.45 + up * height * 0.82
			look_at = feet + up * height * 0.63
			fov = 42.0
		"close_up":
			position = head + forward * 1.02 + up * 0.04
			look_at = head + up * 0.01
			fov = 36.0
		"over_the_shoulder":
			var over_id := str(beat_camera.get("over_actor", "")).strip_edges()
			if over_id.is_empty():
				return _err("over_actor is required for over_the_shoulder.", actors.keys(), actors.keys())
			var over := _actor_info(actors, over_id)
			if over.is_empty():
				return _err(
					"Unknown over_actor '%s'. Valid actor_ids: %s" % [over_id, ", ".join(actors.keys())],
					actors.keys(), actors.keys()
				)
			var over_head: Vector3 = over["head_position"]
			var to_subject: Vector3 = subject["head_position"] - over_head
			to_subject.y = 0.0
			if to_subject.length_squared() < 0.001:
				to_subject = forward
			to_subject = to_subject.normalized()
			var side: Vector3 = to_subject.cross(up)
			if side.length_squared() < 0.001:
				side = Vector3.RIGHT
			side = side.normalized()
			position = over_head - to_subject * 0.62 + side * 0.34 + up * 0.12
			look_at = head + up * 0.02
			fov = 40.0
			extra["over_actor"] = over_id
		"two_shot":
			var second_id := ""
			var candidate_over := str(beat_camera.get("over_actor", "")).strip_edges()
			if not candidate_over.is_empty() and candidate_over != subject_id and actors.has(candidate_over):
				second_id = candidate_over
			else:
				for aid in actors.keys():
					if str(aid) != subject_id:
						second_id = str(aid)
						break
			if second_id.is_empty():
				# Only one actor is present: fall back to a wide framing of the subject.
				position = feet + forward * 4.1 + up * maxf(height * 0.85, 1.2)
				look_at = feet + up * height * 0.55
				fov = 46.0
			else:
				var second := _actor_info(actors, second_id)
				if second.is_empty():
					return _err("Unknown second actor '%s'." % second_id, actors.keys(), actors.keys())
				var second_feet: Vector3 = second["position"]
				var second_head: Vector3 = second["head_position"]
				var midpoint := (feet + second_feet) * 0.5
				var sep := second_feet - feet
				sep.y = 0.0
				var sep_len := sep.length()
				var side_dir := sep.normalized().cross(up) if sep_len > 0.01 else Vector3.RIGHT
				if side_dir.length_squared() < 0.001:
					side_dir = Vector3.RIGHT
				side_dir = side_dir.normalized()
				var midpoint_height := (look_at_ref(head, second_head, feet, second_feet)) * 0.5
				position = midpoint + side_dir * maxf(3.0, sep_len * 1.6) + up * maxf((height + float(second["height"])) * 0.5 * 0.9, 1.3)
				look_at = Vector3(midpoint.x, midpoint_height, midpoint.z)
				fov = 46.0
				extra["second_actor"] = second_id

	var result := {
		"ok": true,
		"error": "",
		"shot": shot,
		"movement": movement,
		"position": position,
		"look_at": look_at,
		"fov": fov,
		"subject": subject_id,
	}
	for key in extra.keys():
		result[key] = extra[key]
	result["position"] = _clamp_inside_bounds(position, bounds)
	return result


func apply_movement(base: Dictionary, movement: String, t: float) -> Dictionary:
	if movement not in CAMERA_MOVEMENTS:
		return {
			"ok": false,
			"error": "Invalid camera movement '%s'." % movement,
			"valid_values": CAMERA_MOVEMENTS.duplicate(),
			"data": {},
		}
	if base.is_empty() or not base.has("position") or not base.has("look_at"):
		return {"ok": false, "error": "Camera base pose is missing.", "valid_values": [], "data": {}}
	var clamped_t := clampf(t, 0.0, 1.0)
	var position: Vector3 = base["position"]
	var look_at: Vector3 = base["look_at"]
	var fov := float(base.get("fov", 42.0))
	var to_target := look_at - position
	var distance := to_target.length()
	var direction := to_target / maxf(distance, 0.001)
	match movement:
		"static":
			pass
		"slow_dolly_in":
			var move_amount := minf(distance * 0.22 * clamped_t, maxf(distance - 0.45, 0.0))
			position += direction * move_amount
			fov = maxf(fov - 1.2 * clamped_t, 20.0)
		"slow_dolly_out":
			var move_amount := distance * 0.18 * clamped_t
			position -= direction * move_amount
		"pan":
			var right := direction.cross(Vector3.UP)
			if right.length_squared() < 0.001:
				right = Vector3.RIGHT
			right = right.normalized()
			look_at += right * (clamped_t * 0.9)
	return {
		"ok": true,
		"error": "",
		"position": position,
		"look_at": look_at,
		"fov": fov,
		"movement": movement,
		"t": clamped_t,
	}


func _actor_info(actors: Dictionary, actor_id: String) -> Dictionary:
	if not actors.has(actor_id):
		return {}
	var value: Variant = actors[actor_id]
	var node: Node3D = null
	var feet := Vector3.ZERO
	var head := Vector3.ZERO
	var height := DEFAULT_ACTOR_HEIGHT
	var forward := Vector3(0.0, 0.0, -1.0)
	var info: Dictionary = {}
	if value is Node3D:
		node = value as Node3D
		feet = node.global_position if node.is_inside_tree() else node.position
		var basis := node.global_transform.basis if node.is_inside_tree() else node.transform.basis
		forward = -basis.z
		forward.y = 0.0
		if forward.length_squared() < 0.001:
			forward = Vector3(0.0, 0.0, -1.0)
		forward = forward.normalized()
		height = float(node.get_meta("height", DEFAULT_ACTOR_HEIGHT))
		head = feet + Vector3(0.0, height, 0.0)
		var skel := RigNormalizer.find_skeleton(node)
		if skel != null and skel.find_bone("Head") >= 0:
			var head_local := skel.get_bone_global_pose(skel.find_bone("Head")).origin
			head = skel.global_transform * head_local if skel.is_inside_tree() else feet + head_local
			if head.y <= feet.y + 0.2:
				head = feet + Vector3(0.0, height, 0.0)
		info["node"] = node
	elif value is Dictionary:
		info = (value as Dictionary).duplicate(true)
		if info.get("node", null) is Node3D:
			node = info["node"] as Node3D
			feet = node.global_position if node.is_inside_tree() else node.position
		var pval: Variant = info.get("position", info.get("feet_position", null))
		if pval != null:
			feet = _to_vec3(pval)
		height = float(info.get("height", DEFAULT_ACTOR_HEIGHT))
		var hval: Variant = info.get("head_position", info.get("head", null))
		if hval != null:
			head = _to_vec3(hval)
		else:
			head = feet + Vector3(0.0, height, 0.0)
		if info.get("forward", null) != null:
			forward = _to_vec3(info["forward"])
			forward.y = 0.0
			if forward.length_squared() < 0.001:
				forward = Vector3(0.0, 0.0, -1.0)
			forward = forward.normalized()
	else:
		return {}
	if head == Vector3.ZERO:
		head = feet + Vector3(0.0, height, 0.0)
	return {
		"node": node,
		"position": feet,
		"head_position": head,
		"height": height,
		"forward": forward,
	}


func _room_bounds(world: Node3D) -> Variant:
	if world == null or not is_instance_valid(world):
		return null
	if world.has_method("has_room_bounds") and world.has_method("get_room_bounds"):
		if bool(world.call("has_room_bounds")):
			return world.call("get_room_bounds")
	return null


func _clamp_inside_bounds(position: Vector3, bounds_value: Variant) -> Vector3:
	if not (bounds_value is AABB):
		return position
	var bounds := bounds_value as AABB
	if bounds.size.x <= 0.0 or bounds.size.z <= 0.0:
		return position
	var margin := 0.26
	var out := position
	out.x = clampf(out.x, bounds.position.x + margin, bounds.position.x + bounds.size.x - margin)
	out.z = clampf(out.z, bounds.position.z + margin, bounds.position.z + bounds.size.z - margin)
	out.y = clampf(out.y, 0.35, 2.75)
	return out


func look_at_ref(head_a: Vector3, head_b: Vector3, feet_a: Vector3, feet_b: Vector3) -> float:
	# Height of the visual midpoint between both actors' chests/heads.
	var chest_a := lerpf(feet_a.y, head_a.y, 0.62)
	var chest_b := lerpf(feet_b.y, head_b.y, 0.62)
	return chest_a + chest_b


func _to_vec3(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO


func _err(message: String, valid_values: Array, actor_ids: Array) -> Dictionary:
	return {
		"ok": false,
		"error": message,
		"valid_values": valid_values.duplicate(),
		"actor_ids": actor_ids.duplicate(),
	}

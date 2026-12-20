class_name ActionExecutor
extends RefCounted
## Deterministic immediate actions plus live NavMesh-driven motion for one actor.

const MOVEMENT_ACTIONS := ["walk_to", "enter", "exit", "run", "walk_slow"]
const MOVEMENT_SPEEDS := {
	"walk_to": 1.45,
	"enter": 1.35,
	"exit": 1.35,
	"run": 3.0,
	"walk_slow": 0.8,
}

var scene_manager: SceneManager
var _cancel_generation: int = 0


func _init(p_scene_manager: SceneManager = null) -> void:
	scene_manager = p_scene_manager


func cancel_all_actions() -> void:
	_cancel_generation += 1


func apply_action_immediate(actor_node: Node3D, action_dict: Dictionary, anchor_system: AnchorSystem) -> Dictionary:
	if actor_node == null or not is_instance_valid(actor_node):
		return _err("Actor node is null.")
	if not (action_dict is Dictionary):
		return _err("Action must be a dictionary.")
	var action_name := str(action_dict.get("action", "")).strip_edges()
	if action_name not in HumanoidActions.ACTION_NAMES:
		return _err(
			"Invalid action '%s'. Valid actions: %s" % [action_name, ", ".join(HumanoidActions.ACTION_NAMES)],
			HumanoidActions.ACTION_NAMES
		)
	var system: AnchorSystem = anchor_system if anchor_system != null else AnchorSystem.new()
	var target_anchor_id := str(action_dict.get("target_anchor", "")).strip_edges()
	var anchor: Dictionary = {}
	var final_position := actor_node.position
	var final_yaw := actor_node.rotation.y
	var path := PackedVector3Array()
	var arrival_action := ""

	if not target_anchor_id.is_empty():
		anchor = system.get_anchor(target_anchor_id)
		if anchor.is_empty():
			return _err(
				"Unknown target_anchor '%s'. Valid: %s" % [target_anchor_id, ", ".join(system.get_anchor_ids())],
				system.get_anchor_ids()
			)
		var supported: Array = anchor.get("supported_actions", []) if anchor.get("supported_actions", []) is Array else []
		if action_name not in supported:
			return _err(
				"Action '%s' is not supported by anchor '%s'. Supported rules: %s" % [
					action_name, target_anchor_id, ", ".join(supported)
				],
				supported
			)
		final_position = system.resolve_position(target_anchor_id)
		final_yaw = system.yaw_for_anchor(target_anchor_id)
		if scene_manager != null:
			var actor_id := str(actor_node.get_meta("actor_id", ""))
			if not actor_id.is_empty():
				path = scene_manager.compute_path(actor_node.position, final_position)
				scene_manager.update_actor_pose(actor_id, final_position, final_yaw, target_anchor_id)
			else:
				actor_node.position = final_position
				actor_node.rotation = Vector3(0.0, final_yaw, 0.0)
		else:
			actor_node.position = final_position
			actor_node.rotation = Vector3(0.0, final_yaw, 0.0)

	# Apply body placement for movement actions and report the base action at the destination.
	if action_name in MOVEMENT_ACTIONS:
		if not target_anchor_id.is_empty() and not anchor.is_empty():
			arrival_action = _arrival_action_for_kind(str(anchor.get("kind", "")))
		else:
			# No destination was supplied: remain in place and play the locomotion clip in place.
			arrival_action = action_name

	# Apply expression before the visual clip so Humanizer morph targets update first.
	var applied_expression := ""
	if action_dict.has("expression"):
		applied_expression = str(action_dict.get("expression", "neutral"))
		_apply_expression(actor_node, applied_expression)

	var look_at_value := str(action_dict.get("look_at", "")).strip_edges()
	var look_result: Dictionary = {}
	if not look_at_value.is_empty():
		look_result = _apply_look_at(actor_node, look_at_value, system)
		if not bool(look_result.get("ok", false)):
			return look_result

	var clip_action := arrival_action if not arrival_action.is_empty() and action_name in MOVEMENT_ACTIONS else action_name
	var animation_played := HumanoidActions.play_action(actor_node, clip_action, 0.2)
	actor_node.set_meta("last_action", action_name)
	if not arrival_action.is_empty():
		actor_node.set_meta("arrival_action", arrival_action)
	if not applied_expression.is_empty():
		actor_node.set_meta("expression", applied_expression)

	var result := {
		"ok": true,
		"error": "",
		"action": action_name,
		"actor_id": str(actor_node.get_meta("actor_id", "")),
		"animation_played": animation_played,
		"clip_action": clip_action,
		"arrival_action": arrival_action,
		"target_anchor": target_anchor_id,
		"final_position": actor_node.position,
		"final_yaw": actor_node.rotation.y,
		"expression": applied_expression,
		"look_at": look_result,
		"path_point_count": path.size(),
	}
	if not anchor.is_empty():
		result["anchor_kind"] = str(anchor.get("kind", ""))
		if str(anchor.get("kind", "")) == "lean_surface":
			var contact_offset := float(anchor.get("contact_offset", 0.28))
			result["contact_offset"] = contact_offset
			result["wall_clearance"] = contact_offset
			actor_node.set_meta("contact_offset", contact_offset)
		if str(anchor.get("kind", "")) == "sit":
			var seat_height := float(anchor.get("seat_height", 0.46))
			result["seat_height"] = seat_height
			actor_node.set_meta("seat_height", seat_height)
			# Root remains on the anchor floor point (y=0); the seated clip handles hip height.
			actor_node.position.y = 0.0
	return result


func start_action_async(
	actor_node: Node3D,
	action_dict: Dictionary,
	anchor_system: AnchorSystem,
	_beat_duration: float = 0.0
) -> Dictionary:
	if actor_node == null or not is_instance_valid(actor_node):
		return _err("Actor node is null.")
	var action_name := str(action_dict.get("action", "")).strip_edges()
	if action_name not in MOVEMENT_ACTIONS:
		return apply_action_immediate(actor_node, action_dict, anchor_system)
	var target_anchor_id := str(action_dict.get("target_anchor", "")).strip_edges()
	if target_anchor_id.is_empty():
		return apply_action_immediate(actor_node, action_dict, anchor_system)
	var system: AnchorSystem = anchor_system if anchor_system != null else AnchorSystem.new()
	var anchor := system.get_anchor(target_anchor_id)
	if anchor.is_empty():
		return _err(
			"Unknown target_anchor '%s'. Valid: %s" % [target_anchor_id, ", ".join(system.get_anchor_ids())],
			system.get_anchor_ids()
		)
	var supported: Array = anchor.get("supported_actions", []) if anchor.get("supported_actions", []) is Array else []
	if action_name not in supported:
		return _err(
			"Action '%s' is not supported by anchor '%s'." % [action_name, target_anchor_id],
			supported
		)
	if not actor_node.is_inside_tree():
		return apply_action_immediate(actor_node, action_dict, anchor_system)
	var tree := actor_node.get_tree()
	if tree == null:
		return apply_action_immediate(actor_node, action_dict, anchor_system)

	var end_position := system.resolve_position(target_anchor_id)
	var end_yaw := system.yaw_for_anchor(target_anchor_id)
	var start_position := actor_node.position
	var path := PackedVector3Array()
	if scene_manager != null:
		path = scene_manager.compute_path(start_position, end_position)
	else:
		path.append(start_position)
		path.append(end_position)
	if path.size() < 2:
		path = PackedVector3Array([start_position, end_position])
	if path[0].distance_to(start_position) > 0.05:
		path.insert(0, start_position)
	path[path.size() - 1] = end_position

	var agent := actor_node.get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if agent != null and scene_manager != null and scene_manager.is_navigation_ready():
		agent.set_navigation_map(scene_manager.get_navigation_map())
		var parent_node := actor_node.get_parent() as Node3D
		agent.target_position = parent_node.to_global(end_position) if parent_node != null else end_position
	var expression := str(action_dict.get("expression", ""))
	if not expression.is_empty():
		_apply_expression(actor_node, expression)
	HumanoidActions.play_action(actor_node, action_name, 0.2)
	actor_node.set_meta("last_action", action_name)

	var generation := _cancel_generation
	var speed := float(MOVEMENT_SPEEDS.get(action_name, 1.45))
	var next_index := 1
	var last_tick := Time.get_ticks_msec()
	while next_index < path.size():
		if generation != _cancel_generation or not is_instance_valid(actor_node) or not actor_node.is_inside_tree():
			return {"ok": false, "error": "Action cancelled.", "cancelled": true}
		await tree.process_frame
		if generation != _cancel_generation or not is_instance_valid(actor_node):
			return {"ok": false, "error": "Action cancelled.", "cancelled": true}
		var now := Time.get_ticks_msec()
		var delta := clampf(float(now - last_tick) / 1000.0, 0.0, 0.1)
		last_tick = now
		var step := speed * delta
		var remaining := step
		while remaining > 0.0 and next_index < path.size():
			var target := path[next_index]
			var pos := actor_node.position
			var diff := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
			var dist := diff.length()
			if dist <= 0.001:
				next_index += 1
				continue
			var move_dir := diff / dist
			actor_node.rotation.y = lerp_angle(actor_node.rotation.y, atan2(-move_dir.x, -move_dir.z), clampf(delta * 10.0, 0.0, 1.0))
			if remaining >= dist:
				actor_node.position = Vector3(target.x, actor_node.position.y, target.z)
				remaining -= dist
				next_index += 1
			else:
				var advanced := pos + move_dir * remaining
				actor_node.position = Vector3(advanced.x, actor_node.position.y, advanced.z)
				remaining = 0.0
	actor_node.position = Vector3(end_position.x, end_position.y, end_position.z)
	actor_node.rotation = Vector3(0.0, end_yaw, 0.0)
	if scene_manager != null:
		var actor_id := str(actor_node.get_meta("actor_id", ""))
		if not actor_id.is_empty():
			scene_manager.update_actor_pose(actor_id, actor_node.position, end_yaw, target_anchor_id)

	var arrival_action := _arrival_action_for_kind(str(anchor.get("kind", "")))
	var look_result: Dictionary = {}
	var look_at_value := str(action_dict.get("look_at", "")).strip_edges()
	if not look_at_value.is_empty():
		look_result = _apply_look_at(actor_node, look_at_value, system)
	HumanoidActions.play_action(actor_node, arrival_action, 0.2)
	actor_node.set_meta("arrival_action", arrival_action)
	if not expression.is_empty():
		actor_node.set_meta("expression", expression)
	return {
		"ok": true,
		"error": "",
		"action": action_name,
		"actor_id": str(actor_node.get_meta("actor_id", "")),
		"animation_played": true,
		"clip_action": arrival_action,
		"arrival_action": arrival_action,
		"target_anchor": target_anchor_id,
		"final_position": actor_node.position,
		"final_yaw": actor_node.rotation.y,
		"expression": expression,
		"look_at": look_result,
		"path_point_count": path.size(),
		"path": path,
	}


func _arrival_action_for_kind(kind: String) -> String:
	if kind == "sit":
		return "sit"
	if kind == "lean_surface":
		return "lean_back"
	return "stand"


func _apply_expression(actor_node: Node3D, expression_name: String) -> void:
	if expression_name not in BeatTimeline.EXPRESSIONS:
		return
	actor_node.set_meta("expression", expression_name)
	var recipe: Dictionary = actor_node.get_meta("recipe", {}) if actor_node.has_meta("recipe") else {}
	var engine := str(recipe.get("engine", "humanizer"))
	if engine == "humanizer":
		if actor_node.has_meta("live") and actor_node.get_meta("live") != null:
			HumanizerAdapter.apply_morphology_fast(actor_node.get_meta("live"), recipe, expression_name)
	else:
		VRMAdapter.apply_expression(actor_node, expression_name)


func _apply_look_at(actor_node: Node3D, look_at_value: String, anchor_system: AnchorSystem) -> Dictionary:
	var target_position := Vector3.ZERO
	var target_kind := "anchor"
	if look_at_value == "camera":
		target_kind = "camera"
		if scene_manager != null and scene_manager.get_camera() != null:
			var cam := scene_manager.get_camera()
			target_position = cam.global_position if cam.is_inside_tree() else cam.position
		else:
			var vp := actor_node.get_viewport()
			if vp != null and vp.get_camera_3d() != null:
				target_position = vp.get_camera_3d().global_position
			else:
				return {"ok": true, "method": "none", "target": "camera", "error": ""}
	elif look_at_value in ["", "none"]:
		return {"ok": true, "method": "none", "target": look_at_value, "error": ""}
	else:
		var other := _find_actor_node(actor_node, look_at_value)
		if other != null:
			target_kind = "actor_id"
			var head_height := 1.5
			var skel := RigNormalizer.find_skeleton(other)
			if skel != null and skel.find_bone("Head") >= 0:
				var head_local := skel.get_bone_global_pose(skel.find_bone("Head")).origin
				target_position = skel.global_transform * head_local if skel.is_inside_tree() else other.position + head_local
			else:
				target_position = (other.global_position if other.is_inside_tree() else other.position) + Vector3(0.0, head_height, 0.0)
		else:
			var anchor := anchor_system.get_anchor(look_at_value)
			if anchor.is_empty():
				var valid: Array = anchor_system.get_anchor_ids()
				valid.append("camera")
				return {
					"ok": false,
					"error": "Invalid look_at '%s'. Valid: %s" % [look_at_value, ", ".join(valid)],
					"valid_values": valid,
				}
			target_kind = str(anchor.get("kind", "anchor"))
			target_position = anchor_system.resolve_position(look_at_value)
			if target_kind != "look_target":
				target_position.y += 1.45

	var skel := RigNormalizer.find_skeleton(actor_node)
	if skel == null:
		return {"ok": true, "method": "none", "target": look_at_value, "target_kind": target_kind, "error": "No skeleton."}
	if not ClassDB.class_exists("LookAtModifier3D"):
		var bone_idx := skel.find_bone("Head")
		if bone_idx < 0:
			return {"ok": true, "method": "none", "target": look_at_value, "target_kind": target_kind, "error": "Head bone not found."}
		var local_target := target_position
		if skel.is_inside_tree():
			local_target = skel.to_local(target_position)
		var head_pose := skel.get_bone_global_pose(bone_idx).origin
		var direction := local_target - head_pose
		var horizontal := Vector2(direction.x, direction.z).length()
		var yaw := clampf(atan2(-direction.x, -direction.z), deg_to_rad(-65.0), deg_to_rad(65.0))
		var pitch := clampf(atan2(direction.y, maxf(horizontal, 0.001)), deg_to_rad(-35.0), deg_to_rad(35.0))
		var base := skel.get_bone_pose_rotation(bone_idx)
		var pose := (base * Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch)).normalized()
		skel.set_bone_pose_rotation(bone_idx, pose)
		return {
			"ok": true,
			"method": "HeadBone",
			"target": look_at_value,
			"target_kind": target_kind,
			"target_position": target_position,
			"yaw": yaw,
			"pitch": pitch,
		}

	var target := skel.get_node_or_null("HumanoidLookTarget") as Node3D
	if target == null:
		target = Node3D.new()
		target.name = "HumanoidLookTarget"
		skel.add_child(target)
	if skel.is_inside_tree():
		target.global_position = target_position
	else:
		target.position = target_position - skel.position
	var modifier := skel.get_node_or_null("LookAtModifier3D") as SkeletonModifier3D
	if modifier == null:
		modifier = ClassDB.instantiate("LookAtModifier3D") as SkeletonModifier3D
		modifier.name = "LookAtModifier3D"
		skel.add_child(modifier)
	modifier.call("set", "bone_name", "Head")
	modifier.call("set", "target_node", skel.get_path_to(target))
	# BoneAxis.BONE_AXIS_MINUS_Z = 5, Vector3.Axis.Y = 1.
	modifier.call("set", "forward_axis", 5)
	modifier.call("set", "primary_rotation_axis", 1)
	modifier.call("set", "duration", 0.16)
	modifier.call("set", "use_secondary_rotation", true)
	modifier.call("set", "use_angle_limitation", true)
	modifier.call("set", "primary_limit_angle", deg_to_rad(65.0))
	modifier.call("set", "secondary_limit_angle", deg_to_rad(35.0))
	return {
		"ok": true,
		"method": "LookAtModifier3D",
		"target": look_at_value,
		"target_kind": target_kind,
		"target_position": target_position,
		"modifier": modifier,
		"target_node": target,
	}


func _find_actor_node(actor_node: Node3D, actor_id: String) -> Node3D:
	if scene_manager != null:
		var managed := scene_manager.get_actor_node(actor_id)
		if managed != null:
			return managed
	if actor_node != null and str(actor_node.get_meta("actor_id", "")) == actor_id:
		return actor_node
	var search_root: Node = null
	if actor_node != null and actor_node.is_inside_tree():
		search_root = actor_node.get_tree().current_scene
		if search_root == null:
			search_root = actor_node.get_tree().root
	if search_root == null and actor_node != null:
		search_root = actor_node.get_parent()
	if search_root == null:
		return null
	var stack: Array[Node] = [search_root]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current.has_meta("actor_id") and str(current.get_meta("actor_id")) == actor_id and current is Node3D:
			return current as Node3D
		for child in current.get_children():
			stack.append(child)
	return null


static func _err(message: String, valid_values: Array = []) -> Dictionary:
	return {"ok": false, "error": message, "valid_values": valid_values.duplicate()}

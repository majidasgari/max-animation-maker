class_name MotionLibrary
extends RefCounted
## Local motion library (Phase 5): stores generated/cached motions through
## AssetCache and maps GLB/BVH motions onto the standard humanoid bone names.
##
## The mapper never touches the network. It returns playable Animation clips
## whose tracks target `skeleton_path:BoneName` paths (default "Skeleton3D").

const DEFAULT_SKELETON_PATH := "Skeleton3D"
const DEFAULT_BVH_POSITION_SCALE := 0.01
const FALLBACK_BONE_NAMES := [
	"Root", "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftEye", "RightEye", "Jaw",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
]
const BONE_ALIASES := {
	"pelvis": "Hips",
	"spine1": "Chest",
	"spine2": "UpperChest",
	"chest": "Chest",
	"upperchest": "UpperChest",
	"neck1": "Neck",
	"leftarm": "LeftUpperArm",
	"leftforearm": "LeftLowerArm",
	"lefthand": "LeftHand",
	"rightarm": "RightUpperArm",
	"rightforearm": "RightLowerArm",
	"righthand": "RightHand",
	"leftupleg": "LeftUpperLeg",
	"leftleg": "LeftLowerLeg",
	"leftfoot": "LeftFoot",
	"lefttoebase": "LeftToes",
	"lefttoe": "LeftToes",
	"rightupleg": "RightUpperLeg",
	"rightleg": "RightLowerLeg",
	"rightfoot": "RightFoot",
	"righttoebase": "RightToes",
	"righttoe": "RightToes",
	"lefteye": "LeftEye",
	"righteye": "RightEye",
	"jaw": "Jaw",
}

var cache: AssetCache
var _bone_aliases: Dictionary = {}


func _init(p_cache: AssetCache = null) -> void:
	cache = p_cache if p_cache != null else AssetCache.new()


func store_motion(entry: Dictionary) -> Dictionary:
	return cache.store_entry(entry)


func find_motion(prompt: String, options: Dictionary = {}) -> Dictionary:
	return cache.find_by_query("motion", prompt, options)


func list_motions() -> Array:
	return cache.list_entries("motion")


func get_motion_library() -> Array:
	return list_motions()


func map_to_humanoid(motion_entry: Dictionary, options: Dictionary = {}) -> Dictionary:
	if motion_entry.is_empty():
		return _error_result("Motion entry is empty.", "", motion_entry)
	var path := str(motion_entry.get("path", "")).strip_edges()
	if path.is_empty():
		return _error_result("Motion entry has no file path.", "", motion_entry)
	if not _is_safe_motion_path(path):
		return _error_result("Motion path must stay inside user:// or res://: %s" % path, path, motion_entry)
	if not FileAccess.file_exists(path):
		return _error_result("Motion file not found: %s" % path, path, motion_entry)
	var extension := path.get_extension().to_lower()
	var format_value := str(motion_entry.get("format", "")).strip_edges().to_lower()
	if extension == "bvh" or (extension.is_empty() and format_value == "bvh"):
		return _map_bvh(motion_entry, path, options)
	if extension in ["glb", "gltf"] or format_value == "glb":
		return _map_glb(motion_entry, path, options)
	return _error_result("Unsupported motion format '%s'. Supported: bvh, glb." % extension, path, motion_entry)


func _map_glb(motion_entry: Dictionary, path: String, options: Dictionary) -> Dictionary:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var append_error := document.append_from_file(_absolute(path), state)
	if append_error != OK:
		return _error_result("Could not load GLB motion '%s' (error %d)." % [path, append_error], path, motion_entry)
	var scene: Node = document.generate_scene(state)
	if scene == null:
		return _error_result("GLB motion '%s' produced no scene." % path, path, motion_entry)
	var players := _collect_animation_players(scene)
	var clips: Array = []
	var warnings: Array[String] = []
	var available_bones: Array = []
	var seen_clips: Dictionary = {}
	var seen_bones: Dictionary = {}
	var available_animations: Array = []
	for player in players:
		for animation_name_variant in player.get_animation_list():
			var animation_name := str(animation_name_variant)
			available_animations.append(animation_name)
			if seen_clips.has(animation_name):
				continue
			var source := player.get_animation(animation_name)
			if source == null:
				continue
			var animation := source.duplicate(true) as Animation
			if animation == null:
				continue
			var mapped_tracks := 0
			for track_index in range(animation.get_track_count() - 1, -1, -1):
				var raw_path := str(animation.track_get_path(track_index))
				var colon := raw_path.find(":")
				if colon < 0:
					animation.remove_track(track_index)
					continue
				var bone_part := raw_path.substr(colon + 1)
				var suffix := ""
				var slash := bone_part.find("/")
				if slash >= 0:
					suffix = bone_part.substr(slash)
					bone_part = bone_part.substr(0, slash)
				if not seen_bones.has(bone_part):
					seen_bones[bone_part] = true
					available_bones.append(bone_part)
				var mapped_name := _map_bone_name(bone_part)
				if mapped_name.is_empty():
					animation.remove_track(track_index)
					continue
				var target_node := str(options.get("skeleton_path", DEFAULT_SKELETON_PATH)).strip_edges()
				if target_node.is_empty():
					target_node = DEFAULT_SKELETON_PATH
				animation.track_set_path(track_index, NodePath(target_node + ":" + mapped_name + suffix))
				mapped_tracks += 1
			if mapped_tracks <= 0:
				warnings.append("Animation '%s' was skipped because it has no humanoid-mappable bone tracks." % animation_name)
				continue
			animation.resource_name = animation_name
			clips.append(animation)
			seen_clips[animation_name] = true
	scene.free()
	if clips.is_empty():
		var available_text := ", ".join(available_animations) if not available_animations.is_empty() else "none"
		var bones_text := ", ".join(available_bones) if not available_bones.is_empty() else "none"
		return _error_result(
			"GLB motion has no humanoid-mappable animation clips. Animations: %s. Available bones: %s." % [available_text, bones_text],
			path,
			motion_entry,
			{"available_bones": available_bones, "available_animations": available_animations, "warnings": warnings}
		)
	var result := _base_result(motion_entry, path, "glb", warnings)
	result["ok"] = true
	result["error"] = ""
	result["clips"] = clips
	result["available_bones"] = available_bones
	return result


func _map_bvh(motion_entry: Dictionary, path: String, options: Dictionary) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _error_result("Could not read BVH motion: %s" % path, path, motion_entry)
	var parser := BVHParser.new()
	var parsed := parser.parse(file.get_as_text())
	file.close()
	if not bool(parsed.get("ok", false)):
		return _error_result("BVH parse error: %s" % str(parsed.get("error", "unknown error")), path, motion_entry)
	var joints: Array = parsed.get("joints", [])
	var frame_count := int(parsed.get("frame_count", 0))
	var frame_time := float(parsed.get("frame_time", 0.0))
	if frame_count <= 0:
		return _error_result("BVH motion has no frames.", path, motion_entry)
	if frame_time <= 0.0:
		return _error_result("BVH motion has an invalid Frame Time.", path, motion_entry)
	var mapped_joints: Array = []
	var unmapped_names: Array = []
	var available_bones: Array = []
	var mapped_bone_names: Array = []
	for joint_variant in joints:
		if not (joint_variant is Dictionary):
			continue
		var joint: Dictionary = joint_variant
		var joint_name := str(joint.get("name", ""))
		available_bones.append(joint_name)
		var mapped_name := _map_bone_name(joint_name)
		if mapped_name.is_empty():
			unmapped_names.append(joint_name)
			continue
		mapped_joints.append({"joint": joint, "bone": mapped_name})
		if mapped_name not in mapped_bone_names:
			mapped_bone_names.append(mapped_name)
	if mapped_joints.is_empty():
		return _error_result(
			"BVH bone names could not be mapped to the humanoid skeleton. Available bones: %s." % ", ".join(available_bones),
			path,
			motion_entry,
			{"available_bones": available_bones}
		)
	var warnings: Array[String] = []
	if not unmapped_names.is_empty():
		warnings.append("BVH joints not mapped to humanoid bones: %s." % ", ".join(unmapped_names))
	var animation := Animation.new()
	animation.length = maxf(float(frame_count - 1) * frame_time, frame_time)
	animation.loop_mode = Animation.LOOP_LINEAR
	var clip_name := str(motion_entry.get("name", options.get("name", "motion"))).strip_edges()
	if clip_name.is_empty():
		clip_name = "motion"
	animation.resource_name = clip_name
	var skeleton_prefix := str(options.get("skeleton_path", DEFAULT_SKELETON_PATH)).strip_edges()
	if skeleton_prefix.is_empty():
		skeleton_prefix = DEFAULT_SKELETON_PATH
	var position_scale := float(options.get("bvh_position_scale", options.get("position_scale", DEFAULT_BVH_POSITION_SCALE)))
	if position_scale <= 0.0:
		position_scale = DEFAULT_BVH_POSITION_SCALE
	var rotation_tracks := 0
	for mapped_variant in mapped_joints:
		var mapped: Dictionary = mapped_variant
		var joint: Dictionary = mapped.get("joint", {})
		var bone_name := str(mapped.get("bone", ""))
		var channels: Array = joint.get("channels", [])
		if _joint_has_rotation(channels):
			var track := animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(track, NodePath(skeleton_prefix + ":" + bone_name))
			for frame_index in range(frame_count):
				var rotation := _bvh_rotation(joint, frame_index)
				animation.rotation_track_insert_key(track, float(frame_index) * frame_time, rotation)
			rotation_tracks += 1
		if bone_name in ["Hips", "Root"] and _joint_has_position(channels):
			var position_track := animation.add_track(Animation.TYPE_POSITION_3D)
			animation.track_set_path(position_track, NodePath(skeleton_prefix + ":" + bone_name))
			for frame_index in range(frame_count):
				animation.position_track_insert_key(
					position_track,
					float(frame_index) * frame_time,
					_bvh_position(joint, frame_index, position_scale)
				)
	if rotation_tracks == 0:
		return _error_result(
			"BVH has humanoid bone names but no usable rotation channels. Available bones: %s." % ", ".join(available_bones),
			path,
			motion_entry,
			{"available_bones": available_bones}
		)
	var result := _base_result(motion_entry, path, "bvh", warnings)
	result["ok"] = true
	result["error"] = ""
	result["clips"] = [animation]
	result["available_bones"] = available_bones
	result["mapped_bones"] = mapped_bone_names
	result["frame_count"] = frame_count
	result["frame_time"] = frame_time
	return result


func _base_result(motion_entry: Dictionary, path: String, format_value: String, warnings: Array[String]) -> Dictionary:
	return {
		"ok": false,
		"error": "",
		"clips": [],
		"source_path": path,
		"format": format_value,
		"license": str(motion_entry.get("license", "")),
		"source": str(motion_entry.get("source", "")),
		"warnings": warnings.duplicate(),
		"available_bones": [],
	}


func _error_result(message: String, path: String, motion_entry: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var empty_warnings: Array[String] = []
	var result := _base_result(motion_entry, path, str(motion_entry.get("format", "")), empty_warnings)
	result["ok"] = false
	result["error"] = message
	for key in extra.keys():
		result[key] = extra[key]
	return result


func _collect_animation_players(root: Node) -> Array[AnimationPlayer]:
	var out: Array[AnimationPlayer] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is AnimationPlayer:
			out.append(current as AnimationPlayer)
		for child in current.get_children():
			stack.append(child)
	return out


func _joint_has_rotation(channels: Array) -> bool:
	for channel_variant in channels:
		if _rotation_axis(str(channel_variant)) != Vector3.ZERO:
			return true
	return false


func _joint_has_position(channels: Array) -> bool:
	for channel_variant in channels:
		if str(channel_variant).to_lower().ends_with("position"):
			return true
	return false


func _bvh_rotation(joint: Dictionary, frame_index: int) -> Quaternion:
	var rotation := Quaternion.IDENTITY
	var channels: Array = joint.get("channels", [])
	var values: Dictionary = joint.get("values", {})
	for channel_variant in channels:
		var channel := str(channel_variant)
		var axis := _rotation_axis(channel)
		if axis == Vector3.ZERO:
			continue
		var samples: Array = values.get(channel, [])
		var degrees := 0.0
		if frame_index < samples.size():
			degrees = float(samples[frame_index])
		rotation = rotation * Quaternion(axis, deg_to_rad(degrees))
	return rotation.normalized()


func _bvh_position(joint: Dictionary, frame_index: int, scale: float) -> Vector3:
	var offset_value: Variant = joint.get("offset", [0.0, 0.0, 0.0])
	var offset := Vector3.ZERO
	if offset_value is Array and (offset_value as Array).size() >= 3:
		offset = Vector3(float(offset_value[0]), float(offset_value[1]), float(offset_value[2]))
	var position := offset * scale
	var channels: Array = joint.get("channels", [])
	var values: Dictionary = joint.get("values", {})
	for channel_variant in channels:
		var channel := str(channel_variant)
		var lower := channel.to_lower()
		if not lower.ends_with("position"):
			continue
		var samples: Array = values.get(channel, [])
		var amount := 0.0
		if frame_index < samples.size():
			amount = float(samples[frame_index])
		match lower.substr(0, 1):
			"x":
				position.x += amount * scale
			"y":
				position.y += amount * scale
			"z":
				position.z += amount * scale
	return position


func _rotation_axis(channel: String) -> Vector3:
	var lower := channel.to_lower()
	if not lower.ends_with("rotation"):
		return Vector3.ZERO
	match lower.substr(0, 1):
		"x":
			return Vector3.RIGHT
		"y":
			return Vector3.UP
		"z":
			return Vector3.BACK
	return Vector3.ZERO


func _map_bone_name(raw_name: String) -> String:
	var key := _normalize_bone_key(raw_name)
	if key.is_empty():
		return ""
	_ensure_bone_aliases()
	if _bone_aliases.has(key):
		return str(_bone_aliases[key])
	return ""


func _ensure_bone_aliases() -> void:
	if not _bone_aliases.is_empty():
		return
	for bone_name in _standard_bone_names():
		_bone_aliases[_normalize_bone_key(bone_name)] = bone_name
	for alias in BONE_ALIASES.keys():
		_bone_aliases[_normalize_bone_key(str(alias))] = str(BONE_ALIASES[alias])


func _standard_bone_names() -> Array:
	var names: Array = []
	var profile := SkeletonProfileHumanoid.new()
	var count := profile.get_bone_size()
	for i in range(count):
		var bone_name := str(profile.get_bone_name(i)).strip_edges()
		if not bone_name.is_empty():
			names.append(bone_name)
	if names.is_empty():
		names.append_array(FALLBACK_BONE_NAMES)
	return names


func _normalize_bone_key(raw_name: String) -> String:
	var value := raw_name.strip_edges().to_lower()
	var colon := value.rfind(":")
	if colon >= 0:
		value = value.substr(colon + 1)
	value = value.replace(" ", "").replace("_", "").replace("-", "").replace(".", "")
	for prefix in ["mixamorig", "bip001", "bip01", "armature"]:
		if value.begins_with(prefix):
			value = value.substr(prefix.length())
			while not value.is_empty() and value.substr(0, 1).is_valid_int():
				value = value.substr(1)
			break
	return value


func _is_safe_motion_path(path: String) -> bool:
	if path.contains("\\") or path.contains(".."):
		return false
	var serializer := ProjectSerializer.new()
	return serializer.is_safe_path(path, PackedStringArray(["user://", "res://"]))


func _absolute(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


class BVHParser extends RefCounted:
	var tokens: Array = []
	var position: int = 0
	var joints: Array = []
	var error: String = ""
	var frame_count: int = 0
	var frame_time: float = 0.0
	var channel_count: int = 0

	func parse(text: String) -> Dictionary:
		var regex := RegEx.new()
		regex.compile("[{}]|[^\\s{}]+")
		tokens.clear()
		for match_result in regex.search_all(text):
			tokens.append(match_result.get_string())
		position = 0
		joints.clear()
		error = ""
		frame_count = 0
		frame_time = 0.0
		channel_count = 0
		if _next() != "HIERARCHY":
			return _failed("Expected HIERARCHY at the start of the BVH file.")
		if _next() != "ROOT":
			return _failed("Expected ROOT after HIERARCHY.")
		var root_name := _next()
		if root_name.is_empty():
			return _failed("ROOT has no joint name.")
		_parse_joint(root_name, -1)
		if not error.is_empty():
			return _failed(error)
		var motion_token := _next()
		if motion_token != "MOTION":
			return _failed("Expected MOTION after the joint hierarchy (got '%s')." % motion_token)
		var frames_label := _next()
		if frames_label == "Frames:":
			frame_count = int(_next())
		elif frames_label == "Frames":
			var frames_value := _next()
			if frames_value == ":":
				frame_count = int(_next())
			else:
				frame_count = int(frames_value)
		else:
			return _failed("Expected 'Frames:' in the BVH MOTION section.")
		if _next() != "Frame" or _next() != "Time:":
			return _failed("Expected 'Frame Time:' in the BVH MOTION section.")
		frame_time = float(_next())
		if frame_count <= 0:
			return _failed("BVH file declares no frames.")
		if frame_time <= 0.0:
			return _failed("BVH Frame Time must be positive.")
		channel_count = 0
		for joint_variant in joints:
			var joint: Dictionary = joint_variant
			var channels: Array = joint.get("channels", [])
			channel_count += channels.size()
			var values: Dictionary = {}
			for channel_variant in channels:
				values[str(channel_variant)] = []
			joint["values"] = values
		var needed := frame_count * channel_count
		if tokens.size() - position < needed:
			return _failed("BVH motion data is incomplete: expected %d values, found %d." % [needed, tokens.size() - position])
		for _frame_index in range(frame_count):
			for joint_variant in joints:
				var joint: Dictionary = joint_variant
				var channels: Array = joint.get("channels", [])
				var values: Dictionary = joint.get("values", {})
				for channel_variant in channels:
					var channel := str(channel_variant)
					var sample := _next()
					var samples: Array = values.get(channel, [])
					samples.append(float(sample))
					values[channel] = samples
				joint["values"] = values
		return {
			"ok": true,
			"error": "",
			"joints": joints,
			"frame_count": frame_count,
			"frame_time": frame_time,
			"channel_count": channel_count,
		}

	func _parse_joint(joint_name: String, parent_index: int) -> int:
		if _next() != "{":
			error = "Expected '{' after joint '%s'." % joint_name
			return -1
		var joint: Dictionary = {
			"name": joint_name,
			"parent": parent_index,
			"offset": [0.0, 0.0, 0.0],
			"channels": [],
			"values": {},
		}
		var joint_index := joints.size()
		joints.append(joint)
		while position < tokens.size():
			var token := _next()
			if token == "}":
				return joint_index
			if token == "OFFSET":
				joint["offset"] = [_float(_next()), _float(_next()), _float(_next())]
			elif token == "CHANNELS":
				var count := int(_next())
				if count < 0 or count > 12:
					error = "Unsupported BVH channel count %d for joint '%s'." % [count, joint_name]
					return joint_index
				var channels: Array = []
				for _i in range(count):
					channels.append(_next())
				joint["channels"] = channels
			elif token == "JOINT":
				var child_name := _next()
				if child_name.is_empty():
					error = "JOINT without a name inside '%s'." % joint_name
					return joint_index
				_parse_joint(child_name, joint_index)
				if not error.is_empty():
					return joint_index
			elif token == "End":
				if _next() != "Site":
					error = "Expected 'End Site' inside '%s'." % joint_name
					return joint_index
				_skip_block()
				if not error.is_empty():
					return joint_index
			else:
				error = "Unexpected BVH token '%s' inside joint '%s'." % [token, joint_name]
				return joint_index
		error = "Unexpected end of BVH hierarchy inside joint '%s'." % joint_name
		return joint_index

	func _skip_block() -> void:
		if _next() != "{":
			error = "Expected '{' after End Site."
			return
		var depth := 1
		while position < tokens.size() and depth > 0:
			var token := _next()
			if token == "{":
				depth += 1
			elif token == "}":
				depth -= 1
		if depth > 0:
			error = "Unterminated End Site block."

	func _next() -> String:
		if position >= tokens.size():
			return ""
		var token := str(tokens[position])
		position += 1
		return token

	func _float(token: String) -> float:
		if token.is_valid_float():
			return float(token)
		return 0.0

	func _failed(message: String) -> Dictionary:
		return {
			"ok": false,
			"error": message,
			"joints": joints,
			"frame_count": frame_count,
			"frame_time": frame_time,
			"channel_count": channel_count,
		}

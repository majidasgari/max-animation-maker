class_name RigNormalizer
extends RefCounted
## Normalizes Humanoid AnimationPlayback across Humanizer and VRM/GLB skeletons.

const PREVIEW_ANIMATIONS := ["idle", "walk", "wave", "sit", "talk"]
const LIB_NAME := &"studio_preview"
const HUMANIZER_ANIM_LIB_PATH := "res://addons/humanizer/data/animations/animations.glb"


static func find_skeleton(root_node: Node) -> Skeleton3D:
	if root_node == null:
		return null
	var gen := root_node.get_node_or_null("GeneralSkeleton")
	if gen is Skeleton3D:
		return gen as Skeleton3D
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Skeleton3D:
			return cur as Skeleton3D
		for child in cur.get_children():
			stack.append(child)
	return null


static func ensure_preview_player(root_node: Node) -> AnimationPlayer:
	var skel := find_skeleton(root_node)
	if skel == null:
		return null

	var existing_tree := root_node.get_node_or_null("AnimationTree") as AnimationTree
	if existing_tree != null:
		existing_tree.active = false

	var player := root_node.get_node_or_null("StudioPreviewPlayer") as AnimationPlayer
	if player == null:
		player = AnimationPlayer.new()
		player.name = "StudioPreviewPlayer"
		root_node.add_child(player)
		player.root_node = player.get_path_to(skel.get_parent())
		player.playback_active = true
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE

	if not player.has_animation_library(LIB_NAME):
		var lib := _build_preview_library(skel)
		player.add_animation_library(LIB_NAME, lib)
	return player


static func play_preview_animation(root_node: Node, anim_name: String) -> bool:
	var normalized := anim_name.to_lower().strip_edges()
	if normalized not in PREVIEW_ANIMATIONS:
		return false
	var player := ensure_preview_player(root_node)
	if player == null:
		return false
	var full_name := "%s/%s" % [String(LIB_NAME), normalized]
	if player.has_animation(full_name):
		player.speed_scale = 0.72 if normalized == "walk" else 1.0
		player.play(full_name, 0.18)
		player.advance(0.0)
		return true
	return false


static func _build_preview_library(skel: Skeleton3D) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var skel_prefix := String(skel.get_parent().get_path_to(skel)) + ":"
	if skel_prefix == ".:":
		skel_prefix = ""

	var idle_anim := _try_copy_humanizer_anim("Idle", skel, skel_prefix)
	if idle_anim == null:
		idle_anim = _make_idle_anim(skel, skel_prefix)
	lib.add_animation("idle", idle_anim)

	var walk_anim := _try_copy_humanizer_anim("Run", skel, skel_prefix)
	if walk_anim == null:
		walk_anim = _make_walk_anim(skel, skel_prefix)
	lib.add_animation("walk", walk_anim)

	lib.add_animation("wave", _make_wave_anim(skel, skel_prefix))
	lib.add_animation("sit", _make_sit_anim(skel, skel_prefix))
	lib.add_animation("talk", _make_talk_anim(skel, skel_prefix))
	return lib


static func _try_copy_humanizer_anim(clip_name: String, skel: Skeleton3D, skel_prefix: String) -> Animation:
	if not ResourceLoader.exists(HUMANIZER_ANIM_LIB_PATH):
		return null
	var src_lib := load(HUMANIZER_ANIM_LIB_PATH) as AnimationLibrary
	if src_lib == null or not src_lib.has_animation(clip_name):
		return null
	var src := src_lib.get_animation(clip_name)
	if src == null:
		return null

	var anim := src.duplicate(true) as Animation
	anim.loop_mode = Animation.LOOP_LINEAR
	# Remove tracks for bones not present on this skeleton and rewrite %GeneralSkeleton: -> skel_prefix.
	for i in range(anim.get_track_count() - 1, -1, -1):
		var path_str := String(anim.track_get_path(i))
		var colon := path_str.find(":")
		if colon < 0:
			anim.remove_track(i)
			continue
		var bone_name := path_str.substr(colon + 1)
		if skel.find_bone(bone_name) < 0:
			anim.remove_track(i)
			continue
		anim.track_set_path(i, NodePath(skel_prefix + bone_name))
	return anim


static func _add_rot_track(anim: Animation, skel: Skeleton3D, prefix: String, bone_name: String, keyframes: Array) -> void:
	var idx := skel.find_bone(bone_name)
	if idx < 0:
		return
	var rest_rot: Quaternion = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
	var global_rest_q: Quaternion = skel.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	var track_idx := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(track_idx, NodePath(prefix + bone_name))
	for kf in keyframes:
		var t: float = float(kf[0])
		var euler_deg: Vector3 = kf[1]
		var qx := Quaternion(Vector3.RIGHT, deg_to_rad(euler_deg.x))
		var qy := Quaternion(Vector3.UP, deg_to_rad(euler_deg.y))
		var qz := Quaternion(Vector3.BACK, deg_to_rad(euler_deg.z))
		var world_delta_q := (qx * qy * qz).normalized()
		var local_delta_q := global_rest_q.inverse() * world_delta_q * global_rest_q
		anim.rotation_track_insert_key(track_idx, t, (rest_rot * local_delta_q).normalized())


static func _add_pos_track(anim: Animation, skel: Skeleton3D, prefix: String, bone_name: String, keyframes: Array) -> void:
	var idx := skel.find_bone(bone_name)
	if idx < 0:
		return
	var rest_pos: Vector3 = skel.get_bone_rest(idx).origin
	var mscale := maxf(skel.motion_scale, 0.001)
	var track_idx := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(track_idx, NodePath(prefix + bone_name))
	for kf in keyframes:
		var t: float = float(kf[0])
		var offset: Vector3 = kf[1]
		anim.position_track_insert_key(track_idx, t, (rest_pos + offset) / mscale)


static func _make_idle_anim(skel: Skeleton3D, prefix: String) -> Animation:
	var anim := Animation.new()
	anim.length = 2.4
	anim.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim, skel, prefix, "Hips", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "Hips", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftUpperLeg", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "RightUpperLeg", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftLowerLeg", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "RightLowerLeg", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftUpperArm", [[0.0, Vector3(-4, 0, -24)], [1.2, Vector3(-6, 0, -22)], [2.4, Vector3(-4, 0, -24)]])
	_add_rot_track(anim, skel, prefix, "RightUpperArm", [[0.0, Vector3(-4, 0, 24)], [1.2, Vector3(-6, 0, 22)], [2.4, Vector3(-4, 0, 24)]])
	_add_rot_track(anim, skel, prefix, "LeftLowerArm", [[0.0, Vector3(0, -10, 0)], [2.4, Vector3(0, -10, 0)]])
	_add_rot_track(anim, skel, prefix, "RightLowerArm", [[0.0, Vector3(0, 10, 0)], [2.4, Vector3(0, 10, 0)]])
	_add_rot_track(anim, skel, prefix, "Spine", [[0.0, Vector3(0, 0, 0)], [1.2, Vector3(2.0, 0, 0)], [2.4, Vector3(0, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "Head", [[0.0, Vector3(0, -3, 0)], [1.2, Vector3(2, 3, 0)], [2.4, Vector3(0, -3, 0)]])
	return anim


static func _make_walk_anim(skel: Skeleton3D, prefix: String) -> Animation:
	var anim := Animation.new()
	anim.length = 1.2
	anim.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim, skel, prefix, "Hips", [
		[0.0, Vector3(0, 0.0, 0)],
		[0.3, Vector3(0, 0.025, 0)],
		[0.6, Vector3(0, 0.0, 0)],
		[0.9, Vector3(0, 0.025, 0)],
		[1.2, Vector3(0, 0.0, 0)],
	])
	_add_rot_track(anim, skel, prefix, "Hips", [[0.0, Vector3(0, 4, 0)], [0.6, Vector3(0, -4, 0)], [1.2, Vector3(0, 4, 0)]])
	_add_rot_track(anim, skel, prefix, "Spine", [[0.0, Vector3(3, -4, 0)], [0.6, Vector3(3, 4, 0)], [1.2, Vector3(3, -4, 0)]])
	_add_rot_track(anim, skel, prefix, "LeftUpperLeg", [[0.0, Vector3(-22, 0, 0)], [0.6, Vector3(22, 0, 0)], [1.2, Vector3(-22, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "RightUpperLeg", [[0.0, Vector3(22, 0, 0)], [0.6, Vector3(-22, 0, 0)], [1.2, Vector3(22, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "LeftLowerLeg", [[0.0, Vector3(6, 0, 0)], [0.3, Vector3(32, 0, 0)], [0.6, Vector3(10, 0, 0)], [1.2, Vector3(6, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "RightLowerLeg", [[0.0, Vector3(10, 0, 0)], [0.6, Vector3(6, 0, 0)], [0.9, Vector3(32, 0, 0)], [1.2, Vector3(10, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "LeftUpperArm", [[0.0, Vector3(18, 0, -22)], [0.6, Vector3(-18, 0, -22)], [1.2, Vector3(18, 0, -22)]])
	_add_rot_track(anim, skel, prefix, "RightUpperArm", [[0.0, Vector3(-18, 0, 22)], [0.6, Vector3(18, 0, 22)], [1.2, Vector3(-18, 0, 22)]])
	_add_rot_track(anim, skel, prefix, "LeftLowerArm", [[0.0, Vector3(0, -14, 0)], [1.2, Vector3(0, -14, 0)]])
	_add_rot_track(anim, skel, prefix, "RightLowerArm", [[0.0, Vector3(0, 14, 0)], [1.2, Vector3(0, 14, 0)]])
	return anim


static func _make_wave_anim(skel: Skeleton3D, prefix: String) -> Animation:
	var anim := Animation.new()
	anim.length = 1.6
	anim.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim, skel, prefix, "Hips", [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "Hips", [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftUpperLeg", [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "RightUpperLeg", [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftLowerLeg", [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "RightLowerLeg", [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "Spine", [[0.0, Vector3.ZERO], [1.6, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftUpperArm", [[0.0, Vector3(-4, 0, -24)], [1.6, Vector3(-4, 0, -24)]])
	_add_rot_track(anim, skel, prefix, "LeftLowerArm", [[0.0, Vector3(0, -10, 0)], [1.6, Vector3(0, -10, 0)]])
	_add_rot_track(anim, skel, prefix, "RightUpperArm", [[0.0, Vector3(-12, 0, -72)], [0.8, Vector3(-12, 0, -78)], [1.6, Vector3(-12, 0, -72)]])
	_add_rot_track(anim, skel, prefix, "RightLowerArm", [[0.0, Vector3(0, 12, -45)], [0.4, Vector3(0, 12, -80)], [0.8, Vector3(0, 12, -45)], [1.2, Vector3(0, 12, -80)], [1.6, Vector3(0, 12, -45)]])
	_add_rot_track(anim, skel, prefix, "Head", [[0.0, Vector3(-2, -6, 3)], [0.8, Vector3(-4, -3, -3)], [1.6, Vector3(-2, -6, 3)]])
	return anim


static func _make_sit_anim(skel: Skeleton3D, prefix: String) -> Animation:
	var anim := Animation.new()
	anim.length = 2.4
	anim.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim, skel, prefix, "Hips", [[0.0, Vector3(0, -0.40, 0)], [2.4, Vector3(0, -0.40, 0)]])
	_add_rot_track(anim, skel, prefix, "Hips", [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftUpperLeg", [[0.0, Vector3(-82, 6, 4)], [2.4, Vector3(-82, 6, 4)]])
	_add_rot_track(anim, skel, prefix, "RightUpperLeg", [[0.0, Vector3(-82, -6, -4)], [2.4, Vector3(-82, -6, -4)]])
	_add_rot_track(anim, skel, prefix, "LeftLowerLeg", [[0.0, Vector3(82, 0, 0)], [2.4, Vector3(82, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "RightLowerLeg", [[0.0, Vector3(82, 0, 0)], [2.4, Vector3(82, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "Spine", [[0.0, Vector3(4, 0, 0)], [1.2, Vector3(6, 0, 0)], [2.4, Vector3(4, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "Head", [[0.0, Vector3(2, 0, 0)], [1.2, Vector3(4, 0, 0)], [2.4, Vector3(2, 0, 0)]])
	_add_rot_track(anim, skel, prefix, "LeftUpperArm", [[0.0, Vector3(-18, 0, -16)], [2.4, Vector3(-18, 0, -16)]])
	_add_rot_track(anim, skel, prefix, "RightUpperArm", [[0.0, Vector3(-18, 0, 16)], [2.4, Vector3(-18, 0, 16)]])
	_add_rot_track(anim, skel, prefix, "LeftLowerArm", [[0.0, Vector3(0, -28, 0)], [2.4, Vector3(0, -28, 0)]])
	_add_rot_track(anim, skel, prefix, "RightLowerArm", [[0.0, Vector3(0, 28, 0)], [2.4, Vector3(0, 28, 0)]])
	return anim


static func _make_talk_anim(skel: Skeleton3D, prefix: String) -> Animation:
	var anim := Animation.new()
	anim.length = 2.2
	anim.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim, skel, prefix, "Hips", [[0.0, Vector3.ZERO], [2.2, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "Hips", [[0.0, Vector3.ZERO], [2.2, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftUpperLeg", [[0.0, Vector3.ZERO], [2.2, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "RightUpperLeg", [[0.0, Vector3.ZERO], [2.2, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "LeftLowerLeg", [[0.0, Vector3.ZERO], [2.2, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "RightLowerLeg", [[0.0, Vector3.ZERO], [2.2, Vector3.ZERO]])
	_add_rot_track(anim, skel, prefix, "Spine", [[0.0, Vector3(2, -3, 0)], [1.1, Vector3(4, 3, 0)], [2.2, Vector3(2, -3, 0)]])
	_add_rot_track(anim, skel, prefix, "Head", [[0.0, Vector3(-2, 4, 0)], [0.7, Vector3(4, -3, 2)], [1.5, Vector3(-1, 2, -2)], [2.2, Vector3(-2, 4, 0)]])
	_add_rot_track(anim, skel, prefix, "LeftUpperArm", [[0.0, Vector3(-16, 0, -14)], [0.7, Vector3(-26, 0, -8)], [1.4, Vector3(-12, 0, -18)], [2.2, Vector3(-16, 0, -14)]])
	_add_rot_track(anim, skel, prefix, "RightUpperArm", [[0.0, Vector3(-22, 0, 10)], [0.8, Vector3(-12, 0, 18)], [1.5, Vector3(-28, 0, 8)], [2.2, Vector3(-22, 0, 10)]])
	_add_rot_track(anim, skel, prefix, "LeftLowerArm", [[0.0, Vector3(0, -34, 0)], [0.7, Vector3(0, -48, 0)], [1.4, Vector3(0, -26, 0)], [2.2, Vector3(0, -34, 0)]])
	_add_rot_track(anim, skel, prefix, "RightLowerArm", [[0.0, Vector3(0, 38, 0)], [0.8, Vector3(0, 26, 0)], [1.5, Vector3(0, 50, 0)], [2.2, Vector3(0, 38, 0)]])
	return anim

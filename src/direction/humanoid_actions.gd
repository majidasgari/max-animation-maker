class_name HumanoidActions
extends RefCounted
## Procedural, dependency-free humanoid action library (25 clips mapped to 27 semantic actions).
## All clips target the standard Humanoid skeleton bones used by RigNormalizer (CC0-1.0, in-house).

const LIB_NAME := &"humanoid_actions"
const PLAYER_NAME := "HumanoidActionsPlayer"

const ACTION_NAMES := [
	"idle", "stand", "walk_to", "enter", "exit", "run", "wave", "point", "talk",
	"talk_seated", "sit", "sit_idle", "stand_up", "lean_back", "arms_crossed",
	"hands_on_hips", "nod_yes", "nod_no", "look_around", "think", "bow", "shrug",
	"clap", "reach", "wait", "walk_slow", "look_at",
]

## Actions that share a base locomotion clip keep semantic names in the timeline while
## reusing the same physical animation clip in the AnimationPlayer.
const ACTION_TO_CLIP := {
	"idle": "idle",
	"stand": "stand",
	"walk_to": "walk",
	"enter": "walk",
	"exit": "walk",
	"run": "run",
	"wave": "wave",
	"point": "point",
	"talk": "talk",
	"talk_seated": "talk_seated",
	"sit": "sit",
	"sit_idle": "sit_idle",
	"stand_up": "stand_up",
	"lean_back": "lean_back",
	"arms_crossed": "arms_crossed",
	"hands_on_hips": "hands_on_hips",
	"nod_yes": "nod_yes",
	"nod_no": "nod_no",
	"look_around": "look_around",
	"think": "think",
	"bow": "bow",
	"shrug": "shrug",
	"clap": "clap",
	"reach": "reach",
	"wait": "wait",
	"walk_slow": "walk_slow",
	"look_at": "look_at",
}

const CLIP_NAMES := [
	"idle", "stand", "walk", "run", "walk_slow", "wave", "point", "talk",
	"talk_seated", "sit", "sit_idle", "stand_up", "lean_back", "arms_crossed",
	"hands_on_hips", "nod_yes", "nod_no", "look_around", "think", "bow", "shrug",
	"clap", "reach", "wait", "look_at",
]


static func get_action_names() -> Array:
	return ACTION_NAMES.duplicate()


static func has_clip(action_name: String) -> bool:
	return ACTION_TO_CLIP.has(action_name)


static func get_clip_name(action_name: String) -> String:
	return str(ACTION_TO_CLIP.get(action_name, ""))


static func get_clip_names() -> Array:
	return CLIP_NAMES.duplicate()


static func ensure_library(root_node: Node) -> AnimationPlayer:
	if root_node == null:
		return null
	var skel := RigNormalizer.find_skeleton(root_node)
	if skel == null:
		return null

	var existing_tree := root_node.get_node_or_null("AnimationTree") as AnimationTree
	if existing_tree != null:
		existing_tree.active = false

	var player := root_node.get_node_or_null(PLAYER_NAME) as AnimationPlayer
	if player == null:
		player = AnimationPlayer.new()
		player.name = PLAYER_NAME
		root_node.add_child(player)
		player.root_node = player.get_path_to(skel.get_parent())
		player.playback_active = true
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE

	if not player.has_animation_library(LIB_NAME):
		player.add_animation_library(LIB_NAME, _build_library(skel))
	return player


static func play_action(root_node: Node, action_name: String, fade: float = 0.2) -> bool:
	if not ACTION_TO_CLIP.has(action_name):
		return false
	var player := ensure_library(root_node)
	if player == null:
		return false
	var full_name := "%s/%s" % [String(LIB_NAME), str(ACTION_TO_CLIP[action_name])]
	if not player.has_animation(full_name):
		return false
	var speed := 1.0
	if action_name == "run":
		speed = 1.35
	elif action_name == "walk_slow":
		speed = 0.72
	player.speed_scale = speed
	player.play(full_name, maxf(fade, 0.0))
	player.advance(0.0)
	return true


static func _build_library(skel: Skeleton3D) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var skel_prefix := String(skel.get_parent().get_path_to(skel)) + ":"
	if skel_prefix == ".:":
		skel_prefix = ""
	for clip_name in CLIP_NAMES:
		lib.add_animation(clip_name, _build_clip(skel, skel_prefix, clip_name))
	return lib


static func _build_clip(skel: Skeleton3D, prefix: String, clip_name: String) -> Animation:
	match clip_name:
		"idle":
			return _clip(skel, prefix, 2.8, true, [
				[0.0, Vector3.ZERO], [1.4, Vector3(0, 0.012, 0)], [2.8, Vector3.ZERO],
			], {
				"Hips": [[0, Vector3.ZERO], [1.4, Vector3(0, 1.5, 0)], [2.8, Vector3.ZERO]],
				"Spine": [[0, Vector3.ZERO], [1.4, Vector3(1.5, 0, 0)], [2.8, Vector3.ZERO]],
				"Head": [[0, Vector3(0, -2, 0)], [1.4, Vector3(1, 2, 0)], [2.8, Vector3(0, -2, 0)]],
				"LeftUpperArm": [[0, Vector3(-4, 0, -24)], [1.4, Vector3(-6, 0, -22)], [2.8, Vector3(-4, 0, -24)]],
				"RightUpperArm": [[0, Vector3(-4, 0, 24)], [1.4, Vector3(-6, 0, 22)], [2.8, Vector3(-4, 0, 24)]],
				"LeftLowerArm": [[0, Vector3(0, -10, 0)], [2.8, Vector3(0, -10, 0)]],
				"RightLowerArm": [[0, Vector3(0, 10, 0)], [2.8, Vector3(0, 10, 0)]],
			})
		"stand":
			return _clip(skel, prefix, 2.2, true, [
				[0.0, Vector3.ZERO], [1.1, Vector3(0, 0.006, 0)], [2.2, Vector3.ZERO],
			], {
				"Hips": [[0, Vector3.ZERO], [1.1, Vector3(0, -1.0, 0)], [2.2, Vector3.ZERO]],
				"Spine": [[0, Vector3(1, 0, 0)], [1.1, Vector3(0, 1, 0)], [2.2, Vector3(1, 0, 0)]],
				"Head": [[0, Vector3(0, 0, 0)], [1.1, Vector3(0.5, 2, 0)], [2.2, Vector3(0, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -18)], [2.2, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(0, 0, 18)], [2.2, Vector3(0, 0, 18)]],
				"LeftLowerArm": [[0, Vector3(0, -6, 0)], [2.2, Vector3(0, -6, 0)]],
				"RightLowerArm": [[0, Vector3(0, 6, 0)], [2.2, Vector3(0, 6, 0)]],
			})
		"walk":
			return _clip(skel, prefix, 1.1, true, [
				[0.0, Vector3(0, 0.0, 0)], [0.275, Vector3(0, 0.022, 0)], [0.55, Vector3.ZERO],
				[0.825, Vector3(0, 0.022, 0)], [1.1, Vector3.ZERO],
			], {
				"Hips": [[0, Vector3(0, 4, 0)], [0.55, Vector3(0, -4, 0)], [1.1, Vector3(0, 4, 0)]],
				"Spine": [[0, Vector3(2, -4, 0)], [0.55, Vector3(2, 4, 0)], [1.1, Vector3(2, -4, 0)]],
				"LeftUpperLeg": [[0, Vector3(-24, 0, 0)], [0.55, Vector3(24, 0, 0)], [1.1, Vector3(-24, 0, 0)]],
				"RightUpperLeg": [[0, Vector3(24, 0, 0)], [0.55, Vector3(-24, 0, 0)], [1.1, Vector3(24, 0, 0)]],
				"LeftLowerLeg": [[0, Vector3(5, 0, 0)], [0.275, Vector3(32, 0, 0)], [0.55, Vector3(8, 0, 0)], [1.1, Vector3(5, 0, 0)]],
				"RightLowerLeg": [[0, Vector3(8, 0, 0)], [0.55, Vector3(5, 0, 0)], [0.825, Vector3(32, 0, 0)], [1.1, Vector3(8, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(20, 0, -22)], [0.55, Vector3(-20, 0, -22)], [1.1, Vector3(20, 0, -22)]],
				"RightUpperArm": [[0, Vector3(-20, 0, 22)], [0.55, Vector3(20, 0, 22)], [1.1, Vector3(-20, 0, 22)]],
				"LeftLowerArm": [[0, Vector3(0, -14, 0)], [1.1, Vector3(0, -14, 0)]],
				"RightLowerArm": [[0, Vector3(0, 14, 0)], [1.1, Vector3(0, 14, 0)]],
			})
		"walk_slow":
			return _clip(skel, prefix, 1.8, true, [
				[0.0, Vector3.ZERO], [0.45, Vector3(0, 0.012, 0)], [0.9, Vector3.ZERO],
				[1.35, Vector3(0, 0.012, 0)], [1.8, Vector3.ZERO],
			], {
				"Hips": [[0, Vector3(0, 2, 0)], [0.9, Vector3(0, -2, 0)], [1.8, Vector3(0, 2, 0)]],
				"Spine": [[0, Vector3(2, -2, 0)], [0.9, Vector3(2, 2, 0)], [1.8, Vector3(2, -2, 0)]],
				"LeftUpperLeg": [[0, Vector3(-14, 0, 0)], [0.9, Vector3(14, 0, 0)], [1.8, Vector3(-14, 0, 0)]],
				"RightUpperLeg": [[0, Vector3(14, 0, 0)], [0.9, Vector3(-14, 0, 0)], [1.8, Vector3(14, 0, 0)]],
				"LeftLowerLeg": [[0, Vector3(4, 0, 0)], [0.45, Vector3(20, 0, 0)], [0.9, Vector3(5, 0, 0)], [1.8, Vector3(4, 0, 0)]],
				"RightLowerLeg": [[0, Vector3(5, 0, 0)], [0.9, Vector3(4, 0, 0)], [1.35, Vector3(20, 0, 0)], [1.8, Vector3(5, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(12, 0, -22)], [0.9, Vector3(-12, 0, -22)], [1.8, Vector3(12, 0, -22)]],
				"RightUpperArm": [[0, Vector3(-12, 0, 22)], [0.9, Vector3(12, 0, 22)], [1.8, Vector3(-12, 0, 22)]],
				"LeftLowerArm": [[0, Vector3(0, -10, 0)], [1.8, Vector3(0, -10, 0)]],
				"RightLowerArm": [[0, Vector3(0, 10, 0)], [1.8, Vector3(0, 10, 0)]],
			})
		"run":
			return _clip(skel, prefix, 0.72, true, [
				[0.0, Vector3(0, 0.02, 0)], [0.18, Vector3(0, 0.07, 0)], [0.36, Vector3(0, 0.02, 0)],
				[0.54, Vector3(0, 0.07, 0)], [0.72, Vector3(0, 0.02, 0)],
			], {
				"Hips": [[0, Vector3(4, 8, 0)], [0.36, Vector3(4, -8, 0)], [0.72, Vector3(4, 8, 0)]],
				"Spine": [[0, Vector3(7, -7, 0)], [0.36, Vector3(7, 7, 0)], [0.72, Vector3(7, -7, 0)]],
				"LeftUpperLeg": [[0, Vector3(-44, 0, 0)], [0.36, Vector3(44, 0, 0)], [0.72, Vector3(-44, 0, 0)]],
				"RightUpperLeg": [[0, Vector3(44, 0, 0)], [0.36, Vector3(-44, 0, 0)], [0.72, Vector3(44, 0, 0)]],
				"LeftLowerLeg": [[0, Vector3(10, 0, 0)], [0.18, Vector3(70, 0, 0)], [0.36, Vector3(18, 0, 0)], [0.72, Vector3(10, 0, 0)]],
				"RightLowerLeg": [[0, Vector3(18, 0, 0)], [0.36, Vector3(10, 0, 0)], [0.54, Vector3(70, 0, 0)], [0.72, Vector3(18, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(44, 0, -24)], [0.36, Vector3(-44, 0, -24)], [0.72, Vector3(44, 0, -24)]],
				"RightUpperArm": [[0, Vector3(-44, 0, 24)], [0.36, Vector3(44, 0, 24)], [0.72, Vector3(-44, 0, 24)]],
				"LeftLowerArm": [[0, Vector3(0, -66, 0)], [0.36, Vector3(0, -48, 0)], [0.72, Vector3(0, -66, 0)]],
				"RightLowerArm": [[0, Vector3(0, 48, 0)], [0.36, Vector3(0, 66, 0)], [0.72, Vector3(0, 48, 0)]],
			})
		"wave":
			return _clip(skel, prefix, 1.4, true, [[0.0, Vector3.ZERO], [1.4, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.4, Vector3.ZERO]],
				"Spine": [[0, Vector3(0, 3, 0)], [0.7, Vector3(0, -3, 0)], [1.4, Vector3(0, 3, 0)]],
				"Head": [[0, Vector3(-2, -4, 2)], [0.7, Vector3(-3, 2, -2)], [1.4, Vector3(-2, -4, 2)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -18)], [1.4, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(-12, 0, -74)], [0.7, Vector3(-14, 0, -82)], [1.4, Vector3(-12, 0, -74)]],
				"RightLowerArm": [[0, Vector3(0, 12, -45)], [0.35, Vector3(0, 12, -80)], [0.7, Vector3(0, 12, -45)], [1.05, Vector3(0, 12, -80)], [1.4, Vector3(0, 12, -45)]],
			})
		"point":
			return _clip(skel, prefix, 1.8, true, [[0.0, Vector3.ZERO], [1.8, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.8, Vector3.ZERO]],
				"Spine": [[0, Vector3(0, -4, 0)], [0.9, Vector3(0, -4, 0)], [1.8, Vector3(0, -4, 0)]],
				"Head": [[0, Vector3(0, -8, 0)], [0.9, Vector3(0, -10, 0)], [1.8, Vector3(0, -8, 0)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -18)], [1.8, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(-76, 0, 20)], [0.9, Vector3(-82, 0, 18)], [1.8, Vector3(-76, 0, 20)]],
				"RightLowerArm": [[0, Vector3(0, 8, 0)], [1.8, Vector3(0, 8, 0)]],
			})
		"talk":
			return _clip(skel, prefix, 2.0, true, [[0.0, Vector3.ZERO], [2.0, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.0, Vector3(0, 1, 0)], [2.0, Vector3.ZERO]],
				"Spine": [[0, Vector3(2, -3, 0)], [0.7, Vector3(3, 3, 0)], [1.4, Vector3(2, -1, 0)], [2.0, Vector3(2, -3, 0)]],
				"Head": [[0, Vector3(-2, 4, 0)], [0.6, Vector3(3, -4, 2)], [1.3, Vector3(-1, 3, -2)], [2.0, Vector3(-2, 4, 0)]],
				"LeftUpperArm": [[0, Vector3(-16, 0, -14)], [0.7, Vector3(-26, 0, -10)], [1.4, Vector3(-12, 0, -18)], [2.0, Vector3(-16, 0, -14)]],
				"RightUpperArm": [[0, Vector3(-22, 0, 12)], [0.8, Vector3(-12, 0, 18)], [1.5, Vector3(-28, 0, 10)], [2.0, Vector3(-22, 0, 12)]],
				"LeftLowerArm": [[0, Vector3(0, -34, 0)], [0.7, Vector3(0, -48, 0)], [1.4, Vector3(0, -26, 0)], [2.0, Vector3(0, -34, 0)]],
				"RightLowerArm": [[0, Vector3(0, 38, 0)], [0.8, Vector3(0, 26, 0)], [1.5, Vector3(0, 50, 0)], [2.0, Vector3(0, 38, 0)]],
			})
		"talk_seated":
			return _clip(skel, prefix, 2.2, true, [
				[0.0, Vector3(0, -0.40, 0.22)], [2.2, Vector3(0, -0.40, 0.22)],
			], {
				"Hips": [[0, Vector3.ZERO], [2.2, Vector3.ZERO]],
				"Spine": [[0, Vector3(4, -3, 0)], [0.8, Vector3(5, 3, 0)], [1.6, Vector3(4, 0, 0)], [2.2, Vector3(4, -3, 0)]],
				"Head": [[0, Vector3(0, 3, 0)], [0.7, Vector3(2, -4, 2)], [1.5, Vector3(-1, 2, -2)], [2.2, Vector3(0, 3, 0)]],
				"LeftUpperLeg": [[0, Vector3(-82, 6, 4)], [2.2, Vector3(-82, 6, 4)]],
				"RightUpperLeg": [[0, Vector3(-82, -6, -4)], [2.2, Vector3(-82, -6, -4)]],
				"LeftLowerLeg": [[0, Vector3(82, 0, 0)], [2.2, Vector3(82, 0, 0)]],
				"RightLowerLeg": [[0, Vector3(82, 0, 0)], [2.2, Vector3(82, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(-18, 0, -16)], [0.9, Vector3(-28, 0, -12)], [1.7, Vector3(-16, 0, -16)], [2.2, Vector3(-18, 0, -16)]],
				"RightUpperArm": [[0, Vector3(-20, 0, 16)], [0.9, Vector3(-28, 0, 12)], [1.7, Vector3(-16, 0, 16)], [2.2, Vector3(-20, 0, 16)]],
				"LeftLowerArm": [[0, Vector3(0, -30, 0)], [0.9, Vector3(0, -44, 0)], [1.7, Vector3(0, -28, 0)], [2.2, Vector3(0, -30, 0)]],
				"RightLowerArm": [[0, Vector3(0, 34, 0)], [0.9, Vector3(0, 28, 0)], [1.7, Vector3(0, 44, 0)], [2.2, Vector3(0, 34, 0)]],
			})
		"sit":
			return _clip(skel, prefix, 2.4, true, [
				[0.0, Vector3(0, -0.40, 0.22)], [2.4, Vector3(0, -0.40, 0.22)],
			], {
				"Hips": [[0, Vector3.ZERO], [2.4, Vector3.ZERO]],
				"Spine": [[0, Vector3(4, 0, 0)], [1.2, Vector3(5, 0, 0)], [2.4, Vector3(4, 0, 0)]],
				"Head": [[0, Vector3(2, 0, 0)], [1.2, Vector3(3, 0, 0)], [2.4, Vector3(2, 0, 0)]],
				"LeftUpperLeg": [[0, Vector3(-82, 6, 4)], [2.4, Vector3(-82, 6, 4)]],
				"RightUpperLeg": [[0, Vector3(-82, -6, -4)], [2.4, Vector3(-82, -6, -4)]],
				"LeftLowerLeg": [[0, Vector3(82, 0, 0)], [2.4, Vector3(82, 0, 0)]],
				"RightLowerLeg": [[0, Vector3(82, 0, 0)], [2.4, Vector3(82, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(-18, 0, -16)], [2.4, Vector3(-18, 0, -16)]],
				"RightUpperArm": [[0, Vector3(-18, 0, 16)], [2.4, Vector3(-18, 0, 16)]],
				"LeftLowerArm": [[0, Vector3(0, -28, 0)], [2.4, Vector3(0, -28, 0)]],
				"RightLowerArm": [[0, Vector3(0, 28, 0)], [2.4, Vector3(0, 28, 0)]],
			})
		"sit_idle":
			return _clip(skel, prefix, 2.8, true, [
				[0.0, Vector3(0, -0.40, 0.22)], [1.4, Vector3(0, -0.402, 0.22)], [2.8, Vector3(0, -0.40, 0.22)],
			], {
				"Hips": [[0, Vector3.ZERO], [1.4, Vector3(0, 1, 0)], [2.8, Vector3.ZERO]],
				"Spine": [[0, Vector3(4, 0, 0)], [1.4, Vector3(5, 1, 0)], [2.8, Vector3(4, 0, 0)]],
				"Head": [[0, Vector3(1, -2, 0)], [1.4, Vector3(2, 2, 0)], [2.8, Vector3(1, -2, 0)]],
				"LeftUpperLeg": [[0, Vector3(-82, 6, 4)], [2.8, Vector3(-82, 6, 4)]],
				"RightUpperLeg": [[0, Vector3(-82, -6, -4)], [2.8, Vector3(-82, -6, -4)]],
				"LeftLowerLeg": [[0, Vector3(82, 0, 0)], [2.8, Vector3(82, 0, 0)]],
				"RightLowerLeg": [[0, Vector3(82, 0, 0)], [2.8, Vector3(82, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(-16, 0, -16)], [2.8, Vector3(-16, 0, -16)]],
				"RightUpperArm": [[0, Vector3(-16, 0, 16)], [2.8, Vector3(-16, 0, 16)]],
				"LeftLowerArm": [[0, Vector3(0, -26, 0)], [2.8, Vector3(0, -26, 0)]],
				"RightLowerArm": [[0, Vector3(0, 26, 0)], [2.8, Vector3(0, 26, 0)]],
			})
		"stand_up":
			return _clip(skel, prefix, 1.3, false, [
				[0.0, Vector3(0, -0.40, 0.22)], [0.55, Vector3(0, -0.18, 0.1)], [1.3, Vector3.ZERO],
			], {
				"Hips": [[0, Vector3.ZERO], [1.3, Vector3.ZERO]],
				"Spine": [[0, Vector3(14, 0, 0)], [0.55, Vector3(7, 0, 0)], [1.3, Vector3(0, 0, 0)]],
				"Head": [[0, Vector3(-3, 0, 0)], [1.3, Vector3(0, 0, 0)]],
				"LeftUpperLeg": [[0, Vector3(-82, 6, 4)], [0.55, Vector3(-38, 3, 2)], [1.3, Vector3.ZERO]],
				"RightUpperLeg": [[0, Vector3(-82, -6, -4)], [0.55, Vector3(-38, -3, -2)], [1.3, Vector3.ZERO]],
				"LeftLowerLeg": [[0, Vector3(82, 0, 0)], [0.55, Vector3(42, 0, 0)], [1.3, Vector3.ZERO]],
				"RightLowerLeg": [[0, Vector3(82, 0, 0)], [0.55, Vector3(42, 0, 0)], [1.3, Vector3.ZERO]],
				"LeftUpperArm": [[0, Vector3(-16, 0, -16)], [1.3, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(-16, 0, 16)], [1.3, Vector3(0, 0, 18)]],
				"LeftLowerArm": [[0, Vector3(0, -24, 0)], [1.3, Vector3(0, -6, 0)]],
				"RightLowerArm": [[0, Vector3(0, 24, 0)], [1.3, Vector3(0, 6, 0)]],
			})
		"lean_back":
			return _clip(skel, prefix, 2.8, true, [
				[0.0, Vector3(0, 0, 0.04)], [1.4, Vector3(0, 0.004, 0.04)], [2.8, Vector3(0, 0, 0.04)],
			], {
				"Hips": [[0, Vector3(0, -3, 0)], [1.4, Vector3(0, -4, 0)], [2.8, Vector3(0, -3, 0)]],
				"Spine": [[0, Vector3(11, 0, 0)], [1.4, Vector3(13, 1, 0)], [2.8, Vector3(11, 0, 0)]],
				"Head": [[0, Vector3(-4, 0, 0)], [1.4, Vector3(-3, 2, 0)], [2.8, Vector3(-4, 0, 0)]],
				"LeftUpperLeg": [[0, Vector3(4, 0, 0)], [2.8, Vector3(4, 0, 0)]],
				"RightUpperLeg": [[0, Vector3(-2, 0, 0)], [2.8, Vector3(-2, 0, 0)]],
				"LeftLowerLeg": [[0, Vector3(3, 0, 0)], [2.8, Vector3(3, 0, 0)]],
				"RightLowerLeg": [[0, Vector3(6, 0, 0)], [2.8, Vector3(6, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(-6, 0, -22)], [2.8, Vector3(-6, 0, -22)]],
				"RightUpperArm": [[0, Vector3(-6, 0, 22)], [2.8, Vector3(-6, 0, 22)]],
				"LeftLowerArm": [[0, Vector3(0, -20, 0)], [2.8, Vector3(0, -20, 0)]],
				"RightLowerArm": [[0, Vector3(0, 20, 0)], [2.8, Vector3(0, 20, 0)]],
			})
		"arms_crossed":
			return _clip(skel, prefix, 2.6, true, [[0.0, Vector3.ZERO], [2.6, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [2.6, Vector3.ZERO]],
				"Spine": [[0, Vector3(2, 0, 0)], [1.3, Vector3(3, 1, 0)], [2.6, Vector3(2, 0, 0)]],
				"Head": [[0, Vector3(0, -3, 0)], [1.3, Vector3(1, 2, 0)], [2.6, Vector3(0, -3, 0)]],
				"LeftUpperArm": [[0, Vector3(-30, 0, 8)], [2.6, Vector3(-30, 0, 8)]],
				"RightUpperArm": [[0, Vector3(-30, 0, -8)], [2.6, Vector3(-30, 0, -8)]],
				"LeftLowerArm": [[0, Vector3(0, -85, -18)], [2.6, Vector3(0, -85, -18)]],
				"RightLowerArm": [[0, Vector3(0, 85, 18)], [2.6, Vector3(0, 85, 18)]],
			})
		"hands_on_hips":
			return _clip(skel, prefix, 2.4, true, [[0.0, Vector3.ZERO], [2.4, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.2, Vector3(0, 1, 0)], [2.4, Vector3.ZERO]],
				"Spine": [[0, Vector3(1, 0, 0)], [1.2, Vector3(2, 0, 0)], [2.4, Vector3(1, 0, 0)]],
				"Head": [[0, Vector3(0, 0, 0)], [1.2, Vector3(0, 4, 0)], [2.4, Vector3(0, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(-8, 0, -54)], [2.4, Vector3(-8, 0, -54)]],
				"RightUpperArm": [[0, Vector3(-8, 0, 54)], [2.4, Vector3(-8, 0, 54)]],
				"LeftLowerArm": [[0, Vector3(0, -50, -62)], [2.4, Vector3(0, -50, -62)]],
				"RightLowerArm": [[0, Vector3(0, 50, 62)], [2.4, Vector3(0, 50, 62)]],
			})
		"nod_yes":
			return _clip(skel, prefix, 1.2, true, [[0.0, Vector3.ZERO], [1.2, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.2, Vector3.ZERO]],
				"Spine": [[0, Vector3.ZERO], [1.2, Vector3.ZERO]],
				"Head": [[0, Vector3(-2, 0, 0)], [0.3, Vector3(12, 0, 0)], [0.6, Vector3(-2, 0, 0)], [0.9, Vector3(12, 0, 0)], [1.2, Vector3(-2, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -18)], [1.2, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(0, 0, 18)], [1.2, Vector3(0, 0, 18)]],
			})
		"nod_no":
			return _clip(skel, prefix, 1.4, true, [[0.0, Vector3.ZERO], [1.4, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.4, Vector3.ZERO]],
				"Spine": [[0, Vector3.ZERO], [0.7, Vector3(0, 2, 0)], [1.4, Vector3.ZERO]],
				"Head": [[0, Vector3(0, 0, 0)], [0.35, Vector3(0, 16, 0)], [0.7, Vector3(0, -16, 0)], [1.05, Vector3(0, 16, 0)], [1.4, Vector3(0, 0, 0)]],
			})
		"look_around":
			return _clip(skel, prefix, 3.2, true, [[0.0, Vector3.ZERO], [3.2, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.6, Vector3(0, 2, 0)], [3.2, Vector3.ZERO]],
				"Spine": [[0, Vector3.ZERO], [1.6, Vector3(0, 4, 0)], [3.2, Vector3.ZERO]],
				"Head": [[0, Vector3(0, 0, 0)], [0.8, Vector3(0, 34, 0)], [1.6, Vector3(0, 0, 0)], [2.4, Vector3(0, -34, 0)], [3.2, Vector3(0, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -18)], [3.2, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(0, 0, 18)], [3.2, Vector3(0, 0, 18)]],
			})
		"think":
			return _clip(skel, prefix, 2.8, true, [[0.0, Vector3.ZERO], [2.8, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [2.8, Vector3.ZERO]],
				"Spine": [[0, Vector3(2, 0, 0)], [1.4, Vector3(4, 2, 0)], [2.8, Vector3(2, 0, 0)]],
				"Head": [[0, Vector3(3, -5, 2)], [1.4, Vector3(6, -4, 3)], [2.8, Vector3(3, -5, 2)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -18)], [2.8, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(-42, 0, 8)], [1.4, Vector3(-48, 0, 6)], [2.8, Vector3(-42, 0, 8)]],
				"RightLowerArm": [[0, Vector3(0, 28, -102)], [1.4, Vector3(0, 30, -108)], [2.8, Vector3(0, 28, -102)]],
			})
		"bow":
			return _clip(skel, prefix, 1.7, false, [[0.0, Vector3.ZERO], [0.5, Vector3(0, 0, 0)], [1.2, Vector3(0, 0, 0)], [1.7, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [0.5, Vector3(0, 0, 0)], [1.2, Vector3(0, 0, 0)], [1.7, Vector3.ZERO]],
				"Spine": [[0, Vector3.ZERO], [0.5, Vector3(-24, 0, 0)], [1.2, Vector3(-28, 0, 0)], [1.7, Vector3.ZERO]],
				"Head": [[0, Vector3.ZERO], [0.5, Vector3(-10, 0, 0)], [1.2, Vector3(-12, 0, 0)], [1.7, Vector3.ZERO]],
				"LeftUpperArm": [[0, Vector3(0, 0, -18)], [0.5, Vector3(-32, 0, -16)], [1.2, Vector3(-36, 0, -14)], [1.7, Vector3(0, 0, -18)]],
				"RightUpperArm": [[0, Vector3(0, 0, 18)], [0.5, Vector3(-32, 0, 16)], [1.2, Vector3(-36, 0, 14)], [1.7, Vector3(0, 0, 18)]],
				"LeftLowerArm": [[0, Vector3(0, -10, 0)], [0.5, Vector3(0, -34, 0)], [1.7, Vector3(0, -10, 0)]],
				"RightLowerArm": [[0, Vector3(0, 10, 0)], [0.5, Vector3(0, 34, 0)], [1.7, Vector3(0, 10, 0)]],
			})
		"shrug":
			return _clip(skel, prefix, 2.0, true, [[0.0, Vector3.ZERO], [1.0, Vector3(0, 0.015, 0)], [2.0, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [2.0, Vector3.ZERO]],
				"Spine": [[0, Vector3.ZERO], [1.0, Vector3(0, 0, 2)], [2.0, Vector3.ZERO]],
				"Head": [[0, Vector3(0, 0, -3)], [1.0, Vector3(0, 4, 3)], [2.0, Vector3(0, 0, -3)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -20)], [1.0, Vector3(-12, 0, -42)], [2.0, Vector3(0, 0, -20)]],
				"RightUpperArm": [[0, Vector3(0, 0, 20)], [1.0, Vector3(-12, 0, 42)], [2.0, Vector3(0, 0, 20)]],
				"LeftLowerArm": [[0, Vector3(0, -8, 0)], [1.0, Vector3(0, -16, -36)], [2.0, Vector3(0, -8, 0)]],
				"RightLowerArm": [[0, Vector3(0, 8, 0)], [1.0, Vector3(0, 16, 36)], [2.0, Vector3(0, 8, 0)]],
			})
		"clap":
			return _clip(skel, prefix, 1.2, true, [[0.0, Vector3.ZERO], [1.2, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.2, Vector3.ZERO]],
				"Spine": [[0, Vector3(2, 0, 0)], [0.3, Vector3(3, 0, 0)], [0.6, Vector3(2, 0, 0)], [0.9, Vector3(3, 0, 0)], [1.2, Vector3(2, 0, 0)]],
				"Head": [[0, Vector3(0, 0, 0)], [0.6, Vector3(2, 0, 0)], [1.2, Vector3(0, 0, 0)]],
				"LeftUpperArm": [[0, Vector3(-34, 0, -22)], [0.3, Vector3(-36, 0, -14)], [0.6, Vector3(-34, 0, -22)], [0.9, Vector3(-36, 0, -14)], [1.2, Vector3(-34, 0, -22)]],
				"RightUpperArm": [[0, Vector3(-34, 0, 22)], [0.3, Vector3(-36, 0, 14)], [0.6, Vector3(-34, 0, 22)], [0.9, Vector3(-36, 0, 14)], [1.2, Vector3(-34, 0, 22)]],
				"LeftLowerArm": [[0, Vector3(0, -58, -18)], [0.3, Vector3(0, -72, -10)], [0.6, Vector3(0, -58, -18)], [0.9, Vector3(0, -72, -10)], [1.2, Vector3(0, -58, -18)]],
				"RightLowerArm": [[0, Vector3(0, 58, 18)], [0.3, Vector3(0, 72, 10)], [0.6, Vector3(0, 58, 18)], [0.9, Vector3(0, 72, 10)], [1.2, Vector3(0, 58, 18)]],
			})
		"reach":
			return _clip(skel, prefix, 2.0, true, [[0.0, Vector3.ZERO], [2.0, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [2.0, Vector3.ZERO]],
				"Spine": [[0, Vector3.ZERO], [1.0, Vector3(3, -2, 0)], [2.0, Vector3.ZERO]],
				"Head": [[0, Vector3(0, -4, 0)], [1.0, Vector3(2, -6, 0)], [2.0, Vector3(0, -4, 0)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -16)], [2.0, Vector3(0, 0, -16)]],
				"RightUpperArm": [[0, Vector3(-62, 0, 12)], [1.0, Vector3(-86, 0, 8)], [2.0, Vector3(-62, 0, 12)]],
				"RightLowerArm": [[0, Vector3(0, 10, 0)], [1.0, Vector3(0, 4, 0)], [2.0, Vector3(0, 10, 0)]],
			})
		"wait":
			return _clip(skel, prefix, 3.0, true, [[0.0, Vector3.ZERO], [1.5, Vector3(0, 0.01, 0)], [3.0, Vector3.ZERO]], {
				"Hips": [[0, Vector3(0, 3, 0)], [1.5, Vector3(0, -3, 0)], [3.0, Vector3(0, 3, 0)]],
				"Spine": [[0, Vector3(0, -2, 0)], [1.5, Vector3(1, 2, 0)], [3.0, Vector3(0, -2, 0)]],
				"Head": [[0, Vector3(0, 6, 0)], [1.0, Vector3(0, -4, 0)], [2.0, Vector3(0, 8, 0)], [3.0, Vector3(0, 6, 0)]],
				"LeftUpperArm": [[0, Vector3(-10, 0, -24)], [1.5, Vector3(-4, 0, -20)], [3.0, Vector3(-10, 0, -24)]],
				"RightUpperArm": [[0, Vector3(-10, 0, 24)], [1.5, Vector3(-4, 0, 20)], [3.0, Vector3(-10, 0, 24)]],
				"LeftLowerArm": [[0, Vector3(0, -40, 0)], [1.5, Vector3(0, -26, 0)], [3.0, Vector3(0, -40, 0)]],
				"RightLowerArm": [[0, Vector3(0, 40, 0)], [1.5, Vector3(0, 26, 0)], [3.0, Vector3(0, 40, 0)]],
			})
		"look_at":
			return _clip(skel, prefix, 2.0, true, [[0.0, Vector3.ZERO], [2.0, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [2.0, Vector3.ZERO]],
				"Spine": [[0, Vector3(1, 4, 0)], [1.0, Vector3(2, 5, 0)], [2.0, Vector3(1, 4, 0)]],
				"Head": [[0, Vector3(2, 18, 0)], [1.0, Vector3(3, 20, 2)], [2.0, Vector3(2, 18, 0)]],
				"LeftUpperArm": [[0, Vector3(0, 0, -20)], [2.0, Vector3(0, 0, -20)]],
				"RightUpperArm": [[0, Vector3(0, 0, 20)], [2.0, Vector3(0, 0, 20)]],
			})
		_:
			return _clip(skel, prefix, 1.0, true, [[0.0, Vector3.ZERO], [1.0, Vector3.ZERO]], {
				"Hips": [[0, Vector3.ZERO], [1.0, Vector3.ZERO]],
			})


static func _clip(
	skel: Skeleton3D,
	prefix: String,
	length: float,
	looping: bool,
	hip_pos: Array,
	rotations: Dictionary
) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
	_add_pos_track(anim, skel, prefix, "Hips", hip_pos)
	for bone_name in rotations.keys():
		_add_rot_track(anim, skel, prefix, str(bone_name), rotations[bone_name])
	return anim


static func _add_rot_track(anim: Animation, skel: Skeleton3D, prefix: String, bone_name: String, keyframes: Array) -> void:
	var idx := skel.find_bone(bone_name)
	if idx < 0:
		return
	var rest_rot: Quaternion = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
	var global_rest_q: Quaternion = skel.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	var track_idx := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(track_idx, NodePath(prefix + bone_name))
	anim.track_set_interpolation_type(track_idx, Animation.INTERPOLATION_CUBIC)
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
	anim.track_set_interpolation_type(track_idx, Animation.INTERPOLATION_CUBIC)
	for kf in keyframes:
		var t: float = float(kf[0])
		var offset: Vector3 = kf[1]
		anim.position_track_insert_key(track_idx, t, (rest_pos + offset) / mscale)

class_name MCPToolRegistry
extends RefCounted
## Registers semantic MCP tools for Character Studio (Phase 1) and stage direction (Phase 2).
## Every mutating call is routed through CommandBus-backed engines/directors.

var character_engine: CharacterEngine
var security_guard: MCPSecurityGuard
var stage_director: StageDirector


func _init(p_engine: CharacterEngine = null, p_guard: MCPSecurityGuard = null, p_stage_director: StageDirector = null) -> void:
	character_engine = p_engine
	security_guard = p_guard if p_guard != null else MCPSecurityGuard.new()
	stage_director = p_stage_director


func get_mcp_tools() -> Array[Dictionary]:
	return [
		{
			"name": "list_character_catalog",
			"description": "List allowed morphology/face sliders, hair/eyebrow/clothing IDs, expressions, animations, and saved characters.",
			"inputSchema": {
				"type": "object",
				"properties": {},
				"additionalProperties": false,
			},
		},
		{
			"name": "create_or_update_character",
			"description": "Update the active character's name, body morphology (0..1), face proportions (0..1), colors (hex), outfit/hair IDs, or facial expression. Routed through Undo/Redo.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"name": {"type": "string"},
					"morphology": {
						"type": "object",
						"properties": {
							"gender": {"type": "number", "minimum": 0.0, "maximum": 1.0, "description": "0=female, 1=male"},
							"age": {"type": "number", "minimum": 0.2, "maximum": 1.0, "description": "0.25=young, 1.0=elderly"},
							"height": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"weight": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"muscle": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"proportions": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"cupsize": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"firmness": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"african": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"asian": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"caucasian": {"type": "number", "minimum": 0.0, "maximum": 1.0}
						}
					},
					"body_details": {
						"type": "object",
						"description": "Fine body sculpting (0..1, 0.5=neutral): shoulder_width, torso_vshape, chest_width, pectoral_muscle, breast_height, breast_spacing, waist_size, stomach_tone, neck_thickness, hip_width, hip_circumference, hip_depth, buttocks_volume, waist_to_hip, upper_arm_muscle, upper_arm_size, thigh_size, thigh_muscle, calf_size, leg_length."
					},
					"face": {
						"type": "object",
						"description": "Fine face sculpting (0..1, 0.5=neutral): head_width, head_height, face_fullness, forehead_height, eye_size, eye_height, eye_depth, eye_slant, brow_height, brow_angle, brow_depth, nose_length, nose_width, nose_depth, nose_bridge, nose_tip_angle, nostril_width, cheekbones, cheek_volume, jaw_width, jaw_drop, chin_prominence, chin_height, chin_cleft, mouth_width, upper_lip_volume, lower_lip_volume, mouth_corners, mouth_depth, ear_size, ear_wing, ear_pointed."
					},
					"appearance": {
						"type": "object",
						"properties": {
							"skin_tone": {"type": "string"},
							"eye_color": {"type": "string"},
							"pupil_size": {"type": "number", "minimum": 0.15, "maximum": 0.85, "description": "Eye pupil size (0.15=small, 0.45=normal, 0.85=dilated)"},
							"pupil_color": {"type": "string", "description": "Eye pupil hex color (default #06060A)"},
							"hair_color": {"type": "string"},
							"eyebrow_color": {"type": "string"}
						}
					},
					"equipment": {
						"type": "object",
						"properties": {
							"hair": {"type": "string"},
							"eyebrows": {"type": "string"},
							"eyelashes": {"type": "string", "enum": ["", "natural", "full"]},
							"top": {"type": "string"},
							"bottom": {"type": "string"},
							"dress": {"type": "string"},
							"shoes": {"type": "string"},
							"hat": {"type": "string"},
							"glasses": {"type": "string"},
							"accessory": {"type": "string"},
							"accessories": {"type": "array", "items": {"type": "string"}, "description": "Multiple simultaneous accessories (sword, gloves, necklace, beard, etc.)"}
						}
					},
					"equipment_colors": {
						"type": "object",
						"properties": {
							"top": {"type": "string"},
							"bottom": {"type": "string"},
							"shoes": {"type": "string"}
						}
					},
					"expression": {
						"type": "string",
						"enum": ["neutral", "happy", "sad", "angry", "surprised", "serious"]
					}
				},
				"additionalProperties": false,
			},
		},
		{
			"name": "preview_character",
			"description": "Play a preview animation and/or set facial expression on the active character.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"animation": {"type": "string", "enum": ["idle", "walk", "wave", "sit", "talk"]},
					"expression": {"type": "string", "enum": ["neutral", "happy", "sad", "angry", "surprised", "serious"]}
				},
				"additionalProperties": false,
			},
		},
		{
			"name": "save_character",
			"description": "Save the active Character Recipe (*.char.json) into the user character library.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"name": {"type": "string"},
					"id": {"type": "string"}
				},
				"required": ["name"],
				"additionalProperties": false,
			},
		},
		{
			"name": "undo_last_action",
			"description": "Undo or redo the last studio action.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"direction": {"type": "string", "enum": ["undo", "redo"], "default": "undo"}
				},
				"additionalProperties": false,
			},
		},
		{
			"name": "list_locations_and_actions",
			"description": "List starter locations, allowed semantic actions, camera shots/movements, expressions, lighting presets and the current scene.",
			"inputSchema": {
				"type": "object",
				"properties": {},
				"additionalProperties": false,
			},
		},
		{
			"name": "setup_scene",
			"description": "Select a location, lighting preset, and optionally place cast actors on walkable anchors. Errors list valid values. Routed through Undo/Redo.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"location_id": {"type": "string", "description": "Location id from list_locations_and_actions."},
					"lighting_preset": {"type": "string", "enum": ["morning", "sunset", "night"]},
					"cast": {
						"type": "array",
						"items": {
							"type": "object",
							"properties": {
								"actor_id": {"type": "string"},
								"character_id": {"type": "string"},
								"spawn_anchor": {"type": "string"}
							},
							"required": ["actor_id", "character_id", "spawn_anchor"],
							"additionalProperties": false,
						}
					}
				},
				"required": ["location_id"],
				"additionalProperties": false,
			},
		},
		{
			"name": "add_or_update_beat",
			"description": "Create or update a screenplay Beat with semantic actions on anchors, look_at targets and expressions. Routed through Undo/Redo.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"beat_id": {"type": "string"},
					"title": {"type": "string"},
					"duration_sec": {"type": "number", "minimum": 0.5, "maximum": 120.0},
					"camera": {
						"type": "object",
						"properties": {
							"shot": {"type": "string", "enum": ["wide", "medium", "close_up", "over_the_shoulder", "two_shot"]},
							"subject": {"type": "string"},
							"movement": {"type": "string", "enum": ["static", "slow_dolly_in", "slow_dolly_out", "pan"]},
							"over_actor": {"type": "string"}
						},
						"additionalProperties": false,
					},
					"actions": {
						"type": "array",
						"items": {
							"type": "object",
							"properties": {
								"actor_id": {"type": "string"},
								"action": {"type": "string", "enum": ["idle", "stand", "walk_to", "enter", "exit", "run", "wave", "point", "talk", "talk_seated", "sit", "sit_idle", "stand_up", "lean_back", "arms_crossed", "hands_on_hips", "nod_yes", "nod_no", "look_around", "think", "bow", "shrug", "clap", "reach", "wait", "walk_slow", "look_at"]},
								"target_anchor": {"type": "string"},
								"look_at": {"type": "string"},
								"expression": {"type": "string", "enum": ["neutral", "happy", "sad", "angry", "surprised", "serious"]}
							},
							"required": ["actor_id", "action"],
							"additionalProperties": false,
						}
					},
					"position": {"type": "integer", "minimum": 0, "description": "Optional insertion index for a new Beat."}
				},
				"additionalProperties": false,
			},
		},
		{
			"name": "set_camera_shot",
			"description": "Set the shot, subject, movement or over-the-shoulder actor for an existing Beat. Routed through Undo/Redo.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"beat_id": {"type": "string"},
					"shot": {"type": "string", "enum": ["wide", "medium", "close_up", "over_the_shoulder", "two_shot"]},
					"subject": {"type": "string"},
					"movement": {"type": "string", "enum": ["static", "slow_dolly_in", "slow_dolly_out", "pan"]},
					"over_actor": {"type": "string"}
				},
				"required": ["beat_id", "shot"],
				"additionalProperties": false,
			},
		},
	]


func get_openai_tools() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tool in get_mcp_tools():
		out.append({
			"type": "function",
			"function": {
				"name": tool["name"],
				"description": tool["description"],
				"parameters": tool["inputSchema"],
			},
		})
	return out


func call_tool(tool_name: String, arguments: Dictionary = {}, source: String = "mcp") -> Dictionary:
	if not security_guard.is_tool_allowed(tool_name):
		return {
			"ok": false,
			"error": "Tool '%s' is not allowed." % tool_name,
			"valid_values": MCPSecurityGuard.ALLOWED_TOOLS,
		}
	match tool_name:
		"list_locations_and_actions":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.list_locations_and_actions()
		"setup_scene":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.setup_scene(arguments, source)
		"add_or_update_beat":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.add_or_update_beat(arguments, source)
		"set_camera_shot":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.set_camera_shot(arguments, source)
		"list_character_catalog":
			if character_engine == null:
				return {"ok": false, "error": "CharacterEngine is not initialized."}
			var catalog := character_engine.get_catalog()
			var lib := character_engine.list_library()
			var saved: Array[Dictionary] = []
			for entry in lib:
				saved.append({"id": entry.get("id", ""), "name": entry.get("name", ""), "engine": entry.get("engine", "humanizer")})
			return {
				"ok": true,
				"data": {
					"catalog": catalog,
					"characters": saved,
					"active_character": character_engine.active_recipe,
				},
			}
		"create_or_update_character":
			if character_engine == null:
				return {"ok": false, "error": "CharacterEngine is not initialized."}
			return character_engine.update_recipe_patch(arguments, source)
		"preview_character":
			if character_engine == null:
				return {"ok": false, "error": "CharacterEngine is not initialized."}
			var anim := str(arguments.get("animation", ""))
			var expr := str(arguments.get("expression", ""))
			return character_engine.preview_character(anim, expr, source)
		"save_character":
			if character_engine == null:
				return {"ok": false, "error": "CharacterEngine is not initialized."}
			var cname := str(arguments.get("name", "")).strip_edges()
			var cid := str(arguments.get("id", "")).strip_edges()
			if cname.is_empty():
				return {"ok": false, "error": "Parameter 'name' is required."}
			return character_engine.save_active_character(cname, cid, source)
		"undo_last_action":
			var dir := str(arguments.get("direction", "undo")).to_lower()
			var core_ref: StudioCore = null
			if character_engine != null:
				core_ref = character_engine.studio_core
			elif stage_director != null:
				core_ref = stage_director.studio_core
			if core_ref == null:
				return {"ok": false, "error": "StudioCore is not initialized."}
			if dir == "redo":
				return core_ref.command_bus.redo()
			return core_ref.command_bus.undo()
		_:
			return {"ok": false, "error": "Unknown tool: %s" % tool_name}

class_name MCPToolRegistry
extends RefCounted
## Registers semantic MCP tools for Character Studio (Phase 1), stage direction (Phase 2) and timeline/audio/export (Phase 3).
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


func get_all_mcp_tools() -> Array[Dictionary]:
	var tools: Array[Dictionary] = get_mcp_tools()
	tools.append_array([
		{
			"name": "add_dialogue",
			"description": "Add or update dialogue on an existing Beat, synthesize voice audio (cached TTS) and extend the Beat duration when needed. Routed through Undo/Redo.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"beat_id": {"type": "string", "description": "Target Beat id."},
					"actor_id": {"type": "string", "description": "Speaking actor_id from the cast."},
					"text": {"type": "string", "minLength": 1, "maxLength": 2000},
					"emotion": {"type": "string", "enum": ["neutral", "cheerful", "sad", "angry", "surprised", "serious"], "default": "neutral"},
					"voice_id": {"type": "string"},
					"speed": {"type": "number", "minimum": 0.25, "maximum": 4.0},
					"pitch": {"type": "integer", "minimum": 0, "maximum": 99},
				},
				"required": ["beat_id", "actor_id", "text"],
				"additionalProperties": false,
			},
		},
		{
			"name": "reorder_or_delete_beat",
			"description": "Delete a Beat or reorder it up/down/to a specific index in the screenplay timeline. Routed through Undo/Redo.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"beat_id": {"type": "string"},
					"operation": {"type": "string", "enum": ["delete", "move_up", "move_down", "move_to"]},
					"new_index": {"type": "integer", "minimum": 0, "description": "Target index for move_to (0..n-1)."},
				},
				"required": ["beat_id", "operation"],
				"additionalProperties": false,
			},
		},
		{
			"name": "render_video",
			"description": "Start a background MP4 render (with mixed dialogue/music audio) or poll an existing render job by job_id. Returns immediately with a job_id.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"resolution": {"type": "string", "enum": ["720p", "1080p"]},
					"fps": {"type": "integer", "enum": [24, 30]},
					"quality": {"type": "string", "enum": ["draft", "standard", "high"]},
					"output_name": {"type": "string", "description": "Optional simple file name written under user://renders/."},
					"job_id": {"type": "string", "description": "When provided, returns the status of this render job."},
				},
				"additionalProperties": false,
			},
		},
		{
			"name": "build_room_layout",
			"description": "Create a generated room location from a Layout DSL description plus the local CC0 kit, solve placements/anchors and save it under user://locations. Routed through Undo/Redo; call setup_scene with the returned location_id to enter it.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"name": {"type": "string", "minLength": 1, "description": "Human-readable location name."},
					"room_size": {"type": "array", "items": {"type": "number", "minimum": 2.5, "maximum": 15.0}, "minItems": 3, "maxItems": 3, "description": "Room [width,height,depth] in metres."},
					"style": {"type": "string", "default": "stylized"},
					"wall_color": {"type": "string"}, "floor_color": {"type": "string"}, "ceiling_color": {"type": "string"},
					"doors": {
						"type": "array",
						"items": {
							"type": "object",
							"properties": {
								"wall": {"type": "string", "enum": ["north", "south", "east", "west"]},
								"offset": {"type": "number", "minimum": 0.0, "maximum": 1.0},
								"width": {"type": "number", "minimum": 0.4, "maximum": 4.0}
							},
							"required": ["wall", "offset"], "additionalProperties": false
						}
					},
					"windows": {
						"type": "array",
						"items": {
							"type": "object",
							"properties": {
								"wall": {"type": "string", "enum": ["north", "south", "east", "west"]},
								"offset": {"type": "number", "minimum": 0.0, "maximum": 1.0},
								"width": {"type": "number", "minimum": 0.3, "maximum": 6.0}
							},
							"required": ["wall", "offset"], "additionalProperties": false
						}
					},
					"props": {
						"type": "array",
						"items": {
							"type": "object",
							"properties": {
								"asset": {"type": "string", "minLength": 1},
								"id": {"type": "string", "pattern": "^[a-z0-9_]+$"},
								"against_wall": {"type": "string", "enum": ["north", "south", "east", "west"]},
								"near": {"type": "string"},
								"facing": {"oneOf": [{"type": "string"}, {"type": "number"}]},
								"offset": {"type": "number", "minimum": 0.0, "maximum": 1.0},
								"position": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2},
								"rotation_deg": {"type": "number"}
							},
							"required": ["asset"], "additionalProperties": false
						}
					},
					"lighting_presets": {"type": "array", "items": {"type": "string", "enum": ["morning", "sunset", "night"]}, "minItems": 1}
				},
				"required": ["name"],
				"additionalProperties": false,
			},
		},
		{
			"name": "search_and_place_prop",
			"description": "Library-first prop search: query the local SQLite catalog, optionally fall back to Poly Haven CC0 models, then add the chosen prop to a generated location, re-solve collisions/anchors and refresh the current stage. Set source:\"cloud\" (and confirm_cost_usd returned by the estimate call) to use the optional Library-First cloud asset pipeline; local/auto remain offline. Routed through Undo/Redo.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"query": {"type": "string", "minLength": 1},
					"style": {"type": "string"},
					"max_size": {"type": "number", "exclusiveMinimum": 0.0, "description": "Maximum horizontal footprint dimension in metres."},
					"category": {"type": "string"},
					"asset_id": {"type": "string", "description": "Exact local catalog asset id; skips search."},
					"location_id": {"type": "string", "description": "Generated target location; defaults to the current location."},
					"place": {
						"type": "object",
						"properties": {
							"against_wall": {"type": "string", "enum": ["north", "south", "east", "west"]},
							"near": {"type": "string"},
							"facing": {"oneOf": [{"type": "string"}, {"type": "number"}]},
							"offset": {"type": "number", "minimum": 0.0, "maximum": 1.0},
							"position": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2},
							"rotation_deg": {"type": "number"}
						},
						"additionalProperties": false
					},
					"source": {"type": "string", "enum": ["local", "auto", "cloud"], "default": "auto"},
					"kind": {"type": "string", "enum": ["prop", "character"], "default": "prop", "description": "Cloud asset kind when source is \"cloud\"."},
					"auto_rig": {"type": "boolean", "default": false, "description": "Request optional auto-rigging in the cloud pipeline."},
					"confirm_cost_usd": {"type": "number", "minimum": 0.0, "description": "Explicit cost confirmation matching the estimated USD cost; without it a cloud request only returns needs_confirmation."}
				},
				"required": ["query"],
				"additionalProperties": false,
			},
		},
		{
			"name": "capture_viewport_snapshot",
			"description": "Capture the current Stage viewport as a compact 512x288 JPEG (base64) for optional visual self-review. Requires the desktop app window; headless mode returns a clear error.",
			"inputSchema": {
				"type": "object",
				"properties": {
					"include_annotations": {"type": "boolean", "default": false, "description": "Include compact scene/beat context alongside the image."}
				},
				"additionalProperties": false,
			},
		},
	])
	return tools


func _find_tool_schema(tool_name: String) -> Dictionary:
	for tool in get_all_mcp_tools():
		if tool is Dictionary and str((tool as Dictionary).get("name", "")) == tool_name:
			return tool
	return {}


func get_openai_tools() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tool in get_all_mcp_tools():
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
	var schema := _find_tool_schema(tool_name)
	if not schema.is_empty():
		var schema_check := MCPSecurityGuard.validate_tool_arguments(schema.get("inputSchema", {}), arguments)
		if not bool(schema_check.get("ok", false)):
			return {
				"ok": false,
				"error": str(schema_check.get("error", "Invalid tool arguments.")),
				"valid_values": schema_check.get("valid_values", []),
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
		"add_dialogue":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.add_dialogue(arguments, source)
		"reorder_or_delete_beat":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.reorder_or_delete_beat(arguments, source)
		"render_video":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.render_video(arguments, source)
		"build_room_layout":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.build_room_layout(arguments, source)
		"search_and_place_prop":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			var requested_source := str(arguments.get("source", "auto")).strip_edges().to_lower()
			if requested_source == "cloud" or arguments.has("confirm_cost_usd"):
				return stage_director.create_cloud_asset(arguments, source)
			return stage_director.search_and_place_prop(arguments, source)
		"capture_viewport_snapshot":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return stage_director.capture_viewport_snapshot(bool(arguments.get("include_annotations", false)))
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

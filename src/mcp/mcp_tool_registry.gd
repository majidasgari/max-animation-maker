class_name MCPToolRegistry
extends RefCounted
## Registers Phase 1 semantic MCP tools & maps them to CommandBus-backed CharacterEngine.

var character_engine: CharacterEngine
var security_guard: MCPSecurityGuard


func _init(p_engine: CharacterEngine = null, p_guard: MCPSecurityGuard = null) -> void:
	character_engine = p_engine
	security_guard = p_guard if p_guard != null else MCPSecurityGuard.new()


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
	if character_engine == null:
		return {"ok": false, "error": "CharacterEngine is not initialized."}

	match tool_name:
		"list_character_catalog":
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
			return character_engine.update_recipe_patch(arguments, source)
		"preview_character":
			var anim := str(arguments.get("animation", ""))
			var expr := str(arguments.get("expression", ""))
			return character_engine.preview_character(anim, expr, source)
		"save_character":
			var cname := str(arguments.get("name", "")).strip_edges()
			var cid := str(arguments.get("id", "")).strip_edges()
			if cname.is_empty():
				return {"ok": false, "error": "Parameter 'name' is required."}
			return character_engine.save_active_character(cname, cid, source)
		"undo_last_action":
			var dir := str(arguments.get("direction", "undo")).to_lower()
			if dir == "redo":
				return character_engine.studio_core.command_bus.redo()
			return character_engine.studio_core.command_bus.undo()
		_:
			return {"ok": false, "error": "Unknown tool: %s" % tool_name}

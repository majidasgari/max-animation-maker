class_name DirectorAgent
extends Node
## Character Studio AI Director loop calling MCPToolRegistry tools via OpenAI-Compatible API.

signal assistant_reply(text: String, tool_logs: Array[String])
signal agent_error(error_text: String)
signal busy_changed(is_busy: bool)
signal cost_updated(usage: Dictionary)
signal visual_critic_finished(result: Dictionary)

var llm_client: OpenAICompatibleLLMClient
var tool_registry: MCPToolRegistry
var character_engine: CharacterEngine
var _messages: Array[Dictionary] = []
var _is_busy: bool = false


func configure(p_client: OpenAICompatibleLLMClient, p_registry: MCPToolRegistry, p_engine: CharacterEngine) -> void:
	llm_client = p_client
	tool_registry = p_registry
	character_engine = p_engine
	if llm_client != null and not llm_client.usage_updated.is_connected(_on_usage_updated):
		llm_client.usage_updated.connect(_on_usage_updated)


func clear_history() -> void:
	_messages.clear()


func send_user_message(user_text: String) -> void:
	if _is_busy:
		agent_error.emit("Please wait for the current AI request to finish.")
		return
	var trimmed := user_text.strip_edges()
	if trimmed.is_empty():
		return
	if llm_client == null or not llm_client.is_configured():
		agent_error.emit("Configure your Flash LLM API Key, Base URL, and Model in Settings first.")
		return

	_is_busy = true
	busy_changed.emit(true)

	if _messages.is_empty():
		_messages.append({"role": "system", "content": _build_system_prompt()})

	_messages.append({"role": "user", "content": trimmed})
	var tools := tool_registry.get_openai_tools() if tool_registry != null else []
	var tool_logs: Array[String] = []

	for _round in range(4):
		var resp := await llm_client.chat_completion(_messages, tools)
		if not bool(resp.get("ok", false)):
			_is_busy = false
			busy_changed.emit(false)
			agent_error.emit(str(resp.get("error", "LLM request failed.")))
			return

		var msg: Dictionary = resp.get("message", {})
		_messages.append(msg)

		var tool_calls: Array = msg.get("tool_calls", []) if msg.get("tool_calls", []) is Array else []
		if tool_calls.is_empty():
			var final_text := str(msg.get("content", "")).strip_edges()
			if final_text.is_empty():
				final_text = "Done."
			_is_busy = false
			busy_changed.emit(false)
			assistant_reply.emit(final_text, tool_logs)
			return

		for tc in tool_calls:
			var tc_id := str(tc.get("id", ""))
			var fn: Dictionary = tc.get("function", {}) if tc.get("function", {}) is Dictionary else {}
			var fname := str(fn.get("name", ""))
			var raw_args := str(fn.get("arguments", "{}"))
			var parsed_args = JSON.parse_string(raw_args)
			var args: Dictionary = parsed_args if parsed_args is Dictionary else {}
			var tool_res := tool_registry.call_tool(fname, args, "chat_ai")
			var ok_mark := "✓" if bool(tool_res.get("ok", false)) else "✗"
			tool_logs.append("%s %s" % [ok_mark, fname])
			_messages.append({
				"role": "tool",
				"tool_call_id": tc_id,
				"content": JSON.stringify(tool_res),
			})

	_is_busy = false
	busy_changed.emit(false)
	assistant_reply.emit("Updated character using studio tools.", tool_logs)


func run_visual_critic(beat_id: String = "") -> Dictionary:
	if tool_registry == null or tool_registry.stage_director == null:
		return {"ok": false, "error": "StageDirector is not initialized."}
	var director: StageDirector = tool_registry.stage_director
	var settings := VisualCritic.get_settings()
	if not bool(settings.get("enabled", false)):
		return {
			"ok": true,
			"skipped": true,
			"reason": "disabled",
			"applied": [],
			"rounds": 0,
			"issues": [],
		}
	var project: Dictionary = director.studio_core.project_state if director.studio_core != null else {}
	var beats: Array = project.get("beats", []) if project.get("beats", []) is Array else []
	if beats.is_empty():
		return {"ok": false, "error": "Project has no Beats to review.", "valid_values": []}
	var target_id := beat_id.strip_edges()
	if target_id.is_empty():
		target_id = str((beats[0] as Dictionary).get("id", ""))
	var target_beat: Dictionary = {}
	var beat_ids: Array = []
	for beat in beats:
		if not (beat is Dictionary):
			continue
		beat_ids.append(str((beat as Dictionary).get("id", "")))
		if str((beat as Dictionary).get("id", "")) == target_id:
			target_beat = beat
	if target_beat.is_empty():
		return {
			"ok": false,
			"error": "Unknown beat_id '%s'." % target_id,
			"valid_values": beat_ids,
		}
	var snapshot := director.capture_viewport_snapshot(false)
	if not bool(snapshot.get("ok", false)):
		visual_critic_finished.emit(snapshot)
		return snapshot
	var critic := VisualCritic.new()
	critic.configure(tool_registry)
	critic.snapshot_provider = Callable(director, "capture_viewport_snapshot")
	var context := {
		"scene_summary": director.get_scene_summary_text(),
		"beat_id": target_id,
		"camera": (target_beat.get("camera", {}) as Dictionary).duplicate(true) if target_beat.get("camera", null) is Dictionary else {},
	}
	var max_retries := int(settings.get("max_retries", VisualCritic.MAX_RETRIES))
	var result: Dictionary = await critic.review(snapshot, context, llm_client, max_retries)
	visual_critic_finished.emit(result)
	return result


func _build_system_prompt() -> String:
	var catalog := character_engine.get_catalog() if character_engine != null else {}
	var active_name := str(character_engine.active_recipe.get("name", "Sara")) if character_engine != null else "Sara"
	return (
		"You are the AI Character Director inside Max Animation Maker (Godot 3D Studio). "
		+ "Use the provided tools to modify, preview, save, or undo the active 3D character. "
		+ "You can also direct 3D scenes with list_locations_and_actions, setup_scene, add_or_update_beat and set_camera_shot; prefer semantic locations, anchors, shots, expressions and lighting presets, and call list_locations_and_actions first. "
		+ "Use add_dialogue to give a Beat spoken lines with auto-generated cached voice, reorder_or_delete_beat to organize the timeline, and render_video to start or poll an MP4 export job. "
		+ "Use build_room_layout to create a new CC0 room from Layout DSL, then setup_scene to enter it, and search_and_place_prop to library-search (and optionally Poly Haven-fetch) a prop into a generated room. "
		+ "Active character: %s. " % active_name
		+ "Valid hair IDs: %s. " % ", ".join(catalog.get("hair", []))
		+ "Valid tops: %s. " % ", ".join(catalog.get("top", []))
		+ "Valid bottoms: %s. " % ", ".join(catalog.get("bottom", []))
		+ "Valid shoes: %s. " % ", ".join(catalog.get("shoes", []))
		+ "Valid hats: %s. " % ", ".join(catalog.get("hat", []))
		+ "Reply concisely in the user's language after applying tool calls."
	)


func _on_usage_updated(usage: Dictionary) -> void:
	cost_updated.emit(usage)

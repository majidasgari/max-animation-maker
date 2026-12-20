class_name MCPResources
extends RefCounted
## Compact MCP Resources for low-token character and cost awareness.

var character_engine: CharacterEngine
var cost_tracker: Callable


func _init(p_engine: CharacterEngine = null) -> void:
	character_engine = p_engine


func list_resources() -> Array[Dictionary]:
	return [
		{
			"uri": "studio://characters/library",
			"name": "Character Library",
			"description": "Compact list of saved and starter characters (id, name, engine, tags).",
			"mimeType": "application/json",
		},
		{
			"uri": "studio://character/current",
			"name": "Active Character Recipe",
			"description": "Current Character Recipe JSON in Character Studio.",
			"mimeType": "application/json",
		},
		{
			"uri": "studio://project/cost",
			"name": "Session LLM Usage & Cost",
			"description": "Token counts and estimated USD cost for the current session.",
			"mimeType": "application/json",
		},
	]


func read_resource(uri: String) -> Dictionary:
	match uri:
		"studio://characters/library":
			var lib := character_engine.list_library() if character_engine != null else []
			var compact: Array[Dictionary] = []
			for item in lib:
				compact.append({
					"id": item.get("id", ""),
					"name": item.get("name", ""),
					"engine": item.get("engine", "humanizer"),
					"tags": item.get("tags", []),
				})
			return {
				"ok": true,
				"contents": [{
					"uri": uri,
					"mimeType": "application/json",
					"text": JSON.stringify({"characters": compact}, "  "),
				}],
			}
		"studio://character/current":
			var recipe := character_engine.active_recipe if character_engine != null else {}
			return {
				"ok": true,
				"contents": [{
					"uri": uri,
					"mimeType": "application/json",
					"text": JSON.stringify(recipe, "  "),
				}],
			}
		"studio://project/cost":
			var usage := {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0, "estimated_usd": 0.0}
			if cost_tracker.is_valid():
				usage = cost_tracker.call()
			return {
				"ok": true,
				"contents": [{
					"uri": uri,
					"mimeType": "application/json",
					"text": JSON.stringify(usage, "  "),
				}],
			}
		_:
			return {"ok": false, "error": "Unknown resource URI: %s" % uri}

class_name MCPResources
extends RefCounted
## Compact MCP Resources for low-token character, cost and stage awareness.

var character_engine: CharacterEngine
var cost_tracker: Callable
var stage_director: StageDirector
var location_catalog: LocationCatalog


func _init(
	p_engine: CharacterEngine = null,
	p_stage_director: StageDirector = null,
	p_location_catalog: LocationCatalog = null
) -> void:
	character_engine = p_engine
	stage_director = p_stage_director
	location_catalog = p_location_catalog
	if location_catalog == null and stage_director != null:
		location_catalog = stage_director.location_catalog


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
		{
			"uri": "studio://scene/summary",
			"name": "Current Scene Summary",
			"description": "Ultra-compact text summary of the current location, lighting, cast, anchors and Beat timeline.",
			"mimeType": "text/plain",
		},
		{
			"uri": "studio://locations/current/anchors",
			"name": "Current Location Anchors",
			"description": "Full Semantic Anchor list for the current location, including generated/user-overlay anchors and occupied_by occupancy.",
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
		"studio://scene/summary":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			return {
				"ok": true,
				"contents": [{
					"uri": uri,
					"mimeType": "text/plain",
					"text": stage_director.get_scene_summary_text(),
				}],
			}
		"studio://locations/current/anchors":
			if stage_director == null:
				return {"ok": false, "error": "StageDirector is not initialized."}
			var loc_id := str(stage_director.studio_core.project_state.get("location_id", ""))
			var anchors := stage_director.get_anchors_with_occupancy()
			return {
				"ok": true,
				"contents": [{
					"uri": uri,
					"mimeType": "application/json",
					"text": JSON.stringify({
						"location_id": loc_id,
						"anchors": anchors,
					}, "  "),
				}],
			}
		_:
			return {"ok": false, "error": "Unknown resource URI: %s" % uri}

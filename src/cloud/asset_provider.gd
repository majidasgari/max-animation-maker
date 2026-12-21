class_name CloudAssetProvider
extends RefCounted
## Optional Phase 5 cloud asset provider plugin interface.
##
## Providers are synchronous on purpose so MCP calls never await halfway through
## a paid pipeline. All monetary calls must be preceded by an explicit cost
## estimate and a matching `confirm_cost_usd` value from the caller.

func get_id() -> String:
	return "base"

func is_enabled() -> bool:
	# Optional hook. Providers injected by tests/plugins are enabled by default;
	# CloudHttpProvider overrides this with the `cloud.enabled` setting.
	return true

func is_configured() -> bool:
	return false

func get_config_errors() -> Array[String]:
	var errors: Array[String] = []
	errors.append("Cloud provider '%s' is not configured." % get_id())
	return errors

func estimate_prop_cost(_query: String, _options: Dictionary = {}) -> Dictionary:
	return {
		"ok": false,
		"estimated_usd": 0.0,
		"currency": "USD",
		"source": "",
		"error": "Cloud provider '%s' does not implement estimate_prop_cost()." % get_id(),
	}

func generate_prop(_query: String, _options: Dictionary = {}) -> Dictionary:
	return {
		"ok": false,
		"glb_path": "",
		"format": "glb",
		"metadata": {},
		"cost_usd": 0.0,
		"error": "Cloud provider '%s' does not implement generate_prop()." % get_id(),
	}

func estimate_motion_cost(_prompt: String, _options: Dictionary = {}) -> Dictionary:
	return {
		"ok": false,
		"estimated_usd": 0.0,
		"currency": "USD",
		"source": "",
		"error": "Cloud provider '%s' does not implement estimate_motion_cost()." % get_id(),
	}

func generate_motion(_prompt: String, _options: Dictionary = {}) -> Dictionary:
	return {
		"ok": false,
		"motion_path": "",
		"format": "glb",
		"metadata": {},
		"cost_usd": 0.0,
		"error": "Cloud provider '%s' does not implement generate_motion()." % get_id(),
	}

func search_remote(_query: String) -> Dictionary:
	return {"ok": false, "error": "not supported"}

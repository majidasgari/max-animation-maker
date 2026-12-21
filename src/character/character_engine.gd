class_name CharacterEngine
extends RefCounted
## Core-First Character Engine routing all mutations through StudioCore.CommandBus.

signal recipe_changed(recipe: Dictionary)
signal character_rebuilt(node: Node3D, engine_type: String)
signal preview_changed(animation_name: String, expression_name: String)
signal library_changed
signal status_message(text: String)

const STARTER_DIR := "res://assets/starter_characters/"
const USER_CHAR_DIR := "user://characters/"

class UpdateCharacterRecipeCommand extends StudioCommand:
	var engine_ref: CharacterEngine
	var before_recipe: Dictionary
	var after_recipe: Dictionary
	var requires_rebuild: bool

	func _init(p_engine: CharacterEngine, p_before: Dictionary, p_after: Dictionary, p_rebuild: bool, p_source: String = "ui") -> void:
		command_name = "update_character_recipe"
		source = p_source
		engine_ref = p_engine
		before_recipe = p_before.duplicate(true)
		after_recipe = p_after.duplicate(true)
		requires_rebuild = p_rebuild
		metadata = {"character_id": str(after_recipe.get("id", "")), "rebuild": requires_rebuild}

	func validate() -> Dictionary:
		if engine_ref == null:
			return {"ok": false, "error": "CharacterEngine is null.", "valid_values": []}
		var catalog := engine_ref.get_catalog()
		return CharacterRecipeSchema.validate(after_recipe, catalog)

	func execute() -> Dictionary:
		engine_ref._apply_recipe_internal(after_recipe, requires_rebuild)
		return {"ok": true, "error": "", "data": {"id": after_recipe.get("id", ""), "name": after_recipe.get("name", "")}}

	func undo() -> Dictionary:
		engine_ref._apply_recipe_internal(before_recipe, requires_rebuild)
		return {"ok": true, "error": ""}


class PreviewCharacterCommand extends StudioCommand:
	var engine_ref: CharacterEngine
	var next_anim: String
	var next_expr: String
	var prev_anim: String
	var prev_expr: String

	func _init(p_engine: CharacterEngine, p_anim: String, p_expr: String, p_source: String = "ui") -> void:
		command_name = "preview_character"
		source = p_source
		engine_ref = p_engine
		next_anim = p_anim
		next_expr = p_expr
		metadata = {"animation": next_anim, "expression": next_expr}

	func validate() -> Dictionary:
		if not next_anim.is_empty() and next_anim.to_lower() not in RigNormalizer.PREVIEW_ANIMATIONS:
			return {
				"ok": false,
				"error": "Invalid animation '%s'." % next_anim,
				"valid_values": RigNormalizer.PREVIEW_ANIMATIONS,
			}
		var valid_exprs: Array = HumanizerAdapter.EXPRESSION_TARGETS.keys()
		if not next_expr.is_empty() and next_expr.to_lower() not in valid_exprs:
			return {
				"ok": false,
				"error": "Invalid expression '%s'." % next_expr,
				"valid_values": valid_exprs,
			}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		prev_anim = engine_ref.active_animation
		prev_expr = engine_ref.active_expression
		var target_anim := next_anim.to_lower() if not next_anim.is_empty() else prev_anim
		var target_expr := next_expr.to_lower() if not next_expr.is_empty() else prev_expr
		engine_ref._apply_preview_internal(target_anim, target_expr)
		return {"ok": true, "error": "", "data": {"animation": target_anim, "expression": target_expr}}

	func undo() -> Dictionary:
		engine_ref._apply_preview_internal(prev_anim, prev_expr)
		return {"ok": true, "error": ""}


class SaveCharacterCommand extends StudioCommand:
	var engine_ref: CharacterEngine
	var char_id: String
	var char_name: String
	var recipe_snapshot: Dictionary
	var prev_json: String = ""
	var existed_before: bool = false
	var saved_path: String = ""

	func _init(p_engine: CharacterEngine, p_recipe: Dictionary, p_source: String = "ui") -> void:
		command_name = "save_character"
		source = p_source
		engine_ref = p_engine
		recipe_snapshot = p_recipe.duplicate(true)
		char_id = str(recipe_snapshot.get("id", "char_custom"))
		char_name = str(recipe_snapshot.get("name", "Custom Character"))
		metadata = {"id": char_id, "name": char_name}

	func validate() -> Dictionary:
		return CharacterRecipeSchema.validate(recipe_snapshot)

	func execute() -> Dictionary:
		saved_path = USER_CHAR_DIR + char_id + ".char.json"
		if not engine_ref.studio_core.serializer.is_safe_path(saved_path, PackedStringArray([USER_CHAR_DIR])):
			return {"ok": false, "error": "Unsafe character save path.", "data": {}}
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(USER_CHAR_DIR))
		if FileAccess.file_exists(saved_path):
			existed_before = true
			var rf := FileAccess.open(saved_path, FileAccess.READ)
			if rf != null:
				prev_json = rf.get_as_text()
				rf.close()
		var wf := FileAccess.open(saved_path, FileAccess.WRITE)
		if wf == null:
			return {"ok": false, "error": "Failed to write character file.", "data": {}}
		wf.store_string(JSON.stringify(recipe_snapshot, "  "))
		wf.close()
		engine_ref.active_recipe = recipe_snapshot.duplicate(true)
		engine_ref.recipe_changed.emit(engine_ref.active_recipe)
		engine_ref.library_changed.emit()
		return {"ok": true, "error": "", "data": {"id": char_id, "name": char_name, "path": saved_path}}

	func undo() -> Dictionary:
		if existed_before:
			var wf := FileAccess.open(saved_path, FileAccess.WRITE)
			if wf != null:
				wf.store_string(prev_json)
				wf.close()
		elif FileAccess.file_exists(saved_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))
		engine_ref.library_changed.emit()
		return {"ok": true, "error": ""}


var studio_core: StudioCore
var active_recipe: Dictionary = {}
var active_animation: String = "idle"
var active_expression: String = "neutral"

var _stage_parent: Node3D = null
var _active_node: Node3D = null
var _active_live: Variant = null
var _is_rebuilding: bool = false
var _pending_rebuild: bool = false


func _init(p_core: StudioCore = null) -> void:
	studio_core = p_core if p_core != null else StudioCore.new()
	active_recipe = CharacterRecipeSchema.create_default_recipe("char_sara_01", "Sara")


func attach_stage(stage_parent: Node3D) -> void:
	_stage_parent = stage_parent


func get_catalog() -> Dictionary:
	return HumanizerAdapter.get_catalog()


func list_library() -> Array[Dictionary]:
	var by_id: Dictionary = {}
	_scan_library_dir(STARTER_DIR, true, by_id)
	_scan_library_dir(USER_CHAR_DIR, false, by_id)
	var items: Array[Dictionary] = []
	for item in by_id.values():
		items.append(item)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return items


func load_character_by_id(char_id: String, source: String = "ui") -> Dictionary:
	for entry in list_library():
		if str(entry.get("id", "")) == char_id:
			var path := str(entry.get("path", ""))
			var recipe := _read_json_file(path)
			if recipe.is_empty():
				return {"ok": false, "error": "Failed to read character file."}
			var cmd := UpdateCharacterRecipeCommand.new(self, active_recipe, recipe, true, source)
			return studio_core.command_bus.dispatch(cmd)
	return {"ok": false, "error": "Character '%s' not found." % char_id}


func update_recipe_patch(patch: Dictionary, source: String = "ui", before_override: Dictionary = {}) -> Dictionary:
	var base := active_recipe if before_override.is_empty() else before_override
	var merged := CharacterRecipeSchema.merge_patch(active_recipe, patch)
	var rebuild := _needs_full_rebuild(base, merged)
	if patch.has("expression"):
		var expr_res := preview_character("", str(patch["expression"]), source)
		if not bool(expr_res.get("ok", false)):
			return expr_res
	var cmd := UpdateCharacterRecipeCommand.new(self, base, merged, rebuild, source)
	return studio_core.command_bus.dispatch(cmd)


func apply_live_preview_no_history(patch: Dictionary) -> void:
	var merged := CharacterRecipeSchema.merge_patch(active_recipe, patch)
	active_recipe = merged
	if str(active_recipe.get("engine", "humanizer")) == "humanizer" and _active_live != null:
		HumanizerAdapter.apply_morphology_fast(_active_live, active_recipe, active_expression)
		HumanizerAdapter.apply_colors_fast(_active_node, active_recipe)
	recipe_changed.emit(active_recipe)


func preview_character(anim_name: String = "", expr_name: String = "", source: String = "ui") -> Dictionary:
	var cmd := PreviewCharacterCommand.new(self, anim_name, expr_name, source)
	return studio_core.command_bus.dispatch(cmd)


func save_active_character(custom_name: String = "", custom_id: String = "", source: String = "ui", viewport: SubViewport = null) -> Dictionary:
	var to_save := active_recipe.duplicate(true)
	if not custom_name.strip_edges().is_empty():
		to_save["name"] = custom_name.strip_edges()
	if not custom_id.strip_edges().is_empty():
		to_save["id"] = CharacterRecipeSchema.sanitize_id(custom_id)
	else:
		to_save["id"] = CharacterRecipeSchema.sanitize_id(str(to_save.get("name", "character")))

	var cmd := SaveCharacterCommand.new(self, to_save, source)
	var res := studio_core.command_bus.dispatch(cmd)
	if bool(res.get("ok", false)) and viewport != null:
		capture_thumbnail_if_gui(viewport, USER_CHAR_DIR + str(to_save["id"]) + ".png")
	return res


func duplicate_character(char_id: String) -> Dictionary:
	for entry in list_library():
		if str(entry.get("id", "")) == char_id:
			var recipe := _read_json_file(str(entry.get("path", "")))
			if recipe.is_empty():
				return {"ok": false, "error": "Unable to read source character."}
			var new_name := str(recipe.get("name", "Copy")) + " Copy"
			recipe["name"] = new_name
			recipe["id"] = CharacterRecipeSchema.sanitize_id(new_name + "_" + str(int(Time.get_unix_time_from_system()) % 10000))
			return studio_core.command_bus.dispatch(SaveCharacterCommand.new(self, recipe, "ui"))
	return {"ok": false, "error": "Character not found."}


func delete_character(char_id: String) -> Dictionary:
	if not CharacterRecipeSchema.is_safe_id(char_id):
		return {"ok": false, "error": "Unsafe character id."}
	var json_path := USER_CHAR_DIR + char_id + ".char.json"
	if not studio_core.serializer.is_safe_path(json_path, PackedStringArray([USER_CHAR_DIR])):
		return {"ok": false, "error": "Unsafe character delete path."}
	if not FileAccess.file_exists(json_path):
		return {"ok": false, "error": "Built-in starter characters cannot be deleted."}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(json_path))
	var thumb_path := USER_CHAR_DIR + char_id + ".png"
	if studio_core.serializer.is_safe_path(thumb_path, PackedStringArray([USER_CHAR_DIR])) and FileAccess.file_exists(thumb_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(thumb_path))
	library_changed.emit()
	return {"ok": true, "error": ""}


func randomize_character() -> Dictionary:
	var catalog := get_catalog()
	var next_recipe := CharacterRecipeSchema.randomize_recipe(active_recipe, catalog)
	var cmd := UpdateCharacterRecipeCommand.new(self, active_recipe, next_recipe, true, "ui")
	return studio_core.command_bus.dispatch(cmd)


func import_external_model(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if ext not in ["vrm", "glb", "gltf"]:
		return {"ok": false, "error": "Unsupported file format: .%s" % ext}
	var base_name := path.get_file().get_basename()
	var recipe := CharacterRecipeSchema.create_default_recipe(
		CharacterRecipeSchema.sanitize_id(base_name),
		base_name
	)
	recipe["engine"] = "vrm" if ext == "vrm" else "glb"
	recipe["external_file"] = path
	recipe["tags"] = [ext, "imported"]
	var cmd := UpdateCharacterRecipeCommand.new(self, active_recipe, recipe, true, "ui")
	return studio_core.command_bus.dispatch(cmd)


func ensure_initial_character_built() -> void:
	var lib := list_library()
	if not lib.is_empty():
		var first_recipe := _read_json_file(str(lib[0].get("path", "")))
		if not first_recipe.is_empty():
			active_recipe = first_recipe
	_rebuild_character_async()


func capture_thumbnail_if_gui(viewport: SubViewport, dest_png_path: String) -> void:
	if viewport == null or DisplayServer.get_name() == "headless":
		return
	var tex := viewport.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		return
	img.resize(192, 192, Image.INTERPOLATE_BILINEAR)
	img.save_png(ProjectSettings.globalize_path(dest_png_path))
	library_changed.emit()


func get_active_node() -> Node3D:
	return _active_node


func _apply_recipe_internal(recipe: Dictionary, force_rebuild: bool) -> void:
	var prev_engine := str(active_recipe.get("engine", "humanizer"))
	var prev_equip: Dictionary = active_recipe.get("equipment", {}).duplicate(true)
	var prev_ext := str(active_recipe.get("external_file", ""))
	active_recipe = recipe.duplicate(true)
	recipe_changed.emit(active_recipe)

	if _stage_parent == null:
		return

	var needs_rebuild: bool = force_rebuild or _active_node == null or prev_engine != str(active_recipe.get("engine", "")) or prev_ext != str(active_recipe.get("external_file", "")) or prev_equip != active_recipe.get("equipment", {})
	if needs_rebuild:
		_rebuild_character_async()
	elif str(active_recipe.get("engine", "humanizer")) == "humanizer" and _active_live != null:
		HumanizerAdapter.apply_morphology_fast(_active_live, active_recipe, active_expression)
		HumanizerAdapter.apply_colors_fast(_active_node, active_recipe)


func _apply_preview_internal(anim_name: String, expr_name: String) -> void:
	var expr_changed := (expr_name != active_expression)
	active_animation = anim_name
	active_expression = expr_name
	if _active_node != null and is_instance_valid(_active_node):
		if expr_changed:
			if str(active_recipe.get("engine", "humanizer")) == "humanizer":
				HumanizerAdapter.apply_morphology_fast(_active_live, active_recipe, active_expression)
				HumanizerAdapter.apply_colors_fast(_active_node, active_recipe)
			else:
				VRMAdapter.apply_expression(_active_node, active_expression)
		RigNormalizer.play_preview_animation(_active_node, active_animation)
	preview_changed.emit(active_animation, active_expression)


func _rebuild_character_async() -> void:
	if _stage_parent == null:
		return
	if _is_rebuilding:
		_pending_rebuild = true
		return
	_is_rebuilding = true
	status_message.emit("Building 3D character...")

	var eng := str(active_recipe.get("engine", "humanizer"))
	var new_node: Node3D = null
	var new_live: Variant = null

	if eng == "humanizer":
		var res := await HumanizerAdapter.build_character_async(active_recipe, active_expression)
		if bool(res.get("ok", false)):
			new_node = res["node"]
			new_live = res["live"]
	else:
		var res := VRMAdapter.load_model(str(active_recipe.get("external_file", "")))
		if bool(res.get("ok", false)):
			new_node = res["node"]
			VRMAdapter.apply_expression(new_node, active_expression)
		else:
			status_message.emit(str(res.get("error", "Failed to load model.")))

	if new_node != null:
		if _active_node != null and is_instance_valid(_active_node):
			_active_node.queue_free()
		_active_node = new_node
		_active_live = new_live
		_stage_parent.add_child(_active_node)
		RigNormalizer.play_preview_animation(_active_node, active_animation)
		character_rebuilt.emit(_active_node, eng)
		status_message.emit("Ready: %s" % str(active_recipe.get("name", "Character")))

	_is_rebuilding = false
	if _pending_rebuild:
		_pending_rebuild = false
		_rebuild_character_async()


func _needs_full_rebuild(a: Dictionary, b: Dictionary) -> bool:
	if str(a.get("engine", "")) != str(b.get("engine", "")):
		return true
	if str(a.get("external_file", "")) != str(b.get("external_file", "")):
		return true
	return a.get("equipment", {}) != b.get("equipment", {})


func _scan_library_dir(dir_path: String, is_builtin: bool, out_by_id: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir_path)):
		return
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fname := da.get_next()
	while not fname.is_empty():
		if not da.current_is_dir() and fname.ends_with(".char.json"):
			var full := dir_path + fname
			var data := _read_json_file(full)
			if not data.is_empty():
				var cid := str(data.get("id", fname.get_basename()))
				var thumb := dir_path + cid + ".png"
				out_by_id[cid] = {
					"id": cid,
					"name": str(data.get("name", cid)),
					"engine": str(data.get("engine", "humanizer")),
					"tags": data.get("tags", []),
					"path": full,
					"thumbnail": thumb if FileAccess.file_exists(thumb) else "",
					"builtin": is_builtin,
				}
		fname = da.get_next()
	da.list_dir_end()


func _read_json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

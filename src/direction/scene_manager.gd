class_name SceneManager
extends Node3D
## Loads landmark scenes, bakes navigation, owns stage actors and lighting.

signal location_loaded(location_id: String)
signal actor_spawned(actor_id: String, node: Node3D)
signal actor_removed(actor_id: String)

const ACTOR_PREFIX := "Actor_"
const NAV_CELL_SIZE := 0.1
const NAV_CELL_HEIGHT := 0.1
const ACTOR_RADIUS := 0.28
const ACTOR_HEIGHT := 1.8

var location: Dictionary = {}
var anchor_system: AnchorSystem = AnchorSystem.new()
var asset_catalog: AssetCatalog = AssetCatalog.new()

var _location_root: Node3D
var _actors_root: Node3D
var _environment: Environment
var _sun: DirectionalLight3D
var _world_env: WorldEnvironment
var _camera: Camera3D
var _nav_region_node: NavigationRegion3D
var _nav_map: RID = RID()
var _nav_region_rid: RID = RID()
var _nav_baked: bool = false
var _pending_nav_bake: bool = false
var _room_bounds: AABB = AABB()
var _has_room_bounds: bool = false
var _generation: int = 0
var _build_tokens: Dictionary = {}
var _actor_nodes: Dictionary = {}
var _actor_recipes: Dictionary = {}
var _actor_anchors: Dictionary = {}


func _init() -> void:
	_ensure_structure()


func _ready() -> void:
	_ensure_structure()
	if not location.is_empty() and _nav_region_node != null and not _nav_baked:
		# A location may have been loaded before the stage entered the scene tree.
		_bake_navmesh_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_nav_resources()


func _ensure_structure() -> void:
	if _location_root == null or not is_instance_valid(_location_root):
		_location_root = Node3D.new()
		_location_root.name = "Location"
		add_child(_location_root)
	if _actors_root == null or not is_instance_valid(_actors_root):
		_actors_root = Node3D.new()
		_actors_root.name = "Actors"
		add_child(_actors_root)
	if _environment == null:
		_environment = Environment.new()
		LightingPresets.apply_preset(_environment, null, "morning")
	if _world_env == null or not is_instance_valid(_world_env):
		_world_env = WorldEnvironment.new()
		_world_env.name = "StageEnvironment"
		_world_env.environment = _environment
		add_child(_world_env)
	if _sun == null or not is_instance_valid(_sun):
		_sun = DirectionalLight3D.new()
		_sun.name = "Sun"
		_sun.shadow_enabled = true
		add_child(_sun)
		LightingPresets.apply_preset(_environment, _sun, "morning")
	if _camera == null or not is_instance_valid(_camera):
		_camera = Camera3D.new()
		_camera.name = "StageCamera"
		_camera.fov = 50.0
		_camera.near = 0.05
		_camera.far = 120.0
		_camera.position = Vector3(4.2, 2.7, 5.2)
		add_child(_camera)
		_camera.look_at_from_position(_camera.position, Vector3(0.0, 1.1, 0.0), Vector3.UP)
		_camera.current = true


func apply_lighting(preset: String) -> bool:
	_ensure_structure()
	return LightingPresets.apply_preset(_environment, _sun, preset)


func load_location(location_meta: Dictionary, stage_root: Node3D = null) -> Dictionary:
	if stage_root != null and get_parent() != stage_root:
		if get_parent() != null:
			get_parent().remove_child(self)
		stage_root.add_child(self)
	if location_meta.is_empty():
		return {"ok": false, "error": "Location metadata is empty."}
	var scene_path := str(location_meta.get("scene_path", ""))
	var generated := scene_path.begins_with("generated://") or location_meta.has("layout")
	var instance: Node3D = null
	if generated:
		if not (location_meta.get("layout", null) is Dictionary):
			return {"ok": false, "error": "Generated location requires scene_path 'generated://<slug>' and a layout."}
		if asset_catalog == null:
			asset_catalog = AssetCatalog.new()
		var metadata := asset_catalog.get_all_metadata()
		if metadata.is_empty():
			return {
				"ok": false,
				"error": "Asset catalog is unavailable; cannot rebuild generated room. %s" % asset_catalog.last_error,
			}
		var solved := ConstraintSolver.solve(location_meta.get("layout", {}), metadata)
		if not bool(solved.get("ok", false)):
			return {"ok": false, "error": "Generated room solver failed: %s" % str(solved.get("error", ""))}
		var built := RoomBuilder.new().build_room(location_meta.get("layout", {}), solved)
		if not bool(built.get("ok", false)):
			return {"ok": false, "error": "Generated room build failed: %s" % str(built.get("error", ""))}
		instance = built.get("root", null) as Node3D
		if instance == null:
			return {"ok": false, "error": "RoomBuilder did not return a Node3D root."}
	else:
		if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
			return {"ok": false, "error": "Location scene not found: %s" % scene_path}
		var packed := load(scene_path) as PackedScene
		if packed == null:
			return {"ok": false, "error": "Unable to load location scene: %s" % scene_path}
		var packed_instance := packed.instantiate()
		if not (packed_instance is Node3D):
			if packed_instance != null:
				packed_instance.free()
			return {"ok": false, "error": "Location scene root is not a Node3D."}
		instance = packed_instance as Node3D

	clear_location(false)
	_generation += 1
	_ensure_structure()
	_location_root.add_child(instance)
	location = location_meta.duplicate(true)
	anchor_system = AnchorSystem.new(location)
	_nav_region_node = _find_nav_region(instance)
	_update_room_bounds()
	_set_overview_camera()
	_pending_nav_bake = _nav_region_node != null
	_nav_baked = false
	if _nav_region_node != null and is_inside_tree():
		_bake_navmesh_now()
	location_loaded.emit(str(location.get("id", "")))
	return {
		"ok": true,
		"error": "",
		"location_id": str(location.get("id", "")),
		"scene": instance,
		"nav_baked": _nav_baked,
		"nav_polygons": _nav_region_node.navigation_mesh.get_polygon_count() if _nav_region_node != null and _nav_region_node.navigation_mesh != null else 0,
	}


func clear_location(reset_generation: bool = true) -> void:
	if reset_generation:
		_generation += 1
	_clear_actors()
	if _location_root != null:
		for child in _location_root.get_children():
			_location_root.remove_child(child)
			child.queue_free()
	_free_nav_resources()
	location = {}
	anchor_system = AnchorSystem.new()
	_nav_region_node = null
	_nav_baked = false
	_pending_nav_bake = false
	_room_bounds = AABB()
	_has_room_bounds = false


func get_location() -> Dictionary:
	return location.duplicate(true)


func get_navigation_map() -> RID:
	return _nav_map


func is_navigation_ready() -> bool:
	return _nav_baked and _nav_map.is_valid()


func get_room_bounds() -> AABB:
	return _room_bounds


func has_room_bounds() -> bool:
	return _has_room_bounds


func _set_overview_camera() -> void:
	_ensure_structure()
	if _camera == null:
		return
	var position_value := Vector3(4.2, 2.7, 5.2)
	var look_value := Vector3(0.0, 1.1, 0.0)
	if _has_room_bounds and _room_bounds.size.x > 0.5 and _room_bounds.size.z > 0.5:
		var center_x := _room_bounds.position.x + _room_bounds.size.x * 0.5
		var center_z := _room_bounds.position.z + _room_bounds.size.z * 0.5
		var cam_z := center_z + _room_bounds.size.z * 0.30
		cam_z = clampf(cam_z, _room_bounds.position.z + 0.7, _room_bounds.position.z + _room_bounds.size.z - 0.7)
		var cam_x := center_x + _room_bounds.size.x * 0.08
		cam_x = clampf(cam_x, _room_bounds.position.x + 0.7, _room_bounds.position.x + _room_bounds.size.x - 0.7)
		position_value = Vector3(cam_x, 2.35, cam_z)
		look_value = Vector3(center_x, 1.0, center_z)
	if _camera.is_inside_tree():
		_camera.look_at_from_position(position_value, look_value, Vector3.UP)
	else:
		_camera.position = position_value
		var direction := look_value - position_value
		if direction.length_squared() > 0.0001:
			_camera.basis = Basis.looking_at(direction.normalized(), Vector3.UP)


func get_camera() -> Camera3D:
	_ensure_structure()
	return _camera


func get_environment() -> Environment:
	_ensure_structure()
	return _environment


func get_sun() -> DirectionalLight3D:
	_ensure_structure()
	return _sun


func get_actors_root() -> Node3D:
	_ensure_structure()
	return _actors_root


func get_actor_node(actor_id: String) -> Node3D:
	return _actor_nodes.get(actor_id, null) as Node3D


func get_actor_ids() -> Array:
	return _actor_nodes.keys()


func get_actor_recipes() -> Dictionary:
	return _actor_recipes.duplicate(true)


func get_actor_recipe(actor_id: String) -> Dictionary:
	if _actor_recipes.has(actor_id):
		return (_actor_recipes[actor_id] as Dictionary).duplicate(true)
	return {}


func get_actor_anchor(actor_id: String) -> String:
	var node := get_actor_node(actor_id)
	if node != null and node.has_meta("current_anchor"):
		return str(node.get_meta("current_anchor"))
	return str(_actor_anchors.get(actor_id, ""))


func get_actor_agent(actor_id: String) -> NavigationAgent3D:
	var node := get_actor_node(actor_id)
	if node == null:
		return null
	return node.get_node_or_null("NavigationAgent3D") as NavigationAgent3D


func spawn_actor(actor_id: String, recipe: Dictionary, anchor_id: String) -> Dictionary:
	_ensure_structure()
	var anchor := anchor_system.get_anchor(anchor_id)
	if anchor.is_empty():
		return {
			"ok": false,
			"error": "Unknown spawn anchor '%s'." % anchor_id,
			"valid_values": anchor_system.get_anchor_ids(),
		}
	if not AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
		var walkable: Array = []
		for aid in anchor_system.get_anchor_ids():
			if AnchorSystem.is_walkable_kind(str(anchor_system.get_anchor(aid).get("kind", ""))):
				walkable.append(aid)
		return {
			"ok": false,
			"error": "Anchor '%s' is not walkable (kind=%s)." % [anchor_id, str(anchor.get("kind", ""))],
			"valid_values": walkable,
		}
	_remove_actor(actor_id)
	var actor_root := Node3D.new()
	actor_root.name = ACTOR_PREFIX + actor_id
	actor_root.position = anchor_system.resolve_position(anchor_id)
	actor_root.rotation = Vector3(0.0, anchor_system.yaw_for_anchor(anchor_id), 0.0)
	actor_root.set_meta("actor_id", actor_id)
	actor_root.set_meta("character_id", str(recipe.get("id", "")))
	actor_root.set_meta("current_anchor", anchor_id)
	actor_root.set_meta("recipe", recipe.duplicate(true))
	actor_root.set_meta("is_placeholder", DisplayServer.get_name() == "headless")
	_actors_root.add_child(actor_root)

	_actor_nodes[actor_id] = actor_root
	_actor_recipes[actor_id] = recipe.duplicate(true)
	_actor_anchors[actor_id] = anchor_id

	_add_placeholder(actor_root)
	_add_navigation_agent(actor_root)

	var token := int(_build_tokens.get(actor_id, 0)) + 1
	_build_tokens[actor_id] = token
	if DisplayServer.get_name() != "headless":
		_build_actor_model_async(actor_id, recipe.duplicate(true), token, _generation)

	actor_spawned.emit(actor_id, actor_root)
	return {
		"ok": true,
		"error": "",
		"actor_id": actor_id,
		"anchor_id": anchor_id,
		"node": actor_root,
		"position": actor_root.position,
		"yaw": actor_root.rotation.y,
		"headless_placeholder": DisplayServer.get_name() == "headless",
	}


func move_actor_to_anchor(actor_id: String, anchor_id: String) -> Dictionary:
	var node := get_actor_node(actor_id)
	if node == null:
		return {"ok": false, "error": "Unknown actor_id '%s'." % actor_id, "valid_values": _actor_nodes.keys()}
	var anchor := anchor_system.get_anchor(anchor_id)
	if anchor.is_empty():
		return {"ok": false, "error": "Unknown anchor_id '%s'." % anchor_id, "valid_values": anchor_system.get_anchor_ids()}
	node.position = anchor_system.resolve_position(anchor_id)
	node.rotation = Vector3(0.0, anchor_system.yaw_for_anchor(anchor_id), 0.0)
	node.set_meta("current_anchor", anchor_id)
	_actor_anchors[actor_id] = anchor_id
	return {
		"ok": true,
		"error": "",
		"position": node.position,
		"yaw": node.rotation.y,
		"anchor_id": anchor_id,
	}


func update_actor_pose(actor_id: String, pos: Vector3, yaw: float, anchor_id: String = "") -> void:
	var node := get_actor_node(actor_id)
	if node == null:
		return
	node.position = pos
	node.rotation = Vector3(0.0, yaw, 0.0)
	if not anchor_id.is_empty():
		node.set_meta("current_anchor", anchor_id)
		_actor_anchors[actor_id] = anchor_id
	else:
		node.set_meta("current_anchor", "")
		_actor_anchors[actor_id] = ""


func compute_path(from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not is_navigation_ready():
		out.append(from_pos)
		out.append(to_pos)
		return out
	NavigationServer3D.map_force_update(_nav_map)
	var query_from := Vector3(from_pos.x, from_pos.y + 0.15, from_pos.z)
	var query_to := Vector3(to_pos.x, to_pos.y + 0.15, to_pos.z)
	var path := NavigationServer3D.map_get_path(_nav_map, query_from, query_to, true)
	for point in path:
		out.append(Vector3(point.x, from_pos.y, point.z))
	if out.is_empty():
		out.append(from_pos)
		out.append(to_pos)
	return out


func remove_actor(actor_id: String) -> void:
	_remove_actor(actor_id)


func reposition_actor(actor_id: String, anchor_id: String) -> Dictionary:
	return move_actor_to_anchor(actor_id, anchor_id)


func clear_actors() -> void:
	_clear_actors()


func bake_navigation() -> bool:
	return _bake_navmesh_now()


func _remove_actor(actor_id: String) -> void:
	_build_tokens[actor_id] = int(_build_tokens.get(actor_id, 0)) + 1
	var node := get_actor_node(actor_id)
	if node != null and is_instance_valid(node):
		_actors_root.remove_child(node)
		node.queue_free()
	_actor_nodes.erase(actor_id)
	_actor_recipes.erase(actor_id)
	_actor_anchors.erase(actor_id)
	actor_removed.emit(actor_id)


func _clear_actors() -> void:
	for actor_id in _actor_nodes.keys():
		_remove_actor(str(actor_id))
	_actor_nodes.clear()
	_actor_recipes.clear()
	_actor_anchors.clear()


func _add_placeholder(actor_root: Node3D) -> void:
	var placeholder := Node3D.new()
	placeholder.name = "ModelPlaceholder"
	placeholder.set_meta("placeholder", true)
	placeholder.set_meta("height", 1.65)
	actor_root.add_child(placeholder)
	if DisplayServer.get_name() != "headless":
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "LoadingCapsule"
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.24
		capsule.height = 1.65
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.42, 0.52, 0.68, 0.65)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		capsule.material = mat
		mesh_instance.mesh = capsule
		mesh_instance.position = Vector3(0.0, 0.825, 0.0)
		placeholder.add_child(mesh_instance)


func _add_navigation_agent(actor_root: Node3D) -> void:
	var agent := NavigationAgent3D.new()
	agent.name = "NavigationAgent3D"
	agent.radius = ACTOR_RADIUS
	agent.height = ACTOR_HEIGHT
	agent.path_desired_distance = 0.12
	agent.target_desired_distance = 0.15
	agent.max_speed = 1.7
	agent.avoidance_enabled = false
	agent.navigation_layers = 1
	actor_root.add_child(agent)
	if _nav_map.is_valid():
		agent.set_navigation_map(_nav_map)


func _build_actor_model_async(actor_id: String, recipe: Dictionary, token: int, generation: int) -> void:
	var engine := str(recipe.get("engine", "humanizer"))
	var model: Node3D = null
	var live: Variant = null
	var err := ""
	if engine == "humanizer":
		var res: Dictionary = await HumanizerAdapter.build_character_async(recipe, "neutral")
		if bool(res.get("ok", false)):
			model = res.get("node", null) as Node3D
			live = res.get("live", null)
		else:
			err = str(res.get("error", "Character build failed."))
	else:
		var vres: Dictionary = VRMAdapter.load_model(str(recipe.get("external_file", "")))
		if bool(vres.get("ok", false)):
			model = vres.get("node", null) as Node3D
		else:
			err = str(vres.get("error", "Model load failed."))

	if token != int(_build_tokens.get(actor_id, -1)) or generation != _generation:
		if model != null:
			model.queue_free()
		return
	var actor_root := get_actor_node(actor_id)
	if actor_root == null or not is_instance_valid(actor_root):
		if model != null:
			model.queue_free()
		return
	if model == null:
		actor_root.set_meta("build_error", err)
		return
	var placeholder := actor_root.get_node_or_null("ModelPlaceholder")
	if placeholder != null:
		actor_root.remove_child(placeholder)
		placeholder.queue_free()
	model.position = Vector3.ZERO
	actor_root.add_child(model)
	actor_root.set_meta("is_placeholder", false)
	actor_root.set_meta("recipe", recipe.duplicate(true))
	actor_root.set_meta("live", live)
	if engine == "humanizer" and live != null:
		HumanizerAdapter.apply_morphology_fast(live, recipe, "neutral")
	else:
		VRMAdapter.apply_expression(model, "neutral")
	HumanoidActions.play_action(actor_root, "idle", 0.0)


func _find_nav_region(node: Node) -> NavigationRegion3D:
	if node is NavigationRegion3D:
		return node as NavigationRegion3D
	for child in node.get_children():
		var found := _find_nav_region(child)
		if found != null:
			return found
	return null


func _configure_navmesh(navmesh: NavigationMesh) -> void:
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	navmesh.geometry_collision_mask = 1
	navmesh.cell_size = NAV_CELL_SIZE
	navmesh.cell_height = NAV_CELL_HEIGHT
	navmesh.agent_height = ACTOR_HEIGHT
	navmesh.agent_radius = ACTOR_RADIUS
	navmesh.agent_max_climb = 0.25
	navmesh.agent_max_slope = 45.0
	navmesh.region_min_size = 2.0


func _bake_navmesh_now() -> bool:
	if _nav_region_node == null or location.is_empty():
		return false
	if not _nav_region_node.is_inside_tree():
		_pending_nav_bake = true
		return false
	var navmesh := _nav_region_node.navigation_mesh
	if navmesh == null:
		navmesh = NavigationMesh.new()
		_nav_region_node.navigation_mesh = navmesh
	_configure_navmesh(navmesh)
	NavigationServer3D.set_active(true)
	_nav_region_node.bake_navigation_mesh(false)
	navmesh = _nav_region_node.navigation_mesh
	_pending_nav_bake = false
	if navmesh == null or navmesh.get_polygon_count() == 0:
		_nav_baked = false
		return false

	_free_nav_resources()
	_nav_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_active(_nav_map, true)
	NavigationServer3D.map_set_cell_size(_nav_map, NAV_CELL_SIZE)
	NavigationServer3D.map_set_cell_height(_nav_map, NAV_CELL_HEIGHT)
	_nav_region_rid = NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(_nav_region_rid, _nav_map)
	NavigationServer3D.region_set_navigation_mesh(_nav_region_rid, navmesh)
	NavigationServer3D.map_force_update(_nav_map)
	_nav_baked = true
	_update_agents_nav_map()
	return true


func _update_agents_nav_map() -> void:
	if not _nav_map.is_valid():
		return
	for actor_id in _actor_nodes.keys():
		var agent := get_actor_agent(str(actor_id))
		if agent != null:
			agent.set_navigation_map(_nav_map)


func _free_nav_resources() -> void:
	if _nav_region_rid.is_valid():
		NavigationServer3D.free_rid(_nav_region_rid)
	_nav_region_rid = RID()
	if _nav_map.is_valid():
		NavigationServer3D.free_rid(_nav_map)
	_nav_map = RID()


func _update_room_bounds() -> void:
	_has_room_bounds = false
	_room_bounds = AABB()
	if _location_root == null:
		return
	var floor_node := _location_root.find_child("Floor", true, false) as Node3D
	if floor_node == null:
		return
	var shapes := floor_node.find_children("*", "CollisionShape3D", true, false)
	for shape_node in shapes:
		var cs := shape_node as CollisionShape3D
		if cs == null or not (cs.shape is BoxShape3D):
			continue
		var box := cs.shape as BoxShape3D
		var center := cs.position
		if is_inside_tree() and cs.is_inside_tree():
			center = to_local(cs.global_position)
		var aabb := AABB(center - box.size * 0.5, box.size)
		_room_bounds = aabb if not _has_room_bounds else _room_bounds.merge(aabb)
		_has_room_bounds = true

class_name Phase0OrbitCamera
extends Node3D
## Reusable 3D orbit/pan/zoom camera rig for Phase 0 smoke tests.

@export var target_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var distance: float = 2.6
@export var min_distance: float = 0.55
@export var max_distance: float = 7.5
@export var yaw_deg: float = 0.0
@export var pitch_deg: float = -10.0

var _camera: Camera3D
var _orbiting: bool = false
var _panning: bool = false


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = 38.0
	_camera.near = 0.05
	_camera.far = 100.0
	add_child(_camera)
	_update_transform()


func focus_body() -> void:
	target_offset = Vector3(0.0, 0.92, 0.0)
	distance = 2.6
	yaw_deg = 12.0
	pitch_deg = -8.0
	_update_transform()


func focus_face() -> void:
	target_offset = Vector3(0.0, 1.48, 0.0)
	distance = 0.85
	yaw_deg = 8.0
	pitch_deg = -4.0
	_update_transform()


func handle_viewport_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance * 0.9, min_distance, max_distance)
			_update_transform()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance * 1.1, min_distance, max_distance)
			_update_transform()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			yaw_deg -= mm.relative.x * 0.45
			pitch_deg = clampf(pitch_deg - mm.relative.y * 0.35, -75.0, 45.0)
			_update_transform()
		elif _panning:
			var right := _camera.global_transform.basis.x
			var up := _camera.global_transform.basis.y
			target_offset -= right * mm.relative.x * 0.0025 * distance
			target_offset += up * mm.relative.y * 0.0025 * distance
			_update_transform()


func _update_transform() -> void:
	if _camera == null:
		return
	var yaw_rad := deg_to_rad(yaw_deg)
	var pitch_rad := deg_to_rad(pitch_deg)
	var offset := Vector3(
		sin(yaw_rad) * cos(pitch_rad),
		-sin(pitch_rad),
		cos(yaw_rad) * cos(pitch_rad)
	) * distance
	_camera.position = target_offset + offset
	_camera.look_at(target_offset, Vector3.UP)

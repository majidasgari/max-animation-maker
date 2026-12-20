class_name StudioOrbitCamera
extends Node3D
## Smooth damped 3D orbit/pan/zoom camera for Character Studio.

var _target: Vector3 = Vector3(0.0, 0.95, 0.0)
var _desired_target: Vector3 = Vector3(0.0, 0.95, 0.0)
var _distance: float = 2.55
var _desired_distance: float = 2.55
var _yaw_deg: float = 12.0
var _desired_yaw_deg: float = 12.0
var _pitch_deg: float = -7.0
var _desired_pitch_deg: float = -7.0

var min_distance: float = 0.50
var max_distance: float = 6.5

var _camera: Camera3D
var _orbiting: bool = false
var _panning: bool = false


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = 36.0
	_camera.near = 0.05
	_camera.far = 100.0
	add_child(_camera)
	_apply_transform()


func _process(delta: float) -> void:
	var t := clampf(delta * 10.0, 0.0, 1.0)
	_target = _target.lerp(_desired_target, t)
	_distance = lerpf(_distance, _desired_distance, t)
	_yaw_deg = lerpf(_yaw_deg, _desired_yaw_deg, t)
	_pitch_deg = lerpf(_pitch_deg, _desired_pitch_deg, t)
	_apply_transform()


func focus_body() -> void:
	_desired_target = Vector3(0.0, 0.92, 0.0)
	_desired_distance = 2.55
	_desired_yaw_deg = 12.0
	_desired_pitch_deg = -7.0


func focus_face() -> void:
	_desired_target = Vector3(0.0, 1.50, 0.0)
	_desired_distance = 0.82
	_desired_yaw_deg = 8.0
	_desired_pitch_deg = -3.0


func handle_viewport_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_desired_distance = clampf(_desired_distance * 0.9, min_distance, max_distance)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_desired_distance = clampf(_desired_distance * 1.1, min_distance, max_distance)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			_desired_yaw_deg -= mm.relative.x * 0.42
			_desired_pitch_deg = clampf(_desired_pitch_deg - mm.relative.y * 0.32, -75.0, 45.0)
		elif _panning and _camera != null:
			var right := _camera.global_transform.basis.x
			var up := _camera.global_transform.basis.y
			_desired_target -= right * mm.relative.x * 0.0022 * _distance
			_desired_target += up * mm.relative.y * 0.0022 * _distance


func _apply_transform() -> void:
	if _camera == null:
		return
	var yaw_rad := deg_to_rad(_yaw_deg)
	var pitch_rad := deg_to_rad(_pitch_deg)
	var offset := Vector3(
		sin(yaw_rad) * cos(pitch_rad),
		-sin(pitch_rad),
		cos(yaw_rad) * cos(pitch_rad)
	) * _distance
	_camera.position = _target + offset
	_camera.look_at(_target, Vector3.UP)

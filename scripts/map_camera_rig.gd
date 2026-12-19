extends Node3D
class_name MapCameraRig

signal view_mode_changed(is_isometric: bool)

enum ViewMode {
	TOP_DOWN,
	ISOMETRIC,
}

@export var map_size: Vector2 = Vector2(240.0, 240.0)
@export var map_generator: MapGenerator
@export var pan_speed: float = 110.0
@export var drag_pan_sensitivity: float = 1.0
@export var zoom_min: float = 35.0
@export var zoom_max: float = 190.0
@export var zoom_step: float = 12.0
@export var default_zoom: float = 125.0
@export var pitch_deg: float = -72.0
@export var iso_pitch_deg: float = -35.264
@export var iso_fov_deg: float = 24.0
@export var iso_default_yaw_deg: float = 45.0

const DRAG_THRESHOLD_PX := 7.0

@onready var camera: Camera3D = $Camera3D

# Optional predicate injected by UI: func() -> bool
var can_left_drag: Callable = Callable()

var _view_mode: ViewMode = ViewMode.TOP_DOWN
var _default_fov_deg: float = 55.0
var _current_pitch_deg: float = -72.0
var _current_yaw_deg: float = 0.0
var _target_yaw_deg: float = 0.0
var _last_iso_yaw_deg: float = 45.0

var _target_pos := Vector3.ZERO
var _zoom_dist: float = 125.0
var _center_tween: Tween
var _view_tween: Tween
var _yaw_tween: Tween

# Mouse drag state
var _mouse_dragging := false
var _mouse_drag_button: int = MOUSE_BUTTON_NONE
var _mouse_press_pos := Vector2.ZERO
var _last_mouse_pos := Vector2.ZERO
var _mouse_moved_past_threshold := false

# Touch drag & pinch state
var _active_touches: Dictionary = {} # index: int -> Vector2
var _touch_press_pos := Vector2.ZERO
var _touch_moved_past_threshold := false
var _last_pinch_dist: float = 0.0

# Frame-accurate flag so UI tap-inspect ignores pointer releases after a pan drag
var _last_drag_end_frame: int = -1


func _ready() -> void:
	_zoom_dist = default_zoom
	_current_pitch_deg = pitch_deg
	_current_yaw_deg = 0.0
	_target_yaw_deg = 0.0
	_last_iso_yaw_deg = iso_default_yaw_deg
	if camera != null:
		_default_fov_deg = camera.fov
	if map_generator == null and get_tree().current_scene != null:
		map_generator = get_tree().current_scene.find_child("MapGenerator", true, false) as MapGenerator
	if map_generator != null:
		var cfg := MapGenerator.get_preset_config(map_generator.map_size_preset)
		sync_map_size(cfg["size"], float(cfg["zoom_max"]), float(cfg["default_zoom"]), false)
		_zoom_dist = default_zoom
	_update_camera_transform()


func sync_map_size(new_size: Vector2, new_zoom_max: float, new_default_zoom: float, recenter: bool = false) -> void:
	map_size = new_size
	zoom_max = maxf(zoom_min + 20.0, new_zoom_max)
	default_zoom = clampf(new_default_zoom, zoom_min, zoom_max)
	_zoom_dist = clampf(_zoom_dist, zoom_min, zoom_max)
	_clamp_target()
	if recenter:
		center_camera(true, true, false)
	else:
		_update_camera_transform()


func is_isometric() -> bool:
	return _view_mode == ViewMode.ISOMETRIC


func get_view_mode() -> ViewMode:
	return _view_mode


func toggle_view_mode(smooth: bool = true) -> void:
	set_view_mode(
		ViewMode.ISOMETRIC if _view_mode == ViewMode.TOP_DOWN else ViewMode.TOP_DOWN,
		smooth
	)


func set_view_mode(mode: ViewMode, smooth: bool = true) -> void:
	if _view_mode == mode:
		return

	_view_mode = mode
	var dest_pitch := iso_pitch_deg if mode == ViewMode.ISOMETRIC else pitch_deg
	var dest_fov := iso_fov_deg if mode == ViewMode.ISOMETRIC else _default_fov_deg
	var dest_yaw := _last_iso_yaw_deg if mode == ViewMode.ISOMETRIC else 0.0
	_target_yaw_deg = dest_yaw

	_cancel_view_tween()
	_cancel_yaw_tween()

	if not smooth or camera == null:
		_current_pitch_deg = dest_pitch
		_current_yaw_deg = dest_yaw
		if camera != null:
			camera.fov = dest_fov
		_clamp_target()
		_update_camera_transform()
		view_mode_changed.emit(is_isometric())
		return

	var start_pitch := _current_pitch_deg
	var start_yaw := _current_yaw_deg
	var start_fov := camera.fov

	_view_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_view_tween.tween_method(
		func(t: float) -> void:
			_current_pitch_deg = lerpf(start_pitch, dest_pitch, t)
			_current_yaw_deg = lerp_angle(deg_to_rad(start_yaw), deg_to_rad(dest_yaw), t) * (180.0 / PI)
			if camera != null:
				camera.fov = lerpf(start_fov, dest_fov, t)
			_clamp_target()
			_update_camera_transform(),
		0.0,
		1.0,
		0.35
	)
	view_mode_changed.emit(is_isometric())


func rotate_left(smooth: bool = true) -> void:
	_rotate_by_degrees(-90.0, smooth)


func rotate_right(smooth: bool = true) -> void:
	_rotate_by_degrees(90.0, smooth)


func _rotate_by_degrees(delta_deg: float, smooth: bool) -> void:
	_target_yaw_deg = wrapf(_target_yaw_deg + delta_deg, -180.0, 180.0)
	if _view_mode == ViewMode.ISOMETRIC:
		_last_iso_yaw_deg = _target_yaw_deg

	_cancel_yaw_tween()

	if not smooth:
		_current_yaw_deg = _target_yaw_deg
		_update_camera_transform()
		return

	var start_rad := deg_to_rad(_current_yaw_deg)
	var end_rad := deg_to_rad(_target_yaw_deg)
	_yaw_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_yaw_tween.tween_method(
		func(t: float) -> void:
			_current_yaw_deg = rad_to_deg(lerp_angle(start_rad, end_rad, t))
			_update_camera_transform(),
		0.0,
		1.0,
		0.28
	)


func was_drag_gesture() -> bool:
	return (
		_mouse_moved_past_threshold
		or _touch_moved_past_threshold
		or _last_drag_end_frame == Engine.get_process_frames()
	)


func zoom_in(step_mult: float = 1.0) -> void:
	_cancel_center_tween()
	_zoom_dist = clampf(_zoom_dist - zoom_step * step_mult, zoom_min, zoom_max)
	_clamp_target()
	_update_camera_transform()


func zoom_out(step_mult: float = 1.0) -> void:
	_cancel_center_tween()
	_zoom_dist = clampf(_zoom_dist + zoom_step * step_mult, zoom_min, zoom_max)
	_clamp_target()
	_update_camera_transform()


func center_camera(reset_zoom: bool = true, smooth: bool = true, reset_view: bool = false) -> void:
	if reset_view:
		_last_iso_yaw_deg = iso_default_yaw_deg
		if _view_mode != ViewMode.TOP_DOWN:
			set_view_mode(ViewMode.TOP_DOWN, smooth)
		elif not is_zero_approx(_target_yaw_deg):
			_target_yaw_deg = 0.0
			_cancel_yaw_tween()
			if not smooth:
				_current_yaw_deg = 0.0
			else:
				var start_rad := deg_to_rad(_current_yaw_deg)
				_yaw_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				_yaw_tween.tween_method(
					func(t: float) -> void:
						_current_yaw_deg = rad_to_deg(lerp_angle(start_rad, 0.0, t))
						_update_camera_transform(),
					0.0,
					1.0,
					0.28
				)
	focus_on_world(Vector3.ZERO, default_zoom if reset_zoom else -1.0, smooth)


func focus_on_world(world_pos: Vector3, target_zoom: float = -1.0, smooth: bool = true) -> void:
	_cancel_center_tween()

	var clamped_target := Vector3(world_pos.x, 0.0, world_pos.z)
	var half_x := map_size.x * 0.5
	var half_z := map_size.y * 0.5
	clamped_target.x = clampf(clamped_target.x, -half_x, half_x)
	clamped_target.z = clampf(clamped_target.z, -half_z, half_z)

	var dest_zoom := _zoom_dist if target_zoom < 0.0 else clampf(target_zoom, zoom_min, zoom_max)

	if not smooth:
		_target_pos = clamped_target
		_zoom_dist = dest_zoom
		_update_camera_transform()
		return

	_center_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_center_tween.tween_property(self, "_target_pos", clamped_target, 0.38)
	_center_tween.tween_method(
		func(z: float) -> void:
			_zoom_dist = z
			_update_camera_transform(),
		_zoom_dist,
		dest_zoom,
		0.38
	)


func _cancel_center_tween() -> void:
	if _center_tween != null and _center_tween.is_valid():
		_center_tween.kill()
	_center_tween = null


func _cancel_view_tween() -> void:
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	_view_tween = null


func _cancel_yaw_tween() -> void:
	if _yaw_tween != null and _yaw_tween.is_valid():
		_yaw_tween.kill()
	_yaw_tween = null


func _is_idle_drag_allowed() -> bool:
	if can_left_drag.is_valid():
		return bool(can_left_drag.call())
	return true


func _unhandled_input(event: InputEvent) -> void:
	# --------------------------------------------------------------------------
	# 0. Desktop Q / E Rotation Shortcuts
	# --------------------------------------------------------------------------
	if event is InputEventKey and event.pressed and not event.echo:
		if get_viewport().gui_get_focus_owner() == null:
			if event.keycode == KEY_Q:
				rotate_left()
				return
			elif event.keycode == KEY_E:
				rotate_right()
				return

	# --------------------------------------------------------------------------
	# 1. Multi-Touch Pan & Pinch-to-Zoom
	# --------------------------------------------------------------------------
	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
			if _active_touches.size() == 1:
				_touch_press_pos = event.position
				_touch_moved_past_threshold = false
			elif _active_touches.size() == 2:
				var pts := _active_touches.values()
				_last_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
				_touch_moved_past_threshold = true
		else:
			if _touch_moved_past_threshold:
				_last_drag_end_frame = Engine.get_process_frames()
			_active_touches.erase(event.index)
			if _active_touches.size() < 2:
				_last_pinch_dist = 0.0
			if _active_touches.is_empty():
				_touch_moved_past_threshold = false
		return

	if event is InputEventScreenDrag:
		if not _active_touches.has(event.index):
			_active_touches[event.index] = event.position
		var prev_pos: Vector2 = _active_touches[event.index]
		_active_touches[event.index] = event.position

		if _active_touches.size() >= 2:
			_cancel_center_tween()
			_touch_moved_past_threshold = true
			var pts := _active_touches.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var new_dist := p0.distance_to(p1)
			if _last_pinch_dist > 1.0 and new_dist > 1.0:
				var ratio := _last_pinch_dist / new_dist
				_zoom_dist = clampf(_zoom_dist * ratio, zoom_min, zoom_max)
			_last_pinch_dist = new_dist
			_apply_screen_pan(event.relative * 0.5)
			_update_camera_transform()
		elif _active_touches.size() == 1 and _is_idle_drag_allowed():
			if not _touch_moved_past_threshold and event.position.distance_to(_touch_press_pos) > DRAG_THRESHOLD_PX:
				_touch_moved_past_threshold = true
			if _touch_moved_past_threshold:
				_cancel_center_tween()
				_apply_screen_pan(event.position - prev_pos)
				_update_camera_transform()
		return

	# --------------------------------------------------------------------------
	# 2. Mouse Pan & Wheel Zoom (ignore emulated mouse from touch)
	# --------------------------------------------------------------------------
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_MIDDLE or event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_mouse_dragging = true
				_mouse_drag_button = event.button_index
				_mouse_press_pos = event.position
				_last_mouse_pos = event.position
				_mouse_moved_past_threshold = false
			elif _mouse_drag_button == event.button_index:
				if _mouse_moved_past_threshold:
					_last_drag_end_frame = Engine.get_process_frames()
				_mouse_dragging = false
				_mouse_drag_button = MOUSE_BUTTON_NONE
				_mouse_moved_past_threshold = false

		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _is_idle_drag_allowed():
					_mouse_dragging = true
					_mouse_drag_button = MOUSE_BUTTON_LEFT
					_mouse_press_pos = event.position
					_last_mouse_pos = event.position
					_mouse_moved_past_threshold = false
			elif _mouse_drag_button == MOUSE_BUTTON_LEFT:
				if _mouse_moved_past_threshold:
					_last_drag_end_frame = Engine.get_process_frames()
				_mouse_dragging = false
				_mouse_drag_button = MOUSE_BUTTON_NONE
				_mouse_moved_past_threshold = false

		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_in()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_out()

	elif event is InputEventMouseMotion and _mouse_dragging:
		if _mouse_drag_button == MOUSE_BUTTON_LEFT and not _is_idle_drag_allowed():
			_mouse_dragging = false
			_mouse_drag_button = MOUSE_BUTTON_NONE
			_mouse_moved_past_threshold = false
			return

		var delta = event.position - _last_mouse_pos
		_last_mouse_pos = event.position

		if not _mouse_moved_past_threshold:
			if event.position.distance_to(_mouse_press_pos) > DRAG_THRESHOLD_PX:
				_mouse_moved_past_threshold = true

		if _mouse_moved_past_threshold:
			_cancel_center_tween()
			_apply_screen_pan(delta)
			_update_camera_transform()


func _get_horizontal_pan_axes() -> Array[Vector3]:
	var yaw_rad := deg_to_rad(_current_yaw_deg)
	var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	var down := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	return [right, down]


func _apply_screen_pan(screen_delta: Vector2) -> void:
	var scale_factor := (_zoom_dist / 100.0) * drag_pan_sensitivity * 0.22
	var axes := _get_horizontal_pan_axes()
	var move_xz := (axes[0] * (-screen_delta.x * scale_factor)) + (axes[1] * (-screen_delta.y * scale_factor))
	_target_pos.x += move_xz.x
	_target_pos.z += move_xz.z
	_clamp_target()


func _process(delta: float) -> void:
	if get_viewport().gui_get_focus_owner() != null:
		return

	var input_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_dir.y += 1.0

	if input_dir != Vector2.ZERO:
		_cancel_center_tween()
		input_dir = input_dir.normalized()
		var speed_scale := _zoom_dist / 100.0
		var axes := _get_horizontal_pan_axes()
		var move_xz := (axes[0] * input_dir.x + axes[1] * input_dir.y) * (pan_speed * speed_scale * delta)
		_target_pos.x += move_xz.x
		_target_pos.z += move_xz.z
		_clamp_target()
		_update_camera_transform()


func _clamp_target() -> void:
	var iso_pad := 18.0 if _view_mode == ViewMode.ISOMETRIC else 0.0
	var half_x := map_size.x * 0.5 + iso_pad
	var half_z := map_size.y * 0.5 + iso_pad
	_target_pos.x = clampf(_target_pos.x, -half_x, half_x)
	_target_pos.z = clampf(_target_pos.z, -half_z, half_z)


func _compute_effective_boom_distance() -> float:
	if camera == null:
		return _zoom_dist
	var current_tan := tan(deg_to_rad(clampf(camera.fov, 5.0, 120.0) * 0.5))
	var base_tan := tan(deg_to_rad(clampf(_default_fov_deg, 5.0, 120.0) * 0.5))
	if current_tan <= 0.0001:
		return _zoom_dist
	return _zoom_dist * (base_tan / current_tan)


func _update_camera_transform() -> void:
	global_position = Vector3(_target_pos.x, 0.0, _target_pos.z)
	rotation_degrees = Vector3(_current_pitch_deg, _current_yaw_deg, 0.0)
	if camera:
		camera.position = Vector3(0.0, 0.0, _compute_effective_boom_distance())

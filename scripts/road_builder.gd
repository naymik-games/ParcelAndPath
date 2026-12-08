extends Node3D
class_name RoadBuilder

signal confirmation_changed(active: bool, end_world_pos: Vector3, cost: int)
signal path_style_changed(style: PathStyle)
signal status_changed(message: String)

enum ToolMode { NONE = 0, BUILD_TWO_LANE = 1, BUILD_FOUR_LANE = 2, UPGRADE_AVENUE = 3 }
enum PathStyle { STRAIGHT = 0, CURVE = 1 }
enum State { DISABLED, IDLE, PLOTTING, CONFIRMING }

@export var road_network: RoadNetwork
@export var economy_manager: EconomyManager
@export var camera: Camera3D
@export var angle_snap_deg: float = 15.0
@export var node_snap_radius: float = 2.6
@export var segment_snap_radius: float = 2.2
@export var curve_target_chord_length: float = 9.5
@export var curve_max_chord_angle_deg: float = 18.0
@export var curve_min_control_dist: float = 3.0

var tool_mode: ToolMode = ToolMode.NONE
var path_style: PathStyle = PathStyle.STRAIGHT
var state: State = State.DISABLED

# Upgrade mode endpoints & selection
var _start_pos := Vector2.ZERO
var _end_pos := Vector2.ZERO
var _hovered_seg_id: int = -1
var _selected_seg_id: int = -1

# Multi-point & curve path plotting state
var _waypoints := PackedVector2Array()
var _undo_stack: Array[int] = [] # Number of waypoints added by each committed step (1 for straight, N for curve)
var _hover_pos := Vector2.ZERO
var _raw_hover_world := Vector2.ZERO
var _has_hover: bool = false
var _hover_valid: bool = false
var _hover_cost: int = 0
var _committed_cost: int = 0

# Curve mode state (3-click Quadratic Bezier: A=_waypoints[-1] -> B=_curve_control -> C=_hover_pos)
var _has_curve_control: bool = false
var _curve_control := Vector2.ZERO
var _hover_curve_points := PackedVector2Array()
var _curve_exit_angles: Array[float] = [] # Saved tangent angles after each undo step for clean chaining

var _start_reference_angle: float = 0.0
var _has_start_reference_angle: bool = false
var _reference_angle: float = 0.0
var _has_reference_angle: bool = false

var _current_valid: bool = false
var _current_cost: int = 0

var _ghost_mesh_inst: MeshInstance3D
var _snap_marker_inst: MeshInstance3D
var _ground_plane := Plane(Vector3.UP, 0.0)


func _ready() -> void:
	_ghost_mesh_inst = MeshInstance3D.new()
	_ghost_mesh_inst.name = "RoadGhostMesh"
	add_child(_ghost_mesh_inst)

	_snap_marker_inst = MeshInstance3D.new()
	_snap_marker_inst.name = "SnapMarkerMesh"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1
	disc.bottom_radius = 1.1
	disc.height = 0.06
	disc.radial_segments = 18
	var marker_mat := StandardMaterial3D.new()
	marker_mat.albedo_color = Color(0.95, 0.90, 0.35, 0.85)
	marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = marker_mat
	_snap_marker_inst.mesh = disc
	_snap_marker_inst.visible = false
	add_child(_snap_marker_inst)


func set_build_mode(enabled: bool) -> void:
	set_tool_mode(ToolMode.BUILD_TWO_LANE if enabled else ToolMode.NONE)


func set_tool_mode(mode: ToolMode) -> void:
	_cancel_pending()
	tool_mode = mode
	if mode == ToolMode.NONE:
		state = State.DISABLED
	else:
		state = State.IDLE
	if _snap_marker_inst != null:
		_snap_marker_inst.visible = false
	_emit_status_hint()


func set_path_style(style: PathStyle) -> void:
	if path_style == style:
		return
	path_style = style
	_has_curve_control = false
	_hover_curve_points.clear()
	path_style_changed.emit(path_style)
	if state == State.PLOTTING:
		if _has_hover:
			_update_hover_preview(_raw_hover_world)
		else:
			_rebuild_path_ghost_mesh()
	_emit_status_hint()


func is_road_build_mode() -> bool:
	return tool_mode == ToolMode.BUILD_TWO_LANE or tool_mode == ToolMode.BUILD_FOUR_LANE


func can_confirm_build() -> bool:
	if tool_mode == ToolMode.UPGRADE_AVENUE:
		return state == State.CONFIRMING and _selected_seg_id != -1
	return state == State.PLOTTING and _waypoints.size() >= 2


func can_undo_point() -> bool:
	return state == State.PLOTTING and (_waypoints.size() >= 2 or _has_curve_control)


func undo_last_point() -> void:
	if state != State.PLOTTING:
		return
	if _has_curve_control:
		_has_curve_control = false
		_hover_curve_points.clear()
		if _has_hover:
			_update_hover_preview(_raw_hover_world)
		else:
			_rebuild_path_ghost_mesh()
		_emit_status_hint()
		return

	if _waypoints.size() > 1:
		var pop_count: int = _undo_stack.pop_back() if not _undo_stack.is_empty() else 1
		if not _curve_exit_angles.is_empty():
			_curve_exit_angles.pop_back()
		_waypoints.resize(maxi(1, _waypoints.size() - pop_count))
		_recalculate_committed_cost()
		_refresh_reference_angle()
		if _has_hover:
			_update_hover_preview(_raw_hover_world)
		else:
			_rebuild_path_ghost_mesh()
		_emit_path_confirmation()
		_emit_status_hint()
	else:
		cancel_build()


func select_segment_for_upgrade(seg_id: int) -> bool:
	if road_network == null or not road_network.segments.has(seg_id):
		return false
	var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
	var validation := road_network.validate_upgrade(seg_id)
	var cost := calculate_upgrade_cost(seg)
	var affordable := economy_manager == null or economy_manager.can_afford(cost)
	if not validation["valid"] or not affordable:
		return false

	set_tool_mode(ToolMode.UPGRADE_AVENUE)
	_hovered_seg_id = seg_id
	_selected_seg_id = seg_id
	_current_cost = cost
	_current_valid = true
	_start_pos = road_network.nodes[seg.node_a].pos
	_end_pos = road_network.nodes[seg.node_b].pos
	state = State.CONFIRMING
	_rebuild_single_ghost_mesh(_start_pos, _end_pos, true, road_network.avenue_sidewalk_width)
	confirmation_changed.emit(true, get_confirm_world_pos(), _current_cost)
	return true


func confirm_build() -> void:
	if road_network == null:
		return

	if tool_mode == ToolMode.UPGRADE_AVENUE:
		if state != State.CONFIRMING:
			return
		if _selected_seg_id == -1 or not road_network.segments.has(_selected_seg_id):
			cancel_build()
			return
		var validation := road_network.validate_upgrade(_selected_seg_id)
		if not validation["valid"]:
			cancel_build()
			return
		if economy_manager and not economy_manager.spend(_current_cost):
			return
		road_network.upgrade_segment(_selected_seg_id)
		_selected_seg_id = -1
		_hovered_seg_id = -1
		_clear_preview()
		state = State.IDLE
		confirmation_changed.emit(false, Vector3.ZERO, 0)
		return

	if state != State.PLOTTING or _waypoints.size() < 2:
		return

	_recalculate_committed_cost()
	if economy_manager and not economy_manager.can_afford(_committed_cost):
		return
	if not road_network.commit_road_path(_waypoints, _active_road_tier()):
		return
	if economy_manager:
		economy_manager.spend(_committed_cost)

	_reset_path_draft()
	state = State.IDLE
	confirmation_changed.emit(false, Vector3.ZERO, 0)
	_emit_status_hint()


func cancel_build() -> void:
	_cancel_pending()
	if state != State.DISABLED:
		state = State.IDLE
	_emit_status_hint()


func get_confirm_world_pos() -> Vector3:
	if tool_mode == ToolMode.UPGRADE_AVENUE:
		var mid := (_start_pos + _end_pos) * 0.5
		return Vector3(mid.x, 0.12, mid.y)
	if not _waypoints.is_empty():
		var last_pt: Vector2 = _waypoints[_waypoints.size() - 1]
		return Vector3(last_pt.x, 0.1, last_pt.y)
	return Vector3(_end_pos.x, 0.1, _end_pos.y)


func calculate_upgrade_cost(seg: RoadNetwork.RoadSegment) -> int:
	if road_network == null or seg == null:
		return 0
	if not road_network.nodes.has(seg.node_a) or not road_network.nodes.has(seg.node_b):
		return 0
	var a: Vector2 = road_network.nodes[seg.node_a].pos
	var b: Vector2 = road_network.nodes[seg.node_b].pos
	if economy_manager and economy_manager.has_method("calculate_road_upgrade_cost"):
		return int(economy_manager.call("calculate_road_upgrade_cost", a, b))
	var two_lane_cost := _calculate_segment_cost(a, b, RoadNetwork.RoadTier.TWO_LANE)
	var four_lane_cost := _calculate_segment_cost(a, b, RoadNetwork.RoadTier.FOUR_LANE)
	return maxi(10, four_lane_cost - two_lane_cost)


func _active_road_tier() -> RoadNetwork.RoadTier:
	if tool_mode == ToolMode.BUILD_FOUR_LANE:
		return RoadNetwork.RoadTier.FOUR_LANE
	return RoadNetwork.RoadTier.TWO_LANE


func _calculate_segment_cost(a: Vector2, b: Vector2, tier: RoadNetwork.RoadTier) -> int:
	if tier == RoadNetwork.RoadTier.FOUR_LANE and economy_manager and economy_manager.has_method("calculate_avenue_cost"):
		return int(economy_manager.call("calculate_avenue_cost", a, b))
	var base_cost := economy_manager.calculate_road_cost(a, b) if economy_manager else int(round(a.distance_to(b) * 10.0))
	if tier == RoadNetwork.RoadTier.FOUR_LANE:
		return int(round(float(base_cost) * 2.2))
	return base_cost


func _unhandled_input(event: InputEvent) -> void:
	if state == State.DISABLED or road_network == null or camera == null:
		return

	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_C and is_road_build_mode():
			var next_style := PathStyle.CURVE if path_style == PathStyle.STRAIGHT else PathStyle.STRAIGHT
			set_path_style(next_style)
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ESCAPE:
			if state == State.PLOTTING:
				undo_last_point()
			else:
				cancel_build()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_BACKSPACE and state == State.PLOTTING:
			undo_last_point()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ENTER and can_confirm_build():
			confirm_build()
			get_viewport().set_input_as_handled()
			return

	# Touch input support
	if event is InputEventScreenTouch:
		if event.pressed:
			if get_viewport().gui_get_hovered_control() != null:
				return
			if tool_mode == ToolMode.UPGRADE_AVENUE:
				if state == State.IDLE:
					var hit := _raycast_ground(event.position)
					if hit["hit"]:
						_update_upgrade_hover(hit["pos"])
						if _hovered_seg_id != -1 and _current_valid:
							_selected_seg_id = _hovered_seg_id
							state = State.CONFIRMING
							confirmation_changed.emit(true, get_confirm_world_pos(), _current_cost)
							get_viewport().set_input_as_handled()
				return
			_handle_path_click(event.position)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		if tool_mode == ToolMode.UPGRADE_AVENUE:
			return
		if get_viewport().gui_get_hovered_control() != null:
			return
		var hit := _raycast_ground(event.position)
		if hit["hit"] and state == State.PLOTTING:
			_update_hover_preview(hit["pos"])
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.pressed:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if get_viewport().gui_get_hovered_control() != null:
			return

		if event.button_index == MOUSE_BUTTON_RIGHT:
			if state == State.PLOTTING:
				undo_last_point()
				get_viewport().set_input_as_handled()
			elif state == State.CONFIRMING:
				cancel_build()
				get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_LEFT:
			if tool_mode == ToolMode.UPGRADE_AVENUE:
				if state == State.IDLE:
					var hit := _raycast_ground(event.position)
					if hit["hit"]:
						_update_upgrade_hover(hit["pos"])
						if _hovered_seg_id != -1 and _current_valid:
							_selected_seg_id = _hovered_seg_id
							state = State.CONFIRMING
							confirmation_changed.emit(true, get_confirm_world_pos(), _current_cost)
							get_viewport().set_input_as_handled()
				return

			_handle_path_click(event.position)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if tool_mode == ToolMode.UPGRADE_AVENUE:
			_snap_marker_inst.visible = false
			if state == State.IDLE:
				var hit := _raycast_ground(event.position)
				if hit["hit"]:
					_update_upgrade_hover(hit["pos"])
				else:
					_hovered_seg_id = -1
					_clear_preview()
			return

		# Hide uncommitted hover tail when cursor moves over HUD controls (e.g. Confirm popover)
		if get_viewport().gui_get_hovered_control() != null:
			if state == State.PLOTTING and _has_hover:
				_has_hover = false
				_snap_marker_inst.visible = false
				_rebuild_path_ghost_mesh()
			elif state == State.IDLE:
				_snap_marker_inst.visible = false
			return

		if state == State.IDLE:
			var hit := _raycast_ground(event.position)
			if hit["hit"]:
				var snap := _snap_start_point(hit["pos"])
				_snap_marker_inst.visible = true
				_snap_marker_inst.position = Vector3(snap["pos"].x, 0.05, snap["pos"].y)
			else:
				_snap_marker_inst.visible = false

		elif state == State.PLOTTING:
			var hit := _raycast_ground(event.position)
			if hit["hit"]:
				_update_hover_preview(hit["pos"])
			else:
				_has_hover = false
				_snap_marker_inst.visible = false
				_rebuild_path_ghost_mesh()


func _handle_path_click(screen_pos: Vector2) -> void:
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return

	if state == State.IDLE:
		var snap := _snap_start_point(hit["pos"])
		var start_pt: Vector2 = snap["pos"]
		_waypoints = PackedVector2Array([start_pt])
		_undo_stack.clear()
		_curve_exit_angles.clear()
		_has_curve_control = false
		_hover_curve_points.clear()
		_committed_cost = 0
		_has_start_reference_angle = snap["has_angle"]
		_start_reference_angle = snap["angle"]
		_refresh_reference_angle()
		state = State.PLOTTING
		_update_hover_preview(hit["pos"])
		_emit_path_confirmation()
		_emit_status_hint()
		return

	if state == State.PLOTTING:
		_update_hover_preview(hit["pos"])
		if path_style == PathStyle.CURVE:
			if not _has_curve_control:
				var anchor: Vector2 = _waypoints[_waypoints.size() - 1]
				if anchor.distance_to(_hover_pos) >= curve_min_control_dist:
					_curve_control = _hover_pos
					_has_curve_control = true
					_update_hover_preview(hit["pos"])
					_emit_status_hint()
			else:
				if _hover_valid and _hover_curve_points.size() >= 2:
					var added_count := _hover_curve_points.size() - 1
					for i: int in range(1, _hover_curve_points.size()):
						_waypoints.append(_hover_curve_points[i])
					_undo_stack.append(added_count)
					var end_pt: Vector2 = _hover_curve_points[_hover_curve_points.size() - 1]
					var exit_vec := end_pt - _curve_control
					if exit_vec.length() < 0.01:
						exit_vec = end_pt - _hover_curve_points[_hover_curve_points.size() - 2]
					_curve_exit_angles.append(exit_vec.angle())
					_has_curve_control = false
					_hover_curve_points.clear()
					_recalculate_committed_cost()
					_refresh_reference_angle()
					_update_hover_preview(hit["pos"])
					_emit_path_confirmation()
					_emit_status_hint()
			return

		if _hover_valid:
			var prev_pt: Vector2 = _waypoints[_waypoints.size() - 1]
			_waypoints.append(_hover_pos)
			_undo_stack.append(1)
			_curve_exit_angles.append((_hover_pos - prev_pt).angle())
			_recalculate_committed_cost()
			_refresh_reference_angle()
			_update_hover_preview(hit["pos"])
			_emit_path_confirmation()
			_emit_status_hint()


func _refresh_reference_angle() -> void:
	if not _curve_exit_angles.is_empty():
		_reference_angle = _curve_exit_angles[_curve_exit_angles.size() - 1]
		_has_reference_angle = true
	elif _waypoints.size() >= 2:
		var prev_a: Vector2 = _waypoints[_waypoints.size() - 2]
		var prev_b: Vector2 = _waypoints[_waypoints.size() - 1]
		_reference_angle = (prev_b - prev_a).angle()
		_has_reference_angle = true
	else:
		_reference_angle = _start_reference_angle
		_has_reference_angle = _has_start_reference_angle


func _recalculate_committed_cost() -> void:
	var total: int = 0
	var tier := _active_road_tier()
	for i: int in range(_waypoints.size() - 1):
		total += _calculate_segment_cost(_waypoints[i], _waypoints[i + 1], tier)
	_committed_cost = total
	_current_cost = total


func _emit_path_confirmation() -> void:
	if state == State.PLOTTING and _waypoints.size() >= 2:
		confirmation_changed.emit(true, get_confirm_world_pos(), _committed_cost)
	else:
		confirmation_changed.emit(false, Vector3.ZERO, 0)


func _emit_status_hint() -> void:
	if state == State.DISABLED or not is_road_build_mode():
		status_changed.emit("")
		return
	if path_style != PathStyle.CURVE:
		status_changed.emit("")
		return

	if state == State.IDLE:
		status_changed.emit("Curve Road: Click start point (C to switch to Straight)")
	elif not _has_curve_control:
		if _waypoints.size() >= 2:
			status_changed.emit("Curve Road: Click next bend point, or ✓ Build to finish")
		else:
			status_changed.emit("Curve Road: Click bend / control point")
	else:
		status_changed.emit("Curve Road: Click end point to complete curve (Right-click to adjust bend)")


func _update_upgrade_hover(raw_pt: Vector2) -> void:
	var hit_seg := road_network.find_nearest_segment_point(raw_pt, 4.5)
	if hit_seg.is_empty():
		_hovered_seg_id = -1
		_current_valid = false
		_current_cost = 0
		_clear_preview()
		return

	var seg: RoadNetwork.RoadSegment = hit_seg["segment"]
	_hovered_seg_id = seg.id
	_start_pos = road_network.nodes[seg.node_a].pos
	_end_pos = road_network.nodes[seg.node_b].pos

	if seg.tier == RoadNetwork.RoadTier.FOUR_LANE:
		_current_valid = false
		_current_cost = 0
		_rebuild_single_ghost_mesh(_start_pos, _end_pos, false, road_network.avenue_sidewalk_width)
		return

	var validation := road_network.validate_upgrade(seg.id)
	_current_cost = calculate_upgrade_cost(seg)
	var affordable := economy_manager == null or economy_manager.can_afford(_current_cost)
	_current_valid = validation["valid"] and affordable
	_rebuild_single_ghost_mesh(_start_pos, _end_pos, _current_valid, road_network.avenue_sidewalk_width)


func _update_hover_preview(raw_cursor: Vector2) -> void:
	if _waypoints.is_empty():
		return
	_raw_hover_world = raw_cursor
	var prev_pt: Vector2 = _waypoints[_waypoints.size() - 1]
	_has_hover = true

	var tier := _active_road_tier()

	if path_style == PathStyle.CURVE:
		if not _has_curve_control:
			_hover_pos = _snap_curve_control_point(prev_pt, raw_cursor)
			_hover_curve_points.clear()
			_hover_cost = 0
			_hover_valid = prev_pt.distance_to(_hover_pos) >= curve_min_control_dist
			_snap_marker_inst.visible = true
			_snap_marker_inst.position = Vector3(_hover_pos.x, 0.05, _hover_pos.y)
			_rebuild_path_ghost_mesh()
			return

		_hover_pos = _snap_curve_end_point(prev_pt, _curve_control, raw_cursor)
		_snap_marker_inst.visible = true
		_snap_marker_inst.position = Vector3(_hover_pos.x, 0.05, _hover_pos.y)

		_hover_curve_points = _sample_quadratic_bezier(prev_pt, _curve_control, _hover_pos)
		var curve_check := _validate_candidate_curve(prev_pt, _curve_control, _hover_pos, _hover_curve_points, tier)
		_hover_cost = _calculate_polyline_cost(_hover_curve_points, tier)
		var affordable_curve := economy_manager == null or economy_manager.can_afford(_committed_cost + _hover_cost)
		_hover_valid = curve_check["valid"] and affordable_curve
		_rebuild_path_ghost_mesh()
		return

	_hover_curve_points.clear()
	_hover_pos = _snap_next_point(prev_pt, raw_cursor, _reference_angle, _has_reference_angle)
	_snap_marker_inst.visible = true
	_snap_marker_inst.position = Vector3(_hover_pos.x, 0.05, _hover_pos.y)

	var validation := _validate_candidate_leg(_waypoints, prev_pt, _hover_pos, tier)
	_hover_cost = _calculate_segment_cost(prev_pt, _hover_pos, tier)
	var affordable := economy_manager == null or economy_manager.can_afford(_committed_cost + _hover_cost)
	_hover_valid = validation["valid"] and affordable
	_rebuild_path_ghost_mesh()


func _sample_quadratic_bezier(p0: Vector2, p1: Vector2, p2: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	if p0.distance_to(p2) < 0.25:
		return result

	const LUT_STEPS := 32
	var lut_pts := PackedVector2Array()
	var lut_len := PackedFloat32Array()
	lut_pts.resize(LUT_STEPS + 1)
	lut_len.resize(LUT_STEPS + 1)

	var accum := 0.0
	var prev := p0
	lut_pts[0] = p0
	lut_len[0] = 0.0
	for i: int in range(1, LUT_STEPS + 1):
		var t := float(i) / float(LUT_STEPS)
		var omt := 1.0 - t
		var pt := (omt * omt) * p0 + (2.0 * omt * t) * p1 + (t * t) * p2
		accum += prev.distance_to(pt)
		lut_pts[i] = pt
		lut_len[i] = accum
		prev = pt

	if accum < road_network.min_segment_length:
		return PackedVector2Array([p0, p2])

	var v0 := p1 - p0
	var v1 := p2 - p1
	var bend_rad := 0.0
	if v0.length() > 0.05 and v1.length() > 0.05:
		bend_rad = absf(v0.angle_to(v1))

	if bend_rad < deg_to_rad(4.0):
		return PackedVector2Array([p0, p2])

	var min_chord := maxf(road_network.min_segment_length + 0.8, 4.8)
	var max_chords := maxi(1, int(floor(accum / min_chord)))
	var by_len := int(ceil(accum / maxf(curve_target_chord_length, min_chord)))
	var by_ang := int(ceil(bend_rad / deg_to_rad(maxf(6.0, curve_max_chord_angle_deg))))
	var num_chords := clampi(maxi(by_len, by_ang), 1, mini(14, max_chords))

	if num_chords == 1:
		return PackedVector2Array([p0, p2])

	result.resize(num_chords + 1)
	result[0] = p0
	result[num_chords] = p2

	var lut_idx := 0
	for c: int in range(1, num_chords):
		var target_s := accum * (float(c) / float(num_chords))
		while lut_idx < LUT_STEPS - 1 and lut_len[lut_idx + 1] < target_s:
			lut_idx += 1
		var s0 := lut_len[lut_idx]
		var s1 := lut_len[lut_idx + 1]
		var frac := (target_s - s0) / maxf(0.0001, s1 - s0)
		result[c] = lut_pts[lut_idx].lerp(lut_pts[lut_idx + 1], clampf(frac, 0.0, 1.0))

	return result


func _calculate_polyline_cost(pts: PackedVector2Array, tier: RoadNetwork.RoadTier) -> int:
	var total: int = 0
	for i: int in range(pts.size() - 1):
		total += _calculate_segment_cost(pts[i], pts[i + 1], tier)
	return total


func _validate_candidate_curve(
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	sampled_pts: PackedVector2Array,
	tier: RoadNetwork.RoadTier
) -> Dictionary:
	if sampled_pts.size() < 2:
		return { "valid": false, "reason": "Curve too short" }

	var v0 := p1 - p0
	var v1 := p2 - p1
	if v0.length() < 0.25 or v1.length() < 0.25:
		return { "valid": false, "reason": "Invalid curve handle" }

	# Disallow extreme hairpin fold-backs that cause chords to overlap
	if absf(v0.angle_to(v1)) > deg_to_rad(150.0):
		return { "valid": false, "reason": "Curve bend too tight" }

	var virtual_path := _waypoints.duplicate()
	for i: int in range(sampled_pts.size() - 1):
		var a: Vector2 = sampled_pts[i]
		var b: Vector2 = sampled_pts[i + 1]
		var leg_check := _validate_candidate_leg(virtual_path, a, b, tier)
		if not leg_check["valid"]:
			return leg_check
		virtual_path.append(b)

	return { "valid": true, "reason": "" }


func _validate_candidate_leg(
	existing_draft: PackedVector2Array,
	p_start: Vector2,
	p_end: Vector2,
	tier: RoadNetwork.RoadTier
) -> Dictionary:
	var base_check := road_network.validate_road(p_start, p_end, tier)
	if not base_check["valid"]:
		return base_check

	var new_dir := (p_end - p_start).normalized()
	var min_angle_rad := deg_to_rad(road_network.min_fork_angle_deg)
	var tol := road_network.merge_tolerance

	# 1. Check bend angle at the corner with the immediately preceding draft leg
	if existing_draft.size() >= 2:
		var prev_back_dir := (existing_draft[existing_draft.size() - 2] - p_start).normalized()
		if absf(new_dir.angle_to(prev_back_dir)) < min_angle_rad:
			return { "valid": false, "reason": "Turn angle too sharp" }

	# 2. Check angles, duplicates, and crossings against all earlier draft legs
	for i: int in range(existing_draft.size() - 1):
		var da: Vector2 = existing_draft[i]
		var db: Vector2 = existing_draft[i + 1]
		var leg_vec := db - da
		if leg_vec.length() <= 0.01:
			continue
		var leg_dir := leg_vec.normalized()

		# Disallow retracing an identical draft leg
		if (da.distance_to(p_start) <= tol and db.distance_to(p_end) <= tol) or (da.distance_to(p_end) <= tol and db.distance_to(p_start) <= tol):
			return { "valid": false, "reason": "Duplicate draft segment" }

		# Endpoint angle check when closing onto an earlier draft vertex
		if da.distance_to(p_end) <= tol:
			if absf((-new_dir).angle_to(leg_dir)) < min_angle_rad:
				return { "valid": false, "reason": "Angle too sharp at loop" }
			continue
		if db.distance_to(p_end) <= tol:
			if absf((-new_dir).angle_to(-leg_dir)) < min_angle_rad:
				return { "valid": false, "reason": "Angle too sharp at loop" }
			continue

		# Skip legs sharing p_start (handled by corner check above)
		if da.distance_to(p_start) <= tol or db.distance_to(p_start) <= tol:
			continue

		# T-junction onto the interior of an earlier draft leg
		var closest_end := Geometry2D.get_closest_point_to_segment(p_end, da, db)
		if closest_end.distance_to(p_end) <= tol:
			var t_ang := absf((-new_dir).angle_to(leg_dir))
			t_ang = minf(t_ang, PI - t_ang)
			if t_ang < min_angle_rad:
				return { "valid": false, "reason": "Angle too sharp at draft junction" }
			continue

		# 4-way crossing against an earlier draft leg
		var hit: Variant = Geometry2D.segment_intersects_segment(p_start, p_end, da, db)
		if hit != null:
			var hit_pt: Vector2 = hit
			if hit_pt.distance_to(p_start) <= tol or hit_pt.distance_to(p_end) <= tol:
				continue
			if road_network.map_generator and not road_network.map_generator.is_land_at_world(Vector3(hit_pt.x, 0.0, hit_pt.y)):
				return { "valid": false, "reason": "Cannot intersect on water" }
			var cross_ang := absf(new_dir.angle_to(leg_dir))
			cross_ang = minf(cross_ang, PI - cross_ang)
			if cross_ang < min_angle_rad:
				return { "valid": false, "reason": "Crossing angle too shallow" }

	return { "valid": true, "reason": "" }


func _snap_start_point(raw_pt: Vector2) -> Dictionary:
	var near_node := road_network.find_nearest_node(raw_pt, node_snap_radius)
	if near_node != null:
		var ref_ang := 0.0
		var has_ang := false
		if not near_node.connected_segments.is_empty():
			var seg: RoadNetwork.RoadSegment = road_network.segments[near_node.connected_segments[0]]
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b: Vector2 = road_network.nodes[seg.node_b].pos
			ref_ang = (b - a).angle()
			has_ang = true
		return { "pos": near_node.pos, "has_angle": has_ang, "angle": ref_ang }

	var near_seg := road_network.find_nearest_segment_point(raw_pt, segment_snap_radius)
	if not near_seg.is_empty():
		var seg: RoadNetwork.RoadSegment = near_seg["segment"]
		var a: Vector2 = road_network.nodes[seg.node_a].pos
		var b: Vector2 = road_network.nodes[seg.node_b].pos
		return { "pos": near_seg["point"], "has_angle": true, "angle": (b - a).angle() }

	return { "pos": raw_pt.snapped(Vector2.ONE), "has_angle": false, "angle": 0.0 }


func _snap_curve_control_point(anchor: Vector2, raw_pt: Vector2) -> Vector2:
	var delta := raw_pt - anchor
	var dist := delta.length()
	if dist < 0.25:
		return anchor
	var step_rad := deg_to_rad(angle_snap_deg)
	var base_ang := _reference_angle if _has_reference_angle else 0.0
	var rel_ang := wrapf(delta.angle() - base_ang, -PI, PI)
	var snapped_ang := base_ang + roundf(rel_ang / step_rad) * step_rad
	var dir := Vector2.from_angle(snapped_ang)
	return anchor + dir * maxf(1.0, roundf(dist))


func _snap_curve_end_point(anchor: Vector2, control_pt: Vector2, raw_pt: Vector2) -> Vector2:
	var tangent_ang := (control_pt - anchor).angle()
	return _snap_next_point(control_pt, raw_pt, tangent_ang, true, anchor)


func _snap_next_point(
	origin_pt: Vector2,
	raw_pt: Vector2,
	base_angle: float,
	use_base_angle: bool,
	min_dist_ref: Vector2 = Vector2.INF
) -> Vector2:
	var check_ref := origin_pt if min_dist_ref == Vector2.INF else min_dist_ref

	# 1. Snap to existing road nodes
	var near_node := road_network.find_nearest_node(raw_pt, node_snap_radius)
	if near_node != null and near_node.pos.distance_to(check_ref) > 0.5:
		return near_node.pos

	# 2. Snap to earlier draft waypoints (supports closing loops cleanly)
	if _waypoints.size() >= 2:
		var best_wp := Vector2.ZERO
		var best_wp_d := node_snap_radius
		for i: int in range(_waypoints.size() - 1):
			var wp: Vector2 = _waypoints[i]
			if wp.distance_to(check_ref) <= 0.5:
				continue
			var d := wp.distance_to(raw_pt)
			if d <= best_wp_d:
				best_wp_d = d
				best_wp = wp
		if best_wp_d < node_snap_radius:
			return best_wp

	# 3. Snap to existing road segments
	var near_seg := road_network.find_nearest_segment_point(raw_pt, segment_snap_radius)
	if not near_seg.is_empty():
		var seg_pt: Vector2 = near_seg["point"]
		if seg_pt.distance_to(check_ref) > 0.5:
			return seg_pt

	# 4. Snap to earlier draft segments (supports T-junctions onto own draft)
	if _waypoints.size() >= 3:
		var best_seg_pt := Vector2.ZERO
		var best_seg_d := segment_snap_radius
		for i: int in range(_waypoints.size() - 2):
			var closest := Geometry2D.get_closest_point_to_segment(raw_pt, _waypoints[i], _waypoints[i + 1])
			var d := raw_pt.distance_to(closest)
			if d <= best_seg_d and closest.distance_to(check_ref) > 0.5:
				best_seg_d = d
				best_seg_pt = closest
		if best_seg_d < segment_snap_radius:
			return best_seg_pt

	# 5. Relative angle & meter snapping
	var delta := raw_pt - origin_pt
	var dist := delta.length()
	if dist < 0.25:
		return origin_pt

	var step_rad := deg_to_rad(angle_snap_deg)
	var base_ang := base_angle if use_base_angle else 0.0
	var rel_ang := wrapf(delta.angle() - base_ang, -PI, PI)
	var snapped_ang := base_ang + roundf(rel_ang / step_rad) * step_rad

	var dir := Vector2.from_angle(snapped_ang)
	var snapped_dist := maxf(1.0, roundf(dist))
	return origin_pt + dir * snapped_dist


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var hit: Variant = _ground_plane.intersects_ray(origin, dir)
	if hit == null:
		return { "hit": false, "pos": Vector2.ZERO }
	var h3: Vector3 = hit
	return { "hit": true, "pos": Vector2(h3.x, h3.z) }


func _rebuild_path_ghost_mesh() -> void:
	if _waypoints.is_empty():
		_clear_preview()
		return

	var tier := _active_road_tier()
	var w := road_network.get_sidewalk_width_for_tier(tier)
	var committed_col := Color(0.20, 0.85, 0.42, 0.72)
	var hover_col := Color(0.32, 0.92, 0.56, 0.48) if _hover_valid else Color(0.92, 0.25, 0.25, 0.58)
	var pin_col := Color(0.98, 0.94, 0.42, 0.92)
	var guide_col := Color(0.98, 0.88, 0.34, 0.55)
	var handle_col := Color(0.26, 0.84, 0.98, 0.92)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_geom := false

	# 1. Committed draft legs + smooth junction discs
	for i: int in range(_waypoints.size() - 1):
		var a: Vector2 = _waypoints[i]
		var b: Vector2 = _waypoints[i + 1]
		if a.distance_to(b) < 0.25:
			continue
		_append_ghost_segment_spans(st, a, b, w, committed_col)
		has_geom = true

	for wp: Vector2 in _waypoints:
		_add_ghost_disc(st, wp, w * 0.5, 0.052, committed_col, 18)
		has_geom = true

	# Place yellow anchor pins only at start and major step endpoints (not every intermediate curve chord)
	var pin_idx := 0
	_add_ghost_disc(st, _waypoints[0], 0.75, 0.068, pin_col, 14)
	for step_count: int in _undo_stack:
		pin_idx += step_count
		if pin_idx < _waypoints.size():
			_add_ghost_disc(st, _waypoints[pin_idx], 0.75, 0.068, pin_col, 14)

	# 2. Live uncommitted preview
	var last_wp: Vector2 = _waypoints[_waypoints.size() - 1]
	if path_style == PathStyle.CURVE:
		if not _has_curve_control:
			if _has_hover and last_wp.distance_to(_hover_pos) >= 0.25:
				_add_ghost_quad(st, last_wp, _hover_pos, 0.55, 0.066, guide_col)
				_add_ghost_disc(st, _hover_pos, 0.85, 0.072, handle_col, 14)
				has_geom = true
		else:
			# Tangent guide lines A -> B -> C + cyan control handle at B
			if last_wp.distance_to(_curve_control) >= 0.25:
				_add_ghost_quad(st, last_wp, _curve_control, 0.42, 0.066, guide_col)
			_add_ghost_disc(st, _curve_control, 0.90, 0.074, handle_col, 16)
			has_geom = true

			if _has_hover:
				if _curve_control.distance_to(_hover_pos) >= 0.25:
					_add_ghost_quad(st, _curve_control, _hover_pos, 0.42, 0.066, guide_col)
				if _hover_curve_points.size() >= 2:
					for c: int in range(_hover_curve_points.size() - 1):
						var ca: Vector2 = _hover_curve_points[c]
						var cb: Vector2 = _hover_curve_points[c + 1]
						if ca.distance_to(cb) >= 0.25:
							_append_ghost_segment_spans(st, ca, cb, w, hover_col)
						if c > 0:
							_add_ghost_disc(st, ca, w * 0.5, 0.052, hover_col, 14)
					_add_ghost_disc(st, _hover_curve_points[_hover_curve_points.size() - 1], w * 0.5, 0.052, hover_col, 14)
	elif _has_hover:
		if last_wp.distance_to(_hover_pos) >= 0.25:
			_append_ghost_segment_spans(st, last_wp, _hover_pos, w, hover_col)
			has_geom = true

	if not has_geom:
		_clear_preview()
		return

	_commit_ghost_surface(st)


func _rebuild_single_ghost_mesh(a: Vector2, b: Vector2, is_valid: bool, ghost_width: float = -1.0) -> void:
	if a.distance_to(b) < 0.25:
		_clear_preview()
		return

	var w := ghost_width if ghost_width > 0.0 else road_network.sidewalk_width
	var col := Color(0.25, 0.88, 0.45, 0.58) if is_valid else Color(0.92, 0.25, 0.25, 0.58)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_ghost_segment_spans(st, a, b, w, col)
	_commit_ghost_surface(st)


func _append_ghost_segment_spans(st: SurfaceTool, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var spans := road_network.compute_spans(a, b)
	for span: Dictionary in spans:
		var p0 := a.lerp(b, float(span["t0"]))
		var p1 := a.lerp(b, float(span["t1"]))
		if p0.distance_to(p1) <= 0.01:
			continue
		var y := road_network.bridge_height + 0.05 if span["is_bridge"] else 0.055
		_add_ghost_quad(st, p0, p1, width, y, col)


func _commit_ghost_surface(st: SurfaceTool) -> void:
	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_mesh_inst.material_override = mat
	_ghost_mesh_inst.mesh = mesh


func _add_ghost_quad(st: SurfaceTool, a: Vector2, b: Vector2, width: float, y: float, col: Color) -> void:
	var dir := (b - a).normalized()
	var right := Vector2(-dir.y, dir.x) * (width * 0.5)

	var p00 := Vector3(a.x - right.x, y, a.y - right.y)
	var p10 := Vector3(a.x + right.x, y, a.y + right.y)
	var p11 := Vector3(b.x + right.x, y, b.y + right.y)
	var p01 := Vector3(b.x - right.x, y, b.y - right.y)

	st.set_color(col)
	st.add_vertex(p00)
	st.set_color(col)
	st.add_vertex(p10)
	st.set_color(col)
	st.add_vertex(p11)

	st.set_color(col)
	st.add_vertex(p00)
	st.set_color(col)
	st.add_vertex(p11)
	st.set_color(col)
	st.add_vertex(p01)


func _add_ghost_disc(st: SurfaceTool, center: Vector2, radius: float, y: float, col: Color, segments_count: int) -> void:
	var c3 := Vector3(center.x, y, center.y)
	for i: int in range(segments_count):
		var a0 := (float(i) / float(segments_count)) * TAU
		var a1 := (float(i + 1) / float(segments_count)) * TAU
		var p0 := Vector3(center.x + cos(a0) * radius, y, center.y + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, y, center.y + sin(a1) * radius)

		st.set_color(col)
		st.add_vertex(c3)
		st.set_color(col)
		st.add_vertex(p0)
		st.set_color(col)
		st.add_vertex(p1)


func _clear_preview() -> void:
	if _ghost_mesh_inst:
		_ghost_mesh_inst.mesh = null


func _reset_path_draft() -> void:
	_waypoints.clear()
	_undo_stack.clear()
	_curve_exit_angles.clear()
	_has_curve_control = false
	_hover_curve_points.clear()
	_has_hover = false
	_hover_valid = false
	_hover_cost = 0
	_committed_cost = 0
	_current_cost = 0
	_current_valid = false
	_has_start_reference_angle = false
	_has_reference_angle = false
	_clear_preview()


func _cancel_pending() -> void:
	_selected_seg_id = -1
	_hovered_seg_id = -1
	_reset_path_draft()
	confirmation_changed.emit(false, Vector3.ZERO, 0)

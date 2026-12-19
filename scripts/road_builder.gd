extends Node3D
class_name RoadBuilder

signal confirmation_changed(active: bool, end_world_pos: Vector3, cost: int)
signal path_style_changed(style: PathStyle)
signal status_changed(message: String)

enum ToolMode { NONE = 0, BUILD_TWO_LANE = 1, BUILD_FOUR_LANE = 2, UPGRADE_AVENUE = 3 }
enum PathStyle { STRAIGHT = 0, CURVE = 1 }
enum State { DISABLED, IDLE, PLOTTING, CONFIRMING }
enum SnapKind { NONE = 0, NODE = 1, SEGMENT = 2, ALIGN = 3 }
enum DragAction { NONE = 0, DRAW_NEW_LEG = 1, DRAG_START_HANDLE = 2, DRAG_END_HANDLE = 3, DRAG_BEND_HANDLE = 4 }


class DraftLeg:
	var start_pos: Vector2 = Vector2.ZERO
	var end_pos: Vector2 = Vector2.ZERO
	var is_curved: bool = false
	var mid_handle: Vector2 = Vector2.ZERO # On-curve midpoint (t = 0.5)
	var control_pt: Vector2 = Vector2.ZERO # Quadratic Bezier P1 = 2 * mid_handle - 0.5 * (start + end)
	var sampled_points: PackedVector2Array = PackedVector2Array()
	var valid: bool = true
	var invalid_reason: String = ""
	var cost: int = 0
	var start_has_angle: bool = false
	var start_angle: float = 0.0
	var exit_angle: float = 0.0
	var snapped_end_kind: int = SnapKind.NONE


@export var road_network: RoadNetwork
@export var economy_manager: EconomyManager
@export var camera: Camera3D
@export var angle_snap_deg: float = 15.0
@export var node_snap_radius: float = 2.6
@export var segment_snap_radius: float = 2.2
@export var curve_target_chord_length: float = 9.5
@export var curve_max_chord_angle_deg: float = 18.0
@export var curve_min_control_dist: float = 3.0

const DRAG_THRESHOLD_PX := 8.0
const TOUCH_NODE_SNAP_PX := 34.0
const MOUSE_NODE_SNAP_PX := 22.0
const TOUCH_SEG_SNAP_PX := 26.0
const MOUSE_SEG_SNAP_PX := 18.0
const TOUCH_HANDLE_GRAB_PX := 42.0
const MOUSE_HANDLE_GRAB_PX := 26.0
const CARDINAL_DETENT_DEG := 8.5
const DIAGONAL_DETENT_DEG := 4.5
const STRAIGHTEN_BEND_DIST := 1.4
const ALIGN_SEARCH_RADIUS := 52.0
const PARALLEL_SEARCH_RADIUS := 42.0

var tool_mode: ToolMode = ToolMode.NONE
var path_style: PathStyle = PathStyle.STRAIGHT
var state: State = State.DISABLED

# Upgrade mode endpoints & selection
var _start_pos := Vector2.ZERO
var _end_pos := Vector2.ZERO
var _hovered_seg_id: int = -1
var _selected_seg_id: int = -1

# Draft road legs & start anchor state
var _draft_legs: Array[DraftLeg] = []
var _has_anchor: bool = false
var _anchor_pos := Vector2.ZERO
var _anchor_has_angle: bool = false
var _anchor_angle: float = 0.0
var _anchor_snap_kind: SnapKind = SnapKind.NONE

# Live uncommitted preview leg (desktop hover or active drag)
var _live_leg: DraftLeg = null
var _active_guides: Array[Dictionary] = [] # [{ "a": Vector2, "b": Vector2, "kind": String }]

var _committed_cost: int = 0
var _draft_all_valid: bool = false
var _current_valid: bool = false
var _current_cost: int = 0

# Touch & mouse gesture state
var _active_touches: Dictionary = {} # finger_index: int -> Vector2
var _primary_touch_id: int = -1
var _mouse_pressing: bool = false
var _drag_action: DragAction = DragAction.NONE
var _press_screen_pos := Vector2.ZERO
var _drag_moved: bool = false
var _pending_drag_start := Vector2.ZERO
var _pending_start_has_angle: bool = false
var _pending_start_angle: float = 0.0
var _pending_start_snap_kind: SnapKind = SnapKind.NONE
var _hovered_handle: DragAction = DragAction.NONE
var _last_hover_screen_pos := Vector2.ZERO
var _has_mouse_hover: bool = false

# Saved bend proportions when dragging endpoints of a curved leg
var _drag_bend_u: float = 0.0
var _drag_bend_v: float = 0.0
# Backup snapshot for cancelling a handle drag when a 2nd finger starts pinch-zoom
var _drag_backup_start := Vector2.ZERO
var _drag_backup_end := Vector2.ZERO
var _drag_backup_mid := Vector2.ZERO
var _drag_backup_curved: bool = false

var _ghost_mesh_inst: MeshInstance3D
var _snap_marker_inst: MeshInstance3D
var _snap_marker_mat: StandardMaterial3D
var _ground_plane := Plane(Vector3.UP, 0.0)


func _ready() -> void:
	_ghost_mesh_inst = MeshInstance3D.new()
	_ghost_mesh_inst.name = "RoadGhostMesh"
	add_child(_ghost_mesh_inst)

	_snap_marker_inst = MeshInstance3D.new()
	_snap_marker_inst.name = "SnapMarkerMesh"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.25
	disc.bottom_radius = 1.25
	disc.height = 0.06
	disc.radial_segments = 20
	_snap_marker_mat = StandardMaterial3D.new()
	_snap_marker_mat.albedo_color = Color(0.95, 0.90, 0.35, 0.85)
	_snap_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_snap_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = _snap_marker_mat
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
	path_style_changed.emit(path_style)
	if state == State.PLOTTING and _has_mouse_hover and _drag_action == DragAction.NONE:
		_update_desktop_hover(_last_hover_screen_pos)
	elif state == State.PLOTTING:
		_rebuild_path_ghost_mesh()
	_emit_status_hint()


func is_road_build_mode() -> bool:
	return tool_mode == ToolMode.BUILD_TWO_LANE or tool_mode == ToolMode.BUILD_FOUR_LANE


func can_confirm_build() -> bool:
	if tool_mode == ToolMode.UPGRADE_AVENUE:
		return state == State.CONFIRMING and _selected_seg_id != -1
	return state == State.PLOTTING and not _draft_legs.is_empty() and _draft_all_valid


func can_undo_point() -> bool:
	return state == State.PLOTTING and not _draft_legs.is_empty()


func undo_last_point() -> void:
	if state != State.PLOTTING:
		return
	if _drag_action != DragAction.NONE:
		_cancel_active_drag()
		return
	if not _draft_legs.is_empty():
		_draft_legs.pop_back()
		_live_leg = null
		_active_guides.clear()
		if _draft_legs.is_empty() and not _has_anchor:
			cancel_build()
			return
		_revalidate_all_draft_legs()
		if _has_mouse_hover:
			_update_desktop_hover(_last_hover_screen_pos)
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

	if state != State.PLOTTING or _draft_legs.is_empty():
		return

	_revalidate_all_draft_legs()
	if not _draft_all_valid:
		_emit_status_hint()
		return
	if economy_manager and not economy_manager.can_afford(_committed_cost):
		_emit_status_hint()
		return

	var flat_points := _flatten_draft_points()
	if flat_points.size() < 2:
		return
	if not road_network.commit_road_path(flat_points, _active_road_tier()):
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


func _terrain_y(_p: Vector2) -> float:
	return 0.0


func get_confirm_world_pos() -> Vector3:
	if tool_mode == ToolMode.UPGRADE_AVENUE:
		var mid := (_start_pos + _end_pos) * 0.5
		return Vector3(mid.x, _terrain_y(mid) + 0.12, mid.y)
	if not _draft_legs.is_empty():
		var last_pt: Vector2 = _draft_legs[_draft_legs.size() - 1].end_pos
		return Vector3(last_pt.x, _terrain_y(last_pt) + 0.1, last_pt.y)
	if _has_anchor:
		return Vector3(_anchor_pos.x, _terrain_y(_anchor_pos) + 0.1, _anchor_pos.y)
	return Vector3(_end_pos.x, _terrain_y(_end_pos) + 0.1, _end_pos.y)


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


func _get_draft_tip() -> Vector2:
	if not _draft_legs.is_empty():
		return _draft_legs[_draft_legs.size() - 1].end_pos
	return _anchor_pos


func _get_tip_reference_angle() -> Dictionary:
	if not _draft_legs.is_empty():
		var last_leg: DraftLeg = _draft_legs[_draft_legs.size() - 1]
		return { "has_angle": true, "angle": last_leg.exit_angle, "bidirectional": false }
	if _has_anchor and _anchor_has_angle:
		return { "has_angle": true, "angle": _anchor_angle, "bidirectional": true }
	return { "has_angle": false, "angle": 0.0, "bidirectional": true }


func _flatten_draft_points(exclude_last_leg: bool = false) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var count := _draft_legs.size() - (1 if exclude_last_leg else 0)
	if count <= 0:
		if _has_anchor:
			pts.append(_anchor_pos)
		return pts

	pts.append(_draft_legs[0].start_pos)
	for i: int in range(count):
		var leg: DraftLeg = _draft_legs[i]
		for j: int in range(1, leg.sampled_points.size()):
			pts.append(leg.sampled_points[j])
	return pts


# ------------------------------------------------------------------------------
# Input Handling (Multi-Touch Safe + Tap-and-Drag + Direct Handle Manipulation)
# ------------------------------------------------------------------------------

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
			if _drag_action != DragAction.NONE:
				_cancel_active_drag()
			elif state == State.PLOTTING:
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

	# --- Touch Input ---
	if event is InputEventScreenTouch:
		_handle_screen_touch(event)
		return

	if event is InputEventScreenDrag:
		_handle_screen_drag(event)
		return

	# --- Mouse Input (ignore emulated touch mouse events) ---
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_handle_mouse_button(event)
		return

	if event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_handle_mouse_motion(event)


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_active_touches[event.index] = event.position
		# Yield immediately to MapCameraRig whenever 2+ fingers are down (pinch-zoom / pan)
		if _active_touches.size() >= 2:
			if _drag_action != DragAction.NONE:
				_cancel_active_drag()
			_primary_touch_id = -1
			return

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

		_primary_touch_id = event.index
		_begin_pointer_press(event.position, true)
		# Do not consume single-finger touch press so MapCameraRig tracks _active_touches
		# for seamless 2-finger pinch-zoom / pan if a second finger lands.
	else:
		_active_touches.erase(event.index)
		if event.index != _primary_touch_id:
			return
		_primary_touch_id = -1
		if _drag_action != DragAction.NONE:
			_finish_pointer_release(event.position, true)
			get_viewport().set_input_as_handled()


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	_active_touches[event.index] = event.position
	if _active_touches.size() >= 2:
		if _drag_action != DragAction.NONE:
			_cancel_active_drag()
		_primary_touch_id = -1
		return

	if tool_mode == ToolMode.UPGRADE_AVENUE:
		return
	if event.index != _primary_touch_id or _drag_action == DragAction.NONE:
		return

	if not _drag_moved and event.position.distance_to(_press_screen_pos) >= DRAG_THRESHOLD_PX:
		_drag_moved = true

	if _drag_moved or _drag_action != DragAction.DRAW_NEW_LEG:
		_update_active_drag(event.position, true)
	get_viewport().set_input_as_handled()


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if get_viewport().gui_get_hovered_control() != null:
			return
		if _drag_action != DragAction.NONE:
			_cancel_active_drag()
			get_viewport().set_input_as_handled()
		elif state == State.PLOTTING:
			undo_last_point()
			get_viewport().set_input_as_handled()
		elif state == State.CONFIRMING:
			cancel_build()
			get_viewport().set_input_as_handled()
		return

	if event.button_index != MOUSE_BUTTON_LEFT:
		return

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

		_mouse_pressing = true
		if _begin_pointer_press(event.position, false):
			get_viewport().set_input_as_handled()
	else:
		if not _mouse_pressing:
			return
		_mouse_pressing = false
		if _drag_action != DragAction.NONE:
			_finish_pointer_release(event.position, false)
			get_viewport().set_input_as_handled()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	_last_hover_screen_pos = event.position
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

	if _drag_action != DragAction.NONE and _mouse_pressing:
		if not _drag_moved and event.position.distance_to(_press_screen_pos) >= DRAG_THRESHOLD_PX:
			_drag_moved = true
		if _drag_moved or _drag_action != DragAction.DRAW_NEW_LEG:
			_update_active_drag(event.position, false)
		return

	if get_viewport().gui_get_hovered_control() != null:
		_has_mouse_hover = false
		_hovered_handle = DragAction.NONE
		_live_leg = null
		_active_guides.clear()
		_snap_marker_inst.visible = false
		if state == State.PLOTTING:
			_rebuild_path_ghost_mesh()
		return

	_has_mouse_hover = true
	_update_desktop_hover(event.position)


func _begin_pointer_press(screen_pos: Vector2, is_touch: bool) -> bool:
	_press_screen_pos = screen_pos
	_drag_moved = false

	# 1. Check if grabbing an editable handle on the active draft
	if state == State.PLOTTING and not _draft_legs.is_empty():
		var grabbed := _hit_test_handle(screen_pos, is_touch)
		if grabbed != DragAction.NONE:
			var last_leg: DraftLeg = _draft_legs[_draft_legs.size() - 1]
			_drag_backup_start = last_leg.start_pos
			_drag_backup_end = last_leg.end_pos
			_drag_backup_mid = last_leg.mid_handle
			_drag_backup_curved = last_leg.is_curved
			_capture_leg_bend_ratio(last_leg)
			_drag_action = grabbed
			_live_leg = null
			_active_guides.clear()
			_rebuild_path_ghost_mesh()
			_emit_status_hint()
			return true

	# 2. Otherwise prepare to draw a new leg (via drag or tap)
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return false

	if state == State.IDLE:
		var snap := _snap_start_point(hit["pos"], screen_pos, is_touch)
		_pending_drag_start = snap["pos"]
		_pending_start_has_angle = snap["has_angle"]
		_pending_start_angle = snap["angle"]
		_pending_start_snap_kind = snap["snap_kind"]
		_drag_action = DragAction.DRAW_NEW_LEG
		_show_snap_marker(_pending_drag_start, _pending_start_snap_kind, screen_pos)
		return true

	if state == State.PLOTTING:
		_pending_drag_start = _get_draft_tip()
		var tip_ref := _get_tip_reference_angle()
		_pending_start_has_angle = tip_ref["has_angle"]
		_pending_start_angle = tip_ref["angle"]
		_pending_start_snap_kind = SnapKind.NODE
		_drag_action = DragAction.DRAW_NEW_LEG
		return true

	return false


func _update_active_drag(screen_pos: Vector2, is_touch: bool) -> void:
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return
	var raw_pt: Vector2 = hit["pos"]

	match _drag_action:
		DragAction.DRAW_NEW_LEG:
			var tip_ref := _get_tip_reference_angle() if state == State.PLOTTING else {
				"has_angle": _pending_start_has_angle,
				"angle": _pending_start_angle,
				"bidirectional": true,
			}
			var snap := _snap_end_point(
				_pending_drag_start,
				raw_pt,
				screen_pos,
				is_touch,
				float(tip_ref["angle"]),
				bool(tip_ref["has_angle"]),
				false
			)
			_active_guides = snap["guides"]
			var end_pt: Vector2 = snap["pos"]
			_show_snap_marker(end_pt, snap["snap_kind"], screen_pos)
			_live_leg = _build_candidate_leg(
				_pending_drag_start,
				end_pt,
				bool(tip_ref["has_angle"]),
				float(tip_ref["angle"]),
				bool(tip_ref["bidirectional"]),
				snap["snap_kind"],
				path_style == PathStyle.CURVE
			)
			_rebuild_path_ghost_mesh()
			_emit_status_hint()

		DragAction.DRAG_END_HANDLE:
			if _draft_legs.is_empty():
				return
			var last_leg: DraftLeg = _draft_legs[_draft_legs.size() - 1]
			var has_ref := last_leg.start_has_angle
			var ref_ang := last_leg.start_angle
			if _draft_legs.size() >= 2:
				has_ref = true
				ref_ang = _draft_legs[_draft_legs.size() - 2].exit_angle
			var snap := _snap_end_point(
				last_leg.start_pos,
				raw_pt,
				screen_pos,
				is_touch,
				ref_ang,
				has_ref,
				true
			)
			_active_guides = snap["guides"]
			last_leg.end_pos = snap["pos"]
			last_leg.snapped_end_kind = snap["snap_kind"]
			_apply_preserved_bend_ratio(last_leg)
			_show_snap_marker(last_leg.end_pos, snap["snap_kind"], screen_pos)
			_revalidate_all_draft_legs()
			_rebuild_path_ghost_mesh()
			_emit_path_confirmation()
			_emit_status_hint()

		DragAction.DRAG_START_HANDLE:
			if _draft_legs.size() != 1:
				return
			var leg: DraftLeg = _draft_legs[0]
			var snap := _snap_start_point(raw_pt, screen_pos, is_touch)
			_active_guides.clear()
			leg.start_pos = snap["pos"]
			leg.start_has_angle = snap["has_angle"]
			leg.start_angle = snap["angle"]
			_anchor_pos = leg.start_pos
			_anchor_has_angle = leg.start_has_angle
			_anchor_angle = leg.start_angle
			_apply_preserved_bend_ratio(leg)
			_show_snap_marker(leg.start_pos, snap["snap_kind"], screen_pos)
			_revalidate_all_draft_legs()
			_rebuild_path_ghost_mesh()
			_emit_path_confirmation()
			_emit_status_hint()

		DragAction.DRAG_BEND_HANDLE:
			if _draft_legs.is_empty():
				return
			var last_leg: DraftLeg = _draft_legs[_draft_legs.size() - 1]
			var chord_mid := (last_leg.start_pos + last_leg.end_pos) * 0.5
			var chord_len := last_leg.start_pos.distance_to(last_leg.end_pos)
			var straight_snap_dist := maxf(STRAIGHTEN_BEND_DIST, _screen_px_to_world_radius(screen_pos, 14.0 if is_touch else 9.0))
			_active_guides.clear()
			if raw_pt.distance_to(chord_mid) <= straight_snap_dist or chord_len < road_network.min_segment_length:
				last_leg.is_curved = false
				last_leg.mid_handle = chord_mid
			else:
				# Clamp bend handle distance so users cannot accidentally create extreme self-overlapping loops
				var offset := raw_pt - chord_mid
				var max_offset := maxf(chord_len * 0.68, 6.0)
				if offset.length() > max_offset:
					offset = offset.normalized() * max_offset
				last_leg.is_curved = true
				last_leg.mid_handle = chord_mid + offset
			_snap_marker_inst.visible = false
			_revalidate_all_draft_legs()
			_rebuild_path_ghost_mesh()
			_emit_path_confirmation()
			_emit_status_hint()


func _finish_pointer_release(screen_pos: Vector2, is_touch: bool) -> void:
	var action := _drag_action
	_drag_action = DragAction.NONE
	_active_guides.clear()
	_snap_marker_inst.visible = false

	match action:
		DragAction.DRAG_START_HANDLE, DragAction.DRAG_END_HANDLE, DragAction.DRAG_BEND_HANDLE:
			_revalidate_all_draft_legs()
			_rebuild_path_ghost_mesh()
			_emit_path_confirmation()
			_emit_status_hint()
			return

		DragAction.DRAW_NEW_LEG:
			if _drag_moved:
				# Drag-to-draw: commit the dragged leg if it has meaningful length
				if _live_leg != null and _live_leg.start_pos.distance_to(_live_leg.end_pos) >= 1.5:
					if state == State.IDLE:
						_has_anchor = true
						_anchor_pos = _pending_drag_start
						_anchor_has_angle = _pending_start_has_angle
						_anchor_angle = _pending_start_angle
						_anchor_snap_kind = _pending_start_snap_kind
						state = State.PLOTTING
					_draft_legs.append(_live_leg)
					_live_leg = null
					_revalidate_all_draft_legs()
					_rebuild_path_ghost_mesh()
					_emit_path_confirmation()
					_emit_status_hint()
				else:
					_live_leg = null
					if state == State.IDLE:
						_has_anchor = true
						_anchor_pos = _pending_drag_start
						_anchor_has_angle = _pending_start_has_angle
						_anchor_angle = _pending_start_angle
						_anchor_snap_kind = _pending_start_snap_kind
						state = State.PLOTTING
					_rebuild_path_ghost_mesh()
					_emit_path_confirmation()
					_emit_status_hint()
			else:
				# Tap-to-place / Tap-to-chain
				_live_leg = null
				var hit := _raycast_ground(screen_pos)
				if not hit["hit"]:
					_rebuild_path_ghost_mesh()
					return
				if state == State.IDLE:
					_has_anchor = true
					_anchor_pos = _pending_drag_start
					_anchor_has_angle = _pending_start_has_angle
					_anchor_angle = _pending_start_angle
					_anchor_snap_kind = _pending_start_snap_kind
					state = State.PLOTTING
					_rebuild_path_ghost_mesh()
					_emit_path_confirmation()
					_emit_status_hint()
				elif state == State.PLOTTING:
					var tip := _get_draft_tip()
					var tip_ref := _get_tip_reference_angle()
					var snap := _snap_end_point(
						tip,
						hit["pos"],
						screen_pos,
						is_touch,
						float(tip_ref["angle"]),
						bool(tip_ref["has_angle"]),
						false
					)
					var end_pt: Vector2 = snap["pos"]
					if tip.distance_to(end_pt) >= 1.5:
						var new_leg := _build_candidate_leg(
							tip,
							end_pt,
							bool(tip_ref["has_angle"]),
							float(tip_ref["angle"]),
							bool(tip_ref["bidirectional"]),
							snap["snap_kind"],
							path_style == PathStyle.CURVE
						)
						_draft_legs.append(new_leg)
						_revalidate_all_draft_legs()
						_rebuild_path_ghost_mesh()
						_emit_path_confirmation()
						_emit_status_hint()


func _cancel_active_drag() -> void:
	var action := _drag_action
	_drag_action = DragAction.NONE
	_drag_moved = false
	_live_leg = null
	_active_guides.clear()
	_snap_marker_inst.visible = false

	if (action == DragAction.DRAG_START_HANDLE or action == DragAction.DRAG_END_HANDLE or action == DragAction.DRAG_BEND_HANDLE) and not _draft_legs.is_empty():
		var last_leg: DraftLeg = _draft_legs[_draft_legs.size() - 1]
		last_leg.start_pos = _drag_backup_start
		last_leg.end_pos = _drag_backup_end
		last_leg.mid_handle = _drag_backup_mid
		last_leg.is_curved = _drag_backup_curved
		if _draft_legs.size() == 1:
			_anchor_pos = last_leg.start_pos
		_revalidate_all_draft_legs()

	_rebuild_path_ghost_mesh()
	_emit_path_confirmation()
	_emit_status_hint()


func _update_desktop_hover(screen_pos: Vector2) -> void:
	if state == State.IDLE:
		_hovered_handle = DragAction.NONE
		var hit := _raycast_ground(screen_pos)
		if hit["hit"]:
			var snap := _snap_start_point(hit["pos"], screen_pos, false)
			_show_snap_marker(snap["pos"], snap["snap_kind"], screen_pos)
		else:
			_snap_marker_inst.visible = false
		return

	if state == State.PLOTTING:
		var hover_h := _hit_test_handle(screen_pos, false)
		if hover_h != DragAction.NONE:
			_hovered_handle = hover_h
			_live_leg = null
			_active_guides.clear()
			_snap_marker_inst.visible = false
			_rebuild_path_ghost_mesh()
			return

		_hovered_handle = DragAction.NONE
		var hit := _raycast_ground(screen_pos)
		if not hit["hit"]:
			_live_leg = null
			_active_guides.clear()
			_snap_marker_inst.visible = false
			_rebuild_path_ghost_mesh()
			return

		var tip := _get_draft_tip()
		var tip_ref := _get_tip_reference_angle()
		var snap := _snap_end_point(
			tip,
			hit["pos"],
			screen_pos,
			false,
			float(tip_ref["angle"]),
			bool(tip_ref["has_angle"]),
			false
		)
		_active_guides = snap["guides"]
		var end_pt: Vector2 = snap["pos"]
		_show_snap_marker(end_pt, snap["snap_kind"], screen_pos)
		_live_leg = _build_candidate_leg(
			tip,
			end_pt,
			bool(tip_ref["has_angle"]),
			float(tip_ref["angle"]),
			bool(tip_ref["bidirectional"]),
			snap["snap_kind"],
			path_style == PathStyle.CURVE
		)
		_rebuild_path_ghost_mesh()


# ------------------------------------------------------------------------------
# Leg Construction, Bend Math & Validation
# ------------------------------------------------------------------------------

func _build_candidate_leg(
	p_start: Vector2,
	p_end: Vector2,
	has_ref_angle: bool,
	ref_angle: float,
	bidirectional_ref: bool,
	snap_kind: SnapKind,
	auto_curve: bool
) -> DraftLeg:
	var leg := DraftLeg.new()
	leg.start_pos = p_start
	leg.end_pos = p_end
	leg.start_has_angle = has_ref_angle
	leg.start_angle = ref_angle
	leg.snapped_end_kind = snap_kind
	leg.is_curved = false
	leg.mid_handle = (p_start + p_end) * 0.5

	if auto_curve and p_start.distance_to(p_end) >= road_network.min_segment_length:
		var auto_mid := _compute_auto_curve_midpoint(p_start, p_end, has_ref_angle, ref_angle, bidirectional_ref)
		if auto_mid.distance_to(leg.mid_handle) >= 0.4:
			leg.is_curved = true
			leg.mid_handle = auto_mid

	var prev_pts := _flatten_draft_points(false)
	if prev_pts.is_empty():
		prev_pts = PackedVector2Array([p_start])
	_update_leg_geometry(leg, prev_pts, _active_road_tier(), _committed_cost)
	return leg


func _compute_auto_curve_midpoint(
	p0: Vector2,
	p2: Vector2,
	has_ref_angle: bool,
	ref_angle: float,
	bidirectional_ref: bool
) -> Vector2:
	var chord := p2 - p0
	var chord_len := chord.length()
	var mid_straight := (p0 + p2) * 0.5
	if chord_len < 1.0:
		return mid_straight

	if has_ref_angle:
		var t0 := Vector2.from_angle(ref_angle)
		if bidirectional_ref and t0.dot(chord.normalized()) < 0.0:
			t0 = -t0
		var ang_diff := wrapf(chord.angle() - t0.angle(), -PI, PI)
		if absf(ang_diff) >= deg_to_rad(6.0) and absf(ang_diff) <= deg_to_rad(125.0):
			var cos_a := maxf(0.38, cos(ang_diff))
			var handle_dist := clampf(chord_len / (2.0 * cos_a), chord_len * 0.28, chord_len * 0.78)
			var p1 := p0 + t0 * handle_dist
			return p0 * 0.25 + p1 * 0.5 + p2 * 0.25
		return mid_straight

	# Open grass in Curve mode: gentle predictable arc ready for midpoint handle adjustment
	var fwd := chord / chord_len
	var perp := Vector2(-fwd.y, fwd.x)
	return mid_straight + perp * clampf(chord_len * 0.14, 1.8, 12.0)


func _capture_leg_bend_ratio(leg: DraftLeg) -> void:
	if not leg.is_curved:
		_drag_bend_u = 0.0
		_drag_bend_v = 0.0
		return
	var chord := leg.end_pos - leg.start_pos
	var clen := maxf(0.1, chord.length())
	var fwd := chord / clen
	var perp := Vector2(-fwd.y, fwd.x)
	var rel := leg.mid_handle - (leg.start_pos + leg.end_pos) * 0.5
	_drag_bend_u = rel.dot(fwd) / clen
	_drag_bend_v = rel.dot(perp) / clen


func _apply_preserved_bend_ratio(leg: DraftLeg) -> void:
	var chord := leg.end_pos - leg.start_pos
	var clen := chord.length()
	var mid := (leg.start_pos + leg.end_pos) * 0.5
	if not leg.is_curved or clen < 0.5:
		leg.mid_handle = mid
		return
	var fwd := chord / clen
	var perp := Vector2(-fwd.y, fwd.x)
	leg.mid_handle = mid + fwd * (_drag_bend_u * clen) + perp * (_drag_bend_v * clen)


func _revalidate_all_draft_legs() -> void:
	var tier := _active_road_tier()
	var accum_pts := PackedVector2Array()
	var total_cost: int = 0
	var all_ok: bool = not _draft_legs.is_empty()

	for i: int in range(_draft_legs.size()):
		var leg: DraftLeg = _draft_legs[i]
		if i == 0:
			accum_pts = PackedVector2Array([leg.start_pos])
		_update_leg_geometry(leg, accum_pts, tier, total_cost)
		if not leg.valid:
			all_ok = false
		total_cost += leg.cost
		for j: int in range(1, leg.sampled_points.size()):
			accum_pts.append(leg.sampled_points[j])

	_committed_cost = total_cost
	_current_cost = total_cost
	_draft_all_valid = all_ok


func _update_leg_geometry(
	leg: DraftLeg,
	prev_points: PackedVector2Array,
	tier: RoadNetwork.RoadTier,
	prior_cost: int
) -> void:
	if leg.is_curved:
		leg.control_pt = leg.mid_handle * 2.0 - (leg.start_pos + leg.end_pos) * 0.5
		leg.sampled_points = _sample_quadratic_bezier(leg.start_pos, leg.control_pt, leg.end_pos)
		var check := _validate_candidate_curve(prev_points, leg.start_pos, leg.control_pt, leg.end_pos, leg.sampled_points, tier)
		leg.valid = bool(check["valid"])
		leg.invalid_reason = String(check["reason"])
		leg.cost = _calculate_polyline_cost(leg.sampled_points, tier)
		var exit_vec := leg.end_pos - leg.control_pt
		if exit_vec.length() < 0.05 and leg.sampled_points.size() >= 2:
			exit_vec = leg.end_pos - leg.sampled_points[leg.sampled_points.size() - 2]
		if exit_vec.length() >= 0.01:
			leg.exit_angle = exit_vec.angle()
	else:
		leg.mid_handle = (leg.start_pos + leg.end_pos) * 0.5
		leg.control_pt = leg.mid_handle
		leg.sampled_points = PackedVector2Array([leg.start_pos, leg.end_pos])
		var check := _validate_candidate_leg(prev_points, leg.start_pos, leg.end_pos, tier)
		leg.valid = bool(check["valid"])
		leg.invalid_reason = String(check["reason"])
		leg.cost = _calculate_segment_cost(leg.start_pos, leg.end_pos, tier)
		if leg.start_pos.distance_to(leg.end_pos) >= 0.01:
			leg.exit_angle = (leg.end_pos - leg.start_pos).angle()

	if leg.valid and economy_manager != null and not economy_manager.can_afford(prior_cost + leg.cost):
		leg.valid = false
		leg.invalid_reason = "Not enough funds"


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
	existing_draft: PackedVector2Array,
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
		return { "valid": false, "reason": "Curve bend too tight" }

	if absf(v0.angle_to(v1)) > deg_to_rad(150.0):
		return { "valid": false, "reason": "Curve bend too tight" }

	var virtual_path := existing_draft.duplicate()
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

	if existing_draft.size() >= 2:
		var prev_back_dir := (existing_draft[existing_draft.size() - 2] - p_start).normalized()
		if absf(new_dir.angle_to(prev_back_dir)) < min_angle_rad:
			return { "valid": false, "reason": "Turn angle too sharp" }

	for i: int in range(existing_draft.size() - 1):
		var da: Vector2 = existing_draft[i]
		var db: Vector2 = existing_draft[i + 1]
		var leg_vec := db - da
		if leg_vec.length() <= 0.01:
			continue
		var leg_dir := leg_vec.normalized()

		if (da.distance_to(p_start) <= tol and db.distance_to(p_end) <= tol) or (da.distance_to(p_end) <= tol and db.distance_to(p_start) <= tol):
			return { "valid": false, "reason": "Duplicate draft segment" }

		if da.distance_to(p_end) <= tol:
			if absf((-new_dir).angle_to(leg_dir)) < min_angle_rad:
				return { "valid": false, "reason": "Angle too sharp at loop" }
			continue
		if db.distance_to(p_end) <= tol:
			if absf((-new_dir).angle_to(-leg_dir)) < min_angle_rad:
				return { "valid": false, "reason": "Angle too sharp at loop" }
			continue

		if da.distance_to(p_start) <= tol or db.distance_to(p_start) <= tol:
			continue

		var closest_end := Geometry2D.get_closest_point_to_segment(p_end, da, db)
		if closest_end.distance_to(p_end) <= tol:
			var t_ang := absf((-new_dir).angle_to(leg_dir))
			t_ang = minf(t_ang, PI - t_ang)
			if t_ang < min_angle_rad:
				return { "valid": false, "reason": "Angle too sharp at draft junction" }
			continue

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


# ------------------------------------------------------------------------------
# Zoom-Aware Magnetic Snapping, Handle Hit-Testing & Alignment Guides
# ------------------------------------------------------------------------------

func _screen_px_to_world_radius(screen_pos: Vector2, px: float) -> float:
	if camera == null:
		return node_snap_radius
	var h0 := _raycast_ground(screen_pos)
	var h1 := _raycast_ground(screen_pos + Vector2(px, 0.0))
	if h0["hit"] and h1["hit"]:
		return (h0["pos"] as Vector2).distance_to(h1["pos"] as Vector2)
	return node_snap_radius


func _get_world_ui_scale() -> float:
	if camera == null:
		return 1.0
	var vp_center := get_viewport().get_visible_rect().size * 0.5
	var w_px := _screen_px_to_world_radius(vp_center, 18.0)
	return clampf(w_px / 1.5, 0.75, 2.6)


func _world_to_screen(pt: Vector2, y: float = 0.08) -> Vector2:
	if camera == null:
		return Vector2(-9999.0, -9999.0)
	var w3 := Vector3(pt.x, y, pt.y)
	if camera.is_position_behind(w3):
		return Vector2(-9999.0, -9999.0)
	return camera.unproject_position(w3)


func _hit_test_handle(screen_pos: Vector2, is_touch: bool) -> DragAction:
	if state != State.PLOTTING or _draft_legs.is_empty():
		return DragAction.NONE

	var grab_px := TOUCH_HANDLE_GRAB_PX if is_touch else MOUSE_HANDLE_GRAB_PX
	var last_leg: DraftLeg = _draft_legs[_draft_legs.size() - 1]

	var best_action: DragAction = DragAction.NONE
	var best_dist: float = grab_px

	# 1. Bend handle (midpoint of latest leg)
	if last_leg.start_pos.distance_to(last_leg.end_pos) >= road_network.min_segment_length:
		var bend_sc := _world_to_screen(last_leg.mid_handle)
		var d_bend := screen_pos.distance_to(bend_sc)
		if d_bend < best_dist:
			best_dist = d_bend
			best_action = DragAction.DRAG_BEND_HANDLE

	# 2. End handle (tip of latest leg)
	var end_sc := _world_to_screen(last_leg.end_pos)
	var d_end := screen_pos.distance_to(end_sc)
	if d_end < best_dist:
		best_dist = d_end
		best_action = DragAction.DRAG_END_HANDLE

	# 3. Start handle (only when drafting a single leg so chain anchors stay stable)
	if _draft_legs.size() == 1:
		var start_sc := _world_to_screen(last_leg.start_pos)
		var d_start := screen_pos.distance_to(start_sc)
		if d_start < best_dist:
			best_dist = d_start
			best_action = DragAction.DRAG_START_HANDLE

	return best_action


func _snap_start_point(raw_pt: Vector2, screen_pos: Vector2, is_touch: bool) -> Dictionary:
	var node_r := clampf(
		_screen_px_to_world_radius(screen_pos, TOUCH_NODE_SNAP_PX if is_touch else MOUSE_NODE_SNAP_PX),
		node_snap_radius,
		11.0
	)
	var seg_r := clampf(
		_screen_px_to_world_radius(screen_pos, TOUCH_SEG_SNAP_PX if is_touch else MOUSE_SEG_SNAP_PX),
		segment_snap_radius,
		8.5
	)

	var near_node := road_network.find_nearest_node(raw_pt, node_r)
	if near_node != null:
		var ref_ang := 0.0
		var has_ang := false
		if not near_node.connected_segments.is_empty():
			var seg: RoadNetwork.RoadSegment = road_network.segments[near_node.connected_segments[0]]
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b: Vector2 = road_network.nodes[seg.node_b].pos
			ref_ang = (b - a).angle()
			has_ang = true
		return { "pos": near_node.pos, "has_angle": has_ang, "angle": ref_ang, "snap_kind": SnapKind.NODE }

	var near_seg := road_network.find_nearest_segment_point(raw_pt, seg_r)
	if not near_seg.is_empty():
		var seg: RoadNetwork.RoadSegment = near_seg["segment"]
		var a: Vector2 = road_network.nodes[seg.node_a].pos
		var b: Vector2 = road_network.nodes[seg.node_b].pos
		var seg_pt: Vector2 = near_seg["point"]
		if seg_pt.distance_to(a) <= 1.25:
			return { "pos": a, "has_angle": true, "angle": (b - a).angle(), "snap_kind": SnapKind.NODE }
		if seg_pt.distance_to(b) <= 1.25:
			return { "pos": b, "has_angle": true, "angle": (b - a).angle(), "snap_kind": SnapKind.NODE }
		return { "pos": seg_pt, "has_angle": true, "angle": (b - a).angle(), "snap_kind": SnapKind.SEGMENT }

	return { "pos": raw_pt.snapped(Vector2(0.5, 0.5)), "has_angle": false, "angle": 0.0, "snap_kind": SnapKind.NONE }


func _snap_end_point(
	origin_pt: Vector2,
	raw_pt: Vector2,
	screen_pos: Vector2,
	is_touch: bool,
	base_angle: float,
	use_base_angle: bool,
	ignore_last_leg: bool
) -> Dictionary:
	var guides: Array[Dictionary] = []
	var node_r := clampf(
		_screen_px_to_world_radius(screen_pos, TOUCH_NODE_SNAP_PX if is_touch else MOUSE_NODE_SNAP_PX),
		node_snap_radius,
		11.0
	)
	var seg_r := clampf(
		_screen_px_to_world_radius(screen_pos, TOUCH_SEG_SNAP_PX if is_touch else MOUSE_SEG_SNAP_PX),
		segment_snap_radius,
		8.5
	)

	# 1. Existing road nodes
	var near_node := road_network.find_nearest_node(raw_pt, node_r)
	if near_node != null and near_node.pos.distance_to(origin_pt) > 0.5:
		return { "pos": near_node.pos, "snap_kind": SnapKind.NODE, "guides": guides }

	# 2. Earlier draft anchors/endpoints (clean loop closure)
	var check_leg_count := _draft_legs.size() - (1 if ignore_last_leg else 0)
	if check_leg_count > 0:
		var best_wp := Vector2.ZERO
		var best_wp_d := node_r
		for i: int in range(check_leg_count):
			var wp: Vector2 = _draft_legs[i].start_pos
			if wp.distance_to(origin_pt) > 0.5:
				var d := wp.distance_to(raw_pt)
				if d < best_wp_d:
					best_wp_d = d
					best_wp = wp
		if best_wp_d < node_r:
			return { "pos": best_wp, "snap_kind": SnapKind.NODE, "guides": guides }

	# 3. Existing road segments (T-junctions)
	var near_seg := road_network.find_nearest_segment_point(raw_pt, seg_r)
	if not near_seg.is_empty():
		var seg: RoadNetwork.RoadSegment = near_seg["segment"]
		var a: Vector2 = road_network.nodes[seg.node_a].pos
		var b: Vector2 = road_network.nodes[seg.node_b].pos
		var seg_pt: Vector2 = near_seg["point"]
		if seg_pt.distance_to(a) <= 1.25 and a.distance_to(origin_pt) > 0.5:
			return { "pos": a, "snap_kind": SnapKind.NODE, "guides": guides }
		if seg_pt.distance_to(b) <= 1.25 and b.distance_to(origin_pt) > 0.5:
			return { "pos": b, "snap_kind": SnapKind.NODE, "guides": guides }
		if seg_pt.distance_to(origin_pt) > 0.5:
			return { "pos": seg_pt, "snap_kind": SnapKind.SEGMENT, "guides": guides }

	# 4. Earlier draft segments
	var prior_pts := _flatten_draft_points(ignore_last_leg)
	if prior_pts.size() >= 3:
		var best_seg_pt := Vector2.ZERO
		var best_seg_d := seg_r
		for i: int in range(prior_pts.size() - 2):
			var closest := Geometry2D.get_closest_point_to_segment(raw_pt, prior_pts[i], prior_pts[i + 1])
			var d := raw_pt.distance_to(closest)
			if d < best_seg_d and closest.distance_to(origin_pt) > 0.5:
				best_seg_d = d
				best_seg_pt = closest
		if best_seg_d < seg_r:
			return { "pos": best_seg_pt, "snap_kind": SnapKind.SEGMENT, "guides": guides }

	# 5. Weighted sticky angle detents (0/90/45 deg) + nearby parallel road heading
	var delta := raw_pt - origin_pt
	var dist := delta.length()
	if dist < 0.25:
		return { "pos": origin_pt, "snap_kind": SnapKind.NONE, "guides": guides }

	var ref_ang := base_angle if use_base_angle else _find_nearby_road_heading(origin_pt, raw_pt)
	var rel_ang := wrapf(delta.angle() - ref_ang, -PI, PI)
	var snapped_ang := delta.angle()
	var is_cardinal_snap := false

	var card_step := PI * 0.5
	var nearest_card := roundf(rel_ang / card_step) * card_step
	if absf(rel_ang - nearest_card) <= deg_to_rad(CARDINAL_DETENT_DEG):
		snapped_ang = ref_ang + nearest_card
		is_cardinal_snap = true
	else:
		var diag_step := PI * 0.25
		var nearest_diag := roundf(rel_ang / diag_step) * diag_step
		if absf(rel_ang - nearest_diag) <= deg_to_rad(DIAGONAL_DETENT_DEG):
			snapped_ang = ref_ang + nearest_diag

	var dir := Vector2.from_angle(snapped_ang)
	var snapped_dist := maxf(1.0, roundf(dist * 2.0) * 0.5)
	var cand_pt := origin_pt + dir * snapped_dist
	var snap_kind: SnapKind = SnapKind.NONE

	# 6. Magnetic T-junction extension snap along snapped direction
	var ext_hit := _find_ray_segment_snap(origin_pt, dir, cand_pt, seg_r * 1.15)
	if not ext_hit.is_empty():
		cand_pt = ext_hit["point"]
		snap_kind = SnapKind.SEGMENT
		if is_cardinal_snap:
			guides.append({ "a": origin_pt, "b": cand_pt + dir * 6.0, "kind": "axis" })
		return { "pos": cand_pt, "snap_kind": snap_kind, "guides": guides }

	# 7. Orthogonal intersection alignment (block-builder guides)
	if is_cardinal_snap:
		var align_hit := _find_orthogonal_node_alignment(origin_pt, dir, cand_pt, seg_r * 0.85)
		if not align_hit.is_empty():
			cand_pt = align_hit["proj_pt"]
			snap_kind = SnapKind.ALIGN
			guides.append({ "a": align_hit["node_pos"], "b": cand_pt, "kind": "align" })
		guides.append({ "a": origin_pt, "b": cand_pt + dir * 8.0, "kind": "axis" })

	return { "pos": cand_pt, "snap_kind": snap_kind, "guides": guides }


func _find_nearby_road_heading(origin_pt: Vector2, raw_pt: Vector2) -> float:
	var best_dist := PARALLEL_SEARCH_RADIUS
	var best_ang := 0.0
	var mid_query := (origin_pt + raw_pt) * 0.5
	for seg: RoadNetwork.RoadSegment in road_network.segments.values():
		var a: Vector2 = road_network.nodes[seg.node_a].pos
		var b: Vector2 = road_network.nodes[seg.node_b].pos
		var closest := Geometry2D.get_closest_point_to_segment(mid_query, a, b)
		var d := mid_query.distance_to(closest)
		if d < best_dist:
			best_dist = d
			best_ang = (b - a).angle()
	return best_ang


func _find_ray_segment_snap(origin_pt: Vector2, dir: Vector2, cand_pt: Vector2, max_snap_err: float) -> Dictionary:
	var ray_end := cand_pt + dir * max_snap_err
	var best_err := max_snap_err
	var best_pt := Vector2.ZERO
	var found := false

	for seg: RoadNetwork.RoadSegment in road_network.segments.values():
		var a: Vector2 = road_network.nodes[seg.node_a].pos
		var b: Vector2 = road_network.nodes[seg.node_b].pos
		var hit: Variant = Geometry2D.segment_intersects_segment(origin_pt, ray_end, a, b)
		if hit == null:
			continue
		var hit_pt: Vector2 = hit
		if hit_pt.distance_to(origin_pt) < road_network.min_segment_length:
			continue
		var err := hit_pt.distance_to(cand_pt)
		if err < best_err:
			best_err = err
			best_pt = hit_pt
			found = true

	if not found:
		return {}
	return { "point": best_pt }


func _find_orthogonal_node_alignment(origin_pt: Vector2, dir: Vector2, cand_pt: Vector2, max_err: float) -> Dictionary:
	var best_err := max_err
	var best_proj := Vector2.ZERO
	var best_node_pos := Vector2.ZERO
	var found := false

	for node: RoadNetwork.RoadNode in road_network.nodes.values():
		if node.pos.distance_to(origin_pt) < 2.0:
			continue
		var along := (node.pos - origin_pt).dot(dir)
		if along < road_network.min_segment_length:
			continue
		var proj_pt := origin_pt + dir * along
		var perp_dist := node.pos.distance_to(proj_pt)
		if perp_dist < 3.0 or perp_dist > ALIGN_SEARCH_RADIUS:
			continue
		var err := proj_pt.distance_to(cand_pt)
		if err < best_err:
			best_err = err
			best_proj = proj_pt
			best_node_pos = node.pos
			found = true

	if not found:
		return {}
	return { "proj_pt": best_proj, "node_pos": best_node_pos }


func _show_snap_marker(world_pt: Vector2, snap_kind: SnapKind, _screen_pos: Vector2) -> void:
	if _snap_marker_inst == null:
		return
	var ui_s := _get_world_ui_scale()
	_snap_marker_inst.visible = true
	_snap_marker_inst.position = Vector3(world_pt.x, _terrain_y(world_pt) + 0.095, world_pt.y)
	var scale_mult := 1.15 if snap_kind == SnapKind.NODE or snap_kind == SnapKind.SEGMENT else 0.85
	_snap_marker_inst.scale = Vector3(ui_s * scale_mult, 1.0, ui_s * scale_mult)
	if _snap_marker_mat != null:
		match snap_kind:
			SnapKind.NODE:
				_snap_marker_mat.albedo_color = Color(0.24, 0.96, 0.56, 0.92)
			SnapKind.SEGMENT:
				_snap_marker_mat.albedo_color = Color(0.25, 0.88, 0.98, 0.92)
			SnapKind.ALIGN:
				_snap_marker_mat.albedo_color = Color(0.75, 0.92, 1.0, 0.88)
			_:
				_snap_marker_mat.albedo_color = Color(0.95, 0.90, 0.35, 0.80)


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var hit: Variant = _ground_plane.intersects_ray(origin, dir)
	if hit == null:
		return { "hit": false, "pos": Vector2.ZERO }
	var h3: Vector3 = hit
	return { "hit": true, "pos": Vector2(h3.x, h3.z) }


# ------------------------------------------------------------------------------
# Confirmation & Status Hints
# ------------------------------------------------------------------------------

func _emit_path_confirmation() -> void:
	if state == State.PLOTTING and not _draft_legs.is_empty():
		confirmation_changed.emit(true, get_confirm_world_pos(), _committed_cost)
	else:
		confirmation_changed.emit(false, Vector3.ZERO, 0)


func _emit_status_hint() -> void:
	if state == State.DISABLED or not is_road_build_mode():
		status_changed.emit("")
		return

	# Prioritize invalid reason feedback if the active preview or draft has an error
	if _live_leg != null and not _live_leg.valid and not _live_leg.invalid_reason.is_empty():
		status_changed.emit("Cannot place road: %s" % _live_leg.invalid_reason)
		return
	for leg: DraftLeg in _draft_legs:
		if not leg.valid and not leg.invalid_reason.is_empty():
			status_changed.emit("Adjust handle — %s" % leg.invalid_reason)
			return

	if _drag_action == DragAction.DRAG_BEND_HANDLE:
		status_changed.emit("Drag to bend curve (release near center to straighten)")
		return
	if _drag_action == DragAction.DRAG_END_HANDLE or _drag_action == DragAction.DRAG_START_HANDLE:
		status_changed.emit("Drag endpoint to snap to roads or align intersections")
		return

	if state == State.IDLE:
		if path_style == PathStyle.CURVE:
			status_changed.emit("Curve Road: Drag from start to end — pull center handle to bend")
		else:
			status_changed.emit("Road: Drag to draw, or tap to chain segments")
	elif _draft_legs.is_empty():
		status_changed.emit("Tap or drag to place road endpoint")
	else:
		status_changed.emit("Drag yellow end or cyan bend handle to adjust, tap to extend, or ✓ Build")


# ------------------------------------------------------------------------------
# Upgrade Mode Hover
# ------------------------------------------------------------------------------

func _update_upgrade_hover(raw_pt: Vector2) -> void:
	var hit_seg := road_network.find_nearest_segment_point(raw_pt, 5.2)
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


# ------------------------------------------------------------------------------
# Ghost Mesh, Handles & Alignment Guide Rendering
# ------------------------------------------------------------------------------

func _rebuild_path_ghost_mesh() -> void:
	if not _has_anchor and _draft_legs.is_empty() and _live_leg == null:
		_clear_preview()
		return

	var tier := _active_road_tier()
	var w := road_network.get_sidewalk_width_for_tier(tier)
	var ui_s := _get_world_ui_scale()

	var committed_ok := Color(0.20, 0.85, 0.42, 0.74)
	var committed_bad := Color(0.92, 0.25, 0.25, 0.72)
	var live_ok := Color(0.32, 0.92, 0.56, 0.50)
	var live_bad := Color(0.92, 0.25, 0.25, 0.56)
	var handle_ring_col := Color(0.98, 0.94, 0.38, 0.95)
	var handle_active_col := Color(1.0, 1.0, 0.85, 0.98)
	var bend_col := Color(0.24, 0.86, 0.98, 0.95)
	var bend_active_col := Color(0.65, 0.96, 1.0, 0.98)
	var guide_align_col := Color(0.45, 0.92, 1.0, 0.72)
	var guide_axis_col := Color(0.98, 0.94, 0.50, 0.42)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_geom := false

	# 1. Alignment & axis guide lines
	for g: Dictionary in _active_guides:
		var ga: Vector2 = g["a"]
		var gb: Vector2 = g["b"]
		if ga.distance_to(gb) >= 0.5:
			var is_align := String(g["kind"]) == "align"
			var g_col := guide_align_col if is_align else guide_axis_col
			var g_w := (0.42 if is_align else 0.28) * clampf(ui_s, 0.8, 1.8)
			_add_ghost_quad(st, ga, gb, g_w, 0.064, g_col)
			if is_align:
				_add_ghost_ring(st, ga, 0.9 * ui_s, 1.45 * ui_s, 0.070, guide_align_col, 16)
			has_geom = true

	# 2. Committed draft legs
	for leg: DraftLeg in _draft_legs:
		var col := committed_ok if leg.valid else committed_bad
		_append_leg_geometry(st, leg, w, col)
		has_geom = true

	# 3. Anchor disc when only start point is placed
	if _has_anchor and _draft_legs.is_empty():
		_add_ghost_disc(st, _anchor_pos, w * 0.5, 0.052, committed_ok, 18)
		_add_ghost_ring(st, _anchor_pos, 0.85 * ui_s, 1.45 * ui_s, 0.072, handle_ring_col, 18)
		has_geom = true

	# 4. Live uncommitted preview leg (active drag or desktop hover)
	if _live_leg != null and _live_leg.start_pos.distance_to(_live_leg.end_pos) >= 0.4:
		var l_col := live_ok if _live_leg.valid else live_bad
		_append_leg_geometry(st, _live_leg, w, l_col)
		if _live_leg.is_curved:
			_add_ghost_disc(st, _live_leg.mid_handle, 0.75 * ui_s, 0.076, bend_col, 16)
		has_geom = true

	# 5. Interactive handles on latest committed draft leg
	if not _draft_legs.is_empty():
		var last_leg: DraftLeg = _draft_legs[_draft_legs.size() - 1]
		var end_active := _drag_action == DragAction.DRAG_END_HANDLE or _hovered_handle == DragAction.DRAG_END_HANDLE
		var bend_active := _drag_action == DragAction.DRAG_BEND_HANDLE or _hovered_handle == DragAction.DRAG_BEND_HANDLE
		var start_active := _drag_action == DragAction.DRAG_START_HANDLE or _hovered_handle == DragAction.DRAG_START_HANDLE

		# Start handle (editable when 1 leg, subtle pin otherwise)
		if _draft_legs.size() == 1:
			var s_col := handle_active_col if start_active else handle_ring_col
			_add_ghost_disc(st, last_leg.start_pos, 0.72 * ui_s, 0.076, s_col, 16)
			_add_ghost_ring(st, last_leg.start_pos, 1.15 * ui_s, 1.55 * ui_s, 0.074, s_col, 18)
		else:
			for i: int in range(_draft_legs.size()):
				_add_ghost_disc(st, _draft_legs[i].start_pos, 0.60 * ui_s, 0.070, handle_ring_col, 14)

		# End handle (primary yellow glowing ring)
		var e_col := handle_active_col if end_active else handle_ring_col
		_add_ghost_disc(st, last_leg.end_pos, 0.82 * ui_s, 0.080, e_col, 18)
		_add_ghost_ring(st, last_leg.end_pos, 1.25 * ui_s, 1.72 * ui_s, 0.078, e_col, 20)

		# On-road Bend Handle (cyan circle + halo at midpoint)
		if last_leg.start_pos.distance_to(last_leg.end_pos) >= road_network.min_segment_length:
			var b_col := bend_active_col if bend_active else bend_col
			var b_scale := 1.15 if (last_leg.is_curved or path_style == PathStyle.CURVE or bend_active) else 0.92
			_add_ghost_disc(st, last_leg.mid_handle, 0.78 * ui_s * b_scale, 0.082, b_col, 18)
			_add_ghost_ring(st, last_leg.mid_handle, 1.15 * ui_s * b_scale, 1.55 * ui_s * b_scale, 0.080, b_col, 20)

	if not has_geom:
		_clear_preview()
		return

	_commit_ghost_surface(st)


func _append_leg_geometry(st: SurfaceTool, leg: DraftLeg, width: float, col: Color) -> void:
	var pts := leg.sampled_points
	if pts.size() < 2:
		return
	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if a.distance_to(b) >= 0.25:
			_append_ghost_segment_spans(st, a, b, width, col)
		_add_ghost_disc(st, a, width * 0.5, 0.052, col, 16)
	_add_ghost_disc(st, pts[pts.size() - 1], width * 0.5, 0.052, col, 16)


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


func _add_ghost_ring(
	st: SurfaceTool,
	center: Vector2,
	inner_r: float,
	outer_r: float,
	y: float,
	col: Color,
	segments_count: int
) -> void:
	for i: int in range(segments_count):
		var a0 := (float(i) / float(segments_count)) * TAU
		var a1 := (float(i + 1) / float(segments_count)) * TAU
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)

		var i0 := Vector3(center.x + c0 * inner_r, y, center.y + s0 * inner_r)
		var o0 := Vector3(center.x + c0 * outer_r, y, center.y + s0 * outer_r)
		var o1 := Vector3(center.x + c1 * outer_r, y, center.y + s1 * outer_r)
		var i1 := Vector3(center.x + c1 * inner_r, y, center.y + s1 * inner_r)

		st.set_color(col)
		st.add_vertex(i0)
		st.set_color(col)
		st.add_vertex(o0)
		st.set_color(col)
		st.add_vertex(o1)

		st.set_color(col)
		st.add_vertex(i0)
		st.set_color(col)
		st.add_vertex(o1)
		st.set_color(col)
		st.add_vertex(i1)


func _clear_preview() -> void:
	if _ghost_mesh_inst:
		_ghost_mesh_inst.mesh = null


func _reset_path_draft() -> void:
	_draft_legs.clear()
	_has_anchor = false
	_anchor_pos = Vector2.ZERO
	_anchor_has_angle = false
	_anchor_angle = 0.0
	_anchor_snap_kind = SnapKind.NONE
	_live_leg = null
	_active_guides.clear()
	_committed_cost = 0
	_draft_all_valid = false
	_current_cost = 0
	_current_valid = false
	_active_touches.clear()
	_primary_touch_id = -1
	_mouse_pressing = false
	_drag_action = DragAction.NONE
	_drag_moved = false
	_hovered_handle = DragAction.NONE
	if _snap_marker_inst != null:
		_snap_marker_inst.visible = false
	_clear_preview()


func _cancel_pending() -> void:
	_selected_seg_id = -1
	_hovered_seg_id = -1
	_reset_path_draft()
	confirmation_changed.emit(false, Vector3.ZERO, 0)

extends Node3D
class_name RoadBuilder

signal confirmation_changed(active: bool, end_world_pos: Vector3, cost: int)

enum ToolMode { NONE = 0, BUILD_TWO_LANE = 1, BUILD_FOUR_LANE = 2, UPGRADE_AVENUE = 3 }
enum State { DISABLED, IDLE, DRAGGING, CONFIRMING }

@export var road_network: RoadNetwork
@export var economy_manager: EconomyManager
@export var camera: Camera3D
@export var angle_snap_deg: float = 15.0
@export var node_snap_radius: float = 2.6
@export var segment_snap_radius: float = 2.2

var tool_mode: ToolMode = ToolMode.NONE
var state: State = State.DISABLED

var _start_pos := Vector2.ZERO
var _end_pos := Vector2.ZERO
var _reference_angle: float = 0.0
var _has_reference_angle := false
var _current_valid := false
var _current_cost: int = 0
var _hovered_seg_id: int = -1
var _selected_seg_id: int = -1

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
	_rebuild_ghost_mesh(_start_pos, _end_pos, true, road_network.avenue_sidewalk_width)
	confirmation_changed.emit(true, get_confirm_world_pos(), _current_cost)
	return true


func confirm_build() -> void:
	if state != State.CONFIRMING or road_network == null:
		return

	if tool_mode == ToolMode.UPGRADE_AVENUE:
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

	if economy_manager and not economy_manager.spend(_current_cost):
		return
	road_network.commit_road(_start_pos, _end_pos, _active_road_tier())
	_clear_preview()
	state = State.IDLE
	confirmation_changed.emit(false, Vector3.ZERO, 0)


func cancel_build() -> void:
	_cancel_pending()
	if state != State.DISABLED:
		state = State.IDLE


func get_confirm_world_pos() -> Vector3:
	if tool_mode == ToolMode.UPGRADE_AVENUE:
		var mid := (_start_pos + _end_pos) * 0.5
		return Vector3(mid.x, 0.12, mid.y)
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
		if event.keycode == KEY_ESCAPE:
			cancel_build()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ENTER and state == State.CONFIRMING:
			confirm_build()
			get_viewport().set_input_as_handled()
			return

	# Touch support for Upgrade mode tap selection
	if event is InputEventScreenTouch and event.pressed and tool_mode == ToolMode.UPGRADE_AVENUE:
		if get_viewport().gui_get_hovered_control() != null:
			return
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

	if event is InputEventMouseButton and event.pressed:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if get_viewport().gui_get_hovered_control() != null:
			return

		if event.button_index == MOUSE_BUTTON_RIGHT:
			if state == State.DRAGGING or state == State.CONFIRMING:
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

			if state == State.IDLE:
				var hit := _raycast_ground(event.position)
				if hit["hit"]:
					var snap := _snap_start_point(hit["pos"])
					_start_pos = snap["pos"]
					_end_pos = _start_pos
					_has_reference_angle = snap["has_angle"]
					_reference_angle = snap["angle"]
					state = State.DRAGGING
					_update_drag_preview(hit["pos"])
					get_viewport().set_input_as_handled()

			elif state == State.DRAGGING:
				if _current_valid:
					state = State.CONFIRMING
					_snap_marker_inst.visible = false
					confirmation_changed.emit(true, get_confirm_world_pos(), _current_cost)
				get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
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

		if state == State.IDLE:
			var hit := _raycast_ground(event.position)
			if hit["hit"]:
				var snap := _snap_start_point(hit["pos"])
				_snap_marker_inst.visible = true
				_snap_marker_inst.position = Vector3(snap["pos"].x, 0.05, snap["pos"].y)
			else:
				_snap_marker_inst.visible = false

		elif state == State.DRAGGING:
			var hit := _raycast_ground(event.position)
			if hit["hit"]:
				_update_drag_preview(hit["pos"])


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
		_rebuild_ghost_mesh(_start_pos, _end_pos, false, road_network.avenue_sidewalk_width)
		return

	var validation := road_network.validate_upgrade(seg.id)
	_current_cost = calculate_upgrade_cost(seg)
	var affordable := economy_manager == null or economy_manager.can_afford(_current_cost)
	_current_valid = validation["valid"] and affordable
	_rebuild_ghost_mesh(_start_pos, _end_pos, _current_valid, road_network.avenue_sidewalk_width)


func _update_drag_preview(raw_cursor: Vector2) -> void:
	_end_pos = _snap_end_point(_start_pos, raw_cursor)
	_snap_marker_inst.visible = true
	_snap_marker_inst.position = Vector3(_end_pos.x, 0.05, _end_pos.y)

	var tier := _active_road_tier()
	var validation := road_network.validate_road(_start_pos, _end_pos, tier)
	_current_cost = _calculate_segment_cost(_start_pos, _end_pos, tier)
	var affordable := economy_manager == null or economy_manager.can_afford(_current_cost)
	_current_valid = validation["valid"] and affordable
	_rebuild_ghost_mesh(_start_pos, _end_pos, _current_valid, road_network.get_sidewalk_width_for_tier(tier))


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


func _snap_end_point(start_pt: Vector2, raw_pt: Vector2) -> Vector2:
	var near_node := road_network.find_nearest_node(raw_pt, node_snap_radius)
	if near_node != null and near_node.pos.distance_to(start_pt) > 0.5:
		return near_node.pos

	var near_seg := road_network.find_nearest_segment_point(raw_pt, segment_snap_radius)
	if not near_seg.is_empty():
		var seg_pt: Vector2 = near_seg["point"]
		if seg_pt.distance_to(start_pt) > 0.5:
			return seg_pt

	var delta := raw_pt - start_pt
	var dist := delta.length()
	if dist < 0.25:
		return start_pt

	var step_rad := deg_to_rad(angle_snap_deg)
	var base_ang := _reference_angle if _has_reference_angle else 0.0
	var rel_ang := wrapf(delta.angle() - base_ang, -PI, PI)
	var snapped_ang := base_ang + roundf(rel_ang / step_rad) * step_rad

	var dir := Vector2.from_angle(snapped_ang)
	var snapped_dist := maxf(1.0, roundf(dist))
	return start_pt + dir * snapped_dist


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var hit: Variant = _ground_plane.intersects_ray(origin, dir)
	if hit == null:
		return { "hit": false, "pos": Vector2.ZERO }
	var h3: Vector3 = hit
	return { "hit": true, "pos": Vector2(h3.x, h3.z) }


func _rebuild_ghost_mesh(a: Vector2, b: Vector2, is_valid: bool, ghost_width: float = -1.0) -> void:
	if a.distance_to(b) < 0.25:
		_ghost_mesh_inst.mesh = null
		return

	var w := ghost_width if ghost_width > 0.0 else road_network.sidewalk_width
	var col := Color(0.25, 0.88, 0.45, 0.58) if is_valid else Color(0.92, 0.25, 0.25, 0.58)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var spans := road_network.compute_spans(a, b)
	for span: Dictionary in spans:
		var p0 := a.lerp(b, float(span["t0"]))
		var p1 := a.lerp(b, float(span["t1"]))
		var y := road_network.bridge_height + 0.05 if span["is_bridge"] else 0.055
		_add_ghost_quad(st, p0, p1, w, y, col)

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


func _clear_preview() -> void:
	if _ghost_mesh_inst:
		_ghost_mesh_inst.mesh = null


func _cancel_pending() -> void:
	_selected_seg_id = -1
	_hovered_seg_id = -1
	_clear_preview()
	confirmation_changed.emit(false, Vector3.ZERO, 0)

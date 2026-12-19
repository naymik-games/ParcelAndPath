extends Node3D
class_name ZoneBuilder

signal confirmation_changed(active: bool, world_pos: Vector3, cost: int)
signal status_changed(message: String)

enum ToolMode { NONE, ZONE_RES, ZONE_COM, ZONE_IND, ZONE_PARK, ZONE_FARM, BULLDOZE }
enum SnapKind { NONE = 0, CORNER = 1, ROAD_EDGE = 2, ALIGN = 3 }
enum DragAction { NONE = 0, PLACE_NEW_POINT = 1, DRAG_CORNER_HANDLE = 2, DRAG_EDGE_SPLIT = 3 }

@export var zone_manager: ZoneManager
@export var road_network: RoadNetwork
@export var building_manager: BuildingManager
@export var service_manager: ServiceBuildingManager
@export var economy_manager: EconomyManager
@export var camera: Camera3D

@export_group("Polygon Snapping")
@export var close_snap_radius: float = 2.6
@export var edge_snap_radius: float = 2.2
@export var angle_snap_deg: float = 15.0

const DRAG_THRESHOLD_PX := 8.0
const TOUCH_CORNER_SNAP_PX := 30.0
const MOUSE_CORNER_SNAP_PX := 20.0
const TOUCH_ROAD_SNAP_PX := 28.0
const MOUSE_ROAD_SNAP_PX := 18.0
const TOUCH_CORNER_GRAB_PX := 40.0
const MOUSE_CORNER_GRAB_PX := 26.0
const TOUCH_EDGE_GRAB_PX := 34.0
const MOUSE_EDGE_GRAB_PX := 22.0
const MIN_EDGE_SPLIT_LEN := 6.0
const CARDINAL_DETENT_DEG := 8.5
const DIAGONAL_DETENT_DEG := 4.5
const PARALLEL_SEARCH_RADIUS := 42.0

var mode: ToolMode = ToolMode.NONE

var _is_bulldozing := false
var _drag_empty_zones_only := false
var _ground_plane := Plane(Vector3.UP, 0.0)

var _poly_points := PackedVector2Array()
var _prepared_zone: Dictionary = {}
var _active_guides: Array[Dictionary] = [] # [{ "a": Vector2, "b": Vector2, "kind": String }]

# Live preview & pointer gesture state
var _active_touches: Dictionary = {} # finger_index: int -> Vector2
var _primary_touch_id: int = -1
var _mouse_pressing: bool = false
var _drag_action: DragAction = DragAction.NONE
var _drag_index: int = -1
var _drag_backup_pos := Vector2.ZERO
var _press_screen_pos := Vector2.ZERO
var _drag_moved: bool = false
var _live_point := Vector2.ZERO
var _has_live_point: bool = false
var _live_snap_kind: SnapKind = SnapKind.NONE

var _hovered_handle_action: DragAction = DragAction.NONE
var _hovered_handle_index: int = -1
var _last_hover_screen_pos := Vector2.ZERO
var _has_mouse_hover: bool = false

var _poly_preview_mesh_inst: MeshInstance3D
var _snap_marker_inst: MeshInstance3D
var _snap_marker_mat: StandardMaterial3D


func _ready() -> void:
	_auto_resolve_references.call_deferred()

	_poly_preview_mesh_inst = MeshInstance3D.new()
	_poly_preview_mesh_inst.name = "ZonePolygonPreview"
	_poly_preview_mesh_inst.visible = false
	add_child(_poly_preview_mesh_inst)

	_snap_marker_inst = MeshInstance3D.new()
	_snap_marker_inst.name = "ZoneSnapMarker"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1
	disc.bottom_radius = 1.1
	disc.height = 0.06
	disc.radial_segments = 18
	_snap_marker_mat = StandardMaterial3D.new()
	_snap_marker_mat.albedo_color = Color(0.55, 0.96, 1.0, 0.9)
	_snap_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_snap_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = _snap_marker_mat
	_snap_marker_inst.mesh = disc
	_snap_marker_inst.visible = false
	add_child(_snap_marker_inst)


func _auto_resolve_references() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	if zone_manager == null:
		zone_manager = root.find_child("ZoneManager", true, false) as ZoneManager
	if road_network == null:
		road_network = root.find_child("RoadNetwork", true, false) as RoadNetwork
	if building_manager == null:
		building_manager = root.find_child("BuildingManager", true, false) as BuildingManager
	if service_manager == null:
		service_manager = root.find_child("ServiceBuildingManager", true, false) as ServiceBuildingManager
	if economy_manager == null:
		economy_manager = root.find_child("EconomyManager", true, false) as EconomyManager


func set_tool_mode(new_mode: ToolMode) -> void:
	mode = new_mode
	_is_bulldozing = false
	_drag_empty_zones_only = false
	_active_touches.clear()
	_primary_touch_id = -1
	_clear_polygon_plot()
	if _is_polygon_zone_mode():
		status_changed.emit("Tap or drag to place zone corners (3+ corners)")
	elif mode == ToolMode.BULLDOZE:
		status_changed.emit("Bulldoze: Tap road, zone, or building")


func _is_polygon_zone_mode() -> bool:
	return (
		mode == ToolMode.ZONE_RES
		or mode == ToolMode.ZONE_COM
		or mode == ToolMode.ZONE_IND
		or mode == ToolMode.ZONE_PARK
		or mode == ToolMode.ZONE_FARM
	)


func _is_free_area_mode() -> bool:
	return mode == ToolMode.ZONE_PARK or mode == ToolMode.ZONE_FARM


func is_confirming_zone() -> bool:
	return _is_polygon_zone_mode() and _prepared_zone.get("valid", false)


func can_undo_point() -> bool:
	return _is_polygon_zone_mode() and (not _poly_points.is_empty() or _drag_action != DragAction.NONE)


func undo_last_point() -> void:
	if not _is_polygon_zone_mode():
		return
	if _drag_action != DragAction.NONE:
		_cancel_active_drag()
		return
	_undo_or_cancel_polygon()


func confirm_zone_placement() -> void:
	if not is_confirming_zone() or zone_manager == null:
		return

	var cost: int = _prepared_zone.get("cost", 0)
	if cost > 0 and economy_manager and not economy_manager.spend(cost):
		return

	var z_type := _get_active_zone_type()
	if _is_free_area_mode():
		var final_poly: PackedVector2Array = _prepared_zone["polygon"]
		var seg_id: int = _prepared_zone.get("road_segment_id", -1)
		var parcel := zone_manager.add_free_area_parcel(z_type, final_poly, seg_id)
		if parcel != null and building_manager != null:
			building_manager.develop_free_area_parcel(parcel)
	else:
		zone_manager.commit_subdivided_lots(_prepared_zone)
		if economy_manager and economy_manager.is_instant_build_active() and building_manager != null:
			building_manager.develop_instant_build_zones()
			economy_manager.recalculate_service_loads()
			economy_manager.economy_updated.emit()

	_clear_polygon_plot()
	status_changed.emit("Tap or drag to place zone corners (3+ corners)")


func cancel_zone_placement() -> void:
	_clear_polygon_plot()
	if _is_polygon_zone_mode():
		status_changed.emit("Tap or drag to place zone corners (3+ corners)")


func _unhandled_input(event: InputEvent) -> void:
	if mode == ToolMode.NONE or zone_manager == null or camera == null:
		return

	if mode == ToolMode.BULLDOZE:
		_handle_bulldoze_input(event)
		return

	if _is_polygon_zone_mode():
		_handle_polygon_input(event)


# ------------------------------------------------------------------------------
# Smart Unified Bulldoze Input (Multi-Touch Safe)
# ------------------------------------------------------------------------------

func _handle_bulldoze_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
			if _active_touches.size() >= 2:
				_is_bulldozing = false
				_drag_empty_zones_only = false
				_clear_bulldoze_highlight()
				return
			if get_viewport().gui_get_hovered_control() != null:
				return
			_is_bulldozing = true
			_execute_bulldoze_at_screen(event.position, true)
			# Do not consume single-finger press so MapCameraRig tracks _active_touches for pinch-zoom
		else:
			_active_touches.erase(event.index)
			if _active_touches.is_empty():
				_is_bulldozing = false
				_drag_empty_zones_only = false
				_clear_bulldoze_highlight()
		return

	if event is InputEventScreenDrag:
		_active_touches[event.index] = event.position
		if _active_touches.size() >= 2:
			_is_bulldozing = false
			_drag_empty_zones_only = false
			_clear_bulldoze_highlight()
			return
		if _is_bulldozing and _drag_empty_zones_only:
			_execute_bulldoze_at_screen(event.position, false)
			get_viewport().set_input_as_handled()
		return

	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if get_viewport().gui_get_hovered_control() != null:
				return
			_is_bulldozing = true
			_execute_bulldoze_at_screen(event.position, true)
			get_viewport().set_input_as_handled()
		else:
			_is_bulldozing = false
			_drag_empty_zones_only = false
			_update_bulldoze_hover(event.position)

	elif event is InputEventMouseMotion:
		if _is_bulldozing and _drag_empty_zones_only:
			_execute_bulldoze_at_screen(event.position, false)
		elif not _is_bulldozing:
			_update_bulldoze_hover(event.position)


func _find_bulldoze_target(pt: Vector2) -> Dictionary:
	# 1. Priority: Service Buildings
	if service_manager:
		var srv := service_manager.get_service_at(pt)
		if srv != null:
			var refund := economy_manager.get_service_instance_refund(srv) if economy_manager else 0
			var title := srv.get_display_name() if srv.spec != null else "Service Building"
			return {
				"kind": "service",
				"id": srv.id,
				"service": srv,
				"refund": refund,
				"label": "Bulldoze %s (+$%d)" % [title, refund] if refund > 0 else "Bulldoze %s" % title,
			}

	# 2. Priority: Zoned Parcels & Zoned Buildings / Parks / Farms
	if zone_manager:
		var parcel := zone_manager.get_parcel_at(pt)
		if parcel != null:
			var z_name := String(ZoneManager.ZoneType.keys()[parcel.zone_type]).capitalize()
			var is_empty_zone := (parcel.building_id == -1)
			var label := "Clear %s Zone" % z_name if is_empty_zone else "Bulldoze %s Lot" % z_name
			return {
				"kind": "parcel",
				"id": parcel.id,
				"parcel": parcel,
				"is_empty_zone": is_empty_zone,
				"refund": 0,
				"label": label,
			}

	# 3. Priority: Road Segments & Bridges
	if road_network:
		var hit := road_network.find_nearest_segment_point(pt, road_network.avenue_sidewalk_width * 0.5 + 0.6)
		if not hit.is_empty():
			var seg: RoadNetwork.RoadSegment = hit["segment"]
			var max_reach := road_network.get_segment_sidewalk_width(seg) * 0.5 + 0.6
			if float(hit["distance"]) <= max_reach:
				var a: Vector2 = road_network.nodes[seg.node_a].pos
				var b: Vector2 = road_network.nodes[seg.node_b].pos
				var refund := economy_manager.get_road_refund(a, b, seg.tier) if economy_manager else 0
				var road_label := "4-Lane Avenue" if seg.tier == RoadNetwork.RoadTier.FOUR_LANE else "Road"
				return {
					"kind": "road",
					"id": seg.id,
					"segment": seg,
					"a": a,
					"b": b,
					"refund": refund,
					"label": "Bulldoze %s (+$%d)" % [road_label, refund] if refund > 0 else "Bulldoze %s" % road_label,
				}

	return {}


func _execute_bulldoze_at_screen(screen_pos: Vector2, is_initial_click: bool) -> void:
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return

	var target := _find_bulldoze_target(hit["pos"])
	if target.is_empty():
		if is_initial_click:
			_drag_empty_zones_only = false
		return

	var kind: String = target["kind"]

	if is_initial_click:
		# Only allow continuous drag-clearing if the user started by dragging empty zone tiles
		_drag_empty_zones_only = (kind == "parcel" and target.get("is_empty_zone", false))
	else:
		if kind != "parcel" or not target.get("is_empty_zone", false):
			return

	match kind:
		"service":
			if service_manager and service_manager.remove_service(target["id"]):
				if economy_manager:
					economy_manager.refund(int(target["refund"]))
					economy_manager.recalculate_service_loads()
					economy_manager.economy_updated.emit()
		"parcel":
			if zone_manager:
				zone_manager.remove_parcel(target["id"])
		"road":
			if road_network and road_network.remove_segment(target["id"]):
				if economy_manager:
					economy_manager.refund(int(target["refund"]))
					economy_manager.recalculate_service_loads()
					economy_manager.economy_updated.emit()

	_update_bulldoze_hover(screen_pos)


func _update_bulldoze_hover(screen_pos: Vector2) -> void:
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		_clear_bulldoze_highlight()
		return

	var target := _find_bulldoze_target(hit["pos"])
	if target.is_empty():
		_clear_bulldoze_highlight()
		status_changed.emit("Bulldoze: Tap road, zone, or building")
		return

	status_changed.emit(String(target["label"]))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fill := Color(0.96, 0.24, 0.24, 0.42)
	var border := Color(1.0, 0.42, 0.42, 0.95)

	match String(target["kind"]):
		"service":
			var srv: ServiceBuildingManager.ServiceInstance = target["service"]
			var mg: MapGenerator = zone_manager.map_generator if zone_manager != null else null
			ZoneManager.add_polygon_to_surface(st, srv.polygon, 0.05, fill, border, 0.30, mg)
		"parcel":
			var p: ZoneManager.Parcel = target["parcel"]
			var mg: MapGenerator = zone_manager.map_generator if zone_manager != null else null
			ZoneManager.add_polygon_to_surface(st, p.polygon, 0.05, fill, border, 0.28, mg)
		"road":
			var seg: RoadNetwork.RoadSegment = target.get("segment", null)
			var w := (road_network.get_segment_sidewalk_width(seg) + 0.5) if road_network else 4.5
			_add_line_ribbon(st, target["a"], target["b"], w, 0.06, fill)

	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		_poly_preview_mesh_inst.visible = false
		return

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)

	_poly_preview_mesh_inst.mesh = mesh
	_poly_preview_mesh_inst.visible = true


func _clear_bulldoze_highlight() -> void:
	if _poly_preview_mesh_inst:
		_poly_preview_mesh_inst.visible = false
		_poly_preview_mesh_inst.mesh = null


# ------------------------------------------------------------------------------
# Unified Adjustable Polygon Input (Touch + Mouse + Multi-Touch Safe)
# ------------------------------------------------------------------------------

func _handle_polygon_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			undo_last_point()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_BACKSPACE and can_undo_point():
			undo_last_point()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ENTER and is_confirming_zone():
			confirm_zone_placement()
			get_viewport().set_input_as_handled()
			return

	# --- Touch Input ---
	if event is InputEventScreenTouch:
		_handle_poly_touch(event)
		return

	if event is InputEventScreenDrag:
		_handle_poly_drag(event)
		return

	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# --- Desktop Mouse Input ---
	if event is InputEventMouseButton:
		_handle_poly_mouse_button(event)
		return

	if event is InputEventMouseMotion:
		_handle_poly_mouse_motion(event)


func _handle_poly_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_active_touches[event.index] = event.position
		if _active_touches.size() >= 2:
			if _drag_action != DragAction.NONE:
				_cancel_active_drag()
			_primary_touch_id = -1
			return

		if get_viewport().gui_get_hovered_control() != null:
			return

		_primary_touch_id = event.index
		_begin_poly_press(event.position, true)
		# Do not consume single-finger press so MapCameraRig tracks _active_touches for pinch-zoom
	else:
		_active_touches.erase(event.index)
		if event.index != _primary_touch_id:
			return
		_primary_touch_id = -1
		if _drag_action != DragAction.NONE:
			_finish_poly_release(event.position, true)
			get_viewport().set_input_as_handled()


func _handle_poly_drag(event: InputEventScreenDrag) -> void:
	_active_touches[event.index] = event.position
	if _active_touches.size() >= 2:
		if _drag_action != DragAction.NONE:
			_cancel_active_drag()
		_primary_touch_id = -1
		return

	if event.index != _primary_touch_id or _drag_action == DragAction.NONE:
		return

	if not _drag_moved and event.position.distance_to(_press_screen_pos) >= DRAG_THRESHOLD_PX:
		_drag_moved = true

	_update_poly_drag(event.position, true)
	get_viewport().set_input_as_handled()


func _handle_poly_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if get_viewport().gui_get_hovered_control() != null:
			return
		undo_last_point()
		get_viewport().set_input_as_handled()
		return

	if event.button_index != MOUSE_BUTTON_LEFT:
		return

	if event.pressed:
		if get_viewport().gui_get_hovered_control() != null:
			return
		_mouse_pressing = true
		if _begin_poly_press(event.position, false):
			get_viewport().set_input_as_handled()
	else:
		if not _mouse_pressing:
			return
		_mouse_pressing = false
		if _drag_action != DragAction.NONE:
			_finish_poly_release(event.position, false)
			get_viewport().set_input_as_handled()


func _handle_poly_mouse_motion(event: InputEventMouseMotion) -> void:
	_last_hover_screen_pos = event.position

	if _drag_action != DragAction.NONE and _mouse_pressing:
		if not _drag_moved and event.position.distance_to(_press_screen_pos) >= DRAG_THRESHOLD_PX:
			_drag_moved = true
		_update_poly_drag(event.position, false)
		return

	if get_viewport().gui_get_hovered_control() != null:
		_has_mouse_hover = false
		_has_live_point = false
		_hovered_handle_action = DragAction.NONE
		_hovered_handle_index = -1
		_active_guides.clear()
		if _snap_marker_inst:
			_snap_marker_inst.visible = false
		_rebuild_polygon_preview()
		return

	_has_mouse_hover = true
	_update_desktop_hover(event.position)


func _begin_poly_press(screen_pos: Vector2, is_touch: bool) -> bool:
	_press_screen_pos = screen_pos
	_drag_moved = false

	# 1. Check if grabbing an existing Corner Handle or Mid-Edge Split Handle
	var handle_hit := _hit_test_handle(screen_pos, is_touch)
	var h_action: DragAction = handle_hit["action"]
	var h_index: int = handle_hit["index"]

	if h_action == DragAction.DRAG_CORNER_HANDLE and h_index >= 0 and h_index < _poly_points.size():
		_drag_action = DragAction.DRAG_CORNER_HANDLE
		_drag_index = h_index
		_drag_backup_pos = _poly_points[h_index]
		_has_live_point = false
		_active_guides.clear()
		_rebuild_polygon_preview()
		status_changed.emit("Drag corner to snap to roads, lots, or align edges")
		return true

	if h_action == DragAction.DRAG_EDGE_SPLIT and _poly_points.size() >= 3 and h_index >= 0 and h_index < _poly_points.size():
		var a := _poly_points[h_index]
		var b := _poly_points[(h_index + 1) % _poly_points.size()]
		var insert_idx := h_index + 1
		var mid := (a + b) * 0.5
		_poly_points.insert(insert_idx, mid)
		_drag_action = DragAction.DRAG_EDGE_SPLIT
		_drag_index = insert_idx
		_drag_backup_pos = mid
		_has_live_point = false
		_active_guides.clear()
		_evaluate_and_emit_candidate()
		_rebuild_polygon_preview()
		status_changed.emit("Pull edge to add and position new corner")
		return true

	# 2. Otherwise start previewing a new corner (commits on finger/mouse release)
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return false

	var snap := _snap_polygon_point(hit["pos"], screen_pos, is_touch, -1)
	_drag_action = DragAction.PLACE_NEW_POINT
	_drag_index = -1
	_live_point = snap["pos"]
	_live_snap_kind = snap["snap_kind"]
	_active_guides = snap["guides"]
	_has_live_point = true
	_show_snap_marker(_live_point, _live_snap_kind)
	_rebuild_polygon_preview()
	return true


func _update_poly_drag(screen_pos: Vector2, is_touch: bool) -> void:
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return
	var raw_pt: Vector2 = hit["pos"]

	match _drag_action:
		DragAction.PLACE_NEW_POINT:
			var snap := _snap_polygon_point(raw_pt, screen_pos, is_touch, -1)
			_live_point = snap["pos"]
			_live_snap_kind = snap["snap_kind"]
			_active_guides = snap["guides"]
			_has_live_point = true
			_show_snap_marker(_live_point, _live_snap_kind)
			_rebuild_polygon_preview()

		DragAction.DRAG_CORNER_HANDLE, DragAction.DRAG_EDGE_SPLIT:
			if _drag_index < 0 or _drag_index >= _poly_points.size():
				return
			var snap := _snap_polygon_point(raw_pt, screen_pos, is_touch, _drag_index)
			_poly_points[_drag_index] = snap["pos"]
			_active_guides = snap["guides"]
			_show_snap_marker(snap["pos"], snap["snap_kind"])
			_evaluate_and_emit_candidate()
			_rebuild_polygon_preview()


func _finish_poly_release(screen_pos: Vector2, is_touch: bool) -> void:
	var action := _drag_action
	var idx := _drag_index
	_drag_action = DragAction.NONE
	_drag_index = -1
	_active_guides.clear()
	if _snap_marker_inst:
		_snap_marker_inst.visible = false

	match action:
		DragAction.DRAG_CORNER_HANDLE:
			_evaluate_and_emit_candidate()
			_rebuild_polygon_preview()
			return

		DragAction.DRAG_EDGE_SPLIT:
			# If the user barely tapped a mid-edge handle without dragging, keep it only if moved
			if not _drag_moved and idx >= 0 and idx < _poly_points.size():
				_poly_points.remove_at(idx)
			_evaluate_and_emit_candidate()
			_rebuild_polygon_preview()
			return

		DragAction.PLACE_NEW_POINT:
			var hit := _raycast_ground(screen_pos)
			if hit["hit"]:
				var snap := _snap_polygon_point(hit["pos"], screen_pos, is_touch, -1)
				_live_point = snap["pos"]
			var pt := _live_point
			_has_live_point = false

			# Ignore accidental duplicate right on top of the previous corner
			if not _poly_points.is_empty() and pt.distance_to(_poly_points[_poly_points.size() - 1]) < 0.75:
				_rebuild_polygon_preview()
				return

			_poly_points.append(pt)
			_evaluate_and_emit_candidate()
			_rebuild_polygon_preview()


func _cancel_active_drag() -> void:
	var action := _drag_action
	var idx := _drag_index
	_drag_action = DragAction.NONE
	_drag_index = -1
	_drag_moved = false
	_has_live_point = false
	_active_guides.clear()
	if _snap_marker_inst:
		_snap_marker_inst.visible = false

	if action == DragAction.DRAG_CORNER_HANDLE and idx >= 0 and idx < _poly_points.size():
		_poly_points[idx] = _drag_backup_pos
		_evaluate_and_emit_candidate()
	elif action == DragAction.DRAG_EDGE_SPLIT and idx >= 0 and idx < _poly_points.size():
		_poly_points.remove_at(idx)
		_evaluate_and_emit_candidate()

	_rebuild_polygon_preview()


func _update_desktop_hover(screen_pos: Vector2) -> void:
	var handle_hit := _hit_test_handle(screen_pos, false)
	var h_action: DragAction = handle_hit["action"]
	if h_action != DragAction.NONE:
		_hovered_handle_action = h_action
		_hovered_handle_index = handle_hit["index"]
		_has_live_point = false
		_active_guides.clear()
		if _snap_marker_inst:
			_snap_marker_inst.visible = false
		_rebuild_polygon_preview()
		return

	_hovered_handle_action = DragAction.NONE
	_hovered_handle_index = -1

	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		_has_live_point = false
		_active_guides.clear()
		if _snap_marker_inst:
			_snap_marker_inst.visible = false
		_rebuild_polygon_preview()
		return

	var snap := _snap_polygon_point(hit["pos"], screen_pos, false, -1)
	_live_point = snap["pos"]
	_live_snap_kind = snap["snap_kind"]
	_active_guides = snap["guides"]
	_has_live_point = true
	_show_snap_marker(_live_point, _live_snap_kind)
	_rebuild_polygon_preview()


func _undo_or_cancel_polygon() -> void:
	if _poly_points.size() > 1:
		_poly_points.resize(_poly_points.size() - 1)
		_evaluate_and_emit_candidate()
		_rebuild_polygon_preview()
	else:
		_clear_polygon_plot()
		if _is_polygon_zone_mode():
			status_changed.emit("Tap or drag to place zone corners (3+ corners)")


func _clear_polygon_plot() -> void:
	_poly_points.clear()
	_prepared_zone.clear()
	_active_guides.clear()
	_has_live_point = false
	_drag_action = DragAction.NONE
	_drag_index = -1
	_drag_moved = false
	_mouse_pressing = false
	_hovered_handle_action = DragAction.NONE
	_hovered_handle_index = -1
	if _poly_preview_mesh_inst:
		_poly_preview_mesh_inst.visible = false
		_poly_preview_mesh_inst.mesh = null
	if _snap_marker_inst:
		_snap_marker_inst.visible = false
	confirmation_changed.emit(false, Vector3.ZERO, 0)
	status_changed.emit("")


# ------------------------------------------------------------------------------
# Zoom-Aware Screen-Space Snapping, Handle Hit-Testing & Alignment Guides
# ------------------------------------------------------------------------------

func _screen_px_to_world_radius(screen_pos: Vector2, px: float) -> float:
	if camera == null:
		return edge_snap_radius
	var h0 := _raycast_ground(screen_pos)
	var h1 := _raycast_ground(screen_pos + Vector2(px, 0.0))
	if h0["hit"] and h1["hit"]:
		return (h0["pos"] as Vector2).distance_to(h1["pos"] as Vector2)
	return edge_snap_radius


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


func _hit_test_handle(screen_pos: Vector2, is_touch: bool) -> Dictionary:
	if _poly_points.is_empty():
		return { "action": DragAction.NONE, "index": -1 }

	# 1. Priority: Corner handles (0..N-1)
	var corner_grab := TOUCH_CORNER_GRAB_PX if is_touch else MOUSE_CORNER_GRAB_PX
	var best_corner_idx := -1
	var best_corner_d := corner_grab
	for i: int in range(_poly_points.size()):
		var sc := _world_to_screen(_poly_points[i])
		var d := screen_pos.distance_to(sc)
		if d < best_corner_d:
			best_corner_d = d
			best_corner_idx = i
	if best_corner_idx != -1:
		return { "action": DragAction.DRAG_CORNER_HANDLE, "index": best_corner_idx }

	# 2. Mid-edge split handles (when polygon has >= 3 corners)
	if _poly_points.size() >= 3:
		var edge_grab := TOUCH_EDGE_GRAB_PX if is_touch else MOUSE_EDGE_GRAB_PX
		var best_edge_idx := -1
		var best_edge_d := edge_grab
		var n := _poly_points.size()
		for i: int in range(n):
			var a := _poly_points[i]
			var b := _poly_points[(i + 1) % n]
			if a.distance_to(b) < MIN_EDGE_SPLIT_LEN:
				continue
			var mid := (a + b) * 0.5
			var sc := _world_to_screen(mid)
			var d := screen_pos.distance_to(sc)
			if d < best_edge_d:
				best_edge_d = d
				best_edge_idx = i
		if best_edge_idx != -1:
			return { "action": DragAction.DRAG_EDGE_SPLIT, "index": best_edge_idx }

	return { "action": DragAction.NONE, "index": -1 }


func _snap_polygon_point(raw_pt: Vector2, screen_pos: Vector2, is_touch: bool, editing_idx: int) -> Dictionary:
	var guides: Array[Dictionary] = []
	var corner_r := clampf(
		_screen_px_to_world_radius(screen_pos, TOUCH_CORNER_SNAP_PX if is_touch else MOUSE_CORNER_SNAP_PX),
		1.8,
		9.0
	)
	var road_r := clampf(
		_screen_px_to_world_radius(screen_pos, TOUCH_ROAD_SNAP_PX if is_touch else MOUSE_ROAD_SNAP_PX),
		edge_snap_radius,
		8.5
	)

	# 1. Snap to existing parcel corners
	if zone_manager:
		var best_corner := raw_pt
		var best_c_dist := corner_r
		for p: ZoneManager.Parcel in zone_manager.parcels.values():
			for corner: Vector2 in p.polygon:
				var d := raw_pt.distance_to(corner)
				if d < best_c_dist:
					best_c_dist = d
					best_corner = corner
		if best_c_dist < corner_r:
			return { "pos": best_corner, "snap_kind": SnapKind.CORNER, "guides": guides }

	# 2. Snap to road outer sidewalk edges
	if road_network:
		var max_half_sw := road_network.avenue_sidewalk_width * 0.5
		var hit := road_network.find_nearest_segment_point(raw_pt, max_half_sw + road_r)
		if not hit.is_empty():
			var seg: RoadNetwork.RoadSegment = hit["segment"]
			var half_sw := road_network.get_segment_sidewalk_width(seg) * 0.5
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b: Vector2 = road_network.nodes[seg.node_b].pos
			var seg_vec := b - a
			if seg_vec.length() > 0.5:
				var dir := seg_vec.normalized()
				var right := Vector2(-dir.y, dir.x)
				var side := 1.0 if (raw_pt - a).dot(right) >= 0.0 else -1.0
				var edge_pt: Vector2 = hit["point"] + right * side * (half_sw + 0.12)
				if raw_pt.distance_to(edge_pt) <= road_r:
					return { "pos": edge_pt, "snap_kind": SnapKind.ROAD_EDGE, "guides": guides }

	# 3. Sticky 0/90/45 angle detents + polygon self-alignment guides
	var prev_idx := -1
	var prev_prev_idx := -1
	var n := _poly_points.size()
	if editing_idx == -1:
		if n >= 1:
			prev_idx = n - 1
		if n >= 2:
			prev_prev_idx = n - 2
	elif n >= 2:
		prev_idx = (editing_idx - 1 + n) % n
		if n >= 3:
			prev_prev_idx = (editing_idx - 2 + n) % n

	if prev_idx != -1:
		var prev := _poly_points[prev_idx]
		var delta := raw_pt - prev
		var dist := delta.length()
		if dist < 0.25:
			return { "pos": prev, "snap_kind": SnapKind.NONE, "guides": guides }

		var base_ang := 0.0
		if prev_prev_idx != -1 and _poly_points[prev_idx].distance_to(_poly_points[prev_prev_idx]) > 0.5:
			base_ang = (_poly_points[prev_idx] - _poly_points[prev_prev_idx]).angle()
		else:
			base_ang = _find_nearby_road_heading(prev, raw_pt)

		var rel_ang := wrapf(delta.angle() - base_ang, -PI, PI)
		var snapped_ang := delta.angle()
		var is_cardinal := false

		var card_step := PI * 0.5
		var nearest_card := roundf(rel_ang / card_step) * card_step
		if absf(rel_ang - nearest_card) <= deg_to_rad(CARDINAL_DETENT_DEG):
			snapped_ang = base_ang + nearest_card
			is_cardinal = true
		else:
			var diag_step := PI * 0.25
			var nearest_diag := roundf(rel_ang / diag_step) * diag_step
			if absf(rel_ang - nearest_diag) <= deg_to_rad(DIAGONAL_DETENT_DEG):
				snapped_ang = base_ang + nearest_diag

		var dir := Vector2.from_angle(snapped_ang)
		var cand_pt := prev + dir * maxf(1.0, roundf(dist * 2.0) * 0.5)
		var snap_kind: SnapKind = SnapKind.NONE

		if is_cardinal:
			# Orthogonal alignment with other corners of this polygon (closes neat rectangles!)
			var best_err := road_r * 0.8
			var best_proj := Vector2.ZERO
			var best_other := Vector2.ZERO
			var aligned := false
			for i: int in range(n):
				if i == prev_idx or i == editing_idx:
					continue
				var other := _poly_points[i]
				var along := (other - prev).dot(dir)
				if along < 1.5:
					continue
				var proj := prev + dir * along
				var err := proj.distance_to(cand_pt)
				if err < best_err and other.distance_to(proj) >= 2.0:
					best_err = err
					best_proj = proj
					best_other = other
					aligned = true
			if aligned:
				cand_pt = best_proj
				snap_kind = SnapKind.ALIGN
				guides.append({ "a": best_other, "b": cand_pt, "kind": "align" })
			guides.append({ "a": prev, "b": cand_pt + dir * 6.0, "kind": "axis" })

		return { "pos": cand_pt, "snap_kind": snap_kind, "guides": guides }

	return { "pos": raw_pt.snapped(Vector2(0.5, 0.5)), "snap_kind": SnapKind.NONE, "guides": guides }


func _find_nearby_road_heading(origin_pt: Vector2, raw_pt: Vector2) -> float:
	if road_network == null:
		return 0.0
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


func _show_snap_marker(world_pt: Vector2, snap_kind: SnapKind) -> void:
	if _snap_marker_inst == null:
		return
	var ui_s := _get_world_ui_scale()
	_snap_marker_inst.visible = true
	_snap_marker_inst.position = Vector3(world_pt.x, _terrain_y(world_pt) + 0.095, world_pt.y)
	var mult := 1.15 if snap_kind == SnapKind.CORNER or snap_kind == SnapKind.ROAD_EDGE else 0.82
	_snap_marker_inst.scale = Vector3(ui_s * mult, 1.0, ui_s * mult)
	if _snap_marker_mat != null:
		match snap_kind:
			SnapKind.CORNER:
				_snap_marker_mat.albedo_color = Color(0.24, 0.96, 0.56, 0.92)
			SnapKind.ROAD_EDGE:
				_snap_marker_mat.albedo_color = Color(0.25, 0.88, 0.98, 0.92)
			SnapKind.ALIGN:
				_snap_marker_mat.albedo_color = Color(0.75, 0.92, 1.0, 0.88)
			_:
				_snap_marker_mat.albedo_color = Color(0.95, 0.90, 0.35, 0.78)


# ------------------------------------------------------------------------------
# Polygon Validation & Evaluation
# ------------------------------------------------------------------------------

func _is_polygon_self_intersecting(poly: PackedVector2Array) -> bool:
	var n := poly.size()
	if n < 4:
		return false
	for i: int in range(n):
		var a1 := poly[i]
		var a2 := poly[(i + 1) % n]
		for j: int in range(i + 2, n):
			if i == 0 and j == n - 1:
				continue
			var b1 := poly[j]
			var b2 := poly[(j + 1) % n]
			if Geometry2D.segment_intersects_segment(a1, a2, b1, b2) != null:
				return true
	return false


func _compute_polygon_centroid(poly: PackedVector2Array) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for pt: Vector2 in poly:
		sum += pt
	return sum / float(poly.size())


func _evaluate_and_emit_candidate() -> void:
	if _poly_points.is_empty() or zone_manager == null:
		_prepared_zone.clear()
		confirmation_changed.emit(false, Vector3.ZERO, 0)
		status_changed.emit("Tap or drag to place zone corners (3+ corners)" if _is_polygon_zone_mode() else "")
		return

	if _poly_points.size() < 3:
		_prepared_zone.clear()
		var last_pt := _poly_points[_poly_points.size() - 1]
		confirmation_changed.emit(true, Vector3(last_pt.x, _terrain_y(last_pt) + 0.25, last_pt.y), 0)
		status_changed.emit("Place corners (%d/3) — drag yellow handles to adjust" % _poly_points.size())
		return

	var centroid := _compute_polygon_centroid(_poly_points)

	if _is_polygon_self_intersecting(_poly_points):
		_prepared_zone = { "valid": false, "reason": "Edges cannot cross" }
		confirmation_changed.emit(true, Vector3(centroid.x, _terrain_y(centroid) + 0.25, centroid.y), 0)
		status_changed.emit("Adjust handles — Edges cannot cross")
		return

	var z_type := _get_active_zone_type()

	if _is_free_area_mode():
		var is_farm := (mode == ToolMode.ZONE_FARM)
		var min_area := 54.0 if is_farm else 36.0
		var prep := zone_manager.prepare_free_area_polygon(_poly_points, service_manager, min_area, is_farm)
		if not prep.get("valid", false):
			_prepared_zone = prep
			confirmation_changed.emit(true, Vector3(centroid.x, _terrain_y(centroid) + 0.25, centroid.y), 0)
			status_changed.emit(String(prep.get("reason", "Invalid area")))
			return

		var area: float = prep["area"]
		var cost := 0
		if economy_manager:
			cost = economy_manager.calculate_farm_cost(area) if is_farm else economy_manager.calculate_park_cost(area)
		else:
			cost = int(round(area * (1.8 if is_farm else 2.5)))

		var affordable := economy_manager == null or economy_manager.can_afford(cost)
		prep["cost"] = cost
		prep["valid"] = affordable
		_prepared_zone = prep

		var c: Vector2 = prep["center"]
		confirmation_changed.emit(true, Vector3(c.x, _terrain_y(c) + 0.25, c.y), cost)
		if affordable:
			status_changed.emit("%s — drag corners or pull edges to adjust, or ✓ Build" % String(prep.get("reason", "Ready")))
		else:
			if economy_manager and economy_manager.is_construction_locked_by_debt():
				status_changed.emit("Construction locked: debt exceeds -$2,500")
			else:
				status_changed.emit("Insufficient funds ($%s needed)" % cost)
	else:
		var prep := zone_manager.prepare_subdivided_zone(_poly_points, z_type, service_manager)
		_prepared_zone = prep
		if prep.get("valid", false):
			var c: Vector2 = prep["center"]
			confirmation_changed.emit(true, Vector3(c.x, _terrain_y(c) + 0.25, c.y), 0)
			status_changed.emit("%s — drag corners or pull edges to adjust, or ✓ Build" % String(prep.get("reason", "Ready")))
		else:
			confirmation_changed.emit(true, Vector3(centroid.x, _terrain_y(centroid) + 0.25, centroid.y), 0)
			status_changed.emit(String(prep.get("reason", "Adjust corners next to a road")))


# ------------------------------------------------------------------------------
# Preview Mesh, Handles & Alignment Guide Rendering
# ------------------------------------------------------------------------------

func _rebuild_polygon_preview() -> void:
	if _poly_points.is_empty() and not _has_live_point:
		_poly_preview_mesh_inst.visible = false
		return

	var z_type := _get_active_zone_type()
	var base_fill: Color = ZoneManager.ZONE_FILL_COLORS.get(z_type, Color(0.4, 0.8, 0.5, 0.34))
	var base_line: Color = ZoneManager.ZONE_BORDER_COLORS.get(z_type, Color(0.5, 0.95, 0.6, 0.92))
	var ui_s := _get_world_ui_scale()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Alignment & axis guide lines
	var guide_align_col := Color(0.45, 0.92, 1.0, 0.72)
	var guide_axis_col := Color(0.98, 0.94, 0.50, 0.42)
	for g: Dictionary in _active_guides:
		var ga: Vector2 = g["a"]
		var gb: Vector2 = g["b"]
		if ga.distance_to(gb) >= 0.5:
			var is_align := String(g["kind"]) == "align"
			var g_col := guide_align_col if is_align else guide_axis_col
			var g_w := (0.40 if is_align else 0.26) * clampf(ui_s, 0.8, 1.8)
			_add_line_ribbon(st, ga, gb, g_w, 0.062, g_col)
			if is_align:
				_add_ring(st, ga, 0.85 * ui_s, 1.38 * ui_s, 0.068, guide_align_col, 16)

	var preview_poly := _poly_points.duplicate()
	if _has_live_point:
		if preview_poly.is_empty() or _live_point.distance_to(preview_poly[preview_poly.size() - 1]) > 0.25:
			preview_poly.append(_live_point)

	var has_valid_prep: bool = _prepared_zone.get("valid", false)
	var valid_visual := has_valid_prep or _poly_points.size() < 3
	var fill_col := base_fill if valid_visual else Color(0.92, 0.28, 0.28, 0.30)
	var line_col := base_line if valid_visual else Color(1.0, 0.38, 0.38, 0.92)

	# 2. Zone fill or subdivided lots
	if _is_free_area_mode():
		if preview_poly.size() >= 3:
			var render_poly: PackedVector2Array = _prepared_zone["polygon"] if has_valid_prep and not _has_live_point else preview_poly
			_add_triangulated_fill(st, render_poly, 0.032, fill_col)
	else:
		if has_valid_prep:
			var lots: Array = _prepared_zone.get("lots", [])
			for lot: Dictionary in lots:
				var mg_lot: MapGenerator = zone_manager.map_generator if zone_manager != null else null
				ZoneManager.add_polygon_to_surface(st, lot["polygon"], 0.032, base_fill, base_line, 0.22, mg_lot)
		elif preview_poly.size() >= 3:
			var faint_fill := fill_col
			faint_fill.a = 0.16
			_add_triangulated_fill(st, preview_poly, 0.030, faint_fill)

	# 3. Polygon outline edges
	var guide_col := line_col
	if not _is_free_area_mode() and has_valid_prep:
		guide_col.a = 0.62

	for i: int in range(_poly_points.size() - 1):
		_add_line_ribbon(st, _poly_points[i], _poly_points[i + 1], 0.30, 0.042, guide_col)

	if not _poly_points.is_empty() and _has_live_point:
		var last := _poly_points[_poly_points.size() - 1]
		if last.distance_to(_live_point) > 0.2:
			_add_line_ribbon(st, last, _live_point, 0.26, 0.042, guide_col.lightened(0.15))
		if _poly_points.size() >= 2 and _live_point.distance_to(_poly_points[0]) > 0.2:
			var close_col := guide_col
			close_col.a = 0.42
			_add_line_ribbon(st, _live_point, _poly_points[0], 0.18, 0.038, close_col)
	elif _poly_points.size() >= 3:
		_add_line_ribbon(st, _poly_points[_poly_points.size() - 1], _poly_points[0], 0.30, 0.042, guide_col)

	# 4. Interactive Mid-Edge Split Handles (cyan discs on edges >= MIN_EDGE_SPLIT_LEN)
	var edge_col := Color(0.24, 0.86, 0.98, 0.90)
	var edge_active_col := Color(0.68, 0.97, 1.0, 0.98)
	if _poly_points.size() >= 3:
		var n := _poly_points.size()
		for i: int in range(n):
			var a := _poly_points[i]
			var b := _poly_points[(i + 1) % n]
			if a.distance_to(b) < MIN_EDGE_SPLIT_LEN:
				continue
			var mid := (a + b) * 0.5
			var is_active := (_hovered_handle_action == DragAction.DRAG_EDGE_SPLIT and _hovered_handle_index == i)
			var col := edge_active_col if is_active else edge_col
			var r_scale := 1.15 if is_active else 0.88
			_add_disc(st, mid, 0.62 * ui_s * r_scale, 0.072, col, 14)
			_add_ring(st, mid, 0.92 * ui_s * r_scale, 1.24 * ui_s * r_scale, 0.070, col, 16)

	# 5. Interactive Corner Handles (yellow glowing rings on every placed corner)
	var corner_col := Color(0.98, 0.94, 0.38, 0.95)
	var corner_active_col := Color(1.0, 1.0, 0.86, 0.98)
	for i: int in range(_poly_points.size()):
		var pt := _poly_points[i]
		var is_active := (
			((_drag_action == DragAction.DRAG_CORNER_HANDLE or _drag_action == DragAction.DRAG_EDGE_SPLIT) and _drag_index == i)
			or (_hovered_handle_action == DragAction.DRAG_CORNER_HANDLE and _hovered_handle_index == i)
		)
		var col := corner_active_col if is_active else corner_col
		var r_scale := 1.18 if is_active else 1.0
		_add_disc(st, pt, 0.76 * ui_s * r_scale, 0.078, col, 16)
		_add_ring(st, pt, 1.15 * ui_s * r_scale, 1.56 * ui_s * r_scale, 0.076, col, 18)

	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		_poly_preview_mesh_inst.visible = false
		return

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)

	_poly_preview_mesh_inst.mesh = mesh
	_poly_preview_mesh_inst.visible = true


func _terrain_y(_p: Vector2) -> float:
	return 0.0


func _add_triangulated_fill(st: SurfaceTool, poly: PackedVector2Array, y: float, col: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	for i in range(0, tris.size(), 3):
		var a := poly[tris[i]]
		var b := poly[tris[i + 1]]
		var c := poly[tris[i + 2]]
		var cross := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
		if cross < 0.0:
			var tmp := b
			b = c
			c = tmp
		_add_tri_3d(st, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), col)


func _add_line_ribbon(st: SurfaceTool, a: Vector2, b: Vector2, width: float, y: float, col: Color) -> void:
	var diff := b - a
	var elen := diff.length()
	if elen < 0.05:
		return
	var dir := diff / elen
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


func _add_disc(st: SurfaceTool, center: Vector2, radius: float, y: float, col: Color, segments_count: int) -> void:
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


func _add_ring(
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


func _add_tri_3d(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


func _get_active_zone_type() -> ZoneManager.ZoneType:
	match mode:
		ToolMode.ZONE_RES: return ZoneManager.ZoneType.RESIDENTIAL
		ToolMode.ZONE_COM: return ZoneManager.ZoneType.COMMERCIAL
		ToolMode.ZONE_IND: return ZoneManager.ZoneType.INDUSTRIAL
		ToolMode.ZONE_PARK: return ZoneManager.ZoneType.PARK
		ToolMode.ZONE_FARM: return ZoneManager.ZoneType.FARM
		_: return ZoneManager.ZoneType.NONE


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var hit: Variant = _ground_plane.intersects_ray(origin, dir)
	if hit == null:
		return { "hit": false, "pos": Vector2.ZERO }
	var h3: Vector3 = hit
	return { "hit": true, "pos": Vector2(h3.x, h3.z) }

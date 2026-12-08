extends Node3D
class_name ZoneBuilder

signal confirmation_changed(active: bool, world_pos: Vector3, cost: int)
signal status_changed(message: String)

enum ToolMode { NONE, ZONE_RES, ZONE_COM, ZONE_IND, ZONE_PARK, ZONE_FARM, BULLDOZE }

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

var mode: ToolMode = ToolMode.NONE

var _is_bulldozing := false
var _drag_empty_zones_only := false
var _ground_plane := Plane(Vector3.UP, 0.0)

var _poly_points := PackedVector2Array()
var _hover_point := Vector2.ZERO
var _has_hover := false
var _prepared_zone: Dictionary = {}
var _poly_preview_mesh_inst: MeshInstance3D
var _start_pin_mesh_inst: MeshInstance3D


func _ready() -> void:
	_auto_resolve_references.call_deferred()

	_poly_preview_mesh_inst = MeshInstance3D.new()
	_poly_preview_mesh_inst.name = "ZonePolygonPreview"
	_poly_preview_mesh_inst.visible = false
	add_child(_poly_preview_mesh_inst)

	_start_pin_mesh_inst = MeshInstance3D.new()
	_start_pin_mesh_inst.name = "ZoneStartPin"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.85
	disc.bottom_radius = 0.85
	disc.height = 0.08
	disc.radial_segments = 18
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.96, 1.0, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = mat
	_start_pin_mesh_inst.mesh = disc
	_start_pin_mesh_inst.visible = false
	add_child(_start_pin_mesh_inst)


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
	_clear_polygon_plot()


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


func cancel_zone_placement() -> void:
	_clear_polygon_plot()


func _unhandled_input(event: InputEvent) -> void:
	if mode == ToolMode.NONE or zone_manager == null or camera == null:
		return

	if mode == ToolMode.BULLDOZE:
		_handle_bulldoze_input(event)
		return

	if _is_polygon_zone_mode():
		_handle_polygon_input(event)


# --- SMART UNIFIED BULLDOZE INPUT ---

func _handle_bulldoze_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if get_viewport().gui_get_hovered_control() != null:
				return
			_is_bulldozing = true
			_execute_bulldoze_at_screen(event.position, true)
			get_viewport().set_input_as_handled()
		else:
			_is_bulldozing = false
			_drag_empty_zones_only = false
			_clear_bulldoze_highlight()
		return

	if event is InputEventScreenDrag:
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
			var refund := economy_manager.get_service_refund(srv.spec_id) if economy_manager else 0
			var title := srv.spec.display_name if srv.spec != null else "Service Building"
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
		status_changed.emit("Bulldoze: Click road, zone, or building")
		return

	status_changed.emit(String(target["label"]))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fill := Color(0.96, 0.24, 0.24, 0.42)
	var border := Color(1.0, 0.42, 0.42, 0.95)

	match String(target["kind"]):
		"service":
			var srv: ServiceBuildingManager.ServiceInstance = target["service"]
			ZoneManager.add_polygon_to_surface(st, srv.polygon, 0.05, fill, border, 0.30)
		"parcel":
			var p: ZoneManager.Parcel = target["parcel"]
			ZoneManager.add_polygon_to_surface(st, p.polygon, 0.05, fill, border, 0.28)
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


# --- UNIFIED POLYGON PLOTTING INPUT ---

func _handle_polygon_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			_undo_or_cancel_polygon()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ENTER and is_confirming_zone():
			confirm_zone_placement()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventScreenTouch:
		if event.pressed:
			if get_viewport().gui_get_hovered_control() != null:
				return
			_on_polygon_tap(event.position)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var hit := _raycast_ground(event.position)
		if hit["hit"]:
			_hover_point = _snap_polygon_point(hit["pos"])
			_has_hover = true
			_rebuild_polygon_preview()
			get_viewport().set_input_as_handled()
		return

	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseButton and event.pressed:
		if get_viewport().gui_get_hovered_control() != null:
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_undo_or_cancel_polygon()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_on_polygon_tap(event.position)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		var hit := _raycast_ground(event.position)
		if hit["hit"]:
			_hover_point = _snap_polygon_point(hit["pos"])
			_has_hover = true
			_rebuild_polygon_preview()
		else:
			_has_hover = false
			_rebuild_polygon_preview()


func _on_polygon_tap(screen_pos: Vector2) -> void:
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return

	var snapped := _snap_polygon_point(hit["pos"])
	_hover_point = snapped
	_has_hover = true

	if _poly_points.size() >= 3 and snapped.distance_to(_poly_points[0]) < 0.25:
		if is_confirming_zone():
			confirm_zone_placement()
		return

	if not _poly_points.is_empty() and snapped.distance_to(_poly_points[_poly_points.size() - 1]) < 0.75:
		return
	if _would_self_intersect(_poly_points, snapped, false):
		return

	_poly_points.append(snapped)
	_evaluate_and_emit_candidate()
	_rebuild_polygon_preview()


func _undo_or_cancel_polygon() -> void:
	if _poly_points.size() > 1:
		_poly_points.resize(_poly_points.size() - 1)
		_evaluate_and_emit_candidate()
		_rebuild_polygon_preview()
	else:
		_clear_polygon_plot()


func _clear_polygon_plot() -> void:
	_poly_points.clear()
	_prepared_zone.clear()
	_has_hover = false
	if _poly_preview_mesh_inst:
		_poly_preview_mesh_inst.visible = false
		_poly_preview_mesh_inst.mesh = null
	if _start_pin_mesh_inst:
		_start_pin_mesh_inst.visible = false
	confirmation_changed.emit(false, Vector3.ZERO, 0)
	status_changed.emit("")


func _snap_polygon_point(raw_pt: Vector2) -> Vector2:
	if _poly_points.size() >= 3 and raw_pt.distance_to(_poly_points[0]) <= close_snap_radius:
		return _poly_points[0]

	if zone_manager:
		var best_corner := raw_pt
		var best_c_dist := 1.6
		for p: ZoneManager.Parcel in zone_manager.parcels.values():
			for corner: Vector2 in p.polygon:
				var d := raw_pt.distance_to(corner)
				if d < best_c_dist:
					best_c_dist = d
					best_corner = corner
		if best_c_dist < 1.6:
			return best_corner

	if road_network:
		var max_half_sw := road_network.avenue_sidewalk_width * 0.5
		var hit := road_network.find_nearest_segment_point(raw_pt, max_half_sw + edge_snap_radius)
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
				if raw_pt.distance_to(edge_pt) <= edge_snap_radius:
					return edge_pt

	if not _poly_points.is_empty():
		var prev := _poly_points[_poly_points.size() - 1]
		var delta := raw_pt - prev
		var dist := delta.length()
		if dist < 0.25:
			return prev
		var base_ang := 0.0
		if _poly_points.size() >= 2:
			base_ang = (prev - _poly_points[_poly_points.size() - 2]).angle()
		var step_rad := deg_to_rad(angle_snap_deg)
		var rel_ang := wrapf(delta.angle() - base_ang, -PI, PI)
		var snapped_ang := base_ang + roundf(rel_ang / step_rad) * step_rad
		return prev + Vector2.from_angle(snapped_ang) * maxf(1.0, roundf(dist))

	return raw_pt.snapped(Vector2.ONE)


func _would_self_intersect(pts: PackedVector2Array, new_pt: Vector2, closing: bool) -> bool:
	var n := pts.size()
	if n < 2:
		return false
	var seg_a := pts[n - 1]
	var seg_b := new_pt
	var start_idx := 1 if closing else 0
	var end_idx := n - 2
	for i in range(start_idx, end_idx):
		if Geometry2D.segment_intersects_segment(seg_a, seg_b, pts[i], pts[i + 1]) != null:
			return true
	return false


func _evaluate_and_emit_candidate() -> void:
	if _poly_points.size() < 3 or zone_manager == null:
		_prepared_zone.clear()
		confirmation_changed.emit(false, Vector3.ZERO, 0)
		status_changed.emit("Click to add corners (%d/3)" % _poly_points.size() if not _poly_points.is_empty() else "")
		return

	if _would_self_intersect(_poly_points, _poly_points[0], true):
		_prepared_zone = { "valid": false, "reason": "Edges cannot cross" }
		confirmation_changed.emit(false, Vector3.ZERO, 0)
		status_changed.emit("Edges cannot cross")
		return

	var z_type := _get_active_zone_type()

	if _is_free_area_mode():
		var is_farm := (mode == ToolMode.ZONE_FARM)
		var min_area := 54.0 if is_farm else 36.0
		var prep := zone_manager.prepare_free_area_polygon(_poly_points, service_manager, min_area, is_farm)
		if not prep.get("valid", false):
			_prepared_zone = prep
			confirmation_changed.emit(false, Vector3.ZERO, 0)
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

		if affordable:
			var c: Vector2 = prep["center"]
			confirmation_changed.emit(true, Vector3(c.x, 0.25, c.y), cost)
			status_changed.emit(String(prep.get("reason", "Ready")))
		else:
			confirmation_changed.emit(false, Vector3.ZERO, 0)
			if economy_manager and economy_manager.is_construction_locked_by_debt():
				status_changed.emit("Construction locked: debt exceeds -$2,500")
			else:
				status_changed.emit("Insufficient funds ($%s needed)" % cost)
	else:
		var prep := zone_manager.prepare_subdivided_zone(_poly_points, z_type, service_manager)
		_prepared_zone = prep
		status_changed.emit(String(prep.get("reason", "")))
		if prep.get("valid", false):
			var c: Vector2 = prep["center"]
			confirmation_changed.emit(true, Vector3(c.x, 0.25, c.y), 0)
		else:
			confirmation_changed.emit(false, Vector3.ZERO, 0)


func _rebuild_polygon_preview() -> void:
	if _poly_points.is_empty() and not _has_hover:
		_poly_preview_mesh_inst.visible = false
		_start_pin_mesh_inst.visible = false
		return

	var z_type := _get_active_zone_type()
	var base_fill: Color = ZoneManager.ZONE_FILL_COLORS.get(z_type, Color(0.4, 0.8, 0.5, 0.34))
	var base_line: Color = ZoneManager.ZONE_BORDER_COLORS.get(z_type, Color(0.5, 0.95, 0.6, 0.92))

	if not _poly_points.is_empty():
		_start_pin_mesh_inst.visible = true
		_start_pin_mesh_inst.position = Vector3(_poly_points[0].x, 0.05, _poly_points[0].y)
		var closing_hover := _poly_points.size() >= 3 and _has_hover and _hover_point.distance_to(_poly_points[0]) < 0.25
		var s := 1.45 if closing_hover else 1.0
		_start_pin_mesh_inst.scale = Vector3(s, 1.0, s)
	else:
		_start_pin_mesh_inst.visible = false

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var preview_poly := _poly_points.duplicate()
	var is_closing_snap := _poly_points.size() >= 3 and _has_hover and _hover_point.distance_to(_poly_points[0]) < 0.25
	if _has_hover and not is_closing_snap:
		if preview_poly.is_empty() or _hover_point.distance_to(preview_poly[preview_poly.size() - 1]) > 0.25:
			preview_poly.append(_hover_point)

	var has_valid_prep: bool = _prepared_zone.get("valid", false)
	var valid_visual := has_valid_prep or _poly_points.size() < 3
	var fill_col := base_fill if valid_visual else Color(0.92, 0.28, 0.28, 0.30)
	var line_col := base_line if valid_visual else Color(1.0, 0.38, 0.38, 0.92)

	if _is_free_area_mode():
		if preview_poly.size() >= 3:
			var render_poly: PackedVector2Array = _prepared_zone["polygon"] if has_valid_prep and not _has_hover else preview_poly
			_add_triangulated_fill(st, render_poly, 0.032, fill_col)
	else:
		if has_valid_prep:
			var lots: Array = _prepared_zone.get("lots", [])
			for lot: Dictionary in lots:
				ZoneManager.add_polygon_to_surface(st, lot["polygon"], 0.032, base_fill, base_line, 0.22)
		elif preview_poly.size() >= 3:
			var faint_fill := fill_col
			faint_fill.a = 0.16
			_add_triangulated_fill(st, preview_poly, 0.030, faint_fill)

	var guide_col := line_col
	if not _is_free_area_mode() and has_valid_prep:
		guide_col.a = 0.55

	for i in range(_poly_points.size() - 1):
		_add_line_ribbon(st, _poly_points[i], _poly_points[i + 1], 0.28, 0.04, guide_col)

	if not _poly_points.is_empty() and _has_hover:
		var last := _poly_points[_poly_points.size() - 1]
		if last.distance_to(_hover_point) > 0.2:
			_add_line_ribbon(st, last, _hover_point, 0.24, 0.04, guide_col.lightened(0.15))
		if _poly_points.size() >= 2 and not is_closing_snap and _hover_point.distance_to(_poly_points[0]) > 0.2:
			var close_col := guide_col
			close_col.a = 0.42
			_add_line_ribbon(st, _hover_point, _poly_points[0], 0.18, 0.038, close_col)
	elif _poly_points.size() >= 3:
		_add_line_ribbon(st, _poly_points[_poly_points.size() - 1], _poly_points[0], 0.28, 0.04, guide_col)

	for i in range(1, _poly_points.size()):
		var pt := _poly_points[i]
		_add_line_ribbon(st, pt - Vector2(0.32, 0.0), pt + Vector2(0.32, 0.0), 0.64, 0.045, line_col)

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


func _add_triangulated_fill(st: SurfaceTool, poly: PackedVector2Array, y: float, col: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	for i in range(0, tris.size(), 3):
		var a := poly[tris[i]]
		var b := poly[tris[i + 1]]
		var c := poly[tris[i + 2]]
		var va := Vector3(a.x, y, a.y)
		var vb := Vector3(b.x, y, b.y)
		var vc := Vector3(c.x, y, c.y)
		var cross := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
		if cross >= 0.0:
			_add_tri_3d(st, va, vb, vc, col)
		else:
			_add_tri_3d(st, va, vc, vb, col)


func _add_line_ribbon(st: SurfaceTool, a: Vector2, b: Vector2, width: float, y: float, col: Color) -> void:
	var diff := b - a
	if diff.length() < 0.05:
		return
	var dir := diff.normalized()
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

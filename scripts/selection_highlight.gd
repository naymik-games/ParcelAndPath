class_name SelectionHighlight
extends Node3D

enum HighlightMode { NONE, INSPECT, ALERT_LOCATE }

const INSPECT_COLOR := Color("#38BDF8")       # Crisp sky cyan
const ALERT_CRITICAL_COLOR := Color("#EF4444") # Vivid crimson
const ALERT_WARNING_COLOR := Color("#F59E0B")  # Warm amber
const ALERT_INFO_COLOR := Color("#38BDF8")     # Sky cyan
const MAX_MULTI_TARGETS := 48

var map_generator: MapGenerator
var road_network: RoadNetwork
var zone_manager: ZoneManager
var building_manager: BuildingManager
var service_manager: ServiceBuildingManager
var economy_manager: EconomyManager

var mode: HighlightMode = HighlightMode.NONE
var active_kind: String = ""
var active_primary_id: int = -1
var active_target_ids: Array[int] = []
var active_color: Color = INSPECT_COLOR

var _footprint_mesh_inst: MeshInstance3D
var _radius_mesh_inst: MeshInstance3D
var _beacon_mesh_inst: MeshInstance3D
var _ping_mesh_inst: MeshInstance3D

var _footprint_mat: StandardMaterial3D
var _radius_mat: StandardMaterial3D
var _beacon_mat: StandardMaterial3D
var _ping_mat: StandardMaterial3D
var _primary_overlay_mat: StandardMaterial3D
var _secondary_overlay_mat: StandardMaterial3D

var _highlighted_primary_meshes: Array[MeshInstance3D] = []
var _highlighted_secondary_meshes: Array[MeshInstance3D] = []

var _anim_time: float = 0.0
var _beacon_base_pos: Vector3 = Vector3.ZERO
var _ping_center: Vector2 = Vector2.ZERO
var _ping_base_radius: float = 6.0
var _has_beacon: bool = false


func _ready() -> void:
	_setup_visual_nodes()


func _unhandled_input(event: InputEvent) -> void:
	if mode == HighlightMode.ALERT_LOCATE and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		clear_highlight()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if mode == HighlightMode.NONE:
		return

	_anim_time += delta

	# Gentle breathing pulse on building/service mesh tint overlays
	var wave := 0.5 + 0.5 * sin(_anim_time * (4.4 if mode == HighlightMode.ALERT_LOCATE else 2.8))
	if _primary_overlay_mat != null:
		var min_a := 0.14 if mode == HighlightMode.ALERT_LOCATE else 0.09
		var max_a := 0.34 if mode == HighlightMode.ALERT_LOCATE else 0.20
		_primary_overlay_mat.albedo_color = Color(active_color.r, active_color.g, active_color.b, lerpf(min_a, max_a, wave))
	if _secondary_overlay_mat != null:
		_secondary_overlay_mat.albedo_color = Color(active_color.r, active_color.g, active_color.b, lerpf(0.08, 0.20, wave))

	# Bobbing + rotating 3D beacon pin & expanding radar ping ring for Alert Locate
	if _has_beacon and _beacon_mesh_inst != null and _beacon_mesh_inst.visible:
		var bob := sin(_anim_time * 3.8) * 0.45
		_beacon_mesh_inst.position = _beacon_base_pos + Vector3(0.0, bob, 0.0)
		_beacon_mesh_inst.rotation.y = fmod(_anim_time * 1.65, TAU)

	if _has_beacon and _ping_mesh_inst != null and _ping_mesh_inst.visible and _ping_mat != null:
		var cycle := fmod(_anim_time * 0.72, 1.0)
		var eased := 1.0 - pow(1.0 - cycle, 2.0)
		var s := lerpf(0.65, 2.15, eased)
		_ping_mesh_inst.position = Vector3(_ping_center.x, _terrain_y(_ping_center) + 0.18, _ping_center.y)
		_ping_mesh_inst.scale = Vector3(s, 1.0, s)
		var fade := (1.0 - cycle) * 0.85
		_ping_mat.albedo_color = Color(active_color.r, active_color.g, active_color.b, fade)


func _setup_visual_nodes() -> void:
	if _footprint_mesh_inst != null:
		return
	_footprint_mat = StandardMaterial3D.new()
	_footprint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_footprint_mat.vertex_color_use_as_albedo = true
	_footprint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_footprint_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_footprint_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_footprint_mat.render_priority = 10

	_radius_mat = StandardMaterial3D.new()
	_radius_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_radius_mat.vertex_color_use_as_albedo = true
	_radius_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_radius_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_radius_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_radius_mat.render_priority = 8

	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.vertex_color_use_as_albedo = true
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beacon_mat.render_priority = 12

	_ping_mat = StandardMaterial3D.new()
	_ping_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ping_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ping_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ping_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ping_mat.render_priority = 11

	_primary_overlay_mat = StandardMaterial3D.new()
	_primary_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_primary_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_primary_overlay_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_primary_overlay_mat.render_priority = 9

	_secondary_overlay_mat = StandardMaterial3D.new()
	_secondary_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_secondary_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_secondary_overlay_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_secondary_overlay_mat.render_priority = 8

	_footprint_mesh_inst = MeshInstance3D.new()
	_footprint_mesh_inst.name = "HighlightFootprint"
	_footprint_mesh_inst.visible = false
	_footprint_mesh_inst.material_override = _footprint_mat
	add_child(_footprint_mesh_inst)

	_radius_mesh_inst = MeshInstance3D.new()
	_radius_mesh_inst.name = "HighlightServiceRadius"
	_radius_mesh_inst.visible = false
	_radius_mesh_inst.material_override = _radius_mat
	add_child(_radius_mesh_inst)

	_beacon_mesh_inst = MeshInstance3D.new()
	_beacon_mesh_inst.name = "HighlightBeacon"
	_beacon_mesh_inst.visible = false
	_beacon_mesh_inst.material_override = _beacon_mat
	add_child(_beacon_mesh_inst)

	_ping_mesh_inst = MeshInstance3D.new()
	_ping_mesh_inst.name = "HighlightPingRing"
	_ping_mesh_inst.visible = false
	_ping_mesh_inst.material_override = _ping_mat
	add_child(_ping_mesh_inst)


func clear_highlight() -> void:
	mode = HighlightMode.NONE
	active_kind = ""
	active_primary_id = -1
	active_target_ids.clear()
	_has_beacon = false
	_clear_mesh_overlays()
	if _footprint_mesh_inst:
		_footprint_mesh_inst.visible = false
		_footprint_mesh_inst.mesh = null
	if _radius_mesh_inst:
		_radius_mesh_inst.visible = false
		_radius_mesh_inst.mesh = null
	if _beacon_mesh_inst:
		_beacon_mesh_inst.visible = false
		_beacon_mesh_inst.mesh = null
	if _ping_mesh_inst:
		_ping_mesh_inst.visible = false
		_ping_mesh_inst.mesh = null


func highlight_inspect(kind: String, target_id: int) -> void:
	if kind.is_empty() or target_id == -1:
		clear_highlight()
		return

	_clear_mesh_overlays()
	mode = HighlightMode.INSPECT
	active_kind = kind
	active_primary_id = target_id
	active_target_ids = [target_id]
	active_color = INSPECT_COLOR
	_anim_time = 0.0
	_has_beacon = false

	_rebuild_visuals(false)


func highlight_alert_target(target: Dictionary) -> void:
	var kind := String(target.get("target_kind", ""))
	var primary_id := int(target.get("primary_id", -1))
	var raw_ids: Array = target.get("target_ids", [])
	var ids: Array[int] = []
	for item: Variant in raw_ids:
		var id_val := int(item)
		if id_val != -1 and not ids.has(id_val):
			ids.append(id_val)
	if primary_id != -1 and not ids.has(primary_id):
		ids.push_front(primary_id)
	elif primary_id == -1 and not ids.is_empty():
		primary_id = ids[0]

	if kind.is_empty() or primary_id == -1:
		clear_highlight()
		return

	_clear_mesh_overlays()
	mode = HighlightMode.ALERT_LOCATE
	active_kind = kind
	active_primary_id = primary_id
	active_target_ids = ids
	_anim_time = 0.0

	var sev := int(target.get("severity", 0))
	match sev:
		0: active_color = ALERT_CRITICAL_COLOR
		1: active_color = ALERT_WARNING_COLOR
		_: active_color = ALERT_INFO_COLOR

	_rebuild_visuals(true)


func refresh_current() -> void:
	if mode == HighlightMode.NONE or active_kind.is_empty() or active_primary_id == -1:
		return
	_clear_mesh_overlays()
	_rebuild_visuals(mode == HighlightMode.ALERT_LOCATE)


func _clear_mesh_overlays() -> void:
	for m: MeshInstance3D in _highlighted_primary_meshes:
		if is_instance_valid(m) and m.material_overlay == _primary_overlay_mat:
			m.material_overlay = null
	for m: MeshInstance3D in _highlighted_secondary_meshes:
		if is_instance_valid(m) and m.material_overlay == _secondary_overlay_mat:
			m.material_overlay = null
	_highlighted_primary_meshes.clear()
	_highlighted_secondary_meshes.clear()


func _rebuild_visuals(show_beacon: bool) -> void:
	if _footprint_mesh_inst == null:
		_setup_visual_nodes()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	if _radius_mesh_inst:
		_radius_mesh_inst.visible = false
		_radius_mesh_inst.mesh = null

	var primary_found := false
	var primary_center := Vector2.ZERO
	var primary_top_y := 1.8
	var primary_radius := 5.5

	var drawn_count := 0
	for tid: int in active_target_ids:
		if drawn_count >= MAX_MULTI_TARGETS:
			break
		var is_primary := (tid == active_primary_id)
		var info := _append_target_geometry(st, active_kind, tid, is_primary)
		if bool(info.get("valid", false)):
			drawn_count += 1
			if is_primary:
				primary_found = true
				primary_center = info["center"]
				primary_top_y = float(info["top_y"])
				primary_radius = float(info["radius"])

	if not primary_found:
		clear_highlight()
		return

	st.generate_normals()
	var fp_mesh := st.commit()
	if _footprint_mesh_inst:
		_footprint_mesh_inst.mesh = fp_mesh
		_footprint_mesh_inst.visible = fp_mesh.get_surface_count() > 0

	# Show effective coverage ring when inspecting a radial Service Building
	if mode == HighlightMode.INSPECT and active_kind == "service" and service_manager != null:
		var srv: ServiceBuildingManager.ServiceInstance = service_manager.services.get(active_primary_id)
		if srv != null and srv.spec != null and srv.spec.service_domain != BuildingSpec.ServiceDomain.POWER and srv.coverage_radius > 0.5:
			var eff_rad := economy_manager.get_effective_service_radius(srv) if economy_manager != null else srv.coverage_radius
			if eff_rad > 1.0:
				_build_service_radius_ring(srv.center, eff_rad, active_color)

	# Build animated 3D beacon + expanding radar ping ring for Alert Locate
	_has_beacon = show_beacon
	if show_beacon:
		_beacon_base_pos = Vector3(primary_center.x, primary_top_y + 2.4, primary_center.y)
		_ping_center = primary_center
		_ping_base_radius = clampf(primary_radius, 4.5, 16.0)
		if _beacon_mesh_inst:
			_beacon_mesh_inst.mesh = _create_beacon_mesh(active_color)
			_beacon_mesh_inst.position = _beacon_base_pos
			_beacon_mesh_inst.visible = true
		if _ping_mesh_inst:
			_ping_mesh_inst.mesh = _create_ping_ring_mesh(_ping_base_radius)
			_ping_mesh_inst.position = Vector3(_ping_center.x, 0.135, _ping_center.y)
			_ping_mesh_inst.scale = Vector3.ONE
			_ping_mesh_inst.visible = true
	else:
		if _beacon_mesh_inst:
			_beacon_mesh_inst.visible = false
		if _ping_mesh_inst:
			_ping_mesh_inst.visible = false


func _append_target_geometry(st: SurfaceTool, kind: String, target_id: int, is_primary: bool) -> Dictionary:
	var fill_a := (0.24 if mode == HighlightMode.ALERT_LOCATE else 0.18) if is_primary else 0.14
	var border_a := 0.96 if is_primary else 0.68
	var rim_a := 0.52 if is_primary else 0.30
	var fill_col := Color(active_color.r, active_color.g, active_color.b, fill_a)
	var border_col := Color(active_color.r, active_color.g, active_color.b, border_a)
	var rim_col := Color(active_color.r, active_color.g, active_color.b, rim_a)

	match kind:
		"service":
			if service_manager == null or not service_manager.services.has(target_id):
				return { "valid": false }
			var srv: ServiceBuildingManager.ServiceInstance = service_manager.services[target_id]
			if srv.polygon.size() >= 3:
				_add_highlighted_polygon(st, srv.polygon, fill_col, border_col, rim_col, 0.42 if is_primary else 0.30, 0.48 if is_primary else 0.30)
			var top_y := _apply_overlay_to_mesh(srv.mesh_inst, is_primary)
			return {
				"valid": true,
				"center": srv.center,
				"top_y": top_y,
				"radius": maxf(srv.bounding_radius, 5.0),
			}

		"building":
			if building_manager == null or not building_manager.buildings.has(target_id):
				return { "valid": false }
			var b: BuildingManager.BuildingInstance = building_manager.buildings[target_id]
			var poly := _resolve_building_polygon(b)
			if poly.size() >= 3:
				_add_highlighted_polygon(st, poly, fill_col, border_col, rim_col, 0.42 if is_primary else 0.30, 0.48 if is_primary else 0.30)
			var top_y := _apply_overlay_to_mesh(b.mesh_inst, is_primary)
			var rad := maxf(b.size.length() * 0.5, 5.0)
			return {
				"valid": true,
				"center": b.center,
				"top_y": top_y,
				"radius": rad,
			}

		"parcel":
			if zone_manager == null or not zone_manager.parcels.has(target_id):
				return { "valid": false }
			var p: ZoneManager.Parcel = zone_manager.parcels[target_id]
			# If this parcel belongs to a developed building (including merged 2x/3x lots), highlight the full building
			if p.building_id != -1 and building_manager != null and building_manager.buildings.has(p.building_id):
				var b: BuildingManager.BuildingInstance = building_manager.buildings[p.building_id]
				var b_poly := _resolve_building_polygon(b)
				if b_poly.size() >= 3:
					_add_highlighted_polygon(st, b_poly, fill_col, border_col, rim_col, 0.42 if is_primary else 0.30, 0.48 if is_primary else 0.30)
				var b_top := _apply_overlay_to_mesh(b.mesh_inst, is_primary)
				return {
					"valid": true,
					"center": b.center,
					"top_y": b_top,
					"radius": maxf(b.size.length() * 0.5, 5.0),
				}
			if p.polygon.size() >= 3:
				_add_highlighted_polygon(st, p.polygon, fill_col, border_col, rim_col, 0.38 if is_primary else 0.28, 0.35 if is_primary else 0.24)
			return {
				"valid": true,
				"center": p.center,
				"top_y": _terrain_y(p.center) + 1.2,
				"radius": maxf(p.bounding_radius, 4.5),
			}

		"road":
			if road_network == null or not road_network.segments.has(target_id):
				return { "valid": false }
			var seg: RoadNetwork.RoadSegment = road_network.segments[target_id]
			if not road_network.nodes.has(seg.node_a) or not road_network.nodes.has(seg.node_b):
				return { "valid": false }
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b_pt: Vector2 = road_network.nodes[seg.node_b].pos
			var sw := road_network.get_segment_sidewalk_width(seg)
			var y := 0.135
			var spans := road_network.compute_spans(a, b_pt)
			for sp: Dictionary in spans:
				if bool(sp.get("is_bridge", false)):
					y = road_network.bridge_height + 0.12
					break
			_add_road_highlight(st, a, b_pt, sw + 0.75, y, fill_col, border_col, 0.38 if is_primary else 0.26)
			return {
				"valid": true,
				"center": (a + b_pt) * 0.5,
				"top_y": _terrain_y((a + b_pt) * 0.5) + y + 1.0,
				"radius": clampf(a.distance_to(b_pt) * 0.35, 4.5, 11.0),
			}

	return { "valid": false }


func _resolve_building_polygon(b: BuildingManager.BuildingInstance) -> PackedVector2Array:
	if b.polygon.size() >= 3:
		return b.polygon
	if zone_manager != null and not b.parcel_ids.is_empty() and zone_manager.parcels.has(b.parcel_ids[0]):
		return (zone_manager.parcels[b.parcel_ids[0]] as ZoneManager.Parcel).polygon
	return PackedVector2Array()


func _apply_overlay_to_mesh(mesh_inst: MeshInstance3D, is_primary: bool) -> float:
	if not is_instance_valid(mesh_inst) or mesh_inst.mesh == null:
		return 2.0

	var mat := _primary_overlay_mat if is_primary else _secondary_overlay_mat
	var list := _highlighted_primary_meshes if is_primary else _highlighted_secondary_meshes
	if not list.has(mesh_inst):
		mesh_inst.material_overlay = mat
		list.append(mesh_inst)

	var aabb := mesh_inst.mesh.get_aabb()
	return mesh_inst.global_position.y + maxf(1.8, aabb.position.y + aabb.size.y)


func _terrain_y(_p: Vector2) -> float:
	return 0.0


# ==============================================================================
# 3D Procedural Highlight Geometry Helpers
# ==============================================================================

func _add_highlighted_polygon(
	st: SurfaceTool,
	poly: PackedVector2Array,
	fill_col: Color,
	border_col: Color,
	rim_col: Color,
	border_width: float,
	rim_height: float
) -> void:
	var cw := poly.duplicate()
	if not Geometry2D.is_polygon_clockwise(cw):
		cw.reverse()
	var n := cw.size()
	if n < 3:
		return

	# 1. Soft translucent ground fill
	var tris := Geometry2D.triangulate_polygon(cw)
	var fill_y := 0.055
	for i in range(0, tris.size(), 3):
		var a := cw[tris[i]]
		var b := cw[tris[i + 1]]
		var c := cw[tris[i + 2]]
		_add_tri(st, Vector3(a.x, fill_y, a.y), Vector3(b.x, fill_y, b.y), Vector3(c.x, fill_y, c.y), fill_col)

	# 2. Outward-expanding glowing perimeter frame + translucent vertical collar rim
	var border_y := 0.075
	for i in range(n):
		var p0 := cw[i]
		var p1 := cw[(i + 1) % n]
		var edge := p1 - p0
		var elen := edge.length()
		if elen < 0.05:
			continue
		var dir := edge / elen
		# Clockwise in XZ -> outward normal is (dir.y, -dir.x)
		var outward := Vector2(dir.y, -dir.x)
		var ext := border_width * 0.5
		var s0 := p0 - dir * ext
		var s1 := p1 + dir * ext

		var in0 := s0 - outward * (border_width * 0.25)
		var in1 := s1 - outward * (border_width * 0.25)
		var out0 := s0 + outward * (border_width * 0.75)
		var out1 := s1 + outward * (border_width * 0.75)

		var y0 := _terrain_y(p0) + border_y
		var y1 := _terrain_y(p1) + border_y
		_add_quad(
			st,
			Vector3(in0.x, y0, in0.y),
			Vector3(out0.x, y0, out0.y),
			Vector3(out1.x, y1, out1.y),
			Vector3(in1.x, y1, in1.y),
			border_col
		)

		# Translucent vertical glow wall wrapping outside the lot perimeter
		var top_col := Color(rim_col.r, rim_col.g, rim_col.b, 0.05)
		var b0 := Vector3(out0.x, y0, out0.y)
		var b1 := Vector3(out1.x, y1, out1.y)
		var t0 := Vector3(out0.x, y0 + rim_height, out0.y)
		var t1 := Vector3(out1.x, y1 + rim_height, out1.y)
		_add_grad_quad(st, b0, t0, t1, b1, rim_col, top_col)


func _add_road_highlight(
	st: SurfaceTool,
	a: Vector2,
	b: Vector2,
	width: float,
	y: float,
	fill_col: Color,
	border_col: Color,
	rail_width: float
) -> void:
	var seg := b - a
	var slen := seg.length()
	if slen < 0.05:
		return
	var dir := seg / slen
	var perp := Vector2(-dir.y, dir.x)
	var hw := width * 0.5
	var p00 := a - perp * hw
	var p01 := a + perp * hw
	var p11 := b + perp * hw
	var p10 := b - perp * hw
	_add_quad(st, Vector3(p00.x, y, p00.y), Vector3(p01.x, y, p01.y), Vector3(p11.x, y, p11.y), Vector3(p10.x, y, p10.y), fill_col)

	var ry := y + 0.015
	for side: float in [-1.0, 1.0]:
		var inner_off := perp * (side * (hw - rail_width * 0.35))
		var outer_off := perp * (side * (hw + rail_width * 0.65))
		_add_quad(
			st,
			Vector3((a + inner_off).x, ry, (a + inner_off).y),
			Vector3((a + outer_off).x, ry, (a + outer_off).y),
			Vector3((b + outer_off).x, ry, (b + outer_off).y),
			Vector3((b + inner_off).x, ry, (b + inner_off).y),
			border_col
		)


func _build_service_radius_ring(center: Vector2, radius: float, col: Color) -> void:
	if _radius_mesh_inst == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs := 64
	var thick := clampf(radius * 0.014, 0.35, 0.85)
	var r_in := maxf(0.5, radius - thick * 0.5)
	var r_out := radius + thick * 0.5
	var y := 0.13
	var ring_col := Color(col.r, col.g, col.b, 0.72)
	var inner_fill := Color(col.r, col.g, col.b, 0.06)
	var yc := y - 0.01

	for i in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))

		var p_in0 := center + d0 * r_in
		var p_out0 := center + d0 * r_out
		var p_out1 := center + d1 * r_out
		var p_in1 := center + d1 * r_in
		var y_in0 := _terrain_y(p_in0) + y
		var y_in1 := _terrain_y(p_in1) + y
		var y_out0 := _terrain_y(p_out0) + y
		var y_out1 := _terrain_y(p_out1) + y

		# Subtle tinted interior disc
		_add_tri(
			st,
			Vector3(center.x, yc, center.y),
			Vector3(p_in0.x, y_in0 - 0.01, p_in0.y),
			Vector3(p_in1.x, y_in1 - 0.01, p_in1.y),
			inner_fill
		)

		# Crisp perimeter ring
		_add_quad(
			st,
			Vector3(p_in0.x, y_in0, p_in0.y),
			Vector3(p_out0.x, y_out0, p_out0.y),
			Vector3(p_out1.x, y_out1, p_out1.y),
			Vector3(p_in1.x, y_in1, p_in1.y),
			ring_col
		)

	st.generate_normals()
	_radius_mesh_inst.mesh = st.commit()
	_radius_mesh_inst.visible = true


func _create_beacon_mesh(col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Sleek floating octahedron / downward-pointing marker diamond with bright white equator band
	var r := 1.05
	var top_y := 1.55
	var mid_y := 0.35
	var bot_y := -1.45
	var top_pt := Vector3(0.0, top_y, 0.0)
	var bot_pt := Vector3(0.0, bot_y, 0.0)
	var sides := 4

	var upper_col := Color(col.r, col.g, col.b, 0.96).lightened(0.10)
	var lower_col := Color(col.r, col.g, col.b, 0.96).darkened(0.12)
	var rim_col := Color(1.0, 1.0, 1.0, 0.96)

	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU + PI * 0.25
		var a1 := (float(i + 1) / float(sides)) * TAU + PI * 0.25
		var m0 := Vector3(cos(a0) * r, mid_y, sin(a0) * r)
		var m1 := Vector3(cos(a1) * r, mid_y, sin(a1) * r)
		var b0 := Vector3(cos(a0) * (r * 1.12), mid_y + 0.14, sin(a0) * (r * 1.12))
		var b1 := Vector3(cos(a1) * (r * 1.12), mid_y + 0.14, sin(a1) * (r * 1.12))
		var d0 := Vector3(cos(a0) * (r * 1.12), mid_y - 0.14, sin(a0) * (r * 1.12))
		var d1 := Vector3(cos(a1) * (r * 1.12), mid_y - 0.14, sin(a1) * (r * 1.12))

		_add_tri(st, top_pt, m0, m1, upper_col)
		_add_tri(st, bot_pt, m1, m0, lower_col)
		_add_quad(st, d0, b0, b1, d1, rim_col)

	st.generate_normals()
	return st.commit()


func _create_ping_ring_mesh(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs := 36
	var r_in := maxf(0.4, radius - 0.45)
	var r_out := radius + 0.45
	var col := Color.WHITE

	for i in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		_add_quad(
			st,
			Vector3(d0.x * r_in, 0.0, d0.y * r_in),
			Vector3(d0.x * r_out, 0.0, d0.y * r_out),
			Vector3(d1.x * r_out, 0.0, d1.y * r_out),
			Vector3(d1.x * r_in, 0.0, d1.y * r_in),
			col
		)

	st.generate_normals()
	return st.commit()


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_add_tri(st, a, b, c, col)
	_add_tri(st, a, c, d, col)


func _add_grad_quad(st: SurfaceTool, bl: Vector3, tl: Vector3, tr: Vector3, br: Vector3, bot_col: Color, top_col: Color) -> void:
	st.set_color(bot_col)
	st.add_vertex(bl)
	st.set_color(top_col)
	st.add_vertex(tl)
	st.set_color(top_col)
	st.add_vertex(tr)

	st.set_color(bot_col)
	st.add_vertex(bl)
	st.set_color(top_col)
	st.add_vertex(tr)
	st.set_color(bot_col)
	st.add_vertex(br)

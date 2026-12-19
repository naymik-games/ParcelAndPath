class_name MapOverlayRenderer
extends Node3D

enum OverlayMode {
	NONE,
	ZONES,
	POWER,
	WATER,
	SERVICES,
	POLLUTION,
	LAND_VALUE,
	TRAFFIC,
}

const ZONE_COLORS := {
	ZoneManager.ZoneType.RESIDENTIAL: Color("#22C55E"), # Vivid Emerald Green
	ZoneManager.ZoneType.COMMERCIAL: Color("#2B7FFF"),  # Bold Cobalt Blue
	ZoneManager.ZoneType.INDUSTRIAL: Color("#FACC15"),  # Bright Safety Yellow
	ZoneManager.ZoneType.PARK: Color("#14B8A6"),        # Vivid Teal
	ZoneManager.ZoneType.FARM: Color("#EA580C"),        # Harvest Orange
}

const POWER_SUPPLIED := Color("#F2A922")
const POWER_OVERLOADED := Color("#D64242")
const WATER_SUPPLIED := Color("#269CE8")
const WATER_OVERLOADED := Color("#E05A2B")
const UTILITY_DISCONNECTED := Color("#7A808A")

const TRAFFIC_ACTIVE := Color("#279653")
const TRAFFIC_FLOWING := Color("#279653")
const TRAFFIC_HEAVY := Color("#E8A838")
const TRAFFIC_CONGESTED := Color("#D64242")
const TRAFFIC_EMPTY := Color("#8C857B")
const TRAFFIC_ISOLATED := Color("#8C857B")

const CIVIC_DOMAINS: Array[BuildingSpec.ServiceDomain] = [
	BuildingSpec.ServiceDomain.HEALTH,
	BuildingSpec.ServiceDomain.POLICE,
	BuildingSpec.ServiceDomain.FIRE,
	BuildingSpec.ServiceDomain.EDUCATION,
	BuildingSpec.ServiceDomain.TRANSIT,
	BuildingSpec.ServiceDomain.SANITATION,
]

var map_generator: MapGenerator
var road_network: RoadNetwork
var zone_manager: ZoneManager
var building_manager: BuildingManager
var service_manager: ServiceBuildingManager
var economy_manager: EconomyManager

var current_mode: OverlayMode = OverlayMode.NONE

var _heatmap_mesh: MeshInstance3D
var _heatmap_mat: StandardMaterial3D
var _polygon_mesh: MeshInstance3D
var _line_mesh: MeshInstance3D
var _road_mesh: MeshInstance3D
var _poly_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _road_mat: StandardMaterial3D

var _refresh_timer := 0.0
var _badges_cache: Array[Dictionary] = []


func _ready() -> void:
	_setup_mesh_instances()


func _process(delta: float) -> void:
	if current_mode == OverlayMode.NONE:
		return
	_refresh_timer += delta
	if _refresh_timer >= 0.45:
		_refresh_timer = 0.0
		refresh()


func _setup_mesh_instances() -> void:
	_poly_mat = StandardMaterial3D.new()
	_poly_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_poly_mat.vertex_color_use_as_albedo = true
	_poly_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_poly_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_poly_mat.render_priority = 4

	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.vertex_color_use_as_albedo = true
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_mat.render_priority = 6

	_road_mat = StandardMaterial3D.new()
	_road_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_road_mat.vertex_color_use_as_albedo = true
	_road_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_road_mat.render_priority = 5

	_heatmap_mat = StandardMaterial3D.new()
	_heatmap_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_heatmap_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_heatmap_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_heatmap_mat.render_priority = 3

	_heatmap_mesh = MeshInstance3D.new()
	_heatmap_mesh.visible = false
	_heatmap_mesh.material_override = _heatmap_mat
	add_child(_heatmap_mesh)

	_polygon_mesh = MeshInstance3D.new()
	_polygon_mesh.visible = false
	_polygon_mesh.material_override = _poly_mat
	add_child(_polygon_mesh)

	_line_mesh = MeshInstance3D.new()
	_line_mesh.visible = false
	_line_mesh.material_override = _line_mat
	add_child(_line_mesh)

	_road_mesh = MeshInstance3D.new()
	_road_mesh.visible = false
	_road_mesh.material_override = _road_mat
	add_child(_road_mesh)


func set_overlay_mode(mode: OverlayMode) -> void:
	current_mode = mode
	_refresh_timer = 0.0
	_set_buildings_hidden(current_mode == OverlayMode.ZONES)
	if current_mode == OverlayMode.NONE:
		_clear_visuals()
		return
	refresh()


func _clear_visuals() -> void:
	_badges_cache.clear()
	_set_buildings_hidden(false)
	if _heatmap_mesh:
		_heatmap_mesh.visible = false
	if _polygon_mesh:
		_polygon_mesh.visible = false
	if _line_mesh:
		_line_mesh.visible = false
	if _road_mesh:
		_road_mesh.visible = false


func _set_buildings_hidden(hidden: bool) -> void:
	if building_manager != null:
		if building_manager is Node3D:
			(building_manager as Node3D).visible = not hidden
		for child: Node in building_manager.get_children():
			if child is Node3D:
				(child as Node3D).visible = not hidden

	if economy_manager != null and economy_manager.traffic_visualizer != null:
		economy_manager.traffic_visualizer.visible = not hidden


func refresh() -> void:
	_set_buildings_hidden(current_mode == OverlayMode.ZONES)
	if current_mode == OverlayMode.NONE:
		_clear_visuals()
		return

	_badges_cache.clear()
	if economy_manager and economy_manager.has_method("recalculate_service_loads"):
		economy_manager.recalculate_service_loads()

	match current_mode:
		OverlayMode.ZONES:
			_heatmap_mesh.visible = false
			_road_mesh.visible = false
			_build_zones_overlay()
		OverlayMode.POWER:
			_heatmap_mesh.visible = false
			_build_power_overlay()
		OverlayMode.WATER:
			_heatmap_mesh.visible = false
			_build_water_overlay()
		OverlayMode.SERVICES:
			_heatmap_mesh.visible = false
			_road_mesh.visible = false
			_build_services_overlay()
		OverlayMode.POLLUTION:
			_polygon_mesh.visible = false
			_line_mesh.visible = false
			_road_mesh.visible = false
			_build_pollution_heatmap()
		OverlayMode.LAND_VALUE:
			_polygon_mesh.visible = false
			_line_mesh.visible = false
			_road_mesh.visible = false
			_build_land_value_heatmap()
		OverlayMode.TRAFFIC:
			_heatmap_mesh.visible = false
			_polygon_mesh.visible = false
			_line_mesh.visible = false
			_build_traffic_overlay()


func get_screen_badges(cam: Camera3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if cam == null or current_mode == OverlayMode.NONE or _badges_cache.is_empty():
		return out

	for entry: Dictionary in _badges_cache:
		var world_pos: Vector3 = entry["world_pos"]
		if cam.is_position_behind(world_pos):
			continue
		var screen_pos := cam.unproject_position(world_pos)
		out.append({
			"screen_pos": screen_pos,
			"title": entry["title"],
			"subtitle": entry["subtitle"],
			"accent": entry["accent"],
			"overloaded": entry.get("overloaded", false),
		})
	return out


# ==============================================================================
# 1. Zones Overlay
# ==============================================================================

func _build_zones_overlay() -> void:
	var fill_verts := PackedVector3Array()
	var fill_cols := PackedColorArray()
	var border_verts := PackedVector3Array()
	var border_cols := PackedColorArray()

	var border_col := Color("#1A1C1E", 0.92)

	for parcel: Variant in _get_all_parcels():
		var poly: PackedVector2Array = parcel.polygon
		if poly.size() < 3:
			continue
		var z_type := int(parcel.zone_type)
		var base_col: Color = ZONE_COLORS.get(z_type, Color.WHITE)
		var fill_col := Color(base_col.r, base_col.g, base_col.b, 0.90)

		_append_triangulated_polygon(poly, 0.12, fill_col, fill_verts, fill_cols)

		var n := poly.size()
		for i in range(n):
			_append_road_ribbon(poly[i], poly[(i + 1) % n], 0.45, 0.14, border_col, border_verts, border_cols)

	_commit_surface(_polygon_mesh, Mesh.PRIMITIVE_TRIANGLES, fill_verts, fill_cols)
	_commit_surface(_line_mesh, Mesh.PRIMITIVE_TRIANGLES, border_verts, border_cols)


# ==============================================================================
# 2A. Power Connectivity & Capacity Overlay (No Radius Rings)
# ==============================================================================

func _build_power_overlay() -> void:
	var fill_verts := PackedVector3Array()
	var fill_cols := PackedColorArray()
	var line_verts := PackedVector3Array()
	var line_cols := PackedColorArray()
	var road_verts := PackedVector3Array()
	var road_cols := PackedColorArray()

	# Power Plant badges (display connected grid load/capacity)
	for srv: Variant in _get_all_services():
		if srv == null or srv.spec == null:
			continue
		if srv.spec.service_domain != BuildingSpec.ServiceDomain.POWER:
			continue

		var pos2 := _extract_vec2(srv)
		var grid_id = economy_manager.get_service_power_grid(srv) if (economy_manager != null and srv is ServiceBuildingManager.ServiceInstance) else -1
		var stats = economy_manager.get_power_grid_stats(grid_id) if economy_manager != null else { "capacity": _get_effective_capacity(srv), "used": 0, "remaining": _get_effective_capacity(srv) }
		var cap := int(stats["capacity"])
		var used := int(stats["used"])
		var overloaded := cap > 0 and used >= cap

		_badges_cache.append({
			"world_pos": Vector3(pos2.x, 3.2, pos2.y),
			"title": srv.spec.display_name,
			"subtitle": "Grid Load: %d / %d" % [used, cap],
			"accent": srv.spec.accent_color,
			"overloaded": overloaded,
		})

	# Roads (energized via connected Power Grid)
	for seg_info: Dictionary in _get_all_road_segments():
		var seg_id := int(seg_info["id"])
		var island_id := _get_segment_island_id(seg_id, seg_info["a"], seg_info["b"])
		var state := 0 # 0 = unpowered, 1 = energized, 2 = grid at capacity
		if economy_manager != null and island_id != -1 and economy_manager.island_power_grid.has(island_id):
			var grid_id := int(economy_manager.island_power_grid[island_id])
			var stats = economy_manager.get_power_grid_stats(grid_id)
			if bool(stats["has_plant"]):
				state = 2 if int(stats["remaining"]) < 8 else 1

		var col := UTILITY_DISCONNECTED
		if state == 1:
			col = POWER_SUPPLIED
		elif state == 2:
			col = POWER_OVERLOADED
		col.a = 0.85
		_append_road_ribbon(seg_info["a"], seg_info["b"], maxf(float(seg_info["width"]), 3.4), 0.13, col, road_verts, road_cols)

	# Parcels (energized via connected Road or contiguous Zone/Park/Farm/Structure)
	for parcel: Variant in _get_all_parcels():
		var poly: PackedVector2Array = parcel.polygon
		if poly.size() < 3:
			continue
		var state := 0 # 0 = unpowered, 1 = energized, 2 = grid full / brownout
		if economy_manager != null and parcel is ZoneManager.Parcel:
			var p := parcel as ZoneManager.Parcel
			var grid_id = economy_manager.get_parcel_power_grid(p)
			var stats = economy_manager.get_power_grid_stats(grid_id)
			if bool(stats["has_plant"]):
				if p.building_id != -1 and building_manager != null and building_manager.buildings.has(p.building_id):
					var b: BuildingManager.BuildingInstance = building_manager.buildings[p.building_id]
					state = 1 if economy_manager.has_building_power(b) else 2
				else:
					var load_needed := economy_manager.get_building_service_load(p.zone_type, 1)
					state = 1 if int(stats["remaining"]) >= load_needed else 2

		var col := UTILITY_DISCONNECTED
		if state == 1:
			col = POWER_SUPPLIED
		elif state == 2:
			col = POWER_OVERLOADED

		var fill_col := Color(col.r, col.g, col.b, 0.42 if state > 0 else 0.26)
		var border_col := Color(col.r, col.g, col.b, 0.88)
		_append_triangulated_polygon(poly, 0.09, fill_col, fill_verts, fill_cols)
		_append_polygon_outline(poly, 0.10, border_col, line_verts, line_cols)

	_commit_surface(_road_mesh, Mesh.PRIMITIVE_TRIANGLES, road_verts, road_cols)
	_commit_surface(_polygon_mesh, Mesh.PRIMITIVE_TRIANGLES, fill_verts, fill_cols)
	_commit_surface(_line_mesh, Mesh.PRIMITIVE_LINES, line_verts, line_cols)


# ==============================================================================
# 2B. Water Utility Overlay (Road-Island + Polygon-Edge Radius + Capacity)
# ==============================================================================

func _build_water_overlay() -> void:
	var utility_data := _collect_utility_providers(BuildingSpec.ServiceDomain.WATER)
	var island_status: Dictionary = utility_data["island_status"]
	var providers: Array[Dictionary] = utility_data["providers"]

	var fill_verts := PackedVector3Array()
	var fill_cols := PackedColorArray()
	var line_verts := PackedVector3Array()
	var line_cols := PackedColorArray()
	var road_verts := PackedVector3Array()
	var road_cols := PackedColorArray()

	# Coverage rings around each Water Tower
	for prov: Dictionary in providers:
		var pos2: Vector2 = prov["pos"]
		var radius: float = prov["radius"]
		var ring_col := WATER_OVERLOADED if prov["overloaded"] else WATER_SUPPLIED
		if radius > 0.5:
			_append_circle_disc(pos2, radius, 0.06, Color(ring_col.r, ring_col.g, ring_col.b, 0.09), 44, fill_verts, fill_cols)
			_append_circle_ring(pos2, radius, 0.11, Color(ring_col.r, ring_col.g, ring_col.b, 0.78), 44, line_verts, line_cols)

	# Roads (connected island water grid status)
	for seg_info: Dictionary in _get_all_road_segments():
		var seg_id := int(seg_info["id"])
		var island_id := _get_segment_island_id(seg_id, seg_info["a"], seg_info["b"])
		var state: int = island_status.get(island_id, 0) # 0 = disconnected, 1 = ok, 2 = full/overloaded
		var col := UTILITY_DISCONNECTED
		if state == 1:
			col = WATER_SUPPLIED
		elif state == 2:
			col = WATER_OVERLOADED
		col.a = 0.85
		_append_road_ribbon(seg_info["a"], seg_info["b"], maxf(float(seg_info["width"]), 3.4), 0.13, col, road_verts, road_cols)

	# Parcels (matches EconomyManager: same road island + polygon-edge distance <= effective radius)
	for parcel: Variant in _get_all_parcels():
		var poly: PackedVector2Array = parcel.polygon
		if poly.size() < 3:
			continue
		var center := _get_parcel_center(parcel, poly)
		var island_id := _get_parcel_island_id(parcel, center)
		var state := 0 # 0 = disconnected / out of range, 1 = supplied, 2 = tower at capacity

		if island_id != -1:
			var load_needed := 8
			if economy_manager:
				load_needed = economy_manager.get_building_service_load(parcel.zone_type, 1)

			var any_in_range := false
			var any_with_capacity := false
			var any_overloaded := false

			for prov: Dictionary in providers:
				if int(prov["island_id"]) != island_id:
					continue
				var dist := EconomyManager._distance_point_to_polygon(prov["pos"], poly)
				if dist <= float(prov["radius"]):
					any_in_range = true
					if prov["overloaded"]:
						any_overloaded = true
					if int(prov["remaining"]) >= load_needed:
						any_with_capacity = true

			if any_in_range:
				if int(parcel.building_id) != -1:
					state = 2 if (any_overloaded and not any_with_capacity) else 1
				else:
					state = 1 if (any_with_capacity or load_needed == 0) else 2

		var col := UTILITY_DISCONNECTED
		if state == 1:
			col = WATER_SUPPLIED
		elif state == 2:
			col = WATER_OVERLOADED

		var fill_col := Color(col.r, col.g, col.b, 0.42 if state > 0 else 0.26)
		var border_col := Color(col.r, col.g, col.b, 0.88)
		_append_triangulated_polygon(poly, 0.09, fill_col, fill_verts, fill_cols)
		_append_polygon_outline(poly, 0.10, border_col, line_verts, line_cols)

	_commit_surface(_road_mesh, Mesh.PRIMITIVE_TRIANGLES, road_verts, road_cols)
	_commit_surface(_polygon_mesh, Mesh.PRIMITIVE_TRIANGLES, fill_verts, fill_cols)
	_commit_surface(_line_mesh, Mesh.PRIMITIVE_LINES, line_verts, line_cols)


func _collect_utility_providers(target_domain: BuildingSpec.ServiceDomain) -> Dictionary:
	var island_cap: Dictionary = {}
	var island_used: Dictionary = {}
	var island_has_distributor: Dictionary = {}
	var providers: Array[Dictionary] = []

	for srv: Variant in _get_all_services():
		if srv == null or srv.spec == null:
			continue
		if srv.spec.service_domain != target_domain:
			continue

		var pos2 := _extract_vec2(srv)
		var island_id := _get_service_island_id(srv, pos2)
		var cap := _get_effective_capacity(srv)
		var radius := _get_effective_radius(srv)
		var used := 0
		if economy_manager:
			used = int(economy_manager.service_used_capacity.get(srv.id, 0))

		if target_domain == BuildingSpec.ServiceDomain.WATER and srv.spec_id == &"water_treatment_plant":
			var pool_stats := economy_manager.get_water_pool_stats(island_id) if economy_manager != null else {}
			var pool_cap := int(pool_stats.get("capacity", cap))
			var pool_used := int(pool_stats.get("used", used))
			var tower_count := int(pool_stats.get("tower_count", 0))
			var plant_overloaded := pool_cap > 0 and pool_used >= pool_cap
			if island_id != -1:
				island_cap[island_id] = int(island_cap.get(island_id, 0)) + cap
				island_used[island_id] = int(island_used.get(island_id, 0)) + used
			var sub_text := "Needs Water Towers" if tower_count <= 0 else "Pool: %d / %d" % [pool_used, pool_cap]
			_badges_cache.append({
				"world_pos": Vector3(pos2.x, 3.6, pos2.y),
				"title": srv.get_display_name(),
				"subtitle": sub_text,
				"accent": srv.spec.accent_color,
				"overloaded": plant_overloaded,
			})
			continue

		var remaining := maxi(0, cap - used)
		var overloaded := used >= cap and cap > 0
		var badge_sub := "Load: %d / %d" % [used, cap]

		if target_domain == BuildingSpec.ServiceDomain.WATER and economy_manager != null and srv is ServiceBuildingManager.ServiceInstance:
			var s_inst := srv as ServiceBuildingManager.ServiceInstance
			remaining = economy_manager.get_water_tower_available_capacity(s_inst, island_id)
			var local_used := economy_manager.get_water_tower_local_used(s_inst)
			var plant_draw := int(economy_manager.water_tower_plant_draw.get(s_inst.id, 0))
			var pool_stats := economy_manager.get_water_pool_stats(island_id)
			overloaded = remaining <= 0 and cap > 0
			if plant_draw > 0:
				badge_sub = "Load: %d (+%d Plant)" % [used, plant_draw]
			elif bool(pool_stats.get("has_plant", false)):
				badge_sub = "Load: %d / %d +Pool" % [local_used, cap]
			else:
				badge_sub = "Load: %d / %d" % [used, cap]
			if island_id != -1:
				island_has_distributor[island_id] = true
				island_cap[island_id] = int(island_cap.get(island_id, 0)) + cap
				island_used[island_id] = int(island_used.get(island_id, 0)) + local_used
		elif island_id != -1:
			island_has_distributor[island_id] = true
			island_cap[island_id] = int(island_cap.get(island_id, 0)) + cap
			island_used[island_id] = int(island_used.get(island_id, 0)) + used

		providers.append({
			"pos": pos2,
			"island_id": island_id,
			"radius": radius,
			"remaining": remaining,
			"overloaded": overloaded,
		})

		_badges_cache.append({
			"world_pos": Vector3(pos2.x, 3.2, pos2.y),
			"title": srv.get_display_name(),
			"subtitle": badge_sub,
			"accent": srv.spec.accent_color,
			"overloaded": overloaded,
		})

	var island_status: Dictionary = {}
	for island_id: int in island_cap.keys():
		if not bool(island_has_distributor.get(island_id, false)):
			island_status[island_id] = 0
			continue
		var cap := int(island_cap[island_id])
		var used := int(island_used[island_id])
		island_status[island_id] = 2 if (cap > 0 and used >= cap) else 1

	return {
		"island_status": island_status,
		"providers": providers,
	}


func _get_effective_capacity(srv: Variant) -> int:
	if economy_manager != null and srv is ServiceBuildingManager.ServiceInstance:
		return economy_manager.get_effective_service_capacity(srv)
	return int(srv.capacity)


func _get_effective_radius(srv: Variant) -> float:
	if economy_manager != null and srv is ServiceBuildingManager.ServiceInstance:
		return economy_manager.get_effective_service_radius(srv)
	return float(srv.coverage_radius)


# ==============================================================================
# 3. Combined Civic, Transit & Sanitation Services Overlay
# ==============================================================================

func _build_services_overlay() -> void:
	var fill_verts := PackedVector3Array()
	var fill_cols := PackedColorArray()
	var line_verts := PackedVector3Array()
	var line_cols := PackedColorArray()

	var service_sources: Array[Dictionary] = []

	for srv: Variant in _get_all_services():
		if srv == null or srv.spec == null:
			continue
		var domain: BuildingSpec.ServiceDomain = srv.spec.service_domain
		if not CIVIC_DOMAINS.has(domain):
			continue

		var pos2 := _extract_vec2(srv)
		var island_id := _get_service_island_id(srv, pos2)
		var radius := _get_effective_radius(srv)
		var accent: Color = srv.spec.accent_color
		var cap := _get_effective_capacity(srv)
		var used := 0
		if economy_manager:
			used = int(economy_manager.service_used_capacity.get(srv.id, 0))

		service_sources.append({
			"pos": pos2,
			"island_id": island_id,
			"domain": domain,
			"radius": radius,
			"accent": accent,
		})

		if radius > 0.5:
			_append_circle_disc(pos2, radius, 0.07, Color(accent.r, accent.g, accent.b, 0.11), 40, fill_verts, fill_cols)
			_append_circle_ring(pos2, radius, 0.11, Color(accent.r, accent.g, accent.b, 0.82), 40, line_verts, line_cols)

		var badge_title: String = srv.get_display_name() if srv is ServiceBuildingManager.ServiceInstance else String(srv.spec.display_name)
		if srv is ServiceBuildingManager.ServiceInstance and (srv as ServiceBuildingManager.ServiceInstance).upgrade_level > 1:
			badge_title = "%s (Lv.%d)" % [badge_title, (srv as ServiceBuildingManager.ServiceInstance).upgrade_level]

		_badges_cache.append({
			"world_pos": Vector3(pos2.x, 3.2, pos2.y),
			"title": badge_title,
			"subtitle": "Load: %d / %d" % [used, cap],
			"accent": accent,
			"overloaded": cap > 0 and used >= cap,
		})

	# Shade parcels by how many distinct civic/transit/sanitation domains cover them on the same road island
	for parcel: Variant in _get_all_parcels():
		var poly: PackedVector2Array = parcel.polygon
		if poly.size() < 3:
			continue
		var center := _get_parcel_center(parcel, poly)
		var parcel_island := _get_parcel_island_id(parcel, center)
		var covered_domains: Dictionary = {}

		if parcel_island != -1:
			for src: Dictionary in service_sources:
				if int(src["island_id"]) != parcel_island:
					continue
				if EconomyManager._distance_point_to_polygon(src["pos"], poly) <= float(src["radius"]):
					covered_domains[src["domain"]] = true

		var domain_count := covered_domains.size()
		var col := UTILITY_DISCONNECTED
		var alpha := 0.22
		if domain_count > 0:
			var t := clampf(float(domain_count) / 5.0, 0.0, 1.0)
			col = Color("#74C7B8").lerp(Color("#1B7A6E"), t)
			alpha = 0.34 + 0.20 * t

		_append_triangulated_polygon(poly, 0.09, Color(col.r, col.g, col.b, alpha), fill_verts, fill_cols)
		_append_polygon_outline(poly, 0.10, Color(col.r, col.g, col.b, 0.85), line_verts, line_cols)

	_commit_surface(_polygon_mesh, Mesh.PRIMITIVE_TRIANGLES, fill_verts, fill_cols)
	_commit_surface(_line_mesh, Mesh.PRIMITIVE_LINES, line_verts, line_cols)


# ==============================================================================
# 4. Traffic & Transit Network Overlay
# ==============================================================================

func _build_traffic_overlay() -> void:
	var tm: TrafficManager = economy_manager.traffic_manager if economy_manager else null
	if tm and tm.segment_capacity.is_empty():
		tm.simulate_traffic()

	for srv: Variant in _get_all_services():
		if srv == null or srv.spec == null:
			continue
		if srv.spec.service_domain != BuildingSpec.ServiceDomain.TRANSIT:
			continue
		var pos2 := _extract_vec2(srv)
		var cap := _get_effective_capacity(srv)
		var used := int(economy_manager.service_used_capacity.get(srv.id, 0)) if economy_manager else 0
		var subtitle := "Load: %d / %d" % [used, cap]
		if srv.spec_id == &"bus_stop" and tm:
			var isl := _get_service_island_id(srv, pos2)
			if not tm.has_active_bus_depot_on_island(isl):
				subtitle = "Needs Bus Depot"
		_badges_cache.append({
			"world_pos": Vector3(pos2.x, 3.2, pos2.y),
			"title": srv.spec.display_name,
			"subtitle": subtitle,
			"accent": srv.spec.accent_color,
			"overloaded": used > cap,
		})

	var road_verts := PackedVector3Array()
	var road_cols := PackedColorArray()

	for seg_info: Dictionary in _get_all_road_segments():
		var seg_id := int(seg_info["id"])
		var vol := tm.get_segment_volume(seg_id) if tm else 0.0
		var congestion := tm.get_segment_congestion(seg_id) if tm else 0.0
		var col := _evaluate_traffic_segment_color(vol, congestion)
		_append_road_ribbon(seg_info["a"], seg_info["b"], maxf(float(seg_info["width"]), 3.6), 0.13, col, road_verts, road_cols)

	_commit_surface(_road_mesh, Mesh.PRIMITIVE_TRIANGLES, road_verts, road_cols)


func _evaluate_traffic_segment_color(volume: float, congestion: float) -> Color:
	if volume <= 0.01:
		return Color(TRAFFIC_EMPTY.r, TRAFFIC_EMPTY.g, TRAFFIC_EMPTY.b, 0.75)
	if congestion > 1.0:
		return Color(TRAFFIC_CONGESTED.r, TRAFFIC_CONGESTED.g, TRAFFIC_CONGESTED.b, 0.92)
	if congestion >= 0.80:
		return Color(TRAFFIC_HEAVY.r, TRAFFIC_HEAVY.g, TRAFFIC_HEAVY.b, 0.90)
	return Color(TRAFFIC_FLOWING.r, TRAFFIC_FLOWING.g, TRAFFIC_FLOWING.b, 0.88)


# ==============================================================================
# 5. Pollution & Land Value Ground Heatmaps (Matches EconomyManager Math)
# ==============================================================================

func _build_pollution_heatmap() -> void:
	# Mirrors EconomyManager._sample_pollution_at()
	var poll_scale := economy_manager.get_pollution_scale_factor() if economy_manager != null else 1.0
	var poll_rad_scale := economy_manager.get_pollution_radius_scale_factor() if economy_manager != null else 1.0

	var service_sources: Array[Dictionary] = []
	for srv: Variant in _get_all_services():
		if srv == null or srv.spec == null:
			continue
		var pol := float(srv.spec.pollution)
		var pol_rad := float(srv.spec.pollution_radius)
		if not is_zero_approx(pol) and pol_rad > 0.0:
			var is_sink := pol < 0.0
			service_sources.append({
				"pos": _extract_vec2(srv),
				"radius": pol_rad if is_sink else (pol_rad * poll_rad_scale),
				"pollution": pol if is_sink else (pol * poll_scale),
			})

	var industrial_sources: Array[Dictionary] = []
	var park_sinks: Array[Dictionary] = []
	var edu_poll_mult := economy_manager.get_education_pollution_multiplier() if economy_manager != null else 1.0
	var heavy_sub_active := economy_manager != null and economy_manager.is_ordinance_active(EconomyManager.ORD_HEAVY_IND_SUBSIDY)
	var clean_air_active := economy_manager != null and economy_manager.is_ordinance_active(EconomyManager.ORD_CLEAN_AIR)

	var all_buildings := _get_all_buildings()
	if not all_buildings.is_empty():
		for b: Variant in all_buildings:
			if bool(b.get("is_abandoned")):
				continue
			var z_type := int(b.zone_type)
			if z_type == ZoneManager.ZoneType.INDUSTRIAL:
				var merged := int(b.merge_count) >= 2
				var tier_lvl := int(b.get("tier_level")) if b.get("tier_level") != null else 1
				var grade_poll_mult := 0.55 if tier_lvl >= 3 else (0.75 if tier_lvl == 2 else 1.0)
				var rad := (45.0 if merged else 32.0) * edu_poll_mult * grade_poll_mult * poll_rad_scale
				if heavy_sub_active:
					rad *= 1.25
				if clean_air_active:
					rad *= EconomyManager.CLEAN_AIR_POLLUTION_MULT
				industrial_sources.append({
					"pos": b.center,
					"radius": rad,
					"strength": (34.0 if merged else 18.0) * poll_scale,
				})
			elif z_type == ZoneManager.ZoneType.PARK:
				var area := float(b.area_sq_m)
				var equiv_rad := sqrt(maxf(36.0, area) / PI)
				var absorb_rad := clampf(35.0 + equiv_rad * 2.5, 42.0, 95.0)
				park_sinks.append({
					"pos": b.center,
					"equiv_rad": equiv_rad,
					"absorb_rad": absorb_rad,
				})
	else:
		for parcel: Variant in _get_all_parcels():
			var poly: PackedVector2Array = parcel.polygon
			if poly.size() < 3:
				continue
			var center := _get_parcel_center(parcel, poly)
			var z_type := int(parcel.zone_type)
			var area := float(parcel.area_sq_m)
			if z_type == ZoneManager.ZoneType.INDUSTRIAL and int(parcel.building_id) != -1:
				var ord_poll_mult := (1.25 if heavy_sub_active else 1.0) * (EconomyManager.CLEAN_AIR_POLLUTION_MULT if clean_air_active else 1.0)
				industrial_sources.append({
					"pos": center,
					"radius": 32.0 * edu_poll_mult * ord_poll_mult * poll_rad_scale,
					"strength": 18.0 * poll_scale,
				})
			elif z_type == ZoneManager.ZoneType.PARK:
				var equiv_rad := sqrt(maxf(36.0, area) / PI)
				var absorb_rad := clampf(35.0 + equiv_rad * 2.5, 42.0, 95.0)
				park_sinks.append({
					"pos": center,
					"equiv_rad": equiv_rad,
					"absorb_rad": absorb_rad,
				})

	var road_sources: Array[Dictionary] = []
	var road_rad := TrafficManager.TRAFFIC_POLLUTION_RADIUS
	var tm: TrafficManager = economy_manager.traffic_manager if economy_manager else null
	if tm != null:
		for seg_info: Dictionary in _get_all_road_segments():
			var seg_id := int(seg_info["id"])
			var strength := tm.get_segment_pollution_strength(seg_id)
			if strength <= 0.0:
				continue
			var a: Vector2 = seg_info["a"]
			var b: Vector2 = seg_info["b"]
			road_sources.append({
				"a": a,
				"b": b,
				"strength": strength,
				"min_x": minf(a.x, b.x) - road_rad,
				"max_x": maxf(a.x, b.x) + road_rad,
				"min_y": minf(a.y, b.y) - road_rad,
				"max_y": maxf(a.y, b.y) + road_rad,
			})

	var bounds := _get_world_bounds()
	var res := 120
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)

	var c_low := Color("#E8A838")
	var c_high := Color("#A83232")

	for py in range(res):
		var wy := bounds.position.y + (float(py) + 0.5) / float(res) * bounds.size.y
		for px in range(res):
			var wx := bounds.position.x + (float(px) + 0.5) / float(res) * bounds.size.x
			var pt := Vector2(wx, wy)

			var total := 0.0
			for s: Dictionary in service_sources:
				var d := pt.distance_to(s["pos"])
				var r: float = s["radius"]
				if d < r:
					total += float(s["pollution"]) * (1.0 - d / r)

			for ind: Dictionary in industrial_sources:
				var d := pt.distance_to(ind["pos"])
				var r: float = ind["radius"]
				if d < r:
					total += float(ind["strength"]) * (1.0 - d / r)

			for rd: Dictionary in road_sources:
				if wx < float(rd["min_x"]) or wx > float(rd["max_x"]) or wy < float(rd["min_y"]) or wy > float(rd["max_y"]):
					continue
				var d := pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, rd["a"], rd["b"]))
				if d < road_rad:
					total += float(rd["strength"]) * (1.0 - d / road_rad)

			for pk: Dictionary in park_sinks:
				var edge_dist := maxf(0.0, pt.distance_to(pk["pos"]) - float(pk["equiv_rad"]))
				var absorb_rad: float = pk["absorb_rad"]
				if edge_dist < absorb_rad:
					total -= 16.0 * (1.0 - edge_dist / absorb_rad)

			var poll_norm := clampf(maxf(0.0, total) / 50.0, 0.0, 1.0)
			if poll_norm <= 0.015:
				img.set_pixel(px, py, Color(0, 0, 0, 0))
			else:
				var col := c_low.lerp(c_high, poll_norm)
				col.a = lerpf(0.18, 0.74, poll_norm)
				img.set_pixel(px, py, col)

	_apply_heatmap_image(img, bounds, 0.135)


func _build_land_value_heatmap() -> void:
	# Mirrors EconomyManager._sample_land_value_bonus_at()
	var service_mods: Array[Dictionary] = []
	for srv: Variant in _get_all_services():
		if srv == null or srv.spec == null:
			continue
		var lv := float(srv.land_value_delta) if srv is ServiceBuildingManager.ServiceInstance else float(srv.spec.land_value_delta)
		if is_zero_approx(lv):
			continue
		var pos2 := _extract_vec2(srv)
		var isl := _get_service_island_id(srv, pos2)
		if isl == -1:
			continue
		var eff_r := _get_effective_radius(srv)
		var lv_r := eff_r if eff_r > 0.5 else 36.0
		if lv < 0.0:
			var poll_r := float(srv.spec.pollution_radius)
			lv_r = minf(poll_r, 48.0) if poll_r > 0.5 else minf(lv_r, 42.0)
		service_mods.append({
			"pos": pos2,
			"island_id": isl,
			"radius": lv_r,
			"delta": lv / 100.0,
		})

	var park_mods: Array[Dictionary] = []
	var blight_sources: Array[Vector2] = []
	var commercial_centers: Array[Vector2] = []
	var tourism_active := economy_manager != null and economy_manager.is_ordinance_active(EconomyManager.ORD_TOURISM_TAX)

	var all_buildings := _get_all_buildings()
	if not all_buildings.is_empty():
		for b: Variant in all_buildings:
			if bool(b.get("is_abandoned")):
				blight_sources.append(b.center)
				continue
			var z_type := int(b.zone_type)
			if z_type == ZoneManager.ZoneType.PARK:
				var area := float(b.area_sq_m)
				var equiv_rad := sqrt(maxf(36.0, area) / PI)
				var park_rad := clampf(40.0 + equiv_rad * 3.0, 48.0, 115.0)
				park_mods.append({
					"pos": b.center,
					"equiv_rad": equiv_rad,
					"park_rad": park_rad,
				})
			elif tourism_active and z_type == ZoneManager.ZoneType.COMMERCIAL:
				commercial_centers.append(b.center)
	else:
		for parcel: Variant in _get_all_parcels():
			if int(parcel.zone_type) != ZoneManager.ZoneType.PARK:
				continue
			var poly: PackedVector2Array = parcel.polygon
			if poly.size() < 3:
				continue
			var area := float(parcel.area_sq_m)
			var equiv_rad := sqrt(maxf(36.0, area) / PI)
			var park_rad := clampf(40.0 + equiv_rad * 3.0, 48.0, 115.0)
			park_mods.append({
				"pos": _get_parcel_center(parcel, poly),
				"equiv_rad": equiv_rad,
				"park_rad": park_rad,
			})

	var cached_segs: Array[Dictionary] = []
	for seg_info: Dictionary in _get_all_road_segments():
		var isl := _get_segment_island_id(int(seg_info["id"]), seg_info["a"], seg_info["b"])
		if isl != -1:
			cached_segs.append({
				"a": seg_info["a"],
				"b": seg_info["b"],
				"island_id": isl,
			})

	var bounds := _get_world_bounds()
	var res := 120
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)

	var c_blight := Color("#8B2635")
	var c_low := Color("#C9B79C")
	var c_mid := Color("#3BA864")
	var c_high := Color("#F0B929")

	for py in range(res):
		var wy := bounds.position.y + (float(py) + 0.5) / float(res) * bounds.size.y
		for px in range(res):
			var wx := bounds.position.x + (float(px) + 0.5) / float(res) * bounds.size.x
			var pt := Vector2(wx, wy)

			if map_generator and not map_generator.is_land_at_world(Vector3(wx, 0.0, wy)):
				img.set_pixel(px, py, Color(0, 0, 0, 0))
				continue

			var pt_island := _find_nearest_cached_island(pt, cached_segs, 22.0)
			var bonus := 0.0

			if pt_island != -1:
				for sm: Dictionary in service_mods:
					if int(sm["island_id"]) != pt_island:
						continue
					var d := pt.distance_to(sm["pos"])
					var r: float = sm["radius"]
					if d <= r:
						bonus += float(sm["delta"]) * (1.0 - 0.5 * (d / r))

			for pm: Dictionary in park_mods:
				var edge_dist := maxf(0.0, pt.distance_to(pm["pos"]) - float(pm["equiv_rad"]))
				var park_rad: float = pm["park_rad"]
				if edge_dist < park_rad:
					bonus += 0.22 * (1.0 - 0.45 * (edge_dist / park_rad))

			if not blight_sources.is_empty():
				var blight_total := 0.0
				for bp: Vector2 in blight_sources:
					var bd := pt.distance_to(bp)
					if bd < EconomyManager.ABANDONED_BLIGHT_RADIUS:
						blight_total += EconomyManager.ABANDONED_BLIGHT_PENALTY * (1.0 - bd / EconomyManager.ABANDONED_BLIGHT_RADIUS)
				bonus -= minf(blight_total, 0.30)

			if tourism_active:
				for cp: Vector2 in commercial_centers:
					var cd := pt.distance_to(cp)
					if cd < 28.0:
						bonus -= 0.08 * (1.0 - cd / 28.0)

			bonus = clampf(bonus, -0.35, 0.35)
			var col: Color
			if bonus < -0.04:
				var blight_t := clampf(inverse_lerp(-0.04, -0.35, bonus), 0.0, 1.0)
				col = c_low.lerp(c_blight, blight_t)
			else:
				var val := clampf(inverse_lerp(-0.04, 0.35, bonus), 0.0, 1.0)
				col = c_low.lerp(c_mid, val * 2.0) if val < 0.5 else c_mid.lerp(c_high, (val - 0.5) * 2.0)
			col.a = 0.54
			img.set_pixel(px, py, col)

	_apply_heatmap_image(img, bounds, 0.135)


func _find_nearest_cached_island(pt: Vector2, cached_segs: Array[Dictionary], max_dist: float) -> int:
	var best_island := -1
	var best_dist := max_dist
	for seg: Dictionary in cached_segs:
		var closest := Geometry2D.get_closest_point_to_segment(pt, seg["a"], seg["b"])
		var d := pt.distance_to(closest)
		if d <= best_dist:
			best_dist = d
			best_island = int(seg["island_id"])
	return best_island


func _terrain_y(_p: Vector2) -> float:
	return 0.0


func _apply_heatmap_image(img: Image, bounds: Rect2, y_height: float) -> void:
	var tex := ImageTexture.create_from_image(img)
	_heatmap_mat.albedo_texture = tex
	var center := bounds.get_center()
	var plane := PlaneMesh.new()
	plane.size = bounds.size
	_heatmap_mesh.mesh = plane
	_heatmap_mesh.position = Vector3(center.x, y_height, center.y)
	_heatmap_mesh.visible = true


# ==============================================================================
# Mesh & Data Extraction Helpers
# ==============================================================================

func _commit_surface(
	target: MeshInstance3D,
	primitive: Mesh.PrimitiveType,
	verts: PackedVector3Array,
	cols: PackedColorArray
) -> void:
	if target == null:
		return
	if verts.is_empty():
		target.visible = false
		return
	var arr_mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arr_mesh.add_surface_from_arrays(primitive, arrays)
	target.mesh = arr_mesh
	target.visible = true


func _append_triangulated_polygon(
	poly: PackedVector2Array,
	y: float,
	col: Color,
	verts: PackedVector3Array,
	cols: PackedColorArray
) -> void:
	var indices := Geometry2D.triangulate_polygon(poly)
	for i in range(0, indices.size(), 3):
		var a := poly[indices[i]]
		var b := poly[indices[i + 1]]
		var c := poly[indices[i + 2]]
		verts.append(Vector3(a.x, y, a.y))
		verts.append(Vector3(b.x, y, b.y))
		verts.append(Vector3(c.x, y, c.y))
		cols.append(col)
		cols.append(col)
		cols.append(col)


func _append_polygon_outline(
	poly: PackedVector2Array,
	y: float,
	col: Color,
	verts: PackedVector3Array,
	cols: PackedColorArray
) -> void:
	var n := poly.size()
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		verts.append(Vector3(a.x, y, a.y))
		verts.append(Vector3(b.x, y, b.y))
		cols.append(col)
		cols.append(col)


func _append_road_ribbon(
	a: Vector2,
	b: Vector2,
	width: float,
	y: float,
	col: Color,
	verts: PackedVector3Array,
	cols: PackedColorArray
) -> void:
	var diff := b - a
	var slen := diff.length()
	if slen < 0.01:
		return
	var dir := diff / slen
	var perp := Vector2(-dir.y, dir.x) * (width * 0.5)

	var p0 := a - perp
	var p1 := a + perp
	var p2 := b + perp
	var p3 := b - perp

	verts.append(Vector3(p0.x, y, p0.y))
	verts.append(Vector3(p1.x, y, p1.y))
	verts.append(Vector3(p2.x, y, p2.y))
	verts.append(Vector3(p0.x, y, p0.y))
	verts.append(Vector3(p2.x, y, p2.y))
	verts.append(Vector3(p3.x, y, p3.y))
	for _i in range(6):
		cols.append(col)


func _append_circle_disc(
	center: Vector2,
	radius: float,
	y: float,
	col: Color,
	segments: int,
	verts: PackedVector3Array,
	cols: PackedColorArray
) -> void:
	var c3 := Vector3(center.x, y, center.y)
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var q0 := Vector2(center.x + cos(a0) * radius, center.y + sin(a0) * radius)
		var q1 := Vector2(center.x + cos(a1) * radius, center.y + sin(a1) * radius)
		verts.append(c3)
		verts.append(Vector3(q0.x, y, q0.y))
		verts.append(Vector3(q1.x, y, q1.y))
		cols.append(col)
		cols.append(col)
		cols.append(col)


func _append_circle_ring(
	center: Vector2,
	radius: float,
	y: float,
	col: Color,
	segments: int,
	verts: PackedVector3Array,
	cols: PackedColorArray
) -> void:
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var q0 := Vector2(center.x + cos(a0) * radius, center.y + sin(a0) * radius)
		var q1 := Vector2(center.x + cos(a1) * radius, center.y + sin(a1) * radius)
		verts.append(Vector3(q0.x, y, q0.y))
		verts.append(Vector3(q1.x, y, q1.y))
		cols.append(col)
		cols.append(col)


func _polygon_centroid(poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for pt: Vector2 in poly:
		sum += pt
	return sum / float(maxi(poly.size(), 1))


func _get_parcel_center(parcel: Variant, poly: PackedVector2Array) -> Vector2:
	var c: Variant = parcel.get("center")
	if c is Vector2:
		return c
	return _polygon_centroid(poly)


func _get_world_bounds() -> Rect2:
	if map_generator != null:
		var half_size := map_generator.map_size * 0.5
		return Rect2(-half_size, map_generator.map_size)

	var half := 240.0
	var min_pt := Vector2(-half, -half)
	var max_pt := Vector2(half, half)

	var sample_pts: Array[Vector2] = []
	for p: Variant in _get_all_parcels():
		if p.polygon.size() > 0:
			sample_pts.append(p.polygon[0])
	for s: Dictionary in _get_all_road_segments():
		sample_pts.append(s["a"])

	if not sample_pts.is_empty():
		var any_neg := false
		var any_over_half := false
		for pt: Vector2 in sample_pts:
			if pt.x < 0.0 or pt.y < 0.0:
				any_neg = true
			if pt.x > half or pt.y > half:
				any_over_half = true
		if not any_neg and any_over_half:
			min_pt = Vector2.ZERO
			max_pt = Vector2(half * 2.0, half * 2.0)

	return Rect2(min_pt, max_pt - min_pt)


func _get_all_parcels() -> Array:
	if zone_manager == null:
		return []
	var raw: Variant = zone_manager.get("parcels")
	if raw is Dictionary:
		return (raw as Dictionary).values()
	if raw is Array:
		return raw
	return []


func _get_all_buildings() -> Array:
	if building_manager == null:
		return []
	var raw: Variant = building_manager.get("buildings")
	if raw is Dictionary:
		return (raw as Dictionary).values()
	if raw is Array:
		return raw
	return []


func _get_all_services() -> Array:
	if service_manager == null:
		return []
	for prop_name: String in ["services", "service_buildings", "buildings"]:
		var raw: Variant = service_manager.get(prop_name)
		if raw is Dictionary:
			return (raw as Dictionary).values()
		if raw is Array:
			return raw
	return []


func _get_all_road_segments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if road_network == null:
		return out

	var nodes_raw: Variant = road_network.get("nodes")
	var segs_raw: Variant = road_network.get("segments")
	var seg_list: Array = []
	if segs_raw is Dictionary:
		seg_list = (segs_raw as Dictionary).values()
	elif segs_raw is Array:
		seg_list = segs_raw

	for seg: Variant in seg_list:
		if seg == null:
			continue
		var seg_id := int(seg.get("id")) if seg.get("id") != null else -1
		var width := float(seg.get("width")) if seg.get("width") != null else 4.0
		var pos_a := _resolve_road_node_pos(seg.get("node_a"), nodes_raw)
		var pos_b := _resolve_road_node_pos(seg.get("node_b"), nodes_raw)
		out.append({ "id": seg_id, "a": pos_a, "b": pos_b, "width": width })
	return out


func _resolve_road_node_pos(node_ref: Variant, nodes_raw: Variant) -> Vector2:
	if node_ref is Vector2:
		return node_ref
	if node_ref is Vector3:
		return Vector2(node_ref.x, node_ref.z)
	if node_ref is Object:
		return _extract_vec2(node_ref)
	if nodes_raw is Dictionary and (nodes_raw as Dictionary).has(node_ref):
		return _extract_vec2((nodes_raw as Dictionary)[node_ref])
	if nodes_raw is Array and node_ref is int and node_ref >= 0 and node_ref < (nodes_raw as Array).size():
		return _extract_vec2((nodes_raw as Array)[node_ref])
	return Vector2.ZERO


func _extract_vec2(obj: Variant) -> Vector2:
	if obj == null:
		return Vector2.ZERO
	for key: String in ["pos", "position", "center", "world_pos"]:
		var v: Variant = obj.get(key)
		if v is Vector2:
			return v
		if v is Vector3:
			return Vector2(v.x, v.z)
	return Vector2.ZERO


func _get_segment_island_id(seg_id: int, a: Vector2, b: Vector2) -> int:
	if road_network == null:
		return -1
	if seg_id != -1 and road_network.has_method("get_segment_island"):
		return int(road_network.get_segment_island(seg_id))
	return _find_island_near((a + b) * 0.5, 12.0)


func _get_parcel_island_id(parcel: Variant, center: Vector2) -> int:
	if road_network == null:
		return -1
	var seg_id: Variant = parcel.get("road_segment_id")
	if seg_id != null and int(seg_id) != -1 and road_network.has_method("get_segment_island"):
		var isl := int(road_network.get_segment_island(int(seg_id)))
		if isl != -1:
			return isl
	return _find_island_near(center, 18.0)


func _get_service_island_id(srv: Variant, center: Vector2) -> int:
	if road_network == null:
		return -1
	var seg_id: Variant = srv.get("road_segment_id")
	if seg_id != null and int(seg_id) != -1 and road_network.has_method("get_segment_island"):
		var isl := int(road_network.get_segment_island(int(seg_id)))
		if isl != -1:
			return isl
	return _find_island_near(center, 22.0)


func _get_building_island_id(b: Variant) -> int:
	var p_ids: Variant = b.get("parcel_ids")
	if zone_manager and p_ids is Array and not (p_ids as Array).is_empty():
		var first_pid := int((p_ids as Array)[0])
		if zone_manager.parcels.has(first_pid):
			var p: Variant = zone_manager.parcels[first_pid]
			return _get_parcel_island_id(p, _get_parcel_center(p, p.polygon))
	return _find_island_near(b.center, 20.0)


func _find_island_near(pt: Vector2, max_dist: float) -> int:
	if road_network == null:
		return -1
	if road_network.has_method("find_island_at_point"):
		var hit: Variant = road_network.find_island_at_point(pt, max_dist)
		if hit is Dictionary:
			var dict := hit as Dictionary
			if dict.is_empty():
				return -1
			if dict.has("island_id"):
				return int(dict["island_id"])
			if dict.has("island"):
				return int(dict["island"])
			if dict.has("id"):
				return int(dict["id"])
			if dict.has("segment_id") and road_network.has_method("get_segment_island"):
				return int(road_network.get_segment_island(int(dict["segment_id"])))
		elif hit is int:
			return hit
	return -1

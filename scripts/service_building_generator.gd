extends RefCounted
class_name ServiceBuildingGenerator

enum ServiceType {
	NONE,
	WATER_TOWER,
	WATER_TREATMENT_PLANT,
	WIND_TURBINE,
	POWER_PLANT,
	HOSPITAL,
	POLICE_STATION,
	FIRE_STATION,
	SCHOOL,
	AIRPORT,
	BUS_DEPOT,
	BUS_STOP,
	LIBRARY,
	PORT,
	RECYCLING_PLANT,
}


static func generate_service_building(service_type: ServiceType, size: Vector2, upgrade_level: int = 1) -> Dictionary:
	var mb := ArchMeshBuilder.new()
	var local_trees: Array[Vector3] = []
	var lvl := maxi(1, upgrade_level)

	match service_type:
		ServiceType.WATER_TOWER:
			_build_water_tower(mb, size)
		ServiceType.WATER_TREATMENT_PLANT:
			_build_water_treatment_plant(mb, size, local_trees)
		ServiceType.WIND_TURBINE:
			_build_wind_turbine(mb, size, local_trees)
		ServiceType.POWER_PLANT:
			_build_power_plant(mb, size)
		ServiceType.HOSPITAL:
			_build_hospital(mb, size, local_trees, lvl)
		ServiceType.POLICE_STATION:
			_build_police_station(mb, size, local_trees, lvl)
		ServiceType.FIRE_STATION:
			_build_fire_station(mb, size, lvl)
		ServiceType.SCHOOL:
			_build_school(mb, size, local_trees, lvl)
		ServiceType.AIRPORT:
			_build_airport(mb, size)
		ServiceType.BUS_DEPOT:
			_build_bus_depot(mb, size)
		ServiceType.BUS_STOP:
			_build_bus_stop(mb, size)
		ServiceType.LIBRARY:
			_build_library(mb, size, local_trees)
		ServiceType.PORT:
			_build_port(mb, size)
		ServiceType.RECYCLING_PLANT:
			_build_recycling_plant(mb, size, local_trees)

	var mesh := mb.commit(false)
	var result: Dictionary = {
		"mesh": mesh,
		"local_trees": local_trees,
	}
	if service_type == ServiceType.WIND_TURBINE:
		result["rotor_mesh"] = generate_wind_turbine_rotor_mesh()
		result["rotor_offset"] = Vector3(0.0, 10.6, -1.25)
	return result


# --- 1. WATER TOWER (10 x 10) ---
static func _build_water_tower(mb: ArchMeshBuilder, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Gravel pad, concrete tower slab, and roadside maintenance driveway (-Z)
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.75, 0.73, 0.69))
	mb.add_flat_quad(Vector2(0.5, 0.8), Vector2(w - 2.8, d - 3.4), 0.020, Color(0.65, 0.64, 0.61))
	mb.add_flat_quad(Vector2(-0.2, -hd + 1.8), Vector2(2.6, 3.6), 0.022, Color(0.30, 0.31, 0.34))

	# Low perimeter utility wall with front gate gap
	var fence_col := Color(0.50, 0.51, 0.49)
	mb.add_box(Vector3(0.0, 0.36, hd - 0.24), Vector3(w - 0.4, 0.72, 0.18), fence_col, 0.08)
	mb.add_box(Vector3(-hw + 0.24, 0.36, 0.0), Vector3(0.18, 0.72, d - 0.4), fence_col, 0.08)
	mb.add_box(Vector3(hw - 0.24, 0.36, 0.0), Vector3(0.18, 0.72, d - 0.4), fence_col, 0.08)
	mb.add_box(Vector3(-hw * 0.5 - 0.8, 0.36, -hd + 0.24), Vector3(hw - 2.0, 0.72, 0.18), fence_col, 0.08)
	mb.add_box(Vector3(hw * 0.5 + 0.8, 0.36, -hd + 0.24), Vector3(hw - 2.0, 0.72, 0.18), fence_col, 0.08)

	# Pump house with framed windows, door, and overhanging gable roof
	var pump_wall := Color(0.90, 0.88, 0.83)
	var trim_col := Color(0.95, 0.94, 0.91)
	var glass_col := Color(0.42, 0.68, 0.86)
	mb.add_box(Vector3(-2.7, 0.90, -2.1), Vector3(2.2, 1.8, 2.0), pump_wall, 0.10)
	mb.add_gable_roof(Vector3(-2.7, 1.8, -2.1), Vector3(2.55, 0.65, 2.35), Color(0.36, 0.55, 0.72), true, trim_col, false, pump_wall)
	mb.add_front_door(Vector3(-2.7, 0.02, -3.1), Vector3(0.0, 0.0, -1.0), 0.70, 1.24, Color(0.32, 0.42, 0.52), glass_col, trim_col)
	mb.add_framed_window(Vector3(-1.6, 1.02, -2.1), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), 0.68, 0.58, glass_col, trim_col, pump_wall.darkened(0.14))

	# Iconic tapered cross-braced steel water tower (matches diorama reference)
	var tc := Vector2(0.65, 0.85)
	var steel_col := Color(0.74, 0.78, 0.82)
	var steel_dark := Color(0.58, 0.63, 0.68)
	var bot_r := 1.72
	var top_r := 1.18
	var top_y := 5.05

	var bot_pts: Array[Vector3] = [
		Vector3(tc.x - bot_r, 0.16, tc.y - bot_r),
		Vector3(tc.x + bot_r, 0.16, tc.y - bot_r),
		Vector3(tc.x + bot_r, 0.16, tc.y + bot_r),
		Vector3(tc.x - bot_r, 0.16, tc.y + bot_r),
	]
	var top_pts: Array[Vector3] = [
		Vector3(tc.x - top_r, top_y, tc.y - top_r),
		Vector3(tc.x + top_r, top_y, tc.y - top_r),
		Vector3(tc.x + top_r, top_y, tc.y + top_r),
		Vector3(tc.x - top_r, top_y, tc.y + top_r),
	]

	# Concrete footings + 4 angled main truss legs
	for i in range(4):
		var bp: Vector3 = bot_pts[i]
		mb.add_box(Vector3(bp.x, 0.16, bp.z), Vector3(0.56, 0.32, 0.56), Color(0.62, 0.62, 0.60), 0.08)
		mb.add_strut(bp, top_pts[i], 0.24, steel_col)

	# 2 horizontal ring ties + diagonal X-bracing on all 4 faces across 2 bays
	var t_levels: Array[float] = [0.06, 0.48, 0.92]
	var rings: Array[Array] = []
	for t_val: float in t_levels:
		var ring: Array[Vector3] = []
		for i in range(4):
			ring.append(bot_pts[i].lerp(top_pts[i], t_val))
		rings.append(ring)

	for r_idx in range(rings.size()):
		var ring: Array = rings[r_idx]
		if r_idx > 0:
			for i in range(4):
				var p0: Vector3 = ring[i]
				var p1: Vector3 = ring[(i + 1) % 4]
				mb.add_strut(p0, p1, 0.14, steel_col)
		if r_idx < rings.size() - 1:
			var next_ring: Array = rings[r_idx + 1]
			for i in range(4):
				var nxt := (i + 1) % 4
				var b0: Vector3 = ring[i]
				var b1: Vector3 = ring[nxt]
				var u0: Vector3 = next_ring[i]
				var u1: Vector3 = next_ring[nxt]
				mb.add_strut(b0, u1, 0.10, steel_dark)
				mb.add_strut(b1, u0, 0.10, steel_dark)

	# Central insulated riser pipe + footing collar
	mb.add_cylinder(Vector3(tc.x, 0.02, tc.y), 0.56, 0.28, Color(0.60, 0.61, 0.59), Color(0.68, 0.69, 0.67), 12)
	mb.add_cylinder(Vector3(tc.x, 0.28, tc.y), 0.34, top_y - 0.18, steel_dark, steel_col, 12)

	# Catwalk platform deck + perimeter handrail ring
	var deck_r := 2.48
	mb.add_cylinder(Vector3(tc.x, top_y, tc.y), deck_r, 0.20, steel_dark, steel_col.lightened(0.05), 18)
	var post_count := 12
	var rail_r := deck_r - 0.12
	var rail_y := top_y + 0.72
	for i in range(post_count):
		var a0 := (float(i) / float(post_count)) * TAU
		var a1 := (float(i + 1) / float(post_count)) * TAU
		var p0 := Vector3(tc.x + cos(a0) * rail_r, top_y + 0.20, tc.y + sin(a0) * rail_r)
		var pt0 := Vector3(p0.x, rail_y, p0.z)
		var pt1 := Vector3(tc.x + cos(a1) * rail_r, rail_y, tc.y + sin(a1) * rail_r)
		mb.add_strut(p0, pt0, 0.07, steel_col)
		mb.add_strut(pt0, pt1, 0.07, trim_col)

	# Crisp pale-ivory/sky-blue cylindrical tank drum + accent stripe + conical cap & finial
	var tank_body := Color(0.86, 0.90, 0.93)
	var tank_band := Color(0.36, 0.68, 0.88)
	mb.add_cylinder(Vector3(tc.x, top_y + 0.20, tc.y), 2.04, 2.55, tank_body, tank_body.lightened(0.05), 20)
	mb.add_cylinder(Vector3(tc.x, top_y + 1.85, tc.y), 2.09, 0.42, tank_band, tank_band, 20)
	mb.add_cone(Vector3(tc.x, top_y + 2.75, tc.y), 2.18, 0.95, Color(0.76, 0.83, 0.89), 20)
	mb.add_cylinder(Vector3(tc.x, top_y + 3.65, tc.y), 0.14, 0.42, steel_col, trim_col, 8)


# --- 1B. WATER TREATMENT PLANT (24 x 18) ---
static func _build_water_treatment_plant(mb: ArchMeshBuilder, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Concrete utility yard + perimeter security fence
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.76, 0.76, 0.73))
	var fence_col := Color(0.48, 0.52, 0.56)
	mb.add_box(Vector3(0.0, 0.38, hd - 0.22), Vector3(w - 0.4, 0.76, 0.20), fence_col, 0.08)
	mb.add_box(Vector3(-hw + 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col, 0.08)
	mb.add_box(Vector3(hw - 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col, 0.08)

	# Roadside service apron & delivery bays (-Z)
	var apron_z := -hd + 2.3
	mb.add_flat_quad(Vector2(0.0, apron_z), Vector2(w - 1.2, 4.0), 0.020, Color(0.29, 0.31, 0.34))
	for i in range(6):
		var sx := -8.8 + float(i) * 1.75
		mb.add_flat_quad(Vector2(sx, apron_z - 0.7), Vector2(0.11, 1.4), 0.024, Color(0.88, 0.88, 0.86))

	# Twin circular clarifier / sedimentation basins with glossy GLASS water discs + railed skimmer bridges
	var basin_wall := Color(0.70, 0.72, 0.74)
	var water_bright := Color(0.22, 0.66, 0.90)
	var bridge_col := Color(0.84, 0.86, 0.88)
	for b_pos: Vector2 in [Vector2(-7.2, 3.2), Vector2(-0.6, 3.2)]:
		mb.add_cylinder(Vector3(b_pos.x, 0.02, b_pos.y), 3.15, 0.96, basin_wall, basin_wall.lightened(0.06), 22)
		mb.add_disc_xz(b_pos, 2.78, 1.00, water_bright, 22, ArchMeshBuilder.SurfaceKind.GLASS)
		mb.add_disc_xz(b_pos, 1.80, 1.015, water_bright.lightened(0.10), 20, ArchMeshBuilder.SurfaceKind.GLASS)
		mb.add_cylinder(Vector3(b_pos.x, 0.96, b_pos.y), 0.44, 0.56, Color(0.52, 0.56, 0.60), bridge_col, 10)
		mb.add_box(Vector3(b_pos.x, 1.24, b_pos.y), Vector3(5.8, 0.18, 0.50), bridge_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		for rz: float in [-0.22, 0.22]:
			mb.add_strut(Vector3(b_pos.x - 2.8, 1.56, b_pos.y + rz), Vector3(b_pos.x + 2.8, 1.56, b_pos.y + rz), 0.06, Color(0.92, 0.93, 0.95))

	# Filtration & chemical treatment hall with parapet rim + framed windows + clerestory penthouse
	var hall_wall := Color(0.89, 0.90, 0.91)
	var roof_blue := Color(0.26, 0.52, 0.72)
	var glass_col := Color(0.38, 0.64, 0.82)
	var trim_col := Color(0.95, 0.95, 0.94)
	mb.add_parapet_box(Vector3(-3.8, 0.0, -2.5), Vector3(9.4, 3.4, 4.0), hall_wall, roof_blue, trim_col, 0.24, 0.20, 0.10)
	mb.add_window_grid(Vector3(-3.8, 0.0, -2.5), Vector3(9.4, 3.4, 4.0), 1, 1.85, 1.05, 1.15, 1.15, 0.55, glass_col, trim_col, false, 15)
	mb.add_parapet_box(Vector3(-3.8, 3.4, -2.5), Vector3(5.2, 1.05, 2.4), hall_wall.lightened(0.03), roof_blue.lightened(0.08), trim_col, 0.18, 0.16, 0.06)
	mb.add_window_grid(Vector3(-3.8, 3.4, -2.5), Vector3(5.2, 1.05, 2.4), 1, 1.4, 0.85, 0.45, 0.20, 0.20, glass_col, trim_col, false, 3)

	# Exterior pressurized blue pipe manifold with flange joints
	var pipe_col := Color(0.24, 0.62, 0.86)
	mb.add_box(Vector3(-3.8, 0.65, -0.08), Vector3(7.4, 0.40, 0.40), pipe_col, 0.08)
	mb.add_box(Vector3(2.8, 0.65, -2.2), Vector3(3.8, 0.40, 0.40), pipe_col, 0.08)
	mb.add_box(Vector3(3.0, 0.65, 2.8), Vector3(3.4, 0.40, 0.40), pipe_col, 0.08)
	for px: float in [-6.8, -3.8, -0.8, 2.8]:
		mb.add_box(Vector3(px, 0.34, -0.08), Vector3(0.28, 0.64, 0.52), Color(0.56, 0.59, 0.62), 0.06)

	# Covered cylindrical clean-water municipal reservoir tank on east side (+X)
	var tank_wall := Color(0.86, 0.88, 0.90)
	var tank_band := Color(0.20, 0.60, 0.88)
	mb.add_cylinder(Vector3(7.2, 0.02, 2.4), 3.6, 3.8, tank_wall, tank_wall.lightened(0.04), 22)
	mb.add_cylinder(Vector3(7.2, 2.8, 2.4), 3.67, 0.55, tank_band, tank_band, 22)
	mb.add_cone(Vector3(7.2, 3.82, 2.4), 3.72, 0.78, Color(0.78, 0.81, 0.84), 22)

	# Pump control station near front-east with framed windows + service door
	mb.add_parapet_box(Vector3(7.4, 0.0, -3.0), Vector3(5.4, 2.5, 3.2), hall_wall.darkened(0.02), roof_blue, trim_col, 0.20, 0.18, 0.10)
	mb.add_window_grid(Vector3(7.4, 0.0, -3.0), Vector3(5.4, 2.5, 3.2), 1, 1.65, 0.95, 0.95, 0.80, 0.45, glass_col, trim_col, true, 15)
	mb.add_front_door(Vector3(6.2, 0.02, -4.6), Vector3(0.0, 0.0, -1.0), 0.82, 1.48, Color(0.28, 0.44, 0.60), glass_col, trim_col)
	mb.add_framed_window(Vector3(8.5, 1.32, -4.6), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 1.4, 0.95, glass_col, trim_col, hall_wall.darkened(0.14))

	local_trees.append(Vector3(-hw + 1.3, 0.0, hd - 1.3))
	local_trees.append(Vector3(hw - 1.3, 0.0, hd - 1.3))


# --- 1C. WIND TURBINE (10 x 10) ---
static func _build_wind_turbine(mb: ArchMeshBuilder, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Green landscaped pad + central octagonal concrete foundation & roadside service strip
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.40, 0.60, 0.28))
	mb.add_flat_quad(Vector2(0.0, -hd + 1.8), Vector2(2.2, 3.6), 0.020, Color(0.74, 0.74, 0.71))
	mb.add_cylinder(Vector3(0.0, 0.018, 0.4), 2.38, 0.24, Color(0.73, 0.74, 0.73), Color(0.82, 0.82, 0.80), 12)

	# Low perimeter stone curb corners
	var curb_col := Color(0.70, 0.69, 0.66)
	mb.add_box(Vector3(0.0, 0.14, hd - 0.22), Vector3(w - 0.5, 0.28, 0.18), curb_col, 0.06)
	mb.add_box(Vector3(-hw + 0.22, 0.14, 0.5), Vector3(0.18, 0.28, d - 1.5), curb_col, 0.06)
	mb.add_box(Vector3(hw - 0.22, 0.14, 0.5), Vector3(0.18, 0.28, d - 1.5), curb_col, 0.06)

	# Compact transformer & inverter cabinet near front-left
	var teal_accent := Color(0.16, 0.68, 0.64)
	var trim_col := Color(0.95, 0.96, 0.97)
	mb.add_parapet_box(Vector3(-2.6, 0.02, -1.6), Vector3(1.85, 1.30, 1.35), Color(0.88, 0.90, 0.92), Color(0.38, 0.46, 0.52), trim_col, 0.12, 0.12, 0.08)
	mb.add_box(Vector3(-2.6, 0.92, -1.6), Vector3(1.92, 0.18, 1.42), teal_accent, 0.04)
	mb.add_box(Vector3(-2.6, 0.52, -2.29), Vector3(0.92, 0.62, 0.04), Color(0.68, 0.72, 0.76))

	# Sleek tapered white tubular tower mast (0.24 -> 10.6m) with access door collar
	var tower_white := Color(0.95, 0.96, 0.97)
	var tower_shade := Color(0.86, 0.89, 0.92)
	mb.add_tapered_cylinder(Vector3(0.0, 0.24, 0.4), 0.76, 0.56, 2.2, tower_white, tower_shade, 16)
	mb.add_box(Vector3(0.0, 0.85, -0.26), Vector3(0.46, 1.05, 0.18), Color(0.34, 0.42, 0.48), 0.06)
	mb.add_tapered_cylinder(Vector3(0.0, 2.10, 0.4), 0.61, 0.58, 0.44, teal_accent, teal_accent, 16)
	mb.add_tapered_cylinder(Vector3(0.0, 2.44, 0.4), 0.56, 0.40, 4.2, tower_white, tower_shade, 16)
	mb.add_tapered_cylinder(Vector3(0.0, 6.64, 0.4), 0.40, 0.28, 3.96, tower_white, tower_shade, 16)

	# Streamlined nacelle housing perched atop the mast facing road front (-Z)
	mb.add_box(Vector3(0.0, 10.6, 0.15), Vector3(0.94, 0.94, 2.18), tower_white, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(0.0, 10.6, 0.98), Vector3(0.80, 0.78, 0.56), tower_shade, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(0.0, 11.10, 0.25), Vector3(0.78, 0.12, 1.58), teal_accent, 0.04)

	local_trees.append(Vector3(hw - 1.4, 0.0, hd - 1.4))
	local_trees.append(Vector3(-hw + 1.4, 0.0, hd - 1.4))


static func generate_wind_turbine_rotor_mesh() -> ArrayMesh:
	var mb := ArchMeshBuilder.new()
	var white_col := Color(0.96, 0.97, 0.98)
	var tip_col := Color(0.18, 0.72, 0.66)
	var hub_col := Color(0.88, 0.90, 0.93)

	# Nose spinner hub centered at (0, 0, 0) pointing toward -Z
	var hub_r := 0.42
	var hub_tip := Vector3(0.0, 0.0, -0.80)
	var hub_back := Vector3(0.0, 0.0, 0.25)
	var sides := 12
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var mid := (a0 + a1) * 0.5
		var r0 := Vector3(cos(a0) * hub_r, sin(a0) * hub_r, 0.05)
		var r1 := Vector3(cos(a1) * hub_r, sin(a1) * hub_r, 0.05)
		var out_f := Vector3(cos(mid), sin(mid), -0.55).normalized()
		var out_b := Vector3(cos(mid), sin(mid), 0.85).normalized()
		mb.add_tri_outward(hub_tip, r1, r0, out_f, hub_col.lightened(0.04))
		mb.add_tri_outward(hub_back, r0, r1, out_b, hub_col.darkened(0.06))

	# 3 aerodynamic tapered blades spaced 120 deg apart in the XY plane
	var blade_len := 4.75
	for b_i in range(3):
		var ang := (float(b_i) / 3.0) * TAU
		var rad := Vector3(cos(ang), sin(ang), 0.0)
		var tan_v := Vector3(-sin(ang), cos(ang), 0.0)
		var fwd := Vector3(0.0, 0.0, -1.0)

		var root_c := rad * 0.30
		var mid_c := rad * (blade_len * 0.74)
		var tip_c := rad * blade_len

		var root_w := 0.30
		var mid_w := 0.20
		var tip_w := 0.07
		var thickness := 0.09

		var r_a := root_c - tan_v * root_w + fwd * thickness
		var r_b := root_c + tan_v * root_w - fwd * thickness
		var m_a := mid_c - tan_v * mid_w + fwd * (thickness * 0.7)
		var m_b := mid_c + tan_v * mid_w - fwd * (thickness * 0.7)
		var t_a := tip_c - tan_v * tip_w + fwd * (thickness * 0.35)
		var t_b := tip_c + tan_v * tip_w - fwd * (thickness * 0.35)

		var n_front := (fwd + tan_v * 0.25).normalized()
		var n_back := -n_front
		mb.add_quad_outward(r_a, m_a, m_b, r_b, n_front, white_col, white_col.lightened(0.02))
		mb.add_quad_outward(r_b, m_b, m_a, r_a, n_back, white_col.darkened(0.08), white_col.darkened(0.04))
		mb.add_quad_outward(m_a, t_a, t_b, m_b, n_front, tip_col, tip_col.lightened(0.04))
		mb.add_quad_outward(m_b, t_b, t_a, m_a, n_back, tip_col.darkened(0.10), tip_col.darkened(0.06))

	return mb.commit(false)


# --- 2. POWER PLANT (26 x 22) ---
static func _build_power_plant(mb: ArchMeshBuilder, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.76, 0.74, 0.70))
	var fence_col := Color(0.50, 0.49, 0.47)
	mb.add_box(Vector3(0.0, 0.40, hd - 0.25), Vector3(w - 0.4, 0.80, 0.22), fence_col, 0.08)
	mb.add_box(Vector3(-hw + 0.25, 0.40, 0.0), Vector3(0.22, 0.80, d - 0.4), fence_col, 0.08)
	mb.add_box(Vector3(hw - 0.25, 0.40, 0.0), Vector3(0.22, 0.80, d - 0.4), fence_col, 0.08)

	var apron_d := 5.8
	var apron_z := -hd + apron_d * 0.5 + 0.2
	mb.add_flat_quad(Vector2(0.0, apron_z), Vector2(w - 1.0, apron_d), 0.020, Color(0.29, 0.30, 0.32))
	mb.add_flat_quad(Vector2(-2.2, apron_z + 1.2), Vector2(2.8, 2.2), 0.024, Color(0.86, 0.75, 0.26))
	for i in range(6):
		var sx := 3.5 + float(i) * 1.45
		mb.add_flat_quad(Vector2(sx, apron_z - 1.0), Vector2(0.11, 1.6), 0.024, Color(0.88, 0.88, 0.86))

	# Control house with overhanging terracotta hip roof + framed windows
	var ctrl_wall := Color(0.88, 0.85, 0.79)
	var trim_col := Color(0.94, 0.93, 0.89)
	var glass_col := Color(0.36, 0.56, 0.72)
	mb.add_box(Vector3(8.5, 1.05, -3.2), Vector3(4.2, 2.1, 2.6), ctrl_wall, 0.10)
	mb.add_hip_roof(Vector3(8.5, 2.1, -3.2), Vector3(4.65, 0.90, 3.05), Color(0.70, 0.34, 0.24), trim_col, false)
	mb.add_window_grid(Vector3(8.5, 0.0, -3.2), Vector3(4.2, 2.1, 2.6), 1, 1.45, 0.86, 0.85, 0.72, 0.35, glass_col, trim_col, false, 15)

	# Hyperbolic-style tapered twin cooling towers (wide base -> narrow waist -> slight crown flare)
	var tower_col := Color(0.84, 0.82, 0.78)
	var rim_dark := Color(0.20, 0.22, 0.24)
	_add_cooling_tower(mb, Vector2(-6.2, 3.6), 3.15, 2.20, 2.42, 7.6, tower_col, rim_dark)
	_add_cooling_tower(mb, Vector2(-6.6, -2.6), 2.55, 1.82, 2.00, 6.4, tower_col.darkened(0.04), rim_dark)

	# Turbine & boiler halls with overhanging gable eaves + high clerestory windows + rolling doors
	var hall_col := Color(0.83, 0.84, 0.82)
	var roof_col := Color(0.56, 0.60, 0.62)
	mb.add_box(Vector3(2.4, 2.3, 2.0), Vector3(10.8, 4.6, 5.4), hall_col, 0.10)
	mb.add_gable_roof(Vector3(2.4, 4.6, 2.0), Vector3(11.3, 1.15, 5.9), roof_col, true, trim_col, false, hall_col)
	mb.add_window_grid(Vector3(2.4, 0.0, 2.0), Vector3(10.8, 4.6, 5.4), 1, 2.0, 1.25, 0.95, 2.8, 0.45, glass_col, trim_col, false, 15)
	mb.add_garage_door(Vector3(-0.6, 0.02, -0.7), Vector3(0.0, 0.0, -1.0), 2.2, 2.2, Color(0.38, 0.42, 0.46), trim_col)
	mb.add_garage_door(Vector3(4.6, 0.02, -0.7), Vector3(0.0, 0.0, -1.0), 2.2, 2.2, Color(0.38, 0.42, 0.46), trim_col)

	mb.add_box(Vector3(1.8, 2.8, 6.8), Vector3(8.4, 5.6, 3.6), hall_col.darkened(0.05), 0.10)
	mb.add_gable_roof(Vector3(1.8, 5.6, 6.8), Vector3(8.9, 0.95, 4.1), roof_col.darkened(0.08), true, trim_col, false, hall_col.darkened(0.05))
	mb.add_window_grid(Vector3(1.8, 0.0, 6.8), Vector3(8.4, 5.6, 3.6), 1, 2.1, 1.15, 0.90, 3.7, 0.55, glass_col, trim_col, false, 14)

	# Triple tapered smokestacks with red-and-white aviation warning bands
	for i in range(3):
		var stack_z := 2.6 + float(i) * 2.3
		mb.add_tapered_cylinder(Vector3(9.4, 0.0, stack_z), 0.72, 0.52, 7.1, Color(0.78, 0.77, 0.73), rim_dark, 14)
		mb.add_tapered_cylinder(Vector3(9.4, 7.1, stack_z), 0.53, 0.50, 0.85, Color(0.84, 0.24, 0.20), rim_dark, 14)
		mb.add_tapered_cylinder(Vector3(9.4, 7.95, stack_z), 0.50, 0.47, 0.85, Color(0.95, 0.95, 0.93), rim_dark, 14)

	# Transformer substation yard (-X)
	mb.add_flat_quad(Vector2(-10.6, 3.4), Vector2(3.2, 6.8), 0.022, Color(0.66, 0.65, 0.62))
	for i in range(2):
		var tz := 1.6 + float(i) * 3.4
		mb.add_box(Vector3(-10.6, 1.05, tz), Vector3(1.6, 2.1, 1.8), Color(0.45, 0.50, 0.56), 0.10)
		for bx: float in [-0.4, 0.4]:
			mb.add_cylinder(Vector3(-10.6 + bx, 2.1, tz), 0.14, 0.65, Color(0.76, 0.78, 0.80), Color(0.88, 0.88, 0.86), 8)


static func _add_cooling_tower(
	mb: ArchMeshBuilder,
	pos: Vector2,
	base_r: float,
	waist_r: float,
	top_r: float,
	height: float,
	col: Color,
	rim_col: Color
) -> void:
	var waist_h := height * 0.74
	var flare_h := height - waist_h
	mb.add_tapered_cylinder(Vector3(pos.x, 0.0, pos.y), base_r, waist_r, waist_h, col, col, 20)
	mb.add_tapered_cylinder(Vector3(pos.x, waist_h, pos.y), waist_r, top_r, flare_h, col.lightened(0.03), rim_col, 20)
	mb.add_cylinder(Vector3(pos.x, height - 0.18, pos.y), top_r + 0.08, 0.20, col.lightened(0.08), rim_col, 20)


# --- 3. HOSPITAL (24 x 18; Lv.1 Hospital -> Lv.2 Medical Center -> Lv.3 Metro General) ---
static func _build_hospital(mb: ArchMeshBuilder, size: Vector2, local_trees: Array[Vector3], upgrade_level: int = 1) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.79, 0.78, 0.75))
	mb.add_flat_quad(Vector2(0.0, hd - 1.6), Vector2(w - 1.2, 2.6), 0.018, Color(0.38, 0.57, 0.26))

	var lot_z := -hd + 2.7
	var lot_w := (w - 1.6) if upgrade_level >= 3 else (w - 5.5)
	var lot_x := 0.0 if upgrade_level >= 3 else -1.5
	mb.add_flat_quad(Vector2(lot_x, lot_z), Vector2(lot_w, 4.8), 0.020, Color(0.28, 0.29, 0.32))
	var stripe_count := 11 if upgrade_level >= 3 else 8
	for i in range(stripe_count):
		var sx := -8.8 + float(i) * 1.65
		mb.add_flat_quad(Vector2(sx, lot_z - 0.9), Vector2(0.12, 1.6), 0.024, Color(0.90, 0.90, 0.88))

	# Ground helipad on Lv.1 & Lv.2 (moves to elevated rooftop pad on Lv.3)
	if upgrade_level < 3:
		var heli_pos := Vector2(hw - 3.4, -hd + 3.4)
		_add_helipad_marking(mb, heli_pos, 2.6, 0.024)

	var wall_col := Color(0.94, 0.95, 0.96)
	var trim_col := Color(0.97, 0.97, 0.98)
	var glass_col := Color(0.38, 0.64, 0.84)
	var curtain_glass := Color(0.36, 0.66, 0.86)
	var roof_col := Color(0.48, 0.58, 0.68)
	var red_col := Color(0.86, 0.20, 0.20)

	if upgrade_level == 1:
		mb.add_parapet_box(Vector3(0.0, 0.0, 1.4), Vector3(11.0, 5.4, 6.8), wall_col, roof_col, trim_col, 0.26, 0.22, 0.10)
		mb.add_window_grid(Vector3(0.0, 0.0, 1.4), Vector3(11.0, 5.4, 6.8), 2, 1.95, 1.15, 1.05, 1.65, 0.55, glass_col, trim_col, true, 15)
		mb.add_parapet_box(Vector3(-7.4, 0.0, 1.8), Vector3(4.6, 3.8, 5.6), wall_col.darkened(0.03), roof_col, trim_col, 0.22, 0.20, 0.10)
		mb.add_window_grid(Vector3(-7.4, 0.0, 1.8), Vector3(4.6, 3.8, 5.6), 2, 1.75, 0.95, 0.88, 0.75, 0.45, glass_col, trim_col, false, 7)
		mb.add_parapet_box(Vector3(7.4, 0.0, 1.8), Vector3(4.6, 3.8, 5.6), wall_col.darkened(0.03), roof_col, trim_col, 0.22, 0.20, 0.10)
		mb.add_window_grid(Vector3(7.4, 0.0, 1.8), Vector3(4.6, 3.8, 5.6), 2, 1.75, 0.95, 0.88, 0.75, 0.45, glass_col, trim_col, false, 11)

		# Rooftop medical cross + red emergency entrance canopy with columns
		var cross_y := 5.46
		mb.add_flat_quad(Vector2(0.0, 1.4), Vector2(3.2, 1.0), cross_y, red_col)
		mb.add_flat_quad(Vector2(0.0, 1.4), Vector2(1.0, 3.2), cross_y, red_col)
		mb.add_box(Vector3(0.0, 1.95, -2.5), Vector3(4.4, 0.36, 2.2), red_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(-1.85, 0.98, -3.3), Vector3(0.28, 1.95, 0.28), trim_col, 0.08)
		mb.add_box(Vector3(1.85, 0.98, -3.3), Vector3(0.28, 1.95, 0.28), trim_col, 0.08)
		mb.add_front_door(Vector3(0.0, 0.02, -2.0), Vector3(0.0, 0.0, -1.0), 1.45, 1.65, Color(0.28, 0.44, 0.58), glass_col, trim_col)
	elif upgrade_level == 2:
		# Medical Center: Ground stone podium + glossy 3-story curtain-wall inpatient tower + framed wings
		mb.add_parapet_box(Vector3(0.0, 0.0, 1.4), Vector3(11.6, 2.3, 7.3), wall_col, roof_col, trim_col, 0.16, 0.18, 0.10)
		mb.add_curtain_wall_tier(Vector3(0.0, 2.3, 1.4), Vector3(11.3, 5.9, 7.0), curtain_glass, trim_col, 3, 1.25, 0.38, 1, true)

		mb.add_parapet_box(Vector3(-7.6, 0.0, 1.6), Vector3(5.0, 5.4, 6.0), wall_col.darkened(0.03), roof_col, trim_col, 0.24, 0.20, 0.10)
		mb.add_window_grid(Vector3(-7.6, 0.0, 1.6), Vector3(5.0, 5.4, 6.0), 2, 1.7, 1.0, 1.0, 1.25, 0.55, glass_col, trim_col, false, 7)
		mb.add_parapet_box(Vector3(7.6, 0.0, 1.6), Vector3(5.0, 5.4, 6.0), wall_col.darkened(0.03), roof_col, trim_col, 0.24, 0.20, 0.10)
		mb.add_window_grid(Vector3(7.6, 0.0, 1.6), Vector3(5.0, 5.4, 6.0), 2, 1.7, 1.0, 1.0, 1.25, 0.55, glass_col, trim_col, false, 11)

		# Mechanical penthouse + prominent rooftop red cross
		mb.add_parapet_box(Vector3(0.0, 8.2, 2.2), Vector3(6.8, 1.15, 4.2), wall_col.darkened(0.03), roof_col.darkened(0.06), trim_col, 0.20, 0.18, 0.06)
		var cross_y := 9.40
		mb.add_flat_quad(Vector2(0.0, 2.2), Vector2(3.6, 1.1), cross_y, red_col)
		mb.add_flat_quad(Vector2(0.0, 2.2), Vector2(1.1, 3.6), cross_y, red_col)

		# Covered ambulance portico + glass entry doors
		mb.add_box(Vector3(0.0, 2.15, -2.8), Vector3(5.8, 0.42, 2.6), red_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(-2.45, 1.08, -3.75), Vector3(0.32, 2.15, 0.32), trim_col, 0.08)
		mb.add_box(Vector3(2.45, 1.08, -3.75), Vector3(0.32, 2.15, 0.32), trim_col, 0.08)
		mb.add_front_door(Vector3(0.0, 0.02, -2.25), Vector3(0.0, 0.0, -1.0), 1.65, 1.75, Color(0.28, 0.44, 0.58), glass_col, trim_col)
	else:
		# Metro General: Landmark 5-story curtain-wall medical tower + framed wings + glass skybridges + rooftop helipad
		mb.add_parapet_box(Vector3(-0.6, 0.0, 1.4), Vector3(11.0, 2.4, 7.8), wall_col, roof_col, trim_col, 0.16, 0.20, 0.10)
		mb.add_curtain_wall_tier(Vector3(-0.6, 2.4, 1.4), Vector3(10.6, 9.4, 7.4), curtain_glass, trim_col, 4, 1.22, 0.42, 1, true)

		# Upper crown & landmark cross
		mb.add_parapet_box(Vector3(-0.6, 11.8, 1.6), Vector3(7.2, 1.65, 5.2), wall_col.lightened(0.02), roof_col.darkened(0.08), trim_col, 0.26, 0.22, 0.06)
		var cross_y := 13.50
		mb.add_flat_quad(Vector2(-0.6, 1.6), Vector2(4.0, 1.25), cross_y, red_col)
		mb.add_flat_quad(Vector2(-0.6, 1.6), Vector2(1.25, 4.0), cross_y, red_col)

		# West clinical tower (curtain-wall upper over white base)
		mb.add_parapet_box(Vector3(-8.2, 0.0, 1.6), Vector3(4.9, 2.2, 6.5), wall_col.darkened(0.02), roof_col, trim_col, 0.14, 0.16, 0.10)
		mb.add_curtain_wall_tier(Vector3(-8.2, 2.2, 1.6), Vector3(4.7, 5.2, 6.3), curtain_glass, trim_col, 2, 1.25, 0.30, 1, true)

		# East trauma wing + elevated rooftop helipad
		mb.add_parapet_box(Vector3(7.6, 0.0, 1.4), Vector3(6.3, 2.2, 6.9), wall_col.darkened(0.02), roof_col, trim_col, 0.14, 0.16, 0.10)
		mb.add_curtain_wall_tier(Vector3(7.6, 2.2, 1.4), Vector3(6.1, 5.2, 6.7), curtain_glass, trim_col, 2, 1.25, 0.30, 1, true)
		_add_helipad_marking(mb, Vector2(7.6, 1.4), 2.55, 7.46)

		# Glazed skybridges connecting center tower to wings
		for sbx: float in [-5.8, 4.6]:
			mb.add_box(Vector3(sbx, 4.05, 1.6), Vector3(1.8, 0.22, 2.3), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
			mb.add_box(Vector3(sbx, 5.35, 1.6), Vector3(1.8, 0.22, 2.3), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
			mb.add_box(Vector3(sbx, 4.70, 1.6), Vector3(1.75, 1.10, 2.18), glass_col.lightened(0.10), 0.04, ArchMeshBuilder.SurfaceKind.GLASS)

		# Grand emergency canopy + detailed 2-part parked ambulances
		mb.add_box(Vector3(-0.6, 2.35, -3.0), Vector3(7.4, 0.46, 2.8), red_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(-3.8, 1.18, -4.0), Vector3(0.36, 2.35, 0.36), trim_col, 0.08)
		mb.add_box(Vector3(2.6, 1.18, -4.0), Vector3(0.36, 2.35, 0.36), trim_col, 0.08)
		mb.add_front_door(Vector3(-0.6, 0.02, -2.5), Vector3(0.0, 0.0, -1.0), 1.85, 1.85, Color(0.28, 0.44, 0.58), glass_col, trim_col)
		for ax: float in [-2.2, 0.8]:
			_add_parked_vehicle(mb, Vector3(ax, 0.02, -3.55), Vector3(1.16, 0.98, 2.15), Color(0.95, 0.95, 0.95), red_col, glass_col, red_col)

	local_trees.append(Vector3(-hw + 1.5, 0.0, hd - 1.4))
	local_trees.append(Vector3(hw - 1.5, 0.0, hd - 1.4))


# --- 4. POLICE STATION (16 x 14; Lv.1 Station -> Lv.2 Precinct -> Lv.3 Headquarters) ---
static func _build_police_station(mb: ArchMeshBuilder, size: Vector2, local_trees: Array[Vector3], upgrade_level: int = 1) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.76, 0.75, 0.72))

	var lot_z := -hd + 2.5
	mb.add_flat_quad(Vector2(0.0, lot_z), Vector2(w - 1.0, 4.4), 0.020, Color(0.28, 0.29, 0.32))
	var cruiser_count := 3 if upgrade_level == 1 else (4 if upgrade_level == 2 else 5)
	var cruiser_glass := Color(0.34, 0.54, 0.74)
	for i in range(6):
		var sx := -4.2 + float(i) * 1.65
		mb.add_flat_quad(Vector2(sx, lot_z - 0.8), Vector2(0.11, 1.5), 0.024, Color(0.88, 0.88, 0.86))
		if i < cruiser_count:
			_add_parked_vehicle(mb, Vector3(sx, 0.02, lot_z - 0.8), Vector3(0.94, 0.62, 1.66), Color(0.18, 0.28, 0.48), Color(0.93, 0.95, 0.97), cruiser_glass, Color(0.24, 0.56, 0.96))

	var wall_col := Color(0.86, 0.88, 0.91)
	var trim_col := Color(0.95, 0.96, 0.97)
	var roof_col := Color(0.26, 0.40, 0.64)
	var blue_accent := Color(0.20, 0.44, 0.80)
	var glass_col := Color(0.34, 0.56, 0.78)

	if upgrade_level == 1:
		mb.add_parapet_box(Vector3(0.0, 0.0, 1.6), Vector3(11.6, 3.4, 6.2), wall_col, roof_col, trim_col, 0.24, 0.20, 0.10)
		mb.add_window_grid(Vector3(0.0, 0.0, 1.6), Vector3(11.6, 3.4, 6.2), 1, 2.0, 1.15, 1.15, 1.15, 0.55, glass_col, trim_col, true, 15)
		mb.add_parapet_box(Vector3(-1.8, 3.4, 1.8), Vector3(5.4, 1.45, 4.2), wall_col.lightened(0.04), roof_col.lightened(0.06), trim_col, 0.18, 0.16, 0.06)
		mb.add_box(Vector3(0.0, 1.85, -1.9), Vector3(3.8, 0.34, 1.45), blue_accent, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_front_door(Vector3(0.0, 0.02, -1.5), Vector3(0.0, 0.0, -1.0), 1.25, 1.55, Color(0.22, 0.34, 0.52), glass_col, trim_col)
		mb.add_tapered_cylinder(Vector3(3.6, 3.4, 2.2), 0.16, 0.07, 3.4, Color(0.68, 0.71, 0.75), Color(0.88, 0.25, 0.25), 8)
	elif upgrade_level == 2:
		# Police Precinct: 2-story framed civic block + blue frieze + dispatch penthouse + twin comms masts
		mb.add_parapet_box(Vector3(0.0, 0.0, 1.6), Vector3(12.2, 5.6, 6.6), wall_col, roof_col, trim_col, 0.24, 0.20, 0.10)
		mb.add_window_grid(Vector3(0.0, 0.0, 1.6), Vector3(12.2, 5.6, 6.6), 2, 1.95, 1.12, 1.05, 1.10, 0.65, glass_col, trim_col, true, 15)
		mb.add_box(Vector3(0.0, 5.28, 1.6), Vector3(12.38, 0.32, 6.78), blue_accent, 0.05)
		mb.add_parapet_box(Vector3(-1.4, 5.6, 1.8), Vector3(6.4, 1.95, 4.6), wall_col.lightened(0.04), roof_col.lightened(0.06), trim_col, 0.20, 0.18, 0.06)
		mb.add_window_grid(Vector3(-1.4, 5.6, 1.8), Vector3(6.4, 1.95, 4.6), 1, 1.8, 0.95, 0.75, 0.55, 0.40, glass_col, trim_col, false, 15)
		mb.add_box(Vector3(0.0, 2.05, -2.1), Vector3(4.8, 0.40, 1.65), blue_accent, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(-2.05, 1.02, -2.7), Vector3(0.28, 2.05, 0.28), trim_col, 0.08)
		mb.add_box(Vector3(2.05, 1.02, -2.7), Vector3(0.28, 2.05, 0.28), trim_col, 0.08)
		mb.add_front_door(Vector3(0.0, 0.02, -1.7), Vector3(0.0, 0.0, -1.0), 1.45, 1.68, Color(0.20, 0.32, 0.50), glass_col, trim_col)
		mb.add_tapered_cylinder(Vector3(4.2, 5.6, 2.2), 0.18, 0.08, 4.2, Color(0.68, 0.71, 0.75), Color(0.24, 0.56, 0.96), 8)
		mb.add_tapered_cylinder(Vector3(2.8, 5.6, 3.4), 0.14, 0.06, 3.0, Color(0.68, 0.71, 0.75), Color(0.86, 0.25, 0.25), 8)
	else:
		# Police Headquarters: Limestone civic podium + 3-story curtain-wall HQ shaft + command crown & badge disc
		mb.add_parapet_box(Vector3(0.0, 0.0, 1.6), Vector3(12.8, 2.4, 7.0), wall_col, roof_col, trim_col, 0.16, 0.18, 0.10)
		mb.add_curtain_wall_tier(Vector3(0.0, 2.4, 1.6), Vector3(12.4, 5.8, 6.6), Color(0.28, 0.52, 0.78), trim_col, 3, 1.24, 0.38, 1, true)
		mb.add_box(Vector3(0.0, 7.95, 1.6), Vector3(12.70, 0.34, 6.90), blue_accent, 0.05)

		# Stepped command tower & rooftop blue/gold emblem pad
		mb.add_parapet_box(Vector3(-1.2, 8.2, 1.8), Vector3(7.6, 2.25, 4.8), wall_col.lightened(0.04), roof_col.darkened(0.06), trim_col, 0.22, 0.18, 0.06)
		mb.add_window_grid(Vector3(-1.2, 8.2, 1.8), Vector3(7.6, 2.25, 4.8), 1, 1.8, 1.0, 0.92, 0.65, 0.45, glass_col, trim_col, false, 15)
		mb.add_disc_xz(Vector2(-1.2, 1.8), 1.6, 10.50, blue_accent, 16)
		mb.add_disc_xz(Vector2(-1.2, 1.8), 0.95, 10.53, Color(0.92, 0.80, 0.26), 16)

		# Grand blue entrance portico & twin radio masts
		mb.add_box(Vector3(0.0, 2.25, -2.25), Vector3(5.8, 0.44, 1.85), blue_accent, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(-2.5, 1.12, -2.95), Vector3(0.32, 2.25, 0.32), trim_col, 0.08)
		mb.add_box(Vector3(2.5, 1.12, -2.95), Vector3(0.32, 2.25, 0.32), trim_col, 0.08)
		mb.add_front_door(Vector3(0.0, 0.02, -1.9), Vector3(0.0, 0.0, -1.0), 1.65, 1.80, Color(0.20, 0.32, 0.50), glass_col, trim_col)
		mb.add_tapered_cylinder(Vector3(4.6, 8.2, 1.0), 0.18, 0.08, 4.6, Color(0.68, 0.72, 0.76), Color(0.24, 0.56, 0.96), 8)
		mb.add_tapered_cylinder(Vector3(4.6, 8.2, 3.2), 0.14, 0.06, 3.6, Color(0.68, 0.72, 0.76), Color(0.86, 0.24, 0.24), 8)

	local_trees.append(Vector3(-hw + 1.4, 0.0, hd - 1.4))
	local_trees.append(Vector3(hw - 1.4, 0.0, hd - 1.4))


# --- 5. FIRE STATION (16 x 14; Lv.1 Station -> Lv.2 Firehouse Annex -> Lv.3 Fire Headquarters) ---
static func _build_fire_station(mb: ArchMeshBuilder, size: Vector2, upgrade_level: int = 1) -> void:
	var w := size.x
	var d := size.y
	var hd := d * 0.5

	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.76, 0.74, 0.70))

	var apron_z := -hd + 2.6
	mb.add_flat_quad(Vector2(0.0, apron_z), Vector2(w - 1.0, 4.8), 0.020, Color(0.29, 0.30, 0.32))

	var brick_col := Color(0.76, 0.30, 0.24)
	var trim_col := Color(0.93, 0.91, 0.86)
	var door_col := Color(0.84, 0.83, 0.79)
	var roof_col := Color(0.27, 0.30, 0.34)
	var glass_col := Color(0.36, 0.56, 0.74)

	var bay_count := 3 if upgrade_level == 1 else 4
	var bay_start := -3.4 if bay_count == 3 else -4.6
	var bay_step := 2.6 if bay_count == 3 else 2.25
	var bay_w := 1.8 if bay_count == 3 else 1.55

	for i in range(bay_count):
		var bay_x := bay_start + float(i) * bay_step
		mb.add_flat_quad(Vector2(bay_x, apron_z + 0.6), Vector2(bay_w - 0.1, 3.2), 0.024, Color(0.88, 0.74, 0.26))

	if upgrade_level == 1:
		mb.add_box(Vector3(-0.8, 1.9, 1.6), Vector3(10.4, 3.8, 6.2), brick_col, 0.10)
		mb.add_gable_roof(Vector3(-0.8, 3.8, 1.6), Vector3(11.0, 1.50, 6.8), roof_col, true, trim_col, false, brick_col)
		mb.add_window_grid(Vector3(-0.8, 0.0, 1.6), Vector3(10.4, 3.8, 6.2), 1, 2.2, 1.05, 1.15, 1.4, 0.6, glass_col, trim_col, true, 14)

		for i in range(bay_count):
			var bay_x := bay_start + float(i) * bay_step
			mb.add_garage_door(Vector3(bay_x, 0.02, -1.50), Vector3(0.0, 0.0, -1.0), bay_w, 2.55, door_col, trim_col)

		mb.add_box(Vector3(5.6, 3.3, 2.0), Vector3(2.6, 6.6, 2.8), brick_col.darkened(0.05), 0.10)
		mb.add_window_grid(Vector3(5.6, 0.0, 2.0), Vector3(2.6, 6.6, 2.8), 2, 1.5, 0.85, 0.95, 2.0, 0.7, glass_col, trim_col, false, 15)
		mb.add_hip_roof(Vector3(5.6, 6.6, 2.0), Vector3(3.05, 1.05, 3.25), roof_col, trim_col, false)
	elif upgrade_level == 2:
		# Firehouse Annex: 2-story 4-bay brick hall + upper framed windows + 8.6m hose tower
		mb.add_box(Vector3(-1.2, 3.0, 1.6), Vector3(11.2, 6.0, 6.6), brick_col, 0.10)
		mb.add_box(Vector3(-1.2, 3.25, 1.6), Vector3(11.44, 0.26, 6.84), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_window_grid(Vector3(-1.2, 3.35, 1.6), Vector3(11.2, 2.65, 6.6), 1, 1.85, 1.02, 1.10, 0.55, 0.55, glass_col, trim_col, false, 15)
		mb.add_gable_roof(Vector3(-1.2, 6.0, 1.6), Vector3(11.8, 1.60, 7.2), roof_col, true, trim_col, false, brick_col)

		for i in range(bay_count):
			var bay_x := bay_start + float(i) * bay_step
			mb.add_garage_door(Vector3(bay_x, 0.02, -1.70), Vector3(0.0, 0.0, -1.0), bay_w, 2.55, door_col, trim_col)

		mb.add_box(Vector3(5.8, 4.3, 2.0), Vector3(2.8, 8.6, 3.0), brick_col.darkened(0.05), 0.10)
		mb.add_box(Vector3(5.8, 8.45, 2.0), Vector3(3.04, 0.30, 3.24), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_window_grid(Vector3(5.8, 0.0, 2.0), Vector3(2.8, 8.6, 3.0), 3, 1.6, 0.90, 0.95, 1.8, 0.7, glass_col, trim_col, false, 15)
		mb.add_hip_roof(Vector3(5.8, 8.6, 2.0), Vector3(3.25, 1.15, 3.45), roof_col, trim_col, false)
		mb.add_tapered_cylinder(Vector3(5.8, 9.72, 2.0), 0.13, 0.06, 2.2, Color(0.70, 0.72, 0.76), Color(0.92, 0.24, 0.20), 8)
	else:
		# Fire Headquarters: 3-story brick & limestone command block + stepped deck + 10.8m watch tower w/ glazed lookout
		mb.add_parapet_box(Vector3(-1.2, 0.0, 1.6), Vector3(11.4, 8.4, 6.8), brick_col, roof_col, trim_col, 0.28, 0.22, 0.10)
		mb.add_box(Vector3(-1.2, 3.15, 1.6), Vector3(11.64, 0.28, 7.04), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(-1.2, 5.75, 1.6), Vector3(11.60, 0.22, 7.00), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_window_grid(Vector3(-1.2, 3.25, 1.6), Vector3(11.4, 5.15, 6.8), 2, 1.85, 1.05, 1.05, 0.45, 0.45, glass_col, trim_col, false, 15)

		# Stepped limestone command deck on roof
		mb.add_parapet_box(Vector3(-1.6, 8.4, 1.8), Vector3(6.8, 1.95, 4.4), trim_col.darkened(0.04), roof_col.lightened(0.06), trim_col, 0.20, 0.18, 0.06)
		mb.add_window_grid(Vector3(-1.6, 8.4, 1.8), Vector3(6.8, 1.95, 4.4), 1, 1.75, 1.05, 0.82, 0.55, 0.35, glass_col, trim_col, false, 15)

		for i in range(bay_count):
			var bay_x := bay_start + float(i) * bay_step
			mb.add_garage_door(Vector3(bay_x, 0.02, -1.80), Vector3(0.0, 0.0, -1.0), bay_w, 2.55, door_col, trim_col)

		# Landmark 10.8m hose & watch tower with glossy 360-degree glass lookout level + spire
		mb.add_box(Vector3(5.8, 4.4, 2.0), Vector3(3.0, 8.8, 3.2), brick_col.darkened(0.05), 0.10)
		mb.add_window_grid(Vector3(5.8, 0.0, 2.0), Vector3(3.0, 8.8, 3.2), 3, 1.6, 0.90, 0.90, 1.8, 0.6, glass_col, trim_col, false, 15)
		mb.add_box(Vector3(5.8, 8.85, 2.0), Vector3(3.26, 0.28, 3.46), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(5.8, 9.75, 2.0), Vector3(2.90, 1.55, 3.10), glass_col.lightened(0.08), 0.05, ArchMeshBuilder.SurfaceKind.GLASS)
		for sx: float in [-1.36, 1.36]:
			for sz: float in [-1.46, 1.46]:
				mb.add_box(Vector3(5.8 + sx, 9.75, 2.0 + sz), Vector3(0.24, 1.60, 0.24), trim_col, 0.04)
		mb.add_box(Vector3(5.8, 10.65, 2.0), Vector3(3.30, 0.30, 3.50), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_hip_roof(Vector3(5.8, 10.8, 2.0), Vector3(3.45, 1.25, 3.65), roof_col, trim_col, false)
		mb.add_tapered_cylinder(Vector3(5.8, 12.02, 2.0), 0.15, 0.06, 2.4, Color(0.72, 0.74, 0.78), Color(0.95, 0.32, 0.20), 8)


# --- 6. SCHOOL (22 x 18; Lv.1 School -> Lv.2 High School -> Lv.3 City Academy) ---
static func _build_school(mb: ArchMeshBuilder, size: Vector2, local_trees: Array[Vector3], upgrade_level: int = 1) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.77, 0.75, 0.71))
	mb.add_flat_quad(Vector2(0.0, hd - 3.6), Vector2(w - 2.4, 6.2), 0.019, Color(0.39, 0.58, 0.26))
	mb.add_flat_quad(Vector2(0.0, hd - 3.6), Vector2(0.14, 5.4), 0.023, Color(0.90, 0.90, 0.88))

	# Athletic yard lines & bleachers on upgraded campuses
	if upgrade_level >= 2:
		mb.add_flat_quad(Vector2(0.0, hd - 3.6), Vector2(w - 4.0, 0.14), 0.023, Color(0.90, 0.90, 0.88))
		mb.add_flat_quad(Vector2(-5.5, hd - 3.6), Vector2(0.14, 5.4), 0.023, Color(0.90, 0.90, 0.88))
		mb.add_flat_quad(Vector2(5.5, hd - 3.6), Vector2(0.14, 5.4), 0.023, Color(0.90, 0.90, 0.88))
	if upgrade_level >= 3:
		mb.add_box(Vector3(0.0, 0.45, hd - 0.9), Vector3(10.0, 0.9, 1.1), Color(0.72, 0.73, 0.74), 0.08)
		mb.add_box(Vector3(0.0, 0.95, hd - 0.65), Vector3(10.0, 0.45, 0.6), Color(0.80, 0.81, 0.82), 0.06)

	var lot_z := -hd + 2.0
	mb.add_flat_quad(Vector2(0.0, lot_z), Vector2(w - 1.4, 3.4), 0.020, Color(0.29, 0.30, 0.32))
	for i in range(8):
		var sx := -6.5 + float(i) * 1.85
		mb.add_flat_quad(Vector2(sx, lot_z - 0.6), Vector2(0.11, 1.3), 0.024, Color(0.88, 0.88, 0.86))

	var wall_col := Color(0.89, 0.83, 0.73)
	var roof_col := Color(0.76, 0.37, 0.24)
	var trim_col := Color(0.95, 0.93, 0.88)
	var glass_col := Color(0.38, 0.58, 0.76)

	if upgrade_level == 1:
		mb.add_box(Vector3(0.0, 1.7, -1.2), Vector3(16.4, 3.4, 3.8), wall_col, 0.10)
		mb.add_gable_roof(Vector3(0.0, 3.4, -1.2), Vector3(17.0, 1.30, 4.4), roof_col, true, trim_col, false, wall_col)
		mb.add_window_grid(Vector3(0.0, 0.0, -1.2), Vector3(16.4, 3.4, 3.8), 1, 2.0, 1.10, 1.15, 1.10, 0.55, glass_col, trim_col, false, 15)
		mb.add_front_door(Vector3(0.0, 0.02, -3.1), Vector3(0.0, 0.0, -1.0), 1.35, 1.65, Color(0.42, 0.28, 0.20), glass_col, trim_col)
		mb.add_box(Vector3(0.0, 2.15, -3.55), Vector3(3.0, 0.24, 1.0), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)

		for side: float in [-1.0, 1.0]:
			var wx := side * 6.4
			mb.add_box(Vector3(wx, 1.5, 1.9), Vector3(3.6, 3.0, 3.4), wall_col.darkened(0.04), 0.10)
			mb.add_window_grid(Vector3(wx, 0.0, 1.9), Vector3(3.6, 3.0, 3.4), 1, 1.65, 0.90, 1.05, 0.95, 0.45, glass_col, trim_col, false, 14)
			mb.add_gable_roof(Vector3(wx, 3.0, 1.9), Vector3(4.1, 1.10, 3.9), roof_col.darkened(0.06), false, trim_col, false, wall_col.darkened(0.04))
	elif upgrade_level == 2:
		# High School: 2-story framed academic hall + 2-story wings + glazed bell cupola
		mb.add_box(Vector3(0.0, 2.8, -1.2), Vector3(17.2, 5.6, 4.2), wall_col, 0.10)
		mb.add_box(Vector3(0.0, 2.85, -1.2), Vector3(17.44, 0.24, 4.44), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_window_grid(Vector3(0.0, 0.0, -1.2), Vector3(17.2, 5.6, 4.2), 2, 1.95, 1.08, 1.05, 0.90, 0.55, glass_col, trim_col, false, 15)
		mb.add_gable_roof(Vector3(0.0, 5.6, -1.2), Vector3(17.8, 1.50, 4.8), roof_col, true, trim_col, false, wall_col)
		mb.add_front_door(Vector3(0.0, 0.02, -3.3), Vector3(0.0, 0.0, -1.0), 1.55, 1.75, Color(0.42, 0.28, 0.20), glass_col, trim_col)
		mb.add_box(Vector3(0.0, 2.30, -3.8), Vector3(3.6, 0.28, 1.2), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)

		# Central bell cupola with glazed lantern windows
		mb.add_box(Vector3(0.0, 7.1, -1.2), Vector3(2.2, 1.65, 2.2), trim_col, 0.06)
		mb.add_window_grid(Vector3(0.0, 6.4, -1.2), Vector3(2.2, 1.4, 2.2), 1, 1.4, 0.72, 0.68, 0.32, 0.30, glass_col, trim_col, false, 15)
		mb.add_cone(Vector3(0.0, 7.92, -1.2), 1.60, 1.38, roof_col.darkened(0.10), 4)

		for side: float in [-1.0, 1.0]:
			var wx := side * 6.6
			mb.add_box(Vector3(wx, 2.4, 2.0), Vector3(4.0, 4.8, 3.8), wall_col.darkened(0.04), 0.10)
			mb.add_window_grid(Vector3(wx, 0.0, 2.0), Vector3(4.0, 4.8, 3.8), 2, 1.65, 0.92, 0.95, 0.80, 0.45, glass_col, trim_col, false, 14)
			mb.add_gable_roof(Vector3(wx, 4.8, 2.0), Vector3(4.5, 1.25, 4.3), roof_col.darkened(0.06), false, trim_col, false, wall_col.darkened(0.04))
	else:
		# City Academy: 3-story collegiate brick main hall + clock tower + modern skylight wings
		var brick_acad := Color(0.78, 0.45, 0.34)
		var slate_roof := Color(0.28, 0.37, 0.48)
		mb.add_box(Vector3(0.0, 4.0, -1.2), Vector3(17.6, 8.0, 4.6), brick_acad, 0.10)
		mb.add_box(Vector3(0.0, 2.75, -1.2), Vector3(17.84, 0.26, 4.84), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_box(Vector3(0.0, 5.40, -1.2), Vector3(17.84, 0.26, 4.84), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
		mb.add_window_grid(Vector3(0.0, 0.0, -1.2), Vector3(17.6, 8.0, 4.6), 3, 1.90, 1.05, 1.05, 0.85, 0.55, glass_col, trim_col, false, 15)
		mb.add_gable_roof(Vector3(0.0, 8.0, -1.2), Vector3(18.2, 1.65, 5.2), slate_roof, true, trim_col, false, brick_acad)
		mb.add_front_door(Vector3(0.0, 0.02, -3.5), Vector3(0.0, 0.0, -1.0), 1.70, 1.85, Color(0.32, 0.24, 0.20), glass_col, trim_col)
		mb.add_box(Vector3(0.0, 2.45, -4.05), Vector3(4.2, 0.30, 1.3), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)

		# Landmark collegiate clock tower with framed clock faces (front & back)
		mb.add_box(Vector3(0.0, 9.6, -1.2), Vector3(2.85, 3.05, 2.85), trim_col, 0.06)
		for z_face: float in [-2.65, 0.25]:
			mb.add_box(Vector3(0.0, 10.1, z_face), Vector3(1.22, 1.22, 0.09), Color(0.22, 0.25, 0.30))
			mb.add_box(Vector3(0.0, 10.1, z_face + (-0.03 if z_face < -1.2 else 0.03)), Vector3(0.96, 0.96, 0.06), Color(0.96, 0.95, 0.90))
		mb.add_cone(Vector3(0.0, 11.12, -1.2), 2.02, 2.15, slate_roof.darkened(0.08), 4)

		# 2-story science & library wings with glossy GLASS rooftop skylight arrays
		for side: float in [-1.0, 1.0]:
			var wx := side * 6.7
			mb.add_parapet_box(Vector3(wx, 0.0, 2.1), Vector3(4.2, 5.8, 4.2), brick_acad.darkened(0.04), slate_roof, trim_col, 0.24, 0.18, 0.10)
			mb.add_window_grid(Vector3(wx, 0.0, 2.1), Vector3(4.2, 5.8, 4.2), 2, 1.65, 0.92, 1.00, 1.05, 0.55, glass_col, trim_col, false, 14)
			mb.add_flat_quad(Vector2(wx, 2.1), Vector2(2.7, 2.5), 5.88, glass_col.lightened(0.08), ArchMeshBuilder.SurfaceKind.GLASS)

	local_trees.append(Vector3(-hw + 1.3, 0.0, 0.5))
	local_trees.append(Vector3(hw - 1.3, 0.0, 0.5))


# --- 7. BUS STOP (5.0 x 2.5) ---
static func _build_bus_stop(mb: ArchMeshBuilder, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5

	# Concrete sidewalk pad + yellow curb loading zone along road front (-Z)
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.15, d - 0.15), 0.016, Color(0.80, 0.79, 0.76))
	mb.add_flat_quad(Vector2(0.0, -d * 0.5 + 0.22), Vector2(w - 0.25, 0.26), 0.022, Color(0.92, 0.74, 0.20))

	# Shelter posts, glossy GLASS rear/side windbreak panels, bench, and cantilevered amber canopy
	var frame_col := Color(0.24, 0.28, 0.34)
	var glass_col := Color(0.48, 0.74, 0.90)
	var shelter_w := w * 0.62
	var sh_x := -0.35
	var sh_z := 0.25

	mb.add_box(Vector3(sh_x - shelter_w * 0.46, 1.05, sh_z + 0.35), Vector3(0.11, 2.1, 0.11), frame_col, 0.06)
	mb.add_box(Vector3(sh_x + shelter_w * 0.46, 1.05, sh_z + 0.35), Vector3(0.11, 2.1, 0.11), frame_col, 0.06)
	mb.add_box(Vector3(sh_x - shelter_w * 0.46, 1.05, sh_z - 0.35), Vector3(0.09, 2.1, 0.09), frame_col, 0.06)
	mb.add_box(Vector3(sh_x + shelter_w * 0.46, 1.05, sh_z - 0.35), Vector3(0.09, 2.1, 0.09), frame_col, 0.06)

	# Glossy rear & side windbreak glass panels
	mb.add_box(Vector3(sh_x, 1.08, sh_z + 0.36), Vector3(shelter_w * 0.88, 1.55, 0.05), glass_col, 0.04, ArchMeshBuilder.SurfaceKind.GLASS)
	mb.add_box(Vector3(sh_x - shelter_w * 0.46, 1.08, sh_z), Vector3(0.05, 1.55, 0.66), glass_col, 0.04, ArchMeshBuilder.SurfaceKind.GLASS)

	# Warm timber bench + legs inside shelter
	mb.add_box(Vector3(sh_x, 0.44, sh_z + 0.12), Vector3(shelter_w * 0.78, 0.10, 0.36), Color(0.64, 0.42, 0.22), 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	for lx: float in [-shelter_w * 0.30, shelter_w * 0.30]:
		mb.add_box(Vector3(sh_x + lx, 0.22, sh_z + 0.12), Vector3(0.08, 0.40, 0.28), frame_col, 0.06)

	# Cantilevered canopy roof with crisp white trim band
	mb.add_box(Vector3(sh_x, 2.18, sh_z - 0.05), Vector3(shelter_w + 0.38, 0.14, 1.28), Color(0.90, 0.56, 0.18), 0.05, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(sh_x, 2.09, sh_z - 0.05), Vector3(shelter_w + 0.40, 0.05, 1.30), Color(0.95, 0.95, 0.93))

	# Transit sign pole on the right
	var pole_x := hw - 0.55
	mb.add_cylinder(Vector3(pole_x, 0.02, -0.35), 0.06, 2.48, frame_col, frame_col, 8)
	mb.add_box(Vector3(pole_x, 2.18, -0.35), Vector3(0.44, 0.54, 0.08), Color(0.20, 0.48, 0.86), 0.04)


# --- 8. BUS DEPOT (20 x 16) ---
static func _build_bus_depot(mb: ArchMeshBuilder, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Base concrete & asphalt turnaround yard
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.74, 0.73, 0.70))
	mb.add_flat_quad(Vector2(0.0, -1.6), Vector2(w - 1.2, d - 4.4), 0.020, Color(0.28, 0.29, 0.32))

	# Perimeter yard wall
	var fence_col := Color(0.48, 0.48, 0.46)
	mb.add_box(Vector3(0.0, 0.38, hd - 0.22), Vector3(w - 0.4, 0.76, 0.20), fence_col, 0.08)
	mb.add_box(Vector3(-hw + 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col, 0.08)
	mb.add_box(Vector3(hw - 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col, 0.08)

	# Maintenance garage bays along the rear (+Z) with overhanging eaves, clerestory windows, and framed garage doors
	var wall_col := Color(0.87, 0.86, 0.82)
	var trim_col := Color(0.95, 0.94, 0.91)
	var roof_col := Color(0.32, 0.46, 0.58)
	var glass_col := Color(0.38, 0.60, 0.78)
	var garage_w := 11.4
	var garage_d := 4.8
	var garage_x := -2.6
	var garage_z := hd - garage_d * 0.5 - 0.7
	mb.add_box(Vector3(garage_x, 1.85, garage_z), Vector3(garage_w, 3.7, garage_d), wall_col, 0.10)
	mb.add_gable_roof(Vector3(garage_x, 3.7, garage_z), Vector3(garage_w + 0.5, 1.00, garage_d + 0.5), roof_col, true, trim_col, false, wall_col)
	mb.add_window_grid(Vector3(garage_x, 0.0, garage_z), Vector3(garage_w, 3.7, garage_d), 1, 2.2, 1.2, 0.75, 2.6, 0.3, glass_col, trim_col, false, 15)

	# 3 framed garage bay doors + yellow apron guides
	for i in range(3):
		var bx := garage_x - 3.4 + float(i) * 3.4
		mb.add_garage_door(Vector3(bx, 0.02, garage_z - garage_d * 0.5), Vector3(0.0, 0.0, -1.0), 2.35, 2.45, Color(0.36, 0.40, 0.45), trim_col)
		mb.add_flat_quad(Vector2(bx, garage_z - garage_d * 0.5 - 1.4), Vector2(2.1, 2.4), 0.024, Color(0.88, 0.72, 0.22))

	# Dispatch office wing on the right (+X) with parapet roof & framed windows
	mb.add_parapet_box(Vector3(6.2, 0.0, garage_z + 0.3), Vector3(4.6, 2.9, 4.0), Color(0.90, 0.88, 0.82), Color(0.86, 0.54, 0.18), trim_col, 0.22, 0.18, 0.10)
	mb.add_window_grid(Vector3(6.2, 0.0, garage_z + 0.3), Vector3(4.6, 2.9, 4.0), 1, 1.65, 0.95, 1.05, 1.0, 0.5, glass_col, trim_col, true, 15)
	mb.add_front_door(Vector3(6.2, 0.02, garage_z + 0.3 - 2.0), Vector3(0.0, 0.0, -1.0), 1.05, 1.55, Color(0.32, 0.38, 0.46), glass_col, trim_col)

	# Fueling island near front-right with twin canopy columns
	mb.add_flat_quad(Vector2(6.0, -3.6), Vector2(3.6, 1.6), 0.025, Color(0.68, 0.68, 0.66))
	mb.add_box(Vector3(5.2, 0.62, -3.6), Vector3(0.46, 1.22, 0.46), Color(0.86, 0.28, 0.22), 0.08)
	mb.add_box(Vector3(6.8, 0.62, -3.6), Vector3(0.46, 1.22, 0.46), Color(0.86, 0.28, 0.22), 0.08)
	mb.add_box(Vector3(4.55, 1.18, -3.6), Vector3(0.20, 2.35, 0.20), trim_col, 0.06)
	mb.add_box(Vector3(7.45, 1.18, -3.6), Vector3(0.20, 2.35, 0.20), trim_col, 0.06)
	mb.add_box(Vector3(6.0, 2.38, -3.6), Vector3(4.2, 0.24, 2.2), Color(0.88, 0.56, 0.18), 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)

	# Parked transit buses in staging lanes (-X front yard) with glossy GLASS windshields & white AC roofs
	var bus_colors: Array[Color] = [
		Color(0.90, 0.64, 0.18),
		Color(0.24, 0.52, 0.84),
		Color(0.90, 0.64, 0.18),
		Color(0.28, 0.68, 0.46),
	]
	for i in range(4):
		var lane_x := -7.2 + float(i) * 2.4
		mb.add_flat_quad(Vector2(lane_x, -3.2), Vector2(0.12, 4.2), 0.024, Color(0.88, 0.88, 0.86))
		var bus_col: Color = bus_colors[i]
		mb.add_box(Vector3(lane_x, 0.42, -3.1), Vector3(1.26, 0.68, 3.45), bus_col, 0.08)
		mb.add_box(Vector3(lane_x, 0.96, -3.1), Vector3(1.22, 0.44, 3.35), glass_col.lightened(0.06), 0.04, ArchMeshBuilder.SurfaceKind.GLASS)
		mb.add_box(Vector3(lane_x, 1.24, -3.1), Vector3(1.26, 0.14, 3.42), Color(0.94, 0.95, 0.96), 0.04)
		mb.add_box(Vector3(lane_x, 1.36, -3.2), Vector3(0.76, 0.12, 1.15), Color(0.82, 0.84, 0.86))


# --- 9. LIBRARY (16 x 14) ---
static func _build_library(mb: ArchMeshBuilder, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Stone terrace & manicured lawn borders
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.80, 0.78, 0.73))
	mb.add_flat_quad(Vector2(-hw + 1.6, 0.0), Vector2(2.6, d - 1.2), 0.018, Color(0.39, 0.58, 0.26))
	mb.add_flat_quad(Vector2(hw - 1.6, 0.0), Vector2(2.6, d - 1.2), 0.018, Color(0.39, 0.58, 0.26))

	# Front entrance walkway + tiered stone steps (-Z)
	mb.add_flat_quad(Vector2(0.0, -hd + 2.2), Vector2(3.6, 4.2), 0.022, Color(0.85, 0.83, 0.77))
	mb.add_box(Vector3(0.0, 0.09, -2.55), Vector3(5.0, 0.18, 1.8), Color(0.86, 0.84, 0.78), 0.06)
	mb.add_box(Vector3(0.0, 0.22, -2.25), Vector3(4.5, 0.16, 1.25), Color(0.90, 0.88, 0.82), 0.05)

	# Symmetrical limestone reading wings with parapet rims + tall framed reading-room windows
	var stone_col := Color(0.91, 0.88, 0.81)
	var roof_col := Color(0.36, 0.49, 0.64)
	var trim_col := Color(0.96, 0.95, 0.91)
	var glass_col := Color(0.38, 0.58, 0.76)

	mb.add_parapet_box(Vector3(0.0, 0.0, 1.2), Vector3(10.8, 3.7, 5.4), stone_col, roof_col, trim_col, 0.26, 0.22, 0.10)
	mb.add_window_grid(Vector3(0.0, 0.0, 1.2), Vector3(10.8, 3.7, 5.4), 1, 1.85, 0.96, 1.75, 0.95, 0.55, glass_col, trim_col, true, 15)
	# Tall flanking front windows beside portico
	for sx: float in [-3.7, 3.7]:
		mb.add_framed_window(Vector3(sx, 1.90, -1.50), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 1.15, 1.85, glass_col, trim_col, stone_col.darkened(0.14))

	# Elevated central reading hall clerestory with glossy GLASS clerestory windows
	mb.add_parapet_box(Vector3(0.0, 3.7, 1.2), Vector3(5.6, 1.45, 3.8), stone_col.lightened(0.04), roof_col.lightened(0.06), trim_col, 0.20, 0.18, 0.06)
	mb.add_window_grid(Vector3(0.0, 3.7, 1.2), Vector3(5.6, 1.45, 3.8), 1, 1.35, 0.82, 0.68, 0.34, 0.30, glass_col, trim_col, false, 15)

	# Classical entrance portico: grand door, 4 tapered columns with plinth bases, entablature & pediment gable
	mb.add_front_door(Vector3(0.0, 0.28, -1.50), Vector3(0.0, 0.0, -1.0), 1.55, 2.05, Color(0.36, 0.26, 0.18), glass_col, trim_col)
	mb.add_box(Vector3(0.0, 3.42, -1.95), Vector3(4.6, 0.34, 1.45), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_gable_roof(Vector3(0.0, 3.58, -1.95), Vector3(4.85, 0.92, 1.70), roof_col.darkened(0.05), true, trim_col, false, trim_col)
	for i in range(4):
		var cx := -1.68 + float(i) * 1.12
		mb.add_box(Vector3(cx, 0.38, -2.38), Vector3(0.42, 0.22, 0.42), trim_col.darkened(0.04), 0.04)
		mb.add_tapered_cylinder(Vector3(cx, 0.48, -2.38), 0.17, 0.14, 2.78, trim_col, trim_col, 12)

	local_trees.append(Vector3(-hw + 1.5, 0.0, -hd + 1.8))
	local_trees.append(Vector3(hw - 1.5, 0.0, -hd + 1.8))
	local_trees.append(Vector3(-hw + 1.5, 0.0, hd - 1.8))
	local_trees.append(Vector3(hw - 1.5, 0.0, hd - 1.8))


# --- 10. RECYCLING PLANT (20 x 16) ---
static func _build_recycling_plant(mb: ArchMeshBuilder, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Concrete pad + perimeter wall
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.75, 0.75, 0.72))
	var fence_col := Color(0.46, 0.52, 0.48)
	mb.add_box(Vector3(0.0, 0.38, hd - 0.22), Vector3(w - 0.4, 0.76, 0.20), fence_col, 0.08)
	mb.add_box(Vector3(-hw + 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col, 0.08)
	mb.add_box(Vector3(hw - 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col, 0.08)

	# Front truck drop-off apron (-Z)
	var apron_z := -hd + 2.5
	mb.add_flat_quad(Vector2(0.0, apron_z), Vector2(w - 1.2, 4.4), 0.020, Color(0.29, 0.31, 0.32))
	mb.add_flat_quad(Vector2(-3.2, apron_z + 0.8), Vector2(2.6, 2.0), 0.024, Color(0.32, 0.76, 0.48))
	mb.add_flat_quad(Vector2(0.2, apron_z + 0.8), Vector2(2.6, 2.0), 0.024, Color(0.28, 0.62, 0.88))

	# Main material recovery sorting hall (+Z) with overhanging green gable roof, clerestory windows & bay door
	var hall_col := Color(0.86, 0.88, 0.85)
	var trim_col := Color(0.95, 0.95, 0.93)
	var green_roof := Color(0.26, 0.60, 0.42)
	var glass_col := Color(0.38, 0.62, 0.78)
	mb.add_box(Vector3(-1.8, 2.1, 2.2), Vector3(11.2, 4.2, 5.6), hall_col, 0.10)
	mb.add_gable_roof(Vector3(-1.8, 4.2, 2.2), Vector3(11.8, 1.18, 6.2), green_roof, true, trim_col, false, hall_col)
	mb.add_window_grid(Vector3(-1.8, 0.0, 2.2), Vector3(11.2, 4.2, 5.6), 1, 2.1, 1.25, 0.85, 2.8, 0.35, glass_col, trim_col, false, 15)
	mb.add_garage_door(Vector3(0.6, 0.02, -0.60), Vector3(0.0, 0.0, -1.0), 2.6, 2.35, Color(0.34, 0.42, 0.38), trim_col)

	# Elevated intake hopper & inclined sorting conveyor truss on the front-left
	mb.add_box(Vector3(-5.2, 1.2, -1.6), Vector3(2.8, 2.4, 2.2), Color(0.28, 0.64, 0.46), 0.10)
	mb.add_strut(Vector3(-5.2, 2.0, -1.4), Vector3(-3.2, 2.75, 0.6), 0.65, Color(0.46, 0.50, 0.54))
	mb.add_strut(Vector3(-5.5, 0.02, -1.0), Vector3(-5.5, 2.0, -1.0), 0.16, Color(0.40, 0.44, 0.48))
	mb.add_strut(Vector3(-4.2, 0.02, -0.4), Vector3(-4.2, 2.3, -0.4), 0.16, Color(0.40, 0.44, 0.48))

	# Color-coded material storage bunkers + baled stacks on the right (+X)
	var bunker_colors: Array[Color] = [
		Color(0.24, 0.56, 0.86),
		Color(0.30, 0.72, 0.44),
		Color(0.86, 0.68, 0.24),
	]
	for i in range(3):
		var bz := -1.8 + float(i) * 3.2
		mb.add_box(Vector3(6.6, 0.85, bz), Vector3(3.4, 1.7, 2.5), Color(0.68, 0.69, 0.67), 0.08)
		mb.add_box(Vector3(6.35, 0.68, bz), Vector3(2.45, 1.25, 1.75), bunker_colors[i], 0.06)

	local_trees.append(Vector3(-hw + 1.2, 0.0, hd - 1.2))
	local_trees.append(Vector3(hw - 1.2, 0.0, hd - 1.2))


# --- 11. CARGO PORT (26 x 22; -Z on coast road, +Z pier over water) ---
static func _build_port(mb: ArchMeshBuilder, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hd := d * 0.5

	# Landside concrete terminal yard (-Z half)
	var land_d := d * 0.48
	var land_z := -hd + land_d * 0.5 + 0.1
	mb.add_flat_quad(Vector2(0.0, land_z), Vector2(w - 0.4, land_d), 0.018, Color(0.70, 0.69, 0.66))

	# Sea wall bulkhead along the shoreline (z = 0)
	mb.add_box(Vector3(0.0, 0.34, 0.0), Vector3(w - 0.3, 0.68, 0.85), Color(0.54, 0.55, 0.56), 0.10)

	# Main cargo pier extending out over water (+Z half)
	var pier_w := 11.0
	var pier_d := d * 0.50
	var pier_x := -3.5
	var pier_z := pier_d * 0.5
	mb.add_box(Vector3(pier_x, 0.28, pier_z), Vector3(pier_w, 0.56, pier_d - 0.3), Color(0.66, 0.64, 0.60), 0.10)

	# Pier pilings & golden mooring bollards
	var piling_col := Color(0.38, 0.30, 0.22)
	for side: float in [-1.0, 1.0]:
		var px := pier_x + side * (pier_w * 0.5 - 0.35)
		for k in range(4):
			var pz := 1.4 + float(k) * 2.6
			mb.add_cylinder(Vector3(px, 0.0, pz), 0.22, 0.96, piling_col, Color(0.90, 0.74, 0.22), 8)

	# Landside transit warehouse & harbor office with framed windows & bays
	var trim_col := Color(0.95, 0.95, 0.93)
	var glass_col := Color(0.36, 0.60, 0.80)
	var wh_wall := Color(0.85, 0.87, 0.89)
	mb.add_box(Vector3(-5.2, 1.75, -6.2), Vector3(10.6, 3.5, 4.8), wh_wall, 0.10)
	mb.add_gable_roof(Vector3(-5.2, 3.5, -6.2), Vector3(11.1, 1.00, 5.3), Color(0.24, 0.50, 0.70), true, trim_col, false, wh_wall)
	mb.add_window_grid(Vector3(-5.2, 0.0, -6.2), Vector3(10.6, 3.5, 4.8), 1, 2.2, 1.15, 0.75, 2.35, 0.30, glass_col, trim_col, false, 15)
	mb.add_garage_door(Vector3(-7.6, 0.02, -8.6), Vector3(0.0, 0.0, -1.0), 2.3, 2.1, Color(0.36, 0.42, 0.48), trim_col)
	mb.add_garage_door(Vector3(-2.8, 0.02, -8.6), Vector3(0.0, 0.0, -1.0), 2.3, 2.1, Color(0.36, 0.42, 0.48), trim_col)

	mb.add_parapet_box(Vector3(8.2, 0.0, -6.8), Vector3(4.8, 3.3, 3.6), Color(0.91, 0.90, 0.86), Color(0.26, 0.54, 0.74), trim_col, 0.22, 0.18, 0.10)
	mb.add_window_grid(Vector3(8.2, 0.0, -6.8), Vector3(4.8, 3.3, 3.6), 1, 1.6, 0.96, 1.15, 1.25, 0.50, glass_col, trim_col, false, 15)

	# Stacked shipping containers on yard
	var cont_colors: Array[Color] = [
		Color(0.82, 0.28, 0.24),
		Color(0.24, 0.50, 0.78),
		Color(0.28, 0.66, 0.44),
		Color(0.88, 0.64, 0.22),
	]
	for stack_i in range(3):
		var cx := 4.4 + float(stack_i) * 2.5
		mb.add_box(Vector3(cx, 0.55, -2.4), Vector3(1.8, 1.1, 3.8), cont_colors[stack_i % cont_colors.size()], 0.08)
		mb.add_box(Vector3(cx, 1.65, -2.4), Vector3(1.8, 1.1, 3.8), cont_colors[(stack_i + 1) % cont_colors.size()], 0.06)

	# Truss-braced Gantry Crane straddling the pier edge (uses 3D struts for open industrial silhouette)
	var crane_col := Color(0.92, 0.64, 0.16)
	var crane_dark := Color(0.76, 0.50, 0.12)
	var crane_z := 5.2
	for lx: float in [pier_x - 3.6, pier_x + 3.6]:
		mb.add_strut(Vector3(lx, 0.56, crane_z - 1.1), Vector3(lx, 5.65, crane_z - 0.35), 0.32, crane_col)
		mb.add_strut(Vector3(lx, 0.56, crane_z + 1.1), Vector3(lx, 5.65, crane_z + 0.35), 0.32, crane_col)
		mb.add_strut(Vector3(lx, 3.1, crane_z - 0.72), Vector3(lx, 3.1, crane_z + 0.72), 0.22, crane_dark)
	# Overhead boom girder + apex A-frame forestays
	mb.add_box(Vector3(pier_x + 1.8, 5.65, crane_z), Vector3(12.4, 0.52, 0.68), crane_col.lightened(0.05), 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_strut(Vector3(pier_x - 3.6, 5.85, crane_z), Vector3(pier_x - 0.2, 7.6, crane_z), 0.24, crane_col)
	mb.add_strut(Vector3(pier_x + 3.6, 5.85, crane_z), Vector3(pier_x - 0.2, 7.6, crane_z), 0.24, crane_col)
	mb.add_strut(Vector3(pier_x - 0.2, 7.6, crane_z), Vector3(pier_x + 7.2, 5.85, crane_z), 0.14, crane_dark)
	# Operator trolley cab with glossy GLASS front
	mb.add_box(Vector3(pier_x + 4.4, 4.92, crane_z), Vector3(1.15, 0.90, 1.10), Color(0.24, 0.29, 0.36), 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(pier_x + 4.95, 4.95, crane_z), Vector3(0.10, 0.55, 0.85), glass_col.lightened(0.08), 0.04, ArchMeshBuilder.SurfaceKind.GLASS)

	# Moored cargo vessel alongside the east side of the pier (+X, +Z) with glazed bridge
	var ship_x := pier_x + pier_w * 0.5 + 3.2
	var ship_z := 5.4
	mb.add_box(Vector3(ship_x, 0.55, ship_z), Vector3(3.6, 1.1, 9.6), Color(0.24, 0.29, 0.36), 0.10)
	mb.add_box(Vector3(ship_x, 1.12, ship_z), Vector3(3.72, 0.14, 9.72), Color(0.76, 0.24, 0.20))
	mb.add_box(Vector3(ship_x, 1.82, ship_z + 3.2), Vector3(3.0, 1.55, 2.0), Color(0.94, 0.94, 0.92), 0.06)
	mb.add_box(Vector3(ship_x, 2.28, ship_z + 2.22), Vector3(2.4, 0.45, 0.12), glass_col.lightened(0.06), 0.04, ArchMeshBuilder.SurfaceKind.GLASS)
	mb.add_box(Vector3(ship_x, 1.52, ship_z - 1.0), Vector3(2.4, 0.95, 4.6), Color(0.80, 0.30, 0.22), 0.06)
	mb.add_box(Vector3(ship_x, 2.42, ship_z - 1.2), Vector3(2.2, 0.85, 3.2), Color(0.24, 0.52, 0.78), 0.05)


# --- 12. REGIONAL AIRPORT (44 x 28) ---
static func _build_airport(mb: ArchMeshBuilder, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Grass airfield ground + perimeter security fence
	mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.40, 0.58, 0.27))
	var fence_col := Color(0.50, 0.51, 0.50)
	mb.add_box(Vector3(0.0, 0.35, hd - 0.22), Vector3(w - 0.4, 0.70, 0.18), fence_col, 0.08)
	mb.add_box(Vector3(-hw + 0.22, 0.35, 0.0), Vector3(0.18, 0.70, d - 0.4), fence_col, 0.08)
	mb.add_box(Vector3(hw - 0.22, 0.35, 0.0), Vector3(0.18, 0.70, d - 0.4), fence_col, 0.08)

	# Roadside drop-off & parking apron (-Z)
	var drop_z := -hd + 2.2
	mb.add_flat_quad(Vector2(-4.0, drop_z), Vector2(24.0, 3.8), 0.020, Color(0.28, 0.29, 0.32))
	for i in range(10):
		var sx := -13.5 + float(i) * 1.8
		mb.add_flat_quad(Vector2(sx, drop_z - 0.7), Vector2(0.12, 1.4), 0.024, Color(0.88, 0.88, 0.86))

	# Modern Airport Terminal Concourse: glossy curtain-wall concourse + stepped clerestory + glazed jetway
	var term_wall := Color(0.92, 0.93, 0.95)
	var trim_col := Color(0.96, 0.97, 0.98)
	var term_roof := Color(0.30, 0.54, 0.78)
	var glass_col := Color(0.36, 0.66, 0.86)
	mb.add_curtain_wall_tier(Vector3(-4.5, 0.0, -7.8), Vector3(18.0, 3.8, 5.2), glass_col, trim_col, 2, 1.35, 0.38, 1, true)
	mb.add_parapet_box(Vector3(-4.5, 3.8, -7.8), Vector3(10.2, 1.25, 3.3), term_wall, term_roof.lightened(0.06), trim_col, 0.22, 0.18, 0.06)
	mb.add_window_grid(Vector3(-4.5, 3.8, -7.8), Vector3(10.2, 1.25, 3.3), 1, 1.75, 1.15, 0.58, 0.26, 0.24, glass_col, trim_col, false, 15)
	# Departures entrance canopy
	mb.add_box(Vector3(-4.5, 1.95, -10.85), Vector3(7.6, 0.24, 1.15), term_roof, 0.05, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	# Glazed boarding jetway bridge
	mb.add_box(Vector3(-2.5, 1.85, -4.0), Vector3(1.16, 1.12, 3.3), Color(0.84, 0.87, 0.90), 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(-2.5, 1.92, -4.0), Vector3(1.22, 0.52, 2.7), glass_col.lightened(0.06), 0.04, ArchMeshBuilder.SurfaceKind.GLASS)

	# Tapered Air Traffic Control (ATC) Tower with 360-degree glossy GLASS observation cab
	var atc_x := 7.2
	var atc_z := -7.8
	mb.add_tapered_cylinder(Vector3(atc_x, 0.02, atc_z), 1.48, 1.10, 7.1, Color(0.88, 0.89, 0.90), Color(0.72, 0.74, 0.76), 14)
	mb.add_tapered_cylinder(Vector3(atc_x, 7.10, atc_z), 1.18, 2.05, 0.42, trim_col, trim_col, 14)
	mb.add_tapered_cylinder(Vector3(atc_x, 7.52, atc_z), 1.98, 2.28, 1.38, glass_col.lightened(0.06), trim_col, 14, ArchMeshBuilder.SurfaceKind.GLASS)
	mb.add_cone(Vector3(atc_x, 8.90, atc_z), 2.38, 0.65, term_roof, 14)
	mb.add_tapered_cylinder(Vector3(atc_x, 9.52, atc_z), 0.12, 0.05, 1.15, Color(0.74, 0.76, 0.80), Color(0.92, 0.26, 0.22), 8)

	# Maintenance Hangar on east side (+X) with overhanging gable roof, wide hangar door & clerestory windows
	var hangar_wall := Color(0.82, 0.84, 0.86)
	mb.add_box(Vector3(14.5, 2.2, -6.8), Vector3(7.6, 4.4, 6.4), hangar_wall, 0.10)
	mb.add_gable_roof(Vector3(14.5, 4.4, -6.8), Vector3(8.1, 1.25, 6.9), Color(0.46, 0.53, 0.60), false, trim_col, false, hangar_wall)
	mb.add_window_grid(Vector3(14.5, 0.0, -6.8), Vector3(7.6, 4.4, 6.4), 1, 1.9, 1.1, 0.78, 3.0, 0.35, glass_col, trim_col, false, 12)
	mb.add_garage_door(Vector3(14.5, 0.02, -3.60), Vector3(0.0, 0.0, 1.0), 5.2, 3.1, Color(0.36, 0.41, 0.46), trim_col)

	# Tarmac apron & taxiways connecting terminal to runway
	mb.add_flat_quad(Vector2(0.0, -2.2), Vector2(32.0, 5.8), 0.021, Color(0.34, 0.36, 0.39))
	mb.add_flat_quad(Vector2(-14.0, 2.4), Vector2(3.2, 4.2), 0.021, Color(0.34, 0.36, 0.39))
	mb.add_flat_quad(Vector2(14.0, 2.4), Vector2(3.2, 4.2), 0.021, Color(0.34, 0.36, 0.39))

	# Main East-West Runway (+Z side) with threshold stripes & dashed centerline
	var rw_w := w - 2.4
	var rw_d := 6.4
	var rw_z := hd - rw_d * 0.5 - 1.4
	mb.add_flat_quad(Vector2(0.0, rw_z), Vector2(rw_w, rw_d), 0.023, Color(0.22, 0.23, 0.26))

	var stripe_col := Color(0.94, 0.94, 0.92)
	for end_sign: float in [-1.0, 1.0]:
		var tx := end_sign * (rw_w * 0.5 - 1.8)
		for b_i in range(4):
			var tz := rw_z - 2.1 + float(b_i) * 1.4
			mb.add_flat_quad(Vector2(tx, tz), Vector2(2.2, 0.45), 0.026, stripe_col)

	var dash_count := 9
	for d_i in range(dash_count):
		var t := float(d_i) / float(dash_count - 1)
		var dx := lerpf(-rw_w * 0.5 + 5.2, rw_w * 0.5 - 5.2, t)
		mb.add_flat_quad(Vector2(dx, rw_z), Vector2(2.2, 0.28), 0.026, stripe_col)

	# Parked regional airliner at the jetway gate with glossy cockpit windshield & twin underwing engines
	var px := -2.5
	var pz := -1.8
	var plane_white := Color(0.96, 0.97, 0.98)
	var plane_tail := Color(0.22, 0.50, 0.84)
	mb.add_box(Vector3(px, 1.16, pz), Vector3(1.24, 1.14, 5.8), plane_white, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(px, 1.32, pz - 2.75), Vector3(0.96, 0.36, 0.42), glass_col.darkened(0.08), 0.04, ArchMeshBuilder.SurfaceKind.GLASS)
	mb.add_box(Vector3(px, 1.05, pz - 0.3), Vector3(6.8, 0.16, 1.45), plane_white.darkened(0.05), 0.04, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	for ex: float in [-1.65, 1.65]:
		mb.add_box(Vector3(px + ex, 0.78, pz - 0.45), Vector3(0.46, 0.42, 0.95), Color(0.58, 0.62, 0.68), 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(px, 1.16, pz + 2.4), Vector3(2.65, 0.14, 0.82), plane_white.darkened(0.05), 0.04, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
	mb.add_box(Vector3(px, 2.16, pz + 2.3), Vector3(0.18, 1.38, 1.12), plane_tail, 0.05)


# --- SHARED SERVICE HELPERS ---

static func _add_helipad_marking(mb: ArchMeshBuilder, pos: Vector2, radius: float, base_y: float) -> void:
	mb.add_disc_xz(pos, radius, base_y, Color(0.24, 0.26, 0.29), 20)
	mb.add_disc_xz(pos, radius * 0.86, base_y + 0.004, Color(0.88, 0.76, 0.24), 20)
	mb.add_disc_xz(pos, radius * 0.76, base_y + 0.008, Color(0.24, 0.26, 0.29), 20)
	var h_scale := radius / 2.6
	mb.add_flat_quad(pos + Vector2(-0.55 * h_scale, 0.0), Vector2(0.28 * h_scale, 1.6 * h_scale), base_y + 0.012, Color(0.95, 0.95, 0.95))
	mb.add_flat_quad(pos + Vector2(0.55 * h_scale, 0.0), Vector2(0.28 * h_scale, 1.6 * h_scale), base_y + 0.012, Color(0.95, 0.95, 0.95))
	mb.add_flat_quad(pos, Vector2(1.1 * h_scale, 0.28 * h_scale), base_y + 0.012, Color(0.95, 0.95, 0.95))


static func _add_parked_vehicle(
	mb: ArchMeshBuilder,
	base_pos: Vector3,
	dims: Vector3,
	body_col: Color,
	roof_col: Color,
	glass_col: Color,
	beacon_col: Color
) -> void:
	var lower_h := dims.y * 0.56
	var cabin_h := dims.y * 0.36
	mb.add_box(base_pos + Vector3(0.0, lower_h * 0.5 + 0.08, 0.0), Vector3(dims.x, lower_h, dims.z), body_col, 0.08)
	mb.add_box(base_pos + Vector3(0.0, lower_h + 0.08 + cabin_h * 0.5, 0.05), Vector3(dims.x * 0.88, cabin_h, dims.z * 0.58), glass_col, 0.04, ArchMeshBuilder.SurfaceKind.GLASS)
	mb.add_box(base_pos + Vector3(0.0, lower_h + cabin_h + 0.12, 0.05), Vector3(dims.x * 0.86, 0.08, dims.z * 0.52), roof_col, 0.04)
	mb.add_box(base_pos + Vector3(0.0, lower_h + cabin_h + 0.20, -0.02), Vector3(dims.x * 0.55, 0.09, 0.16), beacon_col)

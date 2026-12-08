extends RefCounted
class_name ServiceBuildingGenerator

enum ServiceType {
	NONE,
	WATER_TOWER,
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


static func generate_service_building(service_type: ServiceType, size: Vector2) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var local_trees: Array[Vector3] = []

	match service_type:
		ServiceType.WATER_TOWER:
			_build_water_tower(st, size)
		ServiceType.POWER_PLANT:
			_build_power_plant(st, size)
		ServiceType.HOSPITAL:
			_build_hospital(st, size, local_trees)
		ServiceType.POLICE_STATION:
			_build_police_station(st, size, local_trees)
		ServiceType.FIRE_STATION:
			_build_fire_station(st, size)
		ServiceType.SCHOOL:
			_build_school(st, size, local_trees)
		ServiceType.AIRPORT:
			_build_airport(st, size)
		ServiceType.BUS_DEPOT:
			_build_bus_depot(st, size)
		ServiceType.BUS_STOP:
			_build_bus_stop(st, size)
		ServiceType.LIBRARY:
			_build_library(st, size, local_trees)
		ServiceType.PORT:
			_build_port(st, size)
		ServiceType.RECYCLING_PLANT:
			_build_recycling_plant(st, size, local_trees)

	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.surface_set_material(0, mat)

	return {
		"mesh": mesh,
		"local_trees": local_trees,
	}


# --- 1. WATER TOWER (10 x 10) ---
static func _build_water_tower(st: SurfaceTool, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.74, 0.72, 0.68))
	_add_flat_quad(st, Vector2(0.0, 0.6), Vector2(w - 2.6, d - 3.2), 0.02, Color(0.62, 0.61, 0.58))
	_add_flat_quad(st, Vector2(0.0, -hd + 1.8), Vector2(2.6, 3.6), 0.022, Color(0.30, 0.31, 0.33))

	var fence_col := Color(0.45, 0.45, 0.43)
	_add_box(st, Vector3(0.0, 0.35, hd - 0.25), Vector3(w - 0.4, 0.7, 0.2), fence_col)
	_add_box(st, Vector3(-hw + 0.25, 0.35, 0.0), Vector3(0.2, 0.7, d - 0.4), fence_col)
	_add_box(st, Vector3(hw - 0.25, 0.35, 0.0), Vector3(0.2, 0.7, d - 0.4), fence_col)
	_add_box(st, Vector3(-hw * 0.5 - 0.8, 0.35, -hd + 0.25), Vector3(hw - 2.0, 0.7, 0.2), fence_col)
	_add_box(st, Vector3(hw * 0.5 + 0.8, 0.35, -hd + 0.25), Vector3(hw - 2.0, 0.7, 0.2), fence_col)

	_add_box(st, Vector3(-2.6, 0.85, -2.2), Vector3(2.2, 1.7, 2.0), Color(0.84, 0.83, 0.79))
	_add_gable_roof(st, Vector3(-2.6, 1.7, -2.2), Vector3(2.4, 0.6, 2.2), Color(0.35, 0.52, 0.68), true)

	var tc := Vector2(0.6, 0.8)
	var steel_col := Color(0.56, 0.60, 0.64)
	var leg_offset := 1.45
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_box(st, Vector3(tc.x + sx * leg_offset, 2.6, tc.y + sz * leg_offset), Vector3(0.32, 5.2, 0.32), steel_col)

	_add_box(st, Vector3(tc.x, 2.6, tc.y - leg_offset), Vector3(leg_offset * 2.0, 0.22, 0.18), steel_col)
	_add_box(st, Vector3(tc.x, 2.6, tc.y + leg_offset), Vector3(leg_offset * 2.0, 0.22, 0.18), steel_col)
	_add_box(st, Vector3(tc.x - leg_offset, 2.6, tc.y), Vector3(0.18, 0.22, leg_offset * 2.0), steel_col)
	_add_box(st, Vector3(tc.x + leg_offset, 2.6, tc.y), Vector3(0.18, 0.22, leg_offset * 2.0), steel_col)
	_add_cylinder(st, Vector3(tc.x, 0.0, tc.y), 0.38, 5.2, steel_col.darkened(0.08), steel_col, 10)

	var tank_col := Color(0.42, 0.72, 0.90)
	_add_cylinder(st, Vector3(tc.x, 5.0, tc.y), 2.55, 0.22, steel_col, steel_col.lightened(0.08), 18)
	_add_cylinder(st, Vector3(tc.x, 5.22, tc.y), 2.15, 2.5, tank_col, tank_col.lightened(0.06), 18)
	_add_cone(st, Vector3(tc.x, 7.72, tc.y), 2.25, 1.05, tank_col.lightened(0.1), 18)


# --- 2. POWER PLANT (26 x 22) ---
static func _build_power_plant(st: SurfaceTool, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.76, 0.74, 0.69))
	var fence_col := Color(0.50, 0.49, 0.46)
	_add_box(st, Vector3(0.0, 0.4, hd - 0.25), Vector3(w - 0.4, 0.8, 0.22), fence_col)
	_add_box(st, Vector3(-hw + 0.25, 0.4, 0.0), Vector3(0.22, 0.8, d - 0.4), fence_col)
	_add_box(st, Vector3(hw - 0.25, 0.4, 0.0), Vector3(0.22, 0.8, d - 0.4), fence_col)

	var apron_d := 5.8
	var apron_z := -hd + apron_d * 0.5 + 0.2
	_add_flat_quad(st, Vector2(0.0, apron_z), Vector2(w - 1.0, apron_d), 0.02, Color(0.29, 0.30, 0.32))
	_add_flat_quad(st, Vector2(-2.2, apron_z + 1.2), Vector2(2.8, 2.2), 0.024, Color(0.86, 0.75, 0.26))

	for i in range(6):
		var sx := 3.5 + float(i) * 1.45
		_add_flat_quad(st, Vector2(sx, apron_z - 1.0), Vector2(0.11, 1.6), 0.024, Color(0.88, 0.88, 0.86))

	_add_box(st, Vector3(8.5, 1.0, -3.2), Vector3(4.2, 2.0, 2.6), Color(0.84, 0.82, 0.77))
	_add_hip_roof(st, Vector3(8.5, 2.0, -3.2), Vector3(4.5, 0.85, 2.9), Color(0.68, 0.32, 0.22))

	var tower_col := Color(0.82, 0.80, 0.75)
	var rim_dark := Color(0.22, 0.23, 0.25)
	_add_cylinder(st, Vector3(-6.2, 0.0, 3.6), 3.1, 7.6, tower_col, rim_dark, 20)
	_add_cylinder(st, Vector3(-6.6, 0.0, -2.6), 2.5, 6.4, tower_col.darkened(0.04), rim_dark, 20)

	var hall_col := Color(0.80, 0.81, 0.79)
	var roof_col := Color(0.68, 0.70, 0.68)
	_add_box(st, Vector3(2.4, 2.3, 2.0), Vector3(10.8, 4.6, 5.4), hall_col)
	_add_gable_roof(st, Vector3(2.4, 4.6, 2.0), Vector3(11.1, 1.1, 5.7), roof_col, true)

	_add_box(st, Vector3(1.8, 2.8, 6.8), Vector3(8.4, 5.6, 3.6), hall_col.darkened(0.06))
	_add_gable_roof(st, Vector3(1.8, 5.6, 6.8), Vector3(8.7, 0.9, 3.9), roof_col.darkened(0.08), true)

	for i in range(3):
		var stack_z := 2.6 + float(i) * 2.3
		_add_cylinder(st, Vector3(9.4, 0.0, stack_z), 0.65, 8.8, Color(0.75, 0.74, 0.70), Color(0.25, 0.25, 0.26), 14)

	_add_flat_quad(st, Vector2(-10.6, 3.4), Vector2(3.2, 6.8), 0.022, Color(0.66, 0.65, 0.62))
	for i in range(2):
		var tz := 1.6 + float(i) * 3.4
		_add_box(st, Vector3(-10.6, 1.1, tz), Vector3(1.6, 2.2, 1.8), Color(0.45, 0.49, 0.54))


# --- 3. HOSPITAL (24 x 18) ---
static func _build_hospital(st: SurfaceTool, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.78, 0.77, 0.74))
	_add_flat_quad(st, Vector2(0.0, hd - 1.6), Vector2(w - 1.2, 2.6), 0.018, Color(0.36, 0.52, 0.22))

	var lot_z := -hd + 2.7
	_add_flat_quad(st, Vector2(-1.5, lot_z), Vector2(w - 5.5, 4.8), 0.02, Color(0.28, 0.29, 0.32))
	for i in range(8):
		var sx := -8.2 + float(i) * 1.65
		_add_flat_quad(st, Vector2(sx, lot_z - 0.9), Vector2(0.12, 1.6), 0.024, Color(0.90, 0.90, 0.88))

	var heli_pos := Vector2(hw - 3.4, -hd + 3.4)
	_add_disc_xz(st, heli_pos, 2.6, 0.024, Color(0.24, 0.26, 0.29), 20)
	_add_disc_xz(st, heli_pos, 2.25, 0.027, Color(0.88, 0.76, 0.24), 20)
	_add_disc_xz(st, heli_pos, 2.0, 0.030, Color(0.24, 0.26, 0.29), 20)
	_add_flat_quad(st, heli_pos + Vector2(-0.55, 0.0), Vector2(0.28, 1.6), 0.034, Color(0.95, 0.95, 0.95))
	_add_flat_quad(st, heli_pos + Vector2(0.55, 0.0), Vector2(0.28, 1.6), 0.034, Color(0.95, 0.95, 0.95))
	_add_flat_quad(st, heli_pos, Vector2(1.1, 0.28), 0.034, Color(0.95, 0.95, 0.95))

	var wall_col := Color(0.93, 0.94, 0.95)
	var roof_col := Color(0.45, 0.56, 0.68)

	_add_flat_roof_box(st, Vector3(0.0, 0.0, 1.4), Vector3(11.0, 5.4, 6.8), wall_col, roof_col)
	_add_flat_roof_box(st, Vector3(-7.4, 0.0, 1.8), Vector3(4.6, 3.8, 5.6), wall_col.darkened(0.03), roof_col)
	_add_flat_roof_box(st, Vector3(7.4, 0.0, 1.8), Vector3(4.6, 3.8, 5.6), wall_col.darkened(0.03), roof_col)

	var cross_y := 5.45
	var red_col := Color(0.86, 0.20, 0.20)
	_add_flat_quad(st, Vector2(0.0, 1.4), Vector2(3.2, 1.0), cross_y, red_col)
	_add_flat_quad(st, Vector2(0.0, 1.4), Vector2(1.0, 3.2), cross_y, red_col)

	_add_box(st, Vector3(0.0, 1.9, -2.5), Vector3(4.2, 0.35, 2.2), Color(0.85, 0.25, 0.25))

	local_trees.append(Vector3(-hw + 1.5, 0.0, hd - 1.4))
	local_trees.append(Vector3(hw - 1.5, 0.0, hd - 1.4))


# --- 4. POLICE STATION (16 x 14) ---
static func _build_police_station(st: SurfaceTool, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.74, 0.73, 0.70))

	var lot_z := -hd + 2.5
	_add_flat_quad(st, Vector2(0.0, lot_z), Vector2(w - 1.0, 4.4), 0.02, Color(0.28, 0.29, 0.32))
	for i in range(6):
		var sx := -4.2 + float(i) * 1.65
		_add_flat_quad(st, Vector2(sx, lot_z - 0.8), Vector2(0.11, 1.5), 0.024, Color(0.88, 0.88, 0.86))
		if i < 3:
			_add_box(st, Vector3(sx, 0.28, lot_z - 0.8), Vector3(0.95, 0.5, 1.6), Color(0.18, 0.28, 0.48))
			_add_box(st, Vector3(sx, 0.55, lot_z - 0.8), Vector3(0.85, 0.14, 0.75), Color(0.92, 0.94, 0.96))

	var wall_col := Color(0.82, 0.84, 0.87)
	var roof_col := Color(0.26, 0.39, 0.62)
	_add_flat_roof_box(st, Vector3(0.0, 0.0, 1.6), Vector3(11.6, 3.4, 6.2), wall_col, roof_col)
	_add_flat_roof_box(st, Vector3(-1.8, 3.4, 1.8), Vector3(5.4, 1.4, 4.2), wall_col.lightened(0.04), roof_col.lightened(0.06))

	_add_box(st, Vector3(0.0, 1.8, -1.9), Vector3(3.6, 0.35, 1.4), Color(0.20, 0.42, 0.78))
	_add_cylinder(st, Vector3(3.6, 3.4, 2.2), 0.14, 3.4, Color(0.65, 0.68, 0.72), Color(0.85, 0.25, 0.25), 8)

	local_trees.append(Vector3(-hw + 1.4, 0.0, hd - 1.4))
	local_trees.append(Vector3(hw - 1.4, 0.0, hd - 1.4))


# --- 5. FIRE STATION (16 x 14) ---
static func _build_fire_station(st: SurfaceTool, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hd := d * 0.5

	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.75, 0.73, 0.69))

	var apron_z := -hd + 2.6
	_add_flat_quad(st, Vector2(0.0, apron_z), Vector2(w - 1.0, 4.8), 0.02, Color(0.29, 0.30, 0.32))
	for i in range(3):
		var bay_x := -3.4 + float(i) * 2.6
		_add_flat_quad(st, Vector2(bay_x, apron_z + 0.6), Vector2(1.7, 3.2), 0.024, Color(0.86, 0.72, 0.24))

	var brick_col := Color(0.74, 0.28, 0.22)
	var trim_col := Color(0.90, 0.88, 0.83)
	var roof_col := Color(0.26, 0.28, 0.31)

	_add_box(st, Vector3(-0.8, 1.9, 1.6), Vector3(10.4, 3.8, 6.2), brick_col)
	_add_gable_roof(st, Vector3(-0.8, 3.8, 1.6), Vector3(10.8, 1.45, 6.6), roof_col, true)

	for i in range(3):
		var bay_x := -3.4 + float(i) * 2.6
		_add_box(st, Vector3(bay_x, 1.35, -1.52), Vector3(1.8, 2.5, 0.16), trim_col)

	_add_box(st, Vector3(5.6, 3.3, 2.0), Vector3(2.6, 6.6, 2.8), brick_col.darkened(0.06))
	_add_hip_roof(st, Vector3(5.6, 6.6, 2.0), Vector3(2.9, 1.0, 3.1), roof_col)


# --- 6. SCHOOL (22 x 18) ---
static func _build_school(st: SurfaceTool, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.75, 0.74, 0.70))
	_add_flat_quad(st, Vector2(0.0, hd - 3.6), Vector2(w - 2.4, 6.2), 0.019, Color(0.35, 0.53, 0.22))
	_add_flat_quad(st, Vector2(0.0, hd - 3.6), Vector2(0.14, 5.4), 0.023, Color(0.90, 0.90, 0.88))

	var lot_z := -hd + 2.0
	_add_flat_quad(st, Vector2(0.0, lot_z), Vector2(w - 1.4, 3.4), 0.02, Color(0.29, 0.30, 0.32))
	for i in range(8):
		var sx := -6.5 + float(i) * 1.85
		_add_flat_quad(st, Vector2(sx, lot_z - 0.6), Vector2(0.11, 1.3), 0.024, Color(0.88, 0.88, 0.86))

	var wall_col := Color(0.86, 0.80, 0.70)
	var roof_col := Color(0.76, 0.36, 0.22)

	_add_box(st, Vector3(0.0, 1.7, -1.2), Vector3(16.4, 3.4, 3.8), wall_col)
	_add_gable_roof(st, Vector3(0.0, 3.4, -1.2), Vector3(16.8, 1.25, 4.2), roof_col, true)

	for side: float in [-1.0, 1.0]:
		var wx := side * 6.4
		_add_box(st, Vector3(wx, 1.5, 1.9), Vector3(3.6, 3.0, 3.4), wall_col.darkened(0.04))
		_add_gable_roof(st, Vector3(wx, 3.0, 1.9), Vector3(3.9, 1.05, 3.7), roof_col.darkened(0.06), false)

	local_trees.append(Vector3(-hw + 1.3, 0.0, 0.5))
	local_trees.append(Vector3(hw - 1.3, 0.0, 0.5))


# --- 7. BUS STOP (5.0 x 2.5) ---
static func _build_bus_stop(st: SurfaceTool, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5

	# Concrete sidewalk pad + yellow curb loading zone along road front (-Z)
	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.15, d - 0.15), 0.016, Color(0.78, 0.77, 0.74))
	_add_flat_quad(st, Vector2(0.0, -d * 0.5 + 0.22), Vector2(w - 0.25, 0.26), 0.022, Color(0.92, 0.74, 0.20))

	# Shelter posts, translucent-style blue-tinted rear glass panel, and cantilevered roof
	var frame_col := Color(0.24, 0.28, 0.34)
	var glass_col := Color(0.58, 0.78, 0.90)
	var shelter_w := w * 0.62
	var sh_x := -0.35
	var sh_z := 0.25

	_add_box(st, Vector3(sh_x - shelter_w * 0.46, 1.05, sh_z + 0.35), Vector3(0.12, 2.1, 0.12), frame_col)
	_add_box(st, Vector3(sh_x + shelter_w * 0.46, 1.05, sh_z + 0.35), Vector3(0.12, 2.1, 0.12), frame_col)
	_add_box(st, Vector3(sh_x - shelter_w * 0.46, 1.05, sh_z - 0.35), Vector3(0.10, 2.1, 0.10), frame_col)
	_add_box(st, Vector3(sh_x + shelter_w * 0.46, 1.05, sh_z - 0.35), Vector3(0.10, 2.1, 0.10), frame_col)

	# Rear & side windbreak panels
	_add_box(st, Vector3(sh_x, 1.05, sh_z + 0.36), Vector3(shelter_w * 0.9, 1.55, 0.06), glass_col)
	_add_box(st, Vector3(sh_x - shelter_w * 0.46, 1.05, sh_z), Vector3(0.06, 1.55, 0.68), glass_col)

	# Bench inside shelter
	_add_box(st, Vector3(sh_x, 0.42, sh_z + 0.12), Vector3(shelter_w * 0.78, 0.10, 0.36), Color(0.62, 0.40, 0.20))

	# Sloped canopy roof
	_add_box(st, Vector3(sh_x, 2.16, sh_z - 0.05), Vector3(shelter_w + 0.35, 0.14, 1.25), Color(0.88, 0.56, 0.18))

	# Transit sign pole on the right
	var pole_x := hw - 0.55
	_add_cylinder(st, Vector3(pole_x, 0.02, -0.35), 0.06, 2.45, frame_col, frame_col, 8)
	_add_box(st, Vector3(pole_x, 2.15, -0.35), Vector3(0.42, 0.52, 0.08), Color(0.20, 0.46, 0.84))


# --- 8. BUS DEPOT (20 x 16) ---
static func _build_bus_depot(st: SurfaceTool, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Base concrete & asphalt turnaround yard
	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.72, 0.71, 0.68))
	_add_flat_quad(st, Vector2(0.0, -1.6), Vector2(w - 1.2, d - 4.4), 0.020, Color(0.28, 0.29, 0.32))

	# Perimeter yard wall
	var fence_col := Color(0.46, 0.46, 0.44)
	_add_box(st, Vector3(0.0, 0.38, hd - 0.22), Vector3(w - 0.4, 0.76, 0.20), fence_col)
	_add_box(st, Vector3(-hw + 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col)
	_add_box(st, Vector3(hw - 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col)

	# Maintenance garage bays along the rear (+Z)
	var wall_col := Color(0.84, 0.83, 0.79)
	var roof_col := Color(0.32, 0.44, 0.56)
	var garage_w := 11.4
	var garage_d := 4.8
	var garage_x := -2.6
	var garage_z := hd - garage_d * 0.5 - 0.7
	_add_box(st, Vector3(garage_x, 1.85, garage_z), Vector3(garage_w, 3.7, garage_d), wall_col)
	_add_gable_roof(st, Vector3(garage_x, 3.7, garage_z), Vector3(garage_w + 0.3, 0.95, garage_d + 0.3), roof_col, true)

	# 3 garage bay doors + yellow apron guides
	for i in range(3):
		var bx := garage_x - 3.4 + float(i) * 3.4
		_add_box(st, Vector3(bx, 1.35, garage_z - garage_d * 0.5 - 0.04), Vector3(2.3, 2.5, 0.10), Color(0.34, 0.37, 0.41))
		_add_flat_quad(st, Vector2(bx, garage_z - garage_d * 0.5 - 1.4), Vector2(2.1, 2.4), 0.024, Color(0.88, 0.72, 0.22))

	# Dispatch office wing on the right (+X)
	_add_flat_roof_box(st, Vector3(6.2, 0.0, garage_z + 0.3), Vector3(4.6, 2.8, 4.0), Color(0.88, 0.86, 0.80), Color(0.86, 0.54, 0.18))

	# Fueling island near front-right
	_add_flat_quad(st, Vector2(6.0, -3.6), Vector2(3.6, 1.6), 0.025, Color(0.68, 0.68, 0.66))
	_add_box(st, Vector3(5.2, 0.65, -3.6), Vector3(0.45, 1.2, 0.45), Color(0.86, 0.28, 0.22))
	_add_box(st, Vector3(6.8, 0.65, -3.6), Vector3(0.45, 1.2, 0.45), Color(0.86, 0.28, 0.22))
	_add_box(st, Vector3(6.0, 2.35, -3.6), Vector3(4.2, 0.22, 2.2), Color(0.88, 0.56, 0.18))

	# Parked transit buses in staging lanes (-X front yard)
	var bus_colors := [
		Color(0.90, 0.64, 0.18),
		Color(0.24, 0.52, 0.84),
		Color(0.90, 0.64, 0.18),
		Color(0.28, 0.68, 0.46),
	]
	for i in range(4):
		var lane_x := -7.2 + float(i) * 2.4
		_add_flat_quad(st, Vector2(lane_x, -3.2), Vector2(0.12, 4.2), 0.024, Color(0.88, 0.88, 0.86))
		var bus_col: Color = bus_colors[i]
		_add_box(st, Vector3(lane_x, 0.68, -3.1), Vector3(1.25, 1.15, 3.4), bus_col)
		_add_box(st, Vector3(lane_x, 1.28, -3.1), Vector3(1.12, 0.12, 3.1), Color(0.93, 0.94, 0.95))


# --- 9. LIBRARY (16 x 14) ---
static func _build_library(st: SurfaceTool, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Stone terrace & manicured lawn borders
	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.78, 0.76, 0.71))
	_add_flat_quad(st, Vector2(-hw + 1.6, 0.0), Vector2(2.6, d - 1.2), 0.018, Color(0.35, 0.53, 0.22))
	_add_flat_quad(st, Vector2(hw - 1.6, 0.0), Vector2(2.6, d - 1.2), 0.018, Color(0.35, 0.53, 0.22))

	# Front entrance walkway + steps (-Z)
	_add_flat_quad(st, Vector2(0.0, -hd + 2.2), Vector2(3.6, 4.2), 0.022, Color(0.84, 0.82, 0.76))
	_add_box(st, Vector3(0.0, 0.12, -2.3), Vector3(4.6, 0.24, 1.4), Color(0.86, 0.84, 0.78))

	# Symmetrical limestone/sandstone reading wings
	var stone_col := Color(0.89, 0.86, 0.79)
	var roof_col := Color(0.36, 0.48, 0.62)
	var trim_col := Color(0.94, 0.93, 0.89)

	_add_flat_roof_box(st, Vector3(0.0, 0.0, 1.2), Vector3(10.6, 3.6, 5.4), stone_col, roof_col)
	# Elevated central reading hall clerestory
	_add_flat_roof_box(st, Vector3(0.0, 3.6, 1.2), Vector3(5.4, 1.35, 3.8), stone_col.lightened(0.04), roof_col.lightened(0.06))

	# Classical entrance portico with 4 columns + pediment roof
	_add_box(st, Vector3(0.0, 3.35, -1.9), Vector3(4.4, 0.32, 1.4), trim_col)
	_add_gable_roof(st, Vector3(0.0, 3.5, -1.9), Vector3(4.6, 0.85, 1.6), roof_col.darkened(0.05), true)
	for i in range(4):
		var cx := -1.65 + float(i) * 1.10
		_add_cylinder(st, Vector3(cx, 0.24, -2.35), 0.16, 2.96, trim_col, trim_col, 10)

	local_trees.append(Vector3(-hw + 1.5, 0.0, -hd + 1.8))
	local_trees.append(Vector3(hw - 1.5, 0.0, -hd + 1.8))
	local_trees.append(Vector3(-hw + 1.5, 0.0, hd - 1.8))
	local_trees.append(Vector3(hw - 1.5, 0.0, hd - 1.8))


# --- 10. RECYCLING PLANT (20 x 16) ---
static func _build_recycling_plant(st: SurfaceTool, size: Vector2, local_trees: Array[Vector3]) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Concrete pad + perimeter wall
	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.74, 0.74, 0.71))
	var fence_col := Color(0.44, 0.50, 0.46)
	_add_box(st, Vector3(0.0, 0.38, hd - 0.22), Vector3(w - 0.4, 0.76, 0.20), fence_col)
	_add_box(st, Vector3(-hw + 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col)
	_add_box(st, Vector3(hw - 0.22, 0.38, 0.0), Vector3(0.20, 0.76, d - 0.4), fence_col)

	# Front truck drop-off apron (-Z)
	var apron_z := -hd + 2.5
	_add_flat_quad(st, Vector2(0.0, apron_z), Vector2(w - 1.2, 4.4), 0.020, Color(0.29, 0.31, 0.32))
	_add_flat_quad(st, Vector2(-3.2, apron_z + 0.8), Vector2(2.6, 2.0), 0.024, Color(0.32, 0.76, 0.48))
	_add_flat_quad(st, Vector2(0.2, apron_z + 0.8), Vector2(2.6, 2.0), 0.024, Color(0.28, 0.62, 0.88))

	# Main material recovery sorting hall (+Z)
	var hall_col := Color(0.83, 0.85, 0.82)
	var green_roof := Color(0.26, 0.58, 0.42)
	_add_box(st, Vector3(-1.8, 2.1, 2.2), Vector3(11.2, 4.2, 5.6), hall_col)
	_add_gable_roof(st, Vector3(-1.8, 4.2, 2.2), Vector3(11.5, 1.1, 5.9), green_roof, true)

	# Elevated intake hopper & inclined sorting conveyor on the front-left
	_add_box(st, Vector3(-5.2, 1.2, -1.6), Vector3(2.8, 2.4, 2.2), Color(0.30, 0.64, 0.46))
	_add_box(st, Vector3(-3.6, 2.3, -0.3), Vector3(1.1, 0.55, 2.8), Color(0.46, 0.49, 0.52))

	# Color-coded material storage bunkers + baled stacks on the right (+X)
	var bunker_colors := [
		Color(0.24, 0.56, 0.86), # Paper / Plastics (Blue)
		Color(0.30, 0.72, 0.44), # Glass / Organics (Green)
		Color(0.86, 0.68, 0.24), # Metals / Cardboard (Amber)
	]
	for i in range(3):
		var bz := -1.8 + float(i) * 3.2
		_add_box(st, Vector3(6.6, 0.85, bz), Vector3(3.4, 1.7, 2.5), Color(0.66, 0.67, 0.65))
		_add_box(st, Vector3(6.4, 0.65, bz), Vector3(2.4, 1.2, 1.7), bunker_colors[i])

	local_trees.append(Vector3(-hw + 1.2, 0.0, hd - 1.2))
	local_trees.append(Vector3(hw - 1.2, 0.0, hd - 1.2))


# --- 11. CARGO PORT (26 x 22; -Z on coast road, +Z pier over water) ---
static func _build_port(st: SurfaceTool, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Landside concrete terminal yard (-Z half)
	var land_d := d * 0.48
	var land_z := -hd + land_d * 0.5 + 0.1
	_add_flat_quad(st, Vector2(0.0, land_z), Vector2(w - 0.4, land_d), 0.018, Color(0.68, 0.67, 0.64))

	# Sea wall bulkhead along the shoreline (z = 0)
	_add_box(st, Vector3(0.0, 0.32, 0.0), Vector3(w - 0.3, 0.64, 0.8), Color(0.50, 0.51, 0.52))

	# Main cargo pier extending out over water (+Z half)
	var pier_w := 11.0
	var pier_d := d * 0.50
	var pier_x := -3.5
	var pier_z := pier_d * 0.5
	_add_box(st, Vector3(pier_x, 0.28, pier_z), Vector3(pier_w, 0.56, pier_d - 0.3), Color(0.62, 0.60, 0.56))

	# Pier pilings & mooring bollards
	var piling_col := Color(0.36, 0.28, 0.20)
	for side: float in [-1.0, 1.0]:
		var px := pier_x + side * (pier_w * 0.5 - 0.35)
		for k in range(4):
			var pz := 1.4 + float(k) * 2.6
			_add_cylinder(st, Vector3(px, 0.0, pz), 0.22, 0.95, piling_col, Color(0.88, 0.72, 0.20), 8)

	# Landside transit warehouse & harbor office
	_add_box(st, Vector3(-5.2, 1.75, -6.2), Vector3(10.6, 3.5, 4.8), Color(0.82, 0.84, 0.86))
	_add_gable_roof(st, Vector3(-5.2, 3.5, -6.2), Vector3(10.9, 0.95, 5.1), Color(0.24, 0.48, 0.68), true)
	_add_flat_roof_box(st, Vector3(8.2, 0.0, -6.8), Vector3(4.8, 3.2, 3.6), Color(0.90, 0.89, 0.85), Color(0.26, 0.54, 0.74))

	# Stacked shipping containers on yard & pier
	var cont_colors := [
		Color(0.80, 0.26, 0.22),
		Color(0.22, 0.48, 0.76),
		Color(0.26, 0.64, 0.42),
		Color(0.86, 0.62, 0.20),
	]
	for stack_i in range(3):
		var cx := 4.4 + float(stack_i) * 2.5
		_add_box(st, Vector3(cx, 0.55, -2.4), Vector3(1.8, 1.1, 3.8), cont_colors[stack_i % cont_colors.size()])
		_add_box(st, Vector3(cx, 1.65, -2.4), Vector3(1.8, 1.1, 3.8), cont_colors[(stack_i + 1) % cont_colors.size()])

	# Gantry crane straddling the pier edge
	var crane_col := Color(0.90, 0.62, 0.16)
	var crane_z := 5.2
	_add_box(st, Vector3(pier_x - 3.6, 2.8, crane_z), Vector3(0.45, 5.6, 0.45), crane_col)
	_add_box(st, Vector3(pier_x + 3.6, 2.8, crane_z), Vector3(0.45, 5.6, 0.45), crane_col)
	_add_box(st, Vector3(pier_x + 1.8, 5.6, crane_z), Vector3(12.2, 0.55, 0.65), crane_col.lightened(0.06))
	_add_box(st, Vector3(pier_x + 4.4, 4.9, crane_z), Vector3(1.1, 0.9, 1.1), Color(0.24, 0.28, 0.34))

	# Moored cargo vessel alongside the east side of the pier (+X, +Z)
	var ship_x := pier_x + pier_w * 0.5 + 3.2
	var ship_z := 5.4
	_add_box(st, Vector3(ship_x, 0.55, ship_z), Vector3(3.6, 1.1, 9.6), Color(0.24, 0.28, 0.34))
	_add_box(st, Vector3(ship_x, 1.75, ship_z + 3.2), Vector3(3.0, 1.5, 2.0), Color(0.92, 0.92, 0.90))
	_add_box(st, Vector3(ship_x, 1.45, ship_z - 1.0), Vector3(2.4, 0.9, 4.6), Color(0.78, 0.30, 0.22))


# --- 12. REGIONAL AIRPORT (44 x 28) ---
static func _build_airport(st: SurfaceTool, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var hw := w * 0.5
	var hd := d * 0.5

	# Grass airfield ground + perimeter security fence
	_add_flat_quad(st, Vector2.ZERO, Vector2(w - 0.3, d - 0.3), 0.015, Color(0.36, 0.53, 0.23))
	var fence_col := Color(0.48, 0.49, 0.48)
	_add_box(st, Vector3(0.0, 0.35, hd - 0.22), Vector3(w - 0.4, 0.70, 0.18), fence_col)
	_add_box(st, Vector3(-hw + 0.22, 0.35, 0.0), Vector3(0.18, 0.70, d - 0.4), fence_col)
	_add_box(st, Vector3(hw - 0.22, 0.35, 0.0), Vector3(0.18, 0.70, d - 0.4), fence_col)

	# Roadside drop-off & parking apron (-Z)
	var drop_z := -hd + 2.2
	_add_flat_quad(st, Vector2(-4.0, drop_z), Vector2(24.0, 3.8), 0.020, Color(0.28, 0.29, 0.32))
	for i in range(10):
		var sx := -13.5 + float(i) * 1.8
		_add_flat_quad(st, Vector2(sx, drop_z - 0.7), Vector2(0.12, 1.4), 0.024, Color(0.88, 0.88, 0.86))

	# Terminal concourse + glass-blue roof + jetway bridge
	var term_wall := Color(0.91, 0.92, 0.94)
	var term_roof := Color(0.32, 0.54, 0.78)
	_add_flat_roof_box(st, Vector3(-4.5, 0.0, -7.8), Vector3(18.0, 3.8, 5.2), term_wall, term_roof)
	_add_flat_roof_box(st, Vector3(-4.5, 3.8, -7.8), Vector3(10.0, 1.1, 3.2), term_wall.lightened(0.04), term_roof.lightened(0.08))
	# Jetway
	_add_box(st, Vector3(-2.5, 1.9, -4.0), Vector3(1.1, 1.1, 3.2), Color(0.76, 0.79, 0.83))

	# Air Traffic Control (ATC) Tower beside terminal
	var atc_x := 7.2
	var atc_z := -7.8
	_add_cylinder(st, Vector3(atc_x, 0.02, atc_z), 1.35, 7.2, Color(0.84, 0.85, 0.86), Color(0.65, 0.68, 0.70), 12)
	_add_cylinder(st, Vector3(atc_x, 7.22, atc_z), 2.15, 1.45, Color(0.30, 0.56, 0.80), term_wall, 12)
	_add_cone(st, Vector3(atc_x, 8.67, atc_z), 2.25, 0.65, term_roof, 12)

	# Maintenance Hangar on east side (+X)
	_add_box(st, Vector3(14.5, 2.2, -6.8), Vector3(7.6, 4.4, 6.4), Color(0.78, 0.80, 0.82))
	_add_gable_roof(st, Vector3(14.5, 4.4, -6.8), Vector3(7.9, 1.2, 6.7), Color(0.46, 0.52, 0.58), false)

	# Tarmac apron & taxiways connecting terminal to runway
	_add_flat_quad(st, Vector2(0.0, -2.2), Vector2(32.0, 5.8), 0.021, Color(0.34, 0.36, 0.39))
	_add_flat_quad(st, Vector2(-14.0, 2.4), Vector2(3.2, 4.2), 0.021, Color(0.34, 0.36, 0.39))
	_add_flat_quad(st, Vector2(14.0, 2.4), Vector2(3.2, 4.2), 0.021, Color(0.34, 0.36, 0.39))

	# Main East-West Runway (+Z side) with threshold stripes & dashed centerline
	var rw_w := w - 2.4
	var rw_d := 6.4
	var rw_z := hd - rw_d * 0.5 - 1.4
	_add_flat_quad(st, Vector2(0.0, rw_z), Vector2(rw_w, rw_d), 0.023, Color(0.22, 0.23, 0.26))

	var stripe_col := Color(0.94, 0.94, 0.92)
	# Threshold piano-key bars at both runway ends
	for end_sign: float in [-1.0, 1.0]:
		var tx := end_sign * (rw_w * 0.5 - 1.8)
		for b_i in range(4):
			var tz := rw_z - 2.1 + float(b_i) * 1.4
			_add_flat_quad(st, Vector2(tx, tz), Vector2(2.2, 0.45), 0.026, stripe_col)

	# Dashed centerline
	var dash_count := 9
	for d_i in range(dash_count):
		var t := float(d_i) / float(dash_count - 1)
		var dx := lerpf(-rw_w * 0.5 + 5.2, rw_w * 0.5 - 5.2, t)
		_add_flat_quad(st, Vector2(dx, rw_z), Vector2(2.2, 0.28), 0.026, stripe_col)

	# Parked regional airliner at the jetway gate
	var px := -2.5
	var pz := -1.8
	var plane_white := Color(0.95, 0.96, 0.97)
	var plane_tail := Color(0.22, 0.50, 0.84)
	_add_box(st, Vector3(px, 1.15, pz), Vector3(1.25, 1.15, 5.8), plane_white)
	_add_box(st, Vector3(px, 1.05, pz - 0.3), Vector3(6.8, 0.16, 1.4), plane_white.darkened(0.05))
	_add_box(st, Vector3(px, 1.15, pz + 2.4), Vector3(2.6, 0.14, 0.8), plane_white.darkened(0.05))
	_add_box(st, Vector3(px, 2.15, pz + 2.3), Vector3(0.18, 1.35, 1.1), plane_tail)


# --- GEOMETRY HELPERS (ALL OUTWARD CLOCKWISE WINDING) ---

static func _add_flat_roof_box(st: SurfaceTool, base_center: Vector3, dims: Vector3, wall_col: Color, roof_col: Color) -> void:
	_add_box(st, base_center + Vector3(0.0, dims.y * 0.5, 0.0), dims, wall_col)
	var rim := 0.24
	var top_y := base_center.y + dims.y
	_add_flat_quad(st, Vector2(base_center.x, base_center.z), Vector2(dims.x - rim * 2.0, dims.z - rim * 2.0), top_y + 0.02, roof_col)


static func _add_gable_roof(st: SurfaceTool, base_center: Vector3, dims: Vector3, col: Color, ridge_along_x: bool) -> void:
	var hw := dims.x * 0.5
	var hd := dims.z * 0.5
	var y0 := base_center.y
	var y1 := base_center.y + dims.y
	var cx := base_center.x
	var cz := base_center.z

	var slope_a := col
	var slope_b := col.darkened(0.08)
	var gable_col := col.darkened(0.14)

	if ridge_along_x:
		var r_left := Vector3(cx - hw, y1, cz)
		var r_right := Vector3(cx + hw, y1, cz)
		var fl := Vector3(cx - hw, y0, cz - hd)
		var fr := Vector3(cx + hw, y0, cz - hd)
		var br := Vector3(cx + hw, y0, cz + hd)
		var bl := Vector3(cx - hw, y0, cz + hd)

		_add_quad_3d(st, fr, r_right, r_left, fl, slope_a)
		_add_quad_3d(st, bl, r_left, r_right, br, slope_b)
		_add_tri_3d(st, fl, r_left, bl, gable_col)
		_add_tri_3d(st, br, r_right, fr, gable_col)
	else:
		var r_front := Vector3(cx, y1, cz - hd)
		var r_back := Vector3(cx, y1, cz + hd)
		var fl := Vector3(cx - hw, y0, cz - hd)
		var fr := Vector3(cx + hw, y0, cz - hd)
		var br := Vector3(cx + hw, y0, cz + hd)
		var bl := Vector3(cx - hw, y0, cz + hd)

		_add_quad_3d(st, fl, r_front, r_back, bl, slope_a)
		_add_quad_3d(st, br, r_back, r_front, fr, slope_b)
		_add_tri_3d(st, fr, r_front, fl, gable_col)
		_add_tri_3d(st, bl, r_back, br, gable_col)


static func _add_hip_roof(st: SurfaceTool, base_center: Vector3, dims: Vector3, col: Color) -> void:
	var hw := dims.x * 0.5
	var hd := dims.z * 0.5
	var y0 := base_center.y
	var y1 := base_center.y + dims.y
	var cx := base_center.x
	var cz := base_center.z

	var fl := Vector3(cx - hw, y0, cz - hd)
	var fr := Vector3(cx + hw, y0, cz - hd)
	var br := Vector3(cx + hw, y0, cz + hd)
	var bl := Vector3(cx - hw, y0, cz + hd)

	var ridge_half := maxf(0.15, (dims.x - dims.z) * 0.5) if dims.x >= dims.z else 0.15
	var rl := Vector3(cx - ridge_half, y1, cz)
	var rr := Vector3(cx + ridge_half, y1, cz)

	_add_quad_3d(st, fr, rr, rl, fl, col)
	_add_quad_3d(st, bl, rl, rr, br, col.darkened(0.08))
	_add_tri_3d(st, fl, rl, bl, col.darkened(0.04))
	_add_tri_3d(st, br, rr, fr, col.darkened(0.11))


static func _add_cylinder(st: SurfaceTool, base_center: Vector3, radius: float, height: float, side_col: Color, top_col: Color, sides: int) -> void:
	var y0 := base_center.y
	var y1 := base_center.y + height
	var top_c := Vector3(base_center.x, y1, base_center.z)

	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var b0 := Vector3(base_center.x + cos(a0) * radius, y0, base_center.z + sin(a0) * radius)
		var b1 := Vector3(base_center.x + cos(a1) * radius, y0, base_center.z + sin(a1) * radius)
		var t0 := Vector3(b0.x, y1, b0.z)
		var t1 := Vector3(b1.x, y1, b1.z)

		_add_quad_3d(st, b1, t1, t0, b0, side_col)
		_add_tri_3d(st, top_c, t0, t1, top_col)


static func _add_cone(st: SurfaceTool, base_center: Vector3, radius: float, height: float, col: Color, sides: int) -> void:
	var y0 := base_center.y
	var apex := Vector3(base_center.x, y0 + height, base_center.z)
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var b0 := Vector3(base_center.x + cos(a0) * radius, y0, base_center.z + sin(a0) * radius)
		var b1 := Vector3(base_center.x + cos(a1) * radius, y0, base_center.z + sin(a1) * radius)
		_add_tri_3d(st, apex, b0, b1, col)


static func _add_disc_xz(st: SurfaceTool, center: Vector2, radius: float, y: float, col: Color, sides: int) -> void:
	var c3 := Vector3(center.x, y, center.y)
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var p0 := Vector3(center.x + cos(a0) * radius, y, center.y + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, y, center.y + sin(a1) * radius)
		_add_tri_3d(st, c3, p1, p0, col)


static func _add_box(st: SurfaceTool, center: Vector3, dims: Vector3, col: Color) -> void:
	var hx := dims.x * 0.5
	var hy := dims.y * 0.5
	var hz := dims.z * 0.5

	var v000 := center + Vector3(-hx, -hy, -hz)
	var v100 := center + Vector3(hx, -hy, -hz)
	var v110 := center + Vector3(hx, hy, -hz)
	var v010 := center + Vector3(-hx, hy, -hz)

	var v001 := center + Vector3(-hx, -hy, hz)
	var v101 := center + Vector3(hx, -hy, hz)
	var v111 := center + Vector3(hx, hy, hz)
	var v011 := center + Vector3(-hx, hy, hz)

	_add_quad_3d(st, v011, v010, v110, v111, col.lightened(0.06))
	_add_quad_3d(st, v100, v110, v010, v000, col)
	_add_quad_3d(st, v001, v011, v111, v101, col.darkened(0.06))
	_add_quad_3d(st, v000, v010, v011, v001, col.darkened(0.03))
	_add_quad_3d(st, v101, v111, v110, v100, col.darkened(0.09))


static func _add_flat_quad(st: SurfaceTool, center_xz: Vector2, size_xz: Vector2, y: float, col: Color) -> void:
	var hx := size_xz.x * 0.5
	var hz := size_xz.y * 0.5
	var p00 := Vector3(center_xz.x - hx, y, center_xz.y - hz)
	var p10 := Vector3(center_xz.x + hx, y, center_xz.y - hz)
	var p11 := Vector3(center_xz.x + hx, y, center_xz.y + hz)
	var p01 := Vector3(center_xz.x - hx, y, center_xz.y + hz)
	_add_quad_3d(st, p00, p10, p11, p01, col)


static func _add_quad_3d(st: SurfaceTool, bl: Vector3, tl: Vector3, tr: Vector3, br: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(bl)
	st.set_color(col)
	st.add_vertex(tl)
	st.set_color(col)
	st.add_vertex(tr)

	st.set_color(col)
	st.add_vertex(bl)
	st.set_color(col)
	st.add_vertex(tr)
	st.set_color(col)
	st.add_vertex(br)


static func _add_tri_3d(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)

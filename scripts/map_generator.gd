extends Node3D
class_name MapGenerator

enum CellType { GRASS, SAND, WATER }
enum MapSize { SMALL = 0, MEDIUM = 1, LARGE = 2 }

const MAP_SIZE_PRESETS := {
	MapSize.SMALL: {
		"label": "Small",
		"size": Vector2(480.0, 480.0),
		"grid_res": 240,
		"tree_count": 450,
		"coast_depth": 66.0,
		"lake_radius": 22.0,
		"river_half_width": 6.8,
		"default_zoom": 135.0,
		"zoom_max": 230.0,
	},
	MapSize.MEDIUM: {
		"label": "Medium",
		"size": Vector2(640.0, 640.0),
		"grid_res": 280,
		"tree_count": 750,
		"coast_depth": 88.0,
		"lake_radius": 28.0,
		"river_half_width": 8.0,
		"default_zoom": 165.0,
		"zoom_max": 300.0,
	},
	MapSize.LARGE: {
		"label": "Large",
		"size": Vector2(840.0, 840.0),
		"grid_res": 320,
		"tree_count": 1150,
		"coast_depth": 112.0,
		"lake_radius": 35.0,
		"river_half_width": 9.2,
		"default_zoom": 205.0,
		"zoom_max": 380.0,
	},
}

@export var map_size_preset: MapSize = MapSize.MEDIUM
@export var map_size: Vector2 = Vector2(640.0, 640.0)
@export var grid_res: int = 280
@export var water_level_y: float = -0.15
@export var water_bed_y: float = -0.65
@export var sand_width: float = 4.5
@export var coast_depth: float = 88.0
@export var river_half_width: float = 8.0
@export var spawn_lake: bool = true
@export var include_river: bool = true
@export var include_coast: bool = true
@export var lake_radius: float = 28.0
@export var tree_count: int = 750
@export var min_shore_clearance: float = 3.0

@export var grass_light := Color(0.45, 0.58, 0.27)
@export var grass_dark := Color(0.36, 0.49, 0.20)
@export var sand_color := Color(0.84, 0.79, 0.63)
@export var water_color := Color(0.29, 0.61, 0.78)

@export var tree_palette: Array[Color] = [
	Color(0.35, 0.54, 0.17),
	Color(0.30, 0.48, 0.14),
	Color(0.41, 0.59, 0.21),
	Color(0.26, 0.44, 0.13),
]

var current_seed: int = 0
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _coast_noise := FastNoiseLite.new()
var _cells: PackedByteArray
var _dist_to_water: PackedFloat32Array
var _cached_water_size: Vector2 = Vector2.ZERO

var _terrain_mesh_inst: MeshInstance3D
var _water_mesh_inst: MeshInstance3D
var _trees_multimesh_inst: MultiMeshInstance3D
var _conifer_multimesh_inst: MultiMeshInstance3D

var _cached_terrain_mat: StandardMaterial3D
var _cached_tree_mesh: ArrayMesh
var _cached_conifer_mesh: ArrayMesh
var _cached_indices: PackedInt32Array
var _cached_index_res: int = -1

var _tree_transforms: Array[Transform3D] = []
var _tree_colors: Array[Color] = []
var _tree_is_conifer: PackedByteArray = PackedByteArray()


func _ready() -> void:
	apply_map_size_preset(map_size_preset)
	_setup_nodes()
	generate_map(12345)


static func get_preset_config(preset: MapSize) -> Dictionary:
	return MAP_SIZE_PRESETS.get(preset, MAP_SIZE_PRESETS[MapSize.MEDIUM])


func apply_map_size_preset(preset: MapSize) -> void:
	map_size_preset = preset
	var cfg := get_preset_config(preset)
	map_size = cfg["size"]
	grid_res = int(cfg["grid_res"])
	tree_count = int(cfg["tree_count"])
	coast_depth = float(cfg["coast_depth"])
	lake_radius = float(cfg["lake_radius"])
	river_half_width = float(cfg["river_half_width"])
	if _water_mesh_inst != null and _cached_water_size != map_size:
		_water_mesh_inst.mesh = _build_faceted_water_mesh()
		_cached_water_size = map_size


func regenerate(custom_seed: int = -1) -> void:
	if custom_seed >= 0:
		generate_map(custom_seed)
	else:
		var temp_rng := RandomNumberGenerator.new()
		temp_rng.randomize()
		generate_map(temp_rng.randi_range(1, 999999999))


func generate_map(seed_value: int) -> void:
	var t_start := Time.get_ticks_usec()

	current_seed = seed_value
	_rng.seed = current_seed

	_noise.seed = current_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.02

	var size_scale := map_size.x / 480.0
	_coast_noise.seed = current_seed + 3137
	_coast_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_coast_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_coast_noise.fractal_octaves = 3
	_coast_noise.frequency = 0.0085 / maxf(0.5, size_scale)
	_coast_noise.fractal_lacunarity = 2.15
	_coast_noise.fractal_gain = 0.45

	if _water_mesh_inst != null and _cached_water_size != map_size:
		_water_mesh_inst.mesh = _build_faceted_water_mesh()
		_cached_water_size = map_size

	var total := grid_res * grid_res
	_cells.resize(total)
	_cells.fill(CellType.GRASS)

	var coast_edge := _rng.randi_range(0, 3) # 0: North(-Z), 1: East(+X), 2: South(+Z), 3: West(-X)
	if include_coast:
		_carve_coastline(coast_edge)
	if include_river:
		_carve_river(coast_edge)
	if spawn_lake:
		_carve_lake()

	_compute_water_distances()
	_apply_sand_transition()
	_build_ground_meshes()
	_scatter_trees()

	var elapsed_ms := float(Time.get_ticks_usec() - t_start) / 1000.0
	_print_cell_counts(elapsed_ms)


func _print_cell_counts(elapsed_ms: float) -> void:
	var grass_count := 0
	var sand_count := 0
	var water_count := 0

	for cell in _cells:
		match cell:
			CellType.GRASS:
				grass_count += 1
			CellType.SAND:
				sand_count += 1
			CellType.WATER:
				water_count += 1

	print("Seed %d (%.1f ms) -> Grass: %d | Sand: %d | Water: %d | Total: %d" % [
		current_seed,
		elapsed_ms,
		grass_count,
		sand_count,
		water_count,
		_cells.size()
	])


func is_land_at_world(world_pos: Vector3) -> bool:
	var idx := _world_to_index(world_pos.x, world_pos.z)
	if idx < 0:
		return false
	return _cells[idx] != CellType.WATER


func is_grass_at_world(world_pos: Vector3) -> bool:
	var idx := _world_to_index(world_pos.x, world_pos.z)
	if idx < 0:
		return false
	return _cells[idx] == CellType.GRASS


func remove_trees_near_segment(a: Vector2, b: Vector2, clearance: float) -> void:
	if _tree_transforms.is_empty():
		return

	var clearance_sq := clearance * clearance
	var kept_transforms: Array[Transform3D] = []
	var kept_colors: Array[Color] = []
	var kept_conifer := PackedByteArray()
	var removed_any := false

	for i in range(_tree_transforms.size()):
		var pos3 := _tree_transforms[i].origin
		var p := Vector2(pos3.x, pos3.z)
		if _dist_sq_point_to_segment(p, a, b) <= clearance_sq:
			removed_any = true
		else:
			kept_transforms.append(_tree_transforms[i])
			kept_colors.append(_tree_colors[i])
			kept_conifer.append(_tree_is_conifer[i] if i < _tree_is_conifer.size() else 0)

	if removed_any:
		_tree_transforms = kept_transforms
		_tree_colors = kept_colors
		_tree_is_conifer = kept_conifer
		_rebuild_tree_multimesh()


func remove_trees_in_polygon(poly: PackedVector2Array) -> void:
	if _tree_transforms.is_empty() or poly.size() < 3:
		return

	var kept_transforms: Array[Transform3D] = []
	var kept_colors: Array[Color] = []
	var kept_conifer := PackedByteArray()
	var removed_any := false

	for i in range(_tree_transforms.size()):
		var pos3 := _tree_transforms[i].origin
		var p := Vector2(pos3.x, pos3.z)
		if Geometry2D.is_point_in_polygon(p, poly):
			removed_any = true
		else:
			kept_transforms.append(_tree_transforms[i])
			kept_colors.append(_tree_colors[i])
			kept_conifer.append(_tree_is_conifer[i] if i < _tree_is_conifer.size() else 0)

	if removed_any:
		_tree_transforms = kept_transforms
		_tree_colors = kept_colors
		_tree_is_conifer = kept_conifer
		_rebuild_tree_multimesh()


func _setup_nodes() -> void:
	_terrain_mesh_inst = get_node_or_null("TerrainMesh") as MeshInstance3D
	if not _terrain_mesh_inst:
		_terrain_mesh_inst = MeshInstance3D.new()
		_terrain_mesh_inst.name = "TerrainMesh"
		add_child(_terrain_mesh_inst)

	_cached_terrain_mat = StandardMaterial3D.new()
	_cached_terrain_mat.vertex_color_use_as_albedo = true
	_cached_terrain_mat.roughness = 1.0
	_cached_terrain_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_terrain_mesh_inst.material_override = _cached_terrain_mat

	_water_mesh_inst = get_node_or_null("WaterMesh") as MeshInstance3D
	if not _water_mesh_inst:
		_water_mesh_inst = MeshInstance3D.new()
		_water_mesh_inst.name = "WaterMesh"
		add_child(_water_mesh_inst)

	_water_mesh_inst.mesh = _build_faceted_water_mesh()
	_cached_water_size = map_size
	_water_mesh_inst.position = Vector3(0.0, water_level_y, 0.0)

	_trees_multimesh_inst = get_node_or_null("TreeMultiMesh") as MultiMeshInstance3D
	if not _trees_multimesh_inst:
		_trees_multimesh_inst = MultiMeshInstance3D.new()
		_trees_multimesh_inst.name = "TreeMultiMesh"
		add_child(_trees_multimesh_inst)

	_conifer_multimesh_inst = get_node_or_null("ConiferTreeMultiMesh") as MultiMeshInstance3D
	if not _conifer_multimesh_inst:
		_conifer_multimesh_inst = MultiMeshInstance3D.new()
		_conifer_multimesh_inst.name = "ConiferTreeMultiMesh"
		add_child(_conifer_multimesh_inst)

	_cached_tree_mesh = RenderingAssets.get_broadleaf_tree_mesh()
	_cached_conifer_mesh = RenderingAssets.get_conifer_tree_mesh()


func _carve_coastline(edge: int) -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)

	# 0: Sheltered Harbor Bay, 1: Corner Peninsula (2-edge), 2: Deep Tidal Inlet/Fjord, 3: Headlands & Archipelago
	var archetype := _rng.randi_range(0, 3)
	var bay_u := _rng.randf_range(0.28, 0.72)
	var bay_width := _rng.randf_range(0.14, 0.22)
	var phase := _rng.randf_range(0.0, TAU)
	var lobe_freq := _rng.randf_range(2.2, 3.6)
	var corner_edge := (edge + (1 if _rng.randf() < 0.5 else 3)) % 4
	var base_depth := coast_depth
	var noise_amp := coast_depth * (0.48 if archetype == 3 else 0.36)

	for gz in range(grid_res):
		var wz := float(gz) * step_z - half_d
		var row_offset := gz * grid_res
		for gx in range(grid_res):
			var wx := float(gx) * step_x - half_w
			var edge_dist := _edge_distance(edge, wx, wz, half_w, half_d)
			var along_u := _edge_along_u(edge, wx, wz, half_w, half_d)

			# Multi-octave FBM coastline variation + finer cove crags
			var macro_n := _coast_noise.get_noise_2d(wx, wz)
			var detail_n := _noise.get_noise_2d(wx * 0.55, wz * 0.55)
			var wobble := macro_n * noise_amp + detail_n * (coast_depth * 0.12)

			var target_depth := base_depth
			match archetype:
				0: # Sheltered Harbor Bay flanked by sweeping headlands
					var du := (along_u - bay_u) / bay_width
					var bay_indent := exp(-du * du) * (base_depth * 0.95)
					var headland_l := exp(-pow((along_u - (bay_u - bay_width * 1.45)) / (bay_width * 0.75), 2.0))
					var headland_r := exp(-pow((along_u - (bay_u + bay_width * 1.45)) / (bay_width * 0.75), 2.0))
					target_depth = base_depth * 0.85 + bay_indent - (headland_l + headland_r) * (base_depth * 0.34)
				1: # Corner Peninsula: smooth union of two adjacent coastal edges
					var d2 := _edge_distance(corner_edge, wx, wz, half_w, half_d)
					var k := base_depth * 0.85
					var h := clampf(0.5 + 0.5 * (d2 - edge_dist) / maxf(1.0, k), 0.0, 1.0)
					edge_dist = lerpf(d2, edge_dist, h) - k * h * (1.0 - h)
					target_depth = base_depth * 0.74
				2: # Deep Tidal Inlet / Fjord
					target_depth = base_depth * 0.78 + sin(along_u * TAU * 1.5 + phase) * (base_depth * 0.18)
				3: # Headlands & Coves Archipelago
					var lobes := sin(along_u * TAU * lobe_freq + phase) * (base_depth * 0.34)
					var sub_lobes := cos(along_u * TAU * (lobe_freq * 1.7) - phase) * (base_depth * 0.16)
					target_depth = base_depth * 0.95 + lobes + sub_lobes

			if edge_dist + wobble < target_depth:
				_cells[row_offset + gx] = CellType.WATER

	# Archetype 2: Carve 1-2 winding tidal inlets reaching inland
	if archetype == 2:
		var inlet_count := _rng.randi_range(1, 2)
		for idx_i in range(inlet_count):
			var u_in := _rng.randf_range(0.22, 0.78) if inlet_count == 1 else (0.28 + float(idx_i) * 0.44 + _rng.randf_range(-0.08, 0.08))
			_carve_coastal_inlet(edge, u_in, base_depth * _rng.randf_range(1.9, 2.7))

	# Archetypes 2 & 3: Add 1-4 scenic offshore islets/sandbars
	if archetype == 2 or archetype == 3:
		var islet_count := _rng.randi_range(1, 2) if archetype == 2 else _rng.randi_range(2, 4)
		_raise_offshore_islets(edge, islet_count, base_depth)


func _edge_distance(edge: int, wx: float, wz: float, half_w: float, half_d: float) -> float:
	match edge:
		0: return wz + half_d
		1: return half_w - wx
		2: return half_d - wz
		_: return wx + half_w


func _edge_along_u(edge: int, wx: float, wz: float, half_w: float, half_d: float) -> float:
	match edge:
		0, 2: return clampf((wx + half_w) / maxf(1.0, map_size.x), 0.0, 1.0)
		_: return clampf((wz + half_d) / maxf(1.0, map_size.y), 0.0, 1.0)


func _carve_coastal_inlet(edge: int, along_u: float, reach: float) -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var mouth := Vector2.ZERO
	var inward := Vector2.ZERO
	match edge:
		0:
			mouth = Vector2(lerpf(-half_w, half_w, along_u), -half_d)
			inward = Vector2(0.0, 1.0)
		1:
			mouth = Vector2(half_w, lerpf(-half_d, half_d, along_u))
			inward = Vector2(-1.0, 0.0)
		2:
			mouth = Vector2(lerpf(-half_w, half_w, along_u), half_d)
			inward = Vector2(0.0, -1.0)
		_:
			mouth = Vector2(-half_w, lerpf(-half_d, half_d, along_u))
			inward = Vector2(1.0, 0.0)

	var perp := Vector2(-inward.y, inward.x)
	var swing := _rng.randf_range(16.0, 32.0) * (map_size.x / 480.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var mouth_r := coast_depth * _rng.randf_range(0.24, 0.34)
	var tip_r := river_half_width * _rng.randf_range(1.1, 1.5)
	var steps := 24
	var pts := PackedVector2Array()
	var radii := PackedFloat32Array()
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p := mouth + inward * (t * reach) + perp * (sin(t * PI * 1.35) * swing * t)
		pts.append(p)
		radii.append(lerpf(mouth_r, tip_r, pow(t, 0.75)))
	_rasterize_variable_water_polyline(pts, radii)


func _raise_offshore_islets(edge: int, count: int, base_depth: float) -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)

	for _i in range(count):
		var u := _rng.randf_range(0.14, 0.86)
		var d_off := _rng.randf_range(base_depth * 0.24, base_depth * 0.62)
		var center := Vector2.ZERO
		match edge:
			0: center = Vector2(lerpf(-half_w, half_w, u), -half_d + d_off)
			1: center = Vector2(half_w - d_off, lerpf(-half_d, half_d, u))
			2: center = Vector2(lerpf(-half_w, half_w, u), half_d - d_off)
			_: center = Vector2(-half_w + d_off, lerpf(-half_d, half_d, u))

		var rad := _rng.randf_range(9.0, 18.0) * (map_size.x / 480.0)
		var max_r := rad * 1.4
		var gx0 := clampi(int(floor((center.x - max_r + half_w) / step_x)), 0, grid_res - 1)
		var gx1 := clampi(int(ceil((center.x + max_r + half_w) / step_x)), 0, grid_res - 1)
		var gz0 := clampi(int(floor((center.y - max_r + half_d) / step_z)), 0, grid_res - 1)
		var gz1 := clampi(int(ceil((center.y + max_r + half_d) / step_z)), 0, grid_res - 1)
		var phase_i := _rng.randf_range(0.0, TAU)
		for gz in range(gz0, gz1 + 1):
			var wz := float(gz) * step_z - half_d
			var row_offset := gz * grid_res
			for gx in range(gx0, gx1 + 1):
				var wx := float(gx) * step_x - half_w
				var dx := wx - center.x
				var dz := wz - center.y
				var ang := atan2(dz, dx)
				var mod := 1.0 + 0.22 * sin(ang * 2.0 + phase_i) + 0.14 * _noise.get_noise_2d(wx * 1.2, wz * 1.2)
				var r := rad * mod
				if dx * dx + dz * dz <= r * r:
					_cells[row_offset + gx] = CellType.GRASS


func _carve_river(coast_edge: int) -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var map_span := minf(map_size.x, map_size.y)

	var start := Vector2.ZERO
	var target := Vector2.ZERO
	var perp_offset := _rng.randf_range(-0.34, 0.34)

	match coast_edge:
		0:
			start = Vector2(perp_offset * half_w, half_d)
			target = Vector2(_rng.randf_range(-0.30, 0.30) * half_w, -half_d)
		1:
			start = Vector2(-half_w, perp_offset * half_d)
			target = Vector2(half_w, _rng.randf_range(-0.30, 0.30) * half_d)
		2:
			start = Vector2(perp_offset * half_w, -half_d)
			target = Vector2(_rng.randf_range(-0.30, 0.30) * half_w, half_d)
		3:
			start = Vector2(half_w, perp_offset * half_d)
			target = Vector2(-half_w, _rng.randf_range(-0.30, 0.30) * half_d)

	# Continuous meander spectrum per seed: 0.0 (gentle) -> 0.5 (winding S-bends) -> 1.0 (deep loops)
	var meander := _rng.randf()
	var phase := _rng.randf_range(0.0, TAU)
	var phase2 := _rng.randf_range(0.0, TAU)
	var river_pts := PackedVector2Array()

	if meander < 0.32:
		# Gentle sweeping route (similar to classic river, scaled cleanly to map size)
		var steps := clampi(int(round(map_span / 6.5)), 56, 110)
		var dir := (target - start).normalized()
		var normal := Vector2(-dir.y, dir.x)
		var amp := lerpf(0.055, 0.115, meander / 0.32) * map_span
		var freq := _rng.randf_range(1.1, 1.6)
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var base_pt := start.lerp(target, t)
			var env := sin(t * PI)
			var curve := sin(t * TAU * freq + phase) * amp * env
			var n_wobble := _noise.get_noise_2d(base_pt.x * 0.65, base_pt.y * 0.65) * (map_span * 0.028) * env
			river_pts.append(base_pt + normal * (curve + n_wobble))
	else:
		# Curvilinear heading-walk meander for authentic wide S-bends & horseshoe loops
		var m_t := clampf((meander - 0.32) / 0.68, 0.0, 1.0)
		var max_swing_rad := lerpf(deg_to_rad(46.0), deg_to_rad(82.0), m_t)
		var wave_cycles := lerpf(1.65, 2.85, m_t)
		var step_len := clampf(map_span / 95.0, 4.5, 8.5)
		var max_steps := int(ceil((start.distance_to(target) * lerpf(1.45, 2.15, m_t)) / step_len))
		var margin := maxf(26.0, river_half_width * 3.5)

		var pos := start
		var heading := (target - start).angle()
		river_pts.append(pos)

		for i in range(1, max_steps + 1):
			var to_target := target - pos
			var dist_rem := to_target.length()
			if dist_rem <= step_len * 1.15:
				river_pts.append(target)
				break

			var prog := clampf(1.0 - (dist_rem / maxf(1.0, start.distance_to(target))), 0.0, 1.0)
			var base_ang := to_target.angle()
			# Envelope tapers meanders gently at source and strongly near the river mouth
			var env := sin(clampf(prog, 0.0, 1.0) * PI)
			var wave := (
				sin(prog * TAU * wave_cycles + phase) * 0.78
				+ sin(prog * TAU * (wave_cycles * 1.85) + phase2) * 0.22
			)
			var n_ang := _noise.get_noise_2d(pos.x * 0.45, pos.y * 0.45) * 0.28
			var desired_ang := base_ang + clampf(wave + n_ang, -1.15, 1.15) * max_swing_rad * env
			if prog > 0.80:
				var home_t := clampf((prog - 0.80) / 0.20, 0.0, 1.0)
				desired_ang = lerp_angle(desired_ang, base_ang, home_t * home_t)

			heading = lerp_angle(heading, desired_ang, 0.32)
			var next_pos := pos + Vector2.from_angle(heading) * step_len

			# Softly keep mid-course meanders away from side borders
			if prog > 0.06 and prog < 0.90:
				match coast_edge:
					0, 2:
						next_pos.x = clampf(next_pos.x, -half_w + margin, half_w - margin)
					_:
						next_pos.y = clampf(next_pos.y, -half_d + margin, half_d - margin)

			pos = next_pos
			river_pts.append(pos)

		if river_pts[river_pts.size() - 1].distance_to(target) > step_len * 1.5:
			var last_p := river_pts[river_pts.size() - 1]
			var bridge_steps := maxi(2, int(ceil(last_p.distance_to(target) / step_len)))
			for b_i in range(1, bridge_steps + 1):
				river_pts.append(last_p.lerp(target, float(b_i) / float(bridge_steps)))

	# Build per-vertex river widths with subtle organic variation & estuary mouth flare
	var radii := PackedFloat32Array()
	var n_pts := river_pts.size()
	radii.resize(n_pts)
	for i in range(n_pts):
		var t := float(i) / float(maxi(1, n_pts - 1))
		var width_mod := 1.0 + 0.16 * sin(t * TAU * 3.0 + phase)
		var mouth_flare := 1.0
		if include_coast and t > 0.84:
			var u := (t - 0.84) / 0.16
			mouth_flare = 1.0 + u * u * 0.72
		radii[i] = river_half_width * width_mod * mouth_flare

	_rasterize_variable_water_polyline(river_pts, radii)


func _rasterize_variable_water_polyline(pts: PackedVector2Array, radii: PackedFloat32Array) -> void:
	if pts.size() < 2 or radii.size() < pts.size():
		return
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)
	var inv_step_x := 1.0 / step_x
	var inv_step_z := 1.0 / step_z

	for i in range(pts.size() - 1):
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var r_seg := maxf(radii[i], radii[i + 1])
		var r_sq := r_seg * r_seg
		var min_x := minf(p0.x, p1.x) - r_seg
		var max_x := maxf(p0.x, p1.x) + r_seg
		var min_z := minf(p0.y, p1.y) - r_seg
		var max_z := maxf(p0.y, p1.y) + r_seg

		var gx0 := clampi(int(floor((min_x + half_w) * inv_step_x)), 0, grid_res - 1)
		var gx1 := clampi(int(ceil((max_x + half_w) * inv_step_x)), 0, grid_res - 1)
		var gz0 := clampi(int(floor((min_z + half_d) * inv_step_z)), 0, grid_res - 1)
		var gz1 := clampi(int(ceil((max_z + half_d) * inv_step_z)), 0, grid_res - 1)

		for gz in range(gz0, gz1 + 1):
			var wz := float(gz) * step_z - half_d
			var row_offset := gz * grid_res
			for gx in range(gx0, gx1 + 1):
				var idx := row_offset + gx
				if _cells[idx] == CellType.WATER:
					continue
				var wx := float(gx) * step_x - half_w
				if _dist_sq_point_to_segment(Vector2(wx, wz), p0, p1) <= r_sq:
					_cells[idx] = CellType.WATER


func _carve_lake() -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var margin := maxf(45.0, lake_radius * 1.8)
	var center := Vector2(
		_rng.randf_range(-half_w + margin, half_w - margin),
		_rng.randf_range(-half_d + margin, half_d - margin)
	)

	var max_r := lake_radius * 1.45
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)

	var gx0 := clampi(int(floor((center.x - max_r + half_w) / step_x)), 0, grid_res - 1)
	var gx1 := clampi(int(ceil((center.x + max_r + half_w) / step_x)), 0, grid_res - 1)
	var gz0 := clampi(int(floor((center.y - max_r + half_d) / step_z)), 0, grid_res - 1)
	var gz1 := clampi(int(ceil((center.y + max_r + half_d) / step_z)), 0, grid_res - 1)

	for gz in range(gz0, gz1 + 1):
		var wz := float(gz) * step_z - half_d
		var row_offset := gz * grid_res
		for gx in range(gx0, gx1 + 1):
			var wx := float(gx) * step_x - half_w
			var dx := wx - center.x
			var dz := wz - center.y
			var angle := atan2(dz, dx)
			var radial_mod := 1.0 + 0.25 * sin(angle * 3.0 + current_seed) + 0.15 * _noise.get_noise_2d(wx * 1.5, wz * 1.5)
			var r := lake_radius * radial_mod
			if (dx * dx + dz * dz) <= r * r:
				_cells[row_offset + gx] = CellType.WATER


func _compute_water_distances() -> void:
	# O(N) 2-pass Chamfer Euclidean distance transform
	var total := grid_res * grid_res
	_dist_to_water.resize(total)

	var cell_w := map_size.x / float(grid_res - 1)
	var cell_d := map_size.y / float(grid_res - 1)
	var diag := sqrt(cell_w * cell_w + cell_d * cell_d)

	for i in range(total):
		_dist_to_water[i] = 0.0 if _cells[i] == CellType.WATER else 9999.0

	# Pass 1: Top-Left -> Bottom-Right
	for gz in range(grid_res):
		var row := gz * grid_res
		var has_up := gz > 0
		var up_row := (gz - 1) * grid_res
		for gx in range(grid_res):
			var idx := row + gx
			var d := _dist_to_water[idx]
			if d == 0.0:
				continue
			if gx > 0:
				d = minf(d, _dist_to_water[idx - 1] + cell_w)
			if has_up:
				d = minf(d, _dist_to_water[up_row + gx] + cell_d)
				if gx > 0:
					d = minf(d, _dist_to_water[up_row + gx - 1] + diag)
				if gx < grid_res - 1:
					d = minf(d, _dist_to_water[up_row + gx + 1] + diag)
			_dist_to_water[idx] = d

	# Pass 2: Bottom-Right -> Top-Left
	for gz in range(grid_res - 1, -1, -1):
		var row := gz * grid_res
		var has_down := gz < grid_res - 1
		var down_row := (gz + 1) * grid_res
		for gx in range(grid_res - 1, -1, -1):
			var idx := row + gx
			var d := _dist_to_water[idx]
			if d == 0.0:
				continue
			if gx < grid_res - 1:
				d = minf(d, _dist_to_water[idx + 1] + cell_w)
			if has_down:
				d = minf(d, _dist_to_water[down_row + gx] + cell_d)
				if gx < grid_res - 1:
					d = minf(d, _dist_to_water[down_row + gx + 1] + diag)
				if gx > 0:
					d = minf(d, _dist_to_water[down_row + gx - 1] + diag)
			_dist_to_water[idx] = d


func _apply_sand_transition() -> void:
	for i in range(_cells.size()):
		if _cells[i] == CellType.GRASS and _dist_to_water[i] <= sand_width:
			_cells[i] = CellType.SAND


func _build_ground_meshes() -> void:
	var vert_count := grid_res * grid_res
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(vert_count)
	normals.resize(vert_count)
	colors.resize(vert_count)

	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)

	var bed_color := sand_color.darkened(0.35)
	var damp_limit := sand_width + 2.5

	# 1. Compute shared vertex positions and colors once per grid point
	var raw_heights := PackedFloat32Array()
	raw_heights.resize(vert_count)
	for i in range(vert_count):
		raw_heights[i] = water_bed_y if _cells[i] == CellType.WATER else 0.0

	# Soften only immediate shoreline bank vertices (keeping GRASS strictly flat at y = 0.0)
	# so diagonal riverbanks bevel smoothly instead of stair-stepping across the terrain grid.
	var smooth_heights := raw_heights.duplicate()
	for gz in range(1, grid_res - 1):
		var row := gz * grid_res
		var up_row := (gz - 1) * grid_res
		var dn_row := (gz + 1) * grid_res
		for gx in range(1, grid_res - 1):
			var idx := row + gx
			if _cells[idx] == CellType.GRASS:
				continue
			if _cells[idx] == CellType.SAND and _dist_to_water[idx] > 2.6:
				continue
			var avg := (
				raw_heights[idx] * 2.0
				+ raw_heights[idx - 1] + raw_heights[idx + 1]
				+ raw_heights[up_row + gx] + raw_heights[dn_row + gx]
				+ (raw_heights[up_row + gx - 1] + raw_heights[up_row + gx + 1] + raw_heights[dn_row + gx - 1] + raw_heights[dn_row + gx + 1]) * 0.5
			) / 8.0
			smooth_heights[idx] = avg

	for gz in range(grid_res):
		var wz := float(gz) * step_z - half_d
		var row := gz * grid_res
		for gx in range(grid_res):
			var wx := float(gx) * step_x - half_w
			var idx := row + gx
			var c_type := _cells[idx]
			verts[idx] = Vector3(wx, smooth_heights[idx], wz)

			if c_type == CellType.WATER:
				colors[idx] = bed_color
			elif c_type == CellType.SAND:
				var n_sand := _noise.get_noise_2d(float(gx) * 3.0, float(gz) * 3.0) * 0.04
				colors[idx] = sand_color.lightened(n_sand)
			else:
				var t := clampf((_noise.get_noise_2d(wx * 1.4, wz * 1.4) + 1.0) * 0.5, 0.0, 1.0)
				var gc := grass_dark.lerp(grass_light, t)
				if _dist_to_water[idx] <= damp_limit:
					gc = gc.darkened(0.08)
				colors[idx] = gc

	# 2. Fast analytical normals from height differences
	var two_step_x := 2.0 * step_x
	var two_step_z := 2.0 * step_z
	for gz in range(grid_res):
		var row := gz * grid_res
		var up_row := maxi(0, gz - 1) * grid_res
		var down_row := mini(grid_res - 1, gz + 1) * grid_res
		for gx in range(grid_res):
			var idx := row + gx
			var yL := verts[row + maxi(0, gx - 1)].y
			var yR := verts[row + mini(grid_res - 1, gx + 1)].y
			var yU := verts[up_row + gx].y
			var yD := verts[down_row + gx].y
			normals[idx] = Vector3((yL - yR) * two_step_z, two_step_x * two_step_z, (yU - yD) * two_step_x).normalized()

	# 3. Reuse cached index buffer unless grid_res changed
	if _cached_index_res != grid_res:
		_cached_index_res = grid_res
		var quad_count := (grid_res - 1) * (grid_res - 1)
		_cached_indices.resize(quad_count * 6)
		var ptr := 0
		for gz in range(grid_res - 1):
			var row := gz * grid_res
			var next_row := (gz + 1) * grid_res
			for gx in range(grid_res - 1):
				var i00 := row + gx
				var i10 := i00 + 1
				var i01 := next_row + gx
				var i11 := i01 + 1

				_cached_indices[ptr] = i00
				_cached_indices[ptr + 1] = i10
				_cached_indices[ptr + 2] = i11
				_cached_indices[ptr + 3] = i00
				_cached_indices[ptr + 4] = i11
				_cached_indices[ptr + 5] = i01
				ptr += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _cached_indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_terrain_mesh_inst.mesh = mesh
	_water_mesh_inst.position = Vector3(0.0, water_level_y, 0.0)


func _build_faceted_water_mesh() -> ArrayMesh:
	# Flat-shaded triangulated low-poly water surface with subtle facet normals & turquoise/azure variation.
	const WATER_RES := 68
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var cell_x := map_size.x / float(WATER_RES)
	var cell_z := map_size.y / float(WATER_RES)

	var pts: Array[Vector3] = []
	pts.resize((WATER_RES + 1) * (WATER_RES + 1))

	for gz in range(WATER_RES + 1):
		for gx in range(WATER_RES + 1):
			var wx := float(gx) * cell_x - half_w
			var wz := float(gz) * cell_z - half_d
			var wy := 0.0
			if gx > 0 and gx < WATER_RES and gz > 0 and gz < WATER_RES:
				var h1: float = sin(float(gx) * 12.9898 + float(gz) * 78.233) * 43758.5453
				var h2: float = sin(float(gx) * 39.3467 + float(gz) * 11.135) * 24634.6345
				var jx: float = (h1 - floorf(h1) - 0.5) * cell_x * 0.52
				var jz: float = (h2 - floorf(h2) - 0.5) * cell_z * 0.52
				wx += jx
				wz += jz
				wy = sin(wx * 0.14 + wz * 0.11) * 0.022 + cos(wx * 0.09 - wz * 0.17) * 0.016
			pts[gz * (WATER_RES + 1) + gx] = Vector3(wx, wy, wz)

	var tri_count := WATER_RES * WATER_RES * 2
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(tri_count * 3)
	normals.resize(tri_count * 3)
	colors.resize(tri_count * 3)

	var base_deep := water_color.darkened(0.06)
	var base_bright := water_color.lightened(0.11)
	var ptr := 0

	for gz in range(WATER_RES):
		var row0 := gz * (WATER_RES + 1)
		var row1 := (gz + 1) * (WATER_RES + 1)
		for gx in range(WATER_RES):
			var p00 := pts[row0 + gx]
			var p10 := pts[row0 + gx + 1]
			var p01 := pts[row1 + gx]
			var p11 := pts[row1 + gx + 1]

			var flip := ((gx + gz) & 1) == 1
			var tris: Array = (
				[[p00, p10, p01], [p10, p11, p01]]
				if flip
				else [[p00, p10, p11], [p00, p11, p01]]
			)

			for t_i in range(2):
				var a: Vector3 = tris[t_i][0]
				var b: Vector3 = tris[t_i][1]
				var c: Vector3 = tris[t_i][2]
				# Ensure CW winding in Godot (+Y outward normal -> (b - a).cross(c - a).y < 0)
				if (b - a).cross(c - a).y > 0.0:
					var tmp := b
					b = c
					c = tmp
				var n := (c - a).cross(b - a).normalized()
				var cent := (a + b + c) / 3.0
				var h: float = sin(cent.x * 0.37 + cent.z * 0.53 + float(t_i) * 1.9) * 43758.5453
				var frac: float = h - floorf(h)
				var col := base_deep.lerp(base_bright, frac)

				verts[ptr] = a; verts[ptr + 1] = b; verts[ptr + 2] = c
				normals[ptr] = n; normals[ptr + 1] = n; normals[ptr + 2] = n
				colors[ptr] = col; colors[ptr + 1] = col; colors[ptr + 2] = col
				ptr += 3

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, RenderingAssets.get_water_material())
	return mesh


func _scatter_trees() -> void:
	_tree_transforms.clear()
	_tree_colors.clear()
	_tree_is_conifer.clear()

	var attempts := tree_count * 12
	var half_w := map_size.x * 0.5 - 6.0
	var half_d := map_size.y * 0.5 - 6.0
	var clearance := sand_width + min_shore_clearance

	for _i in range(attempts):
		if _tree_transforms.size() >= tree_count:
			break
		var x := _rng.randf_range(-half_w, half_w)
		var z := _rng.randf_range(-half_d, half_d)
		var idx := _world_to_index(x, z)
		if idx < 0:
			continue
		if _cells[idx] != CellType.GRASS:
			continue
		if _dist_to_water[idx] < clearance:
			continue

		var cluster_val := (_noise.get_noise_2d(x * 2.2 + 100.0, z * 2.2 - 100.0) + 1.0) * 0.5
		if _rng.randf() > lerpf(0.18, 0.92, cluster_val):
			continue

		var species_val := (_noise.get_noise_2d(x * 1.4 - 45.0, z * 1.4 + 60.0) + 1.0) * 0.5
		var is_conifer := _rng.randf() < lerpf(0.14, 0.42, species_val)
		var s := _rng.randf_range(0.75, 1.32)
		var tree_basis := Basis.from_euler(Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(s, s * _rng.randf_range(0.92, 1.14), s))
		_tree_transforms.append(Transform3D(tree_basis, Vector3(x, 0.0, z)))
		_tree_is_conifer.append(1 if is_conifer else 0)

		if is_conifer:
			_tree_colors.append(RenderingAssets.pick_tree_color(_rng, true))
		else:
			var base_c := tree_palette[_rng.randi_range(0, tree_palette.size() - 1)]
			_tree_colors.append(base_c.lightened(_rng.randf_range(-0.04, 0.05)))

	_rebuild_tree_multimesh()


func _rebuild_tree_multimesh() -> void:
	var bm := _trees_multimesh_inst.multimesh
	if bm == null:
		bm = MultiMesh.new()
		bm.transform_format = MultiMesh.TRANSFORM_3D
		bm.use_colors = true
		bm.mesh = _cached_tree_mesh
		_trees_multimesh_inst.multimesh = bm

	var cm := _conifer_multimesh_inst.multimesh
	if cm == null:
		cm = MultiMesh.new()
		cm.transform_format = MultiMesh.TRANSFORM_3D
		cm.use_colors = true
		cm.mesh = _cached_conifer_mesh
		_conifer_multimesh_inst.multimesh = cm

	var broad_indices := PackedInt32Array()
	var conifer_indices := PackedInt32Array()
	for i in range(_tree_transforms.size()):
		if i < _tree_is_conifer.size() and _tree_is_conifer[i] == 1:
			conifer_indices.append(i)
		else:
			broad_indices.append(i)

	bm.instance_count = broad_indices.size()
	for j in range(broad_indices.size()):
		var src := broad_indices[j]
		bm.set_instance_transform(j, _tree_transforms[src])
		bm.set_instance_color(j, _tree_colors[src])

	cm.instance_count = conifer_indices.size()
	for j in range(conifer_indices.size()):
		var src := conifer_indices[j]
		cm.set_instance_transform(j, _tree_transforms[src])
		cm.set_instance_color(j, _tree_colors[src])


func _world_to_index(x: float, z: float) -> int:
	var u := (x / map_size.x) + 0.5
	var v := (z / map_size.y) + 0.5
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return -1
	var gx := clampi(int(u * float(grid_res - 1)), 0, grid_res - 1)
	var gz := clampi(int(v * float(grid_res - 1)), 0, grid_res - 1)
	return gz * grid_res + gx


func _dist_sq_point_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq <= 0.0001:
		return p.distance_squared_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	var proj := a + ab * t
	return p.distance_squared_to(proj)

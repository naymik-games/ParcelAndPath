extends Node3D
class_name MapGenerator

enum CellType { GRASS, SAND, WATER }

@export var map_size: Vector2 = Vector2(240.0, 240.0)
@export var grid_res: int = 240
@export var water_level_y: float = -0.15
@export var water_bed_y: float = -0.65
@export var sand_width: float = 4.5
@export var coast_depth: float = 38.0
@export var river_half_width: float = 6.5
@export var spawn_lake: bool = true
@export var include_river: bool = true
@export var include_coast: bool = true
@export var lake_radius: float = 16.0
@export var tree_count: int = 450
@export var min_shore_clearance: float = 3.0

@export var grass_light := Color(0.46, 0.56, 0.24)
@export var grass_dark := Color(0.33, 0.44, 0.17)
@export var sand_color := Color(0.76, 0.70, 0.52)
@export var water_color := Color(0.22, 0.42, 0.52)

@export var tree_palette: Array[Color] = [
	Color(0.24, 0.39, 0.15),
	Color(0.30, 0.46, 0.18),
	Color(0.19, 0.33, 0.13),
	Color(0.36, 0.49, 0.20),
]

var current_seed: int = 0
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _cells: PackedByteArray
var _dist_to_water: PackedFloat32Array

var _terrain_mesh_inst: MeshInstance3D
var _water_mesh_inst: MeshInstance3D
var _trees_multimesh_inst: MultiMeshInstance3D

var _cached_terrain_mat: StandardMaterial3D
var _cached_tree_mesh: ArrayMesh
var _cached_indices: PackedInt32Array
var _cached_index_res: int = -1

var _tree_transforms: Array[Transform3D] = []
var _tree_colors: Array[Color] = []


func _ready() -> void:
	_setup_nodes()
	generate_map(12345)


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
	var removed_any := false

	for i in range(_tree_transforms.size()):
		var pos3 := _tree_transforms[i].origin
		var p := Vector2(pos3.x, pos3.z)
		if _dist_sq_point_to_segment(p, a, b) <= clearance_sq:
			removed_any = true
		else:
			kept_transforms.append(_tree_transforms[i])
			kept_colors.append(_tree_colors[i])

	if removed_any:
		_tree_transforms = kept_transforms
		_tree_colors = kept_colors
		_rebuild_tree_multimesh()


func remove_trees_in_polygon(poly: PackedVector2Array) -> void:
	if _tree_transforms.is_empty() or poly.size() < 3:
		return

	var kept_transforms: Array[Transform3D] = []
	var kept_colors: Array[Color] = []
	var removed_any := false

	for i in range(_tree_transforms.size()):
		var pos3 := _tree_transforms[i].origin
		var p := Vector2(pos3.x, pos3.z)
		if Geometry2D.is_point_in_polygon(p, poly):
			removed_any = true
		else:
			kept_transforms.append(_tree_transforms[i])
			kept_colors.append(_tree_colors[i])

	if removed_any:
		_tree_transforms = kept_transforms
		_tree_colors = kept_colors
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

	var water_mesh := PlaneMesh.new()
	water_mesh.size = map_size
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.18, 0.44, 0.58)
	water_mat.roughness = 0.2
	water_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	water_mesh.material = water_mat
	_water_mesh_inst.mesh = water_mesh
	_water_mesh_inst.position = Vector3(0.0, water_level_y, 0.0)

	_trees_multimesh_inst = get_node_or_null("TreeMultiMesh") as MultiMeshInstance3D
	if not _trees_multimesh_inst:
		_trees_multimesh_inst = MultiMeshInstance3D.new()
		_trees_multimesh_inst.name = "TreeMultiMesh"
		add_child(_trees_multimesh_inst)

	_cached_tree_mesh = _create_low_poly_tree_mesh()
	var tree_mat := StandardMaterial3D.new()
	tree_mat.vertex_color_use_as_albedo = true
	tree_mat.roughness = 0.85
	_cached_tree_mesh.surface_set_material(0, tree_mat)


func _carve_coastline(edge: int) -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)

	for gz in range(grid_res):
		var wz := float(gz) * step_z - half_d
		var row_offset := gz * grid_res
		for gx in range(grid_res):
			var wx := float(gx) * step_x - half_w
			var edge_dist := 0.0
			match edge:
				0: edge_dist = wz + half_d
				1: edge_dist = half_w - wx
				2: edge_dist = half_d - wz
				3: edge_dist = wx + half_w

			var wobble := _noise.get_noise_2d(wx * 0.6, wz * 0.6) * 14.0
			if edge_dist + wobble < coast_depth:
				_cells[row_offset + gx] = CellType.WATER


func _carve_river(coast_edge: int) -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5

	var start := Vector2.ZERO
	var target := Vector2.ZERO
	var perp_offset := _rng.randf_range(-0.35, 0.35)

	match coast_edge:
		0:
			start = Vector2(perp_offset * half_w, half_d)
			target = Vector2(_rng.randf_range(-0.3, 0.3) * half_w, -half_d)
		1:
			start = Vector2(-half_w, perp_offset * half_d)
			target = Vector2(half_w, _rng.randf_range(-0.3, 0.3) * half_d)
		2:
			start = Vector2(perp_offset * half_w, -half_d)
			target = Vector2(_rng.randf_range(-0.3, 0.3) * half_w, half_d)
		3:
			start = Vector2(half_w, perp_offset * half_d)
			target = Vector2(-half_w, _rng.randf_range(-0.3, 0.3) * half_d)

	var river_pts := PackedVector2Array()
	var steps := 36
	var dir := (target - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var phase := _rng.randf_range(0.0, TAU)
	var amp := _rng.randf_range(14.0, 26.0)

	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var base_pt := start.lerp(target, t)
		var curve := sin(t * TAU * 1.5 + phase) * amp * sin(t * PI)
		var n_wobble := _noise.get_noise_2d(base_pt.x, base_pt.y) * 8.0
		river_pts.append(base_pt + normal * (curve + n_wobble))

	# Rasterize only cells within each river segment's bounding box
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)
	var inv_step_x := 1.0 / step_x
	var inv_step_z := 1.0 / step_z
	var river_r_sq := river_half_width * river_half_width

	for i in range(river_pts.size() - 1):
		var p0 := river_pts[i]
		var p1 := river_pts[i + 1]
		var min_x := minf(p0.x, p1.x) - river_half_width
		var max_x := maxf(p0.x, p1.x) + river_half_width
		var min_z := minf(p0.y, p1.y) - river_half_width
		var max_z := maxf(p0.y, p1.y) + river_half_width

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
				if _dist_sq_point_to_segment(Vector2(wx, wz), p0, p1) <= river_r_sq:
					_cells[idx] = CellType.WATER


func _carve_lake() -> void:
	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var margin := 45.0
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
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	verts.resize(vert_count)
	colors.resize(vert_count)
	normals.resize(vert_count)

	var half_w := map_size.x * 0.5
	var half_d := map_size.y * 0.5
	var step_x := map_size.x / float(grid_res - 1)
	var step_z := map_size.y / float(grid_res - 1)

	var bed_color := sand_color.darkened(0.35)
	var damp_limit := sand_width + 2.5

	# 1. Compute shared vertex positions and colors once per grid point
	for gz in range(grid_res):
		var wz := float(gz) * step_z - half_d
		var row := gz * grid_res
		for gx in range(grid_res):
			var wx := float(gx) * step_x - half_w
			var idx := row + gx
			var c_type := _cells[idx]

			var wy := water_bed_y if c_type == CellType.WATER else 0.0
			verts[idx] = Vector3(wx, wy, wz)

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


func _scatter_trees() -> void:
	_tree_transforms.clear()
	_tree_colors.clear()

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

		var s := _rng.randf_range(0.75, 1.35)
		var basis := Basis.from_euler(Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.15), s))
		_tree_transforms.append(Transform3D(basis, Vector3(x, 0.0, z)))

		var base_c := tree_palette[_rng.randi_range(0, tree_palette.size() - 1)]
		_tree_colors.append(base_c.lightened(_rng.randf_range(-0.05, 0.06)))

	_rebuild_tree_multimesh()


func _rebuild_tree_multimesh() -> void:
	var mm := _trees_multimesh_inst.multimesh
	if mm == null:
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _cached_tree_mesh
		_trees_multimesh_inst.multimesh = mm

	mm.instance_count = _tree_transforms.size()
	for i in range(_tree_transforms.size()):
		mm.set_instance_transform(i, _tree_transforms[i])
		mm.set_instance_color(i, _tree_colors[i])


func _create_low_poly_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var canopy := SphereMesh.new()
	canopy.radial_segments = 7
	canopy.rings = 4
	canopy.radius = 1.45
	canopy.height = 2.2
	st.append_from(canopy, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.75, 0.0)))

	var trunk := CylinderMesh.new()
	trunk.radial_segments = 6
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.24
	trunk.height = 1.0
	st.append_from(trunk, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0)))

	st.generate_normals()
	return st.commit()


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

extends RefCounted
class_name RenderingAssets

## Shared static materials and procedural low-poly prop meshes for Parcel & Path.
## Centralizes material RIDs so Godot's Mobile renderer avoids per-building material state switches.

const TREE_BROADLEAF_PALETTE: Array[Color] = [
	Color(0.35, 0.54, 0.17),
	Color(0.30, 0.48, 0.14),
	Color(0.41, 0.59, 0.21),
	Color(0.26, 0.44, 0.13),
]

const TREE_CONIFER_PALETTE: Array[Color] = [
	Color(0.20, 0.39, 0.17),
	Color(0.25, 0.44, 0.20),
	Color(0.17, 0.34, 0.15),
]

static var _building_opaque_mat: StandardMaterial3D
static var _building_glass_mat: StandardMaterial3D
static var _building_abandoned_mat: StandardMaterial3D
static var _curtain_wall_mat: ShaderMaterial
static var _curtain_wall_abandoned_mat: ShaderMaterial
static var _road_mat: StandardMaterial3D
static var _water_mat: StandardMaterial3D
static var _tree_canopy_mat: StandardMaterial3D
static var _tree_trunk_mat: StandardMaterial3D
static var _streetlight_pole_mat: StandardMaterial3D
static var _streetlight_lamp_mat: StandardMaterial3D
static var _broadleaf_tree_mesh: ArrayMesh
static var _conifer_tree_mesh: ArrayMesh
static var _streetlight_mesh: ArrayMesh


static func get_building_opaque_material() -> StandardMaterial3D:
	if _building_opaque_mat == null:
		_building_opaque_mat = StandardMaterial3D.new()
		_building_opaque_mat.vertex_color_use_as_albedo = true
		_building_opaque_mat.roughness = 0.88
		_building_opaque_mat.metallic = 0.0
		_building_opaque_mat.metallic_specular = 0.16
	return _building_opaque_mat


static func get_building_glass_material() -> StandardMaterial3D:
	if _building_glass_mat == null:
		_building_glass_mat = StandardMaterial3D.new()
		_building_glass_mat.vertex_color_use_as_albedo = true
		_building_glass_mat.roughness = 0.16
		_building_glass_mat.metallic = 0.14
		_building_glass_mat.metallic_specular = 0.68
	return _building_glass_mat


static func get_building_abandoned_material() -> StandardMaterial3D:
	if _building_abandoned_mat == null:
		_building_abandoned_mat = StandardMaterial3D.new()
		_building_abandoned_mat.vertex_color_use_as_albedo = true
		_building_abandoned_mat.roughness = 0.96
		_building_abandoned_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _building_abandoned_mat


static func get_curtain_wall_material(abandoned: bool = false) -> ShaderMaterial:
	if abandoned:
		if _curtain_wall_abandoned_mat == null:
			_curtain_wall_abandoned_mat = ShaderMaterial.new()
			_curtain_wall_abandoned_mat.shader = load("res://shaders/curtain_wall.gdshader") as Shader
			_curtain_wall_abandoned_mat.set_shader_parameter("is_abandoned", 1.0)
		return _curtain_wall_abandoned_mat
	if _curtain_wall_mat == null:
		_curtain_wall_mat = ShaderMaterial.new()
		_curtain_wall_mat.shader = load("res://shaders/curtain_wall.gdshader") as Shader
		_curtain_wall_mat.set_shader_parameter("is_abandoned", 0.0)
	return _curtain_wall_mat


static func get_road_material() -> StandardMaterial3D:
	if _road_mat == null:
		_road_mat = StandardMaterial3D.new()
		_road_mat.vertex_color_use_as_albedo = true
		_road_mat.roughness = 0.90
		_road_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _road_mat


static func get_water_material() -> StandardMaterial3D:
	if _water_mat == null:
		_water_mat = StandardMaterial3D.new()
		_water_mat.vertex_color_use_as_albedo = true
		_water_mat.roughness = 0.18
		_water_mat.metallic = 0.08
		_water_mat.metallic_specular = 0.62
	return _water_mat


static func get_streetlight_pole_material() -> StandardMaterial3D:
	if _streetlight_pole_mat == null:
		_streetlight_pole_mat = StandardMaterial3D.new()
		_streetlight_pole_mat.albedo_color = Color(0.46, 0.49, 0.54)
		_streetlight_pole_mat.roughness = 0.48
		_streetlight_pole_mat.metallic = 0.34
	return _streetlight_pole_mat


static func get_streetlight_lamp_material() -> StandardMaterial3D:
	if _streetlight_lamp_mat == null:
		_streetlight_lamp_mat = StandardMaterial3D.new()
		_streetlight_lamp_mat.albedo_color = Color(1.0, 0.98, 0.90)
		_streetlight_lamp_mat.roughness = 0.20
		_streetlight_lamp_mat.emission_enabled = true
		_streetlight_lamp_mat.emission = Color(1.0, 0.96, 0.84)
		_streetlight_lamp_mat.emission_energy_multiplier = 0.38
	return _streetlight_lamp_mat


static func get_tree_canopy_material() -> StandardMaterial3D:
	if _tree_canopy_mat == null:
		_tree_canopy_mat = StandardMaterial3D.new()
		_tree_canopy_mat.vertex_color_use_as_albedo = true
		_tree_canopy_mat.roughness = 0.86
		_tree_canopy_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _tree_canopy_mat


static func get_tree_trunk_material() -> StandardMaterial3D:
	if _tree_trunk_mat == null:
		_tree_trunk_mat = StandardMaterial3D.new()
		# Intentionally does NOT use vertex/instance color so trunks stay warm bark brown
		# even when MultiMesh instance colors vary the green canopy tint.
		_tree_trunk_mat.vertex_color_use_as_albedo = false
		_tree_trunk_mat.albedo_color = Color(0.47, 0.34, 0.22)
		_tree_trunk_mat.roughness = 0.92
		_tree_trunk_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _tree_trunk_mat


static func get_broadleaf_tree_mesh() -> ArrayMesh:
	if _broadleaf_tree_mesh == null:
		_broadleaf_tree_mesh = _build_broadleaf_tree_mesh()
	return _broadleaf_tree_mesh


static func get_conifer_tree_mesh() -> ArrayMesh:
	if _conifer_tree_mesh == null:
		_conifer_tree_mesh = _build_conifer_tree_mesh()
	return _conifer_tree_mesh


static func get_streetlight_mesh() -> ArrayMesh:
	if _streetlight_mesh == null:
		_streetlight_mesh = _build_streetlight_mesh()
	return _streetlight_mesh


static func pick_tree_color(rng: RandomNumberGenerator, is_conifer: bool) -> Color:
	var palette := TREE_CONIFER_PALETTE if is_conifer else TREE_BROADLEAF_PALETTE
	var base_c: Color = palette[rng.randi_range(0, palette.size() - 1)]
	return base_c.lightened(rng.randf_range(-0.04, 0.05))


static func _build_broadleaf_tree_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Faceted 1-subdivision icosphere canopy (80 flat triangles)
	var st_canopy := SurfaceTool.new()
	st_canopy.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_canopy.set_smooth_group(-1)

	var t := (1.0 + sqrt(5.0)) * 0.5
	var base_verts: Array[Vector3] = [
		Vector3(-1.0, t, 0.0).normalized(),
		Vector3(1.0, t, 0.0).normalized(),
		Vector3(-1.0, -t, 0.0).normalized(),
		Vector3(1.0, -t, 0.0).normalized(),
		Vector3(0.0, -1.0, t).normalized(),
		Vector3(0.0, 1.0, t).normalized(),
		Vector3(0.0, -1.0, -t).normalized(),
		Vector3(0.0, 1.0, -t).normalized(),
		Vector3(t, 0.0, -1.0).normalized(),
		Vector3(t, 0.0, 1.0).normalized(),
		Vector3(-t, 0.0, -1.0).normalized(),
		Vector3(-t, 0.0, 1.0).normalized(),
	]

	var base_faces: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]

	var canopy_center := Vector3(0.0, 2.02, 0.0)
	var canopy_scale := Vector3(1.26, 1.18, 1.26)

	# One subdivision pass -> 80 uniform facets with subtle deterministic organic perturbation
	for f: Vector3i in base_faces:
		var v0 := base_verts[f.x]
		var v1 := base_verts[f.y]
		var v2 := base_verts[f.z]
		var m01 := (v0 + v1).normalized()
		var m12 := (v1 + v2).normalized()
		var m20 := (v2 + v0).normalized()

		var sub_tris: Array = [
			[v0, m01, m20],
			[v1, m12, m01],
			[v2, m20, m12],
			[m01, m12, m20],
		]
		for tri: Array in sub_tris:
			var a := _shape_canopy_vertex(tri[0], canopy_center, canopy_scale)
			var b := _shape_canopy_vertex(tri[1], canopy_center, canopy_scale)
			var c := _shape_canopy_vertex(tri[2], canopy_center, canopy_scale)
			var outward := ((a + b + c) / 3.0) - canopy_center
			var h_norm := clampf((outward.y / canopy_scale.y + 1.0) * 0.5, 0.0, 1.0)
			var shade := lerpf(0.84, 1.04, h_norm)
			_add_outward_tri(st_canopy, a, b, c, outward, Color(shade, shade, shade))

	st_canopy.generate_normals()
	st_canopy.commit(mesh)
	mesh.surface_set_material(0, get_tree_canopy_material())

	# Surface 1: Tapered 6-sided brown trunk
	var st_trunk := SurfaceTool.new()
	st_trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_trunk.set_smooth_group(-1)
	_add_tapered_trunk(st_trunk, 0.21, 0.12, 1.32, 6)
	st_trunk.generate_normals()
	st_trunk.commit(mesh)
	mesh.surface_set_material(1, get_tree_trunk_material())

	return mesh


static func _build_conifer_tree_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Three stacked flat-shaded pine tiers
	var st_canopy := SurfaceTool.new()
	st_canopy.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_canopy.set_smooth_group(-1)

	var tiers: Array[Dictionary] = [
		{ "y0": 0.68, "y1": 2.08, "r": 1.14, "rot": 0.0, "shade_b": 0.84, "shade_t": 0.96 },
		{ "y0": 1.44, "y1": 2.78, "r": 0.90, "rot": 0.45, "shade_b": 0.89, "shade_t": 1.01 },
		{ "y0": 2.16, "y1": 3.42, "r": 0.62, "rot": 0.90, "shade_b": 0.94, "shade_t": 1.06 },
	]
	var sides := 7
	for tier: Dictionary in tiers:
		var y0: float = tier["y0"]
		var y1: float = tier["y1"]
		var r: float = tier["r"]
		var rot: float = tier["rot"]
		var sb: float = tier["shade_b"]
		var st_v: float = tier["shade_t"]
		var apex := Vector3(0.0, y1, 0.0)
		var base_center := Vector3(0.0, y0, 0.0)
		var side_col := Color((sb + st_v) * 0.5, (sb + st_v) * 0.5, (sb + st_v) * 0.5)
		var under_col := Color(sb * 0.92, sb * 0.92, sb * 0.92)

		for i in range(sides):
			var a0 := (float(i) / float(sides)) * TAU + rot
			var a1 := (float(i + 1) / float(sides)) * TAU + rot
			var p0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
			var p1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
			var mid_angle := (a0 + a1) * 0.5
			var outward := Vector3(cos(mid_angle), 0.45, sin(mid_angle))
			_add_outward_tri(st_canopy, apex, p0, p1, outward, side_col)
			_add_outward_tri(st_canopy, base_center, p1, p0, Vector3.DOWN, under_col)

	st_canopy.generate_normals()
	st_canopy.commit(mesh)
	mesh.surface_set_material(0, get_tree_canopy_material())

	# Surface 1: Short tapered brown trunk
	var st_trunk := SurfaceTool.new()
	st_trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_trunk.set_smooth_group(-1)
	_add_tapered_trunk(st_trunk, 0.19, 0.12, 0.90, 6)
	st_trunk.generate_normals()
	st_trunk.commit(mesh)
	mesh.surface_set_material(1, get_tree_trunk_material())

	return mesh


## Slim low-poly sidewalk streetlight oriented so the bracket arm extends along +Z (toward asphalt).
static func _build_streetlight_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Flared base collar + slim tapered pole + cantilevered arm + lamp hood
	var st_pole := SurfaceTool.new()
	st_pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_pole.set_smooth_group(-1)
	_add_tapered_segment(st_pole, 0.0, 0.32, 0.11, 0.068, 6)
	_add_tapered_segment(st_pole, 0.32, 2.52, 0.056, 0.042, 6)
	# Curved/angled arm extending toward +Z
	_add_beam_box(st_pole, Vector3(0.0, 2.50, 0.24), Vector3(0.065, 0.065, 0.52))
	# Lamp housing cap above the warm globe
	_add_beam_box(st_pole, Vector3(0.0, 2.55, 0.48), Vector3(0.24, 0.06, 0.28))
	st_pole.generate_normals()
	st_pole.commit(mesh)
	mesh.surface_set_material(0, get_streetlight_pole_material())

	# Surface 1: Warm soft ivory luminaire globe/lens
	var st_lamp := SurfaceTool.new()
	st_lamp.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_lamp.set_smooth_group(-1)
	_add_beam_box(st_lamp, Vector3(0.0, 2.47, 0.48), Vector3(0.18, 0.10, 0.22))
	st_lamp.generate_normals()
	st_lamp.commit(mesh)
	mesh.surface_set_material(1, get_streetlight_lamp_material())

	return mesh


static func _add_tapered_segment(st: SurfaceTool, y0: float, y1: float, bottom_r: float, top_r: float, sides: int) -> void:
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var b0 := Vector3(cos(a0) * bottom_r, y0, sin(a0) * bottom_r)
		var b1 := Vector3(cos(a1) * bottom_r, y0, sin(a1) * bottom_r)
		var t0 := Vector3(cos(a0) * top_r, y1, sin(a0) * top_r)
		var t1 := Vector3(cos(a1) * top_r, y1, sin(a1) * top_r)
		var mid_a := (a0 + a1) * 0.5
		var outward := Vector3(cos(mid_a), 0.0, sin(mid_a))
		_add_outward_tri(st, b0, t0, t1, outward, Color.WHITE)
		_add_outward_tri(st, b0, t1, b1, outward, Color.WHITE)


static func _add_beam_box(st: SurfaceTool, center: Vector3, dims: Vector3) -> void:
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

	# Top & bottom
	_add_outward_tri(st, v011, v010, v110, Vector3.UP, Color.WHITE)
	_add_outward_tri(st, v011, v110, v111, Vector3.UP, Color.WHITE)
	_add_outward_tri(st, v000, v001, v101, Vector3.DOWN, Color.WHITE)
	_add_outward_tri(st, v000, v101, v100, Vector3.DOWN, Color.WHITE)
	# Front (-Z) & Back (+Z)
	_add_outward_tri(st, v100, v110, v010, Vector3(0.0, 0.0, -1.0), Color.WHITE)
	_add_outward_tri(st, v100, v010, v000, Vector3(0.0, 0.0, -1.0), Color.WHITE)
	_add_outward_tri(st, v001, v011, v111, Vector3(0.0, 0.0, 1.0), Color.WHITE)
	_add_outward_tri(st, v001, v111, v101, Vector3(0.0, 0.0, 1.0), Color.WHITE)
	# Left (-X) & Right (+X)
	_add_outward_tri(st, v000, v010, v011, Vector3(-1.0, 0.0, 0.0), Color.WHITE)
	_add_outward_tri(st, v000, v011, v001, Vector3(-1.0, 0.0, 0.0), Color.WHITE)
	_add_outward_tri(st, v101, v111, v110, Vector3(1.0, 0.0, 0.0), Color.WHITE)
	_add_outward_tri(st, v101, v110, v100, Vector3(1.0, 0.0, 0.0), Color.WHITE)


static func _shape_canopy_vertex(unit_v: Vector3, center: Vector3, scale_v: Vector3) -> Vector3:
	# Deterministic slight organic wobble per icosphere direction so facets feel sculpted
	var wobble := 1.0 + 0.055 * sin(unit_v.x * 5.7 + unit_v.z * 3.9) * cos(unit_v.y * 4.3)
	return center + Vector3(
		unit_v.x * scale_v.x * wobble,
		unit_v.y * scale_v.y * wobble,
		unit_v.z * scale_v.z * wobble
	)


static func _add_tapered_trunk(st: SurfaceTool, bottom_r: float, top_r: float, height: float, sides: int) -> void:
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var b0 := Vector3(cos(a0) * bottom_r, 0.0, sin(a0) * bottom_r)
		var b1 := Vector3(cos(a1) * bottom_r, 0.0, sin(a1) * bottom_r)
		var t0 := Vector3(cos(a0) * top_r, height, sin(a0) * top_r)
		var t1 := Vector3(cos(a1) * top_r, height, sin(a1) * top_r)
		var mid_a := (a0 + a1) * 0.5
		var outward := Vector3(cos(mid_a), 0.0, sin(mid_a))
		_add_outward_tri(st, b0, t0, t1, outward, Color.WHITE)
		_add_outward_tri(st, b0, t1, b1, outward, Color.WHITE)


static func _add_outward_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward_dir: Vector3,
	col: Color
) -> void:
	# Godot 4 front faces use CW winding, so (b - a).cross(c - a) points inward (< 0 dot outward)
	if (b - a).cross(c - a).dot(outward_dir) > 0.0:
		var tmp := b
		b = c
		c = tmp
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)

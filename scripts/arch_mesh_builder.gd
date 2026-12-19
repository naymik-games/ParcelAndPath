extends RefCounted
class_name ArchMeshBuilder

## Fast indexed multi-surface mesh builder for procedural architecture.
## Emits up to 3 surfaces (only non-empty surfaces are committed):
##   - SURFACE_OPAQUE: matte plaster/brick/roof/trim geometry
##   - SURFACE_GLASS: reflective window panes, skylights, and storefront glazing
##   - SURFACE_CURTAIN_WALL: UV-mapped high-rise glass curtain walls (analytic mullion shader)
## Uses 4 shared vertices + 6 indices per quad and bakes vertical contact AO into vertex colors
## so buildings have crisp crevice depth on Godot's Mobile renderer without SSAO.

enum SurfaceKind {
	OPAQUE = 0,
	GLASS = 1,
	CURTAIN_WALL = 2,
}

class _SurfaceBuf:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func is_empty() -> bool:
		return verts.is_empty()

	func add_tri(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, ca: Color, cb: Color, cc: Color, ua: Vector2 = Vector2.ZERO, ub: Vector2 = Vector2.ZERO, uc: Vector2 = Vector2.ZERO) -> void:
		# Godot 4 front faces use CW winding -> (b - a).cross(c - a) points inward (< 0 dot normal)
		if (b - a).cross(c - a).dot(normal) > 0.0:
			var tv := b; b = c; c = tv
			var tc := cb; cb = cc; cc = tc
			var tu := ub; ub = uc; uc = tu
		var base := verts.size()
		verts.append(a); verts.append(b); verts.append(c)
		normals.append(normal); normals.append(normal); normals.append(normal)
		uvs.append(ua); uvs.append(ub); uvs.append(uc)
		colors.append(ca); colors.append(cb); colors.append(cc)
		indices.append(base); indices.append(base + 1); indices.append(base + 2)

	func add_quad(bl: Vector3, tl: Vector3, tr_pt: Vector3, br: Vector3, normal: Vector3, bot_col: Color, top_col: Color, u_max: float = 1.0, v_max: float = 1.0) -> void:
		var v0 := bl
		var v1 := tl
		var v2 := tr_pt
		var v3 := br
		var c0 := bot_col
		var c1 := top_col
		var c2 := top_col
		var c3 := bot_col
		var uv0 := Vector2(0.0, 0.0)
		var uv1 := Vector2(0.0, v_max)
		var uv2 := Vector2(u_max, v_max)
		var uv3 := Vector2(u_max, 0.0)

		var base := verts.size()
		verts.append(v0); verts.append(v1); verts.append(v2); verts.append(v3)
		normals.append(normal); normals.append(normal); normals.append(normal); normals.append(normal)
		uvs.append(uv0); uvs.append(uv1); uvs.append(uv2); uvs.append(uv3)
		colors.append(c0); colors.append(c1); colors.append(c2); colors.append(c3)

		if (v1 - v0).cross(v2 - v0).dot(normal) > 0.0:
			indices.append(base); indices.append(base + 2); indices.append(base + 1)
			indices.append(base); indices.append(base + 3); indices.append(base + 2)
		else:
			indices.append(base); indices.append(base + 1); indices.append(base + 2)
			indices.append(base); indices.append(base + 2); indices.append(base + 3)

	func commit_to(mesh: ArrayMesh, mat: Material) -> void:
		if verts.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var surf_idx := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surf_idx, mat)


var _opaque := _SurfaceBuf.new()
var _glass := _SurfaceBuf.new()
var _curtain := _SurfaceBuf.new()


func _buf(kind: SurfaceKind) -> _SurfaceBuf:
	match kind:
		SurfaceKind.GLASS:
			return _glass
		SurfaceKind.CURTAIN_WALL:
			return _curtain
		_:
			return _opaque


func commit(is_abandoned: bool = false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var opaque_mat: Material = RenderingAssets.get_building_abandoned_material() if is_abandoned else RenderingAssets.get_building_opaque_material()
	var glass_mat: Material = RenderingAssets.get_building_abandoned_material() if is_abandoned else RenderingAssets.get_building_glass_material()
	var curtain_mat: Material = RenderingAssets.get_curtain_wall_material(is_abandoned)

	_opaque.commit_to(mesh, opaque_mat)
	_glass.commit_to(mesh, glass_mat)
	_curtain.commit_to(mesh, curtain_mat)
	return mesh


# --- CORE GEOMETRY PRIMITIVES ---

func add_tri(a: Vector3, b: Vector3, c: Vector3, col: Color, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var n := (c - a).cross(b - a)
	var len_sq := n.length_squared()
	if len_sq < 0.0000001:
		return
	n /= sqrt(len_sq)
	_buf(kind).add_tri(a, b, c, n, col, col, col)


func add_tri_outward(a: Vector3, b: Vector3, c: Vector3, outward_hint: Vector3, col: Color, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var n := (c - a).cross(b - a)
	var len_sq := n.length_squared()
	if len_sq < 0.0000001:
		return
	n /= sqrt(len_sq)
	if n.dot(outward_hint) < 0.0:
		n = -n
	_buf(kind).add_tri(a, b, c, n, col, col, col)


func add_quad(bl: Vector3, tl: Vector3, tr_pt: Vector3, br: Vector3, col: Color, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var n := (tr_pt - bl).cross(tl - bl)
	var len_sq := n.length_squared()
	if len_sq < 0.0000001:
		return
	n /= sqrt(len_sq)
	_buf(kind).add_quad(bl, tl, tr_pt, br, n, col, col)


func add_quad_outward(
	bl: Vector3,
	tl: Vector3,
	tr_pt: Vector3,
	br: Vector3,
	outward_normal: Vector3,
	bot_col: Color,
	top_col: Color,
	kind: SurfaceKind = SurfaceKind.OPAQUE,
	u_max: float = 1.0,
	v_max: float = 1.0
) -> void:
	var n := outward_normal.normalized()
	_buf(kind).add_quad(bl, tl, tr_pt, br, n, bot_col, top_col, u_max, v_max)


func add_flat_quad(center_xz: Vector2, size_xz: Vector2, y: float, col: Color, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var hx := size_xz.x * 0.5
	var hz := size_xz.y * 0.5
	var p00 := Vector3(center_xz.x - hx, y, center_xz.y - hz)
	var p10 := Vector3(center_xz.x + hx, y, center_xz.y - hz)
	var p11 := Vector3(center_xz.x + hx, y, center_xz.y + hz)
	var p01 := Vector3(center_xz.x - hx, y, center_xz.y + hz)
	_buf(kind).add_quad(p00, p10, p11, p01, Vector3.UP, col, col)


func add_triangulated_poly_xz(poly: PackedVector2Array, y: float, col: Color, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	var buf := _buf(kind)
	for i in range(0, tris.size(), 3):
		var a := poly[tris[i]]
		var b := poly[tris[i + 1]]
		var c := poly[tris[i + 2]]
		buf.add_tri(
			Vector3(a.x, y, a.y),
			Vector3(b.x, y, b.y),
			Vector3(c.x, y, c.y),
			Vector3.UP,
			col,
			col,
			col
		)


func add_box(center: Vector3, dims: Vector3, col: Color, ao_base: float = 0.0, kind: SurfaceKind = SurfaceKind.OPAQUE, with_bottom: bool = false) -> void:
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

	var buf := _buf(kind)
	var c_top := col.lightened(0.05)
	var c_front := col
	var c_back := col.darkened(0.05)
	var c_left := col.darkened(0.025)
	var c_right := col.darkened(0.075)

	buf.add_quad(v011, v010, v110, v111, Vector3.UP, c_top, c_top)
	buf.add_quad(v100, v110, v010, v000, Vector3(0.0, 0.0, -1.0), c_front.darkened(ao_base), c_front)
	buf.add_quad(v001, v011, v111, v101, Vector3(0.0, 0.0, 1.0), c_back.darkened(ao_base), c_back)
	buf.add_quad(v000, v010, v011, v001, Vector3(-1.0, 0.0, 0.0), c_left.darkened(ao_base), c_left)
	buf.add_quad(v101, v111, v110, v100, Vector3(1.0, 0.0, 0.0), c_right.darkened(ao_base), c_right)
	if with_bottom:
		var c_bot := col.darkened(0.14)
		buf.add_quad(v000, v001, v101, v100, Vector3.DOWN, c_bot, c_bot)


func add_oriented_flat_quad_xz(center: Vector2, dir: Vector2, perp: Vector2, length: float, width: float, y: float, col: Color, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var hl := length * 0.5
	var hw := width * 0.5
	var p00 := Vector3((center - dir * hl - perp * hw).x, y, (center - dir * hl - perp * hw).y)
	var p10 := Vector3((center + dir * hl - perp * hw).x, y, (center + dir * hl - perp * hw).y)
	var p11 := Vector3((center + dir * hl + perp * hw).x, y, (center + dir * hl + perp * hw).y)
	var p01 := Vector3((center - dir * hl + perp * hw).x, y, (center - dir * hl + perp * hw).y)
	_buf(kind).add_quad(p00, p10, p11, p01, Vector3.UP, col, col)


func add_oriented_box_xz(center: Vector2, dir: Vector2, perp: Vector2, length: float, height: float, width: float, col: Color, ao_base: float = 0.06, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var hl := length * 0.5
	var hw := width * 0.5
	var c00 := center - dir * hl - perp * hw
	var c10 := center + dir * hl - perp * hw
	var c11 := center + dir * hl + perp * hw
	var c01 := center - dir * hl + perp * hw

	var b00 := Vector3(c00.x, 0.0, c00.y)
	var b10 := Vector3(c10.x, 0.0, c10.y)
	var b11 := Vector3(c11.x, 0.0, c11.y)
	var b01 := Vector3(c01.x, 0.0, c01.y)

	var t00 := Vector3(c00.x, height, c00.y)
	var t10 := Vector3(c10.x, height, c10.y)
	var t11 := Vector3(c11.x, height, c11.y)
	var t01 := Vector3(c01.x, height, c01.y)

	var n_dir := Vector3(dir.x, 0.0, dir.y).normalized()
	var n_perp := Vector3(perp.x, 0.0, perp.y).normalized()
	var buf := _buf(kind)

	buf.add_quad(t01, t00, t10, t11, Vector3.UP, col.lightened(0.05), col.lightened(0.05))
	buf.add_quad(b10, t10, t00, b00, -n_perp, col.darkened(ao_base), col)
	buf.add_quad(b01, t01, t11, b11, n_perp, col.darkened(0.05 + ao_base), col.darkened(0.05))
	buf.add_quad(b00, t00, t01, b01, -n_dir, col.darkened(0.03 + ao_base), col.darkened(0.03))
	buf.add_quad(b11, t11, t10, b10, n_dir, col.darkened(0.08 + ao_base), col.darkened(0.08))


func add_cylinder(base_center: Vector3, radius: float, height: float, side_col: Color, top_col: Color, sides: int, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	add_tapered_cylinder(base_center, radius, radius, height, side_col, top_col, sides, kind)


func add_tapered_cylinder(
	base_center: Vector3,
	bottom_radius: float,
	top_radius: float,
	height: float,
	side_col: Color,
	top_col: Color,
	sides: int,
	kind: SurfaceKind = SurfaceKind.OPAQUE
) -> void:
	var y0 := base_center.y
	var y1 := base_center.y + height
	var top_c := Vector3(base_center.x, y1, base_center.z)
	var buf := _buf(kind)
	var bot_c := side_col.darkened(0.08)
	var dr := bottom_radius - top_radius

	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var mid := (a0 + a1) * 0.5
		var n := Vector3(cos(mid) * height, dr, sin(mid) * height).normalized()
		var b0 := Vector3(base_center.x + cos(a0) * bottom_radius, y0, base_center.z + sin(a0) * bottom_radius)
		var b1 := Vector3(base_center.x + cos(a1) * bottom_radius, y0, base_center.z + sin(a1) * bottom_radius)
		var t0 := Vector3(base_center.x + cos(a0) * top_radius, y1, base_center.z + sin(a0) * top_radius)
		var t1 := Vector3(base_center.x + cos(a1) * top_radius, y1, base_center.z + sin(a1) * top_radius)
		buf.add_quad(b1, t1, t0, b0, n, bot_c, side_col)
		if top_radius > 0.005:
			buf.add_tri(top_c, t0, t1, Vector3.UP, top_col, top_col, top_col)


## Builds a 3D rectangular structural strut between any two 3D points (ideal for truss legs & diagonal bracing).
func add_strut(p0: Vector3, p1: Vector3, thickness: float, col: Color, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var axis := p1 - p0
	var slen := axis.length()
	if slen < 0.01:
		return
	var dir := axis / slen
	var ref := Vector3.UP if absf(dir.y) < 0.92 else Vector3.RIGHT
	var side_a := dir.cross(ref).normalized() * (thickness * 0.5)
	var side_b := dir.cross(side_a).normalized() * (thickness * 0.5)

	var a0 := p0 - side_a - side_b
	var a1 := p0 + side_a - side_b
	var a2 := p0 + side_a + side_b
	var a3 := p0 - side_a + side_b

	var b0 := p1 - side_a - side_b
	var b1 := p1 + side_a - side_b
	var b2 := p1 + side_a + side_b
	var b3 := p1 - side_a + side_b

	var na := side_a.normalized()
	var nb := side_b.normalized()
	var buf := _buf(kind)
	buf.add_quad(a0, b0, b1, a1, -nb, col.darkened(0.06), col)
	buf.add_quad(a1, b1, b2, a2, na, col.darkened(0.03), col.lightened(0.04))
	buf.add_quad(a2, b2, b3, a3, nb, col.darkened(0.08), col.darkened(0.02))
	buf.add_quad(a3, b3, b0, a0, -na, col.darkened(0.05), col.lightened(0.02))


func add_cone(base_center: Vector3, radius: float, height: float, col: Color, sides: int, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var y0 := base_center.y
	var apex := Vector3(base_center.x, y0 + height, base_center.z)
	var buf := _buf(kind)
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var mid := (a0 + a1) * 0.5
		var n := Vector3(cos(mid) * height, radius, sin(mid) * height).normalized()
		var b0 := Vector3(base_center.x + cos(a0) * radius, y0, base_center.z + sin(a0) * radius)
		var b1 := Vector3(base_center.x + cos(a1) * radius, y0, base_center.z + sin(a1) * radius)
		buf.add_tri(apex, b0, b1, n, col.lightened(0.04), col.darkened(0.05), col.darkened(0.05))


func add_disc_xz(center: Vector2, radius: float, y: float, col: Color, sides: int, kind: SurfaceKind = SurfaceKind.OPAQUE) -> void:
	var c3 := Vector3(center.x, y, center.y)
	var buf := _buf(kind)
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var p0 := Vector3(center.x + cos(a0) * radius, y, center.y + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, y, center.y + sin(a1) * radius)
		buf.add_tri(c3, p0, p1, Vector3.UP, col, col, col)


# --- ARCHITECTURAL PRIMITIVES (PHASE 1) ---

## Wall volume topped with a true 4-sided raised parapet rim, crisp coping lip, and recessed roof deck.
func add_parapet_box(
	base_center: Vector3,
	dims: Vector3,
	wall_col: Color,
	roof_col: Color,
	trim_col: Color = Color(-1.0, 0.0, 0.0),
	parapet_h: float = 0.26,
	parapet_thick: float = 0.20,
	ao_base: float = 0.09
) -> void:
	var coping_col := wall_col.lightened(0.08) if trim_col.r < 0.0 else trim_col
	var p_h := minf(parapet_h, dims.y * 0.25)
	var pt := minf(parapet_thick, minf(dims.x, dims.z) * 0.16)
	var deck_y := base_center.y + dims.y

	# Main body with subtle vertical contact AO at base
	add_box(base_center + Vector3(0.0, dims.y * 0.5, 0.0), dims, wall_col, ao_base)

	# Recessed inner roof deck (slightly darkened to simulate parapet shadow)
	var inner_w := maxf(0.3, dims.x - pt * 2.0)
	var inner_d := maxf(0.3, dims.z - pt * 2.0)
	add_flat_quad(Vector2(base_center.x, base_center.z), Vector2(inner_w, inner_d), deck_y + 0.015, roof_col.darkened(0.05))

	if p_h > 0.04 and inner_w > 0.4 and inner_d > 0.4:
		var rim_y := deck_y + p_h * 0.5
		var hw := dims.x * 0.5
		var hd := dims.z * 0.5
		# Front & back parapet walls
		add_box(Vector3(base_center.x, rim_y, base_center.z - hd + pt * 0.5), Vector3(dims.x + 0.06, p_h, pt), coping_col, 0.05)
		add_box(Vector3(base_center.x, rim_y, base_center.z + hd - pt * 0.5), Vector3(dims.x + 0.06, p_h, pt), coping_col, 0.05)
		# Left & right parapet walls
		add_box(Vector3(base_center.x - hw + pt * 0.5, rim_y, base_center.z), Vector3(pt, p_h, maxf(0.2, dims.z - pt * 2.0)), coping_col, 0.05)
		add_box(Vector3(base_center.x + hw - pt * 0.5, rim_y, base_center.z), Vector3(pt, p_h, maxf(0.2, dims.z - pt * 2.0)), coping_col, 0.05)


## Glossy UV-mapped curtain-wall tower shaft with crisp 3D corner columns, slab ledges, and parapet cap.
func add_curtain_wall_tier(
	base_center: Vector3,
	dims: Vector3,
	glass_col: Color,
	slab_col: Color,
	floors: int,
	bay_w: float = 1.12,
	corner_col_w: float = 0.32,
	ledge_every: int = 2,
	with_parapet: bool = true
) -> void:
	var hx := dims.x * 0.5
	var hz := dims.z * 0.5
	var y0 := base_center.y
	var y1 := base_center.y + dims.y
	var cx := base_center.x
	var cz := base_center.z

	var f_count := float(maxi(1, floors))
	var cols_x := float(maxi(2, int(round(dims.x / bay_w))))
	var cols_z := float(maxi(2, int(round(dims.z / bay_w))))

	var c_front := glass_col
	var c_back := glass_col.darkened(0.05)
	var c_left := glass_col.darkened(0.02)
	var c_right := glass_col.darkened(0.07)

	# 4 UV-mapped curtain-wall facades (Surface CURTAIN_WALL)
	var cbuf := _curtain
	cbuf.add_quad(
		Vector3(cx + hx, y0, cz - hz), Vector3(cx + hx, y1, cz - hz),
		Vector3(cx - hx, y1, cz - hz), Vector3(cx - hx, y0, cz - hz),
		Vector3(0.0, 0.0, -1.0), c_front.darkened(0.06), c_front, cols_x, f_count
	)
	cbuf.add_quad(
		Vector3(cx - hx, y0, cz + hz), Vector3(cx - hx, y1, cz + hz),
		Vector3(cx + hx, y1, cz + hz), Vector3(cx + hx, y0, cz + hz),
		Vector3(0.0, 0.0, 1.0), c_back.darkened(0.06), c_back, cols_x, f_count
	)
	cbuf.add_quad(
		Vector3(cx - hx, y0, cz - hz), Vector3(cx - hx, y1, cz - hz),
		Vector3(cx - hx, y1, cz + hz), Vector3(cx - hx, y0, cz + hz),
		Vector3(-1.0, 0.0, 0.0), c_left.darkened(0.06), c_left, cols_z, f_count
	)
	cbuf.add_quad(
		Vector3(cx + hx, y0, cz + hz), Vector3(cx + hx, y1, cz + hz),
		Vector3(cx + hx, y1, cz - hz), Vector3(cx + hx, y0, cz - hz),
		Vector3(1.0, 0.0, 0.0), c_right.darkened(0.06), c_right, cols_z, f_count
	)

	# Recessed roof slab
	add_flat_quad(Vector2(cx, cz), Vector2(dims.x, dims.z), y1, slab_col.darkened(0.14))

	# 3D structural corner columns framing the glass volume
	if corner_col_w > 0.08:
		var cw := minf(corner_col_w, minf(dims.x, dims.z) * 0.14)
		var ox := maxf(0.1, hx - cw * 0.25)
		var oz := maxf(0.1, hz - cw * 0.25)
		var cy := y0 + dims.y * 0.5
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				add_box(Vector3(cx + sx * ox, cy, cz + sz * oz), Vector3(cw, dims.y + 0.06, cw), slab_col, 0.07)

	# Protruding 3D horizontal cornice / floor-slab ledges for architectural silhouette relief
	if ledge_every > 0 and floors >= 2:
		var floor_h := dims.y / f_count
		var step := maxi(1, ledge_every)
		var f_idx := step
		while f_idx < floors:
			var ly := y0 + float(f_idx) * floor_h
			add_box(Vector3(cx, ly, cz), Vector3(dims.x + 0.20, 0.16, dims.z + 0.20), slab_col.lightened(0.04), 0.06, SurfaceKind.OPAQUE, true)
			f_idx += step

	# Top parapet crown rim
	if with_parapet:
		var p_h := 0.28
		var pt := minf(0.24, minf(dims.x, dims.z) * 0.14)
		var rim_y := y1 + p_h * 0.5
		var rim_col := slab_col.lightened(0.05)
		add_box(Vector3(cx, rim_y, cz - hz + pt * 0.5), Vector3(dims.x + 0.18, p_h, pt), rim_col, 0.05, SurfaceKind.OPAQUE, true)
		add_box(Vector3(cx, rim_y, cz + hz - pt * 0.5), Vector3(dims.x + 0.18, p_h, pt), rim_col, 0.05, SurfaceKind.OPAQUE, true)
		add_box(Vector3(cx - hx + pt * 0.5, rim_y, cz), Vector3(pt, p_h, maxf(0.2, dims.z - pt * 2.0)), rim_col, 0.05, SurfaceKind.OPAQUE, true)
		add_box(Vector3(cx + hx - pt * 0.5, rim_y, cz), Vector3(pt, p_h, maxf(0.2, dims.z - pt * 2.0)), rim_col, 0.05, SurfaceKind.OPAQUE, true)


## Populates individual framed, recessed-look windows on all 4 facades of a rectangular mass.
func add_window_grid(
	base_center: Vector3,
	dims: Vector3,
	floors: int,
	bay_spacing: float,
	win_w: float,
	win_h: float,
	y_pad_bot: float,
	y_pad_top: float,
	glass_col: Color,
	frame_col: Color,
	skip_front_ground: bool = false,
	sides_mask: int = 15 # bit0: front(-Z), bit1: back(+Z), bit2: left(-X), bit3: right(+X)
) -> void:
	var f_count := maxi(1, floors)
	var usable_h := maxf(0.35, dims.y - y_pad_bot - y_pad_top)
	var story_h := usable_h / float(f_count)
	var actual_h := minf(win_h, story_h * 0.68)
	if actual_h < 0.24:
		return

	var hx := dims.x * 0.5
	var hz := dims.z * 0.5
	var cx := base_center.x
	var cz := base_center.z
	var sill_col := frame_col.lightened(0.06)
	var reveal_col := frame_col.darkened(0.14)

	# Helper closure over each facade
	var side_defs: Array[Dictionary] = [
		{ "bit": 1, "span": dims.x, "origin": Vector3(cx, 0.0, cz - hz), "tangent": Vector3(1.0, 0.0, 0.0), "normal": Vector3(0.0, 0.0, -1.0), "is_front": true },
		{ "bit": 2, "span": dims.x, "origin": Vector3(cx, 0.0, cz + hz), "tangent": Vector3(-1.0, 0.0, 0.0), "normal": Vector3(0.0, 0.0, 1.0), "is_front": false },
		{ "bit": 4, "span": dims.z, "origin": Vector3(cx - hx, 0.0, cz), "tangent": Vector3(0.0, 0.0, -1.0), "normal": Vector3(-1.0, 0.0, 0.0), "is_front": false },
		{ "bit": 8, "span": dims.z, "origin": Vector3(cx + hx, 0.0, cz), "tangent": Vector3(0.0, 0.0, 1.0), "normal": Vector3(1.0, 0.0, 0.0), "is_front": false },
	]

	for sdef: Dictionary in side_defs:
		if (sides_mask & int(sdef["bit"])) == 0:
			continue
		var span: float = sdef["span"]
		var margin := minf(0.55, span * 0.16)
		var usable_w := span - margin * 2.0
		if usable_w < 0.55:
			continue
		var cols := maxi(1, int(floor(usable_w / maxf(0.85, bay_spacing))))
		var step_w := usable_w / float(cols)
		var actual_w := minf(win_w, step_w * 0.64)
		if actual_w < 0.30:
			continue

		var face_origin: Vector3 = sdef["origin"]
		var tan_v: Vector3 = sdef["tangent"]
		var norm_v: Vector3 = sdef["normal"]
		var is_front: bool = sdef["is_front"]

		for f in range(f_count):
			if skip_front_ground and is_front and f == 0:
				continue
			var wy := base_center.y + y_pad_bot + story_h * (float(f) + 0.5)
			for c in range(cols):
				var offset_t := -usable_w * 0.5 + step_w * (float(c) + 0.5)
				var w_center := face_origin + tan_v * offset_t + Vector3(0.0, wy, 0.0)
				# Subtle deterministic variation per pane so facades feel inhabited
				var h_hash := fmod(absf(sin(float(c * 17 + f * 31) * 12.9898 + cx * 3.1 + cz * 2.7)) * 43758.5453, 1.0)
				var pane_col := glass_col.lightened(lerpf(-0.06, 0.09, h_hash))
				add_framed_window(w_center, tan_v, norm_v, actual_w, actual_h, pane_col, sill_col, reveal_col)


## Single framed low-poly window: recessed-look glossy glass pane + protruding sill, lintel, and side jambs.
func add_framed_window(
	center_on_wall: Vector3,
	tan_v: Vector3,
	norm_v: Vector3,
	w: float,
	h: float,
	glass_col: Color,
	sill_col: Color,
	frame_col: Color
) -> void:
	var hw := w * 0.5
	var hh := h * 0.5
	var glass_off := norm_v * 0.026
	var p_bl := center_on_wall - tan_v * hw - Vector3(0.0, hh, 0.0) + glass_off
	var p_tl := center_on_wall - tan_v * hw + Vector3(0.0, hh, 0.0) + glass_off
	var p_tr := center_on_wall + tan_v * hw + Vector3(0.0, hh, 0.0) + glass_off
	var p_br := center_on_wall + tan_v * hw - Vector3(0.0, hh, 0.0) + glass_off

	# Glossy glass pane (slight top-to-bottom sky tint gradient)
	_glass.add_quad(p_bl, p_tl, p_tr, p_br, norm_v, glass_col.darkened(0.10), glass_col.lightened(0.08))

	# Crisp protruding window sill & top lintel hood (casts subtle micro-shadow)
	var sill_d := 0.11
	var sill_h := 0.085
	var lintel_d := 0.075
	var lintel_h := 0.065
	var sill_c := center_on_wall - Vector3(0.0, hh + sill_h * 0.35, 0.0) + norm_v * (sill_d * 0.5)
	var lintel_c := center_on_wall + Vector3(0.0, hh + lintel_h * 0.30, 0.0) + norm_v * (lintel_d * 0.5)
	var side_jamb_w := 0.065
	var jamb_d := 0.065

	# Orient dimensions cleanly along world X vs Z axes
	var along_x := absf(tan_v.x) > 0.5
	if along_x:
		add_box(sill_c, Vector3(w + 0.14, sill_h, sill_d), sill_col, 0.06, SurfaceKind.OPAQUE, true)
		add_box(lintel_c, Vector3(w + 0.10, lintel_h, lintel_d), frame_col, 0.08, SurfaceKind.OPAQUE, true)
		for s: float in [-1.0, 1.0]:
			var jc := center_on_wall + tan_v * (s * (hw + side_jamb_w * 0.35)) + norm_v * (jamb_d * 0.5)
			add_box(jc, Vector3(side_jamb_w, h, jamb_d), frame_col, 0.04)
	else:
		add_box(sill_c, Vector3(sill_d, sill_h, w + 0.14), sill_col, 0.06, SurfaceKind.OPAQUE, true)
		add_box(lintel_c, Vector3(lintel_d, lintel_h, w + 0.10), frame_col, 0.08, SurfaceKind.OPAQUE, true)
		for s: float in [-1.0, 1.0]:
			var jc := center_on_wall + tan_v * (s * (hw + side_jamb_w * 0.35)) + norm_v * (jamb_d * 0.5)
			add_box(jc, Vector3(jamb_d, h, side_jamb_w), frame_col, 0.04)


## Warm terracotta/stone ground-floor retail base with framed display bays and recessed doorway.
func add_retail_plinth(
	base_center: Vector3,
	dims: Vector3,
	plinth_col: Color,
	trim_col: Color,
	glass_col: Color,
	awning_col: Color,
	with_awning: bool = false,
	is_abandoned: bool = false
) -> void:
	# Slightly wider ground plinth base + crisp cornice ledge separating ground retail from upper floors
	add_box(base_center + Vector3(0.0, dims.y * 0.5, 0.0), dims, plinth_col, 0.10)
	add_box(
		Vector3(base_center.x, base_center.y + dims.y - 0.08, base_center.z),
		Vector3(dims.x + 0.22, 0.18, dims.z + 0.22),
		trim_col,
		0.08,
		SurfaceKind.OPAQUE,
		true
	)

	var win_h := clampf(dims.y * 0.62, 0.70, 1.45)
	var win_y := base_center.y + 0.24 + win_h * 0.5
	var usable_w := dims.x - 0.70
	if usable_w >= 1.2:
		var bay_count := maxi(1, int(floor(usable_w / 1.55)))
		var step_w := usable_w / float(bay_count)
		var bay_w := minf(1.22, step_w * 0.76)
		var front_z := base_center.z - dims.z * 0.5
		var door_idx := int(floor(float(bay_count) * 0.5))
		for i in range(bay_count):
			var bx := base_center.x - usable_w * 0.5 + step_w * (float(i) + 0.5)
			if i == door_idx and bay_count >= 2:
				add_front_door(Vector3(bx, base_center.y, front_z), Vector3(0.0, 0.0, -1.0), minf(0.88, bay_w * 0.75), minf(dims.y * 0.74, 1.38), trim_col.darkened(0.28), glass_col, trim_col)
			else:
				var pane := glass_col.darkened(0.05) if not is_abandoned else glass_col
				add_framed_window(Vector3(bx, win_y, front_z), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), bay_w, win_h, pane, trim_col, plinth_col.darkened(0.14))

	if with_awning and dims.x >= 2.2:
		add_storefront_awning(
			Vector3(base_center.x, base_center.y + minf(dims.y - 0.28, win_h + 0.34), base_center.z - dims.z * 0.5),
			dims.x * 0.84,
			0.74,
			-1.0,
			awning_col
		)


func add_front_door(
	base_on_wall: Vector3,
	norm_v: Vector3,
	w: float,
	h: float,
	door_col: Color,
	glass_col: Color,
	frame_col: Color
) -> void:
	var tan_v := Vector3(-norm_v.z, 0.0, norm_v.x).normalized()
	var along_x := absf(tan_v.x) > 0.5
	var cy := base_on_wall.y + h * 0.5
	var door_c := base_on_wall + Vector3(0.0, h * 0.5, 0.0) + norm_v * 0.03

	if along_x:
		add_box(Vector3(door_c.x, cy, door_c.z), Vector3(w + 0.14, h + 0.08, 0.08), frame_col, 0.06)
		add_box(Vector3(door_c.x, cy, door_c.z) + norm_v * 0.015, Vector3(w, h, 0.06), door_col, 0.08)
	else:
		add_box(Vector3(door_c.x, cy, door_c.z), Vector3(0.08, h + 0.08, w + 0.14), frame_col, 0.06)
		add_box(Vector3(door_c.x, cy, door_c.z) + norm_v * 0.015, Vector3(0.06, h, w), door_col, 0.08)

	# Upper glazed transom / door window
	var hw := w * 0.34
	var gh := h * 0.28
	var gy := base_on_wall.y + h * 0.70
	var g_off := norm_v * 0.068
	var p_bl := base_on_wall - tan_v * hw + Vector3(0.0, gy - gh * 0.5, 0.0) + g_off
	var p_tl := base_on_wall - tan_v * hw + Vector3(0.0, gy + gh * 0.5, 0.0) + g_off
	var p_tr := base_on_wall + tan_v * hw + Vector3(0.0, gy + gh * 0.5, 0.0) + g_off
	var p_br := base_on_wall + tan_v * hw + Vector3(0.0, gy - gh * 0.5, 0.0) + g_off
	_glass.add_quad(p_bl, p_tl, p_tr, p_br, norm_v, glass_col.darkened(0.08), glass_col.lightened(0.08))


func add_garage_door(base_on_wall: Vector3, norm_v: Vector3, w: float, h: float, door_col: Color, frame_col: Color) -> void:
	var tan_v := Vector3(-norm_v.z, 0.0, norm_v.x).normalized()
	var along_x := absf(tan_v.x) > 0.5
	var cy := base_on_wall.y + h * 0.5
	var c := base_on_wall + Vector3(0.0, h * 0.5, 0.0) + norm_v * 0.03
	if along_x:
		add_box(Vector3(c.x, cy, c.z), Vector3(w + 0.14, h + 0.08, 0.08), frame_col, 0.06)
		add_box(Vector3(c.x, cy, c.z) + norm_v * 0.015, Vector3(w, h, 0.06), door_col, 0.10)
		add_box(Vector3(c.x, base_on_wall.y + h * 0.52, c.z) + norm_v * 0.045, Vector3(w * 0.94, 0.04, 0.02), frame_col.darkened(0.12))
	else:
		add_box(Vector3(c.x, cy, c.z), Vector3(0.08, h + 0.08, w + 0.14), frame_col, 0.06)
		add_box(Vector3(c.x, cy, c.z) + norm_v * 0.015, Vector3(0.06, h, w), door_col, 0.10)
		add_box(Vector3(c.x, base_on_wall.y + h * 0.52, c.z) + norm_v * 0.045, Vector3(0.02, 0.04, w * 0.94), frame_col.darkened(0.12))


## Sloped storefront canopy / awning with crisp front valance strip.
func add_storefront_awning(wall_face_center: Vector3, width: float, depth: float, z_sign: float, col: Color) -> void:
	var top_y := wall_face_center.y + 0.10
	var bot_y := wall_face_center.y - 0.10
	var z_wall := wall_face_center.z
	var z_tip := wall_face_center.z + z_sign * depth
	var hw := width * 0.5
	var cx := wall_face_center.x

	# Sloped awning top face
	var n := Vector3(0.0, depth, z_sign * 0.20).normalized()
	_opaque.add_quad(
		Vector3(cx - hw, bot_y, z_tip),
		Vector3(cx - hw, top_y, z_wall),
		Vector3(cx + hw, top_y, z_wall),
		Vector3(cx + hw, bot_y, z_tip),
		n,
		col.darkened(0.04),
		col.lightened(0.06)
	)
	# Solid fascia/valance edge & shaded underside
	add_box(Vector3(cx, bot_y - 0.05, z_tip - z_sign * 0.04), Vector3(width + 0.02, 0.14, 0.08), col.darkened(0.10), 0.05, SurfaceKind.OPAQUE, true)
	add_box(Vector3(cx, bot_y - 0.11, z_tip - z_sign * 0.03), Vector3(width + 0.04, 0.06, 0.09), Color(0.95, 0.95, 0.93))
	# Triangular end cheeks
	var cheek_col := col.darkened(0.12)
	for sx: float in [-1.0, 1.0]:
		var x := cx + sx * hw
		add_tri_outward(
			Vector3(x, bot_y, z_wall),
			Vector3(x, top_y, z_wall),
			Vector3(x, bot_y, z_tip),
			Vector3(sx, 0.0, 0.0),
			cheek_col
		)


## Detailed residential balcony stack: concrete slab, side privacy walls, balustrade + rail, and glass balcony doors.
func add_balcony_stack(
	center_x: float,
	wall_z: float,
	z_sign: float,
	width: float,
	y_start: float,
	y_step: float,
	floors: int,
	slab_col: Color,
	rail_col: Color,
	glass_col: Color
) -> void:
	var bal_d := 0.58
	var bz := wall_z + z_sign * (bal_d * 0.5)
	var rail_z := wall_z + z_sign * (bal_d - 0.05)
	var hw := width * 0.5
	var norm_v := Vector3(0.0, 0.0, z_sign)
	var tan_v := Vector3(-z_sign, 0.0, 0.0)

	for i in range(floors):
		var by := y_start + float(i) * y_step
		# Concrete balcony slab with shaded underside
		add_box(Vector3(center_x, by, bz), Vector3(width, 0.14, bal_d), slab_col, 0.08, SurfaceKind.OPAQUE, true)
		# Translucent/tinted glass balcony panel + crisp top handrail
		add_box(Vector3(center_x, by + 0.26, rail_z), Vector3(width - 0.10, 0.36, 0.05), rail_col.lightened(0.12), 0.04, SurfaceKind.GLASS)
		add_box(Vector3(center_x, by + 0.46, rail_z), Vector3(width + 0.04, 0.07, 0.09), slab_col.lightened(0.05))
		# Left & right side return walls / dividers
		for sx: float in [-1.0, 1.0]:
			add_box(Vector3(center_x + sx * (hw - 0.05), by + 0.26, bz), Vector3(0.09, 0.42, bal_d), slab_col.darkened(0.04), 0.06)
		# Glossy balcony doorway on the main facade behind the balcony
		var door_w := minf(width * 0.62, 1.15)
		var door_h := minf(y_step * 0.64, 1.05)
		add_framed_window(
			Vector3(center_x, by + 0.08 + door_h * 0.5, wall_z),
			tan_v,
			norm_v,
			door_w,
			door_h,
			glass_col,
			slab_col,
			slab_col.darkened(0.12)
		)


## Gable roof with crisp overhanging eaves, fascia trim, and optional brick chimney.
func add_gable_roof(
	base_center: Vector3,
	dims: Vector3,
	col: Color,
	ridge_along_x: bool,
	trim_col: Color = Color(0.93, 0.91, 0.87),
	with_chimney: bool = false,
	wall_col: Color = Color(-1.0, 0.0, 0.0)
) -> void:
	var hw := dims.x * 0.5
	var hd := dims.z * 0.5
	var y0 := base_center.y
	var y1 := base_center.y + dims.y
	var cx := base_center.x
	var cz := base_center.z

	var slope_a := col
	var slope_b := col.darkened(0.07)
	var gable_col := col.darkened(0.12) if wall_col.r < 0.0 else wall_col.darkened(0.03)
	var fascia_h := 0.12

	# Crisp white/cream eave fascia band right under roof overhang
	add_box(Vector3(cx, y0 - fascia_h * 0.35, cz), Vector3(dims.x + 0.04, fascia_h, dims.z + 0.04), trim_col, 0.10, SurfaceKind.OPAQUE, true)

	if ridge_along_x:
		var r_left := Vector3(cx - hw, y1, cz)
		var r_right := Vector3(cx + hw, y1, cz)
		var fl := Vector3(cx - hw, y0, cz - hd)
		var fr := Vector3(cx + hw, y0, cz - hd)
		var br := Vector3(cx + hw, y0, cz + hd)
		var bl := Vector3(cx - hw, y0, cz + hd)

		add_quad_outward(fr, r_right, r_left, fl, Vector3(0.0, hd, -dims.y), slope_a.darkened(0.05), slope_a.lightened(0.04))
		add_quad_outward(bl, r_left, r_right, br, Vector3(0.0, hd, dims.y), slope_b.darkened(0.05), slope_b.lightened(0.04))
		add_tri_outward(fl, r_left, bl, Vector3(-1.0, 0.0, 0.0), gable_col)
		add_tri_outward(br, r_right, fr, Vector3(1.0, 0.0, 0.0), gable_col.darkened(0.04))
		# Ridge cap strip
		add_box(Vector3(cx, y1 + 0.02, cz), Vector3(dims.x + 0.06, 0.09, 0.14), col.darkened(0.14))
	else:
		var r_front := Vector3(cx, y1, cz - hd)
		var r_back := Vector3(cx, y1, cz + hd)
		var fl := Vector3(cx - hw, y0, cz - hd)
		var fr := Vector3(cx + hw, y0, cz - hd)
		var br := Vector3(cx + hw, y0, cz + hd)
		var bl := Vector3(cx - hw, y0, cz + hd)

		add_quad_outward(fl, r_front, r_back, bl, Vector3(-dims.y, hw, 0.0), slope_a.darkened(0.05), slope_a.lightened(0.04))
		add_quad_outward(br, r_back, r_front, fr, Vector3(dims.y, hw, 0.0), slope_b.darkened(0.05), slope_b.lightened(0.04))
		add_tri_outward(fr, r_front, fl, Vector3(0.0, 0.0, -1.0), gable_col)
		add_tri_outward(bl, r_back, br, Vector3(0.0, 0.0, 1.0), gable_col.darkened(0.04))
		add_box(Vector3(cx, y1 + 0.02, cz), Vector3(0.14, 0.09, dims.z + 0.06), col.darkened(0.14))

	if with_chimney and dims.x >= 2.2 and dims.z >= 2.0:
		var ch_col := Color(0.66, 0.39, 0.30)
		var ch_x := cx + hw * 0.42
		var ch_z := cz + hd * 0.24
		var ch_h := dims.y * 0.72 + 0.42
		add_box(Vector3(ch_x, y0 + ch_h * 0.5, ch_z), Vector3(0.36, ch_h, 0.36), ch_col, 0.06)
		add_box(Vector3(ch_x, y0 + ch_h + 0.04, ch_z), Vector3(0.44, 0.08, 0.44), trim_col)


## Hip roof with overhanging fascia eaves and optional brick chimney.
func add_hip_roof(
	base_center: Vector3,
	dims: Vector3,
	col: Color,
	trim_col: Color = Color(0.93, 0.91, 0.87),
	with_chimney: bool = false
) -> void:
	var hw := dims.x * 0.5
	var hd := dims.z * 0.5
	var y0 := base_center.y
	var y1 := base_center.y + dims.y
	var cx := base_center.x
	var cz := base_center.z
	var fascia_h := 0.12

	add_box(Vector3(cx, y0 - fascia_h * 0.35, cz), Vector3(dims.x + 0.04, fascia_h, dims.z + 0.04), trim_col, 0.10, SurfaceKind.OPAQUE, true)

	var fl := Vector3(cx - hw, y0, cz - hd)
	var fr := Vector3(cx + hw, y0, cz - hd)
	var br := Vector3(cx + hw, y0, cz + hd)
	var bl := Vector3(cx - hw, y0, cz + hd)

	var ridge_half := maxf(0.15, (dims.x - dims.z) * 0.5) if dims.x >= dims.z else 0.15
	var rl := Vector3(cx - ridge_half, y1, cz)
	var rr := Vector3(cx + ridge_half, y1, cz)

	add_quad_outward(fr, rr, rl, fl, Vector3(0.0, hd, -dims.y), col.darkened(0.05), col.lightened(0.04))
	add_quad_outward(bl, rl, rr, br, Vector3(0.0, hd, dims.y), col.darkened(0.11), col.darkened(0.03))
	add_tri_outward(fl, rl, bl, Vector3(-dims.y, hw, 0.0), col.darkened(0.04))
	add_tri_outward(br, rr, fr, Vector3(dims.y, hw, 0.0), col.darkened(0.10))

	if with_chimney and dims.x >= 2.2 and dims.z >= 2.0:
		var ch_col := Color(0.66, 0.39, 0.30)
		var ch_x := cx + hw * 0.36
		var ch_z := cz + hd * 0.24
		var ch_h := dims.y * 0.72 + 0.38
		add_box(Vector3(ch_x, y0 + ch_h * 0.5, ch_z), Vector3(0.34, ch_h, 0.34), ch_col, 0.06)
		add_box(Vector3(ch_x, y0 + ch_h + 0.04, ch_z), Vector3(0.42, 0.08, 0.42), trim_col)

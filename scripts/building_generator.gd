extends RefCounted
class_name BuildingGenerator

const RES_WALLS := [
	Color(0.93, 0.91, 0.86),
	Color(0.89, 0.86, 0.79),
	Color(0.95, 0.94, 0.91),
	Color(0.86, 0.82, 0.75),
	Color(0.82, 0.68, 0.58), # Warm stucco / brick
]

const RES_ROOFS := [
	Color(0.76, 0.36, 0.24),
	Color(0.69, 0.31, 0.21),
	Color(0.80, 0.43, 0.27),
	Color(0.46, 0.54, 0.44),
	Color(0.28, 0.31, 0.35), # Charcoal slate
]

const COM_WALLS := [
	Color(0.88, 0.90, 0.93),
	Color(0.84, 0.87, 0.90),
	Color(0.91, 0.92, 0.91),
	Color(0.86, 0.82, 0.76),
]

const COM_ROOFS := [
	Color(0.31, 0.49, 0.71),
	Color(0.27, 0.43, 0.63),
	Color(0.37, 0.55, 0.75),
	Color(0.32, 0.36, 0.42),
]

const AWNING_COLORS := [
	Color(0.82, 0.26, 0.22),
	Color(0.20, 0.48, 0.76),
	Color(0.22, 0.58, 0.38),
	Color(0.86, 0.60, 0.18),
	Color(0.44, 0.32, 0.62),
]

const CAR_COLORS := [
	Color(0.82, 0.24, 0.22),
	Color(0.22, 0.42, 0.72),
	Color(0.90, 0.90, 0.88),
	Color(0.26, 0.28, 0.31),
	Color(0.85, 0.72, 0.24),
]

const IND_WALLS := [
	Color(0.82, 0.80, 0.75),
	Color(0.77, 0.76, 0.73),
	Color(0.85, 0.82, 0.75),
	Color(0.74, 0.77, 0.79),
]

const IND_ROOFS := [
	Color(0.78, 0.64, 0.28),
	Color(0.66, 0.52, 0.28),
	Color(0.72, 0.58, 0.26),
	Color(0.42, 0.46, 0.50),
]

const CLEAN_IND_WALLS := [
	Color(0.86, 0.88, 0.91),
	Color(0.91, 0.93, 0.95),
	Color(0.82, 0.85, 0.89),
]

const CLEAN_IND_ROOFS := [
	Color(0.34, 0.44, 0.54),
	Color(0.28, 0.40, 0.50),
	Color(0.40, 0.48, 0.56),
]

const CONTAINER_COLORS := [
	Color(0.78, 0.25, 0.21),
	Color(0.21, 0.46, 0.74),
	Color(0.24, 0.60, 0.38),
	Color(0.84, 0.62, 0.20),
]

const FLOWER_COLORS := [
	Color(0.86, 0.26, 0.28), # Crimson
	Color(0.92, 0.72, 0.20), # Marigold
	Color(0.62, 0.42, 0.82), # Lavender
	Color(0.94, 0.48, 0.58), # Rose
]

const RES_SINGLE_ROOFS: Array[Color] = [
	Color(0.76, 0.34, 0.20),
	Color(0.82, 0.42, 0.22),
	Color(0.68, 0.28, 0.18),
	Color(0.26, 0.28, 0.31),
]

const RES_MERGED_ROOFS: Array[Color] = [
	Color(0.30, 0.49, 0.32),
	Color(0.36, 0.54, 0.35),
	Color(0.27, 0.43, 0.30),
]


static func _abandoned_tint(col: Color, is_abandoned: bool, darken_amount: float = 0.28) -> Color:
	if not is_abandoned:
		return col
	var lum := col.get_luminance()
	var grey := Color(lum, lum, lum, col.a)
	return col.lerp(grey, 0.65).darkened(darken_amount)


static func generate_compound(
	zone_type: ZoneManager.ZoneType,
	building_size: Vector2,
	merge_count: int,
	rng: RandomNumberGenerator,
	local_lot_poly: PackedVector2Array = PackedVector2Array(),
	building_offset: Vector2 = Vector2.ZERO,
	tier_level: int = 1,
	is_abandoned: bool = false
) -> Dictionary:
	var mb := ArchMeshBuilder.new()
	var local_trees: Array[Vector3] = []

	match zone_type:
		ZoneManager.ZoneType.RESIDENTIAL:
			_build_residential(mb, building_size, merge_count, rng, local_trees, local_lot_poly, building_offset, tier_level, is_abandoned)
		ZoneManager.ZoneType.COMMERCIAL:
			_build_commercial(mb, building_size, merge_count, rng, local_trees, local_lot_poly, building_offset, tier_level, is_abandoned)
		ZoneManager.ZoneType.INDUSTRIAL:
			_build_industrial(mb, building_size, merge_count, rng, local_trees, local_lot_poly, building_offset, tier_level, is_abandoned)

	if is_abandoned:
		local_trees.clear()

	return {
		"mesh": mb.commit(is_abandoned),
		"local_trees": local_trees,
	}


# --- RESIDENTIAL ---
static func _build_residential(
	mb: ArchMeshBuilder,
	size: Vector2,
	merge_count: int,
	rng: RandomNumberGenerator,
	local_trees: Array[Vector3],
	local_lot_poly: PackedVector2Array,
	b_off: Vector2,
	tier_level: int = 1,
	is_abandoned: bool = false
) -> void:
	# RNG draw #1 MUST remain style_roll for BuildingManager._pick_suitability_biased_seed()
	var style_roll := rng.randf()
	var tier := clampi(tier_level, 1, 3)
	var w := maxf(4.0, size.x)
	var d := maxf(4.0, size.y)
	var hw := w * 0.5
	var hd := d * 0.5

	var lawn_col := (Color(0.41, 0.57, 0.25) if tier >= 3 else Color(0.44, 0.60, 0.26)).lightened(rng.randf_range(-0.03, 0.03))
	var fence_col := Color(0.72, 0.71, 0.68) if tier >= 3 else Color(0.36, 0.50, 0.21)
	if is_abandoned:
		lawn_col = Color(0.36, 0.35, 0.21) # Overgrown dry weeds
		fence_col = _abandoned_tint(fence_col, true, 0.20)

	var fence_h := 0.20 if tier >= 3 else 0.34
	if local_lot_poly.size() >= 3:
		mb.add_triangulated_poly_xz(local_lot_poly, 0.015, lawn_col)
		_mb_polygon_perimeter_fence(mb, local_lot_poly, fence_h, 0.15, fence_col, tier < 3)
	else:
		mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.25, d - 0.25), 0.015, lawn_col)
		mb.add_box(Vector3(0.0, fence_h * 0.5, hd - 0.2), Vector3(w - 0.4, fence_h, 0.16), fence_col, 0.08)
		mb.add_box(Vector3(-hw + 0.2, fence_h * 0.5, 0.4), Vector3(0.16, fence_h, d - 1.2), fence_col, 0.08)
		mb.add_box(Vector3(hw - 0.2, fence_h * 0.5, 0.4), Vector3(0.16, fence_h, d - 1.2), fence_col, 0.08)

	var wall_col: Color = RES_WALLS[rng.randi_range(0, RES_WALLS.size() - 1)]
	var roof_col: Color = RES_ROOFS[rng.randi_range(0, RES_ROOFS.size() - 1)]
	if merge_count >= 2 and tier == 2:
		roof_col = roof_col.lerp(Color(0.36, 0.52, 0.32), 0.45)
	wall_col = _abandoned_tint(wall_col, is_abandoned, 0.26)
	roof_col = _abandoned_tint(roof_col, is_abandoned, 0.30)
	var drive_col := Color(0.56, 0.55, 0.51) if is_abandoned else Color(0.79, 0.78, 0.74)
	var glass_col := _abandoned_tint(Color(0.27, 0.48, 0.66), is_abandoned, 0.36)
	var trim_col := _abandoned_tint(Color(0.95, 0.93, 0.89), is_abandoned, 0.26)
	var slate_col := _abandoned_tint(Color(0.34, 0.38, 0.44), is_abandoned, 0.24)
	var door_col := _abandoned_tint(Color(0.48, 0.31, 0.22), is_abandoned, 0.26)
	var plinth_col := _abandoned_tint(Color(0.78, 0.45, 0.34), is_abandoned, 0.26)

	if tier == 1:
		# === TIER 1: DETACHED HOMES ===
		if merge_count == 1:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			if style_roll >= 0.72 and w >= 6.0 and d >= 7.2:
				# Upper-Class Pool Villa w/ Framed Windows, Chimney & Garage Door
				var drive_w := minf(2.1, w * 0.28)
				var drive_x := b_off.x + side * (hw - drive_w * 0.5 - 0.25)
				var drive_len := d * 0.44
				mb.add_flat_quad(Vector2(drive_x, b_off.y - hd + drive_len * 0.5), Vector2(drive_w, drive_len), 0.02, drive_col)
				if rng.randf() < 0.65 and not is_abandoned:
					var car_col: Color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
					_mb_parked_car(mb, Vector2(drive_x, b_off.y - hd + drive_len * 0.55), 1.52, 0.86, car_col, true)

				var bw := w * 0.64
				var bd := d * 0.40
				var bh := rng.randf_range(1.90, 2.38)
				var bx := b_off.x - side * (w * 0.11)
				var bz := b_off.y - hd * 0.18
				mb.add_box(Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), wall_col, 0.10)
				mb.add_hip_roof(Vector3(bx, bh, bz), Vector3(bw + 0.42, 0.90, bd + 0.42), roof_col, trim_col, true)
				mb.add_window_grid(Vector3(bx, 0.0, bz), Vector3(bw, bh, bd), 1, 1.35, 0.66, 0.78, 0.55, 0.36, glass_col, trim_col)
				mb.add_front_door(Vector3(bx - side * (bw * 0.18), 0.02, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), 0.64, 1.24, door_col, glass_col, trim_col)

				var gar_w := bw * 0.46
				var gar_d := bd * 0.58
				var gx := bx + side * (bw * 0.38)
				var gz := bz - bd * 0.16
				mb.add_box(Vector3(gx, bh * 0.40, gz), Vector3(gar_w, bh * 0.80, gar_d), wall_col.darkened(0.03), 0.10)
				mb.add_gable_roof(Vector3(gx, bh * 0.80, gz), Vector3(gar_w + 0.30, 0.58, gar_d + 0.30), roof_col.darkened(0.04), false, trim_col, false, wall_col)
				mb.add_garage_door(Vector3(gx, 0.02, gz - gar_d * 0.5), Vector3(0.0, 0.0, -1.0), minf(1.35, gar_w * 0.70), minf(1.22, bh * 0.62), trim_col.darkened(0.08), trim_col)

				var house_rear := bz + bd * 0.5
				var rear_avail := (b_off.y + hd - 0.35) - (house_rear + 0.30)
				if rear_avail >= 2.2:
					var pool_w := clampf(w * 0.48, 2.4, 4.2)
					var pool_d := clampf(rear_avail * 0.72, 1.8, 2.8)
					var pool_x := b_off.x - side * (w * 0.08)
					var pool_z := house_rear + 0.30 + pool_d * 0.5
					_mb_swimming_pool(mb, Vector2(pool_x, pool_z), Vector2(pool_w, pool_d), is_abandoned)

				local_trees.append(Vector3(b_off.x + side * (hw * 0.56), 0.0, b_off.y + hd * 0.56))
				if rng.randf() < 0.55:
					local_trees.append(Vector3(b_off.x - side * (hw * 0.58), 0.0, b_off.y + hd * 0.60))

			elif style_roll < 0.34:
				# Compact Starter Cottage with Covered Front Porch, Framed Windows & Chimney
				var drive_x := b_off.x + side * (hw * 0.52)
				var drive_len := d * 0.46
				mb.add_flat_quad(Vector2(drive_x, b_off.y - hd + drive_len * 0.5), Vector2(1.25, drive_len), 0.02, drive_col)
				if rng.randf() < 0.45 and not is_abandoned:
					var car_col: Color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
					_mb_parked_car(mb, Vector2(drive_x, b_off.y - hd + drive_len * 0.55), 1.46, 0.82, car_col, true)

				var bw := w * rng.randf_range(0.54, 0.62)
				var bd := d * rng.randf_range(0.40, 0.47)
				var bh := rng.randf_range(1.62, 1.92)
				var bx := b_off.x - side * (w * 0.12)
				var bz := b_off.y - hd * 0.04
				mb.add_box(Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), wall_col, 0.10)
				mb.add_hip_roof(Vector3(bx, bh, bz), Vector3(bw + 0.38, 0.78, bd + 0.38), roof_col, trim_col, true)
				mb.add_window_grid(Vector3(bx, 0.0, bz), Vector3(bw, bh, bd), 1, 1.35, 0.62, 0.70, 0.48, 0.34, glass_col, trim_col, false, 14)
				mb.add_front_door(Vector3(bx, 0.16, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), 0.60, 1.15, door_col, glass_col, trim_col)
				if bw >= 3.2:
					for ws: float in [-1.0, 1.0]:
						mb.add_framed_window(Vector3(bx + ws * (bw * 0.32), bh * 0.54, bz - bd * 0.5), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.54, 0.64, glass_col, trim_col, trim_col.darkened(0.10))

				var porch_w := bw * 0.72
				var porch_d := 0.95
				var porch_z := bz - bd * 0.5 - porch_d * 0.5
				mb.add_box(Vector3(bx, 0.08, porch_z), Vector3(porch_w, 0.16, porch_d), _abandoned_tint(Color(0.72, 0.60, 0.46), is_abandoned, 0.22), 0.08)
				mb.add_box(Vector3(bx, bh * 0.80, porch_z), Vector3(porch_w + 0.18, 0.12, porch_d + 0.18), roof_col.darkened(0.06), 0.08, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
				for ps: float in [-1.0, 1.0]:
					mb.add_box(Vector3(bx + ps * (porch_w * 0.44), bh * 0.42, porch_z - porch_d * 0.40), Vector3(0.11, bh * 0.74, 0.11), trim_col, 0.06)

				local_trees.append(Vector3(b_off.x + side * (hw * 0.52), 0.0, b_off.y + hd * 0.52))
				if rng.randf() < 0.65:
					local_trees.append(Vector3(b_off.x - side * (hw * 0.48), 0.0, b_off.y + hd * 0.58))

			else:
				# Suburban L-Wing Home + Backyard Patio, Framed Windows & Overhanging Gables
				var drive_x := b_off.x + side * (hw * 0.48)
				var drive_len := d * 0.46
				mb.add_flat_quad(Vector2(drive_x, b_off.y - hd + drive_len * 0.5), Vector2(1.45, drive_len), 0.02, drive_col)
				if rng.randf() < 0.50 and not is_abandoned:
					var car_col: Color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
					_mb_parked_car(mb, Vector2(drive_x, b_off.y - hd + drive_len * 0.52), 1.50, 0.85, car_col, true)

				var bw := w * rng.randf_range(0.56, 0.68)
				var bd := d * rng.randf_range(0.45, 0.54)
				var bh := rng.randf_range(1.75, 2.22)
				var bx := b_off.x - side * (w * 0.10)
				var bz := b_off.y - hd * 0.08
				mb.add_box(Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), wall_col, 0.10)
				mb.add_gable_roof(Vector3(bx, bh, bz), Vector3(bw + 0.38, rng.randf_range(0.75, 1.00), bd + 0.38), roof_col, bw >= bd, trim_col, true, wall_col)
				mb.add_window_grid(Vector3(bx, 0.0, bz), Vector3(bw, bh, bd), 1, 1.40, 0.64, 0.74, 0.52, 0.36, glass_col, trim_col)
				mb.add_front_door(Vector3(bx - side * (bw * 0.16), 0.02, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), 0.62, 1.20, door_col, glass_col, trim_col)

				if rng.randf() < 0.75:
					var wing_w := bw * 0.48
					var wing_d := bd * 0.52
					var wx := bx + side * (bw * 0.36)
					var wz := bz + bd * 0.22
					mb.add_box(Vector3(wx, bh * 0.45, wz), Vector3(wing_w, bh * 0.9, wing_d), wall_col.darkened(0.03), 0.10)
					mb.add_gable_roof(Vector3(wx, bh * 0.9, wz), Vector3(wing_w + 0.30, 0.68, wing_d + 0.30), roof_col.darkened(0.04), false, trim_col, false, wall_col)
					mb.add_window_grid(Vector3(wx, 0.0, wz), Vector3(wing_w, bh * 0.9, wing_d), 1, 1.30, 0.56, 0.66, 0.46, 0.32, glass_col, trim_col)

				var patio_z := bz + bd * 0.5 + 0.75
				if patio_z + 0.65 <= b_off.y + hd - 0.3:
					mb.add_flat_quad(Vector2(bx - side * (bw * 0.12), patio_z), Vector2(bw * 0.52, 1.2), 0.021, _abandoned_tint(Color(0.82, 0.80, 0.75), is_abandoned, 0.22))

				local_trees.append(Vector3(b_off.x + side * (hw * 0.55), 0.0, b_off.y + hd * 0.52))
				if rng.randf() < 0.6:
					local_trees.append(Vector3(b_off.x - side * (hw * 0.52), 0.0, b_off.y + hd * 0.58))
		else:
			# Downgraded 2x Tier 1: Double-Lot Ranch Duplex / Twin Cottages
			var unit_w := w * 0.38
			var bd := d * 0.44
			var bh := rng.randf_range(1.75, 2.15)
			var bz := b_off.y - hd * 0.06
			mb.add_flat_quad(Vector2(b_off.x, b_off.y - hd + d * 0.22), Vector2(minf(2.6, w * 0.18), d * 0.42), 0.02, drive_col)
			for s: float in [-1.0, 1.0]:
				var ux := b_off.x + s * (w * 0.24)
				var u_wall := wall_col if s < 0.0 else wall_col.darkened(0.03)
				mb.add_box(Vector3(ux, bh * 0.5, bz), Vector3(unit_w, bh, bd), u_wall, 0.10)
				mb.add_gable_roof(Vector3(ux, bh, bz), Vector3(unit_w + 0.34, 0.82, bd + 0.34), roof_col, true, trim_col, s < 0.0, u_wall)
				mb.add_window_grid(Vector3(ux, 0.0, bz), Vector3(unit_w, bh, bd), 1, 1.35, 0.60, 0.72, 0.50, 0.34, glass_col, trim_col)
				mb.add_front_door(Vector3(ux, 0.02, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), 0.60, 1.18, door_col, glass_col, trim_col)
			local_trees.append(Vector3(b_off.x - hw * 0.62, 0.0, b_off.y + hd * 0.54))
			local_trees.append(Vector3(b_off.x + hw * 0.62, 0.0, b_off.y + hd * 0.54))

	elif tier == 2:
		# === TIER 2: TOWNHOUSES & MANORS ===
		if merge_count == 1:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			if style_roll < 0.52:
				# 2-Story Narrow Brownstone / Rowhouse
				var bw := w * 0.72
				var bd := d * 0.50
				var bh := rng.randf_range(3.55, 4.05)
				var bz := b_off.y - hd * 0.04
				var brick_col := _abandoned_tint(Color(0.79, 0.49, 0.38) if rng.randf() < 0.55 else wall_col, is_abandoned, 0.26)
				mb.add_box(Vector3(b_off.x, bh * 0.5, bz), Vector3(bw, bh, bd), brick_col, 0.10)
				# Mid-floor stone cornice stringcourse
				mb.add_box(Vector3(b_off.x, bh * 0.50, bz), Vector3(bw + 0.14, 0.14, bd + 0.14), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
				mb.add_window_grid(Vector3(b_off.x, 0.0, bz), Vector3(bw, bh, bd), 2, 1.30, 0.62, 0.82, 0.52, 0.38, glass_col, trim_col, true)
				mb.add_gable_roof(Vector3(b_off.x, bh, bz), Vector3(bw + 0.36, 0.94, bd + 0.36), slate_col, false, trim_col, true, brick_col)

				# Stone stoop, framed door & entry walk
				var stoop_z := bz - bd * 0.5 - 0.42
				mb.add_box(Vector3(b_off.x, 0.18, stoop_z), Vector3(minf(2.0, bw * 0.44), 0.36, 0.84), trim_col.darkened(0.08), 0.08)
				mb.add_front_door(Vector3(b_off.x, 0.36, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), 0.68, 1.24, door_col, glass_col, trim_col)
				if bw >= 3.8:
					for ws: float in [-1.0, 1.0]:
						mb.add_framed_window(Vector3(b_off.x + ws * (bw * 0.33), 1.05, bz - bd * 0.5), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 0.58, 0.78, glass_col, trim_col, trim_col.darkened(0.12))
				var walk_len := (stoop_z - 0.42) - (b_off.y - hd)
				if walk_len > 0.3:
					mb.add_flat_quad(Vector2(b_off.x, b_off.y - hd + walk_len * 0.5), Vector2(1.1, walk_len), 0.021, drive_col)

				local_trees.append(Vector3(b_off.x - hw * 0.54, 0.0, b_off.y + hd * 0.56))
				local_trees.append(Vector3(b_off.x + hw * 0.54, 0.0, b_off.y + hd * 0.56))
			else:
				# 2-Story Suburban Colonial w/ Attached Garage, Framed Windows & Front Portico
				var drive_w := minf(1.85, w * 0.26)
				var drive_x := b_off.x + side * (hw - drive_w * 0.5 - 0.24)
				var drive_len := d * 0.46
				mb.add_flat_quad(Vector2(drive_x, b_off.y - hd + drive_len * 0.5), Vector2(drive_w, drive_len), 0.02, drive_col)
				if rng.randf() < 0.60 and not is_abandoned:
					var car_col: Color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
					_mb_parked_car(mb, Vector2(drive_x, b_off.y - hd + drive_len * 0.52), 1.48, 0.84, car_col, true)

				var bw := w * 0.64
				var bd := d * 0.46
				var bh := rng.randf_range(3.35, 3.85)
				var bx := b_off.x - side * (w * 0.11)
				var bz := b_off.y - hd * 0.06
				mb.add_box(Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), wall_col, 0.10)
				mb.add_box(Vector3(bx, bh * 0.50, bz), Vector3(bw + 0.14, 0.13, bd + 0.14), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
				mb.add_window_grid(Vector3(bx, 0.0, bz), Vector3(bw, bh, bd), 2, 1.32, 0.60, 0.78, 0.48, 0.36, glass_col, trim_col, true)
				mb.add_hip_roof(Vector3(bx, bh, bz), Vector3(bw + 0.40, 1.00, bd + 0.40), roof_col, trim_col, true)

				# 1-story side garage w/ panelled garage door
				var gar_w := maxf(1.5, bw * 0.44)
				var gar_d := bd * 0.62
				var gx := bx + side * (bw * 0.42)
				var gz := bz + bd * 0.08
				mb.add_box(Vector3(gx, 0.95, gz), Vector3(gar_w, 1.90, gar_d), wall_col.darkened(0.04), 0.10)
				mb.add_gable_roof(Vector3(gx, 1.90, gz), Vector3(gar_w + 0.28, 0.62, gar_d + 0.28), roof_col.darkened(0.05), false, trim_col, false, wall_col)
				mb.add_garage_door(Vector3(gx, 0.02, gz - gar_d * 0.5), Vector3(0.0, 0.0, -1.0), minf(1.30, gar_w * 0.70), 1.24, trim_col.darkened(0.08), trim_col)

				# Covered front portico + entry door
				var porch_z := bz - bd * 0.5 - 0.45
				mb.add_front_door(Vector3(bx, 0.02, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), 0.64, 1.24, door_col, glass_col, trim_col)
				mb.add_box(Vector3(bx, 1.65, porch_z), Vector3(bw * 0.52, 0.16, 0.88), roof_col.darkened(0.06), 0.08, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
				for ps: float in [-1.0, 1.0]:
					mb.add_box(Vector3(bx + ps * (bw * 0.22), 0.82, porch_z - 0.32), Vector3(0.11, 1.64, 0.11), trim_col, 0.06)

				local_trees.append(Vector3(b_off.x + side * (hw * 0.52), 0.0, b_off.y + hd * 0.56))
				local_trees.append(Vector3(b_off.x - side * (hw * 0.52), 0.0, b_off.y + hd * 0.58))
		else:
			if style_roll < 0.48 and w >= 10.0:
				# Attached 2-Story Townhouse Row
				var unit_count := clampi(merge_count + (1 if w >= 14.0 else 0), 2, 4)
				var total_w := w * 0.86
				var unit_w := total_w / float(unit_count)
				var bd := d * 0.50
				var bz := b_off.y - hd * 0.04

				for u in range(unit_count):
					var ux := b_off.x - total_w * 0.5 + unit_w * 0.5 + float(u) * unit_w
					var uh := rng.randf_range(3.35, 3.90)
					var u_wall: Color = _abandoned_tint(RES_WALLS[(u + rng.randi()) % RES_WALLS.size()], is_abandoned, 0.26)
					var u_roof: Color = _abandoned_tint(RES_ROOFS[(u + rng.randi()) % RES_ROOFS.size()], is_abandoned, 0.30)
					mb.add_box(Vector3(ux, uh * 0.5, bz), Vector3(unit_w - 0.06, uh, bd), u_wall, 0.10)
					mb.add_window_grid(Vector3(ux, 0.0, bz), Vector3(unit_w - 0.06, uh, bd), 2, 1.25, 0.58, 0.78, 0.50, 0.36, glass_col, trim_col, true, 3)
					mb.add_gable_roof(Vector3(ux, uh, bz), Vector3(unit_w + 0.14, 0.88, bd + 0.32), u_roof, false, trim_col, u % 2 == 0, u_wall)
					mb.add_front_door(Vector3(ux, 0.30, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), minf(0.62, unit_w * 0.26), 1.18, door_col, glass_col, trim_col)

					var walk_len := (bz - bd * 0.5) - (b_off.y - hd)
					if walk_len > 0.4:
						mb.add_flat_quad(Vector2(ux, b_off.y - hd + walk_len * 0.5), Vector2(0.85, walk_len), 0.021, drive_col)
					mb.add_box(Vector3(ux, 0.15, bz - bd * 0.5 - 0.35), Vector3(minf(1.25, unit_w * 0.55), 0.30, 0.70), trim_col.darkened(0.08), 0.08)

				local_trees.append(Vector3(b_off.x - hw * 0.66, 0.0, b_off.y + hd * 0.56))
				local_trees.append(Vector3(b_off.x, 0.0, b_off.y + hd * 0.60))
				local_trees.append(Vector3(b_off.x + hw * 0.66, 0.0, b_off.y + hd * 0.56))
			else:
				# 2-Story Courtyard Estate Manor with Backyard Pool
				var bw := w * 0.78
				var bd := d * 0.44
				var bh := rng.randf_range(3.35, 3.95)
				var bz := b_off.y - hd * 0.12
				mb.add_box(Vector3(b_off.x, bh * 0.5, bz), Vector3(bw, bh, bd), wall_col, 0.10)
				mb.add_box(Vector3(b_off.x, bh * 0.50, bz), Vector3(bw + 0.14, 0.14, bd + 0.14), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
				mb.add_window_grid(Vector3(b_off.x, 0.0, bz), Vector3(bw, bh, bd), 2, 1.38, 0.64, 0.80, 0.52, 0.36, glass_col, trim_col)
				mb.add_front_door(Vector3(b_off.x, 0.02, bz - bd * 0.5), Vector3(0.0, 0.0, -1.0), 0.78, 1.32, door_col, glass_col, trim_col)
				mb.add_hip_roof(Vector3(b_off.x, bh, bz), Vector3(bw + 0.42, 1.08, bd + 0.42), roof_col, trim_col, true)

				var wing_w := bw * 0.26
				var wing_d := bd * 0.44
				for s: float in [-1.0, 1.0]:
					var wx := b_off.x + s * (bw * 0.34)
					var wz := bz - bd * 0.35
					mb.add_box(Vector3(wx, bh * 0.44, wz), Vector3(wing_w, bh * 0.88, wing_d), wall_col.darkened(0.04), 0.10)
					mb.add_window_grid(Vector3(wx, 0.0, wz), Vector3(wing_w, bh * 0.88, wing_d), 2, 1.25, 0.56, 0.72, 0.44, 0.32, glass_col, trim_col)
					mb.add_gable_roof(Vector3(wx, bh * 0.88, wz), Vector3(wing_w + 0.28, 0.78, wing_d + 0.28), roof_col.darkened(0.03), false, trim_col, false, wall_col)

				mb.add_flat_quad(Vector2(b_off.x, b_off.y - hd + d * 0.20), Vector2(bw * 0.28, d * 0.38), 0.02, drive_col)

				var house_rear := bz + bd * 0.5
				var rear_avail := (b_off.y + hd - 0.35) - (house_rear + 0.35)
				if rear_avail >= 2.2:
					var pool_w := clampf(bw * 0.46, 3.0, 4.8)
					var pool_d := clampf(rear_avail * 0.70, 2.0, 3.0)
					_mb_swimming_pool(mb, Vector2(b_off.x, house_rear + 0.35 + pool_d * 0.5), Vector2(pool_w, pool_d), is_abandoned)

				local_trees.append(Vector3(b_off.x - hw * 0.68, 0.0, b_off.y + hd * 0.56))
				local_trees.append(Vector3(b_off.x + hw * 0.68, 0.0, b_off.y + hd * 0.56))

	else:
		# === TIER 3: URBAN APARTMENTS ===
		var brick_col := _abandoned_tint(Color(0.84, 0.76, 0.66) if rng.randf() < 0.5 else Color(0.92, 0.88, 0.80), is_abandoned, 0.26)
		var roof_garden_col := Color(0.36, 0.35, 0.21) if is_abandoned else Color(0.38, 0.60, 0.26)
		var roof_deck_col := _abandoned_tint(Color(0.72, 0.71, 0.68), is_abandoned, 0.22)
		if merge_count == 1:
			if style_roll < 0.52:
				# 4-Story Walk-Up Apartment w/ Terracotta Retail Plinth, Framed Windows & Glass Balconies
				var apt_w := w * 0.78
				var apt_d := d * 0.58
				var plinth_h := 1.75
				var upper_h := rng.randf_range(4.3, 5.1)
				var apt_h := plinth_h + upper_h
				var apt_z := b_off.y + hd * 0.06

				mb.add_retail_plinth(Vector3(b_off.x, 0.0, apt_z), Vector3(apt_w + 0.10, plinth_h, apt_d + 0.10), plinth_col, trim_col, glass_col, slate_col, false, is_abandoned)
				mb.add_parapet_box(Vector3(b_off.x, plinth_h, apt_z), Vector3(apt_w, upper_h, apt_d), brick_col, roof_deck_col, trim_col, 0.28, 0.22, 0.08)
				mb.add_window_grid(Vector3(b_off.x, plinth_h, apt_z), Vector3(apt_w, upper_h, apt_d), 3, 1.32, 0.66, 0.82, 0.34, 0.34, glass_col, trim_col)

				# Detailed glass-railed front balcony stack
				mb.add_balcony_stack(b_off.x, apt_z - apt_d * 0.5, -1.0, minf(2.6, apt_w * 0.40), plinth_h + 0.20, upper_h / 3.0, 2, trim_col, glass_col, glass_col)
				var walk_len := (apt_z - apt_d * 0.5) - (b_off.y - hd)
				if walk_len > 0.3:
					mb.add_flat_quad(Vector2(b_off.x, b_off.y - hd + walk_len * 0.5), Vector2(maxf(1.5, apt_w * 0.36), walk_len), 0.021, drive_col)

				# Rooftop stairwell bulkhead & green terrace patch
				_mb_rooftop_penthouse(mb, Vector3(b_off.x - apt_w * 0.18, apt_h, apt_z + apt_d * 0.06), Vector3(apt_w * 0.34, 1.10, apt_d * 0.44), brick_col.lightened(0.05), roof_deck_col, glass_col)
				mb.add_flat_quad(Vector2(b_off.x + apt_w * 0.20, apt_z), Vector2(apt_w * 0.32, apt_d * 0.52), apt_h + 0.03, roof_garden_col)

				local_trees.append(Vector3(b_off.x - hw * 0.62, 0.0, b_off.y + hd * 0.62))
				local_trees.append(Vector3(b_off.x + hw * 0.62, 0.0, b_off.y + hd * 0.62))
			else:
				# Modern Boutique Condo Tower w/ Glossy Glass Windows & Recessed Penthouse
				var apt_w := w * 0.78
				var apt_d := d * 0.56
				var plinth_h := 1.85
				var upper_h := rng.randf_range(4.6, 5.6)
				var apt_h := plinth_h + upper_h
				var apt_z := b_off.y + hd * 0.08
				var stucco_col := _abandoned_tint(Color(0.93, 0.91, 0.87), is_abandoned, 0.26)
				var accent_col := _abandoned_tint(Color(0.32, 0.50, 0.66), is_abandoned, 0.30)

				var plaza_d := maxf(1.4, (apt_z - apt_d * 0.5) - (b_off.y - hd) - 0.15)
				_mb_urban_plaza(mb, Vector2(b_off.x, b_off.y - hd + plaza_d * 0.5 + 0.1), Vector2(w - 0.8, plaza_d), 0.020, is_abandoned)

				mb.add_retail_plinth(Vector3(b_off.x, 0.0, apt_z), Vector3(apt_w + 0.12, plinth_h, apt_d + 0.12), accent_col.darkened(0.08), trim_col, glass_col, accent_col, true, is_abandoned)
				mb.add_parapet_box(Vector3(b_off.x, plinth_h, apt_z), Vector3(apt_w, upper_h, apt_d), stucco_col, roof_deck_col, trim_col, 0.28, 0.22, 0.08)
				mb.add_window_grid(Vector3(b_off.x, plinth_h, apt_z), Vector3(apt_w, upper_h, apt_d), 3, 1.35, 0.72, 0.88, 0.34, 0.34, glass_col, trim_col)
				mb.add_balcony_stack(b_off.x, apt_z - apt_d * 0.5, -1.0, minf(2.8, apt_w * 0.44), plinth_h + 0.22, upper_h / 3.0, 3, trim_col, glass_col, glass_col)

				# Stepped penthouse floor + rooftop terrace
				var ph_w := apt_w * 0.64
				var ph_d := apt_d * 0.62
				_mb_rooftop_penthouse(mb, Vector3(b_off.x, apt_h, apt_z + apt_d * 0.05), Vector3(ph_w, 1.25, ph_d), stucco_col.lightened(0.03), accent_col, glass_col.lightened(0.08))
				mb.add_flat_quad(Vector2(b_off.x, apt_z - apt_d * 0.30), Vector2(apt_w * 0.68, apt_d * 0.22), apt_h + 0.03, roof_garden_col)

				local_trees.append(Vector3(b_off.x - hw * 0.62, 0.0, b_off.y + hd * 0.62))
				local_trees.append(Vector3(b_off.x + hw * 0.62, 0.0, b_off.y + hd * 0.62))
		else:
			if style_roll < 0.52:
				# Mid-Rise L-Shaped / Stepped Urban Apartment Block (Reference Hero Archetype)
				var apt_w := w * 0.86
				var apt_d := d * 0.54
				var plinth_h := 1.85
				var upper_h := rng.randf_range(5.0, 6.2)
				var apt_h := plinth_h + upper_h
				var apt_z := b_off.y + hd * 0.06
				var terracotta_trim := _abandoned_tint(Color(0.80, 0.46, 0.34), is_abandoned, 0.26)

				var plaza_d := maxf(1.4, (apt_z - apt_d * 0.5) - (b_off.y - hd) - 0.15)
				_mb_urban_plaza(mb, Vector2(b_off.x, b_off.y - hd + plaza_d * 0.5 + 0.1), Vector2(w - 1.0, plaza_d), 0.020, is_abandoned)

				# Warm terracotta retail plinth + upper cream residential slab w/ terracotta parapet crown
				mb.add_retail_plinth(Vector3(b_off.x, 0.0, apt_z), Vector3(apt_w + 0.14, plinth_h, apt_d + 0.14), plinth_col, trim_col, glass_col, terracotta_trim, false, is_abandoned)
				mb.add_parapet_box(Vector3(b_off.x, plinth_h, apt_z), Vector3(apt_w, upper_h, apt_d), brick_col, roof_deck_col, terracotta_trim, 0.34, 0.24, 0.08)
				mb.add_window_grid(Vector3(b_off.x, plinth_h, apt_z), Vector3(apt_w, upper_h, apt_d), 4, 1.38, 0.68, 0.82, 0.34, 0.34, glass_col, trim_col)

				# Twin stacked glass-railed balcony columns flanking center bay
				for s: float in [-1.0, 1.0]:
					mb.add_balcony_stack(b_off.x + s * (apt_w * 0.28), apt_z - apt_d * 0.5, -1.0, minf(3.0, apt_w * 0.24), plinth_h + 0.22, upper_h / 4.0, 3, trim_col, glass_col, glass_col)

				# Rooftop penthouse & garden terrace
				_mb_rooftop_penthouse(mb, Vector3(b_off.x - apt_w * 0.22, apt_h, apt_z), Vector3(apt_w * 0.34, 1.35, apt_d * 0.52), terracotta_trim.lightened(0.08), roof_deck_col, glass_col)
				mb.add_flat_quad(Vector2(b_off.x + apt_w * 0.18, apt_z), Vector2(apt_w * 0.36, apt_d * 0.60), apt_h + 0.03, roof_garden_col)

				local_trees.append(Vector3(b_off.x - hw * 0.68, 0.0, b_off.y + hd * 0.58))
				local_trees.append(Vector3(b_off.x, 0.0, b_off.y + hd * 0.62))
				local_trees.append(Vector3(b_off.x + hw * 0.68, 0.0, b_off.y + hd * 0.58))
			else:
				# U-Shaped Courtyard Condo Complex w/ Glossy Sky-Lounge Bridge
				var main_w := w * 0.86
				var main_d := d * 0.36
				var plinth_h := 1.75
				var main_upper_h := rng.randf_range(4.8, 5.8)
				var main_h := plinth_h + main_upper_h
				var main_z := b_off.y + hd - main_d * 0.5 - 0.55
				var stucco_col := _abandoned_tint(Color(0.92, 0.89, 0.83), is_abandoned, 0.26)

				var wing_w := main_w * 0.28
				var wing_d := d * 0.30
				var wing_upper_h := main_upper_h * 0.82
				var wing_h := plinth_h + wing_upper_h
				var wing_z := main_z - main_d * 0.5 - wing_d * 0.5 + 0.08

				# Paved central entry courtyard
				var court_w := maxf(2.4, main_w - wing_w * 2.0 - 0.3)
				var court_d := maxf(1.8, (main_z - main_d * 0.5) - (b_off.y - hd) - 0.15)
				_mb_urban_plaza(mb, Vector2(b_off.x, b_off.y - hd + court_d * 0.5 + 0.1), Vector2(court_w, court_d), 0.020, is_abandoned)

				# Rear main slab w/ retail/lobby plinth & framed window grid
				mb.add_retail_plinth(Vector3(b_off.x, 0.0, main_z), Vector3(main_w + 0.10, plinth_h, main_d + 0.10), plinth_col, trim_col, glass_col, slate_col, false, is_abandoned)
				mb.add_parapet_box(Vector3(b_off.x, plinth_h, main_z), Vector3(main_w, main_upper_h, main_d), stucco_col, roof_deck_col, trim_col, 0.30, 0.22, 0.08)
				mb.add_window_grid(Vector3(b_off.x, plinth_h, main_z), Vector3(main_w, main_upper_h, main_d), 3, 1.38, 0.68, 0.82, 0.34, 0.34, glass_col, trim_col)

				# Twin forward wings
				for s: float in [-1.0, 1.0]:
					var wx := b_off.x + s * (main_w * 0.5 - wing_w * 0.5)
					mb.add_retail_plinth(Vector3(wx, 0.0, wing_z), Vector3(wing_w + 0.08, plinth_h, wing_d + 0.08), plinth_col, trim_col, glass_col, slate_col, false, is_abandoned)
					mb.add_parapet_box(Vector3(wx, plinth_h, wing_z), Vector3(wing_w, wing_upper_h, wing_d), stucco_col.darkened(0.03), roof_deck_col, trim_col, 0.28, 0.20, 0.08)
					mb.add_window_grid(Vector3(wx, plinth_h, wing_z), Vector3(wing_w, wing_upper_h, wing_d), 3, 1.30, 0.62, 0.76, 0.30, 0.30, glass_col, trim_col)

				# Elevated glossy glass sky-lounge bridge connecting the wings
				var bridge_w := main_w - wing_w * 2.0 + 0.25
				var br_y := wing_h * 0.60
				mb.add_curtain_wall_tier(Vector3(b_off.x, br_y, wing_z), Vector3(bridge_w, 1.45, minf(1.9, wing_d * 0.58)), glass_col.lightened(0.10), trim_col, 1, 1.15, 0.18, 0, true)

				# Rooftop penthouse & garden terraces
				_mb_rooftop_penthouse(mb, Vector3(b_off.x, main_h, main_z), Vector3(main_w * 0.34, 1.25, main_d * 0.64), stucco_col.lightened(0.04), roof_deck_col, glass_col)
				mb.add_flat_quad(Vector2(b_off.x - main_w * 0.30, main_z), Vector2(main_w * 0.20, main_d * 0.60), main_h + 0.03, roof_garden_col)
				mb.add_flat_quad(Vector2(b_off.x + main_w * 0.30, main_z), Vector2(main_w * 0.20, main_d * 0.60), main_h + 0.03, roof_garden_col)

				local_trees.append(Vector3(b_off.x - hw * 0.72, 0.0, b_off.y - hd + 1.0))
				local_trees.append(Vector3(b_off.x + hw * 0.72, 0.0, b_off.y - hd + 1.0))


# --- COMMERCIAL ---
static func _build_commercial(
	mb: ArchMeshBuilder,
	size: Vector2,
	merge_count: int,
	rng: RandomNumberGenerator,
	local_trees: Array[Vector3],
	local_lot_poly: PackedVector2Array,
	b_off: Vector2,
	tier_level: int = 1,
	is_abandoned: bool = false
) -> void:
	# RNG draw #1 MUST remain style_roll for BuildingManager._pick_suitability_biased_seed()
	var style_roll := rng.randf()
	var tier := clampi(tier_level, 1, 4)
	var w := maxf(4.0, size.x)
	var d := maxf(4.0, size.y)
	var hw := w * 0.5
	var hd := d * 0.5

	var apron_col := _abandoned_tint(Color(0.80, 0.79, 0.76), is_abandoned, 0.18)
	var lot_col := Color(0.28, 0.30, 0.33)
	var stripe_col := _abandoned_tint(Color(0.90, 0.90, 0.88), is_abandoned, 0.25)

	if local_lot_poly.size() >= 3:
		mb.add_triangulated_poly_xz(local_lot_poly, 0.015, apron_col)
		_mb_polygon_perimeter_fence(mb, local_lot_poly, 0.14, 0.20, _abandoned_tint(Color(0.68, 0.67, 0.64), is_abandoned, 0.20), false)
	else:
		mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.2, d - 0.2), 0.015, apron_col)

	var wall_col: Color = _abandoned_tint(COM_WALLS[rng.randi_range(0, COM_WALLS.size() - 1)], is_abandoned, 0.28)
	var roof_col: Color = _abandoned_tint(COM_ROOFS[rng.randi_range(0, COM_ROOFS.size() - 1)], is_abandoned, 0.32)
	var awning_col: Color = Color(0.42, 0.33, 0.23) if is_abandoned else AWNING_COLORS[rng.randi_range(0, AWNING_COLORS.size() - 1)]
	var glass_col := _abandoned_tint(Color(0.28, 0.56, 0.78), is_abandoned, 0.34)
	var sky_glass := _abandoned_tint(Color(0.32, 0.62, 0.84), is_abandoned, 0.32)
	var dark_glass := _abandoned_tint(Color(0.22, 0.48, 0.70), is_abandoned, 0.32)
	var mullion_col := _abandoned_tint(Color(0.92, 0.93, 0.95), is_abandoned, 0.26)
	var roof_deck_col := _abandoned_tint(Color(0.73, 0.75, 0.78), is_abandoned, 0.24)
	var trim_col := _abandoned_tint(Color(0.94, 0.93, 0.90), is_abandoned, 0.24)

	if tier == 1:
		# === TIER 1: NEIGHBORHOOD RETAIL ===
		if merge_count == 1:
			if style_roll >= 0.70 and w >= 6.8 and d >= 7.8:
				# L-Shaped Corner Shop w/ Framed Storefront Glazing & Parapet
				var side := -1.0 if rng.randf() < 0.5 else 1.0
				var main_w := w * 0.84
				var main_d := d * 0.36
				var main_z := b_off.y + hd - main_d * 0.5 - 0.45
				var bh := rng.randf_range(2.4, 3.0)
				mb.add_parapet_box(Vector3(b_off.x, 0.0, main_z), Vector3(main_w, bh, main_d), wall_col, roof_deck_col, trim_col, 0.26, 0.20, 0.10)
				mb.add_window_grid(Vector3(b_off.x, 0.0, main_z), Vector3(main_w, bh, main_d), 1, 1.55, 1.05, 1.15, 0.38, 0.45, glass_col, trim_col, false, 13)

				var wing_w := main_w * 0.38
				var wing_d := d * 0.38
				var wing_x := b_off.x + side * (main_w * 0.5 - wing_w * 0.5)
				var wing_z := main_z - main_d * 0.5 - wing_d * 0.5 + 0.05
				mb.add_parapet_box(Vector3(wing_x, 0.0, wing_z), Vector3(wing_w, bh * 0.92, wing_d), wall_col.darkened(0.03), roof_deck_col, trim_col, 0.24, 0.18, 0.10)
				mb.add_window_grid(Vector3(wing_x, 0.0, wing_z), Vector3(wing_w, bh * 0.92, wing_d), 1, 1.45, 0.92, 1.05, 0.35, 0.40, glass_col, trim_col)
				_mb_hvac_units(mb, Vector3(b_off.x, bh, main_z), Vector2(main_w * 0.78, main_d * 0.68), rng, 2)

				var awn_w := main_w - wing_w - 0.5
				var awn_x := b_off.x - side * (wing_w * 0.5)
				mb.add_storefront_awning(Vector3(awn_x, 1.72, main_z - main_d * 0.5), awn_w, 0.78, -1.0, awning_col)

				var court_w := main_w - wing_w - 0.3
				var court_d := wing_d + 0.6
				var court_x := b_off.x - side * (wing_w * 0.5)
				var court_z := b_off.y - hd + court_d * 0.5 + 0.2
				mb.add_flat_quad(Vector2(court_x, court_z), Vector2(court_w, court_d), 0.02, lot_col)
				_mb_parking_row(mb, Vector2(court_x, court_z), court_w - 0.6, court_d * 0.45, rng, 0.0 if is_abandoned else 0.45)

			elif style_roll < 0.36:
				# Gable-Roof Boutique / Cafe with Side Parking, Framed Windows & Front Patio
				var side := -1.0 if rng.randf() < 0.5 else 1.0
				var lot_w := maxf(2.1, w * 0.30)
				var lot_x := b_off.x + side * (hw - lot_w * 0.5 - 0.25)
				mb.add_flat_quad(Vector2(lot_x, b_off.y), Vector2(lot_w, d - 0.7), 0.02, lot_col)
				for s_i in range(2):
					var sz := b_off.y - hd * 0.35 + float(s_i) * (d * 0.42)
					mb.add_flat_quad(Vector2(lot_x, sz), Vector2(lot_w * 0.72, 0.11), 0.024, stripe_col)
					if rng.randf() < 0.45 and not is_abandoned:
						var car_col: Color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
						_mb_parked_car(mb, Vector2(lot_x, sz + 0.65), 1.38, 0.84, car_col, false)

				var bw := maxf(2.2, w - lot_w - 0.85)
				var bd := d * 0.48
				var bh := rng.randf_range(2.2, 2.75)
				var bx := b_off.x - side * (lot_w * 0.5 + 0.15)
				var bz := b_off.y + hd * 0.16
				mb.add_box(Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), wall_col, 0.10)
				mb.add_gable_roof(Vector3(bx, bh, bz), Vector3(bw + 0.34, 0.88, bd + 0.34), roof_col, true, trim_col, false, wall_col)
				mb.add_window_grid(Vector3(bx, 0.0, bz), Vector3(bw, bh, bd), 1, 1.45, 0.88, 1.02, 0.38, 0.42, glass_col, trim_col)
				mb.add_storefront_awning(Vector3(bx, 1.62, bz - bd * 0.5), bw * 0.78, 0.85, -1.0, awning_col)

				var patio_d := d * 0.24
				var patio_z := bz - bd * 0.5 - patio_d * 0.5 - 0.15
				mb.add_flat_quad(Vector2(bx, patio_z), Vector2(bw * 0.88, patio_d), 0.022, _abandoned_tint(Color(0.76, 0.63, 0.46), is_abandoned, 0.24))

			else:
				# Stepped-Parapet Storefront
				var lot_depth := d * 0.36
				var lot_z := b_off.y - hd + lot_depth * 0.5 + 0.1
				mb.add_flat_quad(Vector2(b_off.x, lot_z), Vector2(w - 0.8, lot_depth), 0.02, lot_col)
				_mb_parking_row(mb, Vector2(b_off.x, lot_z - lot_depth * 0.18), w - 2.2, lot_depth * 0.42, rng, 0.0 if is_abandoned else 0.38)

				var b_depth := d * 0.46
				var b_z := b_off.y + hd - b_depth * 0.5 - 0.55
				var bw := w * 0.82
				var bh := rng.randf_range(2.45, 3.10)
				mb.add_parapet_box(Vector3(b_off.x, 0.0, b_z), Vector3(bw, bh, b_depth), wall_col, roof_deck_col, trim_col, 0.28, 0.22, 0.10)
				mb.add_box(Vector3(b_off.x, bh + 0.36, b_z - b_depth * 0.5 + 0.18), Vector3(bw * 0.68, 0.46, 0.30), wall_col.lightened(0.06), 0.06)
				mb.add_window_grid(Vector3(b_off.x, 0.0, b_z), Vector3(bw, bh, b_depth), 1, 1.55, 1.05, 1.18, 0.35, 0.50, glass_col, trim_col, false, 13)
				mb.add_storefront_awning(Vector3(b_off.x, 1.72, b_z - b_depth * 0.5), bw * 0.78, 0.80, -1.0, awning_col)
				_mb_hvac_units(mb, Vector3(b_off.x, bh, b_z), Vector2(bw * 0.8, b_depth * 0.7), rng, 2)
		else:
			# Downgraded 2x/3x Tier 1: Low-Rise Neighborhood Market Strip
			var lot_depth := d * 0.40
			var lot_z := b_off.y - hd + lot_depth * 0.5 + 0.12
			mb.add_flat_quad(Vector2(b_off.x, lot_z), Vector2(w - 0.9, lot_depth), 0.02, lot_col)
			_mb_parking_row(mb, Vector2(b_off.x, lot_z - lot_depth * 0.14), w - 2.2, lot_depth * 0.42, rng, 0.0 if is_abandoned else 0.36)

			var b_depth := d * 0.42
			var b_z := b_off.y + hd - b_depth * 0.5 - 0.55
			var units := clampi(merge_count, 2, 3)
			var gap := 0.25
			var total_w := w - 1.2
			var unit_w := (total_w - gap * float(units - 1)) / float(units)
			for u in range(units):
				var ux := b_off.x - total_w * 0.5 + unit_w * 0.5 + float(u) * (unit_w + gap)
				var uh := rng.randf_range(2.5, 3.05)
				var u_wall: Color = _abandoned_tint(COM_WALLS[(u + rng.randi()) % COM_WALLS.size()], is_abandoned, 0.28)
				var u_awn: Color = Color(0.42, 0.33, 0.23) if is_abandoned else AWNING_COLORS[(u + rng.randi()) % AWNING_COLORS.size()]
				mb.add_parapet_box(Vector3(ux, 0.0, b_z), Vector3(unit_w, uh, b_depth), u_wall, roof_deck_col, trim_col, 0.24, 0.18, 0.10)
				mb.add_window_grid(Vector3(ux, 0.0, b_z), Vector3(unit_w, uh, b_depth), 1, 1.50, 0.95, 1.08, 0.36, 0.44, glass_col, trim_col, false, 1)
				mb.add_storefront_awning(Vector3(ux, 1.65, b_z - b_depth * 0.5), unit_w * 0.80, 0.72, -1.0, u_awn)
				_mb_hvac_units(mb, Vector3(ux, uh, b_z), Vector2(unit_w * 0.78, b_depth * 0.72), rng, 1)

	elif tier == 2:
		# === TIER 2: COMMUNITY RETAIL & PLAZAS ===
		if merge_count == 1:
			if style_roll < 0.52:
				# 2-Story Main Street Mixed-Use Shop w/ Retail Plinth & Upper Framed Windows
				var lot_depth := d * 0.30
				var lot_z := b_off.y - hd + lot_depth * 0.5 + 0.1
				mb.add_flat_quad(Vector2(b_off.x, lot_z), Vector2(w - 0.8, lot_depth), 0.02, lot_col)
				_mb_parking_row(mb, Vector2(b_off.x, lot_z - lot_depth * 0.12), w - 2.0, lot_depth * 0.44, rng, 0.0 if is_abandoned else 0.44)

				var b_depth := d * 0.52
				var b_z := b_off.y + hd - b_depth * 0.5 - 0.50
				var bw := w * 0.84
				var plinth_h := 2.05
				var upper_h := rng.randf_range(2.55, 3.15)
				var bh := plinth_h + upper_h
				var plinth_col := _abandoned_tint(Color(0.76, 0.47, 0.36), is_abandoned, 0.26)

				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(bw + 0.10, plinth_h, b_depth + 0.10), plinth_col, trim_col, glass_col, awning_col, true, is_abandoned)
				mb.add_parapet_box(Vector3(b_off.x, plinth_h, b_z), Vector3(bw, upper_h, b_depth), wall_col, roof_deck_col, roof_col, 0.30, 0.22, 0.08)
				mb.add_window_grid(Vector3(b_off.x, plinth_h, b_z), Vector3(bw, upper_h, b_depth), 2, 1.32, 0.68, 0.78, 0.28, 0.28, glass_col, trim_col)
				mb.add_box(Vector3(b_off.x, bh + 0.36, b_z - b_depth * 0.5 + 0.20), Vector3(bw * 0.68, 0.42, 0.30), wall_col.lightened(0.05), 0.05)
				_mb_hvac_units(mb, Vector3(b_off.x, bh, b_z), Vector2(bw * 0.78, b_depth * 0.72), rng, 2)
			else:
				# 2-Story Corner Bank / Commercial Emporium w/ Columned Portico
				var side := -1.0 if rng.randf() < 0.5 else 1.0
				var lot_w := maxf(2.0, w * 0.24)
				var lot_x := b_off.x + side * (hw - lot_w * 0.5 - 0.22)
				mb.add_flat_quad(Vector2(lot_x, b_off.y), Vector2(lot_w, d - 0.7), 0.02, lot_col)
				for s_i in range(2):
					var sz := b_off.y - hd * 0.30 + float(s_i) * (d * 0.42)
					mb.add_flat_quad(Vector2(lot_x, sz), Vector2(lot_w * 0.70, 0.11), 0.024, stripe_col)

				var bw := maxf(2.6, w - lot_w - 0.70)
				var b_depth := d * 0.56
				var bh := rng.randf_range(4.6, 5.3)
				var bx := b_off.x - side * (lot_w * 0.5 + 0.12)
				var b_z := b_off.y + hd * 0.10
				var stone_wall := _abandoned_tint(Color(0.91, 0.89, 0.84), is_abandoned, 0.26)
				mb.add_parapet_box(Vector3(bx, 0.0, b_z), Vector3(bw, bh, b_depth), stone_wall, roof_deck_col, roof_col, 0.32, 0.24, 0.10)
				mb.add_box(Vector3(bx, bh * 0.48, b_z), Vector3(bw + 0.16, 0.16, b_depth + 0.16), trim_col, 0.06, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
				mb.add_window_grid(Vector3(bx, 0.0, b_z), Vector3(bw, bh, b_depth), 2, 1.38, 0.72, 0.94, 0.58, 0.45, glass_col, trim_col, true)
				mb.add_front_door(Vector3(bx, 0.02, b_z - b_depth * 0.5), Vector3(0.0, 0.0, -1.0), minf(1.25, bw * 0.36), 1.65, roof_col.darkened(0.18), glass_col, trim_col)

				# Columned entrance portico
				var port_w := bw * 0.58
				var port_z := b_z - b_depth * 0.5 - 0.55
				mb.add_box(Vector3(bx, 2.30, port_z), Vector3(port_w, 0.28, 1.12), roof_col, 0.08, ArchMeshBuilder.SurfaceKind.OPAQUE, true)
				for cs: float in [-1.0, 1.0]:
					mb.add_box(Vector3(bx + cs * (port_w * 0.40), 1.12, port_z - 0.34), Vector3(0.24, 2.24, 0.24), stone_wall.lightened(0.06), 0.08)
				_mb_hvac_units(mb, Vector3(bx, bh, b_z), Vector2(bw * 0.74, b_depth * 0.70), rng, 2)
		else:
			if style_roll >= 0.50:
				# Anchor Supermarket / Big-Box Retail Center w/ Glazed Entry Tower
				var lot_depth := d * 0.42
				var lot_z := b_off.y - hd + lot_depth * 0.5 + 0.1
				mb.add_flat_quad(Vector2(b_off.x, lot_z), Vector2(w - 0.8, lot_depth), 0.02, lot_col)
				_mb_parking_row(mb, Vector2(b_off.x, lot_z - lot_depth * 0.24), w - 2.2, lot_depth * 0.34, rng, 0.0 if is_abandoned else 0.46)
				_mb_parking_row(mb, Vector2(b_off.x, lot_z + lot_depth * 0.22), w - 2.2, lot_depth * 0.34, rng, 0.0 if is_abandoned else 0.36)

				var b_depth := d * 0.44
				var b_z := b_off.y + hd - b_depth * 0.5 - 0.5
				var bw := w * 0.88
				var bh := rng.randf_range(3.9, 4.5)
				mb.add_parapet_box(Vector3(b_off.x, 0.0, b_z), Vector3(bw, bh, b_depth), wall_col, roof_deck_col, awning_col, 0.34, 0.24, 0.10)
				mb.add_window_grid(Vector3(b_off.x, 0.0, b_z), Vector3(bw, bh, b_depth), 1, 2.0, 1.35, 1.30, 0.42, 1.65, glass_col, trim_col, false, 13)
				var tower_w := minf(5.2, bw * 0.28)
				mb.add_curtain_wall_tier(Vector3(b_off.x, bh, b_z - b_depth * 0.16), Vector3(tower_w, 1.65, b_depth * 0.64), sky_glass, mullion_col, 1, 1.25, 0.22, 0, true)
				mb.add_storefront_awning(Vector3(b_off.x, 2.0, b_z - b_depth * 0.5), bw * 0.72, 0.95, -1.0, awning_col)
				_mb_hvac_units(mb, Vector3(b_off.x, bh, b_z), Vector2(bw * 0.86, b_depth * 0.74), rng, 4)
			else:
				# L-Shaped (2x) or U-Shaped (3x) Multi-Tenant Strip Plaza w/ 2-Story Corner Anchor
				var is_u_shape := (merge_count >= 3 and w >= 18.0)
				var wing_w := clampf(w * 0.22, 3.0, 4.8)
				var wing_d := d * 0.36
				var b_depth := d * 0.44
				var b_z := b_off.y + hd - b_depth * 0.5 - 0.55

				var lot_x := b_off.x if is_u_shape else (b_off.x - wing_w * 0.45)
				var lot_w := (w - wing_w * 2.0 - 1.2) if is_u_shape else (w - wing_w - 1.2)
				var lot_depth := d * 0.38
				var lot_z := b_off.y - hd + lot_depth * 0.5 + 0.15
				mb.add_flat_quad(Vector2(lot_x, lot_z), Vector2(maxf(3.0, lot_w), lot_depth), 0.02, lot_col)
				_mb_parking_row(mb, Vector2(lot_x, lot_z - lot_depth * 0.16), maxf(2.4, lot_w - 1.2), lot_depth * 0.42, rng, 0.0 if is_abandoned else 0.44)

				var units := clampi(merge_count, 2, 3)
				var gap := 0.25
				var total_w := w - 1.2
				var unit_w := (total_w - gap * float(units - 1)) / float(units)
				for u in range(units):
					var ux := b_off.x - total_w * 0.5 + unit_w * 0.5 + float(u) * (unit_w + gap)
					var uh := rng.randf_range(3.4, 4.1)
					var u_wall: Color = _abandoned_tint(COM_WALLS[(u + rng.randi()) % COM_WALLS.size()], is_abandoned, 0.28)
					var u_roof: Color = _abandoned_tint(COM_ROOFS[(u + rng.randi()) % COM_ROOFS.size()], is_abandoned, 0.32)
					var u_awn: Color = Color(0.42, 0.33, 0.23) if is_abandoned else AWNING_COLORS[(u + rng.randi()) % AWNING_COLORS.size()]
					mb.add_parapet_box(Vector3(ux, 0.0, b_z), Vector3(unit_w, uh, b_depth), u_wall, roof_deck_col, u_roof, 0.26, 0.20, 0.10)
					mb.add_window_grid(Vector3(ux, 0.0, b_z), Vector3(unit_w, uh, b_depth), 2, 1.40, 0.80, 0.85, 0.35, 0.35, glass_col, trim_col, false, 1)
					mb.add_storefront_awning(Vector3(ux, 1.75, b_z - b_depth * 0.5), unit_w * 0.84, 0.80, -1.0, u_awn)
					_mb_hvac_units(mb, Vector3(ux, uh, b_z), Vector2(unit_w * 0.78, b_depth * 0.72), rng, 2)

				# 2-Story corner anchor wing(s)
				var wing_z := b_z - b_depth * 0.5 - wing_d * 0.5 + 0.1
				var anchor_h := rng.randf_range(4.8, 5.4)
				var right_wx := b_off.x + total_w * 0.5 - wing_w * 0.5
				mb.add_parapet_box(Vector3(right_wx, 0.0, wing_z), Vector3(wing_w, anchor_h, wing_d), wall_col, roof_deck_col, roof_col, 0.28, 0.20, 0.10)
				mb.add_window_grid(Vector3(right_wx, 0.0, wing_z), Vector3(wing_w, anchor_h, wing_d), 2, 1.35, 0.72, 0.88, 0.48, 0.42, glass_col, trim_col)
				if is_u_shape:
					var left_wx := b_off.x - total_w * 0.5 + wing_w * 0.5
					mb.add_parapet_box(Vector3(left_wx, 0.0, wing_z), Vector3(wing_w, anchor_h * 0.92, wing_d), wall_col.darkened(0.03), roof_deck_col, roof_col, 0.26, 0.20, 0.10)
					mb.add_window_grid(Vector3(left_wx, 0.0, wing_z), Vector3(wing_w, anchor_h * 0.92, wing_d), 2, 1.35, 0.70, 0.82, 0.45, 0.40, glass_col, trim_col)

	elif tier == 3:
		# === TIER 3: MID-RISE BUSINESS DISTRICT ===
		if merge_count == 1:
			var plaza_d := d * 0.28
			var plaza_z := b_off.y - hd + plaza_d * 0.5 + 0.1
			_mb_urban_plaza(mb, Vector2(b_off.x, plaza_z), Vector2(w - 0.8, plaza_d), 0.020, is_abandoned)

			var b_depth := d * 0.58
			var b_z := b_off.y + hd - b_depth * 0.5 - 0.45
			var base_w := w * 0.80

			if style_roll < 0.52:
				# Boutique 4-Story Office Tower (Glazed Plinth + Framed Stone Upper)
				var h1 := rng.randf_range(2.6, 3.1)
				var h2 := rng.randf_range(5.4, 6.4)
				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, dark_glass, roof_col, true, is_abandoned)

				var shaft_w := base_w * 0.86
				var shaft_d := b_depth * 0.86
				mb.add_parapet_box(Vector3(b_off.x, h1, b_z), Vector3(shaft_w, h2, shaft_d), wall_col.lightened(0.04), roof_deck_col, mullion_col, 0.30, 0.22, 0.08)
				mb.add_window_grid(Vector3(b_off.x, h1, b_z), Vector3(shaft_w, h2, shaft_d), 4, 1.32, 0.74, 0.86, 0.34, 0.34, sky_glass, mullion_col)
				_mb_rooftop_penthouse(mb, Vector3(b_off.x, h1 + h2, b_z), Vector3(shaft_w * 0.54, 1.25, shaft_d * 0.54), mullion_col, roof_deck_col, dark_glass)
			else:
				# Modern Glass Curtain-Wall Financial Building w/ Cantilevered Crown
				var h1 := rng.randf_range(2.5, 2.9)
				var h2 := rng.randf_range(5.6, 6.6)
				var h3 := rng.randf_range(1.5, 1.9)
				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w * 0.92, h1, b_depth * 0.92), mullion_col.darkened(0.05), mullion_col, dark_glass, dark_glass, false, is_abandoned)

				var shaft_w := base_w * 0.82
				var shaft_d := b_depth * 0.82
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1, b_z), Vector3(shaft_w, h2, shaft_d), sky_glass, mullion_col, 4, 1.15, 0.28, 2, false)
				# Cantilevered executive crown
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1 + h2, b_z), Vector3(shaft_w * 1.07, h3, shaft_d * 1.07), sky_glass.lightened(0.06), mullion_col, 1, 1.15, 0.26, 0, true)

		elif merge_count == 2:
			var plaza_d := d * 0.28
			var plaza_z := b_off.y - hd + plaza_d * 0.5 + 0.1
			_mb_urban_plaza(mb, Vector2(b_off.x, plaza_z), Vector2(w - 1.0, plaza_d), 0.020, is_abandoned)

			var b_depth := d * 0.56
			var b_z := b_off.y + hd - b_depth * 0.5 - 0.50
			var base_w := w * 0.84

			if style_roll < 0.52:
				# Stepped 3-Tier Mid-Rise Glass Office Tower
				var h1 := rng.randf_range(3.0, 3.5)
				var h2 := rng.randf_range(4.2, 5.0)
				var h3 := rng.randf_range(3.0, 3.8)

				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, glass_col, roof_col, true, is_abandoned)
				var mid_w := base_w * 0.78
				var mid_d := b_depth * 0.80
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1, b_z), Vector3(mid_w, h2, mid_d), sky_glass, mullion_col, 3, 1.18, 0.30, 2, true)
				var top_w := mid_w * 0.70
				var top_d := mid_d * 0.74
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1 + h2, b_z), Vector3(top_w, h3, top_d), sky_glass.lightened(0.05), mullion_col, 2, 1.14, 0.26, 0, true)
				_mb_rooftop_penthouse(mb, Vector3(b_off.x, h1 + h2 + h3, b_z), Vector3(top_w * 0.52, 1.20, top_d * 0.52), mullion_col, roof_deck_col, dark_glass)
			else:
				# Terraced Corporate Center w/ Rooftop Garden & Glass Slab
				var h1 := rng.randf_range(3.6, 4.2)
				var h2 := rng.randf_range(6.0, 7.0)
				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1 * 0.52, b_depth), mullion_col, trim_col, glass_col, dark_glass, true, is_abandoned)
				mb.add_parapet_box(Vector3(b_off.x, h1 * 0.52, b_z), Vector3(base_w, h1 * 0.48, b_depth), wall_col, roof_deck_col, mullion_col, 0.28, 0.22, 0.06)
				mb.add_window_grid(Vector3(b_off.x, h1 * 0.52, b_z), Vector3(base_w, h1 * 0.48, b_depth), 1, 1.40, 0.82, 0.90, 0.28, 0.28, sky_glass, mullion_col)

				var side := -1.0 if rng.randf() < 0.5 else 1.0
				var slab_w := base_w * 0.58
				var slab_d := b_depth * 0.82
				var slab_x := b_off.x + side * (base_w * 0.17)
				mb.add_curtain_wall_tier(Vector3(slab_x, h1, b_z), Vector3(slab_w, h2, slab_d), dark_glass.lightened(0.06), mullion_col, 4, 1.15, 0.30, 2, true)
				_mb_rooftop_penthouse(mb, Vector3(slab_x, h1 + h2, b_z), Vector3(slab_w * 0.50, 1.20, slab_d * 0.52), mullion_col, roof_deck_col, glass_col)

				var garden_col := Color(0.36, 0.35, 0.21) if is_abandoned else Color(0.38, 0.60, 0.26)
				var terr_x := b_off.x - side * (base_w * 0.30)
				mb.add_flat_quad(Vector2(terr_x, b_z), Vector2(base_w * 0.28, b_depth * 0.64), h1 + 0.03, garden_col)

		else:
			# 3x Tier 3: Twin-Tower Atrium Office Complex OR Grand Stepped Business Center w/ Helipad
			var plaza_d := d * 0.28
			var plaza_z := b_off.y - hd + plaza_d * 0.5 + 0.1
			_mb_urban_plaza(mb, Vector2(b_off.x, plaza_z), Vector2(w - 1.0, plaza_d), 0.020, is_abandoned)

			var b_depth := d * 0.56
			var b_z := b_off.y + hd - b_depth * 0.5 - 0.50
			var base_w := w * 0.86

			if style_roll < 0.52:
				# Twin-Tower Atrium Office Complex w/ Glossy Skybridge
				var h1 := rng.randf_range(3.2, 3.8)
				var h2 := rng.randf_range(7.2, 8.6)
				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, glass_col, dark_glass, true, is_abandoned)

				var tw := base_w * 0.35
				var td := b_depth * 0.82
				var offset_x := base_w * 0.26
				for s: float in [-1.0, 1.0]:
					var tx := b_off.x + s * offset_x
					mb.add_curtain_wall_tier(Vector3(tx, h1, b_z), Vector3(tw, h2, td), sky_glass, mullion_col, 5, 1.15, 0.32, 2, true)
					_mb_rooftop_penthouse(mb, Vector3(tx, h1 + h2, b_z), Vector3(tw * 0.52, 1.25, td * 0.52), mullion_col, roof_deck_col, dark_glass)

				var span_w := (offset_x * 2.0) - tw + 0.3
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1 + h2 * 0.52, b_z), Vector3(span_w, 1.75, td * 0.48), sky_glass.lightened(0.08), mullion_col, 1, 1.15, 0.20, 0, true)
			else:
				# Grand Stepped Business Center w/ Executive Helipad
				var h1 := rng.randf_range(3.2, 3.8)
				var h2 := rng.randf_range(4.6, 5.4)
				var h3 := rng.randf_range(3.4, 4.0)

				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, glass_col, roof_col, true, is_abandoned)
				var w2 := base_w * 0.74
				var d2 := b_depth * 0.82
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1, b_z), Vector3(w2, h2, d2), dark_glass.lightened(0.04), mullion_col, 3, 1.18, 0.34, 2, true)
				var w3 := w2 * 0.68
				var d3 := d2 * 0.78
				var top_y := h1 + h2 + h3
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1 + h2, b_z), Vector3(w3, h3, d3), sky_glass.lightened(0.05), mullion_col, 2, 1.15, 0.28, 0, true)
				_mb_helipad_pad(mb, Vector2(b_off.x, b_z), minf(w3, d3) * 0.36, top_y + 0.03, is_abandoned)

	else:
		# === TIER 4: DOWNTOWN HIGH-RISE SKYSCRAPERS (REFERENCE HERO GLASS TOWERS) ===
		var plaza_d := d * 0.24
		var plaza_z := b_off.y - hd + plaza_d * 0.5 + 0.1
		_mb_urban_plaza(mb, Vector2(b_off.x, plaza_z), Vector2(w - 0.9, plaza_d), 0.020, is_abandoned)

		var b_depth := d * 0.60
		var b_z := b_off.y + hd - b_depth * 0.5 - 0.45
		var base_w := w * 0.84

		if merge_count == 1:
			# Slender Glass Curtain-Wall Pencil High-Rise w/ Stepped Spire
			var h1 := rng.randf_range(2.8, 3.3)
			var h2 := rng.randf_range(6.8, 7.8)
			var h3 := rng.randf_range(4.4, 5.2)

			mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, dark_glass, glass_col, false, is_abandoned)
			var w2 := base_w * 0.84
			var d2 := b_depth * 0.84
			mb.add_curtain_wall_tier(Vector3(b_off.x, h1, b_z), Vector3(w2, h2, d2), sky_glass, mullion_col, 5, 1.10, 0.30, 2, true)
			var w3 := w2 * 0.76
			var d3 := d2 * 0.78
			mb.add_curtain_wall_tier(Vector3(b_off.x, h1 + h2, b_z), Vector3(w3, h3, d3), sky_glass.lightened(0.05), mullion_col, 3, 1.08, 0.26, 2, true)
			_mb_rooftop_crown(mb, Vector3(b_off.x, h1 + h2 + h3, b_z), Vector3(w3 * 0.72, 1.45, d3 * 0.72), mullion_col, sky_glass, sky_glass.lightened(0.08), true, 2.6)

		elif merge_count == 2:
			# Stepped Glass Curtain-Wall High-Rise Tower
			var h1 := rng.randf_range(3.0, 3.6)
			var h2 := rng.randf_range(5.8, 6.8)
			var h3 := rng.randf_range(4.8, 5.6)
			var h4 := rng.randf_range(2.6, 3.2)

			mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, dark_glass, glass_col, false, is_abandoned)
			var w2 := base_w * 0.80
			var d2 := b_depth * 0.82
			mb.add_curtain_wall_tier(Vector3(b_off.x, h1, b_z), Vector3(w2, h2, d2), sky_glass.darkened(0.04), mullion_col, 4, 1.12, 0.34, 2, true)
			var w3 := w2 * 0.76
			var d3 := d2 * 0.80
			mb.add_curtain_wall_tier(Vector3(b_off.x, h1 + h2, b_z), Vector3(w3, h3, d3), sky_glass.lightened(0.03), mullion_col, 3, 1.10, 0.30, 2, true)

			var w4 := w3 * 0.70
			var d4 := d3 * 0.74
			var top_y := h1 + h2 + h3
			if style_roll < 0.45:
				mb.add_curtain_wall_tier(Vector3(b_off.x, top_y, b_z), Vector3(w4, h4, d4), sky_glass.lightened(0.07), mullion_col, 2, 1.08, 0.26, 0, true)
				_mb_helipad_pad(mb, Vector2(b_off.x, b_z), minf(w4, d4) * 0.36, top_y + h4 + 0.03, is_abandoned)
			else:
				_mb_rooftop_crown(mb, Vector3(b_off.x, top_y, b_z), Vector3(w4, h4, d4), mullion_col, sky_glass, sky_glass.lightened(0.08), true, 3.1)

		else:
			if style_roll >= 0.46:
				# Flagship 4-Tier Setback Glass Curtain-Wall Skyscraper w/ Spire Crown
				var h1 := rng.randf_range(3.2, 3.8)
				var h2 := rng.randf_range(5.8, 6.8)
				var h3 := rng.randf_range(5.2, 6.2)
				var h4 := rng.randf_range(3.2, 4.0)

				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, dark_glass, glass_col, false, is_abandoned)
				var w2 := base_w * 0.78
				var d2 := b_depth * 0.82
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1, b_z), Vector3(w2, h2, d2), sky_glass.darkened(0.03), mullion_col, 4, 1.14, 0.38, 2, true)
				var w3 := w2 * 0.76
				var d3 := d2 * 0.78
				mb.add_curtain_wall_tier(Vector3(b_off.x, h1 + h2, b_z), Vector3(w3, h3, d3), sky_glass.lightened(0.04), mullion_col, 4, 1.10, 0.32, 2, true)
				var w4 := w3 * 0.70
				var d4 := d3 * 0.72
				_mb_rooftop_crown(mb, Vector3(b_off.x, h1 + h2 + h3, b_z), Vector3(w4, h4, d4), mullion_col, sky_glass, sky_glass.lightened(0.09), true, 3.6)
			else:
				# Dual-Tower Downtown Corporate HQ w/ Double-Deck Glossy Skybridge
				var h1 := rng.randf_range(3.4, 4.0)
				var h2a := rng.randf_range(13.6, 15.8)
				var h2b := rng.randf_range(10.6, 12.4)

				mb.add_retail_plinth(Vector3(b_off.x, 0.0, b_z), Vector3(base_w, h1, b_depth), mullion_col, trim_col, dark_glass, glass_col, false, is_abandoned)
				var tw := base_w * 0.35
				var td := b_depth * 0.82
				var offset_x := base_w * 0.25
				var left_x := b_off.x - offset_x
				var right_x := b_off.x + offset_x

				# Primary (taller) skyscraper shaft + stepped spire crown
				mb.add_curtain_wall_tier(Vector3(left_x, h1, b_z), Vector3(tw, h2a, td), sky_glass.darkened(0.03), mullion_col, 9, 1.12, 0.34, 3, true)
				_mb_rooftop_crown(mb, Vector3(left_x, h1 + h2a, b_z), Vector3(tw * 0.72, 1.9, td * 0.74), mullion_col, sky_glass, sky_glass.lightened(0.08), true, 3.2)

				# Secondary skyscraper shaft + rooftop helipad
				mb.add_curtain_wall_tier(Vector3(right_x, h1, b_z), Vector3(tw, h2b, td), sky_glass.lightened(0.03), mullion_col, 7, 1.12, 0.34, 3, true)
				_mb_helipad_pad(mb, Vector2(right_x, b_z), minf(tw, td) * 0.36, h1 + h2b + 0.03, is_abandoned)

				# Elevated double-deck curtain-wall glass skybridge
				var span_w := (offset_x * 2.0) - tw + 0.35
				var bridge_y := h1 + h2b * 0.56
				mb.add_curtain_wall_tier(Vector3(b_off.x, bridge_y, b_z), Vector3(span_w, 2.3, td * 0.50), sky_glass.lightened(0.09), mullion_col, 2, 1.10, 0.20, 0, true)

	if merge_count >= 2 or tier >= 3:
		local_trees.append(Vector3(b_off.x - hw + 0.8, 0.0, b_off.y + hd - 0.8))
		local_trees.append(Vector3(b_off.x + hw - 0.8, 0.0, b_off.y + hd - 0.8))


# --- INDUSTRIAL ---
static func _build_industrial(
	mb: ArchMeshBuilder,
	size: Vector2,
	merge_count: int,
	rng: RandomNumberGenerator,
	local_trees: Array[Vector3],
	local_lot_poly: PackedVector2Array,
	b_off: Vector2,
	clean_grade: int = 1,
	is_abandoned: bool = false
) -> void:
	# RNG draw #1 MUST remain style_roll for BuildingManager._pick_suitability_biased_seed()
	var style_roll := rng.randf()
	var grade := clampi(clean_grade, 1, 3)
	var is_clean := grade >= 2
	var is_rd := grade >= 3
	var w := maxf(4.0, size.x)
	var d := maxf(4.0, size.y)
	var hw := w * 0.5
	var hd := d * 0.5

	var pad_col := _abandoned_tint(Color(0.79, 0.81, 0.79) if is_rd else (Color(0.75, 0.76, 0.75) if is_clean else Color(0.71, 0.70, 0.67)), is_abandoned, 0.20)
	var fence_col := _abandoned_tint(Color(0.36, 0.52, 0.36) if is_rd else Color(0.47, 0.47, 0.45), is_abandoned, 0.22)
	var bay_col := _abandoned_tint(Color(0.24, 0.64, 0.78) if is_rd else (Color(0.32, 0.58, 0.76) if is_clean else Color(0.86, 0.74, 0.26)), is_abandoned, 0.26)

	if local_lot_poly.size() >= 3:
		mb.add_triangulated_poly_xz(local_lot_poly, 0.015, pad_col)
		_mb_polygon_perimeter_fence(mb, local_lot_poly, 0.40 if is_rd else 0.55, 0.18, fence_col, true)
	else:
		mb.add_flat_quad(Vector2.ZERO, Vector2(w - 0.2, d - 0.2), 0.015, pad_col)
		mb.add_box(Vector3(0.0, 0.28, hd - 0.2), Vector3(w - 0.4, 0.56, 0.18), fence_col, 0.08)
		mb.add_box(Vector3(-hw + 0.2, 0.28, 0.0), Vector3(0.18, 0.56, d - 0.4), fence_col, 0.08)
		mb.add_box(Vector3(hw - 0.2, 0.28, 0.0), Vector3(0.18, 0.56, d - 0.4), fence_col, 0.08)

	var wall_palette := CLEAN_IND_WALLS if is_clean else IND_WALLS
	var roof_palette := CLEAN_IND_ROOFS if is_clean else IND_ROOFS
	var wall_col: Color = _abandoned_tint(wall_palette[rng.randi_range(0, wall_palette.size() - 1)], is_abandoned, 0.30)
	var roof_col: Color = _abandoned_tint(roof_palette[rng.randi_range(0, roof_palette.size() - 1)], is_abandoned, 0.34)
	var rd_wall := _abandoned_tint(Color(0.93, 0.95, 0.97), is_abandoned, 0.30)
	var rd_glass := _abandoned_tint(Color(0.24, 0.58, 0.80), is_abandoned, 0.32)
	var ind_glass := _abandoned_tint(Color(0.30, 0.46, 0.58), is_abandoned, 0.34)
	var trim_col := _abandoned_tint(Color(0.86, 0.87, 0.89), is_abandoned, 0.24)
	var roof_deck_col := _abandoned_tint(Color(0.68, 0.70, 0.72), is_abandoned, 0.24)

	var apron_d := d * 0.26
	var apron_z := b_off.y - hd + apron_d * 0.5 + 0.1
	mb.add_flat_quad(Vector2(b_off.x, apron_z), Vector2(w - 1.2, apron_d), 0.02, Color(0.31, 0.33, 0.36))
	mb.add_flat_quad(Vector2(b_off.x - w * 0.18, apron_z + apron_d * 0.12), Vector2(2.4, apron_d * 0.55), 0.024, bay_col)
	if merge_count >= 2:
		mb.add_flat_quad(Vector2(b_off.x + w * 0.16, apron_z + apron_d * 0.12), Vector2(2.4, apron_d * 0.55), 0.024, bay_col)

	if grade == 1:
		# === GRADE 1: HEAVY MANUFACTURING ===
		if merge_count == 1:
			if style_roll < 0.38:
				# Sawtooth-Roof Heavy Factory w/ Clerestory Windows & Brick Smokestack
				var hall_w := w * 0.66
				var hall_d := d * 0.46
				var hall_h := rng.randf_range(3.0, 3.8)
				var hall_x := b_off.x - w * 0.06
				var hall_z := b_off.y + hd * 0.14
				mb.add_box(Vector3(hall_x, hall_h * 0.5, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, 0.10)
				mb.add_window_grid(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.80, 1.05, 0.85, 1.55, 0.35, ind_glass, trim_col)
				_mb_sawtooth_roof(mb, Vector3(hall_x, hall_h, hall_z), Vector3(hall_w + 0.18, 0.98, hall_d + 0.18), roof_col, 3, is_abandoned)
				var stack_x := hall_x + hall_w * 0.5 + 1.05
				mb.add_cylinder(Vector3(stack_x, 0.02, hall_z + hall_d * 0.15), 0.55, hall_h * 1.60, _abandoned_tint(Color(0.68, 0.36, 0.28), is_abandoned, 0.28), Color(0.22, 0.23, 0.25), 12)
			elif style_roll < 0.72:
				# Workshop & Shipping Container Yard
				var hall_w := w * 0.48
				var hall_d := d * 0.46
				var hall_h := rng.randf_range(2.8, 3.5)
				var hall_x := b_off.x - w * 0.18
				var hall_z := b_off.y + hd * 0.14
				mb.add_box(Vector3(hall_x, hall_h * 0.5, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, 0.10)
				mb.add_window_grid(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.65, 0.92, 0.75, 1.45, 0.32, ind_glass, trim_col, true)
				mb.add_garage_door(Vector3(hall_x, 0.02, hall_z - hall_d * 0.5), Vector3(0.0, 0.0, -1.0), minf(2.0, hall_w * 0.48), 1.95, Color(0.36, 0.38, 0.42), trim_col)
				mb.add_gable_roof(Vector3(hall_x, hall_h, hall_z), Vector3(hall_w + 0.32, 0.88, hall_d + 0.32), roof_col, false, trim_col, false, wall_col)

				var yard_x := b_off.x + w * 0.22
				var c_w := clampf(w * 0.22, 1.3, 1.9)
				var c_d := clampf(d * 0.26, 2.4, 3.6)
				for row in range(2):
					var cz := b_off.y + hd * 0.02 + float(row) * (c_d + 0.45)
					if cz + c_d * 0.5 <= b_off.y + hd - 0.35:
						var c1: Color = _abandoned_tint(CONTAINER_COLORS[(row + rng.randi()) % CONTAINER_COLORS.size()], is_abandoned, 0.26)
						mb.add_box(Vector3(yard_x, 0.55, cz), Vector3(c_w, 1.05, c_d), c1, 0.08)
						if row == 0 and not is_abandoned:
							var c2: Color = CONTAINER_COLORS[(row + 1 + rng.randi()) % CONTAINER_COLORS.size()]
							mb.add_box(Vector3(yard_x, 1.60, cz), Vector3(c_w, 1.05, c_d), c2, 0.08)
			else:
				# Industrial Storage Tank Depot
				var pump_w := w * 0.34
				var pump_d := d * 0.36
				var pump_h := rng.randf_range(2.5, 3.1)
				var pump_x := b_off.x - w * 0.24
				var pump_z := b_off.y + hd * 0.16
				mb.add_parapet_box(Vector3(pump_x, 0.0, pump_z), Vector3(pump_w, pump_h, pump_d), wall_col, roof_deck_col, roof_col, 0.24, 0.18, 0.10)
				mb.add_window_grid(Vector3(pump_x, 0.0, pump_z), Vector3(pump_w, pump_h, pump_d), 1, 1.50, 0.80, 0.78, 1.15, 0.30, ind_glass, trim_col)

				var berm_w := w * 0.44
				var berm_d := d * 0.48
				var berm_x := b_off.x + w * 0.18
				var berm_z := b_off.y + hd * 0.12
				mb.add_flat_quad(Vector2(berm_x, berm_z), Vector2(berm_w, berm_d), 0.022, Color(0.58, 0.59, 0.58))
				var tank_r := minf(0.82, berm_w * 0.22)
				for t_i in range(3):
					var tx := berm_x + (-0.24 if t_i == 0 else 0.24) * berm_w
					var tz := berm_z + (-0.22 if t_i < 2 else 0.24) * berm_d
					mb.add_cylinder(Vector3(tx, 0.025, tz), tank_r, pump_h * 1.15, _abandoned_tint(Color(0.86, 0.87, 0.88), is_abandoned, 0.26), _abandoned_tint(Color(0.70, 0.72, 0.74), is_abandoned, 0.26), 14)
		else:
			if style_roll >= 0.38 and style_roll < 0.72:
				# Freight & Logistics Warehouse
				var hall_w := w * 0.82
				var hall_d := d * 0.44
				var hall_h := rng.randf_range(3.3, 4.0)
				var hall_z := b_off.y + hd * 0.15
				mb.add_parapet_box(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, roof_deck_col, roof_col, 0.28, 0.22, 0.10)
				mb.add_window_grid(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 2.1, 1.15, 0.72, 2.25, 0.35, ind_glass, trim_col)
				_mb_hvac_units(mb, Vector3(b_off.x, hall_h, hall_z), Vector2(hall_w * 0.78, hall_d * 0.68), rng, 3)

				var off_w := minf(4.2, hall_w * 0.26)
				var off_d := d * 0.20
				var off_x := b_off.x - hall_w * 0.5 + off_w * 0.5
				var off_z := hall_z - hall_d * 0.5 - off_d * 0.5 + 0.1
				mb.add_parapet_box(Vector3(off_x, 0.0, off_z), Vector3(off_w, hall_h * 0.82, off_d), wall_col.lightened(0.04), roof_deck_col, _abandoned_tint(Color(0.28, 0.46, 0.68), is_abandoned, 0.32), 0.22, 0.18, 0.10)
				mb.add_window_grid(Vector3(off_x, 0.0, off_z), Vector3(off_w, hall_h * 0.82, off_d), 1, 1.35, 0.74, 0.86, 0.95, 0.32, ind_glass, trim_col)

				var bay_count := clampi(int((hall_w - off_w) / 2.6), 3, 6)
				var start_bx := off_x + off_w * 0.5 + 1.4
				for b_i in range(bay_count):
					var bx := start_bx + float(b_i) * 2.4
					if bx + 0.9 > b_off.x + hall_w * 0.5 - 0.5:
						break
					mb.add_garage_door(Vector3(bx, 0.02, hall_z - hall_d * 0.5), Vector3(0.0, 0.0, -1.0), 1.5, 2.05, Color(0.32, 0.34, 0.37), trim_col)
					if rng.randf() < 0.55 and not is_abandoned:
						mb.add_box(Vector3(bx, 0.95, hall_z - hall_d * 0.5 - 1.85), Vector3(1.25, 1.5, 3.2), Color(0.92, 0.92, 0.90), 0.08)
			elif style_roll >= 0.72:
				# Heavy Processing & Refinery Complex
				var hall_w := w * 0.44
				var hall_d := d * 0.42
				var hall_h := rng.randf_range(3.2, 4.0)
				var hall_x := b_off.x - w * 0.18
				var hall_z := b_off.y + hd * 0.16
				mb.add_parapet_box(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, roof_deck_col, roof_col, 0.26, 0.20, 0.10)
				mb.add_window_grid(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.75, 0.96, 0.80, 1.75, 0.36, ind_glass, trim_col)

				var right_x := b_off.x + w * 0.20
				mb.add_cylinder(Vector3(right_x - 1.3, 0.02, hall_z - 0.6), 0.75, hall_h * 1.75, _abandoned_tint(Color(0.76, 0.78, 0.80), is_abandoned, 0.28), _abandoned_tint(Color(0.55, 0.58, 0.62), is_abandoned, 0.28), 14)
				mb.add_cylinder(Vector3(right_x + 0.9, 0.02, hall_z - 0.8), 0.58, hall_h * 1.95, _abandoned_tint(Color(0.72, 0.74, 0.77), is_abandoned, 0.28), _abandoned_tint(Color(0.55, 0.58, 0.62), is_abandoned, 0.28), 14)
				mb.add_cylinder(Vector3(right_x - 0.2, 0.02, hall_z + 1.4), 1.15, hall_h * 0.95, _abandoned_tint(Color(0.84, 0.84, 0.82), is_abandoned, 0.28), _abandoned_tint(Color(0.68, 0.70, 0.72), is_abandoned, 0.28), 16)
				mb.add_box(Vector3(b_off.x + w * 0.04, hall_h * 0.72, hall_z - 0.6), Vector3(w * 0.28, 0.42, 0.55), _abandoned_tint(Color(0.56, 0.58, 0.60), is_abandoned, 0.26), 0.08)
			else:
				# Heavy Manufacturing Plant w/ Twin Smokestacks & Silos
				var hall_w := w * 0.68
				var hall_d := d * 0.44
				var hall_h := rng.randf_range(3.4, 4.4)
				var hall_x := b_off.x - w * 0.08
				var hall_z := b_off.y + hd * 0.14
				mb.add_box(Vector3(hall_x, hall_h * 0.5, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, 0.10)
				mb.add_window_grid(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.90, 1.05, 0.85, 1.85, 0.36, ind_glass, trim_col)
				mb.add_gable_roof(Vector3(hall_x, hall_h, hall_z), Vector3(hall_w + 0.30, 0.95, hall_d + 0.30), roof_col, true, trim_col, false, wall_col)
				_mb_hvac_units(mb, Vector3(hall_x, hall_h + 0.45, hall_z), Vector2(hall_w * 0.7, hall_d * 0.5), rng, 2)

				var annex_w := hall_w * 0.58
				var annex_d := d * 0.20
				var annex_h := hall_h * 0.72
				var annex_z := hall_z - hall_d * 0.5 - annex_d * 0.5 - 0.15
				mb.add_box(Vector3(hall_x - hall_w * 0.12, annex_h * 0.5, annex_z), Vector3(annex_w, annex_h, annex_d), wall_col.darkened(0.05), 0.10)
				_mb_sawtooth_roof(mb, Vector3(hall_x - hall_w * 0.12, annex_h, annex_z), Vector3(annex_w, 0.68, annex_d), roof_col.darkened(0.06), 3, is_abandoned)

				for st_i in range(2):
					var sx := hall_x - hall_w * 0.36 + float(st_i) * 1.4
					mb.add_cylinder(Vector3(sx, 0.02, hall_z + hall_d * 0.5 + 0.55), 0.48, hall_h * 1.55, _abandoned_tint(Color(0.68, 0.36, 0.28), is_abandoned, 0.28), Color(0.22, 0.23, 0.25), 12)

				var silo_x := hall_x + hall_w * 0.5 + 1.45
				var silo_col := _abandoned_tint(Color(0.76, 0.77, 0.79), is_abandoned, 0.28)
				var silo_top := _abandoned_tint(Color(0.62, 0.64, 0.66), is_abandoned, 0.28)
				for s in range(3):
					var sz := hall_z - hall_d * 0.32 + float(s) * 2.25
					mb.add_cylinder(Vector3(silo_x, 0.02, sz), 0.85, hall_h * 1.15, silo_col, silo_top, 12)

	elif grade == 2:
		# === GRADE 2: MODERN LIGHT INDUSTRY (SMOKELESS + SOLAR) ===
		if merge_count == 1:
			if style_roll < 0.36:
				# Smokeless Sawtooth Mill w/ Glossy Skylights & Solar Canopy
				var hall_w := w * 0.72
				var hall_d := d * 0.48
				var hall_h := rng.randf_range(3.3, 4.0)
				var hall_z := b_off.y + hd * 0.14
				mb.add_box(Vector3(b_off.x, hall_h * 0.5, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, 0.10)
				mb.add_window_grid(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.70, 1.0, 0.82, 1.70, 0.35, rd_glass, trim_col)
				_mb_sawtooth_roof(mb, Vector3(b_off.x, hall_h, hall_z), Vector3(hall_w + 0.18, 0.98, hall_d + 0.18), roof_col, 3, is_abandoned)
				var can_z := hall_z - hall_d * 0.5 - 1.1
				mb.add_parapet_box(Vector3(b_off.x, 0.0, can_z), Vector3(hall_w * 0.56, 2.2, 1.8), wall_col.lightened(0.04), roof_deck_col, roof_col, 0.20, 0.16, 0.08)
				_mb_solar_panels(mb, Vector3(b_off.x, 2.23, can_z), Vector2(hall_w * 0.48, 1.4), 1, 3, is_abandoned)
			elif style_roll < 0.70:
				# Modern Solar Fabrication Workshop + Container Yard
				var hall_w := w * 0.52
				var hall_d := d * 0.48
				var hall_h := rng.randf_range(3.2, 3.9)
				var hall_x := b_off.x - w * 0.16
				var hall_z := b_off.y + hd * 0.14
				mb.add_parapet_box(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, roof_deck_col, roof_col, 0.26, 0.20, 0.10)
				mb.add_window_grid(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.55, 0.90, 0.82, 1.75, 0.35, rd_glass, trim_col)
				_mb_solar_panels(mb, Vector3(hall_x, hall_h + 0.03, hall_z), Vector2(hall_w * 0.74, hall_d * 0.70), 2, 3, is_abandoned)

				var yard_x := b_off.x + w * 0.24
				var c_w := clampf(w * 0.20, 1.3, 1.85)
				var c_d := clampf(d * 0.25, 2.4, 3.4)
				for row in range(2):
					var cz := b_off.y + hd * 0.02 + float(row) * (c_d + 0.45)
					if cz + c_d * 0.5 <= b_off.y + hd - 0.35:
						var c1: Color = _abandoned_tint(CONTAINER_COLORS[(row + rng.randi()) % CONTAINER_COLORS.size()], is_abandoned, 0.26)
						mb.add_box(Vector3(yard_x, 0.55, cz), Vector3(c_w, 1.05, c_d), c1, 0.08)
			else:
				# Clean Battery & Energy Storage Depot (Domed Clean Storage + Solar)
				var hall_w := w * 0.42
				var hall_d := d * 0.44
				var hall_h := rng.randf_range(3.2, 3.8)
				var hall_x := b_off.x - w * 0.20
				var hall_z := b_off.y + hd * 0.14
				mb.add_parapet_box(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, roof_deck_col, roof_col, 0.26, 0.20, 0.10)
				mb.add_window_grid(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.50, 0.86, 0.80, 1.60, 0.35, rd_glass, trim_col)
				_mb_solar_panels(mb, Vector3(hall_x, hall_h + 0.03, hall_z), Vector2(hall_w * 0.74, hall_d * 0.72), 2, 2, is_abandoned)

				var pad_x := b_off.x + w * 0.20
				var pad_z := b_off.y + hd * 0.12
				mb.add_flat_quad(Vector2(pad_x, pad_z), Vector2(w * 0.38, d * 0.46), 0.022, _abandoned_tint(Color(0.62, 0.66, 0.68), is_abandoned, 0.22))
				var dome_r := minf(1.25, w * 0.14)
				for dz_s: float in [-0.15, 0.16]:
					var dz := pad_z + dz_s * d
					mb.add_cylinder(Vector3(pad_x, 0.025, dz), dome_r, 2.4, rd_wall, rd_wall.lightened(0.04), 16)
					mb.add_cone(Vector3(pad_x, 2.425, dz), dome_r + 0.04, 0.85, roof_col.lightened(0.08), 16)
		else:
			if style_roll < 0.36:
				# Smokeless Solar Manufacturing Complex
				var hall_w := w * 0.74
				var hall_d := d * 0.46
				var hall_h := rng.randf_range(3.6, 4.4)
				var hall_x := b_off.x - w * 0.06
				var hall_z := b_off.y + hd * 0.14
				mb.add_parapet_box(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, roof_deck_col, roof_col, 0.28, 0.22, 0.10)
				mb.add_window_grid(Vector3(hall_x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.85, 1.10, 0.88, 2.05, 0.36, rd_glass, trim_col)
				_mb_solar_panels(mb, Vector3(hall_x, hall_h + 0.03, hall_z), Vector2(hall_w * 0.78, hall_d * 0.72), 2, 5, is_abandoned)

				var silo_x := hall_x + hall_w * 0.5 + 1.35
				for s in range(3):
					var sz := hall_z - hall_d * 0.30 + float(s) * 2.2
					mb.add_cylinder(Vector3(silo_x, 0.02, sz), 0.82, hall_h * 1.05, rd_wall, roof_col.lightened(0.08), 14)
			elif style_roll < 0.70:
				# Solar-Equipped Logistics & Distribution Hub
				var hall_w := w * 0.82
				var hall_d := d * 0.44
				var hall_h := rng.randf_range(3.6, 4.3)
				var hall_z := b_off.y + hd * 0.15
				mb.add_parapet_box(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, roof_deck_col, roof_col, 0.28, 0.22, 0.10)
				mb.add_window_grid(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 2.0, 1.15, 0.76, 2.35, 0.35, rd_glass, trim_col)
				_mb_solar_panels(mb, Vector3(b_off.x, hall_h + 0.03, hall_z), Vector2(hall_w * 0.76, hall_d * 0.68), 2, 5, is_abandoned)

				var off_w := minf(4.6, hall_w * 0.26)
				var off_d := d * 0.22
				var off_x := b_off.x - hall_w * 0.5 + off_w * 0.5
				var off_z := hall_z - hall_d * 0.5 - off_d * 0.5 + 0.1
				mb.add_parapet_box(Vector3(off_x, 0.0, off_z), Vector3(off_w, hall_h * 0.86, off_d), wall_col.lightened(0.05), roof_deck_col, _abandoned_tint(Color(0.28, 0.46, 0.68), is_abandoned, 0.32), 0.24, 0.18, 0.10)
				mb.add_window_grid(Vector3(off_x, 0.0, off_z), Vector3(off_w, hall_h * 0.86, off_d), 2, 1.35, 0.76, 0.78, 0.55, 0.30, rd_glass, trim_col)

				var bay_count := clampi(int((hall_w - off_w) / 2.6), 3, 6)
				var start_bx := off_x + off_w * 0.5 + 1.4
				for b_i in range(bay_count):
					var bx := start_bx + float(b_i) * 2.4
					if bx + 0.9 > b_off.x + hall_w * 0.5 - 0.5:
						break
					mb.add_garage_door(Vector3(bx, 0.02, hall_z - hall_d * 0.5), Vector3(0.0, 0.0, -1.0), 1.5, 2.05, Color(0.32, 0.34, 0.37), trim_col)
					if rng.randf() < 0.55 and not is_abandoned:
						mb.add_box(Vector3(bx, 0.95, hall_z - hall_d * 0.5 - 1.85), Vector3(1.25, 1.5, 3.2), Color(0.92, 0.92, 0.90), 0.08)
			else:
				# Automated Clean Assembly Facility (Twin Steel Halls + Glass Sky-Conveyor + Solar)
				var hall_w := w * 0.38
				var hall_d := d * 0.48
				var hall_h := rng.randf_range(3.8, 4.6)
				var hall_z := b_off.y + hd * 0.14
				for s: float in [-1.0, 1.0]:
					var hx := b_off.x + s * (w * 0.24)
					mb.add_parapet_box(Vector3(hx, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), wall_col, roof_deck_col, roof_col, 0.26, 0.20, 0.10)
					mb.add_window_grid(Vector3(hx, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 1, 1.65, 0.96, 0.86, 2.10, 0.38, rd_glass, trim_col)
					_mb_solar_panels(mb, Vector3(hx, hall_h + 0.03, hall_z), Vector2(hall_w * 0.74, hall_d * 0.70), 2, 3, is_abandoned)
				var span := w * 0.48 - hall_w + 0.4
				mb.add_curtain_wall_tier(Vector3(b_off.x, hall_h * 0.52, hall_z), Vector3(span, 1.35, 2.2), rd_glass, rd_wall, 1, 1.25, 0.16, 0, true)

	else:
		# === GRADE 3: CLEAN-TECH & R&D CAMPUS (GLOSSY CURTAIN-WALL LABS) ===
		var green_col := Color(0.36, 0.35, 0.21) if is_abandoned else Color(0.38, 0.60, 0.26)
		if merge_count == 1:
			if style_roll < 0.50:
				# Glass Atrium R&D Lab
				var hall_w := w * 0.76
				var hall_d := d * 0.50
				var hall_h := rng.randf_range(4.2, 4.9)
				var hall_z := b_off.y + hd * 0.14
				mb.add_curtain_wall_tier(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), rd_glass, rd_wall, 3, 1.25, 0.30, 1, true)
				_mb_solar_panels(mb, Vector3(b_off.x, hall_h + 0.03, hall_z), Vector2(hall_w * 0.74, hall_d * 0.68), 2, 3, is_abandoned)
				_mb_rooftop_penthouse(mb, Vector3(b_off.x - hall_w * 0.24, hall_h, hall_z), Vector3(hall_w * 0.28, 1.15, hall_d * 0.44), rd_wall, roof_deck_col, rd_glass)
				mb.add_flat_quad(Vector2(b_off.x, hall_z - hall_d * 0.5 - 0.85), Vector2(hall_w * 0.55, 1.2), 0.023, green_col)
			else:
				# 2-Story Tech Innovation Hub w/ Glossy Skylight Dome & Solar Wing
				var hall_w := w * 0.74
				var hall_d := d * 0.48
				var h1 := rng.randf_range(3.2, 3.6)
				var h2 := rng.randf_range(2.3, 2.8)
				var hall_z := b_off.y + hd * 0.14
				mb.add_curtain_wall_tier(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, h1, hall_d), rd_glass, rd_wall, 2, 1.22, 0.28, 1, true)

				var wing_w := hall_w * 0.62
				var wing_d := hall_d * 0.72
				mb.add_curtain_wall_tier(Vector3(b_off.x - hall_w * 0.14, h1, hall_z), Vector3(wing_w, h2, wing_d), rd_glass.lightened(0.06), rd_wall, 2, 1.18, 0.24, 0, true)
				_mb_solar_panels(mb, Vector3(b_off.x - hall_w * 0.14, h1 + h2 + 0.03, hall_z), Vector2(wing_w * 0.72, wing_d * 0.66), 2, 2, is_abandoned)

				# Glossy glass skylight dome on lower terrace wing
				var dome_x := b_off.x + hall_w * 0.30
				var dome_r := minf(1.35, hall_w * 0.16)
				mb.add_cylinder(Vector3(dome_x, h1, hall_z), dome_r, 0.52, rd_wall, rd_glass, 14)
				mb.add_cone(
					Vector3(dome_x, h1 + 0.52, hall_z),
					dome_r,
					0.98,
					rd_glass.lightened(0.10),
					14,
					ArchMeshBuilder.SurfaceKind.OPAQUE if is_abandoned else ArchMeshBuilder.SurfaceKind.GLASS
				)
		else:
			if style_roll < 0.50:
				# Clean-Tech Robotics & R&D Distribution Campus
				var hall_w := w * 0.84
				var hall_d := d * 0.46
				var hall_h := rng.randf_range(4.3, 5.0)
				var hall_z := b_off.y + hd * 0.15
				mb.add_parapet_box(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), rd_wall, roof_deck_col, roof_col, 0.28, 0.22, 0.09)
				mb.add_window_grid(Vector3(b_off.x, 0.0, hall_z), Vector3(hall_w, hall_h, hall_d), 2, 1.60, 0.98, 0.92, 1.15, 0.40, rd_glass, rd_wall)
				_mb_solar_panels(mb, Vector3(b_off.x, hall_h + 0.03, hall_z), Vector2(hall_w * 0.80, hall_d * 0.72), 2, 6, is_abandoned)

				# 2-story glass curtain-wall R&D headquarters annex at front-left
				var off_w := minf(5.4, hall_w * 0.28)
				var off_d := d * 0.24
				var off_x := b_off.x - hall_w * 0.5 + off_w * 0.5
				var off_z := hall_z - hall_d * 0.5 - off_d * 0.5 + 0.1
				var off_h := hall_h + 1.20
				mb.add_curtain_wall_tier(Vector3(off_x, 0.0, off_z), Vector3(off_w, off_h, off_d), rd_glass.lightened(0.05), rd_wall, 4, 1.15, 0.26, 2, true)

				var bay_count := clampi(int((hall_w - off_w) / 2.6), 3, 6)
				var start_bx := off_x + off_w * 0.5 + 1.4
				for b_i in range(bay_count):
					var bx := start_bx + float(b_i) * 2.4
					if bx + 0.9 > b_off.x + hall_w * 0.5 - 0.5:
						break
					mb.add_garage_door(Vector3(bx, 0.02, hall_z - hall_d * 0.5), Vector3(0.0, 0.0, -1.0), 1.5, 2.05, Color(0.32, 0.34, 0.37), trim_col)
					if rng.randf() < 0.50 and not is_abandoned:
						mb.add_box(Vector3(bx, 0.95, hall_z - hall_d * 0.5 - 1.85), Vector3(1.25, 1.5, 3.2), Color(0.92, 0.92, 0.90), 0.08)
			else:
				# Dual-Wing Clean-Tech Research Campus w/ Curtain-Wall Skybridge & Green Courtyard
				var wing_w := w * 0.34
				var wing_d := d * 0.52
				var wing_h := rng.randf_range(5.2, 6.2)
				var wing_z := b_off.y + hd * 0.12
				var offset_x := w * 0.25

				mb.add_flat_quad(Vector2(b_off.x, wing_z), Vector2(maxf(2.4, offset_x * 2.0 - wing_w - 0.4), wing_d * 0.88), 0.022, green_col)
				for s: float in [-1.0, 1.0]:
					var wx := b_off.x + s * offset_x
					mb.add_curtain_wall_tier(Vector3(wx, 0.0, wing_z), Vector3(wing_w, wing_h, wing_d), rd_glass, rd_wall, 4, 1.18, 0.30, 2, true)
					_mb_solar_panels(mb, Vector3(wx, wing_h + 0.03, wing_z), Vector2(wing_w * 0.74, wing_d * 0.70), 2, 3, is_abandoned)

				# Elevated glossy curtain-wall skybridge linking both research wings
				var span := offset_x * 2.0 - wing_w + 0.35
				mb.add_curtain_wall_tier(Vector3(b_off.x, wing_h * 0.52, wing_z), Vector3(span, 1.65, minf(2.6, wing_d * 0.36)), rd_glass.lightened(0.08), rd_wall, 1, 1.18, 0.18, 0, true)

	if is_rd:
		local_trees.append(Vector3(b_off.x - hw + 0.9, 0.0, b_off.y - hd + 0.9))
		local_trees.append(Vector3(b_off.x + hw - 0.9, 0.0, b_off.y - hd + 0.9))
		if merge_count >= 2:
			local_trees.append(Vector3(b_off.x - hw + 0.9, 0.0, b_off.y + hd - 0.9))
			local_trees.append(Vector3(b_off.x + hw - 0.9, 0.0, b_off.y + hd - 0.9))
	elif is_clean:
		local_trees.append(Vector3(b_off.x - hw + 0.9, 0.0, b_off.y - hd + 0.9))
		if merge_count >= 2:
			local_trees.append(Vector3(b_off.x + hw - 0.9, 0.0, b_off.y - hd + 0.9))
	elif rng.randf() < 0.5:
		local_trees.append(Vector3(b_off.x - hw + 0.9, 0.0, b_off.y - hd + 0.9))


static func _add_solar_panels(
	st: SurfaceTool,
	roof_center: Vector3,
	area_size: Vector2,
	rows: int,
	cols: int,
	is_abandoned: bool = false
) -> void:
	var panel_col := _abandoned_tint(Color(0.14, 0.26, 0.48), is_abandoned, 0.25)
	var frame_col := _abandoned_tint(Color(0.78, 0.82, 0.86), is_abandoned, 0.25)
	var r_count := maxi(1, rows)
	var c_count := maxi(1, cols)
	var step_x := area_size.x / float(c_count)
	var step_z := area_size.y / float(r_count)
	var pw := minf(1.35, step_x * 0.78)
	var pd := minf(1.85, step_z * 0.76)

	for r in range(r_count):
		var pz := roof_center.z - area_size.y * 0.5 + step_z * (float(r) + 0.5)
		for c in range(c_count):
			var px := roof_center.x - area_size.x * 0.5 + step_x * (float(c) + 0.5)
			_add_box(st, Vector3(px, roof_center.y + 0.08, pz), Vector3(pw + 0.08, 0.14, pd + 0.08), frame_col)
			_add_flat_quad(st, Vector2(px, pz), Vector2(pw, pd), roof_center.y + 0.16, panel_col)


# --- SIZE-ADAPTIVE PARKS ---

static func generate_park(
	world_polygon: PackedVector2Array,
	world_center: Vector2,
	rng: RandomNumberGenerator
) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var local_trees: Array[Vector3] = []
	var n := world_polygon.size()
	if n < 3:
		st.generate_normals()
		return { "mesh": st.commit(), "local_trees": local_trees }

	var local_poly := PackedVector2Array()
	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)
	for pt: Vector2 in world_polygon:
		var lp := pt - world_center
		local_poly.append(lp)
		min_pt = min_pt.min(lp)
		max_pt = max_pt.max(lp)

	if not Geometry2D.is_polygon_clockwise(local_poly):
		local_poly.reverse()

	var area := ZoneManager.compute_polygon_area(local_poly)

	# Longest polygon edge direction for aligning courts, fields, and paths
	var axis_dir := Vector2.RIGHT
	var best_edge_len := 0.0
	for i in range(n):
		var edge := local_poly[(i + 1) % n] - local_poly[i]
		var elen := edge.length()
		if elen > best_edge_len:
			best_edge_len = elen
			axis_dir = edge / elen
	var axis_perp := Vector2(-axis_dir.y, axis_dir.x)

	# 1. Base Park Lawn
	var lawn_col := Color(0.32, 0.54, 0.21).lightened(rng.randf_range(-0.03, 0.04))
	_add_triangulated_poly_xz(st, local_poly, 0.016, lawn_col)

	# 2. Stone Perimeter Curb & Corner Posts
	var curb_col := Color(0.76, 0.74, 0.68)
	var post_col := Color(0.64, 0.62, 0.57)
	for i in range(n):
		var p0 := local_poly[i]
		var p1 := local_poly[(i + 1) % n]
		var edge := p1 - p0
		var edge_len := edge.length()
		if edge_len < 0.1:
			continue
		var dir := edge / edge_len
		var inward := Vector2(-dir.y, dir.x)
		var mid := (p0 + p1) * 0.5 + inward * 0.16
		_add_oriented_box_xz(st, mid, dir, inward, edge_len, 0.14, 0.30, curb_col)
		_add_box(st, Vector3(p0.x + inward.x * 0.16, 0.14, p0.y + inward.y * 0.16), Vector3(0.38, 0.28, 0.38), post_col)

	# 3. Deepest interior focal point + tree exclusion zones
	var focal := _find_interior_focal_point(local_poly, min_pt, max_pt)
	var clear_rad := _distance_to_polygon_edges(focal, local_poly)
	var exclusions: Array[Dictionary] = []
	var style_roll := rng.randf()

	if clear_rad < 3.4:
		# TIER 0: Narrow Linear Garden Walk
		_build_linear_garden_walk(st, local_poly, focal, axis_dir, axis_perp, exclusions)
	elif area < 120.0 or clear_rad < 5.0:
		# TIER 1: Small / Pocket Park
		if style_roll < 0.52:
			_build_park_playground(st, local_poly, focal, clear_rad, axis_dir, axis_perp, rng, exclusions)
		else:
			_build_park_plaza(st, local_poly, focal, clear_rad, true, rng, exclusions)
	elif area < 340.0 or clear_rad < 8.5:
		# TIER 2: Medium / Community Park
		if style_roll < 0.55:
			_build_park_plaza(st, local_poly, focal, clear_rad, false, rng, exclusions)
		else:
			_build_park_sports_court(st, local_poly, focal, clear_rad, axis_dir, axis_perp, exclusions)
	else:
		# TIER 3: Large / Regional Park
		if style_roll < 0.36:
			_build_park_lake(st, local_poly, focal, clear_rad, rng, exclusions)
		elif style_roll < 0.70:
			_build_park_ballfield(st, local_poly, focal, clear_rad, axis_dir, axis_perp, exclusions)
		else:
			_build_park_athletic_pitch(st, local_poly, focal, clear_rad, axis_dir, axis_perp, exclusions)

	# 4. Scatter Park Trees outside paved/water/athletic exclusion zones
	var target_trees := clampi(int(round(area / 26.0)), 2, 42)
	var max_attempts := target_trees * 16

	for _attempt in range(max_attempts):
		if local_trees.size() >= target_trees:
			break
		var cand := Vector2(
			rng.randf_range(min_pt.x + 1.2, max_pt.x - 1.2),
			rng.randf_range(min_pt.y + 1.2, max_pt.y - 1.2)
		)
		if not Geometry2D.is_point_in_polygon(cand, local_poly):
			continue
		if _distance_to_polygon_edges(cand, local_poly) < 1.35:
			continue

		var blocked := false
		for ex: Dictionary in exclusions:
			if cand.distance_to(ex["center"]) < float(ex["radius"]):
				blocked = true
				break
		if blocked:
			continue

		for existing: Vector3 in local_trees:
			if cand.distance_to(Vector2(existing.x, existing.z)) < 2.4:
				blocked = true
				break
		if blocked:
			continue

		local_trees.append(Vector3(cand.x, 0.0, cand.y))

	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, RenderingAssets.get_building_opaque_material())

	return {
		"mesh": mesh,
		"local_trees": local_trees,
	}


static func _build_linear_garden_walk(
	st: SurfaceTool,
	local_poly: PackedVector2Array,
	focal: Vector2,
	axis_dir: Vector2,
	axis_perp: Vector2,
	exclusions: Array[Dictionary]
) -> void:
	var path_col := Color(0.75, 0.73, 0.68)
	var bench_col := Color(0.54, 0.34, 0.18)

	# Extend a footpath in both directions along axis_dir while inside polygon
	var step := 0.5
	var pos_dist := 0.0
	while pos_dist < 30.0:
		var pt := focal + axis_dir * (pos_dist + step)
		if not Geometry2D.is_point_in_polygon(pt, local_poly) or _distance_to_polygon_edges(pt, local_poly) < 0.75:
			break
		pos_dist += step

	var neg_dist := 0.0
	while neg_dist < 30.0:
		var pt := focal - axis_dir * (neg_dist + step)
		if not Geometry2D.is_point_in_polygon(pt, local_poly) or _distance_to_polygon_edges(pt, local_poly) < 0.75:
			break
		neg_dist += step

	var total_len := pos_dist + neg_dist
	if total_len >= 1.5:
		var mid := focal + axis_dir * ((pos_dist - neg_dist) * 0.5)
		_add_oriented_flat_quad_xz(st, mid, axis_dir, axis_perp, total_len, 0.95, 0.022, path_col)
		var b_pos := mid + axis_perp * 0.72
		if Geometry2D.is_point_in_polygon(b_pos, local_poly) and _distance_to_polygon_edges(b_pos, local_poly) > 0.6:
			_add_oriented_box_xz(st, b_pos, axis_dir, axis_perp, 1.15, 0.34, 0.42, bench_col)

	exclusions.append({ "center": focal, "radius": 1.6 })


static func _build_park_playground(
	st: SurfaceTool,
	local_poly: PackedVector2Array,
	focal: Vector2,
	clear_rad: float,
	axis_dir: Vector2,
	axis_perp: Vector2,
	rng: RandomNumberGenerator,
	exclusions: Array[Dictionary]
) -> void:
	var play_rad := clampf(clear_rad * 0.64, 2.1, 3.2)
	var border_col := Color(0.56, 0.38, 0.22)
	var mulch_col := Color(0.82, 0.72, 0.50)

	# Timber-rimmed sand/mulch play area
	_add_disc_xz(st, focal, play_rad + 0.18, 0.020, border_col, 18)
	_add_disc_xz(st, focal, play_rad, 0.023, mulch_col, 18)

	# Climbing play tower with pitched roof & blue slide
	var tower_pos := focal - axis_dir * (play_rad * 0.34)
	var post_col := Color(0.62, 0.42, 0.22)
	var deck_col := Color(0.86, 0.62, 0.20)
	var roof_col := Color(0.82, 0.24, 0.22) if rng.randf() < 0.5 else Color(0.22, 0.50, 0.80)

	for sx: float in [-0.45, 0.45]:
		for sz: float in [-0.45, 0.45]:
			var pp := tower_pos + axis_dir * sx + axis_perp * sz
			_add_box(st, Vector3(pp.x, 0.85, pp.y), Vector3(0.11, 1.7, 0.11), post_col)
	_add_oriented_box_xz(st, tower_pos, axis_dir, axis_perp, 1.05, 0.14, 1.05, deck_col)
	# Elevated platform & roof
	_add_box(st, Vector3(tower_pos.x, 0.92, tower_pos.y), Vector3(1.02, 0.12, 1.02), deck_col)
	_add_gable_roof(st, Vector3(tower_pos.x, 1.70, tower_pos.y), Vector3(1.22, 0.52, 1.22), roof_col, true)

	# Angled slide chute extending toward +axis_dir
	var slide_col := Color(0.22, 0.60, 0.88)
	for step_i in range(4):
		var t := float(step_i) / 3.0
		var sp := tower_pos + axis_dir * (0.55 + t * 0.85)
		var sy := lerpf(0.85, 0.16, t)
		_add_oriented_box_xz(st, sp, axis_dir, axis_perp, 0.34, sy, 0.44, slide_col)

	# Swing-set A-frame on the opposite side (+axis_dir, +axis_perp)
	var swing_pos := focal + axis_dir * (play_rad * 0.34)
	var frame_col := Color(0.26, 0.58, 0.36)
	for end_s: float in [-0.65, 0.65]:
		var ep := swing_pos + axis_perp * end_s
		_add_box(st, Vector3(ep.x, 0.78, ep.y), Vector3(0.10, 1.56, 0.55), frame_col)
	_add_oriented_box_xz(st, swing_pos, axis_perp, axis_dir, 1.45, 0.10, 0.10, frame_col)
	# Two yellow swing seats
	for seat_s: float in [-0.28, 0.28]:
		var seat_p := swing_pos + axis_perp * seat_s
		_add_box(st, Vector3(seat_p.x, 0.42, seat_p.y), Vector3(0.22, 0.06, 0.32), Color(0.92, 0.74, 0.20))

	# Perimeter benches just outside play pad
	var bench_col := Color(0.54, 0.34, 0.18)
	for b_ang: float in [0.5, 3.6]:
		var b_rad := Vector2.from_angle(b_ang)
		var b_pos := focal + b_rad * (play_rad + 0.45)
		if Geometry2D.is_point_in_polygon(b_pos, local_poly) and _distance_to_polygon_edges(b_pos, local_poly) > 0.65:
			var b_tan := Vector2(-b_rad.y, b_rad.x)
			_add_oriented_box_xz(st, b_pos, b_tan, b_rad, 1.15, 0.34, 0.42, bench_col)

	exclusions.append({ "center": focal, "radius": play_rad + 0.85 })


static func _build_park_plaza(
	st: SurfaceTool,
	local_poly: PackedVector2Array,
	focal: Vector2,
	clear_rad: float,
	is_pocket: bool,
	rng: RandomNumberGenerator,
	exclusions: Array[Dictionary]
) -> void:
	var n := local_poly.size()
	var plaza_rad := clampf(clear_rad * (0.64 if is_pocket else 0.46), 2.1, 3.9)
	var stone_col := Color(0.79, 0.77, 0.72)
	var path_col := Color(0.74, 0.72, 0.67)
	var curb_col := Color(0.68, 0.66, 0.61)

	# Radiate footpaths to polygon edges
	var stride := maxi(1, int(floor(float(n) / (3.0 if is_pocket else 4.0))))
	for e_idx in range(0, n, stride):
		var p0 := local_poly[e_idx]
		var p1 := local_poly[(e_idx + 1) % n]
		var target := (p0 + p1) * 0.5
		var to_edge := target - focal
		var dist := to_edge.length()
		if dist > plaza_rad + 0.8:
			var p_dir := to_edge / dist
			var p_perp := Vector2(-p_dir.y, p_dir.x)
			var end_pt := focal + p_dir * (dist - 0.35)
			if Geometry2D.is_point_in_polygon(end_pt, local_poly):
				var p_mid := (focal + end_pt) * 0.5
				_add_oriented_flat_quad_xz(st, p_mid, p_dir, p_perp, end_pt.distance_to(focal), 1.05 if is_pocket else 1.2, 0.022, path_col)

	# Central stone plaza
	_add_disc_xz(st, focal, plaza_rad, 0.024, stone_col, 22)

	if is_pocket:
		if rng.randf() < 0.55:
			# Compact tiered fountain
			_add_cylinder(st, Vector3(focal.x, 0.024, focal.y), 1.05, 0.32, curb_col, Color(0.28, 0.66, 0.88), 16)
			_add_cylinder(st, Vector3(focal.x, 0.34, focal.y), 0.26, 0.52, curb_col.darkened(0.06), curb_col, 10)
			_add_cylinder(st, Vector3(focal.x, 0.82, focal.y), 0.50, 0.14, curb_col, Color(0.32, 0.72, 0.92), 14)
		else:
			# Stone monument obelisk + floral ring
			_add_cylinder(st, Vector3(focal.x, 0.024, focal.y), 1.10, 0.22, curb_col, Color(0.34, 0.56, 0.24), 12)
			_add_box(st, Vector3(focal.x, 0.45, focal.y), Vector3(0.85, 0.55, 0.85), curb_col)
			_add_box(st, Vector3(focal.x, 1.35, focal.y), Vector3(0.46, 1.35, 0.46), Color(0.86, 0.84, 0.78))
			_add_cone(st, Vector3(focal.x, 2.02, focal.y), 0.36, 0.42, Color(0.76, 0.62, 0.28), 4)
	else:
		# Community Park: Gazebo or Grand Fountain + 4 Formal Flowerbeds
		if rng.randf() < 0.55:
			var gz_rad := minf(1.85, plaza_rad * 0.62)
			for k in range(6):
				var ang := (float(k) / 6.0) * TAU
				var px := focal.x + cos(ang) * (gz_rad * 0.82)
				var pz := focal.y + sin(ang) * (gz_rad * 0.82)
				_add_box(st, Vector3(px, 0.90, pz), Vector3(0.16, 1.8, 0.16), Color(0.90, 0.88, 0.82))
			_add_cone(st, Vector3(focal.x, 1.80, focal.y), gz_rad + 0.28, 1.15, Color(0.30, 0.52, 0.34), 8)
		else:
			_add_cylinder(st, Vector3(focal.x, 0.024, focal.y), 1.55, 0.38, curb_col, Color(0.28, 0.66, 0.88), 18)
			_add_cylinder(st, Vector3(focal.x, 0.40, focal.y), 0.36, 0.72, curb_col.darkened(0.06), curb_col, 12)
			_add_cylinder(st, Vector3(focal.x, 1.06, focal.y), 0.76, 0.18, curb_col, Color(0.32, 0.72, 0.92), 16)

		# 4 formal flowerbed planters around the plaza
		for f_i in range(4):
			var f_ang := (float(f_i) / 4.0) * TAU + PI * 0.25
			var f_dir := Vector2.from_angle(f_ang)
			var f_tan := Vector2(-f_dir.y, f_dir.x)
			var f_pos := focal + f_dir * (plaza_rad + 0.95)
			if Geometry2D.is_point_in_polygon(f_pos, local_poly) and _distance_to_polygon_edges(f_pos, local_poly) > 1.0:
				var f_col: Color = FLOWER_COLORS[(f_i + rng.randi()) % FLOWER_COLORS.size()]
				_add_oriented_box_xz(st, f_pos, f_tan, f_dir, 1.65, 0.22, 0.85, curb_col)
				_add_oriented_box_xz(st, f_pos, f_tan, f_dir, 1.40, 0.32, 0.62, f_col)

	# Perimeter benches
	var bench_col := Color(0.54, 0.34, 0.18)
	var bench_count := 2 if is_pocket else 4
	for b_i in range(bench_count):
		var b_ang := (float(b_i) / float(bench_count)) * TAU + 0.35
		var b_rad := Vector2.from_angle(b_ang)
		var b_tan := Vector2(-b_rad.y, b_rad.x)
		var b_pos := focal + b_rad * (plaza_rad - 0.36)
		_add_oriented_box_xz(st, b_pos, b_tan, b_rad, 1.15, 0.34, 0.42, bench_col)

	exclusions.append({ "center": focal, "radius": plaza_rad + (0.7 if is_pocket else 1.6) })


static func _build_park_sports_court(
	st: SurfaceTool,
	local_poly: PackedVector2Array,
	focal: Vector2,
	clear_rad: float,
	axis_dir: Vector2,
	axis_perp: Vector2,
	exclusions: Array[Dictionary]
) -> void:
	var court_l := clampf(clear_rad * 1.12, 5.8, 8.6)
	var court_w := court_l * 0.58
	var court_col := Color(0.24, 0.46, 0.68)
	var apron_col := Color(0.32, 0.56, 0.42)
	var line_col := Color(0.94, 0.94, 0.92)

	# Court outer apron & playing surface
	_add_oriented_flat_quad_xz(st, focal, axis_dir, axis_perp, court_l + 0.9, court_w + 0.9, 0.021, apron_col)
	_add_oriented_flat_quad_xz(st, focal, axis_dir, axis_perp, court_l, court_w, 0.024, court_col)

	# Boundary lines, half-court line, and center circle
	var hl := court_l * 0.5 - 0.18
	var hw := court_w * 0.5 - 0.18
	_add_oriented_flat_quad_xz(st, focal - axis_perp * hw, axis_dir, axis_perp, court_l - 0.24, 0.11, 0.027, line_col)
	_add_oriented_flat_quad_xz(st, focal + axis_perp * hw, axis_dir, axis_perp, court_l - 0.24, 0.11, 0.027, line_col)
	_add_oriented_flat_quad_xz(st, focal - axis_dir * hl, axis_dir, axis_perp, 0.11, court_w - 0.24, 0.027, line_col)
	_add_oriented_flat_quad_xz(st, focal + axis_dir * hl, axis_dir, axis_perp, 0.11, court_w - 0.24, 0.027, line_col)
	_add_oriented_flat_quad_xz(st, focal, axis_dir, axis_perp, 0.11, court_w - 0.24, 0.027, line_col)
	_add_disc_xz(st, focal, 0.72, 0.027, line_col, 16)
	_add_disc_xz(st, focal, 0.58, 0.029, court_col, 16)

	# Basketball stanchions & backboards at both ends
	for end_s: float in [-1.0, 1.0]:
		var pole_pt := focal + axis_dir * (end_s * (hl + 0.28))
		_add_cylinder(st, Vector3(pole_pt.x, 0.02, pole_pt.y), 0.08, 2.25, Color(0.30, 0.32, 0.35), Color(0.30, 0.32, 0.35), 8)
		var bb_pt := focal + axis_dir * (end_s * (hl - 0.12))
		_add_box(st, Vector3(bb_pt.x, 2.05, bb_pt.y), Vector3(0.12, 0.65, 0.95) if absf(axis_dir.x) > 0.7 else Vector3(0.95, 0.65, 0.12), line_col)

	# Picnic tables alongside the court if space permits
	var wood_col := Color(0.58, 0.38, 0.20)
	for p_s: float in [-1.0, 1.0]:
		var pic_pt := focal + axis_perp * (court_w * 0.5 + 1.45) + axis_dir * (p_s * (court_l * 0.24))
		if Geometry2D.is_point_in_polygon(pic_pt, local_poly) and _distance_to_polygon_edges(pic_pt, local_poly) > 1.0:
			_add_oriented_box_xz(st, pic_pt, axis_dir, axis_perp, 1.35, 0.44, 0.68, wood_col)
			_add_oriented_box_xz(st, pic_pt + axis_perp * 0.55, axis_dir, axis_perp, 1.35, 0.26, 0.24, wood_col.darkened(0.08))
			_add_oriented_box_xz(st, pic_pt - axis_perp * 0.55, axis_dir, axis_perp, 1.35, 0.26, 0.24, wood_col.darkened(0.08))

	exclusions.append({ "center": focal, "radius": Vector2(court_l * 0.5, court_w * 0.5).length() + 1.1 })


static func _build_park_lake(
	st: SurfaceTool,
	local_poly: PackedVector2Array,
	focal: Vector2,
	clear_rad: float,
	rng: RandomNumberGenerator,
	exclusions: Array[Dictionary]
) -> void:
	var main_r := clampf(clear_rad * 0.54, 4.8, 9.2)
	var shore_col := Color(0.82, 0.76, 0.60)
	var water_col := Color(0.16, 0.58, 0.80)

	# Build 3 overlapping lake lobes for an organic shoreline
	var lobes: Array[Dictionary] = [
		{ "center": focal, "radius": main_r },
	]
	var base_ang := rng.randf_range(0.0, TAU)
	for l_i in range(2):
		var ang := base_ang + float(l_i) * 2.35
		var lobe_r := main_r * rng.randf_range(0.58, 0.72)
		var lobe_c := focal + Vector2.from_angle(ang) * (main_r * 0.55)
		if _distance_to_polygon_edges(lobe_c, local_poly) > lobe_r + 1.6:
			lobes.append({ "center": lobe_c, "radius": lobe_r })

	# Draw sandy shoreline underlayer first, then water layer above so lobes merge cleanly
	for lobe: Dictionary in lobes:
		_add_disc_xz(st, lobe["center"], float(lobe["radius"]) + 0.72, 0.020, shore_col, 24)
	for lobe: Dictionary in lobes:
		var lr := float(lobe["radius"])
		_add_disc_xz(st, lobe["center"], lr, 0.024, water_col, 24)
		exclusions.append({ "center": lobe["center"], "radius": lr + 1.3 })

	# Wooden viewing pier + stone footpath extending from shore
	var pier_ang := base_ang + PI
	var p_dir := Vector2.from_angle(pier_ang)
	var p_perp := Vector2(-p_dir.y, p_dir.x)
	var shore_pt := focal + p_dir * (main_r + 0.3)
	var pier_len := main_r * 0.65
	var pier_mid := shore_pt - p_dir * (pier_len * 0.5)
	var wood_col := Color(0.56, 0.38, 0.20)

	_add_oriented_box_xz(st, pier_mid, p_dir, p_perp, pier_len, 0.16, 1.25, wood_col)
	var t_head := shore_pt - p_dir * pier_len
	_add_oriented_box_xz(st, t_head, p_perp, p_dir, 2.4, 0.16, 1.1, wood_col.lightened(0.05))

	# Pier pilings
	for k in range(3):
		var t := float(k) / 2.0
		var pp := shore_pt - p_dir * (pier_len * (0.25 + t * 0.72))
		for s: float in [-0.52, 0.52]:
			var pil := pp + p_perp * s
			_add_cylinder(st, Vector3(pil.x, 0.0, pil.y), 0.11, 0.36, wood_col.darkened(0.18), wood_col, 8)

	# Shore approach walk & lakeside benches
	var walk_end := focal + p_dir * (main_r + 2.6)
	if Geometry2D.is_point_in_polygon(walk_end, local_poly) and _distance_to_polygon_edges(walk_end, local_poly) > 0.8:
		_add_oriented_flat_quad_xz(st, (shore_pt + walk_end) * 0.5, p_dir, p_perp, 2.3, 1.3, 0.022, Color(0.75, 0.73, 0.68))
		exclusions.append({ "center": walk_end, "radius": 1.6 })

	var bench_col := Color(0.54, 0.34, 0.18)
	for b_s: float in [-0.65, 0.65]:
		var b_rad := Vector2.from_angle(pier_ang + b_s)
		var b_tan := Vector2(-b_rad.y, b_rad.x)
		var b_pos := focal + b_rad * (main_r + 1.25)
		if Geometry2D.is_point_in_polygon(b_pos, local_poly) and _distance_to_polygon_edges(b_pos, local_poly) > 0.8:
			_add_oriented_box_xz(st, b_pos, b_tan, b_rad, 1.25, 0.34, 0.44, bench_col)
			exclusions.append({ "center": b_pos, "radius": 1.35 })


static func _build_park_ballfield(
	st: SurfaceTool,
	local_poly: PackedVector2Array,
	focal: Vector2,
	clear_rad: float,
	axis_dir: Vector2,
	axis_perp: Vector2,
	exclusions: Array[Dictionary]
) -> void:
	var field_r := clampf(clear_rad * 0.80, 6.8, 12.5)
	var turf_col := Color(0.28, 0.56, 0.22)
	var dirt_col := Color(0.78, 0.58, 0.36)
	var line_col := Color(0.95, 0.95, 0.93)

	# Outfield manicured grass disc + dirt warning track rim
	_add_disc_xz(st, focal, field_r, 0.019, dirt_col.darkened(0.06), 28)
	_add_disc_xz(st, focal, field_r - 0.55, 0.021, turf_col, 28)

	# Home plate sits toward -axis_dir; diamond extends toward +axis_dir
	var home_pt := focal - axis_dir * (field_r * 0.58)
	var base_dist := field_r * 0.56
	var first_pt := home_pt + (axis_dir + axis_perp).normalized() * base_dist
	var third_pt := home_pt + (axis_dir - axis_perp).normalized() * base_dist
	var second_pt := home_pt + axis_dir * (base_dist * 1.414)
	var diamond_center := (home_pt + second_pt) * 0.5

	# Clay infield diamond + grass inner diamond + pitcher's mound
	_add_oriented_flat_quad_xz(st, diamond_center, (first_pt - home_pt).normalized(), (third_pt - home_pt).normalized(), base_dist + 1.1, base_dist + 1.1, 0.024, dirt_col)
	_add_oriented_flat_quad_xz(st, diamond_center, (first_pt - home_pt).normalized(), (third_pt - home_pt).normalized(), base_dist * 0.62, base_dist * 0.62, 0.026, turf_col)
	_add_disc_xz(st, diamond_center, 0.52, 0.028, dirt_col, 12)

	# Crisp white foul lines from home plate to outfield wall
	var foul_len := field_r * 1.42
	for s: float in [-1.0, 1.0]:
		var f_dir := (axis_dir + axis_perp * s).normalized()
		var f_perp := Vector2(-f_dir.y, f_dir.x)
		_add_oriented_flat_quad_xz(st, home_pt + f_dir * (foul_len * 0.5), f_dir, f_perp, foul_len, 0.12, 0.028, line_col)

	# Bases & Home plate
	for b_pt: Vector2 in [home_pt, first_pt, second_pt, third_pt]:
		_add_oriented_flat_quad_xz(st, b_pt, axis_dir, axis_perp, 0.38, 0.38, 0.030, line_col)

	# Backstop cage behind home plate
	var back_pt := home_pt - axis_dir * 0.95
	if Geometry2D.is_point_in_polygon(back_pt, local_poly):
		_add_oriented_box_xz(st, back_pt, axis_perp, axis_dir, 2.6, 1.65, 0.14, Color(0.42, 0.46, 0.50))
		_add_oriented_box_xz(st, back_pt + axis_dir * 0.35, axis_perp, axis_dir, 2.6, 0.12, 0.85, Color(0.42, 0.46, 0.50))

	# Dugouts & Bleachers along 1st and 3rd base lines
	for s: float in [-1.0, 1.0]:
		var side_dir := (axis_dir + axis_perp * s).normalized()
		var out_perp := Vector2(-side_dir.y, side_dir.x) * s
		var dug_pt := home_pt + side_dir * (base_dist * 0.52) + out_perp * 1.35
		if Geometry2D.is_point_in_polygon(dug_pt, local_poly) and _distance_to_polygon_edges(dug_pt, local_poly) > 0.9:
			_add_oriented_box_xz(st, dug_pt, side_dir, out_perp, 2.4, 1.05, 0.85, Color(0.76, 0.34, 0.24))
			_add_oriented_box_xz(st, dug_pt + out_perp * 1.15, side_dir, out_perp, 2.8, 0.55, 0.95, Color(0.76, 0.78, 0.80))
	exclusions.append({ "center": focal, "radius": field_r + 0.9 })


static func _build_park_athletic_pitch(
	st: SurfaceTool,
	local_poly: PackedVector2Array,
	focal: Vector2,
	clear_rad: float,
	axis_dir: Vector2,
	axis_perp: Vector2,
	exclusions: Array[Dictionary]
) -> void:
	var pitch_l := clampf(clear_rad * 1.24, 10.2, 16.5)
	var pitch_w := pitch_l * 0.60
	var turf_a := Color(0.26, 0.54, 0.21)
	var turf_b := Color(0.31, 0.60, 0.24)
	var line_col := Color(0.95, 0.95, 0.93)

	# Mowed striped pitch turf
	var stripes := 6
	var stripe_l := pitch_l / float(stripes)
	for s_i in range(stripes):
		var sc := focal + axis_dir * (-pitch_l * 0.5 + stripe_l * (float(s_i) + 0.5))
		_add_oriented_flat_quad_xz(st, sc, axis_dir, axis_perp, stripe_l, pitch_w, 0.022, turf_a if (s_i % 2 == 0) else turf_b)

	# White touchlines, endlines, halfway line, and center circle
	var hl := pitch_l * 0.5 - 0.25
	var hw := pitch_w * 0.5 - 0.25
	_add_oriented_flat_quad_xz(st, focal - axis_perp * hw, axis_dir, axis_perp, pitch_l - 0.4, 0.14, 0.026, line_col)
	_add_oriented_flat_quad_xz(st, focal + axis_perp * hw, axis_dir, axis_perp, pitch_l - 0.4, 0.14, 0.026, line_col)
	_add_oriented_flat_quad_xz(st, focal - axis_dir * hl, axis_dir, axis_perp, 0.14, pitch_w - 0.4, 0.026, line_col)
	_add_oriented_flat_quad_xz(st, focal + axis_dir * hl, axis_dir, axis_perp, 0.14, pitch_w - 0.4, 0.026, line_col)
	_add_oriented_flat_quad_xz(st, focal, axis_dir, axis_perp, 0.14, pitch_w - 0.4, 0.026, line_col)
	_add_disc_xz(st, focal, 1.25, 0.026, line_col, 20)
	_add_disc_xz(st, focal, 1.10, 0.028, turf_a, 20)

	# 3D White Goal Frames at both ends
	var goal_w := minf(2.2, pitch_w * 0.28)
	for end_s: float in [-1.0, 1.0]:
		var goal_c := focal + axis_dir * (end_s * hl)
		for post_s: float in [-1.0, 1.0]:
			var pp := goal_c + axis_perp * (post_s * goal_w * 0.5)
			_add_box(st, Vector3(pp.x, 0.55, pp.y), Vector3(0.12, 1.1, 0.12), line_col)
		_add_oriented_box_xz(st, goal_c, axis_perp, axis_dir, goal_w + 0.12, 0.12, 0.12, line_col)
		# Elevate crossbar
		_add_box(st, Vector3(goal_c.x, 1.05, goal_c.y), Vector3(0.12, 0.12, goal_w) if absf(axis_dir.x) > 0.7 else Vector3(goal_w, 0.12, 0.12), line_col)

	# Sideline spectator bleachers & shelter pavilion if room allows
	var stand_pt := focal + axis_perp * (pitch_w * 0.5 + 1.35)
	if Geometry2D.is_point_in_polygon(stand_pt, local_poly) and _distance_to_polygon_edges(stand_pt, local_poly) > 1.0:
		_add_oriented_box_xz(st, stand_pt, axis_dir, axis_perp, pitch_l * 0.55, 0.65, 1.25, Color(0.76, 0.78, 0.80))

	var pav_pt := focal - axis_perp * (pitch_w * 0.5 + 1.85)
	if Geometry2D.is_point_in_polygon(pav_pt, local_poly) and _distance_to_polygon_edges(pav_pt, local_poly) > 1.6:
		_add_disc_xz(st, pav_pt, 1.55, 0.023, Color(0.78, 0.76, 0.71), 16)
		for k in range(6):
			var ang := (float(k) / 6.0) * TAU
			_add_box(st, Vector3(pav_pt.x + cos(ang) * 1.2, 0.85, pav_pt.y + sin(ang) * 1.2), Vector3(0.14, 1.7, 0.14), Color(0.90, 0.88, 0.82))
		_add_cone(st, Vector3(pav_pt.x, 1.7, pav_pt.y), 1.75, 0.95, Color(0.30, 0.52, 0.34), 8)

	exclusions.append({ "center": focal, "radius": Vector2(pitch_l * 0.5, pitch_w * 0.5).length() + 1.1 })


# --- FARM GENERATOR ---

static func generate_farm(
	world_polygon: PackedVector2Array,
	world_center: Vector2,
	longest_edge_dir: Vector2,
	road_access_pt: Vector2,
	has_road_access: bool,
	rng: RandomNumberGenerator
) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var local_trees: Array[Vector3] = []
	var n := world_polygon.size()
	if n < 3:
		st.generate_normals()
		return { "mesh": st.commit(), "local_trees": local_trees }

	var local_poly := PackedVector2Array()
	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)
	for pt: Vector2 in world_polygon:
		var lp := pt - world_center
		local_poly.append(lp)
		min_pt = min_pt.min(lp)
		max_pt = max_pt.max(lp)

	if not Geometry2D.is_polygon_clockwise(local_poly):
		local_poly.reverse()

	var soil_col := Color(0.45, 0.32, 0.20).lightened(rng.randf_range(-0.03, 0.03))
	_add_triangulated_poly_xz(st, local_poly, 0.015, soil_col)

	var wood_col := Color(0.56, 0.39, 0.22)
	var post_col := wood_col.darkened(0.12)
	for i in range(n):
		var p0 := local_poly[i]
		var p1 := local_poly[(i + 1) % n]
		var edge := p1 - p0
		var edge_len := edge.length()
		if edge_len < 0.2:
			continue
		var dir := edge / edge_len
		var inward := Vector2(-dir.y, dir.x)
		var inset_p0 := p0 + inward * 0.18
		var inset_p1 := p1 + inward * 0.18

		var mid := (inset_p0 + inset_p1) * 0.5
		_add_oriented_box_xz(st, mid, dir, inward, edge_len, 0.09, 0.08, wood_col)
		_add_box(st, Vector3(inset_p0.x, 0.32, inset_p0.y), Vector3(0.18, 0.64, 0.18), post_col)

		var steps := maxi(1, int(floor(edge_len / 2.4)))
		for s_i in range(1, steps):
			var post_pt := inset_p0.lerp(inset_p1, float(s_i) / float(steps))
			_add_box(st, Vector3(post_pt.x, 0.30, post_pt.y), Vector3(0.14, 0.60, 0.14), post_col)

		var hl := edge_len * 0.5
		var hw := 0.045
		var c00 := mid - dir * hl - inward * hw
		var c10 := mid + dir * hl - inward * hw
		var c11 := mid + dir * hl + inward * hw
		var c01 := mid - dir * hl + inward * hw
		_add_quad_3d(
			st,
			Vector3(c01.x, 0.52, c01.y),
			Vector3(c00.x, 0.52, c00.y),
			Vector3(c10.x, 0.52, c10.y),
			Vector3(c11.x, 0.52, c11.y),
			wood_col.lightened(0.06)
		)

	var local_road := road_access_pt - world_center
	var yard_info := _find_farmyard_spot(local_poly, min_pt, max_pt, local_road, has_road_access)
	var yard_center: Vector2 = yard_info["pos"]
	var yard_clear: float = yard_info["clearance"]

	var f_dir := longest_edge_dir.normalized() if longest_edge_dir.length() > 0.1 else Vector2.RIGHT
	var f_perp := Vector2(-f_dir.y, f_dir.x)

	var barn_scale := clampf(yard_clear / 3.4, 0.55, 1.0)
	var yard_radius := 3.2 * barn_scale

	if yard_clear >= 1.8:
		_add_disc_xz(st, yard_center, yard_radius, 0.022, Color(0.64, 0.62, 0.58), 16)

		var barn_pos := yard_center - f_dir * (0.65 * barn_scale)
		var barn_w := 3.2 * barn_scale
		var barn_d := 2.2 * barn_scale
		var barn_h := 2.1 * barn_scale
		var barn_red := Color(0.72, 0.22, 0.18)
		var roof_col := Color(0.32, 0.34, 0.36)

		_add_oriented_box_xz(st, barn_pos, f_dir, f_perp, barn_w, barn_h, barn_d, barn_red)

		var hw := barn_w * 0.5 + 0.12
		var hd := barn_d * 0.5 + 0.12
		var y0 := barn_h
		var y1 := barn_h + 0.95 * barn_scale
		var fl := Vector3((barn_pos - f_dir * hw - f_perp * hd).x, y0, (barn_pos - f_dir * hw - f_perp * hd).y)
		var fr := Vector3((barn_pos + f_dir * hw - f_perp * hd).x, y0, (barn_pos + f_dir * hw - f_perp * hd).y)
		var br := Vector3((barn_pos + f_dir * hw + f_perp * hd).x, y0, (barn_pos + f_dir * hw + f_perp * hd).y)
		var bl := Vector3((barn_pos - f_dir * hw + f_perp * hd).x, y0, (barn_pos - f_dir * hw + f_perp * hd).y)
		var rl := Vector3((barn_pos - f_dir * hw).x, y1, (barn_pos - f_dir * hw).y)
		var rr := Vector3((barn_pos + f_dir * hw).x, y1, (barn_pos + f_dir * hw).y)

		_add_quad_3d(st, fr, rr, rl, fl, roof_col)
		_add_quad_3d(st, bl, rl, rr, br, roof_col.darkened(0.08))
		_add_tri_3d(st, fl, rl, bl, barn_red.darkened(0.10))
		_add_tri_3d(st, br, rr, fr, barn_red.darkened(0.10))

		var door_pos := barn_pos - f_perp * (barn_d * 0.5 + 0.04)
		_add_oriented_box_xz(st, door_pos, f_dir, f_perp, 0.95 * barn_scale, 1.35 * barn_scale, 0.08, Color(0.92, 0.90, 0.85))

		var silo_pos := yard_center + f_dir * (1.75 * barn_scale) + f_perp * (0.35 * barn_scale)
		var silo_rad := 0.68 * barn_scale
		var silo_h := 3.6 * barn_scale
		var silo_col := Color(0.76, 0.78, 0.80)
		_add_cylinder(st, Vector3(silo_pos.x, 0.022, silo_pos.y), silo_rad, silo_h, silo_col, silo_col.lightened(0.08), 14)
		_add_cone(st, Vector3(silo_pos.x, 0.022 + silo_h, silo_pos.y), silo_rad + 0.05, 0.55 * barn_scale, silo_col.lightened(0.12), 14)

		for side: float in [-1.0, 1.0]:
			var tree_cand := yard_center + f_perp * (side * (yard_radius + 0.9))
			if Geometry2D.is_point_in_polygon(tree_cand, local_poly) and _distance_to_polygon_edges(tree_cand, local_poly) > 1.2:
				local_trees.append(Vector3(tree_cand.x, 0.0, tree_cand.y))
				break

	var min_u := INF
	var max_u := -INF
	var min_v := INF
	var max_v := -INF
	for lp: Vector2 in local_poly:
		var u := lp.dot(f_dir)
		var v := lp.dot(f_perp)
		min_u = minf(min_u, u)
		max_u = maxf(max_u, u)
		min_v = minf(min_v, v)
		max_v = maxf(max_v, v)

	var crop_palettes := [
		Color(0.84, 0.69, 0.23),
		Color(0.37, 0.63, 0.22),
		Color(0.62, 0.74, 0.24),
	]
	var primary_crop: Color = crop_palettes[rng.randi_range(0, crop_palettes.size() - 1)]
	var alt_crop: Color = primary_crop.darkened(0.09)

	var v_cursor := min_v + 0.95
	var row_idx := 0
	while v_cursor <= max_v - 0.95:
		var row_col := primary_crop if (row_idx % 2 == 0) else alt_crop
		var run_start_u := 0.0
		var in_run := false

		var u_cursor := min_u + 0.75
		while u_cursor <= max_u - 0.75:
			var sample_pt := f_dir * u_cursor + f_perp * v_cursor
			var inside := (
				Geometry2D.is_point_in_polygon(sample_pt, local_poly)
				and _distance_to_polygon_edges(sample_pt, local_poly) >= 0.80
				and (yard_clear < 1.8 or sample_pt.distance_to(yard_center) >= yard_radius + 0.55)
			)
			if inside and not in_run:
				in_run = true
				run_start_u = u_cursor
			elif not inside and in_run:
				in_run = false
				var run_len := (u_cursor - 0.55) - run_start_u
				if run_len >= 1.1:
					var mid_u := (run_start_u + u_cursor - 0.55) * 0.5
					var row_mid := f_dir * mid_u + f_perp * v_cursor
					_add_oriented_flat_quad_xz(st, row_mid, f_dir, f_perp, run_len, 0.68, 0.032, row_col)
			u_cursor += 0.55

		if in_run:
			var run_len := (max_u - 0.75) - run_start_u
			if run_len >= 1.1:
				var mid_u := (run_start_u + max_u - 0.75) * 0.5
				var row_mid := f_dir * mid_u + f_perp * v_cursor
				_add_oriented_flat_quad_xz(st, row_mid, f_dir, f_perp, run_len, 0.68, 0.032, row_col)

		v_cursor += 1.28
		row_idx += 1

	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, RenderingAssets.get_building_opaque_material())

	return {
		"mesh": mesh,
		"local_trees": local_trees,
	}


static func _find_farmyard_spot(
	poly: PackedVector2Array,
	min_pt: Vector2,
	max_pt: Vector2,
	local_road: Vector2,
	has_road: bool
) -> Dictionary:
	var best_pt := _find_interior_focal_point(poly, min_pt, max_pt)
	var best_clear := _distance_to_polygon_edges(best_pt, poly) if Geometry2D.is_point_in_polygon(best_pt, poly) else 0.0

	if not has_road:
		return { "pos": best_pt, "clearance": best_clear }

	var best_score := -INF
	var steps := 7
	for ix in range(1, steps):
		for iz in range(1, steps):
			var sample := Vector2(
				lerpf(min_pt.x, max_pt.x, float(ix) / float(steps)),
				lerpf(min_pt.y, max_pt.y, float(iz) / float(steps))
			)
			if not Geometry2D.is_point_in_polygon(sample, poly):
				continue
			var clear := _distance_to_polygon_edges(sample, poly)
			if clear < 2.6:
				continue
			var road_dist := sample.distance_to(local_road)
			var score := minf(clear, 4.2) * 1.4 - road_dist * 0.28
			if score > best_score:
				best_score = score
				best_pt = sample
				best_clear = clear

	return { "pos": best_pt, "clearance": best_clear }


# --- ARCHITECTURAL & SPATIAL HELPERS ---

static func _add_swimming_pool(st: SurfaceTool, center_xz: Vector2, pool_size: Vector2, is_abandoned: bool = false) -> void:
	var deck_col := _abandoned_tint(Color(0.84, 0.82, 0.76), is_abandoned, 0.24)
	var coping_col := _abandoned_tint(Color(0.94, 0.94, 0.92), is_abandoned, 0.26)
	var water_col := Color(0.26, 0.34, 0.22) if is_abandoned else Color(0.18, 0.74, 0.88)

	_add_flat_quad(st, center_xz, pool_size + Vector2(0.85, 0.85), 0.021, deck_col)
	_add_flat_quad(st, center_xz, pool_size + Vector2(0.24, 0.24), 0.026, coping_col)
	_add_flat_quad(st, center_xz, pool_size, 0.032, water_col)


static func _add_storefront_awning(
	st: SurfaceTool,
	wall_face_center: Vector3,
	width: float,
	depth: float,
	z_sign: float,
	col: Color
) -> void:
	var cz := wall_face_center.z + z_sign * (depth * 0.5)
	_add_box(st, Vector3(wall_face_center.x, wall_face_center.y, cz), Vector3(width, 0.22, depth), col)
	_add_box(st, Vector3(wall_face_center.x, wall_face_center.y - 0.08, cz + z_sign * (depth * 0.48)), Vector3(width + 0.04, 0.12, 0.08), Color(0.94, 0.94, 0.92))


static func _add_horizontal_bands(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	band_col: Color,
	band_count: int
) -> void:
	for i in range(band_count):
		var frac := float(i + 1) / float(band_count + 1)
		var by := base_center.y + dims.y * frac
		_add_box(st, Vector3(base_center.x, by, base_center.z), Vector3(dims.x + 0.12, 0.22, dims.z + 0.12), band_col)


static func _add_window_bands(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	band_col: Color,
	band_count: int,
	band_height: float = 0.62,
	pad_bottom: float = 0.35,
	pad_top: float = 0.35
) -> void:
	var count := maxi(1, band_count)
	var usable_h := maxf(0.4, dims.y - pad_bottom - pad_top)
	var bh := minf(band_height, usable_h / float(count) * 0.58)
	for i in range(count):
		var frac := (float(i) + 0.5) / float(count)
		var by := base_center.y + pad_bottom + usable_h * frac
		_add_box(st, Vector3(base_center.x, by, base_center.z), Vector3(dims.x + 0.12, bh, dims.z + 0.12), band_col)


static func _add_corner_fins(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	fin_col: Color,
	fin_size: float = 0.34
) -> void:
	var hx := maxf(0.2, dims.x * 0.5 - fin_size * 0.30)
	var hz := maxf(0.2, dims.z * 0.5 - fin_size * 0.30)
	var cy := base_center.y + dims.y * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_box(st, Vector3(base_center.x + sx * hx, cy, base_center.z + sz * hz), Vector3(fin_size, dims.y + 0.08, fin_size), fin_col)


static func _add_balcony_stack(
	st: SurfaceTool,
	center_x: float,
	wall_z: float,
	z_sign: float,
	width: float,
	y_start: float,
	y_step: float,
	floors: int,
	slab_col: Color,
	rail_col: Color
) -> void:
	var bal_d := 0.52
	var bz := wall_z + z_sign * (bal_d * 0.5)
	var rail_z := wall_z + z_sign * (bal_d - 0.06)
	for i in range(floors):
		var by := y_start + float(i) * y_step
		_add_box(st, Vector3(center_x, by, bz), Vector3(width, 0.14, bal_d), slab_col)
		_add_box(st, Vector3(center_x, by + 0.28, rail_z), Vector3(width, 0.42, 0.08), rail_col)


static func _add_rooftop_penthouse(
	st: SurfaceTool,
	roof_center: Vector3,
	dims: Vector3,
	wall_col: Color,
	roof_col: Color,
	glass_col: Color
) -> void:
	_add_flat_roof_box(st, roof_center, dims, wall_col, roof_col)
	if dims.y >= 0.9:
		_add_box(st, Vector3(roof_center.x, roof_center.y + dims.y * 0.52, roof_center.z), Vector3(dims.x + 0.10, minf(0.45, dims.y * 0.36), dims.z + 0.10), glass_col)


static func _add_helipad_pad(
	st: SurfaceTool,
	center_xz: Vector2,
	radius: float,
	y: float,
	is_abandoned: bool = false
) -> void:
	var pad_col := _abandoned_tint(Color(0.24, 0.26, 0.30), is_abandoned, 0.20)
	var ring_col := _abandoned_tint(Color(0.92, 0.78, 0.24), is_abandoned, 0.35)
	var r := maxf(0.9, radius)
	_add_disc_xz(st, center_xz, r, y, pad_col, 18)
	_add_disc_xz(st, center_xz, r * 0.84, y + 0.008, ring_col, 18)
	_add_disc_xz(st, center_xz, r * 0.72, y + 0.016, pad_col, 18)
	var bar_h := r * 0.85
	var bar_w := maxf(0.14, r * 0.16)
	var span := r * 0.52
	_add_flat_quad(st, Vector2(center_xz.x - span * 0.5, center_xz.y), Vector2(bar_w, bar_h), y + 0.024, ring_col)
	_add_flat_quad(st, Vector2(center_xz.x + span * 0.5, center_xz.y), Vector2(bar_w, bar_h), y + 0.024, ring_col)
	_add_flat_quad(st, center_xz, Vector2(span, bar_w), y + 0.024, ring_col)


static func _add_urban_plaza(
	st: SurfaceTool,
	center_xz: Vector2,
	size_xz: Vector2,
	y: float,
	is_abandoned: bool = false
) -> void:
	var stone_col := _abandoned_tint(Color(0.80, 0.79, 0.75), is_abandoned, 0.22)
	var accent_col := _abandoned_tint(Color(0.68, 0.69, 0.71), is_abandoned, 0.22)
	var planter_col := _abandoned_tint(Color(0.62, 0.61, 0.58), is_abandoned, 0.20)
	var turf_col := Color(0.36, 0.35, 0.21) if is_abandoned else Color(0.30, 0.56, 0.24)
	_add_flat_quad(st, center_xz, size_xz, y, stone_col)
	if size_xz.x >= 3.2 and size_xz.y >= 1.6:
		_add_flat_quad(st, center_xz, Vector2(size_xz.x * 0.52, size_xz.y * 0.62), y + 0.005, accent_col)
		var p_w := clampf(size_xz.x * 0.18, 0.8, 2.2)
		var p_d := clampf(size_xz.y * 0.44, 0.55, 1.15)
		for side: float in [-1.0, 1.0]:
			var px := center_xz.x + side * (size_xz.x * 0.36)
			_add_box(st, Vector3(px, y + 0.14, center_xz.y), Vector3(p_w, 0.28, p_d), planter_col)
			_add_flat_quad(st, Vector2(px, center_xz.y), Vector2(p_w - 0.18, p_d - 0.18), y + 0.29, turf_col)


static func _add_rooftop_crown(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	wall_col: Color,
	accent_col: Color,
	with_spire: bool = true,
	spire_h: float = 2.6
) -> void:
	_add_flat_roof_box(st, base_center, dims, wall_col, accent_col)
	_add_box(st, Vector3(base_center.x, base_center.y + dims.y - 0.18, base_center.z), Vector3(dims.x + 0.16, 0.24, dims.z + 0.16), accent_col)
	if with_spire:
		var top_y := base_center.y + dims.y
		var cone_r := minf(dims.x, dims.z) * 0.26
		_add_cone(st, Vector3(base_center.x, top_y, base_center.z), cone_r, spire_h * 0.48, accent_col.lightened(0.08), 8)
		_add_cylinder(st, Vector3(base_center.x, top_y + spire_h * 0.38, base_center.z), maxf(0.08, cone_r * 0.18), spire_h * 0.62, wall_col.lightened(0.10), accent_col.lightened(0.15), 8)


static func _add_parking_row(
	st: SurfaceTool,
	row_center: Vector2,
	row_width: float,
	stall_depth: float,
	rng: RandomNumberGenerator,
	car_chance: float
) -> void:
	var stripe_col := Color(0.88, 0.88, 0.86)
	var stall_spacing := 1.45
	var num_stalls := int(row_width / stall_spacing)
	if num_stalls < 1:
		return
	var start_x := row_center.x - (float(num_stalls - 1) * stall_spacing) * 0.5
	for i in range(num_stalls):
		var sx := start_x + float(i) * stall_spacing
		_add_flat_quad(st, Vector2(sx, row_center.y), Vector2(0.11, stall_depth), 0.023, stripe_col)
		if rng.randf() < car_chance:
			var car_col: Color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
			_add_box(st, Vector3(sx, 0.28, row_center.y), Vector3(0.85, 0.48, minf(1.5, stall_depth * 0.95)), car_col)


static func _add_sawtooth_roof(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	col: Color,
	bays: int,
	is_abandoned: bool = false
) -> void:
	var count := maxi(2, bays)
	var bay_w := dims.x / float(count)
	var start_x := base_center.x - dims.x * 0.5
	var hd := dims.z * 0.5
	var y0 := base_center.y
	var y1 := base_center.y + dims.y
	var cz := base_center.z

	var slope_col := col
	var gable_col := col.darkened(0.12)
	var glass_col := Color(0.16, 0.18, 0.20) if is_abandoned else Color(0.56, 0.74, 0.86)

	for i in range(count):
		var x0 := start_x + float(i) * bay_w
		var x1 := x0 + bay_w
		var fl := Vector3(x0, y0, cz - hd)
		var fr := Vector3(x1, y0, cz - hd)
		var br := Vector3(x1, y0, cz + hd)
		var bl := Vector3(x0, y0, cz + hd)
		var r_front := Vector3(x1, y1, cz - hd)
		var r_back := Vector3(x1, y1, cz + hd)

		_add_quad_3d(st, fl, r_front, r_back, bl, slope_col)
		_add_quad_3d(st, br, r_back, r_front, fr, glass_col)
		_add_tri_3d(st, fr, r_front, fl, gable_col)
		_add_tri_3d(st, bl, r_back, br, gable_col)


static func _find_interior_focal_point(poly: PackedVector2Array, min_pt: Vector2, max_pt: Vector2) -> Vector2:
	var best_pt := ZoneManager.compute_polygon_centroid(poly)
	var best_dist := _distance_to_polygon_edges(best_pt, poly) if Geometry2D.is_point_in_polygon(best_pt, poly) else -1.0

	var steps := 7
	for ix in range(1, steps):
		for iz in range(1, steps):
			var sample := Vector2(
				lerpf(min_pt.x, max_pt.x, float(ix) / float(steps)),
				lerpf(min_pt.y, max_pt.y, float(iz) / float(steps))
			)
			if Geometry2D.is_point_in_polygon(sample, poly):
				var d := _distance_to_polygon_edges(sample, poly)
				if d > best_dist:
					best_dist = d
					best_pt = sample
	return best_pt


static func _distance_to_polygon_edges(pt: Vector2, poly: PackedVector2Array) -> float:
	var min_d := INF
	var n := poly.size()
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var d := Geometry2D.get_closest_point_to_segment(pt, a, b).distance_to(pt)
		if d < min_d:
			min_d = d
	return min_d


# --- LOW-LEVEL GEOMETRY PRIMITIVES (CLOCKWISE WINDING FOR GODOT 4) ---

static func _add_triangulated_poly_xz(st: SurfaceTool, poly: PackedVector2Array, y: float, col: Color) -> void:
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


static func _add_polygon_perimeter_fence(
	st: SurfaceTool,
	poly: PackedVector2Array,
	height: float,
	thickness: float,
	col: Color,
	skip_street_front: bool
) -> void:
	var cw := poly.duplicate()
	if not Geometry2D.is_polygon_clockwise(cw):
		cw.reverse()
	var n := cw.size()
	for i in range(n):
		var p0 := cw[i]
		var p1 := cw[(i + 1) % n]
		if skip_street_front and p0.y < -1.0 and p1.y < -1.0 and absf(p0.y - p1.y) < 0.8:
			continue
		var edge := p1 - p0
		var edge_len := edge.length()
		if edge_len < 0.25:
			continue
		var dir := edge / edge_len
		var inward := Vector2(-dir.y, dir.x)
		var mid := (p0 + p1) * 0.5 + inward * (thickness * 0.5 + 0.06)
		_add_oriented_box_xz(st, mid, dir, inward, edge_len, height, thickness, col)


static func _add_flat_roof_box(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	wall_col: Color,
	roof_col: Color
) -> void:
	_add_box(st, base_center + Vector3(0.0, dims.y * 0.5, 0.0), dims, wall_col)
	var rim := 0.24
	var top_y := base_center.y + dims.y
	_add_flat_quad(
		st,
		Vector2(base_center.x, base_center.z),
		Vector2(maxf(0.2, dims.x - rim * 2.0), maxf(0.2, dims.z - rim * 2.0)),
		top_y + 0.02,
		roof_col
	)


static func _add_hvac_units(
	st: SurfaceTool,
	roof_center: Vector3,
	roof_size: Vector2,
	rng: RandomNumberGenerator,
	count: int
) -> void:
	var hvac_col := Color(0.68, 0.70, 0.72)
	var margin_x := minf(1.0, roof_size.x * 0.25)
	var margin_z := minf(1.0, roof_size.y * 0.25)
	var rx := maxf(0.2, roof_size.x * 0.5 - margin_x)
	var rz := maxf(0.2, roof_size.y * 0.5 - margin_z)
	for _i in range(count):
		var ux := roof_center.x + rng.randf_range(-rx, rx)
		var uz := roof_center.z + rng.randf_range(-rz, rz)
		var uw := rng.randf_range(0.55, 0.95)
		var ud := rng.randf_range(0.55, 0.95)
		var uh := rng.randf_range(0.32, 0.52)
		_add_box(st, Vector3(ux, roof_center.y + uh * 0.5, uz), Vector3(uw, uh, ud), hvac_col)


static func _add_gable_roof(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	col: Color,
	ridge_along_x: bool
) -> void:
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


static func _add_hip_roof(
	st: SurfaceTool,
	base_center: Vector3,
	dims: Vector3,
	col: Color
) -> void:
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


static func _add_cylinder(
	st: SurfaceTool,
	base_center: Vector3,
	radius: float,
	height: float,
	side_col: Color,
	top_col: Color,
	sides: int
) -> void:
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
		_add_tri_3d(st, c3, p0, p1, col)


static func _add_oriented_flat_quad_xz(
	st: SurfaceTool,
	center: Vector2,
	dir: Vector2,
	perp: Vector2,
	length: float,
	width: float,
	y: float,
	col: Color
) -> void:
	var hl := length * 0.5
	var hw := width * 0.5
	var p00 := Vector3((center - dir * hl - perp * hw).x, y, (center - dir * hl - perp * hw).y)
	var p10 := Vector3((center + dir * hl - perp * hw).x, y, (center + dir * hl - perp * hw).y)
	var p11 := Vector3((center + dir * hl + perp * hw).x, y, (center + dir * hl + perp * hw).y)
	var p01 := Vector3((center - dir * hl + perp * hw).x, y, (center - dir * hl + perp * hw).y)
	_add_quad_3d(st, p00, p10, p11, p01, col)


static func _add_oriented_box_xz(
	st: SurfaceTool,
	center: Vector2,
	dir: Vector2,
	perp: Vector2,
	length: float,
	height: float,
	width: float,
	col: Color
) -> void:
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

	_add_quad_3d(st, t01, t00, t10, t11, col.lightened(0.06))
	_add_quad_3d(st, b10, t10, t00, b00, col)
	_add_quad_3d(st, b01, t01, t11, b11, col.darkened(0.06))
	_add_quad_3d(st, b00, t00, t01, b01, col.darkened(0.03))
	_add_quad_3d(st, b11, t11, t10, b10, col.darkened(0.09))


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


# --- PHASE 1 ARCH-MESH-BUILDER HELPERS (MULTI-SURFACE OPAQUE + GLASS + CURTAIN WALL) ---

static func _mb_polygon_perimeter_fence(
	mb: ArchMeshBuilder,
	poly: PackedVector2Array,
	height: float,
	thickness: float,
	col: Color,
	skip_street_front: bool
) -> void:
	var cw := poly.duplicate()
	if not Geometry2D.is_polygon_clockwise(cw):
		cw.reverse()
	var n := cw.size()
	for i in range(n):
		var p0 := cw[i]
		var p1 := cw[(i + 1) % n]
		if skip_street_front and p0.y < -1.0 and p1.y < -1.0 and absf(p0.y - p1.y) < 0.8:
			continue
		var edge := p1 - p0
		var edge_len := edge.length()
		if edge_len < 0.25:
			continue
		var dir := edge / edge_len
		var inward := Vector2(-dir.y, dir.x)
		var mid := (p0 + p1) * 0.5 + inward * (thickness * 0.5 + 0.06)
		mb.add_oriented_box_xz(mid, dir, inward, edge_len, height, thickness, col, 0.08)


static func _mb_parked_car(mb: ArchMeshBuilder, center_xz: Vector2, length_z: float, width_x: float, col: Color, along_z: bool = true) -> void:
	var bx := width_x if along_z else length_z
	var bz := length_z if along_z else width_x
	var wheel_col := Color(0.18, 0.19, 0.21)
	var glass_col := Color(0.24, 0.38, 0.50)
	mb.add_box(Vector3(center_xz.x, 0.12, center_xz.y), Vector3(bx * 0.94, 0.16, bz * 0.92), wheel_col, 0.06)
	mb.add_box(Vector3(center_xz.x, 0.27, center_xz.y), Vector3(bx, 0.24, bz), col, 0.06)
	var cab_x := bx * (0.82 if along_z else 0.52)
	var cab_z := bz * (0.52 if along_z else 0.82)
	mb.add_box(Vector3(center_xz.x, 0.47, center_xz.y), Vector3(cab_x, 0.20, cab_z), glass_col, 0.04, ArchMeshBuilder.SurfaceKind.GLASS)
	mb.add_box(Vector3(center_xz.x, 0.58, center_xz.y), Vector3(cab_x * 0.92, 0.05, cab_z * 0.92), col.lightened(0.06))


static func _mb_parking_row(
	mb: ArchMeshBuilder,
	row_center: Vector2,
	row_width: float,
	stall_depth: float,
	rng: RandomNumberGenerator,
	car_chance: float
) -> void:
	var stripe_col := Color(0.90, 0.90, 0.88)
	var stall_spacing := 1.48
	var num_stalls := int(row_width / stall_spacing)
	if num_stalls < 1:
		return
	var start_x := row_center.x - (float(num_stalls - 1) * stall_spacing) * 0.5
	for i in range(num_stalls):
		var sx := start_x + float(i) * stall_spacing
		mb.add_flat_quad(Vector2(sx, row_center.y), Vector2(0.11, stall_depth), 0.024, stripe_col)
		if rng.randf() < car_chance:
			var car_col: Color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
			_mb_parked_car(mb, Vector2(sx, row_center.y), minf(1.52, stall_depth * 0.95), 0.84, car_col, true)


static func _mb_swimming_pool(mb: ArchMeshBuilder, center_xz: Vector2, pool_size: Vector2, is_abandoned: bool = false) -> void:
	var deck_col := _abandoned_tint(Color(0.86, 0.84, 0.78), is_abandoned, 0.24)
	var coping_col := _abandoned_tint(Color(0.95, 0.95, 0.93), is_abandoned, 0.26)
	var water_col := Color(0.26, 0.34, 0.22) if is_abandoned else Color(0.24, 0.74, 0.90)

	mb.add_flat_quad(center_xz, pool_size + Vector2(0.85, 0.85), 0.021, deck_col)
	mb.add_flat_quad(center_xz, pool_size + Vector2(0.24, 0.24), 0.026, coping_col)
	mb.add_flat_quad(
		center_xz,
		pool_size,
		0.032,
		water_col,
		ArchMeshBuilder.SurfaceKind.OPAQUE if is_abandoned else ArchMeshBuilder.SurfaceKind.GLASS
	)


static func _mb_urban_plaza(mb: ArchMeshBuilder, center_xz: Vector2, size_xz: Vector2, y: float, is_abandoned: bool = false) -> void:
	var stone_col := _abandoned_tint(Color(0.83, 0.82, 0.78), is_abandoned, 0.22)
	var accent_col := _abandoned_tint(Color(0.73, 0.74, 0.76), is_abandoned, 0.22)
	var planter_col := _abandoned_tint(Color(0.68, 0.66, 0.62), is_abandoned, 0.20)
	var turf_col := Color(0.36, 0.35, 0.21) if is_abandoned else Color(0.38, 0.58, 0.24)
	mb.add_flat_quad(center_xz, size_xz, y, stone_col)
	if size_xz.x >= 3.2 and size_xz.y >= 1.6:
		mb.add_flat_quad(center_xz, Vector2(size_xz.x * 0.52, size_xz.y * 0.62), y + 0.006, accent_col)
		var p_w := clampf(size_xz.x * 0.18, 0.8, 2.2)
		var p_d := clampf(size_xz.y * 0.44, 0.55, 1.15)
		for side: float in [-1.0, 1.0]:
			var px := center_xz.x + side * (size_xz.x * 0.36)
			mb.add_box(Vector3(px, y + 0.14, center_xz.y), Vector3(p_w, 0.28, p_d), planter_col, 0.08)
			mb.add_flat_quad(Vector2(px, center_xz.y), Vector2(p_w - 0.18, p_d - 0.18), y + 0.29, turf_col)


static func _mb_hvac_units(mb: ArchMeshBuilder, roof_center: Vector3, roof_size: Vector2, rng: RandomNumberGenerator, count: int) -> void:
	var hvac_col := Color(0.74, 0.76, 0.78)
	var grille_col := Color(0.34, 0.37, 0.41)
	var margin_x := minf(1.0, roof_size.x * 0.25)
	var margin_z := minf(1.0, roof_size.y * 0.25)
	var rx := maxf(0.2, roof_size.x * 0.5 - margin_x)
	var rz := maxf(0.2, roof_size.y * 0.5 - margin_z)
	for _i in range(count):
		var ux := roof_center.x + rng.randf_range(-rx, rx)
		var uz := roof_center.z + rng.randf_range(-rz, rz)
		var uw := rng.randf_range(0.55, 0.92)
		var ud := rng.randf_range(0.55, 0.92)
		var uh := rng.randf_range(0.30, 0.48)
		mb.add_box(Vector3(ux, roof_center.y + uh * 0.5, uz), Vector3(uw, uh, ud), hvac_col, 0.08)
		mb.add_flat_quad(Vector2(ux, uz), Vector2(uw * 0.62, ud * 0.62), roof_center.y + uh + 0.015, grille_col)


static func _mb_rooftop_penthouse(
	mb: ArchMeshBuilder,
	roof_center: Vector3,
	dims: Vector3,
	wall_col: Color,
	roof_col: Color,
	glass_col: Color
) -> void:
	mb.add_parapet_box(roof_center, dims, wall_col, roof_col, wall_col.lightened(0.06), 0.18, 0.16, 0.08)
	if dims.y >= 0.85 and dims.x >= 1.4 and dims.z >= 1.2:
		mb.add_window_grid(roof_center, dims, 1, 1.35, 0.68, minf(0.56, dims.y * 0.44), 0.22, 0.22, glass_col, wall_col.lightened(0.08))


static func _mb_rooftop_crown(
	mb: ArchMeshBuilder,
	base_center: Vector3,
	dims: Vector3,
	wall_col: Color,
	accent_col: Color,
	glass_col: Color,
	with_spire: bool = true,
	spire_h: float = 2.8
) -> void:
	# Stepped executive crown with glossy curtain-wall glazing + white penthouse cap + spire
	var crown_floors := maxi(1, int(round(dims.y / 1.45)))
	mb.add_curtain_wall_tier(base_center, dims, glass_col, wall_col, crown_floors, 1.05, 0.26, 0, true)
	var top_y := base_center.y + dims.y + 0.24
	if with_spire:
		var plinth_w := dims.x * 0.56
		var plinth_d := dims.z * 0.56
		var plinth_h := maxf(0.65, spire_h * 0.24)
		mb.add_parapet_box(Vector3(base_center.x, top_y - 0.18, base_center.z), Vector3(plinth_w, plinth_h, plinth_d), wall_col.lightened(0.05), accent_col, wall_col.lightened(0.08), 0.14, 0.14, 0.06)
		var base_spire_y := top_y - 0.18 + plinth_h
		var cone_r := minf(plinth_w, plinth_d) * 0.34
		mb.add_cone(Vector3(base_center.x, base_spire_y, base_center.z), cone_r, spire_h * 0.34, wall_col.lightened(0.07), 8)
		mb.add_cylinder(Vector3(base_center.x, base_spire_y + spire_h * 0.22, base_center.z), maxf(0.07, cone_r * 0.18), spire_h * 0.68, wall_col.lightened(0.10), accent_col.lightened(0.15), 8)


static func _mb_helipad_pad(mb: ArchMeshBuilder, center_xz: Vector2, radius: float, y: float, is_abandoned: bool = false) -> void:
	var pad_col := _abandoned_tint(Color(0.26, 0.28, 0.32), is_abandoned, 0.20)
	var ring_col := _abandoned_tint(Color(0.93, 0.79, 0.25), is_abandoned, 0.35)
	var r := maxf(0.9, radius)
	mb.add_disc_xz(center_xz, r, y, pad_col, 18)
	mb.add_disc_xz(center_xz, r * 0.84, y + 0.008, ring_col, 18)
	mb.add_disc_xz(center_xz, r * 0.72, y + 0.016, pad_col, 18)
	var bar_h := r * 0.85
	var bar_w := maxf(0.14, r * 0.16)
	var span := r * 0.52
	mb.add_flat_quad(Vector2(center_xz.x - span * 0.5, center_xz.y), Vector2(bar_w, bar_h), y + 0.024, ring_col)
	mb.add_flat_quad(Vector2(center_xz.x + span * 0.5, center_xz.y), Vector2(bar_w, bar_h), y + 0.024, ring_col)
	mb.add_flat_quad(center_xz, Vector2(span, bar_w), y + 0.024, ring_col)


static func _mb_solar_panels(
	mb: ArchMeshBuilder,
	roof_center: Vector3,
	area_size: Vector2,
	rows: int,
	cols: int,
	is_abandoned: bool = false
) -> void:
	var panel_col := _abandoned_tint(Color(0.15, 0.30, 0.54), is_abandoned, 0.25)
	var frame_col := _abandoned_tint(Color(0.82, 0.85, 0.88), is_abandoned, 0.25)
	var r_count := maxi(1, rows)
	var c_count := maxi(1, cols)
	var step_x := area_size.x / float(c_count)
	var step_z := area_size.y / float(r_count)
	var pw := minf(1.35, step_x * 0.78)
	var pd := minf(1.85, step_z * 0.76)

	for r in range(r_count):
		var pz := roof_center.z - area_size.y * 0.5 + step_z * (float(r) + 0.5)
		for c in range(c_count):
			var px := roof_center.x - area_size.x * 0.5 + step_x * (float(c) + 0.5)
			mb.add_box(Vector3(px, roof_center.y + 0.08, pz), Vector3(pw + 0.08, 0.14, pd + 0.08), frame_col, 0.06)
			mb.add_flat_quad(
				Vector2(px, pz),
				Vector2(pw, pd),
				roof_center.y + 0.16,
				panel_col,
				ArchMeshBuilder.SurfaceKind.OPAQUE if is_abandoned else ArchMeshBuilder.SurfaceKind.GLASS
			)


static func _mb_sawtooth_roof(
	mb: ArchMeshBuilder,
	base_center: Vector3,
	dims: Vector3,
	col: Color,
	bays: int,
	is_abandoned: bool = false
) -> void:
	var count := maxi(2, bays)
	var bay_w := dims.x / float(count)
	var start_x := base_center.x - dims.x * 0.5
	var hd := dims.z * 0.5
	var y0 := base_center.y
	var y1 := base_center.y + dims.y
	var cz := base_center.z

	var slope_col := col
	var gable_col := col.darkened(0.12)
	var glass_col := Color(0.18, 0.20, 0.22) if is_abandoned else Color(0.42, 0.68, 0.86)
	var glass_kind := ArchMeshBuilder.SurfaceKind.OPAQUE if is_abandoned else ArchMeshBuilder.SurfaceKind.GLASS

	for i in range(count):
		var x0 := start_x + float(i) * bay_w
		var x1 := x0 + bay_w
		var fl := Vector3(x0, y0, cz - hd)
		var fr := Vector3(x1, y0, cz - hd)
		var br := Vector3(x1, y0, cz + hd)
		var bl := Vector3(x0, y0, cz + hd)
		var r_front := Vector3(x1, y1, cz - hd)
		var r_back := Vector3(x1, y1, cz + hd)

		mb.add_quad_outward(fl, r_front, r_back, bl, Vector3(-dims.y, bay_w, 0.0), slope_col.darkened(0.04), slope_col.lightened(0.04))
		mb.add_quad_outward(br, r_back, r_front, fr, Vector3(1.0, 0.0, 0.0), glass_col.darkened(0.06), glass_col.lightened(0.08), glass_kind)
		mb.add_tri_outward(fr, r_front, fl, Vector3(0.0, 0.0, -1.0), gable_col)
		mb.add_tri_outward(bl, r_back, br, Vector3(0.0, 0.0, 1.0), gable_col.darkened(0.04))

@tool
extends McpTestSuite


func suite_name() -> String:
	return "tiered_buildings"


func _make_rect_poly(sz: Vector2) -> PackedVector2Array:
	var hw := sz.x * 0.5
	var hd := sz.y * 0.5
	return PackedVector2Array([
		Vector2(-hw, -hd),
		Vector2(hw, -hd),
		Vector2(hw, hd),
		Vector2(-hw, hd),
	])


func test_residential_tier_heights_all_footprints() -> void:
	var min_by_tier := { 1: 1.8, 2: 3.8, 3: 6.5 }
	var max_by_tier := { 1: 3.6, 2: 5.5, 3: 10.5 }

	for tier: int in [1, 2, 3]:
		for mc: int in [1, 2]:
			var sz := Vector2(9.0 * float(mc), 11.0)
			var poly := _make_rect_poly(sz)
			for seed_idx in range(12):
				var rng := RandomNumberGenerator.new()
				rng.seed = 1000 + tier * 100 + mc * 37 + seed_idx * 7919
				var res := BuildingGenerator.generate_compound(
					ZoneManager.ZoneType.RESIDENTIAL, sz, mc, rng, poly, Vector2.ZERO, tier, false
				)
				var mesh: ArrayMesh = res["mesh"]
				assert_true(mesh != null and mesh.get_surface_count() > 0, "Res T%d %dx empty mesh" % [tier, mc])
				var aabb := mesh.get_aabb()
				var h := aabb.position.y + aabb.size.y
				assert_true(h >= float(min_by_tier[tier]), "Res T%d %dx seed %d too short: %.2fm" % [tier, mc, seed_idx, h])
				assert_true(h <= float(max_by_tier[tier]), "Res T%d %dx seed %d too tall: %.2fm" % [tier, mc, seed_idx, h])

				var rng_ab := RandomNumberGenerator.new()
				rng_ab.seed = 1000 + tier * 100 + mc * 37 + seed_idx * 7919
				var ab_res := BuildingGenerator.generate_compound(
					ZoneManager.ZoneType.RESIDENTIAL, sz, mc, rng_ab, poly, Vector2.ZERO, tier, true
				)
				assert_eq((ab_res["local_trees"] as Array).size(), 0, "Abandoned Res T%d %dx spawned trees" % [tier, mc])


func test_commercial_tier_heights_all_footprints() -> void:
	var min_by_tier := { 1: 2.0, 2: 4.5, 3: 8.5, 4: 15.5 }
	var max_by_tier := { 1: 4.0, 2: 6.8, 3: 15.0, 4: 28.0 }

	for tier: int in [1, 2, 3, 4]:
		for mc: int in [1, 2, 3]:
			var sz := Vector2(12.0 * float(mc), 14.0)
			var poly := _make_rect_poly(sz)
			for seed_idx in range(12):
				var rng := RandomNumberGenerator.new()
				rng.seed = 2000 + tier * 100 + mc * 41 + seed_idx * 7919
				var res := BuildingGenerator.generate_compound(
					ZoneManager.ZoneType.COMMERCIAL, sz, mc, rng, poly, Vector2.ZERO, tier, false
				)
				var mesh: ArrayMesh = res["mesh"]
				assert_true(mesh != null and mesh.get_surface_count() > 0, "Com T%d %dx empty mesh" % [tier, mc])
				var aabb := mesh.get_aabb()
				var h := aabb.position.y + aabb.size.y
				assert_true(h >= float(min_by_tier[tier]), "Com T%d %dx seed %d too short: %.2fm" % [tier, mc, seed_idx, h])
				assert_true(h <= float(max_by_tier[tier]), "Com T%d %dx seed %d too tall: %.2fm" % [tier, mc, seed_idx, h])

				var rng_ab := RandomNumberGenerator.new()
				rng_ab.seed = 2000 + tier * 100 + mc * 41 + seed_idx * 7919
				var ab_res := BuildingGenerator.generate_compound(
					ZoneManager.ZoneType.COMMERCIAL, sz, mc, rng_ab, poly, Vector2.ZERO, tier, true
				)
				assert_eq((ab_res["local_trees"] as Array).size(), 0, "Abandoned Com T%d %dx spawned trees" % [tier, mc])


func test_industrial_grade_meshes_and_clean_evolution() -> void:
	var min_by_grade := { 1: 2.5, 2: 3.0, 3: 4.2 }

	for grade: int in [1, 2, 3]:
		for mc: int in [1, 2]:
			var sz := Vector2(18.0 * float(mc), 20.0)
			var poly := _make_rect_poly(sz)
			for seed_idx in range(12):
				var rng := RandomNumberGenerator.new()
				rng.seed = 3000 + grade * 100 + mc * 43 + seed_idx * 7919
				var res := BuildingGenerator.generate_compound(
					ZoneManager.ZoneType.INDUSTRIAL, sz, mc, rng, poly, Vector2.ZERO, grade, false
				)
				var mesh: ArrayMesh = res["mesh"]
				assert_true(mesh != null and mesh.get_surface_count() > 0, "Ind G%d %dx empty mesh" % [grade, mc])
				var aabb := mesh.get_aabb()
				var h := aabb.position.y + aabb.size.y
				assert_true(h >= float(min_by_grade[grade]), "Ind G%d %dx seed %d too short: %.2fm" % [grade, mc, seed_idx, h])
				if grade == 3:
					var expected_trees := 4 if mc >= 2 else 2
					assert_eq((res["local_trees"] as Array).size(), expected_trees, "Ind G3 %dx expected %d trees" % [mc, expected_trees])


func test_small_irregular_lots_stability() -> void:
	for z_type: ZoneManager.ZoneType in [
		ZoneManager.ZoneType.RESIDENTIAL,
		ZoneManager.ZoneType.COMMERCIAL,
		ZoneManager.ZoneType.INDUSTRIAL,
	]:
		for tier in range(1, 5):
			var rng := RandomNumberGenerator.new()
			rng.seed = 42 + int(z_type) * 10 + tier
			var res := BuildingGenerator.generate_compound(
				z_type, Vector2(4.2, 4.5), 1, rng, PackedVector2Array(), Vector2.ZERO, tier, false
			)
			var mesh: ArrayMesh = res["mesh"]
			assert_true(mesh != null and mesh.get_surface_count() > 0, "Small lot failed for zone %d tier %d" % [int(z_type), tier])
			var aabb := mesh.get_aabb()
			assert_false(is_nan(aabb.size.x) or is_nan(aabb.size.y) or is_nan(aabb.size.z), "NaN AABB on small lot")


func test_economy_tiered_stats_monotonicity() -> void:
	var econ := EconomyManager.new()
	track(econ)

	for z_type: ZoneManager.ZoneType in [
		ZoneManager.ZoneType.RESIDENTIAL,
		ZoneManager.ZoneType.COMMERCIAL,
		ZoneManager.ZoneType.INDUSTRIAL,
	]:
		var max_t := 4 if z_type == ZoneManager.ZoneType.COMMERCIAL else 3
		var max_m := 3 if z_type == ZoneManager.ZoneType.COMMERCIAL else 2
		for m in range(1, max_m + 1):
			var prev_tax := -1.0
			for t in range(1, max_t + 1):
				var st := econ.get_building_stats(z_type, m, t)
				var tax := float(st["base_tax"])
				assert_true(tax > prev_tax, "Tax must rise with tier: zone=%d m=%d t=%d (%.1f <= %.1f)" % [int(z_type), m, t, tax, prev_tax])
				prev_tax = tax
		for t in range(1, max_t + 1):
			var prev_tax := -1.0
			for m in range(1, max_m + 1):
				var st := econ.get_building_stats(z_type, m, t)
				var tax := float(st["base_tax"])
				assert_true(tax > prev_tax, "Tax must rise with merge: zone=%d t=%d m=%d (%.1f <= %.1f)" % [int(z_type), t, m, tax, prev_tax])
				prev_tax = tax

	# Verify abandoned buildings yield zero stats
	var b := BuildingManager.BuildingInstance.new(1, ZoneManager.ZoneType.COMMERCIAL, [1], Vector2.ZERO, Vector2(12, 14), 1, 123, null, 3)
	var active_st := econ.get_building_economy_stats(b)
	assert_eq(int(active_st["jobs"]), 15, "Com T3 1x expected 15 jobs")
	assert_eq(int(active_st["com_cap"]), 24, "Com T3 1x expected 24 com_cap")
	b.is_abandoned = true
	var ab_st := econ.get_building_economy_stats(b)
	assert_eq(int(ab_st["jobs"]), 0, "Abandoned building should yield 0 jobs")
	assert_eq(float(ab_st["base_tax"]), 0.0, "Abandoned building should yield 0 tax")

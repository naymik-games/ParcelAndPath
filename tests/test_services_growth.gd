@tool
extends McpTestSuite


func suite_name() -> String:
	return "services_growth"


func test_catalog_specs_and_radii() -> void:
	BuildingCatalog.ensure_initialized()
	var all_specs := BuildingCatalog.get_all_specs()
	assert_eq(all_specs.size(), 14, "Expected 14 service specs")

	var wt := BuildingCatalog.get_spec(&"water_tower")
	assert_true(wt != null, "water_tower spec missing")
	assert_eq(wt.capacity, 400)
	assert_eq(wt.coverage_radius, 75.0)
	assert_eq(wt.build_cost, 350)
	assert_eq(wt.upkeep, 18)
	assert_false(wt.is_upgradable(), "Water Tower should not be upgradable")

	var wtp := BuildingCatalog.get_spec(&"water_treatment_plant")
	assert_true(wtp != null, "water_treatment_plant spec missing")
	assert_eq(wtp.capacity, 2400)
	assert_eq(wtp.coverage_radius, 0.0)
	assert_eq(wtp.build_cost, 1800)
	assert_eq(wtp.upkeep, 85)
	assert_eq(wtp.jobs_provided, 24)
	assert_false(wtp.requires_coast)

	var wind := BuildingCatalog.get_spec(&"wind_turbine")
	assert_true(wind != null, "wind_turbine spec missing")
	assert_eq(wind.service_domain, BuildingSpec.ServiceDomain.POWER)
	assert_eq(wind.capacity, 260)
	assert_eq(wind.coverage_radius, 0.0)
	assert_eq(wind.build_cost, 450)
	assert_eq(wind.upkeep, 22)
	assert_eq(wind.pollution, 0.0)

	var pp := BuildingCatalog.get_spec(&"power_plant")
	assert_true(pp != null, "power_plant spec missing")
	assert_eq(pp.capacity, 1000)
	assert_eq(pp.coverage_radius, 0.0)
	assert_eq(pp.build_cost, 1200)
	assert_eq(pp.upkeep, 65)
	assert_eq(pp.jobs_provided, 16)

	var lib := BuildingCatalog.get_spec(&"library")
	assert_eq(lib.capacity, 350)
	assert_eq(lib.coverage_radius, 85.0)
	assert_false(lib.is_upgradable(), "Library should stay unchanged")

	var fire := BuildingCatalog.get_spec(&"fire_station")
	assert_eq(fire.capacity, 550)
	assert_eq(fire.coverage_radius, 85.0)
	assert_eq(fire.get_max_level(), 3)
	assert_eq(int(fire.get_level_stats(2)["capacity"]), 1150)
	assert_eq(int(fire.get_level_stats(3)["capacity"]), 2000)
	assert_eq(fire.get_cumulative_cost(3), 650 + 800 + 1350)

	var police := BuildingCatalog.get_spec(&"police_station")
	assert_eq(police.capacity, 550)
	assert_eq(police.coverage_radius, 85.0)
	assert_eq(police.get_max_level(), 3)

	var school := BuildingCatalog.get_spec(&"school")
	assert_eq(school.capacity, 650)
	assert_eq(school.coverage_radius, 90.0)
	assert_eq(school.get_max_level(), 3)
	assert_eq(int(school.get_level_stats(3)["capacity"]), 2300)

	var hosp := BuildingCatalog.get_spec(&"hospital")
	assert_eq(hosp.capacity, 850)
	assert_eq(hosp.coverage_radius, 110.0)
	assert_eq(hosp.get_max_level(), 3)
	assert_eq(int(hosp.get_level_stats(3)["capacity"]), 3100)


func test_procedural_meshes_all_levels() -> void:
	var wtp_res := ServiceBuildingGenerator.generate_service_building(
		ServiceBuildingGenerator.ServiceType.WATER_TREATMENT_PLANT,
		Vector2(24.0, 18.0),
		1
	)
	var wtp_mesh: ArrayMesh = wtp_res["mesh"]
	assert_true(wtp_mesh != null and wtp_mesh.get_surface_count() > 0, "Water Treatment Plant mesh invalid")

	var upgradables := [
		{ "type": ServiceBuildingGenerator.ServiceType.FIRE_STATION, "size": Vector2(16.0, 14.0) },
		{ "type": ServiceBuildingGenerator.ServiceType.POLICE_STATION, "size": Vector2(16.0, 14.0) },
		{ "type": ServiceBuildingGenerator.ServiceType.SCHOOL, "size": Vector2(22.0, 18.0) },
		{ "type": ServiceBuildingGenerator.ServiceType.HOSPITAL, "size": Vector2(24.0, 18.0) },
	]
	for entry: Dictionary in upgradables:
		var stype: ServiceBuildingGenerator.ServiceType = entry["type"]
		var sz: Vector2 = entry["size"]
		var m1: ArrayMesh = ServiceBuildingGenerator.generate_service_building(stype, sz, 1)["mesh"]
		var m2: ArrayMesh = ServiceBuildingGenerator.generate_service_building(stype, sz, 2)["mesh"]
		var m3: ArrayMesh = ServiceBuildingGenerator.generate_service_building(stype, sz, 3)["mesh"]
		assert_true(m1.get_surface_count() > 0 and m2.get_surface_count() > 0 and m3.get_surface_count() > 0)
		var h1 := m1.get_aabb().size.y
		var h2 := m2.get_aabb().size.y
		var h3 := m3.get_aabb().size.y
		assert_true(h2 > h1, "Expected Lv.2 taller than Lv.1 (%f vs %f)" % [h2, h1])
		assert_true(h3 > h2, "Expected Lv.3 taller than Lv.2 (%f vs %f)" % [h3, h2])


func test_service_upgrades_and_refunds() -> void:
	var sbm := ServiceBuildingManager.new()
	track(sbm)
	var econ := EconomyManager.new()
	track(econ)
	econ.service_manager = sbm
	econ.difficulty = EconomyManager.Difficulty.CASUAL

	var poly := PackedVector2Array([
		Vector2(-8, -7), Vector2(8, -7), Vector2(8, 7), Vector2(-8, 7)
	])
	var srv := sbm.spawn_saved_service(1, &"fire_station", Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2(16, 14), poly, 1, 1)
	assert_true(srv != null)
	assert_eq(srv.upgrade_level, 1)
	assert_eq(srv.capacity, 550)
	assert_eq(srv.coverage_radius, 85.0)
	assert_eq(econ.get_service_upgrade_cost(srv), 800)
	assert_eq(econ.get_service_instance_refund(srv), 325) # 50% of 650

	assert_true(sbm.upgrade_service(srv.id))
	assert_eq(srv.upgrade_level, 2)
	assert_eq(srv.get_display_name(), "Firehouse Annex")
	assert_eq(srv.capacity, 1150)
	assert_eq(srv.upkeep, 70)
	assert_eq(srv.jobs_provided, 30)
	assert_eq(srv.coverage_radius, 85.0, "Coverage radius must not change on upgrade")
	assert_eq(econ.get_service_upgrade_cost(srv), 1350)
	assert_eq(econ.get_service_instance_refund(srv), 725) # 50% of (650 + 800)

	assert_true(sbm.upgrade_service(srv.id))
	assert_eq(srv.upgrade_level, 3)
	assert_eq(srv.get_display_name(), "Fire Headquarters")
	assert_eq(srv.capacity, 2000)
	assert_false(sbm.can_upgrade_service(srv.id))

	# Expert refund is 25% of cumulative 2800 = 700
	econ.difficulty = EconomyManager.Difficulty.EXPERT
	assert_eq(econ.get_service_instance_refund(srv), 700)

	# Sandbox upgrade cost & refund are 0
	econ.difficulty = EconomyManager.Difficulty.SANDBOX
	var srv2 := sbm.spawn_saved_service(2, &"hospital", Vector2(40, 0), Vector2.RIGHT, Vector2.DOWN, Vector2(24, 18), poly, 1, 1)
	assert_eq(econ.get_service_upgrade_cost(srv2), 0)
	assert_eq(econ.get_service_instance_refund(srv2), 0)


func test_water_treatment_plant_shared_pool() -> void:
	var rn := RoadNetwork.new()
	track(rn)
	var zm := ZoneManager.new()
	track(zm)
	var bm := BuildingManager.new()
	track(bm)
	var sbm := ServiceBuildingManager.new()
	track(sbm)
	var econ := EconomyManager.new()
	track(econ)
	econ.road_network = rn
	econ.zone_manager = zm
	econ.building_manager = bm
	econ.service_manager = sbm
	econ.difficulty = EconomyManager.Difficulty.CASUAL

	# Single connected road segment (island 0) from (-80, 0) to (100, 0)
	rn.nodes[1] = RoadNetwork.RoadNode.new(1, Vector2(-80, 0))
	rn.nodes[2] = RoadNetwork.RoadNode.new(2, Vector2(100, 0))
	rn.segments[1] = RoadNetwork.RoadSegment.new(1, 1, 2, 4.4, RoadNetwork.RoadTier.TWO_LANE)
	rn.nodes[1].connected_segments.append(1)
	rn.nodes[2].connected_segments.append(1)
	rn._islands_dirty = true
	var isl := rn.get_segment_island(1)
	assert_ne(isl, -1)

	# Place 1 Water Tower at (0, 10) covering 75m (400 local cap)
	var wt_poly := PackedVector2Array([Vector2(-5, 5), Vector2(5, 5), Vector2(5, 15), Vector2(-5, 15)])
	var tower := sbm.spawn_saved_service(1, &"water_tower", Vector2(0, 10), Vector2.RIGHT, Vector2.DOWN, Vector2(10, 10), wt_poly, 1, 1)
	assert_true(tower != null)

	# Spawn 15 Tier 3 Residential buildings (32 load each = 480 total load > 400 local cap) inside tower radius
	for i in range(15):
		var bx := -30.0 + float(i) * 4.0
		var b_poly := PackedVector2Array([Vector2(bx - 1, 5), Vector2(bx + 1, 5), Vector2(bx + 1, 15), Vector2(bx - 1, 15)])
		var p := ZoneManager.Parcel.new(i + 1, ZoneManager.ZoneType.RESIDENTIAL, ZoneManager.AnchorMode.ROAD_FRONTAGE, Vector2(bx, 10), Vector2.RIGHT, Vector2.DOWN, Vector2(2, 10), b_poly, 1)
		p.building_id = i + 1
		zm.parcels[p.id] = p
		var b := BuildingManager.BuildingInstance.new(i + 1, ZoneManager.ZoneType.RESIDENTIAL, [p.id], Vector2(bx, 10), Vector2(2, 10), 2, 1, null)
		b.tier_level = 3
		b.polygon = b_poly
		bm.buildings[b.id] = b

	# Also add a Power Plant so suitability tests isolate Water
	var pp_poly := PackedVector2Array([Vector2(-75, 5), Vector2(-55, 5), Vector2(-55, 25), Vector2(-75, 25)])
	sbm.spawn_saved_service(2, &"power_plant", Vector2(-65, 15), Vector2.RIGHT, Vector2.DOWN, Vector2(26, 22), pp_poly, 1, 1)

	# Empty parcel inside Water Tower range (x = 20, y = 10)
	var in_range_poly := PackedVector2Array([Vector2(18, 5), Vector2(22, 5), Vector2(22, 15), Vector2(18, 15)])
	var p_in := ZoneManager.Parcel.new(100, ZoneManager.ZoneType.RESIDENTIAL, ZoneManager.AnchorMode.ROAD_FRONTAGE, Vector2(20, 10), Vector2.RIGHT, Vector2.DOWN, Vector2(4, 10), in_range_poly, 1)
	zm.parcels[100] = p_in

	# Empty parcel OUTSIDE Water Tower range (x = 95, y = 10 — 95m away from tower at x=0)
	var out_range_poly := PackedVector2Array([Vector2(93, 5), Vector2(97, 5), Vector2(97, 15), Vector2(93, 15)])
	var p_out := ZoneManager.Parcel.new(101, ZoneManager.ZoneType.RESIDENTIAL, ZoneManager.AnchorMode.ROAD_FRONTAGE, Vector2(95, 10), Vector2.RIGHT, Vector2.DOWN, Vector2(4, 10), out_range_poly, 1)
	zm.parcels[101] = p_out

	# Before Treatment Plant: tower caps at 12 * 32 = 384 (remaining 16 < 32), buildings 13..15 lack water
	econ.recalculate_service_loads()
	assert_eq(int(econ.service_used_capacity.get(tower.id, 0)), 384)
	assert_false(econ.has_building_water(bm.buildings[15]), "15th dense building should lack water before plant")

	# Add a Water Treatment Plant far away on the same road network (x = 90, y = 12)
	var wtp_poly := PackedVector2Array([Vector2(78, 3), Vector2(102, 3), Vector2(102, 21), Vector2(78, 21)])
	var plant := sbm.spawn_saved_service(3, &"water_treatment_plant", Vector2(90, 12), Vector2.RIGHT, Vector2.DOWN, Vector2(24, 18), wtp_poly, 1, 1)
	assert_true(plant != null)

	econ.recalculate_service_loads()
	# All 15 buildings (480 load) are now supplied through the 1 Water Tower (400 local + 80 from Treatment Plant pool)
	assert_true(econ.has_building_water(bm.buildings[15]), "15th building should be supplied via Treatment Plant pool")
	assert_eq(int(econ.service_used_capacity.get(tower.id, 0)), 480)
	assert_eq(econ.get_water_tower_local_used(tower), 400)
	assert_eq(int(econ.water_tower_plant_draw.get(tower.id, 0)), 80)
	assert_eq(int(econ.service_used_capacity.get(plant.id, 0)), 80)

	var pool := econ.get_water_pool_stats(isl)
	assert_eq(int(pool["capacity"]), 2400)
	assert_eq(int(pool["used"]), 80)
	assert_eq(int(pool["remaining"]), 2320)
	assert_eq(int(pool["tower_count"]), 1)

	# In-range parcel is now eligible with water!
	var eval_in := econ.evaluate_parcel_suitability(p_in)
	assert_true(bool(eval_in["has_water"]), "In-range parcel should receive water from tower + plant pool")

	# Out-of-range parcel RIGHT NEXT TO the Water Treatment Plant still needs a Water Tower (plant has 0m radius)!
	var eval_out := econ.evaluate_parcel_suitability(p_out)
	assert_false(bool(eval_out["has_water"]), "Water Treatment Plant has no local coverage radius; needs a Water Tower")
	assert_eq(String(eval_out["reason"]), "Needs Water")

	# Utilities funding at 50% scales pool capacity to 1200
	econ.set_department_funding(EconomyManager.DEPT_UTILITIES, 0.50)
	var pool_half := econ.get_water_pool_stats(isl)
	assert_eq(int(pool_half["capacity"]), 1200)


func test_water_treatment_icon_loads() -> void:
	var tex := UITheme.load_tool_icon("water_treatment_plant")
	assert_true(tex != null, "water_treatment.svg should load via UITheme")


func test_save_services_roundtrip_and_compat() -> void:
	var sbm := ServiceBuildingManager.new()
	track(sbm)
	var sm := SaveManager.new()
	track(sm)
	sm.service_manager = sbm

	var poly := PackedVector2Array([Vector2(-8, -7), Vector2(8, -7), Vector2(8, 7), Vector2(-8, 7)])
	var s_fire := sbm.spawn_saved_service(1, &"fire_station", Vector2(10, 10), Vector2.RIGHT, Vector2.DOWN, Vector2(16, 14), poly, 1, 1)
	assert_true(sbm.upgrade_service(s_fire.id))
	assert_true(sbm.upgrade_service(s_fire.id)) # Level 3
	sbm.spawn_saved_service(2, &"water_treatment_plant", Vector2(40, 10), Vector2.RIGHT, Vector2.DOWN, Vector2(24, 18), poly, 1, 1)

	var serialized: Dictionary = sm._serialize_services()
	var list: Array = serialized["services"]
	assert_eq(list.size(), 2)
	var fire_entry: Dictionary = list[0] if int(list[0]["id"]) == 1 else list[1]
	assert_eq(int(fire_entry["upgrade_level"]), 3)

	# Simulate legacy save entry without upgrade_level
	var legacy_data := {
		"next_service_id": 5,
		"services": [
			fire_entry,
			{
				"id": 3,
				"spec_id": "police_station",
				"center": [20.0, 20.0],
				"forward_dir": [1.0, 0.0],
				"outward_normal": [0.0, 1.0],
				"size": [16.0, 14.0],
				"polygon": [[-8.0, -7.0], [8.0, -7.0], [8.0, 7.0], [-8.0, 7.0]],
				"road_segment_id": 1,
			},
		],
	}
	sbm.clear_all()
	sm._deserialize_services(legacy_data)
	assert_eq(sbm.services.size(), 2)
	var restored_fire: ServiceBuildingManager.ServiceInstance = sbm.services[1]
	assert_eq(restored_fire.upgrade_level, 3)
	assert_eq(restored_fire.capacity, 2000)
	var restored_police: ServiceBuildingManager.ServiceInstance = sbm.services[3]
	assert_eq(restored_police.upgrade_level, 1, "Legacy save without upgrade_level should default to Level 1")
	assert_eq(restored_police.capacity, 550)

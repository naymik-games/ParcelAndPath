extends Node
class_name SaveManager

const SAVE_DIR := "user://saves/"
const LEGACY_SAVE_PATH := "user://city_save.json"
const SAVE_VERSION := 4

signal save_list_changed

@export var map_generator: MapGenerator
@export var road_network: RoadNetwork
@export var zone_manager: ZoneManager
@export var building_manager: BuildingManager
@export var service_manager: ServiceBuildingManager
@export var economy_manager: EconomyManager
@export var camera: Camera3D

var active_slot_id: String = ""
var active_city_name: String = "New City"


func _ready() -> void:
	BuildingCatalog.ensure_initialized()
	_ensure_save_dir()
	_migrate_legacy_save()
	_auto_resolve_references.call_deferred()


func _ensure_save_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func _migrate_legacy_save() -> void:
	if not FileAccess.file_exists(LEGACY_SAVE_PATH):
		return
	var target := SAVE_DIR + "city_1.json"
	if FileAccess.file_exists(target):
		return

	var f := FileAccess.open(LEGACY_SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()

	if typeof(parsed) != TYPE_DICTIONARY:
		return

	var data: Dictionary = parsed
	var econ: Dictionary = data.get("economy", {})
	var map_d: Dictionary = data.get("map", {})
	data["version"] = SAVE_VERSION
	data["meta"] = {
		"slot_id": "city_1",
		"city_name": "Starter City",
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"month": int(econ.get("month_count", 1)),
		"population": int(econ.get("population", 0)),
		"funds": int(econ.get("funds", 15000)),
		"seed": int(map_d.get("seed", 0)),
		"difficulty": int(econ.get("difficulty", int(EconomyManager.Difficulty.CASUAL))),
	}

	var out := FileAccess.open(target, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(data, "\t"))
		out.close()
		DirAccess.remove_absolute(LEGACY_SAVE_PATH)


func _auto_resolve_references() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	if map_generator == null:
		map_generator = root.find_child("MapGenerator", true, false) as MapGenerator
	if road_network == null:
		road_network = root.find_child("RoadNetwork", true, false) as RoadNetwork
	if zone_manager == null:
		zone_manager = root.find_child("ZoneManager", true, false) as ZoneManager
	if building_manager == null:
		building_manager = root.find_child("BuildingManager", true, false) as BuildingManager
	if service_manager == null:
		service_manager = root.find_child("ServiceBuildingManager", true, false) as ServiceBuildingManager
	if economy_manager == null:
		economy_manager = root.find_child("EconomyManager", true, false) as EconomyManager
	if camera == null:
		camera = get_viewport().get_camera_3d()


func start_new_city_session(city_name: String) -> void:
	var clean := city_name.strip_edges()
	active_city_name = clean if not clean.is_empty() else "New City"
	active_slot_id = ""


func has_any_saves() -> bool:
	return not get_save_list().is_empty()


func get_save_list() -> Array[Dictionary]:
	_ensure_save_dir()
	var results: Array[Dictionary] = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return results

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var slot_id := file_name.get_basename()
			var meta := _read_save_meta(slot_id)
			if not meta.is_empty():
				results.append(meta)
		file_name = dir.get_next()
	dir.list_dir_end()

	# Sort newest saves first
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("saved_at_unix", 0)) > int(b.get("saved_at_unix", 0))
	)
	return results


func _read_save_meta(slot_id: String) -> Dictionary:
	var path := SAVE_DIR + slot_id + ".json"
	if not FileAccess.file_exists(path):
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(parsed) != TYPE_DICTIONARY:
		return {}

	var data: Dictionary = parsed
	var econ: Dictionary = data.get("economy", {})
	var meta: Dictionary = data.get("meta", {}).duplicate()
	meta["slot_id"] = slot_id
	if not meta.has("city_name"):
		meta["city_name"] = slot_id.capitalize()
	if not meta.has("month"):
		meta["month"] = int(econ.get("month_count", 1))
	if not meta.has("population"):
		meta["population"] = int(econ.get("population", 0))
	if not meta.has("funds"):
		meta["funds"] = int(econ.get("funds", 0))
	if not meta.has("difficulty"):
		meta["difficulty"] = int(econ.get("difficulty", int(EconomyManager.Difficulty.CASUAL)))
	return meta


func save_city(custom_name: String = "", force_new_slot: bool = false) -> bool:
	if map_generator == null or road_network == null or zone_manager == null:
		return false

	_ensure_save_dir()

	var clean_name := custom_name.strip_edges()
	if not clean_name.is_empty():
		active_city_name = clean_name
	elif active_city_name.is_empty():
		active_city_name = "City %d" % map_generator.current_seed

	if force_new_slot or active_slot_id.is_empty():
		active_slot_id = _make_unique_slot_id(active_city_name)

	var diff_int := int(economy_manager.difficulty) if economy_manager else int(EconomyManager.Difficulty.CASUAL)

	var meta := {
		"slot_id": active_slot_id,
		"city_name": active_city_name,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"month": economy_manager.month_count if economy_manager else 1,
		"population": economy_manager.population if economy_manager else 0,
		"funds": economy_manager.funds if economy_manager else 0,
		"seed": map_generator.current_seed,
		"difficulty": diff_int,
	}

	var data := {
		"version": SAVE_VERSION,
		"meta": meta,
		"map": _serialize_map(),
		"roads": _serialize_roads(),
		"zones": _serialize_zones(),
		"buildings": _serialize_buildings(),
		"services": _serialize_services(),
		"economy": _serialize_economy(),
		"camera": _serialize_camera(),
	}

	var path := SAVE_DIR + active_slot_id + ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: Failed to write %s" % path)
		return false

	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	save_list_changed.emit()
	return true


func load_city(slot_id: String) -> bool:
	var path := SAVE_DIR + slot_id + ".json"
	if not FileAccess.file_exists(path):
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SaveManager: Corrupted save file %s" % path)
		return false

	var data: Dictionary = parsed
	var meta: Dictionary = data.get("meta", {})
	active_slot_id = slot_id
	active_city_name = String(meta.get("city_name", slot_id.capitalize()))

	# 1. Pause simulation & wipe active world
	if economy_manager:
		economy_manager.set_sim_speed(EconomyManager.SimSpeed.PAUSED)
		if economy_manager.traffic_manager:
			economy_manager.traffic_manager.clear_all()
		if economy_manager.traffic_visualizer:
			economy_manager.traffic_visualizer.clear_all()
	if building_manager:
		building_manager.clear_all()
	if service_manager:
		service_manager.clear_all()
	if zone_manager:
		zone_manager.clear_all()
	if road_network:
		road_network.clear_all()

	# 2. Reconstruct world in deterministic dependency order
	_deserialize_map(data.get("map", {}))
	_deserialize_roads(data.get("roads", {}))
	_deserialize_zones(data.get("zones", {}))
	_deserialize_buildings(data.get("buildings", {}))
	_deserialize_services(data.get("services", {}))
	_deserialize_economy(data.get("economy", {}), meta)
	_deserialize_camera(data.get("camera", {}))

	return true


func delete_save(slot_id: String) -> bool:
	var path := SAVE_DIR + slot_id + ".json"
	if not FileAccess.file_exists(path):
		return false
	var err := DirAccess.remove_absolute(path)
	if err == OK:
		if active_slot_id == slot_id:
			active_slot_id = ""
		save_list_changed.emit()
		return true
	return false


func _make_unique_slot_id(city_name: String) -> String:
	var base := city_name.to_lower().strip_edges()
	var slug := ""
	for i in range(base.length()):
		var ch := base[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			slug += ch
		elif (ch == " " or ch == "-" or ch == "_") and not slug.ends_with("_"):
			slug += "_"
	slug = slug.strip_edges().trim_prefix("_").trim_suffix("_")
	if slug.is_empty():
		slug = "city"

	var candidate := slug
	var counter := 2
	while FileAccess.file_exists(SAVE_DIR + candidate + ".json"):
		candidate = "%s_%d" % [slug, counter]
		counter += 1
	return candidate


# --- SERIALIZATION ---

func _serialize_map() -> Dictionary:
	return {
		"seed": map_generator.current_seed,
		"map_size_preset": int(map_generator.map_size_preset),
		"include_river": map_generator.include_river,
		"include_coast": map_generator.include_coast,
		"spawn_lake": map_generator.spawn_lake,
	}


func _serialize_roads() -> Dictionary:
	var node_list: Array[Dictionary] = []
	for n: RoadNetwork.RoadNode in road_network.nodes.values():
		node_list.append({
			"id": n.id,
			"pos": _v2_to_arr(n.pos),
		})

	var seg_list: Array[Dictionary] = []
	for s: RoadNetwork.RoadSegment in road_network.segments.values():
		seg_list.append({
			"id": s.id,
			"node_a": s.node_a,
			"node_b": s.node_b,
			"width": s.width,
			"tier": int(s.tier),
		})

	return {
		"next_node_id": road_network._next_node_id,
		"next_segment_id": road_network._next_segment_id,
		"nodes": node_list,
		"segments": seg_list,
	}


func _serialize_zones() -> Dictionary:
	var parcel_list: Array[Dictionary] = []
	for p: ZoneManager.Parcel in zone_manager.parcels.values():
		var poly_arr: Array[Array] = []
		for pt: Vector2 in p.polygon:
			poly_arr.append(_v2_to_arr(pt))

		parcel_list.append({
			"id": p.id,
			"zone_type": int(p.zone_type),
			"anchor_mode": int(p.anchor_mode),
			"center": _v2_to_arr(p.center),
			"forward_dir": _v2_to_arr(p.forward_dir),
			"outward_normal": _v2_to_arr(p.outward_normal),
			"size": _v2_to_arr(p.size),
			"polygon": poly_arr,
			"road_segment_id": p.road_segment_id,
			"building_id": p.building_id,
		})

	return {
		"next_parcel_id": zone_manager._next_parcel_id,
		"parcels": parcel_list,
	}


func _serialize_buildings() -> Dictionary:
	if building_manager == null:
		return {}

	var b_list: Array[Dictionary] = []
	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		var poly_arr: Array[Array] = []
		for pt: Vector2 in b.polygon:
			poly_arr.append(_v2_to_arr(pt))

		b_list.append({
			"id": b.id,
			"zone_type": int(b.zone_type),
			"parcel_ids": b.parcel_ids.duplicate(),
			"center": _v2_to_arr(b.center),
			"size": _v2_to_arr(b.size),
			"merge_count": b.merge_count,
			"visual_seed": b.visual_seed,
			"tier_level": b.tier_level,
			"condition_score": b.condition_score,
			"is_abandoned": b.is_abandoned,
			"polygon": poly_arr,
			"building_offset": _v2_to_arr(b.building_offset),
		})

	return {
		"next_building_id": building_manager._next_building_id,
		"buildings": b_list,
	}


func _serialize_services() -> Dictionary:
	if service_manager == null:
		return {}

	var s_list: Array[Dictionary] = []
	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		var poly_arr: Array[Array] = []
		for pt: Vector2 in s.polygon:
			poly_arr.append(_v2_to_arr(pt))

		s_list.append({
			"id": s.id,
			"spec_id": String(s.spec_id),
			"center": _v2_to_arr(s.center),
			"forward_dir": _v2_to_arr(s.forward_dir),
			"outward_normal": _v2_to_arr(s.outward_normal),
			"size": _v2_to_arr(s.size),
			"polygon": poly_arr,
			"road_segment_id": s.road_segment_id,
			"upgrade_level": s.upgrade_level,
		})

	return {
		"next_service_id": service_manager._next_service_id,
		"services": s_list,
	}


func _serialize_economy() -> Dictionary:
	if economy_manager == null:
		return {}
	var ord_list: Array[String] = []
	for oid: StringName in economy_manager.active_ordinances.keys():
		if bool(economy_manager.active_ordinances[oid]):
			ord_list.append(String(oid))

	return {
		"difficulty": int(economy_manager.difficulty),
		"funds": economy_manager.funds,
		"month_count": economy_manager.month_count,
		"last_income": economy_manager.last_income,
		"last_expenses": economy_manager.last_expenses,
		"net_cashflow": economy_manager.net_cashflow,
		"population": economy_manager.population,
		"workers_available": economy_manager.workers_available,
		"total_jobs": economy_manager.total_jobs,
		"industrial_goods": economy_manager.industrial_goods,
		"commercial_capacity": economy_manager.commercial_capacity,
		"demand_res": economy_manager.demand_res,
		"demand_com": economy_manager.demand_com,
		"demand_ind": economy_manager.demand_ind,
		"ordinances": ord_list,
		"health_rating": economy_manager.health_rating,
		"education_rating": economy_manager.education_rating,
		"health_trend_delta": economy_manager.health_trend_delta,
		"education_trend_delta": economy_manager.education_trend_delta,
		"civic_history": economy_manager.civic_history.duplicate(true),
		"tax_rates": {
			"res": economy_manager.tax_rate_res,
			"com": economy_manager.tax_rate_com,
			"ind": economy_manager.tax_rate_ind,
		},
		"department_funding": {
			"utilities": economy_manager.get_department_funding(EconomyManager.DEPT_UTILITIES),
			"health_safety": economy_manager.get_department_funding(EconomyManager.DEPT_HEALTH_SAFETY),
			"education": economy_manager.get_department_funding(EconomyManager.DEPT_EDUCATION),
			"transit": economy_manager.get_department_funding(EconomyManager.DEPT_TRANSIT),
		},
	}


func _serialize_camera() -> Dictionary:
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera == null:
		return {}

	var cam_data := {
		"cam_pos": _v3_to_arr(camera.position),
		"cam_rot": _v3_to_arr(camera.rotation),
	}

	var rig := camera.get_parent() as Node3D
	if rig != null and rig != get_tree().current_scene:
		cam_data["rig_pos"] = _v3_to_arr(rig.position)
		cam_data["rig_rot"] = _v3_to_arr(rig.rotation)
		for prop_name: String in ["target_position", "_target_position", "target_zoom", "_target_zoom", "zoom_level"]:
			if prop_name in rig:
				var val: Variant = rig.get(prop_name)
				if val is Vector3:
					cam_data[prop_name] = _v3_to_arr(val)
				elif val is float or val is int:
					cam_data[prop_name] = float(val)

	return cam_data


# --- DESERIALIZATION ---

func _deserialize_map(m: Dictionary) -> void:
	if map_generator == null:
		return
	# Older saves without map_size_preset were built on the original 480x480 (SMALL) map
	var preset_int := int(m.get("map_size_preset", int(MapGenerator.MapSize.SMALL)))
	preset_int = clampi(preset_int, int(MapGenerator.MapSize.SMALL), int(MapGenerator.MapSize.LARGE))
	map_generator.apply_map_size_preset(preset_int as MapGenerator.MapSize)
	map_generator.include_river = bool(m.get("include_river", true))
	map_generator.include_coast = bool(m.get("include_coast", true))
	map_generator.spawn_lake = bool(m.get("spawn_lake", true))
	var saved_seed := int(m.get("seed", 1))
	map_generator.generate_map(saved_seed)

	if camera != null and camera.get_parent() is MapCameraRig:
		var rig := camera.get_parent() as MapCameraRig
		var cfg := MapGenerator.get_preset_config(map_generator.map_size_preset)
		rig.sync_map_size(cfg["size"], float(cfg["zoom_max"]), float(cfg["default_zoom"]), false)


func _deserialize_roads(r: Dictionary) -> void:
	if road_network == null:
		return

	road_network._next_node_id = int(r.get("next_node_id", 1))
	road_network._next_segment_id = int(r.get("next_segment_id", 1))

	for nd: Dictionary in r.get("nodes", []):
		var id := int(nd["id"])
		var pos := _arr_to_v2(nd["pos"])
		road_network.nodes[id] = RoadNetwork.RoadNode.new(id, pos)

	for sd: Dictionary in r.get("segments", []):
		var id := int(sd["id"])
		var na := int(sd["node_a"])
		var nb := int(sd["node_b"])
		var w := float(sd.get("width", road_network.road_width))
		var tier_int := int(sd.get("tier", -1))
		if tier_int == -1:
			tier_int = int(RoadNetwork.RoadTier.FOUR_LANE) if w > road_network.road_width + 0.5 else int(RoadNetwork.RoadTier.TWO_LANE)
		var tier := tier_int as RoadNetwork.RoadTier
		if not sd.has("width"):
			w = road_network.get_road_width_for_tier(tier)
		if not road_network.nodes.has(na) or not road_network.nodes.has(nb):
			continue

		var seg := RoadNetwork.RoadSegment.new(id, na, nb, w, tier)
		road_network.segments[id] = seg
		road_network.nodes[na].connected_segments.append(id)
		road_network.nodes[nb].connected_segments.append(id)

		if map_generator:
			var sw := road_network.get_sidewalk_width_for_tier(tier)
			map_generator.remove_trees_near_segment(
				road_network.nodes[na].pos,
				road_network.nodes[nb].pos,
				sw * 0.5 + 1.1
			)

	road_network._islands_dirty = true
	road_network.rebuild_mesh()


func _deserialize_zones(z: Dictionary) -> void:
	if zone_manager == null:
		return

	zone_manager._next_parcel_id = int(z.get("next_parcel_id", 1))

	for pd: Dictionary in z.get("parcels", []):
		var id := int(pd["id"])
		var poly := PackedVector2Array()
		for pt_arr: Array in pd.get("polygon", []):
			poly.append(_arr_to_v2(pt_arr))

		var p := ZoneManager.Parcel.new(
			id,
			int(pd["zone_type"]) as ZoneManager.ZoneType,
			int(pd.get("anchor_mode", 0)) as ZoneManager.AnchorMode,
			_arr_to_v2(pd["center"]),
			_arr_to_v2(pd["forward_dir"]),
			_arr_to_v2(pd["outward_normal"]),
			_arr_to_v2(pd["size"]),
			poly,
			int(pd.get("road_segment_id", -1))
		)
		p.building_id = int(pd.get("building_id", -1))
		zone_manager.parcels[id] = p

		if map_generator:
			map_generator.remove_trees_in_polygon(poly)

	zone_manager.rebuild_mesh()


func _deserialize_buildings(b_data: Dictionary) -> void:
	if building_manager == null:
		return

	building_manager._next_building_id = int(b_data.get("next_building_id", 1))

	for bd: Dictionary in b_data.get("buildings", []):
		var id := int(bd["id"])
		var p_ids: Array[int] = []
		for raw_pid: Variant in bd.get("parcel_ids", []):
			p_ids.append(int(raw_pid))

		var poly := PackedVector2Array()
		for pt_arr: Array in bd.get("polygon", []):
			poly.append(_arr_to_v2(pt_arr))

		var normal := Vector2(0.0, 1.0)
		if zone_manager and not p_ids.is_empty() and zone_manager.parcels.has(p_ids[0]):
			normal = zone_manager.parcels[p_ids[0]].outward_normal

		building_manager.spawn_saved_building(
			id,
			int(bd["zone_type"]) as ZoneManager.ZoneType,
			p_ids,
			_arr_to_v2(bd["center"]),
			_arr_to_v2(bd["size"]),
			int(bd.get("merge_count", 1)),
			normal,
			int(bd.get("visual_seed", id * 997)),
			poly,
			_arr_to_v2(bd.get("building_offset", [0.0, 0.0])),
			int(bd.get("tier_level", 1)),
			float(bd.get("condition_score", 65.0)),
			bool(bd.get("is_abandoned", false))
		)

	if zone_manager:
		zone_manager.rebuild_mesh()


func _deserialize_services(s_data: Dictionary) -> void:
	if service_manager == null:
		return

	service_manager._next_service_id = int(s_data.get("next_service_id", 1))

	for sd: Dictionary in s_data.get("services", []):
		var poly := PackedVector2Array()
		for pt_arr: Array in sd.get("polygon", []):
			poly.append(_arr_to_v2(pt_arr))

		service_manager.spawn_saved_service(
			int(sd["id"]),
			StringName(String(sd["spec_id"])),
			_arr_to_v2(sd["center"]),
			_arr_to_v2(sd["forward_dir"]),
			_arr_to_v2(sd["outward_normal"]),
			_arr_to_v2(sd["size"]),
			poly,
			int(sd.get("road_segment_id", -1)),
			int(sd.get("upgrade_level", 1))
		)


func _deserialize_economy(e: Dictionary, meta: Dictionary = {}) -> void:
	if economy_manager == null:
		return

	var default_diff := int(meta.get("difficulty", int(EconomyManager.Difficulty.CASUAL)))
	var diff_int := clampi(int(e.get("difficulty", default_diff)), 0, 2)
	economy_manager.difficulty = diff_int as EconomyManager.Difficulty

	economy_manager.funds = int(e.get("funds", economy_manager.starting_funds))
	economy_manager.month_count = int(e.get("month_count", 1))
	economy_manager.last_income = int(e.get("last_income", 0))
	economy_manager.last_expenses = int(e.get("last_expenses", 0))
	economy_manager.net_cashflow = int(e.get("net_cashflow", 0))
	economy_manager.population = int(e.get("population", 0))
	economy_manager.workers_available = int(e.get("workers_available", 0))
	economy_manager.total_jobs = int(e.get("total_jobs", 0))
	economy_manager.industrial_goods = int(e.get("industrial_goods", 0))
	economy_manager.commercial_capacity = int(e.get("commercial_capacity", 0))
	economy_manager.demand_res = float(e.get("demand_res", 0.45))
	economy_manager.demand_com = float(e.get("demand_com", 0.25))
	economy_manager.demand_ind = float(e.get("demand_ind", 0.50))

	economy_manager.health_rating = clampf(float(e.get("health_rating", 50.0)), 0.0, 100.0)
	economy_manager.education_rating = clampf(float(e.get("education_rating", 35.0)), 0.0, 100.0)
	economy_manager.health_trend_delta = float(e.get("health_trend_delta", 0.0))
	economy_manager.education_trend_delta = float(e.get("education_trend_delta", 0.0))
	economy_manager.civic_history.clear()
	for entry: Variant in e.get("civic_history", []):
		if typeof(entry) == TYPE_DICTIONARY:
			var d: Dictionary = entry
			economy_manager.civic_history.append({
				"month": int(d.get("month", 1)),
				"health": clampf(float(d.get("health", 50.0)), 0.0, 100.0),
				"education": clampf(float(d.get("education", 35.0)), 0.0, 100.0),
			})

	var taxes: Dictionary = e.get("tax_rates", {})
	economy_manager.tax_rate_res = clampf(float(taxes.get("res", EconomyManager.DEFAULT_TAX_RATE)), EconomyManager.MIN_TAX_RATE, EconomyManager.MAX_TAX_RATE)
	economy_manager.tax_rate_com = clampf(float(taxes.get("com", EconomyManager.DEFAULT_TAX_RATE)), EconomyManager.MIN_TAX_RATE, EconomyManager.MAX_TAX_RATE)
	economy_manager.tax_rate_ind = clampf(float(taxes.get("ind", EconomyManager.DEFAULT_TAX_RATE)), EconomyManager.MIN_TAX_RATE, EconomyManager.MAX_TAX_RATE)

	var funding: Dictionary = e.get("department_funding", {})
	economy_manager.department_funding = {
		EconomyManager.DEPT_UTILITIES: clampf(float(funding.get("utilities", 1.0)), EconomyManager.MIN_DEPT_FUNDING, EconomyManager.MAX_DEPT_FUNDING),
		EconomyManager.DEPT_HEALTH_SAFETY: clampf(float(funding.get("health_safety", 1.0)), EconomyManager.MIN_DEPT_FUNDING, EconomyManager.MAX_DEPT_FUNDING),
		EconomyManager.DEPT_EDUCATION: clampf(float(funding.get("education", 1.0)), EconomyManager.MIN_DEPT_FUNDING, EconomyManager.MAX_DEPT_FUNDING),
		EconomyManager.DEPT_TRANSIT: clampf(float(funding.get("transit", 1.0)), EconomyManager.MIN_DEPT_FUNDING, EconomyManager.MAX_DEPT_FUNDING),
	}

	economy_manager.active_ordinances.clear()
	for raw_ord: Variant in e.get("ordinances", []):
		var oid := StringName(String(raw_ord))
		if not oid.is_empty():
			economy_manager.active_ordinances[oid] = true

	economy_manager.recalculate_service_loads()
	if economy_manager.traffic_manager:
		economy_manager.traffic_manager.simulate_traffic()
	if economy_manager.traffic_visualizer:
		economy_manager.traffic_visualizer.clear_all()
	economy_manager.civic_ratings_updated.emit(
		economy_manager.health_rating,
		economy_manager.education_rating,
		economy_manager.health_trend_delta,
		economy_manager.education_trend_delta
	)
	economy_manager.funds_changed.emit(economy_manager.funds, 0)
	economy_manager.economy_updated.emit()


func _deserialize_camera(c: Dictionary) -> void:
	if c.is_empty():
		return
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera == null:
		return

	if c.has("cam_pos"):
		camera.position = _arr_to_v3(c["cam_pos"])
	if c.has("cam_rot"):
		camera.rotation = _arr_to_v3(c["cam_rot"])

	var rig := camera.get_parent() as Node3D
	if rig != null and rig != get_tree().current_scene:
		if c.has("rig_pos"):
			rig.position = _arr_to_v3(c["rig_pos"])
		if c.has("rig_rot"):
			rig.rotation = _arr_to_v3(c["rig_rot"])
		for prop_name: String in ["target_position", "_target_position", "target_zoom", "_target_zoom", "zoom_level"]:
			if prop_name in rig and c.has(prop_name):
				var raw: Variant = c[prop_name]
				if typeof(raw) == TYPE_ARRAY:
					rig.set(prop_name, _arr_to_v3(raw))
				else:
					rig.set(prop_name, float(raw))


func _v2_to_arr(v: Vector2) -> Array[float]:
	return [v.x, v.y]


func _arr_to_v2(arr: Variant) -> Vector2:
	if typeof(arr) == TYPE_ARRAY and arr.size() >= 2:
		return Vector2(float(arr[0]), float(arr[1]))
	return Vector2.ZERO


func _v3_to_arr(v: Vector3) -> Array[float]:
	return [v.x, v.y, v.z]


func _arr_to_v3(arr: Variant) -> Vector3:
	if typeof(arr) == TYPE_ARRAY and arr.size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO

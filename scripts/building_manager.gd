extends Node3D
class_name BuildingManager

signal building_renovated(building_id: int, old_tier: int, new_tier: int)
signal building_downgraded(building_id: int, old_tier: int, new_tier: int)
signal building_abandoned(building_id: int)
signal building_revitalized(building_id: int)

const MAX_RENOVATIONS_PER_TICK := 2
const MAX_DECAY_EVENTS_PER_TICK := 3

class BuildingInstance:
	var id: int
	var zone_type: ZoneManager.ZoneType
	var parcel_ids: Array[int]
	var center: Vector2
	var size: Vector2
	var merge_count: int
	var visual_seed: int
	var tier_level: int = 1
	var condition_score: float = 65.0
	var is_abandoned: bool = false
	var area_sq_m: float = 0.0
	var polygon: PackedVector2Array = PackedVector2Array()
	var building_offset: Vector2 = Vector2.ZERO
	var mesh_inst: MeshInstance3D
	var prop_nodes: Array[Node3D] = []
	var tree_entries: Array[Dictionary] = []

	func _init(
		p_id: int,
		p_zone: ZoneManager.ZoneType,
		p_parcels: Array[int],
		p_center: Vector2,
		p_size: Vector2,
		p_merge: int,
		p_vis_seed: int,
		p_mesh_inst: MeshInstance3D,
		p_tier_level: int = 1
	) -> void:
		id = p_id
		zone_type = p_zone
		parcel_ids = p_parcels
		center = p_center
		size = p_size
		merge_count = p_merge
		visual_seed = p_vis_seed
		mesh_inst = p_mesh_inst
		tier_level = p_tier_level


@export var zone_manager: ZoneManager
@export var map_generator: MapGenerator
@export var economy_manager: EconomyManager
@export var auto_grow_enabled: bool = true
@export var grow_interval: float = 2.5
@export var merge_probability: float = 0.50

var buildings: Dictionary = {} # int -> BuildingInstance
var _next_building_id: int = 1
var _rng := RandomNumberGenerator.new()
var _fallback_timer: float = 0.0
var _broadleaf_multimesh_inst: MultiMeshInstance3D
var _conifer_multimesh_inst: MultiMeshInstance3D
var _trees_dirty: bool = false


func _ready() -> void:
	_rng.randomize()
	_setup_tree_multimeshes()

	if zone_manager:
		zone_manager.parcel_removed.connect(_on_parcel_removed)
		zone_manager.zones_cleared.connect(clear_all)


func _process(delta: float) -> void:
	if economy_manager != null or not auto_grow_enabled or zone_manager == null:
		return

	_fallback_timer += delta
	if _fallback_timer >= grow_interval:
		_fallback_timer = 0.0
		run_growth_step(1)


func on_economy_tick() -> void:
	if not auto_grow_enabled or zone_manager == null or economy_manager == null:
		return

	if economy_manager.is_instant_build_active():
		develop_instant_build_zones()
		process_monthly_lifecycle()
		return

	var zone_order: Array[ZoneManager.ZoneType] = [
		ZoneManager.ZoneType.RESIDENTIAL,
		ZoneManager.ZoneType.COMMERCIAL,
		ZoneManager.ZoneType.INDUSTRIAL,
	]
	zone_order.sort_custom(func(a: ZoneManager.ZoneType, b: ZoneManager.ZoneType) -> bool:
		return economy_manager.get_zone_demand(a) > economy_manager.get_zone_demand(b)
	)

	var total_spawned := 0
	for z_type: ZoneManager.ZoneType in zone_order:
		var quota := economy_manager.get_desired_growth_count(z_type)
		if quota > 0:
			total_spawned += _grow_for_zone_type(z_type, quota)

	if total_spawned > 0:
		zone_manager.rebuild_mesh()

	process_monthly_lifecycle()


func process_monthly_lifecycle() -> void:
	if economy_manager == null or zone_manager == null:
		return

	var renovations_done := 0
	var decay_events_done := 0

	var b_ids: Array = buildings.keys()
	b_ids.shuffle()

	for b_id: int in b_ids:
		if not buildings.has(b_id):
			continue
		var b: BuildingInstance = buildings[b_id]
		if b.zone_type == ZoneManager.ZoneType.PARK or b.zone_type == ZoneManager.ZoneType.FARM:
			continue

		var parcels: Array[ZoneManager.Parcel] = []
		for pid: int in b.parcel_ids:
			if zone_manager.parcels.has(pid):
				parcels.append(zone_manager.parcels[pid])

		var delta := economy_manager.evaluate_building_condition_delta(b, parcels)
		b.condition_score = clampf(b.condition_score + delta, 0.0, 100.0)

		# 1. Revitalize abandoned building when conditions & demand recover
		if b.is_abandoned:
			if b.condition_score >= 50.0:
				b.is_abandoned = false
				b.tier_level = 1
				b.condition_score = 55.0
				_rebuild_building_visuals(b, parcels)
				building_revitalized.emit(b.id)
			continue

		# 2. In-Place Renovation / Tier Upgrade
		if b.condition_score >= 100.0 and renovations_done < MAX_RENOVATIONS_PER_TICK:
			var anchor: ZoneManager.Parcel = parcels[0] if not parcels.is_empty() else null
			var prog := economy_manager.evaluate_zone_progression(b.zone_type, anchor)
			var target_tier := int(prog.get("clean_grade", 1)) if b.zone_type == ZoneManager.ZoneType.INDUSTRIAL else int(prog.get("tier", 1))
			var demand := economy_manager.get_zone_demand(b.zone_type)

			if b.tier_level < target_tier and demand > 0.0:
				var old_tier := b.tier_level
				b.tier_level += 1
				b.condition_score = 65.0
				b.visual_seed = _pick_suitability_biased_seed(anchor, b.merge_count, b.tier_level)
				_rebuild_building_visuals(b, parcels)
				renovations_done += 1
				building_renovated.emit(b.id, old_tier, b.tier_level)
				continue

		# 3. Deterioration: Downgrade or Abandonment
		if b.condition_score <= 0.0 and decay_events_done < MAX_DECAY_EVENTS_PER_TICK:
			decay_events_done += 1
			var anchor: ZoneManager.Parcel = parcels[0] if not parcels.is_empty() else null
			if b.tier_level > 1:
				var old_tier := b.tier_level
				b.tier_level -= 1
				b.condition_score = 40.0
				b.visual_seed = _pick_suitability_biased_seed(anchor, b.merge_count, b.tier_level)
				_rebuild_building_visuals(b, parcels)
				building_downgraded.emit(b.id, old_tier, b.tier_level)
			else:
				b.is_abandoned = true
				b.condition_score = 15.0
				_rebuild_building_visuals(b, parcels)
				building_abandoned.emit(b.id)


func _rebuild_building_visuals(b: BuildingInstance, parcels: Array[ZoneManager.Parcel]) -> void:
	if is_instance_valid(b.mesh_inst):
		b.mesh_inst.queue_free()
	for prop: Node3D in b.prop_nodes:
		if is_instance_valid(prop):
			prop.queue_free()
	b.prop_nodes.clear()

	var outward_normal := Vector2.UP
	if not parcels.is_empty():
		outward_normal = parcels[0].outward_normal

	var z_axis := Vector3(outward_normal.x, 0.0, outward_normal.y).normalized()
	var y_axis := Vector3.UP
	var x_axis := y_axis.cross(z_axis).normalized()
	var x_axis_2d := Vector2(x_axis.x, x_axis.z)
	var z_axis_2d := Vector2(z_axis.x, z_axis.z)
	var xform := Transform3D(
		Basis(x_axis, y_axis, z_axis),
		Vector3(b.center.x, 0.0, b.center.y)
	)

	var local_lot_poly := PackedVector2Array()
	for w_pt: Vector2 in b.polygon:
		var rel := w_pt - b.center
		local_lot_poly.append(Vector2(rel.dot(x_axis_2d), rel.dot(z_axis_2d)))

	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = b.visual_seed

	var generated := BuildingGenerator.generate_compound(
		b.zone_type,
		b.size,
		b.merge_count,
		local_rng,
		local_lot_poly,
		b.building_offset,
		b.tier_level,
		b.is_abandoned
	)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Building_%d" % b.id
	mesh_inst.mesh = generated["mesh"]
	mesh_inst.transform = xform
	add_child(mesh_inst)
	b.mesh_inst = mesh_inst

	var local_trees: Array[Vector3] = generated["local_trees"]
	_populate_building_trees(b, xform, local_trees, local_rng)


func develop_instant_build_zones() -> int:
	if zone_manager == null or economy_manager == null:
		return 0

	economy_manager.recalculate_service_loads()
	var total_spawned := 0
	for z_type: ZoneManager.ZoneType in [
		ZoneManager.ZoneType.RESIDENTIAL,
		ZoneManager.ZoneType.COMMERCIAL,
		ZoneManager.ZoneType.INDUSTRIAL,
	]:
		total_spawned += _grow_for_zone_type(z_type, 256)

	if total_spawned > 0:
		zone_manager.rebuild_mesh()
	return total_spawned


func clear_all() -> void:
	for b: BuildingInstance in buildings.values():
		if is_instance_valid(b.mesh_inst):
			b.mesh_inst.queue_free()
		for prop: Node3D in b.prop_nodes:
			if is_instance_valid(prop):
				prop.queue_free()
	buildings.clear()
	_next_building_id = 1
	_mark_trees_dirty()


func run_growth_step(max_spawns: int = 1) -> int:
	if zone_manager == null:
		return 0

	if economy_manager == null:
		return _run_unconstrained_growth(max_spawns)

	economy_manager.recalculate_service_loads()

	var zone_order: Array[ZoneManager.ZoneType] = [
		ZoneManager.ZoneType.RESIDENTIAL,
		ZoneManager.ZoneType.COMMERCIAL,
		ZoneManager.ZoneType.INDUSTRIAL,
	]
	zone_order.sort_custom(func(a: ZoneManager.ZoneType, b: ZoneManager.ZoneType) -> bool:
		return economy_manager.get_zone_demand(a) > economy_manager.get_zone_demand(b)
	)

	var spawned := 0
	for z_type: ZoneManager.ZoneType in zone_order:
		if spawned >= max_spawns:
			break
		if economy_manager.get_zone_demand(z_type) < economy_manager.min_growth_demand:
			continue
		spawned += _grow_for_zone_type(z_type, max_spawns - spawned)

	if spawned > 0:
		zone_manager.rebuild_mesh()

	return spawned


func _grow_for_zone_type(z_type: ZoneManager.ZoneType, max_spawns: int) -> int:
	var candidates: Array[Dictionary] = []
	for p: ZoneManager.Parcel in zone_manager.parcels.values():
		if p.building_id != -1 or p.zone_type != z_type:
			continue
		var eval := economy_manager.evaluate_parcel_suitability(p)
		if eval.get("eligible", false):
			var score: float = eval["score"]
			candidates.append({
				"parcel": p,
				"score": score,
				"sort_key": score + _rng.randf_range(-0.04, 0.04),
			})

	if candidates.is_empty():
		return 0

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["sort_key"] > b["sort_key"]
	)

	var spawned := 0
	var demand := economy_manager.get_zone_demand(z_type)

	for item: Dictionary in candidates:
		if spawned >= max_spawns:
			break
		var seed_parcel: ZoneManager.Parcel = item["parcel"]
		if seed_parcel.building_id != -1:
			continue

		var fresh_eval := economy_manager.evaluate_parcel_suitability(seed_parcel)
		if not fresh_eval.get("eligible", false):
			continue

		var score: float = fresh_eval["score"]
		var group := _select_merge_group(seed_parcel, score, demand)
		_develop_parcel_group(group)
		economy_manager.recalculate_service_loads()
		spawned += 1

	return spawned


func _run_unconstrained_growth(max_spawns: int) -> int:
	var undeveloped: Array[ZoneManager.Parcel] = []
	for p: ZoneManager.Parcel in zone_manager.parcels.values():
		if p.building_id == -1:
			undeveloped.append(p)

	if undeveloped.is_empty():
		return 0

	var spawned := 0
	for _s in range(max_spawns):
		if undeveloped.is_empty():
			break
		var pick_idx := _rng.randi_range(0, undeveloped.size() - 1)
		var seed_parcel := undeveloped[pick_idx]
		if seed_parcel.building_id != -1:
			undeveloped.remove_at(pick_idx)
			continue
		var group := _select_merge_group(seed_parcel, 0.8, 0.8)
		_develop_parcel_group(group)
		spawned += 1
		for gp: ZoneManager.Parcel in group:
			undeveloped.erase(gp)

	if spawned > 0:
		zone_manager.rebuild_mesh()
	return spawned


func _select_merge_group(anchor: ZoneManager.Parcel, suitability: float, demand: float) -> Array[ZoneManager.Parcel]:
	var max_merge := 1
	match anchor.zone_type:
		ZoneManager.ZoneType.RESIDENTIAL: max_merge = 2
		ZoneManager.ZoneType.COMMERCIAL: max_merge = 3
		ZoneManager.ZoneType.INDUSTRIAL: max_merge = 2

	if economy_manager != null:
		var prog := economy_manager.evaluate_zone_progression(anchor.zone_type, anchor)
		max_merge = mini(max_merge, int(prog.get("max_merge", 1)))

	if max_merge <= 1 or suitability < 0.62 or demand < 0.22:
		return [anchor]

	if economy_manager != null and not economy_manager.can_parcel_merge(anchor, 2):
		return [anchor]

	var effective_merge_chance := merge_probability * clampf(suitability, 0.4, 1.0)
	if _rng.randf() > effective_merge_chance:
		return [anchor]

	var desired_count := _rng.randi_range(2, max_merge)
	var group: Array[ZoneManager.Parcel] = [anchor]

	var expanded := true
	while group.size() < desired_count and expanded:
		expanded = false
		var next_merge_count := group.size() + 1
		for candidate: ZoneManager.Parcel in zone_manager.parcels.values():
			if candidate.building_id != -1 or group.has(candidate):
				continue
			if candidate.zone_type != anchor.zone_type:
				continue
			if candidate.road_segment_id != anchor.road_segment_id or anchor.road_segment_id == -1:
				continue
			if candidate.outward_normal.dot(anchor.outward_normal) < 0.98:
				continue
			if economy_manager != null:
				if not economy_manager.evaluate_parcel_suitability(candidate).get("eligible", false):
					continue
				if not economy_manager.can_parcel_merge(candidate, next_merge_count):
					continue

			for member: ZoneManager.Parcel in group:
				if _are_parcels_adjacent_on_road(member, candidate):
					group.append(candidate)
					expanded = true
					break

			if group.size() >= desired_count:
				break

	return group


func _are_parcels_adjacent_on_road(a: ZoneManager.Parcel, b: ZoneManager.Parcel) -> bool:
	if a.center.distance_to(b.center) > a.bounding_radius + b.bounding_radius + 0.6:
		return false

	# Check if any vertices or edge midpoints between the two angled lots sit within 0.45m
	for pa: Vector2 in a.polygon:
		for pb: Vector2 in b.polygon:
			if pa.distance_to(pb) <= 0.45:
				return true

	for i in range(a.polygon.size()):
		var mid_a := (a.polygon[i] + a.polygon[(i + 1) % a.polygon.size()]) * 0.5
		for j in range(b.polygon.size()):
			var b0 := b.polygon[j]
			var b1 := b.polygon[(j + 1) % b.polygon.size()]
			if Geometry2D.get_closest_point_to_segment(mid_a, b0, b1).distance_to(mid_a) <= 0.45:
				return true

	return false


func _develop_parcel_group(group: Array[ZoneManager.Parcel]) -> void:
	var first := group[0]
	var z_axis := Vector3(first.outward_normal.x, 0.0, first.outward_normal.y).normalized()
	var y_axis := Vector3.UP
	var x_axis := y_axis.cross(z_axis).normalized()
	var x_axis_2d := Vector2(x_axis.x, x_axis.z)
	var z_axis_2d := Vector2(z_axis.x, z_axis.z)

	group.sort_custom(func(a: ZoneManager.Parcel, b: ZoneManager.Parcel) -> bool:
		return a.center.dot(x_axis_2d) < b.center.dot(x_axis_2d)
	)

	var p_ids: Array[int] = []
	var merged_poly := first.polygon.duplicate()
	if not Geometry2D.is_polygon_clockwise(merged_poly):
		merged_poly.reverse()

	p_ids.append(first.id)
	for i in range(1, group.size()):
		var p: ZoneManager.Parcel = group[i]
		p_ids.append(p.id)
		merged_poly = _merge_two_polygons(merged_poly, p.polygon)

	var lot_center := ZoneManager.compute_polygon_centroid(merged_poly)
	var inscribed := ZoneManager.compute_inscribed_box(merged_poly, x_axis_2d, z_axis_2d, 4.0, 4.0)

	var b_size := first.size
	var b_offset := Vector2.ZERO
	if not inscribed.is_empty():
		b_size = inscribed["size"]
		var world_b_center: Vector2 = inscribed["center"]
		var rel := world_b_center - lot_center
		b_offset = Vector2(rel.dot(x_axis_2d), rel.dot(z_axis_2d))

	var resolved_tier := 1
	if economy_manager != null:
		var prog := economy_manager.evaluate_zone_progression(first.zone_type, first)
		if first.zone_type == ZoneManager.ZoneType.INDUSTRIAL:
			resolved_tier = int(prog.get("clean_grade", 1))
		else:
			resolved_tier = int(prog.get("tier", 1))
			if group.size() == 1 and first.zone_type in [ZoneManager.ZoneType.RESIDENTIAL, ZoneManager.ZoneType.COMMERCIAL]:
				resolved_tier = 1

	var b_id := _next_building_id
	_next_building_id += 1
	var vis_seed := _pick_suitability_biased_seed(first, group.size(), resolved_tier)

	spawn_saved_building(
		b_id,
		first.zone_type,
		p_ids,
		lot_center,
		b_size,
		group.size(),
		first.outward_normal,
		vis_seed,
		merged_poly,
		b_offset,
		resolved_tier,
		65.0,
		false
	)


func _pick_suitability_biased_seed(anchor: ZoneManager.Parcel, merge_count: int = 1, tier_level: int = 1) -> int:
	var candidate_seed := _rng.randi()
	if economy_manager == null or anchor == null:
		return candidate_seed

	var suit: float = economy_manager.evaluate_parcel_suitability(anchor).get("score", 0.6)
	var test_rng := RandomNumberGenerator.new()

	for _attempt in range(6):
		test_rng.seed = candidate_seed
		# BuildingGenerator draws style_roll as the very first RNG call in R/C/I builders.
		var style_roll := test_rng.randf()

		if anchor.zone_type == ZoneManager.ZoneType.RESIDENTIAL:
			if tier_level == 1 and merge_count == 1:
				if suit >= 0.76 and style_roll >= 0.72:
					return candidate_seed
				if suit < 0.60 and style_roll < 0.34:
					return candidate_seed
				if suit >= 0.60 and suit < 0.76 and style_roll >= 0.34 and style_roll < 0.72:
					return candidate_seed
			elif tier_level == 2 and merge_count >= 2:
				if suit >= 0.74 and style_roll >= 0.48:
					return candidate_seed
				if suit < 0.74 and style_roll < 0.48:
					return candidate_seed
			elif tier_level >= 3:
				if suit >= 0.76 and style_roll >= 0.52:
					return candidate_seed
				if suit < 0.76 and style_roll < 0.52:
					return candidate_seed
			else:
				return candidate_seed
		elif anchor.zone_type == ZoneManager.ZoneType.COMMERCIAL:
			if tier_level == 1 and merge_count == 1:
				if suit >= 0.76 and style_roll >= 0.70:
					return candidate_seed
				if suit < 0.62 and style_roll < 0.36:
					return candidate_seed
				if suit >= 0.62 and suit < 0.76 and style_roll >= 0.36 and style_roll < 0.70:
					return candidate_seed
			elif tier_level == 2 and merge_count == 1:
				if suit >= 0.74 and style_roll >= 0.52:
					return candidate_seed
				if suit < 0.74 and style_roll < 0.52:
					return candidate_seed
			elif tier_level >= 4 and merge_count >= 3:
				if suit >= 0.84 and style_roll < 0.46:
					return candidate_seed
				if suit < 0.84 and style_roll >= 0.46:
					return candidate_seed
			else:
				return candidate_seed
		else:
			return candidate_seed

		candidate_seed = _rng.randi()

	return candidate_seed


func develop_free_area_parcel(parcel: ZoneManager.Parcel) -> BuildingInstance:
	if parcel == null:
		return null
	var b_id := _next_building_id
	_next_building_id += 1
	var vis_seed := _rng.randi()

	var b_inst := spawn_saved_building(
		b_id,
		parcel.zone_type,
		[parcel.id],
		parcel.center,
		parcel.size,
		1,
		parcel.outward_normal,
		vis_seed,
		parcel.polygon,
		Vector2.ZERO,
		1,
		65.0,
		false
	)
	if zone_manager:
		zone_manager.rebuild_mesh()
	return b_inst


func spawn_saved_building(
	b_id: int,
	zone_type: ZoneManager.ZoneType,
	p_ids: Array[int],
	combined_center: Vector2,
	building_size: Vector2,
	merge_count: int,
	outward_normal: Vector2,
	vis_seed: int,
	world_polygon: PackedVector2Array = PackedVector2Array(),
	building_offset: Vector2 = Vector2.ZERO,
	tier_level: int = 1,
	p_condition_score: float = 65.0,
	p_is_abandoned: bool = false
) -> BuildingInstance:
	_next_building_id = maxi(_next_building_id, b_id + 1)

	var poly := world_polygon
	if poly.is_empty() and zone_manager and not p_ids.is_empty() and zone_manager.parcels.has(p_ids[0]):
		poly = zone_manager.parcels[p_ids[0]].polygon

	if zone_manager:
		for pid: int in p_ids:
			if zone_manager.parcels.has(pid):
				zone_manager.parcels[pid].building_id = b_id

	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = vis_seed

	var generated: Dictionary
	var xform: Transform3D

	if zone_type == ZoneManager.ZoneType.PARK:
		generated = BuildingGenerator.generate_park(poly, combined_center, local_rng)
		xform = Transform3D(Basis.IDENTITY, Vector3(combined_center.x, 0.0, combined_center.y))
	elif zone_type == ZoneManager.ZoneType.FARM:
		var edge_dir := Vector2.RIGHT
		var road_pt := combined_center
		var has_road := false
		if zone_manager and not p_ids.is_empty() and zone_manager.parcels.has(p_ids[0]):
			var p: ZoneManager.Parcel = zone_manager.parcels[p_ids[0]]
			edge_dir = p.forward_dir
			if p.road_segment_id != -1 and zone_manager.road_network:
				var hit := zone_manager.road_network.find_nearest_segment_point(combined_center, 60.0)
				if not hit.is_empty():
					road_pt = hit["point"]
					has_road = true
		generated = BuildingGenerator.generate_farm(poly, combined_center, edge_dir, road_pt, has_road, local_rng)
		xform = Transform3D(Basis.IDENTITY, Vector3(combined_center.x, 0.0, combined_center.y))
	else:
		var z_axis := Vector3(outward_normal.x, 0.0, outward_normal.y).normalized()
		var y_axis := Vector3.UP
		var x_axis := y_axis.cross(z_axis).normalized()
		var x_axis_2d := Vector2(x_axis.x, x_axis.z)
		var z_axis_2d := Vector2(z_axis.x, z_axis.z)
		xform = Transform3D(
			Basis(x_axis, y_axis, z_axis),
			Vector3(combined_center.x, 0.0, combined_center.y)
		)

		var local_lot_poly := PackedVector2Array()
		for w_pt: Vector2 in poly:
			var rel := w_pt - combined_center
			local_lot_poly.append(Vector2(rel.dot(x_axis_2d), rel.dot(z_axis_2d)))

		generated = BuildingGenerator.generate_compound(
			zone_type,
			building_size,
			merge_count,
			local_rng,
			local_lot_poly,
			building_offset,
			tier_level,
			p_is_abandoned
		)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Building_%d" % b_id
	mesh_inst.mesh = generated["mesh"]
	mesh_inst.transform = xform
	add_child(mesh_inst)

	var b_inst := BuildingInstance.new(
		b_id,
		zone_type,
		p_ids,
		combined_center,
		building_size,
		merge_count,
		vis_seed,
		mesh_inst,
		tier_level
	)
	b_inst.condition_score = p_condition_score
	b_inst.is_abandoned = p_is_abandoned
	b_inst.area_sq_m = ZoneManager.compute_polygon_area(poly) if not poly.is_empty() else (building_size.x * building_size.y)
	b_inst.polygon = poly.duplicate()
	b_inst.building_offset = building_offset

	var local_trees: Array[Vector3] = generated["local_trees"]
	_populate_building_trees(b_inst, xform, local_trees, local_rng)

	buildings[b_id] = b_inst
	return b_inst


func _merge_two_polygons(poly_a: PackedVector2Array, poly_b: PackedVector2Array) -> PackedVector2Array:
	var res := Geometry2D.merge_polygons(poly_a, poly_b)
	var best := PackedVector2Array()
	var best_area := 0.0
	for p: PackedVector2Array in res:
		if p.size() >= 3 and not Geometry2D.is_polygon_clockwise(p):
			var cw := p.duplicate()
			cw.reverse()
			var a := ZoneManager.compute_polygon_area(cw)
			if a > best_area:
				best_area = a
				best = cw
	if best.size() >= 3:
		return best

	var combined := poly_a.duplicate()
	for pt: Vector2 in poly_b:
		combined.append(pt)
	return Geometry2D.convex_hull(combined)


func _on_parcel_removed(parcel_id: int) -> void:
	var target_building_id := -1
	for b: BuildingInstance in buildings.values():
		if b.parcel_ids.has(parcel_id):
			target_building_id = b.id
			break

	if target_building_id == -1:
		return

	var b_inst: BuildingInstance = buildings[target_building_id]
	if is_instance_valid(b_inst.mesh_inst):
		b_inst.mesh_inst.queue_free()
	for prop: Node3D in b_inst.prop_nodes:
		if is_instance_valid(prop):
			prop.queue_free()

	for pid: int in b_inst.parcel_ids:
		if pid != parcel_id and zone_manager and zone_manager.parcels.has(pid):
			zone_manager.parcels[pid].building_id = -1

	buildings.erase(target_building_id)
	_mark_trees_dirty()


func _setup_tree_multimeshes() -> void:
	_broadleaf_multimesh_inst = MultiMeshInstance3D.new()
	_broadleaf_multimesh_inst.name = "YardBroadleafTrees"
	var bm := MultiMesh.new()
	bm.transform_format = MultiMesh.TRANSFORM_3D
	bm.use_colors = true
	bm.mesh = RenderingAssets.get_broadleaf_tree_mesh()
	_broadleaf_multimesh_inst.multimesh = bm
	add_child(_broadleaf_multimesh_inst)

	_conifer_multimesh_inst = MultiMeshInstance3D.new()
	_conifer_multimesh_inst.name = "YardConiferTrees"
	var cm := MultiMesh.new()
	cm.transform_format = MultiMesh.TRANSFORM_3D
	cm.use_colors = true
	cm.mesh = RenderingAssets.get_conifer_tree_mesh()
	_conifer_multimesh_inst.multimesh = cm
	add_child(_conifer_multimesh_inst)


func _populate_building_trees(
	b: BuildingInstance,
	xform: Transform3D,
	local_trees: Array[Vector3],
	local_rng: RandomNumberGenerator
) -> void:
	b.tree_entries.clear()
	for lt: Vector3 in local_trees:
		var is_conifer := local_rng.randf() < 0.22
		var s := local_rng.randf_range(0.68, 1.02)
		var sy := s * local_rng.randf_range(0.92, 1.12)
		var local_xform := Transform3D(
			Basis.from_euler(Vector3(0.0, local_rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(s, sy, s)),
			lt
		)
		b.tree_entries.append({
			"xform": xform * local_xform,
			"color": RenderingAssets.pick_tree_color(local_rng, is_conifer),
			"is_conifer": is_conifer,
		})
	_mark_trees_dirty()


func _mark_trees_dirty() -> void:
	if _trees_dirty:
		return
	_trees_dirty = true
	call_deferred("_rebuild_yard_tree_multimeshes")


func _rebuild_yard_tree_multimeshes() -> void:
	_trees_dirty = false
	if _broadleaf_multimesh_inst == null or _conifer_multimesh_inst == null:
		return

	var broad_xforms: Array[Transform3D] = []
	var broad_cols: Array[Color] = []
	var con_xforms: Array[Transform3D] = []
	var con_cols: Array[Color] = []

	for b: BuildingInstance in buildings.values():
		for entry: Dictionary in b.tree_entries:
			if bool(entry["is_conifer"]):
				con_xforms.append(entry["xform"])
				con_cols.append(entry["color"])
			else:
				broad_xforms.append(entry["xform"])
				broad_cols.append(entry["color"])

	var bm := _broadleaf_multimesh_inst.multimesh
	bm.instance_count = broad_xforms.size()
	for i in range(broad_xforms.size()):
		bm.set_instance_transform(i, broad_xforms[i])
		bm.set_instance_color(i, broad_cols[i])

	var cm := _conifer_multimesh_inst.multimesh
	cm.instance_count = con_xforms.size()
	for i in range(con_xforms.size()):
		cm.set_instance_transform(i, con_xforms[i])
		cm.set_instance_color(i, con_cols[i])

extends Node
class_name TrafficManager

const TRAFFIC_POLLUTION_THRESHOLD := 0.75
const TRAFFIC_POLLUTION_MAX_STRENGTH := 16.0
const TRAFFIC_POLLUTION_RADIUS := 18.0


class ArterialAStar extends AStar2D:
	var edge_cost_mult: Dictionary = {} # Vector2i(min_id, max_id) -> float

	func _compute_cost(from_id: int, to_id: int) -> float:
		var d := get_point_position(from_id).distance_to(get_point_position(to_id))
		var key := Vector2i(mini(from_id, to_id), maxi(from_id, to_id))
		return d * float(edge_cost_mult.get(key, 1.0))

	func _estimate_cost(from_id: int, end_id: int) -> float:
		return get_point_position(from_id).distance_to(get_point_position(end_id)) * 0.75


@export var road_network: RoadNetwork
@export var zone_manager: ZoneManager
@export var building_manager: BuildingManager
@export var service_manager: ServiceBuildingManager
@export var economy_manager: EconomyManager

@export_group("Capacity & Weights")
@export var capacity_per_road_width: float = 28.0
@export var avenue_capacity_multiplier: float = 1.33
@export var avenue_routing_cost_multiplier: float = 0.75
@export var freight_vehicle_weight: float = 1.35

# Per-segment results from the most recent monthly tick
var segment_volume: Dictionary = {}   # int (seg_id) -> float (vehicle units)
var segment_capacity: Dictionary = {} # int (seg_id) -> float (vehicle capacity)

# Per-island transit stats
var island_depot_count: Dictionary = {} # int (island_id) -> int
var _stop_riders: Dictionary = {} # int (service_id) -> int

# Topology-cached AStar2D graph
var _astar := ArterialAStar.new()
var _edge_to_segment: Dictionary = {} # Vector2i(min_node, max_node) -> int (seg_id)
var _path_cache: Dictionary = {}      # Vector2i(from_node, to_node) -> PackedInt64Array (seg_ids)
var _graph_dirty: bool = true
var _cached_topology_sig: int = -1


func _ready() -> void:
	_auto_resolve_references.call_deferred()


func _auto_resolve_references() -> void:
	var root := get_tree().current_scene
	if root != null:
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

	_bind_road_signals()


func _bind_road_signals() -> void:
	if road_network == null:
		return
	if not road_network.road_added.is_connected(_on_road_topology_changed):
		road_network.road_added.connect(_on_road_topology_changed)
	if not road_network.road_removed.is_connected(_on_road_topology_changed):
		road_network.road_removed.connect(_on_road_topology_changed)
	if not road_network.road_upgraded.is_connected(_on_road_topology_changed):
		road_network.road_upgraded.connect(_on_road_topology_changed)


func _on_road_topology_changed(_segment_id: int) -> void:
	invalidate_graph()


func invalidate_graph() -> void:
	_graph_dirty = true
	_path_cache.clear()


func clear_all() -> void:
	segment_volume.clear()
	segment_capacity.clear()
	island_depot_count.clear()
	_stop_riders.clear()
	invalidate_graph()


# ==============================================================================
# Public Query API
# ==============================================================================

func get_segment_volume(seg_id: int) -> float:
	return float(segment_volume.get(seg_id, 0.0))


func get_segment_capacity(seg_id: int) -> float:
	if road_network and road_network.segments.has(seg_id):
		var live_cap := _compute_segment_capacity(road_network.segments[seg_id])
		segment_capacity[seg_id] = live_cap
		return live_cap
	if segment_capacity.has(seg_id):
		return float(segment_capacity[seg_id])
	return 80.0


func get_segment_congestion(seg_id: int) -> float:
	var cap := get_segment_capacity(seg_id)
	if cap <= 0.01:
		return 0.0
	return get_segment_volume(seg_id) / cap


func get_commercial_demand_penalty() -> float:
	# Returns [0.0, 0.35] penalty to Commercial demand when roads exceed congestion threshold
	if segment_capacity.is_empty():
		return 0.0

	var drag_threshold := 1.0
	if economy_manager != null and economy_manager.is_expert():
		drag_threshold = 0.85

	var active_segments := 0
	var excess_sum := 0.0

	for seg_id: int in segment_capacity.keys():
		var vol := float(segment_volume.get(seg_id, 0.0))
		if vol <= 0.01:
			continue
		active_segments += 1
		var cap := maxf(1.0, float(segment_capacity[seg_id]))
		var ratio := vol / cap
		if ratio > drag_threshold:
			excess_sum += clampf(ratio - drag_threshold, 0.0, 1.5)

	if active_segments == 0 or excess_sum <= 0.0:
		return 0.0

	var avg_excess := excess_sum / float(active_segments)
	return clampf(avg_excess * 0.75, 0.0, 0.35)


func get_island_depot_count(island_id: int) -> int:
	return int(island_depot_count.get(island_id, 0))


func has_active_bus_depot_on_island(island_id: int) -> bool:
	return get_island_depot_count(island_id) > 0


func get_bus_stop_efficiency(island_id: int) -> float:
	var depots := get_island_depot_count(island_id)
	if depots <= 0:
		return 0.0
	var free_transit := economy_manager != null and economy_manager.is_ordinance_active(EconomyManager.ORD_FREE_TRANSIT)
	var base := 0.50 if free_transit else 0.30
	var cap := 0.80 if free_transit else 0.66
	return clampf(base + 0.12 * float(depots - 1), 0.0, cap)


func get_bus_stop_inspection(srv: ServiceBuildingManager.ServiceInstance) -> Dictionary:
	if srv == null:
		return {}
	var isl := _get_service_island(srv)
	var depots := get_island_depot_count(isl)
	var has_depot := depots > 0

	var eff_radius := economy_manager.get_effective_service_radius(srv) if economy_manager != null else float(srv.coverage_radius)
	var eff_cap := economy_manager.get_effective_service_capacity(srv) if economy_manager != null else srv.capacity

	var rci_count := 0
	var trips_in_range := 0.0
	if building_manager and isl != -1:
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				continue
			if b.zone_type != ZoneManager.ZoneType.RESIDENTIAL \
			and b.zone_type != ZoneManager.ZoneType.COMMERCIAL \
			and b.zone_type != ZoneManager.ZoneType.INDUSTRIAL:
				continue
			if _get_building_island(b) != isl:
				continue
			if b.center.distance_to(srv.center) <= eff_radius:
				rci_count += 1
				if b.zone_type == ZoneManager.ZoneType.RESIDENTIAL:
					var pop := float(economy_manager.get_building_economy_stats(b)["pop"]) if economy_manager != null else (20.0 if b.merge_count >= 2 else 8.0)
					var t_scale := economy_manager.get_traffic_scale_factor() if economy_manager != null else 1.0
					trips_in_range += (roundf(pop * 0.60) + roundf(pop * 0.55)) * t_scale

	var base_eff := get_bus_stop_efficiency(isl)
	var density_mult := clampf(0.65 + 0.07 * float(rci_count), 0.65, 1.0)
	var relief_pct := int(round(base_eff * density_mult * 100.0)) if has_depot else 0

	var riders := 0
	if has_depot:
		if _stop_riders.has(srv.id):
			riders = mini(int(_stop_riders[srv.id]), eff_cap)
		else:
			riders = int(round(minf(trips_in_range * base_eff * density_mult, float(eff_cap))))

	return {
		"has_depot": has_depot,
		"depot_count": depots,
		"rci_count": rci_count,
		"relief_pct": relief_pct,
		"riders": riders,
		"capacity": eff_cap,
	}


func get_segment_pollution_strength(seg_id: int) -> float:
	var congestion := get_segment_congestion(seg_id)
	if congestion <= TRAFFIC_POLLUTION_THRESHOLD:
		return 0.0
	var excess := clampf((congestion - TRAFFIC_POLLUTION_THRESHOLD) / 0.75, 0.0, 1.0)
	var poll_scale := economy_manager.get_pollution_scale_factor() if economy_manager != null else 1.0
	return excess * TRAFFIC_POLLUTION_MAX_STRENGTH * poll_scale


func get_bus_depot_inspection(srv: ServiceBuildingManager.ServiceInstance) -> Dictionary:
	if srv == null:
		return {}
	var isl := _get_service_island(srv)
	var depots := get_island_depot_count(isl)
	if depots == 0 and isl != -1:
		depots = 1 # Fallback if inspected immediately upon placement before next tick

	var stop_count := 0
	var total_riders := 0
	var total_stop_cap := 0
	if service_manager and isl != -1:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s != null and s.spec_id == &"bus_stop" and _get_service_island(s) == isl:
				stop_count += 1
				total_stop_cap += s.capacity
				total_riders += int(_stop_riders.get(s.id, 0))

	var free_transit := economy_manager != null and economy_manager.is_ordinance_active(EconomyManager.ORD_FREE_TRANSIT)
	var base := 0.50 if free_transit else 0.30
	var cap := 0.80 if free_transit else 0.66
	var max_eff_pct := int(round(clampf(base + 0.12 * float(depots - 1), 0.0, cap) * 100.0))

	return {
		"depot_count": depots,
		"stop_count": stop_count,
		"max_efficiency_pct": max_eff_pct,
		"total_riders": total_riders,
		"total_stop_cap": total_stop_cap,
	}


# ==============================================================================
# Monthly Macroscopic Traffic Simulation
# ==============================================================================

func simulate_traffic() -> void:
	segment_volume.clear()
	segment_capacity.clear()
	island_depot_count.clear()

	if road_network == null:
		return

	_bind_road_signals()
	_ensure_graph()

	for seg_id: int in road_network.segments.keys():
		var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
		segment_volume[seg_id] = 0.0
		segment_capacity[seg_id] = _compute_segment_capacity(seg)

	if road_network.segments.is_empty():
		return

	# 1. Index Bus Depots & Bus Stops per road island
	var bus_stops_by_island: Dictionary = {} # island_id -> Array[Dictionary]
	var active_bus_stop_ids: Array[int] = []

	if service_manager:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s == null or s.spec == null:
				continue
			var isl := _get_service_island(s)
			if isl == -1:
				continue
			if s.spec_id == &"bus_depot":
				island_depot_count[isl] = int(island_depot_count.get(isl, 0)) + 1
			elif s.spec_id == &"bus_stop":
				active_bus_stop_ids.append(s.id)
				if not bus_stops_by_island.has(isl):
					bus_stops_by_island[isl] = []
				var eff_radius := economy_manager.get_effective_service_radius(s) if economy_manager != null else float(s.coverage_radius)
				var eff_cap := float(economy_manager.get_effective_service_capacity(s)) if economy_manager != null else float(s.capacity)
				(bus_stops_by_island[isl] as Array).append({
					"service": s,
					"pos": s.center,
					"radius": eff_radius,
					"remaining_cap": eff_cap,
					"riders": 0.0,
					"rci_hits": 0,
				})

	# Pre-count RCI buildings inside each Bus Stop's coverage radius (scales stop effectiveness)
	if building_manager and not bus_stops_by_island.is_empty():
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				continue
			if b.zone_type != ZoneManager.ZoneType.RESIDENTIAL \
			and b.zone_type != ZoneManager.ZoneType.COMMERCIAL \
			and b.zone_type != ZoneManager.ZoneType.INDUSTRIAL:
				continue
			var isl := _get_building_island(b)
			if not bus_stops_by_island.has(isl):
				continue
			for stop_info: Dictionary in bus_stops_by_island[isl]:
				if b.center.distance_to(stop_info["pos"]) <= float(stop_info["radius"]):
					stop_info["rci_hits"] = int(stop_info["rci_hits"]) + 1

	# 2. Aggregate node-level supplies & demands per road island
	var island_buckets: Dictionary = {}
	var traffic_scale := economy_manager.get_traffic_scale_factor() if economy_manager != null else 1.0

	if building_manager:
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				continue
			var isl := _get_building_island(b)
			if isl == -1:
				continue
			var node_id := _snap_building_to_node(b)
			if node_id == -1:
				continue

			var bucket := _get_or_create_island_bucket(island_buckets, isl)

			match b.zone_type:
				ZoneManager.ZoneType.RESIDENTIAL:
					var pop := float(economy_manager.get_building_economy_stats(b)["pop"]) if economy_manager != null else (20.0 if b.merge_count >= 2 else 8.0)
					var workers := roundf(pop * 0.60) * traffic_scale
					var shoppers := roundf(pop * 0.55) * traffic_scale
					var total_trips := workers + shoppers
					var diverted := _apply_bus_stop_relief(b.center, isl, total_trips, bus_stops_by_island)
					if diverted > 0.0 and total_trips > 0.0:
						var keep_ratio := clampf(1.0 - (diverted / total_trips), 0.0, 1.0)
						workers *= keep_ratio
						shoppers *= keep_ratio
					_add_node_value(bucket["workers"], node_id, workers)
					_add_node_value(bucket["shoppers"], node_id, shoppers)

				ZoneManager.ZoneType.COMMERCIAL:
					var jobs := 6.0
					var cap := 10.0
					if economy_manager != null:
						var c_st := economy_manager.get_building_economy_stats(b)
						jobs = float(c_st["jobs"])
						cap = float(c_st["com_cap"])
					elif b.merge_count >= 3:
						jobs = 24.0
						cap = 38.0
					elif b.merge_count == 2:
						jobs = 15.0
						cap = 24.0
					_add_node_value(bucket["jobs"], node_id, jobs)
					_add_node_value(bucket["retail"], node_id, cap)
					_add_node_value(bucket["goods_in"], node_id, cap)

				ZoneManager.ZoneType.INDUSTRIAL:
					var jobs := 24.0 if b.merge_count >= 2 else 10.0
					var goods := 34.0 if b.merge_count >= 2 else 14.0
					if economy_manager != null:
						var i_st := economy_manager.get_building_economy_stats(b)
						jobs = float(i_st["jobs"])
						goods = float(i_st["goods"])
					_add_node_value(bucket["jobs"], node_id, jobs)
					_add_node_value(bucket["goods_out"], node_id, goods)

				ZoneManager.ZoneType.FARM:
					var jobs := maxf(3.0, roundf(b.area_sq_m / 36.0))
					var goods := maxf(4.0, roundf(b.area_sq_m / 24.0))
					_add_node_value(bucket["jobs"], node_id, jobs)
					_add_node_value(bucket["goods_out"], node_id, goods)

	if service_manager:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s == null or s.spec == null:
				continue
			var isl := _get_service_island(s)
			if isl == -1:
				continue
			var node_id := _snap_point_to_node(s.center, s.road_segment_id)
			if node_id == -1:
				continue

			var bucket := _get_or_create_island_bucket(island_buckets, isl)
			if s.spec.jobs_provided > 0:
				_add_node_value(bucket["jobs"], node_id, float(s.spec.jobs_provided))

			if s.spec_id == &"port":
				_add_node_value(bucket["goods_out"], node_id, 24.0)
				_add_node_value(bucket["exports"], node_id, 60.0)
			elif s.spec_id == &"airport":
				_add_node_value(bucket["retail"], node_id, 32.0)
				_add_node_value(bucket["exports"], node_id, 60.0)

	# Sync Bus Stop ridership into EconomyManager.service_used_capacity
	if economy_manager:
		for stop_id: int in active_bus_stop_ids:
			economy_manager.service_used_capacity[stop_id] = 0
		_stop_riders.clear()
	for isl: int in bus_stops_by_island.keys():
		for stop_info: Dictionary in bus_stops_by_island[isl]:
			var srv: ServiceBuildingManager.ServiceInstance = stop_info["service"]
			var riders_int := int(round(float(stop_info["riders"])))
			_stop_riders[srv.id] = riders_int
			if economy_manager:
				economy_manager.service_used_capacity[srv.id] = riders_int

	# 3. Route Commuters, Shoppers, and Freight on each road island
	for isl: int in island_buckets.keys():
		var bucket: Dictionary = island_buckets[isl]
		_route_trip_layer(bucket["workers"], bucket["jobs"], 1.0)
		_route_trip_layer(bucket["shoppers"], bucket["retail"], 1.0)

		# Freight goes to local Commercial stores first; leftover goods export via Port/Airport
		var freight_weight := freight_vehicle_weight * traffic_scale
		var goods_supply: Dictionary = bucket["goods_out"]
		_route_trip_layer(goods_supply, bucket["goods_in"], freight_weight)
		if not goods_supply.is_empty() and not (bucket["exports"] as Dictionary).is_empty():
			_route_trip_layer(goods_supply, bucket["exports"], freight_weight)


func _apply_bus_stop_relief(
	pt: Vector2,
	island_id: int,
	trips: float,
	bus_stops_by_island: Dictionary
) -> float:
	if trips <= 0.0 or not has_active_bus_depot_on_island(island_id):
		return 0.0
	if not bus_stops_by_island.has(island_id):
		return 0.0

	var best_stop: Dictionary = {}
	var best_dist := INF
	for stop_info: Dictionary in bus_stops_by_island[island_id]:
		if float(stop_info["remaining_cap"]) <= 0.01:
			continue
		var d := pt.distance_to(stop_info["pos"])
		if d <= float(stop_info["radius"]) and d < best_dist:
			best_dist = d
			best_stop = stop_info

	if best_stop.is_empty():
		return 0.0

	var base_eff := get_bus_stop_efficiency(island_id)
	var rci_hits := int(best_stop["rci_hits"])
	var density_mult := clampf(0.65 + 0.07 * float(rci_hits), 0.65, 1.0)
	var desired_diversion := trips * base_eff * density_mult
	var actual_diversion := minf(desired_diversion, float(best_stop["remaining_cap"]))

	best_stop["remaining_cap"] = float(best_stop["remaining_cap"]) - actual_diversion
	best_stop["riders"] = float(best_stop["riders"]) + actual_diversion
	return actual_diversion


func _route_trip_layer(
	origins: Dictionary,
	destinations: Dictionary,
	vehicle_weight: float
) -> void:
	if origins.is_empty() or destinations.is_empty():
		return

	var origin_ids: Array[int] = []
	for nid: int in origins.keys():
		if float(origins[nid]) > 0.01:
			origin_ids.append(nid)

	# Route largest trip generators first
	origin_ids.sort_custom(func(a: int, b: int) -> bool:
		return float(origins[a]) > float(origins[b])
	)

	for orig_id: int in origin_ids:
		var supply := float(origins.get(orig_id, 0.0))
		if supply <= 0.01:
			continue

		var orig_pos: Vector2 = _astar.get_point_position(orig_id)

		while supply > 0.01:
			var best_dest := -1
			var best_dist_sq := INF

			for dest_id: int in destinations.keys():
				var cap := float(destinations[dest_id])
				if cap <= 0.01:
					continue
				var d_sq := orig_pos.distance_squared_to(_astar.get_point_position(dest_id))
				if d_sq < best_dist_sq:
					best_dist_sq = d_sq
					best_dest = dest_id

			if best_dest == -1:
				break

			var dest_cap := float(destinations[best_dest])
			var flow := minf(supply, dest_cap)
			supply -= flow
			destinations[best_dest] = dest_cap - flow

			if orig_id != best_dest:
				var seg_path := _get_cached_path_segments(orig_id, best_dest)
				var traffic_units := flow * vehicle_weight
				for seg_id: int in seg_path:
					segment_volume[seg_id] = float(segment_volume.get(seg_id, 0.0)) + traffic_units

		origins[orig_id] = supply


# ==============================================================================
# Cached AStar2D Graph & Spatial Snapping Helpers
# ==============================================================================

func _ensure_graph() -> void:
	var sig := _compute_topology_signature()
	if not _graph_dirty and sig == _cached_topology_sig:
		return

	_astar.clear()
	_astar.edge_cost_mult.clear()
	_edge_to_segment.clear()
	_path_cache.clear()
	_cached_topology_sig = sig
	_graph_dirty = false

	if road_network == null:
		return

	for node_id: int in road_network.nodes.keys():
		var node: RoadNetwork.RoadNode = road_network.nodes[node_id]
		_astar.add_point(node_id, node.pos)

	for seg_id: int in road_network.segments.keys():
		var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
		if not _astar.has_point(seg.node_a) or not _astar.has_point(seg.node_b):
			continue
		if seg.node_a == seg.node_b:
			continue
		_astar.connect_points(seg.node_a, seg.node_b, true)
		var edge_key := Vector2i(mini(seg.node_a, seg.node_b), maxi(seg.node_a, seg.node_b))
		_edge_to_segment[edge_key] = seg_id
		var cost_mult := avenue_routing_cost_multiplier if seg.tier == RoadNetwork.RoadTier.FOUR_LANE else 1.0
		_astar.edge_cost_mult[edge_key] = cost_mult


func _compute_topology_signature() -> int:
	if road_network == null:
		return 0
	var sig := road_network.nodes.size() * 10007 + road_network.segments.size() * 31
	for nid: int in road_network.nodes.keys():
		sig += nid * 13
	for sid: int in road_network.segments.keys():
		var seg: RoadNetwork.RoadSegment = road_network.segments[sid]
		sig += sid * 17 + int(seg.tier) * 101
	return sig


func _get_cached_path_segments(from_node: int, to_node: int) -> PackedInt64Array:
	if from_node == to_node or not _astar.has_point(from_node) or not _astar.has_point(to_node):
		return PackedInt64Array()

	var key := Vector2i(from_node, to_node)
	if _path_cache.has(key):
		return _path_cache[key]

	var rev_key := Vector2i(to_node, from_node)
	if _path_cache.has(rev_key):
		return _path_cache[rev_key]

	var node_path := _astar.get_id_path(from_node, to_node)
	var seg_ids := PackedInt64Array()
	for i in range(node_path.size() - 1):
		var a := int(node_path[i])
		var b := int(node_path[i + 1])
		var edge_key := Vector2i(mini(a, b), maxi(a, b))
		if _edge_to_segment.has(edge_key):
			seg_ids.append(int(_edge_to_segment[edge_key]))

	_path_cache[key] = seg_ids
	return seg_ids


func _compute_segment_capacity(seg: RoadNetwork.RoadSegment) -> float:
	var w := float(seg.width) if seg != null else 4.0
	var tier_mult := avenue_capacity_multiplier if (seg != null and seg.tier == RoadNetwork.RoadTier.FOUR_LANE) else 1.0
	return maxf(24.0, w * capacity_per_road_width * tier_mult)


func _snap_building_to_node(b: BuildingManager.BuildingInstance) -> int:
	var seg_id := -1
	if zone_manager and not b.parcel_ids.is_empty():
		var first_pid := b.parcel_ids[0]
		if zone_manager.parcels.has(first_pid):
			seg_id = zone_manager.parcels[first_pid].road_segment_id
	return _snap_point_to_node(b.center, seg_id)


func _snap_point_to_node(pt: Vector2, preferred_seg_id: int = -1) -> int:
	if road_network == null or road_network.segments.is_empty():
		return -1

	var seg_id := preferred_seg_id
	if seg_id == -1 or not road_network.segments.has(seg_id):
		var hit := road_network.find_nearest_segment_point(pt, 24.0)
		if hit.is_empty():
			return -1
		if hit.has("segment") and hit["segment"] != null:
			seg_id = (hit["segment"] as RoadNetwork.RoadSegment).id
		else:
			seg_id = int(hit.get("segment_id", -1))

	if seg_id == -1 or not road_network.segments.has(seg_id):
		return -1

	var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
	var pos_a: Vector2 = road_network.nodes[seg.node_a].pos
	var pos_b: Vector2 = road_network.nodes[seg.node_b].pos
	return seg.node_a if pt.distance_squared_to(pos_a) <= pt.distance_squared_to(pos_b) else seg.node_b


func _get_or_create_island_bucket(buckets: Dictionary, island_id: int) -> Dictionary:
	if not buckets.has(island_id):
		buckets[island_id] = {
			"workers": {},
			"jobs": {},
			"shoppers": {},
			"retail": {},
			"goods_out": {},
			"goods_in": {},
			"exports": {},
		}
	return buckets[island_id]


func _add_node_value(dict: Dictionary, node_id: int, amount: float) -> void:
	if amount <= 0.0:
		return
	dict[node_id] = float(dict.get(node_id, 0.0)) + amount


func _get_building_island(b: BuildingManager.BuildingInstance) -> int:
	if zone_manager and not b.parcel_ids.is_empty():
		var first_pid := b.parcel_ids[0]
		if zone_manager.parcels.has(first_pid):
			var p: ZoneManager.Parcel = zone_manager.parcels[first_pid]
			var isl := road_network.get_segment_island(p.road_segment_id)
			if isl != -1:
				return isl
	var lookup := road_network.find_island_at_point(b.center, 22.0)
	return int(lookup.get("island_id", -1))


func _get_service_island(s: ServiceBuildingManager.ServiceInstance) -> int:
	var isl := road_network.get_segment_island(s.road_segment_id)
	if isl != -1:
		return isl
	var lookup := road_network.find_island_at_point(s.center, 22.0)
	return int(lookup.get("island_id", -1))

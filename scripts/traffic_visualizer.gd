extends Node3D
class_name TrafficVisualizer

const MAX_CARS := 120
const MAX_TRUCKS := 32
const MAX_BUSES := 20

const CAR_HALF_LEN := 1.30
const TRUCK_HALF_LEN := 1.65
const BUS_HALF_LEN := 1.75
const MIN_STOP_GAP := 1.05
const FOLLOW_LOOKAHEAD := 8.5

const CAR_COLORS := [
	Color(0.82, 0.24, 0.22),
	Color(0.22, 0.42, 0.72),
	Color(0.92, 0.92, 0.90),
	Color(0.28, 0.30, 0.34),
	Color(0.85, 0.72, 0.24),
	Color(0.24, 0.56, 0.42),
]

const TRUCK_COLORS := [
	Color(0.92, 0.92, 0.90),
	Color(0.78, 0.25, 0.21),
	Color(0.21, 0.46, 0.74),
	Color(0.84, 0.62, 0.20),
	Color(0.68, 0.70, 0.73),
]

const BUS_COLOR := Color(0.92, 0.64, 0.22)

@export var road_network: RoadNetwork
@export var zone_manager: ZoneManager
@export var service_manager: ServiceBuildingManager
@export var economy_manager: EconomyManager
@export var traffic_manager: TrafficManager

var _car_meshes: Array[ArrayMesh] = []
var _truck_meshes: Array[ArrayMesh] = []
var _bus_mesh: ArrayMesh

var _car_pool: Dictionary
var _truck_pool: Dictionary
var _bus_pool: Dictionary

var _node_adj: Dictionary = {}
var _seg_bridges: Dictionary = {}
var _seg_bus_stops: Dictionary = {}
var _freight_segments: Dictionary = {}
var _topology_dirty: bool = true
var _cached_sig: int = -1

# Pre-step spatial lane cache for headway & queueing (keyed by seg_id * 4 + dir_bit * 2 + eff_lane)
var _lane_cache: Dictionary = {}
var _entered_lane_min_dist: Dictionary = {}
var _snap_v_type := PackedInt32Array()
var _snap_slot := PackedInt32Array()
var _snap_dist := PackedFloat32Array()
var _snap_speed := PackedFloat32Array()
var _snap_half_len := PackedFloat32Array()

var _rng := RandomNumberGenerator.new()
var _spawn_timer: float = 0.5
var _feature_refresh_timer: float = 0.0
var _did_initial_burst: bool = false


func _ready() -> void:
	_rng.randomize()

	var total_cap := MAX_CARS + MAX_TRUCKS + MAX_BUSES
	_snap_v_type.resize(total_cap)
	_snap_slot.resize(total_cap)
	_snap_dist.resize(total_cap)
	_snap_speed.resize(total_cap)
	_snap_half_len.resize(total_cap)

	for c: Color in CAR_COLORS:
		_car_meshes.append(_build_car_mesh(c))
	for c: Color in TRUCK_COLORS:
		_truck_meshes.append(_build_truck_mesh(c))
	_bus_mesh = _build_bus_mesh(BUS_COLOR)

	_car_pool = _create_pool("Car", MAX_CARS, _car_meshes[0])
	_truck_pool = _create_pool("Truck", MAX_TRUCKS, _truck_meshes[0])
	_bus_pool = _create_pool("Bus", MAX_BUSES, _bus_mesh)

	_auto_resolve_references.call_deferred()


func _auto_resolve_references() -> void:
	var root := get_tree().current_scene
	if root != null:
		if road_network == null:
			road_network = root.find_child("RoadNetwork", true, false) as RoadNetwork
		if zone_manager == null:
			zone_manager = root.find_child("ZoneManager", true, false) as ZoneManager
		if service_manager == null:
			service_manager = root.find_child("ServiceBuildingManager", true, false) as ServiceBuildingManager
		if economy_manager == null:
			economy_manager = root.find_child("EconomyManager", true, false) as EconomyManager
		if traffic_manager == null and economy_manager != null:
			traffic_manager = economy_manager.traffic_manager
		if traffic_manager == null:
			traffic_manager = root.find_child("TrafficManager", true, false) as TrafficManager

	_bind_signals()
	if traffic_manager != null and traffic_manager.segment_volume.is_empty() and road_network != null and not road_network.segments.is_empty():
		traffic_manager.simulate_traffic()


func _bind_signals() -> void:
	if road_network != null:
		if not road_network.road_added.is_connected(_on_road_changed):
			road_network.road_added.connect(_on_road_changed)
		if not road_network.road_removed.is_connected(_on_road_changed):
			road_network.road_removed.connect(_on_road_changed)
		if not road_network.road_upgraded.is_connected(_on_road_changed):
			road_network.road_upgraded.connect(_on_road_changed)
	if economy_manager != null:
		if not economy_manager.economy_updated.is_connected(_on_economy_updated):
			economy_manager.economy_updated.connect(_on_economy_updated)


func _on_road_changed(_seg_id: int) -> void:
	_topology_dirty = true


func _on_economy_updated() -> void:
	_refresh_roadside_features()


func clear_all() -> void:
	_clear_pool(_car_pool)
	_clear_pool(_truck_pool)
	_clear_pool(_bus_pool)
	_lane_cache.clear()
	_entered_lane_min_dist.clear()
	_topology_dirty = true
	_did_initial_burst = false


func _process(delta: float) -> void:
	if not visible or road_network == null:
		return

	_ensure_topology()

	if road_network.segments.is_empty():
		_clear_pool(_car_pool)
		_clear_pool(_truck_pool)
		_clear_pool(_bus_pool)
		_did_initial_burst = false
		return

	var targets := _compute_target_counts()

	if not _did_initial_burst:
		_did_initial_burst = true
		_burst_spawn(targets)

	if economy_manager != null and economy_manager.sim_speed == EconomyManager.SimSpeed.PAUSED:
		return

	var speed_mult := 1.0
	if economy_manager != null and economy_manager.sim_speed == EconomyManager.SimSpeed.FAST:
		speed_mult = 2.5

	var sim_dt := minf(delta, 0.1) * speed_mult

	_feature_refresh_timer += sim_dt
	if _feature_refresh_timer >= 2.0:
		_feature_refresh_timer = 0.0
		_refresh_roadside_features()

	_spawn_timer += sim_dt
	if _spawn_timer >= 0.45:
		_spawn_timer = 0.0
		_maintain_population(targets)

	_rebuild_lane_cache()
	_entered_lane_min_dist.clear()

	_step_pool(_car_pool, sim_dt, 0, targets["cars"])
	_step_pool(_truck_pool, sim_dt, 1, targets["trucks"])
	_step_pool(_bus_pool, sim_dt, 2, targets["buses"])


func _burst_spawn(targets: Dictionary) -> void:
	for _i in range(mini(24, int(targets["cars"]))):
		if not _spawn_vehicle(_car_pool, 0):
			break
	for _i in range(mini(8, int(targets["trucks"]))):
		if not _spawn_vehicle(_truck_pool, 1):
			break
	for _i in range(mini(6, int(targets["buses"]))):
		if not _spawn_vehicle(_bus_pool, 2):
			break


# ==============================================================================
# Pool Management & Spawning
# ==============================================================================

func _create_pool(prefix: String, capacity: int, default_mesh: ArrayMesh) -> Dictionary:
	var active := PackedByteArray()
	active.resize(capacity)
	var seg_id := PackedInt32Array()
	seg_id.resize(capacity)
	var dir_sign := PackedInt32Array()
	dir_sign.resize(capacity)
	var lane_idx := PackedInt32Array()
	lane_idx.resize(capacity)
	var next_seg_id := PackedInt32Array()
	next_seg_id.resize(capacity)
	var next_lane_idx := PackedInt32Array()
	next_lane_idx.resize(capacity)
	var dist := PackedFloat32Array()
	dist.resize(capacity)
	var speed := PackedFloat32Array()
	speed.resize(capacity)
	var stop_timer := PackedFloat32Array()
	stop_timer.resize(capacity)
	var last_stop_id := PackedInt32Array()
	last_stop_id.resize(capacity)
	var nodes: Array[MeshInstance3D] = []

	for i in range(capacity):
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [prefix, i]
		mi.mesh = default_mesh
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		nodes.append(mi)

	return {
		"capacity": capacity,
		"active": active,
		"seg_id": seg_id,
		"dir_sign": dir_sign,
		"lane_idx": lane_idx,
		"next_seg_id": next_seg_id,
		"next_lane_idx": next_lane_idx,
		"dist": dist,
		"speed": speed,
		"stop_timer": stop_timer,
		"last_stop_id": last_stop_id,
		"nodes": nodes,
	}


func _clear_pool(pool: Dictionary) -> void:
	if pool.is_empty():
		return
	var active: PackedByteArray = pool["active"]
	active.fill(0)
	var nodes: Array[MeshInstance3D] = pool["nodes"]
	for mi: MeshInstance3D in nodes:
		if is_instance_valid(mi):
			mi.visible = false


func _count_active(pool: Dictionary) -> int:
	var active: PackedByteArray = pool["active"]
	var count := 0
	for i in range(active.size()):
		if active[i] != 0:
			count += 1
	return count


func _half_length_for_type(v_type: int) -> float:
	if v_type == 1:
		return TRUCK_HALF_LEN
	if v_type == 2:
		return BUS_HALF_LEN
	return CAR_HALF_LEN


func _is_four_lane(seg: RoadNetwork.RoadSegment) -> bool:
	return seg != null and seg.tier == RoadNetwork.RoadTier.FOUR_LANE


func _effective_lane_for_segment(seg: RoadNetwork.RoadSegment, raw_lane: int) -> int:
	return clampi(raw_lane, 0, 1) if _is_four_lane(seg) else 0


func _get_lane_offset(seg: RoadNetwork.RoadSegment, raw_lane: int) -> float:
	if seg == null:
		return 1.0
	if _is_four_lane(seg):
		# Inner passing lane (0.145 * width) vs outer curb lane (0.365 * width)
		return seg.width * (0.365 if raw_lane == 1 else 0.145)
	return seg.width * 0.225


func _pick_lane_for_segment(seg: RoadNetwork.RoadSegment, v_type: int) -> int:
	if not _is_four_lane(seg):
		return 0
	# Buses stay in the outer curb lane so they align with roadside Bus Stops
	if v_type == 2:
		return 1
	# Trucks favor the outer lane; passenger cars split between inner and outer lanes
	if v_type == 1:
		return 1 if _rng.randf() < 0.80 else 0
	return 0 if _rng.randf() < 0.55 else 1


func _make_lane_key(seg_id: int, dir_s: int, eff_lane: int) -> int:
	return seg_id * 4 + (2 if dir_s == 1 else 0) + eff_lane


func _get_congestion_speed_factor(seg_id: int) -> float:
	if traffic_manager != null:
		var cong := traffic_manager.get_segment_congestion(seg_id)
		if cong > 0.85:
			return clampf(1.25 - cong * 0.45, 0.42, 1.0)
	return 1.0


func _compute_target_counts() -> Dictionary:
	var seg_count := road_network.segments.size()
	if seg_count == 0:
		return { "cars": 0, "trucks": 0, "buses": 0 }

	if traffic_manager == null:
		return {
			"cars": mini(MAX_CARS, seg_count * 2),
			"trucks": mini(MAX_TRUCKS, seg_count),
			"buses": 0,
		}

	if traffic_manager.segment_volume.is_empty():
		traffic_manager.simulate_traffic()

	var total_vol := 0.0
	var active_segs := 0
	var peak_cong := 0.0
	for seg_id_key: Variant in traffic_manager.segment_volume.keys():
		var sid := int(seg_id_key)
		var v := float(traffic_manager.segment_volume[sid])
		if v > 0.01:
			total_vol += v
			active_segs += 1
			peak_cong = maxf(peak_cong, traffic_manager.get_segment_congestion(sid))

	# Sum total effective lane-length so short village roads never pack wall-to-wall
	var total_lane_len := 0.0
	for seg: RoadNetwork.RoadSegment in road_network.segments.values():
		if not road_network.nodes.has(seg.node_a) or not road_network.nodes.has(seg.node_b):
			continue
		var a: Vector2 = road_network.nodes[seg.node_a].pos
		var b: Vector2 = road_network.nodes[seg.node_b].pos
		total_lane_len += a.distance_to(b) * (2.0 if _is_four_lane(seg) else 1.0)

	var pop := economy_manager.population if economy_manager != null else 0
	var goods := economy_manager.industrial_goods if economy_manager != null else 0

	var target_cars := 0
	if active_segs > 0 or pop > 0:
		var pop_t := pow(clampf(float(pop) / 4500.0, 0.0, 1.0), 0.68)
		var pop_cars := clampi(int(round(lerpf(3.0, float(MAX_CARS), pop_t))), 2, MAX_CARS)
		var vol_cars := clampi(int(round(total_vol * 0.16)), 2, MAX_CARS) if active_segs > 0 else pop_cars
		var meters_per_car := 11.5 if peak_cong > 0.85 else 18.0
		var road_cap_cars := clampi(int(round(total_lane_len / meters_per_car)), 2, MAX_CARS)
		target_cars = clampi(mini(mini(pop_cars, vol_cars), road_cap_cars), 2, MAX_CARS)
	else:
		target_cars = clampi(int(round(total_lane_len / 55.0)), 1, 4)

	var target_trucks := 0
	if not _freight_segments.is_empty() and (goods > 0 or active_segs > 0):
		var goods_t := pow(clampf(float(goods) / 600.0, 0.0, 1.0), 0.72)
		var goods_trucks := clampi(int(round(lerpf(1.0, float(MAX_TRUCKS), goods_t))), 1, MAX_TRUCKS)
		var road_cap_trucks := clampi(int(round(total_lane_len / 55.0)), 1, MAX_TRUCKS)
		target_trucks = clampi(mini(goods_trucks, road_cap_trucks), 1, MAX_TRUCKS)

	var active_bus_stops := 0
	if service_manager != null:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s != null and s.spec_id == &"bus_stop":
				var isl := road_network.get_segment_island(s.road_segment_id)
				if traffic_manager.has_active_bus_depot_on_island(isl):
					active_bus_stops += 1

	var target_buses := 0
	if active_bus_stops > 0:
		target_buses = clampi(active_bus_stops * 2, 2, MAX_BUSES)

	return {
		"cars": target_cars,
		"trucks": target_trucks,
		"buses": target_buses,
	}


func _maintain_population(targets: Dictionary) -> void:
	var active_cars := _count_active(_car_pool)
	var to_spawn_cars := mini(4, int(targets["cars"]) - active_cars)
	for _i in range(to_spawn_cars):
		if not _spawn_vehicle(_car_pool, 0):
			break

	var active_trucks := _count_active(_truck_pool)
	var to_spawn_trucks := mini(2, int(targets["trucks"]) - active_trucks)
	for _i in range(to_spawn_trucks):
		if not _spawn_vehicle(_truck_pool, 1):
			break

	var active_buses := _count_active(_bus_pool)
	var to_spawn_buses := mini(2, int(targets["buses"]) - active_buses)
	for _i in range(to_spawn_buses):
		if not _spawn_vehicle(_bus_pool, 2):
			break


func _spawn_vehicle(pool: Dictionary, v_type: int) -> bool:
	var active: PackedByteArray = pool["active"]
	var slot := -1
	for i in range(active.size()):
		if active[i] == 0:
			slot = i
			break
	if slot == -1:
		return false

	var seg_id := _pick_spawn_segment(v_type)
	if seg_id == -1 or not road_network.segments.has(seg_id):
		return false

	var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
	var p0: Vector2 = road_network.nodes[seg.node_a].pos
	var p1: Vector2 = road_network.nodes[seg.node_b].pos
	var seg_len := p0.distance_to(p1)
	if seg_len < 1.2:
		return false

	var dir_s := 1 if _rng.randf() < 0.5 else -1
	var turn_dist := minf(1.85, seg_len * 0.35)
	var start_dist := turn_dist
	var chosen_lane := _pick_lane_for_segment(seg, v_type)

	if not _is_lane_clear(seg_id, dir_s, chosen_lane, start_dist, v_type):
		if _is_four_lane(seg) and v_type != 2 and _is_lane_clear(seg_id, dir_s, 1 - chosen_lane, start_dist, v_type):
			chosen_lane = 1 - chosen_lane
		else:
			dir_s = -dir_s
			if not _is_lane_clear(seg_id, dir_s, chosen_lane, start_dist, v_type):
				return false

	var end_node := seg.node_b if dir_s == 1 else seg.node_a
	var next_seg := _choose_next_segment(seg_id, end_node, v_type)
	var next_lane := 0
	if next_seg != -1 and road_network.segments.has(next_seg):
		next_lane = _pick_lane_for_segment(road_network.segments[next_seg], v_type)
	else:
		next_lane = chosen_lane

	var nodes: Array[MeshInstance3D] = pool["nodes"]
	var mi := nodes[slot]
	var spd := _rng.randf_range(5.8, 7.2)
	if v_type == 0:
		mi.mesh = _car_meshes[_rng.randi_range(0, _car_meshes.size() - 1)]
		spd = _rng.randf_range(7.2, 9.6)
	elif v_type == 1:
		mi.mesh = _truck_meshes[_rng.randi_range(0, _truck_meshes.size() - 1)]
		spd = _rng.randf_range(5.4, 6.8)
	else:
		mi.mesh = _bus_mesh

	var seg_ids: PackedInt32Array = pool["seg_id"]
	var dir_signs: PackedInt32Array = pool["dir_sign"]
	var lane_indices: PackedInt32Array = pool["lane_idx"]
	var next_seg_ids: PackedInt32Array = pool["next_seg_id"]
	var next_lane_indices: PackedInt32Array = pool["next_lane_idx"]
	var dists: PackedFloat32Array = pool["dist"]
	var speeds: PackedFloat32Array = pool["speed"]
	var stop_timers: PackedFloat32Array = pool["stop_timer"]
	var last_stop_ids: PackedInt32Array = pool["last_stop_id"]

	active[slot] = 1
	seg_ids[slot] = seg_id
	dir_signs[slot] = dir_s
	lane_indices[slot] = chosen_lane
	next_seg_ids[slot] = next_seg
	next_lane_indices[slot] = next_lane
	dists[slot] = start_dist
	speeds[slot] = spd
	stop_timers[slot] = 0.0
	last_stop_ids[slot] = -1

	_place_vehicle_on_segment(mi, seg, seg_id, dir_s, chosen_lane, next_seg, next_lane, start_dist)
	mi.visible = true
	return true


func _place_vehicle_on_segment(
	mi: MeshInstance3D,
	seg: RoadNetwork.RoadSegment,
	seg_id: int,
	dir_s: int,
	cur_lane: int,
	next_id: int,
	nxt_lane: int,
	d_cur: float
) -> void:
	var start_node := seg.node_a if dir_s == 1 else seg.node_b
	var end_node := seg.node_b if dir_s == 1 else seg.node_a
	if not road_network.nodes.has(start_node) or not road_network.nodes.has(end_node):
		return

	var p0: Vector2 = road_network.nodes[start_node].pos
	var p1: Vector2 = road_network.nodes[end_node].pos
	var seg_vec := p1 - p0
	var seg_len := seg_vec.length()
	if seg_len < 0.25:
		return

	var fwd := seg_vec / seg_len
	var right := Vector2(-fwd.y, fwd.x)
	var lane_off := _get_lane_offset(seg, cur_lane)
	var turn_dist := minf(1.85, seg_len * 0.35)
	var pos2 := p0 + fwd * d_cur + right * lane_off
	var heading2 := fwd

	if d_cur > seg_len - turn_dist and turn_dist > 0.05:
		var u := clampf((d_cur - (seg_len - turn_dist)) / turn_dist, 0.0, 1.0)
		var p_in := p0 + fwd * (seg_len - turn_dist) + right * lane_off
		if next_id != -1 and next_id != seg_id and road_network.segments.has(next_id):
			var nseg: RoadNetwork.RoadSegment = road_network.segments[next_id]
			var next_other := nseg.node_b if nseg.node_a == end_node else nseg.node_a
			if road_network.nodes.has(next_other):
				var out_vec: Vector2 = road_network.nodes[next_other].pos - p1
				var out_len := out_vec.length()
				if out_len > 0.1:
					var out_fwd := out_vec / out_len
					var out_right := Vector2(-out_fwd.y, out_fwd.x)
					var out_lane_off := _get_lane_offset(nseg, nxt_lane)
					var p_out := p1 + out_fwd * minf(1.85, out_len * 0.35) + out_right * out_lane_off
					var one_m_u := 1.0 - u
					pos2 = one_m_u * one_m_u * p_in + 2.0 * one_m_u * u * p1 + u * u * p_out
					var tang := 2.0 * one_m_u * (p1 - p_in) + 2.0 * u * (p_out - p1)
					heading2 = tang.normalized() if tang.length_squared() > 0.0001 else fwd
		else:
			var ang := u * PI
			pos2 = (p1 - fwd * turn_dist) + right * (cos(ang) * lane_off) + fwd * (sin(ang) * turn_dist)
			var tang := -right * (PI * lane_off * sin(ang)) + fwd * (PI * turn_dist * cos(ang))
			heading2 = tang.normalized() if tang.length_squared() > 0.0001 else fwd

	var t_along_ab := (d_cur / seg_len) if dir_s == 1 else (1.0 - d_cur / seg_len)
	var y_elev := _sample_road_elevation(seg_id, clampf(t_along_ab, 0.0, 1.0))
	var fwd3 := Vector3(heading2.x, 0.0, heading2.y)
	var xform := Transform3D.IDENTITY
	if fwd3.length_squared() > 0.0001:
		xform.basis = Basis.looking_at(fwd3.normalized(), Vector3.UP)
	xform.origin = Vector3(pos2.x, y_elev, pos2.y)
	mi.transform = xform


func _pick_spawn_segment(v_type: int) -> int:
	var candidates: Array[int] = []
	var weights: Array[float] = []
	var total_w := 0.0

	for seg_id: int in road_network.segments.keys():
		var isl := road_network.get_segment_island(seg_id)
		if v_type == 2:
			if traffic_manager == null or not traffic_manager.has_active_bus_depot_on_island(isl):
				continue

		var vol := traffic_manager.get_segment_volume(seg_id) if traffic_manager != null else 10.0
		var w := maxf(1.0, vol)
		if v_type == 1 and _freight_segments.has(seg_id):
			w *= 3.5
		elif v_type == 2 and _seg_bus_stops.has(seg_id):
			w *= 3.0

		candidates.append(seg_id)
		weights.append(w)
		total_w += w

	if candidates.is_empty():
		return -1

	var roll := _rng.randf() * total_w
	var accum := 0.0
	for i in range(candidates.size()):
		accum += weights[i]
		if roll <= accum:
			return candidates[i]

	return candidates[candidates.size() - 1]


func _is_lane_clear(seg_id: int, dir_s: int, target_lane: int, target_dist: float, v_type: int) -> bool:
	var seg: RoadNetwork.RoadSegment = road_network.segments.get(seg_id, null)
	var eff_target_lane := _effective_lane_for_segment(seg, target_lane)
	var my_half_len := _half_length_for_type(v_type)
	var pools: Array[Dictionary] = [_car_pool, _truck_pool, _bus_pool]
	for p_type in range(pools.size()):
		var p: Dictionary = pools[p_type]
		var act: PackedByteArray = p["active"]
		var s_ids: PackedInt32Array = p["seg_id"]
		var dirs: PackedInt32Array = p["dir_sign"]
		var lanes: PackedInt32Array = p["lane_idx"]
		var dists: PackedFloat32Array = p["dist"]
		var req_center_gap := my_half_len + _half_length_for_type(p_type) + MIN_STOP_GAP + 0.6
		for i in range(act.size()):
			if act[i] != 0 and s_ids[i] == seg_id and dirs[i] == dir_s:
				if _effective_lane_for_segment(seg, lanes[i]) == eff_target_lane:
					if absf(dists[i] - target_dist) < req_center_gap:
						return false
	return true


# ==============================================================================
# Spatial Lane Cache & Headway Lookahead
# ==============================================================================

func _rebuild_lane_cache() -> void:
	_lane_cache.clear()
	var snap_idx := 0
	var pools: Array[Dictionary] = [_car_pool, _truck_pool, _bus_pool]

	for v_type in range(pools.size()):
		var pool: Dictionary = pools[v_type]
		var active: PackedByteArray = pool["active"]
		var seg_ids: PackedInt32Array = pool["seg_id"]
		var dir_signs: PackedInt32Array = pool["dir_sign"]
		var lane_indices: PackedInt32Array = pool["lane_idx"]
		var dists: PackedFloat32Array = pool["dist"]
		var speeds: PackedFloat32Array = pool["speed"]
		var stop_timers: PackedFloat32Array = pool["stop_timer"]
		var half_len := _half_length_for_type(v_type)

		for i in range(active.size()):
			if active[i] == 0:
				continue
			var s_id := seg_ids[i]
			var d_s := dir_signs[i]
			var seg: RoadNetwork.RoadSegment = road_network.segments.get(s_id, null)
			var eff_lane := _effective_lane_for_segment(seg, lane_indices[i])
			var eff_spd := 0.0 if stop_timers[i] > 0.0 else speeds[i] * _get_congestion_speed_factor(s_id)

			_snap_v_type[snap_idx] = v_type
			_snap_slot[snap_idx] = i
			_snap_dist[snap_idx] = dists[i]
			_snap_speed[snap_idx] = eff_spd
			_snap_half_len[snap_idx] = half_len

			var lane_key := _make_lane_key(s_id, d_s, eff_lane)
			if not _lane_cache.has(lane_key):
				_lane_cache[lane_key] = PackedInt32Array([snap_idx])
			else:
				var bucket: PackedInt32Array = _lane_cache[lane_key]
				bucket.append(snap_idx)
				_lane_cache[lane_key] = bucket

			snap_idx += 1


# Returns Vector2(closest_bumper_gap, leader_effective_speed); x == INF if clear within FOLLOW_LOOKAHEAD.
func _find_leader_ahead(
	v_type: int,
	slot: int,
	my_half_len: float,
	seg_id: int,
	dir_s: int,
	eff_lane: int,
	cur_dist: float,
	seg_len: float,
	next_id: int,
	nxt_lane: int,
	end_node: int,
	turn_dist: float
) -> Vector2:
	var best_bumper_gap := INF
	var best_leader_speed := 0.0

	# 1. Vehicles ahead in the current segment, direction & lane
	var lane_key := _make_lane_key(seg_id, dir_s, eff_lane)
	if _lane_cache.has(lane_key):
		var indices: PackedInt32Array = _lane_cache[lane_key]
		for idx: int in indices:
			if _snap_v_type[idx] == v_type and _snap_slot[idx] == slot:
				continue
			var c_gap := _snap_dist[idx] - cur_dist
			if c_gap < 0.0:
				continue
			if is_zero_approx(c_gap):
				if v_type > _snap_v_type[idx] or (v_type == _snap_v_type[idx] and slot > _snap_slot[idx]):
					continue
			var b_gap := c_gap - (my_half_len + _snap_half_len[idx])
			if b_gap < FOLLOW_LOOKAHEAD and b_gap < best_bumper_gap:
				best_bumper_gap = b_gap
				best_leader_speed = _snap_speed[idx]

	# 2. Look ahead past the upcoming intersection or dead-end U-turn
	var rem_on_seg := seg_len - cur_dist
	if rem_on_seg < FOLLOW_LOOKAHEAD + my_half_len + BUS_HALF_LEN:
		if next_id != -1 and next_id != seg_id and road_network.segments.has(next_id):
			var nseg: RoadNetwork.RoadSegment = road_network.segments[next_id]
			var next_dir := 1 if nseg.node_a == end_node else -1
			var next_eff_lane := _effective_lane_for_segment(nseg, nxt_lane)
			var next_key := _make_lane_key(next_id, next_dir, next_eff_lane)
			if _lane_cache.has(next_key):
				var n_indices: PackedInt32Array = _lane_cache[next_key]
				for idx: int in n_indices:
					var c_gap := rem_on_seg + _snap_dist[idx]
					var b_gap := c_gap - (my_half_len + _snap_half_len[idx])
					if b_gap < FOLLOW_LOOKAHEAD and b_gap < best_bumper_gap:
						best_bumper_gap = b_gap
						best_leader_speed = _snap_speed[idx]
		elif next_id == -1:
			var opp_key := _make_lane_key(seg_id, -dir_s, eff_lane)
			if _lane_cache.has(opp_key):
				var o_indices: PackedInt32Array = _lane_cache[opp_key]
				for idx: int in o_indices:
					var other_dist := _snap_dist[idx]
					if other_dist < turn_dist * 0.5:
						continue
					var c_gap := rem_on_seg + maxf(0.0, other_dist - turn_dist)
					var b_gap := c_gap - (my_half_len + _snap_half_len[idx])
					if b_gap < FOLLOW_LOOKAHEAD and b_gap < best_bumper_gap:
						best_bumper_gap = b_gap
						best_leader_speed = _snap_speed[idx]

	return Vector2(best_bumper_gap, best_leader_speed)


# ==============================================================================
# Simulation Step & Smooth Path / Intersection Evaluation
# ==============================================================================

func _step_pool(pool: Dictionary, sim_dt: float, v_type: int, target_count: int) -> void:
	var active: PackedByteArray = pool["active"]
	var seg_ids: PackedInt32Array = pool["seg_id"]
	var dir_signs: PackedInt32Array = pool["dir_sign"]
	var lane_indices: PackedInt32Array = pool["lane_idx"]
	var next_seg_ids: PackedInt32Array = pool["next_seg_id"]
	var next_lane_indices: PackedInt32Array = pool["next_lane_idx"]
	var dists: PackedFloat32Array = pool["dist"]
	var speeds: PackedFloat32Array = pool["speed"]
	var stop_timers: PackedFloat32Array = pool["stop_timer"]
	var last_stop_ids: PackedInt32Array = pool["last_stop_id"]
	var nodes: Array[MeshInstance3D] = pool["nodes"]

	var current_active := _count_active(pool)
	var my_half_len := _half_length_for_type(v_type)

	for i in range(active.size()):
		var mi := nodes[i]
		if active[i] == 0:
			if mi.visible:
				mi.visible = false
			continue

		var seg_id := seg_ids[i]
		if not road_network.segments.has(seg_id):
			active[i] = 0
			mi.visible = false
			current_active -= 1
			continue

		var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
		var dir_s := dir_signs[i]
		var eff_lane := _effective_lane_for_segment(seg, lane_indices[i])
		lane_indices[i] = eff_lane

		var start_node := seg.node_a if dir_s == 1 else seg.node_b
		var end_node := seg.node_b if dir_s == 1 else seg.node_a

		if not road_network.nodes.has(start_node) or not road_network.nodes.has(end_node):
			active[i] = 0
			mi.visible = false
			current_active -= 1
			continue

		var p0: Vector2 = road_network.nodes[start_node].pos
		var p1: Vector2 = road_network.nodes[end_node].pos
		var seg_vec := p1 - p0
		var seg_len := seg_vec.length()
		if seg_len < 0.25:
			active[i] = 0
			mi.visible = false
			current_active -= 1
			continue

		var fwd := seg_vec / seg_len
		var right := Vector2(-fwd.y, fwd.x)
		var lane_off := _get_lane_offset(seg, eff_lane)
		var turn_dist := minf(1.85, seg_len * 0.35)

		var st_timer := stop_timers[i]
		if st_timer > 0.0:
			st_timer = maxf(0.0, st_timer - sim_dt)
			stop_timers[i] = st_timer
		else:
			var cur_dist := dists[i]
			var eff_speed := speeds[i] * _get_congestion_speed_factor(seg_id)
			var leader_info := _find_leader_ahead(
				v_type,
				i,
				my_half_len,
				seg_id,
				dir_s,
				eff_lane,
				cur_dist,
				seg_len,
				next_seg_ids[i],
				next_lane_indices[i],
				end_node,
				turn_dist
			)
			var bumper_gap := leader_info.x
			var leader_speed := leader_info.y
			var max_step := INF

			if bumper_gap < FOLLOW_LOOKAHEAD:
				var t := clampf((bumper_gap - MIN_STOP_GAP) / (FOLLOW_LOOKAHEAD - MIN_STOP_GAP), 0.0, 1.0)
				var follow_speed := lerpf(0.0, leader_speed, clampf(t * 1.35, 0.0, 1.0))
				eff_speed = lerpf(follow_speed, eff_speed, t)
				max_step = maxf(0.0, bumper_gap - MIN_STOP_GAP)

			var step_dist := minf(eff_speed * sim_dt, max_step)
			var d := cur_dist + step_dist

			if v_type == 2 and _seg_bus_stops.has(seg_id):
				var cur_approx_pos := p0 + fwd * clampf(d, 0.0, seg_len)
				var stops: Array = _seg_bus_stops[seg_id]
				for stop_entry: Dictionary in stops:
					var stop_id := int(stop_entry["id"])
					if stop_id == last_stop_ids[i]:
						continue
					if cur_approx_pos.distance_to(stop_entry["pos"]) <= 3.6:
						last_stop_ids[i] = stop_id
						stop_timers[i] = 1.2
						break

			if d >= seg_len:
				if current_active > target_count:
					active[i] = 0
					mi.visible = false
					current_active -= 1
					continue

				var next_id := next_seg_ids[i]
				if next_id != -1 and next_id != seg_id and road_network.segments.has(next_id):
					var nseg: RoadNetwork.RoadSegment = road_network.segments[next_id]
					var next_dir := 1 if nseg.node_a == end_node else -1
					var next_other := nseg.node_b if next_dir == 1 else nseg.node_a
					var next_len: float = road_network.nodes[end_node].pos.distance_to(road_network.nodes[next_other].pos)
					var next_turn := minf(1.85, next_len * 0.35)
					var enter_d := minf(next_turn, next_len * 0.5)
					var enter_lane := _effective_lane_for_segment(nseg, next_lane_indices[i])
					var next_lane_key := _make_lane_key(next_id, next_dir, enter_lane)

					var blocked_entry := false
					if _entered_lane_min_dist.has(next_lane_key):
						var prev_entry: Vector2 = _entered_lane_min_dist[next_lane_key]
						if prev_entry.x - enter_d < my_half_len + prev_entry.y + MIN_STOP_GAP:
							blocked_entry = true

					if blocked_entry:
						d = maxf(cur_dist, seg_len - 0.02)
					else:
						if not _entered_lane_min_dist.has(next_lane_key) or enter_d < (_entered_lane_min_dist[next_lane_key] as Vector2).x:
							_entered_lane_min_dist[next_lane_key] = Vector2(enter_d, my_half_len)

						seg_id = next_id
						dir_s = next_dir
						eff_lane = enter_lane
						d = enter_d
						seg_ids[i] = seg_id
						dir_signs[i] = dir_s
						lane_indices[i] = eff_lane

						var following_seg := _choose_next_segment(seg_id, next_other, v_type)
						next_seg_ids[i] = following_seg
						if following_seg != -1 and road_network.segments.has(following_seg):
							next_lane_indices[i] = _pick_lane_for_segment(road_network.segments[following_seg], v_type)
						else:
							next_lane_indices[i] = eff_lane

						seg = nseg
						start_node = end_node
						end_node = next_other
						p0 = road_network.nodes[start_node].pos
						p1 = road_network.nodes[end_node].pos
						seg_len = p0.distance_to(p1)
						fwd = (p1 - p0) / maxf(0.01, seg_len)
						right = Vector2(-fwd.y, fwd.x)
						lane_off = _get_lane_offset(seg, eff_lane)
						turn_dist = minf(1.85, seg_len * 0.35)
				else:
					var opp_lane_key := _make_lane_key(seg_id, -dir_s, eff_lane)
					var blocked_uturn := false
					if _entered_lane_min_dist.has(opp_lane_key):
						var prev_entry: Vector2 = _entered_lane_min_dist[opp_lane_key]
						if prev_entry.x - turn_dist < my_half_len + prev_entry.y + MIN_STOP_GAP:
							blocked_uturn = true

					if blocked_uturn:
						d = maxf(cur_dist, seg_len - 0.02)
					else:
						if not _entered_lane_min_dist.has(opp_lane_key) or turn_dist < (_entered_lane_min_dist[opp_lane_key] as Vector2).x:
							_entered_lane_min_dist[opp_lane_key] = Vector2(turn_dist, my_half_len)

						dir_s = -dir_s
						dir_signs[i] = dir_s
						d = turn_dist

						var following_seg := _choose_next_segment(seg_id, start_node, v_type)
						next_seg_ids[i] = following_seg
						if following_seg != -1 and road_network.segments.has(following_seg):
							next_lane_indices[i] = _pick_lane_for_segment(road_network.segments[following_seg], v_type)
						else:
							next_lane_indices[i] = eff_lane

						var tmp_p := p0
						p0 = p1
						p1 = tmp_p
						fwd = -fwd
						right = -right

			dists[i] = d

		var d_cur := dists[i]
		var pos2 := Vector2.ZERO
		var heading2 := fwd

		if d_cur <= seg_len - turn_dist or turn_dist <= 0.05:
			pos2 = p0 + fwd * d_cur + right * lane_off
			heading2 = fwd
		else:
			var u := clampf((d_cur - (seg_len - turn_dist)) / turn_dist, 0.0, 1.0)
			var p_in := p0 + fwd * (seg_len - turn_dist) + right * lane_off
			var next_id := next_seg_ids[i]

			if next_id != -1 and next_id != seg_id and road_network.segments.has(next_id):
				var nseg: RoadNetwork.RoadSegment = road_network.segments[next_id]
				var next_other := nseg.node_b if nseg.node_a == end_node else nseg.node_a
				if road_network.nodes.has(next_other):
					var out_vec: Vector2 = road_network.nodes[next_other].pos - p1
					var out_len := out_vec.length()
					if out_len > 0.1:
						var out_fwd := out_vec / out_len
						var out_right := Vector2(-out_fwd.y, out_fwd.x)
						var out_lane_off := _get_lane_offset(nseg, next_lane_indices[i])
						var out_turn := minf(1.85, out_len * 0.35)
						var p_out := p1 + out_fwd * out_turn + out_right * out_lane_off
						var p_ctrl := p1

						var one_m_u := 1.0 - u
						pos2 = one_m_u * one_m_u * p_in + 2.0 * one_m_u * u * p_ctrl + u * u * p_out
						var tang := 2.0 * one_m_u * (p_ctrl - p_in) + 2.0 * u * (p_out - p_ctrl)
						heading2 = tang.normalized() if tang.length_squared() > 0.0001 else fwd
					else:
						pos2 = p_in
				else:
					pos2 = p_in
			else:
				var ang := u * PI
				pos2 = (p1 - fwd * turn_dist) + right * (cos(ang) * lane_off) + fwd * (sin(ang) * turn_dist)
				var tang := -right * (PI * lane_off * sin(ang)) + fwd * (PI * turn_dist * cos(ang))
				heading2 = tang.normalized() if tang.length_squared() > 0.0001 else fwd

		var t_along_ab := (d_cur / seg_len) if dir_s == 1 else (1.0 - d_cur / seg_len)
		var t_clamped := clampf(t_along_ab, 0.0, 1.0)
		var y_elev := _sample_road_elevation(seg_id, t_clamped, pos2)

		var pitch_dy := 0.0
		if seg_len > 0.5:
			var dt := minf(0.8 / seg_len, 0.25)
			var t_ahead := clampf(t_clamped + (dt if dir_s == 1 else -dt), 0.0, 1.0)
			var t_behind := clampf(t_clamped - (dt if dir_s == 1 else -dt), 0.0, 1.0)
			var p_ahead := pos2 + heading2 * 0.8
			var p_behind := pos2 - heading2 * 0.8
			var y_ahead := _sample_road_elevation(seg_id, t_ahead, p_ahead)
			var y_behind := _sample_road_elevation(seg_id, t_behind, p_behind)
			pitch_dy = (y_ahead - y_behind) / 1.6

		var fwd3 := Vector3(heading2.x, pitch_dy, heading2.y)
		var xform := Transform3D.IDENTITY
		if fwd3.length_squared() > 0.0001:
			xform.basis = Basis.looking_at(fwd3.normalized(), Vector3.UP)
		xform.origin = Vector3(pos2.x, y_elev, pos2.y)

		mi.transform = xform
		mi.visible = true


func _choose_next_segment(current_seg_id: int, at_node_id: int, v_type: int) -> int:
	if not _node_adj.has(at_node_id):
		return -1
	var adj: Array = _node_adj[at_node_id]
	if adj.size() <= 1:
		return -1

	var choices: Array[int] = []
	var weights: Array[float] = []
	var total_w := 0.0

	for cand_raw: Variant in adj:
		var cand_id := int(cand_raw)
		if cand_id == current_seg_id or not road_network.segments.has(cand_id):
			continue

		var cseg: RoadNetwork.RoadSegment = road_network.segments[cand_id]
		var w := 1.35 if _is_four_lane(cseg) else 1.0
		if traffic_manager != null:
			w += traffic_manager.get_segment_volume(cand_id) * 0.15
		if v_type == 1 and _freight_segments.has(cand_id):
			w *= 2.5
		elif v_type == 2 and _seg_bus_stops.has(cand_id):
			w *= 2.5

		choices.append(cand_id)
		weights.append(w)
		total_w += w

	if choices.is_empty():
		return -1

	var roll := _rng.randf() * total_w
	var accum := 0.0
	for i in range(choices.size()):
		accum += weights[i]
		if roll <= accum:
			return choices[i]

	return choices[choices.size() - 1]


func _sample_road_elevation(seg_id: int, t_ab: float, _world_pos_2d: Vector2 = Vector2.ZERO) -> float:
	var base_y := 0.04
	if not _seg_bridges.has(seg_id) or road_network == null or not road_network.segments.has(seg_id):
		return base_y

	var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
	var na_pos: Vector2 = road_network.nodes[seg.node_a].pos
	var nb_pos: Vector2 = road_network.nodes[seg.node_b].pos
	var total_len: float = na_pos.distance_to(nb_pos)
	if total_len <= 0.01:
		return base_y

	for span_v: Variant in _seg_bridges[seg_id]:
		var span: Vector2 = span_v
		if t_ab >= span.x and t_ab <= span.y:
			var span_meters := maxf(0.01, (span.y - span.x) * total_len)
			var dist_in_span := (t_ab - span.x) * total_len
			return RoadNetwork.sample_bridge_arch_y(dist_in_span, span_meters, road_network.bridge_height, 0.0, 0.0) + 0.015
	return base_y


# ==============================================================================
# Topology & Roadside Caching
# ==============================================================================

func _ensure_topology() -> void:
	if road_network == null:
		return
	var sig := road_network.nodes.size() * 10007 + road_network.segments.size() * 31
	for nid: int in road_network.nodes.keys():
		sig += nid * 13
	for sid: int in road_network.segments.keys():
		var seg: RoadNetwork.RoadSegment = road_network.segments[sid]
		sig += sid * 17 + int(seg.tier) * 101

	if not _topology_dirty and sig == _cached_sig:
		return

	_cached_sig = sig
	_topology_dirty = false
	_node_adj.clear()
	_seg_bridges.clear()

	for seg_id: int in road_network.segments.keys():
		var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
		if not _node_adj.has(seg.node_a):
			_node_adj[seg.node_a] = []
		if not _node_adj.has(seg.node_b):
			_node_adj[seg.node_b] = []
		(_node_adj[seg.node_a] as Array).append(seg_id)
		(_node_adj[seg.node_b] as Array).append(seg_id)

		if road_network.nodes.has(seg.node_a) and road_network.nodes.has(seg.node_b):
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b: Vector2 = road_network.nodes[seg.node_b].pos
			var bridge_list: Array[Vector2] = []
			for span: Dictionary in road_network.compute_spans(a, b):
				if span.get("is_bridge", false):
					bridge_list.append(Vector2(float(span["t0"]), float(span["t1"])))
			if not bridge_list.is_empty():
				_seg_bridges[seg_id] = bridge_list

	_refresh_roadside_features()


func _refresh_roadside_features() -> void:
	_seg_bus_stops.clear()
	_freight_segments.clear()

	if road_network == null:
		return

	if service_manager != null:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s == null:
				continue
			var seg_id := s.road_segment_id
			if seg_id == -1 or not road_network.segments.has(seg_id):
				var hit := road_network.find_nearest_segment_point(s.center, 18.0)
				if not hit.is_empty() and hit.has("segment"):
					seg_id = (hit["segment"] as RoadNetwork.RoadSegment).id
			if seg_id == -1:
				continue

			if s.spec_id == &"bus_stop":
				if not _seg_bus_stops.has(seg_id):
					_seg_bus_stops[seg_id] = []
				(_seg_bus_stops[seg_id] as Array).append({
					"id": s.id,
					"pos": s.center,
				})
			elif s.spec_id == &"port":
				_freight_segments[seg_id] = true

	if zone_manager != null:
		for p: ZoneManager.Parcel in zone_manager.parcels.values():
			if p.road_segment_id == -1:
				continue
			if p.zone_type == ZoneManager.ZoneType.INDUSTRIAL \
			or p.zone_type == ZoneManager.ZoneType.FARM \
			or p.zone_type == ZoneManager.ZoneType.COMMERCIAL:
				_freight_segments[p.road_segment_id] = true


# ==============================================================================
# Procedural Low-Poly Vehicle Meshes (Matched to BuildingGenerator Material)
# ==============================================================================

func _finalize_vehicle_mesh(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


func _build_car_mesh(paint: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cabin := paint.lightened(0.08)
	var glass := Color(0.20, 0.24, 0.30)
	var wheel := Color(0.15, 0.16, 0.18)
	var shadow := Color(0.10, 0.11, 0.12)

	_add_box(st, Vector3(0.0, 0.01, 0.0), Vector3(1.42, 0.02, 2.55), shadow)
	_add_box(st, Vector3(0.0, 0.30, 0.0), Vector3(1.28, 0.38, 2.36), paint)
	_add_box(st, Vector3(0.0, 0.60, 0.10), Vector3(1.08, 0.30, 1.30), cabin)
	_add_box(st, Vector3(0.0, 0.58, -0.54), Vector3(0.98, 0.22, 0.10), glass)
	_add_box(st, Vector3(0.0, 0.58, 0.76), Vector3(0.94, 0.20, 0.10), glass)
	for sx: float in [-0.62, 0.62]:
		for sz: float in [-0.70, 0.70]:
			_add_box(st, Vector3(sx, 0.18, sz), Vector3(0.16, 0.36, 0.40), wheel)

	return _finalize_vehicle_mesh(st)


func _build_truck_mesh(box_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cab_col := Color(0.94, 0.94, 0.92)
	var glass := Color(0.22, 0.26, 0.32)
	var chassis := Color(0.24, 0.25, 0.27)

	_add_box(st, Vector3(0.0, 0.26, 0.0), Vector3(1.06, 0.20, 3.20), chassis)
	_add_box(st, Vector3(0.0, 0.74, -1.16), Vector3(1.18, 0.90, 0.88), cab_col)
	_add_box(st, Vector3(0.0, 0.88, -1.61), Vector3(1.04, 0.36, 0.06), glass)
	_add_box(st, Vector3(0.0, 0.92, 0.48), Vector3(1.26, 1.18, 2.28), box_col)
	for sx: float in [-0.58, 0.58]:
		for sz: float in [-1.14, 0.40, 1.22]:
			_add_box(st, Vector3(sx, 0.16, sz), Vector3(0.14, 0.32, 0.38), chassis)

	return _finalize_vehicle_mesh(st)


func _build_bus_mesh(body_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var roof_col := Color(0.94, 0.94, 0.92)
	var glass := Color(0.22, 0.26, 0.32)
	var wheel := Color(0.18, 0.19, 0.21)

	_add_box(st, Vector3(0.0, 0.46, 0.0), Vector3(1.22, 0.56, 3.40), body_col)
	_add_box(st, Vector3(0.0, 0.90, 0.0), Vector3(1.18, 0.32, 3.30), glass)
	_add_box(st, Vector3(0.0, 1.18, 0.0), Vector3(1.22, 0.24, 3.40), roof_col)
	for sx: float in [-0.58, 0.58]:
		for sz: float in [-1.05, 1.05]:
			_add_box(st, Vector3(sx, 0.16, sz), Vector3(0.14, 0.32, 0.40), wheel)

	return _finalize_vehicle_mesh(st)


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

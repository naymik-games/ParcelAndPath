extends Node3D
class_name RoadNetwork

signal road_added(segment_id: int)
signal road_removed(segment_id: int)
signal road_upgraded(segment_id: int)

enum RoadTier { TWO_LANE = 0, FOUR_LANE = 1 }


class RoadNode:
	var id: int
	var pos: Vector2
	var connected_segments: Array[int] = []

	func _init(p_id: int, p_pos: Vector2) -> void:
		id = p_id
		pos = p_pos


class RoadSegment:
	var id: int
	var node_a: int
	var node_b: int
	var width: float
	var tier: RoadTier

	func _init(p_id: int, p_a: int, p_b: int, p_width: float, p_tier: RoadTier = RoadTier.TWO_LANE) -> void:
		id = p_id
		node_a = p_a
		node_b = p_b
		width = p_width
		tier = p_tier


@export var map_generator: MapGenerator
@export var zone_manager: ZoneManager
@export var service_manager: ServiceBuildingManager
@export var road_width: float = 4.4
@export var sidewalk_width: float = 5.8
@export var avenue_road_width: float = 7.8
@export var avenue_sidewalk_width: float = 9.4
@export var min_segment_length: float = 4.0
@export var min_fork_angle_deg: float = 25.0
@export var merge_tolerance: float = 0.65
@export var bridge_height: float = 0.34

@export var asphalt_color := Color(0.24, 0.25, 0.27)
@export var sidewalk_color := Color(0.76, 0.74, 0.69)
@export var line_color := Color(0.92, 0.92, 0.90)
@export var avenue_center_line_color := Color(0.94, 0.78, 0.26)
@export var bridge_deck_color := Color(0.32, 0.33, 0.35)
@export var bridge_rail_color := Color(0.80, 0.78, 0.74)

var nodes: Dictionary = {} # int -> RoadNode
var segments: Dictionary = {} # int -> RoadSegment

var _next_node_id: int = 1
var _next_segment_id: int = 1
var _road_mesh_inst: MeshInstance3D

var _islands_dirty: bool = true
var _segment_island: Dictionary = {} # int (segment_id) -> int (island_id)


func _ready() -> void:
	_road_mesh_inst = MeshInstance3D.new()
	_road_mesh_inst.name = "RoadMesh"
	add_child(_road_mesh_inst)


func clear_all() -> void:
	nodes.clear()
	segments.clear()
	_next_node_id = 1
	_next_segment_id = 1
	if _road_mesh_inst:
		_road_mesh_inst.mesh = null
	_islands_dirty = true
	_segment_island.clear()


func get_road_width_for_tier(tier: RoadTier) -> float:
	return avenue_road_width if tier == RoadTier.FOUR_LANE else road_width


func get_sidewalk_width_for_tier(tier: RoadTier) -> float:
	return avenue_sidewalk_width if tier == RoadTier.FOUR_LANE else sidewalk_width


func get_segment_sidewalk_width(seg: RoadSegment) -> float:
	if seg == null:
		return sidewalk_width
	return get_sidewalk_width_for_tier(seg.tier)


func is_smooth_continuation_node(
	node_id: int,
	seg: RoadSegment,
	max_bend_deg: float = 45.0,
	require_same_tier: bool = false
) -> bool:
	if seg == null or not nodes.has(node_id):
		return false
	var node: RoadNode = nodes[node_id]
	if node.connected_segments.size() != 2:
		return false

	var other_seg_id: int = node.connected_segments[0] if node.connected_segments[1] == seg.id else node.connected_segments[1]
	if other_seg_id == seg.id or not segments.has(other_seg_id):
		return false

	var other_seg: RoadSegment = segments[other_seg_id]
	if require_same_tier and other_seg.tier != seg.tier:
		return false

	var seg_other_id := seg.node_b if seg.node_a == node_id else seg.node_a
	var adj_other_id := other_seg.node_b if other_seg.node_a == node_id else other_seg.node_a
	if not nodes.has(seg_other_id) or not nodes.has(adj_other_id):
		return false

	var v1: Vector2 = nodes[seg_other_id].pos - node.pos
	var v2: Vector2 = nodes[adj_other_id].pos - node.pos
	if v1.length() < 0.05 or v2.length() < 0.05:
		return false

	# Straight continuation means v1 and -v2 point in the same direction (0 deg bend)
	var bend_rad := absf(v1.normalized().angle_to(-v2.normalized()))
	return bend_rad <= deg_to_rad(max_bend_deg)


func find_nearest_node(p: Vector2, max_dist: float) -> RoadNode:
	var best: RoadNode = null
	var best_d := max_dist
	for node: RoadNode in nodes.values():
		var d := node.pos.distance_to(p)
		if d <= best_d:
			best_d = d
			best = node
	return best


func find_nearest_segment_point(p: Vector2, max_dist: float) -> Dictionary:
	var best_seg: RoadSegment = null
	var best_pt := Vector2.ZERO
	var best_d := max_dist

	for seg: RoadSegment in segments.values():
		var a: Vector2 = nodes[seg.node_a].pos
		var b: Vector2 = nodes[seg.node_b].pos
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(closest)
		if d <= best_d:
			best_d = d
			best_seg = seg
			best_pt = closest

	if best_seg == null:
		return {}
	return { "segment": best_seg, "point": best_pt, "distance": best_d }


func validate_road(p_start: Vector2, p_end: Vector2, tier: RoadTier = RoadTier.TWO_LANE) -> Dictionary:
	var length := p_start.distance_to(p_end)
	if length < min_segment_length:
		return { "valid": false, "reason": "Too short" }

	if map_generator:
		var half_w := map_generator.map_size.x * 0.5 - 2.0
		var half_d := map_generator.map_size.y * 0.5 - 2.0
		if absf(p_start.x) > half_w or absf(p_start.y) > half_d or absf(p_end.x) > half_w or absf(p_end.y) > half_d:
			return { "valid": false, "reason": "Outside map bounds" }

		if not map_generator.is_land_at_world(Vector3(p_start.x, 0.0, p_start.y)):
			return { "valid": false, "reason": "Start must be on land" }
		if not map_generator.is_land_at_world(Vector3(p_end.x, 0.0, p_end.y)):
			return { "valid": false, "reason": "End must be on land" }

	var sw := get_sidewalk_width_for_tier(tier)
	if service_manager and service_manager.overlaps_any_service_segment(p_start, p_end, sw * 0.5 + 0.15):
		return { "valid": false, "reason": "Blocked by service building" }

	var new_dir := (p_end - p_start).normalized()
	var min_angle_rad := deg_to_rad(min_fork_angle_deg)

	# Check fork angles at start/end if touching existing nodes or segments
	if not _check_endpoint_angles(p_start, new_dir, min_angle_rad):
		return { "valid": false, "reason": "Angle too sharp at start" }
	if not _check_endpoint_angles(p_end, -new_dir, min_angle_rad):
		return { "valid": false, "reason": "Angle too sharp at end" }

	# Check all 4-way crossings against existing segments
	for seg: RoadSegment in segments.values():
		var a: Vector2 = nodes[seg.node_a].pos
		var b: Vector2 = nodes[seg.node_b].pos

		# Skip segments touching our endpoints
		if a.distance_to(p_start) <= merge_tolerance or b.distance_to(p_start) <= merge_tolerance:
			continue
		if a.distance_to(p_end) <= merge_tolerance or b.distance_to(p_end) <= merge_tolerance:
			continue

		var hit: Variant = Geometry2D.segment_intersects_segment(p_start, p_end, a, b)
		if hit != null:
			var hit_pt: Vector2 = hit
			if hit_pt.distance_to(p_start) <= merge_tolerance or hit_pt.distance_to(p_end) <= merge_tolerance:
				continue

			# Disallow intersections in the middle of water/bridges
			if map_generator and not map_generator.is_land_at_world(Vector3(hit_pt.x, 0.0, hit_pt.y)):
				return { "valid": false, "reason": "Cannot intersect on water" }

			var seg_dir := (b - a).normalized()
			var angle := absf(new_dir.angle_to(seg_dir))
			angle = minf(angle, PI - angle)
			if angle < min_angle_rad:
				return { "valid": false, "reason": "Crossing angle too shallow" }

	return { "valid": true, "reason": "" }


func commit_road(p_start: Vector2, p_end: Vector2, tier: RoadTier = RoadTier.TWO_LANE) -> bool:
	return commit_road_path(PackedVector2Array([p_start, p_end]), tier)


func commit_road_path(points: PackedVector2Array, tier: RoadTier = RoadTier.TWO_LANE) -> bool:
	if points.size() < 2:
		return false

	var existing_seg_ids := segments.keys()
	var any_committed := false
	for i: int in range(points.size() - 1):
		if _commit_leg_internal(points[i], points[i + 1], tier):
			any_committed = true

	if not any_committed:
		return false

	_islands_dirty = true
	rebuild_mesh()
	for seg_id: int in segments.keys():
		if not existing_seg_ids.has(seg_id):
			road_added.emit(seg_id)
	return true


func _commit_leg_internal(p_start: Vector2, p_end: Vector2, tier: RoadTier) -> bool:
	var check := validate_road(p_start, p_end, tier)
	if not check["valid"]:
		return false
	var start_node := _resolve_or_split_point(p_start)
	var end_node := _resolve_or_split_point(p_end)
	if start_node.id == end_node.id:
		return false

	# Collect 4-way intersections along (start_node.pos -> end_node.pos)
	var crossings: Array[Dictionary] = []
	var seg_ids := segments.keys()
	for seg_id: int in seg_ids:
		if not segments.has(seg_id):
			continue
		var seg: RoadSegment = segments[seg_id]
		if seg.node_a == start_node.id or seg.node_b == start_node.id:
			continue
		if seg.node_a == end_node.id or seg.node_b == end_node.id:
			continue

		var a: Vector2 = nodes[seg.node_a].pos
		var b: Vector2 = nodes[seg.node_b].pos
		var hit: Variant = Geometry2D.segment_intersects_segment(start_node.pos, end_node.pos, a, b)
		if hit != null:
			var hit_pt: Vector2 = hit
			if hit_pt.distance_to(start_node.pos) <= merge_tolerance or hit_pt.distance_to(end_node.pos) <= merge_tolerance:
				continue
			var dist := start_node.pos.distance_to(hit_pt)
			crossings.append({ "dist": dist, "point": hit_pt, "seg_id": seg_id })

	crossings.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["dist"] < y["dist"])

	var chain_nodes: Array[RoadNode] = [start_node]
	for c: Dictionary in crossings:
		var hit_pt: Vector2 = c["point"]
		var existing := find_nearest_node(hit_pt, merge_tolerance)
		if existing != null:
			if chain_nodes.back().id != existing.id:
				chain_nodes.append(existing)
			continue

		var crossed_id: int = c["seg_id"]
		if segments.has(crossed_id):
			var j_node := _split_segment_at(crossed_id, hit_pt)
			if chain_nodes.back().id != j_node.id:
				chain_nodes.append(j_node)

	if chain_nodes.back().id != end_node.id:
		chain_nodes.append(end_node)

	var rw := get_road_width_for_tier(tier)
	var sw := get_sidewalk_width_for_tier(tier)
	var created_any := false

	for i: int in range(chain_nodes.size() - 1):
		var na := chain_nodes[i]
		var nb := chain_nodes[i + 1]
		if na.id != nb.id and not _are_nodes_connected(na.id, nb.id):
			_create_segment(na.id, nb.id, rw, tier)
			created_any = true
			if map_generator:
				map_generator.remove_trees_near_segment(na.pos, nb.pos, sw * 0.5 + 1.1)
			if zone_manager:
				zone_manager.remove_parcels_overlapping_segment(na.pos, nb.pos, sw * 0.5 + 0.2)

	return created_any


func validate_upgrade(seg_id: int) -> Dictionary:
	if not segments.has(seg_id):
		return { "valid": false, "reason": "Road segment not found" }

	var seg: RoadSegment = segments[seg_id]
	if seg.tier == RoadTier.FOUR_LANE:
		return { "valid": false, "reason": "Already a 4-Lane Avenue" }

	if not nodes.has(seg.node_a) or not nodes.has(seg.node_b):
		return { "valid": false, "reason": "Invalid road endpoints" }

	var a: Vector2 = nodes[seg.node_a].pos
	var b: Vector2 = nodes[seg.node_b].pos

	# Allow widened avenue sidewalks to abut existing curbside service lots,
	# while blocking if the wider asphalt roadway itself encroaches into a service lot.
	if service_manager and service_manager.overlaps_any_service_segment(a, b, avenue_road_width * 0.5 + 0.1):
		return { "valid": false, "reason": "Blocked by service building" }

	return { "valid": true, "reason": "" }


func upgrade_segment(seg_id: int) -> bool:
	var check := validate_upgrade(seg_id)
	if not check["valid"]:
		return false

	var seg: RoadSegment = segments[seg_id]
	seg.tier = RoadTier.FOUR_LANE
	seg.width = avenue_road_width

	var a: Vector2 = nodes[seg.node_a].pos
	var b: Vector2 = nodes[seg.node_b].pos
	if map_generator:
		map_generator.remove_trees_near_segment(a, b, avenue_sidewalk_width * 0.5 + 1.1)
	if zone_manager:
		zone_manager.remove_parcels_overlapping_segment(a, b, avenue_sidewalk_width * 0.5 + 0.2)

	rebuild_mesh()
	road_upgraded.emit(seg_id)
	return true


func remove_segment(seg_id: int) -> bool:
	if not segments.has(seg_id):
		return false

	var seg: RoadSegment = segments[seg_id]
	var na := seg.node_a
	var nb := seg.node_b

	segments.erase(seg_id)

	if nodes.has(na):
		nodes[na].connected_segments.erase(seg_id)
		if nodes[na].connected_segments.is_empty():
			nodes.erase(na)

	if nodes.has(nb):
		nodes[nb].connected_segments.erase(seg_id)
		if nodes[nb].connected_segments.is_empty():
			nodes.erase(nb)

	_islands_dirty = true
	rebuild_mesh()
	road_removed.emit(seg_id)
	return true


func compute_spans(a: Vector2, b: Vector2) -> Array[Dictionary]:
	# Splits a segment into contiguous LAND and BRIDGE sub-spans [t0, t1]
	var total_len := a.distance_to(b)
	if total_len <= 0.001 or map_generator == null:
		return [{ "t0": 0.0, "t1": 1.0, "is_bridge": false }]

	var steps := maxi(2, int(ceil(total_len / 0.5)))
	var spans: Array[Dictionary] = []
	var current_bridge := not map_generator.is_land_at_world(Vector3(a.x, 0.0, a.y))
	var span_start_t := 0.0

	for i in range(1, steps + 1):
		var t_mid := (float(i) - 0.5) / float(steps)
		var p_mid := a.lerp(b, t_mid)
		var is_water := not map_generator.is_land_at_world(Vector3(p_mid.x, 0.0, p_mid.y))
		if is_water != current_bridge:
			var boundary_t := float(i - 1) / float(steps)
			if boundary_t > span_start_t:
				spans.append({ "t0": span_start_t, "t1": boundary_t, "is_bridge": current_bridge })
			span_start_t = boundary_t
			current_bridge = is_water

	if span_start_t < 1.0:
		spans.append({ "t0": span_start_t, "t1": 1.0, "is_bridge": current_bridge })

	return spans


func get_segment_island(seg_id: int) -> int:
	if _islands_dirty:
		_rebuild_islands()
	return _segment_island.get(seg_id, -1)


func find_island_at_point(pt: Vector2, max_dist: float = 18.0) -> Dictionary:
	if _islands_dirty:
		_rebuild_islands()
	var hit := find_nearest_segment_point(pt, max_dist)
	if hit.is_empty():
		return { "island_id": -1, "segment_id": -1 }
	var seg: RoadSegment = hit["segment"]
	return {
		"island_id": _segment_island.get(seg.id, -1),
		"segment_id": seg.id,
	}


func _rebuild_islands() -> void:
	_islands_dirty = false
	_segment_island.clear()

	var visited_nodes: Dictionary = {}
	var next_island_id := 1

	for start_node_id: int in nodes.keys():
		if visited_nodes.has(start_node_id):
			continue

		var queue: Array[int] = [start_node_id]
		visited_nodes[start_node_id] = true

		while not queue.is_empty():
			var curr_id: int = queue.pop_front()
			var curr_node: RoadNode = nodes[curr_id]

			for seg_id: int in curr_node.connected_segments:
				if not segments.has(seg_id):
					continue
				_segment_island[seg_id] = next_island_id
				var seg: RoadSegment = segments[seg_id]
				var other_id := seg.node_b if seg.node_a == curr_id else seg.node_a
				if not visited_nodes.has(other_id):
					visited_nodes[other_id] = true
					queue.append(other_id)

		next_island_id += 1


func _check_endpoint_angles(pt: Vector2, out_dir: Vector2, min_angle_rad: float) -> bool:
	var near_node := find_nearest_node(pt, merge_tolerance)
	if near_node != null:
		for seg_id: int in near_node.connected_segments:
			var seg: RoadSegment = segments[seg_id]
			var other_id := seg.node_b if seg.node_a == near_node.id else seg.node_a
			var other_pos: Vector2 = nodes[other_id].pos
			var existing_dir := (other_pos - near_node.pos).normalized()
			if absf(out_dir.angle_to(existing_dir)) < min_angle_rad:
				return false
		return true

	var hit_seg := find_nearest_segment_point(pt, merge_tolerance)
	if not hit_seg.is_empty():
		var seg: RoadSegment = hit_seg["segment"]
		var a: Vector2 = nodes[seg.node_a].pos
		var b: Vector2 = nodes[seg.node_b].pos
		var seg_dir := (b - a).normalized()
		var angle := absf(out_dir.angle_to(seg_dir))
		angle = minf(angle, PI - angle)
		if angle < min_angle_rad:
			return false

	return true


func _resolve_or_split_point(pt: Vector2) -> RoadNode:
	var existing := find_nearest_node(pt, merge_tolerance)
	if existing != null:
		return existing

	var hit_seg := find_nearest_segment_point(pt, merge_tolerance)
	if not hit_seg.is_empty():
		var seg: RoadSegment = hit_seg["segment"]
		var snap_pt: Vector2 = hit_seg["point"]
		return _split_segment_at(seg.id, snap_pt)

	return _create_node(pt)


func _split_segment_at(seg_id: int, pt: Vector2) -> RoadNode:
	var seg: RoadSegment = segments[seg_id]
	var a_id := seg.node_a
	var b_id := seg.node_b
	var w := seg.width
	var tier := seg.tier

	_remove_segment(seg_id)
	var mid_node := _create_node(pt)
	_create_segment(a_id, mid_node.id, w, tier)
	_create_segment(mid_node.id, b_id, w, tier)
	return mid_node


func _create_node(pos: Vector2) -> RoadNode:
	var n := RoadNode.new(_next_node_id, pos)
	nodes[_next_node_id] = n
	_next_node_id += 1
	return n


func _create_segment(a_id: int, b_id: int, w: float, tier: RoadTier = RoadTier.TWO_LANE) -> RoadSegment:
	var s := RoadSegment.new(_next_segment_id, a_id, b_id, w, tier)
	segments[_next_segment_id] = s
	nodes[a_id].connected_segments.append(_next_segment_id)
	nodes[b_id].connected_segments.append(_next_segment_id)
	_next_segment_id += 1
	return s


func _remove_segment(seg_id: int) -> void:
	if not segments.has(seg_id):
		return
	var seg: RoadSegment = segments[seg_id]
	if nodes.has(seg.node_a):
		nodes[seg.node_a].connected_segments.erase(seg_id)
	if nodes.has(seg.node_b):
		nodes[seg.node_b].connected_segments.erase(seg_id)
	segments.erase(seg_id)


func _are_nodes_connected(a_id: int, b_id: int) -> bool:
	var na: RoadNode = nodes[a_id]
	for seg_id: int in na.connected_segments:
		var seg: RoadSegment = segments[seg_id]
		if (seg.node_a == a_id and seg.node_b == b_id) or (seg.node_a == b_id and seg.node_b == a_id):
			return true
	return false


func rebuild_mesh() -> void:
	if segments.is_empty():
		_road_mesh_inst.mesh = null
		return

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Junction discs sized to the widest connected segment at each land node
	for node: RoadNode in nodes.values():
		if map_generator == null or map_generator.is_land_at_world(Vector3(node.pos.x, 0.0, node.pos.y)):
			var max_rw := 0.0
			var max_sw := 0.0
			for seg_id: int in node.connected_segments:
				if segments.has(seg_id):
					var cseg: RoadSegment = segments[seg_id]
					max_rw = maxf(max_rw, cseg.width)
					max_sw = maxf(max_sw, get_segment_sidewalk_width(cseg))
			if max_rw <= 0.0:
				max_rw = road_width
				max_sw = sidewalk_width

			var disc_segs := 24 if max_rw > road_width + 0.5 else 18
			_add_disc(st, node.pos, max_sw * 0.5, 0.019, sidewalk_color, disc_segs)
			_add_disc(st, node.pos, max_rw * 0.5, 0.029, asphalt_color, disc_segs)

	# 2. Road & Bridge spans
	for seg: RoadSegment in segments.values():
		var a: Vector2 = nodes[seg.node_a].pos
		var b: Vector2 = nodes[seg.node_b].pos
		var spans := compute_spans(a, b)

		for span: Dictionary in spans:
			var p0 := a.lerp(b, float(span["t0"]))
			var p1 := a.lerp(b, float(span["t1"]))
			if p0.distance_to(p1) <= 0.01:
				continue

			if span["is_bridge"]:
				_add_bridge_span(st, p0, p1, seg)
			else:
				_add_land_road_span(st, p0, p1, seg)

	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_road_mesh_inst.material_override = mat
	_road_mesh_inst.mesh = mesh


func _add_land_road_span(st: SurfaceTool, a: Vector2, b: Vector2, seg: RoadSegment) -> void:
	var rw := seg.width if seg != null else road_width
	var sw := get_segment_sidewalk_width(seg)
	var is_avenue := seg != null and seg.tier == RoadTier.FOUR_LANE

	_add_strip_quad(st, a, b, sw, 0.02, 0.02, sidewalk_color)
	_add_strip_quad(st, a, b, rw, 0.03, 0.03, asphalt_color)

	var total_len := a.distance_to(b)
	var dir := (b - a).normalized()
	var right := Vector2(-dir.y, dir.x)

	var smooth_a := false
	var smooth_b := false
	if seg != null and nodes.has(seg.node_a) and nodes.has(seg.node_b):
		var na_pos: Vector2 = nodes[seg.node_a].pos
		var nb_pos: Vector2 = nodes[seg.node_b].pos
		smooth_a = a.distance_to(na_pos) < 0.05 and is_smooth_continuation_node(seg.node_a, seg, 45.0, true)
		smooth_b = b.distance_to(nb_pos) < 0.05 and is_smooth_continuation_node(seg.node_b, seg, 45.0, true)

	if is_avenue:
		# Double yellow centerline (continuous across smooth degree-2 curve joints)
		var margin_a := 0.0 if smooth_a else minf(0.8, total_len * 0.12)
		var margin_b := 0.0 if smooth_b else minf(0.8, total_len * 0.12)
		if total_len > margin_a + margin_b + 0.4:
			var ca := a + dir * margin_a
			var cb := b - dir * margin_b
			for side: float in [-1.0, 1.0]:
				var off := right * (0.24 * side)
				_add_strip_quad(st, ca + off, cb + off, 0.16, 0.036, 0.036, avenue_center_line_color)

		# Dashed white lane dividers separating inner & outer lanes on each side
		var lane_div_offset := rw * 0.25
		var dash_len := 1.6
		var gap_len := 1.6
		var start_pad := 0.35 if smooth_a else 1.0
		var end_pad := 0.35 if smooth_b else 1.0
		var cursor := start_pad
		while cursor + dash_len < total_len - end_pad:
			var d0 := a + dir * cursor
			var d1 := a + dir * (cursor + dash_len)
			for side: float in [-1.0, 1.0]:
				var off := right * (lane_div_offset * side)
				_add_strip_quad(st, d0 + off, d1 + off, 0.18, 0.036, 0.036, line_color)
			cursor += dash_len + gap_len
	else:
		# Dashed center line
		var dash_len := 1.6
		var gap_len := 1.6
		var start_pad := 0.35 if smooth_a else 1.0
		var end_pad := 0.35 if smooth_b else 1.0
		var cursor := start_pad
		while cursor + dash_len < total_len - end_pad:
			var d0 := a + dir * cursor
			var d1 := a + dir * (cursor + dash_len)
			_add_strip_quad(st, d0, d1, 0.22, 0.036, 0.036, line_color)
			cursor += dash_len + gap_len


func _add_bridge_span(st: SurfaceTool, a: Vector2, b: Vector2, seg: RoadSegment) -> void:
	var rw := seg.width if seg != null else road_width
	var is_avenue := seg != null and seg.tier == RoadTier.FOUR_LANE
	var deck_w := rw + (0.6 if is_avenue else 0.5)

	var span_len := a.distance_to(b)
	var dir := (b - a).normalized()
	var right := Vector2(-dir.y, dir.x)
	var ramp_len := minf(2.2, span_len * 0.28)

	var p_ramp_a := a + dir * ramp_len
	var p_ramp_b := b - dir * ramp_len

	# Approach ramp A -> flat deck -> approach ramp B
	_add_strip_quad(st, a, p_ramp_a, deck_w, 0.03, bridge_height, bridge_deck_color)
	_add_strip_quad(st, p_ramp_a, p_ramp_b, deck_w, bridge_height, bridge_height, bridge_deck_color)
	_add_strip_quad(st, p_ramp_b, b, deck_w, bridge_height, 0.03, bridge_deck_color)

	if is_avenue and p_ramp_a.distance_to(p_ramp_b) > 0.6:
		for side: float in [-1.0, 1.0]:
			var off := right * (0.24 * side)
			_add_strip_quad(
				st,
				p_ramp_a + off,
				p_ramp_b + off,
				0.16,
				bridge_height + 0.008,
				bridge_height + 0.008,
				avenue_center_line_color
			)

	# Side parapets / rails on the main span
	var rail_offset := deck_w * 0.5 - 0.2
	for side: float in [-1.0, 1.0]:
		var ra := p_ramp_a + right * (rail_offset * side)
		var rb := p_ramp_b + right * (rail_offset * side)
		_add_strip_quad(st, ra, rb, 0.36, bridge_height + 0.28, bridge_height + 0.28, bridge_rail_color)


func _add_strip_quad(st: SurfaceTool, a: Vector2, b: Vector2, width: float, y_a: float, y_b: float, col: Color) -> void:
	var dir := (b - a).normalized()
	var right := Vector2(-dir.y, dir.x) * (width * 0.5)

	var p00 := Vector3(a.x - right.x, y_a, a.y - right.y)
	var p10 := Vector3(a.x + right.x, y_a, a.y + right.y)
	var p11 := Vector3(b.x + right.x, y_b, b.y + right.y)
	var p01 := Vector3(b.x - right.x, y_b, b.y - right.y)

	st.set_color(col)
	st.add_vertex(p00)
	st.set_color(col)
	st.add_vertex(p10)
	st.set_color(col)
	st.add_vertex(p11)

	st.set_color(col)
	st.add_vertex(p00)
	st.set_color(col)
	st.add_vertex(p11)
	st.set_color(col)
	st.add_vertex(p01)


func _add_disc(st: SurfaceTool, center: Vector2, radius: float, y: float, col: Color, segments_count: int) -> void:
	var c3 := Vector3(center.x, y, center.y)
	for i in range(segments_count):
		var a0 := (float(i) / float(segments_count)) * TAU
		var a1 := (float(i + 1) / float(segments_count)) * TAU
		var p0 := Vector3(center.x + cos(a0) * radius, y, center.y + sin(a0) * radius)
		var p1 := Vector3(center.x + cos(a1) * radius, y, center.y + sin(a1) * radius)

		st.set_color(col)
		st.add_vertex(c3)
		st.set_color(col)
		st.add_vertex(p0)
		st.set_color(col)
		st.add_vertex(p1)

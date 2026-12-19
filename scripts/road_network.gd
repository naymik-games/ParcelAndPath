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

@export var asphalt_color := Color(0.28, 0.30, 0.33)
@export var sidewalk_color := Color(0.83, 0.81, 0.77)
@export var line_color := Color(0.94, 0.94, 0.92)
@export var avenue_center_line_color := Color(0.95, 0.79, 0.28)
@export var bridge_deck_color := Color(0.32, 0.34, 0.37)
@export var bridge_rail_color := Color(0.86, 0.85, 0.82)

const ASPHALT_Y := 0.030
const MARKING_Y := 0.037
const SIDEWALK_HEIGHT := 0.110

var nodes: Dictionary = {} # int -> RoadNode
var segments: Dictionary = {} # int -> RoadSegment

var _next_node_id: int = 1
var _next_segment_id: int = 1
var _road_mesh_inst: MeshInstance3D
var _streetlights_multimesh_inst: MultiMeshInstance3D

var _islands_dirty: bool = true
var _segment_island: Dictionary = {} # int (segment_id) -> int (island_id)


func _ready() -> void:
	_road_mesh_inst = MeshInstance3D.new()
	_road_mesh_inst.name = "RoadMesh"
	add_child(_road_mesh_inst)

	_streetlights_multimesh_inst = MultiMeshInstance3D.new()
	_streetlights_multimesh_inst.name = "StreetlightMultiMesh"
	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	smm.mesh = RenderingAssets.get_streetlight_mesh()
	_streetlights_multimesh_inst.multimesh = smm
	add_child(_streetlights_multimesh_inst)


func clear_all() -> void:
	nodes.clear()
	segments.clear()
	_next_node_id = 1
	_next_segment_id = 1
	if _road_mesh_inst:
		_road_mesh_inst.mesh = null
	if _streetlights_multimesh_inst and _streetlights_multimesh_inst.multimesh:
		_streetlights_multimesh_inst.multimesh.instance_count = 0
	_islands_dirty = true
	_segment_island.clear()


static func sample_bridge_arch_y(
	dist_in_span: float,
	span_len: float,
	base_bridge_y: float = 0.34,
	y_a: float = 0.0,
	y_b: float = 0.0
) -> float:
	var u := clampf(dist_in_span / maxf(0.01, span_len), 0.0, 1.0)
	var arch_rise := clampf(span_len * 0.052, 0.36, 1.10)
	var bank_y := lerpf(y_a, y_b, u)
	return bank_y + ASPHALT_Y + (base_bridge_y - ASPHALT_Y + arch_rise) * sin(u * PI)


func _terrain_y(_p: Vector2) -> float:
	return 0.0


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
	st.set_smooth_group(-1)

	# Precompute sorted outgoing road rays and sidewalk miter trims at every land node
	var node_rays: Dictionary = {} # node_id: int -> Array[Dictionary]
	var seg_trims: Dictionary = {} # seg_id: int -> Dictionary of per-end/per-side trim lengths
	_compute_junction_geometry(node_rays, seg_trims)

	# 1. Junction asphalt discs, inner corner aprons, and outer curved sidewalk arcs
	for node: RoadNode in nodes.values():
		if map_generator != null and not map_generator.is_land_at_world(Vector3(node.pos.x, 0.0, node.pos.y)):
			continue
		var rays: Array = node_rays.get(node.id, [])
		var max_rw := 0.0
		for ray: Dictionary in rays:
			max_rw = maxf(max_rw, float(ray["rw"]))
		if max_rw <= 0.0:
			max_rw = road_width

		var hub_y := _terrain_y(node.pos)
		var disc_segs := 24 if max_rw > road_width + 0.5 else 18
		_add_disc(st, node.pos, max_rw * 0.5, hub_y + ASPHALT_Y - 0.001, asphalt_color, disc_segs)
		_add_junction_corners(st, node.pos, rays, hub_y)

	# 2. Road & Bridge spans + Sidewalk streetlight placements
	var lamp_xforms: Array[Transform3D] = []
	var lamp_positions: Array[Vector2] = []

	for seg: RoadSegment in segments.values():
		var a: Vector2 = nodes[seg.node_a].pos
		var b: Vector2 = nodes[seg.node_b].pos
		var spans := compute_spans(a, b)
		var trim_info: Dictionary = seg_trims.get(seg.id, {})

		for span: Dictionary in spans:
			var t0 := float(span["t0"])
			var t1 := float(span["t1"])
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			if p0.distance_to(p1) <= 0.01:
				continue

			if span["is_bridge"]:
				_add_bridge_span(st, p0, p1, seg)
			else:
				_add_land_road_span(st, p0, p1, seg, t0 <= 0.001, t1 >= 0.999, trim_info, lamp_xforms, lamp_positions)

	st.generate_normals()
	var mesh := st.commit()

	_road_mesh_inst.material_override = RenderingAssets.get_road_material()
	_road_mesh_inst.mesh = mesh

	if _streetlights_multimesh_inst != null and _streetlights_multimesh_inst.multimesh != null:
		var smm := _streetlights_multimesh_inst.multimesh
		smm.instance_count = lamp_xforms.size()
		for i in range(lamp_xforms.size()):
			smm.set_instance_transform(i, lamp_xforms[i])


func _compute_junction_geometry(node_rays: Dictionary, seg_trims: Dictionary) -> void:
	for seg: RoadSegment in segments.values():
		seg_trims[seg.id] = {
			"a_left_in": 0.0, "a_left_out": 0.0,
			"a_right_in": 0.0, "a_right_out": 0.0,
			"b_left_in": 0.0, "b_left_out": 0.0,
			"b_right_in": 0.0, "b_right_out": 0.0,
		}

	for node: RoadNode in nodes.values():
		if map_generator != null and not map_generator.is_land_at_world(Vector3(node.pos.x, 0.0, node.pos.y)):
			continue
		var rays: Array = []
		for seg_id: int in node.connected_segments:
			if not segments.has(seg_id):
				continue
			var seg: RoadSegment = segments[seg_id]
			var is_a := (seg.node_a == node.id)
			var other_id := seg.node_b if is_a else seg.node_a
			if not nodes.has(other_id):
				continue
			var vec: Vector2 = nodes[other_id].pos - node.pos
			var slen := vec.length()
			if slen < 0.05:
				continue
			var dir := vec / slen
			rays.append({
				"seg_id": seg.id,
				"is_a": is_a,
				"dir": dir,
				"angle": atan2(dir.y, dir.x),
				"rw": seg.width,
				"sw": get_segment_sidewalk_width(seg),
				"len": slen,
			})

		rays.sort_custom(func(r1: Dictionary, r2: Dictionary) -> bool:
			return float(r1["angle"]) < float(r2["angle"])
		)
		node_rays[node.id] = rays

		var k := rays.size()
		if k < 2:
			continue

		for i in range(k):
			var r1: Dictionary = rays[i]
			var r2: Dictionary = rays[(i + 1) % k]
			var gap := fposmod(float(r2["angle"]) - float(r1["angle"]), TAU)
			if gap < 0.01 or gap >= PI - 0.02:
				continue

			var hr1 := float(r1["rw"]) * 0.5
			var hs1 := float(r1["sw"]) * 0.5
			var hr2 := float(r2["rw"]) * 0.5
			var hs2 := float(r2["sw"]) * 0.5
			var max_trim := maxf(hs1, hs2) * 2.2

			var t1_in := 0.0
			var t1_out := 0.0
			var t2_in := 0.0
			var t2_out := 0.0

			if gap > deg_to_rad(155.0):
				var half_turn := tan((PI - gap) * 0.5)
				t1_in = hr1 * half_turn
				t1_out = hs1 * half_turn
				t2_in = hr2 * half_turn
				t2_out = hs2 * half_turn
			else:
				var sin_g := maxf(0.18, sin(gap))
				var cos_g := cos(gap)
				t1_in = (hr2 + hr1 * cos_g) / sin_g
				t1_out = (hs2 + hs1 * cos_g) / sin_g
				t2_in = (hr1 + hr2 * cos_g) / sin_g
				t2_out = (hs1 + hs2 * cos_g) / sin_g

			var lim1 := minf(max_trim, float(r1["len"]) * 0.44)
			var lim2 := minf(max_trim, float(r2["len"]) * 0.44)
			t1_in = clampf(t1_in, 0.0, lim1)
			t1_out = clampf(t1_out, 0.0, lim1)
			t2_in = clampf(t2_in, 0.0, lim2)
			t2_out = clampf(t2_out, 0.0, lim2)

			# Ray r1's +right side (in outgoing frame) meets Ray r2's -right (left) side.
			# When segment starts at node_a, segment's dir == outgoing dir (+right == seg right).
			# When segment ends at node_b, segment's dir == -outgoing dir (+right == seg left).
			var tr1: Dictionary = seg_trims[int(r1["seg_id"])]
			if bool(r1["is_a"]):
				tr1["a_right_in"] = t1_in
				tr1["a_right_out"] = t1_out
			else:
				tr1["b_left_in"] = t1_in
				tr1["b_left_out"] = t1_out

			var tr2: Dictionary = seg_trims[int(r2["seg_id"])]
			if bool(r2["is_a"]):
				tr2["a_left_in"] = t2_in
				tr2["a_left_out"] = t2_out
			else:
				tr2["b_right_in"] = t2_in
				tr2["b_right_out"] = t2_out

			r1["right_trim_in"] = t1_in
			r2["left_trim_in"] = t2_in


func _add_junction_corners(st: SurfaceTool, center: Vector2, rays: Array, base_y: float = 0.0) -> void:
	var k := rays.size()
	if k == 0:
		return

	if k == 1:
		var r0: Dictionary = rays[0]
		var start_ang := float(r0["angle"]) + PI * 0.5
		_add_sidewalk_arc_prism(st, center, start_ang, PI, float(r0["rw"]) * 0.5, float(r0["rw"]) * 0.5, float(r0["sw"]) * 0.5, float(r0["sw"]) * 0.5, 10, base_y)
		return

	for i in range(k):
		var r1: Dictionary = rays[i]
		var r2: Dictionary = rays[(i + 1) % k]
		var gap := fposmod(float(r2["angle"]) - float(r1["angle"]), TAU)
		if gap >= PI - 0.02:
			var sweep := gap - PI
			if sweep > 0.02:
				var start_ang := float(r1["angle"]) + PI * 0.5
				var seg_steps := clampi(int(ceil(sweep / (PI / 10.0))), 2, 12)
				_add_sidewalk_arc_prism(
					st,
					center,
					start_ang,
					sweep,
					float(r1["rw"]) * 0.5,
					float(r2["rw"]) * 0.5,
					float(r1["sw"]) * 0.5,
					float(r2["sw"]) * 0.5,
					seg_steps,
					base_y
				)
		elif gap < deg_to_rad(155.0):
			# Fill acute/right intersection corner asphalt out to the exact mitered curb point
			var u1: Vector2 = r1["dir"]
			var u2: Vector2 = r2["dir"]
			var right1 := Vector2(-u1.y, u1.x)
			var left2 := Vector2(u2.y, -u2.x)
			var hr1 := float(r1["rw"]) * 0.5
			var hr2 := float(r2["rw"]) * 0.5
			var t1_in := float(r1.get("right_trim_in", 0.0))
			var t2_in := float(r2.get("left_trim_in", 0.0))
			var p_edge1 := center + right1 * hr1 + u1 * t1_in
			var p_edge2 := center + left2 * hr2 + u2 * t2_in
			var p_mid := (p_edge1 + p_edge2) * 0.5
			var ay := base_y + ASPHALT_Y - 0.001
			_add_tri_outward(st, Vector3(center.x, ay, center.y), Vector3((center + right1 * hr1).x, ay, (center + right1 * hr1).y), Vector3(p_mid.x, ay, p_mid.y), Vector3.UP, asphalt_color)
			_add_tri_outward(st, Vector3(center.x, ay, center.y), Vector3(p_mid.x, ay, p_mid.y), Vector3((center + left2 * hr2).x, ay, (center + left2 * hr2).y), Vector3.UP, asphalt_color)


func _add_land_road_span(
	st: SurfaceTool,
	a: Vector2,
	b: Vector2,
	seg: RoadSegment,
	at_node_a: bool = true,
	at_node_b: bool = true,
	trim_info: Dictionary = {},
	lamp_xforms: Array[Transform3D] = [],
	lamp_positions: Array[Vector2] = []
) -> void:
	var rw := seg.width if seg != null else road_width
	var sw := get_segment_sidewalk_width(seg)
	var is_avenue := seg != null and seg.tier == RoadTier.FOUR_LANE

	_add_strip_quad(st, a, b, rw, ASPHALT_Y, ASPHALT_Y, asphalt_color)

	var total_len := a.distance_to(b)
	var dir := (b - a).normalized()
	var right := Vector2(-dir.y, dir.x)

	var hr := rw * 0.5
	var hs := sw * 0.5

	# Raised left (-1) & right (+1) sidewalk curb prisms trimmed cleanly to junction miters
	var a_l_in := float(trim_info.get("a_left_in", 0.0)) if at_node_a else 0.0
	var a_l_out := float(trim_info.get("a_left_out", 0.0)) if at_node_a else 0.0
	var b_l_in := float(trim_info.get("b_left_in", 0.0)) if at_node_b else 0.0
	var b_l_out := float(trim_info.get("b_left_out", 0.0)) if at_node_b else 0.0
	_add_sidewalk_strip_prism(st, a, b, dir, -right, hr, hs, a_l_in, a_l_out, b_l_in, b_l_out, total_len)

	var a_r_in := float(trim_info.get("a_right_in", 0.0)) if at_node_a else 0.0
	var a_r_out := float(trim_info.get("a_right_out", 0.0)) if at_node_a else 0.0
	var b_r_in := float(trim_info.get("b_right_in", 0.0)) if at_node_b else 0.0
	var b_r_out := float(trim_info.get("b_right_out", 0.0)) if at_node_b else 0.0
	_add_sidewalk_strip_prism(st, a, b, dir, right, hr, hs, a_r_in, a_r_out, b_r_in, b_r_out, total_len)

	var smooth_a := false
	var smooth_b := false
	var is_junction_a := false
	var is_junction_b := false
	if seg != null and nodes.has(seg.node_a) and nodes.has(seg.node_b):
		var na: RoadNode = nodes[seg.node_a]
		var nb: RoadNode = nodes[seg.node_b]
		smooth_a = at_node_a and is_smooth_continuation_node(seg.node_a, seg, 45.0, true)
		smooth_b = at_node_b and is_smooth_continuation_node(seg.node_b, seg, 45.0, true)
		is_junction_a = at_node_a and na.connected_segments.size() >= 3
		is_junction_b = at_node_b and nb.connected_segments.size() >= 3

	var cw_pad_a := 0.0
	var cw_pad_b := 0.0
	var cw_len := 1.15
	if is_junction_a:
		var cw_start_a := maxf(a_l_in, a_r_in) + 0.35
		if cw_start_a + cw_len + 1.2 < total_len:
			_add_crosswalk(st, a + dir * (cw_start_a + cw_len * 0.5), dir, right, rw, cw_len)
			cw_pad_a = cw_start_a + cw_len + 0.50
	if is_junction_b:
		var cw_start_b := maxf(b_l_in, b_r_in) + 0.35
		if cw_start_b + cw_len + 1.2 < total_len - cw_pad_a:
			_add_crosswalk(st, b - dir * (cw_start_b + cw_len * 0.5), dir, right, rw, cw_len)
			cw_pad_b = cw_start_b + cw_len + 0.50

	if is_avenue:
		# Double yellow centerline (continuous across smooth degree-2 curve joints)
		var margin_a := 0.0 if smooth_a else maxf(minf(0.8, total_len * 0.12), cw_pad_a)
		var margin_b := 0.0 if smooth_b else maxf(minf(0.8, total_len * 0.12), cw_pad_b)
		if total_len > margin_a + margin_b + 0.4:
			var ca := a + dir * margin_a
			var cb := b - dir * margin_b
			for side: float in [-1.0, 1.0]:
				var off := right * (0.24 * side)
				_add_strip_quad(st, ca + off, cb + off, 0.16, MARKING_Y, MARKING_Y, avenue_center_line_color)

		# Dashed white lane dividers separating inner & outer lanes on each side
		var lane_div_offset := rw * 0.25
		var dash_len := 1.6
		var gap_len := 1.6
		var start_pad := 0.35 if smooth_a else maxf(1.0, cw_pad_a)
		var end_pad := 0.35 if smooth_b else maxf(1.0, cw_pad_b)
		var cursor := start_pad
		while cursor + dash_len < total_len - end_pad:
			var d0 := a + dir * cursor
			var d1 := a + dir * (cursor + dash_len)
			var y0 := _terrain_y(d0) + MARKING_Y
			var y1 := _terrain_y(d1) + MARKING_Y
			for side: float in [-1.0, 1.0]:
				var off := right * (lane_div_offset * side)
				_add_strip_quad(st, d0 + off, d1 + off, 0.18, y0, y1, line_color)
			cursor += dash_len + gap_len
	else:
		# Dashed center line
		var dash_len := 1.6
		var gap_len := 1.6
		var start_pad := 0.35 if smooth_a else maxf(1.0, cw_pad_a)
		var end_pad := 0.35 if smooth_b else maxf(1.0, cw_pad_b)
		var cursor := start_pad
		while cursor + dash_len < total_len - end_pad:
			var d0 := a + dir * cursor
			var d1 := a + dir * (cursor + dash_len)
			_add_strip_quad(st, d0, d1, 0.22, _terrain_y(d0) + MARKING_Y, _terrain_y(d1) + MARKING_Y, line_color)
			cursor += dash_len + gap_len

	# Collect evenly spaced sidewalk streetlights (skipping intersections, crosswalks, and bridges)
	var lamp_start := maxf(maxf(a_l_out, a_r_out), cw_pad_a) + 1.8
	var lamp_end := total_len - (maxf(maxf(b_l_out, b_r_out), cw_pad_b) + 1.8)
	if lamp_end > lamp_start + 0.5:
		var spacing := 12.5 if is_avenue else 11.5
		var lat_off := hr + (hs - hr) * 0.42
		var pos_cursor := lamp_start + fmod(float(seg.id) * 2.3, 3.5)
		var step_idx := 0
		while pos_cursor <= lamp_end:
			var sides_to_place: Array[float] = []
			if is_avenue:
				sides_to_place = [-1.0, 1.0]
			elif ((step_idx + seg.id) & 1) == 0:
				sides_to_place = [1.0]
			else:
				sides_to_place = [-1.0]
			for side: float in sides_to_place:
				var p2 := a + dir * pos_cursor + right * (side * lat_off)
				if map_generator != null and not map_generator.is_land_at_world(Vector3(p2.x, 0.0, p2.y)):
					continue
				var too_close := false
				for existing: Vector2 in lamp_positions:
					if existing.distance_squared_to(p2) < 20.25: # 4.5m min separation
						too_close = true
						break
				if too_close:
					continue
				lamp_positions.append(p2)
				var inward := -right * side
				var z_axis := Vector3(inward.x, 0.0, inward.y).normalized()
				var x_axis := Vector3.UP.cross(z_axis).normalized()
				var lamp_y := _terrain_y(a + dir * pos_cursor) + SIDEWALK_HEIGHT
				lamp_xforms.append(Transform3D(Basis(x_axis, Vector3.UP, z_axis), Vector3(p2.x, lamp_y, p2.y)))
			pos_cursor += spacing
			step_idx += 1


func _add_sidewalk_strip_prism(
	st: SurfaceTool,
	a: Vector2,
	b: Vector2,
	dir: Vector2,
	outward: Vector2,
	inner_off: float,
	outer_off: float,
	a_in_trim: float,
	a_out_trim: float,
	b_in_trim: float,
	b_out_trim: float,
	total_len: float
) -> void:
	if a_in_trim + b_in_trim >= total_len - 0.05 or a_out_trim + b_out_trim >= total_len - 0.05:
		return

	var i0 := a + dir * a_in_trim + outward * inner_off
	var i1 := b - dir * b_in_trim + outward * inner_off
	var o0 := a + dir * a_out_trim + outward * outer_off
	var o1 := b - dir * b_out_trim + outward * outer_off

	var top_col := sidewalk_color
	var curb_col := sidewalk_color.darkened(0.14)
	var outer_col := sidewalk_color.darkened(0.10)
	var inward_3 := Vector3(-outward.x, 0.0, -outward.y)
	var outward_3 := Vector3(outward.x, 0.0, outward.y)

	var top0 := SIDEWALK_HEIGHT
	var top1 := SIDEWALK_HEIGHT
	var in_bot0 := ASPHALT_Y - 0.004
	var in_bot1 := ASPHALT_Y - 0.004
	var out_bot0 := 0.0
	var out_bot1 := 0.0

	# Raised top walkway surface
	_add_quad_outward(
		st,
		Vector3(i0.x, top0, i0.y),
		Vector3(o0.x, top0, o0.y),
		Vector3(o1.x, top1, o1.y),
		Vector3(i1.x, top1, i1.y),
		Vector3.UP,
		top_col
	)

	# Inner curb drop face facing the asphalt (-outward)
	_add_quad_outward(
		st,
		Vector3(i0.x, in_bot0, i0.y),
		Vector3(i0.x, top0, i0.y),
		Vector3(i1.x, top1, i1.y),
		Vector3(i1.x, in_bot1, i1.y),
		inward_3,
		curb_col
	)

	# Outer edge face dropping cleanly to ground (+outward)
	_add_quad_outward(
		st,
		Vector3(o0.x, out_bot0, o0.y),
		Vector3(o0.x, top0, o0.y),
		Vector3(o1.x, top1, o1.y),
		Vector3(o1.x, out_bot1, o1.y),
		outward_3,
		outer_col
	)


func _add_sidewalk_arc_prism(
	st: SurfaceTool,
	center: Vector2,
	start_ang: float,
	sweep: float,
	r_in_start: float,
	r_in_end: float,
	r_out_start: float,
	r_out_end: float,
	steps: int,
	base_y: float = 0.0
) -> void:
	var top_y := base_y + SIDEWALK_HEIGHT
	var inner_bot_y := base_y + ASPHALT_Y - 0.004
	var outer_bot_y := base_y
	var top_col := sidewalk_color
	var curb_col := sidewalk_color.darkened(0.14)
	var outer_col := sidewalk_color.darkened(0.10)

	for i in range(steps):
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var a0 := start_ang + sweep * t0
		var a1 := start_ang + sweep * t1
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var d_mid := (d0 + d1).normalized()

		var ri0 := lerpf(r_in_start, r_in_end, t0)
		var ri1 := lerpf(r_in_start, r_in_end, t1)
		var ro0 := lerpf(r_out_start, r_out_end, t0)
		var ro1 := lerpf(r_out_start, r_out_end, t1)

		var pi0 := center + d0 * ri0
		var pi1 := center + d1 * ri1
		var po0 := center + d0 * ro0
		var po1 := center + d1 * ro1

		_add_quad_outward(
			st,
			Vector3(pi0.x, top_y, pi0.y),
			Vector3(po0.x, top_y, po0.y),
			Vector3(po1.x, top_y, po1.y),
			Vector3(pi1.x, top_y, pi1.y),
			Vector3.UP,
			top_col
		)
		_add_quad_outward(
			st,
			Vector3(pi0.x, inner_bot_y, pi0.y),
			Vector3(pi0.x, top_y, pi0.y),
			Vector3(pi1.x, top_y, pi1.y),
			Vector3(pi1.x, inner_bot_y, pi1.y),
			Vector3(-d_mid.x, 0.0, -d_mid.y),
			curb_col
		)
		_add_quad_outward(
			st,
			Vector3(po0.x, outer_bot_y, po0.y),
			Vector3(po0.x, top_y, po0.y),
			Vector3(po1.x, top_y, po1.y),
			Vector3(po1.x, outer_bot_y, po1.y),
			Vector3(d_mid.x, 0.0, d_mid.y),
			outer_col
		)


func _add_crosswalk(
	st: SurfaceTool,
	center: Vector2,
	dir: Vector2,
	right: Vector2,
	rw: float,
	stripe_len: float
) -> void:
	var usable_w := rw - 0.75
	var stripe_w := 0.34
	var spacing := 0.72
	var count := maxi(2, int(floor(usable_w / spacing)) + 1)
	var span_w := float(count - 1) * spacing
	var half_len := stripe_len * 0.5
	var cw_col := line_color.darkened(0.03)
	var y0 := _terrain_y(center - dir * half_len) + MARKING_Y
	var y1 := _terrain_y(center + dir * half_len) + MARKING_Y
	for i in range(count):
		var lat := -span_w * 0.5 + float(i) * spacing
		var p0 := center + right * lat - dir * half_len
		var p1 := center + right * lat + dir * half_len
		_add_strip_quad(st, p0, p1, stripe_w, y0, y1, cw_col)


func _add_quad_outward(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	outward_dir: Vector3,
	col: Color
) -> void:
	_add_tri_outward(st, a, b, c, outward_dir, col)
	_add_tri_outward(st, a, c, d, outward_dir, col)


func _add_tri_outward(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward_dir: Vector3,
	col: Color
) -> void:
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


func _add_bridge_span(st: SurfaceTool, a: Vector2, b: Vector2, seg: RoadSegment) -> void:
	var rw := seg.width if seg != null else road_width
	var is_avenue := seg != null and seg.tier == RoadTier.FOUR_LANE
	var walkway_w := 0.58
	var total_w := rw + walkway_w * 2.0
	var hw := total_w * 0.5
	var hr := rw * 0.5

	var span_len := a.distance_to(b)
	if span_len < 0.2:
		return
	var dir := (b - a).normalized()
	var right := Vector2(-dir.y, dir.x)
	var steps := clampi(int(ceil(span_len / 1.45)), 6, 18)

	var concrete_col := bridge_rail_color.darkened(0.05)
	var curb_col := bridge_rail_color.darkened(0.14)
	var arch_side_col := bridge_rail_color.darkened(0.09)
	var soffit_col := bridge_rail_color.darkened(0.30)
	var rail_col := Color(0.95, 0.95, 0.93)
	var rail_shade := rail_col.darkened(0.12)

	var y_a := _terrain_y(a)
	var y_b := _terrain_y(b)
	var crown_deck_y := sample_bridge_arch_y(span_len * 0.5, span_len, bridge_height, y_a, y_b)
	var crown_soffit_y := crown_deck_y - 0.34
	var abutment_bot_y := minf(-0.88, minf(y_a, y_b) - 1.2)

	for i in range(steps):
		var u0 := float(i) / float(steps)
		var u1 := float(i + 1) / float(steps)
		var p0 := a.lerp(b, u0)
		var p1 := a.lerp(b, u1)
		var y0 := sample_bridge_arch_y(u0 * span_len, span_len, bridge_height, y_a, y_b)
		var y1 := sample_bridge_arch_y(u1 * span_len, span_len, bridge_height, y_a, y_b)

		var arch_t0 := pow(sin(u0 * PI), 0.65)
		var arch_t1 := pow(sin(u1 * PI), 0.65)
		var ys0 := lerpf(abutment_bot_y, crown_soffit_y, arch_t0)
		var ys1 := lerpf(abutment_bot_y, crown_soffit_y, arch_t1)

		# 1. Arched roadway asphalt deck
		_add_strip_quad(st, p0, p1, rw, y0, y1, bridge_deck_color)

		# 2. Road markings along the arched deck
		if is_avenue:
			for side: float in [-1.0, 1.0]:
				var off := right * (0.24 * side)
				_add_strip_quad(st, p0 + off, p1 + off, 0.16, y0 + 0.008, y1 + 0.008, avenue_center_line_color)
			if (i & 1) == 0:
				for side: float in [-1.0, 1.0]:
					var loff := right * (rw * 0.25 * side)
					_add_strip_quad(st, p0 + loff, p1 + loff, 0.16, y0 + 0.008, y1 + 0.008, line_color)
		elif (i & 1) == 0:
			_add_strip_quad(st, p0, p1, 0.20, y0 + 0.008, y1 + 0.008, line_color)

		# 3. Left & right raised concrete bridge walkways, spandrel arch walls, and railings
		var sw0 := y0 + SIDEWALK_HEIGHT
		var sw1 := y1 + SIDEWALK_HEIGHT
		for side: float in [-1.0, 1.0]:
			var in0 := p0 + right * (side * hr)
			var in1 := p1 + right * (side * hr)
			var out0 := p0 + right * (side * hw)
			var out1 := p1 + right * (side * hw)
			var out_n := Vector3(right.x * side, 0.0, right.y * side)

			# Walkway top + inner curb
			_add_quad_outward(st, Vector3(in0.x, sw0, in0.y), Vector3(out0.x, sw0, out0.y), Vector3(out1.x, sw1, out1.y), Vector3(in1.x, sw1, in1.y), Vector3.UP, concrete_col)
			_add_quad_outward(st, Vector3(in0.x, y0 - 0.01, in0.y), Vector3(in0.x, sw0, in0.y), Vector3(in1.x, sw1, in1.y), Vector3(in1.x, y1 - 0.01, in1.y), -out_n, curb_col)

			# Solid arched concrete spandrel facade down to the lower arch curve
			_add_quad_outward(st, Vector3(out0.x, ys0, out0.y), Vector3(out0.x, sw0, out0.y), Vector3(out1.x, sw1, out1.y), Vector3(out1.x, ys1, out1.y), out_n, arch_side_col)

			# Top handrail bar & mid bar following the arch
			var r_off := right * (side * (hw - 0.11))
			var rp0 := p0 + r_off
			var rp1 := p1 + r_off
			_add_bridge_beam(st, Vector3(rp0.x, sw0 + 0.46, rp0.y), Vector3(rp1.x, sw1 + 0.46, rp1.y), right, 0.11, 0.09, rail_col, rail_shade)
			_add_bridge_beam(st, Vector3(rp0.x, sw0 + 0.24, rp0.y), Vector3(rp1.x, sw1 + 0.24, rp1.y), right, 0.07, 0.06, rail_col, rail_shade)

			# Vertical white baluster post at step start (and thicker end bollard at i == 0)
			var post_w := 0.20 if i == 0 else 0.09
			var post_h := 0.56 if i == 0 else 0.46
			_add_bridge_post(st, rp0, dir, right, sw0, post_h, post_w, rail_col, rail_shade)
			if i == steps - 1:
				_add_bridge_post(st, rp1, dir, right, sw1, 0.56, 0.20, rail_col, rail_shade)

		# 4. Shaded arched underside soffit spanning across the bridge width
		var s_l0 := p0 - right * hw
		var s_r0 := p0 + right * hw
		var s_r1 := p1 + right * hw
		var s_l1 := p1 - right * hw
		_add_quad_outward(
			st,
			Vector3(s_l0.x, ys0, s_l0.y),
			Vector3(s_r0.x, ys0, s_r0.y),
			Vector3(s_r1.x, ys1, s_r1.y),
			Vector3(s_l1.x, ys1, s_l1.y),
			Vector3.DOWN,
			soffit_col
		)


func _add_bridge_beam(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	right_2d: Vector2,
	width: float,
	height: float,
	top_col: Color,
	side_col: Color
) -> void:
	var r3 := Vector3(right_2d.x, 0.0, right_2d.y) * (width * 0.5)
	var hh := height * 0.5
	var t0l := p0 - r3 + Vector3(0.0, hh, 0.0)
	var t0r := p0 + r3 + Vector3(0.0, hh, 0.0)
	var t1r := p1 + r3 + Vector3(0.0, hh, 0.0)
	var t1l := p1 - r3 + Vector3(0.0, hh, 0.0)
	var b0l := p0 - r3 - Vector3(0.0, hh, 0.0)
	var b0r := p0 + r3 - Vector3(0.0, hh, 0.0)
	var b1r := p1 + r3 - Vector3(0.0, hh, 0.0)
	var b1l := p1 - r3 - Vector3(0.0, hh, 0.0)
	var r_norm := Vector3(right_2d.x, 0.0, right_2d.y)

	_add_quad_outward(st, t0l, t0r, t1r, t1l, Vector3.UP, top_col)
	_add_quad_outward(st, b0r, t0r, t1r, b1r, r_norm, side_col)
	_add_quad_outward(st, b1l, t1l, t0l, b0l, -r_norm, side_col)


func _add_bridge_post(
	st: SurfaceTool,
	center_2d: Vector2,
	dir_2d: Vector2,
	right_2d: Vector2,
	y_base: float,
	height: float,
	thickness: float,
	top_col: Color,
	side_col: Color
) -> void:
	var ht := thickness * 0.5
	var c00 := center_2d - dir_2d * ht - right_2d * ht
	var c10 := center_2d + dir_2d * ht - right_2d * ht
	var c11 := center_2d + dir_2d * ht + right_2d * ht
	var c01 := center_2d - dir_2d * ht + right_2d * ht
	var y1 := y_base + height

	var b00 := Vector3(c00.x, y_base, c00.y)
	var b10 := Vector3(c10.x, y_base, c10.y)
	var b11 := Vector3(c11.x, y_base, c11.y)
	var b01 := Vector3(c01.x, y_base, c01.y)
	var t00 := Vector3(c00.x, y1, c00.y)
	var t10 := Vector3(c10.x, y1, c10.y)
	var t11 := Vector3(c11.x, y1, c11.y)
	var t01 := Vector3(c01.x, y1, c01.y)

	var nd := Vector3(dir_2d.x, 0.0, dir_2d.y)
	var nr := Vector3(right_2d.x, 0.0, right_2d.y)
	_add_quad_outward(st, t00, t10, t11, t01, Vector3.UP, top_col)
	_add_quad_outward(st, b00, t00, t10, b10, -nr, side_col)
	_add_quad_outward(st, b11, t11, t01, b01, nr, side_col)
	_add_quad_outward(st, b01, t01, t00, b00, -nd, side_col)
	_add_quad_outward(st, b10, t10, t11, b11, nd, side_col)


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

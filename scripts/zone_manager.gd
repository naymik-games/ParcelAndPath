extends Node3D
class_name ZoneManager

signal parcel_removed(parcel_id: int)
signal zones_cleared

enum ZoneType { NONE, RESIDENTIAL, COMMERCIAL, INDUSTRIAL, PARK, FARM }
enum AnchorMode { ROAD_FRONTAGE, FREE_AREA }

const ZONE_SPECS := {
	ZoneType.RESIDENTIAL: { "width": 9.0, "depth": 11.0, "min_area": 22.0 },
	ZoneType.COMMERCIAL: { "width": 12.0, "depth": 14.0, "min_area": 32.0 },
	ZoneType.INDUSTRIAL: { "width": 18.0, "depth": 20.0, "min_area": 50.0 },
}

const ZONE_FILL_COLORS := {
	ZoneType.RESIDENTIAL: Color(0.22, 0.78, 0.35, 0.34),
	ZoneType.COMMERCIAL: Color(0.22, 0.56, 0.92, 0.34),
	ZoneType.INDUSTRIAL: Color(0.92, 0.76, 0.20, 0.34),
	ZoneType.PARK: Color(0.28, 0.84, 0.48, 0.36),
	ZoneType.FARM: Color(0.86, 0.66, 0.22, 0.36),
}

const ZONE_BORDER_COLORS := {
	ZoneType.RESIDENTIAL: Color(0.28, 0.92, 0.42, 0.85),
	ZoneType.COMMERCIAL: Color(0.32, 0.68, 1.0, 0.85),
	ZoneType.INDUSTRIAL: Color(1.0, 0.85, 0.28, 0.85),
	ZoneType.PARK: Color(0.38, 0.96, 0.58, 0.90),
	ZoneType.FARM: Color(0.96, 0.78, 0.30, 0.90),
}


class Parcel:
	var id: int
	var zone_type: ZoneType
	var anchor_mode: AnchorMode
	var center: Vector2
	var forward_dir: Vector2
	var outward_normal: Vector2
	var size: Vector2
	var polygon: PackedVector2Array
	var bounding_radius: float
	var area_sq_m: float = 0.0
	var road_segment_id: int
	var building_id: int = -1

	func _init(
		p_id: int,
		p_zone: ZoneType,
		p_anchor: AnchorMode,
		p_center: Vector2,
		p_dir: Vector2,
		p_normal: Vector2,
		p_size: Vector2,
		p_poly: PackedVector2Array,
		p_seg_id: int
	) -> void:
		id = p_id
		zone_type = p_zone
		anchor_mode = p_anchor
		center = p_center
		forward_dir = p_dir
		outward_normal = p_normal
		size = p_size
		polygon = p_poly
		area_sq_m = ZoneManager.compute_polygon_area(p_poly)
		var max_r := 0.0
		for pt: Vector2 in p_poly:
			max_r = maxf(max_r, p_center.distance_to(pt))
		bounding_radius = maxf(max_r, p_size.length() * 0.5)
		road_segment_id = p_seg_id


@export var road_network: RoadNetwork
@export var map_generator: MapGenerator

var parcels: Dictionary = {} # int -> Parcel
var _next_parcel_id: int = 1
var _mesh_inst: MeshInstance3D


func _ready() -> void:
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "ZoneOverlayMesh"
	add_child(_mesh_inst)

	if road_network:
		road_network.road_added.connect(_on_road_added)
		road_network.road_removed.connect(_on_road_removed)


func clear_all() -> void:
	parcels.clear()
	_next_parcel_id = 1
	rebuild_mesh()
	zones_cleared.emit()


func get_parcel_at(pt: Vector2) -> Parcel:
	for p: Parcel in parcels.values():
		if pt.distance_to(p.center) <= p.bounding_radius:
			if Geometry2D.is_point_in_polygon(pt, p.polygon):
				return p
	return null


func remove_parcel(parcel_id: int) -> bool:
	if not parcels.has(parcel_id):
		return false
	parcels.erase(parcel_id)
	parcel_removed.emit(parcel_id)
	rebuild_mesh()
	return true


func remove_parcels_overlapping_segment(a: Vector2, b: Vector2, half_width: float) -> void:
	var to_remove: Array[int] = []
	for p: Parcel in parcels.values():
		if _polygon_overlaps_segment(p.center, p.polygon, a, b, half_width):
			to_remove.append(p.id)

	if to_remove.is_empty():
		return

	for pid: int in to_remove:
		parcels.erase(pid)
		parcel_removed.emit(pid)

	rebuild_mesh()


# --- R/C/I POLYGON DISTRICT SUBDIVISION ---

func prepare_subdivided_zone(
	raw_poly: PackedVector2Array,
	zone_type: ZoneType,
	service_manager: ServiceBuildingManager = null
) -> Dictionary:
	if raw_poly.size() < 3 or road_network == null or not ZONE_SPECS.has(zone_type):
		return { "valid": false, "reason": "Need at least 3 points" }

	var spec: Dictionary = ZONE_SPECS[zone_type]
	var lot_frontage: float = spec["width"]
	var lot_depth: float = spec["depth"]
	var min_area: float = spec["min_area"]

	var working_pieces := _clip_against_obstacles(raw_poly, service_manager)
	if working_pieces.is_empty():
		return { "valid": false, "reason": "Blocked by existing roads or buildings" }

	var generated_lots: Array[Dictionary] = []

	var seg_ids := road_network.segments.keys()
	seg_ids.sort()

	for seg_id: int in seg_ids:
		if working_pieces.is_empty():
			break

		var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
		var a: Vector2 = road_network.nodes[seg.node_a].pos
		var b: Vector2 = road_network.nodes[seg.node_b].pos
		var seg_vec := b - a
		var seg_len := seg_vec.length()

		var seg_sw := road_network.get_segment_sidewalk_width(seg)
		var frontage_offset := seg_sw * 0.5 + 0.12
		var base_junction_margin := seg_sw * 0.5 + 0.35
		var start_margin := 0.35 if road_network.is_smooth_continuation_node(seg.node_a, seg, 45.0, false) else base_junction_margin
		var end_margin := 0.35 if road_network.is_smooth_continuation_node(seg.node_b, seg, 45.0, false) else base_junction_margin
		if seg_len <= start_margin + end_margin + 3.0:
			continue

		var dir := seg_vec / seg_len
		var right_normal := Vector2(-dir.y, dir.x)
		var u_start_limit := start_margin
		var u_end_limit := seg_len - end_margin

		for side: float in [1.0, -1.0]:
			if working_pieces.is_empty():
				break

			var normal := right_normal * side
			# Band starting right at the sidewalk edge and extending lot_depth inward
			var band_poly := _build_oriented_quad(
				a + dir * u_start_limit + normal * (frontage_offset - 0.30),
				a + dir * u_end_limit + normal * (frontage_offset - 0.30),
				normal,
				lot_depth + 0.30
			)

			var road_regions: Array[PackedVector2Array] = []
			for piece: PackedVector2Array in working_pieces:
				var inter := _extract_outer_polygons(Geometry2D.intersect_polygons(piece, band_poly))
				for reg: PackedVector2Array in inter:
					if compute_polygon_area(reg) >= min_area * 0.7:
						road_regions.append(reg)

			if road_regions.is_empty():
				continue

			var claimed_in_pass: Array[PackedVector2Array] = []

			for reg: PackedVector2Array in road_regions:
				# Project region onto road axis to find frontage span
				var u_min := INF
				var u_max := -INF
				for pt: Vector2 in reg:
					var u := (pt - a).dot(dir)
					u_min = minf(u_min, u)
					u_max = maxf(u_max, u)

				u_min = maxf(u_min, u_start_limit)
				u_max = minf(u_max, u_end_limit)
				var span_len := u_max - u_min
				if span_len < 4.5:
					continue

				var num_lots := maxi(1, int(round(span_len / lot_frontage)))
				var step_u := span_len / float(num_lots)
				if step_u < 4.5 and num_lots > 1:
					num_lots -= 1
					step_u = span_len / float(num_lots)

				for i in range(num_lots):
					var su0 := u_min + float(i) * step_u
					var su1 := u_min + float(i + 1) * step_u
					var slice_box := _build_oriented_quad(
						a + dir * su0 + normal * (frontage_offset - 0.45),
						a + dir * su1 + normal * (frontage_offset - 0.45),
						normal,
						lot_depth + 0.65
					)

					var sub_polys := _extract_outer_polygons(Geometry2D.intersect_polygons(reg, slice_box))
					for sp: PackedVector2Array in sub_polys:
						var area := compute_polygon_area(sp)
						if area < min_area:
							continue
						if not _polygon_touches_road_frontage(sp, a + dir * u_start_limit, a + dir * u_end_limit, frontage_offset + 1.85):
							continue
						if not _is_polygon_on_valid_grass(sp):
							continue

						var centroid := compute_polygon_centroid(sp)
						var inscribed := compute_inscribed_box(sp, dir, normal, 3.2, 3.2)
						if inscribed.is_empty():
							continue

						var b_size: Vector2 = inscribed["size"]
						generated_lots.append({
							"zone_type": zone_type,
							"polygon": sp,
							"center": centroid,
							"dir": dir,
							"normal": normal,
							"size": b_size,
							"segment_id": seg_id,
						})
						claimed_in_pass.append(_expand_polygon(sp, 0.08))

			# Subtract claimed lots so angled corner roads don't double-zone the same corner
			for claimed: PackedVector2Array in claimed_in_pass:
				working_pieces = _subtract_obstacle_from_pieces(working_pieces, claimed)

	if generated_lots.is_empty():
		return { "valid": false, "reason": "No road-frontage lots fit inside area" }

	var avg_center := Vector2.ZERO
	for lot: Dictionary in generated_lots:
		avg_center += lot["center"]
	avg_center /= float(generated_lots.size())

	return {
		"valid": true,
		"lots": generated_lots,
		"center": avg_center,
		"cost": 0,
		"reason": "%d lots ready" % generated_lots.size(),
	}


func commit_subdivided_lots(prepared: Dictionary) -> Array[Parcel]:
	var created: Array[Parcel] = []
	if not prepared.get("valid", false):
		return created

	var lots: Array = prepared.get("lots", [])
	for lot: Dictionary in lots:
		var p_id := _next_parcel_id
		_next_parcel_id += 1

		var poly: PackedVector2Array = lot["polygon"]
		var p := Parcel.new(
			p_id,
			lot["zone_type"],
			AnchorMode.ROAD_FRONTAGE,
			lot["center"],
			lot["dir"],
			lot["normal"],
			lot["size"],
			poly,
			lot["segment_id"]
		)
		parcels[p_id] = p
		created.append(p)

		if map_generator:
			map_generator.remove_trees_in_polygon(poly)

	if not created.is_empty():
		rebuild_mesh()

	return created


# --- FREE-AREA POLYGON PREPARATION (PARKS & FARMS) ---

func prepare_free_area_polygon(
	raw_poly: PackedVector2Array,
	service_manager: ServiceBuildingManager = null,
	min_area: float = 36.0,
	require_road_access: bool = false
) -> Dictionary:
	if raw_poly.size() < 3:
		return { "valid": false, "reason": "Need at least 3 points" }

	var pieces := _clip_against_obstacles(raw_poly, service_manager)
	if pieces.is_empty():
		return { "valid": false, "reason": "Overlaps existing roads or buildings" }

	var best_poly := PackedVector2Array()
	var best_area := 0.0
	for piece: PackedVector2Array in pieces:
		var a := compute_polygon_area(piece)
		if a > best_area:
			best_area = a
			best_poly = piece

	if best_poly.size() < 3 or best_area < min_area:
		return { "valid": false, "reason": "Area too small" }

	if not _is_polygon_on_valid_grass(best_poly):
		return { "valid": false, "reason": "Must be on grass" }

	var centroid := compute_polygon_centroid(best_poly)
	var road_info := _find_closest_road_access(best_poly)
	if require_road_access and road_info["segment_id"] == -1:
		return { "valid": false, "reason": "Must border a road or farm" }

	return {
		"valid": true,
		"polygon": best_poly,
		"center": centroid,
		"area": best_area,
		"road_segment_id": road_info["segment_id"],
		"road_access_pt": road_info["poly_pt"],
		"reason": "Valid (%d m²)" % int(round(best_area)),
	}


func add_free_area_parcel(
	zone_type: ZoneType,
	poly: PackedVector2Array,
	road_segment_id: int = -1
) -> Parcel:
	if poly.size() < 3:
		return null

	var clean_poly := poly.duplicate()
	if not Geometry2D.is_polygon_clockwise(clean_poly):
		clean_poly.reverse()

	var centroid := compute_polygon_centroid(clean_poly)

	var best_dir := Vector2.RIGHT
	var best_len := 0.0
	var min_pt := clean_poly[0]
	var max_pt := clean_poly[0]

	for i in range(clean_poly.size()):
		var p0 := clean_poly[i]
		var p1 := clean_poly[(i + 1) % clean_poly.size()]
		min_pt = min_pt.min(p0)
		max_pt = max_pt.max(p0)
		var edge_len := p0.distance_to(p1)
		if edge_len > best_len:
			best_len = edge_len
			best_dir = (p1 - p0) / edge_len

	var normal := Vector2(-best_dir.y, best_dir.x)
	var bbox_size := max_pt - min_pt

	var seg_id := road_segment_id
	if seg_id == -1:
		seg_id = _find_closest_road_access(clean_poly)["segment_id"]

	var p_id := _next_parcel_id
	_next_parcel_id += 1

	var parcel := Parcel.new(
		p_id,
		zone_type,
		AnchorMode.FREE_AREA,
		centroid,
		best_dir,
		normal,
		bbox_size,
		clean_poly,
		seg_id
	)
	parcels[p_id] = parcel

	if map_generator:
		map_generator.remove_trees_in_polygon(clean_poly)

	rebuild_mesh()
	return parcel


# --- GEOMETRY & INSCRIBED BOX HELPERS ---

static func compute_inscribed_box(
	poly: PackedVector2Array,
	dir: Vector2,
	normal: Vector2,
	min_width: float = 3.2,
	min_depth: float = 3.2
) -> Dictionary:
	if poly.size() < 3:
		return {}

	var v_min := INF
	var v_max := -INF
	for pt: Vector2 in poly:
		var v := pt.dot(normal)
		v_min = minf(v_min, v)
		v_max = maxf(v_max, v)

	var total_depth := v_max - v_min
	if total_depth < min_depth + 0.4:
		return {}

	var front_setback := 0.30
	var rear_setback := 0.30
	var usable_depth := total_depth - front_setback - rear_setback
	if usable_depth < min_depth:
		return {}

	var best_area := 0.0
	var best_center := Vector2.ZERO
	var best_size := Vector2.ZERO

	for frac: float in [1.0, 0.85, 0.70, 0.55, 0.42]:
		var d := usable_depth * frac
		if d < min_depth:
			continue
		var v0 := v_min + front_setback
		var v1 := v0 + d
		var span := _scanline_u_span(poly, dir, normal, v0, v1)
		if span.is_empty():
			continue
		var w := float(span["u_max"]) - float(span["u_min"]) - 0.40
		if w < min_width:
			continue
		var area := w * d
		if area > best_area:
			best_area = area
			var u_mid := (float(span["u_min"]) + float(span["u_max"])) * 0.5
			var v_mid := (v0 + v1) * 0.5
			best_center = dir * u_mid + normal * v_mid
			best_size = Vector2(w, d)

	if best_area <= 0.0:
		return {}

	return {
		"center": best_center,
		"size": best_size,
	}


static func _scanline_u_span(
	poly: PackedVector2Array,
	dir: Vector2,
	normal: Vector2,
	v0: float,
	v1: float
) -> Dictionary:
	var safe_u_min := -INF
	var safe_u_max := INF
	var n := poly.size()

	for sample_v: float in [v0, (v0 + v1) * 0.5, v1]:
		var hits: Array[float] = []
		for i in range(n):
			var p0 := poly[i]
			var p1 := poly[(i + 1) % n]
			var va := p0.dot(normal)
			var vb := p1.dot(normal)
			if (va <= sample_v and vb >= sample_v) or (vb <= sample_v and va >= sample_v):
				var dv := vb - va
				if absf(dv) > 0.0001:
					var t := (sample_v - va) / dv
					var pt := p0.lerp(p1, t)
					hits.append(pt.dot(dir))
		if hits.size() < 2:
			return {}
		hits.sort()
		safe_u_min = maxf(safe_u_min, hits[0])
		safe_u_max = minf(safe_u_max, hits[hits.size() - 1])

	if safe_u_max <= safe_u_min:
		return {}
	return { "u_min": safe_u_min, "u_max": safe_u_max }


static func compute_polygon_area(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 3:
		return 0.0
	var twice_area := 0.0
	for i in range(n):
		var p0 := poly[i]
		var p1 := poly[(i + 1) % n]
		twice_area += (p0.x * p1.y) - (p1.x * p0.y)
	return absf(twice_area) * 0.5


static func compute_polygon_centroid(poly: PackedVector2Array) -> Vector2:
	var n := poly.size()
	if n == 0:
		return Vector2.ZERO
	if n < 3:
		var avg := Vector2.ZERO
		for pt: Vector2 in poly:
			avg += pt
		return avg / float(n)

	var twice_area := 0.0
	var cx := 0.0
	var cy := 0.0
	for i in range(n):
		var p0 := poly[i]
		var p1 := poly[(i + 1) % n]
		var cross := (p0.x * p1.y) - (p1.x * p0.y)
		twice_area += cross
		cx += (p0.x + p1.x) * cross
		cy += (p0.y + p1.y) * cross

	if absf(twice_area) < 0.001:
		var avg := Vector2.ZERO
		for pt: Vector2 in poly:
			avg += pt
		return avg / float(n)

	return Vector2(cx / (3.0 * twice_area), cy / (3.0 * twice_area))


func _clip_against_obstacles(
	raw_poly: PackedVector2Array,
	service_manager: ServiceBuildingManager
) -> Array[PackedVector2Array]:
	var working := raw_poly.duplicate()
	if not Geometry2D.is_polygon_clockwise(working):
		working.reverse()

	var pieces: Array[PackedVector2Array] = [working]

	for existing: Parcel in parcels.values():
		pieces = _subtract_obstacle_from_pieces(pieces, _expand_polygon(existing.polygon, 0.12))
		if pieces.is_empty():
			return []

	if service_manager:
		for srv: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			pieces = _subtract_obstacle_from_pieces(pieces, _expand_polygon(srv.polygon, 0.15))
			if pieces.is_empty():
				return []

	if road_network:
		for seg: RoadNetwork.RoadSegment in road_network.segments.values():
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b: Vector2 = road_network.nodes[seg.node_b].pos
			if a.distance_to(b) < 0.2:
				continue
			var half_w := road_network.get_segment_sidewalk_width(seg) * 0.5 + 0.10
			var dir := (b - a).normalized()
			var right := Vector2(-dir.y, dir.x)
			var road_poly := PackedVector2Array([
				a - dir * half_w - right * half_w,
				b + dir * half_w - right * half_w,
				b + dir * half_w + right * half_w,
				a - dir * half_w + right * half_w,
			])
			pieces = _subtract_obstacle_from_pieces(pieces, road_poly)
			if pieces.is_empty():
				return []

	return pieces


func _subtract_obstacle_from_pieces(
	pieces: Array[PackedVector2Array],
	obstacle: PackedVector2Array
) -> Array[PackedVector2Array]:
	var next_pieces: Array[PackedVector2Array] = []
	for piece: PackedVector2Array in pieces:
		var clipped := Geometry2D.clip_polygons(piece, obstacle)
		for res: PackedVector2Array in _extract_outer_polygons(clipped):
			next_pieces.append(res)
	return next_pieces


func _extract_outer_polygons(raw_list: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for res: PackedVector2Array in raw_list:
		# Clipper returns outer boundaries CCW and holes CW
		if res.size() >= 3 and not Geometry2D.is_polygon_clockwise(res):
			var cw := res.duplicate()
			cw.reverse()
			out.append(cw)
	return out


func _build_oriented_quad(p0: Vector2, p1: Vector2, normal: Vector2, depth: float) -> PackedVector2Array:
	return PackedVector2Array([
		p0,
		p1,
		p1 + normal * depth,
		p0 + normal * depth,
	])


func _expand_polygon(poly: PackedVector2Array, margin: float) -> PackedVector2Array:
	var c := compute_polygon_centroid(poly)
	var out := PackedVector2Array()
	for pt: Vector2 in poly:
		var diff := pt - c
		var length := diff.length()
		if length > 0.01:
			out.append(pt + (diff / length) * margin)
		else:
			out.append(pt)
	return out


func _polygon_touches_road_frontage(
	poly: PackedVector2Array,
	seg_a: Vector2,
	seg_b: Vector2,
	max_frontage_dist: float
) -> bool:
	for pt: Vector2 in poly:
		if Geometry2D.get_closest_point_to_segment(pt, seg_a, seg_b).distance_to(pt) <= max_frontage_dist:
			return true
	var n := poly.size()
	for i in range(n):
		var mid := (poly[i] + poly[(i + 1) % n]) * 0.5
		if Geometry2D.get_closest_point_to_segment(mid, seg_a, seg_b).distance_to(mid) <= max_frontage_dist:
			return true
	return false


func _is_polygon_on_valid_grass(poly: PackedVector2Array) -> bool:
	if map_generator == null:
		return true
	var half_w := map_generator.map_size.x * 0.5 - 2.0
	var half_d := map_generator.map_size.y * 0.5 - 2.0
	for pt: Vector2 in poly:
		if absf(pt.x) > half_w or absf(pt.y) > half_d:
			return false
		if not map_generator.is_grass_at_world(Vector3(pt.x, 0.0, pt.y)):
			return false
	var c := compute_polygon_centroid(poly)
	if Geometry2D.is_point_in_polygon(c, poly):
		if not map_generator.is_grass_at_world(Vector3(c.x, 0.0, c.y)):
			return false
	return true


func _find_closest_road_access(poly: PackedVector2Array) -> Dictionary:
	var best_seg_id := -1
	var best_poly_pt := Vector2.ZERO
	var best_dist := INF

	if road_network:
		var reach := road_network.sidewalk_width * 0.5 + 2.4
		var n := poly.size()
		for i in range(n):
			var e0 := poly[i]
			var e1 := poly[(i + 1) % n]
			for sample_t: float in [0.0, 0.25, 0.5, 0.75]:
				var pt := e0.lerp(e1, sample_t)
				var hit := road_network.find_nearest_segment_point(pt, reach)
				if not hit.is_empty():
					var d := pt.distance_to(hit["point"])
					if d < best_dist:
						best_dist = d
						best_seg_id = hit["segment"].id
						best_poly_pt = pt

	if best_seg_id != -1:
		return { "segment_id": best_seg_id, "poly_pt": best_poly_pt }

	for existing: Parcel in parcels.values():
		if existing.zone_type != ZoneType.FARM or existing.road_segment_id == -1:
			continue
		for pt: Vector2 in poly:
			for ex_pt: Vector2 in existing.polygon:
				if pt.distance_to(ex_pt) <= 2.4:
					return { "segment_id": existing.road_segment_id, "poly_pt": pt }

	return { "segment_id": -1, "poly_pt": Vector2.ZERO }


func _polygon_overlaps_segment(center: Vector2, poly: PackedVector2Array, a: Vector2, b: Vector2, clearance: float) -> bool:
	if Geometry2D.get_closest_point_to_segment(center, a, b).distance_to(center) < clearance:
		return true
	var count := poly.size()
	for i in range(count):
		var p0 := poly[i]
		var p1 := poly[(i + 1) % count]
		if Geometry2D.get_closest_point_to_segment(p0, a, b).distance_to(p0) < clearance:
			return true
		if Geometry2D.segment_intersects_segment(p0, p1, a, b) != null:
			return true
	return false


func _on_road_added(_segment_id: int) -> void:
	if road_network == null:
		return
	var seg: RoadNetwork.RoadSegment = road_network.segments.get(_segment_id, null)
	if seg == null:
		return
	var a: Vector2 = road_network.nodes[seg.node_a].pos
	var b: Vector2 = road_network.nodes[seg.node_b].pos
	remove_parcels_overlapping_segment(a, b, road_network.sidewalk_width * 0.5 + 0.1)


func _on_road_removed(segment_id: int) -> void:
	var to_remove: Array[int] = []
	for p: Parcel in parcels.values():
		if p.road_segment_id != segment_id:
			continue
		if p.anchor_mode == AnchorMode.ROAD_FRONTAGE:
			to_remove.append(p.id)
		else:
			p.road_segment_id = _find_closest_road_access(p.polygon)["segment_id"]

	for pid: int in to_remove:
		remove_parcel(pid)

# --- OVERLAY MESH RENDERING ---

func rebuild_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for p: Parcel in parcels.values():
		if p.building_id != -1:
			continue
		var fill: Color = ZONE_FILL_COLORS.get(p.zone_type, Color(0.5, 0.5, 0.5, 0.3))
		var border: Color = ZONE_BORDER_COLORS.get(p.zone_type, Color(0.8, 0.8, 0.8, 0.85))
		add_polygon_to_surface(st, p.polygon, 0.022, fill, border, 0.24)

	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		_mesh_inst.mesh = null
		return

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	_mesh_inst.mesh = mesh


static func add_polygon_to_surface(
	st: SurfaceTool,
	poly: PackedVector2Array,
	y: float,
	fill_col: Color,
	border_col: Color,
	border_width: float
) -> void:
	var n := poly.size()
	if n < 3:
		return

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
			_add_tri(st, va, vb, vc, fill_col)
		else:
			_add_tri(st, va, vc, vb, fill_col)

	for i in range(n):
		var p0 := poly[i]
		var p1 := poly[(i + 1) % n]
		var edge := p1 - p0
		if edge.length() < 0.05:
			continue
		var dir := edge.normalized()
		var right := Vector2(-dir.y, dir.x) * (border_width * 0.5)
		var v00 := Vector3(p0.x - right.x, y + 0.004, p0.y - right.y)
		var v10 := Vector3(p0.x + right.x, y + 0.004, p0.y + right.y)
		var v11 := Vector3(p1.x + right.x, y + 0.004, p1.y + right.y)
		var v01 := Vector3(p1.x - right.x, y + 0.004, p1.y - right.y)
		_add_tri(st, v00, v10, v11, border_col)
		_add_tri(st, v00, v11, v01, border_col)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)

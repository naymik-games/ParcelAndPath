extends Node3D
class_name ServiceBuildingManager

class ServiceInstance:
	var id: int
	var spec_id: StringName
	var spec: BuildingSpec
	var center: Vector2
	var forward_dir: Vector2
	var outward_normal: Vector2
	var size: Vector2
	var polygon: PackedVector2Array
	var bounding_radius: float
	var road_segment_id: int
	var coverage_radius: float
	var capacity: int
	var upkeep: int
	var mesh_inst: MeshInstance3D
	var prop_nodes: Array[Node3D] = []

	func _init(
		p_id: int,
		p_spec_id: StringName,
		p_spec: BuildingSpec,
		p_center: Vector2,
		p_dir: Vector2,
		p_normal: Vector2,
		p_size: Vector2,
		p_poly: PackedVector2Array,
		p_seg_id: int,
		p_mesh: MeshInstance3D
	) -> void:
		id = p_id
		spec_id = p_spec_id
		spec = p_spec
		center = p_center
		forward_dir = p_dir
		outward_normal = p_normal
		size = p_size
		polygon = p_poly
		bounding_radius = p_size.length() * 0.5
		road_segment_id = p_seg_id
		coverage_radius = p_spec.coverage_radius
		capacity = p_spec.capacity
		upkeep = p_spec.upkeep
		mesh_inst = p_mesh


@export var map_generator: MapGenerator
@export var road_network: RoadNetwork
@export var zone_manager: ZoneManager

var services: Dictionary = {} # int -> ServiceInstance
var _next_service_id: int = 1
var _mesh_cache: Dictionary = {} # StringName -> Dictionary { mesh, local_trees }
var _tree_mesh_cache: ArrayMesh


func _ready() -> void:
	BuildingCatalog.ensure_initialized()
	_tree_mesh_cache = _create_yard_tree_mesh()
	if zone_manager:
		zone_manager.zones_cleared.connect(clear_all)


func clear_all() -> void:
	for s: ServiceInstance in services.values():
		if is_instance_valid(s.mesh_inst):
			s.mesh_inst.queue_free()
		for prop: Node3D in s.prop_nodes:
			if is_instance_valid(prop):
				prop.queue_free()
	services.clear()
	_next_service_id = 1


func get_or_build_template(spec_id: StringName) -> Dictionary:
	if not _mesh_cache.has(spec_id):
		var spec := BuildingCatalog.get_spec(spec_id)
		if spec == null:
			return {}
		_mesh_cache[spec_id] = ServiceBuildingGenerator.generate_service_building(
			spec.generator_type,
			spec.footprint_size
		)
	return _mesh_cache[spec_id]


func sample_service_placement(
	cursor: Vector2,
	spec_id: StringName,
	max_reach: float = 24.0
) -> Dictionary:
	var spec := BuildingCatalog.get_spec(spec_id)
	if spec == null or road_network == null:
		return {}

	var hit := road_network.find_nearest_segment_point(cursor, max_reach)
	if hit.is_empty():
		return {}

	var seg: RoadNetwork.RoadSegment = hit["segment"]
	var a: Vector2 = road_network.nodes[seg.node_a].pos
	var b: Vector2 = road_network.nodes[seg.node_b].pos
	var seg_vec := b - a
	var seg_len := seg_vec.length()
	if seg_len < 4.0:
		return {}

	var dir := seg_vec / seg_len
	var right_normal := Vector2(-dir.y, dir.x)
	var side := 1.0 if (cursor - a).dot(right_normal) >= 0.0 else -1.0
	var normal := right_normal * side

	var size: Vector2 = spec.footprint_size
	var half_w := size.x * 0.5
	var junction_margin := road_network.sidewalk_width * 0.5 + 0.5
	var frontage_offset := road_network.sidewalk_width * 0.5 + 0.15

	var raw_along := clampf((cursor - a).dot(dir), 0.0, seg_len)
	var min_along := junction_margin + half_w
	var max_along := seg_len - junction_margin - half_w
	var along := clampf(raw_along, min_along, max_along) if min_along <= max_along else seg_len * 0.5

	var road_pt := a + dir * along
	var center := road_pt + normal * (frontage_offset + size.y * 0.5)
	var poly := _build_obb_polygon(center, dir, normal, size.x, size.y)
	var valid := _is_footprint_valid(center, poly, spec)

	return {
		"spec_id": spec_id,
		"center": center,
		"dir": dir,
		"normal": normal,
		"size": size,
		"polygon": poly,
		"segment_id": seg.id,
		"valid": valid,
	}


func commit_service(candidate: Dictionary) -> ServiceInstance:
	if candidate.is_empty() or not candidate.get("valid", false):
		return null

	var spec_id: StringName = candidate.get("spec_id", &"")
	var spec := BuildingCatalog.get_spec(spec_id)
	if spec == null:
		return null

	var center: Vector2 = candidate["center"]
	var poly: PackedVector2Array = candidate["polygon"]
	if not _is_footprint_valid(center, poly, spec):
		return null

	var template := get_or_build_template(spec_id)
	if template.is_empty():
		return null

	var normal: Vector2 = candidate["normal"]
	var z_axis := Vector3(normal.x, 0.0, normal.y).normalized()
	var y_axis := Vector3.UP
	var x_axis := y_axis.cross(z_axis).normalized()
	var xform := Transform3D(Basis(x_axis, y_axis, z_axis), Vector3(center.x, 0.0, center.y))

	var s_id := _next_service_id
	_next_service_id += 1

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Service_%d_%s" % [s_id, String(spec_id)]
	mesh_inst.mesh = template["mesh"]
	mesh_inst.transform = xform
	add_child(mesh_inst)

	var s_inst := ServiceInstance.new(
		s_id,
		spec_id,
		spec,
		center,
		candidate["dir"],
		normal,
		candidate["size"],
		poly,
		candidate.get("segment_id", -1),
		mesh_inst
	)

	var local_trees: Array[Vector3] = template["local_trees"]
	for lt: Vector3 in local_trees:
		var tree_inst := MeshInstance3D.new()
		tree_inst.mesh = _tree_mesh_cache
		tree_inst.transform = xform * Transform3D(Basis.IDENTITY, lt)
		add_child(tree_inst)
		s_inst.prop_nodes.append(tree_inst)

	services[s_id] = s_inst

	if map_generator:
		map_generator.remove_trees_in_polygon(poly)

	return s_inst


func spawn_saved_service(
	s_id: int,
	spec_id: StringName,
	center: Vector2,
	forward_dir: Vector2,
	normal: Vector2,
	size: Vector2,
	poly: PackedVector2Array,
	seg_id: int
) -> ServiceInstance:
	var spec := BuildingCatalog.get_spec(spec_id)
	if spec == null:
		return null

	var template := get_or_build_template(spec_id)
	if template.is_empty():
		return null

	_next_service_id = maxi(_next_service_id, s_id + 1)

	var z_axis := Vector3(normal.x, 0.0, normal.y).normalized()
	var y_axis := Vector3.UP
	var x_axis := y_axis.cross(z_axis).normalized()
	var xform := Transform3D(Basis(x_axis, y_axis, z_axis), Vector3(center.x, 0.0, center.y))

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Service_%d_%s" % [s_id, String(spec_id)]
	mesh_inst.mesh = template["mesh"]
	mesh_inst.transform = xform
	add_child(mesh_inst)

	var s_inst := ServiceInstance.new(
		s_id,
		spec_id,
		spec,
		center,
		forward_dir,
		normal,
		size,
		poly,
		seg_id,
		mesh_inst
	)

	var local_trees: Array[Vector3] = template["local_trees"]
	for lt: Vector3 in local_trees:
		var tree_inst := MeshInstance3D.new()
		tree_inst.mesh = _tree_mesh_cache
		tree_inst.transform = xform * Transform3D(Basis.IDENTITY, lt)
		add_child(tree_inst)
		s_inst.prop_nodes.append(tree_inst)

	services[s_id] = s_inst

	if map_generator:
		map_generator.remove_trees_in_polygon(poly)

	return s_inst


func get_service_at(pt: Vector2) -> ServiceInstance:
	for s: ServiceInstance in services.values():
		if pt.distance_to(s.center) <= s.bounding_radius:
			if Geometry2D.is_point_in_polygon(pt, s.polygon):
				return s
	return null


func remove_service(service_id: int) -> bool:
	if not services.has(service_id):
		return false

	var s_inst: ServiceInstance = services[service_id]
	if is_instance_valid(s_inst.mesh_inst):
		s_inst.mesh_inst.queue_free()
	for prop: Node3D in s_inst.prop_nodes:
		if is_instance_valid(prop):
			prop.queue_free()

	services.erase(service_id)
	return true


func overlaps_any_service_segment(a: Vector2, b: Vector2, half_width: float) -> bool:
	for s: ServiceInstance in services.values():
		if _polygon_overlaps_segment(s.center, s.polygon, a, b, half_width):
			return true
	return false


func _is_footprint_valid(center: Vector2, poly: PackedVector2Array, spec: BuildingSpec = null) -> bool:
	if map_generator:
		var half_w := map_generator.map_size.x * 0.5 - 2.0
		var half_d := map_generator.map_size.y * 0.5 - 2.0
		for corner: Vector2 in poly:
			if absf(corner.x) > half_w or absf(corner.y) > half_d:
				return false

		if spec != null and spec.requires_coast:
			# poly[0..1] = roadside front edge (-normal); poly[2..3] = waterside pier edge (+normal)
			var front_mid := (poly[0] + poly[1]) * 0.5
			var rear_mid := (poly[2] + poly[3]) * 0.5
			var front_on_land := (
				map_generator.is_land_at_world(Vector3(poly[0].x, 0.0, poly[0].y))
				and map_generator.is_land_at_world(Vector3(poly[1].x, 0.0, poly[1].y))
				and map_generator.is_land_at_world(Vector3(front_mid.x, 0.0, front_mid.y))
			)
			var rear_in_water := (
				not map_generator.is_land_at_world(Vector3(poly[2].x, 0.0, poly[2].y))
				and not map_generator.is_land_at_world(Vector3(poly[3].x, 0.0, poly[3].y))
				and not map_generator.is_land_at_world(Vector3(rear_mid.x, 0.0, rear_mid.y))
			)
			if not front_on_land or not rear_in_water:
				return false
		else:
			if not map_generator.is_grass_at_world(Vector3(center.x, 0.0, center.y)):
				return false
			for corner: Vector2 in poly:
				if not map_generator.is_grass_at_world(Vector3(corner.x, 0.0, corner.y)):
					return false

	if road_network:
		var min_road_dist := road_network.sidewalk_width * 0.5 + 0.1
		for seg: RoadNetwork.RoadSegment in road_network.segments.values():
			var ra: Vector2 = road_network.nodes[seg.node_a].pos
			var rb: Vector2 = road_network.nodes[seg.node_b].pos
			if _polygon_overlaps_segment(center, poly, ra, rb, min_road_dist):
				return false

	var shrunk := _shrink_polygon(poly, center, 0.15)
	var radius := center.distance_to(poly[0])

	if zone_manager:
		for p: ZoneManager.Parcel in zone_manager.parcels.values():
			if center.distance_to(p.center) > radius + p.bounding_radius:
				continue
			if not Geometry2D.intersect_polygons(shrunk, p.polygon).is_empty():
				return false

	for existing: ServiceInstance in services.values():
		if center.distance_to(existing.center) > radius + existing.bounding_radius:
			continue
		if not Geometry2D.intersect_polygons(shrunk, existing.polygon).is_empty():
			return false

	return true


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


func _build_obb_polygon(center: Vector2, dir: Vector2, normal: Vector2, width: float, depth: float) -> PackedVector2Array:
	var hw := width * 0.5
	var hd := depth * 0.5
	return PackedVector2Array([
		center - dir * hw - normal * hd,
		center + dir * hw - normal * hd,
		center + dir * hw + normal * hd,
		center - dir * hw + normal * hd,
	])


func _shrink_polygon(poly: PackedVector2Array, center: Vector2, inset: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pt: Vector2 in poly:
		var to_c := center - pt
		var length := to_c.length()
		if length > inset:
			out.append(pt + (to_c / length) * inset)
		else:
			out.append(center)
	return out


func _create_yard_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var canopy := SphereMesh.new()
	canopy.radial_segments = 7
	canopy.rings = 4
	canopy.radius = 1.25
	canopy.height = 1.9
	st.append_from(canopy, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.5, 0.0)))

	var trunk := CylinderMesh.new()
	trunk.radial_segments = 6
	trunk.top_radius = 0.14
	trunk.bottom_radius = 0.20
	trunk.height = 0.85
	st.append_from(trunk, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0)))

	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.42, 0.16)
	mat.roughness = 0.85
	mesh.surface_set_material(0, mat)
	return mesh

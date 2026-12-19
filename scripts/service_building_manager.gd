extends Node3D
class_name ServiceBuildingManager

signal service_upgraded(service_id: int, old_level: int, new_level: int)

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
	var upgrade_level: int = 1
	var capacity: int
	var upkeep: int
	var jobs_provided: int
	var land_value_delta: float
	var mesh_inst: MeshInstance3D
	var prop_nodes: Array[Node3D] = []
	var tree_entries: Array[Dictionary] = []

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
		p_mesh: MeshInstance3D,
		p_upgrade_level: int = 1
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
		mesh_inst = p_mesh
		apply_level(p_upgrade_level)

	func apply_level(level: int) -> void:
		if spec == null:
			upgrade_level = maxi(1, level)
			return
		var stats := spec.get_level_stats(level)
		upgrade_level = int(stats["level"])
		capacity = int(stats["capacity"])
		upkeep = int(stats["upkeep"])
		jobs_provided = int(stats["jobs_provided"])
		land_value_delta = float(stats["land_value_delta"])

	func get_display_name() -> String:
		if spec == null:
			return String(spec_id)
		return String(spec.get_level_stats(upgrade_level).get("display_name", spec.display_name))


@export var map_generator: MapGenerator
@export var road_network: RoadNetwork
@export var zone_manager: ZoneManager

var services: Dictionary = {} # int -> ServiceInstance
var _next_service_id: int = 1
var _mesh_cache: Dictionary = {} # StringName -> Dictionary { mesh, local_trees }
var _broadleaf_multimesh_inst: MultiMeshInstance3D
var _conifer_multimesh_inst: MultiMeshInstance3D
var _trees_dirty: bool = false
var _spinning_rotors: Array[Node3D] = []


func _ready() -> void:
	BuildingCatalog.ensure_initialized()
	_setup_tree_multimeshes()
	if zone_manager:
		zone_manager.zones_cleared.connect(clear_all)


func _process(delta: float) -> void:
	if _spinning_rotors.is_empty():
		return
	var i := _spinning_rotors.size() - 1
	while i >= 0:
		var rotor := _spinning_rotors[i]
		if not is_instance_valid(rotor):
			_spinning_rotors.remove_at(i)
		else:
			rotor.rotation.z += delta * 1.45
		i -= 1


func clear_all() -> void:
	for s: ServiceInstance in services.values():
		if is_instance_valid(s.mesh_inst):
			s.mesh_inst.queue_free()
		for prop: Node3D in s.prop_nodes:
			if is_instance_valid(prop):
				prop.queue_free()
	services.clear()
	_spinning_rotors.clear()
	_next_service_id = 1
	_mark_trees_dirty()


func get_or_build_template(spec_id: StringName, upgrade_level: int = 1) -> Dictionary:
	var lvl := maxi(1, upgrade_level)
	var cache_key := "%s_L%d" % [String(spec_id), lvl]
	if not _mesh_cache.has(cache_key):
		var spec := BuildingCatalog.get_spec(spec_id)
		if spec == null:
			return {}
		_mesh_cache[cache_key] = ServiceBuildingGenerator.generate_service_building(
			spec.generator_type,
			spec.footprint_size,
			lvl
		)
	return _mesh_cache[cache_key]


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
	_attach_template_rotor(mesh_inst, template, s_id)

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
	_populate_service_trees(s_inst, xform, local_trees)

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
	seg_id: int,
	upgrade_level: int = 1
) -> ServiceInstance:
	var spec := BuildingCatalog.get_spec(spec_id)
	if spec == null:
		return null

	var clamped_level := clampi(upgrade_level, 1, spec.get_max_level())
	var template := get_or_build_template(spec_id, clamped_level)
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
	_attach_template_rotor(mesh_inst, template, s_id)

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
		mesh_inst,
		clamped_level
	)

	var local_trees: Array[Vector3] = template["local_trees"]
	_populate_service_trees(s_inst, xform, local_trees)

	services[s_id] = s_inst

	if map_generator:
		map_generator.remove_trees_in_polygon(poly)

	return s_inst


func _attach_template_rotor(parent_mesh: MeshInstance3D, template: Dictionary, seed_id: int) -> void:
	if not template.has("rotor_mesh"):
		return
	var rotor := MeshInstance3D.new()
	rotor.name = "WindRotor"
	rotor.mesh = template["rotor_mesh"]
	rotor.position = template.get("rotor_offset", Vector3(0.0, 10.6, -1.25))
	rotor.rotation.z = fmod(float(seed_id) * 1.73, TAU)
	parent_mesh.add_child(rotor)
	_spinning_rotors.append(rotor)


func can_upgrade_service(service_id: int) -> bool:
	var s_inst: ServiceInstance = services.get(service_id)
	if s_inst == null or s_inst.spec == null:
		return false
	return s_inst.upgrade_level < s_inst.spec.get_max_level()


func upgrade_service(service_id: int) -> bool:
	if not can_upgrade_service(service_id):
		return false

	var s_inst: ServiceInstance = services[service_id]
	var old_level := s_inst.upgrade_level
	var new_level := old_level + 1
	var template := get_or_build_template(s_inst.spec_id, new_level)
	if template.is_empty():
		return false

	if is_instance_valid(s_inst.mesh_inst):
		s_inst.mesh_inst.mesh = template["mesh"]

	var xform := s_inst.mesh_inst.transform if is_instance_valid(s_inst.mesh_inst) else Transform3D.IDENTITY
	for prop: Node3D in s_inst.prop_nodes:
		if is_instance_valid(prop):
			prop.queue_free()
	s_inst.prop_nodes.clear()

	var local_trees: Array[Vector3] = template["local_trees"]
	_populate_service_trees(s_inst, xform, local_trees)

	s_inst.apply_level(new_level)
	service_upgraded.emit(service_id, old_level, new_level)
	return true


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
	_mark_trees_dirty()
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


func _setup_tree_multimeshes() -> void:
	_broadleaf_multimesh_inst = MultiMeshInstance3D.new()
	_broadleaf_multimesh_inst.name = "ServiceBroadleafTrees"
	var bm := MultiMesh.new()
	bm.transform_format = MultiMesh.TRANSFORM_3D
	bm.use_colors = true
	bm.mesh = RenderingAssets.get_broadleaf_tree_mesh()
	_broadleaf_multimesh_inst.multimesh = bm
	add_child(_broadleaf_multimesh_inst)

	_conifer_multimesh_inst = MultiMeshInstance3D.new()
	_conifer_multimesh_inst.name = "ServiceConiferTrees"
	var cm := MultiMesh.new()
	cm.transform_format = MultiMesh.TRANSFORM_3D
	cm.use_colors = true
	cm.mesh = RenderingAssets.get_conifer_tree_mesh()
	_conifer_multimesh_inst.multimesh = cm
	add_child(_conifer_multimesh_inst)


func _populate_service_trees(s_inst: ServiceInstance, xform: Transform3D, local_trees: Array[Vector3]) -> void:
	s_inst.tree_entries.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = s_inst.id * 7919 + s_inst.upgrade_level * 131
	for lt: Vector3 in local_trees:
		var is_conifer := rng.randf() < 0.20
		var s := rng.randf_range(0.76, 0.98)
		var local_xform := Transform3D(
			Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(s, s, s)),
			lt
		)
		s_inst.tree_entries.append({
			"xform": xform * local_xform,
			"color": RenderingAssets.pick_tree_color(rng, is_conifer),
			"is_conifer": is_conifer,
		})
	_mark_trees_dirty()


func _mark_trees_dirty() -> void:
	if _trees_dirty:
		return
	_trees_dirty = true
	call_deferred("_rebuild_service_tree_multimeshes")


func _rebuild_service_tree_multimeshes() -> void:
	_trees_dirty = false
	if _broadleaf_multimesh_inst == null or _conifer_multimesh_inst == null:
		return

	var broad_xforms: Array[Transform3D] = []
	var broad_cols: Array[Color] = []
	var con_xforms: Array[Transform3D] = []
	var con_cols: Array[Color] = []

	for s: ServiceInstance in services.values():
		for entry: Dictionary in s.tree_entries:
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

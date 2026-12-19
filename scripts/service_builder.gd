extends Node3D
class_name ServiceBuilder

signal confirmation_changed(active: bool, world_pos: Vector3, cost: int)
signal placement_completed

@export var service_manager: ServiceBuildingManager
@export var economy_manager: EconomyManager
@export var camera: Camera3D
@export var max_road_reach: float = 24.0

var active_spec_id: StringName = &""
var demolish_mode: bool = false

var _candidate: Dictionary = {}
var _ghost_building_inst: MeshInstance3D
var _ghost_rotor_inst: MeshInstance3D
var _ghost_ring_inst: MeshInstance3D
var _ground_plane := Plane(Vector3.UP, 0.0)


func _ready() -> void:
	_ghost_building_inst = MeshInstance3D.new()
	_ghost_building_inst.name = "ServiceGhostBuilding"
	_ghost_building_inst.visible = false
	add_child(_ghost_building_inst)

	_ghost_rotor_inst = MeshInstance3D.new()
	_ghost_rotor_inst.name = "ServiceGhostRotor"
	_ghost_rotor_inst.visible = false
	_ghost_building_inst.add_child(_ghost_rotor_inst)

	_ghost_ring_inst = MeshInstance3D.new()
	_ghost_ring_inst.name = "ServiceGhostCoverage"
	_ghost_ring_inst.visible = false
	add_child(_ghost_ring_inst)


func set_service_spec(spec_id: StringName) -> void:
	demolish_mode = false
	active_spec_id = spec_id
	_clear_candidate()


func set_demolish_mode(enabled: bool) -> void:
	active_spec_id = &""
	demolish_mode = enabled
	_clear_candidate()


func confirm_placement() -> void:
	if _candidate.is_empty() or not _candidate.get("valid", false) or service_manager == null:
		return
	var cost := economy_manager.get_service_cost(active_spec_id) if economy_manager else 0
	if economy_manager and not economy_manager.can_afford(cost):
		return
	var placed := service_manager.commit_service(_candidate)
	_clear_candidate()
	if placed != null:
		if economy_manager:
			economy_manager.spend(cost)
			if economy_manager.is_instant_build_active() and economy_manager.building_manager != null:
				economy_manager.recalculate_service_loads()
				economy_manager.building_manager.develop_instant_build_zones()
				economy_manager.recalculate_service_loads()
				economy_manager.economy_updated.emit()
		active_spec_id = &""
		demolish_mode = false
		placement_completed.emit()


func cancel_placement() -> void:
	_clear_candidate()


func _unhandled_input(event: InputEvent) -> void:
	if service_manager == null or camera == null:
		return
	if active_spec_id == &"" and not demolish_mode:
		return

	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			cancel_placement()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_ENTER and not _candidate.is_empty() and _candidate.get("valid", false):
			confirm_placement()
			get_viewport().set_input_as_handled()
			return

	# Mobile Touch & Drag
	if event is InputEventScreenTouch:
		if event.pressed:
			if get_viewport().gui_get_hovered_control() != null:
				return
			_handle_pointer(event.position, true)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		_handle_pointer(event.position, true)
		get_viewport().set_input_as_handled()
		return

	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# Desktop Mouse
	if event is InputEventMouseButton and event.pressed:
		if get_viewport().gui_get_hovered_control() != null:
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_placement()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_handle_pointer(event.position, true)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		var is_dragging := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		if is_dragging or (_candidate.is_empty() and not demolish_mode):
			_handle_pointer(event.position, is_dragging)


func _handle_pointer(screen_pos: Vector2, is_action_down: bool) -> void:
	var hit := _raycast_ground(screen_pos)
	if not hit["hit"]:
		return
	var cursor: Vector2 = hit["pos"]

	if demolish_mode:
		if is_action_down:
			var existing := service_manager.get_service_at(cursor)
			if existing != null:
				var refund_amt := economy_manager.get_service_instance_refund(existing) if economy_manager else 0
				if service_manager.remove_service(existing.id) and economy_manager:
					economy_manager.refund(refund_amt)
		return

	_candidate = service_manager.sample_service_placement(cursor, active_spec_id, max_road_reach)
	_update_ghost_visuals()


func _update_ghost_visuals() -> void:
	if _candidate.is_empty():
		_ghost_building_inst.visible = false
		_ghost_ring_inst.visible = false
		confirmation_changed.emit(false, Vector3.ZERO, 0)
		return

	var spec := BuildingCatalog.get_spec(active_spec_id)
	var template := service_manager.get_or_build_template(active_spec_id)
	if spec == null or template.is_empty():
		_ghost_building_inst.visible = false
		_ghost_ring_inst.visible = false
		confirmation_changed.emit(false, Vector3.ZERO, 0)
		return

	var cost := economy_manager.get_service_cost(active_spec_id) if economy_manager else spec.build_cost
	var affordable := economy_manager == null or economy_manager.can_afford(cost)
	var valid: bool = _candidate.get("valid", false) and affordable
	var center: Vector2 = _candidate["center"]
	var normal: Vector2 = _candidate["normal"]
	var base_y := 0.04

	var z_axis := Vector3(normal.x, 0.0, normal.y).normalized()
	var y_axis := Vector3.UP
	var x_axis := y_axis.cross(z_axis).normalized()
	var xform := Transform3D(Basis(x_axis, y_axis, z_axis), Vector3(center.x, base_y, center.y))

	_ghost_building_inst.mesh = template["mesh"]
	_ghost_building_inst.transform = xform

	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.vertex_color_use_as_albedo = true
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0.75, 1.0, 0.80, 0.78) if valid else Color(1.0, 0.45, 0.45, 0.72)
	_ghost_building_inst.material_override = ghost_mat
	_ghost_building_inst.visible = true

	if _ghost_rotor_inst != null:
		if template.has("rotor_mesh"):
			_ghost_rotor_inst.mesh = template["rotor_mesh"]
			_ghost_rotor_inst.position = template.get("rotor_offset", Vector3(0.0, 10.6, -1.25))
			_ghost_rotor_inst.material_override = ghost_mat
			_ghost_rotor_inst.visible = true
		else:
			_ghost_rotor_inst.visible = false

	# Power conducts through connected roads and contiguous zones/structures (no circular radius ring)
	if spec.service_domain == BuildingSpec.ServiceDomain.POWER or spec.coverage_radius <= 0.5:
		_ghost_ring_inst.visible = false
	else:
		var eff_radius := spec.coverage_radius
		if economy_manager != null:
			var dept := economy_manager.get_department_for_category(spec.category)
			eff_radius *= economy_manager.get_department_radius_multiplier(dept)

		var accent: Color = spec.accent_color
		accent.a = 0.28 if valid else 0.12
		_ghost_ring_inst.mesh = _build_coverage_ring(eff_radius, accent)
		_ghost_ring_inst.position = Vector3(center.x, 0.03, center.y)
		_ghost_ring_inst.visible = true

	if valid:
		confirmation_changed.emit(true, Vector3(center.x, base_y + 0.16, center.y), cost)
	else:
		confirmation_changed.emit(false, Vector3.ZERO, 0)


func _build_coverage_ring(radius: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := maxf(1.0, radius - 1.2)
	var sides := 48
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU
		var a1 := (float(i + 1) / float(sides)) * TAU
		var x0_in := cos(a0) * inner
		var z0_in := sin(a0) * inner
		var x1_in := cos(a1) * inner
		var z1_in := sin(a1) * inner
		var x0_out := cos(a0) * radius
		var z0_out := sin(a0) * radius
		var x1_out := cos(a1) * radius
		var z1_out := sin(a1) * radius

		var p0_in := Vector3(x0_in, 0.0, z0_in)
		var p1_in := Vector3(x1_in, 0.0, z1_in)
		var p0_out := Vector3(x0_out, 0.0, z0_out)
		var p1_out := Vector3(x1_out, 0.0, z1_out)

		st.set_color(col)
		st.add_vertex(p0_in)
		st.set_color(col)
		st.add_vertex(p0_out)
		st.set_color(col)
		st.add_vertex(p1_out)

		st.set_color(col)
		st.add_vertex(p0_in)
		st.set_color(col)
		st.add_vertex(p1_out)
		st.set_color(col)
		st.add_vertex(p1_in)

	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


func _clear_candidate() -> void:
	_candidate.clear()
	if _ghost_building_inst:
		_ghost_building_inst.visible = false
	if _ghost_ring_inst:
		_ghost_ring_inst.visible = false
	confirmation_changed.emit(false, Vector3.ZERO, 0)


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var hit: Variant = _ground_plane.intersects_ray(origin, dir)
	if hit == null:
		return { "hit": false, "pos": Vector2.ZERO }
	var h3: Vector3 = hit
	return { "hit": true, "pos": Vector2(h3.x, h3.z) }

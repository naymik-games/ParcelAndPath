class_name WorldInspectUI
extends Control

signal road_upgrade_requested(segment_id: int)
signal service_upgrade_requested(service_id: int)
signal build_confirmed()
signal build_cancelled()
signal build_undo()
signal selection_changed(kind: String, target_id: int)
signal selection_cleared()

var camera: Camera3D
var camera_rig: MapCameraRig
var map_generator: MapGenerator
var road_network: RoadNetwork
var road_builder: RoadBuilder
var zone_manager: ZoneManager
var building_manager: BuildingManager
var service_manager: ServiceBuildingManager
var economy_manager: EconomyManager

# Injected predicate: func() -> bool
var is_idle_mode_callable: Callable = Callable()

var _play_active: bool = false

var _inspect_panel: PanelContainer
var _inspect_label: Label
var _inspect_action_btn: Button
var _inspected_road_seg_id: int = -1
var _inspected_parcel_id: int = -1
var _showing_service_preview: bool = false

var _confirm_box: PanelContainer
var _confirm_cost_row: HBoxContainer
var _confirm_cost_label: Label
var _confirm_undo_btn: Button
var _confirm_ok_btn: Button
var _confirm_world_pos := Vector3.ZERO
var _inspected_service_id: int = -1
var _pending_upgrade_service_id: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_inspect_pill()
	_build_confirm_popover()


func set_play_active(active: bool) -> void:
	_play_active = active
	if not active:
		hide_inspect()
		if _confirm_box:
			_confirm_box.visible = false


func show_notice(message: String, is_service_preview: bool = false) -> void:
	if _inspect_panel == null or _inspect_label == null:
		return
	if _pending_upgrade_service_id != -1:
		_clear_pending_service_upgrade()
	_showing_service_preview = is_service_preview
	var had_selection := (_inspected_road_seg_id != -1 or _inspected_service_id != -1 or _inspected_parcel_id != -1)
	_inspected_road_seg_id = -1
	_inspected_service_id = -1
	_inspected_parcel_id = -1
	if had_selection or is_service_preview:
		selection_cleared.emit()
	if _inspect_action_btn:
		_inspect_action_btn.visible = false
	if message.is_empty():
		_inspect_panel.visible = false
	else:
		_inspect_label.text = message
		_inspect_panel.visible = true


func hide_inspect(only_if_service_preview: bool = false) -> void:
	if only_if_service_preview and not _showing_service_preview:
		return
	if _pending_upgrade_service_id != -1:
		_clear_pending_service_upgrade()
	_showing_service_preview = false
	_inspected_road_seg_id = -1
	_inspected_service_id = -1
	_inspected_parcel_id = -1
	if _inspect_action_btn:
		_inspect_action_btn.visible = false
	if _inspect_panel:
		_inspect_panel.visible = false
	selection_cleared.emit()


func has_pending_service_upgrade() -> bool:
	return _pending_upgrade_service_id != -1


func confirm_pending_service_upgrade() -> void:
	if _pending_upgrade_service_id == -1:
		return
	var target_id := _pending_upgrade_service_id
	_clear_pending_service_upgrade()
	service_upgrade_requested.emit(target_id)


func cancel_pending_service_upgrade() -> void:
	if _pending_upgrade_service_id == -1:
		return
	var target_id := _pending_upgrade_service_id
	_clear_pending_service_upgrade()
	if service_manager != null and service_manager.services.has(target_id):
		_inspect_service(service_manager.services[target_id])
	else:
		hide_inspect()


func _clear_pending_service_upgrade() -> void:
	_pending_upgrade_service_id = -1
	if _confirm_box:
		_confirm_box.visible = false
	if _confirm_ok_btn:
		_confirm_ok_btn.text = "✓ Build"


func set_confirmation(active: bool, end_world_pos: Vector3, cost: int = 0, can_undo: bool = false, ok_label: String = "✓ Build", can_confirm: bool = true) -> void:
	_confirm_world_pos = end_world_pos
	if _confirm_box:
		_confirm_box.visible = active
	if _confirm_undo_btn:
		_confirm_undo_btn.visible = active and can_undo
	if _confirm_ok_btn:
		_confirm_ok_btn.text = ok_label
		_confirm_ok_btn.disabled = not can_confirm
	var is_sb := economy_manager != null and economy_manager.is_sandbox()
	if _confirm_cost_row:
		_confirm_cost_row.visible = cost > 0 or is_sb
	if _confirm_cost_label:
		_confirm_cost_label.text = "Free" if is_sb else "-$%s" % UITheme.format_int(cost)
	if active:
		_update_confirm_position()


func refresh_active_inspect() -> void:
	if not _play_active or _inspect_panel == null or not _inspect_panel.visible:
		return
	if _pending_upgrade_service_id != -1:
		if service_manager == null or economy_manager == null or not service_manager.services.has(_pending_upgrade_service_id):
			hide_inspect()
			return
		var pending_srv: ServiceBuildingManager.ServiceInstance = service_manager.services[_pending_upgrade_service_id]
		var upg_cost := economy_manager.get_service_upgrade_cost(pending_srv)
		if not service_manager.can_upgrade_service(_pending_upgrade_service_id) or not economy_manager.can_afford(upg_cost):
			cancel_pending_service_upgrade()
		return
	if _inspected_service_id != -1 and service_manager != null and economy_manager != null:
		var srv: ServiceBuildingManager.ServiceInstance = service_manager.services.get(_inspected_service_id)
		if srv != null:
			_inspect_service(srv)
		else:
			hide_inspect()
		return
	if _inspected_parcel_id != -1 and zone_manager != null and economy_manager != null:
		var parcel: ZoneManager.Parcel = zone_manager.parcels.get(_inspected_parcel_id)
		if parcel != null:
			_inspect_parcel(parcel)
		else:
			hide_inspect()


func inspect_service_by_id(service_id: int) -> void:
	if service_manager == null or not service_manager.services.has(service_id):
		hide_inspect()
		return
	_inspect_service(service_manager.services[service_id])


func _begin_service_upgrade_confirm(service_id: int) -> void:
	if service_manager == null or economy_manager == null:
		return
	var srv: ServiceBuildingManager.ServiceInstance = service_manager.services.get(service_id)
	if srv == null or srv.spec == null or not service_manager.can_upgrade_service(service_id):
		return
	var upg_cost := economy_manager.get_service_upgrade_cost(srv)
	if not economy_manager.can_afford(upg_cost):
		return

	var next_lvl := srv.upgrade_level + 1
	var next_stats := srv.spec.get_level_stats(next_lvl)
	var dept := economy_manager.get_department_for_category(srv.spec.category)
	var cap_mult := economy_manager.get_department_capacity_multiplier(dept)
	var upkeep_mult := float(economy_manager.get_mode_rules()["upkeep_multiplier"])
	var fund := economy_manager.get_department_funding(dept)

	var curr_cap := economy_manager.get_effective_service_capacity(srv)
	var next_cap := maxi(1, int(round(float(int(next_stats["capacity"])) * cap_mult)))
	var curr_upkeep := economy_manager.get_effective_service_upkeep(srv)
	var next_upkeep := 0 if upkeep_mult <= 0.0 else int(round(float(int(next_stats["upkeep"])) * upkeep_mult * fund))

	_pending_upgrade_service_id = srv.id
	if _inspect_action_btn:
		_inspect_action_btn.visible = false
	_inspect_label.text = "Upgrade %s → %s (Lv.%d)  |  Cap: %s → %s  |  Upkeep: $%s → $%s/mo" % [
		srv.get_display_name(),
		String(next_stats["display_name"]),
		next_lvl,
		UITheme.format_int(curr_cap),
		UITheme.format_int(next_cap),
		UITheme.format_int(curr_upkeep),
		UITheme.format_int(next_upkeep),
	]
	_inspect_panel.visible = true
	set_confirmation(true, Vector3(srv.center.x, 0.2, srv.center.y), upg_cost, false, "✓ Upgrade")


func _inspect_service(srv: ServiceBuildingManager.ServiceInstance) -> void:
	if srv == null or srv.spec == null or economy_manager == null:
		return

	_showing_service_preview = false
	_inspected_road_seg_id = -1
	_inspected_parcel_id = -1
	_inspected_service_id = srv.id
	selection_changed.emit("service", srv.id)
	if _inspect_action_btn:
		_inspect_action_btn.visible = false

	var tm: TrafficManager = economy_manager.traffic_manager
	var eff_cap := economy_manager.get_effective_service_capacity(srv)
	var eff_radius := int(round(economy_manager.get_effective_service_radius(srv)))
	var disp_upkeep := economy_manager.get_effective_service_upkeep(srv)
	var dept := economy_manager.get_department_for_category(srv.spec.category)
	var fund_pct := int(round(economy_manager.get_department_funding(dept) * 100.0))
	var fund_tag := "" if fund_pct == 100 else " [%d%% Fund]" % fund_pct

	if srv.spec.service_domain == BuildingSpec.ServiceDomain.POWER:
		economy_manager.recalculate_service_loads()
		var grid_id := economy_manager.get_service_power_grid(srv)
		var g_stats := economy_manager.get_power_grid_stats(grid_id)
		_inspect_label.text = "%s — Grid Load: %d / %d  |  Conducts via Roads & Zones  |  Upkeep: $%d/mo%s" % [
			srv.spec.display_name,
			int(g_stats["used"]),
			int(g_stats["capacity"]),
			disp_upkeep,
			fund_tag,
		]
		_inspect_panel.visible = true
		return

	if srv.spec_id == &"bus_stop" and tm != null:
		var info := tm.get_bus_stop_inspection(srv)
		if not info.get("has_depot", false):
			_inspect_label.text = "Bus Stop — Inactive (Needs Bus Depot)  |  Range: %dm  |  %d RCI lots  |  Upkeep: $%d/mo%s" % [
				eff_radius,
				int(info.get("rci_count", 0)),
				disp_upkeep,
				fund_tag,
			]
		else:
			var d_count := int(info.get("depot_count", 1))
			_inspect_label.text = "Bus Stop — Riders: %d / %d  |  Range: %dm  |  Relief: %d%% (%d RCI, %d Depot%s)  |  Upkeep: $%d/mo%s" % [
				int(info.get("riders", 0)),
				eff_cap,
				eff_radius,
				int(info.get("relief_pct", 0)),
				int(info.get("rci_count", 0)),
				d_count,
				"s" if d_count != 1 else "",
				disp_upkeep,
				fund_tag,
			]
		_inspect_panel.visible = true
		return

	if srv.spec_id == &"bus_depot" and tm != null:
		economy_manager.recalculate_service_loads()
		var used: int = economy_manager.service_used_capacity.get(srv.id, 0)
		var d_info := tm.get_bus_depot_inspection(srv)
		var d_count := int(d_info.get("depot_count", 1))
		var s_count := int(d_info.get("stop_count", 0))
		_inspect_label.text = "Bus Depot — %d Depot%s, %d Stop%s (Up to %d%% relief)  |  Load: %d / %d  |  Upkeep: $%d/mo%s" % [
			d_count,
			"s" if d_count != 1 else "",
			s_count,
			"s" if s_count != 1 else "",
			int(d_info.get("max_efficiency_pct", 30)),
			used,
			eff_cap,
			disp_upkeep,
			fund_tag,
		]
		_inspect_panel.visible = true
		return

	if srv.spec_id == &"water_treatment_plant":
		economy_manager.recalculate_service_loads()
		var isl := economy_manager.get_service_island(srv)
		var pool := economy_manager.get_water_pool_stats(isl)
		var towers := int(pool["tower_count"])
		if towers <= 0:
			_inspect_label.text = "%s — Idle (Needs Water Towers on road network)  |  Pool: +%s  |  Upkeep: $%d/mo%s" % [
				srv.get_display_name(),
				UITheme.format_int(eff_cap),
				disp_upkeep,
				fund_tag,
			]
		else:
			_inspect_label.text = "%s — Water Pool: %s / %s  |  Boosting %d Water Tower%s  |  Upkeep: $%d/mo%s" % [
				srv.get_display_name(),
				UITheme.format_int(int(pool["used"])),
				UITheme.format_int(int(pool["capacity"])),
				towers,
				"s" if towers != 1 else "",
				disp_upkeep,
				fund_tag,
			]
		_inspect_panel.visible = true
		return

	if srv.spec_id == &"water_tower":
		economy_manager.recalculate_service_loads()
		var total_used: int = economy_manager.service_used_capacity.get(srv.id, 0)
		var local_used := economy_manager.get_water_tower_local_used(srv)
		var plant_draw: int = economy_manager.water_tower_plant_draw.get(srv.id, 0)
		var isl := economy_manager.get_service_island(srv)
		var pool := economy_manager.get_water_pool_stats(isl)
		if bool(pool["has_plant"]):
			var load_str := "%d (%d local + %d plant)" % [total_used, local_used, plant_draw] if plant_draw > 0 else "%d / %d" % [total_used, eff_cap]
			_inspect_label.text = "%s — Load: %s  |  Plant Pool Avail: %s  |  Range: %dm  |  Upkeep: $%d/mo%s" % [
				srv.get_display_name(),
				load_str,
				UITheme.format_int(int(pool["remaining"])),
				eff_radius,
				disp_upkeep,
				fund_tag,
			]
		else:
			_inspect_label.text = "%s — Load: %d / %d  |  Range: %dm  |  Upkeep: $%d/mo%s" % [
				srv.get_display_name(),
				total_used,
				eff_cap,
				eff_radius,
				disp_upkeep,
				fund_tag,
			]
		_inspect_panel.visible = true
		return

	economy_manager.recalculate_service_loads()
	var used: int = economy_manager.service_used_capacity.get(srv.id, 0)
	var title_name := srv.get_display_name()
	if srv.spec.is_upgradable():
		var max_lvl := srv.spec.get_max_level()
		if srv.upgrade_level >= max_lvl:
			title_name = "%s (Lv.%d · Max)" % [title_name, srv.upgrade_level]
		else:
			title_name = "%s (Lv.%d/%d)" % [title_name, srv.upgrade_level, max_lvl]
	_inspect_label.text = "%s — Load: %d / %d  |  Range: %dm  |  Upkeep: $%d/mo%s" % [
		title_name,
		used,
		eff_cap,
		eff_radius,
		disp_upkeep,
		fund_tag,
	]

	if _inspect_action_btn and service_manager != null and service_manager.can_upgrade_service(srv.id):
		var upg_cost := economy_manager.get_service_upgrade_cost(srv)
		var next_lvl := srv.upgrade_level + 1
		var can_afford := economy_manager.can_afford(upg_cost)
		_inspect_action_btn.text = "Upgrade Lv.%d (Free)" % next_lvl if upg_cost == 0 else "Upgrade Lv.%d ($%s)" % [next_lvl, UITheme.format_int(upg_cost)]
		_inspect_action_btn.disabled = not can_afford
		_inspect_action_btn.visible = true

	_inspect_panel.visible = true


func _inspect_parcel(parcel: ZoneManager.Parcel) -> void:
	if parcel == null or economy_manager == null:
		return

	var z_name := String(ZoneManager.ZoneType.keys()[parcel.zone_type]).capitalize()
	_showing_service_preview = false
	_inspected_road_seg_id = -1
	_inspected_service_id = -1
	_inspected_parcel_id = parcel.id
	selection_changed.emit("parcel", parcel.id)
	if _inspect_action_btn:
		_inspect_action_btn.visible = false

	if parcel.zone_type == ZoneManager.ZoneType.PARK:
		var upkeep := economy_manager.calculate_park_upkeep(parcel.area_sq_m)
		_inspect_label.text = "City Park — %d m²  |  Upkeep: $%d/mo  (+Land Value · Conducts Power)" % [
			int(round(parcel.area_sq_m)), upkeep
		]
	elif parcel.zone_type == ZoneManager.ZoneType.FARM:
		var out := economy_manager.calculate_farm_output(parcel.area_sq_m)
		_inspect_label.text = "Farm — %d m²  |  +%d Goods, +%d Jobs, +$%d/mo  (Conducts Power)" % [
			int(round(parcel.area_sq_m)), int(out["goods"]), int(out["jobs"]), int(out["tax"])
		]
	elif parcel.building_id != -1:
		var prog := economy_manager.evaluate_zone_progression(parcel.zone_type, parcel)
		var tier_tag := ""
		var merge_tag := ""
		var b_inst: BuildingManager.BuildingInstance = building_manager.buildings.get(parcel.building_id) if building_manager != null else null
		var lvl := b_inst.tier_level if b_inst != null else int(prog.get("clean_grade" if parcel.zone_type == ZoneManager.ZoneType.INDUSTRIAL else "tier", 1))
		if b_inst != null and b_inst.merge_count > 1:
			merge_tag = " (%d× Lot)" % b_inst.merge_count

		if parcel.zone_type == ZoneManager.ZoneType.INDUSTRIAL:
			var grades: Array = EconomyManager.PROGRESSION_RULES["industrial"]
			var g_idx := clampi(lvl - 1, 0, grades.size() - 1)
			tier_tag = "Grade %d · %s" % [lvl, grades[g_idx]["name"]]
		else:
			var key := "residential" if parcel.zone_type == ZoneManager.ZoneType.RESIDENTIAL else "commercial"
			var tiers: Array = EconomyManager.PROGRESSION_RULES[key]
			var t_idx := clampi(lvl - 1, 0, tiers.size() - 1)
			tier_tag = "Tier %d · %s" % [lvl, tiers[t_idx]["name"]]

		if b_inst != null and b_inst.is_abandoned:
			var eval := economy_manager.evaluate_parcel_suitability(parcel)
			var cond_pct := int(round(b_inst.condition_score))
			var status_msg := "Recovering (%d%%)" % cond_pct if eval.get("eligible", false) and float(eval.get("score", 0.0)) >= 0.52 and economy_manager.get_zone_demand(parcel.zone_type) > 0.05 else "%s & Positive Demand" % String(eval.get("reason", "Suitability"))
			_inspect_label.text = "%s Lot%s — ABANDONED ($0/mo)  |  Needs: %s" % [z_name, merge_tag, status_msg]
		elif b_inst != null:
			var cond_pct := int(round(b_inst.condition_score))
			var cond_state := "Thriving" if cond_pct >= 80 else ("Declining" if cond_pct < 35 else "Stable")
			var target_lvl := int(prog.get("clean_grade" if parcel.zone_type == ZoneManager.ZoneType.INDUSTRIAL else "tier", 1))
			var b_stats := economy_manager.get_building_economy_stats(b_inst)
			var output_tag := ""
			match parcel.zone_type:
				ZoneManager.ZoneType.RESIDENTIAL:
					output_tag = "  |  Pop: %d" % int(b_stats["pop"])
				ZoneManager.ZoneType.COMMERCIAL:
					output_tag = "  |  Jobs: %d" % int(b_stats["jobs"])
				ZoneManager.ZoneType.INDUSTRIAL:
					output_tag = "  |  Jobs: %d · Goods: %d" % [int(b_stats["jobs"]), int(b_stats["goods"])]
			var upgrade_note := ""
			if b_inst.tier_level < target_lvl:
				upgrade_note = "  |  Renovating to %s %d at 100%%" % ["Grade" if parcel.zone_type == ZoneManager.ZoneType.INDUSTRIAL else "Tier", b_inst.tier_level + 1]
			_inspect_label.text = "%s Lot%s — %s%s  |  Cond: %d%% (%s)%s" % [z_name, merge_tag, tier_tag, output_tag, cond_pct, cond_state, upgrade_note]
		else:
			_inspect_label.text = "%s Lot%s — %s" % [z_name, merge_tag, tier_tag]
	else:
		economy_manager.recalculate_service_loads()
		var eval := economy_manager.evaluate_parcel_suitability(parcel)
		var dem := economy_manager.get_zone_demand(parcel.zone_type)
		var dem_tag := "Low Demand" if dem < economy_manager.min_growth_demand else "In Demand"
		var density_note := ""
		if eval.get("eligible", false):
			var prog := economy_manager.evaluate_zone_progression(parcel.zone_type, parcel)
			var hint := String(prog.get("next_hint", ""))
			if not hint.is_empty() and not hint.begins_with("All ") and not hint.begins_with("Max ") and not hint.begins_with("Downtown "):
				density_note = "  |  Next: %s" % hint
		_inspect_label.text = "%s Lot — %s  |  %s%s" % [z_name, eval.get("reason", ""), dem_tag, density_note]

	_inspect_panel.visible = true


func _process(_delta: float) -> void:
	if _confirm_box and _confirm_box.visible and camera:
		_update_confirm_position()


func _update_confirm_position() -> void:
	if _confirm_box == null:
		return

	var vp_size := get_viewport().get_visible_rect().size
	var box_size := _confirm_box.get_combined_minimum_size()
	if box_size.x < 10.0:
		box_size = Vector2(220.0, 48.0)
	_confirm_box.size = box_size

	# Dock cleanly at the bottom edge of the screen so it never blocks the map workspace
	# or active road/zone handles, while staying clear of the bottom-left tool pill and right dock.
	var road_active := road_builder != null and road_builder.is_road_build_mode()
	var left_clear := 424.0 if road_active else 310.0
	var right_limit := vp_size.x - 92.0 - box_size.x
	var centered_x := (vp_size.x - box_size.x) * 0.5

	if left_clear <= right_limit:
		var pos_x := clampf(centered_x, left_clear, right_limit)
		var pos_y := vp_size.y - box_size.y - 16.0
		_confirm_box.position = Vector2(pos_x, pos_y)
	else:
		# Narrow/portrait fallback: center just above the bottom-left active-tool pill
		var pos_x := clampf(centered_x, 16.0, maxf(16.0, right_limit))
		var pos_y := vp_size.y - box_size.y - 76.0
		_confirm_box.position = Vector2(pos_x, pos_y)


func _unhandled_input(event: InputEvent) -> void:
	if not _play_active or camera == null:
		return

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _pending_upgrade_service_id != -1:
			cancel_pending_service_upgrade()
			get_viewport().set_input_as_handled()
			return
		elif _inspected_service_id != -1 or _inspected_parcel_id != -1 or _inspected_road_seg_id != -1:
			hide_inspect()
			get_viewport().set_input_as_handled()
			return

	if _pending_upgrade_service_id != -1 and event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		confirm_pending_service_upgrade()
		get_viewport().set_input_as_handled()
		return

	if camera_rig != null and camera_rig.was_drag_gesture():
		return

	var is_tap := false
	var tap_pos := Vector2.ZERO

	if event is InputEventScreenTouch and not event.pressed:
		is_tap = true
		tap_pos = event.position
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		is_tap = true
		tap_pos = event.position

	if not is_tap or get_viewport().gui_get_hovered_control() != null:
		return

	if is_idle_mode_callable.is_valid() and not bool(is_idle_mode_callable.call()):
		hide_inspect()
		return

	var ray_o := camera.project_ray_origin(tap_pos)
	var ray_d := camera.project_ray_normal(tap_pos)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_o, ray_d)
	if hit == null:
		hide_inspect()
		return

	var h3: Vector3 = hit
	var pt := Vector2(h3.x, h3.z)

	# 1. Service Buildings
	if service_manager and economy_manager:
		var srv := service_manager.get_service_at(pt)
		if srv != null and srv.spec != null:
			_inspect_service(srv)
			return

	# 2. Zone Parcels
	if zone_manager and economy_manager:
		var parcel := zone_manager.get_parcel_at(pt)
		if parcel != null:
			_inspect_parcel(parcel)
			return

	# 3. Road Segments
	if road_network and economy_manager and economy_manager.traffic_manager:
		var seg_hit := road_network.find_nearest_segment_point(pt, 4.8)
		if not seg_hit.is_empty() and seg_hit.has("segment"):
			var seg: RoadNetwork.RoadSegment = seg_hit["segment"]
			if seg != null:
				var seg_id := seg.id
				var tm: TrafficManager = economy_manager.traffic_manager
				var vol := int(round(tm.get_segment_volume(seg_id)))
				var cap := int(round(tm.get_segment_capacity(seg_id)))
				var pct := int(round(tm.get_segment_congestion(seg_id) * 100.0))
				var status := "Empty" if vol == 0 else ("Congested" if pct > 100 else ("Heavy" if pct >= 80 else "Flowing"))
				var tier_label := "4-Lane Avenue" if seg.tier == RoadNetwork.RoadTier.FOUR_LANE else "2-Lane Road"
				_showing_service_preview = false
				_inspected_service_id = -1
				_inspected_parcel_id = -1
				_inspected_road_seg_id = seg_id
				selection_changed.emit("road", seg_id)
				_inspect_label.text = "%s — Traffic: %d / %d  (%d%% · %s)" % [tier_label, vol, cap, pct, status]

				if _inspect_action_btn:
					if seg.tier == RoadNetwork.RoadTier.TWO_LANE and road_builder != null:
						var upg_cost := road_builder.calculate_upgrade_cost(seg)
						var upg_valid: bool = road_network.validate_upgrade(seg_id)["valid"]
						var can_afford := economy_manager.can_afford(upg_cost)
						_inspect_action_btn.text = "Upgrade (Free)" if upg_cost == 0 else "Upgrade ($%s)" % UITheme.format_int(upg_cost)
						_inspect_action_btn.disabled = not (upg_valid and can_afford)
						_inspect_action_btn.visible = true
					else:
						_inspect_action_btn.visible = false

				_inspect_panel.visible = true
				return

	hide_inspect()


func _build_inspect_pill() -> void:
	_inspect_panel = PanelContainer.new()
	_inspect_panel.visible = false
	_inspect_panel.position = Vector2(16, 76)
	_inspect_panel.add_theme_stylebox_override("panel", UITheme.make_card_style(8, 12, 7))
	add_child(_inspect_panel)

	var inspect_hbox := HBoxContainer.new()
	inspect_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	inspect_hbox.add_theme_constant_override("separation", 10)
	_inspect_panel.add_child(inspect_hbox)

	_inspect_label = Label.new()
	_inspect_label.text = ""
	_inspect_label.add_theme_font_size_override("font_size", 13)
	_inspect_label.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
	inspect_hbox.add_child(_inspect_label)

	_inspect_action_btn = Button.new()
	_inspect_action_btn.text = "Upgrade"
	_inspect_action_btn.visible = false
	_inspect_action_btn.custom_minimum_size = Vector2(0, 26)
	UITheme.apply_primary_dark_button_style(_inspect_action_btn, 5)
	_inspect_action_btn.add_theme_font_size_override("font_size", 12)
	_inspect_action_btn.pressed.connect(func() -> void:
		if _inspected_road_seg_id != -1:
			var target_id := _inspected_road_seg_id
			hide_inspect()
			road_upgrade_requested.emit(target_id)
		elif _inspected_service_id != -1:
			_begin_service_upgrade_confirm(_inspected_service_id)
	)
	inspect_hbox.add_child(_inspect_action_btn)


func _build_confirm_popover() -> void:
	_confirm_box = PanelContainer.new()
	_confirm_box.visible = false
	_confirm_box.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 10, 7))
	add_child(_confirm_box)

	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 6)
	_confirm_box.add_child(action_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "✕"
	cancel_btn.tooltip_text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(36, 34)
	UITheme.apply_stone_button_style(cancel_btn, false, 6)
	cancel_btn.pressed.connect(func() -> void: build_cancelled.emit())
	action_row.add_child(cancel_btn)

	_confirm_undo_btn = Button.new()
	_confirm_undo_btn.text = "↶"
	_confirm_undo_btn.tooltip_text = "Undo Last Point"
	_confirm_undo_btn.custom_minimum_size = Vector2(36, 34)
	_confirm_undo_btn.visible = false
	UITheme.apply_stone_button_style(_confirm_undo_btn, false, 6)
	_confirm_undo_btn.pressed.connect(func() -> void: build_undo.emit())
	action_row.add_child(_confirm_undo_btn)

	_confirm_cost_row = HBoxContainer.new()
	_confirm_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm_cost_row.add_theme_constant_override("separation", 6)
	action_row.add_child(_confirm_cost_row)

	_confirm_cost_row.add_child(UITheme.make_v_divider())

	_confirm_cost_label = UITheme.make_value_label("-$0", false, 13)
	_confirm_cost_row.add_child(_confirm_cost_label)

	_confirm_ok_btn = Button.new()
	_confirm_ok_btn.text = "✓ Build"
	_confirm_ok_btn.tooltip_text = "Confirm"
	_confirm_ok_btn.custom_minimum_size = Vector2(92, 34)
	UITheme.apply_primary_dark_button_style(_confirm_ok_btn, 6)
	_confirm_ok_btn.pressed.connect(func() -> void: build_confirmed.emit())
	action_row.add_child(_confirm_ok_btn)

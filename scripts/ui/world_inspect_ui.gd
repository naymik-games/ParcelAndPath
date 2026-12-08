class_name WorldInspectUI
extends Control

signal road_upgrade_requested(segment_id: int)
signal build_confirmed()
signal build_cancelled()
signal build_undo()

var camera: Camera3D
var camera_rig: MapCameraRig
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
var _confirm_world_pos := Vector3.ZERO
var _inspected_service_id: int = -1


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
	_showing_service_preview = is_service_preview
	_inspected_road_seg_id = -1
	_inspected_service_id = -1
	_inspected_parcel_id = -1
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
	_showing_service_preview = false
	_inspected_road_seg_id = -1
	_inspected_service_id = -1
	_inspected_parcel_id = -1
	if _inspect_action_btn:
		_inspect_action_btn.visible = false
	if _inspect_panel:
		_inspect_panel.visible = false


func set_confirmation(active: bool, end_world_pos: Vector3, cost: int = 0, can_undo: bool = false) -> void:
	_confirm_world_pos = end_world_pos
	if _confirm_box:
		_confirm_box.visible = active
	if _confirm_undo_btn:
		_confirm_undo_btn.visible = active and can_undo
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


func _inspect_service(srv: ServiceBuildingManager.ServiceInstance) -> void:
	if srv == null or srv.spec == null or economy_manager == null:
		return

	_showing_service_preview = false
	_inspected_road_seg_id = -1
	_inspected_parcel_id = -1
	_inspected_service_id = srv.id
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

	economy_manager.recalculate_service_loads()
	var used: int = economy_manager.service_used_capacity.get(srv.id, 0)
	_inspect_label.text = "%s — Load: %d / %d  |  Range: %dm  |  Upkeep: $%d/mo%s" % [
		srv.spec.display_name,
		used,
		eff_cap,
		eff_radius,
		disp_upkeep,
		fund_tag,
	]
	_inspect_panel.visible = true


func _inspect_parcel(parcel: ZoneManager.Parcel) -> void:
	if parcel == null or economy_manager == null:
		return

	var z_name := String(ZoneManager.ZoneType.keys()[parcel.zone_type]).capitalize()
	_showing_service_preview = false
	_inspected_road_seg_id = -1
	_inspected_service_id = -1
	_inspected_parcel_id = parcel.id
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
			var upgrade_note := ""
			if b_inst.tier_level < target_lvl:
				upgrade_note = "  |  Renovating to %s %d at 100%%" % ["Grade" if parcel.zone_type == ZoneManager.ZoneType.INDUSTRIAL else "Tier", b_inst.tier_level + 1]
			_inspect_label.text = "%s Lot%s — %s  |  Cond: %d%% (%s)%s" % [z_name, merge_tag, tier_tag, cond_pct, cond_state, upgrade_note]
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
	if _confirm_box == null or camera == null:
		return

	var screen_pos := camera.unproject_position(_confirm_world_pos)
	var vp_size := get_viewport().get_visible_rect().size
	var box_size := _confirm_box.get_combined_minimum_size().max(_confirm_box.size)
	if box_size.x < 10.0:
		box_size = Vector2(176.0, 96.0)

	# Keep a generous buffer around the placement anchor so the popover never covers the lot/road/building
	var pad := 34.0
	var candidates: Array[Vector2] = [
		screen_pos + Vector2(pad, -box_size.y - pad * 0.6),          # Top-Right (default preference)
		screen_pos + Vector2(-box_size.x - pad, -box_size.y - pad * 0.6), # Top-Left
		screen_pos + Vector2(pad, pad * 0.85),                        # Bottom-Right
		screen_pos + Vector2(-box_size.x - pad, pad * 0.85),          # Bottom-Left
	]

	# Safe screen bounds avoiding top HUD, bottom-left condensed tool pill, and bottom-right toolbar
	var safe_min := Vector2(16.0, 82.0)
	var safe_max := Vector2(vp_size.x - 92.0, vp_size.y - 78.0)

	var best_pos := candidates[0]
	var best_penalty := INF

	for cand: Vector2 in candidates:
		var clamped := Vector2(
			clampf(cand.x, 12.0, maxf(12.0, vp_size.x - box_size.x - 12.0)),
			clampf(cand.y, 76.0, maxf(76.0, vp_size.y - box_size.y - 68.0))
		)
		var rect := Rect2(clamped, box_size)

		# Penalty 1: Did clamping push the popover back over the placement anchor?
		var anchor_clearance := rect.grow(18.0).has_point(screen_pos)
		var penalty := 10000.0 if anchor_clearance else 0.0

		# Penalty 2: Clamping displacement (prefer candidates that fit naturally without shifting)
		penalty += cand.distance_to(clamped) * 4.0

		# Penalty 3: Overlap with top HUD, right utility dock, or bottom-left tool pill
		if rect.position.y < safe_min.y:
			penalty += (safe_min.y - rect.position.y) * 12.0
		if rect.end.x > safe_max.x and rect.end.y > vp_size.y - 460.0:
			penalty += (rect.end.x - safe_max.x) * 12.0
		if rect.position.x < 310.0 and rect.end.y > safe_max.y:
			penalty += (rect.end.y - safe_max.y) * 14.0

		# Penalty 4: Overlap with the active inspection / service preview pill at top-left
		if _inspect_panel != null and _inspect_panel.visible:
			var insp_rect := _inspect_panel.get_rect().grow(6.0)
			if rect.intersects(insp_rect):
				penalty += 2500.0

		if penalty < best_penalty:
			best_penalty = penalty
			best_pos = clamped

	_confirm_box.position = best_pos


func _unhandled_input(event: InputEvent) -> void:
	if not _play_active or camera == null:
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

	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(
		camera.project_ray_origin(tap_pos),
		camera.project_ray_normal(tap_pos)
	)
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
	)
	inspect_hbox.add_child(_inspect_action_btn)


func _build_confirm_popover() -> void:
	_confirm_box = PanelContainer.new()
	_confirm_box.visible = false
	_confirm_box.custom_minimum_size = Vector2(168, 0)
	_confirm_box.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_confirm_box.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 0, 0))
	add_child(_confirm_box)

	var confirm_vbox := VBoxContainer.new()
	confirm_vbox.add_theme_constant_override("separation", 0)
	_confirm_box.add_child(confirm_vbox)

	var confirm_header := PanelContainer.new()
	confirm_header.add_theme_stylebox_override("panel", UITheme.make_dark_header_style(10, 12, 6))
	confirm_vbox.add_child(confirm_header)

	var confirm_title := Label.new()
	confirm_title.text = "Confirm"
	confirm_title.add_theme_font_size_override("font_size", 12)
	confirm_title.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
	confirm_header.add_child(confirm_title)

	var confirm_body := MarginContainer.new()
	confirm_body.add_theme_constant_override("margin_left", 10)
	confirm_body.add_theme_constant_override("margin_right", 10)
	confirm_body.add_theme_constant_override("margin_top", 8)
	confirm_body.add_theme_constant_override("margin_bottom", 8)
	confirm_vbox.add_child(confirm_body)

	var body_vbox := VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 8)
	confirm_body.add_child(body_vbox)

	_confirm_cost_row = HBoxContainer.new()
	_confirm_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	body_vbox.add_child(_confirm_cost_row)

	_confirm_cost_row.add_child(UITheme.make_kicker_label("COST"))

	var cost_spacer := Control.new()
	cost_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_cost_row.add_child(cost_spacer)

	_confirm_cost_label = UITheme.make_value_label("-$0", false, 14)
	_confirm_cost_row.add_child(_confirm_cost_label)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 6)
	body_vbox.add_child(action_row)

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

	var ok_btn := Button.new()
	ok_btn.text = "✓ Build"
	ok_btn.tooltip_text = "Confirm"
	ok_btn.custom_minimum_size = Vector2(96, 34)
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_primary_dark_button_style(ok_btn, 6)
	ok_btn.pressed.connect(func() -> void: build_confirmed.emit())
	action_row.add_child(ok_btn)

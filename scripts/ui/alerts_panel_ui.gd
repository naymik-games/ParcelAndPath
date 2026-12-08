class_name AlertsPanelUI
extends Control

enum Severity { CRITICAL = 0, WARNING = 1, INFO = 2 }

var economy_manager: EconomyManager
var road_network: RoadNetwork
var zone_manager: ZoneManager
var building_manager: BuildingManager
var service_manager: ServiceBuildingManager
var traffic_manager: TrafficManager
var camera_rig: MapCameraRig

var _card: PanelContainer
var _count_badge: PanelContainer
var _count_lbl: Label
var _list_vbox: VBoxContainer
var _empty_lbl: Label

var _current_alerts: Array[Dictionary] = []
var _critical_count: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()


func toggle_panel() -> void:
	set_panel_visible(not visible)


func set_panel_visible(show_panel: bool) -> void:
	visible = show_panel
	if visible:
		refresh_alerts()


func get_critical_count() -> int:
	return _critical_count


func _build_ui() -> void:
	_card = PanelContainer.new()
	_card.anchor_left = 0.0
	_card.anchor_top = 0.0
	_card.anchor_right = 0.0
	_card.anchor_bottom = 0.0
	_card.offset_left = 18.0
	_card.offset_top = 86.0
	_card.offset_right = 418.0
	_card.offset_bottom = 536.0
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", UITheme.make_card_style(12, 0, 0))
	add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 0)
	_card.add_child(root_vbox)

	# 1. Dark Header Bar
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.make_dark_header_style(11, 14, 10))
	root_vbox.add_child(header)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	header.add_child(hbox)

	var icon_tex := UITheme.load_tool_icon("alerts")
	if icon_tex != null:
		var ic := TextureRect.new()
		ic.texture = icon_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(20, 20)
		ic.modulate = Color("#FBBF24")
		hbox.add_child(ic)

	var title := Label.new()
	title.text = "City Alerts & Advisor"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
	hbox.add_child(title)

	_count_badge = PanelContainer.new()
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = UITheme.PALETTE["negative"]
	badge_sb.set_corner_radius_all(10)
	badge_sb.content_margin_left = 8
	badge_sb.content_margin_right = 8
	badge_sb.content_margin_top = 2
	badge_sb.content_margin_bottom = 2
	_count_badge.add_theme_stylebox_override("panel", badge_sb)
	hbox.add_child(_count_badge)

	_count_lbl = Label.new()
	_count_lbl.text = "0"
	_count_lbl.add_theme_font_size_override("font_size", 11)
	_count_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
	_count_badge.add_child(_count_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(30, 28)
	UITheme.apply_dark_header_button_style(close_btn, true, 6)
	close_btn.pressed.connect(func() -> void: set_panel_visible(false))
	hbox.add_child(close_btn)

	# 2. Scrollable Alerts Feed
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITheme.apply_scroll_style(scroll)
	root_vbox.add_child(scroll)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_top", 12)
	body_margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(body_margin)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 8)
	body_margin.add_child(_list_vbox)

	_empty_lbl = Label.new()
	_empty_lbl.text = "All city systems nominal. No urgent alerts."
	_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_lbl.add_theme_font_size_override("font_size", 13)
	_empty_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	_list_vbox.add_child(_empty_lbl)


func refresh_alerts() -> int:
	_current_alerts = _collect_city_alerts()
	_critical_count = 0
	for a: Dictionary in _current_alerts:
		if int(a["severity"]) == Severity.CRITICAL:
			_critical_count += 1

	if _count_lbl != null:
		_count_lbl.text = str(_current_alerts.size())
		var sb := _count_badge.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			if _critical_count > 0:
				sb.bg_color = UITheme.PALETTE["negative"]
			elif not _current_alerts.is_empty():
				sb.bg_color = Color("#D97706")
			else:
				sb.bg_color = UITheme.PALETTE["positive"]

	if _list_vbox == null or not visible:
		return _critical_count

	for child: Node in _list_vbox.get_children():
		if child != _empty_lbl:
			child.queue_free()

	_empty_lbl.visible = _current_alerts.is_empty()
	for alert: Dictionary in _current_alerts:
		_list_vbox.add_child(_make_alert_card(alert))

	return _critical_count


# ==============================================================================
# City Simulation Diagnostics
# ==============================================================================

func _collect_city_alerts() -> Array[Dictionary]:
	var alerts: Array[Dictionary] = []
	if economy_manager == null:
		return alerts

	var is_sb := economy_manager.is_sandbox()

	# 1. Treasury & Debt Checks
	if not is_sb:
		if economy_manager.is_construction_locked_by_debt():
			alerts.append({
				"severity": Severity.CRITICAL,
				"title": "Construction Frozen: Severe Debt",
				"body": "Treasury fell below -$2,500. Raise taxes or trim department funding to restore solvency.",
				"icon": "budget",
			})
		elif economy_manager.funds < 0:
			alerts.append({
				"severity": Severity.CRITICAL,
				"title": "City Operating in Deficit",
				"body": "Treasury is -$%s (5%% monthly interest applies on Expert)." % UITheme.format_int(absi(economy_manager.funds)),
				"icon": "budget",
			})
		elif economy_manager.net_cashflow < 0 and economy_manager.funds < 2000:
			alerts.append({
				"severity": Severity.WARNING,
				"title": "Low Cash Reserves",
				"body": "Balance is $%s with a -$%s/mo deficit." % [
					UITheme.format_int(economy_manager.funds),
					UITheme.format_int(absi(economy_manager.net_cashflow))
				],
				"icon": "budget",
			})

	# 2. Unpowered / Unwatered / Disconnected Zoned Parcels
	if zone_manager:
		var no_power_pt := Vector2.INF
		var no_power_count := 0
		var power_cap_pt := Vector2.INF
		var power_cap_count := 0
		var no_water_pt := Vector2.INF
		var no_water_count := 0
		var water_cap_pt := Vector2.INF
		var water_cap_count := 0
		var disconnected_pt := Vector2.INF
		var disconnected_count := 0
		var polluted_pt := Vector2.INF
		var polluted_count := 0

		for p: ZoneManager.Parcel in zone_manager.parcels.values():
			if p.building_id != -1:
				continue
			if p.zone_type == ZoneManager.ZoneType.PARK or p.zone_type == ZoneManager.ZoneType.FARM:
				continue
			var suit := economy_manager.evaluate_parcel_suitability(p)
			if bool(suit.get("eligible", false)):
				continue
			var reason := String(suit.get("reason", ""))
			if reason == "Disconnected from road":
				disconnected_count += 1
				if disconnected_pt == Vector2.INF:
					disconnected_pt = p.center
			elif reason == "Too polluted for housing":
				polluted_count += 1
				if polluted_pt == Vector2.INF:
					polluted_pt = p.center
			else:
				if not bool(suit.get("has_power", true)):
					if bool(suit.get("power_overloaded", false)):
						power_cap_count += 1
						if power_cap_pt == Vector2.INF:
							power_cap_pt = p.center
					else:
						no_power_count += 1
						if no_power_pt == Vector2.INF:
							no_power_pt = p.center
				if not bool(suit.get("has_water", true)):
					if bool(suit.get("water_overloaded", false)):
						water_cap_count += 1
						if water_cap_pt == Vector2.INF:
							water_cap_pt = p.center
					else:
						no_water_count += 1
						if no_water_pt == Vector2.INF:
							no_water_pt = p.center

		if disconnected_count > 0:
			alerts.append({
				"severity": Severity.CRITICAL,
				"title": "%d Unconnected Zone Lot%s" % [disconnected_count, "s" if disconnected_count > 1 else ""],
				"body": "Zoned parcels need a connected road frontage before buildings can develop.",
				"icon": "road",
				"focus_pos": disconnected_pt,
			})
		if no_power_count > 0:
			alerts.append({
				"severity": Severity.CRITICAL,
				"title": "%d Lot%s Missing Power Connection" % [no_power_count, "s" if no_power_count > 1 else ""],
				"body": "Connect roads or contiguous zones (including Parks/Farms) to a Power Plant.",
				"icon": "power",
				"focus_pos": no_power_pt,
			})
		if power_cap_count > 0:
			alerts.append({
				"severity": Severity.CRITICAL,
				"title": "Power Grid at Capacity (%d Lot%s Waiting)" % [power_cap_count, "s" if power_cap_count > 1 else ""],
				"body": "Build another Power Plant on the connected grid or raise Utilities funding.",
				"icon": "power",
				"focus_pos": power_cap_pt,
			})
		if no_water_count > 0:
			alerts.append({
				"severity": Severity.CRITICAL,
				"title": "%d Lot%s Outside Water Range" % [no_water_count, "s" if no_water_count > 1 else ""],
				"body": "Place a Water Tower connected to the same road network within coverage radius.",
				"icon": "water",
				"focus_pos": no_water_pt,
			})
		if water_cap_count > 0:
			alerts.append({
				"severity": Severity.CRITICAL,
				"title": "Water Supply at Capacity (%d Lot%s Waiting)" % [water_cap_count, "s" if water_cap_count > 1 else ""],
				"body": "Local Water Tower capacity is full. Add another Water Tower or boost Utilities funding.",
				"icon": "water",
				"focus_pos": water_cap_pt,
			})
		if polluted_count > 0:
			alerts.append({
				"severity": Severity.WARNING,
				"title": "High Pollution Blocking Housing (%d Lot%s)" % [polluted_count, "s" if polluted_count > 1 else ""],
				"body": "Buffer residential zones with Parks or build a Recycling Plant.",
				"icon": "recycling",
				"focus_pos": polluted_pt,
			})

	# 2b. Abandoned & Declining Properties
	if building_manager:
		var abandoned_count := 0
		var abandoned_pt := Vector2.INF
		var declining_count := 0
		var declining_pt := Vector2.INF

		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.zone_type == ZoneManager.ZoneType.PARK or b.zone_type == ZoneManager.ZoneType.FARM:
				continue
			if b.is_abandoned:
				abandoned_count += 1
				if abandoned_pt == Vector2.INF:
					abandoned_pt = b.center
			elif b.condition_score < 30.0:
				declining_count += 1
				if declining_pt == Vector2.INF:
					declining_pt = b.center

		if abandoned_count > 0:
			alerts.append({
				"severity": Severity.WARNING,
				"title": "%d Abandoned Propert%s" % [abandoned_count, "ies" if abandoned_count > 1 else "y"],
				"body": "Yielding $0 tax and lowering nearby land value. Restore utilities, reduce pollution, or bulldoze blight.",
				"icon": "bulldoze",
				"focus_pos": abandoned_pt,
			})
		elif declining_count > 0:
			alerts.append({
				"severity": Severity.INFO,
				"title": "%d Propert%s Declining" % [declining_count, "ies" if declining_count > 1 else "y"],
				"body": "Low desirability or utility loss is eroding building condition and risks a tier downgrade.",
				"icon": "city",
				"focus_pos": declining_pt,
			})

	# 3. Overloaded Services & Unpaired Bus Stops
	if service_manager:
		var unpaired_stop_pt := Vector2.INF
		var unpaired_stops := 0

		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s.spec == null:
				continue
			if s.spec_id == &"bus_stop" and road_network and traffic_manager:
				var isl := road_network.get_segment_island(s.road_segment_id)
				if isl != -1 and not traffic_manager.has_active_bus_depot_on_island(isl):
					unpaired_stops += 1
					if unpaired_stop_pt == Vector2.INF:
						unpaired_stop_pt = s.center
					continue

			var eff_cap := economy_manager.get_effective_service_capacity(s)
			var used: int = economy_manager.service_used_capacity.get(s.id, 0)
			if eff_cap > 0 and float(used) / float(eff_cap) >= 0.95:
				alerts.append({
					"severity": Severity.CRITICAL,
					"title": "%s at Max Capacity" % s.spec.display_name,
					"body": "Load is %d/%d. Add another facility or increase department funding." % [used, eff_cap],
					"icon": UITheme.resolve_service_icon_key(s.spec),
					"focus_pos": s.center,
				})

		if unpaired_stops > 0:
			alerts.append({
				"severity": Severity.WARNING,
				"title": "%d Inactive Bus Stop%s" % [unpaired_stops, "s" if unpaired_stops > 1 else ""],
				"body": "Bus Stops require a Bus Depot on the same road network to relieve traffic.",
				"icon": "bus_depot",
				"focus_pos": unpaired_stop_pt,
			})

	# 4. Traffic Congestion Bottlenecks
	if traffic_manager and road_network:
		var thresh := economy_manager.get_congestion_threshold()
		var worst_cong := 0.0
		var worst_pt := Vector2.INF
		var congested_count := 0

		for seg_id: int in road_network.segments.keys():
			var cong := traffic_manager.get_segment_congestion(seg_id)
			if cong > thresh:
				congested_count += 1
				if cong > worst_cong:
					worst_cong = cong
					var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
					var a: Vector2 = road_network.nodes[seg.node_a].pos
					var b: Vector2 = road_network.nodes[seg.node_b].pos
					worst_pt = (a + b) * 0.5

		if congested_count > 0:
			alerts.append({
				"severity": Severity.WARNING,
				"title": "Heavy Traffic on %d Segment%s (Peak %d%%)" % [
					congested_count,
					"s" if congested_count > 1 else "",
					int(round(worst_cong * 100.0))
				],
				"body": "Upgrade bottlenecks to 4-Lane Avenues or add Bus Stops with a Depot.",
				"icon": "avenue",
				"focus_pos": worst_pt,
			})

	# 5. Civic Health & City Progression Diagnostics
	if economy_manager.population > 0:
		var h_val := economy_manager.health_rating
		if h_val < 40.0:
			var wf_pct := int(round(economy_manager.get_health_workforce_multiplier() * 100.0))
			alerts.append({
				"severity": Severity.WARNING,
				"title": "Low City Health (%d%%)" % int(round(h_val)),
				"body": "Workforce participation dropped to %d%%. Build Hospitals, Parks, or a Recycling Plant to curb pollution." % wf_pct,
				"icon": "health",
			})

		if not is_sb:
			var res_prog := economy_manager.evaluate_zone_progression(ZoneManager.ZoneType.RESIDENTIAL)
			var res_tier := int(res_prog.get("tier", 1))
			if res_tier < 3 and economy_manager.population >= 36:
				alerts.append({
					"severity": Severity.INFO,
					"title": "Residential Density · Tier %d (%s)" % [res_tier, res_prog.get("tier_name", "")],
					"body": "Unlock %s." % String(res_prog.get("next_hint", "")),
					"icon": "res",
				})

			var com_prog := economy_manager.evaluate_zone_progression(ZoneManager.ZoneType.COMMERCIAL)
			var com_tier := int(com_prog.get("tier", 1))
			if com_tier < 4 and economy_manager.population >= 45:
				alerts.append({
					"severity": Severity.INFO,
					"title": "Commercial Skyline · Tier %d (%s)" % [com_tier, com_prog.get("tier_name", "")],
					"body": "Unlock %s." % String(com_prog.get("next_hint", "")),
					"icon": "com",
				})

			var ind_prog := economy_manager.evaluate_zone_progression(ZoneManager.ZoneType.INDUSTRIAL)
			var clean_grade := int(ind_prog.get("clean_grade", 1))
			if clean_grade < 3 and economy_manager.industrial_goods > 0:
				alerts.append({
					"severity": Severity.INFO,
					"title": "Industrial Tech · Grade %d (%s)" % [clean_grade, ind_prog.get("tier_name", "")],
					"body": "Advance to %s." % String(ind_prog.get("next_hint", "")),
					"icon": "ind",
				})

	# 6. Labor / Goods Imbalance & Positive Milestones
	if economy_manager.population > 0:
		if economy_manager.total_jobs > economy_manager.workers_available + 20:
			alerts.append({
				"severity": Severity.INFO,
				"title": "Worker Shortage (%d Open Jobs)" % (economy_manager.total_jobs - economy_manager.workers_available),
				"body": "Zone additional Residential areas to grow the local workforce.",
				"icon": "res",
			})
		elif economy_manager.workers_available > economy_manager.total_jobs + 25:
			alerts.append({
				"severity": Severity.INFO,
				"title": "Unemployment Rising",
				"body": "Zone Commercial or Industrial districts to create jobs for %d workers." % economy_manager.workers_available,
				"icon": "ind",
			})

	if economy_manager.population >= 500:
		alerts.append({
			"severity": Severity.INFO,
			"title": "Thriving Metropolis (%s Citizens)" % UITheme.format_int(economy_manager.population),
			"body": "Your city has grown into a major regional economic hub.",
			"icon": "city",
		})
	elif economy_manager.population >= 150:
		alerts.append({
			"severity": Severity.INFO,
			"title": "Growing Town (%s Citizens)" % UITheme.format_int(economy_manager.population),
			"body": "Expand civic services and avenues to support larger merged buildings.",
			"icon": "city",
		})

	alerts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["severity"]) < int(b["severity"])
	)
	return alerts


# ==============================================================================
# Alert Card UI Builder
# ==============================================================================

func _make_alert_card(alert: Dictionary) -> Control:
	var sev := int(alert["severity"]) as Severity
	var accent := UITheme.PALETTE["negative"]
	var bg_tint := UITheme.PALETTE["negative_bg"]
	var border_tint := UITheme.PALETTE["negative_border"]

	if sev == Severity.WARNING:
		accent = Color("#D97706")
		bg_tint = Color("#FFFBEB")
		border_tint = Color("#FDE68A")
	elif sev == Severity.INFO:
		accent = UITheme.PALETTE["positive"]
		bg_tint = UITheme.PALETTE["surface_stone"]
		border_tint = UITheme.PALETTE["border_subtle"]

	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_tint
	sb.border_color = border_tint
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.border_color = accent
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	card.add_child(hbox)

	var icon_key := String(alert.get("icon", "alerts"))
	var tex := UITheme.load_tool_icon(icon_key)
	if tex != null:
		var ic := TextureRect.new()
		ic.texture = tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(20, 20)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hbox.add_child(ic)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	hbox.add_child(text_col)

	var title := Label.new()
	title.text = String(alert["title"])
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
	text_col.add_child(title)

	var body := Label.new()
	body.text = String(alert["body"])
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 11)
	body.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	text_col.add_child(body)

	if alert.has("focus_pos"):
		var target_2d: Vector2 = alert["focus_pos"]
		var loc_btn := Button.new()
		loc_btn.text = "Locate"
		loc_btn.custom_minimum_size = Vector2(58, 30)
		loc_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		UITheme.apply_primary_dark_button_style(loc_btn, 6)
		loc_btn.pressed.connect(func() -> void:
			_focus_camera_on(target_2d)
		)
		hbox.add_child(loc_btn)

	return card


func _focus_camera_on(world_xz: Vector2) -> void:
	if camera_rig == null:
		return

	var target_zoom := minf(camera_rig.camera.position.z, 85.0) if camera_rig.camera != null else 85.0
	var vp_width := get_viewport().get_visible_rect().size.x
	var is_compact_screen := vp_width < 900.0

	# Shift target slightly left in screen space (camera looks +X) so the open left-side card doesn't cover it
	var x_offset := 0.0 if is_compact_screen else -14.0
	var target_3d := Vector3(world_xz.x + x_offset, 0.0, world_xz.y)

	camera_rig.focus_on_world(target_3d, target_zoom, true)

	if is_compact_screen:
		set_panel_visible(false)

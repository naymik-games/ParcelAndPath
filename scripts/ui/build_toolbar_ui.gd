class_name BuildToolbarUI
extends Control

signal service_preview_requested(message: String)
signal service_preview_cleared()
signal tool_activated()

var road_builder: RoadBuilder
var zone_builder: ZoneBuilder
var service_builder: ServiceBuilder
var economy_manager: EconomyManager

var _play_hud: PanelContainer
var _roads_bar: PanelContainer
var _zones_bar: PanelContainer
var _services_bar: PanelContainer

var _active_pill: PanelContainer
var _active_pill_icon: TextureRect
var _active_pill_label: Label
var _road_style_box: HBoxContainer
var _road_straight_btn: Button
var _road_curve_btn: Button
var _road_style_group: ButtonGroup
var _active_category: String = "" # "road", "zone", "service", "bulldoze"

var _tool_group: ButtonGroup
var _road_tool_group: ButtonGroup
var _zone_tool_group: ButtonGroup
var _service_tool_group: ButtonGroup

var _build_road_btn: Button
var _road_upgrade_btn: Button
var _zone_menu_btn: Button
var _services_menu_btn: Button
var _bulldoze_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_toolbars()


func set_toolbar_visible(is_visible: bool) -> void:
	visible = is_visible
	if not is_visible:
		deactivate_all_tools()
	else:
		_exit_condensed_mode(false)
		if _play_hud:
			_play_hud.visible = true


func deactivate_all_tools() -> void:
	if _roads_bar:
		_roads_bar.visible = false
	if _zones_bar:
		_zones_bar.visible = false
	if _services_bar:
		_services_bar.visible = false
	_exit_condensed_mode(false)

	UITheme.unpress_group(_tool_group)
	UITheme.unpress_group(_road_tool_group)
	UITheme.unpress_group(_zone_tool_group)
	UITheme.unpress_group(_service_tool_group)

	if road_builder:
		road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)
	if zone_builder:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)
	if service_builder:
		service_builder.set_service_spec(&"")
	service_preview_cleared.emit()


func open_road_upgrade_for_segment(seg_id: int) -> void:
	if road_builder == null:
		return
	_close_zone_submenu()
	_close_services_submenu()
	if zone_builder:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)
	if service_builder:
		service_builder.set_service_spec(&"")

	UITheme.set_tile_pressed_visual(_build_road_btn, true)
	UITheme.set_tile_pressed_visual(_road_upgrade_btn, true)
	road_builder.select_segment_for_upgrade(seg_id)
	_enter_condensed_mode("road", "Upgrade Avenue", "road_upgrade", UITheme.PALETTE["positive"])


func on_service_placement_completed() -> void:
	_close_services_submenu()
	_exit_condensed_mode(false)
	UITheme.unpress_group(_tool_group)
	if road_builder:
		road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)
	if zone_builder:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)


func _build_toolbars() -> void:
	_tool_group = ButtonGroup.new()
	_tool_group.allow_unpress = true

	_road_tool_group = ButtonGroup.new()
	_road_tool_group.allow_unpress = true

	_zone_tool_group = ButtonGroup.new()
	_zone_tool_group.allow_unpress = true

	_service_tool_group = ButtonGroup.new()
	_service_tool_group.allow_unpress = true

	# 1. Roads Sub-Menu
	_roads_bar = PanelContainer.new()
	_roads_bar.visible = false
	_roads_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_roads_bar.grow_horizontal = Control.GROW_DIRECTION_END
	_roads_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_roads_bar.offset_left = 16
	_roads_bar.offset_bottom = -104
	_roads_bar.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 8, 8))
	add_child(_roads_bar)

	var road_hbox := HBoxContainer.new()
	road_hbox.add_theme_constant_override("separation", 6)
	_roads_bar.add_child(road_hbox)

	var road_entries := [
		{ "label": "2-Lane", "icon": "road", "mode": RoadBuilder.ToolMode.BUILD_TWO_LANE, "color": Color.TRANSPARENT, "tip": "2-Lane Road" },
		{ "label": "4-Lane", "icon": "avenue", "mode": RoadBuilder.ToolMode.BUILD_FOUR_LANE, "color": Color("#EAB308"), "tip": "4-Lane Avenue (High Capacity)" },
		{ "label": "Upgrade", "icon": "road_upgrade", "mode": RoadBuilder.ToolMode.UPGRADE_AVENUE, "color": UITheme.PALETTE["positive"], "tip": "Upgrade 2-Lane Road to 4-Lane Avenue" },
	]
	for r_entry: Dictionary in road_entries:
		var r_mode: RoadBuilder.ToolMode = r_entry["mode"]
		var r_btn := UITheme.make_tool_button(
			r_entry["label"],
			r_entry["icon"],
			road_hbox,
			func(on: bool) -> void:
				if on:
					_set_road_tool(r_mode)
				elif _road_tool_group.get_pressed_button() == null:
					_set_road_tool(RoadBuilder.ToolMode.NONE)
		,
			_road_tool_group,
			Vector2(72.0, 60.0),
			r_entry["color"]
		)
		r_btn.tooltip_text = r_entry["tip"]
		if r_mode == RoadBuilder.ToolMode.UPGRADE_AVENUE:
			_road_upgrade_btn = r_btn

	# 2. Zones Sub-Menu
	_zones_bar = PanelContainer.new()
	_zones_bar.visible = false
	_zones_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_zones_bar.grow_horizontal = Control.GROW_DIRECTION_END
	_zones_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_zones_bar.offset_left = 16
	_zones_bar.offset_bottom = -104
	_zones_bar.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 8, 8))
	add_child(_zones_bar)

	var zone_hbox := HBoxContainer.new()
	zone_hbox.add_theme_constant_override("separation", 6)
	_zones_bar.add_child(zone_hbox)

	var zone_entries := [
		{ "label": "Res", "icon": "res", "mode": ZoneBuilder.ToolMode.ZONE_RES, "color": UITheme.PALETTE["zone_res"] },
		{ "label": "Com", "icon": "com", "mode": ZoneBuilder.ToolMode.ZONE_COM, "color": UITheme.PALETTE["zone_com"] },
		{ "label": "Ind", "icon": "ind", "mode": ZoneBuilder.ToolMode.ZONE_IND, "color": UITheme.PALETTE["zone_ind"] },
		{ "label": "Farm", "icon": "farm", "mode": ZoneBuilder.ToolMode.ZONE_FARM, "color": UITheme.PALETTE["zone_farm"] },
		{ "label": "Park", "icon": "park", "mode": ZoneBuilder.ToolMode.ZONE_PARK, "color": UITheme.PALETTE["zone_park"] },
	]
	for z_entry: Dictionary in zone_entries:
		var z_mode: ZoneBuilder.ToolMode = z_entry["mode"]
		var z_btn := UITheme.make_tool_button(
			z_entry["label"],
			z_entry["icon"],
			zone_hbox,
			func(on: bool) -> void:
				if on:
					_set_zone_tool(z_mode)
				elif _zone_tool_group.get_pressed_button() == null:
					_set_zone_tool(ZoneBuilder.ToolMode.NONE)
		,
			_zone_tool_group,
			Vector2(68.0, 60.0),
			z_entry["color"]
		)
		z_btn.tooltip_text = "%s Zone" % z_entry["label"]

	# 3. Services Sub-Menu (2-row Grid: 7 columns)
	_services_bar = PanelContainer.new()
	_services_bar.visible = false
	_services_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_services_bar.grow_horizontal = Control.GROW_DIRECTION_END
	_services_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_services_bar.offset_left = 16
	_services_bar.offset_bottom = -104
	_services_bar.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 8, 8))
	add_child(_services_bar)

	var srv_grid := GridContainer.new()
	srv_grid.columns = 7
	srv_grid.add_theme_constant_override("h_separation", 6)
	srv_grid.add_theme_constant_override("v_separation", 6)
	_services_bar.add_child(srv_grid)

	for spec: BuildingSpec in BuildingCatalog.get_all_specs():
		var spec_id := spec.id
		var icon_key := UITheme.resolve_service_icon_key(spec)
		var btn := UITheme.make_tool_button(
			spec.short_label,
			icon_key,
			srv_grid,
			func(on: bool) -> void:
				if on:
					_set_service_tool(spec_id)
				elif _service_tool_group.get_pressed_button() == null:
					_set_service_tool(&"")
		,
			_service_tool_group,
			Vector2(70.0, 60.0),
			spec.accent_color
		)
		var extra_tip := ""
		if spec.requires_coast:
			extra_tip = " | Coastline"
		elif spec.id == &"water_treatment_plant":
			extra_tip = " | Boosts Water Towers"
		elif spec.id == &"wind_turbine":
			extra_tip = " | Clean Grid Power"
		elif spec.service_domain == BuildingSpec.ServiceDomain.POWER:
			extra_tip = " | Grid Power"
		elif spec.is_upgradable():
			extra_tip = " | Upgradable"
		btn.tooltip_text = "%s ($%s | Cap %s | Upkeep $%s/mo%s)" % [
			spec.display_name,
			UITheme.format_int(spec.build_cost),
			UITheme.format_int(spec.capacity),
			UITheme.format_int(spec.upkeep),
			extra_tip
		]

	# 4. Main Bottom-Left Build Dock
	_play_hud = PanelContainer.new()
	_play_hud.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_play_hud.grow_horizontal = Control.GROW_DIRECTION_END
	_play_hud.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_play_hud.offset_left = 16
	_play_hud.offset_bottom = -16
	_play_hud.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 10, 8))
	add_child(_play_hud)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	_play_hud.add_child(hbox)

	_build_road_btn = UITheme.make_tool_button("Road", "road", hbox, func(on: bool) -> void:
		if on:
			_open_road_submenu()
		else:
			_close_road_submenu()
	, _tool_group, Vector2(74.0, 64.0))

	_zone_menu_btn = UITheme.make_tool_button("Zone", "zone", hbox, func(on: bool) -> void:
		if on:
			_open_zone_submenu()
		else:
			_close_zone_submenu()
	, _tool_group, Vector2(74.0, 64.0))

	_services_menu_btn = UITheme.make_tool_button("Services", "services", hbox, func(on: bool) -> void:
		if on:
			_open_services_submenu()
		else:
			_close_services_submenu()
	, _tool_group, Vector2(76.0, 64.0))

	hbox.add_child(UITheme.make_v_divider())

	_bulldoze_btn = UITheme.make_tool_button("Bulldoze", "bulldoze", hbox, func(on: bool) -> void:
		if on:
			_activate_bulldoze_tool()
		elif zone_builder and zone_builder.mode == ZoneBuilder.ToolMode.BULLDOZE:
			zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)
	, _tool_group, Vector2(76.0, 64.0), UITheme.PALETTE["negative"])

	# 5. Condensed Active-Tool Pill (replaces full dock & sub-menus while a tool is armed)
	_active_pill = PanelContainer.new()
	_active_pill.visible = false
	_active_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_active_pill.grow_horizontal = Control.GROW_DIRECTION_END
	_active_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_active_pill.offset_left = 16
	_active_pill.offset_bottom = -16
	_active_pill.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 10, 7))
	add_child(_active_pill)

	var pill_hbox := HBoxContainer.new()
	pill_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pill_hbox.add_theme_constant_override("separation", 8)
	_active_pill.add_child(pill_hbox)

	_active_pill_icon = TextureRect.new()
	_active_pill_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_active_pill_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_active_pill_icon.custom_minimum_size = Vector2(20, 20)
	pill_hbox.add_child(_active_pill_icon)

	_active_pill_label = Label.new()
	_active_pill_label.text = ""
	_active_pill_label.add_theme_font_size_override("font_size", 13)
	_active_pill_label.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
	pill_hbox.add_child(_active_pill_label)

	_road_style_box = HBoxContainer.new()
	_road_style_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_road_style_box.add_theme_constant_override("separation", 4)
	_road_style_box.visible = false
	pill_hbox.add_child(_road_style_box)

	_road_style_box.add_child(UITheme.make_v_divider())

	_road_style_group = ButtonGroup.new()
	_road_style_group.allow_unpress = false

	_road_straight_btn = Button.new()
	_road_straight_btn.text = "Straight"
	_road_straight_btn.tooltip_text = "Straight Road — Drag to draw, pull center handle to bend (C)"
	_road_straight_btn.toggle_mode = true
	_road_straight_btn.button_group = _road_style_group
	_road_straight_btn.custom_minimum_size = Vector2(64, 32)
	UITheme.apply_stone_button_style(_road_straight_btn, true, 6)
	_road_straight_btn.add_theme_font_size_override("font_size", 12)
	_road_straight_btn.pressed.connect(func() -> void:
		if road_builder:
			road_builder.set_path_style(RoadBuilder.PathStyle.STRAIGHT)
	)
	_road_style_box.add_child(_road_straight_btn)

	_road_curve_btn = Button.new()
	_road_curve_btn.text = "Curve"
	_road_curve_btn.tooltip_text = "Curved Road — Auto-curves smoothly, drag center handle to adjust (C)"
	_road_curve_btn.toggle_mode = true
	_road_curve_btn.button_group = _road_style_group
	_road_curve_btn.custom_minimum_size = Vector2(56, 32)
	UITheme.apply_stone_button_style(_road_curve_btn, true, 6)
	_road_curve_btn.add_theme_font_size_override("font_size", 12)
	_road_curve_btn.pressed.connect(func() -> void:
		if road_builder:
			road_builder.set_path_style(RoadBuilder.PathStyle.CURVE)
	)
	_road_style_box.add_child(_road_curve_btn)

	var switch_btn := Button.new()
	switch_btn.text = "Menu"
	switch_btn.tooltip_text = "Reopen Build Menu"
	switch_btn.custom_minimum_size = Vector2(56, 32)
	UITheme.apply_stone_button_style(switch_btn, false, 6)
	switch_btn.add_theme_font_size_override("font_size", 12)
	switch_btn.pressed.connect(_on_pill_expand_pressed)
	pill_hbox.add_child(switch_btn)

	var done_btn := Button.new()
	done_btn.text = "✕"
	done_btn.tooltip_text = "Exit Tool"
	done_btn.custom_minimum_size = Vector2(32, 32)
	UITheme.apply_primary_dark_button_style(done_btn, 6)
	done_btn.add_theme_font_size_override("font_size", 12)
	done_btn.pressed.connect(deactivate_all_tools)
	pill_hbox.add_child(done_btn)


func _enter_condensed_mode(category: String, label_text: String, icon_key: String, accent: Color = Color.TRANSPARENT) -> void:
	_active_category = category
	if _play_hud:
		_play_hud.visible = false
	if _roads_bar:
		_roads_bar.visible = false
	if _zones_bar:
		_zones_bar.visible = false
	if _services_bar:
		_services_bar.visible = false

	if _active_pill_icon:
		var tex := UITheme.load_tool_icon(icon_key)
		_active_pill_icon.texture = tex
		_active_pill_icon.visible = tex != null
		_active_pill_icon.modulate = accent if accent != Color.TRANSPARENT else Color.WHITE
	if _active_pill_label:
		_active_pill_label.text = label_text
	if _road_style_box:
		var show_style := category == "road" and road_builder != null and road_builder.is_road_build_mode()
		_road_style_box.visible = show_style
		if show_style:
			sync_road_path_style(road_builder.path_style)
	if _active_pill:
		_active_pill.visible = true
	tool_activated.emit()


func sync_road_path_style(style: RoadBuilder.PathStyle) -> void:
	if _road_straight_btn:
		_road_straight_btn.set_pressed_no_signal(style == RoadBuilder.PathStyle.STRAIGHT)
	if _road_curve_btn:
		_road_curve_btn.set_pressed_no_signal(style == RoadBuilder.PathStyle.CURVE)


func _exit_condensed_mode(reopen_category_submenu: bool) -> void:
	var prev_cat := _active_category
	_active_category = ""
	if _active_pill:
		_active_pill.visible = false
	if _play_hud:
		_play_hud.visible = visible
	if reopen_category_submenu and visible:
		match prev_cat:
			"road":
				if _roads_bar:
					_roads_bar.visible = true
			"zone":
				if _zones_bar:
					_zones_bar.visible = true
			"service":
				if _services_bar:
					_services_bar.visible = true


func _on_pill_expand_pressed() -> void:
	UITheme.unpress_group(_road_tool_group)
	UITheme.unpress_group(_zone_tool_group)
	UITheme.unpress_group(_service_tool_group)
	_exit_condensed_mode(true)


func _open_road_submenu() -> void:
	_exit_condensed_mode(false)
	_close_zone_submenu()
	_close_services_submenu()
	if zone_builder and zone_builder.mode == ZoneBuilder.ToolMode.BULLDOZE:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)
	if service_builder:
		service_builder.set_service_spec(&"")
	if _roads_bar:
		_roads_bar.visible = true


func _close_road_submenu() -> void:
	if _roads_bar:
		_roads_bar.visible = false
	UITheme.unpress_group(_road_tool_group)
	if road_builder:
		road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)


func _open_zone_submenu() -> void:
	_exit_condensed_mode(false)
	_close_road_submenu()
	_close_services_submenu()
	if road_builder:
		road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)
	if zone_builder and zone_builder.mode == ZoneBuilder.ToolMode.BULLDOZE:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)
	if _zones_bar:
		_zones_bar.visible = true


func _close_zone_submenu() -> void:
	if _zones_bar:
		_zones_bar.visible = false
	UITheme.unpress_group(_zone_tool_group)
	if zone_builder and zone_builder.mode != ZoneBuilder.ToolMode.BULLDOZE:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)


func _open_services_submenu() -> void:
	_exit_condensed_mode(false)
	_close_road_submenu()
	_close_zone_submenu()
	if road_builder:
		road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)
	if zone_builder:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)
	if _services_bar:
		_services_bar.visible = true


func _close_services_submenu() -> void:
	if _services_bar:
		_services_bar.visible = false
	UITheme.unpress_group(_service_tool_group)
	service_preview_cleared.emit()
	if service_builder:
		service_builder.set_service_spec(&"")


func _set_road_tool(mode: RoadBuilder.ToolMode) -> void:
	if mode != RoadBuilder.ToolMode.NONE:
		_close_zone_submenu()
		_close_services_submenu()
		if zone_builder:
			zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)
		if service_builder:
			service_builder.set_service_spec(&"")
	if road_builder:
		road_builder.set_tool_mode(mode)
	match mode:
		RoadBuilder.ToolMode.BUILD_TWO_LANE:
			_enter_condensed_mode("road", "2-Lane Road", "road")
		RoadBuilder.ToolMode.BUILD_FOUR_LANE:
			_enter_condensed_mode("road", "4-Lane Avenue", "avenue", Color("#EAB308"))
		RoadBuilder.ToolMode.UPGRADE_AVENUE:
			_enter_condensed_mode("road", "Upgrade Avenue", "road_upgrade", UITheme.PALETTE["positive"])


func _activate_bulldoze_tool() -> void:
	_close_road_submenu()
	_close_zone_submenu()
	_close_services_submenu()
	if road_builder:
		road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)
	if service_builder:
		service_builder.set_service_spec(&"")
	if zone_builder:
		zone_builder.set_tool_mode(ZoneBuilder.ToolMode.BULLDOZE)
	_enter_condensed_mode("bulldoze", "Bulldoze", "bulldoze", UITheme.PALETTE["negative"])


func _set_zone_tool(mode: ZoneBuilder.ToolMode) -> void:
	if mode != ZoneBuilder.ToolMode.NONE:
		_close_road_submenu()
		_close_services_submenu()
		if road_builder:
			road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)
		if service_builder:
			service_builder.set_service_spec(&"")
	if zone_builder:
		zone_builder.set_tool_mode(mode)
	match mode:
		ZoneBuilder.ToolMode.ZONE_RES:
			_enter_condensed_mode("zone", "Residential Zone", "res", UITheme.PALETTE["zone_res"])
		ZoneBuilder.ToolMode.ZONE_COM:
			_enter_condensed_mode("zone", "Commercial Zone", "com", UITheme.PALETTE["zone_com"])
		ZoneBuilder.ToolMode.ZONE_IND:
			_enter_condensed_mode("zone", "Industrial Zone", "ind", UITheme.PALETTE["zone_ind"])
		ZoneBuilder.ToolMode.ZONE_FARM:
			_enter_condensed_mode("zone", "Farm Zone", "farm", UITheme.PALETTE["zone_farm"])
		ZoneBuilder.ToolMode.ZONE_PARK:
			_enter_condensed_mode("zone", "Park Zone", "park", UITheme.PALETTE["zone_park"])


func _set_service_tool(spec_id: StringName) -> void:
	if spec_id != &"":
		_close_road_submenu()
		_close_zone_submenu()
		if road_builder:
			road_builder.set_tool_mode(RoadBuilder.ToolMode.NONE)
		if zone_builder:
			zone_builder.set_tool_mode(ZoneBuilder.ToolMode.NONE)

		var spec := _find_service_spec(spec_id)
		if spec != null:
			var extra_note := "  |  Requires Coast" if spec.requires_coast else ""
			if spec.id == &"bus_stop":
				extra_note = "  |  Requires Bus Depot on road network"
			elif spec.id == &"bus_depot":
				extra_note = "  |  Activates & boosts Bus Stop traffic relief"
			elif spec.id == &"water_treatment_plant":
				extra_note = "  |  Boosts all Water Towers on road network (No radius)"
			elif spec.is_upgradable():
				extra_note = "  |  Upgradable in place (Lv.1–%d)" % spec.get_max_level()
			var disp_cost := economy_manager.get_service_cost(spec_id) if economy_manager else spec.build_cost
			var cost_str := "Free" if disp_cost == 0 else "$%s" % UITheme.format_int(disp_cost)
			var upkeep_str := "$0/mo" if (economy_manager and economy_manager.is_sandbox()) else "$%s/mo" % UITheme.format_int(spec.upkeep)
			var cap_label := "Pool: +%s" % UITheme.format_int(spec.capacity) if spec.id == &"water_treatment_plant" else "Cap: %s" % UITheme.format_int(spec.capacity)
			service_preview_requested.emit("%s — Cost: %s  |  %s  |  Upkeep: %s%s" % [
				spec.display_name,
				cost_str,
				cap_label,
				upkeep_str,
				extra_note
			])
			_enter_condensed_mode("service", spec.display_name, UITheme.resolve_service_icon_key(spec), spec.accent_color)
	else:
		service_preview_cleared.emit()

	if service_builder:
		service_builder.set_service_spec(spec_id)


func _find_service_spec(spec_id: StringName) -> BuildingSpec:
	for spec: BuildingSpec in BuildingCatalog.get_all_specs():
		if spec.id == spec_id:
			return spec
	return null

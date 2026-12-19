extends CanvasLayer

@export var map_generator: MapGenerator
@export var road_network: RoadNetwork
@export var road_builder: RoadBuilder
@export var zone_manager: ZoneManager
@export var zone_builder: ZoneBuilder
@export var building_manager: BuildingManager
@export var service_manager: ServiceBuildingManager
@export var service_builder: ServiceBuilder
@export var economy_manager: EconomyManager
@export var save_manager: SaveManager
@export var overlay_renderer: MapOverlayRenderer
@export var selection_highlight: SelectionHighlight
@export var camera_rig: MapCameraRig
@export var camera: Camera3D

var _setup_menu: SetupMenuUI
var _top_hud: TopHudUI
var _build_toolbar: BuildToolbarUI
var _right_toolbar: RightToolbarUI
var _budget_panel: BudgetPanelUI
var _overlay_hud: OverlayHudUI
var _world_inspect: WorldInspectUI

var _in_play_mode: bool = false
var _alerts_panel: AlertsPanelUI


func _ready() -> void:
	BuildingCatalog.ensure_initialized()
	_auto_resolve_references()
	_ensure_overlay_renderer()
	_ensure_selection_highlight()
	_build_ui_modules()
	_connect_signals()

	if camera_rig != null:
		camera_rig.can_left_drag = _is_camera_idle_drag_allowed

	_sync_terrain_from_setup()
	_set_play_mode.call_deferred(false)
	_update_seed_display.call_deferred()
	_top_hud.refresh_all.call_deferred()
	_setup_menu.rebuild_saves_list.call_deferred()


func _auto_resolve_references() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	if map_generator == null:
		map_generator = root.find_child("MapGenerator", true, false) as MapGenerator
	if road_network == null:
		road_network = root.find_child("RoadNetwork", true, false) as RoadNetwork
	if road_builder == null:
		road_builder = root.find_child("RoadBuilder", true, false) as RoadBuilder
	if zone_manager == null:
		zone_manager = root.find_child("ZoneManager", true, false) as ZoneManager
	if zone_builder == null:
		zone_builder = root.find_child("ZoneBuilder", true, false) as ZoneBuilder
	if building_manager == null:
		building_manager = root.find_child("BuildingManager", true, false) as BuildingManager
	if service_manager == null:
		service_manager = root.find_child("ServiceBuildingManager", true, false) as ServiceBuildingManager
	if service_builder == null:
		service_builder = root.find_child("ServiceBuilder", true, false) as ServiceBuilder
	if economy_manager == null:
		economy_manager = root.find_child("EconomyManager", true, false) as EconomyManager
	if save_manager == null:
		save_manager = root.find_child("SaveManager", true, false) as SaveManager
	if overlay_renderer == null:
		overlay_renderer = root.find_child("MapOverlayRenderer", true, false) as MapOverlayRenderer
	if selection_highlight == null:
		selection_highlight = root.find_child("SelectionHighlight", true, false) as SelectionHighlight
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera_rig == null:
		camera_rig = root.find_child("MapCameraRig", true, false) as MapCameraRig
		if camera_rig == null and camera != null and camera.get_parent() is MapCameraRig:
			camera_rig = camera.get_parent() as MapCameraRig


func _ensure_overlay_renderer() -> void:
	if overlay_renderer == null:
		var root := get_tree().current_scene
		if root != null:
			overlay_renderer = MapOverlayRenderer.new()
			overlay_renderer.name = "MapOverlayRenderer"
			root.add_child.call_deferred(overlay_renderer)
	if overlay_renderer != null:
		overlay_renderer.map_generator = map_generator
		overlay_renderer.road_network = road_network
		overlay_renderer.zone_manager = zone_manager
		overlay_renderer.building_manager = building_manager
		overlay_renderer.service_manager = service_manager
		overlay_renderer.economy_manager = economy_manager


func _ensure_selection_highlight() -> void:
	if selection_highlight == null:
		var root := get_tree().current_scene
		if root != null:
			selection_highlight = SelectionHighlight.new()
			selection_highlight.name = "SelectionHighlight"
			root.add_child.call_deferred(selection_highlight)
	if selection_highlight != null:
		selection_highlight.map_generator = map_generator
		selection_highlight.road_network = road_network
		selection_highlight.zone_manager = zone_manager
		selection_highlight.building_manager = building_manager
		selection_highlight.service_manager = service_manager
		selection_highlight.economy_manager = economy_manager


func _build_ui_modules() -> void:
	# 1. World Overlay Badges + Legend + Selector Strip (bottom layer)
	_overlay_hud = OverlayHudUI.new()
	_overlay_hud.overlay_renderer = overlay_renderer
	_overlay_hud.camera = camera
	add_child(_overlay_hud)

	# 2. World Inspection Pill + World Confirm Popover
	_world_inspect = WorldInspectUI.new()
	_world_inspect.camera = camera
	_world_inspect.camera_rig = camera_rig
	_world_inspect.map_generator = map_generator
	_world_inspect.road_network = road_network
	_world_inspect.road_builder = road_builder
	_world_inspect.zone_manager = zone_manager
	_world_inspect.building_manager = building_manager
	_world_inspect.service_manager = service_manager
	_world_inspect.economy_manager = economy_manager
	_world_inspect.is_idle_mode_callable = _is_camera_idle_drag_allowed
	add_child(_world_inspect)

	# 3. Top Economy Bar + Top-Right Collapsible Menu Dock
	_top_hud = TopHudUI.new()
	_top_hud.economy_manager = economy_manager
	add_child(_top_hud)

	# 4. Bottom-Left Build Toolbar & Sub-Menus
	_build_toolbar = BuildToolbarUI.new()
	_build_toolbar.road_builder = road_builder
	_build_toolbar.zone_builder = zone_builder
	_build_toolbar.service_builder = service_builder
	_build_toolbar.economy_manager = economy_manager
	add_child(_build_toolbar)

	# 5. Bottom-Right Vertical Utility Toolbar
	_right_toolbar = RightToolbarUI.new()
	_right_toolbar.camera_rig = camera_rig
	add_child(_right_toolbar)

	# 6. Economy & Budget Panel
	_budget_panel = BudgetPanelUI.new()
	_budget_panel.economy_manager = economy_manager
	add_child(_budget_panel)

	_alerts_panel = AlertsPanelUI.new()
	_alerts_panel.economy_manager = economy_manager
	_alerts_panel.road_network = road_network
	_alerts_panel.zone_manager = zone_manager
	_alerts_panel.building_manager = building_manager
	_alerts_panel.service_manager = service_manager
	_alerts_panel.traffic_manager = economy_manager.traffic_manager if economy_manager else null
	_alerts_panel.camera_rig = camera_rig
	add_child(_alerts_panel)

	# 7. Pre-Game Title Banner, Setup Card & Saved Cities Browser
	_setup_menu = SetupMenuUI.new()
	_setup_menu.save_manager = save_manager
	add_child(_setup_menu)


func _connect_signals() -> void:
	# Setup Menu Signals
	_setup_menu.play_requested.connect(_on_play_requested)
	_setup_menu.map_size_changed.connect(_on_map_size_changed)
	_setup_menu.terrain_toggled.connect(_on_terrain_toggled)
	_setup_menu.regenerate_requested.connect(_on_regenerate_requested)
	_setup_menu.load_slot_requested.connect(_load_slot)

	# Top HUD Signals
	_top_hud.home_requested.connect(func() -> void: _set_play_mode(false))
	_top_hud.save_requested.connect(_on_save_pressed)

	# Build Toolbar & World Inspect Cross-Signals
	_build_toolbar.service_preview_requested.connect(func(msg: String) -> void:
		_world_inspect.show_notice(msg, true)
	)
	_build_toolbar.service_preview_cleared.connect(func() -> void:
		_world_inspect.hide_inspect(true)
	)
	_build_toolbar.tool_activated.connect(func() -> void:
		if _world_inspect:
			_world_inspect.hide_inspect()
		if selection_highlight:
			selection_highlight.clear_highlight()
		if _budget_panel and _budget_panel.visible:
			_budget_panel.set_panel_visible(false)
		if _alerts_panel and _alerts_panel.visible:
			_alerts_panel.set_panel_visible(false)
	)
	_world_inspect.road_upgrade_requested.connect(_build_toolbar.open_road_upgrade_for_segment)
	_world_inspect.service_upgrade_requested.connect(_on_service_upgrade_requested)
	_world_inspect.build_confirmed.connect(_on_confirm_build_pressed)
	_world_inspect.build_cancelled.connect(_on_cancel_build_pressed)
	_world_inspect.build_undo.connect(_on_undo_build_pressed)
	_world_inspect.selection_changed.connect(func(kind: String, target_id: int) -> void:
		if selection_highlight:
			selection_highlight.highlight_inspect(kind, target_id)
	)
	_world_inspect.selection_cleared.connect(func() -> void:
		if selection_highlight:
			selection_highlight.clear_highlight()
	)
	_alerts_panel.locate_requested.connect(func(target: Dictionary) -> void:
		if selection_highlight:
			selection_highlight.highlight_alert_target(target)
	)

	# Right Utility Toolbar Signals
	_right_toolbar.overlays_toggled.connect(_overlay_hud.set_selector_visible)
	_right_toolbar.budget_pressed.connect(func() -> void:
		if _alerts_panel.visible:
			_alerts_panel.set_panel_visible(false)
		_budget_panel.toggle_panel()
	)
	_right_toolbar.alerts_pressed.connect(func() -> void:
		if _budget_panel.visible:
			_budget_panel.set_panel_visible(false)
		_alerts_panel.toggle_panel()
	)

	# Simulation & Builder Signals
	if road_builder:
		road_builder.confirmation_changed.connect(func(active: bool, world_pos: Vector3, cost: int) -> void:
			_world_inspect.set_confirmation(active, world_pos, cost, road_builder.can_undo_point(), "✓ Build", road_builder.can_confirm_build())
		)
		road_builder.path_style_changed.connect(_build_toolbar.sync_road_path_style)
		road_builder.status_changed.connect(func(msg: String) -> void:
			_world_inspect.show_notice(msg)
		)
	if road_network:
		road_network.road_added.connect(func(_id: int) -> void: _overlay_hud.refresh())
		road_network.road_removed.connect(func(_id: int) -> void:
			_overlay_hud.refresh()
			if selection_highlight:
				selection_highlight.refresh_current()
		)
		road_network.road_upgraded.connect(func(_id: int) -> void:
			_overlay_hud.refresh()
			if selection_highlight:
				selection_highlight.refresh_current()
		)
	if service_builder:
		service_builder.confirmation_changed.connect(_world_inspect.set_confirmation)
		service_builder.placement_completed.connect(func() -> void:
			_build_toolbar.on_service_placement_completed()
			_overlay_hud.refresh()
		)
	if zone_builder:
		zone_builder.confirmation_changed.connect(func(active: bool, world_pos: Vector3, cost: int) -> void:
			_world_inspect.set_confirmation(active, world_pos, cost, zone_builder.can_undo_point(), "✓ Build", zone_builder.is_confirming_zone())
		)
		zone_builder.status_changed.connect(func(msg: String) -> void:
			_world_inspect.show_notice(msg)
		)
	if zone_manager:
		zone_manager.parcel_removed.connect(func(_id: int) -> void:
			_overlay_hud.refresh()
			if selection_highlight:
				selection_highlight.refresh_current()
		)
		zone_manager.zones_cleared.connect(func() -> void:
			_overlay_hud.refresh()
			if selection_highlight:
				selection_highlight.clear_highlight()
		)
	if building_manager:
		building_manager.building_renovated.connect(_on_building_renovated)
		building_manager.building_downgraded.connect(_on_building_downgraded)
		building_manager.building_abandoned.connect(_on_building_abandoned)
		building_manager.building_revitalized.connect(_on_building_revitalized)
	if economy_manager:
		economy_manager.funds_changed.connect(func(new_funds: int, _delta: int) -> void:
			_top_hud.update_funds(new_funds)
		)
		economy_manager.economy_updated.connect(func() -> void:
			_top_hud.refresh_all()
			_overlay_hud.refresh()
			_world_inspect.refresh_active_inspect()
			if _budget_panel.visible:
				_budget_panel.refresh_all()
			var crit := _alerts_panel.refresh_alerts()
			_right_toolbar.set_alert_count(crit)
		)
		economy_manager.difficulty_changed.connect(func(_diff: EconomyManager.Difficulty) -> void:
			_top_hud.sync_difficulty_controls()
			_top_hud.refresh_all()
			if _budget_panel.visible:
				_budget_panel.refresh_all()
		)
		economy_manager.speed_changed.connect(_top_hud.update_speed)

	if save_manager:
		save_manager.save_list_changed.connect(_setup_menu.rebuild_saves_list)


func _on_building_renovated(building_id: int, _old_tier: int, new_tier: int) -> void:
	if not _in_play_mode or building_manager == null:
		return
	var b: BuildingManager.BuildingInstance = building_manager.buildings.get(building_id)
	if b == null:
		return
	var z_name := String(ZoneManager.ZoneType.keys()[b.zone_type]).capitalize()
	var lvl_label := "Grade %d" % new_tier if b.zone_type == ZoneManager.ZoneType.INDUSTRIAL else "Tier %d" % new_tier
	_post_lifecycle_notice("%s property renovated to %s" % [z_name, lvl_label])


func _on_building_downgraded(building_id: int, _old_tier: int, new_tier: int) -> void:
	if not _in_play_mode or building_manager == null:
		return
	var b: BuildingManager.BuildingInstance = building_manager.buildings.get(building_id)
	if b == null:
		return
	var z_name := String(ZoneManager.ZoneType.keys()[b.zone_type]).capitalize()
	var lvl_label := "Grade %d" % new_tier if b.zone_type == ZoneManager.ZoneType.INDUSTRIAL else "Tier %d" % new_tier
	_post_lifecycle_notice("%s property downgraded to %s due to low desirability" % [z_name, lvl_label])


func _on_building_abandoned(building_id: int) -> void:
	if not _in_play_mode or building_manager == null:
		return
	var b: BuildingManager.BuildingInstance = building_manager.buildings.get(building_id)
	if b == null:
		return
	var z_name := String(ZoneManager.ZoneType.keys()[b.zone_type]).capitalize()
	_post_lifecycle_notice("%s building abandoned — check utilities & pollution" % z_name)


func _on_building_revitalized(building_id: int) -> void:
	if not _in_play_mode or building_manager == null:
		return
	var b: BuildingManager.BuildingInstance = building_manager.buildings.get(building_id)
	if b == null:
		return
	var z_name := String(ZoneManager.ZoneType.keys()[b.zone_type]).capitalize()
	_post_lifecycle_notice("Abandoned %s property revitalized!" % z_name)


func _post_lifecycle_notice(msg: String) -> void:
	if _overlay_hud:
		_overlay_hud.refresh()
	if selection_highlight:
		selection_highlight.refresh_current()
	if _world_inspect == null:
		return
	# Don't overwrite an active service placement preview or a player-tapped entity inspect
	if _world_inspect._showing_service_preview or _world_inspect._inspected_service_id != -1 or _world_inspect._inspected_parcel_id != -1 or _world_inspect._inspected_road_seg_id != -1:
		return
	_world_inspect.show_notice(msg, false)


func _process(_delta: float) -> void:
	if _overlay_hud:
		_overlay_hud.update_badges(_in_play_mode)


func _is_camera_idle_drag_allowed() -> bool:
	if not _in_play_mode:
		return true
	var road_active := road_builder != null and road_builder.state != RoadBuilder.State.DISABLED
	var zone_active := zone_builder != null and zone_builder.mode != ZoneBuilder.ToolMode.NONE
	var srv_active := service_builder != null and (service_builder.active_spec_id != &"" or service_builder.demolish_mode)
	return not (road_active or zone_active or srv_active)


func _set_play_mode(active: bool) -> void:
	_in_play_mode = active

	_setup_menu.set_menu_visible(not active)
	_top_hud.set_hud_visible(active)
	_build_toolbar.set_toolbar_visible(active)
	_right_toolbar.set_toolbar_visible(active)
	_overlay_hud.visible = active
	_overlay_hud.reset()
	_world_inspect.set_play_active(active)

	if camera_rig:
		camera_rig.center_camera(true, false, true)
	if _right_toolbar:
		_right_toolbar.sync_camera_view_toggle()

	if economy_manager:
		if active:
			_top_hud.sync_difficulty_controls()
			_top_hud.refresh_all()
			economy_manager.set_sim_speed(EconomyManager.SimSpeed.NORMAL)
		else:
			economy_manager.set_sim_speed(EconomyManager.SimSpeed.PAUSED)

	if not active:
		if selection_highlight:
			selection_highlight.clear_highlight()
		if _budget_panel:
			_budget_panel.set_panel_visible(false)
		if _alerts_panel:
			_alerts_panel.set_panel_visible(false)


func _sync_terrain_from_setup() -> void:
	if map_generator == null or _setup_menu == null:
		return
	var opts := _setup_menu.get_terrain_options()
	var preset: MapGenerator.MapSize = opts.get("map_size_preset", MapGenerator.MapSize.MEDIUM)
	map_generator.apply_map_size_preset(preset)
	if camera_rig != null:
		var cfg := MapGenerator.get_preset_config(preset)
		camera_rig.sync_map_size(cfg["size"], float(cfg["zoom_max"]), float(cfg["default_zoom"]), false)
	map_generator.include_river = opts["include_river"]
	map_generator.include_coast = opts["include_coast"]
	map_generator.spawn_lake = opts["spawn_lake"]


func _update_seed_display() -> void:
	if map_generator and _setup_menu:
		_setup_menu.update_seed_display(map_generator.current_seed)


func _clear_world_for_new_map() -> void:
	if selection_highlight:
		selection_highlight.clear_highlight()
	if building_manager:
		building_manager.clear_all()
	if service_manager:
		service_manager.clear_all()
	if zone_manager:
		zone_manager.clear_all()
	if road_network:
		road_network.clear_all()
	if economy_manager:
		economy_manager.reset_economy()


func _on_map_size_changed(preset: MapGenerator.MapSize) -> void:
	if map_generator == null:
		return
	map_generator.apply_map_size_preset(preset)
	if camera_rig != null:
		var cfg := MapGenerator.get_preset_config(preset)
		camera_rig.sync_map_size(cfg["size"], float(cfg["zoom_max"]), float(cfg["default_zoom"]), true)
	_clear_world_for_new_map()
	map_generator.generate_map(map_generator.current_seed)
	_update_seed_display()


func _on_terrain_toggled(include_river: bool, include_coast: bool, spawn_lake: bool) -> void:
	if map_generator == null:
		return
	map_generator.include_river = include_river
	map_generator.include_coast = include_coast
	map_generator.spawn_lake = spawn_lake
	_clear_world_for_new_map()
	map_generator.generate_map(map_generator.current_seed)
	_update_seed_display()


func _on_regenerate_requested(seed_text: String, include_river: bool, include_coast: bool, spawn_lake: bool) -> void:
	if map_generator == null:
		return
	map_generator.include_river = include_river
	map_generator.include_coast = include_coast
	map_generator.spawn_lake = spawn_lake
	_clear_world_for_new_map()

	if seed_text.is_valid_int():
		var typed_seed := seed_text.to_int()
		if typed_seed != map_generator.current_seed:
			map_generator.regenerate(typed_seed)
			_update_seed_display()
			return

	map_generator.regenerate()
	_update_seed_display()


func _on_play_requested(chosen_name: String, difficulty: EconomyManager.Difficulty) -> void:
	if economy_manager:
		economy_manager.set_difficulty(difficulty)
		economy_manager.reset_economy()
	if save_manager:
		save_manager.start_new_city_session(chosen_name)
	_top_hud.set_city_name(save_manager.active_city_name if save_manager else chosen_name)
	_set_play_mode(true)


func _on_save_pressed(force_new_slot: bool) -> void:
	if save_manager == null:
		return
	var target_name := ""
	if force_new_slot and not save_manager.active_city_name.is_empty():
		target_name = save_manager.active_city_name
	if save_manager.save_city(target_name, force_new_slot):
		_top_hud.set_city_name(save_manager.active_city_name)
		_top_hud.flash_save_feedback(force_new_slot)


func _load_slot(slot_id: String) -> void:
	if save_manager == null:
		return
	if save_manager.load_city(slot_id):
		_top_hud.set_city_name(save_manager.active_city_name)
		if map_generator and economy_manager:
			_setup_menu.sync_from_loaded_city(
				save_manager.active_city_name,
				economy_manager.difficulty,
				map_generator.current_seed,
				map_generator.include_river,
				map_generator.include_coast,
				map_generator.spawn_lake,
				map_generator.map_size_preset
			)
		_set_play_mode(true)


func _on_service_upgrade_requested(service_id: int) -> void:
	if service_manager == null or economy_manager == null:
		return
	var srv: ServiceBuildingManager.ServiceInstance = service_manager.services.get(service_id)
	if srv == null or not service_manager.can_upgrade_service(service_id):
		return
	var cost := economy_manager.get_service_upgrade_cost(srv)
	if not economy_manager.can_afford(cost):
		return
	if service_manager.upgrade_service(service_id):
		economy_manager.spend(cost)
		economy_manager.recalculate_service_loads()
		if economy_manager.is_instant_build_active() and economy_manager.building_manager != null:
			economy_manager.building_manager.develop_instant_build_zones()
			economy_manager.recalculate_service_loads()
		economy_manager.economy_updated.emit()
		_overlay_hud.refresh()
		_world_inspect.inspect_service_by_id(service_id)


func _on_confirm_build_pressed() -> void:
	if _world_inspect and _world_inspect.has_pending_service_upgrade():
		_world_inspect.confirm_pending_service_upgrade()
		return
	if road_builder and road_builder.can_confirm_build():
		road_builder.confirm_build()
	elif zone_builder and zone_builder.is_confirming_zone():
		zone_builder.confirm_zone_placement()
	elif service_builder:
		service_builder.confirm_placement()
	_overlay_hud.refresh()


func _on_undo_build_pressed() -> void:
	if road_builder and road_builder.can_undo_point():
		road_builder.undo_last_point()
	elif zone_builder and zone_builder.can_undo_point():
		zone_builder.undo_last_point()


func _on_cancel_build_pressed() -> void:
	if _world_inspect and _world_inspect.has_pending_service_upgrade():
		_world_inspect.cancel_pending_service_upgrade()
		return
	if road_builder and road_builder.state != RoadBuilder.State.DISABLED:
		road_builder.cancel_build()
	if zone_builder and zone_builder.mode != ZoneBuilder.ToolMode.NONE:
		zone_builder.cancel_zone_placement()
	if service_builder:
		service_builder.cancel_placement()

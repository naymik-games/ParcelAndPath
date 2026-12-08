class_name OverlayHudUI
extends Control

var overlay_renderer: MapOverlayRenderer
var camera: Camera3D

var _overlays_bar: PanelContainer
var _overlay_group: ButtonGroup
var _overlay_off_btn: Button
var _overlay_legend_panel: PanelContainer
var _overlay_legend_title: Label
var _overlay_legend_items: HBoxContainer
var _overlay_badges_root: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_overlay_ui()


func set_selector_visible(is_visible: bool) -> void:
	if _overlays_bar:
		_overlays_bar.visible = is_visible


func reset() -> void:
	set_selector_visible(false)
	if _overlay_off_btn:
		_overlay_off_btn.button_pressed = true
	select_mode(MapOverlayRenderer.OverlayMode.NONE)


func select_mode(mode: MapOverlayRenderer.OverlayMode) -> void:
	if overlay_renderer:
		overlay_renderer.set_overlay_mode(mode)
	_update_legend(mode)
	update_badges(visible)


func refresh() -> void:
	if overlay_renderer and overlay_renderer.current_mode != MapOverlayRenderer.OverlayMode.NONE:
		overlay_renderer.refresh()
		update_badges(visible)


func update_badges(is_in_play_mode: bool) -> void:
	if _overlay_badges_root == null:
		return
	for child: Node in _overlay_badges_root.get_children():
		child.queue_free()

	if overlay_renderer == null or camera == null or not is_in_play_mode:
		return

	var badges := overlay_renderer.get_screen_badges(camera)
	for b: Dictionary in badges:
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("panel", UITheme.make_card_style(6, 8, 4))
		pill.position = (b["screen_pos"] as Vector2) + Vector2(-42.0, -34.0)
		_overlay_badges_root.add_child(pill)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 1)
		pill.add_child(vb)

		var title_lbl := UITheme.make_kicker_label(b["title"])
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(title_lbl)

		var sub_lbl := UITheme.make_value_label(b["subtitle"], false, 12)
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if b.get("overloaded", false):
			sub_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		vb.add_child(sub_lbl)


func _build_overlay_ui() -> void:
	_overlay_badges_root = Control.new()
	_overlay_badges_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_badges_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay_badges_root)

	_overlay_group = ButtonGroup.new()
	_overlay_group.allow_unpress = false

	_overlays_bar = PanelContainer.new()
	_overlays_bar.visible = false
	_overlays_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_overlays_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_overlays_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_overlays_bar.offset_right = -108
	_overlays_bar.offset_bottom = -96
	_overlays_bar.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 8, 8))
	add_child(_overlays_bar)

	var ov_hbox := HBoxContainer.new()
	ov_hbox.add_theme_constant_override("separation", 5)
	_overlays_bar.add_child(ov_hbox)

	var overlay_modes := [
		{ "label": "Off", "mode": MapOverlayRenderer.OverlayMode.NONE, "color": Color.TRANSPARENT },
		{ "label": "Zones", "mode": MapOverlayRenderer.OverlayMode.ZONES, "color": UITheme.PALETTE["zone_res"] },
		{ "label": "Power", "mode": MapOverlayRenderer.OverlayMode.POWER, "color": Color("#F2A922") },
		{ "label": "Water", "mode": MapOverlayRenderer.OverlayMode.WATER, "color": Color("#269CE8") },
		{ "label": "Services", "mode": MapOverlayRenderer.OverlayMode.SERVICES, "color": Color("#1B7A6E") },
		{ "label": "Pollution", "mode": MapOverlayRenderer.OverlayMode.POLLUTION, "color": Color("#A83232") },
		{ "label": "Land Value", "mode": MapOverlayRenderer.OverlayMode.LAND_VALUE, "color": Color("#3BA864") },
		{ "label": "Traffic", "mode": MapOverlayRenderer.OverlayMode.TRAFFIC, "color": UITheme.PALETTE["positive"] },
	]
	for entry: Dictionary in overlay_modes:
		var mode_val: MapOverlayRenderer.OverlayMode = entry["mode"]
		var btn := Button.new()
		btn.text = entry["label"]
		btn.toggle_mode = true
		btn.button_group = _overlay_group
		btn.custom_minimum_size = Vector2(58, 38)
		UITheme.apply_stone_button_style(btn, true, 6, entry["color"])
		btn.add_theme_font_size_override("font_size", 12)
		if mode_val == MapOverlayRenderer.OverlayMode.NONE:
			btn.button_pressed = true
			_overlay_off_btn = btn
		btn.toggled.connect(func(on: bool) -> void:
			if on:
				select_mode(mode_val)
		)
		ov_hbox.add_child(btn)

	_overlay_legend_panel = PanelContainer.new()
	_overlay_legend_panel.visible = false
	_overlay_legend_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_overlay_legend_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_overlay_legend_panel.offset_right = -16
	_overlay_legend_panel.offset_top = 188
	_overlay_legend_panel.add_theme_stylebox_override("panel", UITheme.make_card_style(8, 12, 8))
	add_child(_overlay_legend_panel)

	var leg_vbox := VBoxContainer.new()
	leg_vbox.add_theme_constant_override("separation", 5)
	_overlay_legend_panel.add_child(leg_vbox)

	_overlay_legend_title = UITheme.make_kicker_label("OVERLAY")
	leg_vbox.add_child(_overlay_legend_title)

	_overlay_legend_items = HBoxContainer.new()
	_overlay_legend_items.add_theme_constant_override("separation", 10)
	leg_vbox.add_child(_overlay_legend_items)


func _update_legend(mode: MapOverlayRenderer.OverlayMode) -> void:
	if _overlay_legend_panel == null:
		return
	if mode == MapOverlayRenderer.OverlayMode.NONE:
		_overlay_legend_panel.visible = false
		return

	for child: Node in _overlay_legend_items.get_children():
		child.queue_free()

	var swatches: Array[Dictionary] = []
	match mode:
		MapOverlayRenderer.OverlayMode.ZONES:
			_overlay_legend_title.text = "ZONES"
			swatches = [
				{ "label": "Res", "color": UITheme.PALETTE["zone_res"] },
				{ "label": "Com", "color": UITheme.PALETTE["zone_com"] },
				{ "label": "Ind", "color": UITheme.PALETTE["zone_ind"] },
				{ "label": "Farm", "color": UITheme.PALETTE["zone_farm"] },
				{ "label": "Park", "color": UITheme.PALETTE["zone_park"] },
			]
		MapOverlayRenderer.OverlayMode.POWER:
			_overlay_legend_title.text = "POWER GRID"
			swatches = [
				{ "label": "Powered", "color": Color("#F2A922") },
				{ "label": "Overloaded", "color": Color("#D64242") },
				{ "label": "Disconnected", "color": Color("#7A808A") },
			]
		MapOverlayRenderer.OverlayMode.WATER:
			_overlay_legend_title.text = "WATER NETWORK"
			swatches = [
				{ "label": "Supplied", "color": Color("#269CE8") },
				{ "label": "Overloaded", "color": Color("#E05A2B") },
				{ "label": "Disconnected", "color": Color("#7A808A") },
			]
		MapOverlayRenderer.OverlayMode.SERVICES:
			_overlay_legend_title.text = "CIVIC COVERAGE"
			swatches = [
				{ "label": "Partial", "color": Color("#74C7B8") },
				{ "label": "Full", "color": Color("#1B7A6E") },
				{ "label": "Uncovered", "color": Color("#7A808A") },
			]
		MapOverlayRenderer.OverlayMode.POLLUTION:
			_overlay_legend_title.text = "POLLUTION"
			swatches = [
				{ "label": "Moderate", "color": Color("#E8A838") },
				{ "label": "Heavy", "color": Color("#A83232") },
			]
		MapOverlayRenderer.OverlayMode.LAND_VALUE:
			_overlay_legend_title.text = "LAND VALUE"
			swatches = [
				{ "label": "Low", "color": Color("#C9B79C") },
				{ "label": "Medium", "color": Color("#3BA864") },
				{ "label": "High", "color": Color("#F0B929") },
			]
		MapOverlayRenderer.OverlayMode.TRAFFIC:
			_overlay_legend_title.text = "ROAD TRAFFIC"
			swatches = [
				{ "label": "Empty", "color": UITheme.PALETTE["text_muted"] },
				{ "label": "Flowing", "color": UITheme.PALETTE["positive"] },
				{ "label": "Heavy", "color": Color("#E8A838") },
				{ "label": "Congested", "color": UITheme.PALETTE["negative"] },
			]

	for sw: Dictionary in swatches:
		var item := HBoxContainer.new()
		item.alignment = BoxContainer.ALIGNMENT_CENTER
		item.add_theme_constant_override("separation", 5)
		_overlay_legend_items.add_child(item)

		var dot := ColorRect.new()
		dot.color = sw["color"]
		dot.custom_minimum_size = Vector2(10, 10)
		item.add_child(dot)

		var lbl := Label.new()
		lbl.text = sw["label"]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
		item.add_child(lbl)

	_overlay_legend_panel.visible = true

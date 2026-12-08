class_name RightToolbarUI
extends Control

signal alerts_pressed()
signal budget_pressed()
signal overlays_toggled(active: bool)

var camera_rig: MapCameraRig:
	set(value):
		if camera_rig != null and camera_rig.view_mode_changed.is_connected(_on_camera_view_mode_changed):
			camera_rig.view_mode_changed.disconnect(_on_camera_view_mode_changed)
		camera_rig = value
		if camera_rig != null and not camera_rig.view_mode_changed.is_connected(_on_camera_view_mode_changed):
			camera_rig.view_mode_changed.connect(_on_camera_view_mode_changed)
		sync_camera_view_toggle()

var _right_toolbar: PanelContainer
var _alerts_btn: Button
var _alert_badge: PanelContainer
var _alert_badge_lbl: Label
var _budget_btn: Button
var _center_map_btn: Button
var _iso_view_btn: Button
var _overlays_toggle_btn: Button
var _zoom_out_btn: Button
var _zoom_in_btn: Button
var _rotate_left_btn: Button
var _rotate_right_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_toolbar()
	sync_camera_view_toggle()


func set_toolbar_visible(is_visible: bool) -> void:
	visible = is_visible
	if not is_visible:
		reset_overlays_toggle()
	sync_camera_view_toggle()


func reset_overlays_toggle() -> void:
	UITheme.set_tile_pressed_visual(_overlays_toggle_btn, false)


func sync_camera_view_toggle() -> void:
	var is_iso := camera_rig != null and camera_rig.is_isometric()
	UITheme.set_tile_pressed_visual(_iso_view_btn, is_iso)


func _on_camera_view_mode_changed(is_isometric: bool) -> void:
	UITheme.set_tile_pressed_visual(_iso_view_btn, is_isometric)


func set_alert_count(critical_count: int) -> void:
	if _alert_badge == null or _alert_badge_lbl == null:
		return
	_alert_badge.visible = critical_count > 0
	_alert_badge_lbl.text = str(mini(critical_count, 99))


func _build_toolbar() -> void:
	_right_toolbar = PanelContainer.new()
	_right_toolbar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_right_toolbar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_right_toolbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_right_toolbar.offset_right = -16
	_right_toolbar.offset_bottom = -16
	_right_toolbar.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 8, 10))
	add_child(_right_toolbar)

	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 6)
	_right_toolbar.add_child(right_vbox)

	var tile_sz := Vector2(68.0, 58.0)

	_alerts_btn = UITheme.make_action_tile_button(
		"Alerts",
		"alerts",
		right_vbox,
		func() -> void: alerts_pressed.emit(),
		tile_sz
	)
	_alerts_btn.tooltip_text = "City Alerts & Messages"

	_alert_badge = PanelContainer.new()
	_alert_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_badge.visible = false
	_alert_badge.anchor_left = 1.0
	_alert_badge.anchor_right = 1.0
	_alert_badge.anchor_top = 0.0
	_alert_badge.anchor_bottom = 0.0
	_alert_badge.offset_left = -22.0
	_alert_badge.offset_right = -4.0
	_alert_badge.offset_top = 4.0
	_alert_badge.offset_bottom = 20.0
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = UITheme.PALETTE["negative"]
	bsb.set_corner_radius_all(8)
	_alert_badge.add_theme_stylebox_override("panel", bsb)
	_alerts_btn.add_child(_alert_badge)

	_alert_badge_lbl = Label.new()
	_alert_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert_badge_lbl.add_theme_font_size_override("font_size", 10)
	_alert_badge_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
	_alert_badge.add_child(_alert_badge_lbl)

	_budget_btn = UITheme.make_action_tile_button(
		"Budget",
		"budget",
		right_vbox,
		func() -> void: budget_pressed.emit(),
		tile_sz
	)
	_budget_btn.tooltip_text = "Economy & Tax Budget"

	right_vbox.add_child(UITheme.make_h_divider())

	_center_map_btn = UITheme.make_action_tile_button(
		"Center",
		"center_map",
		right_vbox,
		func() -> void:
			if camera_rig:
				camera_rig.center_camera(true, true)
	,
		tile_sz
	)
	_center_map_btn.tooltip_text = "Center Camera on Map"

	var view_group := ButtonGroup.new()
	view_group.allow_unpress = true
	_iso_view_btn = UITheme.make_tool_button(
		"Iso View",
		"iso_view",
		right_vbox,
		func(on: bool) -> void:
			if camera_rig:
				camera_rig.set_view_mode(
					MapCameraRig.ViewMode.ISOMETRIC if on else MapCameraRig.ViewMode.TOP_DOWN,
					true
				)
	,
		view_group,
		tile_sz
	)
	_iso_view_btn.tooltip_text = "Toggle Isometric / Top-Down Camera View"

	var independent_group := ButtonGroup.new()
	independent_group.allow_unpress = true
	_overlays_toggle_btn = UITheme.make_tool_button(
		"Overlays",
		"overlays",
		right_vbox,
		func(on: bool) -> void: overlays_toggled.emit(on),
		independent_group,
		tile_sz
	)
	_overlays_toggle_btn.tooltip_text = "Toggle Data Map Overlays"

	right_vbox.add_child(UITheme.make_h_divider())

	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 4)
	right_vbox.add_child(zoom_row)

	_zoom_out_btn = UITheme.make_compact_zoom_button("−", "zoom_out", zoom_row, func() -> void:
		if camera_rig:
			camera_rig.zoom_out()
	)
	_zoom_out_btn.tooltip_text = "Zoom Out"

	_zoom_in_btn = UITheme.make_compact_zoom_button("+", "zoom_in", zoom_row, func() -> void:
		if camera_rig:
			camera_rig.zoom_in()
	)
	_zoom_in_btn.tooltip_text = "Zoom In"

	var rotate_row := HBoxContainer.new()
	rotate_row.add_theme_constant_override("separation", 4)
	right_vbox.add_child(rotate_row)

	_rotate_left_btn = UITheme.make_compact_zoom_button("↺", "rotate_left", rotate_row, func() -> void:
		if camera_rig:
			camera_rig.rotate_left()
	)
	_rotate_left_btn.tooltip_text = "Rotate Camera Left (Q)"

	_rotate_right_btn = UITheme.make_compact_zoom_button("↻", "rotate_right", rotate_row, func() -> void:
		if camera_rig:
			camera_rig.rotate_right()
	)
	_rotate_right_btn.tooltip_text = "Rotate Camera Right (E)"

class_name TopHudUI
extends Control

signal home_requested()
signal save_requested(force_new_slot: bool)

var economy_manager: EconomyManager

var _top_hud: PanelContainer
var _hud_city_label: Label
var _funds_label: Label
var _cashflow_label: Label
var _pop_jobs_label: Label
var _health_label: Label
var _edu_label: Label
var _month_label: Label
var _rci_bars: Dictionary = {}
var _speed_buttons: Dictionary = {}
var _sandbox_instant_divider: VSeparator
var _sandbox_instant_margin: MarginContainer
var _instant_build_btn: Button

var _top_actions_hud: PanelContainer
var _top_menu_btn: Button
var _top_menu_bar: PanelContainer
var _home_btn: Button
var _save_btn: Button
var _save_new_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_economy_bar()
	_build_top_right_menu()


func set_hud_visible(is_visible: bool) -> void:
	visible = is_visible
	if not is_visible:
		close_menu()


func set_city_name(city_name: String) -> void:
	if _hud_city_label:
		_hud_city_label.text = city_name


func close_menu() -> void:
	if _top_menu_bar:
		_top_menu_bar.visible = false
	UITheme.set_tile_pressed_visual(_top_menu_btn, false)


func flash_save_feedback(force_new_slot: bool) -> void:
	var btn := _save_new_btn if force_new_slot else _save_btn
	var orig_text := "Save Copy" if force_new_slot else "Save"
	if btn == null:
		return
	var lbl := btn.get_meta(&"tile_label", null) as Label
	if lbl != null:
		lbl.text = "Saved!"
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			if is_instance_valid(lbl):
				lbl.text = orig_text
		)


func sync_difficulty_controls() -> void:
	var is_sb := economy_manager != null and economy_manager.is_sandbox()
	if _sandbox_instant_divider:
		_sandbox_instant_divider.visible = is_sb
	if _sandbox_instant_margin:
		_sandbox_instant_margin.visible = is_sb
	if _instant_build_btn and economy_manager != null:
		_instant_build_btn.set_pressed_no_signal(economy_manager.is_instant_build_active())


func update_funds(new_funds: int) -> void:
	if _funds_label == null:
		return
	if economy_manager != null and economy_manager.is_sandbox():
		_funds_label.text = "∞"
		_funds_label.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
		return

	_funds_label.text = "$%s" % UITheme.format_int(new_funds)
	_funds_label.add_theme_color_override(
		"font_color",
		UITheme.PALETTE["negative_on_dark"] if new_funds < 0 else UITheme.PALETTE["text_on_dark"]
	)


func update_speed(new_speed: EconomyManager.SimSpeed) -> void:
	if _speed_buttons.has(new_speed):
		var btn: Button = _speed_buttons[new_speed]
		btn.button_pressed = true


func refresh_all() -> void:
	if economy_manager == null:
		return

	update_funds(economy_manager.funds)

	if _cashflow_label:
		if economy_manager.is_sandbox():
			_cashflow_label.text = "Sandbox"
			_cashflow_label.add_theme_color_override("font_color", UITheme.PALETTE["diff_sandbox_text"])
		else:
			var net := economy_manager.net_cashflow
			var sign_str := "+" if net >= 0 else "-"
			_cashflow_label.text = "%s$%s/mo" % [sign_str, UITheme.format_int(absi(net))]
			_cashflow_label.add_theme_color_override(
				"font_color",
				UITheme.PALETTE["positive"] if net >= 0 else UITheme.PALETTE["negative"]
			)

	if _pop_jobs_label:
		_pop_jobs_label.text = "Pop: %s  |  Jobs: %s" % [
			UITheme.format_int(economy_manager.population),
			UITheme.format_int(economy_manager.total_jobs)
		]

	_refresh_civic_badges()

	if _month_label:
		_month_label.text = UITheme.format_month_year(economy_manager.month_count)

	if _rci_bars.has("R"):
		_rci_bars["R"].value = economy_manager.demand_res
	if _rci_bars.has("C"):
		_rci_bars["C"].value = economy_manager.demand_com
	if _rci_bars.has("I"):
		_rci_bars["I"].value = economy_manager.demand_ind


func _refresh_civic_badges() -> void:
	if economy_manager == null:
		return

	if _health_label:
		var h_pct := int(round(economy_manager.health_rating))
		var h_delta := economy_manager.health_trend_delta
		var h_arrow := "▲" if h_delta > 0.05 else ("▼" if h_delta < -0.05 else "")
		_health_label.text = "♥ %d%%%s" % [h_pct, h_arrow]
		var h_col := UITheme.PALETTE["text_primary"]
		if h_pct < 40:
			h_col = UITheme.PALETTE["negative"]
		elif h_pct >= 65:
			h_col = UITheme.PALETTE["positive"]
		_health_label.add_theme_color_override("font_color", h_col)

	if _edu_label:
		var e_pct := int(round(economy_manager.education_rating))
		var e_delta := economy_manager.education_trend_delta
		var e_arrow := "▲" if e_delta > 0.05 else ("▼" if e_delta < -0.05 else "")
		_edu_label.text = "Edu %d%%%s" % [e_pct, e_arrow]
		var e_col := UITheme.PALETTE["text_primary"]
		if e_pct < 35:
			e_col = Color("#D97706")
		elif e_pct >= 65:
			e_col = Color("#7C3AED")
		_edu_label.add_theme_color_override("font_color", e_col)


func _build_economy_bar() -> void:
	_top_hud = PanelContainer.new()
	_top_hud.position = Vector2(16, 16)
	_top_hud.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_top_hud.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 0, 0))
	add_child(_top_hud)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 0)
	_top_hud.add_child(hbox)

	var balance_cap := PanelContainer.new()
	balance_cap.add_theme_stylebox_override("panel", UITheme.make_dark_cap_style(10))
	hbox.add_child(balance_cap)

	var balance_vbox := VBoxContainer.new()
	balance_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	balance_vbox.add_theme_constant_override("separation", 2)
	balance_cap.add_child(balance_vbox)

	_hud_city_label = UITheme.make_kicker_label("New City", true)
	balance_vbox.add_child(_hud_city_label)

	_funds_label = UITheme.make_value_label("$15,000", true, 17)
	balance_vbox.add_child(_funds_label)

	var cash_box := UITheme.make_hud_compartment(hbox, 16)
	cash_box.add_child(UITheme.make_kicker_label("CASHFLOW"))
	_cashflow_label = UITheme.make_value_label("+$0/mo", false, 15)
	_cashflow_label.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
	cash_box.add_child(_cashflow_label)

	hbox.add_child(UITheme.make_v_divider())

	var pop_box := UITheme.make_hud_compartment(hbox, 16)
	pop_box.add_child(UITheme.make_kicker_label("CITIZENS"))
	_pop_jobs_label = UITheme.make_value_label("Pop: 0  |  Jobs: 0", false, 15)
	pop_box.add_child(_pop_jobs_label)

	hbox.add_child(UITheme.make_v_divider())

	var civic_box := UITheme.make_hud_compartment(hbox, 14)
	civic_box.add_child(UITheme.make_kicker_label("CIVIC"))
	var civic_row := HBoxContainer.new()
	civic_row.add_theme_constant_override("separation", 10)
	civic_box.add_child(civic_row)

	_health_label = UITheme.make_value_label("♥ 50%", false, 14)
	_health_label.tooltip_text = "City Health Rating (affects worker productivity & residential demand)"
	civic_row.add_child(_health_label)

	_edu_label = UITheme.make_value_label("Edu 35%", false, 14)
	_edu_label.tooltip_text = "City Education Rating (unlocks taller commercial merges, higher tax yield & cleaner industry)"
	civic_row.add_child(_edu_label)

	hbox.add_child(UITheme.make_v_divider())

	var demand_box := UITheme.make_hud_compartment(hbox, 16)
	demand_box.add_child(UITheme.make_kicker_label("DEMAND"))

	var rci_box := HBoxContainer.new()
	rci_box.add_theme_constant_override("separation", 10)
	demand_box.add_child(rci_box)

	_add_rci_meter("R", UITheme.PALETTE["zone_res"], rci_box)
	_add_rci_meter("C", UITheme.PALETTE["zone_com"], rci_box)
	_add_rci_meter("I", UITheme.PALETTE["zone_ind"], rci_box)

	hbox.add_child(UITheme.make_v_divider())

	var date_box := UITheme.make_hud_compartment(hbox, 16, 116.0)
	date_box.add_child(UITheme.make_kicker_label("DATE"))
	_month_label = UITheme.make_value_label(UITheme.format_month_year(0), false, 15)
	date_box.add_child(_month_label)

	hbox.add_child(UITheme.make_v_divider())

	var speed_margin := MarginContainer.new()
	speed_margin.add_theme_constant_override("margin_left", 14)
	speed_margin.add_theme_constant_override("margin_right", 14)
	speed_margin.add_theme_constant_override("margin_top", 8)
	speed_margin.add_theme_constant_override("margin_bottom", 8)
	hbox.add_child(speed_margin)

	var speed_box := HBoxContainer.new()
	speed_box.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_box.add_theme_constant_override("separation", 6)
	speed_margin.add_child(speed_box)

	var speed_group := ButtonGroup.new()
	var speeds := [
		{ "label": "||", "speed": EconomyManager.SimSpeed.PAUSED },
		{ "label": "1x", "speed": EconomyManager.SimSpeed.NORMAL },
		{ "label": "2x", "speed": EconomyManager.SimSpeed.FAST },
	]
	for entry: Dictionary in speeds:
		var spd: EconomyManager.SimSpeed = entry["speed"]
		var btn := Button.new()
		btn.text = entry["label"]
		btn.toggle_mode = true
		btn.button_group = speed_group
		btn.custom_minimum_size = Vector2(36, 34)
		UITheme.apply_stone_button_style(btn, true, 6)
		btn.pressed.connect(func() -> void:
			if economy_manager:
				economy_manager.set_sim_speed(spd)
		)
		speed_box.add_child(btn)
		_speed_buttons[spd] = btn

	_sandbox_instant_divider = UITheme.make_v_divider()
	_sandbox_instant_divider.visible = false
	hbox.add_child(_sandbox_instant_divider)

	_sandbox_instant_margin = MarginContainer.new()
	_sandbox_instant_margin.visible = false
	_sandbox_instant_margin.add_theme_constant_override("margin_left", 12)
	_sandbox_instant_margin.add_theme_constant_override("margin_right", 14)
	_sandbox_instant_margin.add_theme_constant_override("margin_top", 8)
	_sandbox_instant_margin.add_theme_constant_override("margin_bottom", 8)
	hbox.add_child(_sandbox_instant_margin)

	_instant_build_btn = Button.new()
	_instant_build_btn.text = "Instant Build"
	_instant_build_btn.toggle_mode = true
	_instant_build_btn.custom_minimum_size = Vector2(96, 34)
	_instant_build_btn.tooltip_text = "Develop all powered & watered zones immediately"
	UITheme.apply_stone_button_style(_instant_build_btn, true, 6, UITheme.PALETTE["diff_sandbox_border"])
	_instant_build_btn.add_theme_font_size_override("font_size", 12)
	_instant_build_btn.toggled.connect(func(on: bool) -> void:
		if economy_manager:
			economy_manager.set_sandbox_instant_build(on)
	)
	_sandbox_instant_margin.add_child(_instant_build_btn)


func _build_top_right_menu() -> void:
	_top_actions_hud = PanelContainer.new()
	_top_actions_hud.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_top_actions_hud.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_top_actions_hud.offset_right = -16
	_top_actions_hud.offset_top = 16
	_top_actions_hud.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 8, 8))
	add_child(_top_actions_hud)

	var menu_group := ButtonGroup.new()
	menu_group.allow_unpress = true
	_top_menu_btn = UITheme.make_tool_button(
		"Menu",
		"menu",
		_top_actions_hud,
		func(on: bool) -> void:
			if _top_menu_bar:
				_top_menu_bar.visible = on
	,
		menu_group,
		Vector2(72.0, 62.0)
	)
	_top_menu_btn.tooltip_text = "City Menu (Home, Save, Save Copy)"

	_top_menu_bar = PanelContainer.new()
	_top_menu_bar.visible = false
	_top_menu_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_top_menu_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_top_menu_bar.offset_right = -16
	_top_menu_bar.offset_top = 102
	_top_menu_bar.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 8, 8))
	add_child(_top_menu_bar)

	var menu_hbox := HBoxContainer.new()
	menu_hbox.add_theme_constant_override("separation", 6)
	_top_menu_bar.add_child(menu_hbox)

	var sub_tile_sz := Vector2(74.0, 60.0)

	_home_btn = UITheme.make_action_tile_button(
		"Home",
		"home",
		menu_hbox,
		func() -> void: home_requested.emit(),
		sub_tile_sz
	)
	_home_btn.tooltip_text = "Return to Main Menu"

	menu_hbox.add_child(UITheme.make_v_divider())

	_save_btn = UITheme.make_action_tile_button(
		"Save",
		"save",
		menu_hbox,
		func() -> void: save_requested.emit(false),
		sub_tile_sz
	)
	_save_btn.tooltip_text = "Save Current City"

	_save_new_btn = UITheme.make_action_tile_button(
		"Save Copy",
		"save_copy",
		menu_hbox,
		func() -> void: save_requested.emit(true),
		sub_tile_sz
	)
	_save_new_btn.tooltip_text = "Save as a New Copy"


func _add_rci_meter(letter: String, tint: Color, parent: Control) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = letter
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", tint)
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = -1.0
	bar.max_value = 1.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(42, 10)

	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = UITheme.PALETTE["surface_recessed"]
	bg_sb.set_corner_radius_all(3)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = tint
	fill_sb.set_corner_radius_all(3)

	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	row.add_child(bar)

	_rci_bars[letter] = bar

class_name SetupMenuUI
extends Control

signal play_requested(city_name: String, difficulty: EconomyManager.Difficulty)
signal map_size_changed(preset: MapGenerator.MapSize)
signal terrain_toggled(include_river: bool, include_coast: bool, spawn_lake: bool)
signal regenerate_requested(seed_text: String, include_river: bool, include_coast: bool, spawn_lake: bool)
signal load_slot_requested(slot_id: String)

const GAME_TITLE := "Parcel & Path"

var save_manager: SaveManager

var _title_card: PanelContainer
var _panel: PanelContainer
var _city_name_input: LineEdit
var _seed_input: LineEdit
var _selected_difficulty: EconomyManager.Difficulty = EconomyManager.Difficulty.CASUAL
var _difficulty_buttons: Dictionary = {}
var _difficulty_desc_label: Label
var _selected_map_size: MapGenerator.MapSize = MapGenerator.MapSize.MEDIUM
var _map_size_buttons: Dictionary = {}
var _river_toggle: CheckBox
var _coast_toggle: CheckBox
var _lake_toggle: CheckBox
var _regen_button: Button
var _play_button: Button

var _saves_panel: PanelContainer
var _saves_header_btn: Button
var _saves_toggle_icon: Label
var _saves_body_margin: MarginContainer
var _saves_list_vbox: VBoxContainer
var _saves_expanded: bool = true
var _pending_delete_slot: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_title_banner()
	_build_setup_card()
	_build_saves_browser()


func set_menu_visible(is_visible: bool) -> void:
	visible = is_visible
	if is_visible:
		_pending_delete_slot = ""
		rebuild_saves_list()


func get_terrain_options() -> Dictionary:
	return {
		"map_size_preset": _selected_map_size,
		"include_river": _river_toggle.button_pressed if _river_toggle else true,
		"include_coast": _coast_toggle.button_pressed if _coast_toggle else true,
		"spawn_lake": _lake_toggle.button_pressed if _lake_toggle else true,
	}


func update_seed_display(seed_val: int) -> void:
	if _seed_input:
		_seed_input.text = str(seed_val)


func sync_from_loaded_city(
	city_name: String,
	difficulty: EconomyManager.Difficulty,
	seed_val: int,
	include_river: bool,
	include_coast: bool,
	spawn_lake: bool,
	map_size_preset: MapGenerator.MapSize = MapGenerator.MapSize.SMALL
) -> void:
	if _city_name_input:
		_city_name_input.text = city_name
	_select_difficulty(difficulty)
	_select_map_size(map_size_preset, false)
	if _river_toggle:
		_river_toggle.set_pressed_no_signal(include_river)
	if _coast_toggle:
		_coast_toggle.set_pressed_no_signal(include_coast)
	if _lake_toggle:
		_lake_toggle.set_pressed_no_signal(spawn_lake)
	update_seed_display(seed_val)


func rebuild_saves_list() -> void:
	if _saves_list_vbox == null:
		return

	for child: Node in _saves_list_vbox.get_children():
		child.queue_free()

	if save_manager == null:
		return

	var saves := save_manager.get_save_list()
	if saves.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No saved cities yet."
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
		_saves_list_vbox.add_child(empty_lbl)
		return

	for meta: Dictionary in saves:
		var slot_id: String = meta["slot_id"]
		var city_name: String = meta.get("city_name", slot_id)
		var mo := int(meta.get("month", 1))
		var pop := int(meta.get("population", 0))
		var funds := int(meta.get("funds", 0))
		var diff_val := int(meta.get("difficulty", int(EconomyManager.Difficulty.CASUAL)))
		var funds_str := "∞" if diff_val == int(EconomyManager.Difficulty.SANDBOX) else "$%s" % UITheme.format_int(funds)

		var slot_card := PanelContainer.new()
		slot_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 10, 8))
		_saves_list_vbox.add_child(slot_card)

		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		slot_card.add_child(row)

		var info_vbox := VBoxContainer.new()
		info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vbox.add_theme_constant_override("separation", 3)
		row.add_child(info_vbox)

		var title_row := HBoxContainer.new()
		title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		title_row.add_theme_constant_override("separation", 6)
		info_vbox.add_child(title_row)

		title_row.add_child(UITheme.make_value_label(city_name, false, 14))
		title_row.add_child(UITheme.make_difficulty_badge(diff_val))

		var stats_lbl := Label.new()
		stats_lbl.text = "%s  ·  Pop %s  ·  %s" % [
			UITheme.format_month_year(mo),
			UITheme.format_int(pop),
			funds_str
		]
		stats_lbl.add_theme_font_size_override("font_size", 11)
		stats_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
		info_vbox.add_child(stats_lbl)

		var load_btn := Button.new()
		load_btn.text = "Load"
		load_btn.custom_minimum_size = Vector2(60, 32)
		UITheme.apply_primary_dark_button_style(load_btn, 6)
		load_btn.pressed.connect(func() -> void:
			_pending_delete_slot = ""
			load_slot_requested.emit(slot_id)
		)
		row.add_child(load_btn)

		var del_btn := Button.new()
		del_btn.text = "Sure?" if _pending_delete_slot == slot_id else "✕"
		del_btn.custom_minimum_size = Vector2(54 if _pending_delete_slot == slot_id else 32, 32)
		UITheme.apply_danger_button_style(del_btn, 6)
		del_btn.pressed.connect(func() -> void:
			if _pending_delete_slot == slot_id:
				_pending_delete_slot = ""
				save_manager.delete_save(slot_id)
			else:
				_pending_delete_slot = slot_id
				rebuild_saves_list()
		)
		row.add_child(del_btn)


func _build_title_banner() -> void:
	_title_card = PanelContainer.new()
	_title_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_title_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_title_card.offset_right = -16
	_title_card.offset_top = 16
	_title_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_card.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 16, 10))
	add_child(_title_card)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	_title_card.add_child(vbox)

	var title_lbl := UITheme.make_value_label(GAME_TITLE, false, 18)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_lbl)

	var sub_lbl := UITheme.make_kicker_label("No grid. Pure city.")
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sub_lbl)


func _build_setup_card() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 16)
	_panel.custom_minimum_size = Vector2(272, 0)
	_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_panel.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 0, 0))
	add_child(_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 0)
	_panel.add_child(outer_vbox)

	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.make_dark_header_style(10, 14, 9))
	outer_vbox.add_child(header)

	var title := Label.new()
	title.text = "New City Map"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
	header.add_child(title)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	outer_vbox.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var name_group := VBoxContainer.new()
	name_group.add_theme_constant_override("separation", 4)
	vbox.add_child(name_group)
	name_group.add_child(UITheme.make_kicker_label("CITY NAME"))

	_city_name_input = LineEdit.new()
	_city_name_input.text = "New City"
	_city_name_input.placeholder_text = "City Name"
	UITheme.apply_line_edit_style(_city_name_input, 6)
	name_group.add_child(_city_name_input)

	var diff_group := VBoxContainer.new()
	diff_group.add_theme_constant_override("separation", 5)
	vbox.add_child(diff_group)
	diff_group.add_child(UITheme.make_kicker_label("DIFFICULTY"))

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	diff_group.add_child(diff_row)

	var diff_btn_group := ButtonGroup.new()
	var diff_entries := [
		{ "label": "Sandbox", "diff": EconomyManager.Difficulty.SANDBOX, "accent": UITheme.PALETTE["diff_sandbox_border"] },
		{ "label": "Casual", "diff": EconomyManager.Difficulty.CASUAL, "accent": UITheme.PALETTE["diff_casual_border"] },
		{ "label": "Expert", "diff": EconomyManager.Difficulty.EXPERT, "accent": UITheme.PALETTE["diff_expert_border"] },
	]
	for entry: Dictionary in diff_entries:
		var d_val: EconomyManager.Difficulty = entry["diff"]
		var d_btn := Button.new()
		d_btn.text = entry["label"]
		d_btn.toggle_mode = true
		d_btn.button_group = diff_btn_group
		d_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_btn.custom_minimum_size = Vector2(0, 32)
		UITheme.apply_stone_button_style(d_btn, true, 6, entry["accent"])
		d_btn.add_theme_font_size_override("font_size", 12)
		d_btn.pressed.connect(func() -> void: _select_difficulty(d_val))
		diff_row.add_child(d_btn)
		_difficulty_buttons[d_val] = d_btn

	_difficulty_desc_label = Label.new()
	_difficulty_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_difficulty_desc_label.add_theme_font_size_override("font_size", 11)
	_difficulty_desc_label.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	diff_group.add_child(_difficulty_desc_label)

	_select_difficulty(EconomyManager.Difficulty.CASUAL)

	vbox.add_child(UITheme.make_h_divider())

	var seed_group := VBoxContainer.new()
	seed_group.add_theme_constant_override("separation", 4)
	vbox.add_child(seed_group)
	seed_group.add_child(UITheme.make_kicker_label("MAP SEED"))

	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = "Random"
	UITheme.apply_line_edit_style(_seed_input, 6)
	_seed_input.text_submitted.connect(func(_txt: String) -> void: _emit_regenerate())
	seed_group.add_child(_seed_input)

	var size_group := VBoxContainer.new()
	size_group.add_theme_constant_override("separation", 5)
	vbox.add_child(size_group)
	size_group.add_child(UITheme.make_kicker_label("MAP SIZE"))

	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 6)
	size_group.add_child(size_row)

	var size_btn_group := ButtonGroup.new()
	var size_entries := [
		{ "label": "Small", "preset": MapGenerator.MapSize.SMALL },
		{ "label": "Medium", "preset": MapGenerator.MapSize.MEDIUM },
		{ "label": "Large", "preset": MapGenerator.MapSize.LARGE },
	]
	for entry: Dictionary in size_entries:
		var p_val: MapGenerator.MapSize = entry["preset"]
		var s_btn := Button.new()
		s_btn.text = entry["label"]
		s_btn.toggle_mode = true
		s_btn.button_group = size_btn_group
		s_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_btn.custom_minimum_size = Vector2(0, 30)
		UITheme.apply_stone_button_style(s_btn, true, 6)
		s_btn.add_theme_font_size_override("font_size", 12)
		s_btn.pressed.connect(func() -> void: _select_map_size(p_val, true))
		size_row.add_child(s_btn)
		_map_size_buttons[p_val] = s_btn

	_select_map_size(MapGenerator.MapSize.MEDIUM, false)

	var terrain_group := VBoxContainer.new()
	terrain_group.add_theme_constant_override("separation", 6)
	vbox.add_child(terrain_group)
	terrain_group.add_child(UITheme.make_kicker_label("TERRAIN FEATURES"))

	_river_toggle = CheckBox.new()
	_river_toggle.text = "Include River"
	_river_toggle.button_pressed = true
	UITheme.apply_checkbox_style(_river_toggle, 6)
	_river_toggle.toggled.connect(_on_terrain_option_toggled)
	terrain_group.add_child(_river_toggle)

	_coast_toggle = CheckBox.new()
	_coast_toggle.text = "Include Coast"
	_coast_toggle.button_pressed = true
	UITheme.apply_checkbox_style(_coast_toggle, 6)
	_coast_toggle.toggled.connect(_on_terrain_option_toggled)
	terrain_group.add_child(_coast_toggle)

	_lake_toggle = CheckBox.new()
	_lake_toggle.text = "Include Lake"
	_lake_toggle.button_pressed = true
	UITheme.apply_checkbox_style(_lake_toggle, 6)
	_lake_toggle.toggled.connect(_on_terrain_option_toggled)
	terrain_group.add_child(_lake_toggle)

	vbox.add_child(UITheme.make_h_divider())

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)

	_regen_button = Button.new()
	_regen_button.text = "Regenerate"
	_regen_button.custom_minimum_size = Vector2(104, 36)
	UITheme.apply_stone_button_style(_regen_button, false, 6)
	_regen_button.pressed.connect(_emit_regenerate)
	btn_row.add_child(_regen_button)

	_play_button = Button.new()
	_play_button.text = "Play"
	_play_button.custom_minimum_size = Vector2(104, 36)
	_play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_primary_dark_button_style(_play_button, 6)
	_play_button.pressed.connect(func() -> void:
		var chosen_name := _city_name_input.text.strip_edges() if _city_name_input else "New City"
		play_requested.emit(chosen_name, _selected_difficulty)
	)
	btn_row.add_child(_play_button)


func _select_difficulty(diff: EconomyManager.Difficulty) -> void:
	_selected_difficulty = diff
	if _difficulty_buttons.has(diff):
		var btn: Button = _difficulty_buttons[diff]
		btn.set_pressed_no_signal(true)

	if _difficulty_desc_label:
		match diff:
			EconomyManager.Difficulty.SANDBOX:
				_difficulty_desc_label.text = "Unlimited funds, natural RCI & utility simulation, plus optional Instant Build."
			EconomyManager.Difficulty.CASUAL:
				_difficulty_desc_label.text = "$22,000 start, balanced upkeep, and standard citizen & traffic tolerances."
			EconomyManager.Difficulty.EXPERT:
				_difficulty_desc_label.text = "$12,500 start, +30% upkeep, 25% refunds, debt lock, and civic-gated density."


func _select_map_size(preset: MapGenerator.MapSize, emit_change: bool) -> void:
	var changed := _selected_map_size != preset
	_selected_map_size = preset
	if _map_size_buttons.has(preset):
		var btn: Button = _map_size_buttons[preset]
		btn.set_pressed_no_signal(true)
	if emit_change and changed:
		map_size_changed.emit(preset)


func _on_terrain_option_toggled(_on: bool) -> void:
	terrain_toggled.emit(
		_river_toggle.button_pressed,
		_coast_toggle.button_pressed,
		_lake_toggle.button_pressed
	)


func _emit_regenerate() -> void:
	regenerate_requested.emit(
		_seed_input.text.strip_edges() if _seed_input else "",
		_river_toggle.button_pressed,
		_coast_toggle.button_pressed,
		_lake_toggle.button_pressed
	)


func _build_saves_browser() -> void:
	_saves_panel = PanelContainer.new()
	_saves_panel.position = Vector2(302, 16)
	_saves_panel.custom_minimum_size = Vector2(348, 0)
	_saves_panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_saves_panel.add_theme_stylebox_override("panel", UITheme.make_card_style(10, 0, 0))
	add_child(_saves_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 0)
	_saves_panel.add_child(outer_vbox)

	_saves_header_btn = Button.new()
	_saves_header_btn.text = ""
	_saves_header_btn.custom_minimum_size = Vector2(0, 36)
	_saves_header_btn.tooltip_text = "Click to expand or collapse Saved Cities"
	UITheme.apply_dark_header_button_style(_saves_header_btn, false, 10)
	_saves_header_btn.pressed.connect(func() -> void:
		_set_saves_browser_expanded(not _saves_expanded)
	)
	outer_vbox.add_child(_saves_header_btn)

	var header_hbox := HBoxContainer.new()
	header_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	header_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_saves_header_btn.add_child(header_hbox)

	var pad_left := Control.new()
	pad_left.custom_minimum_size.x = 14
	pad_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_hbox.add_child(pad_left)

	var header_lbl := Label.new()
	header_lbl.text = "Saved Cities"
	header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_lbl.add_theme_font_size_override("font_size", 14)
	header_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
	header_hbox.add_child(header_lbl)

	_saves_toggle_icon = Label.new()
	_saves_toggle_icon.text = "▾"
	_saves_toggle_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_saves_toggle_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_saves_toggle_icon.add_theme_font_size_override("font_size", 13)
	_saves_toggle_icon.add_theme_color_override("font_color", UITheme.PALETTE["text_muted_on_dark"])
	header_hbox.add_child(_saves_toggle_icon)

	var pad_right := Control.new()
	pad_right.custom_minimum_size.x = 14
	pad_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_hbox.add_child(pad_right)

	_saves_body_margin = MarginContainer.new()
	_saves_body_margin.add_theme_constant_override("margin_left", 14)
	_saves_body_margin.add_theme_constant_override("margin_right", 14)
	_saves_body_margin.add_theme_constant_override("margin_top", 12)
	_saves_body_margin.add_theme_constant_override("margin_bottom", 14)
	outer_vbox.add_child(_saves_body_margin)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 260)
	UITheme.apply_scroll_style(scroll)
	_saves_body_margin.add_child(scroll)

	_saves_list_vbox = VBoxContainer.new()
	_saves_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_saves_list_vbox)


func _set_saves_browser_expanded(expanded: bool) -> void:
	_saves_expanded = expanded
	if _saves_body_margin:
		_saves_body_margin.visible = expanded
	if _saves_toggle_icon:
		_saves_toggle_icon.text = "▾" if expanded else "▸"
	if _saves_header_btn:
		UITheme.apply_dark_header_button_style(_saves_header_btn, not expanded, 10)

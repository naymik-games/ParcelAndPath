class_name UITheme
extends RefCounted

const PALETTE := {
	"surface_cream": Color("#FDFCF9"),
	"surface_stone": Color("#F3F0EA"),
	"surface_stone_hover": Color("#EAE5DC"),
	"surface_recessed": Color("#E8E3D9"),
	"surface_dark": Color("#252629"),
	"surface_dark_hover": Color("#34363A"),
	"border_subtle": Color("#E2DDD3"),
	"divider": Color("#E5E1D8"),
	"shadow": Color(0.0, 0.0, 0.0, 0.09),
	"text_primary": Color("#252629"),
	"text_muted": Color("#8C857B"),
	"text_on_dark": Color("#FFFFFF"),
	"text_muted_on_dark": Color("#9FA3A9"),
	"positive": Color("#279653"),
	"negative": Color("#D64242"),
	"negative_bg": Color("#FBEAEA"),
	"negative_bg_hover": Color("#F6D8D8"),
	"negative_border": Color("#E8B4B4"),
	"negative_on_dark": Color("#FF7A7A"),
	"zone_res": Color("#22C55E"),
	"zone_com": Color("#2B7FFF"),
	"zone_ind": Color("#FACC15"),
	"zone_farm": Color("#EA580C"),
	"zone_park": Color("#14B8A6"),
	"diff_sandbox_bg": Color("#E3F2FD"),
	"diff_sandbox_border": Color("#90CAF9"),
	"diff_sandbox_text": Color("#1565C0"),
	"diff_casual_bg": Color("#E8F5E9"),
	"diff_casual_border": Color("#A5D6A7"),
	"diff_casual_text": Color("#2E7D32"),
	"diff_expert_bg": Color("#FFF3E0"),
	"diff_expert_border": Color("#FFCC80"),
	"diff_expert_text": Color("#C65102"),
}

const ICON_DIR := "res://assets/icons/"
const TOOL_ICONS := {
	# Top-Right Menu
	"menu": ICON_DIR + "menu.svg",
	"home": ICON_DIR + "home.svg",
	"save": ICON_DIR + "save.svg",
	"save_copy": ICON_DIR + "save_copy.svg",
	# Main Bar
	"road": ICON_DIR + "road.svg",
	"avenue": ICON_DIR + "avenue.svg",
	"road_upgrade": ICON_DIR + "road_upgrade.svg",
	"zone": ICON_DIR + "zone.svg",
	"services": ICON_DIR + "services.svg",
	"bulldoze": ICON_DIR + "bulldoze.svg",
	"overlays": ICON_DIR + "overlays.svg",
	# Right Utility Toolbar
	"center_map": ICON_DIR + "center_map.svg",
	"budget": ICON_DIR + "budget.svg",
	"alerts": ICON_DIR + "alerts.svg",
	"zoom_in": ICON_DIR + "zoom_in.svg",
	"zoom_out": ICON_DIR + "zoom_out.svg",
	"rotate_left": ICON_DIR + "rotate_left.svg",
	"rotate_right": ICON_DIR + "rotate_right.svg",
	# Zone Sub-Menu
	"res": ICON_DIR + "zone_res.svg",
	"com": ICON_DIR + "zone_com.svg",
	"ind": ICON_DIR + "zone_ind.svg",
	"farm": ICON_DIR + "farm.svg",
	"park": ICON_DIR + "park.svg",
	# Services Sub-Menu
	"water": ICON_DIR + "water.svg",
	"water_tower": ICON_DIR + "water.svg",
	"water_treatment": ICON_DIR + "water_treatment.svg",
	"water_treatment_plant": ICON_DIR + "water_treatment.svg",
	"water_plant": ICON_DIR + "water_treatment.svg",
	"wind": ICON_DIR + "wind_turbine.svg",
	"wind_turbine": ICON_DIR + "wind_turbine.svg",
	"power": ICON_DIR + "power.svg",
	"power_plant": ICON_DIR + "power.svg",
	"recycling": ICON_DIR + "recycling.svg",
	"recycle": ICON_DIR + "recycling.svg",
	"recycling_plant": ICON_DIR + "recycling.svg",
	"hospital": ICON_DIR + "hospital.svg",
	"health": ICON_DIR + "health.svg",
	"police": ICON_DIR + "police.svg",
	"police_station": ICON_DIR + "police.svg",
	"fire": ICON_DIR + "fire.svg",
	"fire_station": ICON_DIR + "fire.svg",
	"school": ICON_DIR + "school.svg",
	"library": ICON_DIR + "library.svg",
	"education": ICON_DIR + "book_2.svg",
	"bus_stop": ICON_DIR + "bus_stop.svg",
	"bus_depot": ICON_DIR + "bus_depot.svg",
	"port": ICON_DIR + "port.svg",
	"cargo_port": ICON_DIR + "port.svg",
	"airport": ICON_DIR + "airport.svg",
	"regional_airport": ICON_DIR + "airport.svg",
}

const BASE_YEAR := 2000
const MONTH_NAMES := [
	"Jan", "Feb", "Mar", "Apr", "May", "Jun",
	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
]


static func make_card_style(radius: int = 10, pad_h: int = 0, pad_v: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PALETTE["surface_cream"]
	sb.border_color = PALETTE["border_subtle"]
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = PALETTE["shadow"]
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func make_subcard_style(radius: int = 8, pad_h: int = 10, pad_v: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PALETTE["surface_stone"]
	sb.border_color = PALETTE["border_subtle"]
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_dark_cap_style(radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PALETTE["surface_dark"]
	sb.corner_radius_top_left = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = 16
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func make_dark_header_style(radius: int = 10, pad_h: int = 14, pad_v: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PALETTE["surface_dark"]
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func apply_dark_header_button_style(btn: Button, all_corners: bool = false, radius: int = 10) -> void:
	var normal := make_dark_header_style(radius, 14, 9)
	if all_corners:
		normal.corner_radius_bottom_left = radius
		normal.corner_radius_bottom_right = radius

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = PALETTE["surface_dark_hover"]

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = PALETTE["surface_dark_hover"]

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", PALETTE["text_on_dark"])
	btn.add_theme_color_override("font_hover_color", PALETTE["text_on_dark"])
	btn.add_theme_color_override("font_pressed_color", PALETTE["text_on_dark"])


static func apply_stone_button_style(
	btn: Button,
	is_toggle: bool = false,
	radius: int = 6,
	accent_color: Color = Color.TRANSPARENT
) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = PALETTE["surface_stone"]
	normal.border_color = PALETTE["border_subtle"]
	normal.set_border_width_all(1)
	if accent_color != Color.TRANSPARENT:
		normal.border_width_bottom = 3
		normal.border_color = accent_color
	normal.set_corner_radius_all(radius)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = PALETTE["surface_stone_hover"]

	var pressed := normal.duplicate() as StyleBoxFlat
	if is_toggle:
		pressed.bg_color = PALETTE["surface_dark"]
		pressed.border_color = accent_color if accent_color != Color.TRANSPARENT else PALETTE["surface_dark"]
	else:
		pressed.bg_color = PALETTE["surface_recessed"]

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	btn.add_theme_color_override("font_color", PALETTE["text_primary"])
	btn.add_theme_color_override("font_hover_color", PALETTE["text_primary"])
	btn.add_theme_color_override(
		"font_pressed_color",
		PALETTE["text_on_dark"] if is_toggle else PALETTE["text_primary"]
	)
	btn.add_theme_font_size_override("font_size", 13)


static func apply_primary_dark_button_style(btn: Button, radius: int = 6) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = PALETTE["surface_dark"]
	normal.set_corner_radius_all(radius)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = PALETTE["surface_dark_hover"]

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = PALETTE["text_muted"]

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	btn.add_theme_color_override("font_color", PALETTE["text_on_dark"])
	btn.add_theme_color_override("font_hover_color", PALETTE["text_on_dark"])
	btn.add_theme_color_override("font_pressed_color", PALETTE["text_on_dark"])
	btn.add_theme_font_size_override("font_size", 13)


static func apply_danger_button_style(btn: Button, radius: int = 6) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = PALETTE["negative_bg"]
	normal.border_color = PALETTE["negative_border"]
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(radius)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = PALETTE["negative_bg_hover"]

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = PALETTE["negative"]
	pressed.border_color = PALETTE["negative"]

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	btn.add_theme_color_override("font_color", PALETTE["negative"])
	btn.add_theme_color_override("font_hover_color", PALETTE["negative"])
	btn.add_theme_color_override("font_pressed_color", PALETTE["text_on_dark"])
	btn.add_theme_font_size_override("font_size", 13)


static func apply_line_edit_style(edit: LineEdit, radius: int = 6) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = PALETTE["surface_stone"]
	normal.border_color = PALETTE["border_subtle"]
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(radius)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = PALETTE["surface_cream"]
	focus.border_color = PALETTE["surface_dark"]

	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", PALETTE["text_primary"])
	edit.add_theme_color_override("font_placeholder_color", PALETTE["text_muted"])
	edit.add_theme_color_override("caret_color", PALETTE["text_primary"])
	edit.add_theme_color_override("selection_color", Color(0.15, 0.15, 0.16, 0.18))
	edit.add_theme_font_size_override("font_size", 13)


static func apply_checkbox_style(cb: CheckBox, radius: int = 6) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = PALETTE["surface_stone"]
	normal.border_color = PALETTE["border_subtle"]
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(radius)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = PALETTE["surface_stone_hover"]

	cb.add_theme_stylebox_override("normal", normal)
	cb.add_theme_stylebox_override("hover", hover)
	cb.add_theme_stylebox_override("pressed", normal)
	cb.add_theme_stylebox_override("hover_pressed", hover)
	cb.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	cb.add_theme_color_override("font_color", PALETTE["text_primary"])
	cb.add_theme_color_override("font_hover_color", PALETTE["text_primary"])
	cb.add_theme_color_override("font_pressed_color", PALETTE["text_primary"])
	cb.add_theme_color_override("font_hover_pressed_color", PALETTE["text_primary"])
	cb.add_theme_color_override("font_focus_color", PALETTE["text_primary"])
	cb.add_theme_font_size_override("font_size", 13)


static func apply_scroll_style(scroll: ScrollContainer) -> void:
	var vbar := scroll.get_v_scroll_bar()
	if vbar == null:
		return
	var track := StyleBoxFlat.new()
	track.bg_color = PALETTE["surface_stone"]
	track.set_corner_radius_all(4)
	track.content_margin_left = 3
	track.content_margin_right = 3

	var grabber := StyleBoxFlat.new()
	grabber.bg_color = PALETTE["border_subtle"]
	grabber.set_corner_radius_all(4)

	var grabber_hl := grabber.duplicate() as StyleBoxFlat
	grabber_hl.bg_color = PALETTE["text_muted"]

	vbar.add_theme_stylebox_override("scroll", track)
	vbar.add_theme_stylebox_override("grabber", grabber)
	vbar.add_theme_stylebox_override("grabber_highlight", grabber_hl)
	vbar.add_theme_stylebox_override("grabber_pressed", grabber_hl)


static func make_v_divider() -> VSeparator:
	var sep := VSeparator.new()
	var line := StyleBoxLine.new()
	line.vertical = true
	line.color = PALETTE["divider"]
	line.thickness = 1
	sep.add_theme_stylebox_override("separator", line)
	sep.add_theme_constant_override("separation", 1)
	return sep


static func make_h_divider() -> HSeparator:
	var sep := HSeparator.new()
	var line := StyleBoxLine.new()
	line.vertical = false
	line.color = PALETTE["divider"]
	line.thickness = 1
	sep.add_theme_stylebox_override("separator", line)
	sep.add_theme_constant_override("separation", 1)
	return sep


static func make_kicker_label(text_val: String, on_dark: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.uppercase = true
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override(
		"font_color",
		PALETTE["text_muted_on_dark"] if on_dark else PALETTE["text_muted"]
	)
	return lbl


static func make_value_label(text_val: String, on_dark: bool = false, size: int = 15) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override(
		"font_color",
		PALETTE["text_on_dark"] if on_dark else PALETTE["text_primary"]
	)
	return lbl


static func make_difficulty_badge(diff_val: int) -> PanelContainer:
	var diff := clampi(diff_val, 0, 2) as EconomyManager.Difficulty
	var badge_text := "CASUAL"
	var bg_col: Color = PALETTE["diff_casual_bg"]
	var border_col: Color = PALETTE["diff_casual_border"]
	var text_col: Color = PALETTE["diff_casual_text"]

	match diff:
		EconomyManager.Difficulty.SANDBOX:
			badge_text = "SANDBOX"
			bg_col = PALETTE["diff_sandbox_bg"]
			border_col = PALETTE["diff_sandbox_border"]
			text_col = PALETTE["diff_sandbox_text"]
		EconomyManager.Difficulty.EXPERT:
			badge_text = "EXPERT"
			bg_col = PALETTE["diff_expert_bg"]
			border_col = PALETTE["diff_expert_border"]
			text_col = PALETTE["diff_expert_text"]

	var badge := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	badge.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = badge_text
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", text_col)
	badge.add_child(lbl)
	return badge


static func make_hud_compartment(parent: Control, pad_h: int = 16, min_width: float = 0.0) -> VBoxContainer:
	var margin := MarginContainer.new()
	if min_width > 0.0:
		margin.custom_minimum_size.x = min_width
	margin.add_theme_constant_override("margin_left", pad_h)
	margin.add_theme_constant_override("margin_right", pad_h)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	parent.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 2)
	margin.add_child(vbox)
	return vbox


static func load_tool_icon(icon_key: String) -> Texture2D:
	var normalized := icon_key.strip_edges().to_lower().replace(" ", "_")
	var path: String = TOOL_ICONS.get(normalized, "")
	if not path.is_empty() and ResourceLoader.exists(path):
		return load(path) as Texture2D

	var direct_svg := "%s%s.svg" % [ICON_DIR, normalized]
	if ResourceLoader.exists(direct_svg):
		return load(direct_svg) as Texture2D

	if normalized == "avenue":
		return load_tool_icon("road")

	return null


static func resolve_service_icon_key(spec: BuildingSpec) -> String:
	var id_key := String(spec.id).strip_edges().to_lower().replace(" ", "_")
	if load_tool_icon(id_key) != null:
		return id_key
	var label_key := spec.short_label.strip_edges().to_lower().replace(" ", "_")
	if load_tool_icon(label_key) != null:
		return label_key
	return id_key


static func make_tool_button(
	label_text: String,
	icon_key: String,
	parent: Control,
	on_toggle: Callable,
	group: ButtonGroup,
	tile_size: Vector2 = Vector2(72.0, 64.0),
	accent_color: Color = Color.TRANSPARENT
) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.toggle_mode = true
	btn.button_group = group
	btn.custom_minimum_size = tile_size
	apply_stone_button_style(btn, true, 8, accent_color)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 7)
	margin.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	margin.add_child(vbox)

	var tex := load_tool_icon(icon_key)
	if tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = tex
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(28, 28)
		icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(icon_rect)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", PALETTE["text_primary"])
	vbox.add_child(lbl)

	btn.set_meta(&"tile_label", lbl)
	btn.toggled.connect(func(on: bool) -> void:
		lbl.add_theme_color_override(
			"font_color",
			PALETTE["text_on_dark"] if on else PALETTE["text_primary"]
		)
		on_toggle.call(on)
	)

	parent.add_child(btn)
	return btn


static func make_action_tile_button(
	label_text: String,
	icon_key: String,
	parent: Control,
	on_pressed: Callable,
	tile_size: Vector2 = Vector2(68.0, 58.0),
	accent_color: Color = Color.TRANSPARENT
) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.toggle_mode = false
	btn.custom_minimum_size = tile_size
	apply_stone_button_style(btn, false, 8, accent_color)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 5)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)

	var tex := load_tool_icon(icon_key)
	if tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = tex
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(24, 24)
		icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(icon_rect)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", PALETTE["text_primary"])
	vbox.add_child(lbl)

	btn.set_meta(&"tile_label", lbl)
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn


static func make_compact_zoom_button(
	fallback_glyph: String,
	icon_key: String,
	parent: Control,
	on_pressed: Callable
) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(32, 34)
	apply_stone_button_style(btn, false, 8)

	var tex := load_tool_icon(icon_key)
	if tex != null:
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(center)

		var icon_rect := TextureRect.new()
		icon_rect.texture = tex
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(18, 18)
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(icon_rect)
	else:
		btn.text = fallback_glyph
		btn.add_theme_font_size_override("font_size", 16)

	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn


static func set_tile_pressed_visual(btn: Button, pressed: bool) -> void:
	if btn == null:
		return
	btn.set_pressed_no_signal(pressed)
	if btn.has_meta(&"tile_label"):
		var lbl := btn.get_meta(&"tile_label") as Label
		if lbl:
			lbl.add_theme_color_override(
				"font_color",
				PALETTE["text_on_dark"] if pressed else PALETTE["text_primary"]
			)


static func unpress_group(group: ButtonGroup) -> void:
	if group == null:
		return
	var pressed := group.get_pressed_button()
	if pressed:
		set_tile_pressed_visual(pressed, false)


static func format_month_year(month_count: int) -> String:
	var total_months := maxi(month_count, 0)
	var year := BASE_YEAR + int(total_months / 12.0)
	var month_idx := total_months % 12
	return "%s %d" % [MONTH_NAMES[month_idx], year]


static func format_int(val: int) -> String:
	var neg := val < 0
	var s := str(absi(val))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return "-" + out if neg else out

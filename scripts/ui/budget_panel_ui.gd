class_name BudgetPanelUI
extends Control

const TAB_CASHFLOW := 0
const TAB_TAXES := 1
const TAB_FUNDING := 2
const TAB_POLICIES := 3
const TAB_CIVIC := 4

const DEPT_DEFS := [
	{
		"key": EconomyManager.DEPT_UTILITIES,
		"label": "Utilities",
		"sub": "Power, Water & Recycling",
		"icon": "power",
		"accent": Color(0.008, 0.518, 0.780), # #0284C7
	},
	{
		"key": EconomyManager.DEPT_HEALTH_SAFETY,
		"label": "Health & Safety",
		"sub": "Hospital, Police & Fire",
		"icon": "hospital",
		"accent": Color(0.863, 0.149, 0.149), # #DC2626
	},
	{
		"key": EconomyManager.DEPT_EDUCATION,
		"label": "Education & Civic",
		"sub": "Schools & Libraries",
		"icon": "education",
		"accent": Color(0.486, 0.227, 0.929), # #7C3AED
	},
	{
		"key": EconomyManager.DEPT_TRANSIT,
		"label": "Transit & Trade",
		"sub": "Buses, Port & Airport",
		"icon": "bus_stop",
		"accent": Color(0.051, 0.580, 0.533), # #0D9488
	},
]

const TAX_DEFS := [
	{
		"key": "res",
		"label": "Residential",
		"sub": "Housing & Citizen Income",
		"icon": "res",
		"accent": Color(0.133, 0.773, 0.369), # #22C55E
	},
	{
		"key": "com",
		"label": "Commercial",
		"sub": "Retail, Offices & Tourism",
		"icon": "com",
		"accent": Color(0.169, 0.498, 1.000), # #2B7FFF
	},
	{
		"key": "ind",
		"label": "Industrial & Farm",
		"sub": "Factories, Farms & Port Trade",
		"icon": "ind",
		"accent": Color(0.980, 0.800, 0.082), # #FACC15
	},
]

var economy_manager: EconomyManager

var _card: PanelContainer
var _active_tab: int = TAB_CASHFLOW
var _tab_buttons: Array[Button] = []
var _tab_pages: Array[Control] = []

# Header / Banner
var _diff_badge_slot: CenterContainer
var _sandbox_banner: PanelContainer

# Tab 0: Cashflow Ledger Controls
var _treasury_val: Label
var _net_val: Label
var _inc_res_val: Label
var _inc_com_val: Label
var _inc_ind_val: Label
var _inc_ord_val: Label
var _inc_total_val: Label
var _exp_roads_val: Label
var _exp_parks_val: Label
var _exp_util_val: Label
var _exp_hs_val: Label
var _exp_edu_val: Label
var _exp_trn_val: Label
var _exp_ord_val: Label
var _exp_debt_row: HBoxContainer
var _exp_debt_val: Label
var _exp_total_val: Label

# Tab 1: Taxes Controls
var _tax_controls: Dictionary = {} # key -> { slider, pct_lbl, est_lbl, demand_lbl }

# Tab 2: Funding Controls
var _dept_controls: Dictionary = {} # dept_key -> { slider, pct_lbl, eff_lbl, cost_lbl }

# Tab 3: Policies Controls
var _policy_controls: Dictionary = {} # ord_id -> { toggle_btn, impact_lbl }

# Tab 4: Civic Ratings & History Controls
var _civic_health_pct: Label
var _civic_health_effects: Label
var _civic_edu_pct: Label
var _civic_edu_effects: Label
var _civic_stage_lbl: Label
var _civic_res_tier_lbl: Label
var _civic_com_tier_lbl: Label
var _civic_ind_grade_lbl: Label
var _civic_chart: CivicTrendGraph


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
		refresh_all()


func _build_ui() -> void:
	_card = PanelContainer.new()
	_card.anchor_left = 0.0
	_card.anchor_top = 0.0
	_card.anchor_right = 0.0
	_card.anchor_bottom = 0.0
	_card.offset_left = 18.0
	_card.offset_top = 86.0
	_card.offset_right = 438.0
	_card.offset_bottom = 556.0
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

	var icon_tex := UITheme.load_tool_icon("budget")
	if icon_tex != null:
		var ic := TextureRect.new()
		ic.texture = icon_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(20, 20)
		ic.modulate = Color("#FBBF24")
		hbox.add_child(ic)

	var title := Label.new()
	title.text = "City Budget & Economy"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", UITheme.PALETTE["text_on_dark"])
	hbox.add_child(title)

	_diff_badge_slot = CenterContainer.new()
	hbox.add_child(_diff_badge_slot)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(30, 28)
	UITheme.apply_dark_header_button_style(close_btn, true, 6)
	close_btn.pressed.connect(func() -> void: set_panel_visible(false))
	hbox.add_child(close_btn)

	# 2. Tab Navigation Strip (Cashflow -> Taxes -> Funding -> Policies -> Civic)
	var tab_strip := MarginContainer.new()
	tab_strip.add_theme_constant_override("margin_left", 12)
	tab_strip.add_theme_constant_override("margin_right", 12)
	tab_strip.add_theme_constant_override("margin_top", 10)
	tab_strip.add_theme_constant_override("margin_bottom", 6)
	root_vbox.add_child(tab_strip)

	var tab_hbox := HBoxContainer.new()
	tab_hbox.add_theme_constant_override("separation", 5)
	tab_strip.add_child(tab_hbox)

	var tab_names := ["Cashflow", "Taxes", "Funding", "Policies", "Civic"]
	for i: int in range(tab_names.size()):
		var tbtn := Button.new()
		tbtn.text = tab_names[i]
		tbtn.toggle_mode = true
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.custom_minimum_size = Vector2(0, 34)
		UITheme.apply_stone_button_style(tbtn, true, 7)
		tbtn.add_theme_font_size_override("font_size", 12)
		var idx := i
		tbtn.pressed.connect(func() -> void: _select_tab(idx))
		tab_hbox.add_child(tbtn)
		_tab_buttons.append(tbtn)

	# Sandbox Info Banner (shown only in Sandbox mode)
	var banner_margin := MarginContainer.new()
	banner_margin.add_theme_constant_override("margin_left", 12)
	banner_margin.add_theme_constant_override("margin_right", 12)
	banner_margin.add_theme_constant_override("margin_bottom", 4)
	root_vbox.add_child(banner_margin)

	_sandbox_banner = PanelContainer.new()
	var sb_info := StyleBoxFlat.new()
	sb_info.bg_color = UITheme.PALETTE["diff_sandbox_bg"]
	sb_info.border_color = UITheme.PALETTE["diff_sandbox_border"]
	sb_info.set_border_width_all(1)
	sb_info.set_corner_radius_all(6)
	sb_info.content_margin_left = 10
	sb_info.content_margin_right = 10
	sb_info.content_margin_top = 5
	sb_info.content_margin_bottom = 5
	_sandbox_banner.add_theme_stylebox_override("panel", sb_info)
	_sandbox_banner.visible = false
	banner_margin.add_child(_sandbox_banner)

	var sb_lbl := Label.new()
	sb_lbl.text = "Sandbox Mode: Funds are unlimited; sliders preview simulation rules."
	sb_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sb_lbl.add_theme_font_size_override("font_size", 11)
	sb_lbl.add_theme_color_override("font_color", UITheme.PALETTE["diff_sandbox_text"])
	_sandbox_banner.add_child(sb_lbl)

	root_vbox.add_child(UITheme.make_h_divider())

	# 3. Scrollable Tab Body Container
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UITheme.apply_scroll_style(scroll)
	root_vbox.add_child(scroll)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_top", 10)
	body_margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(body_margin)

	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_child(stack)

	var page_cashflow := _build_cashflow_page()
	var page_taxes := _build_taxes_page()
	var page_funding := _build_funding_page()
	var page_policies := _build_policies_page()
	var page_civic := _build_civic_page()

	stack.add_child(page_cashflow)
	stack.add_child(page_taxes)
	stack.add_child(page_funding)
	stack.add_child(page_policies)
	stack.add_child(page_civic)

	_tab_pages = [page_cashflow, page_taxes, page_funding, page_policies, page_civic]
	_select_tab(TAB_CASHFLOW)


func _select_tab(idx: int) -> void:
	_active_tab = idx
	for i: int in range(_tab_buttons.size()):
		_tab_buttons[i].set_pressed_no_signal(i == idx)
	for i: int in range(_tab_pages.size()):
		_tab_pages[i].visible = (i == idx)
	refresh_all()


# ==============================================================================
# Tab 0: Budget & Cashflow Ledger
# ==============================================================================

func _build_cashflow_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)

	# Top Summary Strip (Treasury + Monthly Net)
	var summary_card := PanelContainer.new()
	summary_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 12, 10))
	vbox.add_child(summary_card)

	var sum_hbox := HBoxContainer.new()
	sum_hbox.add_theme_constant_override("separation", 12)
	summary_card.add_child(sum_hbox)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 2)
	sum_hbox.add_child(left_col)
	left_col.add_child(UITheme.make_kicker_label("Treasury Balance"))
	_treasury_val = UITheme.make_value_label("$22,000", false, 18)
	left_col.add_child(_treasury_val)

	sum_hbox.add_child(UITheme.make_v_divider())

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 2)
	sum_hbox.add_child(right_col)
	right_col.add_child(UITheme.make_kicker_label("Est. Monthly Net"))
	_net_val = UITheme.make_value_label("+$0/mo", false, 18)
	right_col.add_child(_net_val)

	# Income Breakdown Card
	var inc_card := PanelContainer.new()
	inc_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 12, 10))
	vbox.add_child(inc_card)

	var inc_vbox := VBoxContainer.new()
	inc_vbox.add_theme_constant_override("separation", 6)
	inc_card.add_child(inc_vbox)

	var inc_hdr := HBoxContainer.new()
	inc_vbox.add_child(inc_hdr)
	var inc_title := UITheme.make_kicker_label("Monthly Tax & Trade Revenue")
	inc_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inc_hdr.add_child(inc_title)
	_inc_total_val = Label.new()
	_inc_total_val.add_theme_font_size_override("font_size", 13)
	_inc_total_val.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
	inc_hdr.add_child(_inc_total_val)

	inc_vbox.add_child(UITheme.make_h_divider())
	_inc_res_val = _add_ledger_row(inc_vbox, "Residential Taxes", UITheme.PALETTE["zone_res"])
	_inc_com_val = _add_ledger_row(inc_vbox, "Commercial & Tourism", UITheme.PALETTE["zone_com"])
	_inc_ind_val = _add_ledger_row(inc_vbox, "Industrial, Farm & Port", UITheme.PALETTE["zone_ind"])
	_inc_ord_val = _add_ledger_row(inc_vbox, "Ordinances & Levies", Color("#15803D"))

	# Expense Breakdown Card
	var exp_card := PanelContainer.new()
	exp_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 12, 10))
	vbox.add_child(exp_card)

	var exp_vbox := VBoxContainer.new()
	exp_vbox.add_theme_constant_override("separation", 6)
	exp_card.add_child(exp_vbox)

	var exp_hdr := HBoxContainer.new()
	exp_vbox.add_child(exp_hdr)
	var exp_title := UITheme.make_kicker_label("Monthly Upkeep & Services")
	exp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exp_hdr.add_child(exp_title)
	_exp_total_val = Label.new()
	_exp_total_val.add_theme_font_size_override("font_size", 13)
	_exp_total_val.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
	exp_hdr.add_child(_exp_total_val)

	exp_vbox.add_child(UITheme.make_h_divider())
	_exp_roads_val = _add_ledger_row(exp_vbox, "Roads, Avenues & Bridges", Color("#64748B"))
	_exp_parks_val = _add_ledger_row(exp_vbox, "Parks & Open Space", UITheme.PALETTE["zone_park"])
	_exp_util_val = _add_ledger_row(exp_vbox, "Utilities Dept.", Color("#0284C7"))
	_exp_hs_val = _add_ledger_row(exp_vbox, "Health & Safety Dept.", Color("#DC2626"))
	_exp_edu_val = _add_ledger_row(exp_vbox, "Education & Civic Dept.", Color("#7C3AED"))
	_exp_trn_val = _add_ledger_row(exp_vbox, "Transit & Trade Dept.", Color("#0D9488"))
	_exp_ord_val = _add_ledger_row(exp_vbox, "Policy Subsidies & Programs", Color("#B45309"))
	_exp_debt_row = HBoxContainer.new()
	_exp_debt_row.visible = false
	exp_vbox.add_child(_exp_debt_row)
	var debt_lbl := Label.new()
	debt_lbl.text = "Debt Interest (5%/mo)"
	debt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	debt_lbl.add_theme_font_size_override("font_size", 12)
	debt_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
	_exp_debt_row.add_child(debt_lbl)
	_exp_debt_val = Label.new()
	_exp_debt_val.add_theme_font_size_override("font_size", 12)
	_exp_debt_val.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
	_exp_debt_row.add_child(_exp_debt_val)

	return vbox


func _build_policies_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)

	var hint := Label.new()
	hint.text = "Enact citywide ordinances to boost revenue, growth, or transit. Every policy carries a strategic trade-off."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	vbox.add_child(hint)

	for od: Dictionary in EconomyManager.ORDINANCE_DEFS:
		var ord_id: StringName = od["id"]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 10, 8))
		vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		# Header row: Accent bar + Icon + Title + Live $/mo + Active Toggle
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var swatch := ColorRect.new()
		swatch.color = od["accent"]
		swatch.custom_minimum_size = Vector2(4, 24)
		top.add_child(swatch)

		var tex := UITheme.load_tool_icon(od["icon"])
		if tex != null:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(18, 18)
			top.add_child(ic)

		var title := Label.new()
		title.text = od["label"]
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_size_override("font_size", 12)
		title.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
		top.add_child(title)

		var impact_lbl := Label.new()
		impact_lbl.text = "$0/mo"
		impact_lbl.add_theme_font_size_override("font_size", 11)
		top.add_child(impact_lbl)

		var toggle_btn := Button.new()
		toggle_btn.text = "Off"
		toggle_btn.toggle_mode = true
		toggle_btn.custom_minimum_size = Vector2(54, 28)
		UITheme.apply_stone_button_style(toggle_btn, true, 6)
		top.add_child(toggle_btn)

		# Upside & Downside lines
		var pro_lbl := Label.new()
		pro_lbl.text = "+ " + String(od["upside"])
		pro_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pro_lbl.add_theme_font_size_override("font_size", 10)
		pro_lbl.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
		cv.add_child(pro_lbl)

		var con_lbl := Label.new()
		con_lbl.text = "− " + String(od["downside"])
		con_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		con_lbl.add_theme_font_size_override("font_size", 10)
		con_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		cv.add_child(con_lbl)

		_policy_controls[ord_id] = {
			"toggle_btn": toggle_btn,
			"impact_lbl": impact_lbl,
		}

		toggle_btn.toggled.connect(func(on: bool) -> void:
			if economy_manager:
				economy_manager.set_ordinance_active(ord_id, on)
			refresh_all()
		)

	return vbox


func _build_civic_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)

	# 1. Health & Education Scorecard Row
	var cards_hbox := HBoxContainer.new()
	cards_hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(cards_hbox)

	# Health Card
	var health_card := PanelContainer.new()
	health_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 10, 8))
	cards_hbox.add_child(health_card)

	var h_col := VBoxContainer.new()
	h_col.add_theme_constant_override("separation", 4)
	health_card.add_child(h_col)

	var h_hdr := HBoxContainer.new()
	h_hdr.add_theme_constant_override("separation", 6)
	h_col.add_child(h_hdr)
	var h_tex := UITheme.load_tool_icon("health")
	if h_tex != null:
		var h_ic := TextureRect.new()
		h_ic.texture = h_tex
		h_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		h_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h_ic.custom_minimum_size = Vector2(18, 18)
		h_hdr.add_child(h_ic)
	var h_title := Label.new()
	h_title.text = "Health"
	h_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_title.add_theme_font_size_override("font_size", 13)
	h_title.add_theme_color_override("font_color", Color("#DC2626"))
	h_hdr.add_child(h_title)

	_civic_health_pct = UITheme.make_value_label("50%", false, 18)
	h_col.add_child(_civic_health_pct)

	_civic_health_effects = Label.new()
	_civic_health_effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_civic_health_effects.add_theme_font_size_override("font_size", 10)
	_civic_health_effects.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	h_col.add_child(_civic_health_effects)

	# Education Card
	var edu_card := PanelContainer.new()
	edu_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edu_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 10, 8))
	cards_hbox.add_child(edu_card)

	var e_col := VBoxContainer.new()
	e_col.add_theme_constant_override("separation", 4)
	edu_card.add_child(e_col)

	var e_hdr := HBoxContainer.new()
	e_hdr.add_theme_constant_override("separation", 6)
	e_col.add_child(e_hdr)
	var e_tex := UITheme.load_tool_icon("education")
	if e_tex != null:
		var e_ic := TextureRect.new()
		e_ic.texture = e_tex
		e_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		e_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		e_ic.custom_minimum_size = Vector2(18, 18)
		e_hdr.add_child(e_ic)
	var e_title := Label.new()
	e_title.text = "Education"
	e_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e_title.add_theme_font_size_override("font_size", 13)
	e_title.add_theme_color_override("font_color", Color("#7C3AED"))
	e_hdr.add_child(e_title)

	_civic_edu_pct = UITheme.make_value_label("35%", false, 18)
	e_col.add_child(_civic_edu_pct)

	_civic_edu_effects = Label.new()
	_civic_edu_effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_civic_edu_effects.add_theme_font_size_override("font_size", 10)
	_civic_edu_effects.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	e_col.add_child(_civic_edu_effects)

	# 2. 60-Month History Chart Card
	var chart_card := PanelContainer.new()
	chart_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 10, 8))
	vbox.add_child(chart_card)

	var chart_vbox := VBoxContainer.new()
	chart_vbox.add_theme_constant_override("separation", 6)
	chart_card.add_child(chart_vbox)

	var legend_row := HBoxContainer.new()
	legend_row.add_theme_constant_override("separation", 10)
	chart_vbox.add_child(legend_row)

	var chart_kicker := UITheme.make_kicker_label("5-Year Civic Trend")
	chart_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend_row.add_child(chart_kicker)

	_add_legend_chip(legend_row, "Health", Color("#DC2626"))
	_add_legend_chip(legend_row, "Education", Color("#7C3AED"))

	_civic_chart = CivicTrendGraph.new()
	_civic_chart.custom_minimum_size = Vector2(0, 148)
	chart_vbox.add_child(_civic_chart)

	# 3. City Progression & Building Tiers Card
	var prog_card := PanelContainer.new()
	prog_card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 10, 8))
	vbox.add_child(prog_card)

	var prog_vbox := VBoxContainer.new()
	prog_vbox.add_theme_constant_override("separation", 6)
	prog_card.add_child(prog_vbox)

	prog_vbox.add_child(UITheme.make_kicker_label("City Progression & Building Tiers"))
	prog_vbox.add_child(UITheme.make_h_divider())

	_civic_stage_lbl = Label.new()
	_civic_stage_lbl.text = "Small City · Target Mix: 50% Res · 20% Com · 30% Ind"
	_civic_stage_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_civic_stage_lbl.add_theme_font_size_override("font_size", 11)
	_civic_stage_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
	prog_vbox.add_child(_civic_stage_lbl)

	_civic_res_tier_lbl = _add_progression_row(prog_vbox, "Residential", UITheme.PALETTE["zone_res"])
	_civic_com_tier_lbl = _add_progression_row(prog_vbox, "Commercial", UITheme.PALETTE["zone_com"])
	_civic_ind_grade_lbl = _add_progression_row(prog_vbox, "Industrial", UITheme.PALETTE["zone_ind"])

	return vbox


func _add_progression_row(parent: Control, zone_label: String, dot_col: Color) -> Label:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	parent.add_child(row)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	row.add_child(hdr)

	var dot := ColorRect.new()
	dot.color = dot_col
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(dot)

	var z_lbl := Label.new()
	z_lbl.text = zone_label
	z_lbl.add_theme_font_size_override("font_size", 11)
	z_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
	hdr.add_child(z_lbl)

	var detail_lbl := Label.new()
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_lbl.add_theme_font_size_override("font_size", 10)
	detail_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	row.add_child(detail_lbl)
	return detail_lbl


func _add_legend_chip(parent: Control, label_text: String, col: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)

	var dot := ColorRect.new()
	dot.color = col
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	row.add_child(lbl)


func _add_ledger_row(parent: Control, label_text: String, dot_color: Color) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var dot := ColorRect.new()
	dot.color = dot_color
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
	row.add_child(lbl)

	var val := Label.new()
	val.text = "$0"
	val.add_theme_font_size_override("font_size", 12)
	val.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
	row.add_child(val)
	return val


# ==============================================================================
# Tab 1: Zone Tax Rates (5% - 20%)
# ==============================================================================

func _build_taxes_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)

	var hint := Label.new()
	hint.text = "Baseline rate is 10%. Lower taxes boost zone demand; higher taxes raise revenue but slow growth."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	vbox.add_child(hint)

	for td: Dictionary in TAX_DEFS:
		var key: String = td["key"]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 12, 10))
		vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		# Row 1: Accent Bar + Icon + Title + Rate Badge
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var swatch := ColorRect.new()
		swatch.color = td["accent"]
		swatch.custom_minimum_size = Vector2(4, 26)
		top.add_child(swatch)

		var tex := UITheme.load_tool_icon(td["icon"])
		if tex != null:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(20, 20)
			top.add_child(ic)

		var name_col := VBoxContainer.new()
		name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_col.add_theme_constant_override("separation", 0)
		top.add_child(name_col)

		var title := Label.new()
		title.text = td["label"]
		title.add_theme_font_size_override("font_size", 13)
		title.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
		name_col.add_child(title)

		var sub := Label.new()
		sub.text = td["sub"]
		sub.add_theme_font_size_override("font_size", 10)
		sub.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
		name_col.add_child(sub)

		var pct_lbl := Label.new()
		pct_lbl.text = "10%"
		pct_lbl.add_theme_font_size_override("font_size", 16)
		pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
		top.add_child(pct_lbl)

		# Row 2: Touch-Friendly Slider (5% to 20%)
		var slider := HSlider.new()
		slider.min_value = 5.0
		slider.max_value = 20.0
		slider.step = 1.0
		slider.value = 10.0
		slider.custom_minimum_size = Vector2(0, 28)
		cv.add_child(slider)

		# Row 3: Revenue Estimate & Demand Impact
		var bot := HBoxContainer.new()
		cv.add_child(bot)

		var est_lbl := Label.new()
		est_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		est_lbl.add_theme_font_size_override("font_size", 11)
		est_lbl.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
		bot.add_child(est_lbl)

		var demand_lbl := Label.new()
		demand_lbl.add_theme_font_size_override("font_size", 11)
		bot.add_child(demand_lbl)

		_tax_controls[key] = {
			"slider": slider,
			"pct_lbl": pct_lbl,
			"est_lbl": est_lbl,
			"demand_lbl": demand_lbl,
		}

		slider.value_changed.connect(func(val: float) -> void:
			if economy_manager:
				economy_manager.set_zone_tax_rate(key, val / 100.0)
			refresh_all()
		)

	return vbox


# ==============================================================================
# Tab 2: Department Funding (50% - 125%)
# ==============================================================================

func _build_funding_page() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)

	var hint := Label.new()
	hint.text = "Scale municipal budgets (50%–125%). Underfunding shrinks service capacity & coverage radius; overfunding boosts output with diminishing returns."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
	vbox.add_child(hint)

	for dd: Dictionary in DEPT_DEFS:
		var dept_key: StringName = dd["key"]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_subcard_style(8, 12, 10))
		vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		# Row 1: Accent Bar + Icon + Dept Name + Funding %
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var swatch := ColorRect.new()
		swatch.color = dd["accent"]
		swatch.custom_minimum_size = Vector2(4, 26)
		top.add_child(swatch)

		var tex := UITheme.load_tool_icon(dd["icon"])
		if tex != null:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(20, 20)
			top.add_child(ic)

		var name_col := VBoxContainer.new()
		name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_col.add_theme_constant_override("separation", 0)
		top.add_child(name_col)

		var title := Label.new()
		title.text = dd["label"]
		title.add_theme_font_size_override("font_size", 13)
		title.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
		name_col.add_child(title)

		var sub := Label.new()
		sub.text = dd["sub"]
		sub.add_theme_font_size_override("font_size", 10)
		sub.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
		name_col.add_child(sub)

		var pct_lbl := Label.new()
		pct_lbl.text = "100%"
		pct_lbl.add_theme_font_size_override("font_size", 16)
		pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])
		top.add_child(pct_lbl)

		# Row 2: Touch-Friendly Slider (50% to 125% in 5% steps)
		var slider := HSlider.new()
		slider.min_value = 50.0
		slider.max_value = 125.0
		slider.step = 5.0
		slider.value = 100.0
		slider.custom_minimum_size = Vector2(0, 28)
		cv.add_child(slider)

		# Row 3: Capacity/Radius Multiplier + Upkeep Cost
		var bot := HBoxContainer.new()
		cv.add_child(bot)

		var eff_lbl := Label.new()
		eff_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eff_lbl.add_theme_font_size_override("font_size", 11)
		bot.add_child(eff_lbl)

		var cost_lbl := Label.new()
		cost_lbl.add_theme_font_size_override("font_size", 11)
		cost_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		bot.add_child(cost_lbl)

		_dept_controls[dept_key] = {
			"slider": slider,
			"pct_lbl": pct_lbl,
			"eff_lbl": eff_lbl,
			"cost_lbl": cost_lbl,
		}

		slider.value_changed.connect(func(val: float) -> void:
			if economy_manager:
				economy_manager.set_department_funding(dept_key, val / 100.0)
			refresh_all()
		)

	return vbox


# ==============================================================================
# Live Data Refresh
# ==============================================================================

func refresh_all() -> void:
	if economy_manager == null:
		return

	# Sync Difficulty Badge & Sandbox Banner
	for child: Node in _diff_badge_slot.get_children():
		child.queue_free()
	_diff_badge_slot.add_child(UITheme.make_difficulty_badge(int(economy_manager.difficulty)))
	_sandbox_banner.visible = economy_manager.is_sandbox()

	var preview := economy_manager.get_budget_preview()
	var is_sb := economy_manager.is_sandbox()

	# 1. Refresh Cashflow Ledger
	_treasury_val.text = "∞ (Sandbox)" if is_sb else ("$" + UITheme.format_int(economy_manager.funds))
	if not is_sb and economy_manager.funds < 0:
		_treasury_val.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
	else:
		_treasury_val.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])

	var net: int = preview["net"]
	if is_sb:
		_net_val.text = "Free (Sandbox)"
		_net_val.add_theme_color_override("font_color", UITheme.PALETTE["diff_sandbox_text"])
	else:
		var prefix := "+" if net >= 0 else "-"
		_net_val.text = "%s$%s/mo" % [prefix, UITheme.format_int(absi(net))]
		_net_val.add_theme_color_override(
			"font_color",
			UITheme.PALETTE["positive"] if net >= 0 else UITheme.PALETTE["negative"]
		)

	_inc_res_val.text = "+$" + UITheme.format_int(preview["inc_res"])
	_inc_com_val.text = "+$" + UITheme.format_int(preview["inc_com"])
	_inc_ind_val.text = "+$" + UITheme.format_int(preview["inc_ind"])
	_inc_total_val.text = "+$%s/mo" % UITheme.format_int(preview["total_income"])
	_inc_ord_val.text = "+$" + UITheme.format_int(preview["inc_ordinances"])
	_exp_ord_val.text = "-$" + UITheme.format_int(preview["exp_ordinances"])

	var depts_exp: Dictionary = preview["dept_expenses"]
	_exp_roads_val.text = "-$" + UITheme.format_int(preview["exp_roads"])
	_exp_parks_val.text = "-$" + UITheme.format_int(preview["exp_parks"])
	_exp_util_val.text = "-$" + UITheme.format_int(depts_exp.get(EconomyManager.DEPT_UTILITIES, 0))
	_exp_hs_val.text = "-$" + UITheme.format_int(depts_exp.get(EconomyManager.DEPT_HEALTH_SAFETY, 0))
	_exp_edu_val.text = "-$" + UITheme.format_int(depts_exp.get(EconomyManager.DEPT_EDUCATION, 0))
	_exp_trn_val.text = "-$" + UITheme.format_int(depts_exp.get(EconomyManager.DEPT_TRANSIT, 0))

	var debt_int: int = preview["exp_debt"]
	_exp_debt_row.visible = debt_int > 0
	_exp_debt_val.text = "-$" + UITheme.format_int(debt_int)
	_exp_total_val.text = "-$%s/mo" % UITheme.format_int(preview["total_expenses"])

	# 2. Refresh Taxes Tab
	var inc_map := {
		"res": preview["inc_res"],
		"com": preview["inc_com"],
		"ind": preview["inc_ind"],
	}
	for key: String in _tax_controls.keys():
		var ctrl: Dictionary = _tax_controls[key]
		var rate := economy_manager.get_zone_tax_rate(key)
		var pct := int(round(rate * 100.0))
		(ctrl["slider"] as HSlider).set_value_no_signal(float(pct))

		var pct_lbl := ctrl["pct_lbl"] as Label
		pct_lbl.text = "%d%%" % pct
		if pct < 10:
			pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
		elif pct > 10:
			pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		else:
			pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])

		(ctrl["est_lbl"] as Label).text = "Est. Revenue: +$%s/mo" % UITheme.format_int(inc_map[key])

		var dem_delta := economy_manager.get_tax_demand_modifier(key)
		var dem_lbl := ctrl["demand_lbl"] as Label
		var dem_pts := int(round(dem_delta * 100.0))
		if is_sb:
			dem_lbl.text = "Demand: Neutral (Sandbox)"
			dem_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])
		elif dem_pts > 0:
			dem_lbl.text = "Demand: +%d%%" % dem_pts
			dem_lbl.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
		elif dem_pts < 0:
			dem_lbl.text = "Demand: %d%%" % dem_pts
			dem_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		else:
			dem_lbl.text = "Demand: Baseline"
			dem_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])

	# 3. Refresh Funding Tab
	for dept_key: StringName in _dept_controls.keys():
		var ctrl: Dictionary = _dept_controls[dept_key]
		var fund_ratio := economy_manager.get_department_funding(dept_key)
		var pct := int(round(fund_ratio * 100.0))
		(ctrl["slider"] as HSlider).set_value_no_signal(float(pct))

		var pct_lbl := ctrl["pct_lbl"] as Label
		pct_lbl.text = "%d%%" % pct
		if pct < 100:
			pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		elif pct > 100:
			pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
		else:
			pct_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_primary"])

		var cap_pct := int(round(economy_manager.get_department_capacity_multiplier(dept_key) * 100.0))
		var rad_pct := int(round(economy_manager.get_department_radius_multiplier(dept_key) * 100.0))
		var eff_lbl := ctrl["eff_lbl"] as Label
		eff_lbl.text = "Cap %d%% · Radius %d%%" % [cap_pct, rad_pct]
		if pct < 100:
			eff_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		elif pct > 100:
			eff_lbl.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
		else:
			eff_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])

		var dept_cost := int(depts_exp.get(dept_key, 0))
		(ctrl["cost_lbl"] as Label).text = "-$%s/mo" % UITheme.format_int(dept_cost)

	# 4. Refresh Policies Tab
	for ord_id: StringName in _policy_controls.keys():
		var ctrl: Dictionary = _policy_controls[ord_id]
		var active := economy_manager.is_ordinance_active(ord_id)
		var btn := ctrl["toggle_btn"] as Button
		btn.set_pressed_no_signal(active)
		btn.text = "Active" if active else "Off"

		var delta := economy_manager.get_ordinance_monthly_impact(ord_id)
		var imp_lbl := ctrl["impact_lbl"] as Label
		if delta > 0:
			imp_lbl.text = "+$%s/mo" % UITheme.format_int(delta)
			imp_lbl.add_theme_color_override("font_color", UITheme.PALETTE["positive"])
		elif delta < 0:
			imp_lbl.text = "-$%s/mo" % UITheme.format_int(absi(delta))
			imp_lbl.add_theme_color_override("font_color", UITheme.PALETTE["negative"])
		else:
			imp_lbl.text = "$0/mo"
			imp_lbl.add_theme_color_override("font_color", UITheme.PALETTE["text_muted"])

	# 5. Refresh Civic Tab
	_refresh_civic_tab()


func _refresh_civic_tab() -> void:
	if economy_manager == null or _civic_health_pct == null:
		return

	var h_val := economy_manager.health_rating
	var h_delta := economy_manager.health_trend_delta
	var h_arrow := " ▲" if h_delta > 0.05 else (" ▼" if h_delta < -0.05 else "")
	_civic_health_pct.text = "%d%%%s" % [int(round(h_val)), h_arrow]

	var wf_pct := int(round(economy_manager.get_health_workforce_multiplier() * 100.0))
	var res_dem_pts := int(round(economy_manager.get_health_demand_modifier() * 100.0))
	var dem_sign := "+" if res_dem_pts >= 0 else ""
	_civic_health_effects.text = "Workforce %d%% · Res Demand %s%d%%" % [wf_pct, dem_sign, res_dem_pts]

	var e_val := economy_manager.education_rating
	var e_delta := economy_manager.education_trend_delta
	var e_arrow := " ▲" if e_delta > 0.05 else (" ▼" if e_delta < -0.05 else "")
	_civic_edu_pct.text = "%d%%%s" % [int(round(e_val)), e_arrow]

	var com_bonus := int(round((economy_manager.get_education_commercial_multiplier() - 1.0) * 100.0))
	var poll_rad_pct := int(round(economy_manager.get_education_pollution_multiplier() * 100.0))
	_civic_edu_effects.text = "Com Tax +%d%% · Factory Poll %d%%" % [com_bonus, poll_rad_pct]

	if _civic_stage_lbl != null:
		var stage_name := economy_manager.get_city_stage_name()
		var mix := economy_manager.get_target_rci_ratios()
		_civic_stage_lbl.text = "%s · Target Mix: %d%% Res · %d%% Com · %d%% Ind" % [
			stage_name,
			int(round(float(mix.get("res", 0.50)) * 100.0)),
			int(round(float(mix.get("com", 0.20)) * 100.0)),
			int(round(float(mix.get("ind", 0.30)) * 100.0)),
		]

	var res_prog := economy_manager.evaluate_zone_progression(ZoneManager.ZoneType.RESIDENTIAL)
	_civic_res_tier_lbl.text = "Tier %d: %s · %s" % [
		int(res_prog.get("tier", 1)),
		String(res_prog.get("tier_name", "")),
		String(res_prog.get("next_hint", "")),
	]

	var com_prog := economy_manager.evaluate_zone_progression(ZoneManager.ZoneType.COMMERCIAL)
	_civic_com_tier_lbl.text = "Tier %d: %s · %s" % [
		int(com_prog.get("tier", 1)),
		String(com_prog.get("tier_name", "")),
		String(com_prog.get("next_hint", "")),
	]

	var ind_prog := economy_manager.evaluate_zone_progression(ZoneManager.ZoneType.INDUSTRIAL)
	_civic_ind_grade_lbl.text = "Grade %d: %s · %s" % [
		int(ind_prog.get("clean_grade", 1)),
		String(ind_prog.get("tier_name", "")),
		String(ind_prog.get("next_hint", "")),
	]

	if _civic_chart != null:
		_civic_chart.set_history(economy_manager.civic_history, h_val, e_val)


# ==============================================================================
# Embedded 60-Month Civic Trend Line Chart (_draw)
# ==============================================================================

class CivicTrendGraph extends Control:
	var _history: Array[Dictionary] = []
	var _cur_health: float = 50.0
	var _cur_edu: float = 35.0

	func set_history(hist: Array[Dictionary], cur_h: float, cur_e: float) -> void:
		_history = hist
		_cur_health = cur_h
		_cur_edu = cur_e
		queue_redraw()

	func _draw() -> void:
		var rect := get_rect()
		var pad_l := 28.0
		var pad_r := 10.0
		var pad_t := 10.0
		var pad_b := 20.0
		var plot := Rect2(
			pad_l,
			pad_t,
			maxf(10.0, rect.size.x - pad_l - pad_r),
			maxf(10.0, rect.size.y - pad_t - pad_b)
		)

		# Recessed plot background
		draw_rect(plot, UITheme.PALETTE["surface_cream"], true)
		draw_rect(plot, UITheme.PALETTE["border_subtle"], false, 1.0)

		var font := ThemeDB.fallback_font
		var grid_col := UITheme.PALETTE["divider"]
		var label_col := UITheme.PALETTE["text_muted"]

		# Horizontal percentage gridlines (0%, 25%, 50%, 75%, 100%)
		for pct: int in [0, 25, 50, 75, 100]:
			var t := float(pct) / 100.0
			var y := plot.end.y - t * plot.size.y
			if pct > 0 and pct < 100:
				draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid_col, 1.0)
			if font != null:
				draw_string(
					font,
					Vector2(2.0, y + 3.0),
					"%d" % pct,
					HORIZONTAL_ALIGNMENT_RIGHT,
					pad_l - 6.0,
					9,
					label_col
				)

		# Build point series (fallback to current values if < 2 months recorded)
		var health_pts := PackedVector2Array()
		var edu_pts := PackedVector2Array()

		if _history.size() >= 2:
			var count := _history.size()
			for i: int in range(count):
				var entry: Dictionary = _history[i]
				var x := plot.position.x + (float(i) / float(count - 1)) * plot.size.x
				var yh := plot.end.y - (clampf(float(entry.get("health", 50.0)), 0.0, 100.0) / 100.0) * plot.size.y
				var ye := plot.end.y - (clampf(float(entry.get("education", 35.0)), 0.0, 100.0) / 100.0) * plot.size.y
				health_pts.append(Vector2(x, yh))
				edu_pts.append(Vector2(x, ye))
		else:
			var yh := plot.end.y - (clampf(_cur_health, 0.0, 100.0) / 100.0) * plot.size.y
			var ye := plot.end.y - (clampf(_cur_edu, 0.0, 100.0) / 100.0) * plot.size.y
			health_pts = PackedVector2Array([Vector2(plot.position.x, yh), Vector2(plot.end.x, yh)])
			edu_pts = PackedVector2Array([Vector2(plot.position.x, ye), Vector2(plot.end.x, ye)])

		var health_col := Color("#DC2626")
		var edu_col := Color("#7C3AED")

		draw_polyline(health_pts, health_col, 2.2, true)
		draw_polyline(edu_pts, edu_col, 2.2, true)

		# End-cap dots
		draw_circle(health_pts[health_pts.size() - 1], 3.2, health_col)
		draw_circle(edu_pts[edu_pts.size() - 1], 3.2, edu_col)

		# X-axis span labels
		if font != null:
			var start_m := int(_history[0].get("month", 1)) if not _history.is_empty() else 1
			var end_m := int(_history[_history.size() - 1].get("month", 1)) if not _history.is_empty() else 1
			draw_string(
				font,
				Vector2(plot.position.x, rect.size.y - 4.0),
				UITheme.format_month_year(start_m),
				HORIZONTAL_ALIGNMENT_LEFT,
				90.0,
				9,
				label_col
			)
			draw_string(
				font,
				Vector2(plot.end.x - 70.0, rect.size.y - 4.0),
				UITheme.format_month_year(end_m),
				HORIZONTAL_ALIGNMENT_RIGHT,
				70.0,
				9,
				label_col
			)

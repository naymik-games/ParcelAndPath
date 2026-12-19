extends Node
class_name EconomyManager

enum SimSpeed { PAUSED = 0, NORMAL = 1, FAST = 2 }
enum Difficulty { SANDBOX = 0, CASUAL = 1, EXPERT = 2 }

signal funds_changed(new_funds: int, delta: int)
signal economy_updated
signal speed_changed(new_speed: SimSpeed)
signal difficulty_changed(new_difficulty: Difficulty)
signal civic_ratings_updated(health: float, education: float, health_delta: float, education_delta: float)

@export var road_network: RoadNetwork
@export var zone_manager: ZoneManager
@export var building_manager: BuildingManager
@export var service_manager: ServiceBuildingManager
@export var traffic_manager: TrafficManager
@export var traffic_visualizer: TrafficVisualizer

@export_group("Treasury & Rates")
@export var starting_funds: int = 22000
@export var expert_starting_funds: int = 12500
@export var tick_interval: float = 3.0
@export var land_road_cost_per_unit: float = 8.0
@export var bridge_cost_per_unit: float = 24.0
@export var land_road_upkeep_per_unit: float = 0.15
@export var bridge_upkeep_per_unit: float = 0.55
@export var avenue_cost_multiplier: float = 2.2
@export var avenue_upkeep_multiplier: float = 2.0

@export_group("Growth Thresholds")
@export var min_growth_demand: float = 0.05

const ABANDONED_BLIGHT_RADIUS := 16.0
const ABANDONED_BLIGHT_PENALTY := 0.18
const POWER_CONDUCTION_GAP := 1.4

const SMALL_CITY_POP := 2000.0
const MID_CITY_POP := 4000.0
const LARGE_CITY_POP := 6000.0

const ORD_PAID_PARKING := &"paid_parking"
const ORD_CARBON_LEVY := &"carbon_levy"
const ORD_TOURISM_TAX := &"tourism_tax"
const ORD_SMALL_BIZ_GRANT := &"small_biz_grant"
const ORD_HEAVY_IND_SUBSIDY := &"heavy_ind_subsidy"
const ORD_FREE_TRANSIT := &"free_transit"
const ORD_CLEAN_AIR := &"clean_air"
const CLEAN_AIR_POLLUTION_MULT: float = 0.75

const ORDINANCE_DEFS := [
	{
		"id": ORD_PAID_PARKING,
		"label": "Paid Street Parking",
		"icon": "road",
		"accent": Color(0.153, 0.588, 0.325), # #279653
		"upside": "+$2/mo per Citizen in meter fees",
		"downside": "-10% Commercial demand",
	},
	{
		"id": ORD_CARBON_LEVY,
		"label": "Industrial Carbon Levy",
		"icon": "ind",
		"accent": Color(0.918, 0.345, 0.047), # #EA580C
		"upside": "+$18/mo per Factory (+$35 merged)",
		"downside": "-12% Industrial demand",
	},
	{
		"id": ORD_TOURISM_TAX,
		"label": "Tourism & Nightlife Tax",
		"icon": "com",
		"accent": Color(0.169, 0.498, 1.000), # #2B7FFF
		"upside": "+20% Commercial & Airport revenue",
		"downside": "+15% Commercial service load & lower nearby housing value",
	},
	{
		"id": ORD_SMALL_BIZ_GRANT,
		"label": "Small Business Grants",
		"icon": "com",
		"accent": Color(0.008, 0.518, 0.780), # #0284C7
		"upside": "+14% Commercial demand & +12% shop suitability",
		"downside": "-$35/mo base + -$6/mo per Commercial lot",
	},
	{
		"id": ORD_HEAVY_IND_SUBSIDY,
		"label": "Heavy Industry Subsidies",
		"icon": "ind",
		"accent": Color(0.851, 0.467, 0.024), # #D97706
		"upside": "+15% Industrial demand & +15% goods output",
		"downside": "+25% Factory pollution radius & -$40/mo + -$8/factory",
	},
	{
		"id": ORD_FREE_TRANSIT,
		"label": "Free Public Transit",
		"icon": "bus_stop",
		"accent": Color(0.051, 0.580, 0.533), # #0D9488
		"upside": "50% base Bus Stop relief & +8% Res/Com demand",
		"downside": "+65% Transit department upkeep",
	},
	{
		"id": ORD_CLEAN_AIR,
		"label": "Clean Air Mandate",
		"icon": "recycling",
		"accent": Color(0.086, 0.639, 0.290), # #16A34A
		"upside": "-25% Factory pollution radius & unlocks Grade 3 Clean-Tech policy",
		"downside": "-$30/mo base + -$10/mo per Factory",
	},
]

const PROGRESSION_RULES := {
	"residential": [
		{ "tier": 1, "name": "Detached Homes", "max_merge": 1 },
		{
			"tier": 2, "name": "Townhouses & Manors", "max_merge": 2,
			"pop_casual": 48, "pop_expert": 72,
			"buildings_min": 6,
			"health_casual": 45.0, "health_expert": 55.0,
			"require_basic_civic": true,
		},
		{
			"tier": 3, "name": "Urban Apartments", "max_merge": 2,
			"pop_casual": 180, "pop_expert": 250,
			"buildings_min": 16,
			"health_casual": 60.0, "health_expert": 60.0,
			"edu_casual": 45.0, "edu_expert": 45.0,
			"require_avenue_or_transit_park": true,
		},
	],
	"commercial": [
		{ "tier": 1, "name": "Neighborhood Retail", "max_merge": 1 },
		{
			"tier": 2, "name": "Community Retail & Plazas", "max_merge": 2,
			"pop_casual": 60, "pop_expert": 90,
			"buildings_min": 4,
			"require_safety_or_transit": true,
		},
		{
			"tier": 3, "name": "Mid-Rise Business District", "max_merge": 3,
			"pop_casual": 180, "pop_expert": 260,
			"buildings_min": 10,
			"edu_casual": 45.0, "edu_expert": 55.0,
			"require_avenue_or_bus": true,
		},
		{
			"tier": 4, "name": "Downtown High-Rise", "max_merge": 3,
			"pop_casual": 400, "pop_expert": 550,
			"buildings_min": 20,
			"edu_casual": 65.0, "edu_expert": 75.0,
			"require_port_or_airport": true,
			"min_suitability": 0.78,
		},
	],
	"industrial": [
		{ "grade": 1, "name": "Heavy Manufacturing", "poll_mult": 1.0, "goods_mult": 1.0 },
		{
			"grade": 2, "name": "Modern Light Industry", "poll_mult": 0.75, "goods_mult": 1.0,
			"edu_casual": 50.0, "edu_expert": 60.0,
			"require_sanitation": true,
		},
		{
			"grade": 3, "name": "Clean-Tech & R&D Campus", "poll_mult": 0.55, "goods_mult": 1.10,
			"edu_casual": 70.0, "edu_expert": 80.0,
			"require_sanitation": true,
			"require_transit_or_clean_air": true,
		},
	],
}

# Active ordinances: StringName -> bool
var active_ordinances: Dictionary = {}

var difficulty: Difficulty = Difficulty.CASUAL
var sandbox_instant_build: bool = false
var sim_speed: SimSpeed = SimSpeed.PAUSED
var funds: int = 22000
var month_count: int = 1

var last_income: int = 0
var last_expenses: int = 0
var net_cashflow: int = 0

var population: int = 0
var workers_available: int = 0
var total_jobs: int = 0
var industrial_goods: int = 0
var commercial_capacity: int = 0

# R / C / I Demand indices in range [-1.0, 1.0]
var demand_res: float = 0.45
var demand_com: float = 0.25
var demand_ind: float = 0.50

# Civic Ratings (0.0 .. 100.0) & rolling history
const CIVIC_SMOOTHING_RATE := 0.08
const CIVIC_HISTORY_MAX_MONTHS := 60
const BASELINE_HEALTH_TARGET := 40.0
const BASELINE_EDUCATION_TARGET := 20.0

var health_rating: float = 50.0
var education_rating: float = 35.0
var health_trend_delta: float = 0.0
var education_trend_delta: float = 0.0
var civic_history: Array[Dictionary] = []

const DEPT_UTILITIES := &"utilities"
const DEPT_HEALTH_SAFETY := &"health_safety"
const DEPT_EDUCATION := &"education"
const DEPT_TRANSIT := &"transit"

const DEFAULT_TAX_RATE := 0.10
const MIN_TAX_RATE := 0.05
const MAX_TAX_RATE := 0.20

const DEFAULT_DEPT_FUNDING := 1.00
const MIN_DEPT_FUNDING := 0.50
const MAX_DEPT_FUNDING := 1.25

# Zone tax rates in [0.05, 0.20] (default 0.10 = 10%)
var tax_rate_res: float = DEFAULT_TAX_RATE
var tax_rate_com: float = DEFAULT_TAX_RATE
var tax_rate_ind: float = DEFAULT_TAX_RATE

# Department funding ratios in [0.50, 1.25] (default 1.00 = 100%)
var department_funding: Dictionary = {
	DEPT_UTILITIES: DEFAULT_DEPT_FUNDING,
	DEPT_HEALTH_SAFETY: DEFAULT_DEPT_FUNDING,
	DEPT_EDUCATION: DEFAULT_DEPT_FUNDING,
	DEPT_TRANSIT: DEFAULT_DEPT_FUNDING,
}

# Tracks capacity currently consumed per ServiceInstance.id
var service_used_capacity: Dictionary = {} # int -> int

# Centralized Water Treatment Plant supply pools per road island (feeds Water Towers)
var water_plant_pool_capacity: Dictionary = {} # road_island_id (int) -> int
var water_plant_pool_used: Dictionary = {} # road_island_id (int) -> int
var water_tower_plant_draw: Dictionary = {} # tower service_id (int) -> int
var building_has_water: Dictionary = {} # building_id (int) -> bool

# Connected Power Grid state (Roads + Parcels + Parks/Farms + Buildings + Services)
var island_power_grid: Dictionary = {} # road_island_id (int) -> power_grid_id (int)
var parcel_power_grid: Dictionary = {} # parcel_id (int) -> power_grid_id (int)
var service_power_grid: Dictionary = {} # service_id (int) -> power_grid_id (int)
var power_grid_capacity: Dictionary = {} # power_grid_id (int) -> int
var power_grid_used: Dictionary = {} # power_grid_id (int) -> int
var building_has_power: Dictionary = {} # building_id (int) -> bool

var _tick_timer: float = 0.0


func _ready() -> void:
	BuildingCatalog.ensure_initialized()
	funds = starting_funds
	_auto_resolve_references.call_deferred()


func _auto_resolve_references() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	if road_network == null:
		road_network = root.find_child("RoadNetwork", true, false) as RoadNetwork
	if zone_manager == null:
		zone_manager = root.find_child("ZoneManager", true, false) as ZoneManager
	if building_manager == null:
		building_manager = root.find_child("BuildingManager", true, false) as BuildingManager
	if service_manager == null:
		service_manager = root.find_child("ServiceBuildingManager", true, false) as ServiceBuildingManager
	if traffic_manager == null:
		traffic_manager = root.find_child("TrafficManager", true, false) as TrafficManager
	if traffic_visualizer == null:
		traffic_visualizer = root.find_child("TrafficVisualizer", true, false) as TrafficVisualizer
	if traffic_visualizer == null:
		traffic_visualizer = TrafficVisualizer.new()
		traffic_visualizer.name = "TrafficVisualizer"
		root.add_child.call_deferred(traffic_visualizer)
	if traffic_visualizer != null:
		traffic_visualizer.road_network = road_network
		traffic_visualizer.zone_manager = zone_manager
		traffic_visualizer.service_manager = service_manager
		traffic_visualizer.economy_manager = self
		traffic_visualizer.traffic_manager = traffic_manager


func _process(delta: float) -> void:
	if sim_speed == SimSpeed.PAUSED:
		return

	var speed_mult := 1.0 if sim_speed == SimSpeed.NORMAL else 2.5
	_tick_timer += delta * speed_mult
	if _tick_timer >= tick_interval:
		_tick_timer -= tick_interval
		run_economic_tick()


# ==============================================================================
# Difficulty Rules & Tax / Department Budget Hooks
# ==============================================================================

func get_mode_rules() -> Dictionary:
	match difficulty:
		Difficulty.SANDBOX:
			return {
				"starting_funds": starting_funds,
				"unlimited_funds": true,
				"free_construction": true,
				"upkeep_multiplier": 0.0,
				"refund_ratio": 0.0,
				"debt_interest_rate": 0.0,
				"debt_construction_limit": -INF,
				"res_pollution_cap": 0.72,
				"congestion_threshold": 0.85,
				"require_civic_for_merge": false,
				"tax_demand_sensitivity": 0.0,
				"civic_decay_mult": 0.5,
				"edu_merge_2x_min": 0.0,
				"edu_merge_3x_min": 0.0,
			}
		Difficulty.EXPERT:
			return {
				"starting_funds": expert_starting_funds,
				"unlimited_funds": false,
				"free_construction": false,
				"upkeep_multiplier": 1.30,
				"refund_ratio": 0.25,
				"debt_interest_rate": 0.05,
				"debt_construction_limit": -2500,
				"res_pollution_cap": 0.55,
				"congestion_threshold": 0.70,
				"require_civic_for_merge": true,
				"tax_demand_sensitivity": 1.5,
				"civic_decay_mult": 1.35,
				"edu_merge_2x_min": 50.0,
				"edu_merge_3x_min": 75.0,
			}
		_:
			return {
				"starting_funds": starting_funds,
				"unlimited_funds": false,
				"free_construction": false,
				"upkeep_multiplier": 1.0,
				"refund_ratio": 0.50,
				"debt_interest_rate": 0.0,
				"debt_construction_limit": -INF,
				"res_pollution_cap": 0.72,
				"congestion_threshold": 0.85,
				"require_civic_for_merge": false,
				"tax_demand_sensitivity": 1.0,
				"civic_decay_mult": 1.0,
				"edu_merge_2x_min": 40.0,
				"edu_merge_3x_min": 65.0,
			}


func is_sandbox() -> bool:
	return difficulty == Difficulty.SANDBOX


func is_expert() -> bool:
	return difficulty == Difficulty.EXPERT


func is_instant_build_active() -> bool:
	return difficulty == Difficulty.SANDBOX and sandbox_instant_build


func set_sandbox_instant_build(enabled: bool) -> void:
	sandbox_instant_build = enabled
	if is_instant_build_active() and building_manager != null:
		recalculate_service_loads()
		building_manager.develop_instant_build_zones()
		recalculate_service_loads()
		economy_updated.emit()


func get_congestion_threshold() -> float:
	return float(get_mode_rules()["congestion_threshold"])


func get_tax_demand_sensitivity() -> float:
	return float(get_mode_rules()["tax_demand_sensitivity"])


func get_zone_tax_rate(zone_key: String) -> float:
	match zone_key:
		"res": return tax_rate_res
		"com": return tax_rate_com
		"ind": return tax_rate_ind
	return DEFAULT_TAX_RATE


func set_zone_tax_rate(zone_key: String, rate: float) -> void:
	var clamped := clampf(rate, MIN_TAX_RATE, MAX_TAX_RATE)
	match zone_key:
		"res": tax_rate_res = clamped
		"com": tax_rate_com = clamped
		"ind": tax_rate_ind = clamped
	_recalculate_demand()
	economy_updated.emit()


func get_tax_demand_modifier(zone_key: String) -> float:
	var sens := get_tax_demand_sensitivity()
	if is_zero_approx(sens):
		return 0.0
	var delta := DEFAULT_TAX_RATE - get_zone_tax_rate(zone_key) # +0.05 at 5%, -0.10 at 20%
	return delta * 3.6 * sens


func get_department_for_category(cat: BuildingSpec.Category) -> StringName:
	match cat:
		BuildingSpec.Category.UTILITIES:
			return DEPT_UTILITIES
		BuildingSpec.Category.HEALTH, BuildingSpec.Category.SAFETY:
			return DEPT_HEALTH_SAFETY
		BuildingSpec.Category.EDUCATION, BuildingSpec.Category.CIVIC:
			return DEPT_EDUCATION
		BuildingSpec.Category.TRANSIT:
			return DEPT_TRANSIT
	return DEPT_UTILITIES


func get_department_funding(dept_key: StringName) -> float:
	return clampf(float(department_funding.get(dept_key, DEFAULT_DEPT_FUNDING)), MIN_DEPT_FUNDING, MAX_DEPT_FUNDING)


func set_department_funding(dept_key: StringName, ratio: float) -> void:
	department_funding[dept_key] = clampf(ratio, MIN_DEPT_FUNDING, MAX_DEPT_FUNDING)
	recalculate_service_loads()
	if dept_key == DEPT_TRANSIT and traffic_manager != null:
		traffic_manager.simulate_traffic()
	economy_updated.emit()


func get_department_capacity_multiplier(dept_key: StringName) -> float:
	var f := get_department_funding(dept_key)
	if f <= 1.0:
		return f # Linear underfunding: 50% -> 0.50x
	return 1.0 + (f - 1.0) * 0.60 # Diminishing overfunding: 125% -> 1.15x


func get_department_radius_multiplier(dept_key: StringName) -> float:
	var f := get_department_funding(dept_key)
	if f <= 1.0:
		return 0.70 + (f - 0.50) * 0.60 # 50% -> 0.70x, 100% -> 1.00x
	return 1.0 + (f - 1.0) * 0.60 # 125% -> 1.15x


func get_effective_service_capacity(s: ServiceBuildingManager.ServiceInstance) -> int:
	if s == null or s.spec == null:
		return s.capacity if s != null else 0
	var dept := get_department_for_category(s.spec.category)
	return maxi(1, int(round(float(s.capacity) * get_department_capacity_multiplier(dept))))


func get_effective_service_radius(s: ServiceBuildingManager.ServiceInstance) -> float:
	if s == null or s.spec == null:
		return s.coverage_radius if s != null else 0.0
	var dept := get_department_for_category(s.spec.category)
	return s.coverage_radius * get_department_radius_multiplier(dept)


func get_effective_service_upkeep(s: ServiceBuildingManager.ServiceInstance) -> int:
	if s == null or s.spec == null:
		return 0
	var upkeep_mult := float(get_mode_rules()["upkeep_multiplier"])
	if upkeep_mult <= 0.0:
		return 0
	var dept := get_department_for_category(s.spec.category)
	var fund := get_department_funding(dept)
	return int(round(float(s.upkeep) * upkeep_mult * fund))


# ==============================================================================
# Civic Ratings (Health & Education)
# ==============================================================================

func get_education_pollution_multiplier() -> float:
	return lerpf(1.05, 0.60, education_rating / 100.0)


func get_education_commercial_multiplier() -> float:
	return 1.0 + maxf(0.0, (education_rating - 50.0) / 50.0) * 0.15


func get_health_workforce_multiplier() -> float:
	return lerpf(0.82, 1.15, health_rating / 100.0)


func get_health_demand_modifier() -> float:
	return lerpf(-0.15, 0.12, health_rating / 100.0)


func can_merge_by_education(target_merge_count: int) -> bool:
	var rules := get_mode_rules()
	if target_merge_count == 2:
		return education_rating >= float(rules.get("edu_merge_2x_min", 0.0))
	if target_merge_count >= 3:
		return education_rating >= float(rules.get("edu_merge_3x_min", 0.0))
	return true


# ==============================================================================
# City Progression & Building Density Tiers
# ==============================================================================

func evaluate_zone_progression(zone_type: ZoneManager.ZoneType, parcel: ZoneManager.Parcel = null) -> Dictionary:
	var expert := is_expert()
	var sandbox := is_sandbox()
	var island_id := _get_parcel_island(parcel) if parcel != null else -1

	match zone_type:
		ZoneManager.ZoneType.RESIDENTIAL:
			var tiers: Array = PROGRESSION_RULES["residential"]
			if sandbox:
				return {
					"tier": 3,
					"tier_name": tiers[2]["name"],
					"max_merge": 2,
					"clean_grade": 1,
					"next_hint": "All tiers unlocked (Sandbox)",
				}

			var res_count := _count_buildings_of_zone(ZoneManager.ZoneType.RESIDENTIAL)
			var current_tier := 1
			var max_merge := 1

			# Evaluate Tier 2
			var t2: Dictionary = tiers[1]
			var pop2 := int(t2["pop_expert" if expert else "pop_casual"])
			var hp2 := float(t2["health_expert" if expert else "health_casual"])
			var has_civic := _has_any_domain_on_island(island_id, [
				BuildingSpec.ServiceDomain.POLICE,
				BuildingSpec.ServiceDomain.FIRE,
				BuildingSpec.ServiceDomain.EDUCATION,
				BuildingSpec.ServiceDomain.HEALTH,
			])
			if population >= pop2 and res_count >= int(t2["buildings_min"]) and health_rating >= hp2 and (parcel == null or has_civic):
				current_tier = 2
				max_merge = int(t2["max_merge"])
			else:
				var missing: Array[String] = []
				if population < pop2:
					missing.append("Pop %d/%d" % [population, pop2])
				if res_count < int(t2["buildings_min"]):
					missing.append("Homes %d/%d" % [res_count, int(t2["buildings_min"])])
				if health_rating < hp2:
					missing.append("Health %d%%" % int(hp2))
				if parcel != null and not has_civic:
					missing.append("Civic service")
				return {
					"tier": current_tier,
					"tier_name": tiers[0]["name"],
					"max_merge": max_merge,
					"clean_grade": 1,
					"next_hint": "Tier 2 (%s): %s" % [t2["name"], ", ".join(missing)],
				}

			# Evaluate Tier 3
			var t3: Dictionary = tiers[2]
			var pop3 := int(t3["pop_expert" if expert else "pop_casual"])
			var hp3 := float(t3["health_expert" if expert else "health_casual"])
			var edu3 := float(t3["edu_expert" if expert else "edu_casual"])
			var has_infra := (parcel == null) or _has_avenue_frontage(parcel) or (_has_active_bus_stop(parcel.center, island_id) and _is_near_park(parcel.center, 32.0))
			if population >= pop3 and res_count >= int(t3["buildings_min"]) and health_rating >= hp3 and education_rating >= edu3 and has_infra:
				return {
					"tier": 3,
					"tier_name": t3["name"],
					"max_merge": int(t3["max_merge"]),
					"clean_grade": 1,
					"next_hint": "Max density unlocked",
				}

			var missing3: Array[String] = []
			if population < pop3:
				missing3.append("Pop %d/%d" % [population, pop3])
			if res_count < int(t3["buildings_min"]):
				missing3.append("Homes %d/%d" % [res_count, int(t3["buildings_min"])])
			if health_rating < hp3:
				missing3.append("Health %d%%" % int(hp3))
			if education_rating < edu3:
				missing3.append("Edu %d%%" % int(edu3))
			if not has_infra:
				missing3.append("4-Lane Ave or Bus+Park")
			return {
				"tier": current_tier,
				"tier_name": t2["name"],
				"max_merge": max_merge,
				"clean_grade": 1,
				"next_hint": "Tier 3 (%s): %s" % [t3["name"], ", ".join(missing3)],
			}

		ZoneManager.ZoneType.COMMERCIAL:
			var tiers: Array = PROGRESSION_RULES["commercial"]
			if sandbox:
				return {
					"tier": 4,
					"tier_name": tiers[3]["name"],
					"max_merge": 3,
					"clean_grade": 1,
					"next_hint": "All tiers unlocked (Sandbox)",
				}

			var com_count := _count_buildings_of_zone(ZoneManager.ZoneType.COMMERCIAL)

			# Tier 2
			var t2: Dictionary = tiers[1]
			var pop2 := int(t2["pop_expert" if expert else "pop_casual"])
			var has_cov2 := (parcel == null) or _has_any_domain_on_island(island_id, [
				BuildingSpec.ServiceDomain.POLICE,
				BuildingSpec.ServiceDomain.FIRE,
				BuildingSpec.ServiceDomain.TRANSIT,
			])
			if population < pop2 or com_count < int(t2["buildings_min"]) or not has_cov2:
				var m2: Array[String] = []
				if population < pop2:
					m2.append("Pop %d/%d" % [population, pop2])
				if com_count < int(t2["buildings_min"]):
					m2.append("Shops %d/%d" % [com_count, int(t2["buildings_min"])])
				if not has_cov2:
					m2.append("Police/Fire/Transit")
				return {
					"tier": 1,
					"tier_name": tiers[0]["name"],
					"max_merge": 1,
					"clean_grade": 1,
					"next_hint": "Tier 2 (%s): %s" % [t2["name"], ", ".join(m2)],
				}

			# Tier 3
			var t3: Dictionary = tiers[2]
			var pop3 := int(t3["pop_expert" if expert else "pop_casual"])
			var edu3 := float(t3["edu_expert" if expert else "edu_casual"])
			var has_infra3 := (parcel == null) or _has_avenue_frontage(parcel) or _has_active_bus_stop(parcel.center, island_id)
			if population < pop3 or com_count < int(t3["buildings_min"]) or education_rating < edu3 or not has_infra3:
				var m3: Array[String] = []
				if population < pop3:
					m3.append("Pop %d/%d" % [population, pop3])
				if com_count < int(t3["buildings_min"]):
					m3.append("Shops %d/%d" % [com_count, int(t3["buildings_min"])])
				if education_rating < edu3:
					m3.append("Edu %d%%" % int(edu3))
				if not has_infra3:
					m3.append("4-Lane Ave or Bus Stop")
				return {
					"tier": 2,
					"tier_name": t2["name"],
					"max_merge": 2,
					"clean_grade": 1,
					"next_hint": "Tier 3 (%s): %s" % [t3["name"], ", ".join(m3)],
				}

			# Tier 4
			var t4: Dictionary = tiers[3]
			var pop4 := int(t4["pop_expert" if expert else "pop_casual"])
			var edu4 := float(t4["edu_expert" if expert else "edu_casual"])
			var has_hub := (island_id == -1 and parcel == null) or _has_any_spec_on_island(island_id, [&"port", &"airport"])
			var suit_ok := true
			if parcel != null:
				suit_ok = float(evaluate_parcel_suitability(parcel).get("score", 0.0)) >= float(t4["min_suitability"])
			if population >= pop4 and com_count >= int(t4["buildings_min"]) and education_rating >= edu4 and has_hub and suit_ok:
				return {
					"tier": 4,
					"tier_name": t4["name"],
					"max_merge": 3,
					"clean_grade": 1,
					"next_hint": "Downtown skyscrapers unlocked",
				}

			var m4: Array[String] = []
			if population < pop4:
				m4.append("Pop %d/%d" % [population, pop4])
			if com_count < int(t4["buildings_min"]):
				m4.append("Shops %d/%d" % [com_count, int(t4["buildings_min"])])
			if education_rating < edu4:
				m4.append("Edu %d%%" % int(edu4))
			if not has_hub:
				m4.append("Port or Airport")
			if not suit_ok:
				m4.append("Suitability 78%+")
			return {
				"tier": 3,
				"tier_name": t3["name"],
				"max_merge": 3,
				"clean_grade": 1,
				"next_hint": "Tier 4 (%s): %s" % [t4["name"], ", ".join(m4)],
			}

		ZoneManager.ZoneType.INDUSTRIAL:
			var grades: Array = PROGRESSION_RULES["industrial"]
			if sandbox:
				return {
					"tier": 1,
					"tier_name": grades[2]["name"],
					"max_merge": 2,
					"clean_grade": 3,
					"next_hint": "Clean-Tech R&D unlocked (Sandbox)",
				}

			var g2: Dictionary = grades[1]
			var edu2 := float(g2["edu_expert" if expert else "edu_casual"])
			var has_sanitation := (parcel == null) or _has_any_domain_on_island(island_id, [BuildingSpec.ServiceDomain.SANITATION])
			if education_rating < edu2 or not has_sanitation:
				var mg2: Array[String] = []
				if education_rating < edu2:
					mg2.append("Edu %d%%" % int(edu2))
				if not has_sanitation:
					mg2.append("Recycling Plant")
				return {
					"tier": 1,
					"tier_name": grades[0]["name"],
					"max_merge": 2,
					"clean_grade": 1,
					"next_hint": "Grade 2 (%s): %s" % [g2["name"], ", ".join(mg2)],
				}

			var g3: Dictionary = grades[2]
			var edu3 := float(g3["edu_expert" if expert else "edu_casual"])
			var has_transit_or_ord := is_ordinance_active(ORD_CLEAN_AIR) or (parcel == null) or _has_industrial_transit_on_island(island_id)
			if education_rating >= edu3 and has_sanitation and has_transit_or_ord:
				return {
					"tier": 1,
					"tier_name": g3["name"],
					"max_merge": 2,
					"clean_grade": 3,
					"next_hint": "Clean-Tech R&D active (-45% pollution, +10% goods)",
				}

			var mg3: Array[String] = []
			if education_rating < edu3:
				mg3.append("Edu %d%%" % int(edu3))
			if not has_transit_or_ord:
				mg3.append("Transit network or Clean Air policy")
			return {
				"tier": 1,
				"tier_name": g2["name"],
				"max_merge": 2,
				"clean_grade": 2,
				"next_hint": "Grade 3 (%s): %s" % [g3["name"], ", ".join(mg3)],
			}

	return { "tier": 1, "tier_name": "", "max_merge": 1, "clean_grade": 1, "next_hint": "" }


func get_building_stats(zone_type: ZoneManager.ZoneType, merge_count: int, tier_level: int = 1) -> Dictionary:
	var m := maxi(1, merge_count)
	match zone_type:
		ZoneManager.ZoneType.RESIDENTIAL:
			var t := clampi(tier_level, 1, 3)
			var is_merged := m >= 2
			if t == 1:
				return {
					"pop": 14 if is_merged else 8,
					"jobs": 0,
					"com_cap": 0,
					"goods": 0,
					"base_tax": 40.0 if is_merged else 24.0,
					"service_load": 14 if is_merged else 8,
				}
			if t == 2:
				return {
					"pop": 22 if is_merged else 14,
					"jobs": 0,
					"com_cap": 0,
					"goods": 0,
					"base_tax": 60.0 if is_merged else 40.0,
					"service_load": 20 if is_merged else 14,
				}
			return {
				"pop": 36 if is_merged else 22,
				"jobs": 0,
				"com_cap": 0,
				"goods": 0,
				"base_tax": 95.0 if is_merged else 62.0,
				"service_load": 32 if is_merged else 20,
			}

		ZoneManager.ZoneType.COMMERCIAL:
			var t := clampi(tier_level, 1, 4)
			var mc := clampi(m, 1, 3)
			var jobs := 6
			var cap := 10
			var tax := 36.0
			var load := 10
			match t:
				1:
					if mc == 2:
						jobs = 11; cap = 18; tax = 62.0; load = 18
					elif mc >= 3:
						jobs = 16; cap = 26; tax = 88.0; load = 26
				2:
					if mc == 1:
						jobs = 10; cap = 16; tax = 54.0; load = 15
					elif mc == 2:
						jobs = 16; cap = 26; tax = 82.0; load = 22
					else:
						jobs = 22; cap = 36; tax = 114.0; load = 30
				3:
					if mc == 1:
						jobs = 15; cap = 24; tax = 80.0; load = 22
					elif mc == 2:
						jobs = 24; cap = 38; tax = 122.0; load = 34
					else:
						jobs = 32; cap = 50; tax = 162.0; load = 44
				_:
					if mc == 1:
						jobs = 24; cap = 38; tax = 128.0; load = 32
					elif mc == 2:
						jobs = 34; cap = 54; tax = 180.0; load = 44
					else:
						jobs = 46; cap = 72; tax = 245.0; load = 56
			return {
				"pop": 0,
				"jobs": jobs,
				"com_cap": cap,
				"goods": 0,
				"base_tax": tax,
				"service_load": load,
			}

		ZoneManager.ZoneType.INDUSTRIAL:
			var g := clampi(tier_level, 1, 3)
			var is_merged := m >= 2
			var goods_mult := 1.10 if g >= 3 else 1.0
			var base_goods := 34.0 if is_merged else 14.0
			var tax := 0.0
			if is_merged:
				tax = 124.0 if g >= 3 else (108.0 if g == 2 else 96.0)
			else:
				tax = 58.0 if g >= 3 else (50.0 if g == 2 else 44.0)
			return {
				"pop": 0,
				"jobs": 24 if is_merged else 10,
				"com_cap": 0,
				"goods": int(round(base_goods * goods_mult)),
				"base_tax": tax,
				"service_load": 36 if is_merged else 16,
			}

	return { "pop": 0, "jobs": 0, "com_cap": 0, "goods": 0, "base_tax": 0.0, "service_load": 0 }


func get_building_economy_stats(b: BuildingManager.BuildingInstance) -> Dictionary:
	if b == null or b.is_abandoned:
		return { "pop": 0, "jobs": 0, "com_cap": 0, "goods": 0, "base_tax": 0.0, "service_load": 0 }
	return get_building_stats(b.zone_type, b.merge_count, b.tier_level)


func _get_residential_pop(b: BuildingManager.BuildingInstance) -> int:
	return int(get_building_economy_stats(b)["pop"])


func _get_commercial_base_tax(b: BuildingManager.BuildingInstance) -> float:
	return float(get_building_economy_stats(b)["base_tax"])


func _get_domain_load_ratio(domain: BuildingSpec.ServiceDomain) -> float:
	if service_manager == null:
		return 0.0
	var total_cap := 0
	var total_used := 0
	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if s.spec != null and s.spec.service_domain == domain:
			total_cap += get_effective_service_capacity(s)
			total_used += int(service_used_capacity.get(s.id, 0))
	if total_cap <= 0:
		return 0.0
	return float(total_used) / float(total_cap)


func _is_point_covered_by_spec(pt: Vector2, island_id: int, target_spec_id: StringName) -> bool:
	if service_manager == null or island_id == -1:
		return false
	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if s.spec_id != target_spec_id:
			continue
		if _get_service_island(s) != island_id:
			continue
		if pt.distance_to(s.center) <= get_effective_service_radius(s):
			return true
	return false


func _compute_education_target() -> float:
	if building_manager == null or road_network == null:
		return BASELINE_EDUCATION_TARGET

	var total_pop := 0.0
	var school_covered_pop := 0.0
	var library_covered_pop := 0.0
	var dual_covered_pop := 0.0

	var edu_funding := get_department_funding(DEPT_EDUCATION)
	var edu_load_ratio := _get_domain_load_ratio(BuildingSpec.ServiceDomain.EDUCATION)
	var capacity_efficiency := clampf(1.0 / maxf(1.0, edu_load_ratio), 0.35, 1.0)

	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		if b.is_abandoned or b.zone_type != ZoneManager.ZoneType.RESIDENTIAL:
			continue
		var pop := float(_get_residential_pop(b))
		total_pop += pop

		var island_id := _get_building_island(b)
		var has_school := _is_point_covered_by_spec(b.center, island_id, &"school")
		var has_library := _is_point_covered_by_spec(b.center, island_id, &"library")

		if has_school:
			school_covered_pop += pop
		if has_library:
			library_covered_pop += pop
		if has_school and has_library:
			dual_covered_pop += pop

	if total_pop <= 0.0:
		return BASELINE_EDUCATION_TARGET

	var school_ratio := school_covered_pop / total_pop
	var library_ratio := library_covered_pop / total_pop
	var synergy_ratio := dual_covered_pop / total_pop

	var coverage_score := (school_ratio * 55.0 * capacity_efficiency) \
		+ (library_ratio * 20.0 * capacity_efficiency) \
		+ (synergy_ratio * 15.0)
	var funding_modifier := (edu_funding - 1.0) * 40.0

	return clampf(BASELINE_EDUCATION_TARGET * 0.5 + coverage_score + funding_modifier, 0.0, 100.0)


func _compute_health_target() -> float:
	if building_manager == null or road_network == null:
		return BASELINE_HEALTH_TARGET

	var park_buildings: Array[BuildingManager.BuildingInstance] = []
	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		if b.zone_type == ZoneManager.ZoneType.PARK:
			park_buildings.append(b)

	var total_pop := 0.0
	var hospital_covered_pop := 0.0
	var utility_clean_pop := 0.0
	var park_near_pop := 0.0
	var weighted_pollution_sum := 0.0

	var health_funding := get_department_funding(DEPT_HEALTH_SAFETY)
	var health_load_ratio := _get_domain_load_ratio(BuildingSpec.ServiceDomain.HEALTH)
	var hospital_efficiency := clampf(1.0 / maxf(1.0, health_load_ratio), 0.35, 1.0)

	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		if b.is_abandoned or b.zone_type != ZoneManager.ZoneType.RESIDENTIAL:
			continue
		var pop := float(_get_residential_pop(b))
		var load_needed := get_building_service_load(b.zone_type, b.merge_count, b.tier_level)
		total_pop += pop

		var island_id := _get_building_island(b)
		if _is_point_covered_by_spec(b.center, island_id, &"hospital"):
			hospital_covered_pop += pop

		var b_poly := _get_building_polygon(b)
		var has_water := has_building_water(b)
		var has_sanitation := _find_best_service_provider(b.center, island_id, BuildingSpec.ServiceDomain.SANITATION, load_needed, b_poly) != null
		if has_water and has_sanitation:
			utility_clean_pop += pop
		elif has_water:
			utility_clean_pop += pop * 0.5

		for park: BuildingManager.BuildingInstance in park_buildings:
			var equiv_rad := sqrt(maxf(36.0, park.area_sq_m) / PI)
			if b.center.distance_to(park.center) - equiv_rad <= 28.0:
				park_near_pop += pop
				break

		var local_pollution := clampf(_sample_pollution_at(b.center) / 50.0, 0.0, 1.0)
		weighted_pollution_sum += local_pollution * pop

	if total_pop <= 0.0:
		return BASELINE_HEALTH_TARGET

	var hospital_ratio := hospital_covered_pop / total_pop
	var utility_ratio := utility_clean_pop / total_pop
	var park_ratio := park_near_pop / total_pop
	var avg_pollution := weighted_pollution_sum / total_pop

	var gross_health := 30.0 \
		+ (hospital_ratio * 35.0 * hospital_efficiency) \
		+ (utility_ratio * 25.0) \
		+ (park_ratio * 10.0)
	var pollution_penalty := avg_pollution * 45.0
	var funding_modifier := (health_funding - 1.0) * 30.0

	return clampf(gross_health - pollution_penalty + funding_modifier, 0.0, 100.0)


func _update_civic_ratings() -> void:
	var prev_health := health_rating
	var prev_edu := education_rating

	var target_edu := _compute_education_target()
	var target_health := _compute_health_target()

	var rules := get_mode_rules()
	var decay_mult := float(rules.get("civic_decay_mult", 1.0))
	var edu_rate := CIVIC_SMOOTHING_RATE * (decay_mult if target_edu < education_rating else 1.0)
	var health_rate := CIVIC_SMOOTHING_RATE * (decay_mult if target_health < health_rating else 1.0)

	education_rating = clampf(lerpf(education_rating, target_edu, edu_rate), 0.0, 100.0)
	health_rating = clampf(lerpf(health_rating, target_health, health_rate), 0.0, 100.0)

	health_trend_delta = health_rating - prev_health
	education_trend_delta = education_rating - prev_edu

	civic_history.append({
		"month": month_count,
		"health": snappedf(health_rating, 0.1),
		"education": snappedf(education_rating, 0.1),
	})
	if civic_history.size() > CIVIC_HISTORY_MAX_MONTHS:
		civic_history.pop_front()

	civic_ratings_updated.emit(health_rating, education_rating, health_trend_delta, education_trend_delta)


# ==============================================================================
# Ordinances
# ==============================================================================

func is_ordinance_active(ord_id: StringName) -> bool:
	return bool(active_ordinances.get(ord_id, false))


func set_ordinance_active(ord_id: StringName, enabled: bool) -> void:
	if enabled:
		active_ordinances[ord_id] = true
	else:
		active_ordinances.erase(ord_id)

	recalculate_service_loads()
	if ord_id == ORD_FREE_TRANSIT and traffic_manager != null:
		traffic_manager.simulate_traffic()
	_recalculate_demand()
	economy_updated.emit()


func get_ordinance_monthly_impact(ord_id: StringName) -> int:
	var pop := 0
	var com_count := 0
	var ind_small := 0
	var ind_large := 0
	if building_manager:
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				continue
			match b.zone_type:
				ZoneManager.ZoneType.RESIDENTIAL:
					pop += _get_residential_pop(b)
				ZoneManager.ZoneType.COMMERCIAL:
					com_count += 1
				ZoneManager.ZoneType.INDUSTRIAL:
					if b.merge_count >= 2:
						ind_large += 1
					else:
						ind_small += 1

	match ord_id:
		ORD_PAID_PARKING:
			return pop * 2
		ORD_CARBON_LEVY:
			return ind_small * 18 + ind_large * 35
		ORD_TOURISM_TAX:
			var com_base := 0.0
			var com_mult := (tax_rate_com / DEFAULT_TAX_RATE) * get_education_commercial_multiplier()
			if building_manager:
				for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
					if not b.is_abandoned and b.zone_type == ZoneManager.ZoneType.COMMERCIAL:
						com_base += _get_commercial_base_tax(b) * com_mult
			if service_manager:
				for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
					if s.spec_id == &"airport":
						com_base += 180.0 * com_mult
			return int(round(com_base * 0.20))
		ORD_SMALL_BIZ_GRANT:
			return -(35 + com_count * 6)
		ORD_HEAVY_IND_SUBSIDY:
			return -(40 + (ind_small + ind_large) * 8)
		ORD_FREE_TRANSIT:
			var upkeep_mult := float(get_mode_rules()["upkeep_multiplier"])
			if upkeep_mult <= 0.0 or service_manager == null:
				return 0
			var trn_base := 0.0
			var trn_fund := get_department_funding(DEPT_TRANSIT)
			for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
				if s.spec != null and get_department_for_category(s.spec.category) == DEPT_TRANSIT:
					trn_base += float(s.upkeep) * upkeep_mult * trn_fund
			return -int(round(trn_base * 0.65))
		ORD_CLEAN_AIR:
			return -(30 + (ind_small + ind_large) * 10)
	return 0


func is_construction_locked_by_debt() -> bool:
	var rules := get_mode_rules()
	if bool(rules["unlimited_funds"]):
		return false
	var limit: float = float(rules["debt_construction_limit"])
	return limit > -INF and float(funds) < limit


func set_difficulty(new_difficulty: Difficulty) -> void:
	difficulty = new_difficulty
	if difficulty != Difficulty.SANDBOX:
		sandbox_instant_build = false
	difficulty_changed.emit(difficulty)


func set_sim_speed(new_speed: SimSpeed) -> void:
	if sim_speed == new_speed:
		return
	sim_speed = new_speed
	if building_manager:
		building_manager.auto_grow_enabled = (sim_speed != SimSpeed.PAUSED)
	speed_changed.emit(sim_speed)


func reset_economy() -> void:
	var rules := get_mode_rules()
	funds = int(rules["starting_funds"])
	month_count = 1
	last_income = 0
	last_expenses = 0
	net_cashflow = 0
	population = 0
	workers_available = 0
	total_jobs = 0
	industrial_goods = 0
	commercial_capacity = 0
	demand_res = 0.45
	demand_com = 0.25
	demand_ind = 0.50
	health_rating = 50.0
	education_rating = 35.0
	health_trend_delta = 0.0
	education_trend_delta = 0.0
	civic_history.clear()
	tax_rate_res = DEFAULT_TAX_RATE
	tax_rate_com = DEFAULT_TAX_RATE
	tax_rate_ind = DEFAULT_TAX_RATE
	department_funding = {
		DEPT_UTILITIES: DEFAULT_DEPT_FUNDING,
		DEPT_HEALTH_SAFETY: DEFAULT_DEPT_FUNDING,
		DEPT_EDUCATION: DEFAULT_DEPT_FUNDING,
		DEPT_TRANSIT: DEFAULT_DEPT_FUNDING,
	}
	service_used_capacity.clear()
	water_plant_pool_capacity.clear()
	water_plant_pool_used.clear()
	water_tower_plant_draw.clear()
	building_has_water.clear()
	island_power_grid.clear()
	parcel_power_grid.clear()
	service_power_grid.clear()
	power_grid_capacity.clear()
	power_grid_used.clear()
	building_has_power.clear()
	if traffic_manager:
		traffic_manager.clear_all()
	if traffic_visualizer:
		traffic_visualizer.clear_all()
	_tick_timer = 0.0
	civic_ratings_updated.emit(health_rating, education_rating, health_trend_delta, education_trend_delta)
	funds_changed.emit(funds, 0)
	economy_updated.emit()


func can_afford(cost: int) -> bool:
	if bool(get_mode_rules()["unlimited_funds"]):
		return true
	if is_construction_locked_by_debt():
		return false
	return funds >= cost


func spend(amount: int) -> bool:
	if bool(get_mode_rules()["unlimited_funds"]) or amount <= 0:
		return true
	if is_construction_locked_by_debt() or funds < amount:
		return false
	funds -= amount
	funds_changed.emit(funds, -amount)
	return true


func refund(amount: int) -> void:
	if bool(get_mode_rules()["unlimited_funds"]) or amount <= 0:
		return
	funds += amount
	funds_changed.emit(funds, amount)


func calculate_road_cost(a: Vector2, b: Vector2, tier: RoadNetwork.RoadTier = RoadNetwork.RoadTier.TWO_LANE) -> int:
	if bool(get_mode_rules()["free_construction"]):
		return 0
	var tier_mult := avenue_cost_multiplier if tier == RoadNetwork.RoadTier.FOUR_LANE else 1.0
	if road_network == null:
		return maxi(10, int(round(a.distance_to(b) * land_road_cost_per_unit * tier_mult)))

	var total_len := a.distance_to(b)
	var spans := road_network.compute_spans(a, b)
	var raw_cost := 0.0
	for span: Dictionary in spans:
		var span_len := total_len * (float(span["t1"]) - float(span["t0"]))
		if span["is_bridge"]:
			raw_cost += span_len * bridge_cost_per_unit
		else:
			raw_cost += span_len * land_road_cost_per_unit

	return maxi(10, int(round(raw_cost * tier_mult)))


func calculate_avenue_cost(a: Vector2, b: Vector2) -> int:
	return calculate_road_cost(a, b, RoadNetwork.RoadTier.FOUR_LANE)


func calculate_road_upgrade_cost(a: Vector2, b: Vector2) -> int:
	if bool(get_mode_rules()["free_construction"]):
		return 0
	var two_lane_cost := calculate_road_cost(a, b, RoadNetwork.RoadTier.TWO_LANE)
	var four_lane_cost := calculate_avenue_cost(a, b)
	return maxi(10, four_lane_cost - two_lane_cost)


func get_road_refund(a: Vector2, b: Vector2, tier: RoadNetwork.RoadTier = RoadNetwork.RoadTier.TWO_LANE) -> int:
	var rules := get_mode_rules()
	if bool(rules["free_construction"]):
		return 0
	var ratio := float(rules["refund_ratio"])
	return maxi(5, int(round(float(calculate_road_cost(a, b, tier)) * ratio)))


func get_service_cost(spec_id: StringName) -> int:
	if bool(get_mode_rules()["free_construction"]):
		return 0
	var spec := BuildingCatalog.get_spec(spec_id)
	return spec.build_cost if spec != null else 0


func get_service_upgrade_cost(srv: ServiceBuildingManager.ServiceInstance) -> int:
	if srv == null or srv.spec == null:
		return 0
	if bool(get_mode_rules()["free_construction"]):
		return 0
	return srv.spec.get_upgrade_cost_from(srv.upgrade_level)


func get_service_refund(spec_id: StringName) -> int:
	var rules := get_mode_rules()
	if bool(rules["free_construction"]):
		return 0
	var spec := BuildingCatalog.get_spec(spec_id)
	if spec == null:
		return 0
	var ratio := minf(spec.refund_ratio, float(rules["refund_ratio"])) if is_expert() else spec.refund_ratio
	return int(round(float(spec.build_cost) * ratio))


func get_service_instance_refund(srv: ServiceBuildingManager.ServiceInstance) -> int:
	if srv == null or srv.spec == null:
		return 0
	var rules := get_mode_rules()
	if bool(rules["free_construction"]):
		return 0
	var ratio := minf(srv.spec.refund_ratio, float(rules["refund_ratio"])) if is_expert() else srv.spec.refund_ratio
	var total_invested := srv.spec.get_cumulative_cost(srv.upgrade_level)
	return int(round(float(total_invested) * ratio))


func calculate_park_cost(area_sq_m: float) -> int:
	if bool(get_mode_rules()["free_construction"]):
		return 0
	return maxi(50, int(round(area_sq_m * 2.5)))


func calculate_park_upkeep(area_sq_m: float) -> int:
	var mult := float(get_mode_rules()["upkeep_multiplier"])
	if mult <= 0.0:
		return 0
	return maxi(5, int(round(area_sq_m * 0.12 * mult)))


func calculate_farm_cost(area_sq_m: float) -> int:
	if bool(get_mode_rules()["free_construction"]):
		return 0
	return maxi(45, int(round(area_sq_m * 1.8)))


func calculate_farm_output(area_sq_m: float) -> Dictionary:
	return {
		"goods": maxi(4, int(round(area_sq_m / 24.0))),
		"jobs": maxi(3, int(round(area_sq_m / 36.0))),
		"tax": maxi(10, int(round(area_sq_m / 18.0))),
	}


func get_zone_demand(zone_type: ZoneManager.ZoneType) -> float:
	match zone_type:
		ZoneManager.ZoneType.RESIDENTIAL: return demand_res
		ZoneManager.ZoneType.COMMERCIAL: return demand_com
		ZoneManager.ZoneType.INDUSTRIAL: return demand_ind
	return 0.0


func get_desired_growth_count(zone_type: ZoneManager.ZoneType) -> int:
	var d := get_zone_demand(zone_type)
	if d < min_growth_demand:
		return 0
	if d >= 0.65:
		return 3
	if d >= 0.30:
		return 2
	return 1


func get_building_service_load(zone_type: ZoneManager.ZoneType, merge_count: int, tier_level: int = 1) -> int:
	if zone_type == ZoneManager.ZoneType.PARK or zone_type == ZoneManager.ZoneType.FARM:
		return 0
	var base_load := int(get_building_stats(zone_type, merge_count, tier_level)["service_load"])
	if base_load <= 0:
		return 8
	if zone_type == ZoneManager.ZoneType.COMMERCIAL and is_ordinance_active(ORD_TOURISM_TAX):
		return int(round(float(base_load) * 1.15))
	return base_load


func get_service_remaining_capacity(s: ServiceBuildingManager.ServiceInstance) -> int:
	var used: int = service_used_capacity.get(s.id, 0)
	return maxi(0, get_effective_service_capacity(s) - used)


func get_service_island(s: ServiceBuildingManager.ServiceInstance) -> int:
	return _get_service_island(s)


func get_water_pool_stats(island_id: int) -> Dictionary:
	if island_id == -1:
		return {
			"capacity": 0,
			"used": 0,
			"remaining": 0,
			"has_plant": false,
			"plant_count": 0,
			"tower_count": 0,
		}
	var cap := int(water_plant_pool_capacity.get(island_id, 0))
	var used := int(water_plant_pool_used.get(island_id, 0))
	var plant_count := 0
	var tower_count := 0
	if service_manager != null:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s.spec == null or s.spec.service_domain != BuildingSpec.ServiceDomain.WATER:
				continue
			if _get_service_island(s) != island_id:
				continue
			if s.spec_id == &"water_treatment_plant":
				plant_count += 1
			elif s.coverage_radius > 0.5:
				tower_count += 1
	return {
		"capacity": cap,
		"used": used,
		"remaining": maxi(0, cap - used),
		"has_plant": plant_count > 0,
		"plant_count": plant_count,
		"tower_count": tower_count,
	}


func get_water_tower_local_used(s: ServiceBuildingManager.ServiceInstance) -> int:
	if s == null:
		return 0
	var total_used: int = int(service_used_capacity.get(s.id, 0))
	var plant_draw: int = int(water_tower_plant_draw.get(s.id, 0))
	return maxi(0, total_used - plant_draw)


func get_water_tower_available_capacity(s: ServiceBuildingManager.ServiceInstance, island_id: int = -1) -> int:
	if s == null:
		return 0
	var local_cap := get_effective_service_capacity(s)
	var local_rem := maxi(0, local_cap - get_water_tower_local_used(s))
	var isl := island_id if island_id != -1 else _get_service_island(s)
	if isl == -1:
		return local_rem
	var pool_cap := int(water_plant_pool_capacity.get(isl, 0))
	var pool_used := int(water_plant_pool_used.get(isl, 0))
	return local_rem + maxi(0, pool_cap - pool_used)


func has_building_water(b: BuildingManager.BuildingInstance) -> bool:
	if b == null:
		return false
	if b.zone_type == ZoneManager.ZoneType.PARK or b.zone_type == ZoneManager.ZoneType.FARM:
		return true
	return bool(building_has_water.get(b.id, false))


func get_parcel_power_grid(parcel: ZoneManager.Parcel) -> int:
	if parcel == null:
		return -1
	if parcel_power_grid.has(parcel.id):
		return int(parcel_power_grid[parcel.id])
	var isl := _get_parcel_island(parcel)
	if isl != -1 and island_power_grid.has(isl):
		return int(island_power_grid[isl])
	return -1


func get_service_power_grid(s: ServiceBuildingManager.ServiceInstance) -> int:
	if s == null:
		return -1
	if service_power_grid.has(s.id):
		return int(service_power_grid[s.id])
	var isl := _get_service_island(s)
	if isl != -1 and island_power_grid.has(isl):
		return int(island_power_grid[isl])
	return -1


func get_power_grid_stats(grid_id: int) -> Dictionary:
	if grid_id == -1:
		return { "capacity": 0, "used": 0, "remaining": 0, "has_plant": false }
	var cap := int(power_grid_capacity.get(grid_id, 0))
	var used := int(power_grid_used.get(grid_id, 0))
	return {
		"capacity": cap,
		"used": used,
		"remaining": maxi(0, cap - used),
		"has_plant": cap > 0,
	}


func has_building_power(b: BuildingManager.BuildingInstance) -> bool:
	if b == null:
		return false
	if b.zone_type == ZoneManager.ZoneType.PARK or b.zone_type == ZoneManager.ZoneType.FARM:
		return true
	return bool(building_has_power.get(b.id, false))


func can_parcel_merge(parcel: ZoneManager.Parcel, target_merge_count: int = 2) -> bool:
	if parcel == null or road_network == null:
		return false

	var prog := evaluate_zone_progression(parcel.zone_type, parcel)
	if target_merge_count > int(prog.get("max_merge", 1)):
		return false

	if not bool(get_mode_rules()["require_civic_for_merge"]):
		return true

	var island_id := _get_parcel_island(parcel)
	if island_id == -1:
		return false

	var load_needed := get_building_service_load(parcel.zone_type, target_merge_count)
	var civic_domains: Array[BuildingSpec.ServiceDomain] = [
		BuildingSpec.ServiceDomain.HEALTH,
		BuildingSpec.ServiceDomain.POLICE,
		BuildingSpec.ServiceDomain.FIRE,
		BuildingSpec.ServiceDomain.EDUCATION,
		BuildingSpec.ServiceDomain.SANITATION
	]
	for domain: BuildingSpec.ServiceDomain in civic_domains:
		if _find_best_service_provider(parcel.center, island_id, domain, load_needed, parcel.polygon) != null:
			return true
	return false


func recalculate_service_loads() -> void:
	service_used_capacity.clear()
	water_plant_pool_capacity.clear()
	water_plant_pool_used.clear()
	water_tower_plant_draw.clear()
	building_has_water.clear()
	_rebuild_power_grid()

	if service_manager == null or road_network == null:
		return

	# Pool centralized Water Treatment Plant capacities per connected road island
	var water_plants_by_island: Dictionary = {} # island_id -> Array[ServiceInstance]
	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if s.spec != null and s.spec_id == &"water_treatment_plant":
			var isl := _get_service_island(s)
			if isl == -1:
				continue
			var cap := get_effective_service_capacity(s)
			water_plant_pool_capacity[isl] = int(water_plant_pool_capacity.get(isl, 0)) + cap
			if not water_plants_by_island.has(isl):
				water_plants_by_island[isl] = []
			(water_plants_by_island[isl] as Array).append(s)

	if building_manager == null:
		return

	# Non-power, non-water domains use road-island + effective radius + individual facility capacity
	var radial_domains: Array[BuildingSpec.ServiceDomain] = [
		BuildingSpec.ServiceDomain.HEALTH,
		BuildingSpec.ServiceDomain.POLICE,
		BuildingSpec.ServiceDomain.FIRE,
		BuildingSpec.ServiceDomain.EDUCATION,
		BuildingSpec.ServiceDomain.TRANSIT,
		BuildingSpec.ServiceDomain.SANITATION
	]

	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		if b.is_abandoned:
			building_has_water[b.id] = false
			continue
		var b_island := _get_building_island(b)
		if b_island == -1:
			building_has_water[b.id] = false
			continue
		var load_needed := get_building_service_load(b.zone_type, b.merge_count, b.tier_level)
		if load_needed <= 0:
			building_has_water[b.id] = true
			continue
		var b_poly := _get_building_polygon(b)

		# Water uses local Water Towers (75m) backed by the island's Water Treatment Plant supply pool
		building_has_water[b.id] = _allocate_water_for_building(b.center, b_island, load_needed, b_poly)

		for domain: BuildingSpec.ServiceDomain in radial_domains:
			var provider := _find_best_service_provider(b.center, b_island, domain, load_needed, b_poly)
			if provider != null:
				service_used_capacity[provider.id] = service_used_capacity.get(provider.id, 0) + load_needed

	# Distribute island Water Treatment Plant pool load proportionally across plants on each island
	for isl_key: Variant in water_plants_by_island.keys():
		var isl := int(isl_key)
		var used := int(water_plant_pool_used.get(isl, 0))
		var total_cap := int(water_plant_pool_capacity.get(isl, 0))
		if used <= 0 or total_cap <= 0:
			continue
		var plants: Array = water_plants_by_island[isl]
		var remaining_to_assign := used
		for idx in range(plants.size()):
			var plant: ServiceBuildingManager.ServiceInstance = plants[idx]
			var p_cap := get_effective_service_capacity(plant)
			if idx == plants.size() - 1:
				service_used_capacity[plant.id] = remaining_to_assign
			else:
				var share := mini(remaining_to_assign, int(round(float(used) * (float(p_cap) / float(maxi(1, total_cap))))))
				service_used_capacity[plant.id] = share
				remaining_to_assign -= share


func _allocate_water_for_building(
	pt: Vector2,
	island_id: int,
	load_needed: int,
	target_poly: PackedVector2Array
) -> bool:
	if service_manager == null or island_id == -1:
		return false

	# Pass 1: Prefer closest in-range Water Tower that can satisfy the load from local capacity alone
	var best_local: ServiceBuildingManager.ServiceInstance = null
	var best_local_dist := INF
	# Pass 2 fallback: Closest in-range Water Tower that can satisfy via local + island Treatment Plant pool
	var best_pooled: ServiceBuildingManager.ServiceInstance = null
	var best_pooled_dist := INF

	var pool_cap := int(water_plant_pool_capacity.get(island_id, 0))
	var pool_used := int(water_plant_pool_used.get(island_id, 0))
	var pool_rem := maxi(0, pool_cap - pool_used)

	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if s.spec == null or s.spec.service_domain != BuildingSpec.ServiceDomain.WATER:
			continue
		if s.coverage_radius <= 0.5:
			continue
		if _get_service_island(s) != island_id:
			continue
		var eff_radius := get_effective_service_radius(s)
		var d := _distance_point_to_polygon(s.center, target_poly) if target_poly.size() >= 3 else pt.distance_to(s.center)
		if d > eff_radius:
			continue
		var local_rem := maxi(0, get_effective_service_capacity(s) - get_water_tower_local_used(s))
		if local_rem >= load_needed and d < best_local_dist:
			best_local_dist = d
			best_local = s
		elif local_rem + pool_rem >= load_needed and d < best_pooled_dist:
			best_pooled_dist = d
			best_pooled = s

	var chosen := best_local if best_local != null else best_pooled
	if chosen == null:
		return false

	var chosen_local_rem := maxi(0, get_effective_service_capacity(chosen) - get_water_tower_local_used(chosen))
	var local_take := mini(chosen_local_rem, load_needed)
	var pool_take := load_needed - local_take

	service_used_capacity[chosen.id] = int(service_used_capacity.get(chosen.id, 0)) + load_needed
	if pool_take > 0:
		water_tower_plant_draw[chosen.id] = int(water_tower_plant_draw.get(chosen.id, 0)) + pool_take
		water_plant_pool_used[island_id] = pool_used + pool_take
	return true


# ==============================================================================
# Power Grid Connectivity & Capacity Solver (Roads + Contiguous Zones/Structures)
# ==============================================================================

func _rebuild_power_grid() -> void:
	island_power_grid.clear()
	parcel_power_grid.clear()
	service_power_grid.clear()
	power_grid_capacity.clear()
	power_grid_used.clear()
	building_has_power.clear()

	if road_network == null and zone_manager == null and service_manager == null:
		return

	# Build Union-Find nodes:
	#   0 .. N_islands - 1 : Road islands
	#   N_islands ..       : Zone parcels (R/C/I/Park/Farm)
	#   next ..            : Service buildings
	var parent: Array[int] = []
	var make_node := func() -> int:
		var idx := parent.size()
		parent.append(idx)
		return idx

	var find_root := func(x: int) -> int:
		var curr := x
		while parent[curr] != curr:
			parent[curr] = parent[parent[curr]]
			curr = parent[curr]
		return curr

	var union_nodes := func(a: int, b: int) -> void:
		var ra: int = find_root.call(a)
		var rb: int = find_root.call(b)
		if ra != rb:
			if ra < rb:
				parent[rb] = ra
			else:
				parent[ra] = rb

	var island_to_node: Dictionary = {}
	if road_network != null:
		for seg_id: int in road_network.segments.keys():
			var isl := road_network.get_segment_island(seg_id)
			if isl != -1 and not island_to_node.has(isl):
				island_to_node[isl] = make_node.call()

	var parcel_entries: Array[Dictionary] = []
	if zone_manager != null:
		for p: ZoneManager.Parcel in zone_manager.parcels.values():
			var node_idx: int = make_node.call()
			var isl := _get_parcel_island(p)
			if isl != -1 and island_to_node.has(isl):
				union_nodes.call(node_idx, int(island_to_node[isl]))
			var r := maxf(p.bounding_radius, 8.0)
			parcel_entries.append({
				"parcel": p,
				"node": node_idx,
				"center": p.center,
				"radius": r,
				"poly": p.polygon,
			})

	var service_entries: Array[Dictionary] = []
	if service_manager != null:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			var node_idx: int = make_node.call()
			var isl := _get_service_island(s)
			if isl != -1 and island_to_node.has(isl):
				union_nodes.call(node_idx, int(island_to_node[isl]))
			var r := maxf(s.bounding_radius, 8.0)
			service_entries.append({
				"service": s,
				"node": node_idx,
				"center": s.center,
				"radius": r,
				"poly": s.polygon,
			})

	# Connect contiguous parcels (including Parks & Farms) within POWER_CONDUCTION_GAP
	var p_count := parcel_entries.size()
	for i in range(p_count):
		var ei: Dictionary = parcel_entries[i]
		var ci: Vector2 = ei["center"]
		var ri: float = ei["radius"]
		var pi: PackedVector2Array = ei["poly"]
		var ni: int = ei["node"]
		for j in range(i + 1, p_count):
			var ej: Dictionary = parcel_entries[j]
			if ci.distance_to(ej["center"]) > ri + float(ej["radius"]) + POWER_CONDUCTION_GAP:
				continue
			if _polygons_within_distance(pi, ej["poly"], POWER_CONDUCTION_GAP):
				union_nodes.call(ni, int(ej["node"]))

	# Connect contiguous service buildings with each other and with touching parcels
	var s_count := service_entries.size()
	for i in range(s_count):
		var si: Dictionary = service_entries[i]
		var ci: Vector2 = si["center"]
		var ri: float = si["radius"]
		var pi: PackedVector2Array = si["poly"]
		var ni: int = si["node"]
		for j in range(i + 1, s_count):
			var sj: Dictionary = service_entries[j]
			if ci.distance_to(sj["center"]) > ri + float(sj["radius"]) + POWER_CONDUCTION_GAP:
				continue
			if _polygons_within_distance(pi, sj["poly"], POWER_CONDUCTION_GAP):
				union_nodes.call(ni, int(sj["node"]))

		for j in range(p_count):
			var pj: Dictionary = parcel_entries[j]
			if ci.distance_to(pj["center"]) > ri + float(pj["radius"]) + POWER_CONDUCTION_GAP:
				continue
			if _polygons_within_distance(pi, pj["poly"], POWER_CONDUCTION_GAP):
				union_nodes.call(ni, int(pj["node"]))

	# Map entities to their canonical grid root IDs
	for isl_key: Variant in island_to_node.keys():
		var isl := int(isl_key)
		island_power_grid[isl] = int(find_root.call(int(island_to_node[isl])))

	for pe: Dictionary in parcel_entries:
		var p: ZoneManager.Parcel = pe["parcel"]
		parcel_power_grid[p.id] = int(find_root.call(int(pe["node"])))

	var grid_plants: Dictionary = {} # grid_id -> Array[ServiceInstance]
	for se: Dictionary in service_entries:
		var s: ServiceBuildingManager.ServiceInstance = se["service"]
		var grid_id := int(find_root.call(int(se["node"])))
		service_power_grid[s.id] = grid_id
		if s.spec != null and s.spec.service_domain == BuildingSpec.ServiceDomain.POWER:
			var cap := get_effective_service_capacity(s)
			power_grid_capacity[grid_id] = int(power_grid_capacity.get(grid_id, 0)) + cap
			if not grid_plants.has(grid_id):
				grid_plants[grid_id] = []
			(grid_plants[grid_id] as Array).append(s)

	# Allocate pooled grid capacity across active buildings (nearest to a plant first)
	if building_manager == null:
		return

	var buildings_by_grid: Dictionary = {}
	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		if b.is_abandoned:
			building_has_power[b.id] = false
			continue
		var load_needed := get_building_service_load(b.zone_type, b.merge_count, b.tier_level)
		if load_needed <= 0:
			building_has_power[b.id] = true
			continue
		var grid_id := _get_building_power_grid(b)
		if grid_id == -1 or int(power_grid_capacity.get(grid_id, 0)) <= 0:
			building_has_power[b.id] = false
			continue
		if not buildings_by_grid.has(grid_id):
			buildings_by_grid[grid_id] = []
		var dist_to_plant := 0.0
		if grid_plants.has(grid_id):
			dist_to_plant = INF
			for plant: ServiceBuildingManager.ServiceInstance in grid_plants[grid_id]:
				dist_to_plant = minf(dist_to_plant, b.center.distance_to(plant.center))
		(buildings_by_grid[grid_id] as Array).append({
			"building": b,
			"load": load_needed,
			"dist": dist_to_plant,
		})

	for grid_id_key: Variant in buildings_by_grid.keys():
		var grid_id := int(grid_id_key)
		var total_cap := int(power_grid_capacity.get(grid_id, 0))
		var entries: Array = buildings_by_grid[grid_id]
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if is_equal_approx(float(a["dist"]), float(b["dist"])):
				return int((a["building"] as BuildingManager.BuildingInstance).id) < int((b["building"] as BuildingManager.BuildingInstance).id)
			return float(a["dist"]) < float(b["dist"])
		)

		var used := 0
		for entry: Dictionary in entries:
			var b: BuildingManager.BuildingInstance = entry["building"]
			var load_needed := int(entry["load"])
			if used + load_needed <= total_cap:
				used += load_needed
				building_has_power[b.id] = true
			else:
				building_has_power[b.id] = false
		power_grid_used[grid_id] = used

		# Distribute grid load across connected Power Plants proportionally for UI/overlay readouts
		if grid_plants.has(grid_id) and used > 0:
			var plants: Array = grid_plants[grid_id]
			var remaining_to_assign := used
			for idx in range(plants.size()):
				var plant: ServiceBuildingManager.ServiceInstance = plants[idx]
				var p_cap := get_effective_service_capacity(plant)
				if idx == plants.size() - 1:
					service_used_capacity[plant.id] = remaining_to_assign
				else:
					var share := mini(remaining_to_assign, int(round(float(used) * (float(p_cap) / float(maxi(1, total_cap))))))
					service_used_capacity[plant.id] = share
					remaining_to_assign -= share


func _get_building_power_grid(b: BuildingManager.BuildingInstance) -> int:
	if b == null:
		return -1
	for pid: int in b.parcel_ids:
		if parcel_power_grid.has(pid):
			return int(parcel_power_grid[pid])
	var isl := _get_building_island(b)
	if isl != -1 and island_power_grid.has(isl):
		return int(island_power_grid[isl])
	return -1


func evaluate_parcel_suitability(parcel: ZoneManager.Parcel) -> Dictionary:
	if parcel == null or road_network == null:
		return { "eligible": false, "score": 0.0, "reason": "No road network" }

	var island_id := _get_parcel_island(parcel)
	if island_id == -1:
		return { "eligible": false, "score": 0.0, "reason": "Disconnected from road" }

	var rules := get_mode_rules()
	var load_needed := get_building_service_load(parcel.zone_type, 1)

	# 1A. Hard Utility Gate: Power (Conducts via Roads + Contiguous Zones/Parks/Farms/Structures + Capacity)
	var power_grid := get_parcel_power_grid(parcel)
	var grid_stats := get_power_grid_stats(power_grid)
	var has_power_plant := bool(grid_stats["has_plant"])
	var has_power := has_power_plant and int(grid_stats["remaining"]) >= load_needed
	var power_overloaded := has_power_plant and not has_power

	# 1B. Hard Utility Gate: Water (Road Island + Effective Radius to Parcel Polygon + Remaining Capacity)
	var water_eval := _evaluate_radial_domain_for_parcel(parcel, island_id, BuildingSpec.ServiceDomain.WATER, load_needed)
	var has_water := bool(water_eval["supplied"])
	var water_overloaded := bool(water_eval["overloaded"])

	if not has_power or not has_water:
		var reason := ""
		if not has_power and not has_water:
			if power_overloaded and water_overloaded:
				reason = "Power & Water at Capacity"
			elif power_overloaded:
				reason = "Power Grid Full & Needs Water"
			elif water_overloaded:
				reason = "Needs Power & Water Full"
			else:
				reason = "Needs Power & Water"
		elif not has_power:
			reason = "Power Grid at Capacity" if power_overloaded else "Needs Power Connection"
		else:
			reason = "Water Supply at Capacity" if water_overloaded else "Needs Water"

		return {
			"eligible": false,
			"score": 0.0,
			"has_power": has_power,
			"power_overloaded": power_overloaded,
			"has_water": has_water,
			"water_overloaded": water_overloaded,
			"civic_bonus": 0.0,
			"pollution": 0.0,
			"reason": reason,
		}

	# 2. Civic Service Coverage Bonus (Health, Police, Fire, Education, Transit, Sanitation)
	var civic_bonus := 0.0
	var civic_domains: Array[BuildingSpec.ServiceDomain] = [
		BuildingSpec.ServiceDomain.HEALTH,
		BuildingSpec.ServiceDomain.POLICE,
		BuildingSpec.ServiceDomain.FIRE,
		BuildingSpec.ServiceDomain.EDUCATION,
		BuildingSpec.ServiceDomain.TRANSIT,
		BuildingSpec.ServiceDomain.SANITATION
	]
	for domain: BuildingSpec.ServiceDomain in civic_domains:
		var srv := _find_best_service_provider(parcel.center, island_id, domain, load_needed, parcel.polygon)
		if srv != null:
			var dist := _distance_point_to_polygon(srv.center, parcel.polygon) if parcel.polygon.size() >= 3 else parcel.center.distance_to(srv.center)
			var eff_radius := get_effective_service_radius(srv)
			var falloff := clampf(1.0 - 0.35 * (dist / maxf(1.0, eff_radius)), 0.5, 1.0)
			civic_bonus += _get_domain_weight(parcel.zone_type, domain) * falloff

	# 3. Environmental Pollution & Land Value Modifiers
	var pollution_raw := _sample_pollution_at(parcel.center)
	var poll_norm := clampf(pollution_raw / 50.0, 0.0, 1.0)
	var lv_bonus := _sample_land_value_bonus_at(parcel.center, island_id, parcel.zone_type)

	var poll_penalty := 0.0
	var cluster_bonus := 0.0
	var res_poll_cap := float(rules["res_pollution_cap"])

	match parcel.zone_type:
		ZoneManager.ZoneType.RESIDENTIAL:
			if poll_norm > res_poll_cap:
				return {
					"eligible": false,
					"score": 0.0,
					"has_power": true,
					"power_overloaded": false,
					"has_water": true,
					"water_overloaded": false,
					"civic_bonus": civic_bonus,
					"pollution": poll_norm,
					"reason": "Too polluted for housing",
				}
			poll_penalty = poll_norm * (0.78 if is_expert() else 0.65)
		ZoneManager.ZoneType.COMMERCIAL:
			poll_penalty = poll_norm * (0.38 if is_expert() else 0.30)
		ZoneManager.ZoneType.INDUSTRIAL:
			poll_penalty = 0.0
			if poll_norm > 0.10:
				cluster_bonus = 0.08

	var traffic_penalty := 0.0
	var cong_thresh := float(rules["congestion_threshold"])
	if traffic_manager and parcel.road_segment_id != -1:
		var congestion := traffic_manager.get_segment_congestion(parcel.road_segment_id)
		if congestion > cong_thresh:
			traffic_penalty = clampf((congestion - cong_thresh) * 0.24, 0.0, 0.22)

	var policy_bonus := 0.12 if (parcel.zone_type == ZoneManager.ZoneType.COMMERCIAL and is_ordinance_active(ORD_SMALL_BIZ_GRANT)) else 0.0
	var score := clampf(0.54 + civic_bonus + lv_bonus + cluster_bonus + policy_bonus - poll_penalty - traffic_penalty, 0.05, 1.0)
	var ready_tag := "Heavy Traffic (%d%%)" if traffic_penalty >= 0.06 else "Ready (%d%%)"

	return {
		"eligible": true,
		"score": score,
		"has_power": true,
		"power_overloaded": false,
		"has_water": true,
		"water_overloaded": false,
		"civic_bonus": civic_bonus,
		"pollution": poll_norm,
		"traffic_penalty": traffic_penalty,
		"reason": ready_tag % int(round(score * 100.0)),
	}


func evaluate_building_condition_delta(b: BuildingManager.BuildingInstance, parcels: Array[ZoneManager.Parcel]) -> float:
	if parcels.is_empty():
		return -12.0

	var decay_mult := float(get_mode_rules().get("civic_decay_mult", 1.0))
	var zone_demand := get_zone_demand(b.zone_type)

	var avg_suitability := 0.0
	var all_eligible := true
	for p: ZoneManager.Parcel in parcels:
		var eval := evaluate_parcel_suitability(p)
		if not bool(eval.get("eligible", false)):
			all_eligible = false
		avg_suitability += float(eval.get("score", 0.0))
	avg_suitability /= float(parcels.size())

	# Hard utility outage, road disconnection, or extreme pollution accelerates decay
	if not all_eligible:
		return -14.0 * decay_mult

	# Abandoned buildings recover once suitability and zone demand rebound
	if b.is_abandoned:
		if avg_suitability >= 0.52 and zone_demand > 0.05:
			return 12.0 + (avg_suitability - 0.52) * 22.0
		return -2.0

	# Active building: compare live suitability + demand against tier expectations
	var target_suitability := 0.34 if b.tier_level <= 1 else (0.48 + float(b.tier_level - 2) * 0.10)
	var delta := (avg_suitability - target_suitability) * 32.0 + (zone_demand * 8.0)

	if delta < 0.0:
		delta *= decay_mult
		# Tier 1 stability floor: utility-connected starter buildings with reasonable taxes
		# can decline to 25% as a warning, but won't self-abandon without a utility/pollution/tax crisis.
		if b.tier_level <= 1 and all_eligible:
			var z_key := "res" if b.zone_type == ZoneManager.ZoneType.RESIDENTIAL else ("com" if b.zone_type == ZoneManager.ZoneType.COMMERCIAL else "ind")
			var max_stable_tax := 0.12 if is_expert() else 0.14
			if get_zone_tax_rate(z_key) <= max_stable_tax:
				var max_drop := maxf(0.0, b.condition_score - 25.0)
				delta = maxf(delta, -max_drop)
	return clampf(delta, -18.0, 14.0)


func run_economic_tick() -> void:
	month_count += 1
	recalculate_service_loads()

	if traffic_manager:
		traffic_manager.simulate_traffic()

	_update_civic_ratings()

	var preview := get_budget_preview()
	population = int(preview["population"])
	workers_available = int(round(float(population) * 0.60 * get_health_workforce_multiplier()))
	total_jobs = int(preview["total_jobs"])
	industrial_goods = int(preview["industrial_goods"])
	commercial_capacity = int(preview["commercial_capacity"])

	last_income = int(preview["total_income"])
	last_expenses = int(preview["total_expenses"])
	net_cashflow = int(preview["net"])

	if not bool(get_mode_rules()["unlimited_funds"]):
		funds += net_cashflow
		funds_changed.emit(funds, net_cashflow)

	_recalculate_demand()

	if building_manager and building_manager.auto_grow_enabled:
		if is_instant_build_active():
			building_manager.develop_instant_build_zones()
			building_manager.process_monthly_lifecycle()
		else:
			building_manager.on_economy_tick()

	economy_updated.emit()


func get_city_stage_t() -> float:
	return clampf((float(population) - SMALL_CITY_POP) / (LARGE_CITY_POP - SMALL_CITY_POP), 0.0, 1.0)


func get_city_stage_name() -> String:
	if population < int(SMALL_CITY_POP):
		return "Small City"
	if population < 5000:
		return "Mid City"
	return "Large City"


func get_population_curve_t() -> float:
	return pow(clampf(float(population) / LARGE_CITY_POP, 0.0, 1.0), 0.65)


func get_traffic_scale_factor() -> float:
	return lerpf(0.28, 1.00, get_population_curve_t())


func get_pollution_scale_factor() -> float:
	var base_min := 0.60 if is_expert() else 0.45
	return lerpf(base_min, 1.00, get_population_curve_t())


func get_pollution_radius_scale_factor() -> float:
	return lerpf(0.75, 1.00, get_population_curve_t())


func get_target_rci_ratios() -> Dictionary:
	var t := get_city_stage_t()
	return {
		"res": 0.50,
		"com": lerpf(0.20, 0.30, t),
		"ind": lerpf(0.30, 0.20, t),
	}


func get_current_rci_weights() -> Dictionary:
	var w_res := 0.0
	var w_com := 0.0
	var w_ind := 0.0
	if building_manager != null:
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				continue
			var lot_w := float(maxi(1, b.merge_count)) * (1.0 + 0.35 * float(maxi(0, b.tier_level - 1)))
			match b.zone_type:
				ZoneManager.ZoneType.RESIDENTIAL:
					w_res += lot_w
				ZoneManager.ZoneType.COMMERCIAL:
					w_com += lot_w
				ZoneManager.ZoneType.INDUSTRIAL:
					w_ind += lot_w
				ZoneManager.ZoneType.FARM:
					w_ind += clampf(b.area_sq_m / 320.0, 0.5, 2.0)
	return {
		"res": w_res,
		"com": w_com,
		"ind": w_ind,
		"total": w_res + w_com + w_ind,
	}


func _recalculate_demand() -> void:
	var ord_res := 0.08 if is_ordinance_active(ORD_FREE_TRANSIT) else 0.0
	var ord_com := 0.0
	if is_ordinance_active(ORD_PAID_PARKING):
		ord_com -= 0.10
	if is_ordinance_active(ORD_SMALL_BIZ_GRANT):
		ord_com += 0.14
	if is_ordinance_active(ORD_FREE_TRANSIT):
		ord_com += 0.08
	var ord_ind := 0.0
	if is_ordinance_active(ORD_CARBON_LEVY):
		ord_ind -= 0.12
	if is_ordinance_active(ORD_HEAVY_IND_SUBSIDY):
		ord_ind += 0.15

	var stage_t := get_city_stage_t()
	var targets := get_target_rci_ratios()
	var weights := get_current_rci_weights()
	var total_w := float(weights["total"])

	var share_r := float(targets["res"])
	var share_c := float(targets["com"])
	var share_i := float(targets["ind"])
	if total_w >= 2.0:
		share_r = float(weights["res"]) / total_w
		share_c = float(weights["com"]) / total_w
		share_i = float(weights["ind"]) / total_w

	var gap_r := float(targets["res"]) - share_r
	var gap_c := float(targets["com"]) - share_c
	var gap_i := float(targets["ind"]) - share_i

	var labor_scale := maxf(16.0, float(maxi(population, total_jobs)))
	var labor_gap := float(total_jobs - workers_available)
	var starter_res_boost := 0.32 if population < 32 else 0.12
	var raw_res := (labor_gap / labor_scale) * 1.25 + gap_r * 1.40 + starter_res_boost
	demand_res = clampf(raw_res + get_tax_demand_modifier("res") + get_health_demand_modifier() + ord_res, -1.0, 1.0)

	var surplus_workers := float(workers_available - total_jobs)
	var goods_deficit := float(commercial_capacity - industrial_goods)
	var export_drive := lerpf(0.26, 0.10, stage_t)
	var raw_ind := (surplus_workers / labor_scale) * 0.55 \
		+ (goods_deficit / maxf(18.0, float(commercial_capacity + 12))) * 0.45 \
		+ gap_i * 2.20 \
		+ export_drive
	demand_ind = clampf(raw_ind + get_tax_demand_modifier("ind") + ord_ind, -1.0, 1.0)

	var shopper_ratio := lerpf(0.32, 0.56, stage_t)
	var shopper_demand := float(population) * shopper_ratio - float(commercial_capacity)
	var supply_support := clampf(float(industrial_goods - commercial_capacity) / 40.0, -0.30, 0.22)
	var congestion_drag := traffic_manager.get_commercial_demand_penalty() if traffic_manager else 0.0
	var raw_com := (shopper_demand / maxf(18.0, float(population + 12))) * 0.85 \
		+ supply_support \
		+ gap_c * 2.20 \
		+ lerpf(0.04, 0.14, stage_t) \
		- congestion_drag
	demand_com = clampf(raw_com + get_tax_demand_modifier("com") + ord_com, -1.0, 1.0)


func _evaluate_radial_domain_for_parcel(
	parcel: ZoneManager.Parcel,
	island_id: int,
	domain: BuildingSpec.ServiceDomain,
	required_load: int
) -> Dictionary:
	if service_manager == null or parcel == null:
		return { "supplied": false, "overloaded": false, "provider": null }

	var best: ServiceBuildingManager.ServiceInstance = null
	var best_dist := INF
	var any_in_range := false

	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if s.spec == null or s.spec.service_domain != domain:
			continue
		if s.coverage_radius <= 0.5:
			continue
		if _get_service_island(s) != island_id:
			continue
		var eff_radius := get_effective_service_radius(s)
		var d := _distance_point_to_polygon(s.center, parcel.polygon) if parcel.polygon.size() >= 3 else parcel.center.distance_to(s.center)
		if d > eff_radius:
			continue
		any_in_range = true
		var avail := get_water_tower_available_capacity(s, island_id) if domain == BuildingSpec.ServiceDomain.WATER else get_service_remaining_capacity(s)
		if avail < required_load:
			continue
		if d < best_dist:
			best_dist = d
			best = s

	return {
		"supplied": best != null,
		"overloaded": any_in_range and best == null,
		"provider": best,
	}


func _find_best_service_provider(
	pt: Vector2,
	island_id: int,
	domain: BuildingSpec.ServiceDomain,
	required_load: int,
	target_poly: PackedVector2Array = PackedVector2Array()
) -> ServiceBuildingManager.ServiceInstance:
	if service_manager == null:
		return null

	var best: ServiceBuildingManager.ServiceInstance = null
	var best_dist := INF

	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if s.spec == null or s.spec.service_domain != domain:
			continue
		if s.coverage_radius <= 0.5:
			continue
		if _get_service_island(s) != island_id:
			continue
		if s.spec_id == &"bus_stop" and traffic_manager and not traffic_manager.has_active_bus_depot_on_island(island_id):
			continue
		var avail := get_water_tower_available_capacity(s, island_id) if domain == BuildingSpec.ServiceDomain.WATER else get_service_remaining_capacity(s)
		if avail < required_load:
			continue
		var eff_radius := get_effective_service_radius(s)
		var d := _distance_point_to_polygon(s.center, target_poly) if target_poly.size() >= 3 else pt.distance_to(s.center)
		if d <= eff_radius and d < best_dist:
			best_dist = d
			best = s

	return best


func get_budget_preview() -> Dictionary:
	var rules := get_mode_rules()
	var upkeep_mult := float(rules["upkeep_multiplier"])
	var res_mult := tax_rate_res / DEFAULT_TAX_RATE
	var com_mult := (tax_rate_com / DEFAULT_TAX_RATE) * get_education_commercial_multiplier()
	var ind_mult := tax_rate_ind / DEFAULT_TAX_RATE

	var pop := 0
	var jobs := 0
	var goods := 0
	var com_cap := 0
	var inc_res_raw := 0.0
	var inc_com_raw := 0.0
	var inc_ind_raw := 0.0
	var park_upkeep := 0

	if building_manager:
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				continue
			match b.zone_type:
				ZoneManager.ZoneType.RESIDENTIAL:
					var st := get_building_economy_stats(b)
					pop += int(st["pop"])
					inc_res_raw += float(st["base_tax"]) * res_mult
				ZoneManager.ZoneType.COMMERCIAL:
					var st := get_building_economy_stats(b)
					jobs += int(st["jobs"])
					com_cap += int(st["com_cap"])
					inc_com_raw += float(st["base_tax"]) * com_mult
				ZoneManager.ZoneType.INDUSTRIAL:
					var st := get_building_economy_stats(b)
					jobs += int(st["jobs"])
					goods += int(st["goods"])
					inc_ind_raw += float(st["base_tax"]) * ind_mult
				ZoneManager.ZoneType.PARK:
					park_upkeep += calculate_park_upkeep(b.area_sq_m)
				ZoneManager.ZoneType.FARM:
					var out := calculate_farm_output(b.area_sq_m)
					jobs += int(out["jobs"])
					goods += int(out["goods"])
					inc_ind_raw += float(out["tax"]) * ind_mult

	if is_ordinance_active(ORD_HEAVY_IND_SUBSIDY):
		goods = int(round(float(goods) * 1.15))

	var dept_raw := {
		DEPT_UTILITIES: 0.0,
		DEPT_HEALTH_SAFETY: 0.0,
		DEPT_EDUCATION: 0.0,
		DEPT_TRANSIT: 0.0,
	}

	if service_manager:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s.spec != null:
				jobs += s.jobs_provided
				var dept := get_department_for_category(s.spec.category)
				var fund := get_department_funding(dept)
				dept_raw[dept] = float(dept_raw[dept]) + float(s.upkeep) * upkeep_mult * fund
			if s.spec_id == &"port":
				goods += 24
				inc_ind_raw += 95.0 * ind_mult
			elif s.spec_id == &"airport":
				com_cap += 32
				inc_com_raw += 180.0 * com_mult

	var dept_expenses := {}
	var total_service_upkeep := 0
	for k: StringName in dept_raw.keys():
		var rounded := int(round(float(dept_raw[k])))
		dept_expenses[k] = rounded
		total_service_upkeep += rounded

	var road_upkeep_raw := 0.0
	if road_network and upkeep_mult > 0.0:
		for seg: RoadNetwork.RoadSegment in road_network.segments.values():
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b: Vector2 = road_network.nodes[seg.node_b].pos
			var seg_len := a.distance_to(b)
			var tier_mult := avenue_upkeep_multiplier if seg.tier == RoadNetwork.RoadTier.FOUR_LANE else 1.0
			var spans := road_network.compute_spans(a, b)
			for span: Dictionary in spans:
				var span_len := seg_len * (float(span["t1"]) - float(span["t0"]))
				if span["is_bridge"]:
					road_upkeep_raw += span_len * bridge_upkeep_per_unit * tier_mult * upkeep_mult
				else:
					road_upkeep_raw += span_len * land_road_upkeep_per_unit * tier_mult * upkeep_mult

	var exp_roads := int(round(road_upkeep_raw))
	var exp_debt := 0
	var interest_rate := float(rules["debt_interest_rate"])
	if not bool(rules["unlimited_funds"]) and interest_rate > 0.0 and funds < 0:
		exp_debt = maxi(1, int(round(float(absi(funds)) * interest_rate)))

	var inc_res := int(round(inc_res_raw))
	var inc_com := int(round(inc_com_raw))
	var inc_ind := int(round(inc_ind_raw))

	var inc_ordinances := 0
	var exp_ordinances := 0
	for od: Dictionary in ORDINANCE_DEFS:
		var oid: StringName = od["id"]
		if not is_ordinance_active(oid):
			continue
		var delta := get_ordinance_monthly_impact(oid)
		if delta >= 0:
			inc_ordinances += delta
		else:
			exp_ordinances += absi(delta)

	var total_income := inc_res + inc_com + inc_ind + inc_ordinances
	var total_expenses := total_service_upkeep + exp_roads + park_upkeep + exp_ordinances + exp_debt

	return {
		"population": pop,
		"total_jobs": jobs,
		"industrial_goods": goods,
		"commercial_capacity": com_cap,
		"inc_res": inc_res,
		"inc_com": inc_com,
		"inc_ind": inc_ind,
		"inc_ordinances": inc_ordinances,
		"total_income": total_income,
		"dept_expenses": dept_expenses,
		"exp_roads": exp_roads,
		"exp_parks": park_upkeep,
		"exp_ordinances": exp_ordinances,
		"exp_debt": exp_debt,
		"total_expenses": total_expenses,
		"net": total_income - total_expenses,
	}


func _get_domain_weight(zone_type: ZoneManager.ZoneType, domain: BuildingSpec.ServiceDomain) -> float:
	match zone_type:
		ZoneManager.ZoneType.RESIDENTIAL:
			match domain:
				BuildingSpec.ServiceDomain.EDUCATION: return 0.11
				BuildingSpec.ServiceDomain.HEALTH: return 0.10
				BuildingSpec.ServiceDomain.SANITATION: return 0.09
				BuildingSpec.ServiceDomain.POLICE: return 0.08
				BuildingSpec.ServiceDomain.FIRE: return 0.08
				BuildingSpec.ServiceDomain.TRANSIT: return 0.08
		ZoneManager.ZoneType.COMMERCIAL:
			match domain:
				BuildingSpec.ServiceDomain.TRANSIT: return 0.14
				BuildingSpec.ServiceDomain.POLICE: return 0.11
				BuildingSpec.ServiceDomain.FIRE: return 0.10
				BuildingSpec.ServiceDomain.HEALTH: return 0.08
				BuildingSpec.ServiceDomain.SANITATION: return 0.07
		ZoneManager.ZoneType.INDUSTRIAL:
			match domain:
				BuildingSpec.ServiceDomain.TRANSIT: return 0.15
				BuildingSpec.ServiceDomain.FIRE: return 0.14
				BuildingSpec.ServiceDomain.POLICE: return 0.10
				BuildingSpec.ServiceDomain.SANITATION: return 0.06
	return 0.0


func _sample_pollution_at(pt: Vector2) -> float:
	var total := 0.0

	var poll_scale := get_pollution_scale_factor()
	var poll_rad_scale := get_pollution_radius_scale_factor()

	if service_manager:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s.spec != null and not is_zero_approx(s.spec.pollution) and s.spec.pollution_radius > 0.0:
				var is_sink := s.spec.pollution < 0.0
				var eff_rad := s.spec.pollution_radius if is_sink else (s.spec.pollution_radius * poll_rad_scale)
				var eff_str := s.spec.pollution if is_sink else (s.spec.pollution * poll_scale)
				var d := pt.distance_to(s.center)
				if d < eff_rad:
					total += eff_str * (1.0 - d / eff_rad)

	if building_manager:
		var edu_poll_mult := get_education_pollution_multiplier()
		var heavy_sub_active := is_ordinance_active(ORD_HEAVY_IND_SUBSIDY)
		var clean_air_active := is_ordinance_active(ORD_CLEAN_AIR)
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				continue
			if b.zone_type == ZoneManager.ZoneType.INDUSTRIAL:
				var grade_poll_mult := 0.55 if b.tier_level >= 3 else (0.75 if b.tier_level == 2 else 1.0)
				var strength := (34.0 if b.merge_count >= 2 else 18.0) * poll_scale
				var rad := (45.0 if b.merge_count >= 2 else 32.0) * edu_poll_mult * grade_poll_mult * poll_rad_scale
				if heavy_sub_active:
					rad *= 1.25
				if clean_air_active:
					rad *= CLEAN_AIR_POLLUTION_MULT
				var d := pt.distance_to(b.center)
				if d < rad:
					total += strength * (1.0 - d / rad)
			elif b.zone_type == ZoneManager.ZoneType.PARK:
				var equiv_rad := sqrt(maxf(36.0, b.area_sq_m) / PI)
				var absorb_rad := clampf(35.0 + equiv_rad * 2.5, 42.0, 95.0)
				var edge_dist := maxf(0.0, pt.distance_to(b.center) - equiv_rad)
				if edge_dist < absorb_rad:
					total -= 16.0 * (1.0 - edge_dist / absorb_rad)

	if traffic_manager and road_network:
		var road_rad := TrafficManager.TRAFFIC_POLLUTION_RADIUS
		for seg_id: int in road_network.segments.keys():
			var strength := traffic_manager.get_segment_pollution_strength(seg_id)
			if strength <= 0.0:
				continue
			var seg: RoadNetwork.RoadSegment = road_network.segments[seg_id]
			var a: Vector2 = road_network.nodes[seg.node_a].pos
			var b: Vector2 = road_network.nodes[seg.node_b].pos
			var d := pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, a, b))
			if d < road_rad:
				total += strength * (1.0 - d / road_rad)

	return maxf(0.0, total)


func _sample_land_value_bonus_at(pt: Vector2, island_id: int, zone_type: ZoneManager.ZoneType = ZoneManager.ZoneType.NONE) -> float:
	var bonus := 0.0

	if service_manager:
		for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
			if s.spec == null or is_zero_approx(s.land_value_delta):
				continue
			if _get_service_island(s) != island_id:
				continue
			# Factories tolerate industrial utilities (Power Plants, Water Plants, Ports) next door
			if zone_type == ZoneManager.ZoneType.INDUSTRIAL and s.land_value_delta < 0.0:
				continue
			var eff_radius := get_effective_service_radius(s)
			var lv_radius := eff_radius if eff_radius > 0.5 else 36.0
			if s.land_value_delta < 0.0:
				lv_radius = minf(s.spec.pollution_radius, 48.0) if s.spec.pollution_radius > 0.5 else minf(lv_radius, 42.0)
			var d := pt.distance_to(s.center)
			if d <= lv_radius:
				bonus += (s.land_value_delta / 100.0) * (1.0 - 0.5 * (d / maxf(1.0, lv_radius)))

	if building_manager:
		var blight_total := 0.0
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if b.is_abandoned:
				var bd := pt.distance_to(b.center)
				if bd < ABANDONED_BLIGHT_RADIUS:
					blight_total += ABANDONED_BLIGHT_PENALTY * (1.0 - bd / ABANDONED_BLIGHT_RADIUS)
				continue
			if b.zone_type != ZoneManager.ZoneType.PARK:
				continue
			var equiv_rad := sqrt(maxf(36.0, b.area_sq_m) / PI)
			var park_rad := clampf(40.0 + equiv_rad * 3.0, 48.0, 115.0)
			var edge_dist := maxf(0.0, pt.distance_to(b.center) - equiv_rad)
			if edge_dist < park_rad:
				bonus += 0.22 * (1.0 - 0.45 * (edge_dist / park_rad))
		bonus -= minf(blight_total, 0.30)

	if building_manager and is_ordinance_active(ORD_TOURISM_TAX):
		for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
			if not b.is_abandoned and b.zone_type == ZoneManager.ZoneType.COMMERCIAL:
				var d := pt.distance_to(b.center)
				if d < 28.0:
					bonus -= 0.08 * (1.0 - d / 28.0)
	return clampf(bonus, -0.35, 0.35)


# ==============================================================================
# Polygon Geometry Helpers
# ==============================================================================

static func _distance_point_to_polygon(pt: Vector2, poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n == 0:
		return INF
	if n == 1:
		return pt.distance_to(poly[0])
	if Geometry2D.is_point_in_polygon(pt, poly):
		return 0.0
	var min_d := INF
	for i in range(n):
		var closest := Geometry2D.get_closest_point_to_segment(pt, poly[i], poly[(i + 1) % n])
		min_d = minf(min_d, pt.distance_to(closest))
	return min_d


static func _polygons_within_distance(poly_a: PackedVector2Array, poly_b: PackedVector2Array, max_dist: float) -> bool:
	var na := poly_a.size()
	var nb := poly_b.size()
	if na < 3 or nb < 3:
		return false
	for pt: Vector2 in poly_a:
		if _distance_point_to_polygon(pt, poly_b) <= max_dist:
			return true
	for pt: Vector2 in poly_b:
		if _distance_point_to_polygon(pt, poly_a) <= max_dist:
			return true
	for i in range(na):
		var a0 := poly_a[i]
		var a1 := poly_a[(i + 1) % na]
		for j in range(nb):
			var b0 := poly_b[j]
			var b1 := poly_b[(j + 1) % nb]
			if Geometry2D.segment_intersects_segment(a0, a1, b0, b1) != null:
				return true
			if Geometry2D.get_closest_point_to_segment(a0, b0, b1).distance_to(a0) <= max_dist:
				return true
			if Geometry2D.get_closest_point_to_segment(b0, a0, a1).distance_to(b0) <= max_dist:
				return true
	return false


func _get_building_polygon(b: BuildingManager.BuildingInstance) -> PackedVector2Array:
	if b != null and b.polygon.size() >= 3:
		return b.polygon
	if zone_manager != null and b != null and not b.parcel_ids.is_empty():
		var first_pid := b.parcel_ids[0]
		if zone_manager.parcels.has(first_pid):
			return (zone_manager.parcels[first_pid] as ZoneManager.Parcel).polygon
	return PackedVector2Array()


func _count_buildings_of_zone(zone_type: ZoneManager.ZoneType) -> int:
	if building_manager == null:
		return 0
	var count := 0
	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		if not b.is_abandoned and b.zone_type == zone_type:
			count += 1
	return count


func _has_avenue_frontage(parcel: ZoneManager.Parcel) -> bool:
	if road_network == null or parcel == null or parcel.road_segment_id == -1:
		return false
	var seg: RoadNetwork.RoadSegment = road_network.segments.get(parcel.road_segment_id)
	return seg != null and seg.tier == RoadNetwork.RoadTier.FOUR_LANE


func _has_active_bus_stop(pt: Vector2, island_id: int) -> bool:
	if service_manager == null or island_id == -1:
		return false
	if traffic_manager != null and not traffic_manager.has_active_bus_depot_on_island(island_id):
		return false
	return _is_point_covered_by_spec(pt, island_id, &"bus_stop")


func _is_near_park(pt: Vector2, max_dist: float) -> bool:
	if building_manager == null:
		return false
	for b: BuildingManager.BuildingInstance in building_manager.buildings.values():
		if b.zone_type == ZoneManager.ZoneType.PARK:
			var equiv_rad := sqrt(maxf(36.0, b.area_sq_m) / PI)
			if pt.distance_to(b.center) - equiv_rad <= max_dist:
				return true
	return false


func _has_any_domain_on_island(island_id: int, domains: Array) -> bool:
	if service_manager == null:
		return false
	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if s.spec == null or not (s.spec.service_domain in domains):
			continue
		if island_id == -1 or _get_service_island(s) == island_id:
			return true
	return false


func _has_any_spec_on_island(island_id: int, spec_ids: Array[StringName]) -> bool:
	if service_manager == null:
		return false
	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if not (s.spec_id in spec_ids):
			continue
		if island_id == -1 or _get_service_island(s) == island_id:
			return true
	return false


func _has_industrial_transit_on_island(island_id: int) -> bool:
	if _has_any_spec_on_island(island_id, [&"port", &"airport"]):
		return true
	if service_manager == null:
		return false
	var has_stop := false
	var has_depot := false
	for s: ServiceBuildingManager.ServiceInstance in service_manager.services.values():
		if island_id != -1 and _get_service_island(s) != island_id:
			continue
		if s.spec_id == &"bus_stop":
			has_stop = true
		elif s.spec_id == &"bus_depot":
			has_depot = true
	return has_stop and has_depot


func _get_parcel_island(p: ZoneManager.Parcel) -> int:
	if road_network == null or p == null:
		return -1
	var isl := road_network.get_segment_island(p.road_segment_id)
	if isl != -1:
		return isl

	# Sample polygon vertices and edge midpoints so wide 4-lane avenues and deep lots
	# always bind to their actual frontage road even after a T-junction splits segment IDs.
	var best_seg_id := -1
	var best_isl := -1
	var best_dist := INF
	var sample_pts: Array[Vector2] = [p.center]
	var n := p.polygon.size()
	for i in range(n):
		sample_pts.append(p.polygon[i])
		sample_pts.append((p.polygon[i] + p.polygon[(i + 1) % n]) * 0.5)

	for pt: Vector2 in sample_pts:
		var lookup := road_network.find_island_at_point(pt, 10.0)
		var l_isl := int(lookup.get("island_id", -1))
		if l_isl != -1:
			var d := float(lookup.get("distance", 0.0))
			if d < best_dist:
				best_dist = d
				best_isl = l_isl
				best_seg_id = int(lookup.get("segment_id", -1))

	if best_isl != -1:
		if best_seg_id != -1:
			p.road_segment_id = best_seg_id
		return best_isl

	var fallback := road_network.find_island_at_point(p.center, 24.0)
	if int(fallback.get("segment_id", -1)) != -1:
		p.road_segment_id = int(fallback["segment_id"])
	return int(fallback.get("island_id", -1))


func _get_service_island(s: ServiceBuildingManager.ServiceInstance) -> int:
	if road_network == null or s == null:
		return -1
	var isl := road_network.get_segment_island(s.road_segment_id)
	if isl != -1:
		return isl

	var best_seg_id := -1
	var best_isl := -1
	var best_dist := INF
	var sample_pts: Array[Vector2] = [s.center]
	var n := s.polygon.size()
	for i in range(n):
		sample_pts.append(s.polygon[i])
		sample_pts.append((s.polygon[i] + s.polygon[(i + 1) % n]) * 0.5)

	for pt: Vector2 in sample_pts:
		var lookup := road_network.find_island_at_point(pt, 12.0)
		var l_isl := int(lookup.get("island_id", -1))
		if l_isl != -1:
			var d := float(lookup.get("distance", 0.0))
			if d < best_dist:
				best_dist = d
				best_isl = l_isl
				best_seg_id = int(lookup.get("segment_id", -1))

	if best_isl != -1:
		if best_seg_id != -1:
			s.road_segment_id = best_seg_id
		return best_isl

	var fallback := road_network.find_island_at_point(s.center, 26.0)
	if int(fallback.get("segment_id", -1)) != -1:
		s.road_segment_id = int(fallback["segment_id"])
	return int(fallback.get("island_id", -1))

func _get_building_island(b: BuildingManager.BuildingInstance) -> int:
	if zone_manager and not b.parcel_ids.is_empty():
		var first_pid := b.parcel_ids[0]
		if zone_manager.parcels.has(first_pid):
			return _get_parcel_island(zone_manager.parcels[first_pid])
	if road_network:
		return road_network.find_island_at_point(b.center, 20.0)["island_id"]
	return -1

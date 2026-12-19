extends Resource
class_name BuildingSpec

enum Category { UTILITIES, HEALTH, SAFETY, EDUCATION, CIVIC, TRANSIT }
enum ServiceDomain { NONE, WATER, POWER, HEALTH, POLICE, FIRE, EDUCATION, TRANSIT, SANITATION }

@export_group("Identity")
@export var id: StringName = &""
@export var display_name: String = ""
@export var short_label: String = ""
@export var category: Category = Category.UTILITIES
@export var generator_type: ServiceBuildingGenerator.ServiceType = ServiceBuildingGenerator.ServiceType.NONE
@export var accent_color: Color = Color.WHITE

@export_group("Footprint & Placement")
@export var footprint_size: Vector2 = Vector2(12.0, 12.0)
@export var requires_road: bool = true
@export var requires_coast: bool = false

@export_group("Economics")
@export var build_cost: int = 500
@export var upkeep: int = 30
@export_range(0.0, 1.0) var refund_ratio: float = 0.5
@export var jobs_provided: int = 10

@export_group("Service & Environment")
@export var service_domain: ServiceDomain = ServiceDomain.NONE
@export var capacity: int = 250
@export var coverage_radius: float = 80.0
@export var pollution: float = 0.0
@export var pollution_radius: float = 0.0
@export var land_value_delta: float = 0.0

@export_group("Upgrades")
# Array of Dictionaries for levels 2..N:
# { "level": int, "display_name": String, "upgrade_cost": int, "capacity": int, "upkeep": int, "jobs_provided": int, "land_value_delta": float }
@export var upgrade_tiers: Array[Dictionary] = []


func get_max_level() -> int:
	return 1 + upgrade_tiers.size()


func is_upgradable() -> bool:
	return not upgrade_tiers.is_empty()


func get_level_stats(level: int) -> Dictionary:
	var clamped := clampi(level, 1, get_max_level())
	if clamped == 1:
		return {
			"level": 1,
			"display_name": display_name,
			"upgrade_cost": 0,
			"capacity": capacity,
			"upkeep": upkeep,
			"jobs_provided": jobs_provided,
			"land_value_delta": land_value_delta,
		}
	var tier: Dictionary = upgrade_tiers[clamped - 2]
	return {
		"level": clamped,
		"display_name": String(tier.get("display_name", display_name)),
		"upgrade_cost": int(tier.get("upgrade_cost", 0)),
		"capacity": int(tier.get("capacity", capacity)),
		"upkeep": int(tier.get("upkeep", upkeep)),
		"jobs_provided": int(tier.get("jobs_provided", jobs_provided)),
		"land_value_delta": float(tier.get("land_value_delta", land_value_delta)),
	}


func get_upgrade_cost_from(current_level: int) -> int:
	var next_level := current_level + 1
	if next_level > get_max_level():
		return 0
	return int(get_level_stats(next_level).get("upgrade_cost", 0))


func get_cumulative_cost(level: int) -> int:
	var clamped := clampi(level, 1, get_max_level())
	var total := build_cost
	for lvl in range(2, clamped + 1):
		total += int(get_level_stats(lvl).get("upgrade_cost", 0))
	return total

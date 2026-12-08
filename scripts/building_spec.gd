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

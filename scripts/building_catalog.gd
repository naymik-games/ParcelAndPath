extends RefCounted
class_name BuildingCatalog

static var _specs: Dictionary = {} # StringName -> BuildingSpec
static var _ordered_ids: Array[StringName] = []
static var _initialized: bool = false


static func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_register_defaults()


static func get_spec(id: StringName) -> BuildingSpec:
	ensure_initialized()
	return _specs.get(id, null)


static func get_all_specs() -> Array[BuildingSpec]:
	ensure_initialized()
	var list: Array[BuildingSpec] = []
	for id: StringName in _ordered_ids:
		list.append(_specs[id])
	return list


static func get_specs_by_domain(domain: BuildingSpec.ServiceDomain) -> Array[BuildingSpec]:
	ensure_initialized()
	var list: Array[BuildingSpec] = []
	for id: StringName in _ordered_ids:
		var spec: BuildingSpec = _specs[id]
		if spec.service_domain == domain:
			list.append(spec)
	return list


static func register_spec(spec: BuildingSpec) -> void:
	if spec == null or spec.id == &"":
		return
	if not _specs.has(spec.id):
		_ordered_ids.append(spec.id)
	_specs[spec.id] = spec


static func _register_defaults() -> void:
	register_spec(_make(
		&"water_tower", "Water Tower", "Water",
		BuildingSpec.Category.UTILITIES,
		ServiceBuildingGenerator.ServiceType.WATER_TOWER,
		Color(0.32, 0.72, 0.95),
		Vector2(10.0, 10.0),
		400, 25, 4,
		BuildingSpec.ServiceDomain.WATER, 250, 75.0,
		0.0, 0.0, 0.0
	))

	register_spec(_make(
		&"power_plant", "Power Plant", "Power",
		BuildingSpec.Category.UTILITIES,
		ServiceBuildingGenerator.ServiceType.POWER_PLANT,
		Color(0.95, 0.78, 0.25),
		Vector2(26.0, 22.0),
		1800, 120, 45,
		BuildingSpec.ServiceDomain.POWER, 1000, 140.0,
		35.0, 65.0, -18.0
	))

	register_spec(_make(
		&"recycling_plant", "Recycling Plant", "Recycle",
		BuildingSpec.Category.UTILITIES,
		ServiceBuildingGenerator.ServiceType.RECYCLING_PLANT,
		Color(0.28, 0.78, 0.56),
		Vector2(20.0, 16.0),
		1100, 75, 28,
		BuildingSpec.ServiceDomain.SANITATION, 700, 110.0,
		-18.0, 55.0, 4.0
	))

	register_spec(_make(
		&"hospital", "Hospital", "Hospital",
		BuildingSpec.Category.HEALTH,
		ServiceBuildingGenerator.ServiceType.HOSPITAL,
		Color(0.95, 0.32, 0.32),
		Vector2(24.0, 18.0),
		1500, 110, 60,
		BuildingSpec.ServiceDomain.HEALTH, 600, 110.0,
		2.0, 15.0, 12.0
	))

	register_spec(_make(
		&"police_station", "Police Station", "Police",
		BuildingSpec.Category.SAFETY,
		ServiceBuildingGenerator.ServiceType.POLICE_STATION,
		Color(0.30, 0.52, 0.92),
		Vector2(16.0, 14.0),
		750, 55, 22,
		BuildingSpec.ServiceDomain.POLICE, 350, 85.0,
		0.0, 0.0, 6.0
	))

	register_spec(_make(
		&"fire_station", "Fire Station", "Fire",
		BuildingSpec.Category.SAFETY,
		ServiceBuildingGenerator.ServiceType.FIRE_STATION,
		Color(0.92, 0.38, 0.22),
		Vector2(16.0, 14.0),
		750, 55, 20,
		BuildingSpec.ServiceDomain.FIRE, 350, 85.0,
		0.0, 0.0, 5.0
	))

	register_spec(_make(
		&"school", "School", "School",
		BuildingSpec.Category.EDUCATION,
		ServiceBuildingGenerator.ServiceType.SCHOOL,
		Color(0.45, 0.82, 0.48),
		Vector2(22.0, 18.0),
		950, 70, 30,
		BuildingSpec.ServiceDomain.EDUCATION, 450, 90.0,
		0.0, 0.0, 10.0
	))

	register_spec(_make(
		&"library", "Library", "Library",
		BuildingSpec.Category.CIVIC,
		ServiceBuildingGenerator.ServiceType.LIBRARY,
		Color(0.62, 0.52, 0.88),
		Vector2(16.0, 14.0),
		700, 45, 14,
		BuildingSpec.ServiceDomain.EDUCATION, 350, 85.0,
		0.0, 0.0, 12.0
	))

	register_spec(_make(
		&"bus_stop", "Bus Stop", "Bus Stop",
		BuildingSpec.Category.TRANSIT,
		ServiceBuildingGenerator.ServiceType.BUS_STOP,
		Color(0.92, 0.64, 0.22),
		Vector2(5.0, 2.5),
		120, 8, 1,
		BuildingSpec.ServiceDomain.TRANSIT, 120, 35.0,
		0.0, 0.0, 2.0
	))

	register_spec(_make(
		&"bus_depot", "Bus Depot", "Bus Depot",
		BuildingSpec.Category.TRANSIT,
		ServiceBuildingGenerator.ServiceType.BUS_DEPOT,
		Color(0.88, 0.56, 0.18),
		Vector2(20.0, 16.0),
		950, 65, 24,
		BuildingSpec.ServiceDomain.TRANSIT, 800, 125.0,
		6.0, 25.0, -2.0
	))

	register_spec(_make(
		&"port", "Cargo Port", "Port",
		BuildingSpec.Category.TRANSIT,
		ServiceBuildingGenerator.ServiceType.PORT,
		Color(0.24, 0.62, 0.82),
		Vector2(26.0, 22.0),
		2400, 150, 65,
		BuildingSpec.ServiceDomain.TRANSIT, 1500, 160.0,
		14.0, 45.0, -6.0,
		true
	))

	register_spec(_make(
		&"airport", "Regional Airport", "Airport",
		BuildingSpec.Category.TRANSIT,
		ServiceBuildingGenerator.ServiceType.AIRPORT,
		Color(0.42, 0.68, 0.92),
		Vector2(44.0, 28.0),
		4500, 280, 120,
		BuildingSpec.ServiceDomain.TRANSIT, 3000, 220.0,
		28.0, 75.0, -15.0
	))


static func _make(
	p_id: StringName,
	p_name: String,
	p_short: String,
	p_cat: BuildingSpec.Category,
	p_gen: ServiceBuildingGenerator.ServiceType,
	p_accent: Color,
	p_size: Vector2,
	p_cost: int,
	p_upkeep: int,
	p_jobs: int,
	p_domain: BuildingSpec.ServiceDomain,
	p_cap: int,
	p_cov: float,
	p_poll: float,
	p_poll_rad: float,
	p_lv_delta: float,
	p_requires_coast: bool = false
) -> BuildingSpec:
	var s := BuildingSpec.new()
	s.id = p_id
	s.display_name = p_name
	s.short_label = p_short
	s.category = p_cat
	s.generator_type = p_gen
	s.accent_color = p_accent
	s.footprint_size = p_size
	s.build_cost = p_cost
	s.upkeep = p_upkeep
	s.jobs_provided = p_jobs
	s.service_domain = p_domain
	s.capacity = p_cap
	s.coverage_radius = p_cov
	s.pollution = p_poll
	s.pollution_radius = p_poll_rad
	s.land_value_delta = p_lv_delta
	s.requires_coast = p_requires_coast
	return s

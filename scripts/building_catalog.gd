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
		350, 18, 4,
		BuildingSpec.ServiceDomain.WATER, 400, 75.0,
		0.0, 0.0, 0.0
	))

	register_spec(_make(
		&"water_treatment_plant", "Water Treatment Plant", "Water Plant",
		BuildingSpec.Category.UTILITIES,
		ServiceBuildingGenerator.ServiceType.WATER_TREATMENT_PLANT,
		Color(0.14, 0.58, 0.86),
		Vector2(24.0, 18.0),
		1800, 85, 24,
		BuildingSpec.ServiceDomain.WATER, 2400, 0.0,
		0.0, 0.0, -3.0
	))

	register_spec(_make(
		&"wind_turbine", "Wind Turbine", "Wind",
		BuildingSpec.Category.UTILITIES,
		ServiceBuildingGenerator.ServiceType.WIND_TURBINE,
		Color(0.22, 0.78, 0.72),
		Vector2(10.0, 10.0),
		450, 22, 2,
		BuildingSpec.ServiceDomain.POWER, 260, 0.0,
		0.0, 0.0, 2.0
	))

	register_spec(_make(
		&"power_plant", "Power Plant", "Power",
		BuildingSpec.Category.UTILITIES,
		ServiceBuildingGenerator.ServiceType.POWER_PLANT,
		Color(0.95, 0.78, 0.25),
		Vector2(26.0, 22.0),
		1200, 65, 16,
		BuildingSpec.ServiceDomain.POWER, 1000, 0.0,
		24.0, 48.0, -14.0
	))

	register_spec(_make(
		&"recycling_plant", "Recycling Plant", "Recycle",
		BuildingSpec.Category.UTILITIES,
		ServiceBuildingGenerator.ServiceType.RECYCLING_PLANT,
		Color(0.28, 0.78, 0.56),
		Vector2(20.0, 16.0),
		950, 50, 20,
		BuildingSpec.ServiceDomain.SANITATION, 700, 110.0,
		-18.0, 55.0, 4.0
	))

	register_spec(_make(
		&"hospital", "Hospital", "Hospital",
		BuildingSpec.Category.HEALTH,
		ServiceBuildingGenerator.ServiceType.HOSPITAL,
		Color(0.95, 0.32, 0.32),
		Vector2(24.0, 18.0),
		1250, 75, 45,
		BuildingSpec.ServiceDomain.HEALTH, 850, 110.0,
		2.0, 15.0, 12.0,
		false,
		[
			{
				"level": 2,
				"display_name": "Medical Center",
				"upgrade_cost": 1550,
				"capacity": 1800,
				"upkeep": 130,
				"jobs_provided": 75,
				"land_value_delta": 15.0,
			},
			{
				"level": 3,
				"display_name": "Metro General",
				"upgrade_cost": 2400,
				"capacity": 3100,
				"upkeep": 200,
				"jobs_provided": 115,
				"land_value_delta": 18.0,
			},
		]
	))

	register_spec(_make(
		&"police_station", "Police Station", "Police",
		BuildingSpec.Category.SAFETY,
		ServiceBuildingGenerator.ServiceType.POLICE_STATION,
		Color(0.30, 0.52, 0.92),
		Vector2(16.0, 14.0),
		650, 38, 18,
		BuildingSpec.ServiceDomain.POLICE, 550, 85.0,
		0.0, 0.0, 6.0,
		false,
		[
			{
				"level": 2,
				"display_name": "Police Precinct",
				"upgrade_cost": 800,
				"capacity": 1150,
				"upkeep": 70,
				"jobs_provided": 32,
				"land_value_delta": 8.0,
			},
			{
				"level": 3,
				"display_name": "Police Headquarters",
				"upgrade_cost": 1350,
				"capacity": 2000,
				"upkeep": 110,
				"jobs_provided": 50,
				"land_value_delta": 10.0,
			},
		]
	))

	register_spec(_make(
		&"fire_station", "Fire Station", "Fire",
		BuildingSpec.Category.SAFETY,
		ServiceBuildingGenerator.ServiceType.FIRE_STATION,
		Color(0.92, 0.38, 0.22),
		Vector2(16.0, 14.0),
		650, 38, 16,
		BuildingSpec.ServiceDomain.FIRE, 550, 85.0,
		0.0, 0.0, 5.0,
		false,
		[
			{
				"level": 2,
				"display_name": "Firehouse Annex",
				"upgrade_cost": 800,
				"capacity": 1150,
				"upkeep": 70,
				"jobs_provided": 30,
				"land_value_delta": 7.0,
			},
			{
				"level": 3,
				"display_name": "Fire Headquarters",
				"upgrade_cost": 1350,
				"capacity": 2000,
				"upkeep": 110,
				"jobs_provided": 46,
				"land_value_delta": 9.0,
			},
		]
	))

	register_spec(_make(
		&"school", "School", "School",
		BuildingSpec.Category.EDUCATION,
		ServiceBuildingGenerator.ServiceType.SCHOOL,
		Color(0.45, 0.82, 0.48),
		Vector2(22.0, 18.0),
		850, 48, 24,
		BuildingSpec.ServiceDomain.EDUCATION, 650, 90.0,
		0.0, 0.0, 10.0,
		false,
		[
			{
				"level": 2,
				"display_name": "High School",
				"upgrade_cost": 1050,
				"capacity": 1350,
				"upkeep": 85,
				"jobs_provided": 42,
				"land_value_delta": 12.0,
			},
			{
				"level": 3,
				"display_name": "City Academy",
				"upgrade_cost": 1800,
				"capacity": 2300,
				"upkeep": 135,
				"jobs_provided": 66,
				"land_value_delta": 15.0,
			},
		]
	))

	register_spec(_make(
		&"library", "Library", "Library",
		BuildingSpec.Category.CIVIC,
		ServiceBuildingGenerator.ServiceType.LIBRARY,
		Color(0.62, 0.52, 0.88),
		Vector2(16.0, 14.0),
		600, 32, 12,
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
		800, 45, 18,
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
	p_requires_coast: bool = false,
	p_upgrade_tiers: Array[Dictionary] = []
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
	s.upgrade_tiers = p_upgrade_tiers
	return s

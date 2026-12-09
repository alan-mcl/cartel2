class_name TestCatalog
extends RefCounted


const MODULE_RULES_PATH := "res://data/validation/module_rules.json"
const BAR_SHARED_PLACEHOLDER_ART := "res://assets/ui/locations/bar_placeholder.png"
const OFFICE_SHARED_PLACEHOLDER_ART := "res://assets/ui/locations/office_placeholder.png"


static func _rule_ids(group: String, key: String) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MODULE_RULES_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	var section: Variant = (parsed as Dictionary).get(group, {})
	if typeof(section) != TYPE_DICTIONARY:
		return []
	var rows: Variant = (section as Dictionary).get(key, [])
	if typeof(rows) != TYPE_ARRAY:
		return []
	return rows


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()

	runner.check(
		not _rule_ids("retired_ids", "power").is_empty(),
		"module rules list retired power ids"
	)
	runner.check(not catalog.get_sector("proxima").is_empty(), "proxima sector exists")
	runner.check(not catalog.get_sector("bela").is_empty(), "bela sector exists")

	var module_def := catalog.get_module_def("hw_helios_light_laser")
	runner.check(module_def is ModuleDef, "get_module_def(hw_helios_light_laser) is ModuleDef")
	var weapon_defs: Array = catalog.list_module_defs("weapon")
	runner.check(not weapon_defs.is_empty(), "list_module_defs(weapon) non-empty")
	runner.check(weapon_defs[0] is ModuleDef, "list_module_defs returns ModuleDef")
	runner.check_eq(module_def.category, "weapon", "hw_helios_light_laser category")
	runner.check_eq(module_def.mount, "light_weapon", "hw_helios_light_laser mount")

	var module_dict := catalog.get_module("hw_helios_light_laser")
	runner.check(typeof(module_dict) == TYPE_DICTIONARY, "get_module still returns Dictionary")
	runner.check(module_dict.has("id"), "module dict has id")
	runner.check(module_dict.has("range"), "module dict has range")
	runner.check(module_dict.has("signature"), "module dict has signature")

	var ship_def := catalog.get_ship_def("flare_on_ss")
	runner.check(not ship_def.chassis.is_empty(), "flare_on_ss chassis id")

	var chassis_def := catalog.get_chassis_def("pegasus_chassis")
	var ammo_def := catalog.get_ammunition_def("oc_river_md_round")
	var commodity_def := catalog.get_commodity_def("food_products")
	runner.check(commodity_def is CommodityDef, "get_commodity_def returns CommodityDef")
	var commodity_dict := catalog.get_commodity("food_products")
	runner.check(typeof(commodity_dict) == TYPE_DICTIONARY, "get_commodity still returns Dictionary")
	var economy_def := catalog.get_economy_def("proxima")
	runner.check(economy_def is EconomyDef, "get_economy_def returns EconomyDef")
	runner.check(not economy_def.produce.is_empty(), "proxima economy has produce")
	var economy_dict := catalog.get_economy("proxima")
	runner.check(typeof(economy_dict) == TYPE_DICTIONARY, "get_economy still returns Dictionary")
	runner.check(chassis_def.to_dict()["id"] == "pegasus_chassis", "chassis to_dict round-trip id")
	runner.check(
		ammo_def.to_dict()["damage_packets"]["kinetic"] > 0.0,
		"ammunition to_dict round-trip damage_packets"
	)

	var unspace_def := catalog.get_unspace_def("n4_default")
	runner.check(unspace_def is UnspaceDef, "get_unspace_def(n4_default) is UnspaceDef")
	runner.check_eq(unspace_def.n, 4, "n4_default depth n")
	var unspace := catalog.get_unspace_for_n(4)
	runner.check_eq(str(unspace.get("id", "")), "n4_default", "get_unspace_for_n(4)")
	for depth in range(5, 10):
		var row := catalog.get_unspace_for_n(depth)
		runner.check_eq(str(row.get("id", "")), "n%d_default" % depth, "get_unspace_for_n(%d)" % depth)
		runner.check_eq(int(row.get("n", 0)), depth, "unspace row n matches depth")
	var unspace_dict := catalog.get_unspace("n4_default")
	runner.check(typeof(unspace_dict) == TYPE_DICTIONARY, "get_unspace still returns Dictionary")
	runner.check(not unspace_dict.get("field", {}).is_empty(), "unspace dict includes field")

	var exit_def := InteractableDef.from_dict(catalog.get_interactable("unspace_exit"))
	runner.check(exit_def.kind == InteractableDef.Kind.ARRIVE, "unspace_exit parses as ARRIVE")

	var tycho_world := catalog.get_world("tycho")
	var field: Variant = tycho_world.get("debris_field", {})
	runner.check(
		typeof(field) == TYPE_DICTIONARY and int(field.get("count", 0)) >= 1,
		"catalog tycho defines debris_field count"
	)

	var mapping := catalog.get_mapping("proxima", "bela", 4)
	runner.check(not mapping.is_empty(), "proxima→bela n=4 mapping exists")
	runner.check(int(mapping.get("solution", 0)) == 42, "proxima→bela solution is 42")

	_test_centauri_a_beltworks_public_route(runner, catalog)
	_test_neighbourhood_beacon_sectors(runner, catalog)
	_test_ui_ship_module_art(runner, catalog)
	_validate_hull_descriptions(runner, catalog)

	runner.check_eq(catalog.get_default_background_id(), "trader", "default background is trader")
	runner.check(catalog.list_portrait_paths().size() >= 10, "catalog lists player portraits")
	var leaked := catalog.list_portrait_paths()
	leaked.clear()
	runner.check(
		catalog.list_portrait_paths().size() >= 10,
		"portrait list is not cleared when a caller mutates its copy"
	)
	var has_tester_in_catalog := false
	for entry in catalog.backgrounds_by_id.values():
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == "tester":
			has_tester_in_catalog = true
			break
	runner.check(has_tester_in_catalog, "developer tester background present in catalog data")
	runner.check(not catalog.get_background("trader").is_empty(), "trader background exists")
	runner.check(not catalog.get_background("hotshot").is_empty(), "hotshot background exists")
	runner.check(not catalog.get_background("entrepreneur").is_empty(), "entrepreneur background exists")
	runner.check(not catalog.get_background("outlaw").is_empty(), "outlaw background exists")
	runner.check(not catalog.get_background("soldier").is_empty(), "soldier background exists")
	runner.check(not catalog.get_background("old_money").is_empty(), "old_money background exists")
	runner.check(not catalog.get_background("influencer").is_empty(), "influencer background exists")
	runner.check(not catalog.get_background("white_collar").is_empty(), "white_collar background exists")
	runner.check(not catalog.get_background("mall_rat").is_empty(), "mall_rat background exists")
	runner.check(not catalog.get_background("gambler").is_empty(), "gambler background exists")
	runner.check(not catalog.get_background("broker").is_empty(), "broker background exists")
	runner.check(not catalog.get_background("speculator").is_empty(), "speculator background exists")

	_validate_power_plants(runner, catalog)
	_validate_compute_cores(runner, catalog)
	_validate_life_support(runner, catalog)
	_validate_propulsion(runner, catalog)
	_validate_combat(runner, catalog)
	_validate_habitat_buildings(runner, catalog)
	_validate_corporate_headquarters(runner, catalog)
	_validate_corporation_logos(runner, catalog)
	_validate_share_market(runner, catalog)


static func _validate_corporation_logos(runner: TestRunner, catalog: Catalog) -> void:
	for corp_variant in catalog.list_corporations():
		if typeof(corp_variant) != TYPE_DICTIONARY:
			continue
		var corp_id := str(corp_variant.get("id", ""))
		var logo_path := catalog.corporation_logo_path(corp_id)
		runner.check(not logo_path.is_empty(), "corporation %s has logo texture" % corp_id)
		runner.check(
			ResourceLoader.exists(logo_path),
			"corporation %s logo path loads" % corp_id
		)


static func _validate_share_market(runner: TestRunner, catalog: Catalog) -> void:
	var cfg := catalog.get_share_market_config()
	runner.check(not cfg.is_empty(), "share market config loads")
	var tiers: Variant = cfg.get("tiers", [])
	runner.check(typeof(tiers) == TYPE_ARRAY and tiers.size() >= 4, "share market has ascending tiers")
	var previous := 0
	for tier_variant in tiers:
		var tier: Dictionary = tier_variant
		var minimum := int(tier.get("min_shares", 0))
		runner.check(minimum > previous, "share market tier min_shares ascend")
		previous = minimum
	var prices: Dictionary = cfg.get("nominal_prices", {})
	for corp_variant in catalog.list_corporations():
		var corp_id := str(corp_variant.get("id", ""))
		runner.check(int(prices.get(corp_id, 0)) > 0, "share market prices %s" % corp_id)
	var encounters: Array = catalog.get_encounters_config().get("encounters", [])
	var share_kinds := 0
	for entry_variant in encounters:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		for effect_variant in entry_variant.get("effects", []):
			if typeof(effect_variant) != TYPE_DICTIONARY:
				continue
			if str(effect_variant.get("kind", "")) == "share_event":
				share_kinds += 1
	runner.check(share_kinds >= 4, "share market encounters present")


static func _validate_habitat_buildings(runner: TestRunner, catalog: Catalog) -> void:
	var seen_buildings: Dictionary = {}
	var art_paths: Dictionary = {}
	var shipyard_count := 0

	for habitat in catalog.list_habitat_dicts():
		if typeof(habitat) != TYPE_DICTIONARY:
			continue
		var habitat_id := str(habitat.get("id", ""))
		var art := str(habitat.get("art", ""))
		runner.check(not art.is_empty(), "habitat %s has art" % habitat_id)
		runner.check(
			not art_paths.has(art),
			"habitat %s art path unique" % habitat_id
		)
		art_paths[art] = habitat_id

		if str(habitat.get("type", "habitat")) == "station":
			continue
		shipyard_count = 0
		for building_id_variant in habitat.get("buildings", []):
			var building_id := str(building_id_variant)
			runner.check(
				not seen_buildings.has(building_id),
				"building %s on one habitat only" % building_id
			)
			seen_buildings[building_id] = habitat_id
			var building := catalog.get_building(building_id)
			runner.check(not building.is_empty(), "habitat building %s exists" % building_id)
			var building_art := catalog.get_building_art(building)
			var shared_placeholder := (
				(
					catalog.get_building_type(building) == "bar"
					and building_art == BAR_SHARED_PLACEHOLDER_ART
				)
				or (
					catalog.get_building_type(building) == "corporate_office"
					and building_art == OFFICE_SHARED_PLACEHOLDER_ART
				)
			)
			if shared_placeholder:
				pass
			else:
				runner.check(
					not art_paths.has(building_art),
					"building %s art path unique" % building_id
				)
				art_paths[building_art] = building_id
			if catalog.get_building_type(building) == "shipyard":
				shipyard_count += 1
		runner.check(
			shipyard_count <= 1,
			"habitat %s has at most one shipyard" % habitat_id
		)


## Catalog sizes are content, not contract. Assert a floor so accidental bulk deletion is still
## caught, but do not assert equality - exact counts broke this suite on every SKU addition.
## Do not reintroduce `check_eq` on category sizes.
static func _check_min_count(
	runner: TestRunner,
	actual: int,
	minimum: int,
	label: String
) -> void:
	runner.check(actual >= minimum, "%s (expected >= %d, got %d)" % [label, minimum, actual])


## Every subtype a category declares must have at least one SKU, so a family cannot silently
## vanish from the catalog.
static func _check_subtypes_present(
	runner: TestRunner,
	type_counts: Dictionary,
	label: String
) -> void:
	for type_name in type_counts.keys():
		runner.check(
			int(type_counts[type_name]) > 0,
			"%s: %s represented (got %d)" % [label, str(type_name), int(type_counts[type_name])]
		)


static func _validate_power_plants(runner: TestRunner, catalog: Catalog) -> void:
	var power_modules: Array = catalog.list_modules("power")
	_check_min_count(runner, power_modules.size(), 40, "power plant SKUs")

	var type_counts := {"fission": 0, "fusion": 0, "radioisotope": 0}
	for module_def in power_modules:
		if typeof(module_def) != TYPE_DICTIONARY:
			continue
		var module_id := str(module_def.get("id", ""))
		runner.check(
			not _rule_ids("retired_ids", "power").has(module_id),
			"retired POC plant %s absent" % module_id
		)
		var plant_type := str(module_def.get("plant_type", ""))
		runner.check(not plant_type.is_empty(), "%s has plant_type" % module_id)
		runner.check(not str(module_def.get("brand", "")).is_empty(), "%s has brand" % module_id)
		if type_counts.has(plant_type):
			type_counts[plant_type] += 1
		if plant_type == "radioisotope":
			runner.check_eq(
				float(module_def.get("fuel_consumption", -1.0)),
				0.0,
				"%s radioisotope has zero fuel burn" % module_id
			)

	_check_subtypes_present(runner, type_counts, "power plants")

	for ship_dict in catalog.list_ships():
		if typeof(ship_dict) != TYPE_DICTIONARY:
			continue
		var ship_id := str(ship_dict.get("id", ""))
		var owned := OwnedShip.from_template(
			catalog,
			{
				"id": "%s_test" % ship_id,
				"template_id": ship_id,
				"chassis_id": str(ship_dict.get("chassis", "")),
			}
		)
		var engineering := ShipAssembly.get_engineering_block(catalog, owned)
		var generation := float(engineering.get("idle_power_available", 0.0))
		var idle_requested := float(engineering.get("idle_power_requested", 0.0))
		runner.check(generation > 0.0, "%s template has a power plant" % ship_id)
		runner.check(
			generation >= idle_requested,
			"%s plant covers idle power demand" % ship_id
		)


static func _validate_compute_cores(runner: TestRunner, catalog: Catalog) -> void:
	var computer_modules: Array = catalog.list_modules("computer")
	_check_min_count(runner, computer_modules.size(), 35, "compute core SKUs")

	var retired := _rule_ids("retired_ids", "computer")
	var type_counts := {"silicon": 0, "photon": 0, "quantum": 0}
	for module_def in computer_modules:
		if typeof(module_def) != TYPE_DICTIONARY:
			continue
		var module_id := str(module_def.get("id", ""))
		runner.check(
			not module_id in retired,
			"retired POC computer %s absent" % module_id
		)
		var core_type := str(module_def.get("core_type", ""))
		runner.check(not core_type.is_empty(), "%s has core_type" % module_id)
		runner.check(not str(module_def.get("brand", "")).is_empty(), "%s has brand" % module_id)
		runner.check(
			not module_def.has("compute_demand"),
			"%s has no compute_demand" % module_id
		)
		var capabilities: Variant = module_def.get("capabilities", [])
		runner.check(
			typeof(capabilities) == TYPE_ARRAY and capabilities.has("basic_hud"),
			"%s grants basic_hud" % module_id
		)
		if type_counts.has(core_type):
			type_counts[core_type] += 1

	_check_subtypes_present(runner, type_counts, "compute cores")

	for ship_dict in catalog.list_ships():
		if typeof(ship_dict) != TYPE_DICTIONARY:
			continue
		var ship_id := str(ship_dict.get("id", ""))
		var owned := OwnedShip.from_template(
			catalog,
			{
				"id": "%s_compute_test" % ship_id,
				"template_id": ship_id,
				"chassis_id": str(ship_dict.get("chassis", "")),
			}
		)
		var engineering := ShipAssembly.get_engineering_block(catalog, owned)
		var capacities: Dictionary = engineering.get("capacities", {})
		var compute_capacity := float(capacities.get("compute_capacity", 0.0))
		var idle_compute_demand := float(engineering.get("idle_compute_demand", 0.0))
		runner.check(compute_capacity > 0.0, "%s template has a compute core" % ship_id)
		runner.check(
			compute_capacity >= idle_compute_demand,
			"%s core covers idle compute demand" % ship_id
		)


static func _validate_propulsion(runner: TestRunner, catalog: Catalog) -> void:
	var propulsion_modules: Array = catalog.list_modules("propulsion")
	_check_min_count(runner, propulsion_modules.size(), 40, "propulsion SKUs")

	var retired := _rule_ids("retired_ids", "propulsion")
	var type_counts := {
		"chemical": 0,
		"hydro_thermal": 0,
		"electric_plasma": 0,
		"direct_fusion": 0,
		"antimatter": 0,
		"gravitic": 0,
		"integrated_sail": 0,
	}
	for module_def in propulsion_modules:
		if typeof(module_def) != TYPE_DICTIONARY:
			continue
		var module_id := str(module_def.get("id", ""))
		runner.check(
			not module_id in retired,
			"retired POC propulsion %s absent" % module_id
		)
		var engine_type := str(module_def.get("engine_type", ""))
		runner.check(not engine_type.is_empty(), "%s has engine_type" % module_id)
		runner.check(not str(module_def.get("brand", "")).is_empty(), "%s has brand" % module_id)
		runner.check(
			not _rule_ids("banned_makers", "propulsion").has(str(module_def.get("maker", ""))),
			"%s propulsion maker is allowed" % module_id
		)
		if type_counts.has(engine_type):
			type_counts[engine_type] += 1
		if engine_type == "integrated_sail":
			runner.check_eq(
				float(module_def.get("fuel_consumption", -1.0)),
				0.0,
				"%s sail has zero fuel burn" % module_id
			)

	_check_subtypes_present(runner, type_counts, "engines")

	for ship_dict in catalog.list_ships():
		if typeof(ship_dict) != TYPE_DICTIONARY:
			continue
		var ship_id := str(ship_dict.get("id", ""))
		var owned := OwnedShip.from_template(
			catalog,
			{
				"id": "%s_propulsion_test" % ship_id,
				"template_id": ship_id,
				"chassis_id": str(ship_dict.get("chassis", "")),
			}
		)
		var assembled := ShipAssembler.assemble_owned(catalog, owned)
		runner.check(
			assembled.get_propulsion_module_def() != null,
			"%s template has a main engine" % ship_id
		)


static func _validate_life_support(runner: TestRunner, catalog: Catalog) -> void:
	var life_support_modules: Array = catalog.list_modules("life_support")
	_check_min_count(runner, life_support_modules.size(), 35, "life support SKUs")

	var retired := _rule_ids("retired_ids", "life_support")
	for module_def in life_support_modules:
		if typeof(module_def) != TYPE_DICTIONARY:
			continue
		var module_id := str(module_def.get("id", ""))
		runner.check(
			not module_id in retired,
			"retired POC life support %s absent" % module_id
		)
		runner.check(not str(module_def.get("brand", "")).is_empty(), "%s has brand" % module_id)
		runner.check(
			module_def.has("compute_demand"),
			"%s has compute_demand" % module_id
		)
		var crew := float(module_def.get("life_support_capacity", 0.0))
		runner.check(crew >= 1.0 and crew <= 6.0, "%s crew is 1–6" % module_id)
		var capabilities: Variant = module_def.get("capabilities", [])
		var cap_list: Array = []
		if typeof(capabilities) == TYPE_ARRAY:
			cap_list = capabilities
		for cap in cap_list:
			var cap_id := str(cap)
			runner.check(
				cap_id == "ls_comfort" or cap_id == "ls_luxury" or cap_id == "ls_habitat",
				"%s has valid life support flag %s" % [module_id, cap_id]
			)
		var volume := float(module_def.get("volume", 0.0))
		var floor := _life_support_volume_floor(crew, cap_list)
		runner.check(
			volume + 0.0001 >= floor,
			"%s volume %.1f meets floor %.1f" % [module_id, volume, floor]
		)

	for ship_dict in catalog.list_ships():
		if typeof(ship_dict) != TYPE_DICTIONARY:
			continue
		var ship_id := str(ship_dict.get("id", ""))
		var owned := OwnedShip.from_template(
			catalog,
			{
				"id": "%s_lss_test" % ship_id,
				"template_id": ship_id,
				"chassis_id": str(ship_dict.get("chassis", "")),
			}
		)
		var engineering := ShipAssembly.get_engineering_block(catalog, owned)
		var capacities: Dictionary = engineering.get("capacities", {})
		var envelope: Dictionary = engineering.get("envelope", {})
		var lss_capacity := float(capacities.get("life_support_capacity", 0.0))
		var compute_capacity := float(capacities.get("compute_capacity", 0.0))
		var idle_compute_demand := float(engineering.get("idle_compute_demand", 0.0))
		var volume_used := float(envelope.get("volume_used", 0.0))
		var volume_limit := float(envelope.get("volume", 0.0))
		var dry_mass := float(envelope.get("dry_mass", 0.0))
		var mass_limit := float(envelope.get("mass_limit", 0.0))
		runner.check(lss_capacity >= 1.0, "%s template has life support" % ship_id)
		runner.check(
			compute_capacity >= idle_compute_demand,
			"%s life support fits idle compute budget" % ship_id
		)
		runner.check(
			volume_used <= volume_limit + 0.0001,
			"%s assembled volume %.2f ≤ %.1f" % [ship_id, volume_used, volume_limit]
		)
		runner.check(
			dry_mass <= mass_limit + 0.0001,
			"%s assembled mass %.2f ≤ %.1f" % [ship_id, dry_mass, mass_limit]
		)


static func _validate_combat(runner: TestRunner, catalog: Catalog) -> void:
	var weapons: Array = catalog.list_modules("weapon")
	_check_min_count(runner, weapons.size(), 25, "weapon SKUs")

	var armour: Array = catalog.list_modules("armour")
	_check_min_count(runner, armour.size(), 12, "armour SKUs")

	var shields: Array = catalog.list_modules("shield")
	_check_min_count(runner, shields.size(), 10, "shield SKUs")

	for module_def in weapons:
		if typeof(module_def) != TYPE_DICTIONARY:
			continue
		var module_id := str(module_def.get("id", ""))
		runner.check(not str(module_def.get("weapon_type", "")).is_empty(), "%s has weapon_type" % module_id)
		runner.check(not str(module_def.get("delivery_type", "")).is_empty(), "%s has delivery_type" % module_id)
		runner.check(not str(module_def.get("brand", "")).is_empty(), "%s has brand" % module_id)
		runner.check(
			not _rule_ids("banned_makers", "weapon").has(str(module_def.get("maker", ""))),
			"%s weapon maker is allowed" % module_id
		)

	for module_def in armour:
		if typeof(module_def) != TYPE_DICTIONARY:
			continue
		var module_id := str(module_def.get("id", ""))
		runner.check(module_def.has("protection"), "%s has protection profile" % module_id)
		runner.check(
			not _rule_ids("banned_makers", "armour").has(str(module_def.get("maker", ""))),
			"%s armour maker is allowed" % module_id
		)

	var assembled := ShipAssembler.assemble(catalog, "pegasus_p101")
	var state := ShipCombatState.from_assembled(assembled)
	var result := ShipCombat.resolve_hit(
		assembled,
		state,
		"ballistic",
		{"kinetic": 40.0}
	)
	runner.check(float(result.get("hull_damage", 0.0)) > 0.0, "pegasus takes kinetic hull damage")
	result = ShipCombat.resolve_hit(
		assembled,
		state,
		"beam",
		{"energy": 30.0}
	)
	runner.check(result.has("defence_layers"), "combat hit reports defence_layers")

	var retired := _rule_ids("retired_ids", "weapon")
	var weapon_ids: Dictionary = {}
	for module_def in catalog.list_modules("weapon"):
		if typeof(module_def) == TYPE_DICTIONARY:
			weapon_ids[str(module_def.get("id", ""))] = true
	for old_id in retired:
		runner.check(not weapon_ids.has(old_id), "retired weapon id absent: %s" % old_id)


static func _life_support_volume_floor(crew: float, capabilities: Array) -> float:
	var habitat := capabilities.has("ls_habitat")
	var band := "spartan"
	if capabilities.has("ls_luxury"):
		band = "luxury"
	elif capabilities.has("ls_comfort"):
		band = "comfort"
	var per_crew := 2.5
	if habitat:
		match band:
			"comfort":
				per_crew = 11.0
			"luxury":
				per_crew = 14.0
			_:
				per_crew = 8.0
	else:
		match band:
			"comfort":
				per_crew = 5.0
			"luxury":
				per_crew = 7.0
			_:
				per_crew = 2.5
	var floor := per_crew * crew
	if not habitat and crew <= 1.0:
		floor = maxf(floor, 4.0)
	return floor


static func _test_centauri_a_beltworks_public_route(runner: TestRunner, catalog: Catalog) -> void:
	runner.check(not catalog.get_sector("centauri_a_beltworks").is_empty(), "centauri_a_beltworks sector exists")
	var belt_world := catalog.get_world("centauri_a_beltworks")
	runner.check(not belt_world.has("planet"), "beltworks world has no planet block")
	runner.check(belt_world.has("orbital_ring"), "beltworks world has orbital ring")

	var route_count := 0
	var partners: Array[String] = []
	for route_variant in catalog.list_routes():
		if typeof(route_variant) != TYPE_DICTIONARY:
			continue
		var route: Dictionary = route_variant
		var a := str(route.get("a", ""))
		var b := str(route.get("b", ""))
		if a == "centauri_a_beltworks" or b == "centauri_a_beltworks":
			route_count += 1
			partners.append(b if a == "centauri_a_beltworks" else a)

	runner.check(route_count >= 1, "beltworks has a public route")
	runner.check("proxima" in partners, "beltworks public route reaches proxima")

	var mapping := catalog.get_mapping("proxima", "centauri_a_beltworks", 4)
	runner.check(not mapping.is_empty(), "proxima→beltworks n=4 mapping exists")
	runner.check(
		catalog.get_mapping("centauri_a_beltworks", "proxima", 4).is_empty() == false,
		"beltworks→proxima n=4 mapping exists"
	)

	var beacon: Variant = belt_world.get("translation_beacon", {})
	runner.check(typeof(beacon) == TYPE_DICTIONARY and not beacon.is_empty(), "beltworks has translation_beacon")
	runner.check(not belt_world.has("jump_gate"), "beltworks has no jump_gate")
	runner.check_eq(str(beacon.get("destination", "")), "proxima", "beltworks beacon tuned to proxima")


static func _validate_hull_descriptions(runner: TestRunner, catalog: Catalog) -> void:
	_check_min_count(runner, catalog.list_chassis().size(), 8, "chassis catalog entries")
	for entry in catalog.list_chassis():
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var chassis_id := str(entry.get("id", ""))
		runner.check(
			not str(entry.get("description", "")).strip_edges().is_empty(),
			"chassis %s has description" % chassis_id
		)
	_check_min_count(runner, catalog.list_ships().size(), 33, "ship template catalog entries")
	for ship_dict in catalog.list_ships():
		if typeof(ship_dict) != TYPE_DICTIONARY:
			continue
		var ship_id := str(ship_dict.get("id", ""))
		runner.check(
			not str(ship_dict.get("description", "")).strip_edges().is_empty(),
			"ship template %s has description" % ship_id
		)


static func _test_ui_ship_module_art(runner: TestRunner, catalog: Catalog) -> void:
	for category in ModuleIcons.MODULE_CATEGORIES:
		var icon_path := ModuleIcons.path_for_category(category)
		runner.check(
			ResourceLoader.exists(icon_path),
			"module category icon exists: %s" % category
		)
	for entry in catalog.list_chassis():
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var chassis_id := str(entry.get("id", ""))
		var header := str(entry.get("header", ""))
		var sprite := str(entry.get("sprite", ""))
		runner.check(not header.is_empty(), "chassis %s has header art path" % chassis_id)
		runner.check(header != sprite, "chassis %s header differs from world sprite" % chassis_id)
		runner.check(
			ResourceLoader.exists(header),
			"chassis %s header texture exists" % chassis_id
		)


static func _test_neighbourhood_beacon_sectors(runner: TestRunner, catalog: Catalog) -> void:
	var proxima_sites: Array[String] = ["acb1", "acb2", "acb3", "terminus"]
	for sector_id in proxima_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "proxima")
	var tycho_sites: Array[String] = [
		"vulcan_research",
		"regulus_belt",
		"denarius_ii",
		"typhon_xvi",
	]
	for sector_id in tycho_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "tycho")
	var pelagos_sites: Array[String] = [
		"pelagos_belt",
		"janus_ii",
		"caldera",
		"tulima",
	]
	for sector_id in pelagos_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "pelagos")
	var bela_sites: Array[String] = [
		"aurelia",
		"boreas",
		"calypso_vi",
		"hesper",
		"kestrel",
	]
	for sector_id in bela_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "bela")
	var irasia_sites: Array[String] = [
		"alecto",
		"new_ceres",
		"virginis_belt",
		"varda_iii",
		"varda_belt",
		"cressida",
	]
	for sector_id in irasia_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "irasia")
	var tokirev_sites: Array[String] = [
		"scoria",
		"ursa_belt",
		"ursa_belt_shipyard",
		"ursa_xvi",
		"ursa_xxix",
		"long_drift",
	]
	for sector_id in tokirev_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "tokirev")
	var fennet_sites: Array[String] = [
		"junkers_world",
		"swan",
		"freediver",
		"nostromo",
		"eternum",
	]
	for sector_id in fennet_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "fennet")
	var fortuna_sites: Array[String] = [
		"cocytus",
		"sapphire_xvi",
		"vesuvius_v",
		"tc_inner_disc",
		"tc_outer_disc",
		"terminary",
	]
	for sector_id in fortuna_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "fortuna")
	var new_carthage_sites: Array[String] = [
		"byrsa",
		"depot_61c",
		"tanit_xx",
		"nightjar",
	]
	for sector_id in new_carthage_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "new_carthage")
	var horizon_sites: Array[String] = [
		"alpha_disc",
		"cueball",
		"halo_station",
		"kb_station_i",
		"kb_station_ii",
		"kb_station_iii",
		"nocturn",
	]
	for sector_id in horizon_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "horizon")
	var titania_sites: Array[String] = [
		"titania_v",
		"titania_ixx",
		"tartarus",
	]
	for sector_id in titania_sites:
		_test_beacon_outpost_route(runner, catalog, sector_id, "titania")


static func _is_hq_building(building: Dictionary) -> bool:
	return bool(building.get("headquarters", false) or building.get("HQ", false))


static func _validate_corporate_headquarters(runner: TestRunner, catalog: Catalog) -> void:
	for corp_variant in catalog.list_corporations():
		if typeof(corp_variant) != TYPE_DICTIONARY:
			continue
		var corp: Dictionary = corp_variant
		var corp_id := str(corp.get("id", ""))
		var hq: Variant = corp.get("hq", {})
		runner.check(typeof(hq) == TYPE_DICTIONARY, "corporation %s has hq" % corp_id)
		if typeof(hq) != TYPE_DICTIONARY:
			continue
		var placement := str(hq.get("placement", ""))
		runner.check(not placement.is_empty(), "corporation %s hq placement" % corp_id)
		if placement == "planet":
			runner.check(
				not hq.has("location_id"),
				"planet hq %s has no location_id" % corp_id
			)
			continue
		var location_id := str(hq.get("location_id", ""))
		runner.check(not location_id.is_empty(), "corporation %s hq location_id" % corp_id)
		var location := catalog.get_habitat(location_id)
		runner.check(not location.is_empty(), "hq location %s exists for %s" % [location_id, corp_id])
		var hq_building_id := ""
		for building_id_variant in location.get("buildings", []):
			var building_id := str(building_id_variant)
			var building := catalog.get_building(building_id)
			if str(building.get("corporation_id", "")) != corp_id:
				continue
			if _is_hq_building(building):
				hq_building_id = building_id
				break
		runner.check(
			not hq_building_id.is_empty(),
			"corporation %s has headquarters building at %s" % [corp_id, location_id]
		)
		if str(location.get("type", "habitat")) == "station":
			var terminal_count := 0
			var hq_count := 0
			for building_id_variant in location.get("buildings", []):
				var building := catalog.get_building(str(building_id_variant))
				match catalog.get_building_type(building):
					"terminal":
						terminal_count += 1
					"corporate_office":
						if _is_hq_building(building):
							hq_count += 1
			runner.check(terminal_count >= 1, "station %s has a terminal" % location_id)
			runner.check(hq_count >= 1, "station %s has an hq desk" % location_id)


static func _test_beacon_outpost_route(
	runner: TestRunner, catalog: Catalog, sector_id: String, hub_id: String
) -> void:
	runner.check(not catalog.get_sector(sector_id).is_empty(), "sector %s exists" % sector_id)
	var world := catalog.get_world(sector_id)
	runner.check(world.has("orbital_ring"), "%s world has orbital ring" % sector_id)

	var route_count := 0
	var partners: Array[String] = []
	for route_variant in catalog.list_routes():
		if typeof(route_variant) != TYPE_DICTIONARY:
			continue
		var route: Dictionary = route_variant
		var a := str(route.get("a", ""))
		var b := str(route.get("b", ""))
		if a == sector_id or b == sector_id:
			route_count += 1
			partners.append(b if a == sector_id else a)

	runner.check(route_count >= 1, "%s has a public route" % sector_id)
	runner.check(hub_id in partners, "%s public route reaches %s" % [sector_id, hub_id])
	runner.check(
		not catalog.get_mapping(hub_id, sector_id, 4).is_empty(),
		"%s→%s n=4 mapping exists" % [hub_id, sector_id]
	)
	runner.check(
		not catalog.get_mapping(sector_id, hub_id, 4).is_empty(),
		"%s→%s n=4 mapping exists" % [sector_id, hub_id]
	)

	var beacon: Variant = world.get("translation_beacon", {})
	runner.check(typeof(beacon) == TYPE_DICTIONARY and not beacon.is_empty(), "%s has translation_beacon" % sector_id)
	runner.check(not world.has("jump_gate"), "%s has no jump_gate" % sector_id)
	runner.check_eq(str(beacon.get("destination", "")), hub_id, "%s beacon tuned to hub" % sector_id)

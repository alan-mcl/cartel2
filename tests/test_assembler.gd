class_name TestAssembler
extends RefCounted


static func run(runner: TestRunner, tree: SceneTree = null) -> void:
	var catalog := Catalog.load_default()

	for ship_id in ["flare_on_ss", "pegasus_p101"]:
		var assembled := ShipAssembler.assemble(catalog, ship_id)
		runner.check(not assembled.id.is_empty(), "%s assembles" % ship_id)
		runner.check(assembled.stats.max_speed > 0.0, "%s max_speed > 0" % ship_id)
		runner.check(assembled.stats.forward_thrust > 0.0, "%s forward_thrust > 0" % ship_id)

	_test_cargo_capabilities(runner, catalog)
	_test_chassis_def_keeps_dictionary(runner, catalog)
	_test_stock_list_meta(runner, catalog)
	_test_module_status_row_tooltip(runner, catalog, tree)
	_test_compatible_slots_tooltip(runner, catalog)
	_test_pharmaseal_on_pegasus(runner, catalog)
	_test_full_load_limits_fitting_and_launch(runner, catalog)
	_test_templates_fit_a_full_load(runner, catalog)
	_test_seed_skips_unfired_rounds(runner, catalog)
	_test_rearm_charges_the_repair_index(runner, catalog)
	_test_partial_rearm_at_fill_ratio(runner, catalog)
	_test_partial_refuel_when_broke(runner, catalog)
	_test_install_refusal_matches_install(runner, catalog)
	_test_fit_index_matches_brute_force(runner, catalog)
	_test_assemble_owned_fit_matches_full(runner, catalog)
	_test_can_obtain_part(runner, catalog)


static func _test_cargo_capabilities(runner: TestRunner, catalog: Catalog) -> void:
	var owned := OwnedShip.from_template(
		catalog,
		{
			"id": "cargo_cap_test",
			"template_id": "flare_on_ss",
			"chassis_id": "flare_on_chassis",
		}
	)
	owned.set_module("other_1", "cargo_bay_10")
	var plain := ShipAssembler.assemble_owned(catalog, owned)
	runner.check(not plain.has_capability("refrigerated"), "assembler: plain cargo bay lacks refrigerated")
	owned.set_module("other_1", "ok_coolstore_10")
	var cold := ShipAssembler.assemble_owned(catalog, owned)
	runner.check(cold.has_capability("refrigerated"), "assembler: refrigerated bay grants flag")
	owned.set_module("other_1", "cargo_bay_10")
	owned.set_module("other_2", "gi_pharma_cold_10")
	var mixed := ShipAssembler.assemble_owned(catalog, owned)
	runner.check(mixed.has_capability("biohazard"), "assembler: mixed bays OR biohazard")
	runner.check(mixed.has_capability("refrigerated"), "assembler: mixed bays OR refrigerated")


static func _test_chassis_def_keeps_dictionary(runner: TestRunner, catalog: Catalog) -> void:
	var assembled := ShipAssembler.assemble(catalog, "flare_on_ss")
	runner.check(assembled.chassis_def != null, "assembler: chassis def is stored")
	runner.check(
		not assembled.chassis_sprite().is_empty(),
		"assembler: assembled ship exposes chassis sprite from the def"
	)
	assembled.set_chassis(
		ChassisDef.from_dict({
			"id": "stub_id",
			"name": "Stub",
			"maker": "Test",
			"description": "",
			"maneuver": "low",
			"hits": 4.0,
			"sprite": "res://stub.svg",
			"header": "STUB",
			"mass": 1.0,
			"mass_limit": 2.0,
			"volume": 1.0,
			"mounts": {},
		})
	)
	runner.check_eq(assembled.chassis_maneuver(), "low", "assembler: chassis stub supplies maneuver")
	runner.check_eq(assembled.chassis_hits(), 4, "assembler: chassis stub supplies hits")
	runner.check_eq(assembled.chassis_sprite(), "res://stub.svg", "assembler: chassis stub supplies the sprite")
	assembled.set_chassis(
		ChassisDef.from_dict({
			"id": "typed",
			"name": "Typed",
			"maker": "Test",
			"description": "Typed chassis",
			"mass": 1.0,
			"hits": 9.0,
			"mass_limit": 2.0,
			"volume": 1.0,
			"maneuver": "high",
			"sprite": "res://typed.svg",
			"header": "TYPED",
			"mounts": {},
		})
	)
	runner.check(assembled.has_chassis(), "assembler: a chassis def counts as present")
	runner.check_eq(assembled.chassis_sprite(), "res://typed.svg", "assembler: chassis sprite from the def")
	runner.check_eq(assembled.chassis_id(), "typed", "assembler: chassis id from the def")
	runner.check_eq(assembled.chassis_header(), "TYPED", "assembler: chassis header from the def")


static func _test_stock_list_meta(runner: TestRunner, catalog: Catalog) -> void:
	var prop: Dictionary = {}
	for mod in catalog.list_modules():
		if str((mod as Dictionary).get("category", "")) == "propulsion":
			prop = mod as Dictionary
			break
	if not prop.is_empty():
		var prop_meta := ModuleSpecText.format_stock_list_meta("propulsion", prop)
		runner.check(prop_meta.contains("thrust"), "propulsion stock meta mentions thrust")
	var lss: Dictionary = {}
	for mod in catalog.list_modules():
		if str((mod as Dictionary).get("category", "")) == "life_support":
			lss = mod as Dictionary
			break
	if not lss.is_empty():
		var lss_meta := ModuleSpecText.format_stock_list_meta("life_support", lss)
		runner.check(lss_meta.contains("crew"), "life_support stock meta mentions crew")
	var habitat_lss: Dictionary = {}
	for mod in catalog.list_modules():
		var data := mod as Dictionary
		if str(data.get("category", "")) != "life_support":
			continue
		var capabilities: Variant = data.get("capabilities", [])
		if typeof(capabilities) == TYPE_ARRAY and (capabilities as Array).has("ls_habitat"):
			habitat_lss = data
			break
	if not habitat_lss.is_empty():
		var habitat_tooltip := ModuleSpecText.format_tooltip(habitat_lss)
		runner.check(habitat_tooltip.contains("Habitat"), "life_support tooltip shows Habitat label")
		runner.check(
			not habitat_tooltip.contains("ls_habitat"),
			"life_support tooltip omits raw ls_habitat id"
		)
	runner.check(
		ModuleSpecText.format_stock_list_meta("unknown_category", {}).is_empty(),
		"unknown stock category yields empty meta"
	)
	var ammo_weapon: Dictionary = {}
	for mod in catalog.list_modules():
		var data := mod as Dictionary
		if str(data.get("category", "")) != "weapon":
			continue
		if str(data.get("ammunition_type", "")).is_empty():
			continue
		ammo_weapon = data
		break
	if not ammo_weapon.is_empty():
		var weapon_meta := ModuleSpecText.format_stock_list_meta("weapon", ammo_weapon)
		runner.check(
			not weapon_meta.contains(str(ammo_weapon.get("ammunition_type", ""))),
			"weapon stock meta omits ammunition type"
		)
		runner.check(weapon_meta.contains("·"), "weapon stock meta keeps type and delivery")
		var ammo_tooltip := ModuleSpecText.format_tooltip(ammo_weapon)
		runner.check(
			ammo_tooltip.contains("Ammunition type"),
			"weapon tooltip lists ammunition type"
		)
	var packet_weapon: Dictionary = {}
	for mod in catalog.list_modules():
		var data := mod as Dictionary
		if str(data.get("category", "")) != "weapon":
			continue
		var packets: Variant = data.get("damage_packets", {})
		if typeof(packets) != TYPE_DICTIONARY or packets.is_empty():
			continue
		packet_weapon = data
		break
	if not packet_weapon.is_empty():
		var packet_meta := ModuleSpecText.format_stock_list_meta("weapon", packet_weapon)
		var packets: Dictionary = packet_weapon.get("damage_packets", {})
		for packet_key in packets.keys():
			runner.check(
				not packet_meta.contains(str(packet_key).capitalize()),
				"weapon stock meta omits damage packets"
			)
			break
		var packet_tooltip := ModuleSpecText.format_tooltip(packet_weapon)
		runner.check(
			packet_tooltip.contains("Damage packets"),
			"weapon tooltip lists damage packets"
		)


static func _test_module_status_row_tooltip(
	runner: TestRunner,
	catalog: Catalog,
	tree: SceneTree
) -> void:
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		runner.check(false, "module status row: SceneTree available")
		return
	var module_def := catalog.get_module_def("hw_glimmer_glance")
	if module_def == null:
		runner.check(false, "module status row: sample module exists")
		return
	var tooltip := ModuleSpecText.format_tooltip(module_def.to_dict())
	runner.check(not tooltip.is_empty(), "module status row: sample tooltip non-empty")
	var host := Control.new()
	tree.root.add_child(host)
	var row := ModuleIcons.make_module_status_row(
		"sensor",
		module_def.name,
		module_def.category,
		120.0,
		tooltip
	)
	host.add_child(row)
	runner.check_eq(row.tooltip_text, tooltip, "module status row: tooltip on row")
	host.queue_free()


static func _test_compatible_slots_tooltip(runner: TestRunner, catalog: Catalog) -> void:
	var pharma := catalog.get_module_def("hanseatic_pharma_4")
	runner.check(pharma != null, "compatible slots: PharmaSeal module exists")
	if pharma != null:
		var pharma_tip := ModuleSpecText.format_tooltip(pharma.to_dict())
		runner.check(
			pharma_tip.contains("Compatible slots: Other"),
			"compatible slots: PharmaSeal lists Other"
		)
		runner.check(
			not pharma_tip.contains("Compatible mounts:"),
			"compatible slots: PharmaSeal omits raw Compatible mounts"
		)
		runner.check(
			not pharma_tip.contains("Mount:"),
			"compatible slots: PharmaSeal omits SPECS Mount line"
		)
	var ammo := catalog.get_module_def("oc_river_md_magazine_200")
	runner.check(ammo != null, "compatible slots: River magazine exists")
	if ammo != null:
		var ammo_tip := ModuleSpecText.format_tooltip(ammo.to_dict())
		runner.check(
			ammo_tip.contains("Compatible slots:"),
			"compatible slots: magazine has Compatible slots line"
		)
		runner.check(
			ammo_tip.contains("Light Weapon"),
			"compatible slots: magazine humanises light_weapon"
		)
		runner.check(
			not ammo_tip.contains("Compatible mounts:"),
			"compatible slots: magazine omits raw Compatible mounts"
		)


static func _test_pharmaseal_on_pegasus(runner: TestRunner, catalog: Catalog) -> void:
	var owned := OwnedShip.from_template(
		catalog,
		{
			"id": "pharma_pegasus",
			"template_id": "pegasus_p101",
			"chassis_id": "pegasus_chassis",
		}
	)
	var free_other := ""
	for slot_variant in ShipAssembler.list_visible_slots(catalog, owned):
		var candidate := str(slot_variant)
		if candidate.begins_with("other_") and owned.get_module_id(candidate).is_empty():
			free_other = candidate
			break
	runner.check(not free_other.is_empty(), "pharmaseal: Pegasus has a free Other slot")
	var refused := ShipAssembler.validate_install(
		catalog, owned, free_other, "hanseatic_pharma_4"
	)
	runner.check(not bool(refused.get("ok", false)), "pharmaseal: extra bay refused on stock P101")
	runner.check(
		str(refused.get("reason", "")).contains("fully loaded"),
		"pharmaseal: refusal names full-load mass"
	)

	var cargo_slot := ""
	for entry in owned.modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("module_id", "")) == "cargo_bay_10":
			cargo_slot = str(entry.get("slot", ""))
			break
	runner.check(not cargo_slot.is_empty(), "pharmaseal: stock cargo bay slot found")
	var replaced := ShipAssembler.validate_install(
		catalog, owned, cargo_slot, "hanseatic_pharma_4"
	)
	runner.check(bool(replaced.get("ok", false)), "pharmaseal: replacing cargo bay is allowed")


static func _test_full_load_limits_fitting_and_launch(runner: TestRunner, catalog: Catalog) -> void:
	var owned := OwnedShip.from_template(
		catalog,
		{
			"id": "mass_fit",
			"template_id": "flare_on_ss",
			"chassis_id": "flare_on_chassis",
		}
	)
	var slot := ""
	for slot_variant in ShipAssembler.list_slots_for_chassis(catalog.get_chassis_def("flare_on_chassis")):
		var candidate := str(slot_variant)
		if candidate.begins_with("other_") and owned.get_module_id(candidate).is_empty():
			slot = candidate
			break
	runner.check(not slot.is_empty(), "assembler: flare has a free slot for the mass check")
	var before := owned.get_module_id(slot)
	var refused := ShipAssembler.validate_install(catalog, owned, slot, "cargo_bay_20")
	runner.check(not bool(refused.get("ok", false)), "assembler: a 20 t bay that fits dry is refused when full")
	runner.check(
		str(refused.get("reason", "")).contains("fully loaded"),
		"assembler: the refusal names the full load"
	)
	runner.check_eq(owned.get_module_id(slot), before, "assembler: a refused install changes nothing")

	var launched := OwnedShip.from_template(
		catalog,
		{
			"id": "mass_launch",
			"template_id": "flare_on_ss",
			"chassis_id": "flare_on_chassis",
		}
	)
	runner.check(
		ShipAssembly.undock_blockers(catalog, launched).is_empty(),
		"assembler: an empty flare can undock"
	)
	launched.add_cargo("minerals", 20)
	var blocked := ShipAssembly.undock_blockers(catalog, launched)
	var saw_mass := false
	for reason in blocked:
		if str(reason).contains("mass limit"):
			saw_mass = true
	runner.check(saw_mass, "assembler: cargo over the limit blocks undock")
	launched.remove_cargo("minerals", 20)
	runner.check(
		ShipAssembly.undock_blockers(catalog, launched).is_empty(),
		"assembler: offloading the cargo clears the mass block"
	)


static func _test_templates_fit_a_full_load(runner: TestRunner, catalog: Catalog) -> void:
	var checked := 0
	for ship_variant in catalog.list_ships():
		if typeof(ship_variant) != TYPE_DICTIONARY:
			continue
		var ship_id := str(ship_variant.get("id", ""))
		var template := catalog.get_ship_def(ship_id)
		if template == null:
			continue
		var owned := OwnedShip.from_template(
			catalog,
			{
				"id": "full_%s" % ship_id,
				"template_id": ship_id,
				"chassis_id": template.chassis,
			}
		)
		var assembled := ShipAssembler.assemble_owned(catalog, owned)
		var full := ShipAssembler.projected_full_mass(catalog, owned, assembled)
		var limit := float(assembled.envelope.get("mass_limit", 0.0))
		runner.check(
			full <= limit,
			"assembler: %s full load %.2f t is within %.1f t" % [ship_id, full, limit]
		)
		checked += 1
	runner.check(checked >= 8, "assembler: full-load check covers the roster")


static func _test_seed_skips_unfired_rounds(runner: TestRunner, catalog: Catalog) -> void:
	var owned := OwnedShip.from_template(
		catalog,
		{
			"id": "seed_unfired",
			"template_id": "pegasus_p101",
			"chassis_id": "pegasus_chassis",
		}
	)
	var magazine_slot := ""
	for entry_variant in owned.modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		if str((entry_variant as Dictionary).get("module_id", "")) == "oc_river_md_light_magazine_200":
			magazine_slot = str((entry_variant as Dictionary).get("slot", ""))
			break
	runner.check(not magazine_slot.is_empty(), "assembler: the P101 fit has a light magazine to swap")
	owned.set_module(magazine_slot, "oc_river_md_magazine_200")
	owned.ammunition.clear()
	ShipAssembler.seed_ammunition(catalog, owned)
	runner.check_eq(
		owned.get_ammo_count("oc_river_md_round"),
		200,
		"assembler: seeding fills the light round a mass driver fires"
	)
	runner.check_eq(
		owned.get_ammo_count("oc_river_md_heavy_round"),
		0,
		"assembler: seeding skips heavy rounds no fitted weapon fires"
	)


static func _test_rearm_charges_the_repair_index(runner: TestRunner, catalog: Catalog) -> void:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "REARM-1", "trader"), "assembler: rearm session starts")
	var ship := session.get_current_owned_ship()
	if ship == null:
		runner.check(false, "assembler: trader has a ship to rearm")
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var caps: Dictionary = assembled.capacities.get("ammunition_capacity", {})
	var capacity := int(caps.get("oc_river_md_round", 0))
	runner.check(capacity > 10, "assembler: trader magazine holds light rounds")
	ship.ammunition = {"oc_river_md_round": 10.0}
	var index := ShipAssembly.repair_price_index(session, catalog)
	runner.check(index > 0.0, "assembler: rearm has a repair index")
	var missing := capacity - 10
	var unit := catalog.get_ammunition_def("oc_river_md_round").cost
	var expected := int(ceil(float(missing) * unit * index - 0.000001))
	var quote := ShipAssembly.rearm_quote(session, catalog, ship.id)
	runner.check(bool(quote.get("enabled", false)), "assembler: a short magazine can be rearmed")
	runner.check_eq(int(quote.get("cost", 0)), expected, "assembler: rearm bill is cost times the index")
	var credits_before := session.wallet.credits
	runner.check(ShipAssembly.rearm_ship(session, catalog, ship.id), "assembler: rearm fills the magazine")
	runner.check_eq(owned_ammo(ship), capacity, "assembler: rearm restores the listed capacity")
	runner.check_eq(session.wallet.credits, credits_before - expected, "assembler: rearm spends the bill")
	runner.check_eq(
		int(session.career.expenses_by_source.get("ammunition", 0)),
		expected,
		"assembler: rearm is an ammunition expense"
	)
	var full := ShipAssembly.rearm_quote(session, catalog, ship.id)
	runner.check(not bool(full.get("enabled", false)), "assembler: a full magazine is not rearmed again")

	ship.ammunition = {"oc_river_md_round": 10.0}
	session.wallet.credits = 0
	runner.check(not ShipAssembly.rearm_ship(session, catalog, ship.id), "assembler: rearm refuses an empty wallet")
	runner.check_eq(owned_ammo(ship), 10, "assembler: a refused rearm leaves the magazine")

	session.sandbox = true
	var sandbox_credits := session.wallet.credits
	var spent := int(session.career.expenses_by_source.get("ammunition", 0))
	runner.check(ShipAssembly.rearm_ship(session, catalog, ship.id), "assembler: sandbox rearm is free")
	runner.check_eq(session.wallet.credits, sandbox_credits, "assembler: sandbox rearm spends nothing")
	runner.check_eq(
		int(session.career.expenses_by_source.get("ammunition", 0)),
		spent,
		"assembler: sandbox rearm is not an expense"
	)
	runner.check_eq(owned_ammo(ship), capacity, "assembler: sandbox rearm still fills the magazine")


static func owned_ammo(ship: OwnedShip) -> int:
	return ship.get_ammo_count("oc_river_md_round")


static func _test_partial_rearm_at_fill_ratio(runner: TestRunner, catalog: Catalog) -> void:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "PARTIAL-R", "trader"), "assembler: partial rearm session starts")
	var ship := session.get_current_owned_ship()
	if ship == null:
		runner.check(false, "assembler: partial rearm has a ship")
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var caps: Dictionary = assembled.capacities.get("ammunition_capacity", {})
	var capacity := int(caps.get("oc_river_md_round", 0))
	runner.check(capacity > 0, "assembler: partial rearm ship has a magazine")
	ship.ammunition = {"oc_river_md_round": 0.0}
	var index := ShipAssembly.repair_price_index(session, catalog)
	var unit := catalog.get_ammunition_def("oc_river_md_round").cost
	var full_quote := ShipAssembly.rearm_quote(session, catalog, ship.id, 1.0)
	var half_quote := ShipAssembly.rearm_quote(session, catalog, ship.id, 0.5)
	var full_cost := int(full_quote.get("cost", 0))
	var half_cost := int(half_quote.get("cost", 0))
	var expected_half := int(ceil(float(capacity) * 0.5 * unit * index - 0.000001))
	runner.check_eq(half_cost, expected_half, "assembler: partial rearm bill matches half capacity")
	runner.check(
		abs(half_cost * 2 - full_cost) <= 1,
		"assembler: partial rearm cost is about half of a full rearm"
	)
	var credits_before := session.wallet.credits
	runner.check(
		ShipAssembly.rearm_ship(session, catalog, ship.id, 0.5),
		"assembler: partial rearm succeeds"
	)
	var target := int(float(capacity) * 0.5)
	runner.check_eq(owned_ammo(ship), target, "assembler: partial rearm fills to half capacity")
	runner.check_eq(session.wallet.credits, credits_before - half_cost, "assembler: partial rearm spends the quoted bill")
	runner.check_eq(
		int(session.career.expenses_by_source.get("ammunition", 0)),
		half_cost,
		"assembler: partial rearm records ammunition spend"
	)


static func _test_partial_refuel_when_broke(runner: TestRunner, catalog: Catalog) -> void:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "PARTIAL-F", "trader"), "assembler: partial refuel session starts")
	var ship := session.get_current_owned_ship()
	if ship == null:
		runner.check(false, "assembler: partial refuel has a ship")
		return
	var fuel_id := ShipFuel.propulsion_fuel_id(catalog, ship)
	runner.check(not fuel_id.is_empty(), "assembler: partial refuel ship has propulsion fuel")
	ShipFuel.set_amount(ship, fuel_id, 0.0)
	var full_quote := ShipAssembly.refuel_quote(session, catalog, ship.id, 1.0)
	var half_quote := ShipAssembly.refuel_quote(session, catalog, ship.id, 0.5)
	var full_cost := int(full_quote.get("cost", 0))
	var half_cost := int(half_quote.get("cost", 0))
	runner.check(full_cost > half_cost, "assembler: partial refuel costs less than a full tank")
	var tight := maxi(half_cost, full_cost - 1)
	session.wallet.credits = tight
	var broke_full := ShipAssembly.refuel_quote(session, catalog, ship.id, 1.0)
	var broke_half := ShipAssembly.refuel_quote(session, catalog, ship.id, 0.5)
	runner.check(
		tight < full_cost,
		"assembler: partial refuel test wallet cannot pay for a full tank"
	)
	runner.check(not bool(broke_full.get("enabled", false)), "assembler: full refuel unaffordable on a tight wallet")
	runner.check(bool(broke_half.get("enabled", false)), "assembler: partial refuel still affordable")
	session.wallet.credits = half_cost
	runner.check(ShipAssembly.refuel_ship(session, catalog, ship.id, 0.5), "assembler: partial refuel applies")
	var capacity := ShipFuel.capacity_for_fuel(catalog, ship, fuel_id)
	var expected := ShipFuel.target_amount_for_ratio(capacity, 0.0, 0.5)
	runner.check(
		abs(ShipFuel.get_amount(ship, fuel_id) - expected) < 0.05,
		"assembler: partial refuel reaches the half-tank target"
	)


static func _test_install_refusal_matches_install(runner: TestRunner, catalog: Catalog) -> void:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "REFUSE-1", "trader"), "assembler: install_refusal session starts")
	var ship := session.get_current_owned_ship()
	if ship == null:
		runner.check(false, "assembler: install_refusal has a ship")
		return
	var slot := "other_1"
	var part_id := "cargo_bay_10"
	session.add_spare_part(part_id, 1)
	var refusal := ShipAssembly.install_refusal(session, catalog, ship, slot, part_id)
	runner.check(refusal.is_empty(), "assembler: install_refusal allows cargo bay on other_1")
	runner.check(
		ShipAssembly.install_module(session, catalog, ship.id, slot, part_id),
		"assembler: install_module agrees with empty refusal"
	)
	runner.check_eq(ship.get_module_id(slot), part_id, "assembler: install_refusal path installed the bay")
	var bad := ShipAssembly.install_refusal(session, catalog, ship, "main_engine_1", part_id)
	runner.check(not bad.is_empty(), "assembler: install_refusal rejects cargo on main engine")


static func _test_fit_index_matches_brute_force(runner: TestRunner, catalog: Catalog) -> void:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "FIT-IDX", "trader"), "assembler: fit_index session starts")
	var ship := session.get_current_owned_ship()
	if ship == null:
		runner.check(false, "assembler: fit_index has a ship")
		return
	var index := ShipAssembly.fit_index(session, catalog, ship)
	var visible := ShipAssembler.list_visible_slots(catalog, ship)
	var checked := 0
	for part_entry in ShipAssembly.list_yard_parts(catalog):
		var part_id := str(part_entry.get("id", ""))
		if part_id.is_empty():
			continue
		var expected := false
		for slot_variant in visible:
			if ShipAssembly.install_refusal(session, catalog, ship, str(slot_variant), part_id).is_empty():
				expected = true
				break
		runner.check_eq(
			bool(index.get(part_id, false)),
			expected,
			"assembler: fit_index[%s] matches brute force" % part_id
		)
		checked += 1
		if checked >= 40:
			break
	runner.check(checked >= 40, "assembler: fit_index checked a floor of modules")


static func _test_assemble_owned_fit_matches_full(runner: TestRunner, catalog: Catalog) -> void:
	var compared := 0
	for ship_def in catalog.list_ships():
		if typeof(ship_def) != TYPE_DICTIONARY:
			continue
		var template_id := str(ship_def.get("id", ""))
		if template_id.is_empty():
			continue
		var owned := OwnedShip.from_template(
			catalog,
			{
				"id": "fit_cmp_%s" % template_id,
				"template_id": template_id,
				"chassis_id": str(ship_def.get("chassis", "")),
			}
		)
		var full := ShipAssembler.assemble_owned(catalog, owned)
		var lean := ShipAssembler.assemble_owned_fit(catalog, owned)
		runner.check_eq(
			lean.envelope,
			full.envelope,
			"assembler: fit envelope matches full for %s" % template_id
		)
		runner.check_eq(
			lean.capacities,
			full.capacities,
			"assembler: fit capacities match full for %s" % template_id
		)
		compared += 1
	runner.check(compared >= 1, "assembler: fit build compared at least one template")


static func _test_can_obtain_part(runner: TestRunner, catalog: Catalog) -> void:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "OBTAIN-1", "trader"), "assembler: can_obtain session starts")
	var part_id := "cargo_bay_10"
	var cost := ShipAssembly.get_part_cost(catalog, part_id)
	runner.check(cost > 0, "assembler: can_obtain part has a price")
	session.wallet.credits = 0
	runner.check(
		not ShipAssembly.can_obtain_part(session, catalog, part_id),
		"assembler: can_obtain false when broke and no spare"
	)
	session.add_spare_part(part_id, 1)
	runner.check(
		ShipAssembly.can_obtain_part(session, catalog, part_id),
		"assembler: can_obtain true with a spare"
	)
	session.remove_spare_part(part_id, 1)
	session.wallet.credits = cost
	runner.check(
		ShipAssembly.can_obtain_part(session, catalog, part_id),
		"assembler: can_obtain true when credits cover the price"
	)
	session.player.sandbox = true
	session.wallet.credits = 0
	runner.check(
		ShipAssembly.can_obtain_part(session, catalog, part_id),
		"assembler: can_obtain true in sandbox"
	)

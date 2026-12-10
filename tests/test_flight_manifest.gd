class_name TestFlightManifest
extends RefCounted


static func run(runner: TestRunner, tree: SceneTree = null) -> void:
	var catalog := Catalog.load_default()
	_test_modules_for_current_ship(runner, catalog)
	_test_trade_cargo_listed(runner, catalog)
	_test_passengers_filtered_by_ship(runner, catalog)
	_test_freight_filtered_by_ship(runner, catalog)
	_test_hold_totals_include_freight_reserves(runner, catalog)
	_test_empty_sections(runner, catalog)
	_test_scans_separate_from_freight(runner, catalog)
	_test_charter_row_tooltip_and_deadline_seconds(runner, catalog)
	_test_missions_combined_and_stats(runner, catalog)
	_test_unpowered_engine_and_guards(runner, catalog)
	_test_unpowered_sensor_envelope(runner, catalog)
	_test_unpowered_drops_capabilities(runner, catalog)
	_test_starved_computer_drops_basic_hud(runner, catalog)
	_test_zero_generation_marks_engine_not_live(runner, catalog)
	_test_manage_powered_flag_follows_live(runner, catalog)
	_test_unpowered_computer_drops_compute_budget(runner, catalog)
	_test_pilot_snapshot(runner, catalog)
	_test_mission_tiles_soft_update_preserves_tooltip(runner, tree)


static func _simulation() -> Simulation:
	return Simulation.new()


static func _missions(simulation: Simulation) -> MissionSubsystem:
	return simulation.get_subsystem("missions") as MissionSubsystem


static func _session(runner: TestRunner, catalog: Catalog, callsign: String) -> GameSession:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, callsign, "tester"), "flight manifest: session starts")
	return session


static func _snapshot(
	session: GameSession,
	catalog: Catalog,
	missions: MissionSubsystem
) -> Dictionary:
	return FlightManifest.build(session, catalog, missions)


static func _test_modules_for_current_ship(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-MOD")
	var missions := _missions(_simulation())
	var snap := _snapshot(session, catalog, missions)
	runner.check(not str(snap.get("ship_name", "")).is_empty(), "flight manifest: ship name present")
	var modules: Array = snap.get("modules", [])
	runner.check(modules.size() >= 3, "flight manifest: at least three fitted modules")
	for row_variant in modules:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		runner.check(not str(row.get("slot", "")).is_empty(), "flight manifest: module slot set")
		runner.check(not str(row.get("module_id", "")).is_empty(), "flight manifest: module id set")
		runner.check(not str(row.get("name", "")).is_empty(), "flight manifest: module name set")
		runner.check(row.has("powered"), "flight manifest: module powered flag")
		runner.check(row.has("can_toggle_power"), "flight manifest: module can_toggle_power flag")


static func _test_trade_cargo_listed(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-CGO")
	var ship := session.get_current_owned_ship()
	runner.check(ship != null, "flight manifest: current ship for cargo")
	if ship == null:
		return
	ship.add_cargo("food_products", 2)
	ship.cargo_cost_basis["food_products"] = 240
	var missions := _missions(_simulation())
	var snap := _snapshot(session, catalog, missions)
	var cargo: Array = snap.get("cargo", [])
	runner.check(cargo.size() >= 1, "flight manifest: cargo row present")
	var found := false
	for row_variant in cargo:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		if str(row.get("commodity_id", "")) == "food_products":
			found = true
			runner.check_eq(int(row.get("quantity", 0)), 2, "flight manifest: cargo quantity")
			runner.check_eq(int(row.get("average_cost", 0)), 120, "flight manifest: cargo average cost")
	runner.check(found, "flight manifest: food_products listed")


static func _test_passengers_filtered_by_ship(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MNF-PAX")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	var other := session.fleet.owned_ships[0] if session.fleet.owned_ships.size() > 0 else null
	if other != null and other.id == ship.id and session.fleet.owned_ships.size() > 1:
		other = session.fleet.owned_ships[1]
	missions.passengers.accepted.append({
		"charter_id": "pax_other",
		"ship_id": other.id if other != null else "other_ship",
		"role_title": "Other ship charter",
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "irasia_habitat",
		"destination_name": "Irasia",
		"quantity": 1,
		"reward": 50,
		"deadline_hours": 12,
	})
	missions.passengers.accepted.append({
		"charter_id": "pax_mine",
		"ship_id": ship.id,
		"role_title": "My charter",
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "bela_orbital_habitat",
		"destination_name": "Bela Orbital",
		"quantity": 2,
		"reward": 100,
		"deadline_hours": 24,
	})
	var snap := _snapshot(session, catalog, missions)
	var passengers: Array = snap.get("passengers", [])
	runner.check_eq(passengers.size(), 1, "flight manifest: one passenger charter for current ship")
	if passengers.is_empty():
		return
	var row: Dictionary = passengers[0]
	runner.check_eq(str(row.get("title", "")), "My charter", "flight manifest: passenger title")


static func _test_freight_filtered_by_ship(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MNF-FRT")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	missions.freight.accepted.append({
		"charter_id": "frt_mine",
		"ship_id": ship.id,
		"cargo_title": "Test lot",
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "irasia_habitat",
		"destination_name": "Irasia",
		"tonnes": 3.5,
		"reward": 200,
		"deadline_hours": 48,
	})
	var snap := _snapshot(session, catalog, missions)
	var freight: Array = snap.get("freight", [])
	runner.check_eq(freight.size(), 1, "flight manifest: freight row for current ship")
	if freight.is_empty():
		return
	var row: Dictionary = freight[0]
	runner.check(str(row.get("meta", "")).contains("3.5 t"), "flight manifest: freight tonnes in meta")
	var lots: Array = snap.get("freight_lots", [])
	runner.check_eq(lots.size(), 1, "flight manifest: freight lot for cargo tab")
	if not lots.is_empty():
		var lot: Dictionary = lots[0]
		runner.check_eq(str(lot.get("name", "")), "Test lot", "flight manifest: freight lot name")
		runner.check(
			is_equal_approx(float(lot.get("tonnes", 0.0)), 3.5),
			"flight manifest: freight lot exposes tonnes"
		)


static func _test_hold_totals_include_freight_reserves(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MNF-HLD")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	ship.add_cargo("food_products", 1)
	missions.freight.accepted.append({
		"charter_id": "frt_reserve",
		"ship_id": ship.id,
		"tonnes": 2.0,
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "irasia_habitat",
		"destination_name": "Irasia",
	})
	var snap := _snapshot(session, catalog, missions)
	var trade_mass := float(snap.get("trade_cargo_mass_t", -1.0))
	var hold_used := float(snap.get("hold_used_t", -1.0))
	runner.check(trade_mass >= 0.0, "flight manifest: trade cargo mass reported")
	runner.check(hold_used >= trade_mass + 1.99, "flight manifest: hold used includes freight reserves")


static func _test_empty_sections(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-EMP")
	var missions := _missions(_simulation())
	var snap := _snapshot(session, catalog, missions)
	runner.check((snap.get("cargo", []) as Array).is_empty(), "flight manifest: empty cargo list")
	runner.check((snap.get("passengers", []) as Array).is_empty(), "flight manifest: empty passengers")
	runner.check((snap.get("freight", []) as Array).is_empty(), "flight manifest: empty freight")
	runner.check((snap.get("scans", []) as Array).is_empty(), "flight manifest: empty scans")


static func _test_scans_separate_from_freight(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MNF-SCN")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	missions.scans.accepted.append({
		"charter_id": "scn_mine",
		"ship_id": ship.id,
		"designation": "Field survey",
		"origin_habitat_id": "proxima_habitat",
		"site_label": "Proxima",
		"reward": 75,
		"deadline_hours": 12,
	})
	var snap := _snapshot(session, catalog, missions)
	runner.check((snap.get("freight", []) as Array).is_empty(), "flight manifest: scans not listed under freight")
	var scans: Array = snap.get("scans", [])
	runner.check_eq(scans.size(), 1, "flight manifest: scan row under scans")
	if scans.is_empty():
		return
	runner.check_eq(str((scans[0] as Dictionary).get("title", "")), "Field survey", "flight manifest: scan title")


static func _test_charter_row_tooltip_and_deadline_seconds(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MNF-TIP")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	session.gst_seconds = 1000.0
	missions.freight.accepted.append({
		"charter_id": "frt_deadline",
		"ship_id": ship.id,
		"cargo_title": "Timed lot",
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "irasia_habitat",
		"destination_name": "Irasia",
		"tonnes": 1.0,
		"reward": 50,
		"deadline_gst": 1000.0 + 3663.0,
	})
	var snap := _snapshot(session, catalog, missions)
	var freight: Array = snap.get("freight", [])
	runner.check_eq(freight.size(), 1, "flight manifest: freight for deadline test")
	if freight.is_empty():
		return
	var row: Dictionary = freight[0]
	runner.check_eq(
		str(row.get("id", "")),
		"freight:frt_deadline",
		"flight manifest: charter row id is kind-prefixed"
	)
	var deadline := str(row.get("deadline", ""))
	runner.check(deadline.contains("03s"), "flight manifest: deadline includes seconds")
	var tooltip := str(row.get("tooltip", "")).strip_edges()
	runner.check(not tooltip.is_empty(), "flight manifest: charter tooltip present")
	runner.check(tooltip.contains("Timed lot"), "flight manifest: tooltip includes cargo title")


static func _test_missions_combined_and_stats(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MNF-ALL")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	missions.freight.accepted.append({
		"charter_id": "frt_all",
		"ship_id": ship.id,
		"cargo_title": "Combined lot",
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "irasia_habitat",
		"destination_name": "Irasia",
		"tonnes": 1.0,
		"reward": 40,
		"deadline_hours": 8,
	})
	var snap := _snapshot(session, catalog, missions)
	var combined: Array = snap.get("missions", [])
	runner.check(combined.size() >= 1, "flight manifest: combined missions list")
	var stats: Dictionary = snap.get("stats", {})
	runner.check(float(stats.get("power_generation", 0.0)) > 0.0, "flight manifest: stats power")
	runner.check(float(stats.get("hull_max", 0.0)) > 0.0, "flight manifest: stats hull")
	var signature: Dictionary = snap.get("signature", {})
	runner.check(signature.has("thermal"), "flight manifest: signature thermal")
	runner.check(signature.has("gravitational"), "flight manifest: signature gravitational")
	runner.check(signature.has("electromagnetic"), "flight manifest: signature electromagnetic")
	runner.check(signature.has("computational"), "flight manifest: signature computational")


static func _test_unpowered_engine_and_guards(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-PWR")
	var ship := session.get_current_owned_ship()
	runner.check(ship != null, "flight manifest: ship for power-off")
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var engine_slot := ""
	var life_slot := ""
	var plant_slot := ""
	for entry_variant in assembled.installed_modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null:
			continue
		match module_def.category:
			"propulsion":
				if engine_slot.is_empty():
					engine_slot = str(entry.get("slot", ""))
			"life_support":
				if life_slot.is_empty():
					life_slot = str(entry.get("slot", ""))
			"power":
				if plant_slot.is_empty():
					plant_slot = str(entry.get("slot", ""))
	runner.check(not engine_slot.is_empty(), "flight manifest: finds propulsion slot")
	if engine_slot.is_empty():
		return

	runner.check(
		not ship.set_slot_powered(life_slot, false, "life_support"),
		"flight manifest: life support cannot power off"
	)
	runner.check(
		not ship.set_slot_powered(plant_slot, false, "power"),
		"flight manifest: power plant cannot power off"
	)
	runner.check(ship.set_slot_powered(engine_slot, false, "propulsion"), "flight manifest: engine powers off")
	runner.check(not ship.is_slot_powered(engine_slot), "flight manifest: engine unpowered")

	var state := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{"thrust": true, "boost": false, "in_flight": true, "fire": false},
		1
	)
	runner.check(
		float(state.power_requested_by_category.get("propulsion", 0.0)) <= 0.001,
		"flight manifest: unpowered engine draws no propulsion power"
	)
	runner.check(state.thrust_factor <= 0.001, "flight manifest: unpowered engine gives no thrust")

	var saved := ship.to_dict()
	var reloaded := OwnedShip.from_dict(saved)
	runner.check(not reloaded.is_slot_powered(engine_slot), "flight manifest: unpowered slots persist")


static func _test_unpowered_sensor_envelope(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-SEN")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var sensor_slots: Array[String] = []
	for entry_variant in assembled.modules_in_category("sensor"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		sensor_slots.append(str((entry_variant as Dictionary).get("slot", "")))
	runner.check(sensor_slots.size() >= 1, "flight manifest: fitted sensor present")
	if sensor_slots.is_empty():
		return
	for slot in sensor_slots:
		ship.set_slot_powered(slot, false, "sensor")
	var state := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{"thrust": false, "boost": false, "in_flight": true, "fire": false},
		1
	)
	runner.check(not bool(state.active_systems.get("sensors", true)), "flight manifest: sensors off when all unpowered")
	var profile := SensorSystem.sensor_profile(assembled, state, true)
	runner.check(
		float(profile.get("range", 1.0)) <= 0.001,
		"flight manifest: unpowered sensors drop from envelope"
	)


static func _test_unpowered_drops_capabilities(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-CAP")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var computer_slot := ""
	for entry_variant in assembled.installed_modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null or module_def.category != "computer":
			continue
		var caps: Array = module_def.capabilities
		if caps.has("basic_hud"):
			computer_slot = str(entry.get("slot", ""))
			break
	runner.check(not computer_slot.is_empty(), "flight manifest: finds computer with basic_hud")
	if computer_slot.is_empty():
		return
	runner.check(
		assembled.has_capability("basic_hud"),
		"flight manifest: fitted computer grants basic_hud"
	)
	ship.set_slot_powered(computer_slot, false, "computer")
	runner.check(
		not assembled.has_capability("basic_hud", ship.unpowered_slots),
		"flight manifest: unpowered computer drops basic_hud"
	)
	ship.set_slot_powered(computer_slot, true, "computer")
	runner.check(
		assembled.has_capability("basic_hud", ship.unpowered_slots),
		"flight manifest: repowered computer restores basic_hud"
	)


static func _test_starved_computer_drops_basic_hud(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-LIVE")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var computer_slot := ""
	for entry_variant in assembled.installed_modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null or module_def.category != "computer":
			continue
		if module_def.capabilities.has("basic_hud"):
			computer_slot = str(entry.get("slot", ""))
			break
	runner.check(not computer_slot.is_empty(), "flight manifest live: finds computer with basic_hud")
	if computer_slot.is_empty():
		return

	var combat := ShipCombatState.from_assembled(assembled)
	var base_power := float(assembled.capacities.get("power_generation", 0.0))
	combat.power_integrity_lost = base_power
	var starved := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{"thrust": false, "boost": false, "in_flight": true, "fire": false},
		1,
		combat
	)
	runner.check(ship.unpowered_slots.is_empty(), "flight manifest live: starve does not write unpowered_slots")
	runner.check(
		not starved.is_slot_live(computer_slot),
		"flight manifest live: starved computer not live"
	)
	runner.check(
		not assembled.has_capability("basic_hud", starved.live_slots, true),
		"flight manifest live: starved computer drops basic_hud"
	)

	combat.power_integrity_lost = 0.0
	var restored := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{"thrust": false, "boost": false, "in_flight": true, "fire": false},
		1,
		combat
	)
	runner.check(
		restored.is_slot_live(computer_slot),
		"flight manifest live: restored generation brings computer live"
	)
	runner.check(
		assembled.has_capability("basic_hud", restored.live_slots, true),
		"flight manifest live: restored generation returns basic_hud"
	)


static func _test_zero_generation_marks_engine_not_live(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-ENG0")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var engine_slot := ""
	for entry_variant in assembled.modules_in_category("propulsion"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		engine_slot = str((entry_variant as Dictionary).get("slot", ""))
		if not engine_slot.is_empty():
			break
	runner.check(not engine_slot.is_empty(), "flight manifest live: finds propulsion slot")
	if engine_slot.is_empty():
		return

	var combat := ShipCombatState.from_assembled(assembled)
	combat.power_integrity_lost = float(assembled.capacities.get("power_generation", 0.0))
	var state := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{"thrust": true, "boost": false, "in_flight": true, "fire": false},
		1,
		combat
	)
	runner.check(not state.is_slot_live(engine_slot), "flight manifest live: zero generation marks engine not live")


static func _test_manage_powered_flag_follows_live(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-MNG")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var computer_slot := ""
	for entry_variant in assembled.installed_modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null or module_def.category != "computer":
			continue
		if module_def.capabilities.has("basic_hud"):
			computer_slot = str(entry.get("slot", ""))
			break
	if computer_slot.is_empty():
		return

	session.world.docked = false
	var combat := session.build_combat_state(assembled)
	combat.power_integrity_lost = float(assembled.capacities.get("power_generation", 0.0))
	session.apply_combat_state(combat)

	var missions := _missions(_simulation())
	var snap := _snapshot(session, catalog, missions)
	var found := false
	for row_variant in snap.get("modules", []):
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		if str(row.get("slot", "")) != computer_slot:
			continue
		found = true
		runner.check(not bool(row.get("powered", true)), "flight manifest manage: starved computer shows off")
		break
	runner.check(found, "flight manifest manage: computer row present")
	runner.check(ship.is_slot_powered(computer_slot), "flight manifest manage: manual request still on")


static func _test_unpowered_computer_drops_compute_budget(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-CU")
	var ship := session.get_current_owned_ship()
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var computer_slot := ""
	var computer_cu := 0.0
	var sensor_slot := ""
	for entry_variant in assembled.installed_modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null:
			continue
		var slot := str(entry.get("slot", ""))
		if module_def.category == "computer" and computer_slot.is_empty():
			if module_def.capabilities.has("basic_hud"):
				computer_slot = slot
				computer_cu = module_def.compute_capacity
		elif module_def.category == "sensor" and sensor_slot.is_empty():
			if module_def.compute_demand > 0.0:
				sensor_slot = slot
	runner.check(not computer_slot.is_empty(), "flight manifest cu: finds computer")
	runner.check(computer_cu > 0.0, "flight manifest cu: computer supplies CU")
	runner.check(not sensor_slot.is_empty(), "flight manifest cu: finds sensor with compute demand")
	if computer_slot.is_empty() or sensor_slot.is_empty():
		return

	var powered := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{"thrust": false, "boost": false, "in_flight": true, "fire": false},
		1
	)
	runner.check(
		powered.compute_capacity >= computer_cu - 0.001,
		"flight manifest cu: live budget includes core when powered"
	)
	runner.check(powered.is_slot_live(sensor_slot), "flight manifest cu: sensor live with core on")

	ship.set_slot_powered(computer_slot, false, "computer")
	runner.check_eq(
		ship.unpowered_slots.size(),
		1,
		"flight manifest cu: only computer marked unpowered"
	)
	runner.check(ship.unpowered_slots.has(computer_slot), "flight manifest cu: computer in unpowered_slots")

	var offline := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{"thrust": false, "boost": false, "in_flight": true, "fire": false},
		1
	)
	runner.check(
		offline.compute_capacity <= powered.compute_capacity - computer_cu + 0.001,
		"flight manifest cu: offline core drops operating CU budget"
	)
	runner.check(
		offline.compute_capacity < offline.compute_demand
		or offline.compute_capacity <= 0.001,
		"flight manifest cu: demand exceeds or empties reduced budget"
	)
	runner.check(
		not offline.is_slot_live(sensor_slot),
		"flight manifest cu: sensor sheds when core CU is gone"
	)
	runner.check(
		not assembled.has_capability("local_sensor", offline.live_slots, true),
		"flight manifest cu: local_sensor drops with shed sensor"
	)


static func _test_pilot_snapshot(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "MNF-PLT")
	session.player.sanctions = [
		{"infraction_id": "unlawful_fire", "fine": 250, "recorded_gst": session.world.gst_seconds},
	]
	var missions := _missions(_simulation())
	var snap := _snapshot(session, catalog, missions)
	runner.check(snap.has("pilot"), "flight manifest: pilot key present")
	var pilot: Dictionary = snap.get("pilot", {})
	runner.check_eq(str(pilot.get("callsign", "")), "MNF-PLT", "flight manifest: pilot callsign")
	runner.check(not str(pilot.get("background_id", "")).is_empty(), "flight manifest: pilot background id")
	runner.check(not str(pilot.get("background_name", "")).is_empty(), "flight manifest: pilot background name")
	runner.check_eq(int(pilot.get("credits", -1)), session.wallet.credits, "flight manifest: pilot credits")
	runner.check_eq(int(pilot.get("reputation", -1)), session.player.reputation, "flight manifest: pilot reputation")
	runner.check_eq(int(pilot.get("sanctions_total", 0)), 250, "flight manifest: pilot sanctions total")
	var sanctions: Array = pilot.get("sanctions", [])
	runner.check_eq(sanctions.size(), 1, "flight manifest: pilot sanctions list")
	if not sanctions.is_empty() and typeof(sanctions[0]) == TYPE_DICTIONARY:
		runner.check_eq(int((sanctions[0] as Dictionary).get("fine", 0)), 250, "flight manifest: pilot sanction fine")
		runner.check(
			not str((sanctions[0] as Dictionary).get("label", "")).is_empty(),
			"flight manifest: pilot sanction label"
		)
	runner.check(pilot.has("credit_outstanding"), "flight manifest: pilot credit outstanding")
	runner.check(pilot.has("nett_worth"), "flight manifest: pilot nett worth")
	runner.check(pilot.has("nett_profit"), "flight manifest: pilot nett profit")
	runner.check(int(pilot.get("ships_owned", 0)) >= 1, "flight manifest: pilot ships owned")
	runner.check(not str(pilot.get("current_ship", "")).is_empty(), "flight manifest: pilot current ship")
	runner.check(not str(pilot.get("location", "")).is_empty(), "flight manifest: pilot location")
	runner.check(not str(pilot.get("gst_date", "")).is_empty(), "flight manifest: pilot GST date")
	runner.check(not str(pilot.get("time_mode", "")).is_empty(), "flight manifest: pilot time mode")

	session.fleet.owned_ships.clear()
	session.fleet.current_ship_id = ""
	var empty_ship := _snapshot(session, catalog, missions)
	var empty_pilot: Dictionary = empty_ship.get("pilot", {})
	runner.check_eq(
		str(empty_pilot.get("callsign", "")),
		"MNF-PLT",
		"flight manifest: pilot persists without current ship"
	)
	runner.check_eq(int(empty_pilot.get("ships_owned", -1)), 0, "flight manifest: ships owned zero when cleared")


static func _test_mission_tiles_soft_update_preserves_tooltip(
	runner: TestRunner, tree: SceneTree
) -> void:
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		runner.check(false, "flight manifest: SceneTree available for soft update")
		return
	var OverlayScript := load("res://scripts/ui/flight_manifest_overlay.gd")
	var overlay = OverlayScript.new()
	tree.root.add_child(overlay)
	var grid := GridContainer.new()
	grid.name = "MissionsGrid"
	overlay.add_child(grid)
	overlay._missions_grid = grid

	var row_a := {
		"id": "freight:soft_1",
		"title": "Soft lot",
		"route": "A → B",
		"meta": "1.0 t · d50",
		"deadline": "Within 2 h",
		"tooltip": "Keep this tooltip",
	}
	overlay._populate_missions([row_a])
	runner.check_eq(grid.get_child_count(), 1, "flight manifest: soft update starts with one tile")
	var panel := grid.get_child(0) as PanelContainer
	runner.check(panel != null, "flight manifest: soft update tile is a panel")
	if panel == null:
		overlay.free()
		return
	var tip_before := panel.tooltip_text
	runner.check_eq(str(panel.get_meta("mission_id")), "freight:soft_1", "flight manifest: soft update stores mission id")
	runner.check_eq(tip_before, "Keep this tooltip", "flight manifest: soft update sets tooltip")

	var row_b := row_a.duplicate(true)
	row_b["deadline"] = "Within 1 h"
	row_b["meta"] = "1.0 t · d50"
	overlay._populate_missions([row_b])
	runner.check(is_instance_valid(panel), "flight manifest: soft update keeps panel instance")
	runner.check_eq(grid.get_child_count(), 1, "flight manifest: soft update does not rebuild grid")
	runner.check(grid.get_child(0) == panel, "flight manifest: soft update reuses same panel")
	runner.check_eq(panel.tooltip_text, tip_before, "flight manifest: soft update leaves tooltip unchanged")
	var deadline := panel.get_child(0).get_node_or_null("Deadline") as Label
	runner.check(deadline != null, "flight manifest: soft update deadline label exists")
	if deadline != null:
		runner.check_eq(deadline.text, "Within 1 h", "flight manifest: soft update refreshes deadline")

	overlay.free()

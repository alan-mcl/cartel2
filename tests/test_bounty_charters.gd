class_name TestBountyCharters
extends RefCounted

const TrafficActorScript := preload("res://scripts/gameplay/traffic_actor.gd")


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	_test_peaceforce_board_generates(runner, catalog)
	_test_corporate_can_generate_empty(runner, catalog)
	_test_bar_can_generate_empty(runner, catalog)
	_test_accept_grants_bounty_target(runner, catalog)
	_test_reject_unarmed_ship(runner, catalog)
	_test_kill_and_dock_pays(runner, catalog)
	_test_cancel_drops_grant(runner, catalog)
	_test_save_migration_v4(runner, catalog)
	_test_no_sanction_in_volatile(runner, catalog)
	_test_composed_peacekeeping_copy(runner, catalog)
	_test_disable_objective_distinct(runner, catalog)
	_test_disable_power_records_contact(runner, catalog)
	_test_threat_profile_on_grant(runner, catalog)
	_test_threat_profile_on_spawn(runner, catalog)
	_test_harness_seed_pins_contract(runner, catalog)
	_test_randomised_site_layout(runner, catalog)
	_test_hidden_behaviour_not_in_description(runner, catalog)
	_test_off_site_kill_credit(runner, catalog)
	_test_flee_route_rolls(runner, catalog)


static func _test_harness_seed_pins_contract(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "BNT-HARNESS")
	var site := catalog.get_volatile_site("deep_space")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var offer := missions.seed_harness_bounty_offer(
		session, catalog, "proxima_habitat", "dragon_bronze", site, rng
	)
	runner.check(not offer.is_empty(), "bounty harness seed: offer")
	runner.check_eq(str(offer.get("target_template_id", "")), "dragon_bronze", "bounty harness seed: hull")
	runner.check_eq(str(offer.get("volatile_site_id", "")), "deep_space", "bounty harness seed: site")
	runner.check_eq(int(offer.get("volatile_n", 0)), 4, "bounty harness seed: n")
	runner.check(not str(offer.get("objective_completion", "")).is_empty(), "bounty harness seed: completion")
	runner.check(typeof(offer.get("threat_profile", null)) == TYPE_DICTIONARY, "bounty harness seed: threat")
	var listed := missions.list_bounty_offers("proxima_habitat", "proxima_peaceforce")
	runner.check_eq(listed.size(), 1, "bounty harness seed: one board offer")


static func _simulation() -> Simulation:
	return Simulation.new()


static func _missions(simulation: Simulation) -> MissionSubsystem:
	return simulation.get_subsystem("missions") as MissionSubsystem


static func _wire_events(session: GameSession, catalog: Catalog, simulation: Simulation) -> void:
	session.events.subscribe_all(func(evt: Dictionary) -> void:
		simulation.dispatch_event(session, catalog, evt)
	)


static func _session(runner: TestRunner, catalog: Catalog, callsign: String) -> GameSession:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, callsign, "bounty_tester"), "bounty: session starts")
	return session


static func _ship(session: GameSession, catalog: Catalog, habitat_id: String) -> OwnedShip:
	for ship in session.ships_at(habitat_id):
		return ship
	return null


static func _inject_bounty_offer(
	missions: MissionSubsystem,
	session: GameSession,
	offer: Dictionary
) -> void:
	var habitat_id := str(offer.get("origin_habitat_id", ""))
	var building_id := str(offer.get("building_id", ""))
	if not missions.bounties.offers.has(habitat_id):
		missions.bounties.offers[habitat_id] = {}
	var boards: Dictionary = missions.bounties.offers[habitat_id]
	boards[building_id] = [offer]
	missions.bounties.offers[habitat_id] = boards
	missions.mark_habitat_boards_materialised(habitat_id)
	missions.generated_day = CommodityEconomy.gst_day(session.gst_seconds)


static func _sample_offer(catalog: Catalog, origin_habitat_id: String, offer_id: String) -> Dictionary:
	var origin := catalog.get_habitat(origin_habitat_id)
	var sector_id := str(origin.get("sector_id", ""))
	var site: Dictionary = {}
	for site_variant in catalog.list_volatile_sites():
		if typeof(site_variant) == TYPE_DICTIONARY:
			site = site_variant
			break
	if site.is_empty():
		site = {"id": "test_site", "label": "Test site", "article": "a"}
	return {
		"id": offer_id,
		"desk": BountyCharters.BOARD_PEACEKEEPING,
		"building_id": ScanCharters.peacekeeping_building_id(sector_id),
		"origin_habitat_id": origin_habitat_id,
		"origin_sector_id": sector_id,
		"volatile_site_id": str(site.get("id", "off_route_intercept")),
		"site_label": VolatileSites.site_label(site),
		"destination_name": VolatileSites.site_label(site),
		"target_template_id": "dragon_bronze",
		"target_name": "Dragon Bronze",
		"target_callsign": "WX-404",
		"target_affiliation": "Wanted fugitive",
		"objective_key": "destroy",
		"objective_completion": "destroy",
		"designation_key": "destroy",
		"designation": "Destroy",
		"description": "Destroy WX-404 at the intercept point.",
		"reward": 1200,
		"deadline_hours": 8,
		"min_reputation": 0,
		"corporation_id": "",
		"volatile_n": 4,
	}


static func _test_peaceforce_board_generates(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "BNT-BOARD")
	missions.ensure_boards(session, catalog)
	var offers := missions.list_bounty_offers("proxima_habitat", "proxima_peaceforce")
	runner.check(offers.size() >= 1, "bounty: peaceforce board generates offers")


static func _test_corporate_can_generate_empty(runner: TestRunner, catalog: Catalog) -> void:
	var offers := BountyCharters.generate_offers_for_building(
		catalog,
		"proxima_habitat",
		ScanCharters.corporate_building_id("creus", "proxima"),
		BountyCharters.BOARD_CORPORATE,
		1,
		54321,
		0,
		0
	)
	runner.check(offers.is_empty(), "bounty: zero desk bounty slots yield no offers")


static func _test_bar_can_generate_empty(runner: TestRunner, catalog: Catalog) -> void:
	var offers := BountyCharters.generate_offers_for_building(
		catalog,
		"proxima_habitat",
		"davidsons",
		BountyCharters.BOARD_BAR,
		1,
		99999,
		0,
		0
	)
	runner.check(offers.is_empty(), "bounty: zero desk bounty slots yield no offers")


static func _test_accept_grants_bounty_target(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "BNT-GRANT")
	var ship := _ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_test_grant")
	_inject_bounty_offer(missions, session, offer)
	runner.check(
		missions.accept_bounty_offer(session, catalog, offer.id, ship.id),
		"bounty: accept offer"
	)
	var charter: Dictionary = missions.list_bounty_accepted()[0]
	var record_id := str(charter.get("volatile_record_id", ""))
	runner.check(not record_id.is_empty(), "bounty: volatile record stored")
	var record := VolatileTranslation.find_by_id(session, record_id)
	var setup: Dictionary = record.get("setup", {})
	var target: Dictionary = setup.get("bounty_target", {})
	runner.check(not target.is_empty(), "bounty: setup has bounty_target")
	runner.check_eq(str(target.get("template_id", "")), "dragon_bronze", "bounty: target template")


static func _test_reject_unarmed_ship(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "BNT-UNARM")
	var ship := _ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var backup_modules := ship.modules.duplicate(true)
	var stripped: Array = []
	for entry_variant in ship.modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var module_id := str(entry.get("module_id", ""))
		var module_def := catalog.get_module(module_id)
		if not module_def.is_empty() and str(module_def.get("category", "")) == "weapon":
			continue
		stripped.append(entry.duplicate(true))
	ship.modules = stripped
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_unarmed")
	_inject_bounty_offer(missions, session, offer)
	var check := missions.evaluate_bounty_offer(session, catalog, offer.id, ship.id)
	runner.check(not bool(check.get("ok", false)), "bounty: unarmed ship rejected")
	runner.check(
		str(check.get("reason", "")).find("armed") >= 0,
		"bounty: unarmed rejection mentions weapons"
	)
	ship.modules = backup_modules


static func _test_kill_and_dock_pays(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "BNT-PAY")
	_wire_events(session, catalog, simulation)
	var ship := _ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_pay")
	_inject_bounty_offer(missions, session, offer)
	runner.check(missions.accept_bounty_offer(session, catalog, offer.id, ship.id), "bounty: accept for pay")
	var charter: Dictionary = missions.list_bounty_accepted()[0]
	var target_id := str(charter.get("bounty_target_id", ""))
	var sector_id := BountyCharters.bounty_sector_for_contract(charter)
	var accepted_gst := float(charter.get("accepted_gst", 0.0))
	session.player.record_target_scan(target_id, "bounty_target", sector_id, accepted_gst + 1.0)
	var credits_before := session.credits
	runner.check(session.dock(catalog, "proxima_habitat"), "bounty: dock at origin after kill")
	runner.check(missions.list_bounty_accepted().is_empty(), "bounty: charter cleared on dock")
	runner.check(
		session.credits >= credits_before + int(offer.get("reward", 0)),
		"bounty: pays reward on completion"
	)


static func _test_cancel_drops_grant(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "BNT-CANCEL")
	var ship := _ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_cancel")
	_inject_bounty_offer(missions, session, offer)
	runner.check(missions.accept_bounty_offer(session, catalog, offer.id, ship.id), "bounty: accept to cancel")
	var charter: Dictionary = missions.list_bounty_accepted()[0]
	var charter_id := str(charter.get("charter_id", ""))
	var volatile_id := str(charter.get("volatile_record_id", ""))
	runner.check(
		missions.cancel_bounty_charter(session, catalog, charter_id),
		"bounty: cancel at origin"
	)
	runner.check(VolatileTranslation.find_by_id(session, volatile_id).is_empty(), "bounty: grant discarded")


static func _test_save_migration_v4(runner: TestRunner, catalog: Catalog) -> void:
	var missions := MissionSubsystem.new()
	var legacy := {
		"generated_day": 2,
		"offers_by_habitat": {},
		"accepted": [],
		"freight_offers_by_habitat": {},
		"freight_accepted": [],
		"scan_offers_by_habitat": {},
		"scan_accepted": [{"charter_id": "scan_1", "reward": 50}],
		"next_charter_id": 1,
		"next_freight_charter_id": 1,
		"next_scan_charter_id": 2,
	}
	var migrated := missions.migrate(legacy, 4)
	runner.check(migrated.has("bounty_offers_by_habitat"), "bounty save: adds bounty offers map")
	runner.check(migrated.has("bounty_accepted"), "bounty save: adds bounty accepted")
	runner.check(migrated.has("next_bounty_charter_id"), "bounty save: adds bounty id counter")
	missions.from_dict(migrated)
	runner.check_eq(missions.scans.accepted.size(), 1, "bounty save: keeps scan data")
	runner.check(missions.bounties.accepted.is_empty(), "bounty save: empty bounty accepted")


static func _test_composed_peacekeeping_copy(runner: TestRunner, catalog: Catalog) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var building_id := ScanCharters.peacekeeping_building_id("proxima")
	var offers := BountyCharters.generate_offers_for_building(
		catalog,
		"proxima_habitat",
		building_id,
		BountyCharters.BOARD_PEACEKEEPING,
		12,
		777,
		0,
		4
	)
	runner.check(not offers.is_empty(), "bounty compose: peacekeeping generates")
	var offer: Dictionary = offers[0]
	var desc := str(offer.get("description", ""))
	var site_id := str(offer.get("volatile_site_id", ""))
	var site := catalog.get_volatile_site(site_id)
	var site_phrase := VolatileSites.description_phrase(site)
	runner.check(desc.find(site_phrase) >= 0, "bounty compose: description includes site phrase")
	var callsign := str(offer.get("target_callsign", ""))
	runner.check(not callsign.is_empty() and desc.find(callsign) >= 0, "bounty compose: callsign in copy")
	var reason := str(offer.get("reason", ""))
	runner.check(not reason.is_empty() and desc.to_lower().find(reason.to_lower()) >= 0, "bounty compose: reason in copy")
	var objectives: Dictionary = BountyCharters.config(catalog).get("objectives", {})
	var obj_key := str(offer.get("objective_key", ""))
	var verb := str(objectives.get(obj_key, {}).get("verb", "")).to_lower()
	runner.check(not verb.is_empty() and desc.to_lower().find(verb) >= 0, "bounty compose: objective verb in copy")


static func _test_disable_objective_distinct(runner: TestRunner, catalog: Catalog) -> void:
	var destroy_offer: Dictionary = {}
	var disable_offer: Dictionary = {}
	for day in range(0, 200):
		var building_id := ScanCharters.peacekeeping_building_id("proxima")
		var counts := DeskCharterBoards.counts_for_building(
			catalog,
			"proxima_habitat",
			building_id,
			BountyCharters.BOARD_PEACEKEEPING,
			day,
			8888
		)
		var offers := BountyCharters.generate_offers_for_building(
			catalog,
			"proxima_habitat",
			building_id,
			BountyCharters.BOARD_PEACEKEEPING,
			day,
			8888,
			0,
			int(counts.get("bounty", 0))
		)
		if offers.is_empty():
			continue
		var offer: Dictionary = offers[0]
		var key := str(offer.get("objective_key", ""))
		if key == "destroy" and destroy_offer.is_empty():
			destroy_offer = offer
		if key == "disable" and disable_offer.is_empty():
			disable_offer = offer
		if not destroy_offer.is_empty() and not disable_offer.is_empty():
			break
	runner.check(not destroy_offer.is_empty(), "bounty compose: saw destroy objective")
	runner.check(not disable_offer.is_empty(), "bounty compose: saw disable objective")
	runner.check_eq(
		str(destroy_offer.get("designation", "")),
		"Destroy",
		"bounty compose: destroy designation"
	)
	runner.check_eq(
		str(disable_offer.get("designation", "")),
		"Disable",
		"bounty compose: disable designation"
	)
	runner.check_eq(
		str(disable_offer.get("objective_completion", "")),
		"disable",
		"bounty compose: disable completion mode"
	)


static func _test_disable_power_records_contact(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "BNT-DIS")
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_disable_hit")
	offer["objective_key"] = "disable"
	offer["objective_completion"] = "disable"
	var params := BountyCharters.build_volatile_grant_params(catalog, offer)
	var record_id := VolatileTranslation.grant(session, catalog, params)
	runner.check(not record_id.is_empty(), "bounty disable: volatile grant")
	var target_id := BountyCharters.bounty_target_id_for_record(record_id)
	session.sector_id = VolatileTranslation.sector_id_for(record_id)
	var actor = TrafficActorScript.new()
	actor.id = target_id
	actor.assembled_ship = ShipAssembly.preview_from_template(catalog, "dragon_bronze")
	actor.owned_ship = OwnedShip.new()
	actor.combat_state = ShipCombatState.from_assembled(actor.assembled_ship)
	actor.hull_current = 100.0
	actor.hull_max = 100.0
	var power_base := float(actor.assembled_ship.capacities.get("power_generation", 0.0))
	actor.combat_state.power_integrity_lost = power_base
	runner.check(
		ShipCombat.get_effective_power_generation(actor.assembled_ship, actor.combat_state) <= 0.0,
		"bounty disable: fixture has no power"
	)
	WeaponHit._maybe_record_bounty_target_disabled(session, actor)
	runner.check(
		session.player.has_contact_record(target_id, "bounty_disabled"),
		"bounty disable: records bounty_disabled without hull kill"
	)


static func _test_threat_profile_on_grant(runner: TestRunner, catalog: Catalog) -> void:
	runner.check_eq(
		BountyCharters._capitalise_sentences("peaceforce notice. destroy the contact."),
		"Peaceforce notice. Destroy the contact.",
		"bounty copy: capitalises each sentence"
	)
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_profile_grant")
	offer["threat_id"] = "multiple_contacts"
	offer["threat_profile"] = {
		"pilot_skill": "elite",
		"escort_count": 2,
		"hull_scale": 1.25,
	}
	var params := BountyCharters.build_volatile_grant_params(catalog, offer)
	var setup: Dictionary = params.get("setup", {})
	var target: Dictionary = setup.get("bounty_target", {})
	runner.check_eq(str(target.get("pilot_skill", "")), "elite", "bounty profile: skill on target")
	runner.check(
		is_equal_approx(float(target.get("hull_scale", 0.0)), 1.25),
		"bounty profile: hull scale on target"
	)
	var escorts: Array = setup.get("bounty_escorts", [])
	runner.check_eq(escorts.size(), 2, "bounty profile: multiple contacts grant two escorts")
	var bound := VolatileTranslation._bind_setup_record_id(setup, "vt_profile")
	var stored_escorts: Array = bound.get("bounty_escorts", [])
	runner.check_eq(stored_escorts.size(), 2, "bounty profile: escorts survive id bind")
	if stored_escorts.size() == 2:
		var escort: Dictionary = stored_escorts[0]
		runner.check(
			str(escort.get("id", "")).contains("vt_profile"),
			"bounty profile: escort id bound to record"
		)
		runner.check(
			str(escort.get("template_id", "")) == str(offer.get("target_template_id", "")),
			"bounty profile: escorts use the target hull"
		)


static func _test_threat_profile_on_spawn(runner: TestRunner, catalog: Catalog) -> void:
	var traffic := catalog.get_traffic_config()
	var plain = TrafficSpawn.create_from_bounty_target(
		catalog,
		traffic,
		{
			"id": "bounty_plain",
			"template_id": "dragon_bronze",
			"position": {"x": 0.0, "y": 0.0},
			"hull_scale": 1.0,
		},
		"proxima"
	)
	var scaled = TrafficSpawn.create_from_bounty_target(
		catalog,
		traffic,
		{
			"id": "bounty_scaled",
			"template_id": "dragon_bronze",
			"position": {"x": 100.0, "y": 0.0},
			"pilot_skill": "elite",
			"hull_scale": 1.5,
		},
		"proxima"
	)
	runner.check(plain != null and scaled != null, "bounty profile: spawn both actors")
	if plain == null or scaled == null:
		return
	runner.check(
		is_equal_approx(scaled.hull_max, plain.hull_max * 1.5),
		"bounty profile: hull scale applied"
	)
	scaled.begin_combat_pilot()
	runner.check_eq(int(scaled.combat_pilot.skill), int(CombatPilot.Skill.ELITE), "bounty profile: elite skill")


static func _test_randomised_site_layout(runner: TestRunner, catalog: Catalog) -> void:
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_layout_a")
	var params_a := BountyCharters.build_volatile_grant_params(catalog, offer)
	var setup_a: Dictionary = params_a.get("setup", {})
	var entry_a: Dictionary = setup_a.get("entry_position", {})
	var target_a: Dictionary = (setup_a.get("bounty_target", {}) as Dictionary).get("position", {})
	runner.check(not entry_a.is_empty(), "bounty layout: entry position stored")
	runner.check(not target_a.is_empty(), "bounty layout: target position stored")
	var entry_pos := Vector2(float(entry_a.get("x", 0.0)), float(entry_a.get("y", 0.0)))
	var target_pos := Vector2(float(target_a.get("x", 0.0)), float(target_a.get("y", 0.0)))
	runner.check(
		entry_pos.distance_to(target_pos) >= 2000.0,
		"bounty layout: target separated from entry gate"
	)
	var params_b := BountyCharters.build_volatile_grant_params(catalog, offer)
	var setup_b: Dictionary = params_b.get("setup", {})
	runner.check_eq(setup_a, setup_b, "bounty layout: same offer id yields same layout")


static func _test_hidden_behaviour_not_in_description(runner: TestRunner, catalog: Catalog) -> void:
	var offer := _sample_offer(catalog, "proxima_habitat", "bounty_hidden")
	var params := BountyCharters.build_volatile_grant_params(catalog, offer)
	var setup: Dictionary = params.get("setup", {})
	var target: Dictionary = setup.get("bounty_target", {})
	runner.check(not str(target.get("posture", "")).is_empty(), "bounty hidden: posture on target record")
	runner.check(not str(target.get("resolve", "")).is_empty(), "bounty hidden: resolve on target record")
	var description := str(offer.get("description", ""))
	runner.check(
		description.find("stealthy") < 0 and description.find("oblivious") < 0,
		"bounty hidden: posture not in board description"
	)


static func _test_off_site_kill_credit(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "BNT-OFFSITE")
	var target_id := "bounty_vt_offsite"
	var volatile_sector := VolatileTranslation.sector_id_for("vt_offsite")
	session.player.set_bounty_contract(target_id, volatile_sector)
	session.sector_id = "proxima"
	session.player.record_target_scan(
		target_id,
		"bounty_target",
		volatile_sector,
		float(session.gst_seconds) + 1.0
	)
	runner.check(
		session.player.scan_satisfies_contract_kinds(
			target_id,
			volatile_sector,
			float(session.gst_seconds),
			["bounty_target"]
		),
		"bounty: kill credits against contract volatile sector while elsewhere"
	)


static func _test_flee_route_rolls(runner: TestRunner, catalog: Catalog) -> void:
	var hd_rng := RandomNumberGenerator.new()
	hd_rng.seed = 42
	for _i in 20:
		runner.check_eq(
			BountyBehavior.roll_flee_route(catalog, "dragon_gold", hd_rng),
			"hyperdrive",
			"bounty flee: hyperdrive hull always hyperdrive"
		)
	var no_hd_rng := RandomNumberGenerator.new()
	no_hd_rng.seed = 7
	var saw_beacon := false
	var saw_stand := false
	for _i in 40:
		var route := BountyBehavior.roll_flee_route(catalog, "dragon_bronze", no_hd_rng)
		runner.check(
			route in ["beacon", "stand"],
			"bounty flee: unarmed hull only beacon or stand"
		)
		saw_beacon = saw_beacon or route == "beacon"
		saw_stand = saw_stand or route == "stand"
	runner.check(saw_beacon, "bounty flee: bronze can roll beacon")
	runner.check(saw_stand, "bounty flee: bronze can roll stand")


static func _test_no_sanction_in_volatile(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "BNT-SANC")
	var volatile_sector := VolatileTranslation.sector_id_for("vt_test_sanction")
	session.sector_id = volatile_sector
	var before := session.player.sanctions.size()
	var actor = TrafficActorScript.new()
	actor.id = "bounty_vt_test_sanction"
	actor.assembled_ship = AssembledShip.new()
	actor.owned_ship = OwnedShip.new()
	actor.hull_current = 0.0
	var result := {"destroyed": true, "intercepted": false}
	Sanctions.record_player_weapon_hit(session, catalog, true, actor, result)
	runner.check_eq(session.player.sanctions.size(), before, "bounty: no sanction in volatile sector")

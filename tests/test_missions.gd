class_name TestMissions
extends RefCounted


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	_test_production_has_missions(runner)
	_test_boards_after_ensure(runner, catalog)
	_test_day_refresh_keeps_accepted(runner, catalog)
	_test_bar_roles_civilian(runner, catalog)
	_test_boards_use_distinct_roles(runner, catalog)
	_test_docked_ship_can_accept_spartan_offer(runner, catalog)
	_test_run_seed_varies_boards(runner, catalog)
	_test_reward_scales_with_friction(runner, catalog)
	_test_affiliation_gate_blocks(runner, catalog)
	_test_reputation_gate(runner, catalog)
	_test_accept_blocks_reputation(runner, catalog)
	_test_cancel_before_departure(runner, catalog)
	_test_cancel_after_undock_fails(runner, catalog)
	_test_dock_completion_pays(runner, catalog)
	_test_attach_events_completes_charter(runner, catalog)
	_test_reputation_charter_outcomes(runner, catalog)
	_test_full_charter_manifest_can_launch(runner, catalog)
	_test_lazy_habitat_board_generation(runner, catalog)
	_test_generate_offers_determinism(runner, catalog)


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
	runner.check(session.start_new_game(catalog, callsign, "tester"), "missions: session starts")
	return session


static func _best_docked_ship(session: GameSession, catalog: Catalog, habitat_id: String) -> OwnedShip:
	var best: OwnedShip = null
	var best_cap := -1.0
	for ship in session.ships_at(habitat_id):
		var assembled := ShipAssembler.assemble_owned(catalog, ship)
		var cap := float(assembled.capacities.get("life_support_capacity", 0.0))
		if cap > best_cap:
			best_cap = cap
			best = ship
	return best


static func _inject_test_offer(
	missions: MissionSubsystem,
	session: GameSession,
	catalog: Catalog,
	origin_habitat_id: String,
	destination_habitat_id: String,
	offer_id: String
) -> Dictionary:
	var dest := catalog.get_habitat(destination_habitat_id)
	var cfg := PassengerCharters.config(catalog)
	var friction := PassengerCharters.friction_between(
		catalog,
		str(catalog.get_habitat(origin_habitat_id).get("sector_id", "")),
		str(dest.get("sector_id", ""))
	)
	var reward := PassengerCharters.compute_reward(cfg, 2, 1.0, friction)
	var offer := {
		"id": offer_id,
		"board": PassengerCharters.BOARD_TERMINAL,
		"origin_habitat_id": origin_habitat_id,
		"destination_habitat_id": destination_habitat_id,
		"destination_name": str(dest.get("name", destination_habitat_id)),
		"destination_sector_id": str(dest.get("sector_id", "")),
		"friction": friction,
		"role_id": "steerage",
		"role_title": "Steerage passengers",
		"affiliation": "civilian",
		"life_support": "spartan",
		"quantity": 2,
		"pay_multiplier": 1.0,
		"requires_player_affiliation": false,
		"corporation_id": "",
		"corporation_name": "",
		"description": "Test charter to %s." % str(dest.get("name", "")),
		"reward": reward,
	}
	missions.passengers.offers[origin_habitat_id] = {
		PassengerCharters.BOARD_TERMINAL: [offer],
	}
	missions.mark_habitat_boards_materialised(origin_habitat_id)
	missions.generated_day = CommodityEconomy.gst_day(session.gst_seconds)
	return offer


static func _test_production_has_missions(runner: TestRunner) -> void:
	runner.check(
		_simulation().has_subsystem("missions"),
		"missions: production simulation registers passenger charters"
	)


static func _test_boards_after_ensure(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-BOARD")
	missions.ensure_boards(session, catalog)
	var offers := missions.list_offers("proxima_habitat", PassengerCharters.BOARD_TERMINAL)
	runner.check(offers.size() >= 1, "missions: terminal board has offers")


static func _test_day_refresh_keeps_accepted(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-DAY")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		runner.check(false, "missions: day refresh needs docked ship")
		return
	var picked := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"irasia_habitat",
		"test_day_refresh"
	)
	runner.check(
		missions.accept_offer(session, catalog, str(picked.get("id", "")), ship.id),
		"missions: accept for day refresh test"
	)
	session.advance_gst(float(GalacticCalendar.SECONDS_PER_DAY))
	var new_day := CommodityEconomy.gst_day(session.gst_seconds)
	missions.on_day(session, catalog, new_day)
	missions.ensure_boards(session, catalog)
	runner.check(missions.list_accepted().size() == 1, "missions: accepted survives day refresh")
	runner.check(
		missions.generated_day == new_day,
		"missions: board day advances"
	)


static func _test_bar_roles_civilian(runner: TestRunner, catalog: Catalog) -> void:
	var cfg := PassengerCharters.config(catalog)
	for role in PassengerCharters.roles_for_board(cfg, PassengerCharters.BOARD_BAR):
		runner.check(
			str(role.get("affiliation", "")) == "civilian",
			"missions: bar role %s is civilian" % role.get("id", "")
		)
	var offers := PassengerCharters.generate_offers(
		catalog,
		"proxima_habitat",
		PassengerCharters.BOARD_BAR,
		42,
		8
	)
	for offer_variant in offers:
		var offer: Dictionary = offer_variant
		runner.check(
			str(offer.get("affiliation", "")) == "civilian",
			"missions: bar offer is civilian"
		)


static func _test_boards_use_distinct_roles(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-BOARDS")
	missions.ensure_boards(session, catalog)
	var terminal_roles: Dictionary = {}
	for offer in missions.list_offers("proxima_habitat", PassengerCharters.BOARD_TERMINAL):
		terminal_roles[str(offer.get("role_id", ""))] = true
	var bar_roles: Dictionary = {}
	for offer in missions.list_offers("proxima_habitat", "davidsons"):
		bar_roles[str(offer.get("role_id", ""))] = true
	runner.check(not terminal_roles.has("bar_drifters"), "missions: terminal excludes bar roles")
	runner.check(not terminal_roles.has("bar_couple"), "missions: terminal excludes bar couple")
	runner.check(not bar_roles.has("corporate_staff"), "missions: bar excludes corporate staff")
	runner.check(not bar_roles.has("principal"), "missions: bar excludes principal")
	runner.check(bar_roles.size() >= 1, "missions: proxima bar board has offers")


static func _test_docked_ship_can_accept_spartan_offer(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-ACCEPT")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		runner.check(false, "missions: accept eval needs docked ship")
		return
	missions.ensure_boards(session, catalog)
	var found_eligible := false
	for board in [PassengerCharters.BOARD_TERMINAL, "davidsons"]:
		for offer_variant in missions.list_offers("proxima_habitat", board):
			if typeof(offer_variant) != TYPE_DICTIONARY:
				continue
			var offer: Dictionary = offer_variant
			if str(offer.get("life_support", "")) != "spartan":
				continue
			var check := missions.evaluate_offer(
				session,
				catalog,
				str(offer.get("id", "")),
				ship.id
			)
			if bool(check.get("ok", false)):
				found_eligible = true
				break
		if found_eligible:
			break
	runner.check(found_eligible, "missions: spartan offer eligible for best docked ship")


static func _test_run_seed_varies_boards(runner: TestRunner, catalog: Catalog) -> void:
	var day := 100
	var a := PassengerCharters.generate_offers(
		catalog, "proxima_habitat", PassengerCharters.BOARD_TERMINAL, day, 4, 111
	)
	var b := PassengerCharters.generate_offers(
		catalog, "proxima_habitat", PassengerCharters.BOARD_TERMINAL, day, 4, 222
	)
	runner.check(a.size() >= 1 and b.size() >= 1, "missions: run seed test has offers")
	var same := true
	for index in mini(a.size(), b.size()):
		var left: Dictionary = a[index]
		var right: Dictionary = b[index]
		if str(left.get("role_id", "")) != str(right.get("role_id", "")):
			same = false
			break
		if int(left.get("quantity", 0)) != int(right.get("quantity", 0)):
			same = false
			break
		if str(left.get("destination_habitat_id", "")) != str(right.get("destination_habitat_id", "")):
			same = false
			break
	runner.check(not same, "missions: different run seeds change board content")


static func _test_reward_scales_with_friction(runner: TestRunner, catalog: Catalog) -> void:
	var cfg := PassengerCharters.config(catalog)
	var low := PassengerCharters.compute_reward(cfg, 4, 1.0, 15)
	var high := PassengerCharters.compute_reward(cfg, 4, 1.0, 75)
	runner.check(high > low, "missions: higher friction pays more")


static func _test_reputation_gate(runner: TestRunner, catalog: Catalog) -> void:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "MIS-REP", "outlaw"), "missions: outlaw session for reputation")
	var ship := session.get_current_owned_ship()
	if ship == null:
		runner.check(false, "missions: outlaw ship for reputation gate")
		return
	const MIN_REP := 75
	var offer := {
		"quantity": 1,
		"life_support": "spartan",
		"requires_player_affiliation": false,
		"min_reputation": MIN_REP,
	}
	var check := PassengerCharters.evaluate_offer_for_ship(session, catalog, offer, ship.id, 0)
	runner.check(not bool(check.get("ok", false)), "missions: reputation gate blocks outlaw")
	session.player.reputation = MIN_REP
	check = PassengerCharters.evaluate_offer_for_ship(session, catalog, offer, ship.id, 0)
	runner.check(bool(check.get("ok", false)), "missions: reputation gate passes at minimum")


static func _test_accept_blocks_reputation(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-ACCEPT-REP")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		runner.check(false, "missions: accept reputation needs docked ship")
		return
	const MIN_REP := 75
	var offer := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"irasia_habitat",
		"test_rep_accept"
	)
	offer["min_reputation"] = MIN_REP
	missions.passengers.offers["proxima_habitat"] = {
		PassengerCharters.BOARD_TERMINAL: [offer],
	}
	runner.check(
		not missions.accept_offer(session, catalog, str(offer.get("id", "")), ship.id),
		"missions: accept blocks low reputation"
	)
	runner.check(missions.list_accepted().is_empty(), "missions: reputation reject leaves accepted empty")
	runner.check(
		session.player.last_log.contains("reputation"),
		"missions: reputation reject names standing"
	)
	session.player.reputation = MIN_REP
	runner.check(
		missions.accept_offer(session, catalog, str(offer.get("id", "")), ship.id),
		"missions: accept allows reputation at minimum"
	)
	runner.check_eq(missions.list_accepted().size(), 1, "missions: reputation accept keeps charter")


static func _test_affiliation_gate_blocks(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-AFF")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var offer := {
		"id": "test_offer",
		"quantity": 1,
		"life_support": "spartan",
		"requires_player_affiliation": true,
		"corporation_id": "creus",
		"corporation_name": "Creus Corporation",
	}
	session.player.share_holdings["creus"] = 19
	var blocked := PassengerCharters.evaluate_offer_for_ship(session, catalog, offer, ship.id, 0)
	runner.check(not bool(blocked.get("ok", false)), "missions: affiliation gate blocks at 19 shares")
	session.player.share_holdings["creus"] = 20
	var allowed := PassengerCharters.evaluate_offer_for_ship(session, catalog, offer, ship.id, 0)
	runner.check(bool(allowed.get("ok", false)), "missions: affiliation gate allows at 20 shares")


static func _test_cancel_before_departure(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-CANCEL")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var offer := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"irasia_habitat",
		"test_cancel"
	)
	runner.check(
		missions.accept_offer(session, catalog, str(offer.get("id", "")), ship.id),
		"missions: accept for cancel test"
	)
	var credits_before := session.credits
	var charter_id := str(missions.list_accepted()[0].get("charter_id", ""))
	runner.check(
		missions.cancel_charter(session, catalog, charter_id),
		"missions: cancel before departure"
	)
	runner.check(missions.list_accepted().is_empty(), "missions: cancel clears charter")
	runner.check(session.credits < credits_before, "missions: cancel charges penalty")


static func _test_cancel_after_undock_fails(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-NOCANCEL")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var offer := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"irasia_habitat",
		"test_undock_cancel"
	)
	runner.check(
		missions.accept_offer(session, catalog, str(offer.get("id", "")), ship.id),
		"missions: accept for undock cancel test"
	)
	var charter_id := str(missions.list_accepted()[0].get("charter_id", ""))
	runner.check(session.undock(catalog, ship.id, missions), "missions: undock leaves origin")
	runner.check(
		not missions.cancel_charter(session, catalog, charter_id),
		"missions: cancel blocked after departure"
	)
	runner.check(missions.list_accepted().size() == 1, "missions: charter remains after failed cancel")


static func _test_dock_completion_pays(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-DOCK")
	_wire_events(session, catalog, simulation)
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var picked := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"bela_orbital_habitat",
		"test_dock_complete"
	)
	runner.check(
		missions.accept_offer(session, catalog, str(picked.get("id", "")), ship.id),
		"missions: accept bela charter"
	)
	var reward := int(picked.get("reward", 0))
	var credits_before := session.credits
	runner.check(session.undock(catalog, ship.id, missions), "missions: launch for delivery")
	runner.check(session.enter_sector(catalog, "bela", false), "missions: travel to bela")
	runner.check(session.dock(catalog, "bela_orbital_habitat"), "missions: dock at destination")
	runner.check(missions.list_accepted().is_empty(), "missions: charter completes on dock")
	runner.check(
		session.credits >= credits_before + reward,
		"missions: destination dock pays reward"
	)
	runner.check_eq(session.player.reputation, 1, "missions: on-time delivery gains reputation")


static func _test_attach_events_completes_charter(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-ATTACH")
	simulation.attach_events(session, catalog)
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var picked := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"bela_orbital_habitat",
		"test_attach_complete"
	)
	runner.check(
		missions.accept_offer(session, catalog, str(picked.get("id", "")), ship.id),
		"missions: attach accept bela charter"
	)
	var reward := int(picked.get("reward", 0))
	var credits_before := session.credits
	runner.check(session.undock(catalog, ship.id, missions), "missions: attach launch")
	runner.check(session.enter_sector(catalog, "bela", false), "missions: attach travel")
	runner.check(session.dock(catalog, "bela_orbital_habitat"), "missions: attach dock")
	runner.check(missions.list_accepted().is_empty(), "missions: attach completes charter on dock")
	runner.check(
		session.credits >= credits_before + reward,
		"missions: attach dock pays reward"
	)


static func _test_reputation_charter_outcomes(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-REP-DELTA")
	_wire_events(session, catalog, simulation)
	runner.check_eq(session.player.reputation, 0, "missions: trader starts at zero reputation")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		return

	session.player.reputation = 1
	var cancel_offer := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"irasia_habitat",
		"rep_cancel"
	)
	runner.check(
		missions.accept_offer(session, catalog, str(cancel_offer.get("id", "")), ship.id),
		"missions: accept for reputation cancel"
	)
	var cancel_id := str(missions.list_accepted()[0].get("charter_id", ""))
	runner.check(missions.cancel_charter(session, catalog, cancel_id), "missions: cancel for reputation loss")
	runner.check_eq(session.player.reputation, 0, "missions: cancel lowers reputation to zero")

	session.player.reputation = 1
	runner.check(
		not missions.cancel_charter(session, catalog, "missing"),
		"missions: failed cancel does not change reputation"
	)
	runner.check_eq(session.player.reputation, 1, "missions: failed cancel leaves reputation")

	var late_offer := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"bela_orbital_habitat",
		"rep_late"
	)
	late_offer["deadline_hours"] = 1
	session.player.reputation = 1
	runner.check(
		missions.accept_offer(session, catalog, str(late_offer.get("id", "")), ship.id),
		"missions: accept for late reputation"
	)
	var reward := int(late_offer.get("reward", 0))
	session.wallet.credits = PassengerCharters.cancel_penalty(PassengerCharters.config(catalog), reward) + 5
	session.advance_gst(float(GalacticCalendar.SECONDS_PER_HOUR * 2))
	runner.check(session.undock(catalog, ship.id, missions), "missions: undock for late reputation")
	runner.check(session.enter_sector(catalog, "bela", false), "missions: travel for late reputation")
	runner.check(session.dock(catalog, "bela_orbital_habitat"), "missions: late dock for reputation")
	runner.check_eq(session.player.reputation, 0, "missions: late delivery lowers reputation to zero")

	session.player.reputation = 0
	runner.check(
		not missions.cancel_charter(session, catalog, "still_missing"),
		"missions: cancel miss at zero reputation"
	)
	runner.check_eq(session.player.reputation, 0, "missions: reputation stays at zero floor")


static func _test_full_charter_manifest_can_launch(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-FULL-LS")
	var ship := _best_docked_ship(session, catalog, "proxima_habitat")
	if ship == null:
		return
	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var capacity := int(assembled.capacities.get("life_support_capacity", 0.0))
	if capacity < 2:
		runner.check(false, "missions: full manifest test needs life support capacity >= 2")
		return
	var party_size := capacity - PassengerCharters.PILOT_LIFE_SUPPORT_SEATS
	var offer := _inject_test_offer(
		missions,
		session,
		catalog,
		"proxima_habitat",
		"irasia_habitat",
		"full_ls_manifest"
	)
	offer["quantity"] = party_size
	offer["life_support"] = "spartan"
	runner.check(
		missions.accept_offer(session, catalog, str(offer.get("id", "")), ship.id),
		"missions: accept charter filling remaining life support"
	)
	runner.check_eq(
		missions.launch_occupant_count(ship.id),
		capacity,
		"missions: launch occupant count matches capacity"
	)
	runner.check(
		ShipAssembly.undock_blockers(
			catalog,
			ship,
			missions.launch_occupant_count(ship.id)
		).is_empty(),
		"missions: full charter manifest does not block launch"
	)
	runner.check(session.undock(catalog, ship.id, missions), "missions: undock with full charter manifest")


static func _test_lazy_habitat_board_generation(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "MIS-LAZY")
	runner.check_eq(
		session.habitat_id,
		"proxima_habitat",
		"missions: lazy board test starts at proxima"
	)
	missions.ensure_boards(session, catalog)
	runner.check(
		missions.list_offers("proxima_habitat", PassengerCharters.BOARD_TERMINAL).size() >= 1,
		"missions: proxima board generated on ensure"
	)
	runner.check(
		not missions.passengers.offers.has("bela_orbital_habitat"),
		"missions: bela board not built while docked elsewhere"
	)
	runner.check(
		missions.list_offers("bela_orbital_habitat", PassengerCharters.BOARD_TERMINAL).is_empty(),
		"missions: bela offers empty before visit"
	)
	session.habitat_id = "bela_orbital_habitat"
	missions.ensure_boards(session, catalog)
	runner.check(
		missions.list_freight_offers("bela_orbital_habitat").size() >= 1,
		"missions: bela freight board generated on first ensure there"
	)


static func _test_generate_offers_determinism(runner: TestRunner, catalog: Catalog) -> void:
	var day := 99
	var run_seed := 4242
	var count := 12
	var first := PassengerCharters.generate_offers(
		catalog,
		"proxima_habitat",
		PassengerCharters.BOARD_TERMINAL,
		day,
		count,
		run_seed
	)
	var second := PassengerCharters.generate_offers(
		catalog,
		"proxima_habitat",
		PassengerCharters.BOARD_TERMINAL,
		day,
		count,
		run_seed
	)
	runner.check_eq(first.size(), second.size(), "missions: generate_offers count stable")
	for index in first.size():
		var left: Dictionary = first[index]
		var right: Dictionary = second[index]
		runner.check_eq(
			str(left.get("id", "")),
			str(right.get("id", "")),
			"missions: offer id stable at index %d" % index
		)
		runner.check_eq(
			str(left.get("destination_habitat_id", "")),
			str(right.get("destination_habitat_id", "")),
			"missions: destination stable at index %d" % index
		)

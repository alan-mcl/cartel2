class_name TestFreight
extends RefCounted


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	_test_board_generates(runner, catalog)
	_test_food_description_and_budgets(runner, catalog)
	_test_plain_hold_blocks_food(runner, catalog)
	_test_coolstore_accepts_food(runner, catalog)
	_test_livestock_requires_lss_hold(runner, catalog)
	_test_livestock_lss_with_passengers(runner, catalog)
	_test_cognition_compute_cap(runner, catalog)
	_test_transplant_unions_hold_caps(runner, catalog)
	_test_biohazard_only_blocks_cold_transplant(runner, catalog)
	_test_cancel_at_origin(runner, catalog)
	_test_dock_pays_and_clears(runner, catalog)
	_test_reputation_gate(runner, catalog)
	_test_accept_blocks_secure_and_reputation(runner, catalog)
	_test_accepted_secure_freight_blocks_refit_and_undock(runner, catalog)
	_test_exchange_buy_respects_freight_reserve(runner, catalog)
	_test_bound_missions_blocks_full_hold(runner, catalog)
	_test_exchange_targets_charter_ship(runner, catalog)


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
	runner.check(session.start_new_game(catalog, callsign, "tester"), "freight: session starts")
	return session


static func _cargo_slot(ship: OwnedShip) -> String:
	for entry in ship.modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		var module_id := str(entry.get("module_id", ""))
		if module_id.begins_with("cargo_bay") or module_id.contains("coolstore"):
			return slot
	return "other_1"


static func _food_offer(
	catalog: Catalog,
	origin_habitat_id: String,
	destination_habitat_id: String,
	offer_id: String
) -> Dictionary:
	var dest := catalog.get_habitat(destination_habitat_id)
	var friction := PassengerCharters.friction_between(
		catalog,
		str(catalog.get_habitat(origin_habitat_id).get("sector_id", "")),
		str(dest.get("sector_id", ""))
	)
	var cfg := FreightCharters.config(catalog)
	var quantity := 4
	var mass := 1.0
	var reward := FreightCharters.compute_reward(cfg, quantity, mass, 1.0, friction)
	return {
		"id": offer_id,
		"origin_habitat_id": origin_habitat_id,
		"destination_habitat_id": destination_habitat_id,
		"destination_name": str(dest.get("name", destination_habitat_id)),
		"destination_sector_id": str(dest.get("sector_id", "")),
		"friction": friction,
		"cargo_id": "freight_food",
		"commodity_id": "food_products",
		"quantity": quantity,
		"mass_per_unit": mass,
		"tonnes": float(quantity) * mass,
		"requires_capabilities": ["refrigerated"],
		"life_support_seats": 0,
		"compute_demand": 0.0,
		"power_demand": 0.0,
		"description": "%d pallets of preserved rations for %s." % [quantity, dest.get("name", "")],
		"hold_label": "refrigerated",
		"reward": reward,
	}


static func _inject_freight_offer(
	missions: MissionSubsystem,
	session: GameSession,
	catalog: Catalog,
	offer: Dictionary
) -> void:
	var habitat_id := str(offer.get("origin_habitat_id", ""))
	missions.freight.offers[habitat_id] = {DeskCharterBoards.FREIGHT_BOARD_TERMINAL: [offer]}
	missions.mark_habitat_boards_materialised(habitat_id)
	missions.generated_day = CommodityEconomy.gst_day(session.gst_seconds)


static func _test_board_generates(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-BOARD")
	missions.ensure_boards(session, catalog)
	var offers := missions.list_freight_offers("proxima_habitat")
	runner.check(offers.size() >= 1, "freight: board generates offers")


static func _test_food_description_and_budgets(runner: TestRunner, catalog: Catalog) -> void:
	var offers := FreightCharters.generate_offers(catalog, "proxima_habitat", 1, 8, 99)
	var found := false
	for offer_variant in offers:
		if typeof(offer_variant) != TYPE_DICTIONARY:
			continue
		var offer: Dictionary = offer_variant
		if str(offer.get("commodity_id", "")) != "food_products":
			continue
		found = true
		var desc := str(offer.get("description", ""))
		runner.check(
			not desc.contains("food_products") and not desc.contains("Freight lot"),
			"freight: food blurb is specific"
		)
		runner.check(int(offer.get("life_support_seats", -1)) == 0, "freight: food has no seat draw")
		runner.check(float(offer.get("compute_demand", -1.0)) == 0.0, "freight: food has no compute draw")
		runner.check(float(offer.get("power_demand", -1.0)) == 0.0, "freight: food has no power draw")
		break
	runner.check(found, "freight: generated board includes food lot")


static func _test_plain_hold_blocks_food(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-PLAIN")
	var ship := session.get_cargo_ship()
	if ship == null:
		runner.check(false, "freight: plain hold test needs cargo ship")
		return
	var offer := _food_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_plain_block")
	_inject_freight_offer(missions, session, catalog, offer)
	var check := missions.evaluate_freight_offer(session, catalog, offer.id, ship.id)
	runner.check(not bool(check.get("ok", false)), "freight: plain Tukey hold blocks food")


static func _test_coolstore_accepts_food(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-COLD")
	var ship := session.get_cargo_ship()
	if ship == null:
		return
	ship.set_module(_cargo_slot(ship), "ok_coolstore_10")
	var offer := _food_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_cold_ok")
	offer["quantity"] = 2
	offer["tonnes"] = 2.0
	var cfg := FreightCharters.config(catalog)
	offer["reward"] = FreightCharters.compute_reward(cfg, 2, 1.0, 1.0, int(offer.get("friction", 0)))
	_inject_freight_offer(missions, session, catalog, offer)
	var check := missions.evaluate_freight_offer(session, catalog, offer.id, ship.id)
	runner.check(bool(check.get("ok", false)), "freight: coolstore accepts food when tonnes fit")


static func _test_livestock_requires_lss_hold(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-LIVE")
	var ship := session.get_cargo_ship()
	if ship == null:
		return
	ship.set_module(_cargo_slot(ship), "ok_coolstore_10")
	var offer := _livestock_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_live_hold")
	_inject_freight_offer(missions, session, catalog, offer)
	var check := missions.evaluate_freight_offer(session, catalog, offer.id, ship.id)
	runner.check(not bool(check.get("ok", false)), "freight: refrigerated hold cannot take livestock")


static func _livestock_offer(
	catalog: Catalog,
	origin_habitat_id: String,
	destination_habitat_id: String,
	offer_id: String
) -> Dictionary:
	var dest := catalog.get_habitat(destination_habitat_id)
	var friction := PassengerCharters.friction_between(
		catalog,
		str(catalog.get_habitat(origin_habitat_id).get("sector_id", "")),
		str(dest.get("sector_id", ""))
	)
	var cfg := FreightCharters.config(catalog)
	var quantity := 2
	var mass := 0.8
	var reward := FreightCharters.compute_reward(cfg, quantity, mass, 1.6, friction)
	return {
		"id": offer_id,
		"origin_habitat_id": origin_habitat_id,
		"destination_habitat_id": destination_habitat_id,
		"destination_name": str(dest.get("name", destination_habitat_id)),
		"friction": friction,
		"cargo_id": "livestock",
		"quantity": quantity,
		"mass_per_unit": mass,
		"tonnes": float(quantity) * mass,
		"requires_capabilities": ["life_support_integrated"],
		"life_support_seats": quantity,
		"compute_demand": 0.0,
		"power_demand": 0.0,
		"description": "%d stud horses for %s." % [quantity, dest.get("name", "")],
		"hold_label": "live cargo",
		"reward": reward,
	}


static func _test_livestock_lss_with_passengers(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-LSS")
	var ship := session.get_cargo_ship()
	if ship == null:
		return
	ship.set_module(_cargo_slot(ship), "carthage_live_4")
	var passenger := {
		"id": "pass_test",
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "irasia_habitat",
		"quantity": 3,
		"life_support": "spartan",
		"reward": 100,
	}
	var passenger_charter := passenger.duplicate(true)
	passenger_charter["charter_id"] = "charter_test"
	passenger_charter["ship_id"] = ship.id
	missions.passengers.accepted.append(passenger_charter)
	var offer := _livestock_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_lss_mix")
	offer["quantity"] = 2
	offer["life_support_seats"] = 2
	_inject_freight_offer(missions, session, catalog, offer)
	var check := missions.evaluate_freight_offer(session, catalog, offer.id, ship.id)
	runner.check(not bool(check.get("ok", false)), "freight: passengers plus livestock exceed LSS")


static func _test_cognition_compute_cap(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-CU")
	var ship := session.get_owned_ship("flare_on_ss_1")
	if ship == null:
		runner.check(false, "freight: cognition test needs flare template")
		return
	session.fleet.current_ship_id = ship.id
	for entry in ship.modules.duplicate(true):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		if slot.begins_with("system") and slot != "system_4":
			ship.set_module(slot, "")
	ship.set_module("other_2", "chettiar_compute_vault_10")
	var dest := catalog.get_habitat("irasia_habitat")
	var friction := 15
	var cfg := FreightCharters.config(catalog)
	var quantity := 3
	var mass := 0.25
	var offer := {
		"id": "freight_cog",
		"origin_habitat_id": "proxima_habitat",
		"destination_habitat_id": "irasia_habitat",
		"destination_name": str(dest.get("name", "")),
		"friction": friction,
		"cargo_id": "cognition_crate",
		"quantity": quantity,
		"mass_per_unit": mass,
		"tonnes": float(quantity) * mass,
		"requires_capabilities": ["compute_integrated"],
		"life_support_seats": 0,
		"compute_demand": float(quantity) * 2.5,
		"power_demand": 0.0,
		"description": "Cognition crates for Irasia.",
		"hold_label": "compute-integrated",
		"reward": FreightCharters.compute_reward(cfg, quantity, mass, 1.8, friction),
	}
	_inject_freight_offer(missions, session, catalog, offer)
	var check := missions.evaluate_freight_offer(session, catalog, offer.id, ship.id)
	runner.check(not bool(check.get("ok", false)), "freight: cognition lot exceeds spare compute")


static func _test_transplant_unions_hold_caps(runner: TestRunner, catalog: Catalog) -> void:
	var cfg := FreightCharters.config(catalog)
	var cargo := FreightCharters.find_cargo(cfg, "freight_transplant")
	runner.check(not cargo.is_empty(), "freight: transplant cargo profile exists")
	var resolved := FreightCharters.resolve_cargo(catalog, cargo)
	var caps: Array = resolved.get("requires_capabilities", [])
	runner.check(caps.has("refrigerated"), "freight: transplant needs refrigerated from cargo row")
	runner.check(caps.has("biohazard"), "freight: transplant needs biohazard from commodity")


static func _test_biohazard_only_blocks_cold_transplant(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-TRANSPLANT")
	var ship := session.get_cargo_ship()
	if ship == null:
		runner.check(false, "freight: transplant gate needs cargo ship")
		return
	ship.set_module(_cargo_slot(ship), "gi_chemlock_10")
	var offer := _transplant_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_transplant_gate")
	_inject_freight_offer(missions, session, catalog, offer)
	var check := missions.evaluate_freight_offer(session, catalog, offer.id, ship.id)
	runner.check(not bool(check.get("ok", false)), "freight: biohazard-only hold blocks cold-chain transplant")


static func _transplant_offer(
	catalog: Catalog,
	origin_habitat_id: String,
	destination_habitat_id: String,
	offer_id: String
) -> Dictionary:
	var dest := catalog.get_habitat(destination_habitat_id)
	var friction := PassengerCharters.friction_between(
		catalog,
		str(catalog.get_habitat(origin_habitat_id).get("sector_id", "")),
		str(dest.get("sector_id", ""))
	)
	var cfg := FreightCharters.config(catalog)
	var cargo := FreightCharters.find_cargo(cfg, "freight_transplant")
	var resolved := FreightCharters.resolve_cargo(catalog, cargo)
	var quantity := 1
	var mass := float(resolved.get("mass_per_unit", 0.0))
	var pay_multiplier := float(cargo.get("pay_multiplier", 1.0))
	var reward := FreightCharters.compute_reward(cfg, quantity, mass, pay_multiplier, friction)
	var caps: Array = resolved.get("requires_capabilities", [])
	return {
		"id": offer_id,
		"origin_habitat_id": origin_habitat_id,
		"destination_habitat_id": destination_habitat_id,
		"destination_name": str(dest.get("name", destination_habitat_id)),
		"destination_sector_id": str(dest.get("sector_id", "")),
		"friction": friction,
		"cargo_id": "freight_transplant",
		"commodity_id": str(resolved.get("commodity_id", "")),
		"quantity": quantity,
		"mass_per_unit": mass,
		"tonnes": float(quantity) * mass,
		"requires_capabilities": caps.duplicate(),
		"life_support_seats": 0,
		"compute_demand": 0.0,
		"power_demand": 0.0,
		"description": "Transplant tissue for %s." % dest.get("name", ""),
		"hold_label": FreightCharters.hold_requirement_phrase(caps),
		"reward": reward,
	}


static func _test_cancel_at_origin(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-CANCEL")
	var ship := session.get_cargo_ship()
	if ship == null:
		return
	ship.set_module(_cargo_slot(ship), "ok_coolstore_10")
	var offer := _food_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_cancel")
	offer["quantity"] = 1
	offer["tonnes"] = 1.0
	_inject_freight_offer(missions, session, catalog, offer)
	runner.check(
		missions.accept_freight_offer(session, catalog, offer.id, ship.id),
		"freight: accept for cancel test"
	)
	var credits_before := session.credits
	var charter_id := str(missions.list_freight_accepted()[0].get("charter_id", ""))
	runner.check(
		missions.cancel_freight_charter(session, catalog, charter_id),
		"freight: cancel at origin"
	)
	runner.check(missions.list_freight_accepted().is_empty(), "freight: cancel clears contract")
	runner.check(session.credits < credits_before, "freight: cancel charges penalty")


static func _test_dock_pays_and_clears(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-DOCK")
	_wire_events(session, catalog, simulation)
	var ship := session.get_cargo_ship()
	if ship == null:
		return
	ship.set_module(_cargo_slot(ship), "ok_coolstore_10")
	var offer := _food_offer(catalog, "proxima_habitat", "bela_orbital_habitat", "freight_dock")
	offer["quantity"] = 1
	offer["tonnes"] = 1.0
	var cfg := FreightCharters.config(catalog)
	offer["reward"] = FreightCharters.compute_reward(
		cfg,
		1,
		1.0,
		1.0,
		int(offer.get("friction", 0))
	)
	_inject_freight_offer(missions, session, catalog, offer)
	runner.check(
		missions.accept_freight_offer(session, catalog, offer.id, ship.id),
		"freight: accept for delivery"
	)
	var reward := int(offer.get("reward", 0))
	var credits_before := session.credits
	runner.check(session.undock(catalog, ship.id, missions), "freight: undock for delivery")
	runner.check(session.enter_sector(catalog, "bela", false), "freight: travel to bela")
	runner.check(session.dock(catalog, "bela_orbital_habitat"), "freight: dock at destination")
	runner.check(missions.list_freight_accepted().is_empty(), "freight: dock clears contract")
	runner.check(session.credits >= credits_before + reward, "freight: dock pays reward")
	runner.check_eq(session.player.reputation, 1, "freight: on-time delivery gains reputation")


static func _dry_bulk_offer(
	catalog: Catalog,
	origin_habitat_id: String,
	destination_habitat_id: String,
	offer_id: String,
	tonnes: float
) -> Dictionary:
	var dest := catalog.get_habitat(destination_habitat_id)
	var friction := PassengerCharters.friction_between(
		catalog,
		str(catalog.get_habitat(origin_habitat_id).get("sector_id", "")),
		str(dest.get("sector_id", ""))
	)
	var cfg := FreightCharters.config(catalog)
	var mass_per_unit := 1.2
	var quantity := int(ceil(tonnes / mass_per_unit))
	var reward := FreightCharters.compute_reward(cfg, quantity, mass_per_unit, 1.0, friction)
	return {
		"id": offer_id,
		"origin_habitat_id": origin_habitat_id,
		"destination_habitat_id": destination_habitat_id,
		"destination_name": str(dest.get("name", destination_habitat_id)),
		"destination_sector_id": str(dest.get("sector_id", "")),
		"friction": friction,
		"cargo_id": "freight_minerals",
		"commodity_id": "minerals",
		"quantity": quantity,
		"mass_per_unit": mass_per_unit,
		"tonnes": tonnes,
		"requires_capabilities": [],
		"life_support_seats": 0,
		"compute_demand": 0.0,
		"power_demand": 0.0,
		"description": "Bulk ore for %s." % dest.get("name", ""),
		"hold_label": "",
		"reward": reward,
	}


static func _attach_simulation(session: GameSession, catalog: Catalog, simulation: Simulation) -> void:
	simulation.attach_events(session, catalog)


static func _test_exchange_buy_respects_freight_reserve(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-HOLD")
	_attach_simulation(session, catalog, simulation)
	var ship := session.get_cargo_ship()
	if ship == null:
		runner.check(false, "freight: hold overlap test needs cargo ship")
		return
	var hold_cap := session.get_ship_cargo_capacity(catalog, ship)
	runner.check(hold_cap >= 4.0 - 0.001, "freight: hold overlap test expects at least 4 t hold")
	var tight := _dry_bulk_offer(
		catalog, "proxima_habitat", "irasia_habitat", "freight_hold_tight", 3.5
	)
	_inject_freight_offer(missions, session, catalog, tight)
	runner.check(
		missions.accept_freight_offer(session, catalog, tight.id, ship.id),
		"freight: accept lot that nearly fills hold"
	)
	runner.check(session.visit(catalog, "proxima_exchange"), "freight: visit exchange for hold test")
	runner.check(
		not session.buy_commodity(catalog, "proxima_exchange", "minerals", 1, ship.id, missions),
		"freight: exchange buy blocked when freight plus cargo exceeds hold"
	)
	runner.check(
		not session.buy_commodity(catalog, "proxima_exchange", "minerals", 1, ship.id),
		"freight: exchange buy blocked without explicit missions when simulation bound"
	)
	runner.check(
		missions.cancel_freight_charter(
			session,
			catalog,
			str(missions.list_freight_accepted()[0].get("charter_id", ""))
		),
		"freight: cancel to free hold for second buy"
	)
	var roomy := _dry_bulk_offer(
		catalog, "proxima_habitat", "irasia_habitat", "freight_hold_roomy", 2.5
	)
	_inject_freight_offer(missions, session, catalog, roomy)
	runner.check(
		missions.accept_freight_offer(session, catalog, roomy.id, ship.id),
		"freight: accept lot with spare hold"
	)
	runner.check(
		session.buy_commodity(catalog, "proxima_exchange", "minerals", 1, "", missions),
		"freight: exchange buy allowed when freight plus cargo fits"
	)


static func _test_bound_missions_blocks_full_hold(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "FRT-FULL", "tester"), "freight: tester kit for full hold")
	_attach_simulation(session, catalog, simulation)
	var ship := session.get_owned_ship("flare_on_ss_1")
	if ship == null:
		runner.check(false, "freight: flare template for full hold test")
		return
	session.fleet.current_ship_id = ship.id
	var full := _dry_bulk_offer(
		catalog, "proxima_habitat", "irasia_habitat", "freight_hold_full", 4.0
	)
	_inject_freight_offer(missions, session, catalog, full)
	runner.check(
		missions.accept_freight_offer(session, catalog, full.id, ship.id),
		"freight: accept 4 t lot on 4 t hold"
	)
	runner.check(session.visit(catalog, "proxima_exchange"), "freight: exchange for full hold test")
	runner.check(
		not session.buy_commodity(catalog, "proxima_exchange", "minerals", 1, ship.id),
		"freight: full hold with 4 t freight blocks any commodity buy"
	)
	runner.check(
		session.undock(catalog, ship.id, missions),
		"freight: can launch with freight only filling the hold"
	)
	session.dock(catalog, "proxima_habitat")
	ship.add_cargo("minerals", 1)
	runner.check(
		not session.undock(catalog, ship.id, missions),
		"freight: cannot launch when cargo plus freight exceeds hold"
	)


static func _test_exchange_targets_charter_ship(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "FRT-TWO", "tester"), "freight: two-ship exchange test")
	_attach_simulation(session, catalog, simulation)
	var freight_ship := session.get_owned_ship("flare_on_ss_1")
	var trade_ship := session.get_owned_ship("flare_on_cx_1")
	if freight_ship == null or trade_ship == null:
		runner.check(false, "freight: need two 4 t hulls at proxima")
		return
	session.fleet.current_ship_id = trade_ship.id
	var cap_freight := session.get_ship_cargo_capacity(catalog, freight_ship)
	var cap_trade := session.get_ship_cargo_capacity(catalog, trade_ship)
	runner.check(cap_freight >= 4.0 - 0.001 and cap_trade >= 4.0 - 0.001, "freight: both hulls have 4 t holds")
	var full := _dry_bulk_offer(
		catalog, "proxima_habitat", "irasia_habitat", "freight_hold_two", 4.0
	)
	_inject_freight_offer(missions, session, catalog, full)
	runner.check(
		missions.accept_freight_offer(session, catalog, full.id, freight_ship.id),
		"freight: charter on non-current hull"
	)
	runner.check(session.visit(catalog, "proxima_exchange"), "freight: exchange two-ship test")
	runner.check_eq(
		session.exchange_cargo_ship(freight_ship.id).id,
		freight_ship.id,
		"freight: exchange resolves charter ship id"
	)
	runner.check(
		not session.buy_commodity(catalog, "proxima_exchange", "minerals", 1, freight_ship.id),
		"freight: buy on chartered hull blocked"
	)
	runner.check(
		session.buy_commodity(catalog, "proxima_exchange", "minerals", 1, trade_ship.id),
		"freight: buy on current hull without freight allowed"
	)


static func _test_reputation_gate(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "FRT-REP")
	var ship := session.get_cargo_ship()
	if ship == null:
		runner.check(false, "freight: cargo ship for reputation gate")
		return
	const MIN_REP := 50
	var offer := {
		"quantity": 0,
		"tonnes": 0.0,
		"requires_capabilities": [],
		"life_support_seats": 0,
		"compute_demand": 0.0,
		"power_demand": 0.0,
		"min_reputation": MIN_REP,
	}
	var check := FreightCharters.evaluate_offer_for_ship(session, catalog, offer, ship.id, {})
	runner.check(not bool(check.get("ok", false)), "freight: reputation gate blocks default pilot")
	session.player.reputation = MIN_REP
	check = FreightCharters.evaluate_offer_for_ship(session, catalog, offer, ship.id, {})
	runner.check(bool(check.get("ok", false)), "freight: reputation gate passes at minimum")


static func _secure_offer(
	catalog: Catalog,
	origin_habitat_id: String,
	destination_habitat_id: String,
	offer_id: String,
	min_reputation: int = 0
) -> Dictionary:
	var dest := catalog.get_habitat(destination_habitat_id)
	var friction := PassengerCharters.friction_between(
		catalog,
		str(catalog.get_habitat(origin_habitat_id).get("sector_id", "")),
		str(dest.get("sector_id", ""))
	)
	var cfg := FreightCharters.config(catalog)
	var quantity := 1
	var mass := 1.0
	var reward := FreightCharters.compute_reward(cfg, quantity, mass, 1.0, friction)
	return {
		"id": offer_id,
		"origin_habitat_id": origin_habitat_id,
		"destination_habitat_id": destination_habitat_id,
		"destination_name": str(dest.get("name", destination_habitat_id)),
		"destination_sector_id": str(dest.get("sector_id", "")),
		"friction": friction,
		"cargo_id": "freight_luxury",
		"commodity_id": "",
		"quantity": quantity,
		"mass_per_unit": mass,
		"tonnes": float(quantity) * mass,
		"requires_capabilities": ["secure_cargo"],
		"life_support_seats": 0,
		"compute_demand": 0.0,
		"power_demand": 0.0,
		"min_reputation": min_reputation,
		"description": "Bonded luxury lot for %s." % dest.get("name", ""),
		"hold_label": "secure / bonded",
		"reward": reward,
	}


static func _test_accept_blocks_secure_and_reputation(runner: TestRunner, catalog: Catalog) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-ACCEPT-GATE")
	var ship := session.get_cargo_ship()
	if ship == null:
		runner.check(false, "freight: accept gate needs cargo ship")
		return

	var secure := _secure_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_secure_block")
	_inject_freight_offer(missions, session, catalog, secure)
	runner.check(
		not missions.accept_freight_offer(session, catalog, secure.id, ship.id),
		"freight: accept blocks plain hold for secure cargo"
	)
	runner.check(missions.list_freight_accepted().is_empty(), "freight: secure reject leaves board empty")
	runner.check(
		session.player.last_log.contains("secure / bonded"),
		"freight: secure reject names bonded hold"
	)

	const MIN_REP := 50
	var prestige := _secure_offer(
		catalog, "proxima_habitat", "irasia_habitat", "freight_rep_block", MIN_REP
	)
	prestige["requires_capabilities"] = []
	prestige["tonnes"] = 0.0
	prestige["quantity"] = 0
	_inject_freight_offer(missions, session, catalog, prestige)
	runner.check(
		not missions.accept_freight_offer(session, catalog, prestige.id, ship.id),
		"freight: accept blocks low reputation"
	)
	runner.check(
		session.player.last_log.contains("reputation"),
		"freight: reputation reject names standing"
	)

	session.player.reputation = MIN_REP
	ship.set_module(_cargo_slot(ship), "caa_bonded_10")
	var ok_secure := _secure_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_secure_ok")
	_inject_freight_offer(missions, session, catalog, ok_secure)
	runner.check(
		missions.accept_freight_offer(session, catalog, ok_secure.id, ship.id),
		"freight: accept allows bonded hold with reputation"
	)
	runner.check_eq(missions.list_freight_accepted().size(), 1, "freight: secure accept keeps charter")


static func _test_accepted_secure_freight_blocks_refit_and_undock(
	runner: TestRunner,
	catalog: Catalog
) -> void:
	var simulation := _simulation()
	var missions := _missions(simulation)
	var session := _session(runner, catalog, "FRT-HOLD-KEEP")
	_attach_simulation(session, catalog, simulation)
	var ship := session.get_cargo_ship()
	if ship == null:
		runner.check(false, "freight: post-accept hold test needs cargo ship")
		return
	session.player.reputation = 50
	var cargo_slot := _cargo_slot(ship)
	ship.set_module(cargo_slot, "caa_bonded_10")
	var offer := _secure_offer(catalog, "proxima_habitat", "irasia_habitat", "freight_keep_hold")
	_inject_freight_offer(missions, session, catalog, offer)
	runner.check(
		missions.accept_freight_offer(session, catalog, offer.id, ship.id),
		"freight: accept bonded lot for hold-keep test"
	)
	runner.check(
		not ShipAssembly.remove_module(session, catalog, ship.id, cargo_slot),
		"freight: refit cannot strip bonded bay under accepted lot"
	)
	runner.check(
		session.player.last_log.contains("secure / bonded"),
		"freight: refit block names bonded hold"
	)
	runner.check_eq(
		ship.get_module_id(cargo_slot),
		"caa_bonded_10",
		"freight: bonded bay still fitted after refused remove"
	)
	session.add_spare_part("cargo_bay_10", 1)
	var spare_before := session.get_spare_part_count("cargo_bay_10")
	runner.check(
		not ShipAssembly.install_module(session, catalog, ship.id, cargo_slot, "cargo_bay_10"),
		"freight: refused bonded swap does not install plain bay"
	)
	runner.check_eq(
		session.get_spare_part_count("cargo_bay_10"),
		spare_before,
		"freight: refused bonded swap keeps the spare"
	)
	runner.check_eq(
		ship.get_module_id(cargo_slot),
		"caa_bonded_10",
		"freight: bonded bay still fitted after refused swap"
	)
	## Simulate a stripped hold while the charter remains accepted.
	ship.set_module(cargo_slot, "cargo_bay_10")
	runner.check(
		not session.undock(catalog, ship.id, missions),
		"freight: undock blocked without bonded hold for accepted lot"
	)
	runner.check(
		session.player.last_log.contains("secure / bonded"),
		"freight: undock block names bonded hold"
	)

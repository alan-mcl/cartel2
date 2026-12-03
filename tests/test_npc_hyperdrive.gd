class_name TestNpcHyperdrive
extends RefCounted

const TrafficActorScript := preload("res://scripts/gameplay/traffic_actor.gd")


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	_test_spool_distance_gate(runner, catalog)
	_test_unfitted_loiter_never_exits(runner, catalog)
	_test_bounty_spool_escape_payload(runner, catalog)
	_test_dragon_gold_nav_overlay(runner, catalog)


static func _owned_for_template(catalog: Catalog, ship_id: String) -> OwnedShip:
	var owned := OwnedShip.from_template(
		catalog,
		{"template_id": ship_id, "id": "test_%s" % ship_id, "name": ship_id}
	)
	ShipAssembler.seed_ammunition(catalog, owned)
	return owned


static func _test_spool_distance_gate(runner: TestRunner, catalog: Catalog) -> void:
	var assembled := ShipAssembler.assemble(catalog, "dragon_gold")
	var owned := _owned_for_template(catalog, "dragon_gold")
	runner.check(NpcHyperdrive.has_fitted(assembled), "npc hyperdrive: dragon_gold has module")
	var inside := NpcHyperdrive.ready_to_spool(
		catalog, "proxima", assembled, owned, Vector2(900.0, 0.0), true, false
	)
	runner.check(not inside, "npc hyperdrive: inside well cannot spool")
	var min_dist := NpcHyperdrive.min_spool_distance(catalog, "proxima")
	var outside := NpcHyperdrive.ready_to_spool(
		catalog,
		"proxima",
		assembled,
		owned,
		Vector2(min_dist + 200.0, 0.0),
		false,
		false
	)
	runner.check(outside, "npc hyperdrive: deep orbit with drive can spool")


static func _test_unfitted_loiter_never_exits(runner: TestRunner, catalog: Catalog) -> void:
	var assembled := ShipAssembler.assemble(catalog, "dragon_bronze")
	var owned := _owned_for_template(catalog, "dragon_bronze")
	var actor = TrafficActorScript.new()
	actor.role = "loiter"
	actor.assembled_ship = assembled
	actor.owned_ship = owned
	NpcHyperdrive.begin_exit(actor)
	runner.check(actor.hyperdrive_phase.is_empty(), "npc hyperdrive: unfitted loiter never starts exit")


static func _test_bounty_spool_escape_payload(runner: TestRunner, catalog: Catalog) -> void:
	var assembled := ShipAssembler.assemble(catalog, "dragon_gold")
	var owned := _owned_for_template(catalog, "dragon_gold")
	var actor = TrafficActorScript.new()
	actor.role = "bounty"
	actor.ai_state = TrafficActorScript.STATE_FLEE
	actor.bounty_flee_route = "hyperdrive"
	actor.assembled_ship = assembled
	actor.owned_ship = owned
	actor.sector_id = "proxima"
	var min_dist := NpcHyperdrive.min_spool_distance(catalog, "proxima")
	actor._position = Vector2(min_dist + 220.0, 0.0)
	runner.check(
		NpcHyperdrive.ready_to_spool(
			catalog, "proxima", assembled, owned, actor.position, false, false, true
		),
		"npc hyperdrive: bounty flee ready at spool point"
	)
	actor.hyperdrive_phase = "spool"
	actor.hyperdrive_spool_remaining = 0.05
	NpcHyperdrive.tick_transit(actor, catalog, "proxima", 0.1, true)
	runner.check_eq(actor.bounty_pending_escape, "hyperdrive", "npc hyperdrive: spool finish emits escape")
	runner.check(
		not actor.take_pending_escape().is_empty(),
		"npc hyperdrive: escape payload present"
	)


static func _test_dragon_gold_nav_overlay(runner: TestRunner, catalog: Catalog) -> void:
	var assembled := ShipAssembler.assemble(catalog, "dragon_gold")
	runner.check(Hyperdrive.fitted_module(assembled) != null, "dragon gold: hyperdrive fitted")
	runner.check(Autopilot.has_capability(assembled), "dragon gold: autopilot from sextant")
	var nav := TranslationNav.nav_stats_from_ship(assembled, catalog)
	runner.check(float(nav.get("nav_rating", 0.0)) > 0.0, "dragon gold: nav rating for routes")
	runner.check(int(nav.get("translation_capacity", 0)) > 0, "dragon gold: translation capacity")
	var session := GameSession.new()
	session.sector_id = "proxima"
	var offers := TranslationNav.list_offered_translations(
		catalog, "proxima", assembled, [], session
	)
	runner.check(not offers.is_empty(), "dragon gold: proxima route offers non-empty")

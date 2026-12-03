class_name TrafficSpawn
extends RefCounted

const ACTOR_SCRIPT_PATH := "res://scripts/gameplay/traffic_actor.gd"
const TrafficActorScript := preload("res://scripts/gameplay/traffic_actor.gd")
const TransponderBroadcastScript := preload("res://scripts/gameplay/transponder_broadcast.gd")
const ShipSimCoreScript := preload("res://scripts/gameplay/ship_sim_core.gd")

const LAUNCH_SPEED := 20.0


static func create(
	catalog: Catalog,
	traffic_config: Dictionary,
	role_name: String,
	template: String,
	spawn_pos: Vector2,
	spawn_facing: float,
	sector_id: String
) -> RefCounted:
	var actor: RefCounted = load(ACTOR_SCRIPT_PATH).new()
	actor.id = "traffic_%d" % randi()
	actor.role = role_name
	actor.template_id = template
	actor.hull_color_shift = randf_range(-0.06, 0.06)
	var affiliation_record := _pick_affiliation_record(catalog, traffic_config, sector_id)
	actor.affiliation = str(affiliation_record.get("name", ""))
	var is_independent := str(affiliation_record.get("kind", "corporate")) == "independent"
	actor.callsign = TransponderBroadcastScript.generate_callsign_for_affiliation(
		traffic_config,
		affiliation_record
	)
	actor.owned_ship = _create_owned_ship(catalog, template, traffic_config, is_independent)
	actor.assembled_ship = ShipAssembler.assemble_owned(catalog, actor.owned_ship)
	var loaded_mass := ShipAssembler.calculate_loaded_mass(catalog, actor.owned_ship, actor.assembled_ship)
	actor.assembled_ship.stats = ShipAssembler.derive_stats(actor.assembled_ship, loaded_mass)
	actor.hull_max = float(actor.assembled_ship.capacities.get("hull_hits", 18.0))
	actor.combat_state = ShipCombatState.from_assembled(actor.assembled_ship)
	actor.hull_current = actor.combat_state.hull_current
	actor.hull_max = actor.combat_state.hull_max
	actor.motion.facing = spawn_facing
	actor._position = spawn_pos
	actor.cruise_speed_cap = _pick_cruise_speed(traffic_config, actor.assembled_ship)
	actor.motion.velocity = Vector2.from_angle(spawn_facing) * LAUNCH_SPEED
	actor.loiter_angle = randf() * TAU
	actor.sim = ShipSimCoreScript.new()
	actor.sim.bind(catalog, actor.assembled_ship, actor.owned_ship, actor.motion, actor.operating_state, actor.weapons)
	TrafficRouting.assign_route_endpoints(actor, sector_id)
	actor.sector_id = sector_id
	return actor


static func create_from_bounty_target(
	catalog: Catalog,
	traffic_config: Dictionary,
	bounty_target: Dictionary,
	sector_id: String
) -> RefCounted:
	var template := str(bounty_target.get("template_id", ""))
	if template.is_empty() or catalog.get_ship_def(template) == null:
		return null
	var pos_dict: Dictionary = bounty_target.get("position", {})
	var spawn_pos := Vector2(float(pos_dict.get("x", 0.0)), float(pos_dict.get("y", 0.0)))
	var spawn_facing := float(bounty_target.get("heading_rad", 0.0))
	var actor: RefCounted = create(
		catalog,
		traffic_config,
		"loiter",
		template,
		spawn_pos,
		spawn_facing,
		sector_id
	)
	if actor == null:
		return null
	var target_id := str(bounty_target.get("id", ""))
	if not target_id.is_empty():
		actor.id = target_id
	var callsign := str(bounty_target.get("callsign", ""))
	if not callsign.is_empty():
		actor.callsign = callsign
	var affiliation := str(bounty_target.get("affiliation", ""))
	if not affiliation.is_empty():
		actor.affiliation = affiliation
	actor.role = "bounty"
	actor.bounty_spawn_anchor = spawn_pos
	actor.loiter_center = spawn_pos
	actor.bounty_pilot_skill = str(bounty_target.get("pilot_skill", ""))
	actor.bounty_posture = str(bounty_target.get("posture", "aggressive"))
	actor.bounty_resolve = str(bounty_target.get("resolve", "fight"))
	actor.bounty_station = str(bounty_target.get("station", "hold"))
	actor.bounty_flee_route = str(bounty_target.get("flee_route", "beacon"))
	actor.bounty_is_named_target = bool(bounty_target.get("is_named_target", false))
	var beacon_raw: Variant = bounty_target.get("entry_beacon", {})
	if typeof(beacon_raw) == TYPE_DICTIONARY:
		var beacon: Dictionary = beacon_raw
		actor.bounty_entry_beacon = Vector2(
			float(beacon.get("x", 0.0)),
			float(beacon.get("y", 0.0))
		)
	actor.bounty_play_bounds = float(bounty_target.get("play_bounds", 7500.0))
	if actor.owned_ship != null:
		actor.owned_ship.transponder_enabled = bool(bounty_target.get("transponder", true))
	if actor.bounty_resolve == "fight":
		actor.combat_attitude = TrafficActorScript.CombatAttitude.FIGHT_TO_DEATH
	else:
		actor.combat_attitude = TrafficActorScript.CombatAttitude.STANDARD
	var hull_scale := float(bounty_target.get("hull_scale", 1.0))
	if hull_scale > 0.0 and not is_equal_approx(hull_scale, 1.0):
		actor.hull_max *= hull_scale
		actor.hull_current = actor.hull_max
		if actor.combat_state != null:
			actor.combat_state.hull_max = actor.hull_max
			actor.combat_state.hull_current = actor.hull_current
	return actor


static func create_from_celebrity_loadout(
	catalog: Catalog,
	traffic_config: Dictionary,
	loadout: Dictionary,
	spawn_pos: Vector2,
	spawn_facing: float,
	sector_id: String
) -> RefCounted:
	if catalog == null or loadout.is_empty():
		return null
	var chassis_id := str(loadout.get("chassis_id", "")).strip_edges()
	if chassis_id.is_empty() or catalog.get_chassis_def(chassis_id) == null:
		return null
	var module_ids: Array = []
	var raw_modules: Variant = loadout.get("module_ids", [])
	if typeof(raw_modules) == TYPE_ARRAY:
		for entry in raw_modules:
			module_ids.append(str(entry))
	if module_ids.is_empty():
		return null

	var actor: RefCounted = load(ACTOR_SCRIPT_PATH).new()
	actor.id = "traffic_%d" % randi()
	actor.role = "loiter"
	actor.template_id = ""
	actor.hull_color_shift = 0.0
	actor.celebrity_pilot_id = str(loadout.get("pilot_id", "")).strip_edges()
	var livery_hex := str(loadout.get("livery", "")).strip_edges()
	actor.hull_livery = Color.TRANSPARENT if livery_hex.is_empty() else Color.html(livery_hex)

	actor.affiliation = ""
	actor.callsign = str(loadout.get("pilot_name", "")).strip_edges()
	actor.owned_ship = _create_owned_from_celebrity_loadout(catalog, loadout, module_ids)
	actor.assembled_ship = ShipAssembler.assemble_owned(catalog, actor.owned_ship)
	var loaded_mass := ShipAssembler.calculate_loaded_mass(catalog, actor.owned_ship, actor.assembled_ship)
	actor.assembled_ship.stats = ShipAssembler.derive_stats(actor.assembled_ship, loaded_mass)
	actor.hull_max = float(actor.assembled_ship.capacities.get("hull_hits", 18.0))
	actor.combat_state = ShipCombatState.from_assembled(actor.assembled_ship)
	actor.hull_current = actor.combat_state.hull_current
	actor.hull_max = actor.combat_state.hull_max
	actor.motion.facing = spawn_facing
	actor._position = spawn_pos
	actor.cruise_speed_cap = _pick_cruise_speed(traffic_config, actor.assembled_ship)
	actor.motion.velocity = Vector2.from_angle(spawn_facing) * LAUNCH_SPEED
	actor.loiter_angle = randf() * TAU
	actor.sim = ShipSimCoreScript.new()
	actor.sim.bind(
		catalog,
		actor.assembled_ship,
		actor.owned_ship,
		actor.motion,
		actor.operating_state,
		actor.weapons
	)
	TrafficRouting.assign_route_endpoints(actor, sector_id)
	actor.sector_id = sector_id
	return actor


static func _create_owned_from_celebrity_loadout(
	catalog: Catalog,
	loadout: Dictionary,
	module_ids: Array
) -> OwnedShip:
	var owned := OwnedShip.new()
	owned.id = "npc_%d" % randi()
	owned.name = str(loadout.get("ship_name", "")).strip_edges()
	var ship_id := str(loadout.get("ship_id", "")).strip_edges()
	var pilot_id := str(loadout.get("pilot_id", "")).strip_edges()
	var reg_key := ship_id if not ship_id.is_empty() else pilot_id
	owned.registration = TransponderBroadcastScript.generate_registration(catalog, reg_key)
	owned.template_id = ""
	owned.chassis_id = str(loadout.get("chassis_id", "")).strip_edges()
	var chassis := catalog.get_chassis_def(owned.chassis_id)
	owned.modules = ShipAssembler.assign_modules_to_slots(catalog, chassis, module_ids)
	ShipFuel.fill_active_to_capacity(catalog, owned)
	ShipAssembler.seed_ammunition(catalog, owned)
	return owned


static func create_from_ambient_ship(
	catalog: Catalog,
	traffic_config: Dictionary,
	ambient_ship: Dictionary,
	sector_id: String
) -> RefCounted:
	var template := str(ambient_ship.get("template_id", ""))
	if template.is_empty() or catalog.get_ship_def(template) == null:
		return null
	var pos_dict: Dictionary = ambient_ship.get("position", {})
	var spawn_pos := Vector2(float(pos_dict.get("x", 0.0)), float(pos_dict.get("y", 0.0)))
	var spawn_facing := float(ambient_ship.get("heading_rad", 0.0))
	var actor: RefCounted = create(
		catalog,
		traffic_config,
		"loiter",
		template,
		spawn_pos,
		spawn_facing,
		sector_id
	)
	if actor == null:
		return null
	var ship_id := str(ambient_ship.get("id", ""))
	if not ship_id.is_empty():
		actor.id = ship_id
	actor.loiter_center = spawn_pos
	actor.callsign = ""
	actor.affiliation = ""
	if actor.owned_ship != null:
		actor.owned_ship.transponder_enabled = false
		actor.owned_ship.name = ""
	actor.role = "loiter"
	return actor


static func _create_owned_ship(
	catalog: Catalog,
	template_id: String,
	traffic_config: Dictionary,
	is_independent: bool
) -> OwnedShip:
	var template := catalog.get_ship_def(template_id)
	var owned := OwnedShip.new()
	owned.id = "npc_%d" % randi()
	owned.name = _pick_vanity_name(traffic_config) if is_independent else ""
	owned.registration = TransponderBroadcastScript.generate_registration(catalog, template_id)
	owned.template_id = template_id
	owned.chassis_id = "" if template == null else template.chassis
	var chassis := catalog.get_chassis_def(owned.chassis_id)
	var module_ids: Array = []
	if template != null:
		module_ids = template.modules.duplicate()
	owned.modules = ShipAssembler.assign_modules_to_slots(catalog, chassis, module_ids)
	var assembled := ShipAssembler.assemble_owned(catalog, owned)
	ShipFuel.fill_active_to_capacity(catalog, owned)
	ShipAssembler.seed_ammunition(catalog, owned)
	return owned


static func _pick_affiliation_record(
	catalog: Catalog,
	traffic_config: Dictionary,
	sector_id: String
) -> Dictionary:
	var independent := _independent_affiliation_record(traffic_config)
	var independent_weight := float(traffic_config.get("independent_weight", 0.30))

	if randf() < independent_weight and not independent.is_empty():
		return independent
	return CorporatePresence.pick_corporation(catalog, sector_id)


static func _independent_affiliation_record(traffic_config: Dictionary) -> Dictionary:
	var affiliations: Variant = traffic_config.get("affiliations", [])
	if typeof(affiliations) != TYPE_ARRAY:
		return {"kind": "independent", "name": "Independent Operator"}
	for entry_variant in affiliations:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("kind", "")) == "independent":
			return entry
	return {"kind": "independent", "name": "Independent Operator"}


static func _pick_vanity_name(traffic_config: Dictionary) -> String:
	var names: Variant = traffic_config.get("vanity_ship_names", [])
	if typeof(names) != TYPE_ARRAY or names.is_empty():
		return "Wayfarer"
	return str(names[randi() % names.size()])


static func _pick_cruise_speed(traffic_config: Dictionary, assembled: AssembledShip) -> float:
	var fraction := float(traffic_config.get("cruise_speed_fraction", 0.33))
	var jitter := float(traffic_config.get("cruise_speed_jitter", 0.2))
	var hull_max_speed := float(assembled.stats.max_speed)
	if hull_max_speed <= 0.0:
		return 100.0
	var jitter_mult := randf_range(1.0 - jitter, 1.0 + jitter)
	return hull_max_speed * fraction * jitter_mult


static func pick_template_for_role(traffic_config: Dictionary, role_name: String) -> String:
	var mapping: Variant = traffic_config.get("role_ship_templates", {})
	var entry: Variant = mapping.get(role_name, "pegasus_p101")
	if typeof(entry) == TYPE_ARRAY:
		var choices: Array = entry
		if choices.is_empty():
			return "pegasus_p101"
		return str(choices[randi() % choices.size()])
	return str(entry)

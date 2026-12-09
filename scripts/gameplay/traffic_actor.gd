extends RefCounted

const SCRIPT_PATH := "res://scripts/gameplay/traffic_actor.gd"
const CombatPilotScript := preload("res://scripts/gameplay/combat_pilot.gd")
const ShipSimCoreScript := preload("res://scripts/gameplay/ship_sim_core.gd")

enum AiState { TRAFFIC, ENGAGE, FLEE, DOCKING, DOCKED, DESTROYED }
enum CombatAttitude { STANDARD, FIGHT_TO_DEATH }

const STATE_DOCKED := AiState.DOCKED
const STATE_DESTROYED := AiState.DESTROYED
const STATE_ENGAGE := AiState.ENGAGE
const STATE_FLEE := AiState.FLEE

const LOITER_RADIUS := TrafficRouting.LOITER_RADIUS
const ARRIVAL_DISTANCE := TrafficRouting.ARRIVAL_DISTANCE
const ROTATE_THRESHOLD := TrafficRouting.ROTATE_THRESHOLD
const PEACEFUL_VELOCITY_BLEND := TrafficRouting.PEACEFUL_VELOCITY_BLEND
const COAST_SPEED_FRACTION := TrafficRouting.COAST_SPEED_FRACTION
const COAST_HEADING_TOLERANCE := TrafficRouting.COAST_HEADING_TOLERANCE
const LAUNCH_SPEED := TrafficSpawn.LAUNCH_SPEED
const DETECTION_STAGGER_FRAMES := TrafficDetection.DETECTION_STAGGER_FRAMES
const DETECTION_RANGE_HYSTERESIS := TrafficDetection.DETECTION_RANGE_HYSTERESIS
const NPC_DRONE_LAUNCH_RANGE := 2200.0


static func create(
	catalog: Catalog,
	traffic_config: Dictionary,
	role_name: String,
	template: String,
	spawn_pos: Vector2,
	spawn_facing: float,
	sector_id: String
) -> RefCounted:
	return TrafficSpawn.create(
		catalog, traffic_config, role_name, template, spawn_pos, spawn_facing, sector_id
	)


static func pick_waypoint_trip(anchors: Array, traffic_config: Dictionary) -> Dictionary:
	return TrafficRouting.pick_waypoint_trip(anchors, traffic_config)


static func pick_weighted_waypoint(
	anchors: Array,
	traffic_config: Dictionary,
	exclude_id: String = ""
) -> String:
	return TrafficRouting.pick_weighted_waypoint(anchors, traffic_config, exclude_id)


static func pick_weighted_gate_orbital(anchors: Array, traffic_config: Dictionary) -> String:
	return TrafficRouting.pick_weighted_gate_orbital(anchors, traffic_config)


static func pick_template_for_role(traffic_config: Dictionary, role_name: String) -> String:
	return TrafficSpawn.pick_template_for_role(traffic_config, role_name)


var id: String = ""
var callsign: String = ""
var affiliation: String = ""
var role: String = "transit"
var template_id: String = ""
var hull_color_shift: float = 0.0
var celebrity_pilot_id: String = ""
var hull_livery: Color = Color.TRANSPARENT

var owned_ship: OwnedShip
var assembled_ship: AssembledShip
var motion := ShipMotion.new()
var operating_state: ShipOperatingState = ShipOperatingState.new()
var weapons: ShipWeapons = ShipWeapons.new()
var sim

var ai_state: AiState = AiState.TRAFFIC
var combat_attitude: CombatAttitude = CombatAttitude.STANDARD
var bounty_pilot_skill: String = ""
var bounty_posture: String = ""
var bounty_resolve: String = ""
var bounty_station: String = ""
var bounty_flee_route: String = ""
var bounty_is_named_target: bool = false
var bounty_entry_beacon: Vector2 = Vector2.ZERO
var bounty_play_bounds: float = 7500.0
var bounty_spawn_anchor: Vector2 = Vector2.ZERO
var bounty_wander_goal: Vector2 = Vector2.ZERO
var bounty_provoked: bool = false
var bounty_pending_escape: String = ""
var bounty_remove_after_tick: bool = false
var bounty_habitat_flee: Vector2 = Vector2.ZERO
var hull_current: float = 0.0
var hull_max: float = 0.0
var combat_state: ShipCombatState
var cruise_speed_cap: float = 100.0
var engage_timer: float = 0.0
var flee_timer: float = 0.0
var flee_anchor_id: String = ""
var combat_pilot: CombatPilot
var loiter_center: Vector2 = Vector2.ZERO
var loiter_angle: float = 0.0
var wander_target: Vector2 = Vector2.ZERO
var wander_target_id: String = ""
var route_from_id: String = ""
var route_to_id: String = ""
var route_offset: Vector2 = Vector2.ZERO
var pending_weapon_orders: Array = []
var _fire_pressed_prev: bool = false
var near_lod: bool = false
var has_sim_slot: bool = false
## Combat sandbox: foe does not manoeuvre or fire (for drone and weapons testing).
var sandbox_passive_foe: bool = false
var player_detected: bool = false
var has_player_contact: bool = false
var locked_target_id: String = ""
var locked_drone_lock_pos: Vector2 = Vector2.ZERO
var last_known_player_pos: Vector2 = Vector2.ZERO
var needs_systems_catchup: bool = false
var cycle_pending: bool = false
var cycle_spawn_hint: Dictionary = {}
var encounter_pinned: bool = false
var encounter_engagement: String = ""
var encounter_peer_slot: String = ""
var encounter_lock_pos: Vector2 = Vector2.ZERO
var sector_id: String = ""
var hyperdrive_phase: String = ""
var hyperdrive_spool_remaining: float = 0.0
var hyperdrive_visual_hidden: bool = false
var hyperdrive_celebrity_loiter: float = 0.0

var _position: Vector2 = Vector2.ZERO
var _route_initialized: bool = false
var _cached_beacon_lines: PackedStringArray = PackedStringArray()
var _cached_broadcasting: bool = false
var _cached_player_contact: Dictionary = {}
var _combat_weapon_profile: Dictionary = {}
var _weapon_profile_dirty: bool = true
var _bound_catalog: Catalog = null
var _ai_inputs: Dictionary = {
	"thrust": false,
	"reverse": false,
	"rotate_left": false,
	"rotate_right": false,
	"boost": false,
	"in_flight": true,
	"fire": false,
}


var position: Vector2:
	get:
		return _position
	set(value):
		_position = value


func is_active() -> bool:
	return ai_state != AiState.DESTROYED


func is_armed() -> bool:
	return not assembled_ship.modules_in_category("weapon").is_empty()


func weapon_guidance_context() -> Dictionary:
	return {
		"lock_active": not locked_target_id.is_empty(),
		"target_id": locked_target_id,
		"ship_pos": position,
		"ship_facing": motion.facing,
		"ship_velocity": motion.velocity,
	}


func has_ammo() -> bool:
	for entry in assembled_ship.modules_in_category("weapon"):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null:
			continue
		if module_def.ammunition_type.is_empty():
			return true
		if owned_ship.get_ammo_count(module_def.ammunition_type) > 0:
			return true
	return false


func take_weapon_hit(damage: float, traffic_config: Dictionary) -> void:
	take_combat_hit("ballistic", {"kinetic": damage}, traffic_config)


func _live_slots():
	if operating_state != null and operating_state.live_slots_resolved:
		return operating_state.live_slots
	return null


func point_defence_active() -> bool:
	if ai_state == AiState.DESTROYED:
		return false
	return ShipCombat.point_defence_active(
		assembled_ship, owned_ship, _bound_catalog, _live_slots(), position
	)


func roll_point_defence(inbound_pos: Vector2) -> bool:
	if ai_state == AiState.DESTROYED:
		return false
	return ShipCombat.roll_point_defence(
		assembled_ship, owned_ship, _bound_catalog, _live_slots(), inbound_pos, position
	)


func take_combat_hit(
	delivery_type: String,
	packets: Dictionary,
	traffic_config: Dictionary,
	impact_pos: Vector2 = Vector2(NAN, NAN),
	point_defence_resolved: bool = false
) -> Dictionary:
	if ai_state == AiState.DESTROYED:
		return {"intercepted": false, "hull_damage": 0.0}
	if combat_state == null:
		combat_state = ShipCombatState.from_assembled(assembled_ship)

	var hull_pos := position
	var live = _live_slots()
	var result := ShipCombat.resolve_hit(
		assembled_ship,
		combat_state,
		delivery_type,
		packets,
		impact_pos,
		hull_pos,
		owned_ship,
		_bound_catalog,
		live,
		point_defence_resolved
	)
	if bool(result.get("intercepted", false)):
		return result

	hull_current = combat_state.hull_current
	hull_max = combat_state.hull_max

	if hull_current <= 0.0:
		ai_state = AiState.DESTROYED
		result["destroyed"] = true
		return result

	if role == "bounty" and (ai_state == AiState.TRAFFIC or ai_state == AiState.DOCKING):
		bounty_provoked = true
		_bounty_commit_after_notice(traffic_config)
	elif ai_state == AiState.TRAFFIC or ai_state == AiState.DOCKING:
		if encounter_engagement == "peer":
			ai_state = AiState.ENGAGE
			engage_timer = 9999.0
			begin_combat_pilot()
		elif combat_attitude == CombatAttitude.FIGHT_TO_DEATH or should_engage(traffic_config):
			ai_state = AiState.ENGAGE
			engage_timer = float(traffic_config.get("engage_timeout_seconds", 45.0))
			begin_combat_pilot()
		else:
			begin_flee(traffic_config)
	return result


func begin_flee(traffic_config: Dictionary) -> void:
	if role == "bounty":
		begin_bounty_flee(traffic_config)
		return
	ai_state = AiState.FLEE
	flee_timer = float(traffic_config.get("flee_timeout_seconds", 20.0))
	flee_anchor_id = ""


func begin_bounty_flee(traffic_config: Dictionary) -> void:
	ai_state = AiState.FLEE
	if bounty_flee_route == "stand":
		flee_timer = float(traffic_config.get("flee_timeout_seconds", 20.0))
	else:
		flee_timer = 9999.0
	flee_anchor_id = ""
	if bounty_flee_route == "hyperdrive" and NpcHyperdrive.has_fitted(assembled_ship):
		hyperdrive_phase = "outbound"
		hyperdrive_spool_remaining = 0.0


func begin_combat_pilot() -> void:
	if combat_pilot == null:
		combat_pilot = CombatPilotScript.new()
	combat_pilot.reset()
	if not bounty_pilot_skill.is_empty():
		combat_pilot.set_skill_name(bounty_pilot_skill)
	_weapon_profile_dirty = true


func freeze_traffic_route() -> void:
	TrafficRouting.freeze_traffic_route(self)


func assign_waypoint_trip(from_id: String, to_id: String) -> void:
	TrafficRouting.assign_waypoint_trip(self, from_id, to_id)


func init_route_from_anchors(anchors: Array, traffic_config: Dictionary = {}) -> void:
	TrafficRouting.init_route_from_anchors(self, anchors, traffic_config)


func place_along_route(anchors: Array, progress: float, traffic_config: Dictionary) -> bool:
	return TrafficRouting.place_along_route(self, anchors, progress, traffic_config)


func try_place_mid_route_arrival(
	anchors: Array,
	traffic_config: Dictionary,
	player_pos: Vector2
) -> bool:
	return TrafficRouting.try_place_mid_route_arrival(self, anchors, traffic_config, player_pos)


func place_local_scatter(
	anchors: Array,
	traffic_config: Dictionary,
	anchor_id: String,
	face_toward_id: String
) -> void:
	TrafficRouting.place_local_scatter(
		self, anchors, traffic_config, anchor_id, face_toward_id, LAUNCH_SPEED
	)


func mark_systems_catchup() -> void:
	needs_systems_catchup = true
	if sim != null:
		sim.mark_stats_dirty()
	TrafficDetection.invalidate_beacon_cache(self)


func tick(
	catalog: Catalog,
	traffic_config: Dictionary,
	delta: float,
	player_pos: Vector2,
	anchors: Array,
	traffic_envelope: float,
	world_query: SectorTrafficQuery = null,
	player_vel: Vector2 = Vector2.ZERO,
	player_facing: float = 0.0,
	player_thrusting: bool = false,
	world: WorldPresence = null,
	drone_contacts: Array = []
) -> void:
	pending_weapon_orders.clear()
	cycle_pending = false
	cycle_spawn_hint.clear()
	var transit_sector := sector_id
	if world != null and not str(world.sector_id).is_empty():
		transit_sector = str(world.sector_id)

	if ai_state == AiState.DESTROYED:
		return

	if bounty_remove_after_tick:
		return

	_bound_catalog = catalog
	var prev_position := position

	init_route_from_anchors(anchors, traffic_config)

	if not has_sim_slot:
		_tick_kinematic(
			catalog,
			delta,
			player_pos,
			player_vel,
			player_facing,
			player_thrusting,
			anchors,
			traffic_config,
			traffic_envelope,
			world_query,
			prev_position,
			world
		)
		_tick_bounty_escape(catalog, traffic_config, delta, transit_sector)
		_tick_hyperdrive_transit(catalog, traffic_config, delta, transit_sector)
		return

	if ai_state == AiState.ENGAGE or ai_state == AiState.FLEE:
		_tick_full_sim(
			catalog,
			traffic_config,
			delta,
			player_pos,
			player_vel,
			player_facing,
			player_thrusting,
			anchors,
			traffic_envelope,
			world_query,
			prev_position,
			world,
			drone_contacts
		)
	else:
		_tick_kinematic(
			catalog,
			delta,
			player_pos,
			player_vel,
			player_facing,
			player_thrusting,
			anchors,
			traffic_config,
			traffic_envelope,
			world_query,
			prev_position,
			world
		)
	_tick_bounty_escape(catalog, traffic_config, delta, transit_sector)
	_tick_hyperdrive_transit(catalog, traffic_config, delta, transit_sector)


func complete_hyperdrive_arrival(traffic_config: Dictionary) -> void:
	hyperdrive_phase = ""
	hyperdrive_visual_hidden = false
	if not str(celebrity_pilot_id).is_empty():
		hyperdrive_celebrity_loiter = NpcHyperdrive.celebrity_loiter_seconds(traffic_config)


func finish_hyperdrive_exit() -> void:
	hyperdrive_phase = ""
	hyperdrive_visual_hidden = false
	request_cycle({"reason": "hyperdrive_exit"})


func _tick_hyperdrive_transit(
	catalog: Catalog,
	traffic_config: Dictionary,
	delta: float,
	sector_id_active: String
) -> void:
	if catalog == null or sector_id_active.is_empty():
		return
	NpcHyperdrive.tick_loiter_exits(self, catalog, traffic_config, delta, sector_id_active)
	var allow_volatile := (
		role == "bounty" and bounty_flee_route == "hyperdrive" and ai_state == AiState.FLEE
	)
	NpcHyperdrive.tick_transit(self, catalog, sector_id_active, delta, allow_volatile)


func _ensure_sim(catalog: Catalog) -> void:
	if assembled_ship != null and owned_ship != null:
		weapons.sync_selection(assembled_ship)
	if sim != null:
		return
	sim = ShipSimCoreScript.new()
	if assembled_ship != null and owned_ship != null:
		sim.bind(catalog, assembled_ship, owned_ship, motion, operating_state, weapons)


func _tick_full_sim(
	catalog: Catalog,
	traffic_config: Dictionary,
	delta: float,
	player_pos: Vector2,
	player_vel: Vector2,
	player_facing: float,
	player_thrusting: bool,
	anchors: Array,
	traffic_envelope: float,
	world_query: SectorTrafficQuery,
	prev_position: Vector2,
	world: WorldPresence = null,
	drone_contacts: Array = []
) -> void:
	_ensure_sim(catalog)
	var inputs := _build_ai_inputs(
		delta,
		player_pos,
		player_vel,
		player_facing,
		player_thrusting,
		anchors,
		traffic_config,
		traffic_envelope,
		drone_contacts
	)
	var npc_drone_launching := _apply_npc_drone_combat_inputs(inputs, catalog, player_pos)
	var use_cruise_cap := ai_state == AiState.ENGAGE or ai_state == AiState.FLEE
	var use_peaceful_blend := ai_state != AiState.ENGAGE

	if combat_state == null:
		combat_state = ShipCombatState.from_assembled(assembled_ship)

	if sim == null:
		return

	# Sim-slot cadence: full ops/weapons/stats every slotted tick; stats refresh on interval.
	var fire_requested := bool(inputs.get("fire", false))
	if fire_requested and not _fire_pressed_prev and not npc_drone_launching:
		weapons.arm_next(assembled_ship)
	_fire_pressed_prev = fire_requested

	inputs["active_weapon_slot"] = weapons.selected_slot if fire_requested else ""

	sim.step_operating(delta, inputs, 1, combat_state)
	sim.tick_shields(combat_state, delta)
	if role == "bounty":
		if operating_state.active_systems.is_empty():
			operating_state.active_systems = {}
		operating_state.active_systems["active_sensors"] = (
			bounty_posture == "aggressive"
			or ai_state == AiState.ENGAGE
			or ai_state == AiState.FLEE
		)
	sim.refresh_signature(delta)
	sim.refresh_stats(ShipSimCore.StatsCadence.INTERVAL)

	var firing := fire_requested and operating_state.weapons_allowed
	var weapon_result: Dictionary = sim.step_weapons(delta, firing, weapon_guidance_context())
	pending_weapon_orders.assign(weapon_result.get("orders", []))
	_append_npc_drone_weapon_orders(catalog, delta, player_pos, player_vel, drone_contacts)

	if bool(weapon_result.get("ammo_changed", false)):
		_weapon_profile_dirty = true
	if (
		ai_state == AiState.ENGAGE
		and firing
		and bool(weapon_result.get("out_of_ammo", false))
		and combat_attitude != CombatAttitude.FIGHT_TO_DEATH
	):
		begin_flee(traffic_config)

	var environment_scale := _field_thrust_scale(catalog, world, position)
	sim.step_physics(delta, inputs, false, environment_scale)

	if not use_cruise_cap:
		motion.velocity = _clamp_velocity(motion.velocity, cruise_speed_cap)
	elif operating_state.fuel_empty:
		motion.velocity = _clamp_velocity(motion.velocity, cruise_speed_cap * 0.5)
	if use_peaceful_blend and bool(inputs.get("thrust", false)):
		TrafficRouting.blend_peaceful_velocity(self, delta)

	_position += motion.velocity * delta

	_handle_combat_timeout(delta, player_pos, traffic_config)
	if role == "bounty" and ai_state == AiState.ENGAGE and bounty_resolve == "flee" and bounty_posture == "aggressive":
		var hull_ratio := hull_current / maxf(hull_max, 1.0)
		if hull_ratio <= 0.45:
			begin_bounty_flee(traffic_config)
	TrafficRouting.check_route_arrival(
		self, traffic_config, world_query, prev_position, anchors, traffic_envelope
	)
	TrafficRouting.check_traffic_envelope(self, traffic_envelope)
	_check_fuel_exhaustion()
	TrafficDetection.refresh_beacon_cache(self)

	if needs_systems_catchup:
		needs_systems_catchup = false


func _tick_kinematic(
	catalog: Catalog,
	delta: float,
	player_pos: Vector2,
	player_vel: Vector2,
	player_facing: float,
	player_thrusting: bool,
	anchors: Array,
	traffic_config: Dictionary,
	traffic_envelope: float,
	world_query: SectorTrafficQuery,
	prev_position: Vector2,
	world: WorldPresence = null
) -> void:
	_ensure_sim(catalog)
	operating_state.transponder_broadcasting = (
		assembled_ship != null
		and assembled_ship.has_transponder()
		and owned_ship != null
		and owned_ship.transponder_enabled
	)
	TrafficDetection.refresh_beacon_cache(self)

	var inputs := _build_ai_inputs(
		delta,
		player_pos,
		player_vel,
		player_facing,
		player_thrusting,
		anchors,
		traffic_config,
		traffic_envelope
	)
	if operating_state.active_systems.is_empty():
		operating_state.active_systems = {}
	operating_state.active_systems["engine"] = motion.is_thrusting()
	operating_state.active_systems["weapons"] = bool(inputs.get("fire", false))
	operating_state.active_systems["sensors"] = true
	var bounty_sensors := true
	if role == "bounty":
		bounty_sensors = (
			bounty_posture == "aggressive"
			or ai_state == AiState.ENGAGE
			or ai_state == AiState.FLEE
		)
	operating_state.active_systems["active_sensors"] = bounty_sensors
	operating_state.active_systems["transponder"] = operating_state.transponder_broadcasting

	if sim != null:
		# Kinematic cadence: cheap motion + signature glow only; no ops/weapons/mass refresh.
		sim.refresh_signature(delta)

	var use_cruise_cap := ai_state == AiState.ENGAGE or ai_state == AiState.FLEE
	var use_peaceful_blend := ai_state != AiState.ENGAGE
	var environment_scale := _field_thrust_scale(catalog, world, position)

	if sim != null:
		sim.step_physics(delta, inputs, true, environment_scale)
	else:
		motion.step(
			assembled_ship.stats,
			delta,
			bool(inputs.get("thrust", false)),
			bool(inputs.get("reverse", false)),
			bool(inputs.get("rotate_left", false)),
			bool(inputs.get("rotate_right", false)),
			bool(inputs.get("boost", false)),
			1.0,
			true,
			environment_scale
		)

	if not use_cruise_cap:
		motion.velocity = _clamp_velocity(motion.velocity, cruise_speed_cap)
	if use_peaceful_blend and bool(inputs.get("thrust", false)):
		TrafficRouting.blend_peaceful_velocity(self, delta)

	_position += motion.velocity * delta

	_handle_combat_timeout(delta, player_pos, traffic_config)
	TrafficRouting.check_route_arrival(
		self, traffic_config, world_query, prev_position, anchors, traffic_envelope
	)
	TrafficRouting.check_traffic_envelope(self, traffic_envelope)


func _field_thrust_scale(catalog: Catalog, world: WorldPresence, ship_pos: Vector2) -> float:
	if catalog == null or world == null or assembled_ship == null:
		return 1.0
	return FieldConditions.thrust_scale_for_ship(catalog, world, ship_pos, assembled_ship)


func request_cycle(hint: Dictionary) -> void:
	if cycle_pending:
		return
	cycle_pending = true
	cycle_spawn_hint = hint.duplicate()


func sync_position(world_pos: Vector2) -> void:
	_position = world_pos


func should_refresh_detection(frame: int, observer_pos: Vector2, visual_radius: float) -> bool:
	return TrafficDetection.should_refresh_detection(self, frame, observer_pos, visual_radius)


func refresh_player_detection(
	observer_pos: Vector2,
	observer_profile: Dictionary,
	player_signature: Dictionary,
	player_broadcasting: bool,
	traffic_config: Dictionary,
	observer_reads_beacons: bool = false,
	drone_contacts: Array = [],
	drone_observer: Dictionary = {}
) -> void:
	TrafficDetection.refresh_player_detection(
		self,
		observer_pos,
		observer_profile,
		player_signature,
		player_broadcasting,
		traffic_config,
		observer_reads_beacons,
		drone_contacts,
		drone_observer
	)


func get_cached_player_contact() -> Dictionary:
	return TrafficDetection.get_cached_player_contact(self)


func get_sensor_contact(
	observer_pos: Vector2,
	observer_profile: Dictionary,
	traffic_config: Dictionary,
	observer_reads_beacons: bool = false
) -> Dictionary:
	return TrafficDetection.get_sensor_contact(
		self,
		observer_pos,
		observer_profile,
		traffic_config,
		observer_reads_beacons
	)


func _engage_target_motion(
	player_pos: Vector2,
	player_vel: Vector2,
	player_facing: float,
	player_thrusting: bool,
	drone_contacts: Array
) -> Dictionary:
	if locked_target_id.begins_with("drone:"):
		for contact_variant in drone_contacts:
			if typeof(contact_variant) != TYPE_DICTIONARY:
				continue
			var contact: Dictionary = contact_variant
			if str(contact.get("id", "")) != locked_target_id:
				continue
			var drone_vel: Vector2 = contact.get("velocity", Vector2.ZERO)
			return {
				"target_pos": contact.get("position", locked_drone_lock_pos),
				"target_vel": drone_vel,
				"target_facing": float(contact.get("heading_rad", drone_vel.angle())),
				"target_thrusting": drone_vel.length_squared() > 25.0,
			}
	return {
		"target_pos": _combat_target_pos(player_pos),
		"target_vel": player_vel,
		"target_facing": player_facing,
		"target_thrusting": player_thrusting,
	}


func _combat_target_pos(player_pos: Vector2) -> Vector2:
	if locked_target_id.begins_with("drone:") and locked_drone_lock_pos.is_finite():
		return locked_drone_lock_pos
	if encounter_engagement == "peer" and encounter_lock_pos.is_finite():
		return encounter_lock_pos
	if locked_target_id == TargetLock.PLAYER_TARGET_ID or locked_target_id.is_empty():
		if has_player_contact:
			return player_pos
		if last_known_player_pos != Vector2.ZERO:
			return last_known_player_pos
	return player_pos


func _apply_npc_drone_combat_inputs(
	inputs: Dictionary,
	catalog: Catalog,
	player_pos: Vector2
) -> bool:
	if ai_state != AiState.ENGAGE or assembled_ship == null or owned_ship == null:
		return false
	if DroneRuntime.is_deployed(owned_ship):
		inputs["fire"] = false
		return false
	var drone_slot := ShipWeapons.first_combat_drone_weapon_slot(assembled_ship)
	if drone_slot.is_empty():
		return false
	var entry := _weapon_entry_for_slot(drone_slot)
	var module_def: ModuleDef = entry.get("data", null)
	if module_def == null or module_def.ammunition_type.is_empty():
		return false
	if owned_ship.get_ammo_count(module_def.ammunition_type) < 1:
		return false
	if weapons.cooldown_remaining(drone_slot) > 0.0:
		return false
	var aim_pos := _combat_target_pos(player_pos)
	if position.distance_to(aim_pos) > NPC_DRONE_LAUNCH_RANGE:
		return false
	weapons.select_slot(drone_slot)
	inputs["fire"] = true
	return true


func _append_npc_drone_weapon_orders(
	catalog: Catalog,
	delta: float,
	player_pos: Vector2,
	player_vel: Vector2,
	drone_contacts: Array
) -> void:
	if catalog == null or owned_ship == null or assembled_ship == null:
		return
	if not DroneRuntime.is_deployed(owned_ship):
		return
	var sensor_range := float(assembled_ship.sensor_profile.get("range", 0.0))
	var contacts := DroneRuntime.combat_contacts_for_npc(player_pos, player_vel, drone_contacts)
	var hostile_ids := DroneRuntime.hostile_ids_for_npc_actor(self)
	var context := DroneRuntime.build_context(
		position,
		motion.facing,
		sensor_range,
		locked_target_id,
		contacts,
		hostile_ids,
		motion.velocity,
		[player_pos],
		true
	)
	var max_speed := float(assembled_ship.capacities.get("max_speed", 400.0))
	if max_speed <= 0.0:
		max_speed = 400.0
	var tick_result := DroneRuntime.tick(
		catalog,
		assembled_ship,
		owned_ship,
		delta,
		context,
		max_speed
	)
	var drone_orders: Array = tick_result.get("orders", [])
	if not drone_orders.is_empty():
		pending_weapon_orders.append_array(drone_orders)
	var recalled_slot := str(tick_result.get("recalled_slot", ""))
	if not recalled_slot.is_empty():
		var bay_entry := _weapon_entry_for_slot(recalled_slot)
		var bay_def: ModuleDef = bay_entry.get("data", null)
		DroneRuntime.complete_recall(catalog, owned_ship)
		if bay_def != null:
			weapons.start_cooldown(recalled_slot, ShipWeapons.fire_cycle_seconds(bay_def))


func _weapon_entry_for_slot(slot: String) -> Dictionary:
	if assembled_ship == null or slot.is_empty():
		return {}
	for entry_variant in assembled_ship.modules_in_category("weapon"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("slot", "")) == slot:
			return entry
	return {}


func should_engage(traffic_config: Dictionary) -> bool:
	if not is_armed() or not has_ammo():
		return false
	var hull_ratio := hull_current / maxf(hull_max, 1.0)
	var maneuver := assembled_ship.chassis_maneuver()
	if maneuver == "high":
		return hull_ratio > float(traffic_config.get("engage_hull_threshold_flare", 0.4))
	return hull_ratio > float(traffic_config.get("engage_hull_threshold_pegasus", 0.5))


func _build_ai_inputs(
	delta: float,
	player_pos: Vector2,
	player_vel: Vector2,
	player_facing: float,
	player_thrusting: bool,
	anchors: Array,
	traffic_config: Dictionary,
	traffic_envelope: float,
	drone_contacts: Array = []
) -> Dictionary:
	_reset_ai_inputs()

	if sandbox_passive_foe and role == "combat_sandbox":
		return _ai_inputs

	match ai_state:
		AiState.ENGAGE:
			if combat_pilot == null:
				combat_pilot = CombatPilotScript.new()
			if _weapon_profile_dirty:
				_combat_weapon_profile = CombatPilotScript.build_weapon_profile(
					assembled_ship, owned_ship
				)
				_weapon_profile_dirty = false
			var max_speed := 100.0
			if assembled_ship != null and assembled_ship.stats != null:
				max_speed = assembled_ship.stats.max_speed
			var maneuver := "medium"
			if assembled_ship != null:
				maneuver = assembled_ship.chassis_maneuver()
			var target_motion := _engage_target_motion(
				player_pos, player_vel, player_facing, player_thrusting, drone_contacts
			)
			_copy_ai_inputs_from(combat_pilot.tick({
				"ship_pos": position,
				"facing": motion.facing,
				"ship_vel": motion.velocity,
				"target_pos": target_motion.get("target_pos", player_pos),
				"target_vel": target_motion.get("target_vel", player_vel),
				"target_facing": float(target_motion.get("target_facing", player_facing)),
				"target_thrusting": bool(target_motion.get("target_thrusting", player_thrusting)),
				"max_speed": max_speed,
				"maneuver": maneuver,
				"profile": _combat_weapon_profile,
			}))
		AiState.FLEE:
			if role == "bounty":
				_copy_ai_inputs_from(
					TrafficRouting.bounty_flee_inputs(self, player_pos, _bound_catalog)
				)
			else:
				flee_anchor_id = "habitat"
				var flee_target := TrafficRouting.find_anchor_position(anchors, flee_anchor_id)
				if flee_target.length_squared() < 1.0:
					flee_anchor_id = "jump_gate"
					flee_target = TrafficRouting.find_anchor_position(anchors, flee_anchor_id)
				var away := (position - _combat_target_pos(player_pos)).normalized()
				if away.length_squared() < 0.001:
					away = Vector2.from_angle(motion.facing)
				var flee_point := position + away * 800.0
				if flee_target.length_squared() > 1.0:
					flee_point = flee_target
				else:
					flee_anchor_id = ""
				_copy_ai_inputs_from(TrafficRouting.steer_toward(self, flee_point, true, true))
		AiState.DOCKING:
			_copy_ai_inputs_from(
				TrafficRouting.steer_toward(
					self, TrafficRouting.route_destination(self, anchors), true, false
				)
			)
		_:
			if (
				not hyperdrive_phase.is_empty()
				and _bound_catalog != null
				and not sector_id.is_empty()
			):
				var transit := NpcHyperdrive.transit_inputs(self, _bound_catalog, sector_id)
				if not transit.is_empty():
					_copy_ai_inputs_from(transit)
					if operating_state.fuel_empty:
						_ai_inputs["thrust"] = false
						_ai_inputs["boost"] = false
					return _ai_inputs
			if role == "bounty":
				_copy_ai_inputs_from(
					TrafficRouting.bounty_peaceful_inputs(self, delta, traffic_config)
				)
			elif not anchors.is_empty():
				_copy_ai_inputs_from(
					TrafficRouting.traffic_inputs(
						self, delta, anchors, traffic_config, traffic_envelope
					)
				)

	if operating_state.fuel_empty:
		_ai_inputs["thrust"] = false
		_ai_inputs["boost"] = false

	return _ai_inputs


func _can_fire_at(player_pos: Vector2) -> bool:
	if not is_armed() or not has_ammo():
		return false
	var to_player := player_pos - position
	if to_player.length_squared() < 1.0:
		return false
	var range_limit := 800.0
	for entry in assembled_ship.modules_in_category("weapon"):
		var module_def: ModuleDef = entry.get("data", null)
		if module_def != null:
			range_limit = maxf(range_limit, module_def.range if module_def.range > 0.0 else 800.0)
	if to_player.length() > range_limit:
		return false
	var angle_diff: float = absf(wrapf(to_player.angle() - motion.facing, -PI, PI))
	return angle_diff < 0.35


func try_bounty_acquire(
	player_pos: Vector2,
	player_signature: Dictionary,
	player_broadcasting: bool,
	traffic_config: Dictionary,
	observer_profile: Dictionary
) -> void:
	if role != "bounty" or ai_state != AiState.TRAFFIC:
		return
	if not _bounty_player_noticeable(
		player_pos,
		player_signature,
		player_broadcasting,
		traffic_config,
		observer_profile
	):
		return
	_bounty_commit_after_notice(traffic_config)


func take_pending_escape() -> Dictionary:
	if bounty_pending_escape.is_empty():
		return {}
	var out := {
		"route": bounty_pending_escape,
		"named_target": bounty_is_named_target,
		"actor_id": id,
	}
	bounty_pending_escape = ""
	bounty_remove_after_tick = true
	return out


func _bounty_commit_after_notice(traffic_config: Dictionary) -> void:
	if bounty_resolve == "fight":
		ai_state = AiState.ENGAGE
		if combat_attitude == CombatAttitude.FIGHT_TO_DEATH:
			engage_timer = 9999.0
		else:
			engage_timer = float(traffic_config.get("engage_timeout_seconds", 45.0))
		begin_combat_pilot()
	elif bounty_resolve == "flee":
		begin_bounty_flee(traffic_config)


func _bounty_player_noticeable(
	player_pos: Vector2,
	player_signature: Dictionary,
	player_broadcasting: bool,
	traffic_config: Dictionary,
	observer_profile: Dictionary
) -> bool:
	var visual_radius := float(traffic_config.get("visual_contact_radius", 250.0))
	var distance := position.distance_to(player_pos)
	if bounty_provoked or distance <= visual_radius:
		return true
	if bounty_posture == "oblivious":
		return false
	if bounty_posture == "stealthy" and distance > BountyBehavior.STEALTHY_COMMIT_RANGE:
		return false
	if assembled_ship == null:
		return false
	var npc_effectiveness := SensorSystem.sensor_effectiveness(assembled_ship, operating_state)
	var npc_profile := SensorSystem.tick_observer_profile(assembled_ship, npc_effectiveness)
	return SensorSystem.is_detected(
		distance,
		player_signature,
		player_broadcasting,
		npc_profile,
		visual_radius
	)


func _tick_bounty_escape(
	catalog: Catalog,
	_traffic_config: Dictionary,
	_delta: float,
	_sector_id_active: String
) -> void:
	if role != "bounty" or ai_state != AiState.FLEE or not bounty_pending_escape.is_empty():
		return
	var route := bounty_flee_route
	if route.is_empty():
		return
	match route:
		"beacon":
			if bounty_entry_beacon.length_squared() > 1.0 and position.distance_to(bounty_entry_beacon) <= 320.0:
				bounty_pending_escape = route
		"hyperdrive":
			pass


func _handle_combat_timeout(delta: float, player_pos: Vector2, _traffic_config: Dictionary) -> void:
	if role == "bounty" and combat_attitude == CombatAttitude.FIGHT_TO_DEATH:
		return
	if combat_attitude == CombatAttitude.FIGHT_TO_DEATH:
		return
	if ai_state == AiState.ENGAGE:
		engage_timer -= delta
		if engage_timer <= 0.0 or position.distance_to(player_pos) > 2200.0:
			ai_state = AiState.TRAFFIC
			_resume_celebrity_hyperdrive_loiter(_traffic_config)
	elif ai_state == AiState.FLEE:
		flee_timer -= delta
		if role == "bounty":
			if bounty_flee_route == "stand" and flee_timer <= 0.0:
				ai_state = AiState.ENGAGE
				combat_attitude = CombatAttitude.FIGHT_TO_DEATH
				engage_timer = 9999.0
				begin_combat_pilot()
			return
		if flee_timer <= 0.0 or position.distance_to(player_pos) > 2200.0:
			ai_state = AiState.TRAFFIC
			flee_anchor_id = ""
			_resume_celebrity_hyperdrive_loiter(_traffic_config)


func _resume_celebrity_hyperdrive_loiter(traffic_config: Dictionary) -> void:
	if ai_state != AiState.TRAFFIC or celebrity_pilot_id.is_empty():
		return
	if hyperdrive_celebrity_loiter >= 0.0 or not hyperdrive_phase.is_empty():
		return
	if not NpcHyperdrive.has_fitted(assembled_ship):
		return
	hyperdrive_celebrity_loiter = NpcHyperdrive.celebrity_loiter_seconds(traffic_config)


func _segment_intersects_circle(
	from_pos: Vector2, to_pos: Vector2, center: Vector2, radius: float
) -> bool:
	return TrafficRouting.segment_intersects_circle(from_pos, to_pos, center, radius)


func _check_fuel_exhaustion() -> void:
	if not operating_state.fuel_empty:
		return
	if ai_state == AiState.ENGAGE or ai_state == AiState.FLEE:
		return
	request_cycle({"reason": "fuel_empty"})


func _reset_ai_inputs() -> void:
	_ai_inputs["thrust"] = false
	_ai_inputs["reverse"] = false
	_ai_inputs["rotate_left"] = false
	_ai_inputs["rotate_right"] = false
	_ai_inputs["boost"] = false
	_ai_inputs["in_flight"] = true
	_ai_inputs["fire"] = false


func _copy_ai_inputs_from(source: Dictionary) -> void:
	_ai_inputs["thrust"] = bool(source.get("thrust", false))
	_ai_inputs["reverse"] = bool(source.get("reverse", false))
	_ai_inputs["rotate_left"] = bool(source.get("rotate_left", false))
	_ai_inputs["rotate_right"] = bool(source.get("rotate_right", false))
	_ai_inputs["boost"] = bool(source.get("boost", false))
	_ai_inputs["in_flight"] = bool(source.get("in_flight", true))
	_ai_inputs["fire"] = bool(source.get("fire", false))


func _clamp_velocity(velocity: Vector2, cap: float) -> Vector2:
	var speed := velocity.length()
	if speed <= cap or speed < 0.001:
		return velocity
	return velocity.normalized() * cap

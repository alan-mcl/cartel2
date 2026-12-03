class_name NpcHyperdrive
extends RefCounted

const TrafficActorScript := preload("res://scripts/gameplay/traffic_actor.gd")

const SPOOL_SECONDS := 2.0
const SPOOL_MARGIN := 140.0


static func has_fitted(assembled: AssembledShip) -> bool:
	return Hyperdrive.fitted_module(assembled) != null


static func min_spool_distance(catalog: Catalog, sector_id: String) -> float:
	return Hyperdrive.min_spool_distance(catalog, sector_id)


static func ready_to_spool(
	catalog: Catalog,
	sector_id: String,
	assembled: AssembledShip,
	owned: OwnedShip,
	position: Vector2,
	thrusting: bool,
	boosting: bool,
	allow_volatile: bool = false
) -> bool:
	if catalog == null or assembled == null or owned == null:
		return false
	if not has_fitted(assembled):
		return false
	if sector_id.is_empty():
		return false
	if not allow_volatile and VolatileTranslation.is_volatile_sector_id(sector_id):
		return false
	var min_dist := min_spool_distance(catalog, sector_id)
	if position.length() < min_dist:
		return false

	var inputs := {
		"thrust": thrusting,
		"boost": boosting,
		"in_flight": true,
		"fire": false,
		"active_weapon_slot": "",
		"hyperdrive_spool": true,
	}
	var state := ShipOperations.tick(catalog, assembled, owned, 0.0, inputs, 1)
	var hd_requested := float(state.power_requested_by_category.get("hyperdrive", 0.0))
	var hd_allocated := float(state.power_allocated_by_category.get("hyperdrive", 0.0))
	if hd_requested > 0.0 and hd_allocated + 0.001 < hd_requested:
		return false
	if state.compute_demand > state.compute_capacity + 0.001:
		return false
	return true


static func outward_target(position: Vector2, catalog: Catalog, sector_id: String) -> Vector2:
	var min_dist := min_spool_distance(catalog, sector_id) + SPOOL_MARGIN
	var outward := position.normalized()
	if outward.length_squared() < 0.001:
		outward = Vector2.RIGHT
	return outward * maxf(min_dist, position.length() + 400.0)


static func steer_outward(actor, catalog: Catalog, sector_id: String) -> Dictionary:
	var goal := outward_target(actor.position, catalog, sector_id)
	return TrafficRouting.steer_toward(actor, goal, true, true)


static func steer_idle_hold(_actor) -> Dictionary:
	return {
		"thrust": false,
		"reverse": false,
		"rotate_left": false,
		"rotate_right": false,
		"boost": false,
		"fire": false,
	}


static func arrival_chance(traffic_config: Dictionary) -> float:
	return float(traffic_config.get("hyperdrive_loiter_arrival_chance", 0.35))


static func exit_rate_per_minute(traffic_config: Dictionary) -> float:
	return float(traffic_config.get("hyperdrive_loiter_exit_per_minute", 0.15))


static func celebrity_loiter_seconds(traffic_config: Dictionary) -> float:
	return float(traffic_config.get("hyperdrive_celebrity_loiter_seconds", 60.0))


static func should_loiter_arrival(
	actor,
	traffic_config: Dictionary,
	rng: RandomNumberGenerator,
	force: bool = false
) -> bool:
	if actor == null or str(actor.role) != "loiter":
		return false
	if not str(actor.celebrity_pilot_id).is_empty():
		return true
	if not has_fitted(actor.assembled_ship):
		return false
	if force:
		return true
	return rng.randf() < arrival_chance(traffic_config)


static func apply_arrival_placement(
	actor,
	catalog: Catalog,
	sector_id: String,
	anchors: Array,
	rng: RandomNumberGenerator
) -> void:
	if actor == null or catalog == null:
		return
	var min_dist := min_spool_distance(catalog, sector_id) + rng.randf_range(200.0, 720.0)
	var inward := TrafficRouting.find_anchor_position(anchors, "jump_gate")
	if inward.length_squared() < 1.0:
		inward = TrafficRouting.find_anchor_position(anchors, "habitat")
	var angle := rng.randf() * TAU
	if inward.length_squared() > 1.0:
		angle = (-inward).angle() + rng.randf_range(-0.35, 0.35)
	var pos := Vector2.from_angle(angle) * min_dist
	var face := inward if inward.length_squared() > 1.0 else -pos
	TrafficRouting.apply_mid_route_pose(
		actor, pos, face, TrafficSpawn.LAUNCH_SPEED * 0.35
	)
	actor.loiter_center = inward if inward.length_squared() > 1.0 else pos * 0.35
	actor.hyperdrive_phase = "arrival"
	actor.hyperdrive_visual_hidden = true
	actor.hyperdrive_celebrity_loiter = 0.0


static func _abort_loiter_transit_in_combat(actor) -> void:
	if actor == null or str(actor.role) != "loiter":
		return
	if (
		actor.ai_state != TrafficActorScript.STATE_ENGAGE
		and actor.ai_state != TrafficActorScript.STATE_FLEE
	):
		return
	var phase := str(actor.hyperdrive_phase)
	if phase == "outbound" or phase == "spool":
		actor.hyperdrive_phase = ""
		actor.hyperdrive_spool_remaining = 0.0
		if not str(actor.celebrity_pilot_id).is_empty():
			actor.hyperdrive_celebrity_loiter = -1.0


static func tick_loiter_exits(
	actor,
	_catalog: Catalog,
	traffic_config: Dictionary,
	delta: float,
	_sector_id: String
) -> void:
	if actor == null or str(actor.role) != "loiter":
		return
	_abort_loiter_transit_in_combat(actor)
	if not has_fitted(actor.assembled_ship):
		return
	if not str(actor.hyperdrive_phase).is_empty():
		return
	if (
		actor.ai_state == TrafficActorScript.STATE_ENGAGE
		or actor.ai_state == TrafficActorScript.STATE_FLEE
	):
		return

	var pilot_id := str(actor.celebrity_pilot_id).strip_edges()
	if not pilot_id.is_empty():
		if actor.hyperdrive_celebrity_loiter < 0.0:
			return
		if actor.hyperdrive_celebrity_loiter <= 0.0:
			actor.hyperdrive_celebrity_loiter = celebrity_loiter_seconds(traffic_config)
		actor.hyperdrive_celebrity_loiter -= delta
		if actor.hyperdrive_celebrity_loiter <= 0.0:
			begin_exit(actor)
		return

	var rate := exit_rate_per_minute(traffic_config)
	if rate <= 0.0 or delta <= 0.0:
		return
	if randf() < rate * (delta / 60.0):
		begin_exit(actor)


static func begin_exit(actor) -> void:
	if actor == null or not has_fitted(actor.assembled_ship):
		return
	if not str(actor.hyperdrive_phase).is_empty():
		return
	actor.hyperdrive_phase = "outbound"


static func tick_transit(
	actor,
	catalog: Catalog,
	sector_id: String,
	delta: float,
	allow_volatile: bool = false
) -> void:
	if actor == null or catalog == null:
		return
	_abort_loiter_transit_in_combat(actor)
	var phase := str(actor.hyperdrive_phase)
	if phase.is_empty():
		return
	if phase == "arrival" or phase == "exit":
		return

	match phase:
		"outbound":
			if ready_to_spool(
				catalog,
				sector_id,
				actor.assembled_ship,
				actor.owned_ship,
				actor.position,
				actor.motion.is_thrusting(),
				false,
				allow_volatile
			):
				actor.hyperdrive_phase = "spool"
				actor.hyperdrive_spool_remaining = SPOOL_SECONDS
				actor.motion.velocity = Vector2.ZERO
		"spool":
			actor.motion.velocity = actor.motion.velocity.lerp(Vector2.ZERO, minf(1.0, delta * 4.0))
			if not ready_to_spool(
				catalog,
				sector_id,
				actor.assembled_ship,
				actor.owned_ship,
				actor.position,
				false,
				false,
				allow_volatile
			):
				actor.hyperdrive_phase = "outbound"
				actor.hyperdrive_spool_remaining = 0.0
				return
			actor.hyperdrive_spool_remaining -= delta
			if actor.hyperdrive_spool_remaining <= 0.0:
				if str(actor.role) == "bounty" and actor.bounty_flee_route == "hyperdrive":
					actor.bounty_pending_escape = "hyperdrive"
					actor.hyperdrive_phase = ""
					actor.hyperdrive_spool_remaining = 0.0
				else:
					actor.hyperdrive_phase = "exit"
					actor.hyperdrive_visual_hidden = true


static func transit_inputs(
	actor,
	catalog: Catalog,
	sector_id: String,
	_allow_volatile: bool = false
) -> Dictionary:
	var phase := str(actor.hyperdrive_phase)
	match phase:
		"outbound":
			return steer_outward(actor, catalog, sector_id)
		"spool":
			return steer_idle_hold(actor)
		_:
			return {}

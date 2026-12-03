extends RefCounted
class_name TrafficDirector

const TrafficActorScript := preload("res://scripts/gameplay/traffic_actor.gd")
const TRIP_ROLES := ["transit", "shuttle", "dock_cycle"]
const SIM_SLOT_ASSIGN_INTERVAL := 8

var actors: Array = []
var _catalog: Catalog
var _traffic_config: Dictionary = {}
var _sector_id: String = ""
var _traffic_envelope: float = 6750.0
var _target_fleet_size: int = 0
var _destroyed_timers: Dictionary = {}
var _pending_celebrity_deaths: Array = []
var _rng := RandomNumberGenerator.new()
var _sim_slot_pool: Array = []
var _sim_slot_assign_counter: int = 0
var _lone_actor_mode: bool = false


func setup(
	catalog: Catalog,
	sector_id: String,
	traffic_envelope: float,
	player_pos: Vector2,
	world_query: SectorTrafficQuery
) -> void:
	clear()
	_lone_actor_mode = false
	_catalog = catalog
	_traffic_config = catalog.get_traffic_config()
	_sector_id = sector_id
	_traffic_envelope = traffic_envelope
	_rng.randomize()

	var counts := _population_counts(catalog.get_sector_def(sector_id))
	_target_fleet_size = counts.near + counts.far
	_spawn_initial_fleet(_target_fleet_size, player_pos, world_query)
	_assign_sim_slots(player_pos)
	_sim_slot_assign_counter = 0


func take_pending_celebrity_deaths() -> Array:
	var out: Array = _pending_celebrity_deaths.duplicate()
	_pending_celebrity_deaths.clear()
	return out


func clear() -> void:
	actors.clear()
	_destroyed_timers.clear()
	_pending_celebrity_deaths.clear()
	_sim_slot_pool.clear()
	_sim_slot_assign_counter = 0
	_target_fleet_size = 0
	_lone_actor_mode = false


func setup_lone_bounty_actor(
	catalog: Catalog,
	sector_id: String,
	traffic_envelope: float,
	player_pos: Vector2,
	actor
) -> void:
	var roster: Array = []
	if actor != null:
		roster.append(actor)
	setup_scripted_volatile_roster(catalog, sector_id, traffic_envelope, player_pos, roster)


func append_encounter_actors(extra: Array) -> void:
	if extra.is_empty():
		return
	for actor_variant in extra:
		if typeof(actor_variant) != TYPE_OBJECT:
			continue
		var actor = actor_variant
		actor.encounter_pinned = true
		actor.has_sim_slot = true
		actor.near_lod = true
		actors.append(actor)


func setup_scripted_volatile_roster(
	catalog: Catalog,
	sector_id: String,
	traffic_envelope: float,
	_player_pos: Vector2,
	roster: Array
) -> void:
	clear()
	_lone_actor_mode = true
	_catalog = catalog
	_traffic_config = catalog.get_traffic_config()
	_sector_id = sector_id
	_traffic_envelope = traffic_envelope
	_target_fleet_size = roster.size()
	for actor_variant in roster:
		if typeof(actor_variant) != TYPE_OBJECT:
			continue
		var actor = actor_variant
		actors.append(actor)
		actor.has_sim_slot = true
		actor.near_lod = true
	_sim_slot_assign_counter = 0


func tick(
	delta: float,
	player_pos: Vector2,
	world_query: SectorTrafficQuery,
	physics_frame: int,
	player_vel: Vector2 = Vector2.ZERO,
	player_facing: float = 0.0,
	player_thrusting: bool = false,
	player_assembled: AssembledShip = null,
	player_operating: ShipOperatingState = null,
	player_broadcasting: bool = false,
	world: WorldPresence = null,
	player_owned: OwnedShip = null
) -> void:
	if _catalog == null:
		return

	var drone_contacts: Array = []
	DroneRuntime.append_deployed_contacts(drone_contacts, _catalog, player_owned, actors)

	var anchors := world_query.anchors if world_query != null else []
	var cycle_queue: Array = []
	var visual_radius := float(_traffic_config.get("visual_contact_radius", 250.0))
	var player_effectiveness := SensorSystem.sensor_effectiveness(player_assembled, player_operating)
	var player_active_sensors := true
	if player_operating != null:
		player_active_sensors = bool(player_operating.active_systems.get("active_sensors", true))
	var player_profile := SensorSystem.sensor_profile(
		player_assembled,
		player_operating,
		player_active_sensors
	)
	var player_signature := SensorSystem.live_signature(player_assembled, player_operating)
	var player_reads_beacons := false
	if player_assembled != null:
		if player_operating != null and player_operating.live_slots_resolved:
			player_reads_beacons = player_assembled.has_capability(
				"sensor_read_beacons", player_operating.live_slots, true
			)
		else:
			player_reads_beacons = player_assembled.has_capability(
				"sensor_read_beacons",
				player_owned.unpowered_slots if player_owned != null else {}
			)
	var sensor_envelope_dead := (
		not bool(player_profile.get("has_local_sensor", false))
		or float(player_profile.get("range", 0.0)) <= 0.0
	)
	var drone_observer := DroneRuntime.player_sensor_drone_observer(
		_catalog,
		player_owned,
		player_effectiveness,
		player_active_sensors
	)

	_sim_slot_assign_counter += 1
	if _sim_slot_assign_counter >= SIM_SLOT_ASSIGN_INTERVAL:
		_sim_slot_assign_counter = 0
		_assign_sim_slots(player_pos)

	for actor_variant in actors:
		if typeof(actor_variant) != TYPE_OBJECT:
			continue
		var actor = actor_variant
		_refresh_encounter_peer_lock(actor)

		if actor.ai_state == TrafficActorScript.STATE_DESTROYED:
			if _handle_destroyed(actor, delta, player_pos, anchors, world_query):
				continue
			else:
				continue

		if actor.should_refresh_detection(physics_frame, player_pos, visual_radius):
			actor.refresh_player_detection(
				player_pos,
				player_profile,
				player_signature,
				player_broadcasting,
				_traffic_config,
				player_reads_beacons,
				drone_contacts,
				drone_observer
			)
		elif sensor_envelope_dead and actor.player_detected:
			## Drop non-visual contacts the same frame the observer envelope collapses;
			## do not wait for the detection stagger.
			if actor.position.distance_squared_to(player_pos) > visual_radius * visual_radius:
				actor.player_detected = false
				actor._cached_player_contact.clear()
			else:
				_touch_stale_detection(actor)
		else:
			_touch_stale_detection(actor)

		if actor.role == "bounty":
			actor.try_bounty_acquire(
				player_pos,
				player_signature,
				player_broadcasting,
				_traffic_config,
				player_profile
			)

		actor.near_lod = actor.has_sim_slot

		actor.tick(
			_catalog,
			_traffic_config,
			delta,
			player_pos,
			anchors,
			_traffic_envelope,
			world_query,
			player_vel,
			player_facing,
			player_thrusting,
			world,
			drone_contacts
		)

		if actor.ai_state == TrafficActorScript.STATE_DESTROYED:
			_begin_destroyed_timer(actor)
		elif actor.cycle_pending:
			cycle_queue.append({
				"actor": actor,
				"hint": actor.cycle_spawn_hint.duplicate(),
			})

	for entry_variant in cycle_queue:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		_retire_and_replace(entry.get("actor"), entry.get("hint", {}), player_pos, anchors, world_query)

	_maintain_fleet_size(player_pos, anchors, world_query)


func get_traffic_contacts() -> Array:
	var contacts: Array = []
	for actor_variant in actors:
		if typeof(actor_variant) != TYPE_OBJECT:
			continue
		var actor = actor_variant
		if not actor.is_active():
			continue
		var contact: Dictionary = actor.get_cached_player_contact()
		if not contact.is_empty():
			contacts.append(contact)
	return contacts


func _touch_stale_detection(actor) -> void:
	if actor.player_detected:
		actor.get_cached_player_contact()


func _population_counts(sector: SectorDef) -> Dictionary:
	var pop := 15.0
	if sector != null and sector.has_source_key("population_billions"):
		pop = sector.population_billions
	var pop_min := float(_traffic_config.get("population_min_billions", 0.25))
	var pop_busy := float(_traffic_config.get("population_busy_billions", 3.0))
	var pop_max := float(_traffic_config.get("population_max_billions", 60.0))
	if pop_busy < pop_min:
		pop_busy = pop_min
	pop = clampf(pop, pop_min, pop_max)

	var near_min := int(_traffic_config.get("near_count_min", 12))
	var near_max := int(_traffic_config.get("near_count_max", 22))
	var far_min := int(_traffic_config.get("far_count_min", 4))
	var far_max := int(_traffic_config.get("far_count_max", 58))
	var sparse_near := int(_traffic_config.get("sparse_near_count", 2))
	var sparse_far := int(_traffic_config.get("sparse_far_count", 1))

	# Below the old 3-billion floor, scale down toward a sparse works-station count.
	# At and above that floor the inhabited curve is unchanged.
	if pop <= pop_busy:
		var t_sparse := 0.0
		if pop_busy > pop_min:
			t_sparse = log(pop / pop_min) / log(pop_busy / pop_min)
		return {
			"near": int(round(lerpf(float(sparse_near), float(near_min), t_sparse))),
			"far": int(round(lerpf(float(sparse_far), float(far_min), t_sparse))),
		}

	var t := 0.0
	if pop_max > pop_busy:
		t = log(pop / pop_busy) / log(pop_max / pop_busy)
	return {
		"near": int(round(lerpf(float(near_min), float(near_max), t))),
		"far": int(round(lerpf(float(far_min), float(far_max), t))),
	}


func _spawn_initial_fleet(total: int, player_pos: Vector2, world_query: SectorTrafficQuery) -> void:
	var anchors := world_query.anchors if world_query != null else []
	for i in range(total):
		var role := _pick_role()
		var template := TrafficActorScript.pick_template_for_role(_traffic_config, role)
		var trip := _pick_trip_for_role(role, anchors)
		var spawn_pose := _pick_initial_spawn_pose(role, player_pos, world_query, anchors, trip)
		var actor := TrafficActorScript.create(
			_catalog,
			_traffic_config,
			role,
			template,
			spawn_pose.position,
			spawn_pose.facing,
			_sector_id
		)
		_configure_actor_route(actor, role, anchors, trip)
		_apply_initial_arrival_placement(actor, role, anchors, player_pos, trip, spawn_pose)
		actors.append(actor)


func _spawn_replacement(hint: Dictionary, player_pos: Vector2, anchors: Array, world_query: SectorTrafficQuery):
	var role := _pick_role()
	var template := TrafficActorScript.pick_template_for_role(_traffic_config, role)
	var trip := _pick_trip_for_role(role, anchors)
	var spawn_pose := _pick_cycle_spawn_pose(hint, player_pos, anchors, world_query, role, trip)
	var actor := TrafficActorScript.create(
		_catalog,
		_traffic_config,
		role,
		template,
		spawn_pose.position,
		spawn_pose.facing,
		_sector_id
	)
	_configure_actor_route(actor, role, anchors, trip)
	if role == "loiter":
		if NpcHyperdrive.should_loiter_arrival(actor, _traffic_config, _rng):
			NpcHyperdrive.apply_arrival_placement(actor, _catalog, _sector_id, anchors, _rng)
		else:
			actor.loiter_center = spawn_pose.position
	actors.append(actor)
	return actor


func _assign_sim_slots(player_pos: Vector2) -> void:
	var sim_max := int(_traffic_config.get("sim_slot_max", 20))
	var hysteresis := float(_traffic_config.get("sim_slot_hysteresis", 200.0))
	_sim_slot_pool.clear()

	for actor_variant in actors:
		if typeof(actor_variant) != TYPE_OBJECT:
			continue
		var actor = actor_variant
		if not actor.is_active():
			actor.has_sim_slot = false
			continue

		var dist: float = actor.position.distance_to(player_pos)
		if actor.has_sim_slot:
			dist = maxf(0.0, dist - hysteresis)

		var priority := 0
		if actor.ai_state == TrafficActorScript.STATE_ENGAGE or actor.ai_state == TrafficActorScript.STATE_FLEE:
			priority = 1

		_sim_slot_pool.append({
			"actor": actor,
			"dist": dist,
			"priority": priority,
			"had_slot": actor.has_sim_slot,
		})

	for entry_variant in _sim_slot_pool:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var actor = entry.get("actor")
		if actor != null:
			actor.has_sim_slot = false

	_sim_slot_pool.sort_custom(_compare_sim_slot_candidates)

	var assigned := 0
	for entry_variant in _sim_slot_pool:
		if assigned >= sim_max:
			break
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var actor = entry.get("actor")
		if actor == null:
			continue
		var had_slot: bool = bool(entry.get("had_slot", false))
		if not had_slot:
			actor.mark_systems_catchup()
		actor.has_sim_slot = true
		assigned += 1


static func _compare_sim_slot_candidates(a: Dictionary, b: Dictionary) -> bool:
	var priority_a := int(a.get("priority", 0))
	var priority_b := int(b.get("priority", 0))
	if priority_a != priority_b:
		return priority_a > priority_b
	return float(a.get("dist", 0.0)) < float(b.get("dist", 0.0))


func _configure_actor_route(actor, role: String, anchors: Array, trip: Dictionary) -> void:
	if role in TRIP_ROLES and not trip.is_empty():
		actor.assign_waypoint_trip(str(trip.get("from", "")), str(trip.get("to", "")))
	else:
		actor.init_route_from_anchors(anchors, _traffic_config)


func _apply_initial_arrival_placement(
	actor,
	role: String,
	anchors: Array,
	player_pos: Vector2,
	trip: Dictionary,
	fallback_pose: Dictionary
) -> void:
	if role in TRIP_ROLES and not trip.is_empty():
		if not actor.try_place_mid_route_arrival(anchors, _traffic_config, player_pos):
			actor.sync_position(fallback_pose.get("position", Vector2.ZERO))
			actor.motion.facing = float(fallback_pose.get("facing", 0.0))
			actor.motion.velocity = Vector2.from_angle(actor.motion.facing) * TrafficActorScript.LAUNCH_SPEED
		return

	if role == "loiter":
		if NpcHyperdrive.should_loiter_arrival(actor, _traffic_config, _rng):
			NpcHyperdrive.apply_arrival_placement(actor, _catalog, _sector_id, anchors, _rng)
		else:
			var anchor_id := TrafficActorScript.pick_weighted_gate_orbital(anchors, _traffic_config)
			actor.place_local_scatter(anchors, _traffic_config, anchor_id, "jump_gate")
		return
	if role == "runabout":
		var anchor_id := TrafficActorScript.pick_weighted_gate_orbital(anchors, _traffic_config)
		actor.place_local_scatter(anchors, _traffic_config, anchor_id, "habitat")
		return

	actor.sync_position(fallback_pose.get("position", Vector2.ZERO))
	actor.motion.facing = float(fallback_pose.get("facing", 0.0))
	actor.motion.velocity = Vector2.from_angle(actor.motion.facing) * TrafficActorScript.LAUNCH_SPEED


func _pick_trip_for_role(role: String, anchors: Array) -> Dictionary:
	if role in TRIP_ROLES:
		return TrafficActorScript.pick_waypoint_trip(anchors, _traffic_config)
	return {}


func _begin_destroyed_timer(actor) -> void:
	if actor == null or _destroyed_timers.has(actor.id):
		return
	_destroyed_timers[actor.id] = float(_traffic_config.get("destroyed_respawn_seconds", 8.0))
	var pilot_id := str(actor.celebrity_pilot_id).strip_edges()
	if pilot_id.is_empty() or _pending_celebrity_deaths.has(pilot_id):
		return
	_pending_celebrity_deaths.append(pilot_id)


func _retire_and_replace(
	actor,
	hint: Dictionary,
	player_pos: Vector2,
	anchors: Array,
	world_query: SectorTrafficQuery
) -> void:
	if actor == null:
		return
	var index := actors.find(actor)
	if index >= 0:
		actors.remove_at(index)
	_destroyed_timers.erase(actor.id)
	if actor.encounter_pinned or _lone_actor_mode:
		return
	_spawn_replacement(hint, player_pos, anchors, world_query)


func _maintain_fleet_size(player_pos: Vector2, anchors: Array, world_query: SectorTrafficQuery) -> void:
	if _lone_actor_mode:
		return
	var ambient_count := 0
	for actor_variant in actors:
		if typeof(actor_variant) != TYPE_OBJECT:
			continue
		var actor = actor_variant
		if not actor.encounter_pinned:
			ambient_count += 1
	while ambient_count < _target_fleet_size:
		_spawn_replacement({}, player_pos, anchors, world_query)
		ambient_count += 1


func _handle_destroyed(
	actor,
	delta: float,
	player_pos: Vector2,
	anchors: Array,
	world_query: SectorTrafficQuery
) -> bool:
	if not _destroyed_timers.has(actor.id):
		_begin_destroyed_timer(actor)
		return true

	_destroyed_timers[actor.id] = float(_destroyed_timers[actor.id]) - delta
	if float(_destroyed_timers[actor.id]) > 0.0:
		return true

	if actor.encounter_pinned:
		var pinned_index := actors.find(actor)
		if pinned_index >= 0:
			actors.remove_at(pinned_index)
		_destroyed_timers.erase(actor.id)
		return true
	if _lone_actor_mode:
		var index := actors.find(actor)
		if index >= 0:
			actors.remove_at(index)
		_destroyed_timers.erase(actor.id)
		return true
	_retire_and_replace(actor, {"reason": "destroyed"}, player_pos, anchors, world_query)
	return true


func _refresh_encounter_peer_lock(actor) -> void:
	if str(actor.encounter_engagement) != "peer":
		return
	var peer_id := str(actor.locked_target_id).strip_edges()
	if peer_id.is_empty():
		return
	for other_variant in actors:
		if typeof(other_variant) != TYPE_OBJECT:
			continue
		var other = other_variant
		if str(other.id) == peer_id:
			actor.encounter_lock_pos = other.position
			return


func _pick_role() -> String:
	var overrides: Variant = _traffic_config.get("sector_overrides", {})
	var sector_override: Variant = overrides.get(_sector_id, {})
	var weights: Variant = sector_override.get("role_weights", _traffic_config.get("role_weights_default", {}))
	if typeof(weights) != TYPE_DICTIONARY or weights.is_empty():
		return "transit"

	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])
	if total <= 0.0:
		return "transit"

	var roll := _rng.randf() * total
	var cumulative := 0.0
	for key in weights.keys():
		cumulative += float(weights[key])
		if roll <= cumulative:
			return str(key)
	return str(weights.keys()[0])


func _pick_spawn_position(player_pos: Vector2) -> Vector2:
	var min_dist := float(_traffic_config.get("spawn_min_distance_player", 400.0))
	for attempt in range(24):
		var angle := _rng.randf() * TAU
		var radius := _rng.randf_range(_traffic_envelope * 0.15, _traffic_envelope * 0.92)
		var pos := Vector2(cos(angle), sin(angle)) * radius
		if pos.distance_to(player_pos) >= min_dist:
			return pos
	return Vector2.from_angle(_rng.randf() * TAU) * _traffic_envelope * 0.5


func _pick_initial_spawn_pose(
	role: String,
	player_pos: Vector2,
	world_query: SectorTrafficQuery,
	anchors: Array,
	trip: Dictionary
) -> Dictionary:
	if role in TRIP_ROLES and not trip.is_empty():
		return _spawn_pose_at_waypoint(
			str(trip.get("from", "")),
			anchors,
			world_query,
			str(trip.get("to", ""))
		)
	if role in ["loiter", "runabout"]:
		var waypoint_id := TrafficActorScript.pick_weighted_gate_orbital(anchors, _traffic_config)
		var face_toward := "jump_gate" if role == "loiter" else "habitat"
		return _spawn_pose_at_waypoint(waypoint_id, anchors, world_query, face_toward)
	var pos := _pick_spawn_position(player_pos)
	return {"position": pos, "facing": _rng.randf_range(-PI, PI)}


func _pick_cycle_spawn_pose(
	hint: Dictionary,
	player_pos: Vector2,
	anchors: Array,
	world_query: SectorTrafficQuery,
	role: String,
	trip: Dictionary
) -> Dictionary:
	var reason := str(hint.get("reason", ""))

	if role in TRIP_ROLES and not trip.is_empty():
		return _spawn_pose_at_waypoint(
			str(trip.get("from", "")),
			anchors,
			world_query,
			str(trip.get("to", ""))
		)

	if reason == "destroyed" or reason == "out_of_bounds" or reason == "fuel_empty":
		var waypoint_id := TrafficActorScript.pick_weighted_waypoint(anchors, _traffic_config, "")
		return _spawn_pose_at_waypoint(waypoint_id, anchors, world_query, "habitat")

	if role in ["loiter", "runabout"]:
		var waypoint_id := TrafficActorScript.pick_weighted_waypoint(anchors, _traffic_config, "")
		var face_toward := "jump_gate" if role == "loiter" else "habitat"
		return _spawn_pose_at_waypoint(waypoint_id, anchors, world_query, face_toward)

	var pos := _pick_spawn_position(player_pos)
	return {"position": pos, "facing": _rng.randf_range(-PI, PI)}


func _spawn_pose_at_waypoint(
	waypoint_id: String,
	anchors: Array,
	world_query: SectorTrafficQuery,
	face_toward_id: String = ""
) -> Dictionary:
	if waypoint_id.is_empty():
		var pos := _pick_spawn_position(Vector2.ZERO)
		return {"position": pos, "facing": _rng.randf_range(-PI, PI)}

	match waypoint_id:
		"habitat":
			if world_query != null:
				return _spawn_pose_at_habitat(
					world_query,
					anchors,
					face_toward_id if not face_toward_id.is_empty() else "jump_gate"
				)
		"jump_gate":
			if world_query != null:
				return _spawn_pose_at_gate(
					world_query,
					anchors,
					face_toward_id if not face_toward_id.is_empty() else "habitat"
				)
		_:
			if _is_orbital_id(waypoint_id, anchors):
				return _spawn_pose_at_orbital(waypoint_id, anchors, face_toward_id)

	var pos := _pick_spawn_position(Vector2.ZERO)
	return {"position": pos, "facing": _rng.randf_range(-PI, PI)}


func _spawn_pose_at_habitat(world_query: SectorTrafficQuery, anchors: Array, face_toward_id: String = "jump_gate") -> Dictionary:
	var launch_pos := world_query.habitat_launch if world_query != null else Vector2.ZERO
	var face_pos := _find_anchor_position(anchors, face_toward_id)
	var facing := (face_pos - launch_pos).angle() if face_pos.length_squared() > 1.0 else _rng.randf_range(-PI, PI)
	return {"position": launch_pos, "facing": facing}


func _spawn_pose_at_gate(world_query: SectorTrafficQuery, anchors: Array, face_toward_id: String = "habitat") -> Dictionary:
	var spawn_pos := world_query.gate_approach if world_query != null else Vector2.ZERO
	var face_pos := _find_anchor_position(anchors, face_toward_id)
	var facing := (face_pos - spawn_pos).angle() if face_pos.length_squared() > 1.0 else _rng.randf_range(-PI, PI)
	return {"position": spawn_pos, "facing": facing}


func _spawn_pose_at_orbital(orbital_id: String, anchors: Array, face_toward_id: String = "") -> Dictionary:
	var orbital_pos := _find_anchor_position(anchors, orbital_id)
	if orbital_pos.length_squared() < 1.0:
		var pos := _pick_spawn_position(Vector2.ZERO)
		return {"position": pos, "facing": _rng.randf_range(-PI, PI)}
	var inward := (Vector2.ZERO - orbital_pos).normalized()
	if inward.length_squared() < 0.001:
		inward = Vector2.UP
	var spawn_pos := orbital_pos + inward * 220.0
	var face_pos := _find_anchor_position(anchors, face_toward_id) if not face_toward_id.is_empty() else _find_anchor_position(anchors, "habitat")
	var facing := (face_pos - spawn_pos).angle() if face_pos.length_squared() > 1.0 else inward.angle()
	return {"position": spawn_pos, "facing": facing}


func _find_anchor_position(anchors: Array, anchor_id: String) -> Vector2:
	for entry_variant in anchors:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("id", "")) == anchor_id:
			return entry.get("position", Vector2.ZERO)
	return Vector2.ZERO


func _is_orbital_id(anchor_id: String, anchors: Array) -> bool:
	for entry_variant in anchors:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("id", "")) == anchor_id and str(entry.get("kind", "")) == "orbital":
			return true
	return false

class_name TargetLock
extends RefCounted

const CAPABILITY_ID := "basic_target_lock"
const PLAYER_TARGET_ID := "player"

const PEGASUS_MASS := 8.5
const PEGASUS_LONGEST_AXIS := 70.0
const FAR_LOD_HULL_SCALE := 0.65
const MIN_HULL_RADIUS := 10.0

const NPC_DRONE_TIER_PLAYER_OR_ATTACK := 0
const NPC_DRONE_TIER_DEFENCE := 1


static func has_capability(
	assembled: AssembledShip,
	owned: OwnedShip = null,
	operating: ShipOperatingState = null
) -> bool:
	if assembled == null:
		return false
	if operating != null and operating.live_slots_resolved:
		return assembled.has_capability(CAPABILITY_ID, operating.live_slots, true)
	var unpowered: Dictionary = owned.unpowered_slots if owned != null else {}
	return assembled.has_capability(CAPABILITY_ID, unpowered)


static func build_player_observers(
	catalog: Catalog,
	assembled: AssembledShip,
	operating_state: ShipOperatingState,
	owned: OwnedShip,
	ship_pos: Vector2,
	active_sensors_enabled: bool
) -> Array:
	var observers: Array = []
	if assembled == null:
		return observers
	var profile := SensorSystem.sensor_profile(
		assembled, operating_state, active_sensors_enabled
	)
	var ship_range := float(profile.get("range", 0.0)) * float(profile.get("effectiveness", 1.0))
	if ship_range > 0.0:
		observers.append({"position": ship_pos, "range": ship_range})
	if catalog != null and owned != null:
		var effectiveness := float(profile.get("effectiveness", 1.0))
		var drone_obs := DroneRuntime.player_sensor_drone_observer(
			catalog, owned, effectiveness, active_sensors_enabled
		)
		if not drone_obs.is_empty():
			var drone_profile: Dictionary = drone_obs.get("profile", {})
			var drone_range := float(drone_profile.get("range", 0.0)) * effectiveness
			if drone_range > 0.0:
				var drone_pos: Vector2 = drone_obs.get("position", Vector2.ZERO)
				observers.append({"position": drone_pos, "range": drone_range})
	return observers


static func contact_in_lock_envelope(contact: Dictionary, observers: Array) -> bool:
	return _within_observer_envelope(contact.get("position", Vector2.ZERO), observers)


static func _within_observer_envelope(
	contact_pos: Vector2,
	observers: Array
) -> bool:
	if observers.is_empty():
		return true
	if not contact_pos.is_finite():
		return false
	for observer_variant in observers:
		if typeof(observer_variant) != TYPE_DICTIONARY:
			continue
		var observer: Dictionary = observer_variant
		var observer_pos: Vector2 = observer.get("position", Vector2.ZERO)
		var max_range := float(observer.get("range", 0.0))
		if max_range <= 0.0:
			continue
		if observer_pos.distance_to(contact_pos) <= max_range:
			return true
	return false


static func lockable_contacts(
	contacts: Array,
	observer_pos: Vector2,
	observers: Array = []
) -> Array:
	var candidates: Array = []
	for contact_variant in contacts:
		if typeof(contact_variant) != TYPE_DICTIONARY:
			continue
		var contact: Dictionary = contact_variant
		var id := str(contact.get("id", ""))
		if id.is_empty():
			continue
		var pos: Vector2 = contact.get("position", Vector2.ZERO)
		if not _within_observer_envelope(pos, observers):
			continue
		var dist_sq := observer_pos.distance_squared_to(pos)
		candidates.append({"id": id, "distance_sq": dist_sq, "contact": contact})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a.get("distance_sq", 0.0))
		var db: float = float(b.get("distance_sq", 0.0))
		if da != db:
			return da < db
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return candidates


static func candidate_ids(
	contacts: Array,
	observer_pos: Vector2,
	observers: Array = []
) -> PackedStringArray:
	var ids := PackedStringArray()
	for entry in lockable_contacts(contacts, observer_pos, observers):
		ids.append(str(entry.get("id", "")))
	return ids


static func contact_for_id(contacts: Array, target_id: String) -> Dictionary:
	if target_id.is_empty():
		return {}
	for contact_variant in contacts:
		if typeof(contact_variant) != TYPE_DICTIONARY:
			continue
		var contact: Dictionary = contact_variant
		if str(contact.get("id", "")) == target_id:
			return contact
	return {}


static func acquire_nearest(
	assembled: AssembledShip,
	contacts: Array,
	observer_pos: Vector2,
	observers: Array = [],
	owned: OwnedShip = null
) -> String:
	if not has_capability(assembled, owned):
		return ""
	var ids := candidate_ids(contacts, observer_pos, observers)
	if ids.is_empty():
		return ""
	return ids[0]


static func clear() -> String:
	return ""


static func cycle_next(
	current_id: String,
	assembled: AssembledShip,
	contacts: Array,
	observer_pos: Vector2,
	observers: Array = [],
	owned: OwnedShip = null
) -> String:
	if current_id.is_empty() or not has_capability(assembled, owned):
		return current_id
	var ids := candidate_ids(contacts, observer_pos, observers)
	if ids.is_empty():
		return ""
	if ids.size() == 1:
		return ids[0]
	var index := ids.find(current_id)
	if index < 0:
		return ids[0]
	return ids[(index + 1) % ids.size()]


static func cycle_previous(
	current_id: String,
	assembled: AssembledShip,
	contacts: Array,
	observer_pos: Vector2,
	observers: Array = [],
	owned: OwnedShip = null
) -> String:
	if current_id.is_empty() or not has_capability(assembled, owned):
		return current_id
	var ids := candidate_ids(contacts, observer_pos, observers)
	if ids.is_empty():
		return ""
	if ids.size() == 1:
		return ids[0]
	var index := ids.find(current_id)
	if index < 0:
		return ids[0]
	return ids[(index - 1 + ids.size()) % ids.size()]


static func retain(
	current_id: String,
	assembled: AssembledShip,
	contacts: Array,
	observer_pos: Vector2,
	observers: Array = [],
	owned: OwnedShip = null
) -> String:
	if current_id.is_empty():
		return ""
	if not has_capability(assembled, owned):
		return ""
	var ids := candidate_ids(contacts, observer_pos, observers)
	if ids.is_empty() or not ids.has(current_id):
		return ""
	return current_id


static func toggle(
	current_id: String,
	assembled: AssembledShip,
	contacts: Array,
	observer_pos: Vector2,
	observers: Array = [],
	owned: OwnedShip = null
) -> String:
	if not has_capability(assembled, owned):
		return ""
	if not current_id.is_empty():
		return clear()
	return acquire_nearest(assembled, contacts, observer_pos, observers, owned)


static func hull_radius_world(assembled: AssembledShip, far_lod: bool) -> float:
	if assembled == null or not assembled.has_chassis():
		return 18.0
	var mass := assembled.chassis_mass_or(PEGASUS_MASS)
	var longest := _round_to_even(PEGASUS_LONGEST_AXIS * mass / PEGASUS_MASS)
	var half := longest * 0.5
	var scale := FAR_LOD_HULL_SCALE if far_lod else 1.0
	return maxf(half * scale, MIN_HULL_RADIUS)


static func lock_contact_fields(actor) -> Dictionary:
	if actor == null or actor.assembled_ship == null:
		return {
			"lock_hull_radius": 18.0,
			"heading_rad": 0.0,
			"sprite_path": "",
			"lock_hull_display_scale": 1.0,
		}
	var far_lod := not bool(actor.has_sim_slot)
	return {
		"lock_hull_radius": hull_radius_world(actor.assembled_ship, far_lod),
		"heading_rad": float(actor.motion.facing),
		"sprite_path": actor.assembled_ship.chassis_sprite(),
		"lock_hull_display_scale": FAR_LOD_HULL_SCALE if far_lod else 1.0,
	}


static func _round_to_even(value: float) -> float:
	var rounded := int(round(value))
	if rounded % 2 != 0:
		rounded += 1
	return float(rounded)


static func npc_drone_lock_tier(contact: Dictionary) -> int:
	if not bool(contact.get("drone_owner_player", false)):
		return 99
	var task := str(contact.get("drone_task", ""))
	if task == "attack":
		return NPC_DRONE_TIER_PLAYER_OR_ATTACK
	if task == "defence":
		return NPC_DRONE_TIER_DEFENCE
	return 99


static func refresh_npc_lock(
	actor,
	has_player_contact: bool,
	drone_contacts: Array = []
) -> void:
	if actor == null:
		return
	actor.locked_drone_lock_pos = Vector2.ZERO
	if not (
		has_player_contact
		and actor.assembled_ship != null
		and actor.assembled_ship.has_capability(CAPABILITY_ID)
	):
		actor.locked_target_id = ""
		return
	var observer_pos: Vector2 = actor.position
	var player_pos: Vector2 = actor.last_known_player_pos
	var best_id := ""
	var best_pos := Vector2.ZERO
	var best_tier := 99
	var best_dist_sq := INF
	var own_drone_id := DroneRuntime.nav_contact_id(str(actor.id))
	var lock_candidates: Array = [
		{
			"id": PLAYER_TARGET_ID,
			"position": player_pos,
			"tier": NPC_DRONE_TIER_PLAYER_OR_ATTACK,
		},
	]
	for contact_variant in drone_contacts:
		if typeof(contact_variant) != TYPE_DICTIONARY:
			continue
		var contact: Dictionary = contact_variant
		if str(contact.get("contact_kind", "")) != "drone":
			continue
		var contact_id := str(contact.get("id", ""))
		if contact_id.is_empty() or contact_id == own_drone_id:
			continue
		var tier := npc_drone_lock_tier(contact)
		if tier >= 99:
			continue
		lock_candidates.append({
			"id": contact_id,
			"position": contact.get("position", Vector2.ZERO),
			"tier": tier,
		})
	for candidate_variant in lock_candidates:
		if typeof(candidate_variant) != TYPE_DICTIONARY:
			continue
		var candidate: Dictionary = candidate_variant
		var target_id := str(candidate.get("id", ""))
		var target_pos: Vector2 = candidate.get("position", Vector2.ZERO)
		var tier := int(candidate.get("tier", 99))
		if target_id.is_empty() or not target_pos.is_finite():
			continue
		var dist_sq := observer_pos.distance_squared_to(target_pos)
		if tier < best_tier or (tier == best_tier and dist_sq < best_dist_sq):
			best_tier = tier
			best_dist_sq = dist_sq
			best_id = target_id
			best_pos = target_pos

	if best_id.is_empty():
		actor.locked_target_id = PLAYER_TARGET_ID
	elif best_id.begins_with("drone:"):
		actor.locked_target_id = best_id
		actor.locked_drone_lock_pos = best_pos
	else:
		actor.locked_target_id = best_id

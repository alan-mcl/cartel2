class_name ShipOperations
extends RefCounted

enum PowerPriority { CRITICAL, HIGH, NORMAL }

const POWER_PRIORITY_BY_CATEGORY := {
	"life_support": PowerPriority.CRITICAL,
	"propulsion": PowerPriority.CRITICAL,
	"computer": PowerPriority.HIGH,
	"sensor": PowerPriority.HIGH,
	"transponder": PowerPriority.HIGH,
	"shield": PowerPriority.HIGH,
	"point_defence": PowerPriority.HIGH,
	"weapon": PowerPriority.NORMAL,
	"ecm": PowerPriority.NORMAL,
	"cyber_defence": PowerPriority.NORMAL,
	"hyperdrive": PowerPriority.NORMAL,
	"power": PowerPriority.CRITICAL,
}

const COMPUTE_PRIORITY_BY_CATEGORY := {
	"life_support": PowerPriority.CRITICAL,
	"computer": PowerPriority.HIGH,
	"sensor": PowerPriority.HIGH,
	"cyber_defence": PowerPriority.NORMAL,
	"point_defence": PowerPriority.NORMAL,
	"weapon": PowerPriority.NORMAL,
	"hyperdrive": PowerPriority.NORMAL,
}


static func tick(
	catalog: Catalog,
	assembled: AssembledShip,
	owned: OwnedShip,
	delta: float,
	inputs: Dictionary,
	occupant_count: int,
	combat_state: ShipCombatState = null
) -> ShipOperatingState:
	var state: ShipOperatingState = ShipOperatingState.new()
	tick_into(state, catalog, assembled, owned, delta, inputs, occupant_count, combat_state)
	return state


static func tick_into(
	state: ShipOperatingState,
	catalog: Catalog,
	assembled: AssembledShip,
	owned: OwnedShip,
	delta: float,
	inputs: Dictionary,
	occupant_count: int,
	combat_state: ShipCombatState = null
) -> void:
	if state == null:
		return
	if assembled == null or owned == null or not assembled.has_chassis():
		_reset_operating_state(state)
		return

	state.life_support_capacity = float(assembled.capacities.get("life_support_capacity", 0.0))
	var base_power := ShipCombat.get_effective_power_generation(assembled, combat_state)
	if ShipFuel.plant_requires_fuel(assembled) and ShipFuel.plant_fuel_empty(catalog, owned):
		base_power = 0.0
	state.power_available = base_power
	state.propulsion_fuel_id = ShipFuel.propulsion_fuel_id(catalog, owned)
	state.propulsion_requires_fuel = ShipFuel.propulsion_requires_fuel(assembled)
	state.propulsion_fuel_label = ShipFuel.display_name(catalog, state.propulsion_fuel_id)
	state.fuel_current = ShipFuel.active_amount(catalog, owned)
	state.fuel_capacity = float(assembled.capacities.get("fuel_capacity", 0.0))
	state.fuel_gauge_text = ShipFuel.format_gauge(catalog, owned)
	state.unpowered_slots = owned.unpowered_slots.duplicate()

	var thrusting := bool(inputs.get("thrust", false))
	var boosting := bool(inputs.get("boost", false)) and thrusting
	var in_flight := bool(inputs.get("in_flight", true))
	var firing := bool(inputs.get("fire", false)) and in_flight
	var active_weapon_slot := str(inputs.get("active_weapon_slot", ""))
	var hyperdrive_spool := bool(inputs.get("hyperdrive_spool", false))

	## Candidate activity before allocation (manual offs only).
	var want_engine := thrusting and _category_has_manual_powered_module(assembled, owned, "propulsion")
	var want_boost := boosting and want_engine
	var want_sensors := in_flight and _category_has_manual_powered_module(assembled, owned, "sensor")
	var want_transponder := (
		in_flight
		and owned.transponder_enabled
		and _category_has_manual_powered_module(assembled, owned, "transponder")
	)
	var want_weapons := firing
	var want_hyperdrive := hyperdrive_spool

	var activity := {
		"engine": want_engine,
		"boost": want_boost,
		"sensors": want_sensors,
		"weapons": want_weapons,
		"transponder": want_transponder,
		"hyperdrive": want_hyperdrive,
	}

	var power_demands: Array = _collect_power_demands(
		assembled, activity, in_flight, active_weapon_slot, owned
	)
	var compute_demands: Array = _collect_compute_demands(
		assembled, activity, in_flight, owned
	)

	var power_granted: Dictionary = _allocate_power(state, power_demands)
	## CU comes only from cores that received power this tick (manual offs already excluded).
	state.compute_capacity = _live_compute_capacity(
		assembled, owned, power_granted, power_demands, combat_state
	)
	var compute_granted: Dictionary = _allocate_compute(state, compute_demands)
	state.live_slots = _build_live_slots(
		assembled, owned, power_granted, compute_granted, power_demands, compute_demands
	)
	state.live_slots_resolved = true

	var propulsion_live := _category_has_live_module(assembled, state, "propulsion")
	var sensors_live := in_flight and _category_has_live_module(assembled, state, "sensor")
	var transponder_live := (
		in_flight
		and owned.transponder_enabled
		and _category_has_live_module(assembled, state, "transponder")
	)
	var active_sensors := (
		sensors_live
		and owned.active_sensors_enabled
		and assembled.has_active_sensor_package_live(state.live_slots)
	)

	state.active_systems = {
		"engine": thrusting and propulsion_live,
		"boost": boosting and propulsion_live,
		"sensors": sensors_live,
		"active_sensors": active_sensors,
		"weapons": firing,
		"transponder": transponder_live,
		"hyperdrive": hyperdrive_spool and _category_has_live_module(assembled, state, "hyperdrive"),
	}
	state.transponder_broadcasting = (
		transponder_live
		and float(state.power_requested_by_category.get("transponder", 0.0)) >= 0.0
		and (
			float(state.power_requested_by_category.get("transponder", 0.0)) <= 0.0
			or float(state.power_allocated_by_category.get("transponder", 0.0))
			>= float(state.power_requested_by_category.get("transponder", 0.0))
		)
	)

	state.life_support_demand = max(1.0, float(occupant_count))
	state.life_support_overloaded = state.life_support_demand > state.life_support_capacity

	var engine_rate := _collect_fuel_consumption(assembled, state)
	var plant_rate := _collect_plant_fuel_consumption(assembled, in_flight)
	state.fuel_consumption = engine_rate + plant_rate

	if in_flight and delta > 0.0:
		var plant := assembled.get_power_module_def()
		var plant_fuel_id := ShipFuel.fuel_id_for_plant(plant)
		if plant_rate > 0.0 and not plant_fuel_id.is_empty():
			var plant_amount := ShipFuel.get_amount(owned, plant_fuel_id)
			ShipFuel.set_amount(owned, plant_fuel_id, maxf(0.0, plant_amount - plant_rate * delta))
		if engine_rate > 0.0 and bool(state.active_systems.get("engine", false)):
			var prop_fuel_id := ShipFuel.fuel_id_for_engine(assembled.get_propulsion_module_def())
			if not prop_fuel_id.is_empty():
				var prop_amount := ShipFuel.get_amount(owned, prop_fuel_id)
				ShipFuel.set_amount(owned, prop_fuel_id, maxf(0.0, prop_amount - engine_rate * delta))

	state.fuel_current = ShipFuel.active_amount(catalog, owned)
	if state.propulsion_requires_fuel:
		state.fuel_empty = state.fuel_current <= 0.0
	elif ShipFuel.plant_requires_fuel(assembled):
		state.fuel_empty = ShipFuel.plant_fuel_empty(catalog, owned)
	else:
		state.fuel_empty = false

	state.thrust_factor = 1.0
	state.boost_allowed = true

	if assembled.get_propulsion_module_def() == null or not propulsion_live:
		state.thrust_factor = 0.0
	elif state.fuel_empty and thrusting and _propulsion_needs_fuel(assembled):
		state.thrust_factor = 0.0
	elif state.power_deficit > 0.0 and thrusting:
		var propulsion_requested := float(state.power_requested_by_category.get("propulsion", 0.0))
		if propulsion_requested > 0.0 and state.power_allocated < propulsion_requested:
			state.thrust_factor = clamp(state.power_allocated / propulsion_requested, 0.2, 1.0)

	if boosting and not state.boost_allowed:
		state.active_systems["boost"] = false

	if combat_state != null and combat_state.is_hull_disabled():
		state.thrust_factor = 0.0
		state.boost_allowed = false
		state.weapons_allowed = false


static func idle_snapshot(catalog: Catalog, assembled: AssembledShip, owned: OwnedShip, occupant_count: int) -> ShipOperatingState:
	return tick(
		catalog,
		assembled,
		owned,
		0.0,
		{"thrust": false, "boost": false, "in_flight": false},
		occupant_count
	)


static func launch_snapshot(catalog: Catalog, assembled: AssembledShip, owned: OwnedShip, occupant_count: int) -> ShipOperatingState:
	return tick(
		catalog,
		assembled,
		owned,
		0.0,
		{"thrust": true, "boost": false, "in_flight": true, "fire": false},
		occupant_count
	)


static func get_cargo_mass(catalog: Catalog, owned: OwnedShip) -> float:
	var mass := 0.0
	for commodity_id in owned.cargo.keys():
		var qty := owned.get_cargo_count(str(commodity_id))
		var commodity := catalog.get_commodity_def(str(commodity_id))
		var unit_mass := 0.0
		if commodity != null and commodity.has_source_key("mass"):
			unit_mass = commodity.mass
		mass += unit_mass * qty
	return mass


static func _reset_operating_state(state: ShipOperatingState) -> void:
	state.power_available = 0.0
	state.power_requested = 0.0
	state.power_allocated = 0.0
	state.power_deficit = 0.0
	state.compute_capacity = 0.0
	state.compute_demand = 0.0
	state.life_support_capacity = 0.0
	state.life_support_demand = 0.0
	state.life_support_overloaded = false
	state.fuel_consumption = 0.0
	state.fuel_current = 0.0
	state.fuel_capacity = 0.0
	state.fuel_empty = false
	state.propulsion_fuel_id = ""
	state.propulsion_requires_fuel = false
	state.propulsion_fuel_label = ""
	state.fuel_gauge_text = ""
	state.thrust_factor = 1.0
	state.boost_allowed = true
	state.weapon_power_requested = 0.0
	state.weapon_power_allocated = 0.0
	state.weapons_allowed = true
	state.active_systems = {}
	state.unpowered_slots = {}
	state.live_slots = {}
	state.live_slots_resolved = false
	state.transponder_broadcasting = false
	state.power_allocated_by_category = {}
	state.power_requested_by_category = {}


static func _category_has_manual_powered_module(
	assembled: AssembledShip,
	owned: OwnedShip,
	category: String
) -> bool:
	if assembled == null:
		return false
	for entry in assembled.modules_in_category(category):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		if owned == null or owned.is_slot_powered(slot):
			return true
	return false


static func _category_has_live_module(
	assembled: AssembledShip,
	state: ShipOperatingState,
	category: String
) -> bool:
	if assembled == null or state == null:
		return false
	for entry in assembled.modules_in_category(category):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		if state.is_slot_live(slot):
			return true
	return false


static func _collect_power_demands(
	assembled: AssembledShip,
	activity: Dictionary,
	in_flight: bool,
	active_weapon_slot: String = "",
	owned: OwnedShip = null
) -> Array:
	var demands: Array = []
	for entry in assembled.installed_modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null:
			continue
		var slot := str(entry.get("slot", ""))
		if owned != null and not owned.is_slot_powered(slot):
			continue

		var category := module_def.category
		var demand := module_def.power_demand
		if demand <= 0.0 and category != "power":
			## Still record a zero-demand row so the slot can be live.
			demands.append({
				"slot": slot,
				"category": category,
				"demand": 0.0,
				"priority": int(POWER_PRIORITY_BY_CATEGORY.get(category, PowerPriority.NORMAL)),
			})
			continue

		if category == "propulsion" and not bool(activity.get("engine", false)):
			continue
		if category == "sensor" and not bool(activity.get("sensors", false)):
			continue
		if category == "transponder" and not bool(activity.get("transponder", false)):
			continue
		if category == "hyperdrive" and not bool(activity.get("hyperdrive", false)):
			continue
		if category == "weapon" and not bool(activity.get("weapons", false)):
			continue
		if (
			category == "weapon"
			and bool(activity.get("weapons", false))
			and not active_weapon_slot.is_empty()
			and slot != active_weapon_slot
		):
			continue
		if category in ["shield", "point_defence"] and not in_flight:
			continue
		if category == "power":
			demand = max(demand, module_def.fuel_consumption * 2.0)

		if category == "propulsion" and bool(activity.get("boost", false)):
			demand *= 1.35

		demands.append({
			"slot": slot,
			"category": category,
			"demand": demand,
			"priority": int(POWER_PRIORITY_BY_CATEGORY.get(category, PowerPriority.NORMAL)),
		})

	return demands


static func _collect_compute_demands(
	assembled: AssembledShip,
	activity: Dictionary,
	in_flight: bool,
	owned: OwnedShip = null
) -> Array:
	var entries: Array = []
	for entry in assembled.installed_modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null:
			continue
		var slot := str(entry.get("slot", ""))
		if owned != null and not owned.is_slot_powered(slot):
			continue
		var category := module_def.category
		var demand := module_def.compute_demand
		if demand <= 0.0:
			entries.append({
				"slot": slot,
				"category": category,
				"demand": 0.0,
				"priority": int(COMPUTE_PRIORITY_BY_CATEGORY.get(category, PowerPriority.NORMAL)),
			})
			continue
		if category == "sensor" and not bool(activity.get("sensors", false)):
			continue
		if category == "hyperdrive" and not bool(activity.get("hyperdrive", false)):
			continue
		if category == "point_defence" and not in_flight:
			continue
		entries.append({
			"slot": slot,
			"category": category,
			"demand": demand,
			"priority": int(COMPUTE_PRIORITY_BY_CATEGORY.get(category, PowerPriority.NORMAL)),
		})
	return entries


static func _build_live_slots(
	assembled: AssembledShip,
	owned: OwnedShip,
	power_granted: Dictionary,
	compute_granted: Dictionary,
	power_demands: Array,
	compute_demands: Array
) -> Dictionary:
	var power_requested_slots: Dictionary = {}
	for row in power_demands:
		var slot := str(row.get("slot", ""))
		if slot.is_empty():
			continue
		power_requested_slots[slot] = float(row.get("demand", 0.0))
	var compute_requested_slots: Dictionary = {}
	for row in compute_demands:
		var slot := str(row.get("slot", ""))
		if slot.is_empty():
			continue
		compute_requested_slots[slot] = float(row.get("demand", 0.0))

	var live: Dictionary = {}
	for entry in assembled.installed_modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		if slot.is_empty():
			continue
		if owned != null and not owned.is_slot_powered(slot):
			continue
		var power_need := float(power_requested_slots.get(slot, 0.0))
		var compute_need := float(compute_requested_slots.get(slot, 0.0))
		## Slots that did not request this tick (inactive weapons, docked shields) stay live
		## when they were not manually off and made no demand — zero demand counts as granted.
		var power_ok := true
		if power_requested_slots.has(slot):
			power_ok = power_need <= 0.001 or bool(power_granted.get(slot, false))
		var compute_ok := true
		if compute_requested_slots.has(slot):
			compute_ok = compute_need <= 0.001 or bool(compute_granted.get(slot, false))
		if power_ok and compute_ok:
			live[slot] = true
	return live


static func _collect_fuel_consumption(assembled: AssembledShip, state: ShipOperatingState) -> float:
	var total := 0.0
	if not bool(state.active_systems.get("engine", false)):
		return total
	for entry in assembled.installed_modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var module_def: ModuleDef = entry.get("data", null)
		if module_def == null:
			continue
		var slot := str(entry.get("slot", ""))
		if not state.is_slot_live(slot):
			continue
		if module_def.category != "propulsion":
			continue
		var rate := module_def.fuel_consumption
		if bool(state.active_systems.get("boost", false)):
			rate *= 1.6
		total += rate
	return total


static func _collect_plant_fuel_consumption(assembled: AssembledShip, in_flight: bool) -> float:
	if not in_flight:
		return 0.0
	var plant := assembled.get_power_module_def()
	if plant == null or ShipFuel.fuel_id_for_plant(plant).is_empty():
		return 0.0
	return plant.fuel_consumption


static func _allocate_power(state: ShipOperatingState, demands: Array) -> Dictionary:
	demands.sort_custom(_compare_power_priority)

	var remaining: float = state.power_available
	var allocated: float = 0.0
	var requested: float = 0.0
	var allocated_by_category: Dictionary = {}
	var requested_by_category: Dictionary = {}
	var weapon_requested := 0.0
	var transponder_requested := 0.0
	var granted_slots: Dictionary = {}

	for entry in demands:
		var category := str(entry.get("category", ""))
		var slot := str(entry.get("slot", ""))
		var demand := float(entry["demand"])
		requested += demand
		requested_by_category[category] = float(requested_by_category.get(category, 0.0)) + demand
		if category == "weapon":
			weapon_requested += demand
		elif category == "transponder":
			transponder_requested += demand
		if demand <= 0.001:
			if not slot.is_empty():
				granted_slots[slot] = true
			continue
		var grant: float = minf(demand, remaining)
		allocated += grant
		remaining -= grant
		allocated_by_category[category] = float(allocated_by_category.get(category, 0.0)) + grant
		if not slot.is_empty() and grant + 0.001 >= demand:
			granted_slots[slot] = true

	state.power_requested = requested
	state.power_allocated = allocated
	state.power_deficit = maxf(0.0, requested - allocated)
	state.power_allocated_by_category = allocated_by_category
	state.power_requested_by_category = requested_by_category
	state.weapon_power_requested = weapon_requested
	state.weapon_power_allocated = float(allocated_by_category.get("weapon", 0.0))
	state.weapons_allowed = (
		weapon_requested <= 0.0
		or state.weapon_power_allocated >= weapon_requested
	)
	## transponder_broadcasting is set after live_slots / active_systems settle.
	return granted_slots


static func _live_compute_capacity(
	assembled: AssembledShip,
	owned: OwnedShip,
	power_granted: Dictionary,
	power_demands: Array,
	combat_state: ShipCombatState = null
) -> float:
	var power_requested_slots: Dictionary = {}
	for row in power_demands:
		var demand_slot := str(row.get("slot", ""))
		if demand_slot.is_empty():
			continue
		power_requested_slots[demand_slot] = float(row.get("demand", 0.0))

	var total := 0.0
	for entry_variant in assembled.modules_in_category("computer"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var slot := str(entry.get("slot", ""))
		if slot.is_empty():
			continue
		if owned != null and not owned.is_slot_powered(slot):
			continue
		var module_data: Variant = entry.get("data", null)
		if module_data == null or not module_data is ModuleDef:
			continue
		var module_def: ModuleDef = module_data
		var power_need := float(power_requested_slots.get(slot, 0.0))
		if power_requested_slots.has(slot):
			if power_need > 0.001 and not bool(power_granted.get(slot, false)):
				continue
		total += module_def.compute_capacity

	if combat_state != null:
		total = maxf(0.0, total - combat_state.compute_integrity_lost)
	return total


static func _allocate_compute(state: ShipOperatingState, demands: Array) -> Dictionary:
	demands.sort_custom(_compare_compute_priority)
	var remaining: float = state.compute_capacity
	var total_demand := 0.0
	var granted_slots: Dictionary = {}
	for entry in demands:
		var slot := str(entry.get("slot", ""))
		var demand := float(entry.get("demand", 0.0))
		total_demand += demand
		if demand <= 0.001:
			if not slot.is_empty():
				granted_slots[slot] = true
			continue
		var grant := minf(demand, remaining)
		remaining -= grant
		if not slot.is_empty() and grant + 0.001 >= demand:
			granted_slots[slot] = true
	state.compute_demand = total_demand
	return granted_slots


static func _compare_power_priority(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("priority", 0)) < int(b.get("priority", 0))


static func _compare_compute_priority(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("priority", 0)) < int(b.get("priority", 0))


static func _propulsion_needs_fuel(assembled: AssembledShip) -> bool:
	var engine := assembled.get_propulsion_module_def()
	if engine == null:
		return true
	return engine.fuel_consumption > 0.0

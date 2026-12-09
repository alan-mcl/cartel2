class_name OwnedShip
extends RefCounted

const TransponderBroadcastScript := preload("res://scripts/gameplay/transponder_broadcast.gd")

var id: String = ""
var name: String = ""
var registration: String = ""
var template_id: String = ""
var chassis_id: String = ""
var location: String = "aboard"
var modules: Array = []
var cargo: Dictionary = {}
## Commodity id → total credits paid for the current lot (average-cost display).
var cargo_cost_basis: Dictionary = {}
var fuels: Dictionary = {}
var ammunition: Dictionary = {}
var transponder_enabled: bool = true
var active_sensors_enabled: bool = true
## Slot ids the player has powered down (Manage tab). Missing on load means all powered.
var unpowered_slots: Dictionary = {}
var pending_legacy_fuel: float = -1.0
## Current hull when damaged; -1 means full on load.
var combat_hull: float = -1.0
var combat_power_lost: float = 0.0
var combat_compute_lost: float = 0.0
var combat_shield_charges: Dictionary = {}
var deployed_drone: Dictionary = {}


static func from_dict(data: Dictionary) -> OwnedShip:
	var ship := OwnedShip.new()
	ship.id = str(data.get("id", ""))
	ship.name = str(data.get("name", ship.id))
	ship.registration = str(data.get("registration", ""))
	ship.template_id = str(data.get("template_id", ""))
	ship.chassis_id = str(data.get("chassis_id", ""))
	ship.location = str(data.get("location", "aboard"))
	ship.fuels = ShipFuel.fuels_dict_from_variant(data.get("fuels", {}))
	if data.has("fuel_current") and ship.fuels.is_empty():
		ship.pending_legacy_fuel = float(data.get("fuel_current", 0.0))
	ship.transponder_enabled = bool(data.get("transponder_enabled", true))
	ship.active_sensors_enabled = bool(data.get("active_sensors_enabled", true))
	ship.unpowered_slots = _unpowered_slots_from_variant(data.get("unpowered_slots", []))

	var modules_data: Variant = data.get("modules", [])
	if typeof(modules_data) == TYPE_ARRAY and not modules_data.is_empty():
		ship.modules = _migrate_slot_names(_parse_modules_array(modules_data))
	else:
		ship.modules = _migrate_legacy_modules(data)

	ship.cargo = _dict_from_variant(data.get("cargo", {}))
	ship.cargo_cost_basis = _dict_from_variant(data.get("cargo_cost_basis", {}))
	ship.ammunition = _float_dict_from_variant(data.get("ammunition", {}))
	ship.combat_hull = float(data.get("combat_hull", -1.0))
	ship.combat_power_lost = float(data.get("combat_power_lost", 0.0))
	ship.combat_compute_lost = float(data.get("combat_compute_lost", 0.0))
	ship.combat_shield_charges = _float_dict_from_variant(data.get("combat_shield_charges", {}))
	ship.deployed_drone = DroneRuntime.migrate_deployed_drone_from_variant(data.get("deployed_drone", {}))
	return ship


static func finalize_loaded_ship(ship: OwnedShip, catalog: Catalog) -> void:
	if ship == null:
		return
	if ship.pending_legacy_fuel >= 0.0:
		ShipFuel.migrate_legacy_pool(catalog, ship, ship.pending_legacy_fuel)
		ship.pending_legacy_fuel = -1.0
	ShipFuel.reconcile_after_fit(catalog, ship)
	ShipFuel.ensure_stored_if_empty(catalog, ship)
	ship.ensure_registration(catalog)


static func from_template(catalog: Catalog, ship_data: Dictionary) -> OwnedShip:
	var ship := OwnedShip.new()
	ship.id = str(ship_data.get("id", ""))
	ship.name = str(ship_data.get("name", ship.id))
	ship.registration = str(ship_data.get("registration", ""))
	ship.template_id = str(ship_data.get("template_id", ""))
	ship.chassis_id = str(ship_data.get("chassis_id", ""))
	ship.location = str(ship_data.get("location", "aboard"))
	ship.fuels = ShipFuel.fuels_dict_from_variant(ship_data.get("fuels", {}))

	var modules_data: Variant = ship_data.get("modules", [])
	if typeof(modules_data) == TYPE_ARRAY and not modules_data.is_empty():
		ship.modules = _parse_modules_array(modules_data)
	else:
		var template := catalog.get_ship_def(ship.template_id)
		var chassis := catalog.get_chassis_def(ship.chassis_id)
		var module_ids: Array = []
		if template != null:
			module_ids = template.modules.duplicate()
		ship.modules = ShipAssembler.assign_modules_to_slots(catalog, chassis, module_ids)

	if ship.fuels.is_empty():
		if ship_data.has("fuel_current"):
			ShipFuel.migrate_legacy_pool(catalog, ship, float(ship_data.get("fuel_current", 0.0)))
		else:
			ShipFuel.ensure_stored_if_empty(catalog, ship)
	else:
		ShipFuel.reconcile_after_fit(catalog, ship)

	ship.cargo = _dict_from_variant(ship_data.get("cargo", {}))
	ship.cargo_cost_basis = _dict_from_variant(ship_data.get("cargo_cost_basis", {}))
	ship.ammunition = _float_dict_from_variant(ship_data.get("ammunition", {}))
	if ship.ammunition.is_empty():
		ShipAssembler.seed_ammunition(catalog, ship)
	ship.ensure_registration(catalog)
	return ship


func ensure_registration(catalog: Catalog) -> void:
	if not registration.is_empty() or catalog == null:
		return
	if template_id.is_empty():
		registration = TransponderBroadcastScript.generate_registration(catalog, id)
	else:
		registration = TransponderBroadcastScript.generate_registration(catalog, template_id)


func to_dict() -> Dictionary:
	var out := {
		"id": id,
		"name": name,
		"registration": registration,
		"template_id": template_id,
		"chassis_id": chassis_id,
		"location": location,
		"modules": modules.duplicate(true),
		"cargo": cargo.duplicate(),
		"cargo_cost_basis": cargo_cost_basis.duplicate(),
		"fuels": ShipFuel.fuels_to_dict(self),
		"ammunition": ammunition.duplicate(),
		"transponder_enabled": transponder_enabled,
		"active_sensors_enabled": active_sensors_enabled,
	}
	if not unpowered_slots.is_empty():
		out["unpowered_slots"] = unpowered_slots.keys()
	if combat_hull >= 0.0 or combat_power_lost > 0.001 or combat_compute_lost > 0.001:
		out["combat_hull"] = combat_hull
		out["combat_power_lost"] = combat_power_lost
		out["combat_compute_lost"] = combat_compute_lost
		if not combat_shield_charges.is_empty():
			out["combat_shield_charges"] = combat_shield_charges.duplicate()
	if not deployed_drone.is_empty() and bool(deployed_drone.get("active", false)):
		out["deployed_drone"] = deployed_drone.duplicate(true)
	return out


func has_stored_combat_damage() -> bool:
	return (
		combat_hull >= 0.0
		or combat_power_lost > 0.001
		or combat_compute_lost > 0.001
		or not combat_shield_charges.is_empty()
	)


func write_combat_from(persistence: CombatPersistence) -> void:
	if persistence.max_hull <= 0.0:
		return
	var pristine := (
		is_equal_approx(persistence.hull, persistence.max_hull)
		and persistence.power_integrity_lost <= 0.001
		and persistence.compute_integrity_lost <= 0.001
		and persistence.shield_charges.is_empty()
	)
	if pristine:
		combat_hull = -1.0
		combat_power_lost = 0.0
		combat_compute_lost = 0.0
		combat_shield_charges.clear()
		return
	combat_hull = persistence.hull
	combat_power_lost = persistence.power_integrity_lost
	combat_compute_lost = persistence.compute_integrity_lost
	combat_shield_charges = persistence.shield_charges.duplicate(true)


func build_combat_state(assembled: AssembledShip) -> ShipCombatState:
	var state := ShipCombatState.from_assembled(assembled)
	if combat_hull >= 0.0:
		state.hull_current = clampf(combat_hull, 0.0, state.hull_max)
	if combat_power_lost > 0.001:
		state.power_integrity_lost = combat_power_lost
	if combat_compute_lost > 0.001:
		state.compute_integrity_lost = combat_compute_lost
	if not combat_shield_charges.is_empty():
		state.shield_charges = combat_shield_charges.duplicate(true)
	return state


func apply_repair_from_assembled(assembled: AssembledShip) -> void:
	apply_partial_repair_from_assembled(assembled, 1.0)


func apply_partial_repair_from_assembled(assembled: AssembledShip, fill_ratio: float = 1.0) -> void:
	var ratio := clampf(fill_ratio, 0.0, 1.0)
	if ratio >= 0.999:
		combat_hull = -1.0
		combat_power_lost = 0.0
		combat_compute_lost = 0.0
		combat_shield_charges.clear()
		return
	if assembled == null:
		return
	var state := build_combat_state(assembled)
	var hull_gap := state.hull_max - state.hull_current
	if hull_gap > 0.001:
		var target_hull := state.hull_current + hull_gap * ratio
		if is_equal_approx(target_hull, state.hull_max):
			combat_hull = -1.0
		else:
			combat_hull = target_hull
	if state.power_integrity_lost > 0.001:
		combat_power_lost = maxf(0.0, state.power_integrity_lost * (1.0 - ratio))
	if state.compute_integrity_lost > 0.001:
		combat_compute_lost = maxf(0.0, state.compute_integrity_lost * (1.0 - ratio))


static func can_toggle_module_power(category: String) -> bool:
	var cat := category.strip_edges()
	return cat != "life_support" and cat != "power"


func is_slot_powered(slot: String) -> bool:
	var key := slot.strip_edges()
	if key.is_empty():
		return true
	return not unpowered_slots.has(key)


func set_slot_powered(slot: String, powered: bool, category: String = "") -> bool:
	var key := slot.strip_edges()
	if key.is_empty():
		return false
	if not powered and not category.is_empty() and not can_toggle_module_power(category):
		return false
	if powered:
		unpowered_slots.erase(key)
	else:
		unpowered_slots[key] = true
	return true


func get_module_id(slot: String) -> String:
	for entry in modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("slot", "")) == slot:
			return str(entry.get("module_id", ""))
	return ""


func set_module(slot: String, module_id: String) -> void:
	for i in range(modules.size()):
		var entry: Variant = modules[i]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("slot", "")) == slot:
			if module_id.is_empty():
				modules.remove_at(i)
			else:
				modules[i] = {"slot": slot, "module_id": module_id}
			return
	if not module_id.is_empty():
		modules.append({"slot": slot, "module_id": module_id})


func remove_module(slot: String) -> String:
	var previous := get_module_id(slot)
	set_module(slot, "")
	return previous


func get_cargo_count(commodity_id: String) -> int:
	return int(cargo.get(commodity_id, 0))


func add_cargo(commodity_id: String, amount: int) -> void:
	if amount <= 0:
		return
	cargo[commodity_id] = get_cargo_count(commodity_id) + amount


func remove_cargo(commodity_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	var current := get_cargo_count(commodity_id)
	if current < amount:
		return false
	var remaining := current - amount
	if remaining <= 0:
		cargo.erase(commodity_id)
	else:
		cargo[commodity_id] = remaining
	return true


func average_cargo_cost(commodity_id: String) -> int:
	var qty := get_cargo_count(commodity_id)
	if qty <= 0:
		return 0
	var basis := int(cargo_cost_basis.get(commodity_id, 0))
	if basis <= 0:
		return 0
	return int(round(float(basis) / float(qty)))


func record_cargo_purchase(commodity_id: String, amount: int, total_cost: int) -> void:
	var id := commodity_id.strip_edges()
	if id.is_empty() or amount <= 0 or total_cost <= 0:
		return
	cargo_cost_basis[id] = int(cargo_cost_basis.get(id, 0)) + total_cost


## Call before remove_cargo while the sold units are still counted in the hold.
## Returns the cost basis released for the sold units (0 when none was recorded).
func record_cargo_sale(commodity_id: String, amount: int) -> int:
	var id := commodity_id.strip_edges()
	if id.is_empty() or amount <= 0:
		return 0
	var held := get_cargo_count(id)
	if held <= 0 or amount > held:
		return 0
	var basis := int(cargo_cost_basis.get(id, 0))
	var remaining := held - amount
	if remaining <= 0:
		cargo_cost_basis.erase(id)
		return maxi(0, basis)
	if basis <= 0:
		cargo_cost_basis.erase(id)
		return 0
	var sold_basis := int(round(float(basis) * float(amount) / float(held)))
	cargo_cost_basis[id] = maxi(0, basis - sold_basis)
	return maxi(0, sold_basis)


func get_ammo_count(ammo_id: String) -> int:
	return int(ammunition.get(ammo_id, 0))


func remove_ammo(ammo_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	var current := get_ammo_count(ammo_id)
	if current < amount:
		return false
	var remaining := current - amount
	if remaining <= 0:
		ammunition.erase(ammo_id)
	else:
		ammunition[ammo_id] = float(remaining)
	return true


static func _parse_modules_array(modules_data: Array) -> Array:
	var result: Array = []
	for entry in modules_data:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		var module_id := str(entry.get("module_id", ""))
		if slot.is_empty() or module_id.is_empty():
			continue
		result.append({"slot": slot, "module_id": module_id})
	return result


static func _migrate_legacy_modules(data: Dictionary) -> Array:
	var result: Array = []
	var engine_id := str(data.get("engine_id", ""))
	if not engine_id.is_empty():
		result.append({"slot": "main_engine_1", "module_id": engine_id})

	var armour: Variant = data.get("armour_id")
	if armour != null and str(armour) != "" and str(armour) != "null":
		result.append({"slot": "other_1", "module_id": str(armour)})
	return result


static func _migrate_slot_names(modules: Array) -> Array:
	var max_system := 0
	for entry in modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		if slot.begins_with("system_"):
			max_system = maxi(max_system, int(slot.trim_prefix("system_")))

	var result: Array = []
	for entry in modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var slot := str(entry.get("slot", ""))
		var module_id := str(entry.get("module_id", ""))
		if module_id.is_empty():
			continue
		if module_id == "radiator_mk1":
			continue
		if slot.begins_with("internal_"):
			slot = "other_%s" % slot.trim_prefix("internal_")
		elif slot.begins_with("utility_"):
			max_system += 1
			slot = "system_%d" % max_system
		result.append({"slot": slot, "module_id": module_id})
	return result


static func _unpowered_slots_from_variant(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if typeof(value) == TYPE_ARRAY:
		for slot_variant in value:
			var slot := str(slot_variant).strip_edges()
			if not slot.is_empty():
				result[slot] = true
	elif typeof(value) == TYPE_DICTIONARY:
		for key in value.keys():
			var slot := str(key).strip_edges()
			if not slot.is_empty() and bool(value[key]):
				result[slot] = true
	return result


static func _dict_from_variant(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if typeof(value) != TYPE_DICTIONARY:
		return result
	for key in value.keys():
		result[str(key)] = int(value[key])
	return result


static func _float_dict_from_variant(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if typeof(value) != TYPE_DICTIONARY:
		return result
	for key in value.keys():
		result[str(key)] = float(value[key])
	return result

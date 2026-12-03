class_name AssembledShip
extends RefCounted

var id: String = ""
var name: String = ""
var maker: String = ""
var chassis_def: ChassisDef = null
var installed_modules: Array = []
var mounts: Dictionary = {}
var capacities: Dictionary = {}
var capabilities: Dictionary = {}
var envelope: Dictionary = {}
var stats: ShipStats = ShipStats.new()
var signature: Dictionary = {}
var sensor_profile: Dictionary = {}
var signature_basis: Dictionary = {}
var modules_by_category: Dictionary = {}
var _module_caches_ready: bool = false
var has_transponder_installed: bool = false
var has_active_sensor_package_installed: bool = false
var propulsion_module: ModuleDef = null
var power_module: ModuleDef = null
var armour_module: ModuleDef = null


func set_chassis(def: ChassisDef) -> void:
	chassis_def = def


func has_chassis() -> bool:
	return chassis_def != null


func chassis_id() -> String:
	if chassis_def == null:
		return ""
	if chassis_def.has_source_key("id") or not chassis_def.id.is_empty():
		return chassis_def.id
	return ""


func chassis_sprite() -> String:
	if chassis_def == null:
		return ""
	if chassis_def.has_source_key("sprite") or not chassis_def.sprite.is_empty():
		return chassis_def.sprite
	return ""


func chassis_header() -> String:
	if chassis_def == null:
		return ""
	if chassis_def.has_source_key("header") or not chassis_def.header.is_empty():
		return chassis_def.header
	return ""


func chassis_name() -> String:
	if chassis_def == null:
		return ""
	if not chassis_def.name.is_empty():
		return chassis_def.name
	return ""


func chassis_maneuver() -> String:
	if chassis_def == null:
		return "medium"
	if not chassis_def.maneuver.is_empty():
		return chassis_def.maneuver
	return "medium"


func chassis_hits() -> int:
	if chassis_def == null:
		return 0
	return int(chassis_def.hits)


func chassis_mass() -> float:
	if chassis_def != null and chassis_def.has_source_key("mass"):
		return chassis_def.mass
	return 0.0


## Mass for lock radius; defaults like the old dictionary `.get("mass", fallback)`.
func chassis_mass_or(fallback: float) -> float:
	if chassis_def != null and chassis_def.has_source_key("mass"):
		return chassis_def.mass
	return fallback


func chassis_mass_limit(fallback: float) -> float:
	if chassis_def != null and chassis_def.has_source_key("mass_limit"):
		return chassis_def.mass_limit
	return fallback


func chassis_volume(fallback: float) -> float:
	if chassis_def != null and chassis_def.has_source_key("volume"):
		return chassis_def.volume
	return fallback


func chassis_mounts() -> Dictionary:
	if chassis_def == null:
		return {}
	return chassis_def.mounts


## `slot_mask` is a blacklist of manual offs unless `mask_is_live` is true, in which case
## only slots present in the mask (this tick's live grants) may contribute.
func has_capability(id: String, slot_mask: Dictionary = {}, mask_is_live: bool = false) -> bool:
	var key := id.strip_edges()
	if key.is_empty():
		return false
	if not mask_is_live and slot_mask.is_empty():
		return bool(capabilities.get(key, false))
	for entry_variant in installed_modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var slot := str(entry.get("slot", ""))
		if mask_is_live:
			if not slot_mask.has(slot):
				continue
		elif slot_mask.has(slot):
			continue
		var module_data: Variant = entry.get("data", null)
		if module_data == null or not module_data is ModuleDef:
			continue
		for cap in (module_data as ModuleDef).capabilities:
			if str(cap) == key:
				return true
	return false


func has_transponder(slot_mask: Dictionary = {}, mask_is_live: bool = false) -> bool:
	if not _module_caches_ready:
		_rebuild_module_caches()
	if not mask_is_live and slot_mask.is_empty():
		return has_transponder_installed
	for entry_variant in modules_in_category("transponder"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var slot := str((entry_variant as Dictionary).get("slot", ""))
		if mask_is_live:
			if slot_mask.has(slot):
				return true
		elif not slot_mask.has(slot):
			return true
	return false


func has_active_sensor_package(slot_mask: Dictionary = {}, mask_is_live: bool = false) -> bool:
	if not _module_caches_ready:
		_rebuild_module_caches()
	if not mask_is_live and slot_mask.is_empty():
		return has_active_sensor_package_installed
	for entry_variant in modules_in_category("sensor"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var slot := str(entry.get("slot", ""))
		if mask_is_live:
			if not slot_mask.has(slot):
				continue
		elif slot_mask.has(slot):
			continue
		var module_data: Variant = entry.get("data", null)
		if module_data is ModuleDef and (module_data as ModuleDef).has_active:
			return true
	return false


func has_active_sensor_package_live(live_slots: Dictionary) -> bool:
	return has_active_sensor_package(live_slots, true)


func get_summary() -> String:
	var parts: PackedStringArray = PackedStringArray([name])
	var chassis_label := chassis_name()
	if not chassis_label.is_empty():
		parts.append(chassis_label)

	var engine := get_propulsion_module_def()
	if engine != null:
		parts.append(engine.name)

	return " · ".join(parts)


func get_module_def(slot: String) -> ModuleDef:
	for entry in installed_modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("slot", "")) == slot:
			var module_data: Variant = entry.get("data", null)
			if module_data is ModuleDef:
				return module_data
	return null


func get_module(slot: String) -> Dictionary:
	var module_def := get_module_def(slot)
	if module_def == null:
		return {}
	return module_def.to_dict()


func get_module_id(slot: String) -> String:
	for entry in installed_modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("slot", "")) == slot:
			return str(entry.get("module_id", ""))
	return ""


func modules_in_category(category: String) -> Array:
	if not _module_caches_ready:
		_rebuild_module_caches()
	var cached: Variant = modules_by_category.get(category, null)
	if cached == null:
		return []
	return cached as Array


func get_propulsion_module_def() -> ModuleDef:
	if not _module_caches_ready:
		_rebuild_module_caches()
	return propulsion_module


func get_power_module_def() -> ModuleDef:
	if not _module_caches_ready:
		_rebuild_module_caches()
	return power_module


func get_armour_module_def() -> ModuleDef:
	if not _module_caches_ready:
		_rebuild_module_caches()
	return armour_module


func get_propulsion_module() -> Dictionary:
	var module_def := get_propulsion_module_def()
	if module_def == null:
		return {}
	return module_def.to_dict()


func get_armour_module() -> Dictionary:
	var module_def := get_armour_module_def()
	if module_def == null:
		return {}
	return module_def.to_dict()


func ensure_signature_basis() -> void:
	if signature_basis.is_empty():
		signature_basis = SensorSystem.compute_signature_basis(self)


func build_caches() -> void:
	_rebuild_module_caches()
	signature_basis = SensorSystem.compute_signature_basis(self)


func _rebuild_module_caches() -> void:
	_module_caches_ready = true
	modules_by_category = {}
	for entry in installed_modules:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var module_data: Variant = entry.get("data", null)
		if module_data == null or not module_data is ModuleDef:
			continue
		var category := str(module_data.category)
		if not modules_by_category.has(category):
			modules_by_category[category] = []
		(modules_by_category[category] as Array).append(entry)

	has_transponder_installed = modules_by_category.has("transponder") and not (
		modules_by_category["transponder"] as Array
	).is_empty()

	has_active_sensor_package_installed = false
	for entry_variant in modules_in_category("sensor"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var module_data: Variant = (entry_variant as Dictionary).get("data", null)
		if module_data == null or not module_data is ModuleDef:
			continue
		if module_data.has_active:
			has_active_sensor_package_installed = true
			break

	propulsion_module = null
	for entry_variant in modules_in_category("propulsion"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var module_data: Variant = (entry_variant as Dictionary).get("data", null)
		if module_data is ModuleDef:
			propulsion_module = module_data
			break

	power_module = null
	for entry_variant in modules_in_category("power"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var module_data: Variant = (entry_variant as Dictionary).get("data", null)
		if module_data is ModuleDef:
			power_module = module_data
			break

	armour_module = null
	for entry_variant in modules_in_category("armour"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var module_data: Variant = (entry_variant as Dictionary).get("data", null)
		if module_data is ModuleDef:
			armour_module = module_data
			break
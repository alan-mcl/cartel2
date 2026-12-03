class_name ShipOperatingState
extends RefCounted

var power_available: float = 0.0
var power_requested: float = 0.0
var power_allocated: float = 0.0
var power_deficit: float = 0.0

var compute_capacity: float = 0.0
var compute_demand: float = 0.0

var life_support_capacity: float = 0.0
var life_support_demand: float = 0.0
var life_support_overloaded: bool = false

var fuel_consumption: float = 0.0
var fuel_current: float = 0.0
var fuel_capacity: float = 0.0
var fuel_empty: bool = false
var propulsion_fuel_id: String = ""
var propulsion_requires_fuel: bool = false
var propulsion_fuel_label: String = ""
var fuel_gauge_text: String = ""

var thrust_factor: float = 1.0
var boost_allowed: bool = true

var weapon_power_requested: float = 0.0
var weapon_power_allocated: float = 0.0
var weapons_allowed: bool = true

var active_systems: Dictionary = {}
## Player-requested offs (copy of OwnedShip.unpowered_slots).
var unpowered_slots: Dictionary = {}
## Slots running this tick: not manually off and fully granted power and compute.
var live_slots: Dictionary = {}
## True after ShipOperations fills live_slots for this tick (empty can mean fully shed).
var live_slots_resolved: bool = false
var transponder_broadcasting: bool = false
var power_allocated_by_category: Dictionary = {}
var power_requested_by_category: Dictionary = {}
var signature_glow_propulsion: float = 0.0
var signature_glow_weapon: float = 0.0


func is_slot_live(slot: String) -> bool:
	var key := slot.strip_edges()
	if key.is_empty():
		return false
	if live_slots_resolved:
		return live_slots.has(key)
	## Unresolved hand-built states treat only manual offs as offline.
	return not unpowered_slots.has(key)

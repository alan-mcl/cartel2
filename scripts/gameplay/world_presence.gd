class_name WorldPresence
extends RefCounted

var sector_id: String = "proxima"
var location_name: String = "Proxima high orbit"
var docked: bool = false
var habitat_id: String = ""
var building_id: String = ""
var in_unspace: bool = false
var unspace_n: int = 0
var unspace_world_id: String = ""
var unspace_solution: int = 0
var translation_stability: float = -1.0
var pending_destination_id: String = ""
## Ephemeral N-space flux scheduler (F5); not persisted across saves.
var unspace_flux: Dictionary = {}
## Ephemeral fold angle (F6); not persisted across saves.
var unspace_fold: Dictionary = {}
## Ephemeral N-space shard hazards (F7); not persisted across saves.
var unspace_shards: Dictionary = {}
## Ephemeral ascidian hazard timers (F8); not persisted across saves.
var unspace_ascidian_hazards: Dictionary = {}
var gst_seconds: float = 0.0
## Per-save RNG salt for daily procedural content (e.g. passenger charter boards).
var run_seed: int = 0
var orbital_phase_by_sector: Dictionary = {}
var market_quotes: Dictionary = {}
var market_quotes_day: int = -1
## Net units traded per sector and commodity. Positive is buying, which raises the buy price.
## The GST day the units were last decayed. -1 means unset.
var market_pressure: Dictionary = {}
var market_pressure_day: int = -1
var fuel_quotes: Dictionary = {}
var fuel_quotes_day: int = -1
var route_friction_delta: Dictionary = {}
## Active share-market event records (price shifts, special dividends, yield scales).
var share_events: Array = []
## Last GST week for which dividends were settled; -1 means unset (legacy load).
var share_dividend_week: int = -1


func advance_gst(seconds: float) -> void:
	if seconds <= 0.0:
		return
	gst_seconds += seconds


func get_orbital_phase(sector_key: String) -> float:
	return float(orbital_phase_by_sector.get(sector_key, 0.0))


func set_orbital_phase(sector_key: String, phase: float) -> void:
	orbital_phase_by_sector[sector_key] = phase


func advance_orbital_phase(sector_key: String, period_seconds: float, delta: float) -> void:
	if period_seconds <= 0.0 or delta <= 0.0:
		return
	var phase := get_orbital_phase(sector_key)
	phase = fposmod(phase + TAU / period_seconds * delta, TAU)
	set_orbital_phase(sector_key, phase)


func get_unspace_spawn(catalog: Catalog) -> Vector2:
	var unspace := catalog.get_unspace(unspace_world_id)
	if unspace.is_empty():
		return Vector2.ZERO

	var spawn: Dictionary = unspace.get("spawn", {})
	return Vector2(float(spawn.get("x", 0.0)), float(spawn.get("y", 0.0)))


func get_sector_spawn(_catalog: Catalog) -> Vector2:
	return Vector2.ZERO


func get_spawn_position(catalog: Catalog) -> Vector2:
	if in_unspace:
		return get_unspace_spawn(catalog)
	return get_sector_spawn(catalog)


func enter_sector(
	catalog: Catalog,
	new_sector_id: String,
	player: PlayerState,
	volatile_record: Dictionary,
	emit_log: bool = true
) -> bool:
	if not volatile_record.is_empty():
		sector_id = new_sector_id
		_clear_unspace_fields()
		location_name = str(volatile_record.get("label", new_sector_id))
		player.objective = "Complete your assignment at %s." % str(
			volatile_record.get("label", "the site")
		)
		if emit_log:
			player.last_log = "Arrived at %s." % str(volatile_record.get("label", new_sector_id))
		return true

	var sector := catalog.get_sector_def(new_sector_id)
	if sector == null:
		return false

	sector_id = new_sector_id
	_clear_unspace_fields()
	location_name = sector.orbit_name if sector.has_source_key("orbit_name") else new_sector_id
	if emit_log:
		var sector_name := sector.name if sector.has_source_key("name") else new_sector_id
		player.last_log = "Arrived in %s." % sector_name
	return true


func begin_unspace(
	destination_id: String,
	n: int,
	unspace_world_id: String,
	solution: int
) -> void:
	pending_destination_id = destination_id
	in_unspace = true
	unspace_n = n
	self.unspace_world_id = unspace_world_id
	unspace_solution = solution
	location_name = "%d-space" % n


## Returns destination sector id when leaving Unspace flight, or empty when not in flight.
func take_pending_arrival() -> String:
	if not in_unspace or pending_destination_id.is_empty():
		return ""
	var dest_id := pending_destination_id
	_clear_unspace_fields()
	return dest_id


func apply_dock(
	location_id: String,
	habitat: Dictionary,
	default_building_id: String,
	default_building: Dictionary
) -> void:
	docked = true
	habitat_id = location_id
	building_id = default_building_id
	location_name = "%s / %s" % [
		str(habitat.get("name", location_id)),
		str(default_building.get("name", default_building_id)),
	]


func apply_undock(orbit_label: String) -> void:
	docked = false
	habitat_id = ""
	building_id = ""
	location_name = orbit_label


func _clear_unspace_fields() -> void:
	in_unspace = false
	unspace_n = 0
	unspace_world_id = ""
	unspace_solution = 0
	translation_stability = -1.0
	pending_destination_id = ""


func get_market_sector_id(catalog: Catalog) -> String:
	if not habitat_id.is_empty():
		var habitat_sector := catalog.get_habitat_sector_id(habitat_id)
		if not habitat_sector.is_empty():
			return habitat_sector
	return sector_id


func get_market_quote_day_label() -> String:
	return GalacticCalendar.format_date_only(gst_seconds)


func get_gst_timestamp() -> String:
	return GalacticCalendar.format_timestamp(gst_seconds)


func to_session_dict() -> Dictionary:
	return {
		"sector_id": sector_id,
		"location_name": location_name,
		"docked": docked,
		"habitat_id": habitat_id,
		"building_id": building_id,
		"in_unspace": in_unspace,
		"unspace_n": unspace_n,
		"unspace_world_id": unspace_world_id,
		"unspace_solution": unspace_solution,
		"translation_stability": translation_stability,
		"pending_destination_id": pending_destination_id,
		"orbital_phase_by_sector": orbital_phase_by_sector.duplicate(),
		"gst_seconds": gst_seconds,
		"run_seed": run_seed,
		"route_friction_delta": route_friction_delta.duplicate(),
		"market_pressure_day": market_pressure_day,
		"market_pressure": _pressure_to_save(market_pressure),
		"share_events": share_events.duplicate(true),
		"share_dividend_week": share_dividend_week,
	}


func load_session_dict(data: Dictionary, default_gst_seconds: float) -> void:
	sector_id = str(data.get("sector_id", "proxima"))
	location_name = str(data.get("location_name", ""))
	docked = bool(data.get("docked", false))
	habitat_id = str(data.get("habitat_id", ""))
	building_id = str(data.get("building_id", ""))
	in_unspace = bool(data.get("in_unspace", false))
	unspace_n = int(data.get("unspace_n", 0))
	unspace_world_id = str(data.get("unspace_world_id", ""))
	unspace_solution = int(data.get("unspace_solution", 0))
	translation_stability = float(data.get("translation_stability", -1.0))
	pending_destination_id = str(data.get("pending_destination_id", ""))
	orbital_phase_by_sector = _float_dict_from_variant(data.get("orbital_phase_by_sector", {}))
	if data.has("gst_seconds"):
		gst_seconds = float(data.get("gst_seconds", 0.0))
	else:
		gst_seconds = default_gst_seconds
	run_seed = int(data.get("run_seed", 0))
	route_friction_delta = _float_dict_from_variant(data.get("route_friction_delta", {}))
	market_quotes.clear()
	market_quotes_day = -1
	fuel_quotes.clear()
	fuel_quotes_day = -1
	if data.has("market_pressure_day"):
		market_pressure_day = int(data.get("market_pressure_day", -1))
	else:
		market_pressure_day = -1
	market_pressure = _pressure_from_save(data.get("market_pressure", {}))
	share_events = _share_events_from_save(data.get("share_events", []))
	if data.has("share_dividend_week"):
		share_dividend_week = int(data.get("share_dividend_week", -1))
	else:
		share_dividend_week = -1


static func _share_events_from_save(value: Variant) -> Array:
	if typeof(value) != TYPE_ARRAY:
		return []
	var out: Array = []
	for entry_variant in value:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		out.append((entry_variant as Dictionary).duplicate(true))
	return out


static func _pressure_to_save(pressure: Dictionary) -> Dictionary:
	var out := {}
	for sector_variant in pressure.keys():
		var book: Variant = pressure.get(sector_variant, {})
		if typeof(book) != TYPE_DICTIONARY:
			continue
		var saved := {}
		for commodity_variant in (book as Dictionary).keys():
			saved[str(commodity_variant)] = float((book as Dictionary).get(commodity_variant, 0.0))
		out[str(sector_variant)] = saved
	return out


static func _pressure_from_save(value: Variant) -> Dictionary:
	var out := {}
	if typeof(value) != TYPE_DICTIONARY:
		return out
	for sector_variant in value.keys():
		var book: Variant = value.get(sector_variant, {})
		if typeof(book) != TYPE_DICTIONARY:
			continue
		var loaded := {}
		for commodity_variant in (book as Dictionary).keys():
			loaded[str(commodity_variant)] = float((book as Dictionary).get(commodity_variant, 0.0))
		out[str(sector_variant)] = loaded
	return out


static func _float_dict_from_variant(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if typeof(value) != TYPE_DICTIONARY:
		return result
	for key in value.keys():
		result[str(key)] = float(value[key])
	return result

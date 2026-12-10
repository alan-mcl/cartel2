class_name FlightManifest
extends RefCounted

## Snapshot of the current ship's fit, hold, and accepted charters for in-flight UI.


static func build(
	session: GameSession,
	catalog: Catalog,
	missions: MissionSubsystem
) -> Dictionary:
	if session == null or catalog == null:
		return _empty_snapshot("")
	var pilot := _build_pilot(session, catalog)
	var ship := session.get_current_owned_ship()
	if ship == null:
		var empty := _empty_snapshot("")
		empty["pilot"] = pilot
		return empty
	if missions == null:
		missions = MissionSubsystem.new()

	var assembled := ShipAssembler.assemble_owned(catalog, ship)
	var combat_state := session.build_combat_state(assembled)
	var in_flight := not session.world.docked
	var operating := ShipOperations.tick(
		catalog,
		assembled,
		ship,
		0.0,
		{
			"thrust": false,
			"boost": false,
			"in_flight": in_flight,
			"fire": false,
		},
		1,
		combat_state
	)
	var hold_used := session.get_ship_cargo_mass(catalog, ship)
	var hold_capacity := session.get_ship_cargo_capacity(catalog, ship)
	var freight_reserves := missions.committed_freight_reserves_for_ship(ship.id)
	var hold_used_total := hold_used + float(freight_reserves.get("tonnes", 0.0))
	var modules := _build_modules(assembled, ship, operating)
	var passengers := _build_passengers(session, catalog, missions, ship.id)
	var freight := _build_freight(session, catalog, missions, ship.id)
	var freight_lots := _build_freight_lots(catalog, missions, ship.id)
	var scans := _build_other_missions(session, catalog, missions, ship.id)
	var retrievals := _build_retrievals(session, catalog, missions, ship.id)
	var missions_rows: Array = []
	missions_rows.append_array(passengers)
	missions_rows.append_array(freight)
	missions_rows.append_array(scans)
	missions_rows.append_array(retrievals)

	return {
		"ship_name": ship.name,
		"ship_id": ship.id,
		"modules": modules,
		"cargo": _build_cargo(catalog, ship),
		"hold_used_t": hold_used_total,
		"hold_capacity_t": hold_capacity,
		"trade_cargo_mass_t": hold_used,
		"stats": _build_stats(assembled, ship, hold_used_total, hold_capacity),
		"signature": SensorSystem.live_signature(assembled, operating),
		"passengers": passengers,
		"freight": freight,
		"freight_lots": freight_lots,
		"scans": scans,
		"missions": missions_rows,
		"pilot": pilot,
	}


static func _empty_snapshot(ship_name: String) -> Dictionary:
	return {
		"ship_name": ship_name,
		"ship_id": "",
		"modules": [],
		"cargo": [],
		"hold_used_t": 0.0,
		"hold_capacity_t": 0.0,
		"trade_cargo_mass_t": 0.0,
		"stats": {},
		"signature": {},
		"passengers": [],
		"freight": [],
		"freight_lots": [],
		"scans": [],
		"missions": [],
		"pilot": {},
	}


static func _build_pilot(session: GameSession, catalog: Catalog) -> Dictionary:
	var background_id := session.player.background_id
	var background := catalog.get_background(background_id)
	var background_name := str(background.get("name", background_id))
	if background_name.is_empty():
		background_name = background_id
	var ship := session.get_current_owned_ship()
	var current_ship := ship.name if ship != null else ""
	var sanctions: Array = []
	for entry_variant in session.player.sanctions:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		sanctions.append({
			"label": Sanctions.infraction_label(catalog, str(entry.get("infraction_id", ""))),
			"fine": maxi(0, int(entry.get("fine", 0))),
			"line": Sanctions.format_terminal_line(catalog, entry),
		})
	return {
		"callsign": session.player.callsign,
		"portrait_path": session.player.portrait_path,
		"background_id": background_id,
		"background_name": background_name,
		"credits": session.wallet.credits,
		"reputation": session.player.reputation,
		"sanctions_total": Sanctions.total_fine(session.player.sanctions),
		"sanctions": sanctions,
		"credit_outstanding": CommercialCredit.credit_liability(session),
		"nett_worth": CareerWorth.nett_worth(session, catalog),
		"nett_profit": CommercialCredit.published_profit(session),
		"ships_owned": session.fleet.owned_ships.size(),
		"current_ship": current_ship,
		"location": _location_line(session, catalog),
		"gst_date": GalacticCalendar.format_date_only(session.world.gst_seconds),
		"time_mode": CareerTimeMode.display_label(session.career.time_mode),
	}


static func _location_line(session: GameSession, catalog: Catalog) -> String:
	if session.world.in_unspace:
		var unspace_name := str(session.world.location_name).strip_edges()
		return unspace_name if not unspace_name.is_empty() else "Unspace"
	var sector := catalog.get_sector_def(session.world.sector_id)
	var sector_name := session.world.sector_id
	if sector != null and sector.has_source_key("name"):
		sector_name = sector.name
	if session.world.docked:
		var loc := str(session.world.location_name).strip_edges()
		if not loc.is_empty():
			return "%s · %s" % [sector_name, loc]
	return sector_name


static func _build_stats(
	assembled: AssembledShip,
	ship: OwnedShip,
	hold_used_t: float,
	hold_capacity_t: float
) -> Dictionary:
	var hull_max := float(assembled.chassis_hits())
	var hull_current := hull_max
	if ship.combat_hull >= 0.0:
		hull_current = ship.combat_hull
	return {
		"hold_used_t": hold_used_t,
		"hold_capacity_t": hold_capacity_t,
		"power_generation": float(assembled.capacities.get("power_generation", 0.0)),
		"compute_capacity": float(assembled.capacities.get("compute_capacity", 0.0)),
		"life_support_capacity": float(assembled.capacities.get("life_support_capacity", 0.0)),
		"fuel_capacity": float(assembled.capacities.get("fuel_capacity", 0.0)),
		"hull_current": hull_current,
		"hull_max": hull_max,
	}


static func _build_modules(
	assembled: AssembledShip,
	ship: OwnedShip,
	operating: ShipOperatingState = null
) -> Array:
	var rows: Array = []
	for entry_variant in assembled.installed_modules:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var module_data: ModuleDef = entry.get("data", null)
		var module_name := module_data.name if module_data != null else str(entry.get("module_id", ""))
		var category := module_data.category if module_data != null else ""
		var slot := str(entry.get("slot", ""))
		var live := ship.is_slot_powered(slot)
		if operating != null:
			live = operating.is_slot_live(slot)
		rows.append({
			"slot": slot,
			"module_id": str(entry.get("module_id", "")),
			"name": module_name,
			"category": category,
			"powered": live,
			"can_toggle_power": OwnedShip.can_toggle_module_power(category),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("slot", "")) < str(b.get("slot", ""))
	)
	return rows


static func _build_cargo(catalog: Catalog, ship: OwnedShip) -> Array:
	var rows: Array = []
	for commodity_id_variant in ship.cargo.keys():
		var commodity_id := str(commodity_id_variant)
		var qty := ship.get_cargo_count(commodity_id)
		if qty <= 0:
			continue
		var commodity := catalog.get_commodity_def(commodity_id)
		var name := commodity_id
		var mass_each := 0.0
		if commodity != null:
			if commodity.has_source_key("name"):
				name = commodity.name
			if commodity.has_source_key("mass"):
				mass_each = commodity.mass
		rows.append({
			"commodity_id": commodity_id,
			"name": name,
			"quantity": qty,
			"tonnes": mass_each * float(qty),
			"average_cost": ship.average_cargo_cost(commodity_id),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return rows


static func _build_passengers(
	session: GameSession,
	catalog: Catalog,
	missions: MissionSubsystem,
	ship_id: String
) -> Array:
	var rows: Array = []
	for entry_variant in missions.list_accepted():
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("ship_id", "")) != ship_id:
			continue
		rows.append(_passenger_row(session, catalog, entry))
	return rows


static func _mission_tooltip(
	session: GameSession,
	catalog: Catalog,
	entry: Dictionary,
	kind: String
) -> String:
	var origin := _habitat_name(catalog, str(entry.get("origin_habitat_id", "")))
	var ship_name := ""
	if session != null:
		var ship := session.get_owned_ship(str(entry.get("ship_id", "")))
		if ship != null:
			ship_name = ship.name
	var reference_gst := session.world.gst_seconds if session != null else -1.0
	match kind:
		"passenger":
			return CharterTooltipText.format_passenger(entry, "", origin, ship_name)
		"freight":
			return CharterTooltipText.format_freight(entry, "", origin, ship_name)
		"scan":
			return CharterTooltipText.format_scan(entry, "", origin, ship_name, reference_gst, catalog)
		"bounty":
			return CharterTooltipText.format_bounty(entry, "", origin, ship_name, reference_gst, catalog)
		"retrieval":
			return CharterTooltipText.format_retrieval(
				entry, "", origin, ship_name, reference_gst, catalog
			)
		_:
			return ""


static func _build_other_missions(
	session: GameSession,
	catalog: Catalog,
	missions: MissionSubsystem,
	ship_id: String
) -> Array:
	var rows: Array = []
	for entry_variant in missions.list_scan_accepted():
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("ship_id", "")) != ship_id:
			continue
		rows.append(_scan_row(session, catalog, entry))
	for entry_variant in missions.list_bounty_accepted():
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("ship_id", "")) != ship_id:
			continue
		rows.append(_bounty_row(session, catalog, entry))
	return rows


static func _build_retrievals(
	session: GameSession,
	catalog: Catalog,
	missions: MissionSubsystem,
	ship_id: String
) -> Array:
	var rows: Array = []
	for entry_variant in missions.list_retrieval_accepted():
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("ship_id", "")) != ship_id:
			continue
		rows.append(_retrieval_row(session, catalog, entry))
	return rows


static func _build_freight(
	session: GameSession,
	catalog: Catalog,
	missions: MissionSubsystem,
	ship_id: String
) -> Array:
	var rows: Array = []
	for entry_variant in missions.list_freight_accepted():
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("ship_id", "")) != ship_id:
			continue
		rows.append(_freight_row(session, catalog, entry))
	return rows


static func _build_freight_lots(
	catalog: Catalog,
	missions: MissionSubsystem,
	ship_id: String
) -> Array:
	var rows: Array = []
	for entry_variant in missions.list_freight_accepted():
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("ship_id", "")) != ship_id:
			continue
		var name := _freight_lot_name(catalog, entry)
		rows.append({
			"name": name,
			"tonnes": float(entry.get("tonnes", 0.0)),
			"commodity_id": str(entry.get("commodity_id", "")),
		})
	return rows


static func _freight_lot_name(catalog: Catalog, entry: Dictionary) -> String:
	var commodity_id := str(entry.get("commodity_id", "")).strip_edges()
	if not commodity_id.is_empty() and catalog != null:
		var commodity := catalog.get_commodity_def(commodity_id)
		if commodity != null and commodity.has_source_key("name"):
			return commodity.name
		return commodity_id
	var title := str(entry.get("cargo_title", "")).strip_edges()
	if not title.is_empty():
		return title
	return _freight_title(entry)


static func _mission_row_id(kind: String, entry: Dictionary) -> String:
	return "%s:%s" % [kind, str(entry.get("charter_id", "")).strip_edges()]


static func _passenger_row(session: GameSession, catalog: Catalog, entry: Dictionary) -> Dictionary:
	var origin := _habitat_name(catalog, str(entry.get("origin_habitat_id", "")))
	var destination := _destination_label(entry)
	var quantity := int(entry.get("quantity", 0))
	return {
		"id": _mission_row_id("passenger", entry),
		"title": str(entry.get("role_title", "Charter")),
		"route": "%s → %s" % [origin, destination],
		"meta": "%d pax · d%d" % [quantity, int(entry.get("reward", 0))],
		"quantity": quantity,
		"deadline": deadline_text(session, entry),
		"tooltip": _mission_tooltip(session, catalog, entry, "passenger"),
	}


static func _scan_row(session: GameSession, catalog: Catalog, entry: Dictionary) -> Dictionary:
	var origin := _habitat_name(catalog, str(entry.get("origin_habitat_id", "")))
	var site := str(entry.get("site_label", ""))
	return {
		"id": _mission_row_id("scan", entry),
		"title": str(entry.get("designation", "Scan")),
		"route": "%s → %s → %s" % [origin, site, origin],
		"meta": VolatileTranslation.charter_manifest_meta(entry, true),
		"deadline": deadline_text(session, entry),
		"tooltip": _mission_tooltip(session, catalog, entry, "scan"),
	}


static func _bounty_row(session: GameSession, catalog: Catalog, entry: Dictionary) -> Dictionary:
	var origin := _habitat_name(catalog, str(entry.get("origin_habitat_id", "")))
	var site := str(entry.get("site_label", ""))
	return {
		"id": _mission_row_id("bounty", entry),
		"title": "Bounty: %s" % str(entry.get("target_callsign", "Target")),
		"route": "%s → %s → %s" % [origin, site, origin],
		"meta": VolatileTranslation.charter_manifest_meta(entry, false),
		"deadline": deadline_text(session, entry),
		"tooltip": _mission_tooltip(session, catalog, entry, "bounty"),
	}


static func _retrieval_row(session: GameSession, catalog: Catalog, entry: Dictionary) -> Dictionary:
	var origin := _habitat_name(catalog, str(entry.get("origin_habitat_id", "")))
	var site := str(entry.get("site_label", ""))
	return {
		"id": _mission_row_id("retrieval", entry),
		"title": str(entry.get("specimen_label", entry.get("designation", "Retrieval"))),
		"route": "%s → %s → %s" % [origin, site, origin],
		"meta": "d%d" % int(entry.get("reward", 0)),
		"deadline": deadline_text(session, entry),
		"tooltip": _mission_tooltip(session, catalog, entry, "retrieval"),
	}


static func _freight_row(session: GameSession, catalog: Catalog, entry: Dictionary) -> Dictionary:
	var origin := _habitat_name(catalog, str(entry.get("origin_habitat_id", "")))
	var destination := _destination_label(entry)
	var title := _freight_title(entry)
	return {
		"id": _mission_row_id("freight", entry),
		"title": title,
		"route": "%s → %s" % [origin, destination],
		"meta": "%.1f t · d%d" % [float(entry.get("tonnes", 0.0)), int(entry.get("reward", 0))],
		"deadline": deadline_text(session, entry),
		"tooltip": _mission_tooltip(session, catalog, entry, "freight"),
	}


static func deadline_text(session: GameSession, entry: Dictionary) -> String:
	if entry.has("deadline_gst"):
		var remaining := float(entry.get("deadline_gst", 0.0)) - session.world.gst_seconds
		if remaining <= 0.0:
			return "Past deadline"
		return GalacticCalendar.format_countdown(remaining)
	var hours := int(entry.get("deadline_hours", 0))
	if hours <= 0:
		return ""
	return "Within %d h" % hours


static func _habitat_name(catalog: Catalog, habitat_id: String) -> String:
	if habitat_id.is_empty():
		return "-"
	var habitat := catalog.get_habitat(habitat_id)
	if habitat.is_empty():
		return habitat_id
	return str(habitat.get("name", habitat_id))


static func _destination_label(entry: Dictionary) -> String:
	return str(entry.get("destination_name", ""))


static func _freight_title(entry: Dictionary) -> String:
	var title := str(entry.get("cargo_title", "")).strip_edges()
	if not title.is_empty():
		return title
	var description := str(entry.get("description", "")).strip_edges()
	if description.is_empty():
		return "Freight"
	var newline := description.find("\n")
	if newline >= 0:
		return description.substr(0, newline).strip_edges()
	return description

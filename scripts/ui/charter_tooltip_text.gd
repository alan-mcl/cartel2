class_name CharterTooltipText
extends RefCounted

const BULLET := "• "

const KIND_PASSENGER := "passenger"
const KIND_FREIGHT := "freight"
const KIND_SCAN := "scan"
const KIND_RETRIEVAL := "retrieval"
const KIND_BOUNTY := "bounty"


static func format_passenger(
	entry: Dictionary,
	extra: String = "",
	accepted_origin: String = "",
	accepted_ship: String = ""
) -> String:
	return format(KIND_PASSENGER, entry, extra, accepted_origin, accepted_ship)


static func format_freight(
	entry: Dictionary,
	extra: String = "",
	accepted_origin: String = "",
	accepted_ship: String = ""
) -> String:
	return format(KIND_FREIGHT, entry, extra, accepted_origin, accepted_ship)


static func format_scan(
	entry: Dictionary,
	extra: String = "",
	accepted_origin: String = "",
	accepted_ship: String = "",
	reference_gst: float = -1.0,
	catalog: Catalog = null
) -> String:
	return format(KIND_SCAN, entry, extra, accepted_origin, accepted_ship, reference_gst, catalog)


static func format_retrieval(
	entry: Dictionary,
	extra: String = "",
	accepted_origin: String = "",
	accepted_ship: String = "",
	reference_gst: float = -1.0,
	catalog: Catalog = null
) -> String:
	return format(KIND_RETRIEVAL, entry, extra, accepted_origin, accepted_ship, reference_gst, catalog)


static func format_bounty(
	entry: Dictionary,
	extra: String = "",
	accepted_origin: String = "",
	accepted_ship: String = "",
	reference_gst: float = -1.0,
	catalog: Catalog = null
) -> String:
	return format(
		KIND_BOUNTY,
		entry,
		extra,
		accepted_origin,
		accepted_ship,
		reference_gst,
		catalog
	)


static func format(
	kind: String,
	entry: Dictionary,
	extra: String = "",
	accepted_origin: String = "",
	accepted_ship: String = "",
	reference_gst: float = -1.0,
	catalog: Catalog = null
) -> String:
	match kind:
		KIND_PASSENGER:
			return _build_passenger(entry, extra, accepted_origin, accepted_ship)
		KIND_FREIGHT:
			return _build_freight(entry, extra, accepted_origin, accepted_ship)
		KIND_SCAN:
			return _build_scan(entry, extra, accepted_origin, accepted_ship, reference_gst, catalog)
		KIND_RETRIEVAL:
			return _build_retrieval(entry, extra, accepted_origin, accepted_ship, reference_gst, catalog)
		KIND_BOUNTY:
			return _build_bounty(entry, extra, accepted_origin, accepted_ship, reference_gst, catalog)
		_:
			return ""


static func _build_passenger(
	entry: Dictionary,
	extra: String,
	accepted_origin: String,
	accepted_ship: String
) -> String:
	var lines: PackedStringArray = PackedStringArray()

	var title := str(entry.get("role_title", "Charter")).strip_edges()
	if not title.is_empty():
		lines.append(title)

	var contract := _passenger_contract_line(entry, accepted_origin, accepted_ship)
	if not contract.is_empty():
		_append_section(lines, contract)

	var description := str(entry.get("description", "")).strip_edges()
	if not description.is_empty():
		_append_section(lines, description)

	_append_deadline_early_route_and_requirements(
		lines,
		entry,
		-1.0,
		true,
		_passenger_requirement_lines(entry)
	)

	_append_extra(lines, extra)
	return "\n".join(lines)


static func _build_freight(
	entry: Dictionary,
	extra: String,
	accepted_origin: String,
	accepted_ship: String
) -> String:
	var lines: PackedStringArray = PackedStringArray()

	var title := _freight_title(entry)
	if not title.is_empty():
		lines.append(title)

	var description := str(entry.get("description", "")).strip_edges()
	if not description.is_empty() and description != title:
		_append_section(lines, description)

	var contract := _freight_contract_line(entry, accepted_origin, accepted_ship)
	if not contract.is_empty():
		_append_section(lines, contract)

	_append_deadline_early_route_and_requirements(
		lines,
		entry,
		-1.0,
		true,
		_freight_requirement_lines(entry)
	)

	_append_extra(lines, extra)
	return "\n".join(lines)


static func _build_scan(
	entry: Dictionary,
	extra: String,
	accepted_origin: String,
	accepted_ship: String,
	reference_gst: float,
	catalog: Catalog
) -> String:
	var lines: PackedStringArray = PackedStringArray()

	var title := str(entry.get("designation", "Survey")).strip_edges()
	if not title.is_empty():
		lines.append(title)

	var contract := _scan_contract_line(entry, accepted_origin, accepted_ship, catalog)
	if not contract.is_empty():
		_append_section(lines, contract)

	var description := str(entry.get("description", "")).strip_edges()
	if not description.is_empty():
		_append_section(lines, description)

	var site_kind := _scan_site_kind_line(entry, catalog)
	if not site_kind.is_empty():
		_append_section(lines, site_kind)

	_append_section(lines, "Fly to the site, active-scan the contracted contact, then dock back at origin.")

	_append_deadline_early_route_and_requirements(
		lines,
		entry,
		reference_gst,
		false,
		_scan_requirement_lines(entry)
	)

	_append_extra(lines, extra)
	return "\n".join(lines)


static func _build_retrieval(
	entry: Dictionary,
	extra: String,
	accepted_origin: String,
	accepted_ship: String,
	reference_gst: float,
	catalog: Catalog
) -> String:
	var lines: PackedStringArray = PackedStringArray()

	var title := str(entry.get("specimen_label", entry.get("designation", "Retrieval"))).strip_edges()
	if not title.is_empty():
		lines.append(title)

	var contract := _scan_contract_line(entry, accepted_origin, accepted_ship, catalog)
	if not contract.is_empty():
		_append_section(lines, contract)

	var description := str(entry.get("description", "")).strip_edges()
	if not description.is_empty():
		_append_section(lines, description)

	var site_kind := _retrieval_site_kind_line(entry)
	if not site_kind.is_empty():
		_append_section(lines, site_kind)

	_append_section(
		lines,
		"Fly to the site, lock the specimen, launch a retrieval drone, and return with the sample to origin."
	)

	var deadline := _deadline_line(entry, reference_gst)
	if not deadline.is_empty():
		_append_section(lines, deadline)
	_append_early_finish_bonus(lines)

	_append_section(lines, "Requirements")
	lines.append(BULLET + "Docked ship at posting habitat")
	lines.append(BULLET + "Retrieval drone fitted with at least one stowed round")
	var min_reputation := int(entry.get("min_reputation", 0))
	if min_reputation > 0:
		lines.append(BULLET + "Reputation %d" % min_reputation)
	var share_reqs := PackedStringArray()
	_append_shareholding_requirement(share_reqs, entry)
	for req in share_reqs:
		lines.append(BULLET + req)

	_append_extra(lines, extra)
	return "\n".join(lines)


static func _build_bounty(
	entry: Dictionary,
	extra: String,
	accepted_origin: String,
	accepted_ship: String,
	reference_gst: float,
	_catalog: Catalog
) -> String:
	var lines: PackedStringArray = PackedStringArray()

	var title := str(entry.get("target_callsign", "Target")).strip_edges()
	if not title.is_empty():
		lines.append(title)

	var contract := _bounty_contract_line(entry, accepted_origin, accepted_ship)
	if not contract.is_empty():
		_append_section(lines, contract)

	var description := str(entry.get("description", "")).strip_edges()
	if not description.is_empty():
		_append_section(lines, description)

	var hull := str(entry.get("target_name", "")).strip_edges()
	if not hull.is_empty():
		_append_section(lines, "Target hull: %s" % hull)

	var n_label := VolatileTranslation.n_space_label(int(entry.get("volatile_n", 4)))
	_append_section(
		lines,
		"Outbound and return hops use a temporary %s translation." % n_label
	)

	_append_section(lines, "Fly to the volatile site, destroy the target, then dock back at origin.")

	var deadline := _deadline_line(entry, reference_gst)
	if not deadline.is_empty():
		_append_section(lines, deadline)
	_append_early_finish_bonus(lines)

	var share_reqs := PackedStringArray()
	_append_shareholding_requirement(share_reqs, entry)
	if not share_reqs.is_empty():
		_append_section(lines, "Requirements")
		for req in share_reqs:
			lines.append(BULLET + req)

	_append_extra(lines, extra)
	return "\n".join(lines)


static func _append_deadline_early_route_and_requirements(
	lines: PackedStringArray,
	entry: Dictionary,
	reference_gst: float,
	include_suggested_route: bool,
	requirements: PackedStringArray
) -> void:
	var deadline := _deadline_line(entry, reference_gst)
	if not deadline.is_empty():
		_append_section(lines, deadline)
	_append_early_finish_bonus(lines)
	if include_suggested_route:
		var suggested := _suggested_route_line(entry)
		if not suggested.is_empty():
			_append_section(lines, suggested)
	if not requirements.is_empty():
		_append_section(lines, "Requirements")
		for req_line in requirements:
			lines.append(BULLET + req_line)


static func _append_extra(lines: PackedStringArray, extra: String) -> void:
	var extra_trimmed := extra.strip_edges()
	if not extra_trimmed.is_empty():
		_append_section(lines, extra_trimmed)


static func _append_early_finish_bonus(lines: PackedStringArray) -> void:
	_append_section(
		lines,
		"Dock in the first half of the contract window for a 25% early bonus (on-time only)."
	)


static func _bounty_contract_line(
	entry: Dictionary,
	accepted_origin: String,
	accepted_ship: String
) -> String:
	var site := str(entry.get("site_label", "")).strip_edges()
	var reward := int(entry.get("reward", 0))
	var origin := accepted_origin.strip_edges()
	var ship := accepted_ship.strip_edges()
	if not origin.is_empty() and not ship.is_empty():
		return "%s → %s → %s · %s · d%d" % [origin, site, origin, ship, reward]
	var parts: PackedStringArray = PackedStringArray()
	if not site.is_empty():
		parts.append(site)
	parts.append("d%d" % reward)
	return " · ".join(parts)


static func _passenger_contract_line(
	entry: Dictionary,
	accepted_origin: String,
	accepted_ship: String
) -> String:
	var destination := str(entry.get("destination_name", "")).strip_edges()
	var reward := int(entry.get("reward", 0))
	var quantity := int(entry.get("quantity", 0))
	var origin := accepted_origin.strip_edges()
	var ship := accepted_ship.strip_edges()
	if not origin.is_empty() and not ship.is_empty():
		return "%s → %s · %s · d%d" % [origin, destination, ship, reward]
	var parts: PackedStringArray = PackedStringArray()
	if not destination.is_empty():
		parts.append(destination)
	if quantity > 0:
		parts.append("%d pax" % quantity)
	parts.append("d%d" % reward)
	var corp := str(entry.get("corporation_name", "")).strip_edges()
	if not corp.is_empty():
		parts.append(corp)
	return " · ".join(parts)


static func _freight_contract_line(
	entry: Dictionary,
	accepted_origin: String,
	accepted_ship: String
) -> String:
	var destination := str(entry.get("destination_name", "")).strip_edges()
	var reward := int(entry.get("reward", 0))
	var tonnes := float(entry.get("tonnes", 0.0))
	var origin := accepted_origin.strip_edges()
	var ship := accepted_ship.strip_edges()
	if not origin.is_empty() and not ship.is_empty():
		return "%s → %s · %s · d%d" % [origin, destination, ship, reward]
	var parts: PackedStringArray = PackedStringArray()
	if not destination.is_empty():
		parts.append(destination)
	parts.append("%.1f t" % tonnes)
	parts.append("d%d" % reward)
	return " · ".join(parts)


static func _scan_contract_line(
	entry: Dictionary,
	accepted_origin: String,
	accepted_ship: String,
	catalog: Catalog
) -> String:
	var site := str(entry.get("site_label", "")).strip_edges()
	var reward := int(entry.get("reward", 0))
	var origin := accepted_origin.strip_edges()
	var ship := accepted_ship.strip_edges()
	if origin.is_empty() and catalog != null:
		var habitat_id := str(entry.get("origin_habitat_id", ""))
		if not habitat_id.is_empty():
			var habitat := catalog.get_habitat(habitat_id)
			origin = str(habitat.get("name", habitat_id)).strip_edges()
	if not origin.is_empty() and not ship.is_empty():
		return "%s → %s → %s · %s · d%d" % [origin, site, origin, ship, reward]
	if not origin.is_empty():
		return "%s → %s → %s · d%d" % [origin, site, origin, reward]
	var parts: PackedStringArray = PackedStringArray()
	if not site.is_empty():
		parts.append(site)
	parts.append("d%d" % reward)
	return " · ".join(parts)


static func _scan_site_kind_line(entry: Dictionary, catalog: Catalog) -> String:
	var target_kind := str(entry.get("target_kind", ""))
	if target_kind == "planet":
		var sector_id := str(entry.get("destination_sector_id", ""))
		var sector_name := sector_id
		if catalog != null and not sector_id.is_empty():
			var sector := catalog.get_sector_def(sector_id)
			if sector != null and sector.has_source_key("name"):
				sector_name = sector.name
			else:
				sector_name = sector_id
		return "In-system survey: %s." % sector_name
	if target_kind.is_empty():
		return ""
	var n_label := VolatileTranslation.n_space_label(int(entry.get("volatile_n", 4)))
	return "Volatile survey site (temporary %s translation)." % n_label


static func _retrieval_site_kind_line(entry: Dictionary) -> String:
	var n_label := VolatileTranslation.n_space_label(int(entry.get("volatile_n", 4)))
	return "Volatile retrieval site (temporary %s translation)." % n_label


static func _scan_requirement_lines(entry: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	out.append("Docked ship at posting habitat")
	out.append("Active target scan on site")
	var min_reputation := int(entry.get("min_reputation", 0))
	if min_reputation > 0:
		out.append("Reputation %d" % min_reputation)
	_append_shareholding_requirement(out, entry)
	return out


static func _append_shareholding_requirement(out: PackedStringArray, entry: Dictionary) -> void:
	var minimum := int(entry.get("min_shares", 0))
	if minimum <= 0:
		return
	var corp := str(entry.get("corporation_name", "")).strip_edges()
	if corp.is_empty():
		corp = str(entry.get("corporation_id", "")).strip_edges()
	if corp.is_empty():
		out.append("%d+ shares in posting corporation" % minimum)
	else:
		out.append("%d+ shares in %s" % [minimum, corp])


static func _freight_title(entry: Dictionary) -> String:
	var title := str(entry.get("cargo_title", "")).strip_edges()
	if not title.is_empty():
		return title
	var description := str(entry.get("description", "")).strip_edges()
	if description.is_empty():
		return ""
	var newline := description.find("\n")
	if newline >= 0:
		return description.substr(0, newline).strip_edges()
	return description


static func _deadline_line(entry: Dictionary, reference_gst: float = -1.0) -> String:
	if entry.has("deadline_gst") and reference_gst >= 0.0:
		var remaining := float(entry.get("deadline_gst", 0.0)) - reference_gst
		if remaining <= 0.0:
			return "Past deadline"
		return "%s remaining" % GalacticCalendar.format_duration(remaining)
	var hours := int(entry.get("deadline_hours", 0))
	if hours <= 0:
		return ""
	return "Within %d h" % hours


static func _suggested_route_line(entry: Dictionary) -> String:
	var hops := int(entry.get("hops", 1))
	if hops <= 1:
		return ""
	var via := str(entry.get("via_label", ""))
	if via.strip_edges().is_empty():
		return "Suggested route: %d hops" % hops
	return "Suggested route: %d hops%s" % [hops, via]


static func _passenger_requirement_lines(entry: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	out.append("%s life support" % _life_support_tier_display(str(entry.get("life_support", "spartan"))))
	if PassengerCharters.requires_habitat_life_support(entry):
		out.append("Habitat life support")
	var quantity := int(entry.get("quantity", 0))
	if quantity > 0:
		out.append("%d passenger seats" % quantity)
	var min_reputation := int(entry.get("min_reputation", 0))
	if min_reputation > 0:
		out.append("Reputation %d" % min_reputation)
	if bool(entry.get("requires_player_affiliation", false)):
		var corp := str(entry.get("corporation_name", "")).strip_edges()
		if corp.is_empty():
			corp = str(entry.get("corporation_id", "")).strip_edges()
		if corp.is_empty():
			out.append("Principal shareholder in posting corporation (20 shares)")
		else:
			out.append("Principal shareholder in %s (20 shares)" % corp)
	_append_shareholding_requirement(out, entry)
	return out


static func _freight_requirement_lines(entry: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var caps: Variant = entry.get("requires_capabilities", [])
	if typeof(caps) == TYPE_ARRAY and not caps.is_empty():
		for cap_variant in caps:
			out.append(CargoRequirements.requirement_label(str(cap_variant)))
	else:
		out.append("Dry hold")
	var tonnes := float(entry.get("tonnes", 0.0))
	if tonnes > 0.001:
		out.append("%.1f t cargo" % tonnes)
	var ls_seats := int(entry.get("life_support_seats", 0))
	if ls_seats > 0:
		out.append("%d life support seats" % ls_seats)
	var compute_cu := float(entry.get("compute_demand", 0.0))
	if compute_cu > 0.001:
		out.append("%.1f CU" % compute_cu)
	var power_mw := float(entry.get("power_demand", 0.0))
	if power_mw > 0.001:
		out.append("%.1f MW" % power_mw)
	var min_reputation := int(entry.get("min_reputation", 0))
	if min_reputation > 0:
		out.append("Reputation %d" % min_reputation)
	return out


static func _life_support_tier_display(tier: String) -> String:
	match tier:
		"luxury":
			return "Luxury"
		"comfort":
			return "Comfort"
		_:
			return "Spartan"


static func _append_section(lines: PackedStringArray, text: String) -> void:
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		return
	if not lines.is_empty():
		lines.append("")
	lines.append(trimmed)
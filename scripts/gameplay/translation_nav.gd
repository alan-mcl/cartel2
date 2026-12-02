class_name TranslationNav
extends RefCounted

const ACCURACY_MIN := 1.0
const ACCURACY_MAX := 99.0

const N_DEPTH_EXPONENT := 1.85
const N_DEPTH_BASE_PENALTY := 0.42

const STABILITY_RANDOM_MAX := 6.0
const STABILITY_COMPUTE_FLOOR := 0.55


static func max_n_for_nav_rating(nav_rating: float) -> int:
	if nav_rating >= 95.0:
		return 9
	if nav_rating >= 85.0:
		return 8
	if nav_rating >= 75.0:
		return 7
	if nav_rating >= 65.0:
		return 6
	if nav_rating >= 55.0:
		return 5
	return 4


static func max_public_catalog_n() -> int:
	return 6


static func duration_scale_for_n(n: int) -> float:
	var depth := maxf(0.0, float(n) - 4.0)
	return pow(0.1, depth / 5.0)


static func lump_seconds_for_route(friction: int, n: int) -> float:
	return float(friction) * Catalog.ROUTE_SECONDS_PER_FRICTION * duration_scale_for_n(n)


static func nav_stats_from_ship(assembled: AssembledShip, catalog: Catalog) -> Dictionary:
	var rating := 0.0
	var capacity := 0.0
	if assembled == null or catalog == null:
		return {"nav_rating": rating, "translation_capacity": capacity}

	for entry_variant in assembled.modules_in_category("navigation"):
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var module_id := str(entry_variant.get("module_id", ""))
		if module_id.is_empty():
			continue
		var module_def := catalog.get_module_def(module_id)
		if module_def == null:
			continue
		var module_rating := float(module_def.nav_rating)
		if module_rating <= 0.0:
			continue
		if module_rating > rating:
			rating = module_rating
			capacity = float(module_def.translation_capacity)

	return {"nav_rating": rating, "translation_capacity": int(capacity)}


static func list_offered_translations(
	catalog: Catalog,
	source_sector_id: String,
	assembled: AssembledShip,
	player_library: Array,
	session: GameSession = null
) -> Array:
	if catalog == null or source_sector_id.is_empty():
		return []

	var stats := nav_stats_from_ship(assembled, catalog)
	var nav_rating := float(stats.get("nav_rating", 0.0))
	var capacity := int(stats.get("translation_capacity", 0))
	if nav_rating <= 0.0 or capacity <= 0:
		return []

	var all_from := catalog.list_translations_from(source_sector_id)
	var public_4: Array = []
	var higher: Array = []
	for record_variant in all_from:
		if typeof(record_variant) != TYPE_DICTIONARY:
			continue
		var record: Dictionary = record_variant
		if int(record.get("n", 0)) == 4:
			public_4.append(record)
		else:
			higher.append(record)

	higher.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var ln := int(left.get("n", 99))
		var rn := int(right.get("n", 99))
		if ln != rn:
			return ln < rn
		return float(left.get("ease", 0.0)) > float(right.get("ease", 0.0))
	)

	var selected: Array = public_4.duplicate()
	var max_n := max_n_for_nav_rating(nav_rating)
	var eligible_higher: Array = []
	for record_variant in higher:
		if typeof(record_variant) != TYPE_DICTIONARY:
			continue
		var record: Dictionary = record_variant
		var record_n := int(record.get("n", 0))
		if record_n <= max_n and record_n <= max_public_catalog_n():
			eligible_higher.append(record)

	var slots_left := maxi(0, capacity - public_4.size())
	for index in mini(slots_left, eligible_higher.size()):
		selected.append(eligible_higher[index])

	var public_keys := _translation_key_set(selected)
	for entry_variant in player_library:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var record := resolve_library_translation(catalog, source_sector_id, entry_variant)
		if record.is_empty():
			continue
		if _contains_translation(selected, record):
			continue
		selected.append(record)

	selected.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_label := str(left.get("label", left.get("target", "")))
		var right_label := str(right.get("label", right.get("target", "")))
		if left_label != right_label:
			return left_label < right_label
		return int(left.get("n", 99)) < int(right.get("n", 99))
	)

	var offered: Array = []
	for record_variant in selected:
		if typeof(record_variant) != TYPE_DICTIONARY:
			continue
		var record: Dictionary = record_variant
		var accuracy := compute_accuracy(nav_rating, int(record.get("n", 4)), float(record.get("ease", 0.5)))
		var duration_seconds := translation_duration_seconds(record)
		var from_library := not public_keys.has(_library_key(record))
		offered.append({
			"translation": record,
			"accuracy": accuracy,
			"duration_seconds": duration_seconds,
			"library": from_library,
			"private_library": from_library and int(record.get("n", 4)) > max_public_catalog_n(),
		})

	if session != null:
		var existing_translations: Array = []
		for offer_variant in offered:
			if typeof(offer_variant) != TYPE_DICTIONARY:
				continue
			existing_translations.append(offer_variant.get("translation", {}))
		for volatile_mapping_variant in VolatileTranslation.outbound_offers(session, source_sector_id):
			if typeof(volatile_mapping_variant) != TYPE_DICTIONARY:
				continue
			var volatile_mapping: Dictionary = volatile_mapping_variant
			if _contains_translation(existing_translations, volatile_mapping):
				continue
			var accuracy := compute_accuracy(
				nav_rating,
				int(volatile_mapping.get("n", 4)),
				float(volatile_mapping.get("ease", 0.5))
			)
			var duration_seconds := translation_duration_seconds(volatile_mapping)
			offered.append({
				"translation": volatile_mapping,
				"accuracy": accuracy,
				"duration_seconds": duration_seconds,
				"volatile": true,
			})

	return offered


static func list_volatile_site_offers(
	session: GameSession,
	catalog: Catalog,
	volatile_sector_id: String,
	assembled: AssembledShip
) -> Array:
	if session == null or catalog == null or not VolatileTranslation.is_volatile_sector_id(volatile_sector_id):
		return []
	var stats := nav_stats_from_ship(assembled, catalog)
	var nav_rating := float(stats.get("nav_rating", 0.0))
	if nav_rating <= 0.0:
		return []
	var mapping := VolatileTranslation.return_offer(session, catalog, volatile_sector_id)
	if mapping.is_empty():
		return []
	var accuracy := compute_accuracy(
		nav_rating,
		int(mapping.get("n", 4)),
		float(mapping.get("ease", 0.5))
	)
	var duration_seconds := translation_duration_seconds(mapping)
	return [{
		"translation": mapping,
		"accuracy": accuracy,
		"duration_seconds": duration_seconds,
		"volatile_return": true,
	}]


static func filter_beacon_offers(offers: Array, beacon_destination: String) -> Array:
	if beacon_destination.is_empty():
		return offers
	var filtered: Array = []
	for offer_variant in offers:
		if typeof(offer_variant) != TYPE_DICTIONARY:
			continue
		var offer: Dictionary = offer_variant
		if bool(offer.get("volatile", false)):
			filtered.append(offer)
			continue
		var translation: Dictionary = offer.get("translation", {})
		if int(translation.get("n", 0)) != 4:
			continue
		if str(translation.get("target", "")) != beacon_destination:
			continue
		filtered.append(offer)
	return filtered


static func translation_duration_seconds(translation: Dictionary) -> float:
	if translation.is_empty():
		return 0.0
	var entry := float(translation.get("entry_seconds", 0.0))
	var exit := float(translation.get("exit_seconds", 0.0))
	return entry + exit


static func compute_accuracy(nav_rating: float, n: int, ease: float) -> float:
	var ease_clamped := clampf(ease, 0.0, 1.0)
	if n <= 4:
		return clampf(
			72.0 + nav_rating * 0.22 + ease_clamped * 12.0,
			ACCURACY_MIN,
			ACCURACY_MAX
		)

	var depth := maxf(0.0, float(n) - 4.0)
	var depth_penalty := pow(N_DEPTH_BASE_PENALTY, depth * N_DEPTH_EXPONENT)
	var rating_factor := clampf(0.45 + nav_rating / 180.0, 0.0, 1.0)
	var ease_factor := clampf(0.25 + ease_clamped * 0.75, 0.0, 1.0)
	var raw := rating_factor * ease_factor * depth_penalty
	return clampf(raw * 100.0, ACCURACY_MIN, ACCURACY_MAX)


static func roll_stability(
	accuracy: float,
	n: int,
	operating_state: ShipOperatingState,
	assembled: AssembledShip,
	combat_state: ShipCombatState,
	rng: RandomNumberGenerator = null
) -> float:
	var accuracy_norm := clampf(accuracy / 100.0, 0.0, 1.0)
	var depth := maxf(0.0, float(n) - 4.0)
	var n_factor := 1.0 if depth <= 0.0 else pow(0.38, depth * 1.6)

	var compute_scale := 1.0
	if operating_state != null and operating_state.compute_capacity > 0.0:
		var demand := operating_state.compute_demand
		var capacity := operating_state.compute_capacity
		if demand > capacity:
			compute_scale = clampf(capacity / demand, STABILITY_COMPUTE_FLOOR, 1.0)

	var integrity_scale := 1.0
	if assembled != null and combat_state != null:
		var base_cu := float(assembled.capacities.get("compute_capacity", 0.0))
		if base_cu > 0.0:
			var remaining := base_cu - combat_state.compute_integrity_lost
			integrity_scale = clampf(remaining / base_cu, 0.0, 1.0)

	var base := accuracy_norm * n_factor * compute_scale * integrity_scale
	base *= 100.0

	var spread := STABILITY_RANDOM_MAX * (1.05 - accuracy_norm)
	if rng == null:
		base += randf_range(-spread, spread)
	else:
		base += rng.randf_range(-spread, spread)

	return clampf(base, ACCURACY_MIN, ACCURACY_MAX)


static func destination_display_label(catalog: Catalog, sector_id: String) -> String:
	if catalog == null or sector_id.is_empty():
		return sector_id
	if VolatileTranslation.is_volatile_sector_id(sector_id):
		return "Survey site"
	var sector := catalog.get_sector_def(sector_id)
	if sector == null:
		return sector_id
	var label := sector.planet_name
	if label.is_empty():
		label = sector.name if sector.has_source_key("name") else sector_id
	return label


static func local_system_tab_title(catalog: Catalog, sector_id: String) -> String:
	if catalog == null or sector_id.is_empty():
		return "Local star system"
	var sector := catalog.get_sector_def(sector_id)
	var star_system := "" if sector == null else sector.star_system.strip_edges()
	if star_system.is_empty():
		return "Local star system"
	if star_system.ends_with(" System"):
		return star_system
	return "%s System" % star_system


static func sector_destination_blurb(catalog: Catalog, sector_id: String) -> String:
	if catalog == null or sector_id.is_empty() or VolatileTranslation.is_volatile_sector_id(sector_id):
		return ""
	var sector := catalog.get_sector_def(sector_id)
	if sector == null:
		return ""

	var description := sector.description.strip_edges()
	if not description.is_empty():
		return description

	var climate := sector.climate.strip_edges()
	var classification := sector.classification.strip_edges()
	var star_system := sector.star_system.strip_edges()

	var summary := ""
	if not climate.is_empty() and not classification.is_empty():
		summary = "%s %s" % [climate, classification]
	elif not classification.is_empty():
		summary = classification
	elif not climate.is_empty():
		summary = climate

	if not summary.is_empty() and not star_system.is_empty():
		return "%s · %s" % [summary, star_system]
	if not summary.is_empty():
		return summary
	return star_system


static func same_star_system(catalog: Catalog, sector_a: String, sector_b: String) -> bool:
	if catalog == null or sector_a.is_empty() or sector_b.is_empty():
		return false
	var def_a := catalog.get_sector_def(sector_a)
	var def_b := catalog.get_sector_def(sector_b)
	var sys_a := "" if def_a == null else def_a.star_system
	var sys_b := "" if def_b == null else def_b.star_system
	return not sys_a.is_empty() and sys_a == sys_b


static func group_offered_translations(
	catalog: Catalog,
	source_sector_id: String,
	offers: Array
) -> Dictionary:
	var local_by_dest: Dictionary = {}
	var other_by_dest: Dictionary = {}
	var volatile_by_dest: Dictionary = {}

	for offer_variant in offers:
		if typeof(offer_variant) != TYPE_DICTIONARY:
			continue
		var offer: Dictionary = offer_variant
		var translation: Dictionary = offer.get("translation", {})
		var dest_id := str(translation.get("target", ""))
		if dest_id.is_empty():
			continue
		var bucket: Dictionary
		if VolatileTranslation.is_volatile_sector_id(dest_id):
			bucket = volatile_by_dest
		elif same_star_system(catalog, source_sector_id, dest_id):
			bucket = local_by_dest
		else:
			bucket = other_by_dest
		var row_label := str(translation.get("label", ""))
		if row_label.is_empty():
			row_label = destination_display_label(catalog, dest_id)
		var row_description := str(translation.get("description", "")).strip_edges()
		if row_description.is_empty():
			if VolatileTranslation.is_volatile_sector_id(dest_id):
				row_description = VolatileTranslation.DEFAULT_DESTINATION_DESCRIPTION
			else:
				row_description = sector_destination_blurb(catalog, dest_id)
		if not bucket.has(dest_id):
			bucket[dest_id] = {
				"destination_id": dest_id,
				"label": row_label,
				"description": row_description,
				"by_n": {},
			}
		var row: Dictionary = bucket[dest_id]
		var by_n: Dictionary = row.get("by_n", {})
		var n := int(translation.get("n", 4))
		by_n[n] = offer
		row["by_n"] = by_n

	return {
		"local": _sorted_destination_rows(local_by_dest),
		"other": _sorted_destination_rows(other_by_dest),
		"volatile": _sorted_destination_rows(volatile_by_dest),
	}


static func is_library_offer(offer: Dictionary) -> bool:
	if offer.is_empty():
		return false
	if bool(offer.get("library", false)) or bool(offer.get("private_library", false)):
		return true
	var translation: Dictionary = offer.get("translation", {})
	return bool(translation.get("library_private", false))


static func format_cell_summary(
	accuracy: float,
	duration_seconds: float,
	translation: Dictionary = {}
) -> String:
	if bool(translation.get("volatile", false)):
		var entry := VolatileTranslation.lag_seconds(translation, "entry_seconds")
		var exit := VolatileTranslation.lag_seconds(translation, "exit_seconds")
		return "%d%%\nEntry %s\nExit %s" % [
			int(round(accuracy)),
			GalacticCalendar.format_duration(entry),
			GalacticCalendar.format_duration(exit),
		]
	var duration_text := GalacticCalendar.format_duration(duration_seconds)
	return "%d%%\n%s" % [int(round(accuracy)), duration_text]


static func format_offer_cell_summary(offer: Dictionary) -> String:
	if offer.is_empty():
		return ""
	var translation: Dictionary = offer.get("translation", {})
	var body := format_cell_summary(
		float(offer.get("accuracy", 0.0)),
		float(offer.get("duration_seconds", 0.0)),
		translation
	)
	if not is_library_offer(offer):
		return body
	var solution := int(translation.get("solution", 0))
	if solution != 0:
		return "Library · sol. %d\n%s" % [solution, body]
	return "Library\n%s" % body


static func format_lag_pair(translation: Dictionary) -> String:
	var entry := VolatileTranslation.lag_seconds(translation, "entry_seconds")
	var exit := VolatileTranslation.lag_seconds(translation, "exit_seconds")
	return "Entry lag %s, exit lag %s." % [
		GalacticCalendar.format_duration(entry),
		GalacticCalendar.format_duration(exit),
	]


static func _sorted_destination_rows(by_dest: Dictionary) -> Array:
	var rows: Array = []
	for dest_id in by_dest.keys():
		rows.append(by_dest[dest_id])
	rows.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return str(left.get("label", "")) < str(right.get("label", ""))
	)
	return rows


static func format_offer_line(translation: Dictionary, accuracy: float, duration_seconds: float) -> String:
	var solution := int(translation.get("solution", 0))
	var label := str(translation.get("label", translation.get("target", "")))
	var n := int(translation.get("n", 4))
	var duration_text := GalacticCalendar.format_duration(duration_seconds)
	return "%d: %s via %d-space, Accuracy %d%%, expected duration %s" % [
		solution,
		label,
		n,
		int(round(accuracy)),
		duration_text,
	]


static func resolve_library_translation(
	catalog: Catalog,
	source_sector_id: String,
	entry: Dictionary
) -> Dictionary:
	if catalog == null or source_sector_id.is_empty() or entry.is_empty():
		return {}
	var source := str(entry.get("source", source_sector_id)).strip_edges()
	if source != source_sector_id:
		return {}
	var solution := int(entry.get("solution", 0))
	var from_catalog := catalog.get_translation(source_sector_id, solution)
	if not from_catalog.is_empty():
		return from_catalog
	var target := str(entry.get("target", "")).strip_edges()
	var n := int(entry.get("n", 0))
	if target.is_empty() or n < 4:
		return {}
	return synthesize_private_translation(catalog, source_sector_id, target, n, solution)


static func synthesize_private_translation(
	catalog: Catalog,
	source_sector_id: String,
	target_sector_id: String,
	n: int,
	solution: int
) -> Dictionary:
	if catalog == null or source_sector_id.is_empty() or target_sector_id.is_empty():
		return {}
	if catalog.get_sector_def(target_sector_id) == null:
		return {}
	var public4 := catalog.get_public_translation(source_sector_id, target_sector_id, 4)
	var friction := int(public4.get("friction", 0))
	var off_network := friction < 1
	if off_network:
		friction = HyperdriveSolution.friction_for_compute(
			catalog, source_sector_id, target_sector_id
		)
		if friction < 1:
			return {}
	var duration_scale := duration_scale_for_n(n)
	var lump_seconds := float(friction) * Catalog.ROUTE_SECONDS_PER_FRICTION * duration_scale
	var ease := float(public4.get("ease", 0.25)) if not off_network else 0.18
	if n > 4:
		ease = minf(ease, 0.35)
	var sector := catalog.get_sector_def(target_sector_id)
	var label := sector.name if sector != null and not sector.name.is_empty() else target_sector_id
	return {
		"source": source_sector_id,
		"target": target_sector_id,
		"solution": solution,
		"n": n,
		"label": label,
		"friction": friction,
		"entry_seconds": lump_seconds,
		"exit_seconds": lump_seconds,
		"time_jitter": public4.get("time_jitter", Catalog.ROUTE_TIME_JITTER),
		"ease": ease,
		"duration_scale": duration_scale,
		"route_id": str(public4.get("route_id", "")),
		"library_private": true,
	}


static func partition_jump_offers(offers: Array) -> Dictionary:
	var public_offers: Array = []
	var private_offers: Array = []
	for offer_variant in offers:
		if typeof(offer_variant) != TYPE_DICTIONARY:
			continue
		var offer: Dictionary = offer_variant
		if is_library_offer(offer):
			private_offers.append(offer)
		else:
			public_offers.append(offer)
	return {"public": public_offers, "private": private_offers}


static func _translation_key_set(records: Array) -> Dictionary:
	var keys := {}
	for record_variant in records:
		if typeof(record_variant) != TYPE_DICTIONARY:
			continue
		keys[_library_key(record_variant)] = true
	return keys


static func _library_key(record: Dictionary) -> String:
	return "%s:%d" % [str(record.get("source", "")), int(record.get("solution", 0))]


static func _library_key_set(player_library: Array) -> Dictionary:
	var keys := {}
	for entry_variant in player_library:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var source := str(entry.get("source", ""))
		var solution := int(entry.get("solution", 0))
		if source.is_empty():
			continue
		keys["%s:%d" % [source, solution]] = true
	return keys


static func _contains_translation(selected: Array, record: Dictionary) -> bool:
	var solution := int(record.get("solution", 0))
	var source := str(record.get("source", ""))
	for existing_variant in selected:
		if typeof(existing_variant) != TYPE_DICTIONARY:
			continue
		var existing: Dictionary = existing_variant
		if str(existing.get("source", "")) == source and int(existing.get("solution", 0)) == solution:
			return true
	return false

class_name CommodityEconomy
extends RefCounted

const DISTANCE_SCALE := 40.0
const EPSILON := 0.5
const MIN_PRICE_RATIO := 0.8
const MAX_PRICE_RATIO := 1.55
const NOISE_SPAN := 0.08
const SELL_SPREAD := 0.97
## A full book moves the posted buy price by this fraction. Buying raises it, selling lowers it.
const BOOK_PRICE_STEP := 0.25
## Outstanding traded units halve once per GST day.
const BOOK_RECOVERY := 0.5

## Eleven settled worlds from docs/setting/planets.md - each produces at least 1 of every commodity.
const SETTLED_WORLD_SECTOR_IDS: Array[String] = [
	"proxima",
	"tycho",
	"bela",
	"irasia",
	"tokirev",
	"fennet",
	"fortuna",
	"new_carthage",
	"horizon",
	"titania",
	"pelagos",
]

## Pair distances depend only on the catalog graph and route friction, not on GST day.
static var _distance_cache_catalog_id: int = 0
static var _distance_cache_friction_key: String = ""
static var _distance_cache: Dictionary = {}



static func gst_day(gst_seconds: float) -> int:
	return int(floor(gst_seconds / float(GalacticCalendar.SECONDS_PER_DAY)))


static func ensure_quotes(session: GameSession, catalog: Catalog) -> bool:
	var day: int = gst_day(session.world.gst_seconds)
	_decay_pressure(session, day)
	if session.world.market_quotes_day == day and not session.world.market_quotes.is_empty():
		FuelEconomy.ensure_quotes(session, catalog)
		return false
	var quotes := compute_quotes(catalog, day, session.world.route_friction_delta)
	_overlay_pressure(session, quotes)
	session.world.market_quotes = quotes
	session.world.market_quotes_day = day
	FuelEconomy.ensure_quotes(session, catalog)
	return true


static func compute_quotes(catalog: Catalog, day: int, friction_delta: Dictionary = {}) -> Dictionary:
	var sector_ids: Array[String] = []
	for sector_id_variant in catalog.sectors_by_id.keys():
		var sector_id := str(sector_id_variant)
		if not sector_id.is_empty():
			sector_ids.append(sector_id)

	var distances := _cached_all_pair_distances(catalog, sector_ids, friction_delta)
	var nets_by_sector: Dictionary = {}

	for sector_id in sector_ids:
		var economy := catalog.get_economy_def(sector_id)
		nets_by_sector[sector_id] = _sector_nets(catalog, sector_id, economy)

	var quotes_by_sector: Dictionary = {}
	for sector_id in sector_ids:
		quotes_by_sector[sector_id] = {}

	for commodity_id_variant in catalog.commodities_by_id.keys():
		var commodity_id := str(commodity_id_variant)
		if commodity_id.is_empty():
			continue
		var commodity: CommodityDef = catalog.commodities_by_id[commodity_id]
		if commodity == null:
			continue
		var base_price := int(commodity.base_price)

		var surpluses: Dictionary = {}
		var deficits: Dictionary = {}
		for sector_id in sector_ids:
			var net: float = nets_by_sector[sector_id].get(commodity_id, 0.0)
			surpluses[sector_id] = maxf(net, 0.0)
			deficits[sector_id] = maxf(-net, 0.0)

		for sector_id in sector_ids:
			var supply_eff: float = float(surpluses[sector_id])
			var demand_eff: float = float(deficits[sector_id])
			var economy := catalog.get_economy_def(sector_id)
			for other_id in sector_ids:
				if other_id == sector_id:
					continue
				var dist: float = distances[sector_id].get(other_id, INF)
				if is_inf(dist):
					continue
				var reach: float = 1.0 / (1.0 + dist / DISTANCE_SCALE)
				supply_eff += float(surpluses[other_id]) * reach
				demand_eff += float(deficits[other_id]) * reach

			var local_net: float = nets_by_sector[sector_id].get(commodity_id, 0.0)
			var local_supply: float = maxf(local_net, 0.0)
			var local_demand: float = maxf(-local_net, 0.0)
			var graph_ratio: float = _price_ratio(demand_eff, supply_eff)
			var local_ratio: float = _price_ratio(local_demand, local_supply)
			var ratio: float = graph_ratio
			if local_net > 0.0:
				ratio = minf(graph_ratio, local_ratio)
			elif local_net < 0.0:
				ratio = maxf(graph_ratio, local_ratio)
			var noise: float = 1.0 + _deterministic_noise(day, sector_id, commodity_id) * NOISE_SPAN
			var tier := "" if economy == null else economy.tier
			var tier_multiplier: float = _tier_price_multiplier(tier)
			var price: int = maxi(1, int(round(float(base_price) * ratio * noise * tier_multiplier)))
			var quantity: int = maxi(1, int(round(absf(local_net) * 10.0)))
			quotes_by_sector[sector_id][commodity_id] = _posted_listing(price, quantity, 0.0)

	return quotes_by_sector


static func quote_for_sector(session: GameSession, catalog: Catalog, sector_id: String, commodity_id: String) -> Dictionary:
	ensure_quotes(session, catalog)
	var sector_quotes: Variant = session.world.market_quotes.get(sector_id, {})
	if typeof(sector_quotes) != TYPE_DICTIONARY:
		return {}
	var listing: Variant = sector_quotes.get(commodity_id, {})
	if typeof(listing) != TYPE_DICTIONARY:
		return {}
	return listing


static func sell_price(buy_price: int) -> int:
	return maxi(1, int(round(float(buy_price) * SELL_SPREAD)))


## Moves the book after a trade that fit the posted quantity. Buying adds units, selling subtracts them.
static func commit_book(
	session: GameSession,
	sector_id: String,
	commodity_id: String,
	amount: int,
	buying: bool
) -> void:
	if session == null or amount <= 0 or sector_id.is_empty() or commodity_id.is_empty():
		return
	var delta := float(amount) if buying else -float(amount)
	var units := _pressure_units(session, sector_id, commodity_id) + delta
	_set_pressure(session, sector_id, commodity_id, units)
	_repost_listing(session, sector_id, commodity_id)


## Test seam - documented in docs/design/architecture/commodity_economy.md.
static func price_ratio_for_test(demand: float, supply: float) -> float:
	return _price_ratio(demand, supply)


## Test seam - sign rule on precomputed effective flows.
static func chosen_ratio_for_test(local_net: float, supply_eff: float, demand_eff: float) -> float:
	var graph_ratio: float = _price_ratio(demand_eff, supply_eff)
	var local_supply: float = maxf(local_net, 0.0)
	var local_demand: float = maxf(-local_net, 0.0)
	var local_ratio: float = _price_ratio(local_demand, local_supply)
	if local_net > 0.0:
		return minf(graph_ratio, local_ratio)
	if local_net < 0.0:
		return maxf(graph_ratio, local_ratio)
	return graph_ratio


## Test seam - effective flows, reach, and ratios for one sector/commodity (no noise or tier).
static func quote_analysis(
	catalog: Catalog,
	sector_id: String,
	commodity_id: String,
	friction_delta: Dictionary = {}
) -> Dictionary:
	var sector_ids: Array[String] = []
	for sector_id_variant in catalog.sectors_by_id.keys():
		var sid := str(sector_id_variant)
		if not sid.is_empty():
			sector_ids.append(sid)

	var distances := _all_pair_distances(catalog, sector_ids, friction_delta)
	var nets_by_sector: Dictionary = {}
	for sid in sector_ids:
		nets_by_sector[sid] = _sector_nets(catalog, sid, catalog.get_economy_def(sid))

	var surpluses: Dictionary = {}
	var deficits: Dictionary = {}
	for sid in sector_ids:
		var net: float = nets_by_sector[sid].get(commodity_id, 0.0)
		surpluses[sid] = maxf(net, 0.0)
		deficits[sid] = maxf(-net, 0.0)

	var supply_eff: float = float(surpluses[sector_id])
	var demand_eff: float = float(deficits[sector_id])
	var reach_from: Dictionary = {}
	for other_id in sector_ids:
		if other_id == sector_id:
			continue
		var dist: float = distances[sector_id].get(other_id, INF)
		var reach: float = 0.0
		if not is_inf(dist):
			reach = 1.0 / (1.0 + dist / DISTANCE_SCALE)
		reach_from[other_id] = reach
		supply_eff += float(surpluses[other_id]) * reach
		demand_eff += float(deficits[other_id]) * reach

	var local_net: float = nets_by_sector[sector_id].get(commodity_id, 0.0)
	var local_supply: float = maxf(local_net, 0.0)
	var local_demand: float = maxf(-local_net, 0.0)
	var graph_ratio: float = _price_ratio(demand_eff, supply_eff)
	var local_ratio: float = _price_ratio(local_demand, local_supply)
	var chosen_ratio: float = chosen_ratio_for_test(local_net, supply_eff, demand_eff)

	return {
		"local_net": local_net,
		"supply_eff": supply_eff,
		"demand_eff": demand_eff,
		"graph_ratio": graph_ratio,
		"local_ratio": local_ratio,
		"chosen_ratio": chosen_ratio,
		"reach_from": reach_from,
		"shortest_path": distances[sector_id].duplicate(),
	}


static func _sector_nets(catalog: Catalog, sector_id: String, economy: EconomyDef) -> Dictionary:
	var produce: Dictionary = {} if economy == null else economy.produce
	var consume: Dictionary = {} if economy == null else economy.consume
	var nets: Dictionary = {}
	var settled_floor := SETTLED_WORLD_SECTOR_IDS.has(sector_id)

	for commodity_id_variant in catalog.commodities_by_id.keys():
		var commodity_id := str(commodity_id_variant)
		if commodity_id.is_empty():
			continue
		var output: float = float(produce.get(commodity_id, 0.0))
		if settled_floor:
			output = maxf(output, 1.0)
		var demand: float = float(consume.get(commodity_id, 0.0))
		nets[commodity_id] = output - demand

	return nets


static func _price_ratio(demand: float, supply: float) -> float:
	return clampf((demand + EPSILON) / (supply + EPSILON), MIN_PRICE_RATIO, MAX_PRICE_RATIO)


static func _posted_listing(base_price: int, base_quantity: int, units: float) -> Dictionary:
	var fraction := 0.0
	if base_quantity > 0:
		fraction = clampf(units / float(base_quantity), -1.0, 1.0)
	var price := maxi(1, int(round(float(base_price) * (1.0 + fraction * BOOK_PRICE_STEP))))
	var quantity := maxi(0, base_quantity - int(round(absf(units))))
	return {
		"price": price,
		"quantity": quantity,
		"base_price": base_price,
		"base_quantity": base_quantity,
	}


static func _decay_pressure(session: GameSession, day: int) -> void:
	var world := session.world
	if world.market_pressure_day < 0:
		world.market_pressure_day = day
		return
	var elapsed := day - world.market_pressure_day
	if elapsed <= 0:
		return
	var factor := pow(BOOK_RECOVERY, float(elapsed))
	var next_pressure := {}
	for sector_variant in world.market_pressure.keys():
		var book: Variant = world.market_pressure.get(sector_variant, {})
		if typeof(book) != TYPE_DICTIONARY:
			continue
		var next_book := {}
		for commodity_variant in (book as Dictionary).keys():
			var units := float((book as Dictionary).get(commodity_variant, 0.0)) * factor
			if absf(units) >= 0.05:
				next_book[str(commodity_variant)] = units
		if not next_book.is_empty():
			next_pressure[str(sector_variant)] = next_book
	world.market_pressure = next_pressure
	world.market_pressure_day = day


static func _overlay_pressure(session: GameSession, quotes: Dictionary) -> void:
	for sector_variant in quotes.keys():
		var sector_id := str(sector_variant)
		var sector_quotes: Variant = quotes.get(sector_id, {})
		if typeof(sector_quotes) != TYPE_DICTIONARY:
			continue
		for commodity_variant in (sector_quotes as Dictionary).keys():
			var commodity_id := str(commodity_variant)
			var listing: Variant = (sector_quotes as Dictionary).get(commodity_id, {})
			if typeof(listing) != TYPE_DICTIONARY:
				continue
			var base_price := int((listing as Dictionary).get("base_price", (listing as Dictionary).get("price", 1)))
			var base_quantity := int((listing as Dictionary).get("base_quantity", (listing as Dictionary).get("quantity", 1)))
			(sector_quotes as Dictionary)[commodity_id] = _posted_listing(
				base_price,
				base_quantity,
				_pressure_units(session, sector_id, commodity_id)
			)


static func _repost_listing(session: GameSession, sector_id: String, commodity_id: String) -> void:
	var sector_quotes: Variant = session.world.market_quotes.get(sector_id, {})
	if typeof(sector_quotes) != TYPE_DICTIONARY:
		return
	var listing: Variant = (sector_quotes as Dictionary).get(commodity_id, {})
	if typeof(listing) != TYPE_DICTIONARY or (listing as Dictionary).is_empty():
		return
	var base_price := int((listing as Dictionary).get("base_price", (listing as Dictionary).get("price", 1)))
	var base_quantity := int((listing as Dictionary).get("base_quantity", (listing as Dictionary).get("quantity", 1)))
	(sector_quotes as Dictionary)[commodity_id] = _posted_listing(
		base_price,
		base_quantity,
		_pressure_units(session, sector_id, commodity_id)
	)


static func _pressure_units(session: GameSession, sector_id: String, commodity_id: String) -> float:
	var book: Variant = session.world.market_pressure.get(sector_id, {})
	if typeof(book) != TYPE_DICTIONARY:
		return 0.0
	return float((book as Dictionary).get(commodity_id, 0.0))


static func _set_pressure(session: GameSession, sector_id: String, commodity_id: String, units: float) -> void:
	var world := session.world
	if world.market_pressure_day < 0:
		world.market_pressure_day = gst_day(session.world.gst_seconds)
	var book: Variant = world.market_pressure.get(sector_id, {})
	var next: Dictionary = {} if typeof(book) != TYPE_DICTIONARY else (book as Dictionary).duplicate()
	if absf(units) < 0.05:
		next.erase(commodity_id)
	else:
		next[commodity_id] = units
	if next.is_empty():
		world.market_pressure.erase(sector_id)
	else:
		world.market_pressure[sector_id] = next


static func _cached_all_pair_distances(
	catalog: Catalog,
	sector_ids: Array[String],
	friction_delta: Dictionary
) -> Dictionary:
	var catalog_id := catalog.get_instance_id()
	var friction_key := _friction_cache_key(friction_delta)
	if (
		catalog_id == _distance_cache_catalog_id
		and friction_key == _distance_cache_friction_key
		and not _distance_cache.is_empty()
	):
		return _distance_cache
	_distance_cache = _all_pair_distances(catalog, sector_ids, friction_delta)
	_distance_cache_catalog_id = catalog_id
	_distance_cache_friction_key = friction_key
	return _distance_cache


static func _friction_cache_key(friction_delta: Dictionary) -> String:
	if friction_delta.is_empty():
		return ""
	var keys: Array = friction_delta.keys()
	keys.sort()
	var parts: PackedStringArray = PackedStringArray()
	for key in keys:
		parts.append("%s=%s" % [str(key), str(friction_delta[key])])
	return "|".join(parts)


static func _all_pair_distances(
	catalog: Catalog,
	sector_ids: Array[String],
	friction_delta: Dictionary
) -> Dictionary:
	var graph := _build_graph(catalog, friction_delta)
	var distances: Dictionary = {}
	for from_id in sector_ids:
		distances[from_id] = _dijkstra(from_id, graph, sector_ids)
	return distances


static func _build_graph(catalog: Catalog, friction_delta: Dictionary) -> Dictionary:
	var graph: Dictionary = {}
	for route in catalog.list_routes():
		if typeof(route) != TYPE_DICTIONARY:
			continue
		var a := str(route.get("a", ""))
		var b := str(route.get("b", ""))
		if a.is_empty() or b.is_empty():
			continue
		var route_id := str(route.get("id", ""))
		var friction: float = float(route.get("friction", 0))
		if friction_delta.has(route_id):
			friction += float(friction_delta[route_id])
		friction = maxf(friction, 1.0)
		_add_edge(graph, a, b, friction)
		_add_edge(graph, b, a, friction)
	return graph


static func _add_edge(graph: Dictionary, from_id: String, to_id: String, weight: float) -> void:
	if not graph.has(from_id):
		graph[from_id] = {}
	graph[from_id][to_id] = weight


static func _dijkstra(origin: String, graph: Dictionary, sector_ids: Array[String]) -> Dictionary:
	var dist: Dictionary = {}
	for sector_id in sector_ids:
		dist[sector_id] = INF
	dist[origin] = 0.0

	var unvisited: Array[String] = []
	for sector_id in sector_ids:
		unvisited.append(sector_id)

	while not unvisited.is_empty():
		var current: String = ""
		var best: float = INF
		for sector_id in unvisited:
			var value: float = dist[sector_id]
			if value < best:
				best = value
				current = sector_id
		if current.is_empty() or is_inf(best):
			break
		unvisited.erase(current)

		var edges: Dictionary = graph.get(current, {})
		for neighbor in edges.keys():
			if not dist.has(neighbor):
				continue
			var alt: float = float(dist[current]) + float(edges[neighbor])
			if alt < float(dist[neighbor]):
				dist[neighbor] = alt

	return dist


static func _deterministic_noise(day: int, sector_id: String, commodity_id: String) -> float:
	var hash_value: int = absi(hash("%d:%s:%s" % [day, sector_id, commodity_id]))
	return (float(hash_value % 10000) / 5000.0) - 1.0


static func _tier_price_multiplier(tier: String) -> float:
	match tier:
		"core":
			return 0.97
		"mid":
			return 1.0
		"outer":
			return 1.12
		_:
			return 1.0

class_name ShareMarket
extends RefCounted

## Corporate share quotes, dealing, dividends, and market events.


static func gst_week(day: int) -> int:
	return int(floor(float(maxi(0, day)) / 7.0))


static func config(catalog: Catalog) -> Dictionary:
	if catalog == null:
		return {}
	return catalog.get_share_market_config()


static func nominal_price(catalog: Catalog, corporation_id: String) -> int:
	var corp_id := corporation_id.strip_edges()
	if catalog == null or corp_id.is_empty():
		return 0
	var prices: Variant = config(catalog).get("nominal_prices", {})
	if typeof(prices) != TYPE_DICTIONARY:
		return 0
	return maxi(0, int(prices.get(corp_id, 0)))


static func quote(catalog: Catalog, session: GameSession, corporation_id: String, day: int = -1) -> int:
	var corp_id := corporation_id.strip_edges()
	var nominal := nominal_price(catalog, corp_id)
	if nominal <= 0 or session == null:
		return 0
	var resolved_day := day if day >= 0 else CommodityEconomy.gst_day(session.world.gst_seconds)
	var cfg := config(catalog)
	var band := float(cfg.get("drift_band", 0.12))
	var floor_ratio := float(cfg.get("price_floor", 0.7))
	var ceiling_ratio := float(cfg.get("price_ceiling", 1.3))
	var week := gst_week(resolved_day)
	var next_week := week + 1
	var week_frac := float(resolved_day - week * 7) / 7.0
	var run_seed := session.world.run_seed
	var a := _week_noise(run_seed, corp_id, week)
	var b := _week_noise(run_seed, corp_id, next_week)
	var noise := lerpf(a, b, week_frac)
	var daily := _daily_jitter(run_seed, corp_id, resolved_day)
	var ratio := 1.0 + noise * band + daily * 0.01
	ratio += _event_price_shift(session, catalog, corp_id, resolved_day)
	ratio = clampf(ratio, floor_ratio, ceiling_ratio)
	return maxi(1, int(round(float(nominal) * ratio)))


static func buy_price(catalog: Catalog, session: GameSession, corporation_id: String, day: int = -1) -> int:
	return quote(catalog, session, corporation_id, day)


static func sell_price(catalog: Catalog, session: GameSession, corporation_id: String, day: int = -1) -> int:
	var mid := quote(catalog, session, corporation_id, day)
	if mid <= 0:
		return 0
	var spread := float(config(catalog).get("dealing_spread", 0.02))
	return maxi(1, int(round(float(mid) * (1.0 - spread))))


static func day_change(catalog: Catalog, session: GameSession, corporation_id: String, day: int = -1) -> int:
	var resolved_day := day if day >= 0 else CommodityEconomy.gst_day(session.world.gst_seconds)
	if resolved_day <= 0:
		return 0
	return quote(catalog, session, corporation_id, resolved_day) - quote(
		catalog, session, corporation_id, resolved_day - 1
	)


static func week_change(catalog: Catalog, session: GameSession, corporation_id: String, day: int = -1) -> int:
	var resolved_day := day if day >= 0 else CommodityEconomy.gst_day(session.world.gst_seconds)
	var prior := maxi(0, resolved_day - 7)
	return quote(catalog, session, corporation_id, resolved_day) - quote(
		catalog, session, corporation_id, prior
	)


static func desk_corporation(session: GameSession, catalog: Catalog) -> String:
	if session == null or catalog == null:
		return ""
	if not session.world.docked:
		return ""
	var building := catalog.get_building(session.world.building_id)
	if building.is_empty():
		return ""
	if catalog.get_building_type(building) != ScanCharters.BOARD_CORPORATE:
		return ""
	var habitat := session.get_current_habitat(catalog)
	if habitat.is_empty():
		return ""
	if not catalog.habitat_allows_building(habitat, session.world.building_id):
		return ""
	return str(building.get("corporation_id", "")).strip_edges()


static func buy(session: GameSession, catalog: Catalog, corporation_id: String, quantity: int) -> Dictionary:
	if session == null or catalog == null:
		return {"ok": false, "reason": "Share desk unavailable."}
	var corp_id := corporation_id.strip_edges()
	if corp_id.is_empty() or quantity <= 0:
		return {"ok": false, "reason": "Choose a quantity to buy."}
	var desk := desk_corporation(session, catalog)
	if desk.is_empty() or desk != corp_id:
		return {"ok": false, "reason": "Visit this corporation's Investor Relations office."}
	var unit := buy_price(catalog, session, corp_id)
	if unit <= 0:
		return {"ok": false, "reason": "No quote for this corporation."}
	var total := unit * quantity
	if not session.try_spend_credits(total):
		return {"ok": false, "reason": "Not enough credits (need d%d)." % total}
	var held := int(session.player.share_holdings.get(corp_id, 0))
	var basis := int(session.player.share_cost_basis.get(corp_id, 0))
	session.player.share_holdings[corp_id] = held + quantity
	session.player.share_cost_basis[corp_id] = basis + total
	if not session.player.sandbox:
		session.career.record_share_purchase(total)
	var corp_name := str(catalog.get_corporation(corp_id).get("name", corp_id))
	session.player.last_log = "Bought %d %s shares for d%d." % [quantity, corp_name, total]
	session.changed.emit()
	return {"ok": true, "reason": "", "spent": total, "quantity": quantity}


static func sell(session: GameSession, catalog: Catalog, corporation_id: String, quantity: int) -> Dictionary:
	if session == null or catalog == null:
		return {"ok": false, "reason": "Share desk unavailable."}
	var corp_id := corporation_id.strip_edges()
	if corp_id.is_empty() or quantity <= 0:
		return {"ok": false, "reason": "Choose a quantity to sell."}
	var desk := desk_corporation(session, catalog)
	if desk.is_empty() or desk != corp_id:
		return {"ok": false, "reason": "Visit this corporation's Investor Relations office."}
	var held := int(session.player.share_holdings.get(corp_id, 0))
	if quantity > held:
		return {"ok": false, "reason": "You only hold %d shares." % held}
	var unit := sell_price(catalog, session, corp_id)
	if unit <= 0:
		return {"ok": false, "reason": "No quote for this corporation."}
	var total := unit * quantity
	var basis := int(session.player.share_cost_basis.get(corp_id, 0))
	var remaining := held - quantity
	var sold_basis := 0
	if remaining <= 0:
		sold_basis = maxi(0, basis)
		session.player.share_holdings.erase(corp_id)
		session.player.share_cost_basis.erase(corp_id)
	else:
		sold_basis = int(round(float(basis) * float(quantity) / float(held)))
		session.player.share_holdings[corp_id] = remaining
		session.player.share_cost_basis[corp_id] = maxi(0, basis - sold_basis)
	session.add_credits(total)
	if not session.player.sandbox:
		session.career.record_share_sale(total)
		CommercialCredit.award_reputation_from_profit(session, catalog, maxi(0, total - sold_basis))
	var corp_name := str(catalog.get_corporation(corp_id).get("name", corp_id))
	session.player.last_log = "Sold %d %s shares for d%d." % [quantity, corp_name, total]
	session.changed.emit()
	return {"ok": true, "reason": "", "received": total, "quantity": quantity}


static func average_cost(session: GameSession, corporation_id: String) -> int:
	if session == null:
		return 0
	var corp_id := corporation_id.strip_edges()
	var held := int(session.player.share_holdings.get(corp_id, 0))
	if held <= 0:
		return 0
	var basis := int(session.player.share_cost_basis.get(corp_id, 0))
	return int(round(float(basis) / float(held)))


static func portfolio_value(session: GameSession, catalog: Catalog) -> int:
	if session == null or catalog == null:
		return 0
	var total := 0
	var day := CommodityEconomy.gst_day(session.world.gst_seconds)
	for corp_variant in session.player.share_holdings.keys():
		var corp_id := str(corp_variant)
		var held := int(session.player.share_holdings.get(corp_id, 0))
		if held <= 0:
			continue
		total += sell_price(catalog, session, corp_id, day) * held
	return total


static func apply_event(session: GameSession, record: Dictionary) -> void:
	if session == null or record.is_empty():
		return
	session.world.share_events.append(record.duplicate(true))


static func settle_dividends(session: GameSession, catalog: Catalog, day: int) -> int:
	if session == null or catalog == null:
		return 0
	var current_week := gst_week(day)
	if session.world.share_dividend_week < 0:
		session.world.share_dividend_week = current_week
		return 0
	if current_week <= session.world.share_dividend_week:
		_prune_events(session, catalog, day)
		return 0

	var total_paid := 0
	var lines: Array = []
	for week in range(session.world.share_dividend_week + 1, current_week + 1):
		var week_total := 0
		var corp_ids: Array = session.player.share_holdings.keys()
		corp_ids.sort()
		for corp_variant in corp_ids:
			var corp_id := str(corp_variant)
			var held := int(session.player.share_holdings.get(corp_id, 0))
			if held <= 0:
				continue
			var per_share := _dividend_per_share(catalog, session, corp_id, week)
			var scale := _event_dividend_scale(session, corp_id, week)
			var special := _event_special_dividend(session, corp_id, week)
			var amount := int(round(float(per_share) * scale)) + special
			if amount <= 0:
				continue
			var payout := amount * held
			week_total += payout
			if payout > 0:
				var corp_name := str(catalog.get_corporation(corp_id).get("name", corp_id))
				lines.append("%s d%d" % [corp_name, payout])
		total_paid += week_total

	session.world.share_dividend_week = current_week
	_prune_events(session, catalog, day)
	if total_paid <= 0:
		return 0
	session.add_credits(total_paid)
	if not session.player.sandbox:
		session.career.record_dividend_income(total_paid)
		CommercialCredit.award_reputation_from_profit(session, catalog, total_paid)
	if lines.size() == 1:
		session.player.last_log = "Dividend paid: %s." % str(lines[0])
	else:
		session.player.last_log = "Dividends paid: d%d across %d holdings." % [total_paid, lines.size()]
	session.changed.emit()
	return total_paid


static func last_dividend_per_share(
	catalog: Catalog,
	session: GameSession,
	corporation_id: String,
	day: int = -1
) -> int:
	var resolved_day := day if day >= 0 else CommodityEconomy.gst_day(session.world.gst_seconds)
	var week := gst_week(resolved_day)
	## Preview the most recent completed week, or the current one if none yet.
	var target_week := week - 1 if week > 0 else 0
	return _dividend_per_share(catalog, session, corporation_id, target_week)


static func next_dividend_gst_seconds(day: int) -> float:
	var week := gst_week(day)
	var next_week_start_day := (week + 1) * 7
	return float(next_week_start_day) * float(GalacticCalendar.SECONDS_PER_DAY)


static func event_for_corporation(session: GameSession, corporation_id: String) -> Dictionary:
	if session == null:
		return {}
	var corp_id := corporation_id.strip_edges()
	var best := {}
	var best_day := -1
	for entry_variant in session.world.share_events:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("corporation_id", "")) != corp_id:
			continue
		var start_day := int(entry.get("start_day", -1))
		if start_day >= best_day:
			best_day = start_day
			best = entry
	return best.duplicate(true) if not best.is_empty() else {}


static func _week_noise(run_seed: int, corporation_id: String, week: int) -> float:
	var hash_value := absi(hash("%d:%s:share_week:%d" % [run_seed, corporation_id, week]))
	return (float(hash_value % 10000) / 5000.0) - 1.0


static func _daily_jitter(run_seed: int, corporation_id: String, day: int) -> float:
	var hash_value := absi(hash("%d:%s:share_day:%d" % [run_seed, corporation_id, day]))
	return (float(hash_value % 10000) / 5000.0) - 1.0


static func _dividend_per_share(
	catalog: Catalog,
	session: GameSession,
	corporation_id: String,
	week: int
) -> int:
	var nominal := nominal_price(catalog, corporation_id)
	if nominal <= 0 or session == null:
		return 0
	var yields: Variant = config(catalog).get("weekly_dividend_yield", [0.002, 0.005])
	var low := 0.002
	var high := 0.005
	if typeof(yields) == TYPE_ARRAY and yields.size() >= 2:
		low = float(yields[0])
		high = float(yields[1])
	if high < low:
		var swap := low
		low = high
		high = swap
	var noise := (_week_noise(session.world.run_seed, corporation_id, week) + 1.0) * 0.5
	var yield_frac := lerpf(low, high, clampf(noise, 0.0, 1.0))
	return maxi(1, int(round(float(nominal) * yield_frac)))


static func _event_price_shift(
	session: GameSession,
	catalog: Catalog,
	corporation_id: String,
	day: int
) -> float:
	var half_life := float(config(catalog).get("event_half_life_days", 10))
	if half_life <= 0.0:
		half_life = 10.0
	var total := 0.0
	for entry_variant in session.world.share_events:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("corporation_id", "")) != corporation_id:
			continue
		var shift := float(entry.get("price_shift", 0.0))
		if is_zero_approx(shift):
			continue
		var start_day := int(entry.get("start_day", day))
		var elapsed := maxi(0, day - start_day)
		var factor := pow(0.5, float(elapsed) / half_life)
		total += shift * factor
	return total


static func _event_dividend_scale(session: GameSession, corporation_id: String, week: int) -> float:
	var scale := 1.0
	for entry_variant in session.world.share_events:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("corporation_id", "")) != corporation_id:
			continue
		var entry_scale := float(entry.get("dividend_scale", 1.0))
		if is_equal_approx(entry_scale, 1.0):
			continue
		var start_week := int(entry.get("dividend_scale_start_week", -1))
		var weeks := int(entry.get("dividend_weeks", 0))
		if start_week < 0 or weeks <= 0:
			continue
		if week < start_week or week >= start_week + weeks:
			continue
		scale *= entry_scale
	return scale


static func _event_special_dividend(session: GameSession, corporation_id: String, week: int) -> int:
	var total := 0
	for entry_variant in session.world.share_events:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("corporation_id", "")) != corporation_id:
			continue
		var special := int(entry.get("special_dividend", 0))
		if special <= 0:
			continue
		if int(entry.get("special_dividend_week", -1)) != week:
			continue
		total += special
	return total


static func _prune_events(session: GameSession, catalog: Catalog, day: int) -> void:
	var half_life := float(config(catalog).get("event_half_life_days", 10))
	if half_life <= 0.0:
		half_life = 10.0
	var kept: Array = []
	var current_week := gst_week(day)
	for entry_variant in session.world.share_events:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var keep := false
		var shift := float(entry.get("price_shift", 0.0))
		if not is_zero_approx(shift):
			var start_day := int(entry.get("start_day", day))
			var elapsed := maxi(0, day - start_day)
			if float(elapsed) < half_life * 6.0:
				keep = true
		var special_week := int(entry.get("special_dividend_week", -1))
		if special_week >= 0 and special_week >= current_week:
			keep = true
		var scale_start := int(entry.get("dividend_scale_start_week", -1))
		var scale_weeks := int(entry.get("dividend_weeks", 0))
		if scale_start >= 0 and scale_weeks > 0 and current_week < scale_start + scale_weeks:
			keep = true
		if keep:
			kept.append(entry)
	session.world.share_events = kept

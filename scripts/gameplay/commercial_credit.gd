class_name CommercialCredit
extends RefCounted

## Unsecured advances at finance offices. State lives on [PlayerState].

const DESK_ID := "commercial_credit"
const CREDIT_TAB_TITLE := "Commercial credit"


static func corporate_offers(catalog: Catalog, building: Dictionary) -> bool:
	if catalog == null or building.is_empty():
		return false
	if catalog.get_building_type(building) != "corporate_office":
		return false
	return _corp_has_desk(catalog, str(building.get("corporation_id", "")))


static func config(catalog: Catalog) -> Dictionary:
	if catalog == null:
		return {}
	return catalog.get_commercial_credit_config()


static func band_for(session: GameSession, catalog: Catalog) -> Dictionary:
	if session == null or catalog == null:
		return {}
	var reputation := session.player.reputation
	if reputation <= 0:
		return {}
	var best := {}
	for band_variant in config(catalog).get("bands", []):
		if typeof(band_variant) != TYPE_DICTIONARY:
			continue
		var band: Dictionary = band_variant
		var minimum := int(band.get("min_reputation", 0))
		if reputation < minimum:
			continue
		if best.is_empty() or minimum >= int(best.get("min_reputation", 0)):
			best = band
	return best


static func quoted_daily_rate(session: GameSession, catalog: Catalog, corporation_id: String) -> float:
	var band := band_for(session, catalog)
	if band.is_empty():
		return 0.0
	var base := maxf(0.0, float(band.get("daily_rate", 0.0)))
	var discount := ShareholderStanding.credit_rate_discount(session, catalog, corporation_id)
	return maxf(0.0, base * (1.0 - discount))


static func open_advances(session: GameSession) -> Array:
	if session == null:
		return []
	return session.player.commercial_advances


static func advance_for_corporation(session: GameSession, corporation_id: String) -> Dictionary:
	var corp_id := corporation_id.strip_edges()
	if corp_id.is_empty():
		return {}
	for advance_variant in open_advances(session):
		if typeof(advance_variant) != TYPE_DICTIONARY:
			continue
		var advance: Dictionary = advance_variant
		if str(advance.get("corporation_id", "")) == corp_id:
			return advance
	return {}


static func outstanding_principal(session: GameSession) -> int:
	var total := 0
	for advance_variant in open_advances(session):
		if typeof(advance_variant) != TYPE_DICTIONARY:
			continue
		total += maxi(0, int((advance_variant as Dictionary).get("principal", 0)))
	return total


static func unpaid_interest(session: GameSession) -> int:
	var total := 0
	for advance_variant in open_advances(session):
		if typeof(advance_variant) != TYPE_DICTIONARY:
			continue
		total += maxi(0, int((advance_variant as Dictionary).get("interest_owed", 0)))
	return total


static func credit_liability(session: GameSession) -> int:
	return outstanding_principal(session) + unpaid_interest(session)


static func liabilities(session: GameSession) -> int:
	if session == null:
		return 0
	return credit_liability(session) + session.player.outstanding_sanction_fine()


static func published_profit(session: GameSession) -> int:
	if session == null:
		return 0
	return session.career.nett_profit() - liabilities(session)


static func can_draw(
	session: GameSession,
	catalog: Catalog,
	corporation_id: String,
	amount: int,
	term_days: int
) -> Dictionary:
	if session == null or catalog == null:
		return {"ok": false, "reason": "Credit desk unavailable."}
	var corp_id := corporation_id.strip_edges()
	if corp_id.is_empty() or not _corp_has_desk(catalog, corp_id):
		return {"ok": false, "reason": "This office does not offer commercial credit."}
	if ShareMarket.desk_corporation(session, catalog) != corp_id:
		return {"ok": false, "reason": "Visit this corporation's office to draw an advance."}
	var band := band_for(session, catalog)
	if band.is_empty():
		return {"ok": false, "reason": "Commercial credit requires reputation above 0."}
	var cfg := config(catalog)
	var min_draw := int(cfg.get("min_draw", 500))
	var limit := int(band.get("limit", 0))
	if amount < min_draw:
		return {"ok": false, "reason": "Minimum advance is d%d." % min_draw}
	if amount > limit:
		return {"ok": false, "reason": "Your limit at this reputation is d%d." % limit}
	var terms: Variant = cfg.get("term_days", [])
	var term_allowed := false
	if typeof(terms) == TYPE_ARRAY:
		for term_variant in terms:
			if int(term_variant) == term_days:
				term_allowed = true
				break
	if not term_allowed:
		return {"ok": false, "reason": "Choose a 7- or 14-day term."}
	if not advance_for_corporation(session, corp_id).is_empty():
		return {"ok": false, "reason": "You already hold an advance from this corporation."}
	var max_advances := int(band.get("max_advances", 1))
	if open_advances(session).size() >= max_advances:
		return {
			"ok": false,
			"reason": "You may hold at most %d advance%s at this reputation." % [
				max_advances,
				"" if max_advances == 1 else "s",
			],
		}
	return {"ok": true, "reason": ""}


static func draw(
	session: GameSession,
	catalog: Catalog,
	corporation_id: String,
	amount: int,
	term_days: int
) -> Dictionary:
	var gate := can_draw(session, catalog, corporation_id, amount, term_days)
	if not bool(gate.get("ok", false)):
		return gate
	var corp_id := corporation_id.strip_edges()
	var day := CommodityEconomy.gst_day(session.world.gst_seconds)
	var rate := quoted_daily_rate(session, catalog, corp_id)
	session.player.next_advance_id += 1
	var advance_id := "adv_%d" % session.player.next_advance_id
	var advance := {
		"id": advance_id,
		"corporation_id": corp_id,
		"principal": amount,
		"principal_drawn": amount,
		"interest_owed": 0,
		"daily_rate": rate,
		"draw_day": day,
		"due_day": day + term_days,
		"term_days": term_days,
		"last_settled_day": day,
	}
	session.player.commercial_advances.append(advance)
	session.add_credits(amount)
	if not session.player.sandbox:
		session.career.record_advance_draw(amount)
	var corp_name := str(catalog.get_corporation(corp_id).get("name", corp_id))
	session.player.last_log = (
		"Drew d%d commercial credit from %s for %d days (%.2f%% daily)."
		% [amount, corp_name, term_days, rate * 100.0]
	)
	session.changed.emit()
	return {"ok": true, "reason": "", "advance": advance.duplicate(true)}


static func can_repay(
	session: GameSession,
	catalog: Catalog,
	corporation_id: String,
	amount: int
) -> Dictionary:
	if session == null or catalog == null:
		return {"ok": false, "reason": "Credit desk unavailable."}
	var corp_id := corporation_id.strip_edges()
	var advance := advance_for_corporation(session, corp_id)
	if advance.is_empty():
		return {"ok": false, "reason": "No open advance with this corporation."}
	if ShareMarket.desk_corporation(session, catalog) != corp_id:
		return {"ok": false, "reason": "Visit this corporation's office to repay."}
	if amount <= 0:
		return {"ok": false, "reason": "Choose an amount to repay."}
	var balance := int(advance.get("principal", 0)) + int(advance.get("interest_owed", 0))
	if amount > balance:
		return {"ok": false, "reason": "Outstanding balance is only d%d." % balance}
	if not session.can_afford_credits(amount):
		return {"ok": false, "reason": "Not enough credits (need d%d)." % amount}
	return {"ok": true, "reason": ""}


static func repay(
	session: GameSession,
	catalog: Catalog,
	corporation_id: String,
	amount: int
) -> Dictionary:
	var gate := can_repay(session, catalog, corporation_id, amount)
	if not bool(gate.get("ok", false)):
		return gate
	var corp_id := corporation_id.strip_edges()
	var advance := advance_for_corporation(session, corp_id)
	if not session.try_spend_credits(amount):
		return {"ok": false, "reason": "Not enough credits (need d%d)." % amount}
	var applied := _apply_payment(session, advance, amount)
	_prune_closed(session)
	var corp_name := str(catalog.get_corporation(corp_id).get("name", corp_id))
	session.player.last_log = (
		"Repaid d%d to %s (interest d%d, principal d%d)."
		% [amount, corp_name, int(applied.get("interest", 0)), int(applied.get("principal", 0))]
	)
	session.changed.emit()
	return {
		"ok": true,
		"reason": "",
		"interest": int(applied.get("interest", 0)),
		"principal": int(applied.get("principal", 0)),
	}


static func settle_to_day(session: GameSession, catalog: Catalog, day: int) -> Dictionary:
	if session == null or catalog == null:
		return {"interest_collected": 0, "principal_collected": 0, "accrued": 0}
	var advances := open_advances(session)
	if advances.is_empty():
		return {"interest_collected": 0, "principal_collected": 0, "accrued": 0}

	var overdue_factor := maxf(1.0, float(config(catalog).get("overdue_rate_factor", 2.0)))
	var total_accrued := 0
	var total_interest := 0
	var total_principal := 0
	var by_corp: Dictionary = {}

	var earliest := day
	for advance_variant in advances:
		if typeof(advance_variant) != TYPE_DICTIONARY:
			continue
		var advance: Dictionary = advance_variant
		earliest = mini(earliest, int(advance.get("last_settled_day", day)))

	for settle_day in range(earliest + 1, day + 1):
		var day_accrued := 0
		for advance_variant in advances:
			if typeof(advance_variant) != TYPE_DICTIONARY:
				continue
			var advance: Dictionary = advance_variant
			var last := int(advance.get("last_settled_day", settle_day - 1))
			if last >= settle_day:
				continue
			var principal := maxi(0, int(advance.get("principal", 0)))
			if principal <= 0:
				advance["last_settled_day"] = settle_day
				continue
			var rate := float(advance.get("daily_rate", 0.0))
			if settle_day > int(advance.get("due_day", settle_day)):
				rate *= overdue_factor
			var interest := maxi(1, int(round(float(principal) * rate)))
			advance["interest_owed"] = int(advance.get("interest_owed", 0)) + interest
			advance["last_settled_day"] = settle_day
			day_accrued += interest
		total_accrued += day_accrued

		var started_negative := session.wallet.credits < 0
		var ordered := _sorted_open(session)
		for advance in ordered:
			var interest_due := maxi(0, int(advance.get("interest_owed", 0)))
			var principal_remaining := maxi(0, int(advance.get("principal", 0)))
			if interest_due <= 0 and principal_remaining <= 0:
				continue
			var corp_id := str(advance.get("corporation_id", ""))
			var interest_taken := 0
			var principal_taken := 0
			if started_negative or session.wallet.credits < 0:
				## Already negative at the start of this step, or still negative after an
				## earlier interest take: collect nothing further this day-step.
				pass
			elif interest_due > 0 and session.wallet.credits >= 0:
				## One zero-crossing allowed for interest.
				session.apply_credits_delta(-interest_due)
				advance["interest_owed"] = 0
				interest_taken = interest_due
				if not session.player.sandbox:
					session.career.record_interest_paid(interest_taken)
			var principal_due := _principal_installment_due(advance, settle_day, principal_remaining)
			if principal_due > 0 and session.wallet.credits > 0:
				principal_taken = mini(principal_due, session.wallet.credits)
				session.apply_credits_delta(-principal_taken)
				advance["principal"] = principal_remaining - principal_taken
				if not session.player.sandbox:
					session.career.record_advance_repayment(principal_taken)
			if interest_taken > 0 or principal_taken > 0:
				var entry: Dictionary = by_corp.get(corp_id, {"interest": 0, "principal": 0})
				entry["interest"] = int(entry.get("interest", 0)) + interest_taken
				entry["principal"] = int(entry.get("principal", 0)) + principal_taken
				by_corp[corp_id] = entry
				total_interest += interest_taken
				total_principal += principal_taken
		_prune_closed(session)
		advances = open_advances(session)
		if advances.is_empty():
			break

	if not by_corp.is_empty():
		var lines: Array = []
		var corp_ids: Array = by_corp.keys()
		corp_ids.sort()
		for corp_variant in corp_ids:
			var corp_id := str(corp_variant)
			var entry: Dictionary = by_corp[corp_id]
			var corp_name := str(catalog.get_corporation(corp_id).get("name", corp_id))
			lines.append(
				"%s d%d" % [
					corp_name,
					int(entry.get("interest", 0)) + int(entry.get("principal", 0)),
				]
			)
		if lines.size() == 1:
			session.player.last_log = "Commercial credit collected: %s." % str(lines[0])
		else:
			session.player.last_log = (
				"Commercial credit collected: d%d across %d desks."
				% [total_interest + total_principal, lines.size()]
			)
		session.changed.emit()
	elif total_accrued > 0:
		session.changed.emit()

	return {
		"interest_collected": total_interest,
		"principal_collected": total_principal,
		"accrued": total_accrued,
	}


static func award_reputation_from_profit(session: GameSession, catalog: Catalog, gain: int) -> int:
	if session == null or catalog == null or session.player.sandbox:
		return 0
	if gain <= 0:
		return 0
	var per_point := int(config(catalog).get("reputation_profit_per_point", 1000))
	if per_point <= 0:
		return 0
	session.player.reputation_profit_remainder += gain
	var points := session.player.reputation_profit_remainder / per_point
	if points <= 0:
		return 0
	session.player.reputation_profit_remainder -= points * per_point
	var applied := session.player.adjust_reputation(points)
	if applied > 0:
		session.player.last_log = (
			"Commercial standing improved (+%d reputation from profit)." % applied
		)
		session.changed.emit()
	return applied


## Daily principal target while on term: ceil(drawn / term_days). After the due day, the
## remaining principal is due in full (still capped by cash after interest).
static func principal_installment(advance: Dictionary) -> int:
	var term_days := maxi(1, int(advance.get("term_days", 7)))
	var drawn := maxi(0, int(advance.get("principal_drawn", advance.get("principal", 0))))
	if drawn <= 0:
		return 0
	return maxi(1, int(ceil(float(drawn) / float(term_days))))


static func _principal_installment_due(advance: Dictionary, settle_day: int, principal_remaining: int) -> int:
	if principal_remaining <= 0:
		return 0
	if settle_day > int(advance.get("due_day", settle_day)):
		return principal_remaining
	return mini(principal_remaining, principal_installment(advance))


static func _apply_payment(session: GameSession, advance: Dictionary, amount: int) -> Dictionary:
	var remaining := amount
	var interest_paid := 0
	var principal_paid := 0
	var interest_due := maxi(0, int(advance.get("interest_owed", 0)))
	if interest_due > 0 and remaining > 0:
		interest_paid = mini(interest_due, remaining)
		advance["interest_owed"] = interest_due - interest_paid
		remaining -= interest_paid
		if not session.player.sandbox:
			session.career.record_interest_paid(interest_paid)
	var principal_due := maxi(0, int(advance.get("principal", 0)))
	if principal_due > 0 and remaining > 0:
		principal_paid = mini(principal_due, remaining)
		advance["principal"] = principal_due - principal_paid
		if not session.player.sandbox:
			session.career.record_advance_repayment(principal_paid)
	return {"interest": interest_paid, "principal": principal_paid}


static func _prune_closed(session: GameSession) -> void:
	var kept: Array = []
	for advance_variant in open_advances(session):
		if typeof(advance_variant) != TYPE_DICTIONARY:
			continue
		var advance: Dictionary = advance_variant
		if int(advance.get("principal", 0)) <= 0 and int(advance.get("interest_owed", 0)) <= 0:
			continue
		kept.append(advance)
	session.player.commercial_advances = kept


static func _sorted_open(session: GameSession) -> Array:
	var out: Array = []
	for advance_variant in open_advances(session):
		if typeof(advance_variant) != TYPE_DICTIONARY:
			continue
		out.append(advance_variant)
	out.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_due := int(left.get("due_day", 0))
		var right_due := int(right.get("due_day", 0))
		if left_due != right_due:
			return left_due < right_due
		return int(left.get("draw_day", 0)) < int(right.get("draw_day", 0))
	)
	return out


static func _corp_has_desk(catalog: Catalog, corporation_id: String) -> bool:
	var corp_id := corporation_id.strip_edges()
	if catalog == null or corp_id.is_empty():
		return false
	var desks: Variant = catalog.get_corporation(corp_id).get("desks", [])
	if typeof(desks) != TYPE_ARRAY:
		return false
	return DESK_ID in desks

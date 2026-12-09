class_name TestCommercialCredit
extends RefCounted

const CREUS_OFFICE := "corp_creus_proxima_office"
const GRC_OFFICE := "corp_grc_proxima_office"
const CREUS := "creus"
const GRC := "grc"


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	_test_ineligible_at_zero(runner, catalog)
	_test_band_cap_and_one_per_corp(runner, catalog)
	_test_shareholder_discount_locked(runner, catalog)
	_test_draw_books_revenue_and_liability(runner, catalog)
	_test_accrue_sweep_and_overdraft(runner, catalog)
	_test_term_principal_installment(runner, catalog)
	_test_overdue_rate(runner, catalog)
	_test_same_day_repay(runner, catalog)
	_test_multi_day_catch_up(runner, catalog)
	_test_published_profit_and_sanctions(runner, catalog)
	_test_save_round_trip(runner, catalog)
	_test_reputation_pool(runner, catalog)


static func _session(runner: TestRunner, catalog: Catalog, callsign: String) -> GameSession:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, callsign, "tester"), "credit: session starts")
	return session


static func _visit(session: GameSession, catalog: Catalog, building_id: String) -> bool:
	return session.visit(catalog, building_id)


static func _test_ineligible_at_zero(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-0")
	runner.check_eq(session.player.reputation, 0, "credit: tester starts at reputation 0")
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit creus")
	var blocked := CommercialCredit.draw(session, catalog, CREUS, 500, 7)
	runner.check(not bool(blocked.get("ok", false)), "credit: reputation 0 cannot draw")
	runner.check(CommercialCredit.band_for(session, catalog).is_empty(), "credit: no band at 0")


static func _test_band_cap_and_one_per_corp(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-BAND")
	session.player.reputation = 1
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for band")
	var over_limit := CommercialCredit.draw(session, catalog, CREUS, 2501, 7)
	runner.check(not bool(over_limit.get("ok", false)), "credit: over limit refused")
	var first := CommercialCredit.draw(session, catalog, CREUS, 500, 7)
	runner.check(bool(first.get("ok", false)), "credit: first advance at rep 1")
	var second_same := CommercialCredit.draw(session, catalog, CREUS, 500, 7)
	runner.check(not bool(second_same.get("ok", false)), "credit: one per corp")
	runner.check(_visit(session, catalog, GRC_OFFICE), "credit: visit grc")
	var second_corp := CommercialCredit.draw(session, catalog, GRC, 500, 7)
	runner.check(not bool(second_corp.get("ok", false)), "credit: max 1 advance at rep 1")
	session.player.reputation = 15
	var second_ok := CommercialCredit.draw(session, catalog, GRC, 500, 7)
	runner.check(bool(second_ok.get("ok", false)), "credit: second corp at rep 15")


static func _test_shareholder_discount_locked(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-DISC")
	session.player.reputation = 25
	session.player.share_holdings[CREUS] = 20
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for discount")
	var quoted := CommercialCredit.quoted_daily_rate(session, catalog, CREUS)
	var band := CommercialCredit.band_for(session, catalog)
	var expected := float(band.get("daily_rate", 0.0)) * 0.8
	runner.check(absf(quoted - expected) < 0.0001, "credit: principal discount 20%")
	var drawn := CommercialCredit.draw(session, catalog, CREUS, 1000, 7)
	runner.check(bool(drawn.get("ok", false)), "credit: draw with discount")
	var advance := CommercialCredit.advance_for_corporation(session, CREUS)
	var locked := float(advance.get("daily_rate", 0.0))
	session.player.share_holdings.erase(CREUS)
	runner.check(absf(locked - expected) < 0.0001, "credit: rate locked at draw")
	runner.check(
		absf(CommercialCredit.quoted_daily_rate(session, catalog, CREUS) - float(band.get("daily_rate", 0.0)))
		< 0.0001,
		"credit: quote rises after selling shares"
	)


static func _test_draw_books_revenue_and_liability(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-LEDGER")
	session.player.reputation = 15
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for ledger")
	var before_credits := session.credits
	var before_profit := CommercialCredit.published_profit(session)
	var before_worth := CareerWorth.nett_worth(session, catalog)
	runner.check(bool(CommercialCredit.draw(session, catalog, CREUS, 2000, 7).get("ok", false)), "credit: draw books")
	runner.check_eq(session.credits, before_credits + 2000, "credit: wallet receives draw")
	runner.check_eq(
		int(session.career.revenue_by_source.get(CareerStats.REV_ADVANCES, 0)),
		2000,
		"credit: draw books advances revenue"
	)
	runner.check_eq(CommercialCredit.outstanding_principal(session), 2000, "credit: principal liability")
	runner.check_eq(
		CommercialCredit.published_profit(session),
		before_profit,
		"credit: published profit flat on draw"
	)
	runner.check_eq(
		CareerWorth.nett_worth(session, catalog),
		before_worth,
		"credit: nett worth flat on draw"
	)


static func _test_accrue_sweep_and_overdraft(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-SWEEP")
	session.player.reputation = 15
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for sweep")
	runner.check(bool(CommercialCredit.draw(session, catalog, CREUS, 1000, 7).get("ok", false)), "credit: draw for sweep")
	session.wallet.credits = 5
	var day := CommodityEconomy.gst_day(session.world.gst_seconds)
	var result := CommercialCredit.settle_to_day(session, catalog, day + 1)
	var advance := CommercialCredit.advance_for_corporation(session, CREUS)
	var rate := float(advance.get("daily_rate", 0.0))
	var expected_interest := maxi(1, int(round(1000.0 * rate)))
	runner.check_eq(int(result.get("accrued", 0)), expected_interest, "credit: accrued one day")
	runner.check_eq(int(result.get("interest_collected", 0)), expected_interest, "credit: interest collected")
	runner.check(session.credits < 0, "credit: interest may cross zero")
	runner.check_eq(int(advance.get("interest_owed", -1)), 0, "credit: interest cleared")
	runner.check_eq(int(advance.get("principal", 0)), 1000, "credit: principal untouched when overdrawn")
	var credits_after := session.credits
	CommercialCredit.settle_to_day(session, catalog, day + 2)
	advance = CommercialCredit.advance_for_corporation(session, CREUS)
	runner.check_eq(session.credits, credits_after, "credit: already negative does not dig further")
	runner.check(int(advance.get("interest_owed", 0)) > 0, "credit: unpaid interest remains while negative")


static func _test_term_principal_installment(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-INST")
	session.player.reputation = 25
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for installment")
	runner.check(
		bool(CommercialCredit.draw(session, catalog, CREUS, 12000, 7).get("ok", false)),
		"credit: draw max for installment"
	)
	## Leave a large wallet so a full sweep would take far more than one installment.
	session.wallet.credits = 50000
	var day := CommodityEconomy.gst_day(session.world.gst_seconds)
	var advance := CommercialCredit.advance_for_corporation(session, CREUS)
	var rate := float(advance.get("daily_rate", 0.0))
	var expected_interest := maxi(1, int(round(12000.0 * rate)))
	var expected_principal := int(ceil(12000.0 / 7.0))
	var result := CommercialCredit.settle_to_day(session, catalog, day + 1)
	runner.check_eq(int(result.get("interest_collected", 0)), expected_interest, "credit: installment interest")
	runner.check_eq(
		int(result.get("principal_collected", 0)),
		expected_principal,
		"credit: installment principal is drawn/term not full wallet"
	)
	runner.check_eq(
		session.credits,
		50000 - expected_interest - expected_principal,
		"credit: wallet keeps the rest after installment"
	)
	advance = CommercialCredit.advance_for_corporation(session, CREUS)
	runner.check_eq(
		int(advance.get("principal", 0)),
		12000 - expected_principal,
		"credit: principal reduced by one installment"
	)


static func _test_overdue_rate(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-LATE")
	session.player.reputation = 15
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for overdue")
	runner.check(bool(CommercialCredit.draw(session, catalog, CREUS, 1000, 7).get("ok", false)), "credit: draw for overdue")
	var advance := CommercialCredit.advance_for_corporation(session, CREUS)
	var due := int(advance.get("due_day", 0))
	advance["last_settled_day"] = due
	advance["interest_owed"] = 0
	advance["principal"] = 1000
	session.wallet.credits = 0
	var rate := float(advance.get("daily_rate", 0.0))
	var overdue_interest := maxi(1, int(round(1000.0 * rate * 2.0)))
	CommercialCredit.settle_to_day(session, catalog, due + 1)
	advance = CommercialCredit.advance_for_corporation(session, CREUS)
	## Credits start at 0, so the overdue interest is collected and crosses zero.
	runner.check_eq(
		int(session.career.expenses_by_source.get(CareerStats.EXP_INTEREST, 0)),
		overdue_interest,
		"credit: overdue day accrues at double rate"
	)


static func _test_same_day_repay(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-REPAY")
	session.player.reputation = 15
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for repay")
	runner.check(bool(CommercialCredit.draw(session, catalog, CREUS, 1500, 7).get("ok", false)), "credit: draw for repay")
	var day := CommodityEconomy.gst_day(session.world.gst_seconds)
	runner.check(
		bool(CommercialCredit.repay(session, catalog, CREUS, 1500).get("ok", false)),
		"credit: same-day full repay"
	)
	runner.check(CommercialCredit.advance_for_corporation(session, CREUS).is_empty(), "credit: advance closed")
	runner.check_eq(
		int(session.career.expenses_by_source.get(CareerStats.EXP_ADVANCES, 0)),
		1500,
		"credit: principal repayment books expense"
	)
	CommercialCredit.settle_to_day(session, catalog, day + 1)
	runner.check_eq(CommercialCredit.unpaid_interest(session), 0, "credit: no accrual after clear")


static func _test_multi_day_catch_up(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-CATCH")
	session.player.reputation = 15
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for catch-up")
	runner.check(bool(CommercialCredit.draw(session, catalog, CREUS, 8000, 14).get("ok", false)), "credit: draw for catch-up")
	## Partial cash: enough for interest and a little principal on day one, then a zero-crossing.
	session.wallet.credits = 200
	var day := CommodityEconomy.gst_day(session.world.gst_seconds)
	var result := CommercialCredit.settle_to_day(session, catalog, day + 3)
	runner.check(int(result.get("accrued", 0)) > 0, "credit: catch-up accrues")
	runner.check(int(result.get("interest_collected", 0)) > 0, "credit: catch-up collects interest")
	runner.check(int(result.get("principal_collected", 0)) > 0, "credit: catch-up pays principal")
	var advance := CommercialCredit.advance_for_corporation(session, CREUS)
	runner.check(not advance.is_empty(), "credit: advance still open after three days")
	runner.check(int(advance.get("principal", 8000)) < 8000, "credit: principal reduced")
	runner.check_eq(int(advance.get("last_settled_day", 0)), day + 3, "credit: last settled catches up")


static func _test_published_profit_and_sanctions(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-PROF")
	session.player.reputation = 15
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for profit")
	session.career.record_charter_reward(5000)
	var base := CommercialCredit.published_profit(session)
	runner.check_eq(base, 5000, "credit: published profit matches ledger without liabilities")
	Sanctions.add_from_infraction(session.player, catalog, "unlawful_fire", "", session.world.gst_seconds)
	var fine := session.player.outstanding_sanction_fine()
	runner.check(fine > 0, "credit: sanction fine outstanding")
	runner.check_eq(
		CommercialCredit.published_profit(session),
		5000 - fine,
		"credit: unpaid sanction reduces published profit"
	)
	var worth := CareerWorth.nett_worth(session, catalog)
	var assets_without_liabilities := worth + CommercialCredit.liabilities(session)
	runner.check(
		worth == assets_without_liabilities - fine,
		"credit: nett worth includes sanction liability"
	)
	runner.check(bool(CommercialCredit.draw(session, catalog, CREUS, 1000, 7).get("ok", false)), "credit: draw under sanction")
	runner.check_eq(
		CommercialCredit.published_profit(session),
		5000 - fine,
		"credit: draw keeps published profit flat with sanction"
	)


static func _test_save_round_trip(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-SAVE")
	session.player.reputation = 40
	runner.check(_visit(session, catalog, CREUS_OFFICE), "credit: visit for save")
	runner.check(bool(CommercialCredit.draw(session, catalog, CREUS, 2500, 14).get("ok", false)), "credit: draw for save")
	session.player.reputation_profit_remainder = 420
	var data := SaveStore.build_save_data(
		session.player_to_dict(),
		session.to_dict(),
		session.ships_to_array(),
		{},
		{}
	)
	var loaded := GameSession.new()
	runner.check(loaded.from_save(catalog, data), "credit: save loads")
	runner.check_eq(loaded.player.commercial_advances.size(), 1, "credit: advances survive save")
	runner.check_eq(loaded.player.next_advance_id, session.player.next_advance_id, "credit: next id survives")
	runner.check_eq(loaded.player.reputation_profit_remainder, 420, "credit: profit remainder survives")
	var advance: Dictionary = loaded.player.commercial_advances[0]
	runner.check_eq(str(advance.get("corporation_id", "")), CREUS, "credit: corp id survives")
	runner.check_eq(int(advance.get("principal", 0)), 2500, "credit: principal survives")


static func _test_reputation_pool(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "CR-REP")
	runner.check_eq(session.player.reputation, 0, "credit: pool starts at 0 rep")
	CommercialCredit.award_reputation_from_profit(session, catalog, 999)
	runner.check_eq(session.player.reputation, 0, "credit: under threshold no point")
	runner.check_eq(session.player.reputation_profit_remainder, 999, "credit: remainder kept")
	CommercialCredit.award_reputation_from_profit(session, catalog, 1)
	runner.check_eq(session.player.reputation, 1, "credit: d1000 awards one point")
	runner.check_eq(session.player.reputation_profit_remainder, 0, "credit: remainder cleared")

	## Zero-basis commodity sale counts in full.
	var ship := session.get_current_owned_ship()
	runner.check(ship != null, "credit: has ship for commodity")
	if ship != null:
		ship.add_cargo("food_products", 2)
		## No cost basis recorded.
		var before_rep := session.player.reputation
		var before_rem := session.player.reputation_profit_remainder
		CommercialCredit.award_reputation_from_profit(session, catalog, 500)
		runner.check_eq(
			session.player.reputation_profit_remainder,
			before_rem + 500,
			"credit: zero-basis style gain fills pool"
		)
		runner.check_eq(session.player.reputation, before_rep, "credit: partial gain no point yet")

	## Charter cash does not fill the pool.
	var rem_before := session.player.reputation_profit_remainder
	session.career.record_charter_reward(5000)
	session.add_credits(5000)
	runner.check_eq(
		session.player.reputation_profit_remainder,
		rem_before,
		"credit: charter cash does not fill profit pool"
	)

	## Part sales do not call the pool (no hook); remainder unchanged after a synthetic part sale record.
	session.career.record_part_sale(800)
	runner.check_eq(
		session.player.reputation_profit_remainder,
		rem_before,
		"credit: part sales do not fill profit pool"
	)

class_name TestShareMarket
extends RefCounted

const CREUS_OFFICE := "corp_creus_proxima_office"
const CORP_ID := "creus"


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	_test_quotes_deterministic(runner, catalog)
	_test_event_decay(runner, catalog)
	_test_office_gate(runner, catalog)
	_test_spread_and_sell_limit(runner, catalog)
	_test_dividends(runner, catalog)
	_test_career_and_worth(runner, catalog)


static func _session(runner: TestRunner, catalog: Catalog, callsign: String) -> GameSession:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, callsign, "tester"), "share market: session starts")
	return session


static func _visit_creus(session: GameSession, catalog: Catalog) -> bool:
	return session.visit(catalog, CREUS_OFFICE)


static func _test_quotes_deterministic(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "SHR-Q")
	session.world.run_seed = 4242
	var day := 20
	var a := ShareMarket.quote(catalog, session, CORP_ID, day)
	var b := ShareMarket.quote(catalog, session, CORP_ID, day)
	runner.check_eq(a, b, "share market: quote is deterministic")
	runner.check(a > 0, "share market: quote positive")
	var nominal := ShareMarket.nominal_price(catalog, CORP_ID)
	var floor_v := int(floor(float(nominal) * 0.7))
	var ceiling_v := int(ceil(float(nominal) * 1.3))
	runner.check(a >= floor_v and a <= ceiling_v, "share market: quote within clamp")
	var other := ShareMarket.quote(catalog, session, "grc", day)
	runner.check(a != other, "share market: corporations differ")


static func _test_event_decay(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "SHR-E")
	session.world.run_seed = 7
	var base := ShareMarket.quote(catalog, session, CORP_ID, 100)
	ShareMarket.apply_event(
		session,
		{
			"corporation_id": CORP_ID,
			"start_day": 100,
			"price_shift": 0.2,
		}
	)
	var shocked := ShareMarket.quote(catalog, session, CORP_ID, 100)
	runner.check(shocked > base, "share market: event raises quote")
	var later := ShareMarket.quote(catalog, session, CORP_ID, 120)
	runner.check(later < shocked, "share market: event shift decays")


static func _test_office_gate(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "SHR-O")
	session.wallet.credits = 100000
	var blocked := ShareMarket.buy(session, catalog, CORP_ID, 1)
	runner.check(not bool(blocked.get("ok", false)), "share market: buy blocked without office")
	runner.check(_visit_creus(session, catalog), "share market: visit creus office")
	var ok := ShareMarket.buy(session, catalog, CORP_ID, 1)
	runner.check(bool(ok.get("ok", false)), "share market: buy at matching office")
	runner.check_eq(int(session.player.share_holdings.get(CORP_ID, 0)), 1, "share market: holding recorded")


static func _test_spread_and_sell_limit(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "SHR-S")
	session.wallet.credits = 100000
	runner.check(_visit_creus(session, catalog), "share market: visit for spread")
	var buy := ShareMarket.buy_price(catalog, session, CORP_ID)
	var sell := ShareMarket.sell_price(catalog, session, CORP_ID)
	runner.check(sell < buy, "share market: sell below buy")
	runner.check(ShareMarket.buy(session, catalog, CORP_ID, 2).get("ok", false), "share market: buy two")
	var oversell := ShareMarket.sell(session, catalog, CORP_ID, 3)
	runner.check(not bool(oversell.get("ok", false)), "share market: cannot oversell")
	var sold := ShareMarket.sell(session, catalog, CORP_ID, 2)
	runner.check(bool(sold.get("ok", false)), "share market: sell all")
	runner.check_eq(int(session.player.share_holdings.get(CORP_ID, 0)), 0, "share market: holding cleared")


static func _test_dividends(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "SHR-D")
	session.wallet.credits = 100000
	var start_week := session.world.share_dividend_week
	runner.check(start_week >= 0, "share market: new game sets dividend week")
	runner.check(_visit_creus(session, catalog), "share market: visit for dividends")
	runner.check(ShareMarket.buy(session, catalog, CORP_ID, 5).get("ok", false), "share market: buy for dividends")
	var before := session.credits
	var start_day := CommodityEconomy.gst_day(session.world.gst_seconds)
	## Jump two full weeks ahead so at least one week settles.
	var jump_day := (start_week + 2) * 7
	session.world.gst_seconds = float(jump_day) * float(GalacticCalendar.SECONDS_PER_DAY)
	var paid := ShareMarket.settle_dividends(session, catalog, jump_day)
	runner.check(paid > 0, "share market: dividends catch up across jump")
	runner.check(session.credits > before, "share market: wallet credited")
	runner.check_eq(
		session.world.share_dividend_week,
		ShareMarket.gst_week(jump_day),
		"share market: dividend week advances"
	)

	var fresh := _session(runner, catalog, "SHR-DN")
	var fresh_day := CommodityEconomy.gst_day(fresh.world.gst_seconds)
	var fresh_paid := ShareMarket.settle_dividends(fresh, catalog, fresh_day)
	runner.check_eq(fresh_paid, 0, "share market: new game does not back-pay")

	session.wallet.credits = before
	ShareMarket.apply_event(
		session,
		{
			"corporation_id": CORP_ID,
			"start_day": jump_day,
			"special_dividend": 12,
			"special_dividend_week": ShareMarket.gst_week(jump_day) + 1,
		}
	)
	var next_day := jump_day + 7
	session.world.gst_seconds = float(next_day) * float(GalacticCalendar.SECONDS_PER_DAY)
	var special_before := session.credits
	var special_paid := ShareMarket.settle_dividends(session, catalog, next_day)
	runner.check(special_paid >= 12 * 5, "share market: special dividend paid once")
	runner.check(session.credits >= special_before + 12 * 5, "share market: special credits")
	var again := ShareMarket.settle_dividends(session, catalog, next_day)
	runner.check_eq(again, 0, "share market: special not double-paid same week")


static func _test_career_and_worth(runner: TestRunner, catalog: Catalog) -> void:
	var session := _session(runner, catalog, "SHR-W")
	session.wallet.credits = 100000
	runner.check(_visit_creus(session, catalog), "share market: visit for worth")
	var before_worth := CareerWorth.nett_worth(session, catalog)
	runner.check(ShareMarket.buy(session, catalog, CORP_ID, 3).get("ok", false), "share market: buy for worth")
	runner.check(
		int(session.career.expenses_by_source.get(CareerStats.EXP_SHARES, 0)) > 0,
		"share market: purchase recorded as share expense"
	)
	var after_worth := CareerWorth.nett_worth(session, catalog)
	## Credits fall by buy price; portfolio adds sell price — nett should drop by the spread only.
	runner.check(after_worth < before_worth, "share market: nett worth includes portfolio at sell")
	runner.check(
		ShareMarket.portfolio_value(session, catalog) > 0,
		"share market: portfolio value positive"
	)
	var sold := ShareMarket.sell(session, catalog, CORP_ID, 3)
	runner.check(bool(sold.get("ok", false)), "share market: sell for revenue")
	runner.check(
		int(session.career.revenue_by_source.get(CareerStats.REV_SHARES, 0)) > 0,
		"share market: sale recorded as share revenue"
	)

class_name TestBalanceMetrics
extends RefCounted

const QUICK_OPTIONS := {"trade_days": 2, "charter_days": 1, "charter_seeds": [7]}

## Sections that stay populated whatever the catalog holds. The rest (dominated modules, outliers,
## bounty tables) may legitimately empty out once their findings are fixed.
const ALWAYS_POPULATED: Array[String] = [
	"settings",
	"templates",
	"template_loads",
	"template_earnings",
	"refit_holds",
	"trade_commodities",
	"charters",
	"module_dominance",
	"weapons",
	"mount_tiers",
	"fuel_bands",
	"fuel_templates",
	"repair_rates",
	"repair_templates",
	"shares",
	"commercial_credit",
	"reputation_value",
	"backgrounds",
	"code_checks",
]


static func run(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	_test_dominance_fixture(runner)
	_test_power_law_fit(runner)
	_test_cell_format(runner)
	_test_markdown_alignment(runner)
	_test_parts_sale_below_used_price(runner, catalog)
	_test_hoisted_offer_checks(runner, catalog)
	_test_attack_drone_hull_dps(runner, catalog)
	_test_price_curve_residual_band(runner, catalog)
	_test_template_charter_aggregation(runner, catalog)
	_test_sections(runner, catalog)


static func _test_hoisted_offer_checks(runner: TestRunner, catalog: Catalog) -> void:
	var template_id := "pegasus_p101"
	var template := catalog.get_ship_def(template_id)
	runner.check(template != null, "balance: hoist fixture template present")
	if template == null:
		return
	var habitat_id := "proxima_habitat"
	var owned := OwnedShip.from_template(
		catalog,
		{
			"id": "hoist_probe",
			"template_id": template_id,
			"chassis_id": template.chassis,
			"location": habitat_id,
		}
	)
	var assembled := ShipAssembler.assemble_owned(catalog, owned)
	var session := GameSession.new()
	session.world.docked = true
	session.world.habitat_id = habitat_id
	session.fleet.owned_ships.append(owned)

	var passenger_offer := {
		"quantity": 1,
		"life_support": "spartan",
		"hops": 1,
		"requires_player_affiliation": false,
		"min_reputation": 0,
	}
	var passenger_public := PassengerCharters.evaluate_offer_for_ship(
		session, catalog, passenger_offer, owned.id, 0
	)
	var passenger_hoisted := PassengerCharters.evaluate_offer_for_assembled(
		session, catalog, passenger_offer, owned, assembled, 0
	)
	runner.check_eq(
		bool(passenger_public.get("ok", false)),
		bool(passenger_hoisted.get("ok", false)),
		"balance: passenger hoist matches public check"
	)
	runner.check_eq(
		str(passenger_public.get("reason", "")),
		str(passenger_hoisted.get("reason", "")),
		"balance: passenger hoist reason matches"
	)

	var freight_offer := {
		"tonnes": 1.0,
		"requires_capabilities": [],
		"life_support_seats": 0,
		"compute_demand": 0.0,
		"power_demand": 0.0,
		"min_reputation": 0,
	}
	var freight_public := FreightCharters.evaluate_offer_for_ship(
		session, catalog, freight_offer, owned.id, {}
	)
	var freight_hoisted := FreightCharters.evaluate_offer_for_assembled(
		session, catalog, freight_offer, owned, assembled, {}, {}
	)
	runner.check_eq(
		bool(freight_public.get("ok", false)),
		bool(freight_hoisted.get("ok", false)),
		"balance: freight hoist matches public check"
	)
	runner.check_eq(
		str(freight_public.get("reason", "")),
		str(freight_hoisted.get("reason", "")),
		"balance: freight hoist reason matches"
	)


static func _entry(id: String, cost: float, high: Dictionary, low: Dictionary, capabilities: Array = [], group: String = "g") -> Dictionary:
	var lows := low.duplicate()
	lows["cost"] = cost
	return {"id": id, "group": group, "cost": cost, "high": high, "low": lows, "capabilities": capabilities}


static func _test_dominance_fixture(runner: TestRunner) -> void:
	var entries := [
		_entry("base", 100.0, {"output": 10.0}, {"mass": 1.0}),
		_entry("pricier_clone", 120.0, {"output": 10.0}, {"mass": 1.0}),
		_entry("twin", 100.0, {"output": 10.0}, {"mass": 1.0}),
		_entry("cheap_weak", 90.0, {"output": 9.0}, {"mass": 1.0}),
		_entry("special", 150.0, {"output": 10.0}, {"mass": 1.0}, ["luxury"]),
		_entry("other_mount", 120.0, {"output": 10.0}, {"mass": 1.0}, [], "h"),
	]
	var by := {}
	for pair_variant in BalanceMetrics.dominated_pairs(entries):
		var pair: Dictionary = pair_variant
		by[pair["id"]] = pair["by"]
	runner.check(by.has("pricier_clone"), "balance: dearer clone is dominated")
	runner.check(str(by.get("pricier_clone", "")) in ["base", "twin"], "balance: dominator is a cheaper equal")
	runner.check(not by.has("base") and not by.has("twin"), "balance: identical modules do not dominate each other")
	runner.check(not by.has("cheap_weak"), "balance: cheaper and weaker is a trade-off, not dominated")
	runner.check(not by.has("special"), "balance: a capability the others lack prevents dominance")
	runner.check(not by.has("other_mount"), "balance: different mount groups are not compared")
	var plain := _entry("plain", 100.0, {"output": 10.0}, {"mass": 1.0})
	var flagged := _entry("flagged", 100.0, {"output": 10.0}, {"mass": 1.0}, ["luxury"])
	runner.check(BalanceMetrics.dominates(flagged, plain), "balance: extra capability at equal stats dominates")
	runner.check(not BalanceMetrics.dominates(plain, flagged), "balance: missing capability never dominates")


static func _test_power_law_fit(runner: TestRunner) -> void:
	var points: Array = []
	for x in [1.0, 2.0, 4.0, 8.0]:
		points.append({"x": x, "y": 3.0 * pow(x, 1.5)})
	var fit := BalanceMetrics.fit_power_law(points)
	runner.check(absf(float(fit["exponent"]) - 1.5) < 0.001, "balance: power-law exponent recovered")
	runner.check(absf(float(fit["scale"]) - 3.0) < 0.001, "balance: power-law scale recovered")


## Life support, cargo, and fuel|* residuals stay in the 0.7–1.4 design band after stated premiums.
static func _test_price_curve_residual_band(runner: TestRunner, catalog: Catalog) -> void:
	var ctx := BalanceMetrics.build_context(catalog, {"phases": ["weapons"]})
	var checked := 0
	const BAND_LO := 0.7
	const BAND_HI := 1.4
	const TOLERANCE := 0.05
	for curve_variant in BalanceMetrics._price_curves(ctx):
		var curve: Dictionary = curve_variant
		var group := str(curve.get("group", ""))
		var watch := group == "life_support" or group == "cargo" or group.begins_with("fuel|")
		if not watch:
			continue
		for point_variant in curve["points"]:
			var point: Dictionary = point_variant
			var ratio := float(point.get("ratio", 0.0))
			checked += 1
			runner.check(
				ratio + TOLERANCE >= BAND_LO and ratio - TOLERANCE <= BAND_HI,
				"balance: %s %s residual %.3f inside 0.7–1.4" % [group, point.get("id", "?"), ratio]
			)
	runner.check(checked >= 1, "balance: residual band saw life_support, cargo, or fuel curves")


## Empty boards stay out of template charter medians (same rule as Value(R)).
static func _test_template_charter_aggregation(runner: TestRunner, catalog: Catalog) -> void:
	var options := QUICK_OPTIONS.duplicate()
	options["phases"] = ["charters", "templates", "earnings"]
	var ctx := BalanceMetrics.build_context(catalog, options)
	var by_id := {}
	for probe_variant in ctx["templates"]:
		var probe: Dictionary = probe_variant
		by_id[str(probe.get("id", ""))] = probe
	runner.check(by_id.has("pegasus_p101"), "balance: P101 template present for charter aggregation")
	runner.check(by_id.has("blackbird_bb_10r"), "balance: Blackbird 10R present for charter aggregation")
	if by_id.has("pegasus_p101"):
		var hauler: Dictionary = by_id["pegasus_p101"]
		var hauler_one := float((hauler.get("earnings", {}) as Dictionary).get("charter_one_hop", 0.0))
		runner.check(
			hauler_one > 0.0,
			"balance: P101 best 1-hop charter > 0 when empty boards are omitted (%.0f)" % hauler_one
		)
	if by_id.has("blackbird_bb_10r"):
		var scout: Dictionary = by_id["blackbird_bb_10r"]
		var scout_one := float((scout.get("earnings", {}) as Dictionary).get("charter_one_hop", -1.0))
		runner.check_eq(
			scout_one,
			0.0,
			"balance: Blackbird 10R best 1-hop charter stays 0 (no feasible charter work)"
		)


static func _test_cell_format(runner: TestRunner) -> void:
	runner.check_eq(BalanceMetrics.format_cell(1234567), "1,234,567", "balance: ints grouped")
	runner.check_eq(BalanceMetrics.format_cell(-4321), "-4,321", "balance: negative ints grouped")
	runner.check_eq(BalanceMetrics.format_cell(12.345), "12.3", "balance: tens keep one decimal")
	runner.check_eq(BalanceMetrics.format_cell(-0.0001), "0.00", "balance: no negative zero")
	runner.check_eq(BalanceMetrics.format_cell(NAN), BalanceMetrics.NONE, "balance: non-finite shows a dash")
	runner.check_eq(BalanceMetrics.format_cell(true), "yes", "balance: bools read yes or no")
	runner.check_eq(BalanceMetrics.format_cell("a|b"), "a/b", "balance: pipes cannot break a table")


static func _test_markdown_alignment(runner: TestRunner) -> void:
	var text := BalanceMetrics.render_markdown([
		{"id": "fixture", "title": "Fixture", "columns": ["Name", "Value"], "rows": [["a", 1], ["b", 2.5]], "notes": []},
	])
	runner.check(text.contains("## Fixture"), "balance: section heading rendered")
	runner.check(text.contains("| --- | ---: |"), "balance: numeric columns right-aligned")
	runner.check(text.contains("| b | 2.50 |"), "balance: rows rendered through format_cell")


## Attack bays credit nested guns for hull DPS; sensor-only bays stay at zero.
static func _test_attack_drone_hull_dps(runner: TestRunner, catalog: Catalog) -> void:
	var bare := AssembledShip.new()
	var reference := BalanceMetrics._reference_armour(catalog)
	var armoured: AssembledShip = reference.get("assembled", bare)
	var hornet := catalog.get_module_def("go_hornet_bay")
	var lark := catalog.get_module_def("merc_lark_survey")
	runner.check(hornet != null and lark != null, "balance: drone SKUs present")
	if hornet == null or lark == null:
		return
	var hornet_stats := BalanceMetrics.weapon_stats(catalog, hornet, bare, armoured)
	var lark_stats := BalanceMetrics.weapon_stats(catalog, lark, bare, armoured)
	runner.check(
		float(hornet_stats.get("hull_dps", 0.0)) > 0.0,
		"balance: Hornet bay credits nested attack weapon hull DPS"
	)
	runner.check_eq(
		float(lark_stats.get("hull_dps", 0.0)),
		0.0,
		"balance: sensor-only Lark bay stays at zero hull DPS"
	)
	var ctx := BalanceMetrics.build_context(catalog, {
		"phases": ["weapons", "templates"],
	})
	var mothership_best := 0.0
	var mothership_id := ""
	for probe_variant in ctx["templates"]:
		var probe: Dictionary = probe_variant
		if str(probe.get("id", "")) != "wolff_mothership":
			continue
		var best: Dictionary = probe.get("best_weapon", {})
		mothership_best = float(best.get("hull_dps", 0.0))
		mothership_id = str(best.get("id", ""))
		break
	runner.check(mothership_best > 0.0, "balance: Mothership best weapon has hull DPS")
	runner.check(
		mothership_id in ["go_hornet_bay", "hw_helios_light_laser"],
		"balance: Mothership best weapon is Hornet or Helios laser (%s)" % mothership_id
	)
	var empty_threat := {"hull_scale": 1.0, "escort_count": 0}
	var mothership_strength := BountyCharters.target_pay_strength(
		catalog, "wolff_mothership", empty_threat
	)
	var unarmed_strength := BountyCharters.target_pay_strength(catalog, "lancer_2sd", empty_threat)
	runner.check(
		mothership_strength > unarmed_strength,
		"balance: Mothership bounty strength above unarmed floor (%.3f > %.3f)"
		% [mothership_strength, unarmed_strength]
	)


## Stripping a used ship and selling the parts must never pay more than the ship cost.
static func _test_parts_sale_below_used_price(runner: TestRunner, catalog: Catalog) -> void:
	var cache := {}
	var checked := 0
	var cheapest_margin := INF
	for template_variant in catalog.ships_by_id.keys():
		var template_id := str(template_variant)
		var parts := BalanceMetrics.parts_sale_value(catalog, template_id, cache)
		var used := ShipAssembly.used_ship_price(catalog, template_id)
		if used <= 0:
			continue
		checked += 1
		cheapest_margin = minf(cheapest_margin, float(used - parts))
		runner.check(parts < used, "balance: %s parts sale (%d) below used price (%d)" % [template_id, parts, used])
	runner.check(checked >= 1, "balance: at least one template priced")
	runner.check(cheapest_margin > 0.0, "balance: every strip-and-sell loses money")


static func _test_sections(runner: TestRunner, catalog: Catalog) -> void:
	var sections := BalanceMetrics.build_all(catalog, QUICK_OPTIONS)
	runner.check(sections.size() >= ALWAYS_POPULATED.size(), "balance: every section built")
	var by_id := {}
	for section_variant in sections:
		var section: Dictionary = section_variant
		var id := str(section.get("id", ""))
		by_id[id] = section
		var columns: Array = section.get("columns", [])
		var rows: Array = section.get("rows", [])
		runner.check(not id.is_empty() and not str(section.get("title", "")).is_empty(), "balance: section has id and title")
		runner.check(not columns.is_empty(), "balance: %s has columns" % id)
		var shaped := true
		var finite := true
		for row_variant in rows:
			var row: Array = row_variant
			if row.size() != columns.size():
				shaped = false
			for cell in row:
				if typeof(cell) == TYPE_FLOAT and not is_finite(float(cell)):
					finite = false
		runner.check(shaped, "balance: %s rows match its columns" % id)
		runner.check(finite, "balance: %s has only finite numbers" % id)
	for id in ALWAYS_POPULATED:
		runner.check(by_id.has(id), "balance: %s section present" % id)
		if by_id.has(id):
			runner.check(not ((by_id[id] as Dictionary)["rows"] as Array).is_empty(), "balance: %s has rows" % id)

	if by_id.has("backgrounds"):
		var excluded := false
		var credit_col := -1
		var bg_columns: Array = (by_id["backgrounds"] as Dictionary)["columns"]
		for col_i in bg_columns.size():
			if str(bg_columns[col_i]) == "Day-one credit":
				credit_col = col_i
				break
		runner.check(credit_col >= 0, "balance: backgrounds report day-one credit")
		for row_variant in (by_id["backgrounds"] as Dictionary)["rows"]:
			var bg_row: Array = row_variant
			if str(bg_row[0]) in BalanceMetrics.EXCLUDED_BACKGROUNDS:
				excluded = true
			if credit_col >= 0 and credit_col < bg_row.size():
				runner.check(
					not str(bg_row[credit_col]).is_empty(),
					"balance: %s has a day-one credit cell" % str(bg_row[0])
				)
		runner.check(not excluded, "balance: test-only backgrounds are left out")
	if by_id.has("shares"):
		var share_rows: Array = (by_id["shares"] as Dictionary)["rows"]
		var has_principal := false
		for row_variant in share_rows:
			var label := str((row_variant as Array)[0])
			if label.begins_with("Principal"):
				has_principal = true
				break
		runner.check(has_principal, "balance: shares section has a Principal row")
	if by_id.has("commercial_credit"):
		var credit_rows: Array = (by_id["commercial_credit"] as Dictionary)["rows"]
		var band_count := 0
		for band_variant in catalog.get_commercial_credit_config().get("bands", []):
			if typeof(band_variant) == TYPE_DICTIONARY:
				band_count += 1
		runner.check_eq(
			credit_rows.size(),
			band_count,
			"balance: one commercial-credit row per reputation band"
		)
	if by_id.has("reputation_value"):
		var rep_rows: Array = (by_id["reputation_value"] as Dictionary)["rows"]
		var has_value := false
		for row_variant in rep_rows:
			if str((row_variant as Array)[0]).begins_with("Value("):
				has_value = true
				break
		runner.check(has_value, "balance: reputation_value emits Value(R)")
	if by_id.has("templates"):
		runner.check(
			((by_id["templates"] as Dictionary)["rows"] as Array).size() == catalog.ships_by_id.size(),
			"balance: one template row per ship template"
		)
	var markdown := BalanceMetrics.render_markdown(sections)
	runner.check(markdown.contains("| Template |"), "balance: markdown renders the template table")

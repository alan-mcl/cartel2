extends GameScreen

const INVESTOR_TAB_TITLE := "Investor relations"

var _building: Dictionary = {}
var _root: VBoxContainer
var _quote_label: Label
var _dividend_label: Label
var _holding_label: Label
var _tier_label: Label
var _qty_spin: SpinBox
var _buy_button: Button
var _sell_button: Button
var _status_label: Label
var _portfolio_list: ItemList
var _structure_ready := false


func _ready() -> void:
	_root = VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_theme_constant_override("separation", 8)
	add_child(_root)


func configure(building: Dictionary) -> void:
	_building = building.duplicate(true)


func session_changed() -> void:
	if not is_node_ready() or _context == null:
		return
	UiPatterns.refresh_soft_or_full(
		Callable(self, "_can_soft_refresh"),
		Callable(self, "_soft_refresh"),
		Callable(self, "refresh")
	)


func refresh() -> void:
	if not is_node_ready() or _context == null:
		return
	_ensure_structure()
	_present()


func _can_soft_refresh() -> bool:
	return _structure_ready and _quote_label != null and is_instance_valid(_quote_label)


func _soft_refresh() -> void:
	_present()


func _ensure_structure() -> void:
	if _structure_ready and _quote_label != null and is_instance_valid(_quote_label):
		return
	_clear_children(_root)
	_structure_ready = true

	_quote_label = _body_label()
	_root.add_child(_quote_label)
	_dividend_label = _body_label()
	_root.add_child(_dividend_label)
	_holding_label = _body_label()
	_root.add_child(_holding_label)
	_tier_label = _body_label()
	_root.add_child(_tier_label)

	var trade_row := HBoxContainer.new()
	trade_row.add_theme_constant_override("separation", 8)
	_root.add_child(trade_row)

	var qty_label := Label.new()
	qty_label.text = "Quantity"
	trade_row.add_child(qty_label)

	_qty_spin = SpinBox.new()
	_qty_spin.min_value = 1
	_qty_spin.max_value = 9999
	_qty_spin.value = 1
	_qty_spin.rounded = true
	_qty_spin.custom_minimum_size = Vector2(120, 0)
	trade_row.add_child(_qty_spin)

	_buy_button = Button.new()
	_buy_button.text = "Buy"
	_buy_button.pressed.connect(_on_buy_pressed)
	trade_row.add_child(_buy_button)

	_sell_button = Button.new()
	_sell_button.text = "Sell"
	_sell_button.pressed.connect(_on_sell_pressed)
	trade_row.add_child(_sell_button)

	_status_label = _body_label()
	_root.add_child(_status_label)

	var portfolio_title := Label.new()
	portfolio_title.text = "Portfolio"
	_root.add_child(portfolio_title)

	_portfolio_list = ItemList.new()
	_portfolio_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portfolio_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portfolio_list.custom_minimum_size = Vector2(0, 120)
	_root.add_child(_portfolio_list)


func _present() -> void:
	if _context == null or _context.session == null or _context.catalog == null:
		return
	var corp_id := str(_building.get("corporation_id", "")).strip_edges()
	if corp_id.is_empty():
		_quote_label.text = "No corporation assigned to this office."
		_dividend_label.text = ""
		_holding_label.text = ""
		_tier_label.text = ""
		_status_label.text = ""
		_buy_button.disabled = true
		_sell_button.disabled = true
		_portfolio_list.clear()
		return

	var catalog := _context.catalog
	var session := _context.session
	var day := CommodityEconomy.gst_day(session.world.gst_seconds)
	var corp := catalog.get_corporation(corp_id)
	var ticker := MessageEmitterTokens.corp_ticker(corp)
	if ticker.is_empty():
		ticker = corp_id
	var mid := ShareMarket.quote(catalog, session, corp_id, day)
	var buy := ShareMarket.buy_price(catalog, session, corp_id, day)
	var sell := ShareMarket.sell_price(catalog, session, corp_id, day)
	var day_delta := ShareMarket.day_change(catalog, session, corp_id, day)
	var week_delta := ShareMarket.week_change(catalog, session, corp_id, day)
	_quote_label.text = "%s  d%d  day %+d  week %+d  · buy d%d / sell d%d" % [
		ticker,
		mid,
		day_delta,
		week_delta,
		buy,
		sell,
	]

	var last_div := ShareMarket.last_dividend_per_share(catalog, session, corp_id, day)
	var next_gst := ShareMarket.next_dividend_gst_seconds(day)
	var next_date := GalacticCalendar.format_date_only(next_gst)
	var event := ShareMarket.event_for_corporation(session, corp_id)
	var special := int(event.get("special_dividend", 0))
	var special_week := int(event.get("special_dividend_week", -1))
	var dividend_text := "Last dividend d%d / share · next disbursement %s" % [last_div, next_date]
	if special > 0 and special_week >= ShareMarket.gst_week(day):
		dividend_text += " · special d%d declared" % special
	var notice := str(event.get("headline", "")).strip_edges()
	if not notice.is_empty():
		dividend_text += "\nNotice: %s" % notice
	_dividend_label.text = dividend_text

	var held := ShareholderStanding.shares_held(session, corp_id)
	var value := sell * held
	var avg := ShareMarket.average_cost(session, corp_id)
	_holding_label.text = "Your holding: %d shares · value d%d · average cost d%d" % [
		held,
		value,
		avg,
	]

	var tier := ShareholderStanding.tier_for(session, catalog, corp_id)
	var next_tier := ShareholderStanding.next_tier(session, catalog, corp_id)
	if tier.is_empty():
		_tier_label.text = "Standing: none"
		if not next_tier.is_empty():
			_tier_label.text += " · next %s at %d shares" % [
				str(next_tier.get("name", "")),
				int(next_tier.get("min_shares", 0)),
			]
	else:
		var benefits: PackedStringArray = PackedStringArray()
		benefits.append("%d desk charters" % int(tier.get("desk_offers", 0)))
		var bonus := float(tier.get("charter_rate_bonus", 0.0))
		if bonus > 0.0:
			benefits.append("+%d%% charter rate" % int(round(bonus * 100.0)))
		var credit_discount := float(tier.get("credit_rate_discount", 0.0))
		if credit_discount > 0.0:
			benefits.append("-%d%% credit rate" % int(round(credit_discount * 100.0)))
		if bool(tier.get("principal_fares", false)):
			benefits.append("Principal fares")
		_tier_label.text = "Standing: %s (%s)" % [
			str(tier.get("name", "")),
			", ".join(benefits),
		]
		if not next_tier.is_empty():
			_tier_label.text += " · next %s at %d shares" % [
				str(next_tier.get("name", "")),
				int(next_tier.get("min_shares", 0)),
			]

	var desk := ShareMarket.desk_corporation(session, catalog)
	var can_trade := desk == corp_id
	_buy_button.disabled = not can_trade
	_sell_button.disabled = not can_trade or held <= 0
	if not can_trade:
		_status_label.text = "Visit this corporation's Investor Relations office to trade."
	elif held <= 0:
		_status_label.text = "No shares held."
	else:
		_status_label.text = ""

	_portfolio_list.clear()
	var ids: Array = session.player.share_holdings.keys()
	ids.sort()
	for id_variant in ids:
		var id := str(id_variant)
		var count := int(session.player.share_holdings.get(id, 0))
		if count <= 0:
			continue
		var row_corp := catalog.get_corporation(id)
		var row_name := str(row_corp.get("name", id))
		var row_sell := ShareMarket.sell_price(catalog, session, id, day)
		_portfolio_list.add_item("%s · %d · d%d" % [row_name, count, row_sell * count])


func _on_buy_pressed() -> void:
	if _context == null:
		return
	var corp_id := str(_building.get("corporation_id", "")).strip_edges()
	var result := ShareMarket.buy(_context.session, _context.catalog, corp_id, int(_qty_spin.value))
	_status_label.text = str(result.get("reason", ""))
	_present()


func _on_sell_pressed() -> void:
	if _context == null:
		return
	var corp_id := str(_building.get("corporation_id", "")).strip_edges()
	var result := ShareMarket.sell(_context.session, _context.catalog, corp_id, int(_qty_spin.value))
	_status_label.text = str(result.get("reason", ""))
	_present()


func _body_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		child.queue_free()

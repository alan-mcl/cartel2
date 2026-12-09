extends GameScreen

var _building: Dictionary = {}
var _root: VBoxContainer
var _standing_label: Label
var _quote_label: Label
var _advance_label: Label
var _amount_spin: SpinBox
var _term_option: OptionButton
var _draw_button: Button
var _repay_amount_spin: SpinBox
var _repay_button: Button
var _repay_all_button: Button
var _status_label: Label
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

	_standing_label = _body_label()
	_root.add_child(_standing_label)
	_quote_label = _body_label()
	_root.add_child(_quote_label)
	_advance_label = _body_label()
	_root.add_child(_advance_label)

	var draw_row := HBoxContainer.new()
	draw_row.add_theme_constant_override("separation", 8)
	_root.add_child(draw_row)

	var amount_label := Label.new()
	amount_label.text = "Draw"
	draw_row.add_child(amount_label)

	_amount_spin = SpinBox.new()
	_amount_spin.min_value = 500
	_amount_spin.max_value = 40000
	_amount_spin.step = 100
	_amount_spin.value = 500
	_amount_spin.rounded = true
	_amount_spin.custom_minimum_size = Vector2(140, 0)
	draw_row.add_child(_amount_spin)

	var term_label := Label.new()
	term_label.text = "Term"
	draw_row.add_child(term_label)

	_term_option = OptionButton.new()
	_term_option.custom_minimum_size = Vector2(120, 0)
	draw_row.add_child(_term_option)

	_draw_button = Button.new()
	_draw_button.text = "Draw advance"
	_draw_button.pressed.connect(_on_draw_pressed)
	draw_row.add_child(_draw_button)

	var repay_row := HBoxContainer.new()
	repay_row.add_theme_constant_override("separation", 8)
	_root.add_child(repay_row)

	var repay_label := Label.new()
	repay_label.text = "Repay"
	repay_row.add_child(repay_label)

	_repay_amount_spin = SpinBox.new()
	_repay_amount_spin.min_value = 1
	_repay_amount_spin.max_value = 1
	_repay_amount_spin.value = 1
	_repay_amount_spin.rounded = true
	_repay_amount_spin.custom_minimum_size = Vector2(140, 0)
	repay_row.add_child(_repay_amount_spin)

	_repay_button = Button.new()
	_repay_button.text = "Repay"
	_repay_button.pressed.connect(_on_repay_pressed)
	repay_row.add_child(_repay_button)

	_repay_all_button = Button.new()
	_repay_all_button.text = "Repay all"
	_repay_all_button.pressed.connect(_on_repay_all_pressed)
	repay_row.add_child(_repay_all_button)

	_status_label = _body_label()
	_root.add_child(_status_label)


func _present() -> void:
	if _context == null or _context.session == null or _context.catalog == null:
		return
	var corp_id := str(_building.get("corporation_id", "")).strip_edges()
	var catalog := _context.catalog
	var session := _context.session
	if corp_id.is_empty():
		_standing_label.text = "No corporation assigned to this office."
		_quote_label.text = ""
		_advance_label.text = ""
		_status_label.text = ""
		_draw_button.disabled = true
		_repay_button.disabled = true
		_repay_all_button.disabled = true
		return

	var band := CommercialCredit.band_for(session, catalog)
	var cfg := CommercialCredit.config(catalog)
	var terms: Array = cfg.get("term_days", [7, 14])
	_term_option.clear()
	for term_variant in terms:
		var days := int(term_variant)
		_term_option.add_item("%d days" % days, days)
	if _term_option.item_count > 0 and _term_option.selected < 0:
		_term_option.select(0)

	var open_count := CommercialCredit.open_advances(session).size()
	if band.is_empty():
		_standing_label.text = (
			"Reputation %d · commercial credit requires reputation above 0."
			% session.player.reputation
		)
		_quote_label.text = ""
	else:
		var limit := int(band.get("limit", 0))
		var max_advances := int(band.get("max_advances", 1))
		var rate := CommercialCredit.quoted_daily_rate(session, catalog, corp_id)
		var discount := ShareholderStanding.credit_rate_discount(session, catalog, corp_id)
		_standing_label.text = (
			"Reputation %d · limit d%d per advance · %d of %d advances open"
			% [session.player.reputation, limit, open_count, max_advances]
		)
		var rate_text := "Quoted daily rate %.2f%%" % (rate * 100.0)
		if discount > 0.0:
			rate_text += " (shareholder discount %d%%)" % int(round(discount * 100.0))
		_quote_label.text = rate_text
		_amount_spin.min_value = int(cfg.get("min_draw", 500))
		_amount_spin.max_value = limit
		if _amount_spin.value > limit:
			_amount_spin.value = limit
		if _amount_spin.value < _amount_spin.min_value:
			_amount_spin.value = _amount_spin.min_value

	var advance := CommercialCredit.advance_for_corporation(session, corp_id)
	if advance.is_empty():
		_advance_label.text = "No open advance with this corporation."
		_repay_amount_spin.max_value = 1
		_repay_amount_spin.value = 1
		_repay_button.disabled = true
		_repay_all_button.disabled = true
	else:
		var principal := int(advance.get("principal", 0))
		var interest := int(advance.get("interest_owed", 0))
		var balance := principal + interest
		var due_day := int(advance.get("due_day", 0))
		var day := CommodityEconomy.gst_day(session.world.gst_seconds)
		var due_text := "due in %d days" % maxi(0, due_day - day)
		if day > due_day:
			due_text = "overdue"
		elif day == due_day:
			due_text = "due today"
		var installment := CommercialCredit.principal_installment(advance)
		_advance_label.text = (
			"Open advance: principal d%d · interest d%d · total d%d · %s · %.2f%% daily · d%d principal/day"
			% [
				principal,
				interest,
				balance,
				due_text,
				float(advance.get("daily_rate", 0.0)) * 100.0,
				installment,
			]
		)
		_repay_amount_spin.max_value = maxi(1, balance)
		if _repay_amount_spin.value > balance:
			_repay_amount_spin.value = balance
		var desk := ShareMarket.desk_corporation(session, catalog)
		var can_repay := desk == corp_id and balance > 0 and session.credits > 0
		_repay_button.disabled = not can_repay
		_repay_all_button.disabled = not can_repay

	var desk_ok := ShareMarket.desk_corporation(session, catalog) == corp_id
	var can_draw := (
		desk_ok
		and not band.is_empty()
		and advance.is_empty()
		and bool(CommercialCredit.can_draw(
			session,
			catalog,
			corp_id,
			int(_amount_spin.value),
			_selected_term_days()
		).get("ok", false))
	)
	_draw_button.disabled = not can_draw
	if not desk_ok:
		_status_label.text = "Visit this corporation's office to draw or repay."
	elif _status_label.text.begins_with("Visit"):
		_status_label.text = ""


func _selected_term_days() -> int:
	if _term_option == null or _term_option.item_count <= 0:
		return 7
	var index := _term_option.selected
	if index < 0:
		index = 0
	return int(_term_option.get_item_id(index))


func _on_draw_pressed() -> void:
	if _context == null:
		return
	var corp_id := str(_building.get("corporation_id", "")).strip_edges()
	var result := CommercialCredit.draw(
		_context.session,
		_context.catalog,
		corp_id,
		int(_amount_spin.value),
		_selected_term_days()
	)
	_status_label.text = str(result.get("reason", ""))
	if bool(result.get("ok", false)):
		_status_label.text = _context.session.player.last_log
	_present()


func _on_repay_pressed() -> void:
	if _context == null:
		return
	var corp_id := str(_building.get("corporation_id", "")).strip_edges()
	var result := CommercialCredit.repay(
		_context.session,
		_context.catalog,
		corp_id,
		int(_repay_amount_spin.value)
	)
	_status_label.text = str(result.get("reason", ""))
	if bool(result.get("ok", false)):
		_status_label.text = _context.session.player.last_log
	_present()


func _on_repay_all_pressed() -> void:
	if _context == null:
		return
	var corp_id := str(_building.get("corporation_id", "")).strip_edges()
	var advance := CommercialCredit.advance_for_corporation(_context.session, corp_id)
	if advance.is_empty():
		return
	var balance := int(advance.get("principal", 0)) + int(advance.get("interest_owed", 0))
	var amount := mini(balance, maxi(0, _context.session.credits))
	var result := CommercialCredit.repay(_context.session, _context.catalog, corp_id, amount)
	_status_label.text = str(result.get("reason", ""))
	if bool(result.get("ok", false)):
		_status_label.text = _context.session.player.last_log
	_present()


func _body_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		child.queue_free()

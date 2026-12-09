extends GameScreen

const TAPE_TOP_UP_MAX_TRIES := 12

var _selected_commodity_id: String = ""
var _market_commodity_ids: PackedStringArray = PackedStringArray()
var _market_listings: Array[Dictionary] = []
var _commodity_item_list: ItemList
var _suppress_commodity_select: bool = false
var _listings_host: VBoxContainer
var _tape_bar: MessageBar
var _tape_rng := RandomNumberGenerator.new()
var _tape_started := false


func _ready() -> void:
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 8)
	add_child(layout)

	_tape_bar = UiPatterns.message_bar()
	_tape_bar.set_tag("PRICE DATA")
	layout.add_child(_tape_bar)

	_listings_host = VBoxContainer.new()
	_listings_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_listings_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_listings_host)

	_tape_rng.randomize()
	set_process(false)


func _process(_delta: float) -> void:
	if not _tape_started or not is_inside_tree():
		return
	if _context == null or _context.session == null or _context.catalog == null:
		return
	_top_up_tape()


func _enqueue_tape_line() -> bool:
	var line := ExchangePriceTape.next_print(_context.session, _context.catalog, _tape_rng)
	if line.is_empty():
		return false
	return _tape_bar.play_line(line, true, true)


func _top_up_tape() -> void:
	var tries := 0
	while _tape_bar.wants_more_log_lines() and tries < TAPE_TOP_UP_MAX_TRIES:
		if not _enqueue_tape_line():
			break
		tries += 1


func session_changed() -> void:
	if not is_node_ready() or _context == null or _context.session == null:
		return
	UiPatterns.refresh_soft_or_full(
		Callable(self, "_can_soft_refresh"),
		Callable(self, "_soft_refresh"),
		Callable(self, "refresh")
	)


func refresh() -> void:
	if not is_node_ready() or _context == null or _context.session == null:
		return
	if not _tape_started:
		_start_tape()
	_clear_children(_listings_host)
	_commodity_item_list = null
	_build_content()


func _can_soft_refresh() -> bool:
	return (
		_tape_started
		and _commodity_item_list != null
		and is_instance_valid(_commodity_item_list)
	)


func _soft_refresh() -> void:
	_top_up_tape()
	_context.session.refresh_market_quotes(_context.catalog)
	var listings := _context.session.get_sector_quote_listings(_context.catalog)
	_market_listings.clear()
	for listing_variant in listings:
		if typeof(listing_variant) == TYPE_DICTIONARY:
			_market_listings.append(listing_variant)
	for i in range(_market_commodity_ids.size()):
		var commodity_id := _market_commodity_ids[i]
		var listing := _find_market_listing(commodity_id)
		var commodity := _context.catalog.get_commodity_def(commodity_id)
		if commodity == null:
			continue
		var price := int(listing.get("price", commodity.base_price))
		var commodity_label := commodity_id
		if commodity.has_source_key("name"):
			commodity_label = commodity.name
		_commodity_item_list.set_item_text(i, "%s · d%d" % [commodity_label, price])
	var detail := _meta_host("detail_host")
	if detail != null:
		_rebuild_commodity_detail(detail)


func _start_tape() -> void:
	_tape_bar.play_line("Today's latest prices:")
	_tape_started = true
	set_process(true)
	_top_up_tape()


func _build_content() -> void:
	_context.session.refresh_market_quotes(_context.catalog)
	var listings := _context.session.get_sector_quote_listings(_context.catalog)
	if listings.is_empty():
		var empty := Label.new()
		empty.text = "No market listings available."
		_listings_host.add_child(empty)
		return

	_market_commodity_ids.clear()
	_market_listings.clear()

	var split := HSplitContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.custom_minimum_size = Vector2(0, 320)
	_listings_host.add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(320, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	split.add_child(left)

	left.add_child(_section_label("EXCHANGE LISTINGS"))
	var quote_day := Label.new()
	quote_day.text = "Quotes as of %s" % _context.session.get_market_quote_day_label()
	left.add_child(quote_day)

	_commodity_item_list = ItemList.new()
	_commodity_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_commodity_item_list.select_mode = ItemList.SELECT_SINGLE
	_commodity_item_list.allow_reselect = true
	_commodity_item_list.item_selected.connect(_on_commodity_item_selected)
	left.add_child(_commodity_item_list)

	var detail := _add_scroll_pane(split, "detail_host")

	for listing_variant in listings:
		if typeof(listing_variant) != TYPE_DICTIONARY:
			continue
		var listing: Dictionary = listing_variant
		var commodity_id := str(listing.get("commodity_id", ""))
		var commodity := _context.catalog.get_commodity_def(commodity_id)
		if commodity == null:
			continue

		_market_commodity_ids.append(commodity_id)
		_market_listings.append(listing)

		var price := int(listing.get("price", commodity.base_price))
		var commodity_label := commodity_id
		if commodity.has_source_key("name"):
			commodity_label = commodity.name
		_commodity_item_list.add_item(
			"%s · d%d" % [commodity_label, price]
		)

	if _selected_commodity_id.is_empty() and not _market_commodity_ids.is_empty():
		_selected_commodity_id = _market_commodity_ids[0]
	elif not _market_commodity_ids.has(_selected_commodity_id):
		_selected_commodity_id = _market_commodity_ids[0] if not _market_commodity_ids.is_empty() else ""

	_select_item_by_id(_commodity_item_list, _market_commodity_ids, _selected_commodity_id)
	_rebuild_commodity_detail(detail)


func _on_commodity_item_selected(index: int) -> void:
	if _suppress_commodity_select:
		return
	if index < 0 or index >= _market_commodity_ids.size():
		return
	_selected_commodity_id = _market_commodity_ids[index]
	var detail := _meta_host("detail_host")
	if detail != null:
		_rebuild_commodity_detail(detail)


func _rebuild_commodity_detail(detail: VBoxContainer) -> void:
	_clear_children(detail)

	if _selected_commodity_id.is_empty():
		return

	var listing := _find_market_listing(_selected_commodity_id)
	var commodity := _context.catalog.get_commodity_def(_selected_commodity_id)
	if commodity == null:
		return

	var price := int(listing.get("price", commodity.base_price))
	var store_qty := int(listing.get("quantity", 0))
	var cargo_ship := _context.session.exchange_cargo_ship(_context.charter_ship_id)
	var cargo_qty := 0
	var cargo_cap := 0.0
	var cargo_mass := 0.0
	if cargo_ship != null:
		cargo_qty = _context.session.get_cargo_count(cargo_ship, _selected_commodity_id)
		cargo_cap = _context.session.get_ship_cargo_capacity(_context.catalog, cargo_ship)
		cargo_mass = _context.session.get_ship_cargo_mass(_context.catalog, cargo_ship)
		var missions := _missions()
		if missions != null:
			cargo_mass += float(
				missions.committed_freight_reserves_for_ship(cargo_ship.id).get("tonnes", 0.0)
			)

	var commodity_label := _selected_commodity_id
	if commodity.has_source_key("name"):
		commodity_label = commodity.name
	detail.add_child(UiPatterns.headline_item(commodity_label))

	var desc_text := commodity.description
	if not desc_text.is_empty():
		var desc := Label.new()
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.text = desc_text
		detail.add_child(desc)

	detail.add_child(UiPatterns.metric_block("Price", "d%d" % price))
	detail.add_child(UiPatterns.metric_block("Sell price", "d%d" % _context.session.commodity_sell_price(price)))
	if cargo_ship != null and cargo_qty > 0:
		var avg_cost := cargo_ship.average_cargo_cost(_selected_commodity_id)
		var cost_text := "—" if avg_cost <= 0 else "d%d" % avg_cost
		detail.add_child(UiPatterns.metric_block("Your cost", cost_text))
	detail.add_child(UiPatterns.status_row("Contract depth", str(store_qty)))
	if cargo_ship != null:
		detail.add_child(UiPatterns.status_row("Cargo ship", cargo_ship.name))
		detail.add_child(UiPatterns.status_row("Ship cargo", str(cargo_qty)))
		detail.add_child(UiPatterns.status_row("Hold used", "%.1f / %.1f t" % [cargo_mass, cargo_cap]))

	var hold_req := CargoRequirements.commodity_requirement_phrase(commodity.to_dict())
	if not hold_req.is_empty():
		detail.add_child(UiPatterns.status_row("Hold requires", hold_req))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	detail.add_child(actions)

	var book_open := store_qty >= 1
	var buy := Button.new()
	buy.text = "Buy 1"
	buy.disabled = not book_open
	if cargo_ship != null and book_open:
		buy.disabled = not _context.session.cargo_carry_block_reason(
			_context.catalog,
			cargo_ship,
			_selected_commodity_id,
			1,
			_missions()
		).is_empty()
	buy.pressed.connect(_on_buy_commodity.bind(_selected_commodity_id))
	actions.add_child(buy)

	var sell := Button.new()
	sell.text = "Sell 1"
	sell.disabled = not book_open or cargo_qty < 1
	sell.pressed.connect(_on_sell_commodity.bind(_selected_commodity_id))
	actions.add_child(sell)


func _find_market_listing(commodity_id: String) -> Dictionary:
	for listing in _market_listings:
		if str(listing.get("commodity_id", "")) == commodity_id:
			return listing
	return {}


func _on_buy_commodity(commodity_id: String) -> void:
	_selected_commodity_id = commodity_id
	var cargo_ship := _context.session.exchange_cargo_ship(_context.charter_ship_id)
	var ship_id := cargo_ship.id if cargo_ship != null else ""
	_context.session.buy_commodity(
		_context.catalog,
		_context.session.world.building_id,
		commodity_id,
		1,
		ship_id,
		_missions()
	)


func _missions() -> MissionSubsystem:
	if _context == null or _context.simulation == null:
		return null
	return _context.simulation.get_subsystem("missions") as MissionSubsystem


func _on_sell_commodity(commodity_id: String) -> void:
	_selected_commodity_id = commodity_id
	var cargo_ship := _context.session.exchange_cargo_ship(_context.charter_ship_id)
	var ship_id := cargo_ship.id if cargo_ship != null else ""
	_context.session.sell_commodity(
		_context.catalog,
		_context.session.world.building_id,
		commodity_id,
		1,
		ship_id
	)


func _add_scroll_pane(parent: Node, meta_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	body.set_meta(meta_name, true)
	scroll.add_child(body)
	return body


func _meta_host(meta_name: String) -> VBoxContainer:
	var root: Node = _listings_host if _listings_host != null else self
	return UiPatterns.find_meta_host(root, meta_name)


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _select_item_by_id(list: ItemList, ids: PackedStringArray, target_id: String) -> void:
	UiPatterns.select_item_by_id(
		list,
		ids,
		target_id,
		Callable(self, "_on_commodity_select_suppress_on"),
		Callable(self, "_on_commodity_select_suppress_off")
	)


func _on_commodity_select_suppress_on() -> void:
	_suppress_commodity_select = true


func _on_commodity_select_suppress_off() -> void:
	_suppress_commodity_select = false


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"Section"
	return label

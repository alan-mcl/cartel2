extends Control

const REFRESH_INTERVAL_SEC := 1.0
const MISSION_COLUMNS := 2

@onready var _title: Label = $Center/Panel/VBox/Title
@onready var _tabs: TabContainer = $Center/Panel/VBox/Tabs
@onready var _pilot_portrait: TextureRect = $Center/Panel/VBox/Tabs/Pilot/PortraitColumn/Portrait
@onready var _pilot_list: VBoxContainer = $Center/Panel/VBox/Tabs/Pilot/DetailsScroll/DetailsList
@onready var _stats_list: VBoxContainer = $Center/Panel/VBox/Tabs/Ship/RightColumn/StatsList
@onready var _signature_list: VBoxContainer = $Center/Panel/VBox/Tabs/Ship/RightColumn/SignatureList
@onready var _modules_list: VBoxContainer = $Center/Panel/VBox/Tabs/Ship/ModulesColumn/ModulesScroll/ModulesList
@onready var _cargo_list: VBoxContainer = $Center/Panel/VBox/Tabs/CargoPassengers/CargoScroll/CargoList
@onready var _freight_list: VBoxContainer = $Center/Panel/VBox/Tabs/CargoPassengers/FreightScroll/FreightList
@onready var _passengers_list: VBoxContainer = $Center/Panel/VBox/Tabs/CargoPassengers/PassengersScroll/PassengersList
@onready var _missions_grid: GridContainer = $Center/Panel/VBox/Tabs/Missions/MissionsScroll/MissionsGrid
@onready var _manage_list: VBoxContainer = $Center/Panel/VBox/Tabs/Manage/ManageScroll/ManageList

var _session: GameSession
var _catalog: Catalog
var _simulation: Simulation
var _refresh_accum := 0.0
var _refreshing := false


func _ready() -> void:
	visible = false
	set_process(false)
	var panel := get_node_or_null("Center/Panel") as Control
	if panel != null:
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if _tabs != null:
		_tabs.set_tab_title(0, "Pilot")
		_tabs.set_tab_title(1, "Ship")
		_tabs.set_tab_title(2, "Cargo & Passengers")
		_tabs.set_tab_title(3, "Missions")
		_tabs.set_tab_title(4, "Manage")


func bind(session: GameSession, catalog: Catalog, simulation: Simulation) -> void:
	_session = session
	_catalog = catalog
	_simulation = simulation


func is_open() -> bool:
	return visible


func open() -> void:
	if _session == null or _catalog == null:
		return
	visible = true
	_refresh_accum = 0.0
	_refresh_content()
	set_process(true)


func close() -> bool:
	if not visible:
		return false
	visible = false
	set_process(false)
	return true


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func refresh_if_open() -> void:
	if visible:
		_refresh_content()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_accum += delta
	if _refresh_accum >= REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		_refresh_content()


func _refresh_content() -> void:
	if _refreshing:
		return
	_refreshing = true
	var selected := _tabs.current_tab if _tabs != null else 0
	var missions := _missions_subsystem()
	var snapshot := FlightManifest.build(_session, _catalog, missions)
	_title.text = str(snapshot.get("ship_name", "Ship"))
	_populate_pilot(snapshot.get("pilot", {}) as Dictionary)
	_populate_stats(snapshot.get("stats", {}) as Dictionary)
	_populate_signature(snapshot.get("signature", {}) as Dictionary)
	_populate_modules(snapshot.get("modules", []) as Array)
	_populate_cargo(snapshot)
	_populate_freight_lots(snapshot.get("freight_lots", []) as Array)
	_populate_passengers(snapshot.get("passengers", []) as Array)
	_populate_missions(snapshot.get("missions", []) as Array)
	_populate_manage(snapshot.get("modules", []) as Array)
	if _tabs != null:
		_tabs.current_tab = clampi(selected, 0, maxi(0, _tabs.get_tab_count() - 1))
	_refreshing = false


func _missions_subsystem() -> MissionSubsystem:
	if _simulation == null:
		return null
	return _simulation.get_subsystem("missions") as MissionSubsystem


func _populate_pilot(pilot: Dictionary) -> void:
	_update_pilot_portrait(str(pilot.get("portrait_path", "")))
	_clear_children(_pilot_list)
	if pilot.is_empty():
		_pilot_list.add_child(_muted_label("No pilot data"))
		return
	var callsign := str(pilot.get("callsign", "")).strip_edges()
	_pilot_list.add_child(
		UiPatterns.status_row("Callsign", '"%s"' % callsign if not callsign.is_empty() else "—")
	)
	var background := str(pilot.get("background_name", "")).strip_edges()
	if background.is_empty():
		background = str(pilot.get("background_id", "")).strip_edges()
	_pilot_list.add_child(UiPatterns.status_row("Background", background if not background.is_empty() else "—"))
	_pilot_list.add_child(UiPatterns.status_row("Coin", "d%d" % int(pilot.get("credits", 0))))
	_pilot_list.add_child(UiPatterns.status_row("Reputation", "%d" % int(pilot.get("reputation", 0))))
	var sanctions_total := int(pilot.get("sanctions_total", 0))
	if sanctions_total > 0:
		_pilot_list.add_child(UiPatterns.status_row("Sanctions", "d%d" % sanctions_total))
		for entry_variant in pilot.get("sanctions", []) as Array:
			if typeof(entry_variant) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = entry_variant
			var label := str(entry.get("label", "")).strip_edges()
			if label.is_empty():
				label = str(entry.get("line", "Infraction")).strip_edges()
			_pilot_list.add_child(UiPatterns.status_row(label, "d%d" % int(entry.get("fine", 0))))
	var credit_outstanding := int(pilot.get("credit_outstanding", 0))
	if credit_outstanding > 0:
		_pilot_list.add_child(UiPatterns.status_row("Credit outstanding", "d%d" % credit_outstanding))
	_pilot_list.add_child(UiPatterns.status_row("Nett worth", "d%d" % int(pilot.get("nett_worth", 0))))
	_pilot_list.add_child(UiPatterns.status_row("Nett profit", "d%d" % int(pilot.get("nett_profit", 0))))
	var ships_owned := int(pilot.get("ships_owned", 0))
	var current_ship := str(pilot.get("current_ship", "")).strip_edges()
	var ships_value := "%d" % ships_owned
	if not current_ship.is_empty():
		ships_value = "%d · %s" % [ships_owned, current_ship]
	_pilot_list.add_child(UiPatterns.status_row("Ships", ships_value))
	var location := str(pilot.get("location", "")).strip_edges()
	_pilot_list.add_child(UiPatterns.status_row("Location", location if not location.is_empty() else "—"))
	var gst_date := str(pilot.get("gst_date", "")).strip_edges()
	_pilot_list.add_child(UiPatterns.status_row("GST date", gst_date if not gst_date.is_empty() else "—"))
	var time_mode := str(pilot.get("time_mode", "")).strip_edges()
	_pilot_list.add_child(UiPatterns.status_row("Career time", time_mode if not time_mode.is_empty() else "—"))


func _update_pilot_portrait(portrait_path: String) -> void:
	if _pilot_portrait == null:
		return
	if portrait_path.is_empty() or not ResourceLoader.exists(portrait_path):
		_pilot_portrait.texture = null
		_pilot_portrait.visible = false
		return
	var texture := load(portrait_path) as Texture2D
	_pilot_portrait.texture = texture
	_pilot_portrait.visible = texture != null


func _populate_stats(stats: Dictionary) -> void:
	_clear_children(_stats_list)
	if stats.is_empty():
		_stats_list.add_child(_muted_label("No ship stats"))
		return
	_stats_list.add_child(
		UiPatterns.status_row(
			"Hold",
			"%.1f / %.1f t" % [
				float(stats.get("hold_used_t", 0.0)),
				float(stats.get("hold_capacity_t", 0.0)),
			]
		)
	)
	_stats_list.add_child(
		UiPatterns.status_row(
			"Power",
			"%.0f MW" % float(stats.get("power_generation", 0.0))
		)
	)
	_stats_list.add_child(
		UiPatterns.status_row(
			"Compute",
			"%.0f" % float(stats.get("compute_capacity", 0.0))
		)
	)
	_stats_list.add_child(
		UiPatterns.status_row(
			"Life support",
			"%.0f berths" % float(stats.get("life_support_capacity", 0.0))
		)
	)
	_stats_list.add_child(
		UiPatterns.status_row(
			"Fuel capacity",
			"%.1f" % float(stats.get("fuel_capacity", 0.0))
		)
	)
	_stats_list.add_child(
		UiPatterns.status_row(
			"Hull",
			"%.0f / %.0f" % [
				float(stats.get("hull_current", 0.0)),
				float(stats.get("hull_max", 0.0)),
			]
		)
	)


func _populate_signature(signature: Dictionary) -> void:
	_clear_children(_signature_list)
	if signature.is_empty():
		_signature_list.add_child(_muted_label("No signature data"))
		return
	_signature_list.add_child(
		UiPatterns.status_row("Thermal", "%.1f" % float(signature.get("thermal", 0.0)))
	)
	_signature_list.add_child(
		UiPatterns.status_row(
			"Gravitational",
			"%.1f" % float(signature.get("gravitational", 0.0))
		)
	)
	_signature_list.add_child(
		UiPatterns.status_row(
			"EM",
			"%.1f" % float(signature.get("electromagnetic", 0.0))
		)
	)
	_signature_list.add_child(
		UiPatterns.status_row(
			"Computational",
			"%.1f" % float(signature.get("computational", 0.0))
		)
	)


func _populate_modules(modules: Array) -> void:
	_clear_children(_modules_list)
	if modules.is_empty():
		_modules_list.add_child(_muted_label("No modules fitted"))
		return
	for row_variant in modules:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		var tooltip := ""
		var module_id := str(row.get("module_id", ""))
		if not module_id.is_empty() and _catalog != null:
			var module_def := _catalog.get_module_def(module_id)
			if module_def != null:
				tooltip = ModuleSpecText.format_tooltip(module_def.to_dict())
		_modules_list.add_child(
			ModuleIcons.make_module_status_row(
				str(row.get("slot", "")),
				str(row.get("name", "")),
				str(row.get("category", "")),
				120.0,
				tooltip
			)
		)


func _populate_cargo(snapshot: Dictionary) -> void:
	_clear_children(_cargo_list)
	var cargo: Array = snapshot.get("cargo", []) as Array
	if cargo.is_empty():
		_cargo_list.add_child(_muted_label("Hold empty"))
		return
	for row_variant in cargo:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		var value := "%d (%.1f t)" % [int(row.get("quantity", 0)), float(row.get("tonnes", 0.0))]
		var avg_cost := int(row.get("average_cost", 0))
		if avg_cost > 0:
			value = "%s · cost d%d" % [value, avg_cost]
		_cargo_list.add_child(UiPatterns.status_row(str(row.get("name", "")), value))


func _populate_freight_lots(lots: Array) -> void:
	_clear_children(_freight_list)
	if lots.is_empty():
		_freight_list.add_child(_muted_label("No freight aboard"))
		return
	for row_variant in lots:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		_freight_list.add_child(
			UiPatterns.status_row(
				str(row.get("name", "Freight")),
				"%.1f t" % float(row.get("tonnes", 0.0))
			)
		)


func _populate_passengers(passengers: Array) -> void:
	_clear_children(_passengers_list)
	if passengers.is_empty():
		_passengers_list.add_child(_muted_label("No passengers aboard"))
		return
	for row_variant in passengers:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		var quantity := int(row.get("quantity", 0))
		var route := str(row.get("route", "")).strip_edges()
		var value := "%d pax" % quantity
		if not route.is_empty():
			value = "%s · %s" % [value, route]
		_passengers_list.add_child(
			UiPatterns.status_row(str(row.get("title", "Passenger")), value)
		)


func _populate_missions(missions: Array) -> void:
	if _missions_grid == null:
		return
	_missions_grid.columns = MISSION_COLUMNS
	var rows: Array = []
	for row_variant in missions:
		if typeof(row_variant) == TYPE_DICTIONARY:
			rows.append(row_variant)
	if rows.is_empty():
		_clear_children(_missions_grid)
		_missions_grid.add_child(_muted_label("No accepted missions"))
		return
	if _can_soft_update_missions(rows):
		_soft_update_missions(rows)
		return
	_clear_children(_missions_grid)
	for row_variant in rows:
		_missions_grid.add_child(_mission_tile(row_variant as Dictionary))


func _can_soft_update_missions(rows: Array) -> bool:
	if _missions_grid.get_child_count() != rows.size():
		return false
	for i in rows.size():
		var child := _missions_grid.get_child(i)
		if child == null or not child is PanelContainer:
			return false
		var row: Dictionary = rows[i]
		var want_id := str(row.get("id", "")).strip_edges()
		if want_id.is_empty():
			return false
		if not child.has_meta("mission_id"):
			return false
		if str(child.get_meta("mission_id")) != want_id:
			return false
	return true


func _soft_update_missions(rows: Array) -> void:
	for i in rows.size():
		var panel := _missions_grid.get_child(i) as PanelContainer
		var row: Dictionary = rows[i]
		_set_named_label(panel, "Title", str(row.get("title", "")))
		_set_named_label(panel, "Route", str(row.get("route", "")).strip_edges())
		_set_named_label(panel, "Meta", str(row.get("meta", "")).strip_edges())
		_set_named_label(panel, "Deadline", str(row.get("deadline", "")).strip_edges())


func _set_named_label(panel: PanelContainer, label_name: String, text: String) -> void:
	if panel == null:
		return
	var inner := panel.get_child(0) if panel.get_child_count() > 0 else null
	if inner == null:
		return
	var label := inner.get_node_or_null(label_name) as Label
	if label == null:
		return
	if text.is_empty():
		label.visible = false
		label.text = ""
	else:
		label.visible = true
		label.text = text


func _populate_manage(modules: Array) -> void:
	_clear_children(_manage_list)
	if modules.is_empty():
		_manage_list.add_child(_muted_label("No modules fitted"))
		return
	for row_variant in modules:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		_manage_list.add_child(_manage_row(row_variant as Dictionary))


func _manage_row(row: Dictionary) -> Control:
	var slot := str(row.get("slot", ""))
	var category := str(row.get("category", ""))
	var can_toggle := bool(row.get("can_toggle_power", false))
	var powered := bool(row.get("powered", true))
	var tooltip := ""
	var module_id := str(row.get("module_id", ""))
	if not module_id.is_empty() and _catalog != null:
		var module_def := _catalog.get_module_def(module_id)
		if module_def != null:
			tooltip = ModuleSpecText.format_tooltip(module_def.to_dict())

	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var status := ModuleIcons.make_module_status_row(
		slot,
		str(row.get("name", "")),
		category,
		140.0,
		tooltip
	)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(status)

	if can_toggle:
		var toggle := CheckButton.new()
		toggle.text = "Powered"
		toggle.button_pressed = powered
		toggle.toggled.connect(func(on: bool) -> void:
			_on_power_toggled(slot, category, on)
		)
		outer.add_child(toggle)
	else:
		var locked := Label.new()
		locked.text = "Always on"
		locked.theme_type_variation = &"Muted"
		outer.add_child(locked)
	return outer


func _on_power_toggled(slot: String, category: String, powered: bool) -> void:
	if _session == null:
		return
	var ship := _session.get_current_owned_ship()
	if ship == null:
		return
	ship.set_slot_powered(slot, powered, category)
	_refresh_content()


func _mission_tile(row: Dictionary) -> Control:
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 2)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(_named_line_label("Title", str(row.get("title", ""))))
	inner.add_child(_named_line_label("Route", str(row.get("route", "")).strip_edges(), &"Muted"))
	inner.add_child(_named_line_label("Meta", str(row.get("meta", "")).strip_edges(), &"Muted"))
	inner.add_child(_named_line_label("Deadline", str(row.get("deadline", "")).strip_edges(), &"Muted"))
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"Surface"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mission_id := str(row.get("id", "")).strip_edges()
	if not mission_id.is_empty():
		panel.set_meta("mission_id", mission_id)
	var tooltip := str(row.get("tooltip", "")).strip_edges()
	if not tooltip.is_empty():
		panel.tooltip_text = tooltip
	panel.add_child(inner)
	return panel


func _named_line_label(label_name: String, text: String, variation: StringName = &"") -> Label:
	var label := _one_line_label(text, variation)
	label.name = label_name
	if text.is_empty():
		label.visible = false
	return label


func _one_line_label(text: String, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not variation.is_empty():
		label.theme_type_variation = variation
	return label


func _muted_label(text: String) -> Label:
	return _one_line_label(text, &"Muted")


func _clear_children(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		child.queue_free()

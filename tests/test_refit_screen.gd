class_name TestRefitScreen
extends RefCounted

const REFIT_SCENE := preload("res://scenes/ui/shipyard_refit_screen.tscn")


static func run(runner: TestRunner, tree: SceneTree = null) -> void:
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		runner.check(false, "refit screen: SceneTree available")
		return
	var catalog := Catalog.load_default()
	_test_stock_sort_covers_all_categories(runner)
	_test_sort_stock_entries_cargo_and_sensor(runner)
	_test_stock_meta_labels(runner)
	_test_engineering_panel_survives_refresh(runner, catalog, tree)
	_test_slot_rows_reused_when_visible_slots_unchanged(runner, catalog, tree)
	_test_owned_and_installable_filters(runner, catalog, tree)


static func _test_stock_sort_covers_all_categories(runner: TestRunner) -> void:
	for category in ShipyardRefitScreen.STOCK_CATEGORIES:
		runner.check(
			category in ShipyardRefitScreen.SORTABLE_STOCK_CATEGORIES,
			"refit sort: %s is sortable" % category
		)
		runner.check(
			ShipyardRefitScreen.STOCK_SORT_KEYS.has(category),
			"refit sort: %s has sort keys" % category
		)
		var keys: Variant = ShipyardRefitScreen.STOCK_SORT_KEYS.get(category, [])
		runner.check(
			typeof(keys) == TYPE_ARRAY and (keys as Array).has("price"),
			"refit sort: %s includes price" % category
		)


static func _test_sort_stock_entries_cargo_and_sensor(runner: TestRunner) -> void:
	var screen := ShipyardRefitScreen.new()
	var cargo_entries: Array = [
		{"id": "cargo_big", "data": {"id": "cargo_big", "cost": 500, "cargo_capacity": 40.0}},
		{"id": "cargo_small", "data": {"id": "cargo_small", "cost": 100, "cargo_capacity": 10.0}},
		{"id": "cargo_mid", "data": {"id": "cargo_mid", "cost": 300, "cargo_capacity": 20.0}},
	]
	screen._stock_sort["cargo"] = {"key": "capacity", "asc": true}
	var cargo_sorted := screen._sort_stock_entries("cargo", cargo_entries)
	runner.check_eq(cargo_sorted.size(), 3, "refit sort: cargo sort keeps three entries")
	runner.check_eq(
		str((cargo_sorted[0] as Dictionary).get("id", "")),
		"cargo_small",
		"refit sort: cargo capacity asc puts smallest first"
	)
	runner.check_eq(
		str((cargo_sorted[2] as Dictionary).get("id", "")),
		"cargo_big",
		"refit sort: cargo capacity asc puts largest last"
	)

	var sensor_entries: Array = [
		{"id": "sensor_far", "data": {"id": "sensor_far", "cost": 900, "sensor_range": 9000.0}},
		{"id": "sensor_near", "data": {"id": "sensor_near", "cost": 200, "sensor_range": 6000.0}},
		{"id": "sensor_mid", "data": {"id": "sensor_mid", "cost": 400, "sensor_range": 7500.0}},
	]
	screen._stock_sort["sensor"] = {"key": "range", "asc": true}
	var sensor_sorted := screen._sort_stock_entries("sensor", sensor_entries)
	runner.check_eq(
		str((sensor_sorted[0] as Dictionary).get("id", "")),
		"sensor_near",
		"refit sort: sensor range asc puts shortest first"
	)
	runner.check_eq(
		str((sensor_sorted[2] as Dictionary).get("id", "")),
		"sensor_far",
		"refit sort: sensor range asc puts longest last"
	)
	screen.free()


static func _test_stock_meta_labels(runner: TestRunner) -> void:
	runner.check_eq(
		ModuleSpecText.format_stock_list_meta("sensor", {"sensor_range": 8000.0}),
		"8000 m",
		"refit meta: sensor range"
	)
	runner.check_eq(
		ModuleSpecText.format_stock_list_meta("cargo", {"cargo_capacity": 25.0}),
		"25 t",
		"refit meta: cargo capacity"
	)
	runner.check_eq(
		ModuleSpecText.format_stock_list_meta(
			"ammunition", {"ammunition_capacity": {"kinetic": 40, "missile": 10}}
		),
		"50 rounds",
		"refit meta: ammunition rounds"
	)
	runner.check_eq(
		ModuleSpecText.format_stock_list_meta("navigation", {}),
		"Basic",
		"refit meta: navigation without capabilities is Basic"
	)
	runner.check_eq(
		ModuleSpecText.format_stock_list_meta(
			"navigation", {"capabilities": ["autopilot_basic"]}
		),
		"Autopilot",
		"refit meta: navigation capability label"
	)


static func _make_bound_screen(
	runner: TestRunner,
	catalog: Catalog,
	tree: SceneTree,
	callsign: String
) -> Dictionary:
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, callsign, "trader"), "refit screen: session starts")
	var ship := session.get_current_owned_ship()
	if ship == null:
		runner.check(false, "refit screen: starting ship present")
		return {}
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(host)
	var screen: ShipyardRefitScreen = REFIT_SCENE.instantiate()
	host.add_child(screen)
	## Suites run from SceneTree._init before READY is flushed; force wiring like TestMessageBar.
	if not screen._nodes_ready():
		screen.notification(Node.NOTIFICATION_READY)
	var context := UiContext.new()
	context.catalog = catalog
	context.session = session
	context.stack = ScreenStack.new()
	screen.bind(context)
	screen.set_ship_id(ship.id)
	screen.refresh()
	return {
		"host": host,
		"screen": screen,
		"session": session,
		"ship": ship,
		"catalog": catalog,
	}


static func _test_engineering_panel_survives_refresh(
	runner: TestRunner,
	catalog: Catalog,
	tree: SceneTree
) -> void:
	var setup := _make_bound_screen(runner, catalog, tree, "REFIT-ENG")
	if setup.is_empty():
		return
	var screen: ShipyardRefitScreen = setup["screen"]
	var panel: Node = screen._engineering_panel
	runner.check(panel != null and is_instance_valid(panel), "refit screen: engineering panel created")
	var panel_id := panel.get_instance_id()
	screen.refresh()
	screen.refresh()
	runner.check(
		screen._engineering_panel != null and is_instance_valid(screen._engineering_panel),
		"refit screen: engineering panel still valid after refresh"
	)
	runner.check_eq(
		screen._engineering_panel.get_instance_id(),
		panel_id,
		"refit screen: engineering panel instance survives refresh"
	)
	runner.check(
		not panel.is_queued_for_deletion(),
		"refit screen: engineering panel not queued for deletion"
	)
	var part_id := "cargo_bay_10"
	setup["session"].add_spare_part(part_id, 1)
	screen._on_part_selected(part_id)
	runner.check_eq(
		screen._engineering_panel.get_instance_id(),
		panel_id,
		"refit screen: engineering panel survives part selection"
	)
	(setup["host"] as Node).queue_free()


static func _test_slot_rows_reused_when_visible_slots_unchanged(
	runner: TestRunner,
	catalog: Catalog,
	tree: SceneTree
) -> void:
	var setup := _make_bound_screen(runner, catalog, tree, "REFIT-SLOT")
	if setup.is_empty():
		return
	var screen: ShipyardRefitScreen = setup["screen"]
	var session: GameSession = setup["session"]
	var before: Dictionary = {}
	for slot_id in screen._slot_panels.keys():
		var panel: Node = screen._slot_panels[slot_id]
		before[str(slot_id)] = panel.get_instance_id()
	runner.check(before.size() > 0, "refit screen: slot board has panels")

	## Soft refresh (spare/credits change) must not rebuild the board when slots are unchanged.
	session.add_spare_part("cargo_bay_10", 1)
	screen.refresh()

	runner.check_eq(
		screen._slot_panels.size(),
		before.size(),
		"refit screen: visible slot count unchanged"
	)
	for slot_id_variant in before.keys():
		var slot_id := str(slot_id_variant)
		var panel: Node = screen._slot_panels.get(slot_id)
		runner.check(panel != null, "refit screen: slot %s still present" % slot_id)
		if panel == null:
			continue
		runner.check_eq(
			panel.get_instance_id(),
			int(before[slot_id]),
			"refit screen: slot %s row reused" % slot_id
		)
	(setup["host"] as Node).queue_free()


static func _test_owned_and_installable_filters(
	runner: TestRunner,
	catalog: Catalog,
	tree: SceneTree
) -> void:
	var setup := _make_bound_screen(runner, catalog, tree, "REFIT-FILT")
	if setup.is_empty():
		return
	var screen: ShipyardRefitScreen = setup["screen"]
	var session: GameSession = setup["session"]
	var owned_id := "cargo_bay_10"
	session.add_spare_part(owned_id, 1)
	screen.refresh()

	var total_rows := _count_visible_stock_rows(screen)
	runner.check(total_rows > 1, "refit screen: stock lists more than one row")

	screen._set_stock_filters(true, false)
	var owned_visible := _count_visible_stock_rows(screen)
	runner.check(owned_visible >= 1, "refit screen: Owned filter shows at least the spare")
	runner.check(owned_visible < total_rows, "refit screen: Owned filter hides unowned stock")
	_for_each_visible_stock_row(screen, func(row: ModuleStockItem) -> void:
		runner.check(
			row.spare_count > 0 or row.module_id == screen._selected_part_id,
			"refit screen: Owned-visible row is owned or selected"
		)
	)
	var cargo_tab := -1
	for tab_index in range(screen._stock_tabs.get_tab_count()):
		if str(screen._tab_base_titles.get(tab_index, "")).to_lower() == "cargo":
			cargo_tab = tab_index
			break
	runner.check(cargo_tab >= 0, "refit screen: cargo tab present for title count")
	if cargo_tab >= 0:
		var title := screen._stock_tabs.get_tab_title(cargo_tab)
		runner.check(
			title.contains("(") and not title.ends_with("(0)"),
			"refit screen: Owned filter tab title shows a non-zero match count"
		)
	screen._set_stock_filters(false, false)
	if cargo_tab >= 0:
		runner.check_eq(
			screen._stock_tabs.get_tab_title(cargo_tab),
			str(screen._tab_base_titles.get(cargo_tab, "")),
			"refit screen: clearing filters restores the plain tab title"
		)

	screen._set_stock_filters(false, true)
	var installable_visible := _count_visible_stock_rows(screen)
	runner.check(installable_visible >= 1, "refit screen: Installable now shows some rows")
	runner.check(
		installable_visible < total_rows,
		"refit screen: Installable now hides unfit or unaffordable stock"
	)
	_for_each_visible_stock_row(screen, func(row: ModuleStockItem) -> void:
		if row.module_id == screen._selected_part_id:
			return
		runner.check(
			bool(screen._fit_index.get(row.module_id, false)),
			"refit screen: Installable-visible row fits a slot"
		)
		runner.check(
			ShipAssembly.can_obtain_part(session, catalog, row.module_id),
			"refit screen: Installable-visible row is obtainable"
		)
	)
	(setup["host"] as Node).queue_free()


static func _count_visible_stock_rows(screen: ShipyardRefitScreen) -> int:
	## GDScript lambdas capture ints by value; mutate a one-slot array instead.
	var count: Array = [0]
	_for_each_visible_stock_row(screen, func(_row: ModuleStockItem) -> void:
		count[0] = int(count[0]) + 1
	)
	return int(count[0])


static func _for_each_visible_stock_row(screen: ShipyardRefitScreen, callback: Callable) -> void:
	for tab_index in range(screen._stock_tabs.get_tab_count()):
		var tab_root := screen._stock_tabs.get_tab_control(tab_index)
		if tab_root == null:
			continue
		screen._for_each_stock_row(tab_root, func(row: ModuleStockItem) -> void:
			if row.visible:
				callback.call(row)
		)

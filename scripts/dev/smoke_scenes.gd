extends SceneTree

## Lightweight rendered-boundary smoke suite. Run through scripts/ci/smoke_scenes.sh;
## the wrapper turns Godot engine/script errors into a failing command.

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var catalog := Catalog.load_default()
	await _smoke_embedded_shipyard(catalog)
	await _smoke_save_loaded_world(catalog)
	await _smoke_combat_motion()
	await _smoke_system_render_tester()
	await _smoke_parent_body_harness()
	await _smoke_asteroid_harness()
	await _smoke_star_rendering_harness()
	await _smoke_starfield_harness()
	await _smoke_mission_harness()
	await _smoke_system_sandbox()
	await _smoke_audio_sandbox()
	await _smoke_tutorial_preview()
	await _smoke_settings_overlay()
	await _finish()


func _finish() -> void:
	await _drain_root_children()
	ChassisSprite.clear_cache()
	AudioService.stop_music(true)
	AudioService.stop_ambience(true)
	AudioService.set_ship_thrust(0.0, false, Vector2.ZERO)
	AudioService.release_playback_streams()
	await _pump_frames(2)
	var audio_mgr := root.get_node_or_null("AudioManager")
	if audio_mgr != null:
		AudioService.unbind_manager(audio_mgr)
	if _failures > 0:
		push_error("Scene smoke suite failed with %d assertion(s)." % _failures)
		quit(1)
		return
	print("=== scene smoke suite passed ===")
	quit(0)


func _pump_frames(count: int) -> void:
	for _i in count:
		await process_frame
		await physics_frame


func _invoke_smoke_teardown(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.has_method("smoke_teardown"):
		node.smoke_teardown()
	elif node.has_method("smoke_shutdown"):
		node.smoke_shutdown()
	elif node.has_method("smoke_unload"):
		node.smoke_unload()


func _destroy_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	_invoke_smoke_teardown(node)
	node.free()


func _free_and_drain(node: Node) -> void:
	_destroy_node(node)
	await _pump_frames(2)


func _drain_root_children() -> void:
	for child in root.get_children():
		if child.name == "AudioManager":
			continue
		if is_instance_valid(child):
			child.free()
	await _pump_frames(2)


func _smoke_embedded_shipyard(catalog: Catalog) -> void:
	var session := GameSession.new()
	_check(session.start_new_game(catalog, "SMOKE-UI", "trader"), "UI session starts")
	_check(session.visit(catalog, "proxima_shipyard"), "UI can select shipyard building")
	var stack := ScreenStack.new()
	root.add_child(stack)
	var screen := preload("res://scenes/ui/habitat_screen.tscn").instantiate()
	stack.push_screen(screen)
	var context := UiContext.new()
	context.catalog = catalog
	context.session = session
	context.stack = stack
	screen.bind(context)
	await process_frame
	_check(screen._building_item_list.item_count > 0, "habitat lists buildings")
	var building_list: ItemList = screen._building_item_list
	for i in range(building_list.item_count - 1):
		var label_a := building_list.get_item_text(i).to_lower()
		var label_b := building_list.get_item_text(i + 1).to_lower()
		_check(label_a <= label_b, "habitat buildings sorted at index %d" % i)
	_check(screen._embedded_panel != null, "habitat embeds selected building panel")
	_check(
		screen._embedded_panel != null and screen._embedded_panel is Control,
		"embedded shipyard is a control"
	)
	await _free_and_drain(stack)


func _smoke_save_loaded_world(catalog: Catalog) -> void:
	var session := GameSession.new()
	_check(session.start_new_game(catalog, "SMOKE-WORLD", "trader"), "world session starts")
	var save_data := SaveStore.build_save_data(
		session.player_to_dict(), session.to_dict(), session.ships_to_array(), {}, {}
	)
	var loaded := GameSession.new()
	_check(loaded.from_save(catalog, save_data), "fresh save loads before rendering")
	var world_root := Node2D.new()
	root.add_child(world_root)
	var loader := WorldLoader.new()
	loader.load_sector(world_root, catalog, loaded, loaded.sector_id)
	await process_frame
	_check(world_root.get_child_count() > 0, "sector load creates rendered world nodes")
	loader.load_unspace(world_root, catalog, loaded, "n4_default")
	await process_frame
	_check(world_root.get_node_or_null("NspaceField") != null, "unspace load creates field")
	_check(not loader.get_nav_contacts(catalog, true).is_empty(), "unspace exposes exit nav contact")
	loader.clear_world(world_root)
	await _free_and_drain(world_root)


func _smoke_combat_motion() -> void:
	var sandbox := preload("res://scenes/dev/combat_sandbox.tscn").instantiate()
	root.add_child(sandbox)
	await process_frame
	sandbox._on_begin_pressed()
	var opponent = sandbox._opponent_actor
	_check(opponent != null, "combat sandbox spawns opponent")
	if opponent != null:
		var start: Vector2 = opponent.position
		# The pilot may spend its first physics ticks establishing a contact and
		# maneuver intent. Observe a full second of simulation rather than relying
		# on a single-frame motion impulse.
		for _frame in range(60):
			await physics_frame
		_check(
			opponent.position.distance_to(start) > 0.01,
			"combat sandbox opponent simulation advances"
		)
		var ship_node: Node2D = sandbox._flight.get_traffic_ship_node(opponent.id)
		_check(
			ship_node != null
			and ship_node.global_position.distance_to(opponent.position) < 1.0,
			"combat sandbox opponent visual follows simulation"
		)
	paused = false
	await _free_and_drain(sandbox)


func _smoke_mission_harness() -> void:
	var harness := preload("res://scenes/dev/mission_harness.tscn").instantiate()
	root.add_child(harness)
	await process_frame
	await process_frame
	var ok: bool = harness.smoke_begin_site_only("deep_space")
	_check(ok, "mission harness begins site-only run")
	await process_frame
	var main: Node2D = harness.get_node("Main")
	_check(
		VolatileTranslation.is_volatile_sector_id(main.session.sector_id),
		"mission harness session in volatile sector"
	)
	_check(not main.session.docked, "mission harness player undocked")
	var world: Node2D = main.get_node("World")
	_check(world.get_child_count() > 0, "mission harness loads volatile world")
	paused = false
	await _free_and_drain(harness)


func _smoke_system_sandbox() -> void:
	var harness := preload("res://scenes/dev/system_sandbox.tscn").instantiate()
	root.add_child(harness)
	await process_frame
	await process_frame
	var ok: bool = harness.smoke_begin_proxima_trader()
	_check(ok, "system sandbox begins proxima trader flight")
	await process_frame
	var main: Node2D = harness.get_node("Main")
	_check(not main.session.docked, "system sandbox player undocked")
	_check(main.session.sector_id == "proxima", "system sandbox proxima sector")
	var world: Node2D = main.get_node("World")
	_check(world.get_child_count() > 0, "system sandbox loads world layout")
	paused = false
	await _free_and_drain(harness)


func _smoke_audio_sandbox() -> void:
	var sandbox := preload("res://scenes/dev/audio_sandbox.tscn").instantiate()
	root.add_child(sandbox)
	await process_frame
	await _free_and_drain(sandbox)


func _smoke_tutorial_preview() -> void:
	var preview := preload("res://scenes/dev/tutorial_preview.tscn").instantiate()
	root.add_child(preview)
	await process_frame
	await process_frame
	var ok := true
	if preview.has_method("smoke_ready"):
		ok = preview.smoke_ready()
	_check(ok, "tutorial preview shows a tip card")
	await _free_and_drain(preview)


func _smoke_settings_overlay() -> void:
	var overlay := preload("res://scenes/ui/settings_overlay.tscn").instantiate()
	root.add_child(overlay)
	await process_frame
	if overlay.has_method("open"):
		overlay.open()
	await process_frame
	var general := overlay.find_child("General", true, false)
	var audio := overlay.find_child("Audio", true, false)
	_check(general != null and audio != null, "settings overlay has General and Audio tabs")
	await _free_and_drain(overlay)


func _smoke_system_render_tester() -> void:
	var tester := preload("res://scenes/dev/system_render_tester.tscn").instantiate()
	root.add_child(tester)
	await process_frame
	var world: Node2D = tester.get_node("World")
	var has_layout := (
		world.get_node_or_null("Planet") != null
		or world.get_node_or_null("OrbitalRing") != null
	)
	_check(has_layout, "system render tester loads sector layout")
	_check(tester.get_node_or_null("PlayerShip") == null, "system render tester has no player ship")
	var label_overlay: Node = tester.get_node_or_null("Overlay/Root/CityMallLabelOverlay")
	_check(label_overlay != null, "system render tester has city-mall labels")
	var sector_tree: Tree = tester.find_child("SectorTree", true, false) as Tree
	_check(sector_tree != null, "system render tester has sector tree")
	if sector_tree != null:
		var tree_root := sector_tree.get_root()
		var fennet_item: TreeItem = null
		if tree_root != null:
			var row := tree_root.get_first_child()
			while row != null:
				if str(row.get_metadata(0)) == "fennet":
					fennet_item = row
					break
				row = row.get_next()
		_check(fennet_item != null, "system render tester lists fennet hub")
		if fennet_item != null and tree_root != null:
			_check(fennet_item.get_parent() == tree_root, "fennet hub is under tree root")
			var beacon_count := 0
			var beacon_row := fennet_item.get_first_child()
			while beacon_row != null:
				beacon_count += 1
				beacon_row = beacon_row.get_next()
			_check(beacon_count == 5, "fennet hub has five beacon rows")
	await _free_and_drain(tester)


func _smoke_parent_body_harness() -> void:
	var harness := preload("res://scenes/dev/parent_body_harness.tscn").instantiate()
	root.add_child(harness)
	await process_frame
	await process_frame
	var parent: Node = harness.get_node("World/ParentBody")
	_check(parent != null, "parent body harness spawns preview parent")
	await _free_and_drain(harness)


func _smoke_asteroid_harness() -> void:
	var harness := preload("res://scenes/dev/asteroid_harness.tscn").instantiate()
	root.add_child(harness)
	await process_frame
	await process_frame
	var primary: Node = harness.get_node("World/PrimaryAsteroid")
	_check(primary != null, "asteroid harness spawns primary asteroid")
	await _free_and_drain(harness)


func _smoke_star_rendering_harness() -> void:
	var harness := preload("res://scenes/dev/star_rendering_harness.tscn").instantiate()
	root.add_child(harness)
	await process_frame
	await process_frame
	var primary: Node = harness.get_node("World/LocalStar")
	_check(primary != null, "star rendering harness spawns primary LocalStar")
	await _free_and_drain(harness)


func _smoke_starfield_harness() -> void:
	var harness := preload("res://scenes/dev/starfield_harness.tscn").instantiate()
	root.add_child(harness)
	await process_frame
	await process_frame
	var ok := true
	if harness.has_method("smoke_ready"):
		ok = harness.smoke_ready()
	_check(ok, "starfield harness accepts Rich preset")
	var starfield: Node = harness.get_node_or_null("Starfield")
	_check(starfield != null, "starfield harness has Starfield")
	if starfield != null and starfield.has_method("get_params"):
		var params: Dictionary = starfield.get_params()
		_check(params.has("haze_per_screen"), "starfield harness params populated")
	await _free_and_drain(harness)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("SMOKE PASS: %s" % label)
		return
	_failures += 1
	push_error("SMOKE FAIL: %s" % label)

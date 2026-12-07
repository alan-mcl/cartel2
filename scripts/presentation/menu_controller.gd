class_name MenuController
extends RefCounted

const TransponderBroadcastScript := preload("res://scripts/gameplay/transponder_broadcast.gd")
const CAREER_END_EPITAPH_DELAY_SEC := 3.0

var _main_menu: CanvasLayer
var _new_game: CanvasLayer
var _save_overlay: CanvasLayer
var _pause: CanvasLayer
var _career: CanvasLayer
var _career_end: CanvasLayer
var _time_limit: CanvasLayer
var _leaderboard: CanvasLayer
var _jump: CanvasLayer
var _hyperdrive: CanvasLayer
var _hud: CanvasLayer
var _ui_root: CanvasLayer
var _player: CharacterBody2D
var _camera: Camera2D
var _catalog: Catalog
var _simulation: Simulation
var _world: WorldController
var _tree: SceneTree
var _main: Node2D
var _current_slot: int = -1
var _save_overlay_source: String = ""
var _on_session_changed: Callable
var _ui_callbacks: Dictionary = {}
var _career_end_epitaph_gen: int = 0
var _tutorial: TutorialController
var _settings: CanvasLayer


func bind(
	main: Node2D,
	main_menu: CanvasLayer,
	new_game: CanvasLayer,
	save_overlay: CanvasLayer,
	pause: CanvasLayer,
	career: CanvasLayer,
	career_end: CanvasLayer,
	time_limit: CanvasLayer,
	leaderboard: CanvasLayer,
	jump: CanvasLayer,
	hyperdrive: CanvasLayer,
	hud: CanvasLayer,
	ui_root: CanvasLayer,
	player: CharacterBody2D,
	camera: Camera2D,
	catalog: Catalog,
	simulation: Simulation,
	world: WorldController,
	tree: SceneTree,
	on_session_changed: Callable,
	ui_callbacks: Dictionary,
	tutorial: TutorialController = null,
	settings: CanvasLayer = null
) -> void:
	_main = main
	_main_menu = main_menu
	_new_game = new_game
	_save_overlay = save_overlay
	_pause = pause
	_career = career
	_career_end = career_end
	_time_limit = time_limit
	_leaderboard = leaderboard
	_jump = jump
	_hyperdrive = hyperdrive
	_hud = hud
	_ui_root = ui_root
	_player = player
	_camera = camera
	_catalog = catalog
	_simulation = simulation
	_world = world
	_tree = tree
	_on_session_changed = on_session_changed
	_ui_callbacks = ui_callbacks
	_tutorial = tutorial
	_settings = settings


func is_gst_frozen() -> bool:
	if not _main.game_active:
		return true
	if _main_menu.visible or _new_game.visible:
		return true
	if _save_overlay.visible or _jump.visible:
		return true
	if _career != null and _career.visible:
		return true
	if _leaderboard != null and _leaderboard.visible:
		return true
	if _career_end != null and _career_end.visible:
		return true
	if _time_limit != null and _time_limit.visible:
		return true
	if _settings != null and _settings.visible:
		return true
	if _tutorial != null and _tutorial.is_showing():
		return true
	if _pause.visible and _tree.paused:
		return true
	return false


func can_present_tutorial() -> bool:
	if not _main.game_active:
		return false
	if _main.session != null and _main.session.career.ended:
		return false
	if _main_menu.visible or _new_game.visible or _save_overlay.visible:
		return false
	if _pause.visible:
		return false
	if _settings != null and _settings.visible:
		return false
	if _career != null and _career.visible:
		return false
	if _leaderboard != null and _leaderboard.visible:
		return false
	if _career_end != null and _career_end.visible:
		return false
	if _time_limit != null and _time_limit.visible:
		return false
	return true


func can_toggle_pause() -> bool:
	if not _main.game_active:
		return false
	if _tutorial != null and _tutorial.is_showing():
		return false
	if _settings != null and _settings.visible:
		return false
	if _career_end != null and _career_end.visible:
		return false
	if _time_limit != null and _time_limit.visible:
		return false
	if _main.session != null and _main.session.career.ended:
		return false
	if _main_menu.visible or _new_game.visible or _save_overlay.visible:
		return false
	if _jump.visible or (_hyperdrive != null and _hyperdrive.visible):
		return false
	if _pause.visible:
		return true
	## Docked: only when habitat is at its top screen (not refit stack).
	if _main.session.world.docked:
		if not _ui_root.visible:
			return false
		if _ui_root.has_method("is_at_top_screen") and not _ui_root.is_at_top_screen():
			return false
		return true
	if _ui_root.visible:
		return false
	return true


func toggle_pause() -> void:
	if _pause.visible:
		_close_game_menu()
	else:
		_open_game_menu()


func _open_game_menu() -> void:
	if _hud.has_method("close_flight_manifest"):
		_hud.close_flight_manifest()
	if _hud.has_method("close_target_scan"):
		_hud.close_target_scan()
	_tree.paused = true
	_pause.open()


func _close_game_menu() -> void:
	_pause.close()
	_tree.paused = _main.game_active and _main.session != null and _main.session.world.docked


func on_game_menu_requested() -> void:
	## Hamburger always opens the game menu when docked at the habitat top screen.
	## Do not require can_toggle_pause() — that also gates flight hotkeys and blocks
	## while a tutorial card is up (the tip overlay already eats the click anyway).
	if not _main.game_active:
		return
	if _main.session != null and _main.session.career.ended:
		return
	if _pause.visible:
		return
	if _tutorial != null and _tutorial.is_showing():
		return
	if _settings != null and _settings.visible:
		return
	if _save_overlay.visible:
		return
	if _career_end != null and _career_end.visible:
		return
	if _time_limit != null and _time_limit.visible:
		return
	if not _main.session.world.docked:
		return
	if not _ui_root.visible:
		return
	if _ui_root.has_method("is_at_top_screen") and not _ui_root.is_at_top_screen():
		return
	_open_game_menu()


func show_main_menu() -> void:
	_cancel_career_end_epitaph_delay()
	_main.game_active = false
	_current_slot = -1
	_tree.paused = false
	if _tutorial != null:
		_tutorial.set_suppress(false)
		_tutorial.clear_pending()
	_pause.close()
	_ui_root.close_ui()
	_jump.close()
	if _hyperdrive != null and _hyperdrive.has_method("close"):
		_hyperdrive.close()
	_new_game.close()
	_save_overlay.close()
	if _career != null:
		_career.close()
	if _leaderboard != null:
		_leaderboard.close()
	if _career_end != null:
		_career_end.close()
	if _time_limit != null:
		_time_limit.close()
	_hud.visible = false
	_player.freeze_motion()
	_world.clear_world()

	var session: GameSession = _main.session
	if session != null:
		unbind_session_events(session)
		if session.changed.is_connected(_on_session_changed):
			session.changed.disconnect(_on_session_changed)

	_main.session = GameSession.new()
	_main.session.changed.connect(_on_session_changed)
	bind_session_events(_main.session)
	_configure_ui_root()
	_jump.bind(_catalog, _main.session)
	_hud.bind(_main.session, _player, AssembledShip.new(), _simulation, _catalog)
	_refresh_session_bindings()
	_simulation.reset_save()
	_main_menu.open()
	AudioService.play_music("menu")
	AudioService.stop_ambience(true)
	AudioService.set_ship_thrust(0.0, false, Vector2.ZERO)


func start_game_from_session() -> void:
	_main.player_ship = _world.assemble_current_ship()
	if _main.player_ship.name.is_empty() and not _main.session.world.docked:
		push_error("Failed to assemble current player ship.")
		return

	_player.configure(
		_main.player_ship,
		_main.session.get_current_owned_ship(),
		_catalog,
		_main.session
	)
	_refresh_session_bindings()
	_hud.bind(_main.session, _player, _main.player_ship, _simulation, _catalog)
	_hud.visible = true
	_main.game_active = true

	_world.load_current_space(false)
	_world.apply_salvage_visuals()
	_on_session_changed.call()

	if _main.session.world.docked:
		_tree.paused = true
		_pause.close()
		_hud.visible = false
		_ui_root.session = _main.session
		_ui_root.open_habitat()
	else:
		_tree.paused = false
		_ui_root.close_ui()

	if _main.session.world.in_unspace:
		_simulation.reset_unspace_pulse()

	_sync_audio_context()
	_maybe_open_time_limit_overlay()


func begin_new_game(
	callsign: String,
	background_id: String,
	portrait_path: String,
	time_mode: String = CareerTimeMode.UNLIMITED
) -> void:
	var session: GameSession = _main.session
	if session != null:
		unbind_session_events(session)
		if session.changed.is_connected(_on_session_changed):
			session.changed.disconnect(_on_session_changed)

	_main.session = GameSession.new()
	_main.session.changed.connect(_on_session_changed)
	bind_session_events(_main.session)

	if not _main.session.start_new_game(_catalog, callsign, background_id, portrait_path, time_mode):
		push_error("Failed to start new game.")
		return

	_simulation.reset_save()
	_current_slot = -1
	_main_menu.close()
	_new_game.close()
	_configure_ui_root()
	_jump.bind(_catalog, _main.session)
	_hud.bind(_main.session, _player, AssembledShip.new(), _simulation, _catalog)
	_refresh_session_bindings()
	TutorialService.notify(TutorialTriggers.CAREER_STARTED)
	var normalised_time := CareerTimeMode.normalise(time_mode)
	if normalised_time == CareerTimeMode.MONTH or normalised_time == CareerTimeMode.YEAR:
		TutorialService.notify(TutorialTriggers.CAREER_TIMED)
	start_game_from_session()


func load_slot(slot_index: int) -> void:
	var data := SaveStore.read_slot(slot_index)
	if data.is_empty():
		push_error("Failed to read save slot %d." % slot_index)
		return

	var career_id := SaveStore.career_id_from_save(data)
	if LeaderboardStore.is_career_ended(career_id):
		push_error("Save slot %d belongs to an ended career." % slot_index)
		return
	var session_blob: Dictionary = data.get("session", {})
	if bool(session_blob.get("career_ended", false)):
		push_error("Save slot %d is marked as ended." % slot_index)
		return

	var new_session := GameSession.new()
	if not new_session.from_save(_catalog, data):
		push_error("Failed to load save slot %d." % slot_index)
		return

	_simulation.apply_save(data.get("subsystems", {}))

	var session: GameSession = _main.session
	if session != null:
		unbind_session_events(session)
		if session.changed.is_connected(_on_session_changed):
			session.changed.disconnect(_on_session_changed)

	_main.session = new_session
	_main.session.changed.connect(_on_session_changed)
	bind_session_events(_main.session)
	_configure_ui_root()
	_jump.bind(_catalog, _main.session)
	_hud.bind(_main.session, _player, AssembledShip.new(), _simulation, _catalog)
	_refresh_session_bindings()

	_current_slot = slot_index
	_main_menu.close()
	_new_game.close()
	_save_overlay.close()
	_pause.close()
	start_game_from_session()

	var flight: Dictionary = data.get("flight", {})
	_world.apply_flight_state(flight)


func save_to_slot(slot_index: int) -> bool:
	if not _main.game_active:
		return false
	if _main.session.career.ended:
		return false

	var flight := _world.capture_flight_state()
	var save_data := SaveStore.build_save_data(
		_main.session.player_to_dict(),
		_main.session.to_dict(),
		_main.session.ships_to_array(),
		flight,
		_simulation.collect_save()
	)
	if not SaveStore.write_slot(slot_index, save_data):
		return false

	LeaderboardStore.upsert_from_session(_main.session, str(save_data.get("saved_at", "")), _catalog)

	_current_slot = slot_index
	_main.session.player.last_log = "Game saved to slot %d." % slot_index
	_main.session.changed.emit()
	return true


func on_pause_resume_requested() -> void:
	_close_game_menu()


func on_pause_save_requested() -> void:
	_save_overlay_source = "pause"
	_pause.close()
	_tree.paused = true
	_save_overlay.open(_save_overlay.Mode.SAVE)


func on_pause_load_requested() -> void:
	_save_overlay_source = "pause"
	_pause.close()
	_tree.paused = true
	_save_overlay.open(_save_overlay.Mode.LOAD)


func on_main_menu_new_game() -> void:
	var default_callsign := TransponderBroadcastScript.generate_independent_callsign(
		_catalog.get_traffic_config()
	)
	_new_game.bind(_catalog)
	_new_game.open(default_callsign)


func on_main_menu_load() -> void:
	_save_overlay_source = "menu"
	_save_overlay.open(_save_overlay.Mode.LOAD)


func on_main_menu_exit() -> void:
	_tree.quit()


func on_new_game_confirmed(
	callsign: String,
	background_id: String,
	portrait_path: String,
	time_mode: String = CareerTimeMode.UNLIMITED
) -> void:
	begin_new_game(callsign, background_id, portrait_path, time_mode)


func on_new_game_cancelled() -> void:
	_new_game.close()


func on_save_slot_chosen(slot_index: int) -> void:
	if _save_overlay.is_save_mode():
		if save_to_slot(slot_index):
			_save_overlay.close()
			if _save_overlay_source == "pause":
				_pause.open()
			_on_session_changed.call()
	else:
		load_slot(slot_index)


func on_save_overlay_cancelled() -> void:
	_save_overlay.close()
	if _save_overlay_source == "pause" and _main.game_active:
		_pause.open()
		_tree.paused = true
	elif _save_overlay_source == "menu" and not _main.game_active:
		_main_menu.open()


func on_quit_to_menu_requested() -> void:
	_tree.paused = false
	show_main_menu()


func on_main_menu_leaderboard_requested() -> void:
	open_leaderboard_overlay()


func _configure_ui_root() -> void:
	_ui_root.configure(
		_catalog,
		_main.session,
		_simulation,
		_ui_callbacks.get("ship_changed"),
		_ui_callbacks.get("undock_requested"),
		_ui_callbacks.get("game_menu_requested", Callable(self, "on_game_menu_requested"))
	)


func on_pause_career_requested() -> void:
	open_career_overlay()


func on_pause_leaderboard_requested() -> void:
	open_leaderboard_overlay()


func open_career_overlay() -> void:
	if not _main.game_active or _career == null:
		return
	_career.open(_main.session, _catalog)
	if not _pause.visible:
		_tree.paused = true


func open_leaderboard_overlay(time_mode: String = CareerTimeMode.UNLIMITED) -> void:
	if _leaderboard == null:
		return
	_leaderboard.open(time_mode)


func on_career_overlay_closed() -> void:
	if _career != null:
		_career.close()
	_restore_pause_after_overlay()


func on_leaderboard_overlay_closed() -> void:
	if _leaderboard != null:
		_leaderboard.close()
	_restore_pause_after_overlay()


func on_career_leaderboard_requested() -> void:
	open_leaderboard_overlay()


func _restore_pause_after_overlay() -> void:
	if _career_end != null and _career_end.visible:
		return
	if _time_limit != null and _time_limit.visible:
		return
	if _career != null and _career.visible:
		return
	if _leaderboard != null and _leaderboard.visible:
		return
	if _pause.visible:
		return
	if not _main.game_active:
		return
	_tree.paused = _main.session.world.docked


func _refresh_session_bindings() -> void:
	if _camera != null and _camera.has_method("bind_session"):
		_camera.bind_session(_main.session)


func bind_session_events(game_session: GameSession) -> void:
	if game_session == null or _simulation == null:
		return
	_simulation.attach_events(game_session, _catalog)
	if not game_session.career_ended.is_connected(_on_career_ended):
		game_session.career_ended.connect(_on_career_ended)
	if not game_session.time_limit_reached.is_connected(_on_time_limit_reached):
		game_session.time_limit_reached.connect(_on_time_limit_reached)
	if _tutorial != null:
		_tutorial.attach_session(game_session)


func unbind_session_events(game_session: GameSession) -> void:
	if _simulation == null:
		return
	_simulation.detach_events(game_session)
	if game_session != null and game_session.career_ended.is_connected(_on_career_ended):
		game_session.career_ended.disconnect(_on_career_ended)
	if game_session != null and game_session.time_limit_reached.is_connected(_on_time_limit_reached):
		game_session.time_limit_reached.disconnect(_on_time_limit_reached)
	if _tutorial != null:
		_tutorial.detach_session()


func _on_career_ended() -> void:
	if _main.session == null or _career_end == null:
		return
	_pause.close()
	_save_overlay.close()
	_jump.close()
	if _hud.has_method("close_flight_manifest"):
		_hud.close_flight_manifest()
	if _hud.has_method("close_target_scan"):
		_hud.close_target_scan()
	_player.freeze_motion()
	if _player.has_method("refresh_hull_destroyed_presentation"):
		_player.refresh_hull_destroyed_presentation()
	_main.session.career.ensure_career_id()
	var saved_at := Time.get_datetime_string_from_system(true)
	LeaderboardStore.upsert_from_session(_main.session, saved_at, _catalog, true)
	SaveStore.delete_slots_for_career(_main.session.career.career_id)
	_current_slot = -1
	_hud.visible = false
	_tree.paused = true
	_schedule_career_end_epitaph()


func _cancel_career_end_epitaph_delay() -> void:
	_career_end_epitaph_gen += 1


func _schedule_career_end_epitaph() -> void:
	if _career_end != null and _career_end.visible:
		return
	_cancel_career_end_epitaph_delay()
	var generation := _career_end_epitaph_gen
	var timer := _tree.create_timer(CAREER_END_EPITAPH_DELAY_SEC, true)
	timer.timeout.connect(
		func() -> void:
			if generation != _career_end_epitaph_gen:
				return
			_open_career_end_epitaph(),
		CONNECT_ONE_SHOT
	)


func _open_career_end_epitaph() -> void:
	if _main.session == null or _career_end == null:
		return
	if not _main.session.career.ended:
		return
	_career_end.open(_main.session, _catalog)


func on_career_end_main_menu_requested() -> void:
	show_main_menu()


func on_career_end_leaderboard_requested() -> void:
	open_leaderboard_overlay()


func _on_time_limit_reached() -> void:
	if _main.session == null or _time_limit == null:
		return
	_pause.close()
	_save_overlay.close()
	_jump.close()
	if _hud.has_method("close_flight_manifest"):
		_hud.close_flight_manifest()
	if _hud.has_method("close_target_scan"):
		_hud.close_target_scan()
	_main.session.career.ensure_career_id()
	var saved_at := Time.get_datetime_string_from_system(true)
	LeaderboardStore.seal_timed_run(_main.session, saved_at, _catalog)
	_open_time_limit_overlay()


func _maybe_open_time_limit_overlay() -> void:
	if _main.session == null or not _main.session.career.time_limit_pending:
		return
	if _time_limit != null and _time_limit.visible:
		return
	_open_time_limit_overlay()


func _open_time_limit_overlay() -> void:
	if _main.session == null or _time_limit == null:
		return
	if not _main.session.career.time_limit_pending:
		return
	_tree.paused = true
	_time_limit.open(_main.session, _catalog)


func on_time_limit_continue_requested() -> void:
	if _main.session == null or _time_limit == null:
		return
	_main.session.career.continue_after_time_limit()
	_time_limit.close()
	_tree.paused = _main.session.world.docked
	if _main.session.world.docked:
		_hud.visible = false
		_ui_root.session = _main.session
		if not _ui_root.visible:
			_ui_root.open_habitat()
	else:
		_hud.visible = true
	_main.session.changed.emit()


func on_time_limit_main_menu_requested() -> void:
	_tree.paused = false
	show_main_menu()


func on_time_limit_leaderboard_requested(sealed_time_mode: String) -> void:
	open_leaderboard_overlay(sealed_time_mode)


func _sync_audio_context() -> void:
	AudioService.sync_flight_context(_main.session, _player.global_position)

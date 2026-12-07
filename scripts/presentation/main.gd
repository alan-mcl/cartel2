extends Node2D

var session := GameSession.new()
var catalog := Catalog.load_default()
var player_ship: AssembledShip
var play_bounds: float = 3500.0
var game_active: bool = false

var _simulation := Simulation.new()
var _flight := FlightLoopController.new()
var _world := WorldController.new()
var _menu := MenuController.new()
var _exit_shutdown_done: bool = false

@onready var _world_node: Node2D = $World
@onready var _weapon_fx: Node2D = $WeaponFx
@onready var _player: CharacterBody2D = $PlayerShip
@onready var _hud: CanvasLayer = $HUD
@onready var _pause: CanvasLayer = $PauseOverlay
@onready var _jump: CanvasLayer = $JumpOverlay
@onready var _hyperdrive: CanvasLayer = $HyperdriveOverlay
@onready var _ui_root: CanvasLayer = $UiRoot
@onready var _main_menu: CanvasLayer = $MainMenu
@onready var _new_game: CanvasLayer = $NewGameOverlay
@onready var _save_overlay: CanvasLayer = $SaveOverlay
@onready var _career: CanvasLayer = $CareerOverlay
@onready var _career_end: CanvasLayer = $CareerEndOverlay
@onready var _time_limit: CanvasLayer = $TimeLimitOverlay
@onready var _leaderboard: CanvasLayer = $LeaderboardOverlay
@onready var _settings: CanvasLayer = $SettingsOverlay
@onready var _tutorial_overlay: CanvasLayer = $TutorialOverlay
@onready var _starfield: Node = $Starfield
@onready var _camera: Camera2D = $PlayerShip/FollowCamera

var _tutorial := TutorialController.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_world_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	SaveStore.purge_dev_saves()

	session.changed.connect(_on_session_changed)
	_player.interaction_target_changed.connect(_on_interaction_target_changed)
	_player.motion_changed.connect(_on_motion_changed)
	_player.operating_state_changed.connect(_on_operating_state_changed)
	_player.autopilot_mode_changed.connect(_hud.set_autopilot_mode)

	if _starfield.has_method("bind_camera"):
		_starfield.bind_camera(_camera)

	_hud.bind(session, _player, AssembledShip.new(), _simulation, catalog)
	_hud.set_weapon_select_handler(Callable(_player, "select_weapon_slot"))
	if _player.has_method("set_presentation_hooks"):
		_player.set_presentation_hooks(Callable(self, "try_interact"), _weapon_fx)
	if not _hud.target_scan_requested.is_connected(_on_target_scan_requested):
		_hud.target_scan_requested.connect(_on_target_scan_requested)
	_bind_controllers()
	_tutorial.bind(catalog, _tutorial_overlay, _menu, get_tree())
	_bind_session_events(session)

	_jump.jump_requested.connect(_world.on_jump_requested)
	_jump.cancelled.connect(_world.on_jump_cancelled)
	_hyperdrive.calculation_requested.connect(_world.on_hyperdrive_calculation_requested)
	_hyperdrive.calculation_cancel_requested.connect(_world.on_hyperdrive_calculation_cancel_requested)
	_hyperdrive.jump_requested.connect(_world.on_hyperdrive_jump_requested)
	_hyperdrive.cancelled.connect(_world.on_hyperdrive_cancelled)
	_hud.hyperdrive_calc_cancel_requested.connect(_world.on_hyperdrive_calculation_cancel_requested)

	_pause.resume_requested.connect(_menu.on_pause_resume_requested)
	_pause.save_requested.connect(_menu.on_pause_save_requested)
	_pause.load_requested.connect(_menu.on_pause_load_requested)
	_pause.quit_to_menu_requested.connect(_menu.on_quit_to_menu_requested)
	_pause.career_requested.connect(_menu.on_pause_career_requested)
	_pause.leaderboard_requested.connect(_menu.on_pause_leaderboard_requested)

	_main_menu.new_game_requested.connect(_menu.on_main_menu_new_game)
	_main_menu.load_requested.connect(_menu.on_main_menu_load)
	_main_menu.leaderboard_requested.connect(_menu.on_main_menu_leaderboard_requested)
	_main_menu.exit_requested.connect(_menu.on_main_menu_exit)
	_main_menu.settings_requested.connect(_on_settings_requested)
	_pause.settings_requested.connect(_on_settings_requested)

	_career.closed.connect(_menu.on_career_overlay_closed)
	_career.leaderboard_requested.connect(_menu.on_career_leaderboard_requested)
	_leaderboard.closed.connect(_menu.on_leaderboard_overlay_closed)

	_career_end.main_menu_requested.connect(_menu.on_career_end_main_menu_requested)
	_career_end.leaderboard_requested.connect(_menu.on_career_end_leaderboard_requested)

	_time_limit.continue_requested.connect(_menu.on_time_limit_continue_requested)
	_time_limit.main_menu_requested.connect(_menu.on_time_limit_main_menu_requested)
	_time_limit.leaderboard_requested.connect(_menu.on_time_limit_leaderboard_requested)

	var tree := get_tree()
	if tree != null and tree.has_signal("about_to_quit"):
		if not tree.about_to_quit.is_connected(_on_about_to_quit):
			tree.about_to_quit.connect(_on_about_to_quit)

	_new_game.confirmed.connect(_menu.on_new_game_confirmed)
	_new_game.cancelled.connect(_menu.on_new_game_cancelled)

	_save_overlay.slot_chosen.connect(_menu.on_save_slot_chosen)
	_save_overlay.cancelled.connect(_menu.on_save_overlay_cancelled)

	_player.freeze_motion()
	_pause.visible = false
	_jump.visible = false
	_hyperdrive.visible = false
	_hud.visible = false
	_new_game.close()
	_save_overlay.close()
	_career.close()
	_career_end.close()
	_time_limit.close()
	_leaderboard.close()

	_menu.show_main_menu()


func _bind_controllers() -> void:
	_flight.bind(
		self,
		_world.get_loader(),
		catalog,
		_player,
		_hud,
		_camera,
		_jump,
		_hyperdrive,
		_ui_root,
		get_tree()
	)
	_world.bind(
		self,
		_world_node,
		_starfield,
		_player,
		_pause,
		_jump,
		_hyperdrive,
		_hud,
		_ui_root,
		catalog,
		_simulation,
		_flight,
		get_tree(),
		_on_session_changed,
		_on_interaction_target_changed
	)
	_camera.bind_session(session)
	_menu.bind(
		self,
		_main_menu,
		_new_game,
		_save_overlay,
		_pause,
		_career,
		_career_end,
		_time_limit,
		_leaderboard,
		_jump,
		_hyperdrive,
		_hud,
		_ui_root,
		_player,
		_camera,
		catalog,
		_simulation,
		_world,
		get_tree(),
		_on_session_changed,
		{
			"ship_changed": _world.on_ui_ship_changed,
			"undock_requested": _world.on_ui_undock_requested,
			"game_menu_requested": _menu.on_game_menu_requested,
		},
		_tutorial,
		_settings
	)
	_ui_root.configure(
		catalog,
		session,
		_simulation,
		_world.on_ui_ship_changed,
		_world.on_ui_undock_requested,
		_menu.on_game_menu_requested
	)
	_jump.bind(catalog, session, _player.assembled_ship)
	if _hyperdrive.has_method("bind"):
		var hd_module := Hyperdrive.fitted_module(_player.assembled_ship)
		_hyperdrive.bind(catalog, session, _player.assembled_ship, hd_module)


func _process(delta: float) -> void:
	if _simulation == null:
		return
	_simulation.step(session, catalog, delta, _menu.is_gst_frozen())
	_tutorial.pump()


func _physics_process(delta: float) -> void:
	_flight.physics_tick(delta, Engine.get_physics_frames())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_active_sensors"):
		if _flight.can_toggle_active_sensors():
			_flight.toggle_active_sensors()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_target_lock"):
		if _flight.can_use_target_lock():
			_flight.toggle_target_lock()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("cycle_target_lock_prev"):
		if _flight.can_use_target_lock():
			_flight.cycle_target_lock(true)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("cycle_target_lock"):
		if _flight.can_use_target_lock():
			_flight.cycle_target_lock(false)
			get_viewport().set_input_as_handled()
			return
	for autopilot_index in range(1, 10):
		if event.is_action_pressed("autopilot_%d" % autopilot_index):
			if _flight.can_use_autopilot_hotkey(autopilot_index):
				_flight.request_autopilot_hotkey(autopilot_index)
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("scan_target"):
		if _flight.can_use_target_lock():
			_flight.request_target_scan()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("manifest"):
		if _menu.can_toggle_pause():
			_hud.toggle_flight_manifest()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("area_map"):
		if _menu.can_toggle_pause():
			_hud.toggle_area_sensor_map()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("hyperdrive"):
		if _menu.can_toggle_pause() and not _jump.visible and not _hyperdrive.visible:
			_world.try_hyperdrive_spool()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pause"):
		if _hud.is_area_sensor_map_open():
			_hud.close_area_sensor_map()
			get_viewport().set_input_as_handled()
			return
		if _hud.is_target_scan_open():
			_hud.close_target_scan()
			get_viewport().set_input_as_handled()
			return
		if _hud.is_flight_manifest_open():
			_hud.close_flight_manifest()
			get_viewport().set_input_as_handled()
			return
		if _ui_root.visible and _ui_root.handle_back():
			return
		if _menu.can_toggle_pause():
			_menu.toggle_pause()


func _on_target_scan_requested() -> void:
	if _flight.can_use_target_lock():
		_flight.request_target_scan()


func try_interact(target: Interactable) -> void:
	_world.try_interact(target)


func get_simulation() -> Simulation:
	return _simulation


## Dev-only hooks for mission_harness.tscn.
func dev_start_game_from_session() -> void:
	_tutorial.set_suppress(true)
	_menu.start_game_from_session()


func dev_set_quit_to_menu(handler: Callable) -> void:
	if _pause.quit_to_menu_requested.is_connected(_menu.on_quit_to_menu_requested):
		_pause.quit_to_menu_requested.disconnect(_menu.on_quit_to_menu_requested)
	if handler.is_valid() and not _pause.quit_to_menu_requested.is_connected(handler):
		_pause.quit_to_menu_requested.connect(handler)


## Headless smoke teardown: drop an active run without opening the main menu.
func dev_teardown_active_run() -> void:
	game_active = false
	get_tree().paused = false
	_ui_root.close_ui()
	_jump.close()
	if _hyperdrive != null and _hyperdrive.has_method("close"):
		_hyperdrive.close()
	_pause.close()
	_hud.visible = false
	_player.freeze_motion()
	_world.clear_world()
	_simulation.reset_save()
	AudioService.stop_music(true)
	AudioService.stop_ambience(true)
	AudioService.set_ship_thrust(0.0, false, Vector2.ZERO)
	AudioService.release_playback_streams()


func _on_about_to_quit() -> void:
	shutdown_for_exit()


## Release presentation caches and audio streams before the process exits.
func shutdown_for_exit() -> void:
	if _exit_shutdown_done:
		return
	_exit_shutdown_done = true
	if game_active:
		dev_teardown_active_run()
	else:
		_player.freeze_motion()
		_world.clear_world()
		AudioService.stop_music(true)
		AudioService.stop_ambience(true)
		AudioService.set_ship_thrust(0.0, false, Vector2.ZERO)
	ChassisSprite.clear_cache()
	AudioService.release_playback_streams()


func _bind_session_events(game_session: GameSession) -> void:
	_menu.bind_session_events(game_session)
	_tutorial.attach_session(game_session)


func _on_session_changed() -> void:
	_hud.refresh()
	if _hyperdrive != null and _hyperdrive.has_method("refresh_if_visible"):
		_hyperdrive.refresh_if_visible()


func _on_interaction_target_changed(target: Interactable) -> void:
	_hud.set_interaction_target(target)
	if target != null and target.definition != null:
		var kind := _interactable_kind_name(target.definition.kind)
		if not kind.is_empty():
			TutorialService.notify(TutorialTriggers.prompt(kind))


func _interactable_kind_name(kind: int) -> String:
	match kind:
		InteractableDef.Kind.DOCK:
			return "dock"
		InteractableDef.Kind.TRANSLATE:
			return "translate"
		InteractableDef.Kind.ARRIVE:
			return "arrive"
		InteractableDef.Kind.SALVAGE:
			return "salvage"
		InteractableDef.Kind.INSPECT:
			return "inspect"
		_:
			return ""


func _on_motion_changed(speed: float, heading_deg: float, boosting: bool) -> void:
	_flight.on_motion_changed(speed, heading_deg, boosting)


func _on_operating_state_changed(state: ShipOperatingState) -> void:
	_flight.on_operating_state_changed(state)


func _on_settings_requested() -> void:
	if _settings.has_method("open"):
		_settings.open()

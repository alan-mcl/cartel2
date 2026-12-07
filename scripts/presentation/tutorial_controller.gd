class_name TutorialController
extends RefCounted

var _catalog: Catalog
var _tracker := TutorialTracker.new()
var _overlay: CanvasLayer
var _menu: MenuController
var _tree: SceneTree
var _session: GameSession
var _bus_listener: Callable = Callable()
var _showing := false
var _paused_before := false
var _suppress := false
var _bound := false
## Wait one process tick after new triggers so habitat/HUD anchors finish layout.
var _present_delay_frames: int = 0


func bind(
	catalog: Catalog,
	overlay: CanvasLayer,
	menu: MenuController,
	tree: SceneTree
) -> void:
	_catalog = catalog
	_overlay = overlay
	_menu = menu
	_tree = tree
	_tracker.configure_from_catalog(catalog)
	_load_from_settings()
	if _overlay != null and _overlay.has_signal("dismissed"):
		if not _overlay.dismissed.is_connected(_on_overlay_dismissed):
			_overlay.dismissed.connect(_on_overlay_dismissed)
	TutorialService.bind_controller(self)
	_bound = true


func unbind() -> void:
	detach_session()
	TutorialService.unbind_controller(self)
	_bound = false


func attach_session(session: GameSession) -> void:
	detach_session()
	_session = session
	if _session == null:
		return
	_bus_listener = Callable(self, "_on_session_event")
	_session.events.subscribe_all(_bus_listener)


func detach_session() -> void:
	if _session != null and _bus_listener.is_valid():
		_session.events.unsubscribe_all(_bus_listener)
	_session = null
	_bus_listener = Callable()


func set_suppress(suppress: bool) -> void:
	_suppress = suppress
	if suppress:
		_tracker.clear_pending()
		_hide_overlay(false)


func notify(trigger: String) -> void:
	if _suppress or not _bound:
		return
	var had_pending := _tracker.has_pending()
	_tracker.notify(trigger)
	if _tracker.has_pending() and not had_pending and not _showing:
		_present_delay_frames = 1


func is_enabled() -> bool:
	return _tracker.enabled


func set_enabled(enabled: bool) -> void:
	_tracker.enabled = enabled
	if not enabled:
		_tracker.clear_pending()
		_hide_overlay(true)
	_persist()


func reset_seen() -> void:
	_tracker.reset_seen()
	_hide_overlay(true)
	_persist()


func seen_count() -> int:
	return _tracker.seen_count()


func clear_pending() -> void:
	_tracker.clear_pending()
	_hide_overlay(true)


func is_showing() -> bool:
	return _showing


func pump() -> void:
	if _suppress or not _bound:
		return
	if _showing:
		return
	if not _tracker.enabled or not _tracker.has_pending():
		return
	if _present_delay_frames > 0:
		_present_delay_frames -= 1
		return
	if _menu == null or not _menu.can_present_tutorial():
		return
	_show_current()


func _on_session_event(evt: Dictionary) -> void:
	_tracker.on_sim_event(evt)


func _show_current() -> void:
	var tip := _tracker.current_tip()
	if tip.is_empty() or _overlay == null:
		return
	var total := _tracker.pending_count()
	var anchor_id := str(tip.get("anchor", ""))
	var anchor_rect := TutorialAnchors.get_rect(anchor_id) if not anchor_id.is_empty() else Rect2()
	## Snapshot pause only when starting a tip session. Re-reading on each chained
	## tip would see our own pause and restore stuck-paused after the sequence.
	if not _showing:
		_paused_before = _tree != null and _tree.paused
	if _tree != null:
		_tree.paused = true
	_showing = true
	if _overlay.has_method("open"):
		_overlay.call("open", tip, 1, total, anchor_rect)


func _on_overlay_dismissed() -> void:
	if not _showing:
		return
	_tracker.dismiss_current()
	_persist()
	if _tracker.has_pending() and _menu != null and _menu.can_present_tutorial():
		_show_current()
		return
	_hide_overlay(true)


func _hide_overlay(restore_pause: bool) -> void:
	if _overlay != null and _overlay.has_method("close"):
		_overlay.call("close")
	var was_showing := _showing
	_showing = false
	if restore_pause and was_showing and _tree != null:
		## Prefer live docked state over the snapshot when tips end at a habitat
		## (snapshot can be taken a frame before start_game_from_session pauses).
		if _session != null and _session.world.docked:
			_tree.paused = true
		else:
			_tree.paused = _paused_before


func _load_from_settings() -> void:
	var section := SettingsStore.read_section("tutorial")
	if section.is_empty() or not section.has("enabled"):
		_tracker.enabled = true
	else:
		_tracker.enabled = bool(section.get("enabled", true))
	var seen: Variant = section.get("seen", [])
	if typeof(seen) == TYPE_ARRAY:
		_tracker.set_seen_ids(seen)
	else:
		_tracker.set_seen_ids([])


func _persist() -> void:
	SettingsStore.write_section(
		"tutorial",
		{
			"enabled": _tracker.enabled,
			"seen": _tracker.seen_ids(),
		}
	)

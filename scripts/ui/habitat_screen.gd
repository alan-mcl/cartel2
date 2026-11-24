extends GameScreen

const LOCATION_ART := preload("res://scenes/ui/components/location_art.tscn")

@onready var _header_split: HSplitContainer = $Layout/Header/HeaderSplit
@onready var _body_split: HSplitContainer = $Layout/Body/Split
@onready var _title: Label = $Layout/Header/HeaderSplit/HeaderRight/HabitatInfo/Title
@onready var _description: Label = $Layout/Header/HeaderSplit/HeaderRight/HabitatInfo/Description
@onready var _portrait: TextureRect = $Layout/Header/HeaderSplit/PilotColumn/PilotRow/Portrait
@onready var _pilot: Label = $Layout/Header/HeaderSplit/PilotColumn/PilotRow/PilotInfo/Pilot
@onready var _credits: Label = $Layout/Header/HeaderSplit/PilotColumn/PilotRow/PilotInfo/Credits
@onready var _reputation: Label = $Layout/Header/HeaderSplit/PilotColumn/PilotRow/PilotInfo/Reputation
@onready var _sanctions: Label = $Layout/Header/HeaderSplit/PilotColumn/PilotRow/PilotInfo/Sanctions
@onready var _gst_clock: Label = $Layout/Header/HeaderSplit/HeaderRight/HabitatInfo/GstClockLabel
@onready var _habitat_art_host: VBoxContainer = $Layout/Header/HeaderSplit/HeaderRight/HabitatArtHost
@onready var _building_item_list: ItemList = $Layout/Body/Split/Left/BuildingItemList
@onready var _building_title: Label = $Layout/Body/Split/Right/BuildingHeader/BuildingInfo/BuildingTitle
@onready var _building_description: Label = $Layout/Body/Split/Right/BuildingHeader/BuildingInfo/BuildingDescription
@onready var _art_host: VBoxContainer = $Layout/Body/Split/Right/BuildingHeader/ArtHost
@onready var _content_pane: Control = $Layout/Body/Split/Right/ContentPane
@onready var _log: Control = $Layout/Body/Split/Right/Log

var _art_frame: PanelContainer
var _habitat_art_frame: PanelContainer
var _syncing_splits: bool = false
var _building_ids: PackedStringArray = PackedStringArray()
var _suppress_building_select: bool = false
var _embedded_panel: Control = null
var _embedded_panel_type: String = ""

enum PilotMenuId { CAREER, LEADERBOARD, SAVE, QUIT }

@onready var _pilot_menu_button: TextureButton = (
	$Layout/Header/HeaderSplit/PilotColumn/PilotRow/PilotInfo/PilotMenuButton
)
@onready var _pilot_menu: PopupMenu = $PilotMenu
@onready var _confirm_quit_dialog: ConfirmationDialog = $ConfirmQuitDialog


func _ready() -> void:
	_pilot_menu.add_item("Career", PilotMenuId.CAREER)
	_pilot_menu.add_item("Leaderboard", PilotMenuId.LEADERBOARD)
	_pilot_menu.add_item("Save", PilotMenuId.SAVE)
	_pilot_menu.add_separator()
	_pilot_menu.add_item("Quit", PilotMenuId.QUIT)
	_pilot_menu_button.pressed.connect(_on_pilot_menu_button_pressed)
	_pilot_menu.id_pressed.connect(_on_pilot_menu_id_pressed)
	_confirm_quit_dialog.confirmed.connect(_on_quit_confirmed)
	_building_item_list.item_selected.connect(_on_building_item_selected)
	_building_item_list.item_clicked.connect(_on_building_item_clicked)
	_header_split.dragged.connect(_on_header_split_dragged)
	_body_split.dragged.connect(_on_body_split_dragged)


func bind(context: UiContext) -> void:
	super.bind(context)
	if _gst_clock != null and _gst_clock.has_method("bind") and _context.session != null:
		_gst_clock.bind(_context.session)


func refresh() -> void:
	if not is_node_ready() or _context == null or _context.session == null or _context.catalog == null:
		return

	var habitat := _context.session.get_current_habitat(_context.catalog)
	var building := _context.session.get_current_building(_context.catalog)
	if habitat.is_empty():
		return

	_sync_session_chrome(habitat)
	_rebuild_building_list(habitat)
	_update_building_header(habitat, building)
	_show_building_content(habitat, building)


func session_changed() -> void:
	if not is_node_ready() or _context == null or _context.session == null or _context.catalog == null:
		return
	var habitat := _context.session.get_current_habitat(_context.catalog)
	if habitat.is_empty():
		return
	_sync_session_chrome(habitat)
	if _embedded_panel != null and is_instance_valid(_embedded_panel):
		if _embedded_panel.has_method("session_changed"):
			_embedded_panel.session_changed()
		elif _embedded_panel.has_method("refresh"):
			_embedded_panel.refresh()


func _sync_session_chrome(habitat: Dictionary = {}) -> void:
	if _context == null or _context.session == null:
		return
	if habitat.is_empty() and _context.catalog != null:
		habitat = _context.session.get_current_habitat(_context.catalog)
	if not habitat.is_empty():
		_title.text = str(habitat.get("name", "Habitat"))
		var habitat_desc := str(habitat.get("description", habitat.get("short_desc", "")))
		_description.text = habitat_desc
		_update_habitat_header(habitat)
	_pilot.text = '"%s"' % _context.session.player.callsign
	_update_portrait(_context.session.player.portrait_path)
	_credits.text = "Coin d%d" % _context.session.wallet.credits
	_reputation.text = "Rep %d" % _context.session.player.reputation
	var sanction_total := Sanctions.total_fine(_context.session.player.sanctions)
	if sanction_total > 0:
		_sanctions.text = "Sanctions: d%d" % sanction_total
		_sanctions.visible = true
	else:
		_sanctions.text = ""
		_sanctions.visible = false
	_sync_log()


func _rebuild_building_list(habitat: Dictionary) -> void:
	_building_ids.clear()
	_building_item_list.clear()

	var building_ids: Variant = habitat.get("buildings", [])
	if typeof(building_ids) != TYPE_ARRAY:
		return

	var rows: Array = []
	for building_id_variant in building_ids:
		var building_id := str(building_id_variant)
		var building := _context.catalog.get_building(building_id)
		if building.is_empty():
			continue
		rows.append({
			"id": building_id,
			"name": str(building.get("name", building_id)),
			"short_desc": str(building.get("short_desc", "")),
		})
	rows.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var name_left := str(left.get("name", "")).to_lower()
		var name_right := str(right.get("name", "")).to_lower()
		if name_left == name_right:
			return str(left.get("id", "")) < str(right.get("id", ""))
		return name_left < name_right
	)

	for row_variant in rows:
		var row: Dictionary = row_variant
		var building_id := str(row.get("id", ""))
		_building_ids.append(building_id)
		var index := _building_item_list.add_item(str(row.get("name", building_id)))
		_building_item_list.set_item_tooltip(index, str(row.get("short_desc", "")))

	_select_building_by_id(_context.session.world.building_id)


func _on_building_item_selected(index: int) -> void:
	_select_building_at_index(index)


func _on_building_item_clicked(index: int, _at_position: Vector2, _mouse_button_index: int) -> void:
	_select_building_at_index(index)


func _select_building_at_index(index: int) -> void:
	if _suppress_building_select:
		return
	if index < 0 or index >= _building_ids.size():
		return
	var building_id := _building_ids[index]
	if building_id == _context.session.world.building_id:
		return
	var was_connected := _context.session.changed.is_connected(_on_session_changed)
	if was_connected:
		_context.session.changed.disconnect(_on_session_changed)
	var visited := _context.session.visit(_context.catalog, building_id)
	if was_connected and not _context.session.changed.is_connected(_on_session_changed):
		_context.session.changed.connect(_on_session_changed, CONNECT_DEFERRED)
	if not visited:
		return
	_embedded_panel_type = ""
	if not is_node_ready():
		call_deferred("_update_building_panels")
		return
	_update_building_panels()


func _update_building_panels() -> void:
	if not is_node_ready():
		return
	if _context == null or _context.session == null or _context.catalog == null:
		return
	var habitat := _context.session.get_current_habitat(_context.catalog)
	var building := _context.session.get_current_building(_context.catalog)
	if habitat.is_empty():
		return
	_sync_log()
	_select_building_by_id(_context.session.world.building_id)
	_update_building_header(habitat, building)
	_show_building_content(habitat, building)


func _sync_log() -> void:
	var bar := _message_bar()
	if bar == null or _context == null or _context.session == null:
		return
	bar.play_line(_context.session.player.last_log)


func _message_bar() -> MessageBar:
	if _log == null or not is_instance_valid(_log):
		return null
	return _log as MessageBar


func _on_header_split_dragged(offset: int) -> void:
	if _syncing_splits:
		return
	_syncing_splits = true
	_body_split.split_offset = offset
	_syncing_splits = false


func _on_body_split_dragged(offset: int) -> void:
	if _syncing_splits:
		return
	_syncing_splits = true
	_header_split.split_offset = offset
	_syncing_splits = false


func _update_habitat_header(habitat: Dictionary) -> void:
	if _habitat_art_frame == null:
		_habitat_art_frame = LOCATION_ART.instantiate()
		_habitat_art_host.add_child(_habitat_art_frame)
	if _habitat_art_frame.has_method("configure_header_mode"):
		_habitat_art_frame.configure_header_mode(true)
	var art_path := _context.catalog.get_habitat_art(habitat)
	var label := str(habitat.get("name", ""))
	_habitat_art_frame.set_art_path(art_path, label)
	var caption := ""
	if habitat.has("population_billions"):
		var pop := float(habitat.get("population_billions", 0.0))
		if pop > 0.0:
			caption = "pop: %s" % TargetScan.format_population_billions(pop)
	if _habitat_art_frame.has_method("set_caption"):
		_habitat_art_frame.set_caption(caption)


func _update_building_header(habitat: Dictionary, building: Dictionary) -> void:
	if building.is_empty():
		_building_title.text = ""
		_building_description.text = ""
		return

	_building_title.text = str(building.get("name", ""))
	_building_description.text = _context.catalog.get_building_description(building)

	if _art_frame == null:
		_art_frame = LOCATION_ART.instantiate()
		_art_host.add_child(_art_frame)
	if _art_frame.has_method("configure_header_mode"):
		_art_frame.configure_header_mode(true)

	var art_path := _context.catalog.get_building_art(building)
	var label := str(building.get("name", ""))
	if art_path.is_empty():
		art_path = _context.catalog.get_habitat_art(habitat)
		label = str(habitat.get("name", ""))
	_art_frame.set_art_path(art_path, label)
	var logo_path := ""
	if _context.catalog.get_building_type(building) == "corporate_office":
		logo_path = _context.catalog.corporation_logo_path(str(building.get("corporation_id", "")))
	if _art_frame.has_method("set_logo_path"):
		_art_frame.set_logo_path(logo_path)


func _show_building_content(habitat: Dictionary, building: Dictionary) -> void:
	var building_type := _context.catalog.get_building_type(building)
	match BuildingPanelRegistry.mode_for(building_type):
		BuildingPanelRegistry.MODE_EMBED:
			_pop_stacked_shipyard_if_needed()
			_show_embed_panel(building_type, building)
		_:
			_pop_stacked_shipyard_if_needed()
			_clear_embed_panel()
			_show_placeholder_content(building)


func _show_embed_panel(building_type: String, building: Dictionary) -> void:
	var scene_path := BuildingPanelRegistry.embed_scene_path(building_type)
	if scene_path.is_empty():
		return

	if (
		_embedded_panel != null
		and is_instance_valid(_embedded_panel)
		and _embedded_panel_type == building_type
		and _embedded_panel.get_parent() == _content_pane
		and _embedded_panel.get_scene_file_path() == scene_path
	):
		if building_type == "shipyard" and _embedded_panel.has_method("configure_embedded"):
			_embedded_panel.configure_embedded(true)
		_mark_embed_session_forwarded(_embedded_panel)
		if _embedded_panel.has_method("configure"):
			_embedded_panel.configure(building)
		if _embedded_panel.has_method("refresh"):
			_embedded_panel.refresh()
		return

	_clear_embed_panel()

	var scene := BuildingPanelRegistry.embed_scene(building_type)
	if scene == null:
		return

	var panel: Control = scene.instantiate()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_pane.add_child(panel)
	_embedded_panel = panel
	_embedded_panel_type = building_type

	if panel.has_method("bind"):
		panel.bind(_context)
	_mark_embed_session_forwarded(panel)
	if building_type == "shipyard" and panel.has_method("configure_embedded"):
		panel.configure_embedded(true)
	if panel.has_method("configure"):
		panel.configure(building)
	if panel.has_method("refresh"):
		panel.refresh()


func _clear_embed_panel() -> void:
	_embedded_panel = null
	_embedded_panel_type = ""
	for child in _content_pane.get_children():
		child.queue_free()


func _pop_stacked_shipyard_if_needed() -> void:
	if _context == null or _context.stack == null:
		return
	if _context.stack.get_depth() <= 1:
		return
	var top := _context.stack.get_top_screen()
	if top == null or top == self:
		return
	if top is ShipyardRefitScreen:
		var popped := _context.stack.pop_screen()
		if popped != null:
			popped.queue_free()


func _show_placeholder_content(building: Dictionary) -> void:
	_clear_embed_panel()

	if building.is_empty():
		return

	var name := str(building.get("name", "This location"))
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = "%s - No services at this location yet." % name
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_content_pane.add_child(label)


func _update_portrait(portrait_path: String) -> void:
	if _portrait == null:
		return
	if portrait_path.is_empty() or not ResourceLoader.exists(portrait_path):
		_portrait.texture = null
		_portrait.visible = false
		return
	var texture := load(portrait_path) as Texture2D
	_portrait.texture = texture
	_portrait.visible = texture != null


func _on_career_pressed() -> void:
	if _context.on_career_requested.is_valid():
		_context.on_career_requested.call()


func _on_leaderboard_pressed() -> void:
	if _context.on_leaderboard_requested.is_valid():
		_context.on_leaderboard_requested.call()


func _on_save_pressed() -> void:
	if _context.on_save_requested.is_valid():
		_context.on_save_requested.call()


func _on_pilot_menu_button_pressed() -> void:
	var button_rect := _pilot_menu_button.get_global_rect()
	_pilot_menu.position = Vector2i(
		int(button_rect.position.x),
		int(button_rect.position.y + button_rect.size.y)
	)
	_pilot_menu.popup()


func _on_pilot_menu_id_pressed(id: int) -> void:
	match id:
		PilotMenuId.CAREER:
			_on_career_pressed()
		PilotMenuId.LEADERBOARD:
			_on_leaderboard_pressed()
		PilotMenuId.SAVE:
			_on_save_pressed()
		PilotMenuId.QUIT:
			_confirm_quit_dialog.popup_centered()


func _on_quit_confirmed() -> void:
	if _context != null and _context.on_quit_to_menu_requested.is_valid():
		_context.on_quit_to_menu_requested.call()


func _select_building_by_id(target_id: String) -> void:
	UiPatterns.select_item_by_id(
		_building_item_list,
		_building_ids,
		target_id,
		func() -> void: _suppress_building_select = true,
		func() -> void: _suppress_building_select = false
	)


func _mark_embed_session_forwarded(panel: Control) -> void:
	if panel is GameScreen:
		(panel as GameScreen).set_session_forwarded(true)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		if handle_back():
			get_viewport().set_input_as_handled()

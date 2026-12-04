extends Node2D

const ParamsScript := preload("res://scripts/presentation/starfield_params.gd")
const ProjectionScript := preload("res://scripts/presentation/starfield_projection.gd")
const TuningPanelScript := preload("res://scripts/dev/starfield_tuning_panel.gd")
const LegacyScript := preload("res://scripts/dev/legacy_tiled_starfield.gd")

const ZOOM_MIN := 0.15
const ZOOM_MAX := 4.0
const ZOOM_WHEEL_FACTOR := 1.12
const FLIGHT_ZOOM := 0.72
const FLY_SPEED := 420.0
const BOOST_MULT := 4.0
const JUMP_DISTANCE := 1000000.0

@onready var _starfield: Node = $Starfield
@onready var _world: Node2D = $World
@onready var _camera: Camera2D = $Camera2D
@onready var _overlay_layer: CanvasLayer = $Overlay

var _legacy: Node2D
var _panel # StarfieldTuningPanel
var _overlay_root: Control
var _status_label: Label
var _system_option: OptionButton
var _seed_spin: SpinBox
var _cruise_speed_spin: SpinBox
var _cruise_heading_spin: SpinBox
var _fps_label: Label
var _layer_checks: Dictionary = {}

var _catalog: Catalog
var _system_names: Array[String] = []
var _active_preset: StringName = ParamsScript.DEFAULT_PRESET
var _panning: bool = false
var _last_pointer: Vector2 = Vector2.ZERO
var _blink_legacy: bool = false
var _panel_visible: bool = true
var _flying: bool = false
var _cruising: bool = false
var _cruise_sweep: bool = false
var _ship_vel: Vector2 = Vector2.ZERO
var _world_dots: Array[Node2D] = []
var _ship_marker: Node2D
var _capture_mode: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_catalog = Catalog.load_default()
	_collect_systems()
	if _starfield.has_method("bind_camera"):
		_starfield.bind_camera(_camera)
	_camera.make_current()
	_camera.ignore_rotation = true
	_camera.zoom = Vector2.ONE * FLIGHT_ZOOM
	_camera.position = Vector2.ZERO

	_build_world_context()
	_build_legacy()
	_build_overlay()
	_apply_preset(_active_preset)
	if _system_names.size() > 0:
		_set_sky_key(_system_names[0])
	set_process(true)


func smoke_ready() -> bool:
	if _starfield == null:
		return false
	if _starfield.has_method("apply_preset"):
		_starfield.apply_preset(ParamsScript.PRESET_RICH)
	return true


func _collect_systems() -> void:
	var seen: Dictionary = {}
	_system_names.clear()
	for sector_variant in _catalog.list_sectors():
		if typeof(sector_variant) != TYPE_DICTIONARY:
			continue
		var sector: Dictionary = sector_variant
		var system := str(sector.get("star_system", "")).strip_edges()
		if system.is_empty() or seen.has(system):
			continue
		seen[system] = true
		_system_names.append(system)
	_system_names.sort()
	if not seen.has("default"):
		_system_names.insert(0, "default")
	if not seen.has("deep_space"):
		_system_names.append("deep_space")


func _build_world_context() -> void:
	_ship_marker = Node2D.new()
	_ship_marker.name = "ShipMarker"
	_world.add_child(_ship_marker)
	var ship_poly := Polygon2D.new()
	ship_poly.polygon = PackedVector2Array([
		Vector2(0, -14), Vector2(10, 12), Vector2(0, 6), Vector2(-10, 12)
	])
	ship_poly.color = Color(0.85, 0.9, 1.0, 0.9)
	_ship_marker.add_child(ship_poly)

	for i in range(-4, 5):
		for j in range(-3, 4):
			if i == 0 and j == 0:
				continue
			var dot := Node2D.new()
			dot.position = Vector2(float(i) * 420.0, float(j) * 420.0)
			var spr := Polygon2D.new()
			spr.polygon = PackedVector2Array([
				Vector2(-3, -3), Vector2(3, -3), Vector2(3, 3), Vector2(-3, 3)
			])
			spr.color = Color(0.3, 0.7, 0.9, 0.55)
			dot.add_child(spr)
			_world.add_child(dot)
			_world_dots.append(dot)


func _build_legacy() -> void:
	_legacy = LegacyScript.new()
	_legacy.name = "LegacyTiledStarfield"
	_legacy.visible = false
	_legacy.z_index = -250
	add_child(_legacy)
	if _legacy.has_method("bind_camera"):
		_legacy.bind_camera(_camera)


func _build_overlay() -> void:
	_overlay_root = Control.new()
	_overlay_root.name = "Root"
	_overlay_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_overlay_root)

	_panel = TuningPanelScript.new()
	_panel.name = "TuningPanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_panel.offset_left = 8.0
	_panel.offset_top = 8.0
	_panel.offset_right = 380.0
	_panel.offset_bottom = 860.0
	_overlay_root.add_child(_panel)
	_panel.params_changed.connect(_on_params_changed)
	_panel.preset_selected.connect(_on_preset_selected)
	_panel.save_pressed.connect(_on_save)
	_panel.save_as_pressed.connect(_on_save_as)
	_panel.revert_pressed.connect(func() -> void: _apply_preset(_active_preset))
	_panel.copy_json_pressed.connect(_on_copy_json)
	_panel.set_default_pressed.connect(_on_set_default)

	var side := PanelContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	side.offset_left = -360.0
	side.offset_top = 8.0
	side.offset_right = -8.0
	side.offset_bottom = 520.0
	side.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay_root.add_child(side)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	side.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var flight_title := Label.new()
	flight_title.text = "Flight / view"
	vbox.add_child(flight_title)

	_system_option = OptionButton.new()
	_system_option.focus_mode = Control.FOCUS_NONE
	for name in _system_names:
		_system_option.add_item(name)
	_system_option.item_selected.connect(_on_system_selected)
	vbox.add_child(_system_option)

	_seed_spin = _labeled_spin(vbox, "Seed", 1.0, 2147483646.0, 1.0, 1.0)
	_seed_spin.value_changed.connect(_on_seed_changed)

	var fly_row := HBoxContainer.new()
	vbox.add_child(fly_row)
	_add_btn(fly_row, "Flight zoom", func() -> void: _camera.zoom = Vector2.ONE * FLIGHT_ZOOM)
	_add_btn(fly_row, "Origin", func() -> void: _camera.position = Vector2.ZERO)
	var jump_row := HBoxContainer.new()
	vbox.add_child(jump_row)
	_add_btn(jump_row, "Jump +X", func() -> void: _camera.position.x += JUMP_DISTANCE)
	_add_btn(jump_row, "Jump −X", func() -> void: _camera.position.x -= JUMP_DISTANCE)

	_cruise_speed_spin = _labeled_spin(vbox, "Cruise speed", 0.0, 2000.0, 350.0, 10.0)
	_cruise_heading_spin = _labeled_spin(vbox, "Cruise heading °", 0.0, 360.0, 0.0, 1.0)
	var cruise_row := HBoxContainer.new()
	vbox.add_child(cruise_row)
	_add_btn(cruise_row, "Cruise", func() -> void: _cruising = not _cruising)
	_add_btn(cruise_row, "Sweep", func() -> void: _cruise_sweep = not _cruise_sweep)

	var mode_row := HBoxContainer.new()
	vbox.add_child(mode_row)
	_add_btn(mode_row, "Unspace", _toggle_unspace)
	_add_btn(mode_row, "Blink B", func() -> void: _set_blink(not _blink_legacy))

	var layers_title := Label.new()
	layers_title.text = "Layers"
	vbox.add_child(layers_title)
	for layer_name in ["haze", "faint", "mid", "bright", "highlight", "band"]:
		var check := CheckButton.new()
		check.text = layer_name
		check.button_pressed = true
		check.focus_mode = Control.FOCUS_NONE
		var layer_id := String(layer_name)
		check.toggled.connect(
			func(on: bool) -> void:
				if _starfield.has_method("set_layer_enabled"):
					_starfield.set_layer_enabled(layer_id, on)
		)
		vbox.add_child(check)
		_layer_checks[layer_name] = check

	var grid_check := CheckButton.new()
	grid_check.text = "Debug grid"
	grid_check.focus_mode = Control.FOCUS_NONE
	grid_check.toggled.connect(
		func(on: bool) -> void:
			if _starfield.has_method("set_debug_grid"):
				_starfield.set_debug_grid(on)
	)
	vbox.add_child(grid_check)

	_fps_label = Label.new()
	vbox.add_child(_fps_label)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)

	var vsync_btn := Button.new()
	vsync_btn.text = "Toggle VSync"
	vsync_btn.focus_mode = Control.FOCUS_NONE
	vsync_btn.pressed.connect(_toggle_vsync)
	vbox.add_child(vsync_btn)


func _labeled_spin(
	parent: Control,
	label_text: String,
	min_v: float,
	max_v: float,
	default_v: float,
	step: float
) -> SpinBox:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 110.0
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step
	spin.value = default_v
	spin.focus_mode = Control.FOCUS_CLICK
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spin)
	parent.add_child(row)
	return spin


func _add_btn(parent: Control, text: String, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(cb)
	parent.add_child(btn)


func _apply_preset(preset_id: StringName) -> void:
	_active_preset = preset_id
	if _starfield.has_method("apply_preset"):
		_starfield.apply_preset(preset_id)
	var params: Dictionary = {}
	if _starfield.has_method("get_params"):
		params = _starfield.get_params()
	_panel.bind_params(params)
	_panel.set_preset_selection(preset_id, false)
	_refresh_status()


func _on_params_changed(params: Dictionary) -> void:
	if _starfield.has_method("set_params"):
		_starfield.set_params(params)
	_active_preset = &"custom"
	_panel.set_preset_selection(&"custom", true)
	_refresh_status()


func _on_preset_selected(preset_id: StringName) -> void:
	_apply_preset(preset_id)


func _on_system_selected(index: int) -> void:
	if index < 0 or index >= _system_names.size():
		return
	_set_sky_key(_system_names[index])


func _set_sky_key(key: String) -> void:
	if _starfield.has_method("set_sky_key"):
		_starfield.set_sky_key(key)
	if _starfield.has_method("get_field_seed") and _seed_spin != null:
		_seed_spin.set_value_no_signal(_starfield.get_field_seed())
	_refresh_status()


func _on_seed_changed(value: float) -> void:
	if _starfield.has_method("set_field_seed"):
		_starfield.set_field_seed(value)
	_refresh_status()


func _toggle_unspace() -> void:
	var active := false
	if _starfield.has_method("is_unspace_mode"):
		active = not _starfield.is_unspace_mode()
	if _starfield.has_method("set_unspace_mode"):
		_starfield.set_unspace_mode(active)
	if _legacy != null and _legacy.has_method("set_unspace_mode"):
		_legacy.set_unspace_mode(active)
	_refresh_status()


func _set_blink(legacy: bool) -> void:
	_blink_legacy = legacy
	if _starfield is CanvasLayer:
		(_starfield as CanvasLayer).visible = not legacy
	elif _starfield != null:
		_starfield.visible = not legacy
	if _legacy != null:
		_legacy.visible = legacy
	_refresh_status()


func _on_save() -> void:
	_write_preset(String(_active_preset) if _active_preset != &"custom" else "rich", false)


func _on_save_as() -> void:
	_write_preset("custom_%d" % Time.get_ticks_msec(), true)


func _write_preset(name: String, add_new: bool) -> void:
	var loaded := ParamsScript.load_presets_file()
	var presets: Dictionary = loaded.get("presets", {})
	var params: Dictionary = {}
	if _starfield.has_method("get_params"):
		params = _starfield.get_params()
	presets[name] = params
	var default_id := str(loaded.get("default", "rich"))
	var err := ParamsScript.save_presets_file(presets, default_id)
	if err == OK:
		_status_label.text = "Saved preset '%s'" % name
		if add_new:
			_active_preset = StringName(name)
	else:
		_status_label.text = "Save failed (%s)" % error_string(err)


func _on_set_default() -> void:
	var loaded := ParamsScript.load_presets_file()
	var presets: Dictionary = loaded.get("presets", {})
	var name := String(_active_preset)
	if name == "custom" or not presets.has(name):
		_status_label.text = "Select a named preset before Set default"
		return
	var err := ParamsScript.save_presets_file(presets, name)
	_status_label.text = (
		"Default preset → %s" % name if err == OK else "Set default failed"
	)


func _on_copy_json() -> void:
	var params: Dictionary = {}
	if _starfield.has_method("get_params"):
		params = _starfield.get_params()
	DisplayServer.clipboard_set(JSON.stringify(params, "\t"))
	_status_label.text = "Copied params JSON to clipboard"


func _toggle_vsync() -> void:
	var current := DisplayServer.window_get_vsync_mode()
	if current == DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		_status_label.text = "VSync on"
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		_status_label.text = "VSync off"


func _refresh_status() -> void:
	if _status_label == null:
		return
	var key := ""
	if _starfield.has_method("get_sky_key"):
		key = _starfield.get_sky_key()
	var seed_v := 0.0
	if _starfield.has_method("get_field_seed"):
		seed_v = _starfield.get_field_seed()
	var params: Dictionary = {}
	if _starfield.has_method("get_params"):
		params = _starfield.get_params()
	var counts: PackedStringArray = PackedStringArray()
	for prefix in ParamsScript.layer_prefixes():
		var n := ParamsScript.expected_stars_on_screen(params, prefix)
		var occ := ParamsScript.occupancy_for_layer(
			float(params.get("%s_per_screen" % prefix, 0.0)),
			float(params.get("%s_cell_world" % prefix, 1.0))
		)
		counts.append("%s≈%.0f (occ %.0f%%)" % [prefix, n, occ * 100.0])
	var mode := "legacy tiles" if _blink_legacy else "procedural"
	_status_label.text = (
		"%s · sky=%s · seed=%.0f · cam=(%.0f, %.0f) · zoom=%.2f\n%s"
		% [mode, key, seed_v, _camera.position.x, _camera.position.y, _camera.zoom.x, " · ".join(counts)]
	)


func _process(delta: float) -> void:
	_fps_label.text = "FPS %.0f · frame %.2f ms" % [
		Engine.get_frames_per_second(),
		delta * 1000.0,
	]
	_handle_fly(delta)
	_handle_cruise(delta)
	_ship_marker.global_position = _camera.get_screen_center_position()


func _handle_fly(delta: float) -> void:
	var input_vec := Vector2(
		Input.get_axis("rotate_left", "rotate_right"),
		Input.get_axis("thrust", "reverse")
	)
	if input_vec.length_squared() < 0.01:
		_flying = false
		return
	_flying = true
	_cruising = false
	input_vec = input_vec.normalized()
	var speed := FLY_SPEED
	if Input.is_action_pressed("boost"):
		speed *= BOOST_MULT
	_camera.position += input_vec * speed * delta


func _handle_cruise(delta: float) -> void:
	if not _cruising or _flying:
		return
	if _cruise_sweep:
		_cruise_heading_spin.value = fmod(_cruise_heading_spin.value + delta * 25.0, 360.0)
	var heading := deg_to_rad(float(_cruise_heading_spin.value))
	var speed := float(_cruise_speed_spin.value)
	_camera.position += Vector2.from_angle(heading) * speed * delta


func _unhandled_input(event: InputEvent) -> void:
	if _pointer_over_overlay() and not (event is InputEventKey):
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			match key.keycode:
				KEY_H:
					_panel_visible = not _panel_visible
					_panel.visible = _panel_visible
					get_viewport().set_input_as_handled()
				KEY_B:
					_set_blink(not _blink_legacy)
					get_viewport().set_input_as_handled()
				KEY_F12:
					_save_screenshot()
					get_viewport().set_input_as_handled()
				KEY_F:
					_camera.position = Vector2.ZERO
					_camera.zoom = Vector2.ONE * FLIGHT_ZOOM
					get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_panning = mb.pressed
			_last_pointer = mb.position
		elif mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom_at(mb.position, 1.0 / ZOOM_WHEEL_FACTOR)
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_at(mb.position, ZOOM_WHEEL_FACTOR)
				get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _panning:
		var motion := event as InputEventMouseMotion
		var delta_pos := motion.position - _last_pointer
		_last_pointer = motion.position
		_camera.position += -delta_pos / _camera.zoom.x
		get_viewport().set_input_as_handled()


func _pointer_over_overlay() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	if hovered == null:
		return false
	return hovered == _overlay_root or _overlay_root.is_ancestor_of(hovered)


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var old_zoom := _camera.zoom.x
	var new_zoom := clampf(old_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(old_zoom, new_zoom):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var zoom_ratio := old_zoom / new_zoom
	var offset := (screen_pos - viewport_size * 0.5) / old_zoom
	_camera.position += offset * (1.0 - zoom_ratio)
	_camera.zoom = Vector2.ONE * new_zoom
	if _starfield.has_method("set_sky_zoom"):
		# Keep sky sampling density tied to camera zoom relative to flight.
		_starfield.set_sky_zoom(new_zoom / FLIGHT_ZOOM)


func _save_screenshot() -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_status_label.text = "Screenshot failed"
		return
	var path := "user://starfield_shot_%d.png" % Time.get_ticks_msec()
	var err := img.save_png(path)
	_status_label.text = (
		"Saved %s" % path if err == OK else "Screenshot failed (%s)" % error_string(err)
	)

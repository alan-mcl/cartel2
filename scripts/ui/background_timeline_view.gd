extends Control

## Full-viewport scrolling year rail for the main-menu backstory.

signal finished

const WASH_WIDTH_FRACTION := 0.78
const COLUMN_PAD_X := 28.0
const YEAR_COLUMN_WIDTH := 120.0
const RAIL_X := 40.0
const TICK_LENGTH := 14.0
const YEAR_GAP := 10.0
const TEXT_GAP := 24.0
const SCROLL_SPEED_PX := 15.0
const WASH_ALPHA := 0.78
const ENTRY_GAP := 8.0
## Floor for year-curve scale so shorter wrapped blocks cannot collapse Δyear gaps.
const MIN_PIXELS_PER_UNIT := 3.0

var _timeline: BackgroundTimeline
var _column: Control
var _wash: ColorRect
var _input_armed := false
var _closing := false
var _pixels_per_unit := 1.0
var _content_height := 0.0
var _rail_height := 0.0
var _entry_offsets: PackedFloat32Array = PackedFloat32Array()
var _entry_heights: Array = []
var _border_color := Color("#33404A")
var _accent_color := Color("#C9A227")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true

	_wash = ColorRect.new()
	_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wash)

	_column = Control.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)


func open(timeline: BackgroundTimeline = null) -> void:
	_closing = false
	_input_armed = false
	_timeline = timeline if timeline != null else BackgroundTimeline.load_default()
	_refresh_theme_colors()
	_rebuild()
	visible = true
	set_process(true)
	set_process_unhandled_input(true)
	# Defer arming so the Backstory button press does not dismiss immediately.
	call_deferred("_arm_input")


func _arm_input() -> void:
	if visible and not _closing:
		_input_armed = true


func close() -> void:
	if _closing:
		return
	_closing = true
	_input_armed = false
	set_process(false)
	set_process_unhandled_input(false)
	visible = false
	_clear_column()
	finished.emit()


func _refresh_theme_colors() -> void:
	var surface := get_theme_color(&"surface", &"Cartel")
	surface.a = WASH_ALPHA
	_wash.color = surface
	_border_color = get_theme_color(&"border", &"Cartel")
	_accent_color = get_theme_color(&"accent", &"Cartel")


func _clear_column() -> void:
	for child in _column.get_children():
		child.queue_free()
	_entry_offsets = PackedFloat32Array()
	_entry_heights.clear()
	_content_height = 0.0
	_rail_height = 0.0


func _viewport_size() -> Vector2:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector2(1920.0, 1080.0)
	return viewport_size


func _layout_wash(viewport_size: Vector2) -> float:
	var wash_width := viewport_size.x * WASH_WIDTH_FRACTION
	var wash_x := (viewport_size.x - wash_width) * 0.5
	_wash.position = Vector2(wash_x, 0.0)
	_wash.size = Vector2(wash_width, viewport_size.y)
	return wash_width


func _rebuild() -> void:
	_clear_column()
	if _timeline == null:
		return

	var viewport_size := _viewport_size()
	var wash_width := _layout_wash(viewport_size)
	var column_width := maxf(320.0, wash_width - COLUMN_PAD_X * 2.0)

	var year_x := RAIL_X + TICK_LENGTH + YEAR_GAP
	var body_x := year_x + YEAR_COLUMN_WIDTH + TEXT_GAP
	var text_width := maxf(120.0, column_width - body_x)
	_entry_heights.clear()
	var labels: Array = []
	for row_variant in _timeline.entries:
		var row: Dictionary = row_variant
		var year_label := Label.new()
		year_label.theme_type_variation = &"Numeric"
		year_label.text = "%d GST" % int(row.get("year", 0))
		year_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		year_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		year_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		year_label.custom_minimum_size = Vector2(YEAR_COLUMN_WIDTH, 0.0)

		var body := Label.new()
		body.text = str(row.get("text", ""))
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.custom_minimum_size = Vector2(text_width, 0.0)

		_column.add_child(year_label)
		_column.add_child(body)
		# Force size calculation for wrapped body text.
		body.reset_size()
		year_label.reset_size()
		var block_h := maxf(year_label.get_minimum_size().y, body.get_minimum_size().y) + ENTRY_GAP
		_entry_heights.append(block_h)
		labels.append({"year": year_label, "body": body})

	var laid := _timeline.layout(_entry_heights, MIN_PIXELS_PER_UNIT)
	_pixels_per_unit = float(laid.get("pixels_per_unit", MIN_PIXELS_PER_UNIT))
	_entry_offsets = laid.get("offsets", PackedFloat32Array())
	_rail_height = _timeline.rail_height(_pixels_per_unit)

	var last_height := 0.0
	if not _entry_heights.is_empty():
		last_height = float(_entry_heights[_entry_heights.size() - 1])
	_content_height = _rail_height + last_height

	var column_x := (viewport_size.x - column_width) * 0.5
	_column.position = Vector2(column_x, viewport_size.y)
	_column.size = Vector2(column_width, maxf(_content_height, 1.0))

	for i in range(labels.size()):
		var pair: Dictionary = labels[i]
		var tick_y := float(_entry_offsets[i]) if i < _entry_offsets.size() else 0.0
		var year_label: Label = pair["year"]
		var body: Label = pair["body"]
		var year_h := year_label.get_minimum_size().y
		var year_top := tick_y - year_h * 0.5
		year_label.position = Vector2(year_x, year_top)
		year_label.size = Vector2(YEAR_COLUMN_WIDTH, year_h)
		body.position = Vector2(body_x, year_top)
		body.size = Vector2(text_width, body.get_minimum_size().y)

	queue_redraw()


func _process(delta: float) -> void:
	if not visible or _closing or _column == null:
		return
	_column.position.y -= SCROLL_SPEED_PX * delta
	queue_redraw()
	if _column.position.y + _content_height <= 0.0:
		close()


func _draw() -> void:
	if not visible or _timeline == null or _column == null:
		return
	var rail_top := _column.position.y
	var rail_bottom := rail_top + _rail_height
	var rail_x := _column.position.x + RAIL_X
	var line_color := _border_color
	draw_line(Vector2(rail_x, rail_top), Vector2(rail_x, rail_bottom), line_color, 2.0)
	for i in range(_entry_offsets.size()):
		var y := rail_top + float(_entry_offsets[i])
		draw_line(
			Vector2(rail_x, y),
			Vector2(rail_x + TICK_LENGTH, y),
			_accent_color,
			2.0
		)


func _gui_input(event: InputEvent) -> void:
	if not visible or _closing or not _input_armed:
		return
	if event is InputEventMouseButton and event.is_pressed():
		accept_event()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _closing or not _input_armed:
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		get_viewport().set_input_as_handled()
		close()
		return
	if event is InputEventMouseButton and event.is_pressed():
		get_viewport().set_input_as_handled()
		close()

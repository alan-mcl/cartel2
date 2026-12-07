extends CanvasLayer

signal dismissed

const CARD_WIDTH := 420.0
const CARD_MARGIN := 24.0
const SPOTLIGHT_PAD := 8.0
## When an anchor is this large, keep the spotlight but centre the card so it
## does not sit in a huge empty hole (e.g. habitat content pane).
const BESIDE_MAX_VIEWPORT_FRACTION := 0.28

@onready var _backdrop: Control = $Backdrop
@onready var _center: CenterContainer = $Center
@onready var _card: PanelContainer = $Center/Card
@onready var _meta: Label = $Center/Card/Margin/VBox/Meta
@onready var _title: Label = $Center/Card/Margin/VBox/Title
@onready var _body: Label = $Center/Card/Margin/VBox/Body
@onready var _button: Button = $Center/Card/Margin/VBox/Button

var _anchor_id: String = ""
var _anchor_rect := Rect2()
var _has_anchor := false
var _place_beside := false
var _place_gen: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	visible = false
	if _backdrop != null:
		_backdrop.draw.connect(_on_backdrop_draw)
		_backdrop.gui_input.connect(_on_backdrop_gui_input)
	if _button != null:
		_button.pressed.connect(_on_button_pressed)


func open(tip: Dictionary, index: int, total: int, anchor_rect: Rect2 = Rect2()) -> void:
	_anchor_id = str(tip.get("anchor", "")).strip_edges()
	_anchor_rect = anchor_rect
	_refresh_anchor_state()
	_meta.text = "Tip %d of %d" % [maxi(index, 1), maxi(total, 1)]
	_title.text = str(tip.get("title", "Tip"))
	_body.custom_minimum_size = Vector2(CARD_WIDTH - 32.0, 0.0)
	_body.text = TutorialText.resolve(
		str(tip.get("text", "")),
		Callable(TutorialText, "key_label_for_action")
	)
	_button.text = "Got it" if total <= 1 or index >= total else "Next"
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0.0)
	visible = true
	_apply_card_mode()
	_place_gen += 1
	var gen := _place_gen
	## Layout needs a frame after text/width changes; also re-sample anchors.
	call_deferred("_finish_open", gen)


func close() -> void:
	_place_gen += 1
	visible = false
	_has_anchor = false
	_place_beside = false
	_anchor_id = ""
	_anchor_rect = Rect2()
	_restore_card_to_center()


func _finish_open(gen: int) -> void:
	if gen != _place_gen or not visible:
		return
	if not _anchor_id.is_empty():
		var live := TutorialAnchors.get_rect(_anchor_id)
		if live.size.x > 1.0 and live.size.y > 1.0:
			_anchor_rect = live
	_refresh_anchor_state()
	_apply_card_mode()
	if _backdrop != null:
		_backdrop.queue_redraw()
	if _button != null:
		_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if (
		event.is_action_pressed("ui_accept")
		or event.is_action_pressed("ui_cancel")
		or event.is_action_pressed("pause")
	):
		_advance()
		get_viewport().set_input_as_handled()


func _on_button_pressed() -> void:
	AudioService.play_ui("click")
	_advance()


func _advance() -> void:
	dismissed.emit()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		## Clicks on the dimmed area do not dismiss; only the button / keys do.
		get_viewport().set_input_as_handled()


func _refresh_anchor_state() -> void:
	_has_anchor = _anchor_rect.size.x > 1.0 and _anchor_rect.size.y > 1.0
	_place_beside = _has_anchor and _anchor_fits_beside(_anchor_rect)


func _anchor_fits_beside(anchor_rect: Rect2) -> bool:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return false
	var area_fraction := (anchor_rect.size.x * anchor_rect.size.y) / (viewport_size.x * viewport_size.y)
	if area_fraction > BESIDE_MAX_VIEWPORT_FRACTION:
		return false
	if anchor_rect.size.x > viewport_size.x * 0.5 or anchor_rect.size.y > viewport_size.y * 0.6:
		return false
	## Need horizontal room for the card on at least one side.
	var room_right := viewport_size.x - (anchor_rect.position.x + anchor_rect.size.x) - CARD_MARGIN
	var room_left := anchor_rect.position.x - CARD_MARGIN
	return maxf(room_left, room_right) >= CARD_WIDTH


func _apply_card_mode() -> void:
	if _card == null or _center == null:
		return
	if _place_beside:
		_place_card_beside_anchor()
	else:
		_restore_card_to_center()


func _restore_card_to_center() -> void:
	if _card == null or _center == null:
		return
	if _card.get_parent() != _center:
		if _card.get_parent() != null:
			_card.get_parent().remove_child(_card)
		_center.add_child(_card)
	_center.visible = true
	_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_card.position = Vector2.ZERO
	_card.size = Vector2.ZERO
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0.0)
	_card.reset_size()


func _place_card_beside_anchor() -> void:
	if _card == null or _center == null:
		return
	_center.visible = false
	if _card.get_parent() != self:
		if _card.get_parent() != null:
			_card.get_parent().remove_child(_card)
		add_child(_card)
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0.0)
	_card.reset_size()
	var card_size := _card.get_combined_minimum_size()
	card_size.x = maxf(card_size.x, CARD_WIDTH)
	card_size.y = maxf(card_size.y, 120.0)
	var viewport_size := get_viewport().get_visible_rect().size
	_card.position = _anchor_card_position(viewport_size, card_size)
	_card.size = card_size


func _anchor_card_position(viewport_size: Vector2, card_size: Vector2) -> Vector2:
	var prefer_right := (
		_anchor_rect.position.x + _anchor_rect.size.x + CARD_MARGIN + card_size.x
		<= viewport_size.x
	)
	var x: float
	if prefer_right:
		x = _anchor_rect.position.x + _anchor_rect.size.x + CARD_MARGIN
	else:
		x = _anchor_rect.position.x - CARD_MARGIN - card_size.x
	x = clampf(x, CARD_MARGIN, maxf(CARD_MARGIN, viewport_size.x - card_size.x - CARD_MARGIN))
	var y := _anchor_rect.position.y
	y = clampf(y, CARD_MARGIN, maxf(CARD_MARGIN, viewport_size.y - card_size.y - CARD_MARGIN))
	return Vector2(x, y)


func _on_backdrop_draw() -> void:
	if _backdrop == null:
		return
	var size := _backdrop.size
	var dim := Color(0.054902, 0.070588, 0.086275, 0.72)
	if not _has_anchor:
		_backdrop.draw_rect(Rect2(Vector2.ZERO, size), dim)
		return
	var hole := _anchor_rect.grow(SPOTLIGHT_PAD)
	hole.position -= _backdrop.global_position
	## Four rectangles around the hole.
	_backdrop.draw_rect(Rect2(0, 0, size.x, maxf(0.0, hole.position.y)), dim)
	_backdrop.draw_rect(
		Rect2(0, hole.position.y + hole.size.y, size.x, maxf(0.0, size.y - hole.position.y - hole.size.y)),
		dim
	)
	_backdrop.draw_rect(
		Rect2(0, hole.position.y, maxf(0.0, hole.position.x), hole.size.y),
		dim
	)
	_backdrop.draw_rect(
		Rect2(
			hole.position.x + hole.size.x,
			hole.position.y,
			maxf(0.0, size.x - hole.position.x - hole.size.x),
			hole.size.y
		),
		dim
	)
	var outline := Color(0.85, 0.78, 0.45, 0.95)
	_backdrop.draw_rect(hole, outline, false, 2.0)

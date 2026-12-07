extends Control

## Dev harness: page through every tutorial tip for copy proofreading.

@onready var _list: ItemList = $Root/HBox/Left/TipList
@onready var _meta: Label = $Root/HBox/Right/Meta
@onready var _host: Control = $Root/HBox/Right/CardHost
@onready var _prev: Button = $Root/HBox/Right/Buttons/PrevButton
@onready var _next: Button = $Root/HBox/Right/Buttons/NextButton
@onready var _reload: Button = $Root/HBox/Right/Buttons/ReloadButton

var _tips: Array = []
var _index: int = 0
var _overlay: CanvasLayer


func _ready() -> void:
	_prev.pressed.connect(_on_prev)
	_next.pressed.connect(_on_next)
	_reload.pressed.connect(_on_reload)
	_list.item_selected.connect(_on_list_selected)
	_overlay = preload("res://scenes/ui/tutorial_overlay.tscn").instantiate()
	add_child(_overlay)
	if _overlay.has_signal("dismissed"):
		_overlay.dismissed.connect(_on_overlay_dismissed)
	_load_tips()
	_show_index(0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_page_up") or (event is InputEventKey and event.pressed and event.keycode == KEY_LEFT):
		_on_prev()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_page_down") or (event is InputEventKey and event.pressed and event.keycode == KEY_RIGHT):
		_on_next()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F5:
		_on_reload()
		get_viewport().set_input_as_handled()


func _load_tips() -> void:
	var catalog := Catalog.load_default()
	_tips = catalog.list_tutorial_tips()
	_list.clear()
	for tip in _tips:
		_list.add_item(str(tip.get("id", "?")))


func _show_index(index: int) -> void:
	if _tips.is_empty():
		_meta.text = "No tips in catalog."
		if _overlay.has_method("close"):
			_overlay.call("close")
		return
	_index = clampi(index, 0, _tips.size() - 1)
	_list.select(_index)
	var tip: Dictionary = _tips[_index]
	var anchor := str(tip.get("anchor", ""))
	_meta.text = "id=%s  anchor=%s  (F5 reload, ←/→ navigate)" % [
		str(tip.get("id", "")),
		anchor if not anchor.is_empty() else "(centred)",
	]
	if _overlay.has_method("open"):
		_overlay.call("open", tip, _index + 1, _tips.size(), Rect2())


func _on_prev() -> void:
	if _tips.is_empty():
		return
	_show_index((_index - 1 + _tips.size()) % _tips.size())


func _on_next() -> void:
	if _tips.is_empty():
		return
	_show_index((_index + 1) % _tips.size())


func _on_reload() -> void:
	_load_tips()
	_show_index(_index)


func _on_list_selected(index: int) -> void:
	_show_index(index)


func _on_overlay_dismissed() -> void:
	_on_next()


func smoke_ready() -> bool:
	return _overlay != null and _overlay.visible and not _tips.is_empty()

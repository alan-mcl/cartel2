class_name StarfieldTuningPanel
extends PanelContainer

## Schema-driven starfield sliders. Emits params_changed when any value moves.

signal params_changed(params: Dictionary)
signal preset_selected(preset_id: StringName)
signal save_pressed
signal save_as_pressed
signal revert_pressed
signal copy_json_pressed
signal set_default_pressed

const ParamsScript := preload("res://scripts/presentation/starfield_params.gd")

var _params: Dictionary = {}
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _preset_option: OptionButton
var _suppress: bool = false
var _custom_index: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func bind_params(params: Dictionary) -> void:
	_params = ParamsScript.merge_with_defaults(params)
	_suppress = true
	for key in _sliders.keys():
		var slider: HSlider = _sliders[key]
		slider.value = float(_params.get(key, 0.0))
		_update_value_label(String(key), slider.value)
	_suppress = false


func get_params() -> Dictionary:
	return _params.duplicate(true)


func set_preset_selection(preset_id: StringName, is_custom: bool = false) -> void:
	if _preset_option == null:
		return
	_suppress = true
	if is_custom:
		_preset_option.select(_custom_index)
	else:
		for i in _preset_option.item_count:
			if StringName(_preset_option.get_item_text(i)) == preset_id:
				_preset_option.select(i)
				break
	_suppress = false


func _build() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	var title := Label.new()
	title.text = "Starfield tuning"
	root.add_child(title)

	var hint := Label.new()
	hint.text = "Sliders do not steal keys · H hide · B blink legacy · F12 shot"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	_preset_option = OptionButton.new()
	_preset_option.focus_mode = Control.FOCUS_NONE
	for id in ParamsScript.list_preset_ids():
		_preset_option.add_item(id)
	_preset_option.add_item("Custom")
	_custom_index = _preset_option.item_count - 1
	_preset_option.item_selected.connect(_on_preset_item)
	root.add_child(_preset_option)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 4)
	root.add_child(btn_row)
	_add_button(btn_row, "Save", func() -> void: save_pressed.emit())
	_add_button(btn_row, "Save as", func() -> void: save_as_pressed.emit())
	_add_button(btn_row, "Revert", func() -> void: revert_pressed.emit())
	var btn_row2 := HBoxContainer.new()
	btn_row2.add_theme_constant_override("separation", 4)
	root.add_child(btn_row2)
	_add_button(btn_row2, "Copy JSON", func() -> void: copy_json_pressed.emit())
	_add_button(btn_row2, "Set default", func() -> void: set_default_pressed.emit())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(340, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	var sch := ParamsScript.schema()
	var by_group: Dictionary = {}
	for key in sch.keys():
		var meta: Dictionary = sch[key]
		var group := str(meta.get("group", "Other"))
		if not by_group.has(group):
			by_group[group] = []
		(by_group[group] as Array).append(String(key))

	for group in ParamsScript.groups_in_order():
		if not by_group.has(group):
			continue
		var fold := _make_fold(group)
		list.add_child(fold)
		var body: VBoxContainer = fold.get_node("Margin/Body")
		var keys: Array = by_group[group]
		keys.sort()
		for key_variant in keys:
			var key := String(key_variant)
			body.add_child(_make_slider_row(key, sch[key]))


func _add_button(parent: Control, text: String, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(cb)
	parent.add_child(btn)


func _make_fold(title_text: String) -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	var toggle := CheckButton.new()
	toggle.text = title_text
	toggle.button_pressed = title_text in ["Global", "Haze", "Faint", "Mid", "Bright", "Highlight"]
	toggle.focus_mode = Control.FOCUS_NONE
	wrap.add_child(toggle)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 8)
	wrap.add_child(margin)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 2)
	margin.add_child(body)
	margin.visible = toggle.button_pressed
	toggle.toggled.connect(func(on: bool) -> void: margin.visible = on)
	return wrap


func _make_slider_row(key: String, meta: Dictionary) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var header := HBoxContainer.new()
	var label := Label.new()
	label.text = str(meta.get("label", key))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.tooltip_text = str(meta.get("tooltip", ""))
	header.add_child(label)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 64.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(value_label)
	row.add_child(header)

	var slider := HSlider.new()
	slider.min_value = float(meta.get("min", 0.0))
	slider.max_value = float(meta.get("max", 1.0))
	slider.step = float(meta.get("step", 0.01))
	slider.value = float(meta.get("default", 0.0))
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.tooltip_text = str(meta.get("tooltip", ""))
	slider.value_changed.connect(func(v: float) -> void: _on_slider(key, v))
	row.add_child(slider)

	_sliders[key] = slider
	_value_labels[key] = value_label
	_update_value_label(key, slider.value)
	return row


func _update_value_label(key: String, value: float) -> void:
	if not _value_labels.has(key):
		return
	var label: Label = _value_labels[key]
	if absf(value) >= 100.0:
		label.text = "%.0f" % value
	elif absf(value) >= 10.0:
		label.text = "%.1f" % value
	else:
		label.text = "%.3f" % value


func _on_slider(key: String, value: float) -> void:
	_update_value_label(key, value)
	if _suppress:
		return
	_params[key] = value
	if _preset_option != null:
		_preset_option.select(_custom_index)
	params_changed.emit(_params.duplicate(true))


func _on_preset_item(index: int) -> void:
	if _suppress:
		return
	if index == _custom_index:
		return
	var id := StringName(_preset_option.get_item_text(index))
	preset_selected.emit(id)

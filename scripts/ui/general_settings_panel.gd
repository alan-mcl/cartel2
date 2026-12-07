extends VBoxContainer
class_name GeneralSettingsPanel

var _enabled_check: CheckButton
var _reset_button: Button
var _hint: Label


func _ready() -> void:
	add_theme_constant_override("separation", 10)

	_enabled_check = CheckButton.new()
	_enabled_check.text = "Tutorial tips"
	_enabled_check.toggled.connect(_on_enabled_toggled)
	add_child(_enabled_check)

	_hint = Label.new()
	_hint.text = "Brief overlays the first time you meet each covered feature."
	_hint.theme_type_variation = &"Muted"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)

	_reset_button = Button.new()
	_reset_button.text = "Reset tips"
	_reset_button.pressed.connect(_on_reset_pressed)
	add_child(_reset_button)

	refresh()


func refresh() -> void:
	_enabled_check.set_pressed_no_signal(TutorialService.is_enabled())
	_reset_button.disabled = TutorialService.seen_count() <= 0


func _on_enabled_toggled(pressed: bool) -> void:
	AudioService.play_ui("click")
	TutorialService.set_enabled(pressed)


func _on_reset_pressed() -> void:
	AudioService.play_ui("click")
	TutorialService.reset_seen()
	refresh()

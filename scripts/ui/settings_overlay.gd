extends CanvasLayer

@onready var _center: CenterContainer = $Center

var _panel: PanelContainer
var _tabs: TabContainer
var _general: GeneralSettingsPanel
var _audio: AudioSettingsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	## Above the game menu so Settings can open over it.
	layer = 7
	visible = false
	_build_panel()


func open() -> void:
	visible = true
	if _general != null:
		_general.refresh()
	if _audio != null:
		_audio.open()
	if _tabs != null:
		_tabs.current_tab = 0


func close() -> void:
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"Surface"
	_panel.custom_minimum_size = Vector2(480, 0)
	_center.add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_panel.add_child(root)

	var title := Label.new()
	title.text = "Settings"
	title.theme_type_variation = &"Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.custom_minimum_size = Vector2(0, 280)
	root.add_child(_tabs)

	_general = GeneralSettingsPanel.new()
	_general.name = "General"
	_tabs.add_child(_general)

	var audio_host := MarginContainer.new()
	audio_host.name = "Audio"
	audio_host.add_theme_constant_override("margin_left", 8)
	audio_host.add_theme_constant_override("margin_top", 8)
	audio_host.add_theme_constant_override("margin_right", 8)
	audio_host.add_theme_constant_override("margin_bottom", 8)
	_tabs.add_child(audio_host)

	_audio = AudioSettingsPanel.new()
	_audio.configure_standalone(false)
	## Strip PanelContainer chrome when nested in a tab.
	_audio.theme_type_variation = &""
	audio_host.add_child(_audio)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.pressed.connect(_on_close_pressed)
	root.add_child(close_btn)


func _on_close_pressed() -> void:
	AudioService.play_ui("click")
	close()

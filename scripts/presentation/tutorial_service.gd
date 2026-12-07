class_name TutorialService
extends RefCounted

## Static entry points for presentation and UI. Bound to TutorialController when the
## main scene is live; otherwise reads and writes SettingsStore directly.

static var _controller: RefCounted = null


static func bind_controller(controller: RefCounted) -> void:
	_controller = controller


static func unbind_controller(controller: RefCounted) -> void:
	if _controller == controller:
		_controller = null


static func notify(trigger: String) -> void:
	if _controller != null and is_instance_valid(_controller) and _controller.has_method("notify"):
		_controller.call("notify", trigger)


static func is_enabled() -> bool:
	if _controller != null and is_instance_valid(_controller) and _controller.has_method("is_enabled"):
		return bool(_controller.call("is_enabled"))
	return _read_enabled()


static func set_enabled(enabled: bool) -> void:
	if _controller != null and is_instance_valid(_controller) and _controller.has_method("set_enabled"):
		_controller.call("set_enabled", enabled)
		return
	_write_enabled(enabled)


static func reset_seen() -> void:
	if _controller != null and is_instance_valid(_controller) and _controller.has_method("reset_seen"):
		_controller.call("reset_seen")
		return
	_write_seen([])


static func seen_count() -> int:
	if _controller != null and is_instance_valid(_controller) and _controller.has_method("seen_count"):
		return int(_controller.call("seen_count"))
	return _read_seen().size()


static func _read_enabled() -> bool:
	var section := SettingsStore.read_section("tutorial")
	if section.is_empty() or not section.has("enabled"):
		return true
	return bool(section.get("enabled", true))


static func _write_enabled(enabled: bool) -> void:
	var section := SettingsStore.read_section("tutorial")
	section["enabled"] = enabled
	if not section.has("seen"):
		section["seen"] = []
	SettingsStore.write_section("tutorial", section)


static func _read_seen() -> Array:
	var section := SettingsStore.read_section("tutorial")
	var seen: Variant = section.get("seen", [])
	if typeof(seen) != TYPE_ARRAY:
		return []
	return seen


static func _write_seen(seen: Array) -> void:
	var section := SettingsStore.read_section("tutorial")
	if not section.has("enabled"):
		section["enabled"] = true
	section["seen"] = seen.duplicate()
	SettingsStore.write_section("tutorial", section)

class_name SettingsStore
extends RefCounted

## Shared user settings file. Sections (audio, tutorial, …) are merged on write so
## one feature cannot wipe another.

const SETTINGS_VERSION := 1
const SETTINGS_DIR := "user://settings/"
const DEFAULT_FILE := "user://settings/settings.json"
const LEGACY_FILE := "user://settings.json"

static var settings_path: String = DEFAULT_FILE


static func ensure_settings_dir() -> void:
	DirAccess.make_dir_recursive_absolute(SETTINGS_DIR)


static func read_all() -> Dictionary:
	ensure_settings_dir()
	var path := _resolve_read_path()
	if path.is_empty() or not FileAccess.file_exists(path):
		return {"version": SETTINGS_VERSION}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("SettingsStore: could not read %s" % path)
		return {"version": SETTINGS_VERSION}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"version": SETTINGS_VERSION}
	var payload: Dictionary = parsed
	if not payload.has("version"):
		payload["version"] = SETTINGS_VERSION
	return payload


static func read_section(name: String) -> Dictionary:
	var section_name := str(name).strip_edges()
	if section_name.is_empty():
		return {}
	var payload := read_all()
	var section: Variant = payload.get(section_name, {})
	if typeof(section) != TYPE_DICTIONARY:
		return {}
	return (section as Dictionary).duplicate(true)


static func write_section(name: String, data: Dictionary) -> bool:
	var section_name := str(name).strip_edges()
	if section_name.is_empty():
		push_error("SettingsStore: section name is empty")
		return false
	ensure_settings_dir()
	var payload := read_all()
	payload["version"] = SETTINGS_VERSION
	payload[section_name] = data.duplicate(true)
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file == null:
		push_error(
			"SettingsStore: could not write %s (%s)"
			% [settings_path, error_string(FileAccess.get_open_error())]
		)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


static func _resolve_read_path() -> String:
	if FileAccess.file_exists(settings_path):
		return settings_path
	## Legacy fallback only when using the default path so tests stay isolated.
	if settings_path == DEFAULT_FILE and FileAccess.file_exists(LEGACY_FILE):
		return LEGACY_FILE
	return settings_path

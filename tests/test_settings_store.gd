class_name TestSettingsStore
extends RefCounted


static func run(runner: TestRunner) -> void:
	_test_section_round_trip(runner)
	_test_sections_preserve_each_other(runner)


static func _writable_settings_path() -> String:
	var project_root := ProjectSettings.globalize_path("res://")
	return project_root.path_join(".test_settings_store_%d.json" % randi())


static func _test_section_round_trip(runner: TestRunner) -> void:
	var prior := SettingsStore.settings_path
	var temp := _writable_settings_path()
	SettingsStore.settings_path = temp

	var empty := SettingsStore.read_section("tutorial")
	runner.check(empty.is_empty(), "settings: missing section is empty")

	var written := {"enabled": true, "seen": ["welcome", "market"]}
	runner.check(SettingsStore.write_section("tutorial", written), "settings: write tutorial")
	var loaded := SettingsStore.read_section("tutorial")
	runner.check_eq(bool(loaded.get("enabled", false)), true, "settings: tutorial enabled round-trip")
	var seen: Array = loaded.get("seen", [])
	runner.check_eq(seen.size(), 2, "settings: tutorial seen count")
	runner.check_eq(str(seen[0]), "welcome", "settings: tutorial seen first id")

	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	SettingsStore.settings_path = prior


static func _test_sections_preserve_each_other(runner: TestRunner) -> void:
	var prior := SettingsStore.settings_path
	var temp := _writable_settings_path()
	SettingsStore.settings_path = temp

	var audio := AudioSettings.default_volumes()
	audio["ui"] = 0.33
	runner.check(AudioSettings.write_volumes(audio), "settings: write audio via AudioSettings")
	runner.check(
		SettingsStore.write_section("tutorial", {"enabled": false, "seen": ["sensors"]}),
		"settings: write tutorial after audio"
	)

	var volumes := AudioSettings.read_volumes()
	runner.check(absf(float(volumes["ui"]) - 0.33) < 0.001, "settings: audio survives tutorial write")

	audio["music"] = 0.12
	runner.check(AudioSettings.write_volumes(audio), "settings: rewrite audio")
	var tutorial := SettingsStore.read_section("tutorial")
	runner.check_eq(bool(tutorial.get("enabled", true)), false, "settings: tutorial survives audio write")
	var seen: Array = tutorial.get("seen", [])
	runner.check_eq(seen.size(), 1, "settings: tutorial seen preserved")
	runner.check_eq(str(seen[0]), "sensors", "settings: tutorial seen id preserved")

	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	SettingsStore.settings_path = prior

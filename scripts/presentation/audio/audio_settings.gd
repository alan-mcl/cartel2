class_name AudioSettings
extends RefCounted

const DEFAULT_VOLUMES := {
	"master": 0.80,
	"music": 0.70,
	"sfx": 0.85,
	"ambience": 0.55,
	"ui": 0.45,
}


static func default_volumes() -> Dictionary:
	return DEFAULT_VOLUMES.duplicate(true)


static func read_volumes() -> Dictionary:
	var volumes := default_volumes()
	var audio := SettingsStore.read_section("audio")
	for key in DEFAULT_VOLUMES.keys():
		if audio.has(key):
			volumes[key] = clampf(float(audio[key]), 0.0, 1.0)
	return volumes


static func write_volumes(volumes: Dictionary) -> bool:
	var audio_section: Dictionary = {}
	for key in DEFAULT_VOLUMES.keys():
		audio_section[key] = clampf(float(volumes.get(key, DEFAULT_VOLUMES[key])), 0.0, 1.0)
	return SettingsStore.write_section("audio", audio_section)


static func linear_to_bus_db(linear: float) -> float:
	if linear <= 0.0:
		return -80.0
	return linear_to_db(linear)


static func bus_db_to_linear(db: float) -> float:
	if db <= -79.0:
		return 0.0
	return db_to_linear(db)

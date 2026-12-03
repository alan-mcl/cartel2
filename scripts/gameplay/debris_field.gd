class_name DebrisField
extends RefCounted

const DEFAULT_FIELD_RADIUS := 8000.0
const DEFAULT_SPEED_MIN := 8.0
const DEFAULT_SPEED_MAX := 32.0
const MIN_SEPARATION := 120.0
const MAX_PLACE_ATTEMPTS := 48


static func field_radius(field_config: Dictionary, play_bounds: float) -> float:
	var configured := float(field_config.get("radius", 0.0))
	if configured > 0.0:
		return configured
	if play_bounds > 0.0:
		return play_bounds
	return DEFAULT_FIELD_RADIUS


static func roll_entities(
	sector_id: String,
	field_config: Dictionary,
	play_bounds: float,
	rng: RandomNumberGenerator
) -> Array:
	if field_config.is_empty():
		return []

	var count := int(field_config.get("count", 0))
	if count <= 0:
		return []

	var field_r := field_radius(field_config, play_bounds)

	var speed_min := float(field_config.get("speed_min", DEFAULT_SPEED_MIN))
	var speed_max := float(field_config.get("speed_max", DEFAULT_SPEED_MAX))
	if speed_max < speed_min:
		speed_max = speed_min

	var prefix := "%s_debris_field" % sector_id
	var placed: Array[Vector2] = []
	var entities: Array = []

	for index in range(count):
		var pos := _pick_position(field_r, placed, rng)
		if not is_finite(pos.x):
			continue
		placed.append(pos)

		var angle := rng.randf() * TAU
		var speed := rng.randf_range(speed_min, speed_max)
		var vel := Vector2.from_angle(angle) * speed
		var rot := rng.randf_range(-PI, PI)
		var scale_jitter := rng.randf_range(0.88, 1.12)
		var scale_y := rng.randf_range(0.85, 1.05)

		entities.append({
			"id": "%s_%d" % [prefix, index + 1],
			"kind": "debris",
			"position": {"x": pos.x, "y": pos.y},
			"rotation": rot,
			"scale": {"x": scale_jitter, "y": scale_y},
			"velocity": {"x": vel.x, "y": vel.y},
			"field_radius": field_r,
		})

	return entities


static func _pick_position(
	field_radius: float,
	placed: Array[Vector2],
	rng: RandomNumberGenerator
) -> Vector2:
	var outer_sq := field_radius * field_radius
	for _attempt in range(MAX_PLACE_ATTEMPTS):
		var candidate := Vector2(
			rng.randf_range(-field_radius, field_radius),
			rng.randf_range(-field_radius, field_radius)
		)
		if candidate.length_squared() > outer_sq:
			continue
		if _separation_ok(candidate, placed):
			return candidate
	return Vector2(NAN, NAN)


static func _separation_ok(candidate: Vector2, placed: Array[Vector2]) -> bool:
	for other in placed:
		if candidate.distance_to(other) < MIN_SEPARATION:
			return false
	return true
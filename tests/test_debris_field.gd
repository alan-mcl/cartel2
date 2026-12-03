class_name TestDebrisField
extends RefCounted

const DebrisRockScript := preload("res://scripts/presentation/debris_rock.gd")


static func run(runner: TestRunner) -> void:
	_test_roll_disc_and_speed(runner)
	_test_roll_count(runner)
	_test_roll_not_only_on_ring(runner)
	_test_authored_rock_no_drift(runner)
	_test_drift_preserves_spawn_offset(runner)


static func _test_roll_disc_and_speed(runner: TestRunner) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42001
	var field_r := 8000.0
	var field := {
		"count": 24,
		"radius": field_r,
		"speed_min": 8.0,
		"speed_max": 32.0,
	}
	var rolled: Array = DebrisField.roll_entities("disc_test", field, field_r, rng)
	runner.check(rolled.size() >= 8, "debris field: rolls a scattered set")

	for entity_variant in rolled:
		if typeof(entity_variant) != TYPE_DICTIONARY:
			continue
		var entity: Dictionary = entity_variant
		var pos: Dictionary = entity.get("position", {})
		var p := Vector2(float(pos.get("x", 0.0)), float(pos.get("y", 0.0)))
		runner.check(
			p.length() <= field_r + 1.0,
			"debris field: rolled position inside disc"
		)
		var vel: Dictionary = entity.get("velocity", {})
		var speed := Vector2(float(vel.get("x", 0.0)), float(vel.get("y", 0.0))).length()
		runner.check(
			speed >= field.speed_min - 0.01 and speed <= field.speed_max + 0.01,
			"debris field: speed within catalog band"
		)
		runner.check(
			is_equal_approx(float(entity.get("field_radius", 0.0)), field_r),
			"debris field: field_radius on entity"
		)


static func _test_roll_not_only_on_ring(runner: TestRunner) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99123
	var field_r := 8000.0
	var rolled: Array = DebrisField.roll_entities(
		"inner_disc_test",
		{"count": 32, "radius": field_r},
		field_r,
		rng
	)
	runner.check(rolled.size() >= 16, "debris field: enough samples for inner disc check")
	var inner_threshold := field_r * 0.5
	var has_inner := false
	for entity_variant in rolled:
		if typeof(entity_variant) != TYPE_DICTIONARY:
			continue
		var pos: Dictionary = (entity_variant as Dictionary).get("position", {})
		var p := Vector2(float(pos.get("x", 0.0)), float(pos.get("y", 0.0)))
		if p.length() < inner_threshold:
			has_inner = true
			break
	runner.check(has_inner, "debris field: at least one rock inside half-radius (not a ring)")


static func _test_roll_count(runner: TestRunner) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var count := 28
	var rolled: Array = DebrisField.roll_entities(
		"count_test",
		{"count": count},
		6000.0,
		rng
	)
	runner.check_eq(rolled.size(), count, "debris field: roll count matches config")
	runner.check(
		is_equal_approx(
			DebrisField.field_radius({"count": count}, 6000.0),
			6000.0
		),
		"debris field: play_bounds default radius"
	)


static func _test_drift_preserves_spawn_offset(runner: TestRunner) -> void:
	var rock := DebrisRockScript.new()
	rock.configure({
		"id": "drift_offset_test",
		"position": {"x": 4200.0, "y": -3100.0},
		"velocity": {"x": 12.0, "y": -5.0},
		"field_radius": 8000.0,
	})
	runner.check(rock.position.length() > 4000.0, "debris rock: configured away from origin")
	rock._physics_process(1.0 / 30.0)
	runner.check(rock.position.length() > 4000.0, "debris rock: physics tick keeps away from origin")


static func _test_authored_rock_no_drift(runner: TestRunner) -> void:
	var rock := DebrisRockScript.new()
	rock.configure({
		"id": "authored_debris",
		"position": {"x": 1200.0, "y": -300.0},
	})
	var start := rock.position
	runner.check(not rock.drift_enabled(), "debris rock: authored rock has no drift")
	runner.check_eq(start, Vector2(1200.0, -300.0), "debris rock: authored position set")
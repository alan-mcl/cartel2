class_name TestWaypointArrows
extends RefCounted


static func run(runner: TestRunner, _tree: SceneTree = null) -> void:
	_test_nudge_no_blockers(runner)
	_test_nudge_clears_blocker(runner)
	_test_nudge_misses_blocker(runner)


static func _test_nudge_no_blockers(runner: TestRunner) -> void:
	var point := Vector2(100.0, 50.0)
	var marker := Rect2(90.0, 40.0, 20.0, 20.0)
	var inward := Vector2(1.0, 1.0)
	var result := WaypointArrows.nudge_inward(point, marker, inward, [], 8.0, 200.0)
	runner.check_eq(result, point, "waypoint arrows: no blockers leaves point unchanged")


static func _test_nudge_clears_blocker(runner: TestRunner) -> void:
	var point := Vector2(36.0, 200.0)
	var marker := Rect2(26.0, 190.0, 20.0, 20.0)
	var blocker := Rect2(20.0, 180.0, 40.0, 60.0)
	var inward := Vector2(1.0, 0.0)
	var result := WaypointArrows.nudge_inward(point, marker, inward, [blocker], 8.0, 400.0)
	runner.check(result.distance_to(point) > 0.01, "waypoint arrows: rim blocker nudges marker inward")
	var offset := result - point
	var shifted := Rect2(marker.position + offset, marker.size)
	runner.check(
		not shifted.intersects(blocker),
		"waypoint arrows: nudged marker no longer intersects blocker"
	)


static func _test_nudge_misses_blocker(runner: TestRunner) -> void:
	var point := Vector2(100.0, 50.0)
	var marker := Rect2(90.0, 40.0, 20.0, 20.0)
	var blocker := Rect2(500.0, 500.0, 10.0, 10.0)
	var inward := Vector2(1.0, 0.0)
	var result := WaypointArrows.nudge_inward(point, marker, inward, [blocker], 8.0, 200.0)
	runner.check_eq(result, point, "waypoint arrows: distant blocker does not move point")
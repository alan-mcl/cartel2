class_name TestStarfield
extends RefCounted

const ParamsScript := preload("res://scripts/presentation/starfield_params.gd")
const ProjectionScript := preload("res://scripts/presentation/starfield_projection.gd")


static func run(runner: TestRunner) -> void:
	_test_scroll_sign_and_rate(runner)
	_test_origin_split_continuity(runner)
	_test_system_seeds(runner)
	_test_presets(runner)


static func _test_scroll_sign_and_rate(runner: TestRunner) -> void:
	var camera_delta := Vector2(1000.0, -400.0)
	var zoom := 0.72
	var sky_zoom := 1.0
	var scroll := 0.2
	var screen_delta := ProjectionScript.screen_delta_for_camera_shift(
		camera_delta, scroll, zoom, sky_zoom
	)
	runner.check(
		screen_delta.x < 0.0 and camera_delta.x > 0.0,
		"starfield: stars drift opposite +X camera motion"
	)
	runner.check(
		is_equal_approx(screen_delta.x, -camera_delta.x * scroll * zoom * sky_zoom),
		"starfield: scroll rate matches −scroll × zoom × Δcamera"
	)
	var locked := ProjectionScript.screen_delta_for_camera_shift(
		camera_delta, 0.0, zoom, sky_zoom
	)
	runner.check(
		is_equal_approx(locked.x, 0.0) and is_equal_approx(locked.y, 0.0),
		"starfield: scroll 0 is screen-locked"
	)
	var centre := Vector2(50000.0, -12000.0)
	var offset := Vector2(200.0, -100.0)
	var pos := ProjectionScript.layer_pos(centre, offset, scroll, zoom, sky_zoom)
	var expected := centre * scroll + offset / (zoom * sky_zoom)
	runner.check(
		pos.distance_to(expected) < 1e-4,
		"starfield: layer_pos = scroll×camera + screen_offset/(zoom×sky_zoom)"
	)


static func _test_origin_split_continuity(runner: TestRunner) -> void:
	var cell := 32.0
	var far := Vector2(1.0e7, -7.5e6)
	var split := ProjectionScript.split_origin(far, cell)
	var recon: Vector2 = split["cell"] * cell + split["frac"] * cell
	runner.check(
		recon.distance_to(far) < 1e-3,
		"starfield: origin split reconstructs at 1e7"
	)
	runner.check(
		ProjectionScript.split_is_continuous(far, far + Vector2(cell * 0.5, 0.0), cell),
		"starfield: origin split continuous across half cell"
	)
	runner.check(
		ProjectionScript.split_is_continuous(far, far + Vector2(cell * 3.25, -cell * 1.1), cell),
		"starfield: origin split continuous across several cells"
	)
	var frac: Vector2 = split["frac"]
	runner.check(
		frac.x >= 0.0 and frac.x < 1.0 and frac.y >= 0.0 and frac.y < 1.0,
		"starfield: fractional origin in [0, 1)"
	)


static func _test_system_seeds(runner: TestRunner) -> void:
	var a := ProjectionScript.seed_for_sky_key("Alpha Centauri")
	var b := ProjectionScript.seed_for_sky_key("Alpha Centauri")
	var c := ProjectionScript.seed_for_sky_key("Tau Ceti")
	var d := ProjectionScript.seed_for_sky_key("default")
	runner.check(is_equal_approx(a, b), "starfield: seed stable for same key")
	runner.check(not is_equal_approx(a, c), "starfield: distinct systems get distinct seeds")
	runner.check(a >= 1.0 and c >= 1.0 and d >= 1.0, "starfield: seeds are positive")
	runner.check(
		is_equal_approx(
			ProjectionScript.seed_for_sky_key(""),
			ProjectionScript.seed_for_sky_key("default")
		),
		"starfield: empty key falls back to default"
	)


static func _test_presets(runner: TestRunner) -> void:
	var ids := ParamsScript.list_preset_ids()
	runner.check(ids.has("clean"), "starfield: clean preset present")
	runner.check(ids.has("rich"), "starfield: rich preset present")
	runner.check(ids.has("expansive"), "starfield: expansive preset present")
	runner.check(
		ParamsScript.default_preset_id() == &"rich",
		"starfield: flight default is rich"
	)
	for preset_id in ids:
		var params := ParamsScript.preset(StringName(preset_id))
		var errors := ParamsScript.validate_preset(params)
		runner.check(
			errors.is_empty(),
			"starfield: preset %s valid (%s)" % [preset_id, ", ".join(errors)]
		)
		var round_trip := ParamsScript.merge_with_defaults(params)
		for key in ParamsScript.param_ids():
			runner.check(
				is_equal_approx(float(params[key]), float(round_trip[key])),
				"starfield: preset %s round-trip %s" % [preset_id, key]
			)
		var prev := INF
		for prefix in ParamsScript.layer_prefixes():
			var count := float(params["%s_per_screen" % prefix])
			runner.check(
				count <= prev + 0.001,
				"starfield: preset %s count order at %s" % [preset_id, prefix]
			)
			prev = count
			runner.check(
				ParamsScript.footprint_fits_cell(params, prefix),
				"starfield: preset %s %s footprint fits cell" % [preset_id, prefix]
			)
			runner.check(
				ParamsScript.occupancy_within_cap(params, prefix),
				"starfield: preset %s %s occupancy capped" % [preset_id, prefix]
			)

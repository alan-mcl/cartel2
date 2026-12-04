extends SceneTree

## Capture presets / systems at flight zoom and probe parallax scroll sign.
## Run via scripts/dev/starfield_capture.sh (needs a display; not part of CI).

const ParamsScript := preload("res://scripts/presentation/starfield_params.gd")
const ProjectionScript := preload("res://scripts/presentation/starfield_projection.gd")
const HARNESS_SCENE := "res://scenes/dev/starfield_harness.tscn"
const FLIGHT_ZOOM := 0.72
const SHIFT := Vector2(800.0, 0.0)

var _failures: int = 0
var _harness: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_harness = load(HARNESS_SCENE).instantiate()
	root.add_child(_harness)
	await process_frame
	await process_frame

	var starfield: Node = _harness.get_node_or_null("Starfield")
	var camera: Camera2D = _harness.get_node_or_null("Camera2D")
	if starfield == null or camera == null:
		_fail("harness missing Starfield or Camera2D")
		_quit()
		return

	camera.zoom = Vector2.ONE * FLIGHT_ZOOM
	camera.position = Vector2.ZERO

	var out_dir := "user://starfield_captures"
	DirAccess.make_dir_recursive_absolute(out_dir)

	for preset_id in ParamsScript.list_preset_ids():
		if starfield.has_method("apply_preset"):
			starfield.apply_preset(StringName(preset_id))
		if starfield.has_method("set_sky_key"):
			starfield.set_sky_key("Alpha Centauri")
		await _pump(3)
		_save_shot("%s/preset_%s.png" % [out_dir, preset_id])

	# Legacy blink capture
	if _harness.has_method("_set_blink"):
		_harness._set_blink(true)
		await _pump(3)
		_save_shot("%s/legacy_tiles.png" % out_dir)
		_harness._set_blink(false)

	# Per-system captures (Rich)
	if starfield.has_method("apply_preset"):
		starfield.apply_preset(ParamsScript.PRESET_RICH)
	var systems: Array[String] = _harness._system_names
	var limit := mini(systems.size(), 6)
	for i in limit:
		if starfield.has_method("set_sky_key"):
			starfield.set_sky_key(systems[i])
		await _pump(2)
		var safe := systems[i].replace(" ", "_").replace("/", "_")
		_save_shot("%s/system_%s.png" % [out_dir, safe])

	await _probe_parallax(starfield, camera)
	_quit()


func _probe_parallax(starfield: Node, camera: Camera2D) -> void:
	if not starfield.has_method("set_params"):
		_fail("parallax probe: set_params missing")
		return
	# Sparse bright layer: enough structure for 1D cross-correlation.
	var params: Dictionary = starfield.get_params()
	params["highlight_per_screen"] = 25.0
	params["highlight_cell_world"] = 220.0
	params["highlight_scroll"] = 0.4
	params["highlight_flux"] = 6.0
	params["haze_per_screen"] = 0.0
	params["faint_per_screen"] = 0.0
	params["mid_per_screen"] = 0.0
	params["bright_per_screen"] = 0.0
	params["band_intensity"] = 0.0
	params["nebula_intensity"] = 0.0
	params["galaxy_strength"] = 0.0
	params["cluster_frequency"] = 0.0
	starfield.set_params(params)
	if starfield.has_method("set_layer_enabled"):
		for layer_name in ["haze", "faint", "mid", "bright", "band"]:
			starfield.set_layer_enabled(layer_name, false)
		starfield.set_layer_enabled("highlight", true)

	# Hide harness chrome so panels do not bias the correlation.
	if _harness.has_method("_set_blink"):
		pass
	var overlay: CanvasLayer = _harness.get_node_or_null("Overlay")
	if overlay != null:
		overlay.visible = false

	camera.position = Vector2.ZERO
	camera.zoom = Vector2.ONE * FLIGHT_ZOOM
	await _pump(4)
	var img_a := root.get_viewport().get_texture().get_image()
	camera.position = SHIFT
	await _pump(4)
	var img_b := root.get_viewport().get_texture().get_image()
	if img_a == null or img_b == null:
		_fail("parallax probe: could not grab images")
		return

	var expected := ProjectionScript.screen_delta_for_camera_shift(
		SHIFT, 0.4, FLIGHT_ZOOM, 1.0
	)
	if expected.x >= 0.0:
		_fail("parallax probe: expected negative screen delta for +X camera")
		return

	var measured_x := _cross_correlate_x(img_a, img_b)
	var err := absf(measured_x - expected.x)
	print(
		"parallax probe: measured_x=%.1f expected_x=%.1f err=%.2f"
		% [measured_x, expected.x, err]
	)
	if measured_x >= 0.0:
		_fail("parallax probe: stars did not drift opposite +X camera")
	elif err > maxf(50.0, absf(expected.x) * 0.6):
		_fail("parallax probe: scroll magnitude off (err=%.1f)" % err)
	else:
		print("PASS: parallax probe within tolerance")

	img_a.save_png("user://starfield_captures/probe_a.png")
	img_b.save_png("user://starfield_captures/probe_b.png")


func _cross_correlate_x(img_a: Image, img_b: Image) -> float:
	## Return the X shift that best aligns B onto A (negative ⇒ B moved left).
	var w := mini(img_a.get_width(), img_b.get_width())
	var h := mini(img_a.get_height(), img_b.get_height())
	var y0 := h / 3
	var y1 := (2 * h) / 3
	var row_a := PackedFloat32Array()
	var row_b := PackedFloat32Array()
	row_a.resize(w)
	row_b.resize(w)
	for x in w:
		var sum_a := 0.0
		var sum_b := 0.0
		for y in range(y0, y1):
			var ca := img_a.get_pixel(x, y)
			var cb := img_b.get_pixel(x, y)
			sum_a += ca.r * 0.2126 + ca.g * 0.7152 + ca.b * 0.0722
			sum_b += cb.r * 0.2126 + cb.g * 0.7152 + cb.b * 0.0722
		row_a[x] = sum_a
		row_b[x] = sum_b
	var max_lag := mini(400, w / 3)
	var best_score := -INF
	var best_lag := 0
	for lag in range(-max_lag, max_lag + 1):
		var score := 0.0
		var count := 0
		for x in w:
			var x2 := x + lag
			if x2 < 0 or x2 >= w:
				continue
			score += row_a[x] * row_b[x2]
			count += 1
		if count > 0:
			score /= float(count)
		if score > best_score:
			best_score = score
			best_lag = lag
	# A[x] correlates with B[x+lag]. A star that moved left has lag < 0.
	return float(best_lag)


func _save_shot(path: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		_fail("capture failed for %s" % path)
		return
	var err := img.save_png(path)
	if err != OK:
		_fail("save failed %s (%s)" % [path, error_string(err)])
	else:
		print("PASS: wrote %s" % path)


func _pump(frames: int) -> void:
	for _i in frames:
		await process_frame
		await physics_frame


func _fail(msg: String) -> void:
	_failures += 1
	push_error("CAPTURE FAIL: %s" % msg)


func _quit() -> void:
	if _failures > 0:
		push_error("Starfield capture finished with %d failure(s)" % _failures)
		quit(1)
		return
	print("=== starfield capture passed ===")
	quit(0)

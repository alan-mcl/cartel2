class_name TestBackgroundTimeline
extends RefCounted


static func run(runner: TestRunner) -> void:
	_check_defaults(runner)
	_check_sort_and_filter(runner)
	_check_fractions(runner)
	_check_gap_curve(runner)
	_check_layout_scale(runner)
	_check_shipped_file(runner)


static func _check_defaults(runner: TestRunner) -> void:
	var empty := BackgroundTimeline.from_dict({})
	runner.check_eq(empty.span_from, BackgroundTimeline.DEFAULT_FROM, "default span from")
	runner.check_eq(empty.span_to, BackgroundTimeline.DEFAULT_TO, "default span to")
	runner.check_eq(empty.entries.size(), 0, "empty entries when absent")


static func _check_sort_and_filter(runner: TestRunner) -> void:
	var timeline := BackgroundTimeline.from_dict({
		"span": {"from": 2000, "to": 2100},
		"entries": [
			{"year": 2090, "text": "late"},
			{"year": 2050, "text": "mid"},
			{"year": 2050, "text": "duplicate"},
			{"year": 1999, "text": "before"},
			{"year": 2101, "text": "after"},
			{"year": 2040, "text": ""},
			{"year": 2010, "text": "early"},
		],
	})
	runner.check_eq(timeline.entries.size(), 3, "keeps three valid unique years")
	runner.check_eq(int(timeline.entries[0]["year"]), 2010, "sorted first year")
	runner.check_eq(int(timeline.entries[1]["year"]), 2050, "sorted mid year")
	runner.check_eq(int(timeline.entries[2]["year"]), 2090, "sorted last year")
	runner.check_eq(str(timeline.entries[1]["text"]), "mid", "first duplicate wins")


static func _check_fractions(runner: TestRunner) -> void:
	var timeline := BackgroundTimeline.from_dict({
		"span": {"from": 2000, "to": 2100},
		"entries": [{"year": 2050, "text": "halfway"}],
	})
	var mid := timeline.year_fraction(2050)
	runner.check(absf(mid - 0.5) < 0.0001, "year halfway across span is fraction 0.5")
	runner.check_eq(timeline.year_fraction(2000), 0.0, "span start fraction")
	runner.check_eq(timeline.year_fraction(2100), 1.0, "span end fraction")


static func _check_gap_curve(runner: TestRunner) -> void:
	var short_gap := BackgroundTimeline.gap_units(10)
	var long_gap := BackgroundTimeline.gap_units(100)
	runner.check(short_gap > 0.0, "short gap has positive weight")
	runner.check(long_gap > short_gap, "longer year gap weighs more")
	runner.check(
		long_gap < short_gap * 10.0 - 0.0001,
		"100-year gap weighs less than 10× a 10-year gap"
	)
	runner.check(
		absf(long_gap / short_gap - pow(10.0, BackgroundTimeline.GAP_EXPONENT)) < 0.0001,
		"gap weights follow configured year-delta exponent"
	)

	var timeline := BackgroundTimeline.from_dict({
		"span": {"from": 0, "to": 200},
		"entries": [
			{"year": 0, "text": "a"},
			{"year": 10, "text": "b"},
			{"year": 110, "text": "c"},
		],
	})
	var laid := timeline.layout([10.0, 10.0, 10.0], 1.0)
	var offsets: PackedFloat32Array = laid["offsets"]
	var visual_short := offsets[1] - offsets[0]
	var visual_long := offsets[2] - offsets[1]
	runner.check(visual_long > visual_short, "longer gap stays visually larger")
	runner.check(
		visual_long < visual_short * 10.0 - 0.0001,
		"longer gap is not linearly 10× the short gap"
	)


static func _check_layout_scale(runner: TestRunner) -> void:
	var timeline := BackgroundTimeline.from_dict({
		"span": {"from": 0, "to": 100},
		"entries": [
			{"year": 0, "text": "a"},
			{"year": 50, "text": "b"},
			{"year": 100, "text": "c"},
		],
	})
	var unit_gap := BackgroundTimeline.gap_units(50)
	var loose := timeline.layout([1.0, 1.0, 1.0], 1.0)
	runner.check(
		absf(float(loose["pixels_per_unit"]) - 1.0) < 0.0001,
		"min pixels_per_unit kept when gaps fit"
	)
	var offsets_loose: PackedFloat32Array = loose["offsets"]
	runner.check(
		absf(offsets_loose[1] - unit_gap) < 0.0001,
		"mid offset follows compressed units at scale 1"
	)
	runner.check(
		absf(offsets_loose[2] - unit_gap * 2.0) < 0.0001,
		"equal year gaps get equal compressed weight"
	)

	var tight := timeline.layout([80.0, 1.0, 1.0], 1.0)
	var scale := float(tight["pixels_per_unit"])
	var min_gap_px := 80.0 * BackgroundTimeline.MIN_GAP_HEIGHT_FRACTION
	runner.check(
		scale >= min_gap_px / unit_gap - 0.0001,
		"pixels_per_unit grows for tall earlier block"
	)
	var offsets_tight: PackedFloat32Array = tight["offsets"]
	runner.check(
		offsets_tight[1] + 0.0001 >= min_gap_px,
		"second entry respects compressed min gap under tall block"
	)
	runner.check(
		absf(offsets_tight[1] / offsets_tight[2] - 0.5) < 0.0001,
		"equal year gaps keep equal share after scale-up"
	)


static func _check_shipped_file(runner: TestRunner) -> void:
	var timeline := BackgroundTimeline.load_default()
	runner.check(timeline.span_to >= timeline.span_from, "shipped span ordered")
	runner.check(not timeline.entries.is_empty(), "shipped timeline has at least one entry")
	for row_variant in timeline.entries:
		var row: Dictionary = row_variant
		var year := int(row.get("year", 0))
		runner.check(
			year >= timeline.span_from and year <= timeline.span_to,
			"shipped year %d inside span" % year
		)
		runner.check(
			not str(row.get("text", "")).strip_edges().is_empty(),
			"shipped year %d has text" % year
		)

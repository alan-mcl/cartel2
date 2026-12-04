class_name BackgroundTimeline
extends RefCounted

## Menu intro/backstory timeline loaded from JSON. Layout only; no scene tree.

const DEFAULT_PATH := "res://data/catalog/background_timeline.json"
const DEFAULT_FROM := 2046
const DEFAULT_TO := GalacticCalendar.DEFAULT_YEAR
## Sub-linear gap curve: visual gap ∝ (Δyears ^ GAP_EXPONENT). Lower = more compression.
const GAP_EXPONENT := 0.35
## Fraction of the taller block that must fit between consecutive ticks (1.0 = no overlap).
const MIN_GAP_HEIGHT_FRACTION := 0.6

var span_from: int = DEFAULT_FROM
var span_to: int = DEFAULT_TO
## Sorted rows: { "year": int, "text": String }.
var entries: Array = []


static func load_default() -> BackgroundTimeline:
	return load_from_path(DEFAULT_PATH)


static func load_from_path(path: String) -> BackgroundTimeline:
	var timeline := BackgroundTimeline.new()
	if not FileAccess.file_exists(path):
		push_warning("BackgroundTimeline: missing file %s" % path)
		return timeline
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("BackgroundTimeline: root must be an object in %s" % path)
		return timeline
	return from_dict(parsed as Dictionary)


static func from_dict(data: Dictionary) -> BackgroundTimeline:
	var timeline := BackgroundTimeline.new()
	var span_variant: Variant = data.get("span", {})
	if typeof(span_variant) == TYPE_DICTIONARY:
		var span: Dictionary = span_variant
		timeline.span_from = int(span.get("from", DEFAULT_FROM))
		timeline.span_to = int(span.get("to", DEFAULT_TO))
	if timeline.span_to < timeline.span_from:
		push_warning(
			"BackgroundTimeline: span.to %d before span.from %d; swapping"
			% [timeline.span_to, timeline.span_from]
		)
		var swap := timeline.span_from
		timeline.span_from = timeline.span_to
		timeline.span_to = swap

	var seen_years: Dictionary = {}
	var entries_variant: Variant = data.get("entries", [])
	if typeof(entries_variant) != TYPE_ARRAY:
		push_warning("BackgroundTimeline: entries must be an array")
		return timeline
	for row_variant in entries_variant:
		if typeof(row_variant) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_variant
		if not row.has("year"):
			push_warning("BackgroundTimeline: entry missing year")
			continue
		var year := int(row.get("year", 0))
		var text := str(row.get("text", "")).strip_edges()
		if text.is_empty():
			push_warning("BackgroundTimeline: dropping year %d with empty text" % year)
			continue
		if year < timeline.span_from or year > timeline.span_to:
			push_warning(
				"BackgroundTimeline: dropping year %d outside span %d–%d"
				% [year, timeline.span_from, timeline.span_to]
			)
			continue
		if seen_years.has(year):
			push_warning("BackgroundTimeline: dropping duplicate year %d" % year)
			continue
		seen_years[year] = true
		timeline.entries.append({"year": year, "text": text})

	timeline.entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("year", 0)) < int(b.get("year", 0))
	)
	return timeline


func year_count() -> int:
	return maxi(0, span_to - span_from)


## Linear calendar fraction along the span (not the compressed layout curve).
func year_fraction(year: int) -> float:
	var span := year_count()
	if span <= 0:
		return 0.0
	return clampf(float(year - span_from) / float(span), 0.0, 1.0)


static func gap_units(delta_years: int) -> float:
	if delta_years <= 0:
		return 0.0
	return pow(float(delta_years), GAP_EXPONENT)


## Spine years from span_from through each entry to span_to (deduped, sorted).
func spine_years() -> PackedInt32Array:
	var years: Array[int] = [span_from]
	for row_variant in entries:
		var year := int((row_variant as Dictionary).get("year", span_from))
		if year > years[years.size() - 1]:
			years.append(year)
	if span_to > years[years.size() - 1]:
		years.append(span_to)
	var out := PackedInt32Array()
	out.resize(years.size())
	for i in range(years.size()):
		out[i] = years[i]
	return out


## Cumulative compressed units from span_from to [year] along the spine.
func units_at_year(year: int) -> float:
	var spine := spine_years()
	var units := 0.0
	var prev := span_from
	for i in range(spine.size()):
		var mark: int = spine[i]
		if mark > year:
			units += gap_units(year - prev)
			return units
		units += gap_units(mark - prev)
		prev = mark
		if mark == year:
			return units
	if year > prev:
		units += gap_units(year - prev)
	return units


func span_units() -> float:
	return units_at_year(span_to)


## Returns { "pixels_per_unit": float, "offsets": PackedFloat32Array }.
## Offsets are y positions of each entry along the rail (span_from at 0).
## Gaps use a sub-linear year curve; scale rises until each entry pair fits.
func layout(block_heights: Array, min_pixels_per_unit: float = 1.0) -> Dictionary:
	var count := entries.size()
	var offsets := PackedFloat32Array()
	offsets.resize(count)
	var scale := maxf(0.0, min_pixels_per_unit)
	if count == 0:
		return {"pixels_per_unit": scale, "offsets": offsets}

	var entry_units := PackedFloat32Array()
	entry_units.resize(count)
	for i in range(count):
		var year := int((entries[i] as Dictionary).get("year", span_from))
		entry_units[i] = units_at_year(year)

	for i in range(count - 1):
		var gap := entry_units[i + 1] - entry_units[i]
		if gap <= 0.0:
			continue
		var height_a := _height_at(block_heights, i)
		var height_b := _height_at(block_heights, i + 1)
		var min_gap_px := maxf(height_a, height_b) * MIN_GAP_HEIGHT_FRACTION
		var needed := min_gap_px / gap
		scale = maxf(scale, needed)

	for i in range(count):
		offsets[i] = entry_units[i] * scale

	return {"pixels_per_unit": scale, "offsets": offsets}


func rail_height(pixels_per_unit: float) -> float:
	return span_units() * maxf(0.0, pixels_per_unit)


static func _height_at(block_heights: Array, index: int) -> float:
	if index < 0 or index >= block_heights.size():
		return 0.0
	return maxf(0.0, float(block_heights[index]))

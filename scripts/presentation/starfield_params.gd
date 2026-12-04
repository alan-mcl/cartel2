class_name StarfieldParams
extends RefCounted

## Single schema for starfield uniforms, JSON presets, and harness sliders.

const PRESETS_PATH := "res://data/starfield/presets.json"
const DEFAULT_PRESET := &"rich"
const OCCUPANCY_CAP := 0.35
const FOOTPRINT_CELL_FRACTION := 0.5
const REFERENCE_VIEWPORT := Vector2(1920.0, 1080.0)
const FLIGHT_ZOOM := 0.72

const PRESET_CLEAN := &"clean"
const PRESET_RICH := &"rich"
const PRESET_EXPANSIVE := &"expansive"

## Schema entries: id → {group, label, default, min, max, step, tooltip, kind}.
## kind: "float" (default) | "int" | "bool".
static func schema() -> Dictionary:
	return {
		"exposure": _f("Global", "Exposure", 1.35, 0.2, 4.0, 0.01, "Tone-map exposure before 1−exp(−x)."),
		"background": _f("Global", "Background", 0.01, 0.0, 0.08, 0.001, "Near-black clear colour (linear)."),
		"cool_bias": _f("Global", "Cool bias", 0.62, 0.0, 1.0, 0.01, "Bias star temperatures toward blue-white."),
		"colour_saturation": _f("Global", "Colour saturation", 0.4, 0.0, 1.0, 0.01, "How strongly black-body colours tint stars."),
		"sky_zoom_min": _f("Global", "Sky zoom min", 0.35, 0.1, 1.0, 0.01, "Harness sky-zoom floor."),
		"sky_zoom_max": _f("Global", "Sky zoom max", 2.5, 1.0, 8.0, 0.01, "Harness sky-zoom ceiling."),

		"haze_scroll": _f("Haze", "Scroll", 0.0075, 0.0, 1.0, 0.001, "Fraction of world motion (0 = screen-locked)."),
		"haze_per_screen": _f("Haze", "Stars / screen", 12000.0, 0.0, 40000.0, 50.0, "Target count at 1080p / flight zoom."),
		"haze_cell_world": _f("Haze", "Cell (world)", 10.0, 4.0, 80.0, 0.5, "Lattice cell size in layer units."),
		"haze_sigma_px": _f("Haze", "Core σ (px)", 0.5, 0.3, 2.0, 0.01, "Gaussian core sigma in screen pixels."),
		"haze_mag_power": _f("Haze", "Mag power", 2.3, 1.0, 6.0, 0.05, "Brightness power-law; higher = more faint."),
		"haze_flux": _f("Haze", "Flux", 0.85, 0.0, 4.0, 0.01, "Brightness scale for this layer."),

		"faint_scroll": _f("Faint", "Scroll", 0.025, 0.0, 1.0, 0.001, "Fraction of world motion."),
		"faint_per_screen": _f("Faint", "Stars / screen", 6000.0, 0.0, 20000.0, 25.0, "Target count at 1080p / flight zoom."),
		"faint_cell_world": _f("Faint", "Cell (world)", 14.0, 6.0, 120.0, 0.5, "Lattice cell size."),
		"faint_sigma_px": _f("Faint", "Core σ (px)", 0.55, 0.3, 2.5, 0.01, "Gaussian core sigma."),
		"faint_mag_power": _f("Faint", "Mag power", 2.15, 1.0, 6.0, 0.05, "Brightness power-law."),
		"faint_flux": _f("Faint", "Flux", 1.35, 0.0, 5.0, 0.01, "Brightness scale."),

		"mid_scroll": _f("Mid", "Scroll", 0.05, 0.0, 1.0, 0.001, "Fraction of world motion."),
		"mid_per_screen": _f("Mid", "Stars / screen", 1800.0, 0.0, 8000.0, 10.0, "Target count at 1080p / flight zoom."),
		"mid_cell_world": _f("Mid", "Cell (world)", 26.0, 10.0, 200.0, 0.5, "Lattice cell size."),
		"mid_sigma_px": _f("Mid", "Core σ (px)", 0.6, 0.3, 3.0, 0.01, "Gaussian core sigma."),
		"mid_mag_power": _f("Mid", "Mag power", 2.0, 1.0, 6.0, 0.05, "Brightness power-law."),
		"mid_flux": _f("Mid", "Flux", 1.9, 0.0, 6.0, 0.01, "Brightness scale."),

		"bright_scroll": _f("Bright", "Scroll", 0.10, 0.0, 1.0, 0.001, "Fraction of world motion."),
		"bright_per_screen": _f("Bright", "Stars / screen", 200.0, 0.0, 2000.0, 1.0, "Target count at 1080p / flight zoom."),
		"bright_cell_world": _f("Bright", "Cell (world)", 80.0, 40.0, 600.0, 1.0, "Lattice cell size."),
		"bright_sigma_px": _f("Bright", "Core σ (px)", 0.65, 0.3, 3.0, 0.01, "Gaussian core sigma."),
		"bright_mag_power": _f("Bright", "Mag power", 1.9, 1.0, 6.0, 0.05, "Brightness power-law."),
		"bright_flux": _f("Bright", "Flux", 2.8, 0.0, 8.0, 0.01, "Brightness scale."),
		"bright_halo": _f("Bright", "Halo", 0.7, 0.0, 2.0, 0.01, "Moffat halo strength."),

		"highlight_scroll": _f("Highlight", "Scroll", 0.20, 0.0, 1.0, 0.001, "Fraction of world motion."),
		"highlight_per_screen": _f("Highlight", "Stars / screen", 8.0, 0.0, 80.0, 0.5, "Target count at 1080p / flight zoom."),
		"highlight_cell_world": _f("Highlight", "Cell (world)", 320.0, 100.0, 2000.0, 5.0, "Lattice cell size."),
		"highlight_sigma_px": _f("Highlight", "Core σ (px)", 0.7, 0.3, 3.0, 0.01, "Gaussian core sigma."),
		"highlight_mag_power": _f("Highlight", "Mag power", 1.6, 1.0, 6.0, 0.05, "Brightness power-law."),
		"highlight_flux": _f("Highlight", "Flux", 4.0, 0.0, 12.0, 0.01, "Brightness scale."),
		"highlight_halo": _f("Highlight", "Halo", 1.15, 0.0, 3.0, 0.01, "Moffat halo strength."),
		"spike_strength": _f("Highlight", "Spike strength", 0.45, 0.0, 2.0, 0.01, "Diffraction spike brightness."),
		"spike_length_px": _f("Highlight", "Spike length (px)", 16.0, 2.0, 60.0, 0.5, "Spike half-length in screen pixels."),
		"spike_angle_deg": _f("Highlight", "Spike angle (°)", 0.0, 0.0, 45.0, 0.5, "Shared spike orientation (all highlights)."),

		"halo_radius_px": _f("Halo", "Radius (px)", 9.0, 2.0, 40.0, 0.5, "Moffat halo characteristic radius."),
		"halo_beta": _f("Halo", "Beta", 1.6, 0.8, 4.0, 0.05, "Moffat beta (falloff shape)."),

		"band_intensity": _f("Band", "Intensity", 0.85, 0.0, 2.0, 0.01, "Milky Way band glow strength."),
		"band_width": _f("Band", "Width", 0.28, 0.05, 0.8, 0.01, "Angular half-width of the band."),
		"band_clump": _f("Band", "Clump", 0.75, 0.0, 2.0, 0.01, "Star-cloud clumpiness along the band."),
		"dust_intensity": _f("Dust", "Intensity", 0.8, 0.0, 2.0, 0.01, "Dark dust-lane strength."),
		"dust_scale": _f("Dust", "Scale", 1.0, 0.2, 4.0, 0.01, "Dust noise scale multiplier."),
		"nebula_intensity": _f("Nebulae", "Intensity", 0.7, 0.0, 2.0, 0.01, "Faint coloured nebula strength."),
		"nebula_scale": _f("Nebulae", "Scale", 1.1, 0.2, 4.0, 0.01, "Nebula noise scale multiplier."),
		"cluster_frequency": _f("Clusters", "Frequency", 0.08, 0.0, 0.5, 0.005, "Chance a coarse mid-cell is a cluster."),
		"cluster_strength": _f("Clusters", "Strength", 0.7, 0.0, 2.0, 0.01, "Extra stars / glow in clusters."),
		"cluster_cell_world": _f("Clusters", "Cell (world)", 900.0, 200.0, 4000.0, 10.0, "Coarse cluster lattice."),
		"globular_chance": _f("Clusters", "Globular chance", 0.12, 0.0, 1.0, 0.01, "Fraction of clusters that are globular."),

		"galaxy_frequency": _f("Galaxies", "Frequency", 0.04, 0.0, 0.4, 0.005, "Chance a deep cell hosts a galaxy smudge."),
		"galaxy_strength": _f("Galaxies", "Strength", 0.25, 0.0, 1.5, 0.01, "Galaxy smudge brightness."),
		"galaxy_cell_world": _f("Galaxies", "Cell (world)", 1400.0, 400.0, 6000.0, 20.0, "Galaxy lattice size."),

		"unspace_dim": _f("Unspace", "Dim", 0.28, 0.0, 1.0, 0.01, "Brightness multiplier in Unspace."),
		"unspace_hue": _f("Unspace", "Hue shift", 0.55, 0.0, 1.0, 0.01, "Blue-violet wash amount in Unspace."),
	}


static func _f(
	group: String,
	label: String,
	default_v: float,
	min_v: float,
	max_v: float,
	step: float,
	tooltip: String
) -> Dictionary:
	return {
		"group": group,
		"label": label,
		"default": default_v,
		"min": min_v,
		"max": max_v,
		"step": step,
		"tooltip": tooltip,
		"kind": "float",
	}


static func default_params() -> Dictionary:
	var out := {}
	var sch := schema()
	for key in sch.keys():
		out[key] = float(sch[key]["default"])
	return out


static func param_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for key in schema().keys():
		ids.append(String(key))
	ids.sort()
	return ids


static func groups_in_order() -> PackedStringArray:
	return PackedStringArray([
		"Global",
		"Haze",
		"Faint",
		"Mid",
		"Bright",
		"Highlight",
		"Halo",
		"Band",
		"Dust",
		"Nebulae",
		"Clusters",
		"Galaxies",
		"Unspace",
	])


static func merge_with_defaults(raw: Dictionary) -> Dictionary:
	var out := default_params()
	for key in out.keys():
		if raw.has(key):
			out[key] = float(raw[key])
	return clamp_params(out)


static func clamp_params(params: Dictionary) -> Dictionary:
	var sch := schema()
	var out := params.duplicate(true)
	for key in sch.keys():
		var meta: Dictionary = sch[key]
		var value := float(out.get(key, meta["default"]))
		out[key] = clampf(value, float(meta["min"]), float(meta["max"]))
	return out


static func load_presets_file(path: String = PRESETS_PATH) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("StarfieldParams: missing presets at %s" % path)
		return {"default": String(DEFAULT_PRESET), "presets": {}}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("StarfieldParams: invalid JSON in %s" % path)
		return {"default": String(DEFAULT_PRESET), "presets": {}}
	var root: Dictionary = parsed
	var presets_raw: Variant = root.get("presets", {})
	var presets := {}
	if typeof(presets_raw) == TYPE_DICTIONARY:
		for name_variant in presets_raw.keys():
			var name := String(name_variant)
			var body: Variant = presets_raw[name_variant]
			if typeof(body) != TYPE_DICTIONARY:
				continue
			presets[name] = merge_with_defaults(body as Dictionary)
	var default_name := str(root.get("default", String(DEFAULT_PRESET)))
	if not presets.has(default_name) and not presets.is_empty():
		default_name = str(presets.keys()[0])
	return {"default": default_name, "presets": presets}


static func preset(preset_id: StringName, path: String = PRESETS_PATH) -> Dictionary:
	var loaded := load_presets_file(path)
	var presets: Dictionary = loaded.get("presets", {})
	var key := String(preset_id)
	if presets.has(key):
		return (presets[key] as Dictionary).duplicate(true)
	var fallback := str(loaded.get("default", String(DEFAULT_PRESET)))
	if presets.has(fallback):
		return (presets[fallback] as Dictionary).duplicate(true)
	return default_params()


static func list_preset_ids(path: String = PRESETS_PATH) -> PackedStringArray:
	var loaded := load_presets_file(path)
	var presets: Dictionary = loaded.get("presets", {})
	var ids: PackedStringArray = PackedStringArray()
	for key in presets.keys():
		ids.append(String(key))
	ids.sort()
	return ids


static func default_preset_id(path: String = PRESETS_PATH) -> StringName:
	var loaded := load_presets_file(path)
	return StringName(str(loaded.get("default", String(DEFAULT_PRESET))))


static func save_presets_file(
	presets: Dictionary,
	default_id: String,
	path: String = PRESETS_PATH
) -> Error:
	var serialised := {}
	for name_variant in presets.keys():
		var name := String(name_variant)
		var body: Variant = presets[name_variant]
		if typeof(body) != TYPE_DICTIONARY:
			continue
		serialised[name] = clamp_params(body as Dictionary)
	var root := {"default": default_id, "presets": serialised}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ERR_CANT_OPEN
	file.store_string(JSON.stringify(root, "\t"))
	file.store_string("\n")
	return OK


static func occupancy_for_layer(
	stars_per_screen: float,
	cell_world: float,
	viewport: Vector2 = REFERENCE_VIEWPORT,
	camera_zoom: float = FLIGHT_ZOOM,
	sky_zoom: float = 1.0
) -> float:
	var cell_px := cell_world * camera_zoom * sky_zoom
	if cell_px <= 0.001 or viewport.x <= 0.0 or viewport.y <= 0.0:
		return 0.0
	var cells := (viewport.x * viewport.y) / (cell_px * cell_px)
	if cells <= 0.0:
		return 0.0
	return clampf(stars_per_screen / cells, 0.0, OCCUPANCY_CAP)


static func expected_stars_on_screen(
	params: Dictionary,
	layer_prefix: String,
	viewport: Vector2 = REFERENCE_VIEWPORT,
	camera_zoom: float = FLIGHT_ZOOM,
	sky_zoom: float = 1.0
) -> float:
	var per_screen := float(params.get("%s_per_screen" % layer_prefix, 0.0))
	var cell := float(params.get("%s_cell_world" % layer_prefix, 1.0))
	var occ := occupancy_for_layer(per_screen, cell, viewport, camera_zoom, sky_zoom)
	var cell_px := cell * camera_zoom * sky_zoom
	if cell_px <= 0.001:
		return 0.0
	var cells := (viewport.x * viewport.y) / (cell_px * cell_px)
	return occ * cells


static func max_footprint_px(params: Dictionary, layer_prefix: String) -> float:
	var sigma := float(params.get("%s_sigma_px" % layer_prefix, 0.55))
	var core := sigma * 3.5
	var halo := 0.0
	if layer_prefix == "bright" or layer_prefix == "highlight":
		var halo_strength := float(params.get("%s_halo" % layer_prefix, 0.0))
		if halo_strength > 0.001:
			halo = float(params.get("halo_radius_px", 10.0)) * 2.5
	var spikes := 0.0
	if layer_prefix == "highlight":
		spikes = float(params.get("spike_length_px", 18.0))
	return maxf(core, maxf(halo, spikes))


static func footprint_fits_cell(
	params: Dictionary,
	layer_prefix: String,
	camera_zoom: float = FLIGHT_ZOOM,
	sky_zoom: float = 1.0
) -> bool:
	var cell_world := float(params.get("%s_cell_world" % layer_prefix, 1.0))
	var cell_px := cell_world * camera_zoom * sky_zoom
	var footprint := max_footprint_px(params, layer_prefix)
	return footprint <= cell_px * FOOTPRINT_CELL_FRACTION


static func occupancy_within_cap(
	params: Dictionary,
	layer_prefix: String,
	viewport: Vector2 = REFERENCE_VIEWPORT,
	camera_zoom: float = FLIGHT_ZOOM,
	sky_zoom: float = 1.0
) -> bool:
	var per_screen := float(params.get("%s_per_screen" % layer_prefix, 0.0))
	var cell := float(params.get("%s_cell_world" % layer_prefix, 1.0))
	var desired := per_screen
	var cell_px := cell * camera_zoom * sky_zoom
	if cell_px <= 0.001:
		return true
	var cells := (viewport.x * viewport.y) / (cell_px * cell_px)
	if cells <= 0.0:
		return true
	return (desired / cells) <= OCCUPANCY_CAP + 0.0001


static func layer_prefixes() -> PackedStringArray:
	return PackedStringArray(["haze", "faint", "mid", "bright", "highlight"])


static func validate_preset(params: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var clamped := clamp_params(params)
	for key in schema().keys():
		if not params.has(key):
			# Missing keys are filled from defaults; not an error.
			pass
		var a := float(clamped.get(key, 0.0))
		var b := float(params.get(key, a))
		if absf(a - b) > 0.0001 and params.has(key):
			errors.append("%s out of range" % key)
	for prefix in layer_prefixes():
		if not footprint_fits_cell(clamped, prefix):
			errors.append("%s footprint exceeds half cell" % prefix)
		if not occupancy_within_cap(clamped, prefix):
			errors.append("%s occupancy above %.0f%%" % [prefix, OCCUPANCY_CAP * 100.0])
	var counts: Array[float] = []
	for prefix in layer_prefixes():
		counts.append(float(clamped.get("%s_per_screen" % prefix, 0.0)))
	for i in range(counts.size() - 1):
		if counts[i] + 0.001 < counts[i + 1]:
			errors.append(
				"layer counts should decrease haze→highlight (%.0f then %.0f)"
				% [counts[i], counts[i + 1]]
			)
			break
	return errors


static func apply_to_material(
	material: ShaderMaterial,
	params: Dictionary,
	field_seed: float,
	unspace: bool
) -> void:
	var p := clamp_params(params)
	for key in schema().keys():
		material.set_shader_parameter(StringName(key), float(p[key]))
	for prefix in layer_prefixes():
		var occ := occupancy_for_layer(
			float(p["%s_per_screen" % prefix]),
			float(p["%s_cell_world" % prefix])
		)
		material.set_shader_parameter(StringName("%s_occupancy" % prefix), occ)
	material.set_shader_parameter(&"field_seed", field_seed)
	material.set_shader_parameter(&"unspace_mode", 1.0 if unspace else 0.0)

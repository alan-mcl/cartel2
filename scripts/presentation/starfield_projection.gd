class_name StarfieldProjection
extends RefCounted

## Scroll mapping, integer-plus-fraction origin split, sky zoom, and system seeds.

const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619
const DEFAULT_SKY_KEY := "default"
const DEEP_SPACE_SKY_KEY := "deep_space"

## Layer sample position for a screen pixel.
## scroll 0 = screen-locked; scroll 1 = moves with the world/ships.
static func layer_pos(
	camera_centre: Vector2,
	screen_offset_px: Vector2,
	scroll: float,
	camera_zoom: float,
	sky_zoom: float = 1.0
) -> Vector2:
	var scale := maxf(camera_zoom * sky_zoom, 0.0001)
	return camera_centre * scroll + screen_offset_px / scale


## Screen-pixel displacement of a layer-fixed star when the camera moves by delta.
## Negative of scroll * camera_zoom * sky_zoom * delta — stars drift opposite the ship.
static func screen_delta_for_camera_shift(
	camera_delta: Vector2,
	scroll: float,
	camera_zoom: float,
	sky_zoom: float = 1.0
) -> Vector2:
	return -camera_delta * scroll * camera_zoom * sky_zoom


## Split a layer-space origin into an integer cell index plus fractional remainder.
## Uses 64-bit GDScript floats so the split stays continuous far from the origin.
static func split_origin(origin: Vector2, cell_world: float) -> Dictionary:
	var cell := maxf(cell_world, 0.0001)
	var sx := origin.x / cell
	var sy := origin.y / cell
	var ix: float = floorf(sx)
	var iy: float = floorf(sy)
	return {
		"cell": Vector2(ix, iy),
		"frac": Vector2(sx - ix, sy - iy),
		"cell_world": cell,
	}


## Origin split remains continuous across a cell boundary (frac wraps, cell steps).
static func split_is_continuous(
	origin_a: Vector2,
	origin_b: Vector2,
	cell_world: float,
	tolerance: float = 1e-6
) -> bool:
	var a := split_origin(origin_a, cell_world)
	var b := split_origin(origin_b, cell_world)
	var recon_a: Vector2 = a["cell"] * cell_world + a["frac"] * cell_world
	var recon_b: Vector2 = b["cell"] * cell_world + b["frac"] * cell_world
	if recon_a.distance_to(origin_a) > tolerance:
		return false
	if recon_b.distance_to(origin_b) > tolerance:
		return false
	return true


static func clamp_sky_zoom(sky_zoom: float, params: Dictionary) -> float:
	var z_min := float(params.get("sky_zoom_min", 0.35))
	var z_max := float(params.get("sky_zoom_max", 2.5))
	return clampf(sky_zoom, z_min, z_max)


## Stable FNV-1a 32-bit hash of a UTF-8 string, returned as a float seed for shaders.
static func seed_for_sky_key(sky_key: String) -> float:
	var key := sky_key.strip_edges()
	if key.is_empty():
		key = DEFAULT_SKY_KEY
	var hash_val := FNV_OFFSET
	var bytes := key.to_utf8_buffer()
	for i in bytes.size():
		hash_val = int((hash_val ^ int(bytes[i])) * FNV_PRIME) & 0xFFFFFFFF
	# Keep in a comfortable float mantissa range; never zero.
	var seed_f := float(hash_val % 2147483647)
	if seed_f < 1.0:
		seed_f = 1.0
	return seed_f


static func sky_key_for_sector(catalog: Catalog, sector_id: String) -> String:
	if catalog == null or sector_id.strip_edges().is_empty():
		return DEFAULT_SKY_KEY
	if VolatileTranslation.is_volatile_sector_id(sector_id):
		return DEEP_SPACE_SKY_KEY
	if not catalog.sectors_by_id.has(sector_id):
		return DEFAULT_SKY_KEY
	var sector: SectorDef = catalog.sectors_by_id[sector_id]
	if sector == null:
		return DEFAULT_SKY_KEY
	var system := sector.star_system.strip_edges()
	if system.is_empty():
		return DEFAULT_SKY_KEY
	return system


static func sky_key_for_volatile(catalog: Catalog, source_sector_id: String) -> String:
	if catalog == null or source_sector_id.strip_edges().is_empty():
		return DEEP_SPACE_SKY_KEY
	if not catalog.sectors_by_id.has(source_sector_id):
		return DEEP_SPACE_SKY_KEY
	var sector: SectorDef = catalog.sectors_by_id[source_sector_id]
	if sector == null:
		return DEEP_SPACE_SKY_KEY
	var system := sector.star_system.strip_edges()
	if system.is_empty():
		return DEEP_SPACE_SKY_KEY
	return system

extends Node2D

const PLANET_SHADER := preload("res://shaders/planet_backdrop.gdshader")
const SurfaceLabels := preload("res://scripts/presentation/planet_surface_labels.gd")

const VIEWPORT_SIZE_HIGH := 1024
const VIEWPORT_SIZE_FLIGHT := 512
const SPHERE_RADIAL_SEGMENTS := 48
const SPHERE_RINGS := 24
const VIEWPORT_RENDER_INTERVAL_HIGH := 0.1
const VIEWPORT_RENDER_INTERVAL_FLIGHT := 0.2
const SPHERE_RADIUS := 1.0
const ICOSPHERE_SUBDIVISIONS := 4
const IRREGULAR_AMPLITUDE_MIN := 0.08
const IRREGULAR_AMPLITUDE_MAX := 0.25
const CAMERA_DISTANCE := 3.2
const STAR_NEAR_RADIUS := 7000.0
const STAR_FAR_RADIUS := 12000.0
const SUN_Z_NEAR := 0.55
const SUN_Z_FAR := 0.0
const DEFAULT_ATMOSPHERE_STRENGTH := 0.0

var _viewport: SubViewport
var _planet_root: Node3D
var _material: ShaderMaterial
var _sprite: Sprite2D
var _spin_period: float = 600.0
var _auto_spin_enabled: bool = true
var _auto_spin_yaw: float = 0.0
var _inspection_yaw: float = 0.0
var _inspection_pitch: float = 0.0
var _viewport_render_accum: float = 0.0
var _diameter: float = 2000.0
var _viewport_size: int = VIEWPORT_SIZE_FLIGHT
var _viewport_render_interval: float = VIEWPORT_RENDER_INTERVAL_FLIGHT
var _anchors: Array = []

const INSPECTION_PITCH_LIMIT := deg_to_rad(85.0)


func configure(
	planet_data: Dictionary,
	sector_id: String = "",
	surface_camp_names: Array = [],
	slot_position: Variant = null,
	slot_z_index: int = -50,
	load_surface_labels: bool = true,
	high_quality_render: bool = false
) -> void:
	_diameter = float(planet_data.get("diameter", 2000.0))
	if high_quality_render:
		_viewport_size = VIEWPORT_SIZE_HIGH
		_viewport_render_interval = VIEWPORT_RENDER_INTERVAL_HIGH
	else:
		_viewport_size = VIEWPORT_SIZE_FLIGHT
		_viewport_render_interval = VIEWPORT_RENDER_INTERVAL_FLIGHT
	var tint := Color(str(planet_data.get("modulate", "#ffffff")))
	_anchors = []
	if load_surface_labels:
		var night_path := str(planet_data.get("night_lights", ""))
		_anchors = SurfaceLabels.load_anchors(SurfaceLabels.habitations_path_for_night(night_path))
		if _anchors.is_empty() and not surface_camp_names.is_empty():
			var sid := sector_id if not sector_id.is_empty() else "planet"
			_anchors = SurfaceLabels.synthetic_anchors(sid, surface_camp_names)

	if planet_data.has("rotation_period_seconds"):
		_spin_period = maxf(float(planet_data.get("rotation_period_seconds")), 1.0)
	else:
		var seed_id := sector_id if not sector_id.is_empty() else "planet"
		var hash_value := absi(seed_id.hash())
		_spin_period = lerpf(480.0, 1200.0, float(hash_value % 10000) / 10000.0)

	_auto_spin_yaw = randf() * TAU
	_inspection_yaw = 0.0
	_inspection_pitch = 0.0

	if slot_position is Vector2:
		position = slot_position
	else:
		position = Vector2.ZERO
	z_index = slot_z_index
	process_mode = Node.PROCESS_MODE_PAUSABLE

	_build_viewport_scene(planet_data, tint, sector_id)
	_apply_planet_rotation()
	_sprite.scale = Vector2.ONE * (_diameter / float(_viewport_size))
	_sprite.modulate = Color.WHITE
	_request_viewport_render()


static func irregular_shape_seed(sector_id: String) -> float:
	var seed_id := sector_id if not sector_id.is_empty() else "planet"
	return float(absi(seed_id.hash()) % 100000) / 1000.0


static func irregular_amplitude(sector_id: String) -> float:
	var seed_id := sector_id if not sector_id.is_empty() else "planet"
	var mix := absi((seed_id + ":irregular_amp").hash())
	var t := float(mix % 10000) / 10000.0
	return lerpf(IRREGULAR_AMPLITUDE_MIN, IRREGULAR_AMPLITUDE_MAX, t)


static func uses_irregular_renderer(planet_data: Dictionary) -> bool:
	return (
		str(planet_data.get("renderer", "textured")).strip_edges().to_lower() == "irregular"
	)


func _build_viewport_scene(planet_data: Dictionary, tint: Color, sector_id: String) -> void:
	if _viewport != null:
		_viewport.queue_free()
		_viewport = null
	if _sprite != null:
		_sprite.queue_free()
		_sprite = null

	_viewport = SubViewport.new()
	_viewport.name = "PlanetViewport"
	_viewport.size = Vector2i(_viewport_size, _viewport_size)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.disable_3d = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.08, 0.10, 0.14)
	env.ambient_light_energy = 0.15
	world_env.environment = env
	_viewport.add_child(world_env)

	var scene_root := Node3D.new()
	scene_root.name = "PlanetScene"
	_viewport.add_child(scene_root)

	var camera := Camera3D.new()
	camera.name = "PlanetCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(0.0, 0.0, CAMERA_DISTANCE)
	camera.rotation_degrees = Vector3.ZERO
	camera.size = SurfaceLabels.CAMERA_VIEW_HEIGHT
	camera.near = 0.05
	camera.far = 100.0
	camera.current = true
	scene_root.add_child(camera)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-35.0, 42.0, 0.0)
	sun.light_energy = 0.0
	sun.visible = false
	scene_root.add_child(sun)

	_planet_root = Node3D.new()
	_planet_root.name = "PlanetRoot"
	scene_root.add_child(_planet_root)

	_material = ShaderMaterial.new()
	_material.shader = PLANET_SHADER
	_material.set_shader_parameter("planet_tint", tint)
	_material.set_shader_parameter("use_albedo_map", 0.0)
	_material.set_shader_parameter("use_night_lights", 0.0)
	_apply_optional_textures(planet_data)
	_material.set_shader_parameter(
		"atmosphere_strength",
		resolve_atmosphere_strength(planet_data)
	)
	_material.set_shader_parameter("sun_intensity", 1.0)
	_material.set_shader_parameter("display_exposure", PlanetExposure.display_exposure(1.0))
	_material.set_shader_parameter("sun_color", Vector3(1.0, 0.98, 0.94))

	var irregular := uses_irregular_renderer(planet_data)
	_material.set_shader_parameter("use_irregular", 1.0 if irregular else 0.0)
	_material.set_shader_parameter("irregular_amplitude", irregular_amplitude(sector_id))
	_material.set_shader_parameter("shape_seed", irregular_shape_seed(sector_id))

	var planet_mesh: Mesh
	if irregular:
		planet_mesh = IcosphereMesh.build(SPHERE_RADIUS, ICOSPHERE_SUBDIVISIONS)
	else:
		var sphere_mesh := SphereMesh.new()
		sphere_mesh.radius = SPHERE_RADIUS
		sphere_mesh.height = SPHERE_RADIUS * 2.0
		sphere_mesh.radial_segments = SPHERE_RADIAL_SEGMENTS
		sphere_mesh.rings = SPHERE_RINGS
		planet_mesh = sphere_mesh

	var sphere := MeshInstance3D.new()
	sphere.name = "PlanetSphere"
	sphere.mesh = planet_mesh
	sphere.material_override = _material
	_planet_root.add_child(sphere)

	_sprite = Sprite2D.new()
	_sprite.name = "PlanetSprite"
	_sprite.centered = true
	_sprite.texture = _viewport.get_texture()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_sprite)


func _apply_optional_textures(planet_data: Dictionary) -> void:
	if _material == null:
		return

	if planet_data.has("albedo"):
		var albedo_path := str(planet_data.get("albedo", ""))
		if not albedo_path.is_empty() and ResourceLoader.exists(albedo_path):
			var albedo_tex := load(albedo_path) as Texture2D
			if albedo_tex != null:
				_material.set_shader_parameter("albedo_map", albedo_tex)
				_material.set_shader_parameter("use_albedo_map", 1.0)

	if planet_data.has("night_lights"):
		var night_path := str(planet_data.get("night_lights", ""))
		if not night_path.is_empty() and ResourceLoader.exists(night_path):
			var night_tex := load(night_path) as Texture2D
			if night_tex != null:
				_material.set_shader_parameter("night_lights", night_tex)
				_material.set_shader_parameter("use_night_lights", 1.0)


static func resolve_atmosphere_strength(planet_data: Dictionary) -> float:
	if not planet_data.has("atmosphere_strength"):
		return DEFAULT_ATMOSPHERE_STRENGTH
	var value: Variant = planet_data.get("atmosphere_strength")
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return DEFAULT_ATMOSPHERE_STRENGTH
	return clampf(float(value), 0.0, 2.0)


## Irradiance index at orbit: stellar luminosity in solar units divided by heliocentric distance squared.
static func irradiance_index(stellar_luminosity: float, distance_au: float) -> float:
	var au := maxf(distance_au, 0.01)
	return stellar_luminosity / (au * au)


static func sun_direction_3d_from_star(world_direction: Vector2) -> Vector3:
	var star_radius := world_direction.length()
	var direction := world_direction
	if star_radius < 0.001:
		direction = Vector2(1.0, 0.0)
		star_radius = STAR_NEAR_RADIUS
	direction = direction.normalized()
	var distance_t := pow(
		inverse_lerp(STAR_NEAR_RADIUS, STAR_FAR_RADIUS, star_radius),
		1.35
	)
	var sun_z := lerpf(SUN_Z_NEAR, SUN_Z_FAR, distance_t)
	return Vector3(direction.x, -direction.y, sun_z).normalized()


## Screen-space sun for canvas disc shaders (Godot Y down). Uses the same 2D sky bearing as [set_sun]
## (pass the primary star world position from the play origin), with no depth tilt so parent discs
## do not read as bottom-lit.
static func sun_direction_canvas_from_star(world_direction: Vector2) -> Vector3:
	var direction := world_direction
	if direction.length() < 0.001:
		direction = Vector2(1.0, 0.0)
	else:
		direction = direction.normalized()
	return Vector3(direction.x, direction.y, 0.0)


func set_sun(world_direction: Vector2, star_color: Color, intensity: float) -> void:
	if _material == null:
		return
	var sun_3d := sun_direction_3d_from_star(world_direction)
	_material.set_shader_parameter("sun_direction", sun_3d)
	_material.set_shader_parameter(
		"sun_color",
		Vector3(star_color.r, star_color.g, star_color.b)
	)
	_material.set_shader_parameter("sun_intensity", maxf(intensity, 0.0))
	_material.set_shader_parameter("display_exposure", PlanetExposure.display_exposure(intensity))
	_request_viewport_render()


func visible_surface_labels() -> Array:
	if _anchors.is_empty():
		return []
	var yaw := _inspection_yaw + _auto_spin_yaw
	var origin := global_position
	var labels: Array = []
	for anchor_variant in _anchors:
		if typeof(anchor_variant) != TYPE_DICTIONARY:
			continue
		var anchor: Dictionary = anchor_variant
		var offset: Variant = SurfaceLabels.project_offset(
			anchor["local"],
			_inspection_pitch,
			yaw,
			_diameter
		)
		if typeof(offset) != TYPE_VECTOR2:
			continue
		labels.append({
			"name": str(anchor.get("name", "")),
			"position": origin + (offset as Vector2),
		})
	return labels


func set_auto_spin_enabled(enabled: bool) -> void:
	_auto_spin_enabled = enabled


func add_inspection_rotation(yaw_delta: float, pitch_delta: float) -> void:
	_inspection_yaw += yaw_delta
	_inspection_pitch = clampf(
		_inspection_pitch + pitch_delta,
		-INSPECTION_PITCH_LIMIT,
		INSPECTION_PITCH_LIMIT
	)
	_apply_planet_rotation()
	_request_viewport_render()


func _request_viewport_render() -> void:
	if _viewport == null or not is_instance_valid(_viewport):
		return
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _apply_planet_rotation() -> void:
	if _planet_root == null:
		return
	_planet_root.rotation = Vector3(
		_inspection_pitch,
		_inspection_yaw + _auto_spin_yaw,
		0.0
	)


func _process(delta: float) -> void:
	if _planet_root == null or _spin_period <= 0.0:
		return
	if get_tree().paused:
		return
	if _auto_spin_enabled:
		_auto_spin_yaw = fposmod(_auto_spin_yaw + TAU / _spin_period * delta, TAU)
	_apply_planet_rotation()
	_viewport_render_accum += delta
	if _viewport_render_accum >= _viewport_render_interval:
		_viewport_render_accum = fmod(_viewport_render_accum, _viewport_render_interval)
		_request_viewport_render()

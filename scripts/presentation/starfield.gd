extends CanvasLayer

const SHADER := preload("res://shaders/starfield.gdshader")
const ParamsScript := preload("res://scripts/presentation/starfield_params.gd")
const ProjectionScript := preload("res://scripts/presentation/starfield_projection.gd")

const SKY_LAYER := -100

var _camera: Camera2D
var _quad: ColorRect
var _material: ShaderMaterial
var _noise_tex: Texture2D
var _params: Dictionary = {}
var _field_seed: float = 1.0
var _sky_key: String = "default"
var _sky_zoom: float = 1.0
var _tint: Color = Color.WHITE
var _unspace_mode: bool = false
var _frame_connected: bool = false
var _layer_mask: Dictionary = {
	"haze": 1.0,
	"faint": 1.0,
	"mid": 1.0,
	"bright": 1.0,
	"highlight": 1.0,
	"band": 1.0,
}
var _debug_grid: bool = false


func _ready() -> void:
	layer = SKY_LAYER
	follow_viewport_enabled = false
	_noise_tex = _build_density_noise()
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"density_noise", _noise_tex)

	_quad = ColorRect.new()
	_quad.name = "Sky"
	_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quad.material = _material
	_quad.color = Color.WHITE
	add_child(_quad)
	_quad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	apply_preset(ParamsScript.default_preset_id())
	_apply_modulate()
	_connect_frame()
	_push_view_uniforms()


func _exit_tree() -> void:
	_disconnect_frame()


func bind_camera(camera: Camera2D) -> void:
	_camera = camera
	_push_view_uniforms()


func apply_preset(preset_id: StringName) -> void:
	_params = ParamsScript.preset(preset_id)
	_push_param_uniforms()


func get_params() -> Dictionary:
	return _params.duplicate(true)


func set_params(params: Dictionary) -> void:
	_params = ParamsScript.merge_with_defaults(params)
	_push_param_uniforms()


func get_sky_key() -> String:
	return _sky_key


func set_sky_key(sky_key: String) -> void:
	_sky_key = sky_key.strip_edges()
	if _sky_key.is_empty():
		_sky_key = ProjectionScript.DEFAULT_SKY_KEY
	_field_seed = ProjectionScript.seed_for_sky_key(_sky_key)
	_push_param_uniforms()


func set_field_seed(seed_value: float) -> void:
	_field_seed = maxf(seed_value, 1.0)
	_push_param_uniforms()


func get_field_seed() -> float:
	return _field_seed


func set_sky_zoom(sky_zoom: float) -> void:
	_sky_zoom = ProjectionScript.clamp_sky_zoom(sky_zoom, _params)
	_push_view_uniforms()


func get_sky_zoom() -> float:
	return _sky_zoom


func set_tint(color: Color) -> void:
	_tint = color
	_unspace_mode = false
	_apply_modulate()
	_push_param_uniforms()


func reset_tint() -> void:
	set_tint(Color.WHITE)


func set_unspace_mode(active: bool) -> void:
	_unspace_mode = active
	_apply_modulate()
	_push_param_uniforms()


func is_unspace_mode() -> bool:
	return _unspace_mode


func set_layer_enabled(layer_name: String, enabled: bool) -> void:
	if not _layer_mask.has(layer_name):
		return
	_layer_mask[layer_name] = 1.0 if enabled else 0.0
	_push_layer_masks()


func set_debug_grid(enabled: bool) -> void:
	_debug_grid = enabled
	if _material != null:
		_material.set_shader_parameter(&"layer_debug_grid", 1.0 if enabled else 0.0)


func _apply_modulate() -> void:
	if _quad == null:
		return
	if _unspace_mode:
		_quad.modulate = Color(0.55, 0.5, 0.7, 1.0)
	else:
		_quad.modulate = _tint


func _connect_frame() -> void:
	if _frame_connected:
		return
	RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)
	_frame_connected = true


func _disconnect_frame() -> void:
	if not _frame_connected:
		return
	if RenderingServer.frame_pre_draw.is_connected(_on_frame_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_on_frame_pre_draw)
	_frame_connected = false


func _on_frame_pre_draw() -> void:
	_push_view_uniforms()


func _push_param_uniforms() -> void:
	if _material == null:
		return
	ParamsScript.apply_to_material(_material, _params, _field_seed, _unspace_mode)
	_push_layer_masks()
	if _material != null:
		_material.set_shader_parameter(&"layer_debug_grid", 1.0 if _debug_grid else 0.0)


func _push_layer_masks() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"layer_haze_on", float(_layer_mask.get("haze", 1.0)))
	_material.set_shader_parameter(&"layer_faint_on", float(_layer_mask.get("faint", 1.0)))
	_material.set_shader_parameter(&"layer_mid_on", float(_layer_mask.get("mid", 1.0)))
	_material.set_shader_parameter(&"layer_bright_on", float(_layer_mask.get("bright", 1.0)))
	_material.set_shader_parameter(&"layer_highlight_on", float(_layer_mask.get("highlight", 1.0)))
	_material.set_shader_parameter(&"layer_band_on", float(_layer_mask.get("band", 1.0)))


func _push_view_uniforms() -> void:
	if _material == null:
		return
	var centre := Vector2.ZERO
	var zoom := ParamsScript.FLIGHT_ZOOM
	if _camera != null and is_instance_valid(_camera):
		centre = _camera.get_screen_center_position()
		zoom = maxf(_camera.zoom.x, 0.0001)
	var viewport := get_viewport()
	var vp_size := Vector2(1920.0, 1080.0)
	if viewport != null:
		vp_size = viewport.get_visible_rect().size
	_material.set_shader_parameter(&"camera_world", centre)
	_material.set_shader_parameter(&"viewport_size", vp_size)
	_material.set_shader_parameter(&"camera_zoom", zoom)
	_material.set_shader_parameter(&"sky_zoom", _sky_zoom)


func _build_density_noise(texture_size: int = 512) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 90210
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.018
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5
	var image := noise.get_seamless_image(texture_size, texture_size, false, false, 0.1)
	image.convert(Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(image)

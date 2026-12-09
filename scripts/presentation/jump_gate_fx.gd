class_name JumpGateFx
extends Node2D

## Presentation sparkle on the two-circle jump-gate sprite: breathe, plasma halo, arcs.

const OUTER_RADIUS := 110.0
const INNER_RADIUS := 65.0
const ARC_SEGMENTS := 5
const ARC_REFRESH_SEC := 0.18
const PULSE_PERIOD := 2.4

var _visual: Sprite2D
var _base_scale: Vector2 = Vector2.ONE
var _base_modulate: Color = Color.WHITE
var _pulse_phase: float = 0.0
var _arc_timer: float = 0.0
var _arcs: Array = []
var _rng := RandomNumberGenerator.new()
var _pulse: float = 0.0


func _ready() -> void:
	z_as_relative = true
	z_index = 2
	_visual = get_parent().get_node_or_null("Visual") as Sprite2D
	if _visual != null:
		_base_scale = _visual.scale
		_base_modulate = _visual.modulate
	_rng.randomize()
	_pulse_phase = _rng.randf_range(0.0, TAU)
	_rebuild_arcs()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_pulse_phase = fmod(_pulse_phase + delta * TAU / PULSE_PERIOD, TAU)
	_pulse = 0.5 + 0.5 * sin(_pulse_phase)
	if _visual != null and is_instance_valid(_visual):
		var breathe := 1.0 + 0.035 * _pulse
		_visual.scale = _base_scale * breathe
		var tint := _base_modulate
		tint = tint.lightened(0.08 * _pulse)
		tint.a = _base_modulate.a
		_visual.modulate = tint
	_arc_timer -= delta
	if _arc_timer <= 0.0:
		_arc_timer = lerpf(ARC_REFRESH_SEC * 1.35, ARC_REFRESH_SEC * 0.55, _pulse)
		_rebuild_arcs()
	queue_redraw()


func _rebuild_arcs() -> void:
	_arcs.clear()
	var arc_count := 2 + _rng.randi_range(0, 2)
	for _i in range(arc_count):
		var on_outer := _rng.randf() < 0.55
		var radius := OUTER_RADIUS if on_outer else INNER_RADIUS
		radius += _rng.randf_range(-4.0, 6.0)
		var start_angle := _rng.randf_range(0.0, TAU)
		var span := _rng.randf_range(0.28, 0.95)
		var points := PackedVector2Array()
		for seg in range(ARC_SEGMENTS + 1):
			var t := float(seg) / float(ARC_SEGMENTS)
			var angle := start_angle + span * t
			var wobble := 0.0
			if seg > 0 and seg < ARC_SEGMENTS:
				wobble = _rng.randf_range(-7.0, 7.0)
			points.append(Vector2(cos(angle), sin(angle)) * (radius + wobble))
		_arcs.append(points)


func _draw() -> void:
	var pulse := _pulse
	var glow_outer := Color(0.55, 0.72, 1.0, 0.08 + 0.14 * pulse)
	var glow_mid := Color(0.72, 0.82, 1.0, 0.06 + 0.12 * pulse)
	var glow_inner := Color(0.85, 0.92, 1.0, 0.05 + 0.10 * pulse)
	draw_arc(Vector2.ZERO, OUTER_RADIUS + 10.0, 0.0, TAU, 64, glow_outer, 18.0, true)
	draw_arc(Vector2.ZERO, OUTER_RADIUS, 0.0, TAU, 64, glow_mid, 10.0, true)
	draw_arc(
		Vector2.ZERO,
		(OUTER_RADIUS + INNER_RADIUS) * 0.5,
		0.0,
		TAU,
		48,
		glow_mid,
		(OUTER_RADIUS - INNER_RADIUS) * 0.55,
		true
	)
	draw_arc(Vector2.ZERO, INNER_RADIUS, 0.0, TAU, 48, glow_inner, 8.0, true)

	var core := Color(0.82, 0.94, 1.0, 0.35 + 0.45 * pulse)
	var halo := Color(0.45, 0.55, 1.0, 0.18 + 0.28 * pulse)
	for arc_variant in _arcs:
		if typeof(arc_variant) != TYPE_PACKED_VECTOR2_ARRAY:
			continue
		var points: PackedVector2Array = arc_variant
		if points.size() < 2:
			continue
		draw_polyline(points, halo, 5.0, true)
		draw_polyline(points, core, 1.8, true)

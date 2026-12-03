class_name HyperdriveTransitFx
extends Node2D

const DURATION := 1.5

enum Mode { ENTRY, EXIT }

var _age: float = 0.0
var _mode: Mode = Mode.ENTRY
var _on_complete: Callable = Callable()
var _hull: CanvasItem


static func play_entry(parent: Node2D, hull: CanvasItem, on_complete: Callable = Callable()) -> void:
	if parent == null or not is_instance_valid(parent):
		if on_complete.is_valid():
			on_complete.call()
		return
	var fx := HyperdriveTransitFx.new()
	fx._mode = Mode.ENTRY
	fx._hull = hull
	fx._on_complete = on_complete
	fx.z_index = 12
	parent.add_child(fx)
	if hull != null and is_instance_valid(hull):
		var tint := hull.modulate
		tint.a = 0.0
		hull.modulate = tint


static func play_exit(parent: Node2D, hull: CanvasItem, on_complete: Callable = Callable()) -> bool:
	if parent == null or not is_instance_valid(parent):
		if on_complete.is_valid():
			on_complete.call()
		return false
	var fx := HyperdriveTransitFx.new()
	fx._mode = Mode.EXIT
	fx._hull = hull
	fx._on_complete = on_complete
	fx.z_index = 12
	parent.add_child(fx)
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	var t := clampf(_age / DURATION, 0.0, 1.0)
	if _hull != null and is_instance_valid(_hull):
		match _mode:
			Mode.ENTRY:
				var tint := _hull.modulate
				tint.a = smoothstep(0.72, 1.0, t)
				_hull.modulate = tint
			Mode.EXIT:
				var tint := _hull.modulate
				tint.a = 1.0 - smoothstep(0.15, 0.85, t)
				_hull.modulate = tint
	if _age >= DURATION:
		if _hull != null and is_instance_valid(_hull):
			var tint := _hull.modulate
			tint.a = 1.0
			_hull.modulate = tint
		if _on_complete.is_valid():
			_on_complete.call()
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / DURATION, 0.0, 1.0)
	var fade := 1.0 - t * 0.35
	var core := Color(0.55, 0.82, 1.0, 0.75 * fade)
	var ring := Color(0.35, 0.95, 0.88, 0.55 * fade)
	var radius: float
	match _mode:
		Mode.ENTRY:
			radius = lerpf(220.0, 18.0, smoothstep(0.0, 1.0, t))
		Mode.EXIT:
			radius = lerpf(22.0, 260.0, smoothstep(0.0, 1.0, t))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, ring, 3.5)
	draw_arc(Vector2.ZERO, radius * 0.82, 0.0, TAU, 72, core, 1.5)
	draw_circle(Vector2.ZERO, maxf(4.0, radius * 0.08), core)

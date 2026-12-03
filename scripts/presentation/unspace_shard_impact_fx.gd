class_name UnspaceShardImpactFx
extends Node2D

const DURATION := 0.38
const FRAGMENT_COUNT := 10

var _age: float = 0.0
var _dirs: PackedVector2Array = PackedVector2Array()
var _speeds: PackedFloat32Array = PackedFloat32Array()
var _shattered: bool = true


static func spawn(parent: Node2D, world_pos: Vector2, approach_vel: Vector2, shattered: bool) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var fx := UnspaceShardImpactFx.new()
	fx._shattered = shattered
	fx._seed_fragments(approach_vel)
	fx.global_position = world_pos
	fx.z_index = 8
	parent.add_child(fx)


func _seed_fragments(approach_vel: Vector2) -> void:
	var bias := Vector2.ZERO
	if approach_vel.length_squared() > 1.0:
		bias = -approach_vel.normalized()
	for i in FRAGMENT_COUNT:
		var angle := (TAU / float(FRAGMENT_COUNT)) * float(i) + randf_range(-0.2, 0.2)
		var dir := Vector2.from_angle(angle)
		if bias.length_squared() > 0.01:
			dir = (dir + bias * 0.55).normalized()
		_dirs.append(dir)
		var speed := randf_range(90.0, 220.0) if _shattered else randf_range(40.0, 110.0)
		_speeds.append(speed)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / DURATION, 0.0, 1.0)
	var fade := 1.0 - t
	var core := Color(0.88, 0.98, 1.0, 0.85 * fade)
	var spark := Color(0.72, 0.55, 1.0, 0.55 * fade)
	draw_circle(Vector2.ZERO, lerpf(6.0, 18.0, t) * fade, core)
	for i in _dirs.size():
		var dir: Vector2 = _dirs[i]
		var dist := float(_speeds[i]) * t * 0.12
		var tip := dir * dist
		draw_line(Vector2.ZERO, tip, spark, lerpf(3.0, 1.0, t))
		draw_circle(tip, lerpf(4.0, 1.0, t) * fade, core)
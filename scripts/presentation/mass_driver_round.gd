extends Area2D

const BallisticHitScript := preload("res://scripts/presentation/ballistic_hit.gd")
const WeaponAttributionScript := preload("res://scripts/presentation/weapon_attribution.gd")
const WarheadBlast := preload("res://scripts/presentation/warhead_blast.gd")
const ROUND_RADIUS := 5.0
const ROUND_COLOR := Color(1.0, 0.7, 0.27, 1.0)
const ROUND_OUTLINE := Color(1.0, 0.55, 0.2, 1.0)
const PLASMA_COLOR := Color(0.95, 0.35, 1.0, 1.0)
const PLASMA_OUTLINE := Color(0.75, 0.2, 0.95, 1.0)
const SCATTER_COLOR := Color(0.85, 0.82, 0.75, 1.0)
const SCATTER_OUTLINE := Color(0.55, 0.5, 0.45, 1.0)
const DEFAULT_SOLID_MASK := 2
const NPC_MASK := 16
const DEFAULT_WEAPON_MASK := DEFAULT_SOLID_MASK | NPC_MASK
const SPAWN_SKIN := 6.0
const SCENE_PATH := "res://scenes/world/mass_driver_round.tscn"

static var _packed_scene: PackedScene

var _velocity := Vector2.ZERO
var _muzzle_speed: float = 1000.0
var _max_range: float = 1200.0
var _delivery_type := "ballistic"
var _packets: Dictionary = {}
var _traveled: float = 0.0
var _collision_mask: int = DEFAULT_WEAPON_MASK
var _exclude: Array = []
var _shooter: Node = null
var _hit_context: WeaponHitContext
var _visual_variant := "mass_driver"
var _pd_track := PointDefenceTrack.new()


static func spawn(
	parent: Node2D,
	origin: Vector2,
	direction: Vector2,
	speed: float,
	max_range: float,
	delivery_type: String,
	packets: Dictionary,
	collision_mask: int = DEFAULT_WEAPON_MASK,
	exclude: Array = [],
	inherited_velocity: Vector2 = Vector2.ZERO,
	shooter: Node = null,
	visual_variant: String = ""
) -> void:
	if _packed_scene == null:
		_packed_scene = load(SCENE_PATH) as PackedScene
	var scene := _packed_scene
	if scene == null:
		push_error("Missing mass driver round scene.")
		return

	var round := scene.instantiate()
	if round == null:
		push_error("Failed to instantiate mass driver round.")
		return

	parent.add_child(round)
	if round.has_method("configure"):
		round.configure(
			origin,
			direction,
			speed,
			max_range,
			delivery_type,
			packets,
			collision_mask,
			exclude,
			inherited_velocity,
			shooter,
			visual_variant
		)


func configure(
	origin: Vector2,
	direction: Vector2,
	speed: float,
	max_range: float,
	delivery_type: String,
	packets: Dictionary,
	collision_mask: int = DEFAULT_WEAPON_MASK,
	exclude: Array = [],
	inherited_velocity: Vector2 = Vector2.ZERO,
	shooter: Node = null,
	visual_variant: String = ""
) -> void:
	_muzzle_speed = speed
	_velocity = direction.normalized() * speed + inherited_velocity
	_max_range = max_range
	_delivery_type = delivery_type
	_packets = packets.duplicate(true)
	_collision_mask = collision_mask
	_exclude = exclude
	_shooter = shooter
	_hit_context = WeaponAttributionScript.capture(shooter)
	_visual_variant = visual_variant
	if _visual_variant.is_empty():
		_visual_variant = "plasma" if delivery_type == "plasma" else "mass_driver"
	var travel_dir := _velocity.normalized() if _velocity.length_squared() > 1.0 else direction.normalized()
	global_position = origin + travel_dir * SPAWN_SKIN
	if _velocity.length_squared() > 1.0:
		rotation = _velocity.angle() + PI / 2.0
	else:
		rotation = direction.angle() + PI / 2.0
	PointDefenceTrack.join_if_interceptable(self, _delivery_type)
	queue_redraw()


func point_defence_track() -> PointDefenceTrack:
	return _pd_track


func threat_velocity() -> Vector2:
	return _velocity


func _ready() -> void:
	monitoring = true
	body_entered.connect(_on_body_entered)
	queue_redraw()


func _draw() -> void:
	var fill := ROUND_COLOR
	var outline := ROUND_OUTLINE
	var radius := ROUND_RADIUS
	match _visual_variant:
		"plasma":
			fill = PLASMA_COLOR
			outline = PLASMA_OUTLINE
			radius = ROUND_RADIUS + 1.0
		"scatter_pellet":
			fill = SCATTER_COLOR
			outline = SCATTER_OUTLINE
			radius = ROUND_RADIUS * 0.75
	draw_circle(Vector2.ZERO, radius, fill)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 16, outline, 1.5)


func _physics_process(delta: float) -> void:
	if _pd_track.tick(delta):
		_destroy_by_point_defence()
		return

	var range_step := _velocity.length() * delta
	var next_traveled := _traveled + range_step
	if next_traveled >= _max_range:
		queue_free()
		return

	var from := global_position
	var to := from + _velocity * delta
	var hit := _sweep(from, to)
	if not hit.is_empty():
		global_position = hit.position
		_resolve_impact(hit.collider)
		return

	global_position = to
	_traveled = next_traveled


func _resolve_impact(collider: Object) -> void:
	if is_queued_for_deletion():
		return
	if _pd_track.intercepted:
		_destroy_by_point_defence()
		return
	BallisticHitScript.apply(
		collider,
		_delivery_type,
		_packets,
		_shooter,
		_velocity,
		_hit_context,
		global_position,
		_pd_track.was_checked(collider)
	)
	queue_free()


func _destroy_by_point_defence() -> void:
	if is_queued_for_deletion():
		return
	var parent := get_parent()
	if parent != null and parent is Node2D:
		WarheadBlast.spawn(parent as Node2D, global_position, true)
	remove_from_group(PointDefenceTrack.GROUP)
	queue_free()


func _sweep(from: Vector2, to: Vector2) -> Dictionary:
	return BallisticHitScript.sweep(
		get_world_2d().direct_space_state,
		from,
		to,
		_collision_mask,
		_exclude
	)


func _on_body_entered(body: Node) -> void:
	_resolve_impact(body)

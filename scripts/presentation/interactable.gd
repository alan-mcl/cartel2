extends Area2D
class_name Interactable

signal focus_changed(interactable: Interactable, focused: bool)

var definition: InteractableDef = null

var is_focused: bool = false
var is_consumed: bool = false

var _range_indicator_active: bool = false

@onready var _prompt: Label = $Prompt
@onready var _collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_update_prompt()


func get_title() -> String:
	return definition.title if definition != null else "Unknown"


func get_interaction_prompt() -> String:
	if not is_focused:
		return ""
	return _format_prompt_text()


func can_interact() -> bool:
	if definition == null or is_consumed:
		return false
	return true


func interact(session: GameSession, catalog: Catalog = null) -> String:
	if not can_interact() or session == null:
		return ""

	if definition.kind == InteractableDef.Kind.SALVAGE:
		if session.is_salvaged(definition.id):
			return session.inspect(definition)
		if session.salvage(definition, catalog):
			is_consumed = true
			_set_focused(false)
			_update_prompt()
			queue_redraw()
			AudioService.play_sfx_at("interaction.salvage", global_position)
			return session.player.last_log

	return session.inspect(definition)


func mark_consumed() -> void:
	is_consumed = true
	_set_focused(false)
	_update_prompt()
	_apply_range_ring_visibility()


func interaction_circle_world_radius() -> float:
	var collision := _collision_shape()
	if collision == null or collision.shape == null:
		return 90.0
	if not collision.shape is CircleShape2D:
		return 90.0
	var circle := collision.shape as CircleShape2D
	var shape_scale := maxf(collision.scale.x, collision.scale.y)
	var node_scale := maxf(global_scale.x, global_scale.y)
	return circle.radius * shape_scale * node_scale


func _collision_shape() -> CollisionShape2D:
	if _collision != null:
		return _collision
	return get_node_or_null("CollisionShape2D") as CollisionShape2D


func fit_range_octagon(sensor_world_radius: float) -> void:
	if _is_portal_kind():
		return
	var ring := _range_ring()
	if ring == null:
		return
	var world_radius := interaction_circle_world_radius() + maxf(sensor_world_radius, 0.0)
	var local_scale := maxf(global_scale.x, global_scale.y)
	if local_scale < 0.001:
		local_scale = 1.0
	var local_radius := world_radius / local_scale
	ring.points = _octagon_points(local_radius)


func set_range_indicator(active: bool) -> void:
	if _is_portal_kind():
		_range_indicator_active = false
		var ring := _range_ring()
		if ring != null:
			ring.visible = false
		return
	_range_indicator_active = active
	_apply_range_ring_visibility()


func _is_portal_kind() -> bool:
	return definition != null and definition.kind == InteractableDef.Kind.ARRIVE


static func _octagon_points(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	points.resize(9)
	for i in range(9):
		var angle := TAU * float(i) / 8.0
		points[i] = Vector2(cos(angle), sin(angle)) * radius
	return points


func _range_ring() -> Line2D:
	return get_node_or_null("RangeRing") as Line2D


func _apply_range_ring_visibility() -> void:
	var ring := _range_ring()
	if ring == null:
		return
	ring.visible = _range_indicator_active and not is_consumed


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_set_focused(true)


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_set_focused(false)


func _set_focused(value: bool) -> void:
	if is_focused == value:
		return
	is_focused = value
	focus_changed.emit(self, value)
	_update_prompt()


func _format_prompt_text() -> String:
	if is_consumed or definition == null:
		return ""
	match definition.kind:
		InteractableDef.Kind.SALVAGE:
			return "[E] Salvage %s" % definition.title
		InteractableDef.Kind.DOCK:
			return "[E] Dock %s" % definition.title
		InteractableDef.Kind.TRANSLATE:
			return "[E] Translate via %s" % definition.title
		InteractableDef.Kind.ARRIVE:
			return "[E] Emerge via %s" % definition.title
		_:
			return "[E] Inspect %s" % definition.title


func _update_prompt() -> void:
	if _prompt != null:
		_prompt.visible = false
		_prompt.text = ""


class_name PointDefenceTrack
extends RefCounted

const GROUP := "interceptable_round"

var intercepted := false
var _checked: Dictionary = {}
var _kill_pending := false
var _kill_delay := 0.0


static func join_if_interceptable(node: Node, delivery_type: String) -> void:
	if node == null:
		return
	if delivery_type in ShipCombat.PD_DELIVERIES:
		node.add_to_group(GROUP)


func was_checked(defender: Object) -> bool:
	if defender == null or not is_instance_valid(defender):
		return false
	return _checked.has(defender.get_instance_id())


func mark_checked(defender: Object) -> void:
	if defender == null or not is_instance_valid(defender):
		return
	_checked[defender.get_instance_id()] = true


func schedule_kill(delay: float) -> void:
	intercepted = true
	_kill_pending = true
	_kill_delay = maxf(0.0, delay)


func tick(delta: float) -> bool:
	if not _kill_pending:
		return false
	_kill_delay -= delta
	return _kill_delay <= 0.0

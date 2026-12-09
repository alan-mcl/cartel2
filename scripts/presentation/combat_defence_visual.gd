class_name CombatDefenceVisual
extends Node2D

const PointDefencePellet := preload("res://scripts/presentation/point_defence_pellet.gd")
const FLASH_DURATION := 0.35
const PD_SHOTS_PER_SEC := 16.0
const PD_KILL_VOLLEY := 3

var _assembled: AssembledShip
var _combat_state: ShipCombatState
var _owner_ship: Node = null
var _flash_time := 0.0
var _flash_kind := ""
var _flash_shield_type := ""
var _hull_radius := 42.0
var _pd_shot_accum := 0.0


func bind_ship(assembled: AssembledShip, combat_state: ShipCombatState, hull_radius: float = 42.0) -> void:
	_assembled = assembled
	_combat_state = combat_state
	_hull_radius = hull_radius
	queue_redraw()


func bind_owner(ship: Node) -> void:
	_owner_ship = ship


func play_hit_layers(layers: Dictionary) -> void:
	if layers.is_empty():
		return
	if bool(layers.get("point_defence_intercepted", false)):
		_start_flash("point_defence", "")
		return
	var shield_hits: Array = layers.get("shield_hits", [])
	if not shield_hits.is_empty():
		var hit: Dictionary = shield_hits[0]
		_start_flash("shield", str(hit.get("shield_type", "deflector")))
		return
	if float(layers.get("cyber_defence_absorbed", 0.0)) > 0.0:
		_start_flash("cyber_defence", "")
		return
	var armour: Dictionary = layers.get("armour_absorbed", {})
	if not armour.is_empty():
		_start_flash("armour", "")


func _start_flash(kind: String, shield_type: String) -> void:
	_flash_kind = kind
	_flash_shield_type = shield_type
	_flash_time = FLASH_DURATION
	queue_redraw()


func _process(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time = maxf(0.0, _flash_time - delta)
		queue_redraw()
	elif _assembled != null:
		queue_redraw()
	_tick_point_defence(delta)


func _physics_process(_delta: float) -> void:
	_engage_threats()


func _owner_pd_active() -> bool:
	if _owner_ship == null or not is_instance_valid(_owner_ship):
		return false
	if not _owner_ship.has_method("point_defence_active"):
		return false
	return bool(_owner_ship.call("point_defence_active"))


func _engage_threats() -> void:
	if not _owner_pd_active():
		return
	if not _owner_ship.has_method("roll_point_defence"):
		return
	var tree := _defence_tree()
	if tree == null:
		return
	var hull_pos: Vector2 = _owner_ship.global_position
	var hull_vel := Vector2.ZERO
	if "velocity" in _owner_ship:
		hull_vel = _owner_ship.velocity
	for node in tree.get_nodes_in_group(PointDefenceTrack.GROUP):
		if not is_instance_valid(node) or not node is Node2D:
			continue
		if not node.has_method("point_defence_track"):
			continue
		if _is_friendly_round(node):
			continue
		var track: PointDefenceTrack = node.call("point_defence_track")
		if track == null or track.intercepted or track.was_checked(_owner_ship):
			continue
		var threat := node as Node2D
		var round_vel := Vector2.ZERO
		if node.has_method("threat_velocity"):
			round_vel = node.call("threat_velocity")
		if not ShipCombat.point_defence_threatens(
			threat.global_position, round_vel, hull_pos, hull_vel
		):
			continue
		track.mark_checked(_owner_ship)
		if not bool(_owner_ship.call("roll_point_defence", threat.global_position)):
			continue
		var distance: float = hull_pos.distance_to(threat.global_position)
		var delay := clampf(distance / PointDefencePellet.PELLET_SPEED, 0.03, 0.12)
		track.schedule_kill(delay)
		for _i in PD_KILL_VOLLEY:
			_fire_pd_shot(threat)


func _tick_point_defence(delta: float) -> void:
	if not _owner_pd_active():
		return
	var threat := _nearest_interceptable_threat()
	if threat == null:
		return
	_pd_shot_accum += delta * PD_SHOTS_PER_SEC
	while _pd_shot_accum >= 1.0:
		_pd_shot_accum -= 1.0
		_fire_pd_shot(threat)


func _defence_tree() -> SceneTree:
	if is_inside_tree():
		return get_tree()
	if _owner_ship != null and is_instance_valid(_owner_ship) and _owner_ship.is_inside_tree():
		return _owner_ship.get_tree()
	return null


func _nearest_interceptable_threat() -> Node2D:
	if _owner_ship == null or not is_instance_valid(_owner_ship):
		return null
	var tree := _defence_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_dist_sq := ShipCombat.PD_ENVELOPE * ShipCombat.PD_ENVELOPE
	var origin := global_position
	var hull_vel := Vector2.ZERO
	if "velocity" in _owner_ship:
		hull_vel = _owner_ship.velocity
	for node in tree.get_nodes_in_group(PointDefenceTrack.GROUP):
		if not is_instance_valid(node) or not node is Node2D:
			continue
		if _is_friendly_round(node):
			continue
		var threat := node as Node2D
		var round_vel := Vector2.ZERO
		if node.has_method("threat_velocity"):
			round_vel = node.call("threat_velocity")
		if not ShipCombat.point_defence_threatens(
			threat.global_position, round_vel, _owner_ship.global_position, hull_vel
		):
			continue
		var dist_sq := origin.distance_squared_to(threat.global_position)
		if dist_sq <= best_dist_sq:
			best_dist_sq = dist_sq
			best = threat
	return best


func _is_friendly_round(node: Node) -> bool:
	if _owner_ship == null or not is_instance_valid(_owner_ship):
		return false
	var shooter: Variant = node.get("_shooter")
	if shooter == null or not is_instance_valid(shooter):
		return false
	if shooter == _owner_ship:
		return true
	var owner_owned: Variant = _owner_ship.get("owned_ship")
	if owner_owned == null:
		return false
	var shooter_owned: Variant = shooter.get("_owned_ship")
	if shooter_owned == null:
		shooter_owned = shooter.get("owned_ship")
	return shooter_owned != null and shooter_owned == owner_owned


func _fire_pd_shot(threat: Node2D) -> void:
	var local_threat := to_local(threat.global_position)
	if local_threat.length_squared() < 1.0:
		return
	var local_dir := local_threat.normalized()
	var local_muzzle := local_dir * _hull_radius * 0.85
	PointDefencePellet.spawn(self, local_muzzle, local_dir)


static func style_for_shield_type(shield_type: String) -> Dictionary:
	match shield_type:
		"energy":
			return {
				"fill": Color(0.35, 0.75, 1.0, 0.12),
				"line": Color(0.45, 0.85, 1.0, 0.55),
				"segments": 32,
			}
		"electronic":
			return {
				"fill": Color(0.55, 0.35, 1.0, 0.08),
				"line": Color(0.65, 0.45, 1.0, 0.45),
				"segments": 6,
			}
		_:
			return {
				"fill": Color(0.55, 0.85, 1.0, 0.1),
				"line": Color(0.7, 0.95, 1.0, 0.5),
				"segments": 8,
			}


func _draw() -> void:
	if _assembled == null:
		return
	_draw_active_shields()
	_draw_flash()


func _draw_active_shields() -> void:
	if _combat_state == null:
		return
	for entry in _assembled.modules_in_category("shield"):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var module_def: ModuleDef = entry.get("data", null)
		var slot := str(entry.get("slot", ""))
		if module_def == null or slot.is_empty():
			continue
		var capacity := module_def.shield_capacity
		if capacity <= 0.0:
			continue
		var charge := float(_combat_state.shield_charges.get(slot, capacity))
		if charge <= 0.01:
			continue
		var frac := charge / capacity
		var style := style_for_shield_type(module_def.shield_type)
		var radius := _hull_radius * (1.05 + 0.08 * (1.0 - frac))
		draw_circle(Vector2.ZERO, radius, style.get("fill", Color.WHITE))
		var segments: int = int(style.get("segments", 8))
		if segments <= 8:
			_draw_faceted_ring(radius, style.get("line", Color.WHITE), segments)
		else:
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, segments, style.get("line", Color.WHITE), 1.5)


func _draw_faceted_ring(radius: float, color: Color, segments: int) -> void:
	var points: PackedVector2Array = []
	for i in segments:
		var angle := TAU * float(i) / float(segments)
		points.append(Vector2.from_angle(angle) * radius)
	points.append(points[0])
	draw_polyline(points, color, 1.5)


func _draw_flash() -> void:
	if _flash_time <= 0.0:
		return
	var alpha := _flash_time / FLASH_DURATION
	match _flash_kind:
		"point_defence":
			draw_arc(Vector2.ZERO, _hull_radius * 1.2, 0.0, TAU, 24, Color(1.0, 0.85, 0.35, 0.8 * alpha), 3.0)
		"shield":
			var style := style_for_shield_type(_flash_shield_type)
			draw_circle(Vector2.ZERO, _hull_radius * 1.15, Color(style.get("line", Color.WHITE), alpha * 0.35))
		"cyber_defence":
			draw_circle(Vector2.ZERO, _hull_radius * 1.05, Color(0.55, 0.25, 1.0, 0.25 * alpha))
		"armour":
			draw_arc(Vector2.ZERO, _hull_radius * 0.95, 0.0, TAU, 12, Color(0.75, 0.75, 0.8, 0.6 * alpha), 2.0)

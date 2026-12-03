extends RefCounted
class_name TrafficView

const TrafficActorScript := preload("res://scripts/gameplay/traffic_actor.gd")
const NPC_SHIP_SCENE_PATH := "res://scenes/npc_ship.tscn"
const THRUST_SPRITE := "res://assets/ships/fx/thrust.svg"
const ChassisSpriteScript := preload("res://scripts/presentation/chassis_sprite.gd")
const HullHitboxScript := preload("res://scripts/presentation/hull_hitbox.gd")
const EngineExhaustScript := preload("res://scripts/presentation/engine_exhaust.gd")
const ShipBreakupScript := preload("res://scripts/presentation/ship_breakup.gd")
const FAR_TRAIL_CAP := 20

const NEAR_POOL_MAX := 25
const FAR_POOL_MAX := 80
const DETECTION_FADE_SECONDS := 0.4
const OPACITY_EPSILON := 0.01

var _traffic_root: Node2D
var _world_root: Node2D
var _nodes_by_id: Dictionary = {}
var _far_thrust_by_id: Dictionary = {}
var _far_exhaust_by_id: Dictionary = {}
var _near_lod_by_id: Dictionary = {}
var _destroy_fx_started: Dictionary = {}
var _hyperdrive_transit_started: Dictionary = {}
var _opacity_by_id: Dictionary = {}
var _drone_visual_by_id: Dictionary = {}

var _npc_ship_packed: PackedScene
var _near_pool := PresentationNodePool.new()
var _far_sprite_pool: Array[Node2D] = []
var _thrust_texture: Texture2D


func setup(world_root: Node2D) -> void:
	clear()
	_ensure_resources()
	_world_root = world_root
	_traffic_root = Node2D.new()
	_traffic_root.name = "Traffic"
	world_root.add_child(_traffic_root)


func _weapon_spawn_root() -> Node2D:
	if _world_root == null:
		return null
	var scene := _world_root.get_parent()
	if scene != null:
		var fx := scene.get_node_or_null("WeaponFx") as Node2D
		if fx != null:
			return fx
	return _world_root


func clear() -> void:
	for node_variant in _nodes_by_id.values():
		if typeof(node_variant) != TYPE_OBJECT:
			continue
		if is_instance_valid(node_variant):
			(node_variant as Node).queue_free()
	_nodes_by_id.clear()
	_far_thrust_by_id.clear()
	_far_exhaust_by_id.clear()
	_near_lod_by_id.clear()
	_destroy_fx_started.clear()
	_hyperdrive_transit_started.clear()
	_opacity_by_id.clear()
	for drone_variant in _drone_visual_by_id.values():
		if typeof(drone_variant) == TYPE_OBJECT and is_instance_valid(drone_variant):
			(drone_variant as Node).queue_free()
	_drone_visual_by_id.clear()
	_near_pool.clear()
	for far_node in _far_sprite_pool:
		if is_instance_valid(far_node):
			far_node.queue_free()
	_far_sprite_pool.clear()
	if _traffic_root != null and is_instance_valid(_traffic_root):
		_traffic_root.queue_free()
	_traffic_root = null


func get_ship_node(actor_id: String) -> Node2D:
	return _nodes_by_id.get(actor_id) as Node2D


func remove_actor(actor_id: String) -> void:
	if actor_id.is_empty():
		return
	_release_actor_visual(actor_id)


func sync(
	actors: Array,
	catalog: Catalog,
	delta: float = 0.0,
	traffic_config: Dictionary = {}
) -> void:
	if _traffic_root == null or not is_instance_valid(_traffic_root):
		return

	_ensure_resources()
	var active_ids: Dictionary = {}

	for actor_variant in actors:
		if typeof(actor_variant) != TYPE_OBJECT:
			continue
		var actor = actor_variant
		active_ids[actor.id] = true

		if actor.ai_state == TrafficActorScript.STATE_DESTROYED:
			_start_destroy_fx(actor)
			continue

		var was_near: bool = bool(_near_lod_by_id.get(actor.id, false))
		var is_near: bool = bool(actor.near_lod)
		var node: Node2D = _nodes_by_id.get(actor.id)

		if is_near != was_near or node == null or not is_instance_valid(node):
			if node != null and is_instance_valid(node):
				actor.sync_position(node.global_position)
				_release_lod_node(node, was_near)
				_nodes_by_id.erase(actor.id)
				_far_thrust_by_id.erase(actor.id)
				_far_exhaust_by_id.erase(actor.id)
			if is_near:
				_spawn_near_ship(actor, catalog)
			else:
				_spawn_far_sprite(actor)
			_near_lod_by_id[actor.id] = is_near
			node = _nodes_by_id.get(actor.id)

		if node == null or not is_instance_valid(node):
			continue

		_apply_detection_visibility(actor, node, delta)
		_sync_hyperdrive_transit(actor, node, traffic_config)

		if is_near:
			if node.has_method("sync_from_actor"):
				node.call("sync_from_actor", actor)
			if node.has_method("apply_hull_damage_visual"):
				node.call(
					"apply_hull_damage_visual",
					actor.hull_current / maxf(actor.hull_max, 1.0)
				)
			_spawn_actor_weapons(actor, node)
		else:
			_sync_far_node(actor, node)
		_sync_actor_drone_visual(actor, catalog)
		if _opacity_by_id.has(actor.id):
			var drone_vis = _drone_visual_by_id.get(actor.id)
			if drone_vis != null and is_instance_valid(drone_vis):
				apply_detection_opacity(drone_vis, float(_opacity_by_id[actor.id]))

	_prune_stale_nodes(active_ids)


func _ensure_resources() -> void:
	if _npc_ship_packed == null:
		_npc_ship_packed = load(NPC_SHIP_SCENE_PATH) as PackedScene
		_near_pool.setup(_npc_ship_packed, NEAR_POOL_MAX)
	if _thrust_texture == null:
		_thrust_texture = load(THRUST_SPRITE) as Texture2D


func _release_lod_node(node: Node2D, was_near: bool) -> void:
	if not is_instance_valid(node):
		return
	if was_near and node.has_method("bind_actor"):
		reset_pooled_node_modulate(node)
		_near_pool.release(node)
	elif _is_far_sprite_root(node):
		_release_far_sprite(node)
	else:
		node.queue_free()


func _is_far_sprite_root(node: Node2D) -> bool:
	return node.get_node_or_null("Hull") != null and node.get_node_or_null("ThrustFlame") != null


func _release_far_sprite(node: Node2D) -> void:
	if not is_instance_valid(node):
		return
	if _far_sprite_pool.size() >= FAR_POOL_MAX:
		node.queue_free()
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	reset_pooled_node_modulate(node)
	node.visible = false
	_far_sprite_pool.append(node)


func _start_destroy_fx(actor) -> void:
	if _destroy_fx_started.has(actor.id):
		return
	var node: Node2D = _nodes_by_id.get(actor.id)
	if node != null and is_instance_valid(node):
		var was_near := bool(_near_lod_by_id.get(actor.id, false))
		_spawn_breakup_for_actor(node, actor)
		_release_lod_node(node, was_near)
	_hide_actor_drone_visual(actor.id)
	_nodes_by_id.erase(actor.id)
	_far_thrust_by_id.erase(actor.id)
	_far_exhaust_by_id.erase(actor.id)
	_near_lod_by_id.erase(actor.id)
	_opacity_by_id.erase(actor.id)
	_destroy_fx_started[actor.id] = true


func _prune_stale_nodes(active_ids: Dictionary) -> void:
	var stale_ids: Array = []
	for actor_id in _nodes_by_id.keys():
		if not active_ids.has(actor_id):
			stale_ids.append(actor_id)

	for actor_id in stale_ids:
		_release_actor_visual(str(actor_id))


func _release_actor_visual(actor_id: String) -> void:
	if actor_id.is_empty():
		return
	var node: Node2D = _nodes_by_id.get(actor_id)
	var was_near := bool(_near_lod_by_id.get(actor_id, false))
	if node != null and is_instance_valid(node):
		_release_lod_node(node, was_near)
	_nodes_by_id.erase(actor_id)
	_far_thrust_by_id.erase(actor_id)
	_far_exhaust_by_id.erase(actor_id)
	_near_lod_by_id.erase(actor_id)
	_destroy_fx_started.erase(actor_id)
	_hyperdrive_transit_started.erase(actor_id)
	_opacity_by_id.erase(actor_id)
	_hide_actor_drone_visual(actor_id)


func _sync_hyperdrive_transit(actor, node: Node2D, traffic_config: Dictionary) -> void:
	if actor == null or node == null or not is_instance_valid(node):
		return
	var hull := _hyperdrive_hull_for_node(node)
	var phase := str(actor.hyperdrive_phase)
	if actor.hyperdrive_visual_hidden and phase != "exit":
		if hull != null:
			var tint := hull.modulate
			tint.a = 0.0
			hull.modulate = tint
		node.visible = false
		return
	var started := str(_hyperdrive_transit_started.get(actor.id, ""))
	if phase == "arrival" and started != "arrival":
		_hyperdrive_transit_started[actor.id] = "arrival"
		node.visible = true
		var cfg := traffic_config
		HyperdriveTransitFx.play_entry(
			node,
			hull if hull != null else node,
			func() -> void: actor.complete_hyperdrive_arrival(cfg)
		)
	elif phase == "exit" and started != "exit":
		_hyperdrive_transit_started[actor.id] = "exit"
		node.visible = true
		HyperdriveTransitFx.play_exit(
			node,
			hull if hull != null else node,
			func() -> void: actor.finish_hyperdrive_exit()
		)
	elif phase.is_empty() and not actor.hyperdrive_visual_hidden:
		_hyperdrive_transit_started.erase(actor.id)


func _hyperdrive_hull_for_node(node: Node2D) -> CanvasItem:
	var hull := node.get_node_or_null("Hull") as CanvasItem
	if hull != null:
		return hull
	if node is CanvasItem:
		return node
	return null


static func advance_detection_opacity(
	opacity_by_id: Dictionary,
	actor_id: String,
	player_detected: bool,
	delta: float
) -> float:
	var target := 1.0 if player_detected else 0.0
	var opacity: float
	if not opacity_by_id.has(actor_id):
		opacity = target if delta <= 0.0 else (0.0 if target >= 1.0 else target)
	else:
		opacity = float(opacity_by_id[actor_id])
	if delta <= 0.0:
		opacity = target
	else:
		var step := delta / DETECTION_FADE_SECONDS
		if opacity < target:
			opacity = minf(target, opacity + step)
		elif opacity > target:
			opacity = maxf(target, opacity - step)
	opacity_by_id[actor_id] = opacity
	return opacity


static func apply_detection_opacity(node: Node2D, opacity: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tint := node.modulate
	tint.a = opacity
	node.modulate = tint
	node.visible = opacity > OPACITY_EPSILON


static func reset_pooled_node_modulate(node: Node2D) -> void:
	if node == null or not is_instance_valid(node):
		return
	var tint := node.modulate
	tint.a = 1.0
	node.modulate = tint


func _apply_detection_visibility(actor, node: Node2D, delta: float) -> void:
	var opacity := advance_detection_opacity(
		_opacity_by_id,
		actor.id,
		bool(actor.player_detected),
		delta
	)
	apply_detection_opacity(node, opacity)
	var drone_node = _drone_visual_by_id.get(actor.id)
	if drone_node != null and is_instance_valid(drone_node):
		apply_detection_opacity(drone_node, opacity)


func _spawn_breakup_for_actor(node: Node2D, actor) -> void:
	if _world_root == null or not is_instance_valid(_world_root):
		return
	var tint := Color.WHITE
	var hull: Sprite2D = node.get_node_or_null("Hull") as Sprite2D
	if hull == null:
		hull = node.get_node_or_null("Visual/Hull") as Sprite2D
	if hull != null:
		tint = hull.modulate
	var ship_velocity := Vector2.ZERO
	if actor != null:
		ship_velocity = actor.motion.velocity
	ShipBreakupScript.spawn(_world_root, node.global_position, ship_velocity, tint)


func _spawn_near_ship(actor, catalog: Catalog) -> void:
	var ship: Node2D = _near_pool.acquire(_traffic_root) as Node2D
	if ship == null:
		return
	ship.global_position = actor.position
	if ship.has_method("bind_actor"):
		ship.call("bind_actor", actor, catalog, _weapon_spawn_root())
	_nodes_by_id[actor.id] = ship


func _spawn_far_sprite(actor) -> void:
	var root: Node2D = null
	if not _far_sprite_pool.is_empty():
		root = _far_sprite_pool.pop_back()
		if not is_instance_valid(root):
			root = null
	if root == null:
		root = _build_far_sprite_root(actor)
		_traffic_root.add_child(root)
	else:
		_traffic_root.add_child(root)
		_apply_far_sprite_actor(root, actor)

	root.global_position = actor.position
	root.rotation = actor.motion.facing + PI / 2.0
	root.visible = true
	_nodes_by_id[actor.id] = root
	var thrust_flame: Sprite2D = root.get_node_or_null("ThrustFlame") as Sprite2D
	if thrust_flame != null:
		_far_thrust_by_id[actor.id] = thrust_flame
	var exhaust: EngineExhaust = root.get_node_or_null("EngineExhaust") as EngineExhaust
	if exhaust != null:
		_far_exhaust_by_id[actor.id] = exhaust


func _build_far_sprite_root(actor) -> Node2D:
	var root := Node2D.new()
	root.name = "TrafficRemote_%s" % actor.callsign
	var thrust_flame := Sprite2D.new()
	thrust_flame.name = "ThrustFlame"
	thrust_flame.visible = false
	thrust_flame.z_index = -1
	root.add_child(thrust_flame)
	var exhaust: EngineExhaust = EngineExhaustScript.new()
	exhaust.name = "EngineExhaust"
	root.add_child(exhaust)
	var hull := Sprite2D.new()
	hull.name = "Hull"
	root.add_child(hull)
	var livery := Sprite2D.new()
	livery.name = "Livery"
	livery.visible = false
	livery.z_index = 1
	var livery_material := CanvasItemMaterial.new()
	livery_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	livery.material = livery_material
	root.add_child(livery)
	_apply_far_sprite_actor(root, actor)
	return root


func _apply_far_sprite_actor(root: Node2D, actor) -> void:
	var hull: Sprite2D = root.get_node_or_null("Hull") as Sprite2D
	var livery: Sprite2D = root.get_node_or_null("Livery") as Sprite2D
	var thrust_flame: Sprite2D = root.get_node_or_null("ThrustFlame") as Sprite2D
	var exhaust: EngineExhaust = root.get_node_or_null("EngineExhaust") as EngineExhaust
	if hull == null or thrust_flame == null:
		return
	var sprite_path: String = actor.assembled_ship.chassis_sprite()
	if not sprite_path.is_empty():
		hull.texture = ChassisSpriteScript.get_texture(sprite_path)
	hull.scale = Vector2(0.65, 0.65)
	var brightness: float = 1.0 + actor.hull_color_shift
	hull.modulate = Color(brightness, brightness, brightness, 1.0)
	if livery != null:
		if actor.hull_livery.a < 0.01 or sprite_path.is_empty():
			livery.visible = false
		else:
			livery.texture = ChassisSpriteScript.get_texture(sprite_path)
			HullHitboxScript.apply_hull_and_thrust(livery, null, sprite_path)
			livery.scale = Vector2(0.65, 0.65)
			livery.visible = true
			var tint: Color = actor.hull_livery
			tint.a = 0.42
			livery.modulate = Color(
				tint.r * brightness,
				tint.g * brightness,
				tint.b * brightness,
				tint.a
			)
	thrust_flame.scale = Vector2(0.65, 0.65)
	thrust_flame.visible = false
	if _thrust_texture != null:
		thrust_flame.texture = _thrust_texture
	if not sprite_path.is_empty():
		HullHitboxScript.apply_hull_and_thrust(hull, thrust_flame, sprite_path)
	if exhaust != null:
		exhaust.scale = Vector2(0.65, 0.65)
		ShipVisual.sync_engine_exhaust(
			exhaust,
			thrust_flame,
			actor.assembled_ship,
			sprite_path,
			FAR_TRAIL_CAP,
			false
		)


func _sync_far_node(actor, node: Node2D) -> void:
	node.global_position = actor.position
	node.rotation = actor.motion.facing + PI / 2.0
	var thrust_flame: Sprite2D = _far_thrust_by_id.get(actor.id)
	if thrust_flame != null and is_instance_valid(thrust_flame):
		thrust_flame.visible = false
	var exhaust: EngineExhaust = _far_exhaust_by_id.get(actor.id)
	if exhaust != null and is_instance_valid(exhaust):
		var thrusting: bool = actor.motion.is_thrusting()
		exhaust.set_thrusting(thrusting, 1.0 if thrusting else 0.0)


const DroneVisualScript := preload("res://scripts/presentation/drone_visual.gd")


func _sync_actor_drone_visual(actor, catalog: Catalog) -> void:
	if catalog == null or actor.owned_ship == null or not DroneRuntime.is_deployed(actor.owned_ship):
		_hide_actor_drone_visual(actor.id)
		return
	var drone_node = _drone_visual_by_id.get(actor.id)
	if drone_node == null or not is_instance_valid(drone_node):
		drone_node = DroneVisualScript.new()
		drone_node.z_index = 4
		_traffic_root.add_child(drone_node)
		_drone_visual_by_id[actor.id] = drone_node
		drone_node.bind(actor.owned_ship, null)
	var module_id := str(actor.owned_ship.deployed_drone.get("module_id", ""))
	var pose := DroneRuntime.airframe_pose(actor.owned_ship)
	var pos: Vector2 = pose.get("position", Vector2.ZERO)
	var vel: Vector2 = pose.get("velocity", Vector2.ZERO)
	var facing: float = float(pose.get("facing", 0.0))
	if drone_node.has_method("sync_pose"):
		drone_node.call("sync_pose", catalog, module_id, pos, vel, facing)


func _hide_actor_drone_visual(actor_id: String) -> void:
	var drone_node = _drone_visual_by_id.get(actor_id)
	if drone_node != null and is_instance_valid(drone_node) and drone_node.has_method("hide_drone"):
		drone_node.call("hide_drone")


func _spawn_actor_weapons(actor, node: Node2D) -> void:
	if actor.pending_weapon_orders.is_empty():
		return
	if not node.has_method("spawn_weapon_orders"):
		return
	node.call("spawn_weapon_orders", actor.pending_weapon_orders)

class_name TestPresentation
extends RefCounted

## Node-level lifecycle coverage for pooled traffic presentation.  This is kept
## separate from gameplay traffic tests because it intentionally owns scene-tree
## nodes and verifies the presentation boundary.

const TrafficActorScript := preload("res://scripts/gameplay/traffic_actor.gd")
const InteractableScene := preload("res://scenes/world/interactable_marker.tscn")


static func run(runner: TestRunner, tree: SceneTree = null) -> void:
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	_test_sector_nav_adapter(runner, tree)
	_test_node_pool_reparents_and_clears(runner)
	_test_traffic_view_lifecycle(runner)
	_test_traffic_destroy_breakup(runner)
	_test_npc_play_destroyed_breakup(runner)
	_test_traffic_detection_fade(runner)
	_test_interactable_range_octagon(runner, tree)
	_test_point_defence_group_membership(runner, tree)
	_test_point_defence_engagement(runner, tree)


static func _test_sector_nav_adapter(runner: TestRunner, tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		runner.check(false, "world nav: SceneTree available")
		return
	var host := Node2D.new()
	tree.root.add_child(host)
	var catalog := Catalog.load_default()
	var session := GameSession.new()
	runner.check(session.start_new_game(catalog, "NAV-1", "tester"), "world nav: session starts")
	var loader := WorldLoader.new()
	loader.load_sector(host, catalog, session, "proxima")
	var ids: Array[String] = []
	for entry in loader.get_nav_contacts(catalog, false):
		if typeof(entry) == TYPE_DICTIONARY:
			ids.append(str(entry.get("id", "")))
	runner.check("habitat" in ids, "world nav: proxima habitat contact")
	runner.check("planet" in ids, "world nav: proxima planet contact")
	var traffic_config := catalog.get_traffic_config()
	var query := loader.make_traffic_query(traffic_config)
	runner.check(not query.anchors.is_empty(), "world nav: traffic anchors on query")
	runner.check(
		not query.is_route_arrived(Vector2(80000, 80000), Vector2(80000, 80000), "habitat", traffic_config),
		"world nav: far from habitat is not arrived"
	)
	_test_sector_nav_names(runner, tree, catalog)
	host.free()


static func _nav_contact_name(loader: WorldLoader, catalog: Catalog, contact_id: String) -> String:
	for entry in loader.get_nav_contacts(catalog, false):
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == contact_id:
			return str(entry.get("name", ""))
	return ""


static func _test_sector_nav_names(runner: TestRunner, tree: SceneTree, catalog: Catalog) -> void:
	if tree == null or tree.root == null:
		return
	var cases: Array = [
		["acb2", "habitat", "Scar Station"],
		["centauri_a_beltworks", "habitat", "Beltworks A Habitat"],
		["tycho", "tycho_orbital_1", "Galactic Outcomes HQ"],
	]
	for case in cases:
		var sector_id: String = case[0]
		var contact_id: String = case[1]
		var expected: String = case[2]
		var host := Node2D.new()
		tree.root.add_child(host)
		var session := GameSession.new()
		runner.check(session.start_new_game(catalog, "NAV-2", "tester"), "world nav names: session starts")
		var loader := WorldLoader.new()
		loader.load_sector(host, catalog, session, sector_id)
		var name := _nav_contact_name(loader, catalog, contact_id)
		runner.check_eq(name, expected, "world nav name %s/%s" % [sector_id, contact_id])
		host.free()


static func _test_node_pool_reparents_and_clears(runner: TestRunner) -> void:
	var host_a := Node2D.new()
	var host_b := Node2D.new()
	var pool := PresentationNodePool.new()
	pool.setup(preload("res://scenes/world/orbital.tscn"), 1)

	var first: Node = pool.acquire(host_a)
	runner.check(first != null, "presentation pool: creates node")
	if first == null:
		return
	runner.check_eq(first.get_parent(), host_a, "presentation pool: attaches created node")
	pool.release(first)
	runner.check(not first.visible, "presentation pool: hides released node")
	runner.check_eq(first.get_parent(), null, "presentation pool: detaches released node")

	var reused := pool.acquire(host_b)
	runner.check_eq(reused, first, "presentation pool: reuses released node")
	runner.check_eq(reused.get_parent(), host_b, "presentation pool: reparents reused node")
	pool.release(reused)
	pool.clear()
	runner.check(pool._available.is_empty(), "presentation pool: clear empties available nodes")


static func _test_traffic_view_lifecycle(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	var world_root := Node2D.new()
	var view := TrafficView.new()
	view.setup(world_root)

	var first: Variant = _actor(catalog, "presentation_first")
	first.player_detected = true
	first.near_lod = false
	view.sync([first], catalog)
	var far_node: Node2D = view._nodes_by_id.get(first.id)
	runner.check(far_node != null, "traffic view: creates far LOD node")
	if far_node == null:
		view.clear()
		return
	runner.check(far_node.visible, "traffic view: detected far node is visible")

	first.player_detected = false
	view.sync([first], catalog)
	runner.check(not far_node.visible, "traffic view: detection hides existing node")

	first.player_detected = true
	first.near_lod = true
	view.sync([first], catalog)
	var near_node: Node2D = view._nodes_by_id.get(first.id)
	runner.check(near_node != null and near_node != far_node, "traffic view: near LOD replaces far node")

	first.near_lod = false
	view.sync([first], catalog)
	runner.check_eq(
		view._nodes_by_id.get(first.id),
		far_node,
		"traffic view: far LOD reuses pooled sprite root"
	)

	first.near_lod = true
	view.sync([first], catalog)
	near_node = view._nodes_by_id.get(first.id)
	view.sync([], catalog)
	var second: Variant = _actor(catalog, "presentation_second")
	second.player_detected = true
	second.near_lod = true
	view.sync([second], catalog)
	runner.check_eq(
		view._nodes_by_id.get(second.id),
		near_node,
		"traffic view: stale near node is reused and rebound"
	)

	second.ai_state = TrafficActorScript.STATE_DESTROYED
	view.sync([second], catalog)
	runner.check(
		not view._nodes_by_id.has(second.id),
		"traffic view: destroyed actor leaves active-node map"
	)
	view.clear()
	runner.check(view._nodes_by_id.is_empty(), "traffic view: clear drops active nodes")
	runner.check(view._far_sprite_pool.is_empty(), "traffic view: clear drops far pool")
	runner.check(view._near_pool._available.is_empty(), "traffic view: clear drops near pool")
	runner.check_eq(view._traffic_root, null, "traffic view: clear releases traffic root")


static func _test_traffic_destroy_breakup(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	var world_root := Node2D.new()
	var view := TrafficView.new()
	view.setup(world_root)
	var actor: Variant = _actor(catalog, "presentation_destroy")
	actor.player_detected = true
	actor.near_lod = true
	view.sync([actor], catalog)
	runner.check(view._nodes_by_id.has(actor.id), "traffic destroy: near node active")
	actor.ai_state = TrafficActorScript.STATE_DESTROYED
	view.sync([actor], catalog)
	runner.check(
		not view._nodes_by_id.has(actor.id),
		"traffic destroy: actor leaves active map"
	)
	runner.check(
		_has_ship_breakup_child(world_root),
		"traffic destroy: spawns ShipBreakup on world"
	)
	runner.check(
		view._near_pool._available.size() >= 1,
		"traffic destroy: returns near hull to pool"
	)
	view.clear()


static func _test_npc_play_destroyed_breakup(runner: TestRunner) -> void:
	var world_root := Node2D.new()
	var traffic_root := Node2D.new()
	world_root.add_child(traffic_root)
	var packed := load("res://scenes/npc_ship.tscn") as PackedScene
	runner.check(packed != null, "npc destroy: npc scene loads")
	if packed == null:
		return
	var ship: Node2D = packed.instantiate()
	traffic_root.add_child(ship)
	runner.check(ship.has_method("play_destroyed"), "npc destroy: play_destroyed exists")
	ship.call("play_destroyed")
	runner.check(
		_has_ship_breakup_child(world_root),
		"npc destroy: play_destroyed spawns ShipBreakup on world"
	)


static func _has_ship_breakup_child(root: Node) -> bool:
	for child in root.get_children():
		if child is ShipBreakup:
			return true
	return false


static func _test_traffic_detection_fade(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	var world_root := Node2D.new()
	var view := TrafficView.new()
	view.setup(world_root)
	var actor: Variant = _actor(catalog, "presentation_fade")
	actor.player_detected = false
	actor.near_lod = false
	view.sync([actor], catalog, 0.0)
	var node: Node2D = view._nodes_by_id.get(actor.id)
	runner.check(node != null, "traffic fade: spawns node")
	if node == null:
		view.clear()
		return
	runner.check(not node.visible, "traffic fade: undetected starts hidden")

	actor.player_detected = true
	view.sync([actor], catalog, 0.2)
	runner.check(node.visible, "traffic fade: fade-in becomes visible")
	runner.check(
		node.modulate.a > TrafficView.OPACITY_EPSILON and node.modulate.a < 1.0,
		"traffic fade: partial opacity while fading in"
	)
	view.sync([actor], catalog, 0.2)
	runner.check(
		absf(node.modulate.a - 1.0) < 0.01,
		"traffic fade: opacity reaches detected"
	)

	actor.player_detected = false
	view.sync([actor], catalog, 0.2)
	runner.check(
		absf(node.modulate.a - 0.5) < 0.01 and node.visible,
		"traffic fade: partial opacity while fading out"
	)
	view.sync([actor], catalog, 0.2)
	runner.check(not node.visible, "traffic fade: hidden after fade-out")
	runner.check(
		node.modulate.a <= TrafficView.OPACITY_EPSILON,
		"traffic fade: opacity reaches zero"
	)
	view.clear()


static func _actor(catalog: Catalog, actor_id: String):
	var actor = TrafficActorScript.create(
		catalog,
		catalog.get_traffic_config(),
		"transit",
		"pegasus_p101",
		Vector2(300.0, 0.0),
		PI,
		"proxima"
	)
	actor.id = actor_id
	return actor


static func _test_interactable_range_octagon(runner: TestRunner, tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		runner.check(false, "interact octagon: SceneTree available")
		return
	var interactable: Interactable = InteractableScene.instantiate()
	tree.root.add_child(interactable)
	var dock_def := InteractableDef.new()
	dock_def.kind = InteractableDef.Kind.DOCK
	interactable.definition = dock_def
	interactable.fit_range_octagon(120.0)
	var ring: Line2D = interactable.get_node_or_null("RangeRing")
	runner.check(ring != null, "interact octagon: ring node")
	var max_len := 0.0
	if ring != null:
		for pt in ring.points:
			max_len = maxf(max_len, pt.length())
	runner.check(absf(max_len - 210.0) < 0.05, "interact octagon: dock ring at combined radius")
	interactable.set_range_indicator(true)
	runner.check(ring != null and ring.visible, "interact octagon: dock indicator visible")
	var portal_points := ring.points.duplicate() if ring != null else PackedVector2Array()
	var portal_def := InteractableDef.new()
	portal_def.kind = InteractableDef.Kind.ARRIVE
	interactable.definition = portal_def
	interactable.fit_range_octagon(120.0)
	if ring != null:
		runner.check(
			absf(ring.points[0].length() - portal_points[0].length()) < 0.001,
			"interact octagon: portal skips resize"
		)
	interactable.set_range_indicator(true)
	runner.check(ring != null and not ring.visible, "interact octagon: portal indicator inactive")
	interactable.queue_free()


static func _test_point_defence_group_membership(runner: TestRunner, tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		runner.check(false, "pd group: SceneTree available")
		return
	var host := Node2D.new()
	tree.root.add_child(host)
	var MassDriverRound := load("res://scripts/presentation/mass_driver_round.gd")
	var RocketProjectile := load("res://scripts/presentation/rocket_projectile.gd")

	var ballistic = MassDriverRound.new()
	host.add_child(ballistic)
	ballistic.configure(Vector2.ZERO, Vector2.RIGHT, 800.0, 1200.0, "ballistic", {"kinetic": 1.0})
	runner.check(
		ballistic.is_in_group(PointDefenceTrack.GROUP),
		"pd group: ballistic mass-driver round joins"
	)

	var plasma = MassDriverRound.new()
	host.add_child(plasma)
	plasma.configure(Vector2.ZERO, Vector2.RIGHT, 800.0, 1200.0, "plasma", {"energy": 1.0})
	runner.check(
		not plasma.is_in_group(PointDefenceTrack.GROUP),
		"pd group: plasma bolt does not join"
	)

	var guided = RocketProjectile.new()
	host.add_child(guided)
	guided.configure(Vector2.ZERO, Vector2.RIGHT, 650.0, 1500.0, "guided", {"kinetic": 1.0})
	runner.check(
		guided.is_in_group(PointDefenceTrack.GROUP),
		"pd group: guided rocket joins"
	)

	host.free()


static func _engage_round_once(owner: Node, round_node: Node) -> void:
	if owner == null or round_node == null:
		return
	if not bool(owner.call("point_defence_active")):
		return
	if not round_node.has_method("point_defence_track"):
		return
	if not round_node.has_method("threat_velocity"):
		return
	var track: PointDefenceTrack = round_node.call("point_defence_track")
	if track == null or track.intercepted or track.was_checked(owner):
		return
	var shooter: Variant = round_node.get("_shooter")
	if shooter != null and is_instance_valid(shooter) and shooter == owner:
		return
	var round_pos: Vector2 = (round_node as Node2D).global_position
	var round_vel: Vector2 = round_node.call("threat_velocity")
	var hull_pos: Vector2 = (owner as Node2D).global_position
	var hull_vel := Vector2.ZERO
	if "velocity" in owner:
		hull_vel = owner.velocity
	if not ShipCombat.point_defence_threatens(round_pos, round_vel, hull_pos, hull_vel):
		return
	track.mark_checked(owner)
	if bool(owner.call("roll_point_defence", round_pos)):
		track.schedule_kill(0.05)


static func _test_point_defence_engagement(runner: TestRunner, tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		runner.check(false, "pd engage: SceneTree available")
		return
	var host := Node2D.new()
	tree.root.add_child(host)

	var MassDriverRound := load("res://scripts/presentation/mass_driver_round.gd")

	var owner := _PdOwner.new()
	owner.position = Vector2.ZERO
	owner.velocity = Vector2.ZERO
	owner.pd_active = true
	owner.pd_roll_result = true
	host.add_child(owner)

	var round = MassDriverRound.new()
	host.add_child(round)
	round.configure(Vector2(200, 0), Vector2.LEFT, 400.0, 1200.0, "ballistic", {"kinetic": 5.0})
	round._shooter = null

	_engage_round_once(owner, round)
	runner.check_eq(owner.roll_count, 1, "pd engage: successful roll happens once")
	runner.check(round.point_defence_track().intercepted, "pd engage: round marked intercepted")
	_engage_round_once(owner, round)
	runner.check_eq(owner.roll_count, 1, "pd engage: second pass does not re-roll")

	var track: PointDefenceTrack = round.point_defence_track()
	runner.check(track.tick(0.2), "pd engage: kill delay elapses")
	round._destroy_by_point_defence()
	runner.check(
		not is_instance_valid(round) or round.is_queued_for_deletion(),
		"pd engage: intercepted round is freed after delay"
	)

	var miss_owner := _PdOwner.new()
	miss_owner.position = Vector2.ZERO
	miss_owner.velocity = Vector2.ZERO
	miss_owner.pd_active = true
	miss_owner.pd_roll_result = false
	host.add_child(miss_owner)
	var miss_round = MassDriverRound.new()
	host.add_child(miss_round)
	miss_round.configure(Vector2(200, 0), Vector2.LEFT, 400.0, 1200.0, "ballistic", {"kinetic": 5.0})
	_engage_round_once(miss_owner, miss_round)
	runner.check_eq(miss_owner.roll_count, 1, "pd engage: failed roll still marks checked")
	runner.check(
		not miss_round.point_defence_track().intercepted,
		"pd engage: failed roll does not intercept"
	)
	miss_round._resolve_impact(miss_owner)
	runner.check_eq(miss_owner.hit_count, 1, "pd engage: missed round still impacts")
	runner.check(
		miss_owner.last_pd_resolved,
		"pd engage: missed in-flight roll passes resolved flag"
	)

	var unchecked = MassDriverRound.new()
	host.add_child(unchecked)
	unchecked.configure(Vector2(40, 0), Vector2.LEFT, 400.0, 1200.0, "ballistic", {"kinetic": 3.0})
	unchecked._resolve_impact(miss_owner)
	runner.check(
		not miss_owner.last_pd_resolved,
		"pd engage: unchecked round keeps impact PD roll"
	)

	var inactive := _PdOwner.new()
	inactive.position = Vector2.ZERO
	inactive.pd_active = false
	inactive.pd_roll_result = true
	host.add_child(inactive)
	var idle = MassDriverRound.new()
	host.add_child(idle)
	idle.configure(Vector2(200, 0), Vector2.LEFT, 400.0, 1200.0, "ballistic", {"kinetic": 1.0})
	_engage_round_once(inactive, idle)
	runner.check_eq(inactive.roll_count, 0, "pd engage: inactive owner does not roll")

	var friendly_owner := _PdOwner.new()
	friendly_owner.position = Vector2.ZERO
	friendly_owner.pd_active = true
	friendly_owner.pd_roll_result = true
	host.add_child(friendly_owner)
	var own_round = MassDriverRound.new()
	host.add_child(own_round)
	own_round.configure(Vector2(200, 0), Vector2.LEFT, 400.0, 1200.0, "ballistic", {"kinetic": 1.0})
	own_round._shooter = friendly_owner
	_engage_round_once(friendly_owner, own_round)
	runner.check_eq(friendly_owner.roll_count, 0, "pd engage: own rounds are ignored")

	var visual := CombatDefenceVisual.new()
	visual.bind_owner(owner)
	host.add_child(visual)
	runner.check(
		visual.is_inside_tree() or visual.get_parent() == host,
		"pd engage: defence visual parents under host"
	)

	host.free()


class _PdOwner:
	extends Node2D

	var velocity := Vector2.ZERO
	var pd_active := false
	var pd_roll_result := false
	var roll_count := 0
	var hit_count := 0
	var last_pd_resolved := false
	var owned_ship = null

	func point_defence_active() -> bool:
		return pd_active

	func roll_point_defence(_inbound_pos: Vector2) -> bool:
		roll_count += 1
		return pd_roll_result

	func take_combat_hit(
		_delivery_type: String,
		_packets: Dictionary,
		_impact_pos: Vector2 = Vector2(NAN, NAN),
		point_defence_resolved: bool = false
	) -> Dictionary:
		hit_count += 1
		last_pd_resolved = point_defence_resolved
		return {"intercepted": false, "hull_damage": 1.0}

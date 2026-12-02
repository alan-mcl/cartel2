class_name WaypointArrows
extends Control

const EDGE_PADDING := 36.0
const ARROW_SIZE := 10.0
const LABEL_INSET := 18.0
const NUDGE_STEP_PX := 8.0

const OCCLUDER_NODE_NAMES := [
	"StatusPanel",
	"WeaponChitStack",
	"FlightStrip",
	"SignaturePanel",
	"FieldPanel",
	"RightChitStack",
	"MessageBar",
	"WireMessageBar",
	"LocalSensorMap",
]

var _ship_pos: Vector2 = Vector2.ZERO
var _contacts: Array = []
var _camera: Camera2D = null
var _waypoint_ids: PackedStringArray = PackedStringArray(
	["habitat", "jump_gate", "exit_portal", "local_star"]
)


func set_nav_state(ship_pos: Vector2, contacts: Array, camera: Camera2D) -> void:
	_ship_pos = ship_pos
	_contacts = contacts
	_camera = camera
	queue_redraw()


func set_feature_visible(active: bool) -> void:
	visible = active


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if not visible or _camera == null:
		return

	var viewport_size := get_viewport_rect().size
	var viewport_center := viewport_size * 0.5
	var accent := get_theme_color("accent", "Cartel")
	var muted := get_theme_color("text_muted", "Cartel")
	var font := ThemeDB.fallback_font
	var font_size := ThemeDB.fallback_font_size - 1
	var blockers := _collect_hud_occluder_rects()

	for contact_variant in _contacts:
		if typeof(contact_variant) != TYPE_DICTIONARY:
			continue
		var contact: Dictionary = contact_variant
		var contact_id := str(contact.get("id", ""))
		if not _waypoint_ids.has(contact_id):
			continue

		var world_pos: Vector2 = contact.get("position", Vector2.ZERO)
		var screen_pos := _world_to_screen(world_pos)
		if _is_on_screen(screen_pos, viewport_size):
			continue

		var edge_pos := _clamp_to_edge(screen_pos, viewport_size)
		var direction := (screen_pos - edge_pos).normalized()
		if direction.length_squared() < 0.001:
			direction = Vector2.UP

		var arrow_color := accent
		if contact_id == "local_star":
			var tint: Variant = contact.get("nav_color", null)
			if tint is Color:
				arrow_color = tint as Color
			else:
				arrow_color = Color(1.0, 0.88, 0.55, 1.0)

		var name := str(contact.get("name", ""))
		var text_pos := edge_pos
		var text_size := Vector2.ZERO
		if not name.is_empty():
			text_size = font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			var preferred := edge_pos + direction * LABEL_INSET - text_size * 0.5
			preferred.y += text_size.y * 0.35
			text_pos = _fit_label_pos(preferred, text_size, viewport_size, EDGE_PADDING)

		var marker := _build_marker_rect(edge_pos, direction, name, text_pos, text_size)
		var inward := viewport_center - edge_pos
		var max_distance := maxf(0.0, edge_pos.distance_to(viewport_center) - EDGE_PADDING)
		edge_pos = nudge_inward(edge_pos, marker, inward, blockers, NUDGE_STEP_PX, max_distance)

		if not name.is_empty():
			var preferred := edge_pos + direction * LABEL_INSET - text_size * 0.5
			preferred.y += text_size.y * 0.35
			text_pos = _fit_label_pos(preferred, text_size, viewport_size, EDGE_PADDING)

		_draw_arrow(edge_pos, direction, arrow_color)
		if not name.is_empty():
			draw_string(font, text_pos, name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, muted)


func _world_to_screen(world_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world_pos


func _is_on_screen(screen_pos: Vector2, viewport_size: Vector2) -> bool:
	var margin := EDGE_PADDING
	return (
		screen_pos.x >= margin
		and screen_pos.y >= margin
		and screen_pos.x <= viewport_size.x - margin
		and screen_pos.y <= viewport_size.y - margin
	)


func _clamp_to_edge(screen_pos: Vector2, viewport_size: Vector2) -> Vector2:
	var center := viewport_size * 0.5
	var direction := screen_pos - center
	if direction.length_squared() < 0.001:
		return center + Vector2(0.0, -EDGE_PADDING)

	var half_size := viewport_size * 0.5 - Vector2(EDGE_PADDING, EDGE_PADDING)
	var abs_dir := direction.abs()
	var scale := 1.0
	if abs_dir.x > 0.001:
		scale = minf(scale, half_size.x / abs_dir.x)
	if abs_dir.y > 0.001:
		scale = minf(scale, half_size.y / abs_dir.y)
	return center + direction * scale


func _fit_label_pos(
	preferred: Vector2,
	text_size: Vector2,
	viewport_size: Vector2,
	margin: float
) -> Vector2:
	var pos := preferred
	pos.x = clampf(pos.x, margin, viewport_size.x - margin - text_size.x)
	pos.y = clampf(pos.y, margin, viewport_size.y - margin - text_size.y)
	return pos


static func nudge_inward(
	point: Vector2,
	marker: Rect2,
	inward: Vector2,
	blockers: Array,
	step: float,
	max_distance: float
) -> Vector2:
	if blockers.is_empty():
		return point
	if inward.length_squared() < 0.001 or max_distance <= 0.0:
		return point
	var norm_inward := inward.normalized()
	var pos := point
	var travelled := 0.0
	while travelled <= max_distance:
		var offset := pos - point
		var current := Rect2(marker.position + offset, marker.size)
		if not _marker_intersects_blockers(current, blockers):
			return pos
		if travelled >= max_distance:
			break
		pos += norm_inward * step
		travelled += step
	return pos


static func _marker_intersects_blockers(marker: Rect2, blockers: Array) -> bool:
	for blocker_variant in blockers:
		if blocker_variant is Rect2 and marker.intersects(blocker_variant):
			return true
	return false


func _build_marker_rect(
	edge_pos: Vector2,
	direction: Vector2,
	label_text: String,
	text_pos: Vector2,
	text_size: Vector2
) -> Rect2:
	var forward := direction.normalized()
	var right := Vector2(-forward.y, forward.x)
	var tip := edge_pos + forward * ARROW_SIZE
	var left := edge_pos - forward * ARROW_SIZE * 0.55 + right * ARROW_SIZE * 0.55
	var right_pt := edge_pos - forward * ARROW_SIZE * 0.55 - right * ARROW_SIZE * 0.55
	var arrow_rect := Rect2(tip, Vector2.ZERO)
	arrow_rect = arrow_rect.expand(edge_pos)
	arrow_rect = arrow_rect.expand(left)
	arrow_rect = arrow_rect.expand(right_pt)
	if label_text.is_empty():
		return arrow_rect
	var label_rect := Rect2(text_pos, text_size)
	return arrow_rect.merge(label_rect)


func _collect_hud_occluder_rects() -> Array:
	var hud_root := get_parent()
	if hud_root == null:
		return []
	var rects: Array = []
	for node_name in OCCLUDER_NODE_NAMES:
		var node := hud_root.get_node_or_null(node_name) as Control
		if node == null or not node.visible:
			continue
		var rect := _control_rect_in_local_space(node)
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			rects.append(rect)
	return rects


func _control_rect_in_local_space(control: Control) -> Rect2:
	var global_rect := control.get_global_rect()
	var inv := get_global_transform_with_canvas().affine_inverse()
	var local_tl := inv * global_rect.position
	var local_br := inv * global_rect.end
	return Rect2(local_tl, local_br - local_tl)


func _draw_arrow(center: Vector2, direction: Vector2, color: Color) -> void:
	var forward := direction.normalized()
	var right := Vector2(-forward.y, forward.x)
	var tip := center + forward * ARROW_SIZE
	var left := center - forward * ARROW_SIZE * 0.55 + right * ARROW_SIZE * 0.55
	var right_pt := center - forward * ARROW_SIZE * 0.55 - right * ARROW_SIZE * 0.55
	draw_colored_polygon(PackedVector2Array([tip, left, right_pt]), color)
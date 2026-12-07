class_name TutorialAnchors
extends RefCounted

## Named Control anchors for tutorial spotlights. Registration uses weak refs so
## freed HUD/habitat nodes fall back to a centred card.

static var KNOWN: PackedStringArray = PackedStringArray([
	"hud.status_panel",
	"hud.flight_strip",
	"hud.signature_panel",
	"hud.field_panel",
	"hud.local_sensor_map",
	"hud.weapon_chits",
	"hud.right_chits",
	"hud.wire_bar",
	"habitat.building_list",
	"habitat.pilot_menu",
	"habitat.gst_clock",
	"habitat.content",
	"habitat.log",
])

static var _anchors: Dictionary = {}


static func register(anchor_id: String, control: Control) -> void:
	var cleaned := anchor_id.strip_edges()
	if cleaned.is_empty() or control == null:
		return
	if not KNOWN.has(cleaned):
		push_warning("TutorialAnchors: unknown anchor id '%s'" % cleaned)
		return
	_anchors[cleaned] = weakref(control)


static func unregister(anchor_id: String) -> void:
	_anchors.erase(anchor_id.strip_edges())


static func clear() -> void:
	_anchors.clear()


static func get_control(anchor_id: String) -> Control:
	var cleaned := anchor_id.strip_edges()
	if cleaned.is_empty() or not _anchors.has(cleaned):
		return null
	var ref: Variant = _anchors[cleaned]
	if ref == null:
		_anchors.erase(cleaned)
		return null
	var control: Object = (ref as WeakRef).get_ref()
	if control == null or not is_instance_valid(control):
		_anchors.erase(cleaned)
		return null
	if not (control is Control):
		return null
	var node := control as Control
	if not node.is_visible_in_tree():
		return null
	return node


static func get_rect(anchor_id: String) -> Rect2:
	var control := get_control(anchor_id)
	if control == null:
		return Rect2()
	return control.get_global_rect()

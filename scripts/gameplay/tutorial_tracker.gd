class_name TutorialTracker
extends RefCounted

## Queues first-encounter tips. Catalog order decides presentation order when
## several tips become pending together.

var enabled: bool = true
var _tips: Array = []
var _tips_by_id: Dictionary = {}
var _trigger_to_ids: Dictionary = {}
var _seen: Dictionary = {}
var _pending: PackedStringArray = PackedStringArray()


func configure(tips: Array) -> void:
	_tips.clear()
	_tips_by_id.clear()
	_trigger_to_ids.clear()
	for tip in tips:
		if typeof(tip) != TYPE_DICTIONARY:
			continue
		var tip_dict: Dictionary = tip
		var tip_id := str(tip_dict.get("id", "")).strip_edges()
		if tip_id.is_empty():
			continue
		_tips.append(tip_dict)
		_tips_by_id[tip_id] = tip_dict
		var triggers: Variant = tip_dict.get("triggers", [])
		if typeof(triggers) != TYPE_ARRAY:
			continue
		for trigger_variant in triggers:
			var trigger := str(trigger_variant).strip_edges()
			if trigger.is_empty():
				continue
			if not _trigger_to_ids.has(trigger):
				_trigger_to_ids[trigger] = []
			(_trigger_to_ids[trigger] as Array).append(tip_id)


func configure_from_catalog(catalog: Catalog) -> void:
	if catalog == null:
		configure([])
		return
	configure(catalog.list_tutorial_tips())


func set_seen_ids(ids: Array) -> void:
	_seen.clear()
	for id_variant in ids:
		var tip_id := str(id_variant).strip_edges()
		if not tip_id.is_empty():
			_seen[tip_id] = true


func seen_ids() -> Array:
	return _seen.keys()


func seen_count() -> int:
	return _seen.size()


func reset_seen() -> void:
	_seen.clear()
	_pending.clear()


func clear_pending() -> void:
	_pending.clear()


func notify(trigger: String) -> void:
	if not enabled:
		return
	var cleaned := trigger.strip_edges()
	if cleaned.is_empty():
		return
	var tip_ids: Variant = _trigger_to_ids.get(cleaned, null)
	if tip_ids == null:
		return
	for tip_id_variant in tip_ids:
		var tip_id := str(tip_id_variant)
		if _seen.has(tip_id):
			continue
		if _pending.has(tip_id):
			continue
		_pending.append(tip_id)


func on_sim_event(evt: Dictionary) -> void:
	if evt.is_empty():
		return
	var event_type := str(evt.get("type", "")).strip_edges()
	if event_type.is_empty():
		return
	notify(TutorialTriggers.from_sim_event_type(event_type))


func has_pending() -> bool:
	return not _pending.is_empty()


func current_tip() -> Dictionary:
	while not _pending.is_empty():
		var tip_id := _pending[0]
		if _seen.has(tip_id):
			_pending.remove_at(0)
			continue
		var tip: Variant = _tips_by_id.get(tip_id, {})
		if typeof(tip) != TYPE_DICTIONARY or (tip as Dictionary).is_empty():
			_pending.remove_at(0)
			continue
		return tip
	return {}


func pending_count() -> int:
	var count := 0
	for tip_id in _pending:
		if not _seen.has(tip_id) and _tips_by_id.has(tip_id):
			count += 1
	return count


func dismiss_current() -> String:
	if _pending.is_empty():
		return ""
	var tip_id := _pending[0]
	_pending.remove_at(0)
	_seen[tip_id] = true
	return tip_id

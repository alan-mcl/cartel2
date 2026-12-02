class_name InteractableDef
extends RefCounted

enum Kind { INSPECT, SALVAGE, DOCK, TRANSLATE, ARRIVE }

var id: String = ""
var title: String = ""
var inspect_text: String = ""
var kind: Kind = Kind.INSPECT
var salvage_reward: int = 0
var dock_location_id: String = ""


static func from_dict(data: Dictionary, catalog: Catalog = null) -> InteractableDef:
	var def := InteractableDef.new()
	def.id = str(data.get("id", ""))
	def.title = resolve_title(data, catalog)
	def.inspect_text = str(data.get("inspect_text", ""))
	def.kind = _parse_kind(str(data.get("kind", "inspect")))
	def.salvage_reward = int(data.get("salvage_reward", 0))
	def.dock_location_id = str(data.get("dock_location_id", ""))
	return def


static func resolve_title(data: Dictionary, catalog: Catalog = null) -> String:
	if data.has("title"):
		var explicit := str(data.get("title", "")).strip_edges()
		if not explicit.is_empty():
			return explicit
	if catalog != null and str(data.get("kind", "")) == "dock":
		var dock_location_id := str(data.get("dock_location_id", ""))
		if not dock_location_id.is_empty():
			var habitat := catalog.get_habitat(dock_location_id)
			var habitat_name := str(habitat.get("name", "")).strip_edges()
			if not habitat_name.is_empty():
				return habitat_name
	return str(data.get("id", ""))


static func _parse_kind(kind_name: String) -> Kind:
	match kind_name:
		"salvage":
			return Kind.SALVAGE
		"dock":
			return Kind.DOCK
		"translate":
			return Kind.TRANSLATE
		"arrive":
			return Kind.ARRIVE
		_:
			return Kind.INSPECT

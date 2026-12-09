class_name PlayerAffiliation
extends RefCounted


static func is_affiliated(session: GameSession, corporation_id: String, catalog: Catalog = null) -> bool:
	if catalog == null:
		return false
	return ShareholderStanding.has_principal_standing(session, catalog, corporation_id)

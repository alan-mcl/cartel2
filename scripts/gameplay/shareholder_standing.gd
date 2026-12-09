class_name ShareholderStanding
extends RefCounted


static func shares_held(session: GameSession, corporation_id: String) -> int:
	if session == null:
		return 0
	var corp_id := corporation_id.strip_edges()
	if corp_id.is_empty():
		return 0
	return maxi(0, int(session.player.share_holdings.get(corp_id, 0)))


static func tiers(catalog: Catalog) -> Array:
	if catalog == null:
		return []
	var raw: Variant = catalog.get_share_market_config().get("tiers", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for entry_variant in raw:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		out.append((entry_variant as Dictionary).duplicate(true))
	return out


static func tier_for(session: GameSession, catalog: Catalog, corporation_id: String) -> Dictionary:
	var held := shares_held(session, corporation_id)
	var best := {}
	for tier_variant in tiers(catalog):
		var tier: Dictionary = tier_variant
		var minimum := int(tier.get("min_shares", 0))
		if held < minimum:
			continue
		if best.is_empty() or minimum >= int(best.get("min_shares", 0)):
			best = tier
	return best


static func next_tier(session: GameSession, catalog: Catalog, corporation_id: String) -> Dictionary:
	var held := shares_held(session, corporation_id)
	var best := {}
	for tier_variant in tiers(catalog):
		var tier: Dictionary = tier_variant
		var minimum := int(tier.get("min_shares", 0))
		if held >= minimum:
			continue
		if best.is_empty() or minimum < int(best.get("min_shares", 0)):
			best = tier
	return best


static func charter_rate_bonus(session: GameSession, catalog: Catalog, corporation_id: String) -> float:
	var tier := tier_for(session, catalog, corporation_id)
	if tier.is_empty():
		return 0.0
	return maxf(0.0, float(tier.get("charter_rate_bonus", 0.0)))


static func credit_rate_discount(session: GameSession, catalog: Catalog, corporation_id: String) -> float:
	var tier := tier_for(session, catalog, corporation_id)
	if tier.is_empty():
		return 0.0
	return clampf(float(tier.get("credit_rate_discount", 0.0)), 0.0, 1.0)


static func has_principal_standing(session: GameSession, catalog: Catalog, corporation_id: String) -> bool:
	var tier := tier_for(session, catalog, corporation_id)
	if tier.is_empty():
		return false
	return bool(tier.get("principal_fares", false))


static func max_desk_offers(catalog: Catalog) -> int:
	var best := 0
	for tier_variant in tiers(catalog):
		var tier: Dictionary = tier_variant
		best = maxi(best, int(tier.get("desk_offers", 0)))
	return best


static func min_shares_for_desk_slot(catalog: Catalog, slot_index: int) -> int:
	## Slot 0 is the first extra offer. Each tier's desk_offers covers slots [0, desk_offers).
	var required := 0
	for tier_variant in tiers(catalog):
		var tier: Dictionary = tier_variant
		var offers := int(tier.get("desk_offers", 0))
		if offers <= slot_index:
			continue
		var minimum := int(tier.get("min_shares", 0))
		if required <= 0 or minimum < required:
			required = minimum
	return required


static func offer_share_gate(session: GameSession, catalog: Catalog, offer: Dictionary) -> Dictionary:
	var minimum := int(offer.get("min_shares", 0))
	if minimum <= 0:
		return {"ok": true, "reason": ""}
	var corp_id := str(offer.get("corporation_id", "")).strip_edges()
	var held := shares_held(session, corp_id)
	if held >= minimum:
		return {"ok": true, "reason": ""}
	var corp_name := str(offer.get("corporation_name", "")).strip_edges()
	if corp_name.is_empty() and catalog != null and not corp_id.is_empty():
		corp_name = str(catalog.get_corporation(corp_id).get("name", corp_id))
	if corp_name.is_empty():
		corp_name = corp_id if not corp_id.is_empty() else "this corporation"
	return {
		"ok": false,
		"reason": "Requires %d+ shares in %s (you hold %d)." % [minimum, corp_name, held],
	}

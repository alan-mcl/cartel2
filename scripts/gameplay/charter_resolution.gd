class_name CharterResolution
extends RefCounted

## Shared dock pay, late fee, and missed-deadline settlement.
## Offer lists, id counters, and accept paths stay on MissionSubsystem.

const EARLY_FINISH_BONUS_FRACTION := 0.25


static func early_finish_bonus_amount(reward: int, session: GameSession, charter: Dictionary) -> int:
	if reward <= 0 or session == null:
		return 0
	if is_late(session, charter):
		return 0
	if not charter.has("accepted_gst") or not charter.has("deadline_gst"):
		return 0
	var accepted := float(charter.get("accepted_gst", 0.0))
	var deadline := float(charter.get("deadline_gst", 0.0))
	if deadline <= accepted:
		return 0
	var midpoint := accepted + (deadline - accepted) * 0.5
	if session.world.gst_seconds > midpoint:
		return 0
	return int(round(float(reward) * EARLY_FINISH_BONUS_FRACTION))


static func is_late(session: GameSession, charter: Dictionary) -> bool:
	if session == null or not charter.has("deadline_gst"):
		return false
	return session.world.gst_seconds > float(charter.get("deadline_gst", 0.0))


static func settle_on_dock(
	session: GameSession,
	charter: Dictionary,
	penalty: int,
	late_log: String,
	paid_log: String,
	unpaid_log: String,
	catalog: Catalog = null
) -> void:
	if session == null:
		return
	var reward := int(charter.get("reward", 0))
	if is_late(session, charter):
		session.assess_penalty_credits(penalty)
		log_with_reputation_delta(session, -1, late_log)
		if not session.player.sandbox:
			session.career.missions_late += 1
			session.career.record_mission_penalty(penalty)
	elif reward > 0:
		var bonus := early_finish_bonus_amount(reward, session, charter)
		var rate_bonus := shareholder_rate_bonus_amount(reward, session, catalog, charter)
		var total := reward + bonus + rate_bonus
		session.add_credits(total)
		var message := paid_log
		if bonus > 0:
			message = "%s Early bonus d%d." % [message.strip_edges(), bonus]
		if rate_bonus > 0:
			var tier_name := shareholder_tier_name(session, catalog, charter)
			message = "%s %s rate d%d." % [message.strip_edges(), tier_name, rate_bonus]
		log_with_reputation_delta(session, 1, message)
		if not session.player.sandbox:
			session.career.missions_completed_on_time += 1
			session.career.record_charter_reward(total)
	else:
		log_with_reputation_delta(session, 1, unpaid_log)
		if not session.player.sandbox:
			session.career.missions_completed_on_time += 1
	session.changed.emit()


static func shareholder_rate_bonus_amount(
	reward: int,
	session: GameSession,
	catalog: Catalog,
	charter: Dictionary
) -> int:
	if reward <= 0 or session == null or catalog == null:
		return 0
	if is_late(session, charter):
		return 0
	var corp_id := str(charter.get("corporation_id", "")).strip_edges()
	if corp_id.is_empty():
		return 0
	var fraction := ShareholderStanding.charter_rate_bonus(session, catalog, corp_id)
	if fraction <= 0.0:
		return 0
	return int(round(float(reward) * fraction))


static func shareholder_tier_name(
	session: GameSession,
	catalog: Catalog,
	charter: Dictionary
) -> String:
	var corp_id := str(charter.get("corporation_id", "")).strip_edges()
	var tier := ShareholderStanding.tier_for(session, catalog, corp_id)
	var name := str(tier.get("name", "")).strip_edges()
	return name if not name.is_empty() else "Shareholder"


static func fail_missed_deadline(session: GameSession, penalty: int, log_line: String) -> void:
	if session == null:
		return
	session.assess_penalty_credits(penalty)
	log_with_reputation_delta(session, -1, log_line)
	if not session.player.sandbox:
		session.career.missions_missed_deadline += 1
		session.career.record_mission_penalty(penalty)
	session.changed.emit()


static func log_with_reputation_delta(session: GameSession, delta: int, message: String) -> void:
	var applied := session.player.adjust_reputation(delta)
	if applied > 0:
		session.player.last_log = "%s Reputation +%d." % [message, applied]
	elif applied < 0:
		session.player.last_log = "%s Reputation %d." % [message, applied]
	else:
		session.player.last_log = message

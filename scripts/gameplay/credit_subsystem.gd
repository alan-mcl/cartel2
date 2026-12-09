class_name CreditSubsystem
extends SimSubsystem


func _init() -> void:
	id = "commercial_credit"
	save_version = 1


func on_day(session: GameSession, catalog: Catalog, day: int) -> void:
	CommercialCredit.settle_to_day(session, catalog, day)

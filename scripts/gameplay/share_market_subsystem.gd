class_name ShareMarketSubsystem
extends SimSubsystem


func _init() -> void:
	id = "share_market"
	save_version = 1


func on_day(session: GameSession, catalog: Catalog, day: int) -> void:
	ShareMarket.settle_dividends(session, catalog, day)

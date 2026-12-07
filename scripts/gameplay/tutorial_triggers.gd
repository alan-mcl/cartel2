class_name TutorialTriggers
extends RefCounted

## Trigger vocabulary for tutorial tips. Catalog tips reference these as
## `namespace.name` strings; keep this list the single source of truth.

const CAREER_STARTED := "career.started"
const CAREER_TIMED := "career.timed"

const SCREEN_HABITAT := "screen.habitat"
const SCREEN_REFIT := "screen.refit"

const BUILDING_TERMINAL := "building.terminal"
const BUILDING_MARKET := "building.market"
const BUILDING_BAR := "building.bar"
const BUILDING_SHIPYARD := "building.shipyard"
const BUILDING_SHIP_DEALER := "building.ship_dealer"
const BUILDING_CHASSIS_DEALER := "building.chassis_dealer"
const BUILDING_CORPORATE_OFFICE := "building.corporate_office"
const BUILDING_PEACEKEEPING := "building.peacekeeping"
const BUILDING_LIBRARY := "building.library"

const OVERLAY_JUMP := "overlay.jump"
const OVERLAY_HYPERDRIVE := "overlay.hyperdrive"

const HUD_FLIGHT_MANIFEST := "hud.flight_manifest"
const HUD_AREA_MAP := "hud.area_map"
const HUD_TARGET_SCAN := "hud.target_scan"

const ACTION_ACTIVE_SENSORS := "action.active_sensors"
const ACTION_TARGET_LOCK := "action.target_lock"

const PROMPT_DOCK := "prompt.dock"
const PROMPT_TRANSLATE := "prompt.translate"
const PROMPT_ARRIVE := "prompt.arrive"
const PROMPT_SALVAGE := "prompt.salvage"
const PROMPT_INSPECT := "prompt.inspect"

const COMBAT_PLAYER_HIT := "combat.player_hit"

## Bus-mapped event.* triggers are derived from SimEvent types at runtime.
const EVENT_PREFIX := "event."

static var ALL: PackedStringArray = PackedStringArray([
	CAREER_STARTED,
	CAREER_TIMED,
	SCREEN_HABITAT,
	SCREEN_REFIT,
	BUILDING_TERMINAL,
	BUILDING_MARKET,
	BUILDING_BAR,
	BUILDING_SHIPYARD,
	BUILDING_SHIP_DEALER,
	BUILDING_CHASSIS_DEALER,
	BUILDING_CORPORATE_OFFICE,
	BUILDING_PEACEKEEPING,
	BUILDING_LIBRARY,
	OVERLAY_JUMP,
	OVERLAY_HYPERDRIVE,
	HUD_FLIGHT_MANIFEST,
	HUD_AREA_MAP,
	HUD_TARGET_SCAN,
	ACTION_ACTIVE_SENSORS,
	ACTION_TARGET_LOCK,
	PROMPT_DOCK,
	PROMPT_TRANSLATE,
	PROMPT_ARRIVE,
	PROMPT_SALVAGE,
	PROMPT_INSPECT,
	COMBAT_PLAYER_HIT,
	"event.docked",
	"event.undocked",
	"event.sector_entered",
	"event.unspace_entered",
	"event.encounter_started",
	"event.commodity_traded",
	"event.charter_accepted",
	"event.charter_completed",
	"event.ship_purchased",
	"event.module_installed",
	"event.salvage_taken",
])


static func building(building_type: String) -> String:
	return "building.%s" % building_type.strip_edges()


static func prompt(kind: String) -> String:
	return "prompt.%s" % kind.strip_edges()


static func from_sim_event_type(event_type: String) -> String:
	var cleaned := event_type.strip_edges()
	if cleaned.is_empty():
		return ""
	return EVENT_PREFIX + cleaned


static func is_known(trigger: String) -> bool:
	return ALL.has(trigger)

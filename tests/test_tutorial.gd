class_name TestTutorial
extends RefCounted


static func run(runner: TestRunner) -> void:
	_test_catalog_shape(runner)
	_test_tracker(runner)
	_test_text_resolve(runner)


static func _test_catalog_shape(runner: TestRunner) -> void:
	var catalog := Catalog.load_default()
	var tips := catalog.list_tutorial_tips()
	runner.check(tips.size() >= 1, "tutorial: catalog has at least one tip")
	var seen_ids: Dictionary = {}
	var known_triggers := {}
	for trigger in TutorialTriggers.ALL:
		known_triggers[trigger] = true
	for tip in tips:
		var tip_id := str(tip.get("id", ""))
		runner.check(not tip_id.is_empty(), "tutorial: tip id non-empty")
		runner.check(not seen_ids.has(tip_id), "tutorial: unique tip id %s" % tip_id)
		seen_ids[tip_id] = true
		var triggers: Array = tip.get("triggers", [])
		runner.check(not triggers.is_empty(), "tutorial: tip %s has triggers" % tip_id)
		for trigger_variant in triggers:
			var trigger := str(trigger_variant)
			runner.check(
				known_triggers.has(trigger),
				"tutorial: tip %s trigger '%s' is known" % [tip_id, trigger]
			)
		var anchor := str(tip.get("anchor", ""))
		if not anchor.is_empty():
			runner.check(
				TutorialAnchors.KNOWN.has(anchor),
				"tutorial: tip %s anchor '%s' is known" % [tip_id, anchor]
			)
		var text := str(tip.get("text", ""))
		var regex := RegEx.new()
		runner.check(regex.compile("\\{key:([a-z][a-z0-9_]*)\\}") == OK, "tutorial: key regex compiles")
		for m in regex.search_all(text):
			var action := m.get_string(1)
			runner.check(
				InputMap.has_action(action),
				"tutorial: tip %s key action '%s' exists" % [tip_id, action]
			)
	runner.check_eq(catalog.tutorial_tip_ids.size(), tips.size(), "tutorial: ordered ids match list")


static func _synthetic_tips() -> Array:
	return [
		{
			"id": "alpha",
			"triggers": ["career.started", "event.undocked"],
			"title": "Alpha",
			"text": "First",
		},
		{
			"id": "beta",
			"triggers": ["event.undocked"],
			"title": "Beta",
			"text": "Second",
		},
		{
			"id": "gamma",
			"triggers": ["screen.habitat"],
			"title": "Gamma",
			"text": "Third",
		},
	]


static func _test_tracker(runner: TestRunner) -> void:
	var tracker := TutorialTracker.new()
	tracker.configure(_synthetic_tips())

	tracker.notify("career.started")
	runner.check_eq(str(tracker.current_tip().get("id", "")), "alpha", "tutorial: career queues alpha")
	tracker.notify("event.undocked")
	runner.check_eq(tracker.pending_count(), 2, "tutorial: undocked queues beta after alpha")
	runner.check_eq(str(tracker.current_tip().get("id", "")), "alpha", "tutorial: catalog order keeps alpha first")

	tracker.notify("event.undocked")
	runner.check_eq(tracker.pending_count(), 2, "tutorial: notify is idempotent")

	runner.check_eq(tracker.dismiss_current(), "alpha", "tutorial: dismiss alpha")
	runner.check(tracker.seen_ids().has("alpha"), "tutorial: alpha marked seen")
	runner.check_eq(str(tracker.current_tip().get("id", "")), "beta", "tutorial: beta is next")

	tracker.notify("career.started")
	runner.check_eq(tracker.pending_count(), 1, "tutorial: seen tips are not requeued")

	tracker.enabled = false
	tracker.notify("screen.habitat")
	runner.check_eq(tracker.pending_count(), 1, "tutorial: disabled skips notify")
	tracker.enabled = true
	tracker.notify("screen.habitat")
	runner.check_eq(tracker.pending_count(), 2, "tutorial: habitat queues gamma")

	tracker.on_sim_event({"type": "undocked"})
	runner.check_eq(tracker.pending_count(), 2, "tutorial: bus undocked already pending/seen")

	tracker.dismiss_current()
	tracker.dismiss_current()
	runner.check(not tracker.has_pending(), "tutorial: queue cleared")

	tracker.reset_seen()
	tracker.notify("career.started")
	runner.check_eq(str(tracker.current_tip().get("id", "")), "alpha", "tutorial: reset allows replay")
	tracker.clear_pending()
	runner.check(not tracker.has_pending(), "tutorial: clear_pending empties queue")


static func _test_text_resolve(runner: TestRunner) -> void:
	var resolved := TutorialText.resolve(
		"Press {key:interact} near a habitat.",
		func(action: String) -> String:
			if action == "interact":
				return "E"
			return action
	)
	runner.check_eq(resolved, "Press E near a habitat.", "tutorial: key token resolves")
	var multi := TutorialText.resolve(
		"{key:thrust}/{key:boost}",
		func(action: String) -> String:
			match action:
				"thrust":
					return "W"
				"boost":
					return "Shift"
				_:
					return action
	)
	runner.check_eq(multi, "W/Shift", "tutorial: multiple key tokens resolve")

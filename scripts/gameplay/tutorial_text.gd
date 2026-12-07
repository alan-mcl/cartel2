class_name TutorialText
extends RefCounted

const KEY_TOKEN_RE := "\\{key:([a-z][a-z0-9_]*)\\}"


static func resolve(text: String, key_label: Callable = Callable()) -> String:
	if text.is_empty():
		return text
	var regex := RegEx.new()
	if regex.compile(KEY_TOKEN_RE) != OK:
		return text
	var result := text
	var matches := regex.search_all(text)
	## Replace from the end so earlier offsets stay valid.
	for i in range(matches.size() - 1, -1, -1):
		var m: RegExMatch = matches[i]
		var action := m.get_string(1)
		var label := action
		if key_label.is_valid():
			label = str(key_label.call(action))
			if label.is_empty():
				label = action
		result = result.substr(0, m.get_start()) + label + result.substr(m.get_end())
	return result


static func key_label_for_action(action: String) -> String:
	if action.is_empty() or not InputMap.has_action(action):
		return action
	var labels: PackedStringArray = PackedStringArray()
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key_event := event as InputEventKey
			var label := OS.get_keycode_string(key_event.get_keycode_with_modifiers())
			if label.is_empty():
				label = OS.get_keycode_string(key_event.physical_keycode)
			if not label.is_empty() and not labels.has(label):
				labels.append(label)
	if labels.is_empty():
		return action
	return "/".join(labels)

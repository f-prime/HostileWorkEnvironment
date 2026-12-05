extends RefCounted

const MAPS := {"office": "Hostile HQ", "annex": "The Atrium", "junkyard": "Doris's Junk Yard", "focus_group": "Focus Group"}
const SPECIAL := {"stay": "Stay Here", "random": "Random"}


static func available_maps(custom_maps: Dictionary = {}) -> Dictionary:
	var maps := MAPS.duplicate()
	for id: String in custom_maps:
		var entry: Variant = custom_maps[id]
		maps[id] = str(entry.get("name", id)) if entry is Dictionary else str(entry)
	return maps


static func tally(votes: Dictionary, custom_maps: Dictionary = {}) -> Dictionary:
	var counts := {}
	for option in available_maps(custom_maps).keys() + SPECIAL.keys():
		counts[option] = 0
	for option in votes.values():
		if counts.has(option):
			counts[option] += 1
	return counts


static func decide(votes: Dictionary, current: String, custom_maps: Dictionary = {}) -> String:
	var maps := available_maps(custom_maps)
	var counts := tally(votes, custom_maps)
	var leaders: Array[String] = []
	var high := 0
	for option: String in counts:
		var count: int = counts[option]
		if count > high:
			leaders.clear()
			high = count
		if count > 0 and count == high:
			leaders.append(option)
	var winner: String = "random" if leaders.is_empty() else leaders.pick_random()
	if winner == "stay":
		return current
	if winner == "random":
		return maps.keys().pick_random()
	return winner

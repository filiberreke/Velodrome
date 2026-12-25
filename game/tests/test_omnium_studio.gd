extends SceneTree
## Studiozinnen rond het gewone omnium: juiste zin per uitslag en stand, en alles in te spreken. Verwacht OMNIUM_STUDIO_OK.
const Lines := preload("res://omnium/omnium_lines.gd")
const Scores := preload("res://omnium/omnium_scoring.gd")
const Formats := preload("res://omnium/omnium_formats.gd")
const KEYS := ["BEFORE_SCRATCH", "BEFORE_TEMPO", "BEFORE_ELIMINATION", "BEFORE_POINTS", "RESULT_WON", "RESULT_TOP_THREE", "RESULT_MIDDLE", "RESULT_BACK", "RESULT_EARLY_OUT",
	"STANDING_LEADER", "STANDING_CLOSE", "STANDING_FAR", "HIGHLIGHTS", "REST", "FINAL_WON", "FINAL_PODIUM", "FINAL_OTHER", "GOODBYE"]
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func _initialize() -> void:
	TranslationServer.set_locale("nl")
	var digits := RegEx.create_from_string("[0-9{}%]")
	for locale in ["nl", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in KEYS:
			check(Lines.say(key) != "OMNIUM_TV_" + key, "Vertaling ontbreekt: %s %s" % [locale, key])
			check(digits.search(Lines.say(key)) == null, "Wisselend stuk in een gesproken zin: " + key)
	for discipline: String in Formats.DISCIPLINES: check(Lines.before(discipline) == Lines.say("BEFORE_" + discipline.to_upper()), "Inleiding " + discipline)
	# Uitslag met 12 renners: 1, 2-3, 4-8, 9-12.
	for item in [[1, "RESULT_WON"], [3, "RESULT_TOP_THREE"], [4, "RESULT_MIDDLE"], [8, "RESULT_MIDDLE"], [9, "RESULT_BACK"], [12, "RESULT_BACK"]]:
		check(Lines.result(_tournament([item[0]])) == Lines.say(item[1]), "Uitslag voor plaats %d" % item[0])
	check(Lines.result(_tournament([1, 1, 12])) == Lines.say("RESULT_EARLY_OUT"), "Vroeg uit de afvalling")
	check(Lines.result(_tournament([1, 1, 1])) == Lines.say("RESULT_WON"), "Afvalling gewonnen")
	# Stand: leider, dichtbij (hoogstens 10 punten na het eerste onderdeel), ver.
	for item in [[1, "STANDING_LEADER"], [2, "STANDING_CLOSE"], [6, "STANDING_CLOSE"], [7, "STANDING_FAR"], [12, "STANDING_FAR"]]:
		check(Lines.standing(_tournament([item[0]])) == Lines.say(item[1]), "Stand voor plaats %d" % item[0])
	var lines := Lines.after(_tournament([2]), true)
	check(lines.size() == 3 and lines[2] == Lines.say("HIGHLIGHTS"), "Hoogtepunten aangekondigd")
	check(Lines.after(_tournament([2]), false)[2] == Lines.say("REST"), "Zonder opnames de rustzin")
	for item in [[1, "FINAL_WON"], [3, "FINAL_PODIUM"], [5, "FINAL_OTHER"]]:
		var closing := Lines.final(_tournament([item[0], item[0], item[0], item[0]]))
		check(closing.size() == 2 and closing[0] == Lines.say(item[1]) and closing[1] == Lines.say("GOODBYE"), "Slot voor plaats %d" % item[0])
	if failures == 0: print("OMNIUM_STUDIO_OK")
	quit(1 if failures else 0)

## Omnium waarin de speler telkens op de gegeven plaats eindigt en de anderen steeds dezelfde volgorde houden.
func _tournament(places: Array) -> Dictionary:
	var riders: Array = [{"id": "me", "is_player": true}]
	for i in 11: riders.append({"id": "r%d" % i})
	var results: Array = []
	for index in places.size():
		var order: Array = range(11).map(func(i: int) -> String: return "r%d" % i)
		order.insert(int(places[index]) - 1, "me")
		var result := {"discipline": Formats.DISCIPLINES[index], "order": order, "points": {}, "finish_times": {}, "final_sprint_times": {}}
		for i in order.size():
			result.finish_times[order[i]] = 600.0 + i
			result.final_sprint_times[order[i]] = 600.0 + i
			result.points[order[i]] = 12 - i
		results.append(result)
	return {"id": "test", "riders": riders, "results": results}

extends SceneTree
## Studiozinnen rond het gewone omnium: juiste zin per uitslag en stand, en alles in te spreken. Verwacht OMNIUM_STUDIO_OK.
const Lines := preload("res://omnium/omnium_lines.gd")
const Intro := preload("res://broadcast_intro.gd")
const Scores := preload("res://omnium/omnium_scoring.gd")
const Formats := preload("res://omnium/omnium_formats.gd")
const KEYS := ["OPENING", "BEFORE_POINTS", "RESULT_WON", "RESULT_TOP_THREE", "RESULT_MIDDLE", "RESULT_BACK",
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
	for locale in ["nl", "en"]:
		TranslationServer.set_locale(locale)
		for mode: int in Intro.DISCIPLINES:
			var line: String = Intro.welcome_for_mode(mode)
			check(not line.begins_with("DISCIPLINE_TV_") and digits.search(line) == null, "Uitleg per onderdeel: %s %s" % [locale, line])
	TranslationServer.set_locale("nl")
	for discipline: String in Formats.DISCIPLINES:
		var explanation := String(TranslationServer.translate("DISCIPLINE_TV_" + discipline.to_upper()))
		check(explanation in Lines.before(discipline), "Inleiding " + discipline)
	check(Lines.before("scratch")[0] == Lines.say("OPENING") and Lines.before("points")[1] == Lines.say("BEFORE_POINTS"), "Opening en slotstuk")
	# Uitslag met 12 renners: 1, 2-3, 4-8, 9-12.
	for item in [[1, "RESULT_WON"], [3, "RESULT_TOP_THREE"], [4, "RESULT_MIDDLE"], [8, "RESULT_MIDDLE"], [9, "RESULT_BACK"], [12, "RESULT_BACK"]]:
		check(Lines.result(_tournament([item[0]])) == Lines.say(item[1]), "Uitslag voor plaats %d" % item[0])
	for place in [4, 12]: check(Lines.result(_tournament([1, 1, place])) == String(TranslationServer.translate("EUROMAX_ELIMINATION_KOPECKY")), "Afvalling naast het podium, plaats %d" % place)
	check(Lines.result(_tournament([1, 1, 3])) == Lines.say("RESULT_TOP_THREE"), "Afvalling op het podium")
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

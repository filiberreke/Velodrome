extends RefCounted
## Wat de linker presentator van EuroMax Cycling zegt tijdens het sprint-omnium.
## Zinnen met varianten (_1, _2, ...) wisselen af op basis van het wedstrijdzaad, zodat ze niet telkens dezelfde zijn.

const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const S := preload("res://euromax/euromax_style.gd")

static func say(key: String, values: Dictionary = {}) -> String:
	var text := String(TranslationServer.translate("SPRINT_OMNIUM_TV_" + key))
	for name: String in values: text = text.replace("{%s}" % name, str(values[name]))
	return text

static func _variant(key: String, amount: int, seed: int, values: Dictionary = {}) -> String:
	return say("%s_%d" % [key, posmod(seed, amount) + 1], values)

static func title(kind: String, lap_length_m: float = 250.0) -> String:
	if kind == "lap" and Rules.lap_is_flying_200(lap_length_m): return String(TranslationServer.translate("SPRINT_OMNIUM_LAP_200"))
	return String(TranslationServer.translate("SPRINT_OMNIUM_" + kind.to_upper()))

static func time_text(seconds: float) -> String:
	return S.decimal(seconds, 3) if seconds < 60.0 else "%d:%s%s" % [int(seconds) / 60, "0" if fmod(seconds, 60.0) < 10.0 else "", S.decimal(fmod(seconds, 60.0), 3)]

static func round_title(race: Dictionary) -> String:
	if race.kind == "sprint":
		return String(TranslationServer.translate("SPRINT_OMNIUM_ROUND_FINAL")) if race.round == "final" else String(TranslationServer.translate("SPRINT_OMNIUM_PLACES")) % [int(race.get("place", 1)), int(race.get("place", 1)) + 1]
	if race.kind != "keirin": return ""
	var key := "SPRINT_OMNIUM_ROUND_" + String(race.round).to_upper()
	return String(TranslationServer.translate(key)).replace("{n}", String(race.id).substr(1))

static func _name(active: Dictionary, id: String) -> String:
	return String(active.entrants[id].name)

static func intro(active: Dictionary) -> String:
	var index: int = active.events.size() - 1
	var event: Dictionary = active.events[index]
	var leader := _name(active, event.start[0])
	match String(event.kind):
		"kilo": return say("INTRO_KILO", {"count": active.entrants.size()})
		"lap": return say("INTRO_200" if Rules.lap_is_flying_200(float(active.geometry.lap_length_m)) else "INTRO_LAP", {"leader": leader})
		"elimination": return say("INTRO_ELIMINATION", {"leader": leader})
		"keirin": return say("INTRO_KEIRIN", {"heats": event.races.filter(func(race: Dictionary) -> bool: return race.round == "heat").size(), "leader": leader})
	return say("INTRO_SPRINT", {"a": leader, "b": _name(active, event.start[1])})

## Snelste tijd tot nu toe in een tijdrit: {id, seconds} of leeg.
static func best_time(event: Dictionary) -> Dictionary:
	var best := {}
	for race: Dictionary in event.races:
		if race.result.is_empty(): continue
		var id := String(race.riders[0])
		var seconds := float(race.result.times[id])
		if best.is_empty() or seconds < float(best.seconds): best = {"id": id, "seconds": seconds}
	return best

static func before(active: Dictionary, race: Dictionary, _game: Node) -> String:
	var event: Dictionary = active.events[int(race.event)]
	var seed := int(race.seed)
	match String(race.kind):
		"kilo", "lap":
			# Niet voor elke starter naar de studio: enkel voor de laatste, de favoriet.
			if event.races[-1].id != race.id: return ""
			var best := best_time(event)
			if best.is_empty(): return ""
			return say("BEFORE_RIDE", {"rider": _name(active, race.riders[0]), "time": time_text(best.seconds), "best": _name(active, best.id)})
		"keirin":
			if race.round == "heat": return _variant("BEFORE_HEAT", 2, seed, {"n": String(race.id).substr(1), "q": Rules.qualifiers(event, race)})
			return say("BEFORE_" + String(race.round).to_upper(), {"n": String(race.id).substr(1)})
		"sprint":
			var values := {"x": _name(active, race.riders[0]), "y": _name(active, race.riders[1]), "a": int(race.get("place", 1)), "b": int(race.get("place", 1)) + 1}
			return say("BEFORE_SPRINT_FINAL", values) if race.round == "final" else _variant("BEFORE_SPRINT", 2, seed, values)
	return ""

static func after(active: Dictionary, race: Dictionary, replay: bool) -> String:
	var index := int(race.event)
	var event: Dictionary = active.events[index]
	var played := Rules.race_of(event, String(race.id))
	if played.is_empty() or played.result.is_empty(): return ""
	var order: Array = played.result.order
	var seed := int(race.seed)
	var own: bool = active.player in played.riders
	var line := ""
	match String(race.kind):
		"kilo", "lap":
			if own:
				var time := float(played.result.times[active.player])
				var place := 1
				var riders := 0
				for other: Dictionary in event.races:
					if other.result.is_empty(): continue
					riders += 1
					if float(other.result.times[other.riders[0]]) < time: place += 1
				var values := {"rider": _name(active, active.player), "time": time_text(time), "place": place}
				line = say("AFTER_OWN_FIRST", values) if riders == 1 else (say("AFTER_OWN_BEST", values) if place == 1 else say("AFTER_OWN_RIDE", values))
		"elimination": line = say("AFTER_ELIMINATION", {"a": _name(active, order[0]), "b": _name(active, order[1])})
		"keirin":
			if race.round == "final": line = say("AFTER_KEIRIN_FINAL", {"a": _name(active, order[0]), "b": _name(active, order[1]), "c": _name(active, order[2])})
			elif race.round in ["heat", "semi"] and own:
				var through: bool = order.find(active.player) < Rules.qualifiers(event, played)
				line = say("AFTER_KEIRIN_THROUGH" if through else "AFTER_KEIRIN_OUT", {"rider": _name(active, active.player), "place": order.find(active.player) + 1})
			elif race.round in ["heat", "semi"]: line = _variant("AFTER_HEAT", 2, seed, {"a": _name(active, order[0])})
		"sprint":
			if race.round != "final": line = _variant("AFTER_SPRINT", 2, seed, {"a": _name(active, order[0]), "b": _name(active, order[1]), "place": int(played.get("place", 1))})
	if active.phase == "cooldown":
		var sums := Rules.totals(active.order, active.events)
		line = say("AFTER_ALL", {"a": _name(active, active.standings[0]), "b": _name(active, active.standings[1]), "c": _name(active, active.standings[2]), "points": sums[active.standings[0]]})
	elif event.done and race.kind != "sprint":
		var standing: Array = active.events[index + 1].start
		var sums := Rules.totals(active.order, active.events)
		var values := {"winner": _name(active, event.ranking[0]), "leader": _name(active, standing[0]), "points": sums[standing[0]]}
		if race.kind in Rules.TIMED: line = say("AFTER_TIMED", values)
		line += " " + say("AFTER_EVENT", values)
	if replay: line = (line + " " + say("REPLAY")).strip_edges()
	return line.strip_edges()

## Nieuwsbalk onderaan de uitzending.
static func ticker(active: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var event: Dictionary = active.events[-1]
	if active.phase == "cooldown":
		lines.append(say("NEWS_WINNER", {"a": _name(active, active.standings[0])}))
	else:
		if active.events.size() > 1:
			var sums := Rules.totals(active.order, active.events)
			lines.append(say("NEWS_STANDING", {"a": _name(active, event.start[0]), "pa": sums[event.start[0]], "b": _name(active, event.start[1]), "pb": sums[event.start[1]]}))
			var previous: Dictionary = active.events[-2]
			lines.append(say("NEWS_PREVIOUS", {"event": title(previous.kind, float(active.geometry.lap_length_m)), "a": _name(active, previous.ranking[0])}))
		if event.kind in Rules.TIMED:
			var best := best_time(event)
			if not best.is_empty(): lines.append(say("NEWS_BEST", {"a": _name(active, best.id), "time": time_text(best.seconds)}))
		lines.append(say("NEWS_POINTS_TIME" if event.kind in Rules.TIMED else "NEWS_POINTS_RACE"))
		lines.append(say("NEWS_RULE_" + String(event.kind).to_upper()))
	lines.append(say("NEWS_STATION"))
	lines.append(String(TranslationServer.translate("EUROMAX_NEWS_RADIO")))
	return lines

extends RefCounted
## Wat de linker presentator van EuroMax Cycling zegt tijdens het sprint-omnium.
## De zinnen bevatten bewust geen namen, tijden of reeksnummers: zo kunnen ze één keer ingesproken worden.
## Elke zin (sleutel) is één opname; langere teksten zijn hele zinnen na elkaar. Zinnen met varianten (_1, _2, ...) wisselen af op basis van het wedstrijdzaad, zodat ze niet telkens dezelfde zijn.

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
	match String(active.events[-1].kind):
		"kilo": return say("INTRO_KILO")
		# De uitleg van de rechter presentator; intro_follow() voegt er de zin van de linker achter.
		"lap": return String(TranslationServer.translate("DISCIPLINE_TV_FLYING_200" if Rules.lap_is_flying_200(float(active.geometry.lap_length_m)) else "DISCIPLINE_TV_FLYING_LAP"))
		"elimination": return String(TranslationServer.translate("DISCIPLINE_TV_ELIMINATION"))
		"keirin": return String(TranslationServer.translate("DISCIPLINE_TV_KEIRIN"))
	return String(TranslationServer.translate("DISCIPLINE_TV_SPRINT"))

## Wie de inleiding doet: de opening is van de linker presentator, de uitleg van een onderdeel van de rechter.
static func intro_speaker(active: Dictionary) -> int:
	return 0 if String(active.events[-1].kind) == "kilo" else 1

## Wat de linker presentator na de uitleg toevoegt; leeg als hij de inleiding zelf doet.
static func intro_follow(active: Dictionary) -> String:
	return say("LEADER_LAST") if String(active.events[-1].kind) == "lap" else ""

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
			if event.races[-1].id != race.id or best_time(event).is_empty(): return ""
			return say("BEFORE_RIDE")
		"keirin": return _variant("BEFORE_HEAT", 2, seed)
		"sprint": return say("BEFORE_SPRINT_FINAL") if race.round == "final" else _variant("BEFORE_SPRINT", 2, seed)
	return ""

static func after(active: Dictionary, race: Dictionary, replay: bool) -> String:
	var event: Dictionary = active.events[int(race.event)]
	var played := Rules.race_of(event, String(race.id))
	if played.is_empty() or played.result.is_empty(): return ""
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
				line = say("AFTER_OWN_FIRST" if riders == 1 else ("AFTER_OWN_BEST" if place == 1 else "AFTER_OWN_RIDE"))
		"elimination":
			line = say("AFTER_ELIMINATION")
			# Naast het podium: de reporter haalt Lotte Kopecky erbij.
			if played.result.order.find(active.player) >= 3: line = String(TranslationServer.translate("EUROMAX_ELIMINATION_KOPECKY"))
		"keirin":
			# Het klassement volgt de tijden over alle reeksen: pas na de laatste reeks staat er een winnaar.
			if event.done: line = say("AFTER_KEIRIN_FINAL")
			elif own: line = say("AFTER_KEIRIN_OWN")
			else: line = _variant("AFTER_HEAT", 2, seed)
		"sprint":
			if race.round != "final": line = say("AFTER_SPRINT_1")
	if active.phase == "cooldown": line = say("AFTER_ALL")
	elif event.done and race.kind != "sprint":
		if race.kind in Rules.TIMED: line = say("AFTER_TIMED")
		line += " " + say("AFTER_EVENT")
	if replay:
		# Aan het slot van het toernooi blijft het afscheid het laatste woord.
		var look_back := String(TranslationServer.translate("EUROMAX_STUDIO_REPLAY"))
		line = (look_back + " " + line) if active.phase == "cooldown" else (line + " " + look_back)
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

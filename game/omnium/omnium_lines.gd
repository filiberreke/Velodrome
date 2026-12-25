extends RefCounted
## Wat de linker presentator van EuroMax Cycling zegt rond de onderdelen van het omnium.
## De zinnen bevatten bewust geen namen, tijden, plaatsen of punten: elke sleutel is één opname.
## Tussen twee onderdelen kunnen dagen zitten, dus ook geen "straks" of "vanavond".
const Scores := preload("res://omnium/omnium_scoring.gd")
## Zoveel punten achter de leider telt nog als dichtbij, na het eerste, tweede en derde onderdeel.
const CLOSE_GAP := [10, 15, 20]

static func say(key: String) -> String:
	return String(TranslationServer.translate("OMNIUM_TV_" + key))

static func before(discipline: String) -> String:
	return say("BEFORE_" + discipline.to_upper())

static func player_id(tournament: Dictionary) -> String:
	for rider: Dictionary in tournament.riders:
		if rider.get("is_player", false): return String(rider.id)
	return ""

## Plaats in het klassement; wie exact gelijk staat, deelt de plaats.
static func overall_place(tournament: Dictionary) -> int:
	var player := player_id(tournament)
	var totals := Scores.totals(tournament.riders, tournament.results)
	var place := 1
	for rider: Dictionary in tournament.riders:
		if String(rider.id) != player and Scores.compare(String(rider.id), player, totals, tournament.results) < 0: place += 1
	return place

## De uitslag van het laatst gereden onderdeel.
static func result(tournament: Dictionary) -> String:
	var latest: Dictionary = tournament.results[-1]
	var riders: int = latest.order.size()
	var place: int = latest.order.find(player_id(tournament)) + 1
	if place < 1: return ""
	if place == 1: return say("RESULT_WON")
	if place <= 3: return say("RESULT_TOP_THREE")
	if place <= ceili(riders * 2.0 / 3.0): return say("RESULT_MIDDLE")
	return say("RESULT_EARLY_OUT" if latest.discipline == "elimination" else "RESULT_BACK")

static func standing(tournament: Dictionary) -> String:
	var player := player_id(tournament)
	if player.is_empty(): return ""
	if overall_place(tournament) == 1: return say("STANDING_LEADER")
	var totals := Scores.totals(tournament.riders, tournament.results)
	var gap: int = int(totals.values().max()) - int(totals[player])
	return say("STANDING_CLOSE" if gap <= CLOSE_GAP[clampi(tournament.results.size() - 1, 0, CLOSE_GAP.size() - 1)] else "STANDING_FAR")

## Na onderdeel 1 tot 3: uitslag, stand en de overgang naar de hoogtepunten of de rust.
static func after(tournament: Dictionary, highlights: bool) -> Array[String]:
	return _filled([result(tournament), standing(tournament), say("HIGHLIGHTS" if highlights else "REST")])

## Na de puntenkoers: het eindklassement en de groet.
static func final(tournament: Dictionary) -> Array[String]:
	var place := overall_place(tournament)
	return _filled([say("FINAL_WON" if place == 1 else ("FINAL_PODIUM" if place <= 3 else "FINAL_OTHER")), say("GOODBYE")])

static func _filled(lines: Array) -> Array[String]:
	var kept: Array[String] = []
	for line: String in lines:
		if not line.is_empty(): kept.append(line)
	return kept

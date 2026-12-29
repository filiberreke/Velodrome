extends RefCounted
## Gesprekjes tussen de studio (Tim links, Emile rechts) en reporter Saar. Niet elke keer, en met wisselende zinnen.
## Elke zin is één opname: EUROMAX_BANTER_*.
const PresenterSet := preload("res://euromax/presenters/presenter_set.gd")
const HOSTS := ["TIM", "EMILE"]
## Kans dat een moment een gesprekje wordt; tests zetten 0 of 1.
static var chance := 0.6
static var _random: RandomNumberGenerator

static func _say(key: String) -> String:
	return String(TranslationServer.translate("EUROMAX_BANTER_" + key))

## Eigen toevalsgenerator: de zaden van de wedstrijden blijven onaangeroerd.
static func _pick(amount: int) -> int:
	if _random == null:
		_random = RandomNumberGenerator.new()
		_random.randomize()
	return _random.randi() % amount

## `line` is wat de reporter te melden heeft. Resultaat: [[zin, spreker], ...].
## Saar noemt wie haar iets vraagt. Zonder `back` eindigt de uitzending bij haar; met `back` (omnium) volgt de
## rechter presentator nog met de stand: dan vraagt hij het zelf en bedankt hij haar.
static func exchange(line: String, back := false) -> Array:
	if float(_pick(1000)) >= chance * 1000.0: return [[line, PresenterSet.REPORTER]]
	var host := 1 if back else _pick(2)
	var name: String = HOSTS[host]
	# De Kopecky-variant niet vlak voor haar andere Kopecky-zin na de afvalling.
	var variants := [1, 2, 3, 4]
	if line.contains(String(TranslationServer.translate("EUROMAX_ELIMINATION_KOPECKY"))): variants.erase(3)
	var answer := _say("SAAR_YES_" + name) + " " + _say("SAAR_%d" % variants[_pick(variants.size())]) + " " + line
	var turns: Array = [[_say("%s_%d" % [name, _pick(3) + 1]), host], [answer, PresenterSet.REPORTER]]
	if back: turns.append([_say("EMILE_THANKS"), host])
	return turns

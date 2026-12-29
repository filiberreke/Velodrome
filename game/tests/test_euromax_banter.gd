extends SceneTree
## Gesprekjes tussen studio en reporter: volgorde, sprekers en vertaalde zinnen.
const Banter := preload("res://euromax/euromax_banter.gd")
const PresenterSet := preload("res://euromax/presenters/presenter_set.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + what)

func _init() -> void:
	Banter.chance = 0.0
	check(Banter.exchange("Uitslag.") == [["Uitslag.", PresenterSet.REPORTER]], "Zonder gesprekje enkel de reporter")
	Banter.chance = 1.0
	var hosts := {}
	for i in range(200):
		var turns := Banter.exchange("Uitslag.")
		var host: int = turns[0][1]
		hosts[host] = true
		check(turns.size() == 2 and turns[1][1] == PresenterSet.REPORTER, "Vraag en antwoord")
		check(String(turns[1][0]).contains("Tim!" if host == 0 else "Emile!") and String(turns[1][0]).ends_with("Uitslag."), "Saar noemt wie vroeg")
		for turn: Array in turns: check(not String(turn[0]).contains("EUROMAX_"), "Vertaald: " + String(turn[0]))
	check(hosts.size() == 2, "Beide presentatoren komen aan bod")
	for i in range(50):
		var back := Banter.exchange("Uitslag.", true)
		check(back.size() == 3 and back[0][1] == 1 and back[2][1] == 1 and not String(back[2][0]).contains("EUROMAX_"), "In het omnium vraagt en bedankt Emile")
	if failures == 0: print("EUROMAX_BANTER_OK")
	quit(failures)

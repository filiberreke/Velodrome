extends SceneTree

const Catalog := preload("res://rider_catalog.gd")
const Roster := preload("res://sprint_tournament/sprint_roster.gd")
const Manager := preload("res://sprint_tournament/sprint_manager.gd")
const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")

class MemoryStore extends "res://sprint_tournament/sprint_store.gd":
	var saved := {}
	func save(state: Dictionary) -> bool:
		saved = JSON.parse_string(JSON.stringify(state, "", false, true))
		return true
	func load_state() -> Dictionary:
		return saved.duplicate(true)

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var cfg := ConfigFile.new()
	check(Catalog.read_config("res://config/riders_config.example.cfg", cfg).is_empty(), "Read bundled catalog")
	check(Catalog.validate(cfg).is_empty(), "Bundled catalog IDs and countries are valid")
	var entries := Catalog.entries(cfg)
	var player := {"id": "player", "category": "men", "name": "Player", "is_player": true}
	var rng := RandomNumberGenerator.new()
	rng.seed = 2307
	check(entries.size() == 75, "62 modern plus 13 legacy")
	for size in [8, 16, 28]:
		for category in ["men", "women", "mixed"]:
			for random in [false, true]:
				var roster := Roster.generate(entries, player, size, category, rng, random)
				check(roster.size() == size, "Complete roster")
				var ids := {}
				var counts := [0, 0, 0]
				var men := 0
				for rider in roster.slice(1):
					check(not ids.has(rider.id) and rider.slot >= 100, "Unique modern rider")
					if String(rider.id).begins_with("sprint_"):
						check(Color.html_is_valid(rider.jersey.get("skin_color", "")), "New rider has a valid skin color")
					ids[rider.id] = true
					counts[Roster.PROFILES.find(rider.profile)] += 1
					men += int(rider.category == "men")
				check(counts == Roster.QUOTAS[size], "Profile quota")
				if category == "mixed":
					check(absi(men - (size - 1 - men)) <= 1, "Gender balance")
		for player_seed in range(1, size + 1):
			for preset in ["worlds", "short", "best_of_three"]:
				_check_tournament(Roster.generate(entries, player, size, "mixed", rng), player_seed, preset)
	print("Sprint tournament model: ", failures, " failures")
	quit(1 if failures else 0)

func _check_tournament(roster: Array, player_seed: int, preset: String) -> void:
	var manager := Manager.new()
	var use_disk := roster.size() == 28 and player_seed == 3 and preset == "worlds"
	if use_disk:
		manager.store.folder = "user://test_sprint_tournament/" + Crypto.new().generate_random_bytes(6).hex_encode()
	else:
		manager.store = MemoryStore.new()
	var setup := {"venue": "gent", "strength": 80, "discipline": "flying_200", "wins": Bracket.formats(preset)}
	if not manager.begin(setup, roster, 9301):
		check(false, "Start tournament")
		return
	var times := {"player": {"seconds": 10.0 + player_seed * 0.1, "reserve": 1.0}}
	var seed := 1
	for rider: Dictionary in roster.slice(1):
		if seed == player_seed:
			seed += 1
		times[rider.id] = {"seconds": 10.0 + seed * 0.1, "reserve": 0.8}
		seed += 1
	if not manager.finish_qualification(times):
		check(false, "Finish qualification")
		return
	var tournament: Dictionary = manager.state.active
	check(tournament.seeds[player_seed - 1] == "player", "Qualification seed")
	check(tournament.duels.size() == roster.size() - 1 + 1, "One extra duel for bronze")
	if roster.size() == 28 and player_seed <= 4:
		check(manager.next_heat().duel == "A%d" % (17 - player_seed), "Watch first opponent during bye")
	else:
		var first := manager.next_heat()
		check(not first.own and first.linked or roster.size() == 28 and first.own, "Linked duel before own first heat")
	var finals := []
	var heats := 0
	var tested_reload := false
	while not manager.next_heat().is_empty() and heats < 90:
		var heat := manager.next_heat()
		var duel: Dictionary = manager.state.active.duels[heat.duel]
		if heat.number == 2:
			check(heat.inside != duel.heats[0].inside, "Inside lane alternates")
		if heat.round in ["bronze", "gold"]:
			finals.append(heat.duel)
		var winner: String = heat.riders[1] if heat.number == 2 else heat.riders[0]
		var reserves := {heat.riders[0]: 0.55, heat.riders[1]: 0.60}
		if not manager.finish_heat(heat, {"winner": winner, "seconds": 38.0, "reserves": reserves, "method": "own" if heat.own else "simulated"}):
			check(false, "Commit heat")
			break
		heats += 1
		if not tested_reload and heat.number == 2:
			var pending := manager.next_heat()
			var reloaded := Manager.new()
			if use_disk: reloaded.store.folder = manager.store.folder
			else: reloaded.store = manager.store
			reloaded.load_session()
			check(reloaded.next_heat() == pending, "Reload preserves next heat and draw at 1-1")
			var restored: Dictionary = reloaded.state.active.entrants[roster[-1].id].jersey
			var original: Dictionary = roster[-1].jersey
			check(restored.get("skin_color") == original.get("skin_color") and restored.get("country_kit") == original.get("country_kit") and int(restored.number) == int(original.number), "Snapshot keeps outfit and skin color")
			manager = reloaded
			tested_reload = true
	tournament = manager.state.active
	check(tournament.standings.size() == roster.size(), "Full final standings")
	check(tournament.phase == "cooldown", "Finals lead to cooldown")
	for i in tournament.standings.size():
		check(tournament.standings.find(tournament.standings[i]) == i, "Unique final rank")
	var expected := ["E1", "E2"] if preset == "short" else ["E1", "E2", "E1", "E2", "E1", "E2"]
	check(finals == expected, "Bronze and gold heat order")
	check(manager.archive() and manager.state.archive.size() == 1, "Archive completed tournament")

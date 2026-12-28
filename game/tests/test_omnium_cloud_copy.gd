extends SceneTree
## The omnium saved in the Private Space is offered inside the omnium, not on the overview
## with all tournaments.
const ACCOUNT := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error:
		return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void:
		pass
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func offers(page: Node) -> Array:
	return page.body.find_children("*", "Button", true, false).filter(func(node): return node.text == "SYNC_OMNIUM_RESUME" and node.is_visible_in_tree())

func settle() -> void:
	for i in 3: await process_frame

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var client := root.get_node("AccountSync")
	var storage := preload("res://player_storage.gd")
	var original: String = storage.original_root
	storage.original_root = original.path_join("omnium-copy-" + Crypto.new().generate_random_bytes(8).hex_encode())
	client.config_path = storage.shared_path("test.cfg")
	client.local = ConfigFile.new()
	client.local.set_value("account", "did", ACCOUNT)
	var snapshot := {"status":"active", "lastSeenAt":"2026-12-20T10:30:40Z", "stages":[{}],
		"riders":[{"id":"me", "isPlayer":true}], "overall":[{"riderId":"me", "rank":1, "points":40}]}
	var folder: String = client._received().path_join("omnium")
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(folder.path_join("copy.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"standings":[snapshot]}))
	file.close()
	check(client.synced_omniums().size() == 1, "One omnium is saved in the Private Space")

	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await settle()
	game.bridge_devices.close_page()
	var menu = game.setup_panel
	var page = menu.tournament_page
	page.manager.state.active = {}
	menu.show_tournaments()
	await settle()
	check(page.is_visible_in_tree() and not page.opened and offers(page).is_empty(), "The overview only shows the tournaments")
	page._cloud_changed()
	await settle()
	check(offers(page).is_empty(), "Not after a sync either")
	menu.show_omnium_details()
	await settle()
	check(offers(page).size() == 1, "A new omnium offers the saved one")
	page.choosing_startlist = true
	page.refresh()
	check(offers(page).is_empty(), "Choosing riders is not interrupted by it")
	page.go_back()
	await settle()
	check(offers(page).size() == 1, "Back at the start of the omnium it is there again")
	page.go_back()
	await settle()
	check(not page.opened and offers(page).is_empty(), "And gone on the overview")
	game.free()
	client.local.clear()
	DirAccess.remove_absolute(folder.path_join("copy.json"))
	storage.original_root = original
	print("OMNIUM_CLOUD_COPY failures=", failures)
	quit(1 if failures else 0)

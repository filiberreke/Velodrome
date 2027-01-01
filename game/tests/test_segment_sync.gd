extends SceneTree
## Segment times of two computers end up in one ranking, on both of them.
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const Configuration := preload("res://atproto_configuration.gd")
class Client extends "res://account_sync.gd":
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func did() -> String: return "did:plc:segments"
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func ride(seconds: float, unix: int, watts := 300.0) -> Dictionary:
	return {"seconds": seconds, "watts": watts, "kmh": 14.27, "unix": unix, "bidon": false, "wet": true}

func received(value: Dictionary) -> Dictionary: return JSON.parse_string(JSON.stringify(value))

func seconds(records) -> Array: return records.times("trainer", "stockeu").map(func(entry): return float(entry.seconds))

func _initialize() -> void: call_deferred("run")

func run() -> void:
	_test_merge()
	_test_queue()
	print("SEGMENT_SYNC_OK" if failures == 0 else "SEGMENT_SYNC_FAILED %d" % failures)
	quit(failures)

func _test_merge() -> void:
	var laptop := Records.new("user://test_segments_a.json"); laptop.data = {}
	var tower := Records.new("user://test_segments_b.json"); tower.data = {}
	laptop.add("trainer", "stockeu", ride(151.234, 100), [0.0, 3.1, 6.2])
	laptop.add("trainer", "stockeu", ride(160.5, 200), [0.0, 3.3, 6.6])
	laptop.add("pc", "stockeu", ride(90.0, 300), [0.0, 1.0])
	tower.add("trainer", "stockeu", ride(149.876, 150), [0.0, 2.9, 5.8])
	var sent := Configuration.segment_snapshot(laptop, "stockeu")
	check(sent.times.size() == 2 and sent.times[0].durationMs == 151234 and sent.bestSplitsMs == [0, 3100, 6200], "Whole milliseconds go to the private space")
	check(Configuration.field_for(sent) == "settings:riderSegmentTimes:stockeu", "A segment is a field of its own")
	check(Configuration.segment_snapshot(laptop, "redoute").is_empty(), "Nothing to send without a time")
	check(Configuration.receive_segment(tower, received(sent)), "The other computer takes them over")
	check(seconds(tower) == [149.876, 151.234, 160.5], "Fastest first (%s)" % str(seconds(tower)))
	check(tower.data.splits.trainer.stockeu == [0.0, 2.9, 5.8], "Its own best ride keeps its splits")
	check(not Configuration.receive_segment(tower, received(sent)), "The same list again changes nothing")
	check(Configuration.receive_segment(laptop, received(Configuration.segment_snapshot(tower, "stockeu"))), "And back again")
	check(seconds(laptop) == seconds(tower) and laptop.data.splits.trainer.stockeu == [0.0, 2.9, 5.8], "Both have the same ranking and the splits of the best ride")
	check(JSON.stringify(Configuration.segment_snapshot(laptop, "stockeu")) == JSON.stringify(Configuration.segment_snapshot(tower, "stockeu")), "There is nothing left to exchange")
	check(laptop.times("pc", "stockeu").size() == 1 and tower.times("pc", "stockeu").is_empty(), "Times with the keyboard stay where they are")
	for i in 14: laptop.add("trainer", "stockeu", ride(140.0 + i, 1000 + i))
	Configuration.receive_segment(tower, received(Configuration.segment_snapshot(laptop, "stockeu")))
	check(tower.times("trainer", "stockeu").size() == Records.KEEP and seconds(tower)[0] == 140.0, "Ten times remain")
	var wide := Records.new("user://test_segments_c.json"); wide.data = {}
	for i in 10: wide.add("trainer", "ambleve", ride(100.0 + i, 1767100000 + i, 1234.0), range(123).map(func(at): return at * 12.345))
	check(JSON.stringify({"id": "x".repeat(36), "did": "x".repeat(64), "basis": [], "configuration": Configuration.segment_snapshot(wide, "ambleve")}).length() < 8000, "A full list fits in one message to the service")

## The client itself: its own file, the outbox and what the service reports.
func _test_queue() -> void:
	for file in [Records.PATH, Records.PATH + ".bak"]:
		if FileAccess.file_exists(file): DirAccess.rename_absolute(ProjectSettings.globalize_path(file), ProjectSettings.globalize_path(file + ".mine"))
	var own := Records.new()
	own.add("trainer", "stockeu", ride(151.0, 100), [0.0, 3.0])
	own.add("trainer", "luik", {"seconds": 700.0, "watts": 250.0, "unix": 90})
	own.save()
	var client := Client.new()
	client.config_path = "user://test_segment_sync.cfg"
	client._sync_segment_times({})
	var queued: Array = client.local.get_value("outbox", client.did(), [])
	check(queued.size() == 2, "Every segment with a time is queued (%d)" % queued.size())
	client._sync_segment_times({})
	check(client.local.get_value("outbox", client.did(), []).size() == 2, "Only once")
	var remote := {}
	for row in queued: remote[Configuration.field_for(row.configuration)] = {"value": received(row.configuration), "basis": [row.id]}
	client.local.set_value("outbox", client.did(), [])
	client._sync_segment_times(remote)
	check(client.local.get_value("outbox", client.did(), []).is_empty() and not client.segments_seen.is_empty(), "Nothing to do once the service has them")
	var other := Records.new("user://test_segments_d.json"); other.data = {}
	other.add("trainer", "stockeu", ride(148.0, 500), [0.0, 2.5])
	other.add("trainer", "redoute", ride(200.0, 600), [0.0, 5.0])
	var told: Array[String] = []
	client.configuration_applied.connect(func(field: String): told.append(field))
	remote["settings:riderSegmentTimes:stockeu"] = {"value": received(Configuration.segment_snapshot(other, "stockeu")), "basis": ["a", "b"]}
	remote["settings:riderSegmentTimes:redoute"] = {"value": received(Configuration.segment_snapshot(other, "redoute")), "basis": ["c"]}
	client._sync_segment_times(remote)
	var saved := Records.new()
	check(seconds(saved) == [148.0, 151.0] and saved.best("trainer", "redoute") == 200.0 and told.size() == 1, "Times of the other computer are saved here, and the palmares hears it")
	client._sync_segment_times(remote)
	queued = client.local.get_value("outbox", client.did(), [])
	check(queued.size() == 1 and queued[0].configuration.times.size() == 2 and queued[0].basis == ["a", "b"], "The combined list goes back once")
	client.free()
	for file in [Records.PATH, Records.PATH + ".bak", "user://test_segment_sync.cfg"]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
		if FileAccess.file_exists(file + ".mine"): DirAccess.rename_absolute(ProjectSettings.globalize_path(file + ".mine"), ProjectSettings.globalize_path(file))

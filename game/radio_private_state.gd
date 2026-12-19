extends RefCounted
## Shared owner-only Media Space event format. Local events are coalesced by
## field until the authenticated sidecar has durably accepted them.
const TYPE := "be.wielerpraat.media.playback.event"
const MAX_TIME := 9999999999999
const MAX_DURATION := 2592000000
var owner := ""
var events: Dictionary = {}
var outbox: Dictionary = {}

static func media_id(value: String) -> bool:
	return value.length() == 64 and value == value.to_lower() and value.is_valid_hex_number(false)

static func key(change: Dictionary) -> String:
	var kind := str(change.get("$type", "")).trim_prefix(TYPE + "#")
	match kind:
		"progress", "favourite": return kind + ":" + str(change.get("mediaId", ""))
		"feed": return kind + ":" + str(change.get("url", ""))
		"volume", "continuous", "queue": return kind
	return ""

static func valid(item: Dictionary) -> bool:
	if item.get("$type") != TYPE or not item.get("change") is Dictionary: return false
	var id := str(item.get("id", ""))
	if id.length() != 36 or id != id.to_lower() or id.substr(8,1) != "-" or id.substr(13,1) != "-" or id.substr(18,1) != "-" or id.substr(23,1) != "-" or id[14] != "4" or not "89ab".contains(id[19]) or id.replace("-", "").length() != 32 or not id.replace("-", "").is_valid_hex_number(false): return false
	var timestamp: Variant = item.get("changedAtMs", -1)
	if not _integer(timestamp, 0, MAX_TIME): return false
	var change: Dictionary = item.change
	var kind := str(change.get("$type", ""))
	if not kind.begins_with(TYPE + "#"): return false
	match kind.trim_prefix(TYPE + "#"):
		"progress":
			return media_id(str(change.get("mediaId", ""))) and _integer(change.get("positionMs"),0,MAX_DURATION) and _integer(change.get("durationMs"),0,MAX_DURATION) and change.positionMs <= change.durationMs and change.get("completed") is bool and (not change.completed or (change.durationMs > 0 and change.positionMs == change.durationMs))
		"favourite": return media_id(str(change.get("mediaId", ""))) and change.get("enabled") is bool
		"feed": return safe_feed(str(change.get("url", ""))) and change.get("enabled") is bool
		"volume": return _integer(change.get("permille"),0,1000)
		"continuous": return change.get("enabled") is bool
		"queue": return valid_queue(change.get("items"))
	return false

## The shared playlist: at most 100 entries, each episode once, playable through a
## WielerPraat GUID or an MP3 URL (with optional title and show for other players).
static func valid_queue(items: Variant) -> bool:
	if not items is Array or items.size() > 100: return false
	var seen := {}
	for entry in items:
		if not entry is Dictionary or not media_id(str(entry.get("mediaId", ""))) or seen.has(entry.mediaId): return false
		seen[entry.mediaId] = true
		for field in entry:
			if not field in ["$type", "mediaId", "guid", "audioUrl", "title", "show"]: return false
		var guid: Variant = entry.get("guid")
		var url: Variant = entry.get("audioUrl")
		if guid == null and url == null: return false
		for value in [guid, url]:
			if value != null and (not value is String or not safe_url(value)): return false
		if entry.get("title") != null and (not entry.title is String or entry.title.length() > 500): return false
		if entry.get("show") != null and (not entry.show is String or entry.show.length() > 200): return false
	return true

static func safe_url(url: String) -> bool:
	return preload("res://radio_feed.gd").web_url(url) and url.to_utf8_buffer().size() <= 4096 and not url.contains("\n") and not url.contains("\r") and not url.contains("\t")

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and value >= low and value <= high

static func safe_feed(url: String) -> bool:
	if not preload("res://radio_feed.gd").web_url(url) or url.to_utf8_buffer().size() > 4096: return false
	# Do not sync URLs with explicit HTTP basic-auth credentials.
	var authority := url.get_slice("://", 1).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	return not authority.is_empty() and not authority.contains("@") and not url.contains("\n") and not url.contains("\r") and not url.contains("\t")

static func change(kind: String, fields: Dictionary) -> Dictionary:
	var result := fields.duplicate()
	result["$type"] = TYPE + "#" + kind
	return result

static func newer(a: Dictionary, b: Dictionary) -> bool:
	return int(a.changedAtMs) > int(b.changedAtMs) or (int(a.changedAtMs) == int(b.changedAtMs) and str(a.id) > str(b.id))

static func _id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0,8),hex.substr(8,4),hex.substr(12,4),hex.substr(16,4),hex.substr(20)]

func configure(did: String, saved: Variant) -> bool:
	owner = did
	events.clear()
	outbox.clear()
	if owner.is_empty() or not saved is Dictionary or saved.get("owner") != owner: return false
	for field in saved.get("events", {}):
		var item: Variant = saved.events[field]
		if item is Dictionary and valid(item) and key(item.change) == field: events[field] = item
	for field in saved.get("outbox", {}):
		var item: Variant = saved.outbox[field]
		if item is Dictionary and valid(item) and events.has(field) and events[field].id == item.id:
			outbox[field] = item
	return true

func serialize() -> Dictionary:
	return {"owner": owner, "events": events, "outbox": outbox}

func record(value: Dictionary, at_ms: int = -1) -> bool:
	if owner.is_empty(): return false
	var field := key(value)
	if field.is_empty(): return false
	var previous: Dictionary = events.get(field, {})
	if not previous.is_empty() and previous.change == value: return false
	var time := int(Time.get_unix_time_from_system() * 1000.0) if at_ms < 0 else at_ms
	# User edits made after observing remote state win even if clocks differ.
	if at_ms < 0 and not previous.is_empty(): time = maxi(time, int(previous.changedAtMs) + 1)
	var item := {"$type": TYPE, "id": _id(), "changedAtMs": mini(time, MAX_TIME), "change": value}
	if not valid(item): return false
	if not previous.is_empty() and not newer(item,previous): return false
	events[field] = item
	outbox[field] = item
	return true

func merge(snapshot: Variant) -> Array[Dictionary]:
	var changed: Array[Dictionary] = []
	if owner.is_empty() or not snapshot is Dictionary or snapshot.get("did") != owner or not snapshot.get("events") is Array: return changed
	for item in snapshot.events:
		if not item is Dictionary or not valid(item): continue
		var field := key(item.change)
		var previous: Dictionary = events.get(field, {})
		if previous.is_empty() or newer(item, previous):
			events[field] = item
			changed.append(item)
			if outbox.has(field) and newer(item,outbox[field]): outbox.erase(field)
	return changed

func acknowledge(item: Dictionary) -> void:
	var field := key(item.change)
	if outbox.has(field) and outbox[field].id == item.id: outbox.erase(field)

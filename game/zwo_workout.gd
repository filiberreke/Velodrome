extends RefCounted
## ZWO reader for the Velodrome training engine. Durations are seconds,
## power values are FTP fractions, not absolute watts.
const Library := preload("res://workout_library.gd")
## Files differ in capitals ("Freeride"), so names are compared in lower case.
const KINDS := {"warmup":"Warmup", "cooldown":"Cooldown", "steadystate":"SteadyState", "solidstate":"SteadyState",
	"ramp":"Ramp", "freeride":"FreeRide", "intervalst":"IntervalsT", "maxeffort":"MaxEffort"}
var error := ""
var name := ""
var description := ""
var author := ""
var blocks: Array[Dictionary] = []
var skipped := PackedStringArray() ## Parts of the file this game cannot ride.

func _number(attrs: Dictionary, key: String, fallback: float = -1.0) -> float:
	if not attrs.has(key): return fallback
	var value := str(attrs[key])
	return float(value) if value.is_valid_float() else -1.0

func _attrs(parser: XMLParser) -> Dictionary:
	var result := {}
	for i in range(parser.get_attribute_count()):
		result[parser.get_attribute_name(i)] = parser.get_attribute_value(i)
	return result

func _average(attrs: Dictionary, key: String, low: String, high: String) -> float:
	var value := _number(attrs, key)
	if value >= 0: return value
	var first := _number(attrs, low)
	var second := _number(attrs, high, first)
	return (first + second) * 0.5 if first >= 0 and second >= 0 else -1.0

func _cadence(attrs: Dictionary, key: String = "Cadence") -> int:
	return maxi(0, roundi(_average(attrs, key, key + "Low", key + "High")))

func _append(kind: String, attrs: Dictionary) -> bool:
	if kind == "IntervalsT":
		var count := int(_number(attrs, "Repeat"))
		var block := {"repeat":count, "on_duration":_number(attrs, "OnDuration"), "off_duration":_number(attrs, "OffDuration"),
			"on_power":_average(attrs, "OnPower", "PowerOnLow", "PowerOnHigh"), "off_power":_average(attrs, "OffPower", "PowerOffLow", "PowerOffHigh")}
		if count < 1 or count > 500 or block.on_duration <= 0 or block.off_duration <= 0 or block.on_power < 0 or block.off_power < 0:
			error = String(TranslationServer.translate("WORKOUT_INVALID_ZWO_BLOCK")) + kind
			return false
		if _cadence(attrs) > 0: block["on_cadence"] = _cadence(attrs)
		if _cadence(attrs, "CadenceResting") > 0: block["off_cadence"] = _cadence(attrs, "CadenceResting")
		blocks.append_array(Library.expand_intervals(block))
		return true
	var duration := _number(attrs, "Duration")
	var low := _number(attrs, "PowerLow", _number(attrs, "Power", 0.0))
	var high := _number(attrs, "PowerHigh", _number(attrs, "Power", low))
	var max_effort := kind == "MaxEffort"
	if max_effort:
		# A sprint has no target: ride it without ERG, with a message.
		kind = "FreeRide"; low = 0.0; high = 0.0
	if duration <= 0 or duration > 86400 or low < 0 or high < 0:
		error = String(TranslationServer.translate("WORKOUT_INVALID_ZWO_BLOCK")) + kind
		return false
	var block := {"kind":kind, "duration":duration, "power_low":low, "power_high":high, "events":[],
		"ftptest":attrs.get("ftptest", "0") == "1", "ramptest":attrs.get("ramptest", "0") == "1"}
	if max_effort: block.events.append({"time":0.0, "message":String(TranslationServer.translate("WORKOUT_MAX_EFFORT"))})
	if _cadence(attrs) > 0: block["cadence"] = _cadence(attrs)
	blocks.append(block)
	return true

func parse(xml: String) -> bool:
	error = ""
	name = ""
	description = ""
	author = ""
	blocks.clear()
	skipped.clear()
	var parser := XMLParser.new()
	if parser.open_buffer(xml.to_utf8_buffer()) != OK:
		error = String(TranslationServer.translate("WORKOUT_ZWO_OPEN_FAILED"))
		return false
	var field := ""
	var in_workout := false
	var inside := "" # The block whose end tag is still to come.
	var first := 0 # First step of the latest block; a message counts from there.
	while true:
		var status := parser.read()
		if status == ERR_FILE_EOF: break
		if status != OK:
			error = String(TranslationServer.translate("WORKOUT_ZWO_OPEN_FAILED"))
			return false
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var kind := parser.get_node_name().to_lower()
				if not in_workout:
					if kind in ["name", "description", "author"] and not parser.is_empty(): field = kind
					elif kind == "workout": in_workout = not parser.is_empty()
				elif kind == "textevent":
					var a := _attrs(parser)
					var event := {"time":_number(a, "timeoffset"), "message":str(a.get("message", ""))}
					if blocks.is_empty() or event.time < 0 or Library.place_events(blocks.slice(first), [event]) > 0: _skip(kind)
				elif KINDS.has(kind):
					first = blocks.size()
					if not _append(KINDS[kind], _attrs(parser)): return false
					if Library.total_seconds(blocks) > 86400:
						error = String(TranslationServer.translate("WORKOUT_ZWO_TOO_LONG"))
						return false
					if not parser.is_empty(): inside = kind
				elif inside.is_empty(): _skip(parser.get_node_name())
			XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
				match field:
					"name": name += parser.get_node_data()
					"description": description += parser.get_node_data()
					"author": author += parser.get_node_data()
			XMLParser.NODE_ELEMENT_END:
				var kind := parser.get_node_name().to_lower()
				if kind == field: field = ""
				if kind == inside: inside = ""
				if kind == "workout": in_workout = false
	if blocks.is_empty():
		error = String(TranslationServer.translate("WORKOUT_ZWO_NO_BLOCKS"))
		return false
	return true

func _skip(kind: String) -> void:
	if kind not in skipped: skipped.append(kind)

func duration() -> float:
	var total := 0.0
	for block in blocks: total += float(block.duration)
	return total

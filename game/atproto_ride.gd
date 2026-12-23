extends RefCounted

const NS := "be.wielerpraat.velodrome.temp."
const InputMode := preload("res://ride_input.gd")
const Scores := preload("res://omnium/omnium_scoring.gd")
const Formats := preload("res://omnium/omnium_formats.gd")
const KINDS := {"race":"race", "derny":"derny", "madison":"madison", "free_ride":"freeRide",
	"take_lap":"takeLap", "flying_start":"flyingStart", "ftp_test":"ftpTest", "erg_workout":"ergWorkout"}
const DISCIPLINES := ["scratch", "points", "elimination", "keirin", "individualPursuit",
	"teamPursuit", "madison", "timeTrial", "tempo", "flyingLap", "omnium", "h2hSprint", "flying200"]
const MEASUREMENTS := {
	"avg_power_w":["averagePowerMilliwatts",1000], "max_power_w":["maxPowerMilliwatts",1000],
	"avg_game_speed_kmh":["averageSpeedMmPerSecond",1000.0/3.6], "max_game_speed_kmh":["maxSpeedMmPerSecond",1000.0/3.6],
	"avg_heart_rate_bpm":["averageHeartRateMilliBpm",1000], "max_heart_rate_bpm":["maxHeartRateMilliBpm",1000],
	"avg_cadence_rpm":["averageCadenceMilliRpm",1000], "max_cadence_rpm":["maxCadenceMilliRpm",1000],
}
const TRAINING := {"ftp_w":["ftpEstimateMilliwatts",1000], "ftp_reference_w":["ftpReferenceMilliwatts",1000],
	"mean_power_w":["meanPowerMilliwatts",1000], "peak_power_w":["peakPowerMilliwatts",1000],
	"entry_speed_kmh":["entrySpeedMmPerSecond",1000.0/3.6], "start_speed_kmh":["startSpeedMmPerSecond",1000.0/3.6],
	"peloton_kmh":["pelotonSpeedMmPerSecond",1000.0/3.6], "completed_kmh":["completedSpeedMmPerSecond",1000.0/3.6],
	"assisted_seconds":["assistedMs",1000], "gained_m":["gainedMm",1000], "time_limit_s":["timeLimitMs",1000],
	"attempts":["attempts",1],"successes":["successes",1],"target":["target",1]}
const TRAINING_FLAGS := {"exercise_success":"exerciseSuccess","advanced":"advanced","completed":"completed"}
const PERFORMANCE := {"rank":["rank",1], "finish_seconds":["finishMs",1000],
	"points":["points",1], "lap_credit":["lapCredit",1], "eliminated_at_s":["eliminatedAtMs",1000]}

static func stable_id(parts: Array) -> String:
	return "v-" + JSON.stringify(["velodrome:v1"] + parts).sha256_text()

static func ride_id(local_id: String) -> String:
	return stable_id(["legacy", "activity.ride", local_id])

static func attempt_id(omnium: String, discipline: String, local_id: String) -> String:
	return local_id if local_id.begins_with("v-") and local_id.length() == 66 else stable_id(["attempt",omnium,discipline,local_id])

static func date(seconds: Variant) -> String:
	var milliseconds := roundi(float(seconds)*1000.0)
	var base := Time.get_datetime_string_from_unix_time(int(float(milliseconds) / 1000.0))
	return base + "Z" if milliseconds % 1000 == 0 else base + (".%03dZ" % (milliseconds % 1000))

static func unix(value: Variant) -> int:
	return Time.get_unix_time_from_datetime_string(str(value).trim_suffix("Z").get_slice(".",0))

static func power_record_ride_id(id: String) -> String:
	return id.trim_prefix("atproto-") if id.begins_with("atproto-v-") else ride_id(id)

static func eligible(entry: Dictionary) -> bool:
	var mode := int(entry.get("race_mode", -1))
	var source := str(entry.get("power_source", ""))
	return (InputMode.trainer(entry) and not entry.get("synced_activity", false)
		and (source in ["physical", "mixed"] or (source == "manual" and entry.get("trainer_virtual", false)))
		and entry.get("final", true)
		and float(entry.get("started_unix", 0)) > 0 and KINDS.has(entry.get("kind"))
		and (entry.kind != "race" or (not entry.get("partial", false) and entry.get("result_final", false)
			and mode >= 0 and mode != 10 and mode < DISCIPLINES.size())))

static func venue(entry: Dictionary) -> Dictionary:
	var id := str(entry.get("venue_id", ""))
	if id.is_empty(): return {}
	var data := {"venueId":id}
	if entry.has("geometry_version"): data.geometryVersion = int(entry.geometry_version)
	if float(entry.get("lap_length_m", 0)) > 0: data.lapLengthMm = roundi(entry.lap_length_m * 1000)
	return data

static func _scale(source: Dictionary, target: Dictionary, fields: Dictionary) -> void:
	for key in fields:
		var value: Variant = source.get(key)
		if (value is int or value is float) and is_finite(float(value)):
			target[fields[key][0]] = roundi(float(value) * fields[key][1])

static func _unscale(source: Dictionary, target: Dictionary, fields: Dictionary) -> void:
	for key in fields:
		if source.has(fields[key][0]): target[key] = float(source[fields[key][0]]) / fields[key][1]

static func safe_text(value: Variant, max_bytes: int = 256) -> String:
	var result := str(value).left(100)
	while result.to_utf8_buffer().size() > max_bytes: result = result.left(result.length() - 1)
	return result

static func encode(entry: Dictionary) -> Dictionary:
	var start := float(entry.started_unix)
	var end := maxf(start, float(entry.get("ended_unix", start + float(entry.get("duration_s", 0)))))
	var source := str(entry.get("power_source", "unknown"))
	var virtual := bool(entry.get("trainer_virtual", false))
	if virtual and source == "physical": source = "manual"
	var provenance := {"physical":"measured", "manual":"simulated", "mixed":"mixed"}.get(source, "unknown") as String
	var data := {"$type":NS+"activity.ride", "id":ride_id(str(entry.id)), "kind":KINDS[entry.kind],
		"startedAt":date(start), "endedAt":date(end), "updatedAt":date(end),
		"durationMs":roundi(float(entry.get("duration_s", end - start)) * 1000),
		"distanceMm":roundi(float(entry.get("distance_m", 0)) * 1000.0),
		"powerSource":source, "powerProvenance":provenance, "controlMode":"trainer", "final":true, "stats":{},
		"trainingHistory":entry.get("training_history", false), "withGps":entry.get("with_gps", false)}
	if virtual: data.trainerVirtual = true
	if entry.get("partial", false): data.partial = true
	var local_start := str(entry.get("started_local", "")).left(64)
	if not local_start.is_empty(): data.startedLocal = local_start
	var title := safe_text(entry.get("title", ""))
	if not title.is_empty(): data.title = title
	_scale(entry, data.stats, MEASUREMENTS)
	var track := venue(entry)
	if not track.is_empty(): data.venue = track
	var refs := {}
	_scale(entry.get("analysis_references", {}), refs, {
		"ftp_w":["ftpMilliwatts",1000], "weight_kg":["weightGrams",1000], "hr_max_bpm":["maxHeartRateBpm",1]})
	if not refs.is_empty(): data.analysisReferences = refs
	if entry.has("lap_times_s"):
		var laps := []
		for seconds in entry.lap_times_s:
			if float(seconds) > 0 and laps.size() < 4096: laps.append(roundi(float(seconds) * 1000))
		data.lapTimesMs = laps
	if entry.has("lap_timer_offset_s"): data.lapTimerOffsetMs = roundi(float(entry.lap_timer_offset_s) * 1000)
	var omnium := str(entry.get("omnium_id", ""))
	if not omnium.is_empty(): data.omniumId = stable_id(["legacy","race.omnium",omnium])
	var sprint := str(entry.get("sprint_tournament_id", ""))
	if not sprint.is_empty(): data.sprintTournamentId = stable_id(["legacy", "race.sprintTournament", sprint])
	if entry.kind == "race":
		var category := {"discipline":DISCIPLINES[int(entry.race_mode)], "powerSource":source, "omniumStage":not omnium.is_empty()}
		_scale(entry, category, {"difficulty":["difficultyPermille",10],"event_distance_m":["eventDistanceMm",1000],
			"participants":["participants",1],"team_size":["teamSize",1]})
		for fields in [["venue_id","venueId"],["geometry_version","geometryVersion"],["format","format"],
			["start_type","startType"],["leadout","leadout"],["opponent_kind","opponentKind"],["resistance_mode","resistanceMode"]]:
			var value: Variant = entry.get(fields[0])
			if value != null and (not value is String or not value.is_empty()):
				category[fields[1]] = str(value).to_lower() if fields[1] == "resistanceMode" else value
		var performance := {}
		var result: Dictionary = entry.get("result", {})
		_scale(result, performance, PERFORMANCE)
		if result.has("outcome"): performance.outcome = "eliminated"
		if result.has("splits"): performance.splitsMs = result.splits.map(func(x): return roundi(float(x)*1000))
		if result.has("sprints"):
			performance.sprints = result.sprints.map(func(x): return {"lap":int(x.lap),"rank":int(x.rank),"points":int(x.points)})
		if result.has("lap_events"):
			performance.lapEvents = result.lap_events.map(func(x): return {"elapsedMs":roundi(float(x.seconds)*1000),"delta":int(x.delta)})
		data.race = {"category":category,"performance":performance}
		var attempt := str(entry.get("attempt_id", ""))
		if not attempt.is_empty(): data.race.attemptId = attempt_id(data.omniumId,category.discipline,attempt)
	else:
		var training := {}
		_scale(entry,training,TRAINING)
		if training.has("target") and training.target not in [10,20]: training.erase("target")
		for flag in TRAINING_FLAGS:
			if entry.get(flag) is bool: training[TRAINING_FLAGS[flag]] = entry[flag]
		if not training.is_empty(): data.training = training
	return data

static func decode(data: Dictionary) -> Dictionary:
	var entry := {"id":"atproto-"+str(data.id),"version":1,"status":"unavailable","synced_activity":true,
		"kind":KINDS.find_key(data.kind),"title":str(data.get("title", "")),
		"training_history": data.get("trainingHistory", false),"final":true,"with_gps":data.get("withGps", false),
		"training_upload":false,"fit_eligible":false,"control_mode":"trainer","power_source":data.powerSource,
		"trainer_virtual":data.get("trainerVirtual",false),"partial":data.get("partial",false),
		"started_unix":unix(data.startedAt),"ended_unix":unix(data.endedAt),
		"duration_s":float(data.durationMs)/1000.0,"distance_m":float(data.distanceMm)/1000.0}
	_unscale(data.get("stats", {}), entry, MEASUREMENTS)
	var track: Dictionary = data.get("venue", {})
	if data.has("startedLocal"): entry.started_local = data.startedLocal
	if track.has("venueId"): entry.venue_id = track.venueId
	if track.has("geometryVersion"): entry.geometry_version = int(track.geometryVersion)
	if track.has("lapLengthMm"): entry.lap_length_m = float(track.lapLengthMm)/1000.0
	if data.has("training"):
		_unscale(data.training,entry,TRAINING)
		for flag in TRAINING_FLAGS:
			if data.training.has(TRAINING_FLAGS[flag]): entry[flag] = data.training[TRAINING_FLAGS[flag]]
	if data.has("withGps") and track.has("venueId"):
		entry.location = preload("res://venues/venue_catalog.gd").location(str(track.venueId))
	if data.has("omniumId"): entry.omnium_id = data.omniumId
	if data.has("sprintTournamentId"): entry.sprint_tournament_sync_id = data.sprintTournamentId
	if data.has("analysisReferences"):
		entry.analysis_references = {}
		_unscale(data.analysisReferences, entry.analysis_references, {
			"ftp_w":["ftpMilliwatts",1000], "weight_kg":["weightGrams",1000], "hr_max_bpm":["maxHeartRateBpm",1]})
	if data.has("lapTimesMs"): entry.lap_times_s = data.lapTimesMs.map(func(x): return float(x)/1000.0)
	if data.has("lapTimerOffsetMs"): entry.lap_timer_offset_s = float(data.lapTimerOffsetMs)/1000.0
	if data.has("race"):
		var category: Dictionary = data.race.category
		var result: Dictionary = data.race.performance
		entry.race_mode = DISCIPLINES.find(category.discipline)
		entry.discipline = category.discipline
		entry.result_final = true
		entry.result = {}
		_unscale(category, entry, {"difficulty":["difficultyPermille",10],"event_distance_m":["eventDistanceMm",1000],
			"participants":["participants",1],"team_size":["teamSize",1]})
		for fields in [["format","format"],["startType","start_type"],["leadout","leadout"],
			["opponentKind","opponent_kind"],["resistanceMode","resistance_mode"]]:
			if category.has(fields[0]): entry[fields[1]] = category[fields[0]]
		_unscale(result, entry.result, PERFORMANCE)
		if result.has("outcome"): entry.result.outcome = "PERFORMANCE_ELIMINATED"
		if result.has("splitsMs"): entry.result.splits = result.splitsMs.map(func(x): return float(x)/1000.0)
		if result.has("sprints"): entry.result.sprints = result.sprints
		if result.has("lapEvents"):
			entry.result.lap_events = result.lapEvents.map(func(x): return {"seconds":float(x.elapsedMs)/1000.0,"delta":int(x.delta)})
		if data.race.has("attemptId"): entry.attempt_id = data.race.attemptId
		if data.race.has("omniumStanding"): entry.omnium_standing = data.race.omniumStanding
	return entry

static func omnium_race_standing(tournament: Dictionary, race: Dictionary) -> Dictionary:
	var attempt := str(race.get("attempt_id", ""))
	if attempt.is_empty(): return {}
	var completed := 0
	var results: Array = tournament.results
	for result in results:
		completed += 1
		if str(result.get("attempt_id", "")) == attempt: break
	if completed == 0 or str(results[completed - 1].get("attempt_id", "")) != attempt: return {}
	var riders: Array = tournament.riders
	var player := ""
	for rider in riders:
		if rider.get("is_player", false): player = str(rider.id)
	if player.is_empty(): return {}
	var through_race := results.slice(0, completed)
	var scores := Scores.totals(riders, through_race)
	var rank := 1
	for id in scores:
		if Scores.compare(str(id), player, scores, through_race) < 0: rank += 1
	return {"rank":rank, "points":int(scores[player]), "participants":riders.size(), "completedEvents":completed}

static func omnium_snapshot(tournament: Dictionary, shared: Dictionary) -> Dictionary:
	var local_id := str(tournament.id)
	var data := {"$type":NS+"sync.operation#omniumProgress","id":stable_id(["legacy","race.omnium",local_id]),
		"originId":local_id,"status":tournament.status,"format":tournament.format,"strengthPermille":roundi(float(tournament.strength)*10),
		"riders":[],"stages":[],"energy":[],"overall":[],"lastSeenAt":date(tournament.last_seen)}
	var track := venue(tournament)
	if not track.is_empty(): data.venue = track
	for keys in [["started","startedAt"],["last_finish","lastFinishedAt"],["ended","endedAt"]]:
		if int(tournament.get(keys[0],0)) > 0: data[keys[1]] = date(tournament[keys[0]])
	var ids := {}
	for rider in tournament.riders:
		var key := str(rider.id)
		ids[key] = stable_id(["participant",data.id,key])
		var display := safe_text(rider.get("name", key))
		var row := {"id":ids[key],"legacyRiderId":key,"isPlayer":rider.get("is_player",false),
			"displayName":display if not display.is_empty() else key,"country":str(rider.country),"appearance":{}}
		if rider.get("category") in ["men","women"]: row.category = rider.category
		var kit: Dictionary = rider.get("jersey", {})
		var look: Dictionary = row.appearance
		for style_key in LOOK:
			var style_value: Variant = kit.get(style_key)
			if style_value != null and (not style_value is String or not style_value.is_empty()): look[LOOK[style_key]] = style_value
		if kit.get("visor") in ["donker", "doorzichtig"]:
			look.visor = "dark" if kit.visor == "donker" else "transparent"
		var hair := str(kit.get("hair_style", ""))
		if HAIR.has(hair): look.hairStyle = HAIR[hair]
		for style_key in LOOK_COLORS:
			var color := str(kit.get(style_key, ""))
			if style_key == "skin_color":
				var raw: Variant = kit.get(style_key)
				if not raw is String: continue
				color = color.strip_edges().trim_prefix("#")
				if color.length() != 6: continue
			if Color.html_is_valid(color): look[LOOK_COLORS[style_key]] = "#" + Color.html(color).to_html(false)
		for image_key in ["skinsuit_png","helmet_png"]:
			var code := _kit_code(str(kit.get(image_key, "")), image_key)
			if not code.is_empty(): look["skinsuit" if image_key == "skinsuit_png" else "helmet"] = {
				"$type":NS+"actor.appearance#builtInImage","code":code}
		var morphs := {}
		_scale(rider.get("morphs",{}),morphs,MORPHS)
		if not morphs.is_empty(): look.morphs = morphs
		var performance := {}
		var profile := int(rider.get("profile",0))
		if profile > 0 and profile < 4:
			performance = {"type": ["", "timeTrialist","sprinter","attacker"][profile],
				"cpFactorPermille":roundi(float(rider.get("cp_factor",1))*1000),
				"maxPowerFactorPermille":roundi(float(rider.get("max_power_factor",1))*1000),
				"wPrimeFactorPermille":roundi(float(rider.get("w_prime_factor",1))*1000)}
			row.performance = performance
			row.resolvedPower = {}
			_scale(rider,row.resolvedPower,RESOLVED)
		if int(rider.get("slot",0)) > 0: row.slot = int(rider.slot)
		var records := {}
		_scale(rider.get("records",{}),records,RECORDS)
		if not records.is_empty(): row.records = records
		data.riders.append(row)
	for result in tournament.results:
		var stage := {"discipline":str(result.discipline),"standings":[]}
		var attempt := str(result.get("attempt_id", ""))
		if not attempt.is_empty():
			stage.attemptId = attempt_id(data.id,stage.discipline,attempt)
			var shared_id := str(shared.get(attempt,result.get("synced_ride_id","")))
			if not shared_id.is_empty(): stage.rideId = shared_id
		if int(result.get("finished_unix",0)) > 0: stage.finishedAt = date(result.finished_unix)
		var stage_venue := venue(result)
		if not stage_venue.is_empty(): stage.venue = stage_venue
		for key in result.order:
			var row := {"riderId":ids[key]}
			for keys in [["finish_times","finishMs",1000],["lap_credits","lapCredit",1],["points","points",1],
				["gains","gains",1],["losses","losses",1]]:
				var value: Variant = result.get(keys[0], {}).get(key)
				if value != null and (keys[1] != "finishMs" or float(value) > 0):
					row[keys[1]] = roundi(float(value)*keys[2])
			stage.standings.append(row)
		if result.has("laps"): stage.laps = int(result.laps)
		if result.has("elimination_order"): stage.eliminationOrder = result.elimination_order.map(func(id): return ids[id])
		if result.has("elimination_interval_m"): stage.eliminationIntervalMm = roundi(float(result.elimination_interval_m)*1000)
		if result.has("sprints"):
			stage.sprints = []
			for sprint in result.sprints:
				var crossings := []
				for i in range(sprint.order.size()):
					crossings.append({"riderId":ids[sprint.order[i]],"elapsedMs":roundi(float(sprint.times[i])*1000),
						"points":int(sprint.awards[i])})
				stage.sprints.append({"lap":int(sprint.lap),"elapsedMs":roundi(float(sprint.seconds)*1000),"crossings":crossings})
		if result.has("final_sprint_order"):
			stage.finalSprint = result.final_sprint_order.map(func(id):
				return {"riderId":ids[id],"elapsedMs":roundi(float(result.final_sprint_times[id])*1000)})
		data.stages.append(stage)
	for key in tournament.energy:
		if not ids.has(key): continue
		var energy: Dictionary = tournament.energy[key]
		var row := {"riderId":ids[key],"reservePermille":roundi(float(energy.reserve)*1000),
			"recordedAt":date(energy.timestamp)}
		_scale(energy, row, {"wprime_j":["wPrimeMillijoules",1000],"capacity_j":["capacityMillijoules",1000]})
		data.energy.append(row)
	var scores := Scores.totals(tournament.riders,tournament.results)
	var order: Array = scores.keys()
	order.sort_custom(func(a, b):
		var difference := Scores.compare(a,b,scores,tournament.results)
		return difference < 0 if difference != 0 else str(a) < str(b))
	var rank := 1
	for i in range(order.size()):
		if i > 0 and Scores.compare(order[i-1],order[i],scores,tournament.results) != 0: rank = i + 1
		data.overall.append({"riderId":ids[order[i]],"rank":rank,"points":int(scores[order[i]])})
	return data


const LOOK := {"country_kit":"countryKit","jersey_design":"jerseyDesign","number":"number"}
const LOOK_COLORS := {"jersey_color":"jerseyColor","jersey_secondary":"jerseySecondaryColor",
	"shorts_color":"shortsColor","helmet_color":"helmetColor","hair_color":"hairColor","skin_color":"skinColor",
	"bike_frame_color":"bikeFrameColor","bike_accent_color":"bikeAccentColor","bike_disc_color":"bikeDiscColor"}
const HAIR := {"low_bun":"lowBun","ponytail":"ponytail","short":"short"}
const MORPHS := {"ShoulderWidth":["shoulderWidthPermille",1000],"TorsoMass":["torsoMassPermille",1000],
	"HipWidth":["hipWidthPermille",1000],"ThighMass":["thighMassPermille",1000],
	"CalfMass":["calfMassPermille",1000],"ArmMass":["armMassPermille",1000]}
const RESOLVED := {"cp_w":["cpMilliwatts",1000],"max_power_w":["maxPowerMilliwatts",1000],"w_prime_j":["wPrimeMillijoules",1000]}
const RECORDS := {"record_250m_s":["best250mMs",1000],"record_1000m_s":["best1000mMs",1000],"record_4000m_s":["best4000mMs",1000],
	"best_5s_w":["best5sMilliwatts",1000],"best_15s_w":["best15sMilliwatts",1000],"best_60s_w":["best60sMilliwatts",1000]}

static func _kit_code(filename: String, key: String) -> String:
	var name := "skinsuit.png" if key == "skinsuit_png" else "helmet.png"
	var prefix := "res://assets/riders/national_kits/"
	if not filename.begins_with(prefix) or filename.get_file() != name: return ""
	var country := filename.trim_prefix(prefix).get_base_dir()
	return country if country.is_valid_identifier() else ""

static func restore_omnium(data: Dictionary) -> Dictionary:
	var tournament := {"id":data.originId,"status":data.status,"format":data.format,"strength":float(data.strengthPermille)/10.0,
		"riders":[],"results":[],"energy":{},"attempt":{},"last_seen":unix(data.lastSeenAt),"last_finish":0,"started":0}
	for keys in [["startedAt","started"],["lastFinishedAt","last_finish"],["endedAt","ended"]]:
		if data.has(keys[0]): tournament[keys[1]] = unix(data[keys[0]])
	_decode_venue(data.get("venue",{}),tournament)
	var ids := {}
	for row in data.riders:
		var key := str(row.get("legacyRiderId",row.id))
		if ids.values().has(key): return {}
		ids[row.id] = key
		var rider := {"id":key,"name":row.displayName,"country":row.country,"is_player":row.isPlayer,"profile":0,
			"jersey":{"country":row.country},"morphs":{},"records":{}}
		if row.has("category"):
			rider.category = row.category
			rider.jersey.category = row.category
		if row.has("slot"): rider.slot = int(row.slot)
		if not row.isPlayer:
			var form: Dictionary = row.get("performance",{})
			rider.profile = ["","timeTrialist","sprinter","attacker"].find(form.get("type","timeTrialist"))
			rider.cp_factor = float(form.get("cpFactorPermille",1000))/1000.0
			rider.max_power_factor = float(form.get("maxPowerFactorPermille",1000))/1000.0
			rider.w_prime_factor = float(form.get("wPrimeFactorPermille",1000))/1000.0
		_unscale(row.get("resolvedPower",{}),rider,RESOLVED)
		_unscale(row.get("records",{}),rider.records,RECORDS)
		var look: Dictionary = row.appearance
		for key_name in LOOK:
			if look.has(LOOK[key_name]): rider.jersey[key_name] = look[LOOK[key_name]]
		for key_name in LOOK_COLORS:
			if look.has(LOOK_COLORS[key_name]): rider.jersey[key_name] = look[LOOK_COLORS[key_name]]
		if look.has("visor"): rider.jersey.visor = "donker" if look.visor == "dark" else "doorzichtig"
		if look.has("hairStyle"): rider.jersey.hair_style = HAIR.find_key(look.hairStyle)
		_unscale(look.get("morphs",{}),rider.morphs,MORPHS)
		for keys in [["skinsuit","skinsuit_png","skinsuit.png"],["helmet","helmet_png","helmet.png"]]:
			var image: Dictionary = look.get(keys[0],{})
			var code := str(image.get("code",""))
			if code.is_valid_identifier():
				var filename := "res://assets/riders/national_kits/%s/%s" % [code,keys[2]]
				if ResourceLoader.exists(filename,"Texture2D"): rider.jersey[keys[1]] = filename
		tournament.riders.append(rider)
	for stage in data.stages:
		var result := {"discipline":stage.discipline,"order":[],"finish_times":{},"lap_credits":{},"points":{},
			"gains":{},"losses":{},"attempt_id":stage.get("attemptId","")}
		if stage.has("rideId"):
			result.synced_ride_id = stage.rideId
			result.activity_id = "atproto-" + str(stage.rideId)
		if stage.has("finishedAt"): result.finished_unix = unix(stage.finishedAt)
		_decode_venue(stage.get("venue",{}),result)
		for row in stage.standings:
			var key: String = ids[row.riderId]
			result.order.append(key)
			result.finish_times[key] = float(row.get("finishMs",-1000))/1000.0
			for keys in [["lapCredit","lap_credits"],["points","points"],["gains","gains"],["losses","losses"]]:
				if row.has(keys[0]): result[keys[1]][key] = int(row[keys[0]])
		if stage.has("laps"): result.laps = int(stage.laps)
		if stage.has("eliminationOrder"): result.elimination_order = stage.eliminationOrder.map(func(id): return ids[id])
		if stage.has("eliminationIntervalMm"): result.elimination_interval_m = float(stage.eliminationIntervalMm)/1000.0
		if stage.has("sprints"):
			result.sprints = []
			for sprint in stage.sprints:
				result.sprints.append({"lap":int(sprint.lap),"seconds":float(sprint.elapsedMs)/1000.0,
					"order":sprint.crossings.map(func(row): return ids[row.riderId]),
					"times":sprint.crossings.map(func(row): return float(row.get("elapsedMs",0))/1000.0),
					"awards":sprint.crossings.map(func(row): return int(row.get("points",0)))})
		if stage.has("finalSprint"):
			result.final_sprint_order = []
			result.final_sprint_times = {}
			for row in stage.finalSprint:
				var key: String = ids[row.riderId]
				result.final_sprint_order.append(key)
				result.final_sprint_times[key] = float(row.elapsedMs)/1000.0
		tournament.results.append(result)
	for energy in data.energy:
		var row := {"reserve":float(energy.reservePermille)/1000.0,"timestamp":unix(energy.recordedAt)}
		_unscale(energy,row,{"wprime_j":["wPrimeMillijoules",1000],"capacity_j":["capacityMillijoules",1000]})
		tournament.energy[ids[energy.riderId]] = row
	return tournament

static func _decode_venue(track: Dictionary, target: Dictionary) -> void:
	if track.has("venueId"): target.venue_id = track.venueId
	if track.has("geometryVersion"): target.geometry_version = int(track.geometryVersion)
	if track.has("lapLengthMm"): target.lap_length_m = float(track.lapLengthMm)/1000.0

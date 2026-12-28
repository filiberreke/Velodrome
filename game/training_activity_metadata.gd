extends RefCounted

static func _tr(key: String) -> String: return String(TranslationServer.translate(key))

static func build(activity: Dictionary) -> Dictionary:
	var title: String = "Velodrome - " + str(activity.get("title",_tr("TRAINING_HISTORY_DERNY_TRAINING"))) + (" (%s)" % _tr("TRAINING_PC_TEST_RIDE") if activity.get("demo",false) else "")
	if not String(activity.get("omnium_id", "")).is_empty():
		title = String(TranslationServer.translate("STRAVA_VE_LODROME_OMNIUM_WARM_UP_RIDE"))
	var description: String = String(TranslationServer.translate("STRAVA_DERNY_TRAINING_AVERAGE_STARTING_SPEED_D_KM_H_HIGHEST_COMPLETED_STEP_D_")) % [int(activity.get("start_speed_kmh",30)),int(activity.get("completed_kmh",0)),float(activity.get("assisted_seconds",0))]
	if activity.get("kind","derny") != "derny" and activity.get("kind","") != "ftp_test":
		description = String(TranslationServer.translate("STRAVA_S_S_STARTED_AT_A_VIRTUAL_ROLLING_SPEED_OF_0F_KM_H_VIRTUAL_SPEED_AND_DI")) % [activity.get("title",_tr("MENU_TRACK_TRAINING")),activity.get("reason",""),activity.get("initial_speed_kmh",30)]
		if activity.get("kind") == "flying_start": description += String(TranslationServer.translate("STRAVA_PASSAGE_2F_KM_H_PEAK_0F_W")) % [activity.get("entry_speed_kmh",0),activity.get("peak_power_w",0)]
		elif activity.get("kind") == "free_ride": description = _free_ride(activity)
		elif activity.get("kind") == "madison": description = _exchanges(activity)
		else: description += String(TranslationServer.translate("STRAVA_PELOTON_0F_KM_H_1F_M_GAINED")) % [activity.get("peloton_kmh",30),activity.get("gained_m",0)]
	if activity.get("kind","") == "ftp_test":
		description = String(TranslationServer.translate("STRAVA_FTP_TEST_S_ESTIMATED_FTP_0F_W_VIRTUAL_SPEED_AND_DISTANCE_POWER_HEART_R")) % [activity.get("reason",""),float(activity.get("ftp_w",0.0))]
	description += roubaix(activity)
	if activity.get("demo",false): description = String(TranslationServer.translate("STRAVA_SIMULATED_PC_TEST_RIDE")) + description
	return {"title":title, "description":description}

## What there is to tell: distance, laps, the fastest one and your power.
static func _free_ride(activity: Dictionary) -> String:
	var laps: Array = activity.get("laps", []).filter(func(lap): return lap is Dictionary and lap.has("seconds"))
	var stats := preload("res://piste_report.gd").lap_stats(laps)
	var text := _tr("STRAVA_FREE_RIDING_2F_KM_D_COMPLETED_LAPS") % [float(activity.get("distance_m", 0))/1000, laps.size()]
	text = text.strip_edges().trim_suffix(".")
	if stats.has("fastest"): text += " · " + _tr("STRAVA_FASTEST_LAP") % stats.fastest
	return text + " · " + _tr("STRAVA_AVERAGE_POWER") % float(activity.get("mean_power_w", 0)) + ". " + _tr("STRAVA_VIRTUAL_DISTANCE")

static func _exchanges(activity: Dictionary) -> String:
	return " · ".join([_tr("MENU_MADISON_EXCHANGE_TRAINING"), _tr("STRAVA_EXCHANGES") % [int(activity.get("successes", 0)), int(activity.get("attempts", 0))],
		_tr("STRAVA_AVERAGE_POWER") % float(activity.get("mean_power_w", 0))]) + ". " + _tr("STRAVA_VIRTUAL_DISTANCE")

## Sector times of the ride through Roubaix, if there was one.
static func roubaix(activity: Dictionary) -> String:
	var sectors: Array = activity.get("tour_sectors", [])
	if sectors.is_empty(): return ""
	const Records := preload("res://venues/roubaix/tour/tour_records.gd")
	const Ranking := preload("res://venues/roubaix/tour/tour_ranking.gd")
	var text := "\n\n" + String(TranslationServer.translate("TOUR_STRAVA"))
	for sector in sectors:
		text += "\n%s %s · %s · %.0f W" % [Ranking.NAMES.get(sector.get("key", ""), ""), "★".repeat(Ranking.STARS.get(sector.get("key", ""), 1)), Records.clock(float(sector.get("seconds", 0))), float(sector.get("watts", 0))]
	return text

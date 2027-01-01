extends RefCounted
## Exercise results use unwrapped reference distance, independent of camera or frame rate.
var LAP := 250.0
const PACK_COUNT := 8
const PACK_SPACING := 3.0
const FOLLOW_GAP := 3.0
const START_KMH := 30.0
const STANDSTILL_MPS := .5 ## Below this the clock of a free training stands still.
var kind := "flying_start"
var phase := "IDLE"
var reason := ""
var origin := 0.0
var elapsed := 0.0
var peak_w := 0.0
var energy_j := 0.0
var entry_kmh := 0.0
var gained_m := 0.0
var target_kmh := 30.0
var time_limit := 600.0
var successful := false
var last_fraction := 1.0
var laps: Array[Dictionary] = []
var lap_started_s := 0.0
var lap_started_j := 0.0
var detour := false ## This lap went over the road ...
var detour_leg := "" ## ... and this is which one; empty in Roubaix.
func running() -> bool: return phase == "RIDE"
static func title(mode: String) -> String:
	return {"flying_start":String(TranslationServer.translate("RACE_MENU_FLYING_START")),"take_lap":String(TranslationServer.translate("RACE_MENU_GAIN_A_LAP")),"free_ride":String(TranslationServer.translate("RACE_MENU_FREE_TRAINING"))}.get(mode,String(TranslationServer.translate("MENU_TRACK_TRAINING")))
static func pursuit_line(game) -> float:
	# The same reference coordinate as the painted pursuit line in main.gd.
	return fposmod(game.PURSUIT_START_M,game.LAP)
func start(mode: String, at: float, pack_kmh: float, seconds: float) -> void:
	kind = mode; origin = at; target_kmh = pack_kmh; time_limit = seconds
	phase = "RIDE"; reason = ""; elapsed = 0; peak_w = 0; energy_j = 0
	entry_kmh = 0; gained_m = 0; successful = false; last_fraction = 1
	laps.clear(); lap_started_s = 0; lap_started_j = 0; detour = false; detour_leg = ""
func _add_lap(crossing: float, joules: float, extra: Dictionary = {}) -> void:
	var seconds := crossing-lap_started_s
	laps.append({"lap":laps.size()+1,"seconds":seconds,"elapsed_s":crossing,"mean_power_w":(joules-lap_started_j)/maxf(.001,seconds)}.merged(extra))
	lap_started_s = crossing; lap_started_j = joules
## Rode on to another track: the road there counts as a lap, then laps count from here.
func relocate(at: float, lap_m: float, leg: String) -> void:
	LAP = lap_m
	_add_lap(elapsed,energy_j,{"tour":true,"leg":leg})
	detour = false; detour_leg = ""
	origin = at-laps.size()*LAP
func stop(message: String) -> void:
	if not running(): return
	phase = "RESULT"; reason = message
static func pack_tail(front: float) -> float: return front-(PACK_COUNT-1)*PACK_SPACING
func progress(player: float, pack: float) -> float:
	return player-origin if kind == "flying_start" else player-pack_tail(pack)+FOLLOW_GAP
func observe(dt: float, before: float, after: float, speed_before: float, speed_after: float, power: float, pack_before: float, pack_after: float) -> void:
	if not running() or dt <= 0: return
	if kind == "free_ride":
		last_fraction = 1
		if maxf(speed_before,speed_after) < STANDSTILL_MPS: return
		var previous_elapsed := elapsed
		elapsed += dt; peak_w = maxf(peak_w,maxf(0,power)); energy_j += maxf(0,power)*dt
		gained_m = after-origin
		if after > before:
			for number in range(maxi(1,floori((before-origin)/LAP)+1),floori((after-origin)/LAP)+1):
				var crossing := previous_elapsed+dt*(origin+number*LAP-before)/(after-before)
				_add_lap(crossing,energy_j-maxf(0,power)*(elapsed-crossing),{} if not detour else {"tour":true} if detour_leg.is_empty() else {"tour":true,"leg":detour_leg})
				detour = false; detour_leg = ""
		return
	var previous := progress(before,pack_before)
	var current := progress(after,pack_after)
	last_fraction = 1.0
	if previous < LAP and current >= LAP:
		last_fraction = clampf((LAP-previous)/maxf(.000001,current-previous),0,1)
		# Success must occur before the time limit, not merely in the same frame.
		if elapsed+dt*last_fraction <= time_limit:
			successful = true
			entry_kmh = lerpf(speed_before,speed_after,last_fraction)*3.6
		else: last_fraction = clampf((time_limit-elapsed)/dt,0,1)
	elif elapsed+dt >= time_limit: last_fraction = clampf((time_limit-elapsed)/dt,0,1)
	elapsed += dt*last_fraction
	peak_w = maxf(peak_w,maxf(0,power))
	energy_j += maxf(0,power)*dt*last_fraction
	gained_m = lerpf(previous,current,last_fraction)
	if successful: stop(String(TranslationServer.translate("PISTE_LINE_PASSED")) if kind == "flying_start" else String(TranslationServer.translate("TRACK_LAP_GAINED")))
	elif elapsed >= time_limit-.000001: stop(String(TranslationServer.translate("PISTE_TIME_LIMIT_REACHED")))
func result() -> Dictionary:
	return {"kind":kind,"title":title(kind),"exercise_success":successful,"entry_speed_kmh":entry_kmh,"peak_power_w":peak_w,"mean_power_w":energy_j/maxf(.001,elapsed),"gained_m":gained_m,"peloton_kmh":target_kmh,"time_limit_s":time_limit,"laps":laps.duplicate(true)}

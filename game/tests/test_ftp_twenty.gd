extends SceneTree
const Ramp = preload("res://ftp_ramp.gd")
const Twenty = preload("res://ftp_twenty_min.gd")
class ClockTraining extends "res://ftp_training.gd":
	var clock := 0.0
	func now_s() -> float: return clock
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func packet(id: int, power: float = 200., age: float = 0.) -> Dictionary:
	return {"type":"telemetry", "valid":true, "power_sample_id":id, "power_age_s":age, "power_w":power, "gear":6, "cadence_rpm":90., "speed_kmh":35.}
## The page starts with five minutes of warm-up. Skip it: this test is about the twenty minutes.
func begin(page) -> void:
	page.begin()
	if not page.twenty_warmup: return
	page.twenty_warmup = false
	page.test.start(page.session_now(page.clock))
	page.test.sample(page.session_now(page.clock), page.measured)
func run() -> void:
	var model = Twenty.new()
	model.start(0.)
	model.tick(2.)
	check(model.running() and not model.complete(),"No first measurement cannot produce FTP")
	model.start(0.)
	model.sample(0.,200.)
	model.sample(0.,999.)
	for i in range(1,1201): model.sample(float(i),200. if i < 600 else 300.)
	check(model.complete() and is_equal_approx(model.average_power(),250.),"Time-weighted average ignores duplicates and includes all twenty minutes")
	check(is_equal_approx(model.ftp(),237.5),"Only 95 percent of the measured mean becomes FTP")
	model.start(0.); model.sample(0.,0.)
	for i in range(1,1201): model.sample(float(i),0.)
	check(model.complete() and model.ftp() == 0.,"Zero watts are valid measurements")
	model.start(0.); model.sample(0.,200.); model.sample(2.,200.)
	check(not model.complete() and model.ftp() == 0.,"A short gap alone cannot produce a completed FTP")
	var page = ClockTraining.new(); root.add_child(page); page.set_process(false)
	page.player_profile.path = "user://config/test_ftp_twenty_profile.cfg"
	page.player_profile.set_ftp(210.,"test")
	page.select_test(true)
	page.receive(packet(0),0.)
	page.begin()
	check(page.twenty_warmup and not page.trainer.owned,"Twenty minute test starts without claiming ERG")
	page.finish("Opwarming getest")
	page.trainer.state = {"release_confirmed":true}
	page.trainer.pending = {}
	begin(page)
	for i in range(1,1201):
		page.clock = float(i)
		page.receive(packet(i),page.clock)
	page._refresh()
	check(page.test.complete() and page.player_profile.ftp() == 190,"Completed test persists measured FTP")
	var cfg := ConfigFile.new(); cfg.load(page.player_profile.path)
	check(cfg.get_value("rider","ftp_source") == "twenty_minute_test","Profile records the twenty-minute source")
	begin(page); page.clock += 2.; page._process(2.)
	check(not page.test.complete() and page.player_profile.ftp() == 190,"Signal loss preserves the existing FTP")
	page.clock += 1.; page.receive(packet(1201),page.clock); begin(page)
	page.finish("Handmatig gestopt")
	check(page.player_profile.ftp() == 190 and not page.test.complete(),"Manual stop cannot overwrite FTP")
	page.receive(packet(1202,200.,5.),page.clock)
	begin(page)
	check(not page.test.running(),"Stale telemetry cannot start a test")
	# Same shared signal clock as ramp: 10 s hold, then pause, >60 s abort.
	page.clock = 2000.; page.receive(packet(2000),page.clock); begin(page)
	page.clock = 2005.; page._process(5.)
	check(page.test.running() and is_equal_approx(page.test.covered,5.),"Five seconds of dropout holds last power instead of stopping")
	page.clock = 2015.; page._process(10.)
	check(page.test.running() and page.signal_state.paused_since >= 0 and is_equal_approx(page.test.covered,10.),"Ten second hold is followed by a paused test")
	check(page.result.text.contains("gepauzeerd"),"User sees the same pause message as ramp")
	page.clock = 2025.; page._process(10.)
	check(is_equal_approx(page.test.covered,10.) and is_equal_approx(page.test.energy,2000.),"Paused wall time adds no duration or energy")
	page.receive(packet(2001,300.),page.clock)
	check(page.test.running() and is_equal_approx(page.session_now(page.clock),2010.),"Fresh telemetry resumes the paused session clock")
	for i in range(1,1191):
		page.clock = 2025. + float(i)
		page.receive(packet(2001+i,300.),page.clock)
	page._refresh()
	check(page.test.complete(),"Resumed test finishes after twenty active minutes")
	check(is_equal_approx(page.test.energy,200.*10.+300.*1190.),"Resume uses new power without charging paused time")
	page.clock += 1.; page.receive(packet(4000),page.clock); begin(page)
	var saved_ftp: int = page.player_profile.ftp()
	page.clock += 70.; page._process(70.)
	check(page.test.running(),"Exactly sixty paused seconds is still resumable")
	page.clock += .1; page.receive(packet(4001),page.clock); page._refresh()
	check(not page.test.running() and not page.test.complete() and page.test.reason.contains("1 minuut"),"Late recovery also enforces the one-minute pause limit")
	check(page.player_profile.ftp() == saved_ftp,"Expired pause leaves saved FTP intact")
	page.select_test(false)
	check(page.test is Ramp and page.title.text == "MENU_FTP_RAMP_TEST","Ramp remains independently selectable")
	page.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://config/test_ftp_twenty_profile.cfg"))
	print("FTP_TWENTY failures=",failures)
	quit(0 if failures == 0 else 1)

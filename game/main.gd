extends Node3D
const VenueCatalog := preload("res://venues/venue_catalog.gd")
var venue = VenueCatalog.default_venue()
var venue_world_nodes: Array[Node] = []
const VenueRuntime := preload("res://venues/venue_runtime.gd")
var omnium_race = preload("res://omnium/omnium_scratch_controller.gd").new()
## Beslissende momenten van een omnium-onderdeel opnemen (EuroMax) en uitzenden.
var omnium_highlights = preload("res://euromax/euromax_highlights.gd").new()
var omnium_highlight_attempt := ""
var highlight_player = preload("res://omnium/omnium_highlight_player.gd").new()
var omnium_studio = preload("res://omnium/omnium_studio.gd").new()
var highlight_riders: Array = []
const MenuSkin := preload("res://menu_theme.gd")
signal infield_riders_changed
# Velodrome 250: banked track simulation and local bridge SIM control.
const LapCues := preload("res://race_lap_cues.gd")
const SprintTournamentController := preload("res://sprint_tournament/sprint_controller.gd")
const TrainerSignal := preload("res://trainer_signal.gd")
const TrainerControl := preload("res://trainer_control.gd")
const InterpolationGuard := preload("res://interpolation_guard.gd")
var trainer_control = TrainerControl.new()
var training_environment
var piste_training
var derny_training_environment
var madison_training_environment
var exercise_training_environment
var stadium_environment: Environment
var stadium_sun: DirectionalLight3D
var RACE_AMBIENT_LIGHT_ENERGY: float = venue.race_ambient_energy
var stadium_training_lighting := false
var trainer_road_grade := 0.0
const HUD_INTERVAL_S := 0.1
var _hud_wait := 0.0
var _hud_state := ""
var trainer_grade_filter := TrainerControl.RouteGradeFilter.new()
var trainer_telemetry_resume := false
var trainer_control_was_active := false
const HUD_POINTS_AWARD_SECONDS := 5.0
var LAP: float = venue.lap_length_m
const ScratchRules := preload("res://scratch_lap_rules.gd")
var scratch_rules = ScratchRules.new()
const XScratchAI := preload("res://x_scratch_ai.gd")
var x_ai = XScratchAI.new()
const PointsAI := preload("res://points_ai.gd")
const TempoAI := preload("res://tempo_ai.gd")
const TempoRules := preload("res://tempo_race_rules.gd")
var tempo_rules = TempoRules.new()
const EliminationRules := preload("res://elimination_race_rules.gd")
const EliminationAI := preload("res://elimination_ai.gd")
const EliminationMotion := preload("res://elimination_motion.gd")
const SprintMotion := preload("res://sprint_motion.gd")
const EliminationPush := preload("res://elimination_push.gd")
var elimination_push := EliminationPush.new()
var elimination_outward_pressed := false
var elimination_player_offset := 0.0
const ELIMINATION_STEERING_TIMEOUT := 10.0
var _elimination_steering_left := 0.0
var _elimination_trainer_lateral_rise := 0.0
const ELIMINATION_PHYSICS_STEP := 1.0 / 60.0
var _elimination_accumulator := 0.0
var _elimination_epoch := 0.0
var _elimination_ticks := 0
var _elimination_clock_ready := false
var _completion_geometry: Dictionary = {}
var _elimination_motion_metrics: Array[float] = []
var _elimination_motion_drafts: Array[float] = []
var _elimination_motion_heights: Array[float] = []
var _elimination_motion_previous_lanes: Array[float] = []
var elimination_rules = EliminationRules.new()
var elimination_notice: Label
var elimination_notice_until := -1.0
var elimination_exit: Dictionary = {}
const REAR_TRAILING_EDGE_M := 1.674 # Front-tip race reference +1.110; rear hub (0.79-0.98), tyre radius 0.374 => rear edge -0.564. Check against imported bike.
const PointsRules := preload("res://points_race_rules.gd")
var points_rules = PointsRules.new()
const PelotonState := preload("res://peloton_state.gd")
var peloton_state = PelotonState.new()
var peloton_info: Dictionary = {}
var peloton_markers: Node3D
var rider_energy_badges: Array[Node3D] = []
var points_notifications = preload("res://points_notifications.gd").new()
var race_event_message := ""
var race_event_until := -1.0
var race_event_sound: AudioStreamPlayer

const PursuitPacer := preload("res://pursuit_pacer.gd")
const PursuitRecords := preload("res://pursuit_records.gd")
var pursuit_library = PursuitRecords.new()
var pursuit_start = preload("res://pursuit_start.gd").new()
var race_coach = preload("res://race_coach.gd").new()
const TimeTrialRecords := preload("res://time_trial_records.gd")
var time_trial_records = TimeTrialRecords.new()
var time_trial_reference: Dictionary = {}
var time_trial_reference_kind := "last"
var time_trial_start_type := "standing"
const SPRINT_MODE := 11 # 10 is reserved for the overall omnium archive.
var sprint_event := {}
## Tussenstand van het sprint-omnium tijdens de afvalling (leeg buiten dat onderdeel); ververst met de HUD.
var _sprint_standings: Array[Dictionary] = []
var sprint_first_ai: SprintAI
## Beide tornooien blijven bestaan; sprint_controller wijst naar het tornooi dat nu loopt.
var sprint_tournament_controller := preload("res://sprint_tournament/sprint_controller.gd").new()
var sprint_omnium_controller := preload("res://sprint_omnium/sprint_omnium_controller.gd").new()
var sprint_controller: SprintTournamentController = sprint_tournament_controller
const SprintAI := preload("res://sprint_ai.gd")
var sprint_tactics_seed := 0
const FLYING_LAP_MODE := 9
const FLYING_200_MODE := 12
const FLYING_200_M := 200.0
var flying_closing_crossing := -1.0
var flying_200_line: MeshInstance3D
var flying_lap_with_leadout := false
var flying_lap_leadout := preload("res://flying_lap_leadout.gd").new()
var flying_lap_records := preload("res://flying_lap_records.gd").new()
var flying_200_records = preload("res://flying_lap_records.gd").for_two_hundred()
var flying_lap_new_record := false
const TeamRace := preload("res://team_race.gd")
var team_race = TeamRace.new()
var team_size := 3
# Menu preference only; trainer commands are added in a later bridge integration.
var team_resistance_mode := "MANUAL"
var team_library = PursuitRecords.new()
var pursuit_pacer = PursuitPacer.new()
var pursuit_replay: Dictionary = {}
# Elapsed crossing times for each 125 m pursuit segment, per rider.
var pursuit_half_crossings: Array = [[], []]
var pursuit_half_stats: Array = [[], []]
var pursuit_energy: Array[float] = [0.0, 0.0]
var pursuit_crossing_energy: Array[float] = [0.0, 0.0]
var pursuit_trace: Array[Dictionary] = []
var pursuit_saved_id := ""
const PerformanceRecords := preload("res://performance_records.gd")
var performance_records = PerformanceRecords.new()
var performance_context: Dictionary = {}
var performance_id := ""
var performance_recorded := false
var pursuit_save_box: VBoxContainer
var pursuit_save_name: LineEdit
var pursuit_save_button: Button
var pursuit_save_status: Label
var finish_subtitle: Label
# Track art: original, algorithmically generated warm pine and blue apron.
# UV values run along the banked 250 m oval; no change to _at() or race physics.
const WOOD_TEXTURE: Texture2D = preload("res://assets/textures/velodrome_wood_pine.png")
const BLUE_APRON_TEXTURE: Texture2D = preload("res://assets/textures/velodrome_cote_azur.png")
var TRACK_EDGE: float = venue.apron_width_m
var TRACK_OUTER_EDGE: float = venue.track_outer_offset_m
# The race distance measures the FRONT EDGE of the front wheel, not the rider pivot.
# GLB front hub at +0.79 m, external tire radius 0.374 m. The extra 2 cm
# holds the tyre just behind the line at the stationary start.
const FRONT_WHEEL_TIP_M := 1.110
var RADIUS: float = venue.bend_radius_m
var STRAIGHT := (LAP - 2.0 * PI * RADIUS) / 2.0
# Finish is on the final straight, 2 m before the smooth bend entry.
var FINISH_STRAIGHT_CLEARANCE_M: float = venue.finish_straight_clearance_m
var FINISH_REFERENCE_S: float = venue.transition_m * 0.5 + FINISH_STRAIGHT_CLEARANCE_M
var PURSUIT_START_M := LAP + FINISH_REFERENCE_S - STRAIGHT * 0.5
var NEUTRAL_DEPARTURE_M := FINISH_REFERENCE_S - STRAIGHT * 0.5
var OPPOSITE_STRAIGHT_GATE_M := fposmod(PURSUIT_START_M + LAP * 0.5, LAP)
const UDP_PORT := 51723
# Player selection is finer than AI corridors; physical track geometry is unchanged.
const PLAYER_LANE_STEP_M := 0.60
const LANES := EliminationMotion.LANES
# Keep the original starting grid: 0.60 m is too narrow for bicycles abreast.
const START_LANES := [1.18, 2.38, 3.58, 4.78, 5.98, 7.18]
const TEAM_EXCHANGE_LANE_M := 3.58
const FINISH_CAMERA_LANE_M := 2.38
const GRAVITY := 9.81
# Slipstream is based on physical spacing, not on racer rank.
const DRAFT_MIN_GAP_M := 1.2
const DRAFT_MAX_GAP_M := 12.0
const DRAFT_FULL_GAP_M := 3.0
const DRAFT_MAX_LATERAL_M := 2.4
const DRAFT_MAX_DRAG_REDUCTION := 0.48 # Legacy modes only.
const LEGACY_AIR_DRAG := 0.5 * 1.225 * 0.32
const LEGACY_ROLLING_FORCE_N := 0.004 * 82.0 * GRAVITY
const SCRATCH_DRAFT_MAX_DRAG_REDUCTION := 0.69
# Below 20 km/h: 65% of spatial draft; fully active at 50 km/h.
# The aerodynamic watt saving still scales with speed cubed.
const SCRATCH_DRAFT_RAMP_START_MPS := 20.0 / 3.6
const SCRATCH_DRAFT_RAMP_END_MPS := 50.0 / 3.6
const SCRATCH_DRAFT_LOW_SPEED_SCALE := 0.65
const DRAFT_RESPONSE_SECONDS := 0.55
const DRAFT_MIN_SPEED_MPS := 4.5
var draft_strengths: Array[float] = [0.0, 0.0, 0.0, 0.0]
var draft_leaders: Array[int] = [-1, -1, -1, -1]
# The cote d'azur has a fixed cross-slope; only the wooden track banks up in bends.
var BLUE_APRON_BANK_DEG: float = venue.apron_bank_deg
var STRAIGHT_BANK_DEG: float = venue.straight_bank_deg
var CORNER_BANK_DEG: float = venue.corner_bank_deg
var BANK_TRANSITION_M: float = venue.transition_m
var track_geometry := preload("res://track_geometry.gd").new(venue)
const LANE_CHANGE_MPS := 1.15
# Uitbollen van een afgevallen renner in de afvalling, zie _roll_out_eliminated.
const EXIT_SAFETY_LANE := preload("res://keirin_race.gd").SAFETY_LANE
const EXIT_CLIMB_M := 1.2
const EXIT_CLIMB_MAX_M := 2.4
const EXIT_DROP_MPS := 3.0
const EXIT_CLIMB_SECONDS := 1.4
const EXIT_CLIMB_MPS := 1.5
const EXIT_DESCEND_MPS := 2.0
const EXIT_LATERAL_MPS2 := 3.0
const EXIT_BRAKE_MPS2 := 2.0
const EXIT_CRUISE_MPS := 8.5
const EXIT_GATE_MPS := 4.5
const EXIT_CLEAR_M := 3.0
var lane_offsets: Array[float] = [1.18, 2.38, 3.58, 4.78]
var ai_lane_targets: Array[float] = [1.18, 2.38, 3.58, 4.78]
var rider_count := 8
var rider_profiles: Array[int] = [0, 1, 2, 3]
var rider_names: Array[String] = ["JIJ", "TIJDRIJDER", "SPRINTER", "AANVALLER"]
var rider_forms: Array[float] = [1.0, 1.0, 1.0, 1.0]
var rider_kits: Array[Dictionary] = []
var race_mode := 0
var keirin_percent := 80.0
var keirin = preload("res://keirin_race.gd").new()
var rider_count_input: SpinBox
var form_rng := RandomNumberGenerator.new()
var rider_config := ConfigFile.new()
var rider_catalog_store := preload("res://rider_catalog_store.gd").new()
var rider_config_ready := false
var configured_rider_ids := {}
const Catalog := preload("res://rider_catalog.gd")
var rider_identities: Array[Dictionary] = []
var selected_startlist: Array[Dictionary] = []
var startlist_mode := -1
var results_podium = preload("res://results_podium.gd").new()
var ai_personal_records = preload("res://rider_records.gd").new()
var ai_recorded: Array[bool] = []
var ai_observed_peak: Array[float] = []
var pursuit_opponent_config: Dictionary = {}
var pursuit_opponent_country := "netherlands"
var pursuit_opponent_percent := 80.0
const RaceCountries := preload("res://rennersboxen/race_countries.gd")

func _load_rider_config() -> void:
	rider_catalog_store.ensure_loaded()
	rider_config = rider_catalog_store.config
	if not rider_catalog_store.error.is_empty():
		push_warning(rider_catalog_store.error)
		# Preserve the legacy player settings without accepting invalid AI sections.
		rider_config = ConfigFile.new()
		if rider_catalog_store.config.has_section("player"):
			for key in rider_catalog_store.config.get_section_keys("player"):
				rider_config.set_value("player", key, rider_catalog_store.config.get_value("player", key))
	rider_config_ready = not rider_config.get_sections().is_empty()
	configured_rider_ids.clear()
	for id in Catalog.retired_ids(rider_config):
		configured_rider_ids[id] = true
	for section in rider_config.get_sections():
		if Catalog.rider_slot(section) > 0:
			configured_rider_ids[Catalog.stable_id(rider_config, section)] = true

func _configured_rider(i: int, default_profile: int) -> Dictionary:
	var rider := Catalog.entry(rider_config, i, default_profile)
	if not rider_config.has_section("rider_%02d" % i):
		# Keep generated entries separate from configured and retired riders.
		while configured_rider_ids.has(rider.id):
			rider.id += "_"
	return rider

func _profile(i: int) -> int:
	return rider_profiles[i] if i < rider_profiles.size() else 1

func _form(i: int) -> float:
	return rider_forms[i] if i < rider_forms.size() else 1.0

func _configure_peloton() -> void:
	if is_instance_valid(flying_200_line): flying_200_line.queue_free()
	flying_200_line = null
	flying_lap_leadout.clear()
	flying_lap_new_record = false
	if race_mode == 3: rider_count = 6; race_laps = int(sprint_event.get("laps", 6))
	sprint_first_ai = null
	if race_mode == SPRINT_MODE:
		rider_count = 2
		race_laps = int(sprint_event.get("laps", 3))
	neutral_start.reset()
	flying_start.reset()
	if race_mode == 5:
		rider_count = team_size * 2
	elif race_mode == 4:
		rider_count = 2
	elif race_mode in [7, FLYING_LAP_MODE, FLYING_200_MODE]:
		rider_count = 1
	# Deterministic inside each event; new race = new day form.
	form_rng.randomize()
	_load_rider_config()
	rider_profiles.clear()
	rider_names.clear()
	rider_forms.clear()
	rider_identities.clear()
	ai_recorded.resize(rider_count); ai_recorded.fill(false)
	ai_observed_peak.resize(rider_count); ai_observed_peak.fill(0.0)
	rider_kits.clear()
	for i in range(rider_count):
		var kind: int = 0 if i == 0 else 1 + ((i - 1) % 3)
		# 1 = TT, 2 = sprinter, 3 = attacker.
		var configured: Dictionary = _configured_rider(i, kind) if i > 0 else player_avatar_entry()
		if race_mode in [0,1,2,3,8,SPRINT_MODE] and race_mode == startlist_mode and i > 0 and selected_startlist.size() == rider_count - 1:
			configured = selected_startlist[i - 1].duplicate(true)
		if race_mode == 4 and i > 0:
			configured = pursuit_opponent_config.duplicate(true) if not pursuit_opponent_config.is_empty() else _configured_rider(1, 1)
		if race_mode == 5:
			if i < team_size:
				configured = player_avatar_entry()
				if i > 0:
					configured.erase("id")
					configured.erase("is_player")
					configured.name = "Ploegmaat %d" % i
			else:
				configured = {"profile": 1, "name": "%s %d" % [pursuit_opponent_country, i - team_size + 1],
					"country": pursuit_opponent_country, "category": get_player_appearance_base().get("category", "men"),
					"jersey": {"country_kit": pursuit_opponent_country}}
		if omnium_race.enabled(): configured = omnium_race.context.riders[i].duplicate(true)
		if not sprint_event.is_empty():
			configured = sprint_event.riders[i].duplicate(true)
		if _restarting_event:
			configured = replay_setup.riders[i].duplicate(true)
		if not highlight_riders.is_empty():
			configured = highlight_riders[i].duplicate(true)
		rider_identities.append(configured.duplicate(true))
		rider_profiles.append(int(configured["profile"]))
		rider_names.append(String(configured["name"]))
		rider_forms.append(float(replay_setup.forms[i]) if _restarting_event else (1.0 if i == 0 or race_mode in [4, 5, 7] else form_rng.randf_range(0.975, 1.025)))
		if omnium_race.enabled(): rider_forms[i] = 1.0
		if not sprint_event.is_empty(): rider_forms[i] = float(configured.get("form", 1.0))
		var kit: Dictionary = configured.get("jersey", {})
		kit = kit.duplicate()
		if omnium_race.enabled() and i > 0 and not configured.has("outfit_version") and not kit.has("helmet_png"):
			kit["legacy_helmet_kit"] = RaceCountries.valid_country(str(configured.get("country", "")))
		kit["number"] = clampi(int(kit.get("number", i + 1)), 1, 99)
		rider_kits.append(kit)
	var count: int = rider_count
	distances.resize(count); distances.fill(0.0)
	speeds.resize(count); speeds.fill(0.0)
	finish_times.resize(count); finish_times.fill(-1.0)
	scratch_rules.reset(count)
	if race_mode == 1: points_rules.reset(count, race_laps)
	if race_mode == 8: tempo_rules.reset(count, race_laps)
	elimination_exit.clear()
	peloton_state.reset(); peloton_info.clear()
	race_event_message = ""; race_event_until = -1.0
	for badge in rider_energy_badges: badge.queue_free()
	rider_energy_badges.clear()
	last_lap_crossing.resize(count); last_lap_crossing.fill(0.0)
	pursuit_half_crossings = [[], []]
	pursuit_half_stats = [[], []]
	pursuit_energy.assign([0.0, 0.0])
	pursuit_crossing_energy.assign([0.0, 0.0])
	lap_times.clear()
	for i in range(count): lap_times.append([])
	draft_strengths.resize(count); draft_strengths.fill(0.0)
	draft_leaders.resize(count); draft_leaders.fill(-1)
	visual_rolls.resize(count); visual_rolls.fill(0.0)
	coast_distances.resize(count); coast_distances.fill(0.0)
	coast_speeds.resize(count); coast_speeds.fill(0.0)
	ai_energy_j.resize(count)
	ai_power_w.resize(count); ai_power_w.fill(0.0)
	ai_stall_time.resize(count); ai_stall_time.fill(0.0)
	ai_role.resize(count); ai_role.fill(0)
	ai_role_until.resize(count); ai_role_until.fill(0.0)
	ai_attack_lap.resize(count); ai_attack_lap.fill(-1)
	ai_lead_seconds.resize(count); ai_lead_seconds.fill(0.0)
	ai_attack_count.resize(count); ai_attack_count.fill(0)
	ai_peloton_changes = 0
	ai_last_leader = -1
	lane_offsets.resize(count)
	ai_lane_targets.resize(count)
	for i in range(count):
		var lane: float = LANES[0] if race_mode in [4, 5, 7] else START_LANES[i % START_LANES.size()]
		# A narrow grid on the lower straight gives every rider room to roll away.
		# Wider rows stretch apart because outside riders cover longer bends.
		if race_mode in [0, 1, 2, 8]:
			lane = LANES[0] + 1.2 * float(i % 2)
			distances[i] = NEUTRAL_DEPARTURE_M - 2.4 * float(i / 2)
		lane_offsets[i] = lane
		ai_lane_targets[i] = lane
		var type_id := _profile(i)
		ai_energy_j[i] = 0.0 if i == 0 else AI_CAPACITY_J[type_id] * _form(i)
	if race_mode == SPRINT_MODE and not sprint_event.is_empty():
		var inside := 0 if rider_identities[0].id == sprint_event.inside else 1
		lane_offsets[inside] = LANES[0]
		lane_offsets[1 - inside] = LANES[1]
		ai_lane_targets.assign(lane_offsets)
		player_lane = 0 if inside == 0 else 1
	if race_mode in [0, 1, 2, 8]:
		neutral_start.distance_offset = -NEUTRAL_DEPARTURE_M
	# The scratch AI owns CP, Wprime and fatigue; no older beta.16 energy state.
	if race_mode in [0, 1, 2, 3, 8, SPRINT_MODE]:
		x_ai = SprintAI.new() if race_mode == SPRINT_MODE else preload("res://keirin_ai.gd").new() if race_mode == 3 else (TempoAI.new() if race_mode == 8 else (PointsAI.new() if race_mode == 1 else (EliminationAI.new() if race_mode == 2 else XScratchAI.new())))
		if race_mode == 1: x_ai.jury = points_rules
		if race_mode == 8: x_ai.jury = tempo_rules
		x_ai.LAP = LAP
		if race_mode in [1, 8]: x_ai.intermediate_sprint.LAP = LAP
		x_ai.reset(rider_profiles, rider_forms, lane_offsets)
		x_ai.configure_riders(rider_identities, rider_forms)
		x_ai.apply_ai_strength(ai_difficulty)
		if race_mode == SPRINT_MODE:
			x_ai.track_point = Callable(self, "_at")
			if not _restarting_event: sprint_tactics_seed = form_rng.randi()
			x_ai.rng.seed = sprint_tactics_seed
			x_ai.prepare_tactics()
			if not sprint_event.is_empty():
				sprint_tactics_seed = int(sprint_event.seed)
				_configure_sprint_ai(x_ai, 1)
				if sprint_event.get("ai_only", false):
					sprint_first_ai = SprintAI.new()
					_configure_sprint_ai(sprint_first_ai, 0)
		if omnium_race.enabled(): omnium_race.prepare_ai(self)
		_apply_event_reserves()
	if race_mode == 3:
		elimination_push = EliminationPush.new()
		elimination_push.lap_length = LAP
		elimination_outward_pressed = false
		elimination_player_offset = 0.0
		_elimination_steering_left = 0.0
	if race_mode == 2:
		var rear_positions: Array[float] = []
		elimination_push = EliminationPush.new()
		elimination_push.lap_length = LAP
		elimination_outward_pressed = false
		elimination_player_offset = 0.0
		_elimination_steering_left = 0.0
		x_ai.pushing = elimination_push
		_elimination_clock_ready = false; _elimination_accumulator = 0.0; _elimination_ticks = 0
		for distance in distances: rear_positions.append(distance - REAR_TRAILING_EDGE_M)
		elimination_rules.reset(count, rear_positions, _elimination_interval_m())
	pursuit_start.clear()
	race_coach.clear()
	for node in bikes: node.queue_free()
	bikes.clear()
	crowded_labels.clear()
	_spawn_peloton()
	if race_mode in [0, 1, 2, 8]:
		for i in range(bikes.size()):
			var badge = preload("res://rider_energy_badge.gd").new()
			add_child(InterpolationGuard.interpolate(badge))
			rider_energy_badges.append(badge)
	if peloton_markers == null:
		peloton_markers = preload("res://peloton_markers.gd").new()
		add_child(InterpolationGuard.interpolate(peloton_markers))
	if race_mode == 3:
		keirin.percent = float(sprint_event.get("keirin_percent", keirin_percent))
		keirin.configure(self)
	else: keirin.hide()
	infield_riders_changed.emit()

func _elimination_interval_m() -> float:
	if sprint_event.has("interval_m"): return float(sprint_event.interval_m)
	return omnium_race.elimination_interval_m() if omnium_race.enabled() else LAP * 2.0

## Sprint-omnium: elke AI-renner start met de reserve en vermoeidheid die hij uit de vorige onderdelen meebrengt,
## op dezelfde manier als in de tornooiduels (_configure_sprint_ai).
func _apply_event_reserves() -> void:
	if not sprint_event.get("reserves", false) or race_mode not in [2, 3]: return
	var first := 1
	if race_mode == 3 and sprint_event.get("ai_only", false):
		# Zonder speler rijdt ook renner 0 op de keirin-AI, met zijn eigen waarden uit de catalogus.
		first = 0
		x_ai.all_ai = true
		var identity: Dictionary = rider_identities[0]
		var scale := clampf(ai_difficulty / 100.0, 0.4, 1.2)
		x_ai.cp[0] *= float(identity.get("cp_factor", 1.0)) * scale
		x_ai.wmax[0] *= float(identity.get("w_prime_factor", 1.0)) * scale
		x_ai.pmax[0] = maxf(x_ai.cp[0] + 1.0, x_ai.pmax[0] * float(identity.get("max_power_factor", 1.0)) * scale)
	for i in range(first, rider_count):
		var reserve := clampf(float(rider_identities[i].get("reserve", 1.0)), 0.0, 1.0)
		x_ai.wprime[i] = x_ai.wmax[i] * reserve
		x_ai.fatigue[i] = (1.0 - reserve) * 0.10
	x_ai.rng.seed = int(sprint_event.get("seed", 0))

func _configure_sprint_ai(ai: SprintAI, slot: int) -> void:
	var opponent := 1 - slot
	var profiles: Array[int] = [rider_profiles[opponent], rider_profiles[slot]]
	var forms: Array[float] = [rider_forms[opponent], rider_forms[slot]]
	var lanes: Array[float] = [lane_offsets[opponent], lane_offsets[slot]]
	var identities: Array[Dictionary] = [rider_identities[opponent], rider_identities[slot]]
	ai.LAP = LAP
	ai.track_point = Callable(self, "_at")
	# Zelfde tactiek als in de gewone H2H-sprints: de leider houdt zijn lijn niet vast maar mag de banking gebruiken.
	ai.hold_line_when_approached = false
	ai.reset(profiles, forms, lanes)
	ai.configure_riders(identities, forms)
	ai.apply_ai_strength(ai_difficulty)
	var reserve := clampf(float(rider_identities[slot].get("reserve", 1.0)), 0.0, 1.0)
	ai.wprime[1] = ai.wmax[1] * reserve
	ai.fatigue[1] = (1.0 - reserve) * 0.10
	ai.rng.seed = int(sprint_event.seed) ^ int(sprint_event.inside == rider_identities[slot].id) * 0x9E3779B9
	ai.prepare_tactics()

func _spawn_peloton() -> void:
	if sprint_event.get("no_visuals", false): return
	for i in range(rider_count):
		var node := Node3D.new()
		var rider := preload("res://rider_visual.gd").new()
		rider.set_meta("rider_index", _profile(i))
		rider.set_meta("peloton_index", i)
		rider.set_meta("pursuit_mode", race_mode in [4, 5, 7])
		rider.set_meta("jersey_config", rider_kits[i])
		rider.set_meta("body_shapes", rider_identities[i].get("morphs", {}))
		if i == 0 and not rider_identities[i].has("jersey"):
			PlayerAppearance.prepare_rider(rider, get_player_appearance_base())
		rider.set_meta("category", rider_identities[i].get("category", rider.get_meta("jersey_config", {}).get("category", "men")))
		node.add_child(rider)
		if race_mode != 5:
			var tag := Label3D.new()
			tag.text = _rider_name(i)
			tag.position = Vector3(0.0, 2.26, 0.0)
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.font_size = 56
			tag.pixel_size = 0.005
			tag.outline_size = 15
			tag.no_depth_test = true
			tag.layers = 2          # render layer 2: hidden from the finish-photo camera
			node.add_child(tag)
		add_child(node)
		InterpolationGuard.interpolate(node)
		bikes.append(node)

func _legacy_player_config() -> Dictionary:
	var values := {}
	if rider_config.has_section("player"):
		for key in rider_config.get_section_keys("player"):
			values[key] = rider_config.get_value("player", key)
	return values

func get_player_appearance_base() -> Dictionary:
	if not player_appearance.profile.is_empty(): return player_appearance.profile.duplicate()
	return player_appearance.resolve(_legacy_player_config())

func player_avatar_entry() -> Dictionary:
	var outfit := get_player_appearance_base()
	outfit.erase("name")
	var country := RaceCountries.from_kit(outfit)
	if country.is_empty(): country = "belgium"
	return {"id": "player", "name": player_display_name, "profile": 0, "is_player": true,
		"category": outfit.get("category", "men"), "country": country, "jersey": outfit,
		"morphs": PlayerAppearance.body_shapes(outfit)}

func apply_player_appearance(apply_shapes: bool = false) -> void:
	var outfit := get_player_appearance_base()
	player_display_name = str(outfit.get("name", player_display_name))
	# Tournament stages use the player identity stored with the roster.
	if omnium_race.enabled() or not sprint_event.is_empty() or bikes.is_empty():
		return
	var player = bikes[0].get_child(0)
	if player.female != (outfit.get("category", "men") == "women") and start_state == "SETUP":
		_configure_peloton()
		return
	# Keep the existing pose, cadence and physics when applying cosmetic edits.
	if not rider_names.is_empty(): rider_names[0] = player_display_name
	if not rider_identities.is_empty(): rider_identities[0]["name"] = player_display_name
	for i in range(team_size if race_mode == 5 else 1):
		if i >= bikes.size(): break
		PlayerAppearance.apply_to_rider(bikes[i].get_child(0), outfit, apply_shapes)
		rider_kits[i].merge(outfit, true)
		rider_identities[i]["jersey"] = rider_kits[i].duplicate()
		rider_identities[i]["country"] = RaceCountries.from_kit(outfit)
		if apply_shapes: rider_identities[i]["morphs"] = PlayerAppearance.body_shapes(outfit)
	if race_mode == FLYING_LAP_MODE:
		flying_lap_leadout.apply_outfit(outfit)
	pursuit_start.refresh_kits(self)
	infield_riders_changed.emit()

# AI riders: reactive drafting, overtaking and limited high-intensity energy.
# Energies are joules ABOVE sustainable output and refill at low intensity.
const AI_SUSTAIN_W := [0.0, 500.0, 365.0, 100.0]
const AI_PEAK_W := [0.0, 620.0, 960.0, 700.0]
const AI_CAPACITY_J := [0.0, 11500.0, 18000.0, 30000.0]
var ai_energy_j: Array[float] = [0.0, 11500.0, 18000.0, 30000.0]
var ai_power_w: Array[float] = [0.0, 0.0, 0.0, 0.0]
# Time-trialist: maximum sustainable CONSTANT output for the chosen event duration.
# Approximate anchors inspired by the supplied upper power-duration curve, with
# the user's preferred illustrative values (30 s = 600 W, 5 min = 350 W).
# Time is estimated before the race, not changed as the cyclist speeds up.
const TT_CURVE_SECONDS := [1.0, 15.0, 30.0, 60.0, 180.0, 300.0, 600.0, 1200.0]
const TT_CURVE_WATTS := [1100.0, 890.0, 600.0, 435.0, 390.0, 350.0, 310.0, 285.0]
var tt_constant_power_w := 0.0
var tt_effort_remaining := 1.0

func _tt_power_for_duration(seconds: float) -> float:
	# Interpolation in logarithmic time follows the shape of a power-duration graph.
	var t: float = clampf(seconds, TT_CURVE_SECONDS[0], TT_CURVE_SECONDS[-1])
	for j in range(1, TT_CURVE_SECONDS.size()):
		if t <= TT_CURVE_SECONDS[j]:
			var fraction: float = (log(t) - log(TT_CURVE_SECONDS[j - 1])) / (log(TT_CURVE_SECONDS[j]) - log(TT_CURVE_SECONDS[j - 1]))
			return lerpf(TT_CURVE_WATTS[j - 1], TT_CURVE_WATTS[j], fraction)
	return TT_CURVE_WATTS[-1]

func _tt_prepare_event() -> void:
	# 250 m in ~30 s; 2.5 km in ~5 min; 5 km in ~10 min.
	# The target is fixed for the WHOLE race: no starting burst, no late sprint.
	var estimated_seconds: float = maxf(1.0, _race_length() / (250.0 / 30.0))
	tt_constant_power_w = _tt_power_for_duration(estimated_seconds) * (ai_difficulty / 100.0)
	tt_effort_remaining = 1.0

var ai_think_timer := 0.0
var ai_stall_time: Array[float] = [0.0, 0.0, 0.0, 0.0]
# 16.16b: peloton tactical state, independent per opponent.
var ai_role: Array[int] = [] # 0=shelter, 1=lead/chase, 2=attack, 3=recover
var ai_role_until: Array[float] = []
var ai_attack_lap: Array[int] = []
var ai_lead_seconds: Array[float] = []
var ai_attack_count: Array[int] = []
var ai_peloton_changes := 0
var ai_last_leader := -1
const AI_CHASE_GAP_M := 11.0
const AI_LEAD_TURN_S := 22.0
const AI_ATTACK_DURATION_S := 14.0

# 80% matches the original beta.10 AI power; adjust all riders proportionally.
var ai_difficulty := 80.0
var laps_input: SpinBox
var race_laps := 1
var difficulty_slider: HSlider
var difficulty_label: Label
var setup_panel: Control
var result_panel: PanelContainer
var result_title: Label
var result_body: Label
var result_graph: Control
var results_shown := false
# Post-finish presentation: timed coast, fixed finish-line camera, then results.
const FINISH_PRESENTATION_SECONDS := 10.0
const COAST_BRAKE_MPS2 := 0.85
var finish_elapsed := 0.0
var coast_distances: Array[float] = [0.0, 0.0, 0.0, 0.0]
var coast_speeds: Array[float] = [0.0, 0.0, 0.0, 0.0]
var finish_overlay: ColorRect
# beta.16.17: finish photo taken from the photographers' spot (infield, a few metres past the line)
# at the moment the winner crosses the line, shown next to the official results.
const FINISH_PHOTO_AFTER_LINE_M := 3.4
const FINISH_PHOTO_INFIELD_OFFSET := -0.72     # lens just behind the glass, photographer behind the camera
var finish_photo_viewport: SubViewport
var finish_photo_camera: Camera3D
var finish_photo_rect: TextureRect
var finish_photo_caption: Label
var team_finish_photo = preload("res://team_finish_photo.gd").new()
var finish_photo_taken := false
# Tracks the photographed provisional winner, independently of the last finisher.
var finish_photo_rider := -1
var finish_photo_capture_pending := false
var results_completion = preload("res://results_completion.gd").new()
var finish_results: Label
var finish_table: GridContainer
var finish_heading: Label
var strava_client: Node
var strava_activity_url := ""
var strava_desired_title := "Velodrome"
var strava_desired_description := ""
var strava_save_screenshot := false
var strava_screenshot_path := ""
var finish_badge: Label
const PlayerAppearance = preload("res://player_appearance.gd")
var player_appearance = PlayerAppearance.new()
var player_display_name := "JIJ"
var player_weight_kg := 75.0
var race_hud_items: Array[CanvasItem] = []
var player_power_integral := 0.0
var player_peak_watts := 0.0
var player_speed_peak_kmh := 0.0
var player_samples: Array[Vector2] = []
const AI_THINK_INTERVAL := 0.35
var bikes: Array[Node3D] = []
var boost_dog: Node3D
# Attacker: immediate 700 W until 50 m, then taper to 100 W at the finish.
const ATTACK_FULL_POWER_M := 50.0
const ATTACK_FINISH_POWER_W := 100.0
# Rider tires much earlier: between 50 and 95 m he drops to 100 W.
const ATTACK_FADE_END_M := 95.0
var distances: Array[float] = [0.0, 0.0, 0.0, 0.0]
var speeds: Array[float] = [0.0, 0.0, 0.0, 0.0]
var player_lane := 0
var steering_direction := 0
var steering_steps := 0
var watts := 0.0
# Demo start preset: selected before the countdown, applied ONLY when START fires.
var demo_launch_watts := 300.0
# Virtual power is constrained only for keyboard control, never for Zwift Ride.
const PC_MAX_REQUEST_W := 1300.0
var pc_energy_model = XScratchAI.new()
var pc_delivered_watts := 0.0
var pc_power_limit_watts := -1.0

func _pc_energy_fraction() -> Variant:
	if not pc_energy_model.initialized or pc_energy_model.wmax[1] <= 0.0:
		return null
	return clampf(pc_energy_model.wprime[1] / pc_energy_model.wmax[1], 0.0, 1.0)

func _pc_power(dt: float) -> float:
	if trainer_seen:
		return watts
	if not pc_energy_model.initialized:
		return watts
	pc_power_limit_watts = pc_energy_model.power_limit(1, dt)
	pc_delivered_watts = pc_energy_model._phys_power(1, watts, dt)
	return pc_delivered_watts

func _reset_pc_energy() -> void:
	# Reuse exactly the AI's fatigue, W-prime depletion and recovery.
	var profiles: Array[int] = [0, 3]
	var forms: Array[float] = [1.0, 1.0]
	var lanes: Array[float] = [1.18, 1.18]
	pc_energy_model.reset(profiles, forms, lanes)
	pc_energy_model.cp[1] = 255.0
	pc_energy_model.wmax[1] = 30000.0
	pc_energy_model.wprime[1] = pc_energy_model.wmax[1]
	pc_energy_model.pmax[1] = PC_MAX_REQUEST_W
	pc_delivered_watts = 0.0
	pc_power_limit_watts = -1.0
var trainer_speed_kmh := -1.0
var trainer_ready := false
var trainer_virtual := false
var trainer_seen := false
var trainer_disabled := false # Explicit "Geen / overslaan" from device selection.
var zero_stable := 0.0
const ZERO_CONFIRM_SECONDS := 1.0
const ZERO_WATTS_THRESHOLD := 50.0
const DUEL_LAUNCH_WATTS := 20.0
const START_FINAL_SECOND_SPEED_KMH := 10.0
# Demo-only burst: never alters real KICKR data or sends trainer commands.
const BOOST_DURATION := 3.0
const BOOST_POWER_W := 1500.0
const BOOST_RECOVERY_SECONDS := 1.5
var boost_left := 0.0
var recovery_left := 0.0
var recovery_excess := 0.0
var baseline_speed := 0.0
var boosted_speed := 0.0
var boost_used := false
var cadence := -1.0
var connected := false
var last_telemetry := -100.0
# beta.16.14: a short KICKR/Bluetooth dropout no longer freezes the race. For up to
# DROPOUT_HOLD_SECONDS after the last valid sample the game keeps riding on the last
# known power and cadence; only a longer outage pauses the race (as before).
const DROPOUT_HOLD_SECONDS := TrainerSignal.HOLD_SECONDS
var last_good_watts := 0.0
var last_good_cadence := -1.0
var dropout_since := -1.0
# beta.16.14: big floating 3D countdown at the start line.
var countdown_label: Label3D
var countdown_shown := ""
var clock := 0.0
var neutral_start = preload("res://neutral_start.gd").new()
var flying_start = preload("res://flying_start.gd").new()
var countdown := 3.0
var start_state := "WAIT_STOP"
var broadcast_intro: RefCounted
var rider_name_mode := 0 # V: 0 Auto, 1 all, 2 off; persists across race resets.
var crowded_labels: Dictionary = {}
var name_view_notice_until := 0.0
var race_paused := false
var trainer_pause_resume := false
var exit_menu
var replay_setup: Dictionary = {}
var _restarting_event := false
var running := false
var finished := false
var finish_times: Array[float] = [-1.0, -1.0, -1.0, -1.0]
# Per-rider completed lap times (seconds), and crossing timestamps.
var lap_times: Array = [[], [], [], []]
var last_lap_crossing: Array[float] = [0.0, 0.0, 0.0, 0.0]
var lap_notice_until: float = 0.0
var lap_notice: String = ""
var udp := PacketPeerUDP.new()
var bridge_bind_error: Error = OK
var race_overlay
var trainer_gear := "—"
# Bridge v0.13.1 optional fields: null means unavailable, independent of KICKR valid.
var trainer_selected_gear: Variant = null
var trainer_heart_rate_bpm: Variant = null
var last_bridge_telemetry := -1.0
const BRIDGE_OPTIONAL_TIMEOUT_SECONDS := 1.0
var hud: Label
var note: Label
var rankings: Label
var minimap: Control
var camera: Camera3D
var camera_mode := 1 # 0 Close, 1 Wide, 2 POV, 3 Side
const PLAYER_LOOK_BACK_TURN_S := 0.35
## Halve kwadraat van de afstand tussen het modelmidden en het verste contactpunt van een band.
const WHEEL_REACH_M2 := 0.60
var player_look_back_weight := 0.0
var look_back_held := false # Hold B to look behind; release to restore selected camera.
var keyboard_look_back := false
var ride_look_back := false
var look_side := 0 # -1 left, 1 right: looking aside, out on the road. Hold.
var keyboard_look_side := 0
var ride_look_side := 0
var ride_side_source := ""
var ride_look_source := "B"
var ride_buttons: Dictionary = {}
var keyboard_mapping := preload("res://keyboard_mapping.gd").new()
var keyboard_held := {}
var keyboard_capture_releases := {}
const VideoCapture := preload("res://video/video_capture.gd")
const VideoList := preload("res://video/video_clip_list.gd")
var video := VideoCapture.new()
var video_controls: CanvasLayer
var video_group := ""
var video_results: PanelContainer
var video_training := ""
var video_training_results: PanelContainer
var video_training_lists := {}
var video_leaving := false
var video_quitting := false
var ride_mapping := preload("res://ride_mapping.gd").new()
var last_controller_signal := -1.0
var bridge_devices: CanvasLayer
var ride_navigation: CanvasLayer
# Visual-only lean; race physics remains untouched.
var visual_rolls: Array[float] = [0.0, 0.0, 0.0, 0.0]
var camera_roll := 0.0
const LEAN_MIN_SPEED_KMH := 12.0
const LEAN_FULL_SPEED_KMH := 47.0
const CAMERA_NAMES := ["CLOSE", "WIDE", "POV", "SIDE"]
var arena: Node3D
var last_right := false
var last_left := false
# Real KICKR FTMS notifications only (never demo/arcade data).
var ride_records: Array[Dictionary] = []
# Temporary simulation-only samples, never written into the real KICKR CSV.
var demo_fit_records: Array[Dictionary] = []
const DEMO_FIT_SAMPLE_INTERVAL := 0.2
var recording_active := false
var recording_saved := false
var last_sample_id := -1
var last_record_tick := -1000
const FALLBACK_SAMPLE_INTERVAL_MS := 200
var recording_message := ""
var recording_folder := ""
var ride_activity_id := ""
var ride_activity_saved := ""
var ride_result_final := false
var ride_power_mask := 0
var ride_power_held := false
var ride_analysis_references := {}
var ride_completed := false
var ride_start_unix: int = 0
var ride_start_local := ""
var strava_export_path := ""
var fit_export_path := ""
var fit_gps_export_path := ""


func _enter_tree() -> void:
	preload("res://display_settings.gd").restore_language()


func _ready() -> void:
	get_tree().auto_accept_quit = false
	var legacy_mapping := OS.get_executable_path().get_base_dir().path_join("bridge/button_mapping.json")
	if not FileAccess.file_exists(legacy_mapping):
		legacy_mapping = ProjectSettings.globalize_path("res://").path_join("../bridge/button_mapping.json")
	ride_mapping.load_settings(ride_mapping.PATH, legacy_mapping)
	keyboard_mapping.load_settings()
	keyboard_mapping.apply_ui()
	add_child(video)
	video.saved.connect(_video_saved)
	_load_rider_config()
	var avatar_error: Error = player_appearance.load_preferences(_legacy_player_config())
	if avatar_error != OK:
		push_warning("Velodrome: player_appearance.cfg (%s)" % error_string(avatar_error))
	player_display_name = str(player_appearance.profile.get("name", "JIJ"))
	player_weight_kg = preload("res://player_profile.gd").new().weight_kg()
	Engine.max_fps = 90
	# Riders, cameras and badges move in _physics_process at 60 Hz. Interpolate
	# only those, so they move evenly at any frame rate; the arena and the UI
	# animate themselves in _process and stay as they are. Enable interpolation
	# in project.godot so one-shot menu previews inherit it before scene setup.
	Engine.physics_jitter_fix = 0.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var interpolation_guard := InterpolationGuard.new()
	interpolation_guard.setup(self)
	add_child(interpolation_guard)
	if _bind_bridge() != OK:
		push_warning("UDP poort 51723 niet beschikbaar. Sluit andere spelinstanties en herstart Godot.")
	strava_client = preload("res://strava_client.gd").new()
	add_child(strava_client)
	strava_client.status_changed.connect(_on_strava_status)
	strava_client.activity_created.connect(_on_strava_activity_created)
	get_node("/root/ActivityUploads").status_changed.connect(_on_strava_status)
	VenueRuntime.configure(self, venue)
	_build_stadium()
	_set_stadium_training_lighting(true) # Menu background uses the brighter training profile.
	_build_hud()
	var preferences := preload("res://display_settings.gd").new()
	preferences.name = "GameSettings"
	ride_navigation = preload("res://ride_navigation.gd").new()
	add_child(ride_navigation)
	add_child(preferences)
	setup_panel.account_sync_requested.connect(preferences.open_sync_page)
	get_node("/root/AccountSync").configuration_applied.connect(setup_panel.apply_synced_configuration)
	broadcast_intro = preload("res://broadcast_intro.gd").new()
	broadcast_intro.setup(self)
	exit_menu = preload("res://exit_menu.gd").new()
	add_child(exit_menu)
	exit_menu.setup(self)
	_reset()
	setup_panel.show_hub()
	bridge_devices = preload("res://bridge_devices.gd").new()
	add_child(bridge_devices)

func _build_stadium() -> void:
	var existing := get_children()
	if venue.id != VenueCatalog.DEFAULT_ID: VenueRuntime.build_custom_stadium(self)
	else:
		_build_world()
		arena = load(venue.arena_path).new()
		add_child(arena)
	for child in get_children():
		if not existing.has(child): venue_world_nodes.append(child)

func _use_venue(venue_id: String) -> bool:
	if start_state != "SETUP": return false
	var profile = VenueCatalog.find(venue_id)
	if profile == null or not profile.validation_errors().is_empty(): return false
	if profile.id == venue.id and not venue_world_nodes.is_empty(): return true
	if broadcast_intro != null: broadcast_intro.cancel()
	results_podium.clear()
	for node in venue_world_nodes:
		if is_instance_valid(node): node.free()
	venue_world_nodes.clear()
	VenueRuntime.configure(self, profile)
	_build_stadium()
	_set_stadium_training_lighting(true)
	if broadcast_intro != null:
		broadcast_intro.suite = arena.get_node_or_null("EuroMaxCyclingCommentaryBox")
		broadcast_intro.light_show.configure_venue()
	return true

func _bind_bridge(port: int = UDP_PORT) -> Error:
	bridge_bind_error = udp.bind(port, "127.0.0.1")
	return bridge_bind_error

func _now_s() -> float:
	return Time.get_ticks_msec() / 1000.0

func _power_hold_active() -> bool:
	return dropout_since >= 0.0 and _now_s() - dropout_since <= DROPOUT_HOLD_SECONDS

func _begin_dropout(since: float) -> void:
	# Only bridge a dropout while actually racing on a real trainer.
	if dropout_since < 0.0 and trainer_seen and _riding() and not finished:
		dropout_since = since
		if not race_paused and not ride_activity_id.is_empty(): ride_power_held = true
		if not race_paused and recording_active:
			# Retain a gap marker even when the trainer recovers within two seconds.
			ride_records.append({"time_s":_training_seconds(), "distance_m":_training_distance(),
				"game_speed_kmh":speeds[0] * 3.6, "power_held":true})

func _physics_process(delta: float) -> void:
	# Change lighting only on mode transitions, not every frame.
	var in_training: bool = (piste_training != null and piste_training.active) or (training_environment != null and training_environment.active)
	var menu_background: bool = setup_panel != null and setup_panel.visible
	var use_training_lighting := in_training or menu_background or not _race_lighting_enabled()
	if use_training_lighting != stadium_training_lighting and not broadcast_intro.light_show.running:
		_set_stadium_training_lighting(use_training_lighting)
	_read_bridge()
	if piste_training != null and piste_training.active:
		exit_menu.set_exit_visible(false)
		piste_training.advance(delta)
		return
	if training_environment != null and training_environment.active:
		trainer_control.tick(false, 0.0, 1.0, _now_s())
		exit_menu.set_exit_visible(false)
		training_environment.advance(delta)
		return
	if highlight_player.active:
		highlight_player.advance(self, delta)
		return
	if _now_s() - last_telemetry > TrainerSignal.LIVE_SECONDS:
		trainer_ready = false
		_begin_dropout(last_telemetry)
		if connected:
			connected = false
			if not _power_hold_active():
				trainer_speed_kmh = -1.0
				watts = 0.0
	if dropout_since >= 0.0 and not connected:
		if _power_hold_active():
			watts = last_good_watts
			cadence = last_good_cadence
		else:
			watts = 0.0
			trainer_speed_kmh = -1.0
	if exit_menu != null:
		exit_menu.set_exit_visible(true)
	if race_paused:
		trainer_control.tick(false, 0.0, 1.0, _now_s())
		return
	if sprint_controller.recovery_tick(self, delta): return
	if results_completion.active and finished and finish_overlay != null and finish_overlay.visible:
		# CPU completion owns the race; don't rebuild the live HUD/3D rider poses.
		_update_trainer_control()
		return
	if start_state == "INTRO": broadcast_intro.advance(delta)
	var keirin_player_already_finished: bool = finished
	if not finished:
		if start_state == "WAIT_STOP":
			var stopped: bool = _start_conditions_met()
			zero_stable = minf(ZERO_CONFIRM_SECONDS, zero_stable + delta) if stopped else 0.0
			if stopped and (not _start_requires_standstill() or zero_stable >= ZERO_CONFIRM_SECONDS):
				start_state = "COUNTDOWN"
				countdown = 3.0
		elif start_state == "COUNTDOWN":
			if not _start_conditions_met() or (countdown <= 1.0 and not _final_start_speed_ok()):
				start_state = "WAIT_STOP"
				zero_stable = 0.0
			elif countdown > 0.0:
				countdown = maxf(0.0, countdown - delta)
			else:
				_begin_riding()
		elif start_state in ["NEUTRAL", "RUN_UP"]:
			if not trainer_seen or (connected and trainer_ready) or _power_hold_active():
				var previous: Vector3 = _at(_rider_distance(0, distances[0]), lane_offsets[0])
				if start_state == "RUN_UP": flying_start.step(self, delta)
				else: neutral_start.step(self, delta)
				var current: Vector3 = _at(_rider_distance(0, distances[0]), lane_offsets[0])
				var grade: float = TrainerControl.route_grade(previous, current)
				trainer_road_grade = trainer_grade_filter.step(grade, delta)
		elif start_state == "RACING":
			# Once a real trainer was used, a lost signal must not become demo mode.
			if not trainer_seen or (connected and trainer_ready) or _power_hold_active():
				if not _duel_waits_for_player():
					clock += delta
					_update_race(delta)
	# After the player finishes, let AI riders complete their own races.
	# The player's distance and time are frozen by finish_times[0].
	if finished and not results_completion.active and start_state == "RACING" and not _all_riders_finished() and (race_mode != 3 or keirin_player_already_finished):
		clock += delta
		_update_race(delta)
	if sprint_controller.own_tick(self, delta): return
	# Run each finished rider's coast immediately after THEIR finish, even while
	# the player is still racing. Their race times/distances remain frozen.
	if start_state == "RACING":
		_update_coasting(delta)
		_record_ai_performances()
	if finished:
		if video.busy() and not video.stop_requested: video.stop()
		_clear_look_back()
		finish_elapsed += delta
		if (finish_elapsed >= FINISH_PRESENTATION_SECONDS or _all_riders_finished()) and finish_overlay != null and sprint_event.is_empty():
			if not finish_overlay.visible:
				video_results.show_clips(video.clips.get(video_group, []))
				_refresh_video_controls()
			finish_overlay.show()
			_set_race_hud_visible(false)
			_refresh_fullscreen_results()
	_update_trainer_control()
	_update_visuals(delta)
	_update_boost_dog(delta)
	_update_countdown_display()
	if race_overlay != null and race_mode == FLYING_LAP_MODE:
		var exchange_state := {}
		if _controls_flying_lap_leadout() and (not trainer_seen or connected or _power_hold_active()):
			var key: String = keyboard_mapping.caption(_keyboard_profile(), "madison_grab")
			exchange_state = flying_lap_leadout.exchange_hud_state(key)
		race_overlay.update_madison_exchange(exchange_state)
	if _hud_due(delta): _update_hud()
	if elimination_notice != null:
		elimination_notice.visible = race_mode == 2 and clock < elimination_notice_until and start_state == "RACING"

## HUD text changes visibly at most ten times per second. Rebuilding every
## string at 60 Hz cost about a third of the race script time per tick.
## Menu, countdown, finish and mode changes refresh immediately.
func _hud_due(delta: float) -> bool:
	var state := "%s|%s|%s|%s" % [start_state, finished, setup_panel != null and setup_panel.visible, race_mode]
	_hud_wait -= delta
	if state == _hud_state and _hud_wait > 0.0:
		return false
	if state != _hud_state: _refresh_video_controls()
	_hud_state = state
	_hud_wait = HUD_INTERVAL_S
	return true

func _riding() -> bool:
	return start_state in ["NEUTRAL", "RUN_UP", "RACING"]

func _begin_riding() -> void:
	running = true
	if not sprint_event.is_empty():
		_reset_pc_energy()
		if not trainer_seen: watts = demo_launch_watts
		if race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]:
			flying_start.begin(self, _flying_run_up_length())
		elif race_mode == 2:
			neutral_start.begin(self)
		elif race_mode == 3:
			keirin.begin(self)
		else:
			start_state = "RACING"
			pursuit_start.release(self)
		sprint_controller.riding_started(self)
		return
	ride_start_unix = int(Time.get_unix_time_from_system())
	ride_analysis_references = preload("res://player_profile.gd").new().analysis_references()
	ride_start_local = Time.get_datetime_string_from_system(false, true)
	ride_activity_id = "race_" + Crypto.new().generate_random_bytes(16).hex_encode()
	ride_power_mask = 4 if not trainer_seen else (2 if trainer_virtual else 1)
	_reset_pc_energy()
	if not trainer_seen:
		watts = demo_launch_watts
	else:
		recording_active = true
	if race_mode in [0, 1, 2, 8]:
		neutral_start.begin(self)
	elif race_mode == 3:
		keirin.begin(self)
	elif race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]:
		flying_start.begin(self, _flying_run_up_length())
		_capture_flying_lap_boundary()
	elif race_mode == 7 and time_trial_start_type == "flying":
		flying_start.begin(self, LAP)
	else:
		start_state = "RACING"
		pursuit_start.release(self)
	_capture_player_demo_fit_sample(true)

func _finish_neutral_start() -> void:
	# Rebasing by one whole lap preserves every bike's physical position.
	clock = 0.0
	baseline_speed = speeds[0]
	boost_left = 0.0
	boosted_speed = speeds[0]
	recovery_left = 0.0
	last_lap_crossing.fill(0.0)
	for laps in lap_times: laps.clear()
	scratch_rules.reset(rider_count)
	if race_mode == 1: points_rules.reset(rider_count, race_laps)
	if race_mode == 8: tempo_rules.reset(rider_count, race_laps)
	if race_mode == 2:
		var rear: Array[float] = []
		for distance in distances: rear.append(distance - REAR_TRAILING_EDGE_M)
		elimination_rules.reset(rider_count, rear, _elimination_interval_m())
	points_notifications.reset()
	peloton_state.reset()
	peloton_info.clear()
	x_ai.reset(rider_profiles, rider_forms, lane_offsets)
	x_ai.configure_riders(rider_identities, rider_forms)
	x_ai.apply_ai_strength(ai_difficulty)
	if omnium_race.enabled(): omnium_race.apply_reserves(self)
	_apply_event_reserves()
	start_state = "RACING"

func _finish_flying_start() -> void:
	clock = 0.0
	baseline_speed = speeds[0]
	last_lap_crossing.fill(0.0)
	for laps in lap_times: laps.clear()
	pursuit_half_crossings = [[], []]
	pursuit_half_stats = [[], []]
	pursuit_energy.assign([0.0, 0.0])
	pursuit_crossing_energy.assign([0.0, 0.0])
	pursuit_trace.clear()
	pursuit_trace.append({"t": 0.0, "d": 0.0, "p": watts, "lane": lane_offsets[0]})
	start_state = "RACING"
	# The flying-lap bell rings during the final 40m of the run-up.
	# Stop it at this physical start passage, before integrating the timed lap.
	if race_mode == FLYING_LAP_MODE and race_overlay != null:
		race_overlay.signals.update_bell(true,0.0,false)

func _training_seconds() -> float:
	return neutral_start.elapsed + flying_start.elapsed + clock

func _training_distance() -> float:
	return neutral_start.distance_offset + flying_start.distance_offset + distances[0]

func _update_countdown_display() -> void:
	# A single screen-space cue stays centered in every race camera.
	var value := ""
	if not finished and start_state == "COUNTDOWN":
		value = str(maxi(1, ceili(countdown)))
	elif not finished and start_state == "RACING" and clock < 1.1 and race_mode not in [FLYING_LAP_MODE, FLYING_200_MODE]:
		value = "START!" if race_mode in [0, 1, 2, 8] else "GO!"
	countdown_shown = value
	if countdown_label != null:
		countdown_label.text = value
		countdown_label.hide()
	_update_lap_display()
	if race_overlay == null: return
	race_overlay.signals.set_countdown(value)
	var cue := _last_lap_bell_cue()
	race_overlay.signals.update_bell(cue.active,cue.distance,finished)

func _update_lap_display() -> void:
	if arena != null and arena.infield != null:
		preload("res://venues/lap_display.gd").update(arena.infield.lap_display,self,distances)

func _last_lap_bell_cue() -> Dictionary:
	return LapCues.bell_cue(self)

func _last_lap_progress() -> float:
	# Once the jury opens the final sprint, a trailing rider cannot ring late.
	if race_mode == 1 and points_rules.finish_clock >= 0.0:
		return _race_length()
	# Match the peloton HUD: awarded laps do not advance the race clock.
	if race_mode in [0, 1, 8]:
		return float(peloton_info.get("center", distances[0] - float(_lap_credits()[0]) * LAP))
	return distances[0]

func _hud_race_lap() -> int:
	var progress: float = distances[0]
	if race_mode in [0, 1, 8]:
		progress = float(peloton_info.get("center", distances[0] - float(_lap_credits()[0]) * LAP))
	return clampi(floori(progress / LAP) + 1, 1, race_laps)

## A duel starts when the player does: nobody can leave a trainer exactly on GO without risking a
## false start. Until the first real pedal stroke the clock and the opponent stand still.
func _duel_waits_for_player() -> bool:
	return race_mode == SPRINT_MODE and trainer_seen and sprint_first_ai == null and clock <= 0.0 and watts < DUEL_LAUNCH_WATTS

func _start_requires_standstill() -> bool:
	return race_mode not in [0, 1, 2, 8, FLYING_LAP_MODE, FLYING_200_MODE] and not (race_mode == 7 and time_trial_start_type == "flying")

func _start_conditions_met() -> bool:
	if bridge_bind_error != OK:
		return false
	if trainer_seen:
		return connected and trainer_ready and (not _start_requires_standstill() or watts <= ZERO_WATTS_THRESHOLD)
	return not _start_requires_standstill() or watts <= 0.0

func _final_start_speed_ok() -> bool:
	if not _start_requires_standstill(): return true
	# Only check trainer speed during the final second of the countdown.
	if trainer_seen:
		return trainer_speed_kmh >= 0.0 and trainer_speed_kmh <= START_FINAL_SECOND_SPEED_KMH
	return true

func _input(event: InputEvent) -> void:
	if video_quitting: return
	var exchange = _madison_input_target()
	if exchange != null and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A and (not event.pressed or _ride_context() in ["race", "piste"]):
		exchange.grab_button("joy:%d" % event.device, event.pressed)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey: return
	var key := event as InputEventKey
	var preferences := get_node_or_null("GameSettings")
	if preferences != null and preferences.keyboard_settings.consume(key):
		if key.pressed: keyboard_capture_releases[key.keycode] = true
		else: keyboard_capture_releases.erase(key.keycode)
		get_viewport().set_input_as_handled()
		return
	if keyboard_capture_releases.has(key.keycode):
		if not key.pressed: keyboard_capture_releases.erase(key.keycode)
		get_viewport().set_input_as_handled()
		return
	# Release by base key even if modifiers, focus or active profile changed.
	if not key.pressed:
		if keyboard_held.has(key.keycode):
			if keyboard_held[key.keycode] == "madison_grab" and exchange != null:
				exchange.grab_button("keyboard", false)
			if keyboard_held[key.keycode] == "look_back":
				keyboard_look_back = false
				_refresh_look_back()
			elif keyboard_held[key.keycode] in ["look_left", "look_right"]:
				if keyboard_look_side == (-1 if keyboard_held[key.keycode] == "look_left" else 1): keyboard_look_side = 0
				_refresh_look_back()
			keyboard_held.erase(key.keycode)
			get_viewport().set_input_as_handled()
		return
	var action: String = keyboard_mapping.action_for("global", key)
	if not action.is_empty():
		if action == "video_capture":
			if not video.busy() and not _video_can_start(): return
			if not key.echo: _toggle_video()
		elif not key.echo: preferences.toggle_menu()
		get_viewport().set_input_as_handled()
		return
	if not keyboard_mapping.enabled: return
	var scope := _ride_context()
	if scope == "finish": return
	ride_navigation.refresh_focus()
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit and scope not in ["race","piste"]:
		var menu_action: String = keyboard_mapping.action_for("menu", key)
		if menu_action not in ["back", "up", "down"] and not (focused.get_parent() is SpinBox and menu_action in ["left", "right"]): return
	var profile := _keyboard_profile() if scope in ["race","piste","rollers"] else "menu"
	action = keyboard_mapping.action_for(profile, key)
	if scope == "results" and keyboard_mapping.action_for(_keyboard_profile(), key) == "restart": action = "restart"
	if action.is_empty(): return
	get_viewport().set_input_as_handled()
	if key.echo: return
	keyboard_held[key.keycode] = action
	if scope == "results" and action == "restart":
		_restart_same_race()
		return
	if profile == "menu":
		var token: String = {"up":"UP","down":"DOWN","left":"LEFT","right":"RIGHT","accept":"A","back":"B"}.get(action, "")
		if scope == "settings":
			preferences.bridge_action(token, true)
		else: _ride_action(token, "KEYBOARD")
		# Navigation sends synthetic GUI actions. Restore the handled flag after
		# that nested dispatch so the original key cannot move focus a second time.
		get_viewport().set_input_as_handled()
		return
	_keyboard_race_action(action)

func _keyboard_profile() -> String:
	if piste_training != null and piste_training.active:
		return ("madison_simulator" if piste_training.using_simulator() else "madison_race") if _madison_training_active() else ("simulator" if piste_training.using_simulator() else "race")
	# A lost trainer signal must not turn an existing trainer session into a demo.
	var profile := "race" if trainer_seen or connected else "simulator"
	return "madison_" + profile if race_mode == FLYING_LAP_MODE and flying_lap_with_leadout else profile

func _unhandled_key_input(event: InputEvent) -> void:
	_input(event)

func _keyboard_race_action(action: String) -> void:
	var training: bool = piste_training != null and piste_training.active and _ride_context() == "piste"
	match action:
		"madison_grab":
			var exchange = _madison_input_target()
			if exchange != null: exchange.grab_button("keyboard", true)
		"shift_up", "shift_down":
			if connected and (training or (_riding() and not finished) or sprint_controller.on_rollers() or sprint_controller.at_start(self)):
				trainer_control.shift(1 if action == "shift_up" else -1, _now_s())
		"camera_next": _cycle_camera(1)
		"camera_previous": _cycle_camera(-1)
		"look_back":
			keyboard_look_back = training or not finished
			_refresh_look_back()
		"look_left", "look_right":
			keyboard_look_side = -1 if action == "look_left" else 1
			_refresh_look_back()
		"rider_info": _cycle_rider_names()
		"steer_left": _steer_player(-1)
		"steer_right": _steer_player(1)
		"pause":
			if training: piste_training.page.finish(String(TranslationServer.translate("MAIN_STOPPED_MANUALLY")))
			else: _pause_race()
		"tempo_up", "tempo_down":
			if training: piste_training.request_tempo(1 if action == "tempo_up" else -1)
		"power_up", "power_down":
			var delta := 25.0 if action == "power_up" else -25.0
			if training and piste_training.using_simulator(): piste_training.demo_power = clampf(piste_training.demo_power + delta, 0, 1000)
			elif not connected and not trainer_seen:
				if _riding(): watts = clampf(watts + delta, 0, PC_MAX_REQUEST_W)
				else: demo_launch_watts = clampf(demo_launch_watts + delta, 0, PC_MAX_REQUEST_W)
		"record":
			if training: piste_training._persist(false)
			else: _save_recording("manual")
		"restart":
			if finished: _restart_same_race()
			else: _pause_race()
		"developer":
			if race_overlay != null and race_overlay.is_visible_in_tree(): race_overlay.toggle_developer()
		"boost":
			if not trainer_seen and start_state == "RACING" and running and not finished and not boost_used and race_mode not in [1, 4, 5, FLYING_LAP_MODE, FLYING_200_MODE]:
				boost_left = BOOST_DURATION
				boosted_speed = speeds[0]
				baseline_speed = speeds[0]
				recovery_left = 0.0
				boost_used = true

func _pause_race(show_menu: bool = true) -> void:
	if race_paused or finished or start_state in ["SETUP", "INTRO"]: return
	video.stop()
	race_paused = true
	_refresh_video_controls()
	_set_elimination_push_animations_paused(true)
	_clear_look_back()
	trainer_telemetry_resume = false
	trainer_pause_resume = false
	trainer_control.tick(false, 0.0, 1.0, _now_s())
	if show_menu: exit_menu.show_pause()

func _resume_race() -> void:
	if not race_paused: return
	race_paused = false
	_refresh_video_controls()
	_set_elimination_push_animations_paused(false)
	# Finish servicing any pending release before re-probing our own session.
	trainer_pause_resume = trainer_control.error.is_empty()
	exit_menu.hide_pause()
	exit_menu.set_exit_visible(true)

func _quit_application() -> void:
	if video_quitting: return
	await _shutdown_player("MAIN_GAME_CLOSED")
	get_tree().quit()

func _logout_player() -> void:
	if video_quitting: return
	exit_menu.show_logging_out()
	var sync_client := get_node("/root/AccountSync")
	var uploads := get_node("/root/ActivityUploads")
	sync_client.enter_profile_selection()
	uploads.set_process(false)
	await _shutdown_player("EXIT_PLAYER_LOGGED_OUT")
	while sync_client.polling or uploads.busy or uploads.client.working or strava_client.working:
		await get_tree().process_frame
	get_tree().change_scene_to_file.call_deferred("res://player_startup.tscn")

func _shutdown_player(reason: String) -> void:
	video_quitting = true
	video.stop()
	if setup_panel != null and setup_panel.workout_play_page != null: setup_panel.workout_play_page.shutdown()
	if piste_training != null and piste_training.active: piste_training.finish_session(tr(reason), false)
	if setup_panel != null and setup_panel.ftp_page != null: setup_panel.ftp_page.shutdown()
	trainer_control.close()
	if sprint_controller.enabled(): sprint_controller.leave(self, false, false)
	_save_recording("exit")
	while video.busy(): await get_tree().process_frame

## Through your own eyes you do not see yourself; on television everybody does.
func _show_own_bike() -> void:
	if not bikes.is_empty(): bikes[0].visible = look_back_held or camera_mode != 2 or sprint_controller.on_rollers()

func _cycle_camera(direction: int) -> void:
	if is_instance_valid(sprint_controller.display) and sprint_controller.display.shown:
		sprint_controller.display.switch_camera()
		return
	camera_mode = posmod(camera_mode + direction, CAMERA_NAMES.size())
	if not bikes.is_empty():
		_show_own_bike()

func _refresh_look_back() -> void:
	look_back_held = keyboard_look_back or ride_look_back
	look_side = ride_look_side if ride_look_side != 0 else keyboard_look_side
	_show_own_bike()

func _clear_look_back() -> void:
	if _madison_training_active(): piste_training.grab_button("keyboard", false)
	if race_mode == FLYING_LAP_MODE: flying_lap_leadout.clear_input()
	keyboard_held.clear()
	keyboard_look_back = false
	keyboard_look_side = 0
	ride_look_back = false
	ride_look_side = 0
	_refresh_look_back()

func _ride_context() -> String:
	var preferences := get_node_or_null("GameSettings")
	if preferences != null and preferences.panel_root.visible: return "settings"
	if bridge_devices != null and bridge_devices.panel_root.visible: return "devices"
	if race_paused or (exit_menu != null and (exit_menu.quitting_application or exit_menu.returning_to_menu)): return "pause"
	if piste_training != null and piste_training.active: return "piste"
	if omnium_studio.running(): return "studio"
	if is_instance_valid(sprint_controller.display) and sprint_controller.display.shown: return "rollers"
	if setup_panel != null and setup_panel.visible: return "setup"
	if broadcast_intro != null and broadcast_intro.active: return "intro"
	if finished: return "results" if finish_overlay != null and finish_overlay.visible else "finish"
	return "race"

func _ride_action(key: String, source: String = "B") -> void:
	if key == "VIDEO_CAPTURE":
		_toggle_video()
		return
	ride_navigation.refresh_focus()
	if piste_training != null and piste_training.active and _ride_context() == "piste":
		if source.begins_with("SHIFT_"): return
		if key in ["LEFT","RIGHT"]: piste_training.request_tempo(1 if key == "RIGHT" else -1)
		elif key == "Y": _cycle_rider_names()
		elif key == "UP": _cycle_camera(-1)
		elif key == "DOWN": _cycle_camera(1)
		elif key == "B":
			ride_look_source = source
			ride_look_back = true
			_refresh_look_back()
		elif key == "Z": piste_training.page.finish(String(TranslationServer.translate("MAIN_STOPPED_MANUALLY")))
		return
	# Physical gears stay owned by the bridge during training, including when
	# a user mapped their shift paddles to menu confirmation/back actions.
	if setup_panel != null and setup_panel.visible and setup_panel.page in [8,14] and source.begins_with("SHIFT_"):
		return
	if setup_panel != null and setup_panel.erg_running() and _ride_context() == "setup":
		_erg_action(key, source)
		return
	var preferences := get_node_or_null("GameSettings")
	# The diagnostic page consumes every gameplay action. Z explicitly exits it.
	if preferences != null and preferences.controller_test_active():
		if key == "Z" or (key == "B" and preferences.return_to_devices): preferences.bridge_action(key)
		return
	if ride_navigation != null and ride_navigation.keyboard_action(key): return
	match _ride_context():
		"devices": bridge_devices.bridge_action(key)
		"settings": preferences.bridge_action(key)
		"pause":
			if key in ["B", "Z"]: exit_menu.cancel_or_resume()
			else: ride_navigation.navigate(exit_menu.backdrop, key, exit_menu.resume_button, true)
		"setup":
			if setup_panel.page == setup_panel.RIDER_EDITOR_PAGE and setup_panel.rider_editor.handle_delete_navigation(key): return
			if setup_panel.page == setup_panel.RIDER_IMPORT_PAGE and setup_panel.rider_import_page.handle_picker_navigation(key): return
			if setup_panel.page == 10 and setup_panel.workout_editor_page.dialog_open(): setup_panel.bridge_action(key)
			elif key == "Z": preferences.toggle_menu()
			elif key == "B" and setup_panel.page == 0: exit_menu.show_quit()
			elif setup_panel.selected in [1, 2] and setup_panel.pursuit_flow.visible:
				# The pursuit flow owns its rows; generic range editing must not
				# consume arrows or A before that screen can navigate/confirm.
				setup_panel.bridge_action(key)
			elif not ride_navigation.edit_control(key): setup_panel.bridge_action(key)
		"studio":
			if key in ["A", "B"]: omnium_studio.skip()
		"rollers":
			if source.begins_with("SHIFT_"): return # Those change gear, whatever they do in a menu.
			if key == "Z": preferences.toggle_menu()
			else: sprint_controller.display.ride_action(key)
		"intro":
			if key == "A": broadcast_intro.finish()
			elif key == "B": _reset()
		"results":
			_clear_look_back()
			if key == "B": exit_menu.show_results_leave()
			elif key == "Z": preferences.toggle_menu()
			elif finish_overlay.visible:
				var fallback: Button = finish_overlay.find_child("MainMenuButton", true, false)
				ride_navigation.navigate(finish_overlay, key, fallback)
		"race":
			match key:
				"Z": _pause_race()
				"B":
					ride_look_source = source
					ride_look_back = _riding()
					_refresh_look_back()
				"Y":
					if _riding(): _cycle_rider_names()
				"UP": _cycle_camera(-1)
				"DOWN": _cycle_camera(1)

## The same buttons as in the track trainings. Nothing ends the ride at once.
func _erg_action(key: String, source: String) -> void:
	var dialog: Control = setup_panel.erg_pause
	if dialog.visible:
		if key in ["B", "Z"]: dialog.cancel()
		else: ride_navigation.navigate(dialog.card, key, dialog.resume_button)
		return
	match key:
		"Z": dialog.ask()
		"B":
			if source == "KEYBOARD": dialog.ask() # Escape
			else:
				ride_look_source = source
				ride_look_back = true
				_refresh_look_back()
		"UP": _cycle_camera(-1)
		"DOWN": _cycle_camera(1)
		"LEFT", "RIGHT":
			if setup_panel.workout_play_page.active_environment: setup_panel.workout_play_page.change_intensity(1 if key == "RIGHT" else -1)

func _ride_profile() -> String:
	return "race" if _ride_context() in ["race", "piste"] else "menu"

func _madison_training_active() -> bool:
	return piste_training != null and piste_training.active and piste_training.has_method("grab_button")

func _madison_input_target():
	if _madison_training_active():
		return piste_training
	if race_mode == FLYING_LAP_MODE and flying_lap_with_leadout and _riding() and not finished:
		return flying_lap_leadout
	return null

func _madison_release_input(disconnected: bool = false) -> void:
	var exchange = _madison_input_target()
	if disconnected and exchange == flying_lap_leadout:
		flying_lap_leadout.cancel_input("ride:A")
	elif exchange != null:
		exchange.grab_button("ride:A", false)

func _ride_raw_button(packet: Dictionary, testing: bool) -> void:
	var exchange = _madison_input_target()
	var source := ride_mapping.physical(str(packet.get("source_button", "")))
	var video_binding := _video_can_start() and ride_mapping.action_for("race", source) == "video_capture"
	if exchange != null and not video_binding and not ride_buttons.has(source) and not testing and source == "A" and packet.get("pressed") is bool and (not packet.pressed or _ride_context() in ["race", "piste"]):
		exchange.grab_button("ride:A", packet.pressed)
		return
	if source not in ride_mapping.BUTTONS or not packet.get("pressed") is bool: return
	if packet.pressed:
		if ride_buttons.has(source): return
		var profile := "race" if video_binding else _ride_profile()
		var action: String = ride_mapping.action_for(profile, source)
		var trigger := "press"
		if not action.is_empty(): trigger = ride_mapping.profiles[profile][action].trigger
		var key: String = ride_mapping.KEYS.get(action, "")
		if key.is_empty() and piste_training != null and piste_training.active and source in ["LEFT","RIGHT","UP","DOWN"]: key = source
		# Older/custom bridge files remain authoritative until a UI mapping is saved.
		if not ride_mapping.customized and packet.has("mapped_action"):
			key = str(packet.mapped_action) if not source.begins_with("SHIFT_") else ""
			trigger = "hold" if key == "B" and _ride_profile() == "race" else "press"
		if not video_binding and piste_training != null and piste_training.active and source in ["LEFT","RIGHT"]:
			key = source
			trigger = "press"
			if not testing and _ride_context() == "piste" and piste_training.has_method("looks_around") and piste_training.looks_around():
				key = "" # Out on the road the arrows turn your head; the paddles steer.
				ride_side_source = source
				ride_look_side = -1 if source == "LEFT" else 1
				_refresh_look_back()
		ride_buttons[source] = {"context":_ride_context(), "key":key, "trigger":trigger, "testing":testing}
		if testing:
			var preferences := get_node("GameSettings")
			if source == "Z" and not preferences.controller_test.capture_consumed:
				preferences.bridge_action("Z")
		elif trigger != "release" and not key.is_empty(): _ride_action(key, source)
	else:
		var edge: Dictionary = ride_buttons.get(source, {})
		ride_buttons.erase(source)
		if source == ride_look_source: ride_look_back = false
		if source == ride_side_source: ride_look_side = 0
		if not testing and not edge.is_empty() and not edge.testing and edge.context == _ride_context() and edge.trigger == "release" and not edge.key.is_empty():
			_ride_action(edge.key, source)

func _steer_player(direction: int) -> void:
	if piste_training != null and piste_training.active and _ride_context() == "piste":
		piste_training.steer(direction)
		return
	if _ride_context() != "race" or not running or finished or not _riding():
		return
	if _controls_flying_lap_leadout() and flying_lap_leadout.exchange_approach_started():
		return
	if race_mode == 5:
		if direction > 0:
			team_race.request_player_exchange()
		return
	if race_mode == 3 and keirin.phase != "FREE":
		return
	if race_mode == 2 or race_mode == 3:
		if start_state == "RACING" and direction < 0 and elimination_push.held(0, _push_clock()):
			return
		var previous_target := _elimination_player_target()
		if absf(elimination_player_offset) > EliminationPush.EPSILON:
			var grid_position := (previous_target - LANES[0]) / EliminationMotion.LANE_SPACING
			player_lane = clampi(ceili(grid_position) if direction > 0 else floori(grid_position), 0, LANES.size() - 1)
			elimination_player_offset = 0.0
		else:
			player_lane = clampi(player_lane + direction, 0, LANES.size() - 1)
		if not is_equal_approx(_elimination_player_target(), previous_target):
			_elimination_steering_left = ELIMINATION_STEERING_TIMEOUT
			elimination_outward_pressed = start_state == "RACING" and direction > 0
		return
	player_lane = clampi(player_lane + direction, 0, LANES.size() - 1)

func _read_bridge() -> void:
	while udp.get_available_packet_count() > 0:
		_process_bridge_json(udp.get_packet().get_string_from_utf8())
	_expire_bridge_optional_fields(_now_s())

func _process_steering(value: Variant) -> void:
	if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value)) > 100.0:
		return
	var pressure: float = absf(float(value))
	# Must return to neutral before another click is recognized.
	if pressure <= 15.0:
		steering_direction = 0
		steering_steps = 0
		return
	if pressure < 25.0:
		return
	var direction: int = 1 if float(value) > 0.0 else -1
	# One press = one lane, irrespective of how far the analog paddle moves.
	# Rising pressure and reversing without release never count as another click.
	if steering_direction != 0:
		return
	steering_direction = direction
	steering_steps = 1
	# Consume presses during menus/countdown so holding through GO cannot steer.
	_steer_player(direction)

func _process_bridge_json(raw: String) -> void:
	var parser := JSON.new()
	if parser.parse(raw) != OK or not parser.data is Dictionary:
		return
	_process_bridge_packet(parser.data)

func _set_trainer_disabled(disabled: bool) -> void:
	if trainer_disabled == disabled: return
	trainer_disabled = disabled
	if not disabled: return # Wait for a fresh valid sample before using a trainer.
	_save_recording("trainer_disabled")
	if _riding() and not finished: ride_power_mask |= 4
	trainer_seen = false
	trainer_ready = false
	trainer_virtual = false
	connected = false
	last_telemetry = -100.0
	dropout_since = -1.0
	last_good_watts = 0.0
	last_good_cadence = -1.0
	watts = 0.0
	cadence = -1.0
	trainer_speed_kmh = -1.0
	trainer_selected_gear = null
	trainer_gear = "—"
	trainer_telemetry_resume = false
	trainer_pause_resume = false
	trainer_control.tick(false, 0.0, 1.0, _now_s())

func _process_bridge_packet(packet: Dictionary) -> void:
	if setup_panel != null and setup_panel.ftp_page != null:
		setup_panel.ftp_page.receive(packet, _now_s())
	if setup_panel != null and setup_panel.workout_play_page != null:
		setup_panel.workout_play_page.receive(packet,_now_s())
	if packet.get("type") == "telemetry" and exercise_training_environment != null and exercise_training_environment.active:
		exercise_training_environment.receive_power_sample(_now_s())
	var preferences: Node = get_node_or_null("GameSettings")
	var testing: bool = preferences != null and preferences.call("controller_test_active")
	if packet.get("type", "") in ["controller_button", "controller_connection"]:
		if preferences != null:
			preferences.call("receive_controller_packet", packet)
		last_controller_signal = _now_s()
		if packet.get("type") == "controller_connection":
			if not bool(packet.get("connected", false)):
				_madison_release_input(true)
				ride_buttons.clear()
				ride_look_back = false
				ride_look_side = 0
			elif packet.get("buttons") is Array:
				if "A" not in packet.buttons: _madison_release_input()
				for held in ride_buttons.keys():
					if held not in packet.buttons: ride_buttons.erase(held)
				if ride_look_source not in packet.buttons: ride_look_back = false
				if ride_side_source not in packet.buttons: ride_look_side = 0
		else:
			_ride_raw_button(packet, testing)
		_refresh_look_back()
		return
	if packet.get("type", "") == "steering":
		if preferences != null:
			preferences.call("receive_controller_packet", packet)
		_process_steering(packet.get("value"))
	elif packet.get("type", "") == "telemetry":
		_apply_bridge_optional_fields(packet)
		# A bundled bridge publishes even with no trainer selected or connected.
		# Keep independent HR updates, but do not turn its heartbeat into trainer input.
		if trainer_disabled or (not trainer_seen and not bool(packet.get("valid", false))):
			trainer_selected_gear = null
			trainer_gear = "—"
			return
		if not trainer_seen and _riding() and not testing and _ride_context() == "race":
			_reset() # Avoid attaching a live trainer mid-demo with a flying start.
		trainer_virtual = packet.get("virtual",false) == true
		trainer_seen = true
		trainer_ready = bool(packet.get("valid", false))
		connected = trainer_ready
		if trainer_ready:
			if not race_paused and _riding() and not finished: ride_power_mask |= 2 if trainer_virtual else 1
			watts = maxf(0.0, _bridge_number(packet.get("power_w"), 0.0))
			trainer_speed_kmh = _bridge_number(packet.get("speed_kmh"), -1.0)
			cadence = _bridge_number(packet.get("cadence_rpm"), -1.0)
			last_telemetry = Time.get_ticks_msec() / 1000.0
			last_good_watts = watts
			last_good_cadence = cadence
			dropout_since = -1.0
			# UDP telemetry can repeat; record each original FTMS notification once.
			var sample_id: int = int(_bridge_number(packet.get("sample_id"), -1.0))
			# New bridge: use sample_id. Older bridge: record at 5 Hz,
			# even when no sequence number is provided.
			var tick: int = Time.get_ticks_msec()
			var accept: bool = sample_id > last_sample_id if sample_id >= 0 else tick - last_record_tick >= FALLBACK_SAMPLE_INTERVAL_MS
			if not race_paused and recording_active and accept:
				if sample_id >= 0:
					last_sample_id = sample_id
				last_record_tick = tick
				ride_records.append({"time_s": _training_seconds(), "distance_m": _training_distance(), "power_w": watts, "power_virtual":trainer_virtual, "trainer_speed_kmh": trainer_speed_kmh, "game_speed_kmh": speeds[0] * 3.6, "cadence_rpm": cadence, "heart_rate_bpm": trainer_heart_rate_bpm, "lane": player_lane + 1, "draft_pct": _draft_drag_reduction(0) * 100.0})
		else:
			# Invalid sample (e.g. trainer briefly lost its sensor): bridge it like a dropout.
			_begin_dropout(_now_s())
			if _power_hold_active():
				watts = last_good_watts
				cadence = last_good_cadence
			else:
				trainer_speed_kmh = -1.0
				watts = 0.0
	elif packet.get("type", "") == "button":
		var key := str(packet.get("button", ""))
		var source: String = ride_mapping.physical(str(packet.get("source_button", key)))
		var exchange = _madison_input_target()
		if exchange != null and ride_mapping.action_for(_ride_profile(), source) != "video_capture" and not ride_buttons.has(source) and _ride_context() in ["race", "piste"] and not testing and source == "A":
			exchange.grab_button("ride:A", bool(packet.get("pressed", true)))
			return
		# Raw edges already routed this press; suppress the bridge's legacy copy.
		if ride_buttons.has(source): return
		if packet.get("pressed", true) != true: return
		if testing:
			if source == "Z" and key == "Z" and not preferences.controller_test.capturing and preferences.controller_test.candidate.is_empty():
				preferences.bridge_action("Z")
			return
		if ride_mapping.customized:
			var action: String = ride_mapping.action_for(_ride_profile(), source)
			if action in ["", "video_capture"] or ride_mapping.profiles[_ride_profile()][action].trigger != "press": return
			_ride_action(ride_mapping.KEYS.get(action, ""), source)
			return
		if source.begins_with("SHIFT_") or key.begins_with("SHIFT_") or source in ["POWER_LEFT", "POWER_RIGHT", "DROP_LEFT", "DROP_RIGHT", "ONOFF_LEFT", "ONOFF_RIGHT"]:
			return
		_ride_action(key, source)

static func _bridge_number(value: Variant, fallback: float) -> float:
	if (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value)):
		return float(value)
	return fallback

static func _bridge_optional_integer(value: Variant, minimum: int = 1, maximum: int = 2147483647) -> Variant:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return null
	var number: float = float(value)
	if not is_finite(number) or number < minimum or number > maximum or floor(number) != number:
		return null
	return int(value)

func _apply_bridge_optional_fields(packet: Dictionary) -> void:
	# These fields can change at 10 Hz without a new FTMS sample or valid KICKR.
	trainer_selected_gear = _bridge_optional_integer(packet.get("gear"), 1, 12)
	trainer_heart_rate_bpm = _bridge_optional_integer(packet.get("heart_rate_bpm"))
	trainer_gear = _gear_from_packet(packet)
	last_bridge_telemetry = _now_s()

func _expire_bridge_optional_fields(now: float) -> void:
	if last_controller_signal >= 0.0 and now - last_controller_signal > 2.0:
		_madison_release_input(true)
		ride_look_back = false
		ride_look_side = 0
		ride_buttons.clear()
		last_controller_signal = -1.0
		_refresh_look_back()
	# The bridge itself owns the ANT+ five-second freshness check. This watchdog
	# only clears optional data if the entire telemetry stream has stopped.
	if last_bridge_telemetry >= 0.0 and now - last_bridge_telemetry > BRIDGE_OPTIONAL_TIMEOUT_SECONDS:
		trainer_selected_gear = null
		trainer_heart_rate_bpm = null
		trainer_gear = "—"
		last_bridge_telemetry = -1.0

func _restart_same_race() -> void:
	if sprint_controller.enabled(): return
	if omnium_race.enabled():
		_continue_omnium()
		return
	if replay_setup.is_empty(): return
	for key in ["race_mode", "race_laps", "rider_count", "ai_difficulty", "keirin_percent", "demo_launch_watts", "sprint_tactics_seed", "flying_lap_with_leadout", "time_trial_start_type", "time_trial_reference_kind", "time_trial_reference", "team_size", "team_resistance_mode", "pursuit_opponent_percent", "pursuit_opponent_country", "pursuit_opponent_config"]:
		set(key, replay_setup[key])
	_restarting_event = true
	_reset()
	_restarting_event = false
	if race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]:
		_prepare_flying_lap()
	elif race_mode in [4, 5, 7]:
		_prepare_pursuit(replay_setup.replay, float(replay_setup.cp))
		if race_mode == 5:
			team_race.prepare(self, replay_setup.replay, float(replay_setup.cp))
			team_race.ours.configure_factors(replay_setup.team_factors)
	trainer_control.arm()
	zero_stable = 0.0
	_set_menu_visible(false)
	start_state = "WAIT_STOP"

func _reset(omnium_archive: Dictionary = {}) -> void:
	omnium_studio.abort()
	if highlight_player.active: highlight_player.cleanup(self)
	if sprint_controller.enabled():
		var closing := sprint_controller
		if not closing.leave(self, false, false): return
		_reset()
		closing.show_menu(self)
		return
	var returning_to_omnium: bool = omnium_race.enabled()
	if returning_to_omnium:
		if not omnium_race.may_leave(self):
			exit_menu.detail.text = omnium_race.error
			return
		omnium_race.clear()
		selected_startlist.clear(); startlist_mode = -1
	video.stop()
	video_group = ""
	if video_results != null: video_results.show_clips([])
	results_completion.cancel()
	if RenderingServer.frame_post_draw.is_connected(_grab_finish_photo): RenderingServer.frame_post_draw.disconnect(_grab_finish_photo)
	finish_photo_capture_pending = false
	if piste_training != null and piste_training.active:
		piste_training.finish_session(String(TranslationServer.translate("MAIN_LEAVE_TRAINING")),false)
		piste_training.page.environment_requested.emit(false)
	_clear_look_back()
	pursuit_start.clear()
	race_paused = false
	trainer_pause_resume = false
	if exit_menu != null:
		exit_menu.hide_pause()
		exit_menu.set_exit_visible(true)
	results_podium.clear()
	_clear_elimination_feedback()
	points_notifications.reset()
	if race_overlay != null:
		race_overlay.popup.clear()
		race_overlay.signals.clear()
		race_overlay.update_madison_exchange({})
	if broadcast_intro != null: broadcast_intro.cancel()
	trainer_control.release(_now_s())
	trainer_telemetry_resume = false
	trainer_road_grade = 0.0
	trainer_grade_filter.reset()
	_save_recording("restart")
	ride_records = []
	demo_fit_records = []
	ride_activity_id = ""
	ride_activity_saved = ""
	ride_result_final = false
	ride_power_mask = 0
	ride_power_held = false
	ride_completed = false
	ride_start_unix = 0
	ride_start_local = ""
	strava_export_path = ""
	fit_export_path = ""
	fit_gps_export_path = ""
	recording_active = false
	recording_saved = false
	last_sample_id = -1
	last_record_tick = -1000
	recording_message = ""
	lap_notice_until = 0.0
	lap_notice = ""
	clock = 0.0
	neutral_start.reset()
	flying_start.reset()
	countdown = 3.0
	dropout_since = -1.0
	countdown_shown = ""
	start_state = "SETUP"
	zero_stable = 0.0
	if setup_panel != null:
		setup_panel.show()
	if laps_input != null and race_mode not in [4, 5]:
		laps_input.value = race_laps
	if rider_count_input != null and race_mode not in [4, 5]:
		rider_count_input.value = rider_count
	if not trainer_seen:
		watts = 0.0
	running = false
	finished = false
	player_lane = 0
	steering_direction = 0
	steering_steps = 0
	camera_roll = 0.0
	pursuit_trace.clear()
	performance_context.clear(); performance_id = ""; performance_recorded = false
	pursuit_saved_id = ""
	if pursuit_save_box != null:
		pursuit_save_box.hide()
		pursuit_save_button.disabled = false
		pursuit_save_status.text = ""
	if _restarting_event: _use_venue(String(replay_setup.get("venue_id", VenueCatalog.DEFAULT_ID)))
	_configure_peloton()
	_tt_prepare_event()
	ai_think_timer = 0.0
	boost_left = 0.0
	recovery_left = 0.0
	recovery_excess = 0.0
	baseline_speed = 0.0
	boosted_speed = 0.0
	boost_used = false
	player_power_integral = 0.0
	player_peak_watts = 0.0
	player_speed_peak_kmh = 0.0
	player_samples = []
	results_shown = false
	finish_elapsed = 0.0
	if finish_overlay != null:
		finish_overlay.hide()
	team_finish_photo.clear(self)
	finish_photo_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	finish_photo_taken = false
	finish_photo_rider = -1
	finish_photo_capture_pending = false
	if finish_photo_rect != null:
		finish_photo_rect.texture = null
		finish_photo_caption.text = "MAIN_FINISH_PHOTO"
	_set_race_hud_visible(true)
	if result_panel != null:
		result_panel.hide()
	if race_overlay != null:
		race_overlay.developer_enabled = false
		race_overlay.developer_panel.hide()
	team_race.hide_badges()
	_set_menu_visible(true)
	if returning_to_omnium:
		if not omnium_archive.is_empty(): setup_panel.show_omnium_archive(omnium_archive)
		else: setup_panel.show_omnium_details()

# An opponent in front and approximately on the same line shields a rider.
# The game has no collisions yet: gaps < 1.2m are excluded to avoid rewarding overlap.
func _draft_target(rider: int) -> float:
	if race_mode in [4, 5, 7, FLYING_LAP_MODE, FLYING_200_MODE]:
		draft_leaders[rider] = -1
		return 0.0
	# Bunch races use physical track gaps, regardless of laps gained or lost.
	if race_mode not in [0, 1, 2, 3, 8, SPRINT_MODE]:
		if speeds[rider] < DRAFT_MIN_SPEED_MPS:
			return 0.0
		var old_best := 0.0
		var old_leader := -1
		for other in range(rider_count):
			if other == rider or finish_times[other] >= 0.0:
				continue
			var forward_gap: float = distances[other] - distances[rider]
			if forward_gap < DRAFT_MIN_GAP_M or forward_gap > DRAFT_MAX_GAP_M:
				continue
			var lateral_gap: float = absf(lane_offsets[other] - lane_offsets[rider])
			if lateral_gap >= DRAFT_MAX_LATERAL_M:
				continue
			var real_gap: float = _at(distances[other], lane_offsets[other]).distance_to(_at(distances[rider], lane_offsets[rider]))
			if real_gap > DRAFT_MAX_GAP_M or real_gap < DRAFT_MIN_GAP_M:
				continue
			var longitudinal: float = clampf((DRAFT_MAX_GAP_M - real_gap) / (DRAFT_MAX_GAP_M - DRAFT_FULL_GAP_M), 0.0, 1.0)
			var lateral: float = clampf(1.0 - lateral_gap / DRAFT_MAX_LATERAL_M, 0.0, 1.0)
			var protection: float = longitudinal * lateral
			if protection > old_best:
				old_best = protection
				old_leader = other
		draft_leaders[rider] = old_leader
		return old_best
	if speeds[rider] < DRAFT_MIN_SPEED_MPS:
		draft_leaders[rider] = -1
		return 0.0
	var best: float = 0.0
	var best_wheel := -1
	for other in range(rider_count):
		if other == rider or finish_times[other] >= 0.0:
			continue
		var gap: float = ScratchRules.ahead_gap(distances[rider], distances[other], LAP) if race_mode in [0, 1, 2, 3, 8, SPRINT_MODE] else distances[other] - distances[rider]
		if gap <= 0.35 or gap >= 9.0:
			continue
		var lateral: float = absf(lane_offsets[other] - lane_offsets[rider])
		if lateral >= 1.15:
			continue
		var real_gap: float = _at(distances[other], lane_offsets[other]).distance_to(_at(distances[rider], lane_offsets[rider]))
		if real_gap < 1.0 or real_gap > 9.0:
			continue
		var drag_benefit := _single_wheel_drag_reduction(gap, lateral)
		if race_mode in [0, 1, 2, 3, 8, SPRINT_MODE]:
			var more_wheels := 0
			for third in range(rider_count):
				if third == rider or finish_times[third] >= 0.0:
					continue
				var third_gap: float = ScratchRules.ahead_gap(distances[rider], distances[third], LAP)
				if third_gap > 0.35 and third_gap < 15.0 and absf(lane_offsets[third] - lane_offsets[rider]) < 1.5:
					more_wheels += 1
			drag_benefit += minf(0.12, 0.04 * float(maxi(0, more_wheels - 1)))
		var strength: float = clampf(drag_benefit / 0.69, 0.0, 1.0)
		if strength > best:
			best = strength
			best_wheel = other
	draft_leaders[rider] = best_wheel
	return best

static func _single_wheel_drag_reduction(gap: float, lateral: float) -> float:
	return 0.62 * maxf(0.0, 1.0 - gap / 10.0) * maxf(0.18, 1.0 - lateral / 1.25)

static func _race_draft_speed_factor(speed: float) -> float:
	var ratio := clampf((speed - SCRATCH_DRAFT_RAMP_START_MPS) / (SCRATCH_DRAFT_RAMP_END_MPS - SCRATCH_DRAFT_RAMP_START_MPS), 0.0, 1.0)
	return lerpf(SCRATCH_DRAFT_LOW_SPEED_SCALE, 1.0, ratio)

func _update_drafting(dt: float) -> void:
	# Evaluate everyone from the SAME positions before this frame's physics step.
	for i in range(rider_count):
		var target: float = _draft_target(i)
		var blend: float = 1.0 - exp(-dt / DRAFT_RESPONSE_SECONDS)
		draft_strengths[i] = lerpf(draft_strengths[i], target, blend)

# Effective (speed-adjusted) draft is shared by physics, AI planning, HUD and CSV.
# Only scratch uses the new speed ramp. Legacy modes remain unchanged.
func _effective_draft_strength(rider: int) -> float:
	if race_mode in [4, 5, 7, FLYING_LAP_MODE, FLYING_200_MODE]:
		return 0.0
	var strength: float = clampf(draft_strengths[rider], 0.0, 1.0)
	if race_mode not in [0, 1, 2, 3, SPRINT_MODE]:
		return strength
	return strength * _race_draft_speed_factor(speeds[rider])

func _draft_drag_reduction(rider: int) -> float:
	if race_mode == FLYING_LAP_MODE:
		return flying_lap_leadout.draft_reduction if _controls_flying_lap_leadout() else 0.0
	if race_mode in [4, 5, 7]:
		return 0.0
	var limit: float = SCRATCH_DRAFT_MAX_DRAG_REDUCTION if race_mode in [0, 1, 2, 3, 8, SPRINT_MODE] else DRAFT_MAX_DRAG_REDUCTION
	return limit * _effective_draft_strength(rider)

func _controls_flying_lap_leadout() -> bool:
	return race_mode == FLYING_LAP_MODE and flying_lap_with_leadout and start_state == "RUN_UP" and flying_lap_leadout.controls_leadout()

func _next_speed(current_speed: float, power_w: float, dt: float, draft_strength: float = 0.0) -> float:
	if race_mode in [4, 5, 7, FLYING_LAP_MODE, FLYING_200_MODE]:
		draft_strength = 0.0
	# Both player and AI use the same force balance in scratch mode, with NO speed cap.
	if race_mode in [0, 1, 2, 3, 4, 5, 8, SPRINT_MODE]:
		var v: float = maxf(current_speed, 0.0)
		var aero_factor: float = maxf(1.0 - SCRATCH_DRAFT_MAX_DRAG_REDUCTION, 1.0 - SCRATCH_DRAFT_MAX_DRAG_REDUCTION * draft_strength)
		var drag: float = 0.5 * 1.20 * 0.334 * v * v * aero_factor
		var rolling: float = 0.004 * 80.0 * GRAVITY
		var drive: float = maxf(0.0, power_w) * 0.975 / maxf(v, 2.5)
		return maxf(0.0, v + (drive - drag - rolling) / 80.0 * dt)
	# Older modes retain their own existing beta rules.
	var force: float = power_w / maxf(current_speed, 3.0)
	var drag_old: float = LEGACY_AIR_DRAG * current_speed * current_speed * (1.0 - DRAFT_MAX_DRAG_REDUCTION * draft_strength)
	var rolling_old: float = LEGACY_ROLLING_FORCE_N
	var accel: float = clampf((force - drag_old - rolling_old) / 82.0, -3.5, 3.5)
	return clampf(current_speed + accel * dt, 0.0, 26.0)

# Lane distances are physical: outside riders must travel further around both bends.
# Smoothly bank corners and transition into/out of the straights.
func _bank_angle(s: float) -> float:
	return deg_to_rad(lerpf(STRAIGHT_BANK_DEG, CORNER_BANK_DEG, track_geometry.bend(s)))

func _path_metric(s: float, offset: float) -> float:
	# d(actual route distance)/d(reference 250 m distance), including banking.
	var h: float = 0.05
	return maxf(0.5, (_at(s + h, offset) - _at(s - h, offset)).length() / (2.0 * h))

# Apply gravity as a bounded acceleration along the path, rather than
# deleting all kinetic energy for a small lateral climb in a single frame.
# A lateral transition remains more demanding but cannot pin a pedalling rider
# at zero speed. The limit is a beta gameplay safeguard, not a full bike model.
func _banked_speed(speed: float, forward_height_delta: float, lateral_height_delta: float, lateral_travel: float, dt: float, power_w: float) -> float:
	if dt <= 0.0:
		return speed
	# Forward slope is a forward force; sideways banking cannot instantly
	# remove the entire longitudinal kinetic energy of a pedalling rider.
	var travel: float = maxf(speed * dt, 0.15)
	var forward_grade: float = clampf(forward_height_delta / travel, -0.45, 0.45)
	var slope_accel: float = clampf(-GRAVITY * forward_grade, -2.0, 2.0)
	# Lateral movement has a small, bounded impact on forward progress.
	# A downward transition can help a stationary rider start rolling again.
	var lateral_accel: float = 0.0
	if lateral_travel > 0.0001:
		var side_grade: float = clampf(lateral_height_delta / lateral_travel, -1.0, 1.0)
		lateral_accel = clampf(-GRAVITY * side_grade * 0.08, -0.35, 0.55)
	# Powered riders must be able to accelerate away from a complete stop.
	var adjusted: float = maxf(0.0, speed + (slope_accel + lateral_accel) * dt)
	if power_w >= 80.0 and speed < 0.5:
		adjusted = maxf(adjusted, speed + 0.13 * dt)
	return adjusted

# Tactical AI is evaluated a few times per second, before physics advances.
# Cooperation is a TARGET-POWER strategy, never a free speed multiplier.
func _ai_decide_lanes(dt: float) -> void:
	ai_think_timer -= dt
	if ai_think_timer > 0.0:
		return
	ai_think_timer = AI_THINK_INTERVAL
	var first_ai := -1
	var first_distance := -1.0
	for j in range(1, rider_count):
		if finish_times[j] < 0.0 and distances[j] > first_distance:
			first_ai = j
			first_distance = distances[j]
	if first_ai != ai_last_leader:
		if ai_last_leader >= 0 and first_ai >= 0:
			ai_peloton_changes += 1
		ai_last_leader = first_ai
	for i in range(1, rider_count):
		if finish_times[i] >= 0.0:
			continue
		var nearest := -1
		var gap := 1000.0
		for j in range(rider_count):
			if i == j or finish_times[j] >= 0.0:
				continue
			var ahead: float = ScratchRules.ahead_gap(distances[i], distances[j], LAP) if race_mode == 0 else distances[j] - distances[i]
			if ahead > 0.0 and ahead < gap:
				nearest = j
				gap = ahead
		var kind: int = _profile(i)
		var remaining: float = _race_length() - distances[i]
		var lap_num: int = int(distances[i] / LAP)
		var post_sprint: bool = race_laps >= 5 and lap_num > 0 and lap_num % 5 == 0 and fposmod(distances[i], LAP) < 85.0
		var chase: bool = distances[0] - distances[i] > AI_CHASE_GAP_M and remaining > 90.0
		var old_role: int = ai_role[i]
		if kind == 3 and post_sprint and ai_attack_lap[i] != lap_num and ai_energy_j[i] > 2800.0:
			# Stagger attackers: a race does not produce twelve identical attacks.
			if (i + lap_num) % 3 != 0:
				ai_role[i] = 2
				ai_role_until[i] = clock + AI_ATTACK_DURATION_S
				ai_attack_lap[i] = lap_num
				ai_attack_count[i] += 1
		elif ai_role[i] == 2 and clock < ai_role_until[i] and ai_energy_j[i] > 250.0:
			pass
		elif kind == 3 and old_role == 2:
			ai_role[i] = 3
			ai_role_until[i] = clock + 15.0
		elif old_role == 3 and clock < ai_role_until[i]:
			pass
		elif kind == 1:
			ai_role[i] = 1 # TT maintains fixed pacing, tactical marker only.
		elif chase and (i + lap_num) % 3 != 0:
			# Rotate which riders contribute; avoid everybody attacking together.
			ai_role[i] = 1 if int(clock / AI_LEAD_TURN_S + i) % 3 == 0 else 0
		else:
			ai_role[i] = 1 if (i == first_ai and int(clock / AI_LEAD_TURN_S) % 2 == 0) else 0
		var preferred: float = LANES[0]
		if ai_role[i] == 0 and nearest >= 0 and gap < 13.0:
			preferred = lane_offsets[nearest]
		elif ai_role[i] == 1 and nearest >= 0 and gap < 7.0:
			preferred = clampf(lane_offsets[nearest] + 1.20, LANES[0], LANES[LANES.size() - 1])
		elif ai_role[i] == 2:
			preferred = LANES[0]
		var sprinting: bool = (kind == 2 and remaining < 75.0) or ai_role[i] == 2
		if nearest >= 0 and gap < 5.5 and (speeds[i] > speeds[nearest] - 0.5 or sprinting):
			preferred = clampf(lane_offsets[nearest] + (1.20 if lane_offsets[nearest] < LANES[LANES.size() - 1] - 0.3 else -1.20), LANES[0], LANES[LANES.size() - 1])
		if ai_stall_time[i] > 1.3:
			preferred = LANES[0]
		ai_lane_targets[i] = preferred

# Sprinter pacing: a one-lap sprint and a ten-lap race cannot share the same
# endlessly sustainable 365 W baseline. The short finish kick still draws from
# the existing finite anaerobic reserve. Percentages are applied once at output.
func _sprinter_cruise_power() -> float:
	var distance_fraction: float = clampf((_race_length() - LAP) / (10.0 * LAP - LAP), 0.0, 1.0)
	# Power at 80% AI: 365 W over 250 m, tapering to 245 W over 2.5 km.
	# These are gameplay tuning values, not a measured sprinter power curve.
	return lerpf(365.0, 245.0, pow(distance_fraction, 0.6))

func _ai_choose_power(i: int, dt: float) -> float:
	var remaining: float = _race_length() - distances[i]
	var kind: int = _profile(i)
	var sustainable: float = (_sprinter_cruise_power() if kind == 2 else AI_SUSTAIN_W[kind]) * _form(i)
	var desired: float = sustainable
	if kind == 1:
		ai_power_w[i] = tt_constant_power_w * _form(i)
		tt_effort_remaining = clampf(1.0 - distances[i] / _race_length(), 0.0, 1.0)
		return ai_power_w[i]
	elif kind == 2:
		if remaining < 65.0:
			desired = 860.0 * _form(i)
		elif ai_role[i] == 1:
			desired = sustainable + 95.0 * _form(i)
		else:
			desired = sustainable * (0.84 if draft_strengths[i] > 0.30 else 1.0)
	else:
		# Attacker conserves energy between attacks, not a permanent 100 W fade.
		var long_race_base: float = _sprinter_cruise_power() * 0.97 * _form(i)
		sustainable = long_race_base
		if ai_role[i] == 2:
			desired = 610.0 * _form(i)
		elif ai_role[i] == 3:
			desired = sustainable * 0.80
		elif ai_role[i] == 1:
			desired = sustainable + 75.0 * _form(i)
		else:
			desired = sustainable * (0.87 if draft_strengths[i] > 0.3 else 1.0)
	var available: float = ai_energy_j[i]
	var excess: float = maxf(0.0, desired - sustainable)
	if excess > 0.0 and dt > 0.0:
		var possible_excess: float = minf(excess, available / dt)
		desired = sustainable + possible_excess
		ai_energy_j[i] = maxf(0.0, available - possible_excess * dt)
	elif desired < sustainable:
		ai_energy_j[i] = minf(AI_CAPACITY_J[kind] * _form(i), available + (sustainable - desired) * 0.35 * dt)
	ai_power_w[i] = minf(desired, AI_PEAK_W[kind] * _form(i))
	if ai_role[i] == 1:
		ai_lead_seconds[i] += dt
	return ai_power_w[i] * (ai_difficulty / 80.0)

## Keirin in de vrije fase deelt de duw- en botslogica van de afvalling, maar loopt op de racetijd.
func _push_clock() -> float:
	return clock if race_mode == 3 else elimination_simulation_time()

## Banen, duwen en zijdelingse beperking van de vrije keirin-fase. Geeft de nieuwe banen terug.
func keirin_free_lanes(dt: float, previous_lanes: Array[float]) -> Array[float]:
	if _elimination_steering_left > 0.0:
		_elimination_steering_left -= dt
		if _elimination_steering_left <= 0.000001:
			_hold_elimination_player_lane(elimination_push.endpoint(0, lane_offsets[0]))
	var metrics: Array[float] = []
	for i in range(rider_count): metrics.append(_path_metric(distances[i], previous_lanes[i]))
	if elimination_outward_pressed or not _ai_push_targets().is_empty():
		_elimination_try_pushes(dt, metrics)
	var human: bool = not x_ai.all_ai
	for i in range(rider_count):
		if finish_times[i] >= 0.0: continue
		var target: float = _elimination_player_target() if i == 0 and human else x_ai.lane_targets[i]
		lane_offsets[i] = move_toward(previous_lanes[i], target, LANE_CHANGE_MPS * dt)
	if not elimination_push.ends.is_empty():
		elimination_push.glide(previous_lanes, lane_offsets, finish_times, LANE_CHANGE_MPS * dt)
	lane_offsets = _constrain_elimination_lanes(previous_lanes, metrics, dt)
	if _elimination_steering_left > 0.0 and is_equal_approx(lane_offsets[0], _elimination_player_target()):
		_elimination_steering_left = 0.0
		elimination_outward_pressed = false
	if not elimination_push.ends.is_empty():
		elimination_push.advance(LANE_CHANGE_MPS * dt, clock + dt)
	return lane_offsets

func _ai_push_targets() -> Dictionary:
	var targets: Variant = x_ai.get("push_targets")
	return targets if targets is Dictionary else {}

func _elimination_player_target() -> float:
	return LANES[player_lane] + elimination_player_offset

func _hold_elimination_player_lane(lane: float) -> void:
	player_lane = clampi(roundi((lane - LANES[0]) / EliminationMotion.LANE_SPACING), 0, LANES.size() - 1)
	elimination_player_offset = lane - LANES[player_lane]
	elimination_outward_pressed = false
	_elimination_steering_left = 0.0

func _elimination_try_pushes(dt: float, metrics: Array[float]) -> void:
	if start_state != "RACING":
		return
	var now := clock - dt if race_mode == 2 else clock
	var sprint_distance: float = elimination_rules.next_line_m - distances.max() + REAR_TRAILING_EDGE_M if race_mode == 2 else 0.0
	if elimination_outward_pressed:
		var target := _elimination_player_target()
		var previous_attempts := elimination_push.attempts.size()
		_elimination_try_push(0, target, now, metrics, sprint_distance)
		if elimination_push.attempts.size() != previous_attempts or finish_times[0] >= 0.0 or target - lane_offsets[0] <= EliminationPush.EPSILON:
			elimination_outward_pressed = false
	var ai_targets := _ai_push_targets()
	for rider in ai_targets:
		_elimination_try_push(rider, ai_targets[rider], now, metrics, sprint_distance)
	ai_targets.clear()

func _elimination_try_push(rider: int, target: float, now: float, metrics: Array[float], sprint_distance: float) -> void:
	if not elimination_push.try_start(rider, target, LANES[-1], now, LANE_CHANGE_MPS,
			lane_offsets, distances, speeds, metrics, finish_times, sprint_distance):
		return
	for moved in elimination_push.ends:
		var destination: float = elimination_push.ends[moved]
		if moved == 0:
			if moved != rider:
				_hold_elimination_player_lane(destination)
		else:
			x_ai.lane_targets[moved] = destination
		if not results_completion.active and moved < bikes.size():
			var visual: Node = bikes[moved].get_child(0)
			# The track runs counter-clockwise. The outside is the rider's right.
			if elimination_push.givers.has(moved):
				visual.shoulder_push("R")
			else:
				visual.receive_shoulder_push("L")

func _set_elimination_push_animations_paused(paused: bool) -> void:
	if race_mode != 2:
		return
	for bike in bikes:
		bike.get_child(0).set_shoulder_push_paused(paused)

func _move_lanes(dt: float) -> Array[float]:
	if race_mode in [4, 7]:
		return _pursuit_move_lanes(dt)
	var heights: Array[float] = []; heights.resize(rider_count); heights.fill(0.0)
	var previous_lanes: Array[float] = []
	if race_mode == SPRINT_MODE: previous_lanes.assign(lane_offsets)
	var metrics: Array[float] = []
	if race_mode == 2:
		if _elimination_steering_left > 0.0:
			_elimination_steering_left -= dt
			if _elimination_steering_left <= 0.000001:
				_hold_elimination_player_lane(elimination_push.endpoint(0, lane_offsets[0]))
		previous_lanes = lane_offsets.duplicate()
		for i in range(rider_count):
			metrics.append(_path_metric(distances[i], previous_lanes[i]))
		if elimination_outward_pressed or not x_ai.push_targets.is_empty():
			_elimination_try_pushes(dt, metrics)
	if race_mode not in [0, 1, 2, SPRINT_MODE]:
		_ai_decide_lanes(dt)
	for i in range(rider_count):
		var previous_lane := lane_offsets[i]
		var target: float = LANES[player_lane] if i == 0 else (x_ai.lane_targets[i] if race_mode in [0, 1, 2, 8, SPRINT_MODE] and x_ai.initialized else ai_lane_targets[i])
		if sprint_first_ai != null and race_mode == SPRINT_MODE and i == 0:
			target = sprint_first_ai.lane_targets[1]
		if race_mode == 2 and i == 0:
			target = _elimination_player_target()
		lane_offsets[i] = move_toward(previous_lane, target, LANE_CHANGE_MPS * dt)
		if race_mode != 2:
			heights[i] = _at(distances[i], lane_offsets[i]).y - _at(distances[i], previous_lane).y
	if race_mode == SPRINT_MODE:
		var reference_speeds: Array[float] = []
		for i in range(rider_count): reference_speeds.append(speeds[i] / _path_metric(distances[i], previous_lanes[i]))
		lane_offsets = SprintMotion.constrain_lanes(distances, reference_speeds, previous_lanes, lane_offsets, finish_times, dt, LAP)
		for i in range(rider_count): heights[i] = _at(distances[i], lane_offsets[i]).y - _at(distances[i], previous_lanes[i]).y
	if race_mode == 2:
		if not elimination_push.ends.is_empty():
			elimination_push.glide(previous_lanes, lane_offsets, finish_times, LANE_CHANGE_MPS * dt)
		lane_offsets = _constrain_elimination_lanes(previous_lanes, metrics, dt)
		if _elimination_steering_left > 0.0 and is_equal_approx(lane_offsets[0], _elimination_player_target()):
			_elimination_steering_left = 0.0
			elimination_outward_pressed = false
		for i in range(rider_count):
			if lane_offsets[i] != previous_lanes[i]:
				heights[i] = _at(distances[i], lane_offsets[i]).y - _at(distances[i], previous_lanes[i]).y
		if elimination_push.ends.has(0):
			_elimination_trainer_lateral_rise += heights[0]
	return heights

## Een afgevallen renner die nog op de baan uitbolt, blijft een obstakel: niemand stuurt op hem in.
func _constrain_elimination_lanes(previous_lanes: Array[float], metrics: Array[float], dt: float) -> Array[float]:
	var places := distances
	var velocities := speeds
	var done := finish_times
	var wanted := lane_offsets
	var rolling: Array[int] = []
	for out in elimination_exit:
		if int(elimination_exit[out]["stage"]) == 0 and lane_offsets[out] > EXIT_SAFETY_LANE + 0.02: rolling.append(out)
	if not rolling.is_empty():
		places = distances.duplicate(); velocities = speeds.duplicate(); done = finish_times.duplicate(); wanted = lane_offsets.duplicate()
		for out in rolling:
			places[out] = coast_distances[out]; velocities[out] = coast_speeds[out]; done[out] = -1.0; wanted[out] = previous_lanes[out]
			metrics[out] = _path_metric(coast_distances[out], previous_lanes[out])
	var result := EliminationMotion.constrain_lanes(places, velocities, previous_lanes, wanted, done, metrics, dt, elimination_push.ends,
		elimination_push.remaining_m / LANE_CHANGE_MPS, LAP)
	for out in rolling: result[out] = previous_lanes[out]
	return result

func _race_length() -> float:
	return FLYING_200_M if race_mode == FLYING_200_MODE else float(race_laps) * LAP

func _all_riders_finished() -> bool:
	for end_time in finish_times:
		if end_time < 0.0:
			return false
	return true

func _register_lap_crossings(rider: int, previous: float, step: float, dt: float) -> void:
	if step <= 0.0:
		return
	var next_lap: int = lap_times[rider].size() + 1
	while next_lap <= race_laps and float(next_lap) * LAP <= previous + step + 0.0001:
		var line_distance: float = float(next_lap) * LAP
		var fraction: float = clampf((line_distance - previous) / step, 0.0, 1.0)
		var crossing_time: float = clock - dt + dt * fraction
		var lap_duration: float = crossing_time - last_lap_crossing[rider]
		lap_times[rider].append(lap_duration)
		last_lap_crossing[rider] = crossing_time
		if rider == 0:
			lap_notice = String(TranslationServer.translate("RACE_YOUR_LAP_D_2F_S")) % [next_lap, lap_duration]
			lap_notice_until = clock + 6.0
		next_lap += 1

func _race_better(a: int, b: int) -> bool:
	if race_mode == 8:
		return tempo_rules.better(a, b, distances)
	if race_mode == 1:
		return points_rules.better(a, b, distances)
	if race_mode == 5:
		return team_race.better(a / team_size, b / team_size) if a / team_size != b / team_size else distances[a] > distances[b]
	if race_mode == 0:
		return scratch_rules.better(a, b, finish_times, distances)
	if race_mode == 2:
		var a_out: int = elimination_rules.eliminated.find(a)
		var b_out: int = elimination_rules.eliminated.find(b)
		if a_out >= 0 and b_out >= 0: return a_out > b_out
		if a_out >= 0: return false
		if b_out >= 0: return true
		if finish_times[a] >= 0.0 and finish_times[b] >= 0.0: return finish_times[a] < finish_times[b]
		if finish_times[a] >= 0.0: return true
		if finish_times[b] >= 0.0: return false
		return distances[a] > distances[b]
	if finish_times[a] >= 0.0 and finish_times[b] >= 0.0:
		return finish_times[a] < finish_times[b]
	if finish_times[a] >= 0.0:
		return true
	if finish_times[b] >= 0.0:
		return false
	return distances[a] > distances[b]

func _winner_index() -> int:
	if race_mode == 2 and elimination_rules.remaining_count() > 2: return -1
	var best := -1
	for i in range(finish_times.size()):
		if finish_times[i] >= 0.0 and (race_mode != 2 or not elimination_rules.eliminated.has(i)) and (best < 0 or _race_better(i, best)):
			best = i
	return best

func _elimination_player_effort() -> float:
	if (race_mode != 2 and not (race_mode == 3 and keirin.phase == "FREE")) or start_state != "RACING" or not running or finished or finish_times[0] >= 0.0:
		return 0.0
	return elimination_push.seconds_left(0, _push_clock())

func _update_trainer_control() -> void:
	if race_mode == 2 and DisplayServer.get_name() == "headless" and not trainer_virtual:
		return
	if trainer_pause_resume:
		trainer_control.tick(false, 0.0, 1.0, _now_s())
		if trainer_control.phase == "RELEASING": return
		if trainer_control.error.is_empty(): trainer_control.arm(false)
		trainer_pause_resume = false
	# Between two heats the trainer stays on, so you can pick your gear before the start.
	var racing: bool = trainer_seen and ((running and not finished and _riding()) or sprint_controller.at_start(self))
	var live: bool = connected and trainer_ready
	# Ignore very brief invalid samples only for an already active, owned session.
	# The bridge retains its independent three-second safety watchdog.
	var transient_gap: bool = racing and not live and trainer_control.owned and trainer_control.armed and last_telemetry >= 0.0 and _now_s() - last_telemetry <= TrainerSignal.CONTROL_HOLD_SECONDS
	var active: bool = racing and (live or transient_gap)
	# Loss of the whole UDP stream releases our load. Remember only that
	# release, so fresh telemetry can resume this race through the normal probe.
	# Invalid trainer samples, command errors and another controller never re-arm.
	if racing and not active and last_bridge_telemetry < 0.0 and trainer_control.owned and trainer_control.armed:
		trainer_telemetry_resume = true
	if trainer_telemetry_resume:
		if not racing or not trainer_control.error.is_empty() or (last_bridge_telemetry >= 0.0 and not live):
			trainer_telemetry_resume = false
		elif live and trainer_control.phase != "RELEASING" and trainer_control.may_resume and trainer_control.state.get("mode") == "RELEASED" and trainer_control.state.get("release_confirmed", false) and not trainer_control.state.get("udp_owned", false):
			trainer_control.arm(false)
			trainer_telemetry_resume = false
	# Existing ERG sessions are preserved by the client's initial status check.
	var use_erg: bool = active and race_mode == 5 and team_resistance_mode == "ERG" and team_race.ours.has_player_pull and not team_race.ours.player_is_out() and team_race.ours.player_rank() > 0 and team_race.ours.phase == ""
	var erg_target: int = clampi(roundi(team_race.ours.target_watts()), 1, 1300) if use_erg else 0
	var effort := _elimination_player_effort() if active and live and not race_paused else 0.0
	var push_grade := 0.0
	if effort > 0.0 and is_finite(player_weight_kg) and player_weight_kg > 0.0:
		push_grade = TrainerControl.push_grade_for(EliminationPush.POWER_W,
			player_weight_kg + TrainerControl.TRAINER_BIKE_MASS_KG, trainer_speed_kmh / 3.6)
	trainer_control.tick(active, trainer_road_grade, 1.0 - _draft_drag_reduction(0), _now_s(), erg_target, push_grade, effort)

func _update_race(dt: float) -> void:
	var previous: Vector3 = _at(_rider_distance(0, distances[0]), lane_offsets[0])
	if race_mode == 2:
		_elimination_trainer_lateral_rise = 0.0
		if not _elimination_clock_ready:
			_elimination_epoch = clock - dt; _elimination_ticks = 0; _elimination_accumulator = 0.0; _elimination_clock_ready = true
		var frame_clock: float = clock
		_elimination_accumulator += dt
		while _elimination_accumulator + 0.00000001 >= ELIMINATION_PHYSICS_STEP:
			_elimination_ticks += 1
			clock = _elimination_epoch + _elimination_ticks * ELIMINATION_PHYSICS_STEP
			_advance_race(ELIMINATION_PHYSICS_STEP)
			_elimination_accumulator -= ELIMINATION_PHYSICS_STEP
			if _all_riders_finished(): _elimination_accumulator = 0.0; break
		clock = frame_clock
	else:
		_advance_race(dt)
	var current: Vector3 = _at(_rider_distance(0, distances[0]), lane_offsets[0])
	# Keep the road grade tied to the track during a forced lateral glide.
	# Only an active player's timed surcharge should change trainer effort.
	if race_mode == 2:
		current.y -= _elimination_trainer_lateral_rise
	var grade: float = TrainerControl.route_grade(previous, current)
	trainer_road_grade = trainer_grade_filter.step(grade, maxf(dt, 0.0))
	if finished and sprint_event.is_empty() and not ride_result_final and _all_riders_finished(): _archive_completed_ride()
	_record_omnium_highlights()
	omnium_race.sample(self)

func _record_omnium_highlights() -> void:
	if not omnium_race.enabled() or omnium_race.committed or start_state != "RACING": return
	var attempt_id := String(omnium_race.attempt.get("id", ""))
	if attempt_id != omnium_highlight_attempt:
		omnium_highlight_attempt = attempt_id
		omnium_highlights.begin("%s_%s" % [omnium_race.context.id, omnium_race.discipline()], omnium_race.discipline(), rider_count)
	omnium_highlights.update(self)

func _elimination_metric_for(i: int, lane: float) -> float:
	if lane == lane_offsets[i] and i < _elimination_motion_metrics.size(): return _elimination_motion_metrics[i]
	return _path_metric(distances[i], lane)

func _elimination_predict_speed(i: int, power: float, dt: float) -> float:
	var initial: float = baseline_speed if i == 0 else speeds[i]
	var speed: float = _next_speed(initial, power, dt, _elimination_motion_drafts[i])
	var metric: float = _elimination_motion_metrics[i]
	var step: float = speed * dt / metric
	var slope: float = _at(distances[i] + step, lane_offsets[i]).y - _at(distances[i], lane_offsets[i]).y
	return _banked_speed(speed, slope, _elimination_motion_heights[i], absf(lane_offsets[i] - _elimination_motion_previous_lanes[i]), dt, power)

func elimination_simulation_time() -> float:
	return _elimination_epoch + _elimination_ticks * ELIMINATION_PHYSICS_STEP

func _integrate_rider_speed(i: int, power: float, dt: float, draft: float, lateral_height: float, prior_lane: float, boost_active: bool) -> float:
	var previous: float = distances[i]
	var metric: float
	metric = _path_metric(previous, lane_offsets[i])
	if i == 0 and sprint_first_ai == null:
		# A parallel non-boosted simulation: this is the speed the player
		# would have had if the arcade boost had never been activated.
		baseline_speed = _next_speed(baseline_speed, power, dt, draft)
		if boost_active:
			boosted_speed = _next_speed(boosted_speed, BOOST_POWER_W, dt, draft)
			speeds[i] = maxf(baseline_speed, boosted_speed)
		elif recovery_left > 0.0:
			# Remove ONLY the arcade speed excess, not the real pedalling speed.
			recovery_left = maxf(0.0, recovery_left - dt)
			var share: float = recovery_left / BOOST_RECOVERY_SECONDS
			speeds[i] = baseline_speed + recovery_excess * share
		else:
			speeds[i] = baseline_speed
	else:
		speeds[i] = _next_speed(speeds[i], power, dt, draft)
	# The surface rises/falls along bends as well as across the lanes.
	# Compute gravity with an initial path estimate, then actual distance.
	var first_step: float = speeds[i] * dt / metric
	var slope_dh: float = _at(previous + first_step, lane_offsets[i]).y - _at(previous, lane_offsets[i]).y
	var lateral_travel: float = absf(lane_offsets[i] - prior_lane)
	speeds[i] = _banked_speed(speeds[i], slope_dh, lateral_height, lateral_travel, dt, power)
	if i == 0 and sprint_first_ai == null:
		baseline_speed = _banked_speed(baseline_speed, slope_dh, lateral_height, lateral_travel, dt, power)
		if boost_active:
			boosted_speed = _banked_speed(boosted_speed, slope_dh, lateral_height, lateral_travel, dt, BOOST_POWER_W)
	if race_mode == SPRINT_MODE:
		if i == 1: speeds[i] = maxf(0.0, speeds[i] - x_ai.braking_accel * dt)
		elif sprint_first_ai != null: speeds[i] = maxf(0.0, speeds[i] - sprint_first_ai.braking_accel * dt)
	return metric

func _advance_race(dt: float) -> void:
	_completion_geometry.clear()
	if race_mode == 3:
		keirin.advance(self, dt)
		return
	if race_mode == 5:
		team_race.step(self, dt)
		return
	if race_mode in [4, 7, FLYING_LAP_MODE, FLYING_200_MODE]:
		_update_pursuit(dt)
		return
	if trainer_seen:
		boost_left = 0.0
		recovery_left = 0.0
	var boost_active: bool = sprint_first_ai == null and race_mode not in [1, 2] and not trainer_seen and boost_left > 0.0
	var previous_distances: Array[float] = distances.duplicate()
	var prior_lanes: Array[float] = lane_offsets.duplicate()
	var lateral_height_changes: Array[float] = _move_lanes(dt)
	_update_drafting(dt)
	var effective_drafts: Array[float] = []
	for rider in range(rider_count):
		effective_drafts.append(_effective_draft_strength(rider))
	var new_lap_event: int = (tempo_rules.events.size() if race_mode == 8 else points_rules.events.size()) if race_mode in [1, 8] else scratch_rules.events.size()
	var player_actual_power: float = (_pc_power(dt) if finish_times[0] < 0.0 else 0.0) if race_mode == 2 else 0.0
	var x_powers: Array[float] = []
	if race_mode in [0, 1, 2, 8, SPRINT_MODE]:
		x_ai.human_power_w = player_actual_power if race_mode == 2 else watts
		if race_mode == 2:
			x_ai.elimination_interval_m = elimination_rules.interval_m
			x_ai.elimination_line_m = elimination_rules.next_line_m
			x_ai.final_line_m = _race_length()
			x_ai.rear_reference_offset = REAR_TRAILING_EDGE_M
			_elimination_motion_metrics.clear()
			for i in range(rider_count): _elimination_motion_metrics.append(_path_metric(distances[i], lane_offsets[i]))
			_elimination_motion_drafts = effective_drafts
			_elimination_motion_heights = lateral_height_changes
			_elimination_motion_previous_lanes = prior_lanes
			x_ai.position_metrics = _elimination_motion_metrics
			x_ai.metric_predictor = Callable(self, "_elimination_metric_for")
			x_ai.speed_predictor = Callable(self, "_elimination_predict_speed")
			x_ai.lane_targets[0] = elimination_push.endpoint(0, _elimination_player_target())
		var tactical_positions: Array[float] = _race_positions() if race_mode in [1, 8] else distances
		if omnium_race.enabled(): omnium_race.tactics.update(self)
		x_powers = x_ai.step(dt, clock, tactical_positions, speeds, lane_offsets, effective_drafts, finish_times, rider_profiles, race_laps, ai_difficulty, _lap_credits())
	if sprint_first_ai != null and race_mode == SPRINT_MODE:
		var positions: Array[float] = [distances[1], distances[0]]
		var velocity: Array[float] = [speeds[1], speeds[0]]
		var lanes: Array[float] = [lane_offsets[1], lane_offsets[0]]
		var drafts: Array[float] = [effective_drafts[1], effective_drafts[0]]
		var finishes: Array[float] = [finish_times[1], finish_times[0]]
		var profiles: Array[int] = [rider_profiles[1], rider_profiles[0]]
		player_actual_power = sprint_first_ai.step(dt, clock, positions, velocity, lanes, drafts, finishes, profiles, race_laps, ai_difficulty, [0, 0])[1]
		ai_power_w[0] = player_actual_power
		ai_energy_j[0] = sprint_first_ai.wprime[1]
	elif race_mode != 2:
		player_actual_power = _pc_power(dt)
	elif not elimination_push.ends.is_empty():
		elimination_push.advance(LANE_CHANGE_MPS * dt, clock)
	var sprint_steps: Array[float] = []
	if race_mode == SPRINT_MODE:
		sprint_steps.assign([0.0, 0.0])
		for i in range(rider_count):
			if finish_times[i] >= 0.0: continue
			var power: float = player_actual_power if i == 0 else x_powers[i]
			var metric := _integrate_rider_speed(i, power, dt, effective_drafts[i], lateral_height_changes[i], prior_lanes[i], boost_active)
			sprint_steps[i] = speeds[i] * dt / metric
		var accepted := SprintMotion.constrain_steps(previous_distances, prior_lanes, lane_offsets, sprint_steps, finish_times, LAP)
		for i in range(rider_count):
			if sprint_steps[i] > 0.0: speeds[i] *= accepted[i] / sprint_steps[i]
			if i == 0:
				baseline_speed = minf(baseline_speed, speeds[i])
				boosted_speed = minf(boosted_speed, speeds[i])
		sprint_steps = accepted
	var new_finisher := false
	for i in range(rider_count):
		if finish_times[i] >= 0.0:
			continue
		var power: float = player_actual_power if i == 0 else (x_powers[i] if race_mode in [0, 1, 2, 8, SPRINT_MODE] else _ai_choose_power(i, dt))
		if race_mode in [0, 1, 2, 8, SPRINT_MODE] and i > 0:
			ai_power_w[i] = power
			ai_energy_j[i] = x_ai.wprime[i]
			ai_role[i] = x_ai.modes[i]
		var previous := distances[i]
		var metric: float
		if race_mode == 2 and x_ai.motion_ready:
			metric = _elimination_motion_metrics[i]
			speeds[i] = x_ai.planned_speeds[i]
			if i == 0:
				baseline_speed = speeds[i]
		elif race_mode == SPRINT_MODE:
			metric = _path_metric(previous, lane_offsets[i])
		else:
			metric = _integrate_rider_speed(i, power, dt, effective_drafts[i], lateral_height_changes[i], prior_lanes[i], boost_active)
		if i != 0:
			ai_stall_time[i] = ai_stall_time[i] + dt if speeds[i] < 0.6 and power >= 80.0 else 0.0
		var actual_step: float = sprint_steps[i] if race_mode == SPRINT_MODE else speeds[i] * dt / metric
		if race_mode != 2:
			_register_lap_crossings(i, previous, actual_step, dt)
		distances[i] = previous + actual_step if race_mode in [0, 1, 8] else minf(_race_length(), previous + actual_step)
		if _profile(i) == 1:
			tt_effort_remaining = clampf(1.0 - distances[i] / _race_length(), 0.0, 1.0)
		if i == 0 and not trainer_seen and sprint_first_ai == null:
			_capture_demo_fit_sample()
		if i == 0 and sprint_first_ai == null:
			player_power_integral += power * dt
			player_peak_watts = maxf(player_peak_watts, power)
			player_speed_peak_kmh = maxf(player_speed_peak_kmh, speeds[i] * 3.6)
			if player_samples.is_empty() or absf(player_samples[-1].x - distances[i]) >= 2.5 or distances[i] >= _race_length():
				player_samples.append(Vector2(distances[i], power))
		if race_mode not in [0, 1, 2, 8] and distances[i] >= _race_length():
			new_finisher = true
			if i == 1:
				tt_effort_remaining = 0.0
			var fraction: float = (_race_length() - previous) / maxf(actual_step, 0.0001)
			finish_times[i] = clock - dt + dt * fraction
			coast_distances[i] = _race_length()
			coast_speeds[i] = speeds[i]
	if race_mode == 2:
		for i in range(rider_count):
			if finish_times[i] >= 0.0: continue
			var travelled: float = maxf(0.0, distances[i] - previous_distances[i])
			_register_lap_crossings(i, previous_distances[i], travelled, dt)
			if distances[i] >= _race_length() and elimination_rules.remaining_count() <= 2:
				var fraction: float = clampf((_race_length() - previous_distances[i]) / maxf(travelled, 0.00001), 0.0, 1.0)
				finish_times[i] = clock - dt + fraction * dt
				coast_distances[i] = _race_length()
				coast_speeds[i] = speeds[i]
				new_finisher = true
		_update_elimination_jury(dt)
	if race_mode in [0, 1, 8]:
		var old_finishes: Array[float] = finish_times.duplicate()
		if race_mode == 0:
			scratch_rules.advance(previous_distances, distances, clock, dt, finish_times, race_laps)
		else:
			(tempo_rules if race_mode == 8 else points_rules).advance(previous_distances, distances, clock, dt, finish_times)
		peloton_info = peloton_state.sample(distances, _lap_credits(), finish_times)
		for message in (points_notifications.collect(tempo_rules if race_mode == 8 else points_rules, float(peloton_info.get("center", _race_positions().max())), race_mode == 8) if race_mode in [1, 8] else []):
			if race_overlay != null: race_overlay.popup.enqueue(message)
		for i in range(rider_count):
			if old_finishes[i] < 0.0 and finish_times[i] >= 0.0:
				new_finisher = true
				var fraction: float = clampf((finish_times[i] - clock + dt) / dt, 0.0, 1.0)
				distances[i] = lerpf(previous_distances[i], distances[i], fraction)
				coast_distances[i] = distances[i]
				coast_speeds[i] = speeds[i]
	if race_mode in [0, 1, 8]:
		var lap_events: Array = (tempo_rules.events if race_mode == 8 else points_rules.events) if race_mode in [1, 8] else scratch_rules.events
		for index in range(new_lap_event, lap_events.size()):
			if race_mode in [1, 8]: continue # Scored races use filtered popup queue.
			var event: Dictionary = lap_events[index]
			var change: int = int(event.get("delta", 1 if event.get("kind", "") == "gain" else -1))
			if int(event.rider) == 0:
				var message: String = String(TranslationServer.translate("RACE_LAP_GAINED_20_POINTS_BACK_IN_THE_PELOTON")) if change > 0 else String(TranslationServer.translate("RACE_LAP_LOST_20_POINTS"))
				if race_mode == 0: message = String(TranslationServer.translate("MAIN_LAP_GAINED_83")) if change > 0 else String(TranslationServer.translate("MAIN_LAP_LOST_84"))
				_announce_race_event(message)
			else:
				var detail: String = String(TranslationServer.translate("MAIN_LAP_GAINED")) if change > 0 else String(TranslationServer.translate("MAIN_LAP_LOST"))
				if race_mode in [1, 8]: detail += " (+20 pt)" if change > 0 else " (−20 pt)"
				_announce_race_event("%s · %s" % [_rider_name(int(event.rider)), detail], false)
		peloton_info = peloton_state.sample(distances, _lap_credits(), finish_times)
	# Capture while the winner is crossing, rather than after the LAST rider
	# finishes. A subsequently finishing lap winner replaces the earlier photo.
	if new_finisher and race_mode != 2 and sprint_event.is_empty():
		var provisional_winner: int = _winner_index()
		if provisional_winner >= 0 and provisional_winner != finish_photo_rider:
			_take_finish_photo(provisional_winner)
	if boost_active:
		boost_left = maxf(0.0, boost_left - dt)
		if boost_left <= 0.0:
			recovery_excess = maxf(0.0, boosted_speed - baseline_speed)
			recovery_left = BOOST_RECOVERY_SECONDS
	if finish_times[0] >= 0.0 and not finished:
		if race_mode != 2 and sprint_event.is_empty(): _register_performance()
		finished = true
		finish_elapsed = 0.0
		running = false
		_save_recording("finish")

# ONE coordinate transform for both geometry and banking/lean lookup.
# Race distance zero is the painted finish on the final straight.
# Keep a 2 m margin before the geometric transition starts when travelling CCW.
func _track_s(distance: float) -> float:
	return fposmod(FINISH_REFERENCE_S - distance, LAP)

func _at(distance: float, offset: float) -> Vector3:
	# Exact memoization within one CPU physics step; no geometry approximation.
	if not results_completion.active or race_mode != 2: return _at_uncached(distance, offset)
	if _completion_geometry.has(distance) and _completion_geometry[distance].has(offset): return _completion_geometry[distance][offset]
	var point := _at_uncached(distance, offset)
	if not _completion_geometry.has(distance): _completion_geometry[distance] = {}
	_completion_geometry[distance][offset] = point
	return point

func _at_uncached(distance: float, offset: float) -> Vector3:
	var s: float = _track_s(distance)
	var base: Vector2 = track_geometry.position(s)
	var angle: float = track_geometry.heading(s)
	var bank: float = _bank_angle(s)
	var apron: float = minf(offset, TRACK_EDGE)
	var wood: float = clampf(offset - TRACK_EDGE, 0.0, TRACK_OUTER_EDGE - TRACK_EDGE)
	# Beyond the wood, arena/boarding offsets remain horizontal metres.
	var outside: float = maxf(0.0, offset - TRACK_OUTER_EDGE)
	var lateral: float = apron + wood * cos(bank) + outside
	var height: float = 0.015 + apron * tan(deg_to_rad(BLUE_APRON_BANK_DEG)) + wood * sin(bank) + outside * tan(bank)
	return Vector3(base.x + lateral * cos(angle), height, base.y + lateral * sin(angle))

func _direction(s: float, offset: float) -> Vector3:
	return (_at(s + 0.2, offset) - _at(s - 0.2, offset)).normalized()

# Lean follows the actual curvature, including the transition curves.
func _curve_factor(s: float) -> float:
	return track_geometry.bend(_track_s(s))

func _smooth_rider_lean(roll: float, distance: float, speed_mps: float, dt: float) -> float:
	var target := _corner_lean(distance, speed_mps)
	return lerp_angle(roll, target, clampf(dt * (12.0 if target == 0.0 else 5.0), 0.0, 1.0))

## Hoogte van het model boven het wegdek. De banden zijn het laagste punt; pedalen en stuur blijven ook op de
## steilste bocht vrij. In een bocht staan de wielen op een rechte lijn over een gebogen, hellend vlak, waardoor
## voor- en achterwiel iets hoger moeten staan dan het midden. Alleen dat verschil wordt toegevoegd, zodat de
## banden overal de piste raken (gemeten op Roubaix, Vélodrome en Gent: 1 tot 11 mm speling).
func _rider_lift_on_track(distance: float, lateral: float) -> float:
	var s := _track_s(distance)
	var bank_here: float = deg_to_rad(BLUE_APRON_BANK_DEG) if lateral < TRACK_EDGE else _bank_angle(s)
	var bend_per_m := absf(angle_difference(track_geometry.heading(_track_s(distance - 1.0)), track_geometry.heading(_track_s(distance + 1.0)))) * 0.5
	return 0.004 + WHEEL_REACH_M2 * bend_per_m * tan(bank_here)

static func _rider_model_lift(roll: float) -> float:
	# Leave room for the inboard tyre on banked track.
	return 0.085 + 0.18 * absf(sin(roll))

func _corner_lean(distance: float, speed_mps: float) -> float:
	var curve: float = _curve_factor(distance)
	if curve <= 0.0:
		return 0.0
	var speed_factor: float = clampf((speed_mps * 3.6 - LEAN_MIN_SPEED_KMH) / (LEAN_FULL_SPEED_KMH - LEAN_MIN_SPEED_KMH), 0.0, 1.0)
	var eased: float = speed_factor * speed_factor * (3.0 - 2.0 * speed_factor)
	# All riders travel counter-clockwise. Both bends turn left.
	# Rider local +Z is forward: observed positive Z roll leans OUTWARD in game.
	# Negative Z roll tips toward the infield on our CCW oval.
	return -deg_to_rad(CORNER_BANK_DEG) * curve * eased


# Only appearance continues after crossing; measured race distances and finish times stay locked.
func _update_coasting(dt: float) -> void:
	for i in range(rider_count):
		if finish_times[i] < 0.0:
			continue
		if race_mode in [2, 3] and elimination_exit.has(i):
			_update_eliminated_exit(i, dt)
			continue
		if coast_speeds[i] <= 0.0: continue
		# In het beeld van de finish zelf telt enkel de tijd na het overschrijden van de meet, zonder sprongetje.
		var step := dt
		if coast_distances[i] == _race_length(): step = clampf(clock - finish_times[i], 0.001, dt)
		var old_speed: float = coast_speeds[i]
		coast_speeds[i] = maxf(0.0, old_speed - COAST_BRAKE_MPS2 * step)
		coast_distances[i] += (old_speed + coast_speeds[i]) * 0.5 * step / _path_metric(_rider_distance(i, coast_distances[i]), lane_offsets[i])

func _place_results_camera() -> void:
	if camera == null: return
	var podium := find_child("Podium", true, false) as Node3D
	if podium == null:
		_place_finish_camera()
		return
	results_podium.update(self,podium)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 62.0
	# Keep the actual podium to the right of the ivory results sheet.
	camera.global_position = podium.to_global(Vector3(-5.3, 3.5, 7.0))
	camera.look_at(podium.to_global(Vector3(-5.3, 1.0, 0)))

func _place_finish_camera() -> void:
	# Fixed on the infield, pointing slightly past the finish line along travel direction.
	var line: Vector3 = _at(_rider_distance(0, _race_length()), FINISH_CAMERA_LANE_M)
	var next_point: Vector3 = _at(_rider_distance(0, _race_length()) + 7.0, FINISH_CAMERA_LANE_M)
	var direction: Vector3 = Vector3(next_point.x - line.x, 0.0, next_point.z - line.z).normalized()
	var inner: Vector3 = _at(_rider_distance(0, _race_length()), 0.3)
	var outward: Vector3 = _at(_rider_distance(0, _race_length()), 7.5)
	var infield: Vector3 = Vector3(inner.x - outward.x, 0.0, inner.z - outward.z).normalized()
	camera.global_position = line + infield * 10.0 - direction * 4.0 + Vector3.UP * 4.3
	camera.fov = 68.0
	camera.look_at(line + direction * 6.0 + Vector3.UP * 1.1)

func _player_won() -> bool:
	if race_mode == 5:
		return team_race.better(0, 1)
	if finish_times[0] < 0.0:
		return false
	for i in range(1, rider_count):
		if finish_times[i] >= 0.0 and _race_better(i, 0):
			return false
	return true

func _present_rider_look_back(visual: Node, rider: int, dt: float = 0.0) -> void:
	if rider == 0 and sprint_first_ai == null:
		# De eigen renner draait ook zijn hoofd wanneer de speler achteruit kijkt.
		var looking: bool = look_back_held and (finish_times.is_empty() or finish_times[0] < 0.0)
		player_look_back_weight = move_toward(player_look_back_weight, 1.0 if looking else 0.0, dt / PLAYER_LOOK_BACK_TURN_S if dt > 0.0 else 1.0)
		# Over de rechterschouder (buitenkant), tenzij de tegenstander in de sprint lager rijdt.
		var side := 1.0
		if race_mode == SPRINT_MODE and lane_offsets.size() > 1: side = x_ai.look_side(lane_offsets[0], lane_offsets[1])
		visual.call("set_look_back", player_look_back_weight, side)
		return
	var sprint_opponent := race_mode == SPRINT_MODE and rider == 1 and finish_times[rider] < 0.0 and _riding()
	visual.call("set_look_back", x_ai.look_back_weight if sprint_opponent else 0.0, x_ai.look_back_side if sprint_opponent else 1.0)

func _update_visuals(dt: float) -> void:
	if race_mode == 3: keirin._present_pilot(self)
	if finish_overlay != null and finish_overlay.visible and race_mode != 3:
		_place_results_camera()
		return
	if setup_panel != null and setup_panel.visible:
		team_race.hide_badges()
	if setup_panel != null and setup_panel.visible:
		# Keep the architectural view underneath the indoor canopy.
		if venue.outdoor:
			camera.position = _at(-54.0, -32.0) + Vector3.UP * 31.0
			camera.look_at(_at(5.0, 2.0))
		else:
			camera.position = Vector3(10, 12, -40) if venue.id == "gent" else Vector3(19, 13, 35)
			camera.look_at(Vector3(-4.5, 1.0, -7) if venue.id == "gent" else Vector3(0, 1.0, 0))
		camera.fov = 68.0
		camera.rotation.z = 0.0
		return
	for i in range(rider_count):
		var lateral: float = lane_offsets[i]
		if race_mode == FLYING_LAP_MODE and flying_lap_with_leadout and start_state == "RUN_UP":
			lateral += flying_lap_leadout.madison.visual_offsets[1]
		var display_distance: float = coast_distances[i] if finish_times[i] >= 0.0 else distances[i]
		var starting_grid: float = float(i / 4) * 2.4 if start_state != "RACING" and not finished and race_mode not in [0, 1, 2, 4, 5] else 0.0
		display_distance = _rider_distance(i, display_distance)
		var position: Vector3 = _at(display_distance - FRONT_WHEEL_TIP_M - starting_grid, lateral)
		var model_lift := _rider_lift_on_track(display_distance - FRONT_WHEEL_TIP_M - starting_grid, lateral)
		if race_mode in [2, 3] and lateral < 0.0: position.y = 0.015
		bikes[i].position = position + Vector3(0.0, model_lift, 0.0)
		var tangent: Vector3 = _direction(display_distance, lateral)
		bikes[i].rotation.y = atan2(tangent.x, tangent.z)
		visual_rolls[i] = _smooth_rider_lean(visual_rolls[i], _rider_distance(i, distances[i]), speeds[i], dt)
		bikes[i].rotation.z = visual_rolls[i]
		pursuit_start.align_rider(self, i, display_distance - FRONT_WHEEL_TIP_M - starting_grid, model_lift)
		if race_mode in [2, 3] and elimination_exit.has(i) and int(elimination_exit[i]["stage"]) >= 1:
			var exit_state: Dictionary = elimination_exit[i]
			bikes[i].position = Vector3(exit_state["position"]) + Vector3.UP * 0.09
			var head: Vector3 = Vector3(exit_state["heading"])
			bikes[i].rotation.y = atan2(head.x, head.z)
			bikes[i].rotation.z = 0.0
		var visual: Node = bikes[i].get_child(0)
		_present_rider_look_back(visual, i, dt)
		var cadence_visual: float = cadence if i == 0 and connected and cadence >= 0.0 and sprint_first_ai == null else clampf(speeds[i] * 6.0, 0.0, 120.0)
		if sprint_event.has("replay_cadence"):
			var saved_cadence := float(sprint_event.replay_cadence)
			cadence_visual = saved_cadence if i == 0 and saved_cadence >= 0.0 else clampf(speeds[i] * 6.0, 0.0, 120.0)
		if race_mode == 5 and i == 0 and team_race.ours.player_is_out() and watts <= 0.0:
			cadence_visual = 0.0
		if finish_times[i] >= 0.0:
			if race_mode == 2: visual.cancel_shoulder_push()
			# Continue the normal cycling loop at progressively lower cadence while coasting.
			# beta.16.16: the race winner sits up and raises both arms.
			visual.call("set_victory", race_mode not in [2, 3] and i == _winner_index() and sprint_event.get("victory", true))
			visual.call("pedal", dt, clampf(coast_speeds[i] * 5.5, 0.0, 110.0), 120.0)
		else:
			visual.call("set_victory", false)
			var displayed_power: float = watts if i == 0 and sprint_first_ai == null else ai_power_w[i]
			if i > 0 and race_mode not in [0, 1, 2, 3, 8, SPRINT_MODE] and _profile(i) != 1:
				displayed_power *= ai_difficulty / 80.0
			if sprint_event.has("replay_power"):
				displayed_power = float(sprint_event.replay_power[i])
			visual.call("pedal", dt, cadence_visual, displayed_power)
	if race_mode == FLYING_LAP_MODE and flying_lap_with_leadout:
		flying_lap_leadout.present(dt)
		bikes[0].visible = flying_lap_leadout_leads_camera() or look_back_held or camera_mode != 2
	pursuit_start.update(self, dt)
	race_coach.update(self)
	team_race.update_badges(self)
	_update_bunch_presentation()
	if race_mode == 3 and finish_overlay != null and finish_overlay.visible:
		_place_results_camera()
		return
	if broadcast_intro != null and broadcast_intro.apply_camera(): return
	if finished:
		_place_finish_camera()
		return
	if flying_lap_leadout_leads_camera():
		_follow_rider_camera(flying_lap_leadout.distances[0], flying_lap_leadout.lane_offsets[0], dt, false, flying_lap_leadout.leadout.position)
	else:
		_follow_rider_camera(_rider_distance(0,distances[0]),lane_offsets[0],dt,not _riding() and not finished,bikes[0].position)

func flying_lap_leadout_leads_camera() -> bool:
	return _controls_flying_lap_leadout() and is_instance_valid(flying_lap_leadout.leadout)

func _follow_rider_camera(follow_distance: float, offset: float, dt: float, start_view: bool, follow_position: Vector3) -> void:
	var t: Vector3 = _direction(follow_distance, offset)
	var desired: Vector3
	var target: Vector3
	var target_fov: float = 72.0
	var pov_sway: float = 0.0
	var pov_up := Vector3.UP
	if look_back_held:
		# Rearward view from just ahead of the rider: follow the curved track,
		# so other riders behind remain visible even through the banking.
		# No changes to bike movement, lane choice, or race physics.
		desired = _at(follow_distance + 3.0, offset) + Vector3(0.0, 2.65, 0.0)
		target = _at(follow_distance - 13.0, offset) + Vector3(0.0, 1.10, 0.0)
		target_fov = 77.0
	elif camera_mode == 2:
		# Very subtle POV sway synchronized to the standing sprint crank phase.
		# Keep it visual-only; this never changes bike position or race physics.
		var own_bike: Node3D = flying_lap_leadout.leadout if flying_lap_leadout_leads_camera() else bikes[0]
		var own_visual: Node = own_bike.get_child(0)
		pov_sway = float(own_visual.call("get_pov_sway"))
		pov_up = own_bike.global_basis.y.normalized()
		var side: Vector3 = own_bike.global_basis.x.normalized()
		var sway_shift: Vector3 = side * (0.042 * pov_sway)
		desired = follow_position + pov_up * (1.63 + 0.012 * absf(pov_sway)) + t * 0.35 + sway_shift
		target = desired + t * 18.0 - pov_up * 0.13
		target_fov = 78.0
	elif camera_mode == 3:
		# Infield side camera to inspect rider posture and bike shape.
		var inner_probe: Vector3 = _at(follow_distance, maxf(0.2, offset - 1.8))
		var outer_probe: Vector3 = _at(follow_distance, minf(TRACK_OUTER_EDGE - .2, offset + 1.8))
		# IMPORTANT: lateral track probe includes vertical banking height.
		# Taking its 3D normal pulled the camera BELOW the infield floor in bends.
		# Use a horizontal-only inward direction and independent camera height.
		var inward: Vector3 = Vector3(inner_probe.x - outer_probe.x, 0.0, inner_probe.z - outer_probe.z).normalized()
		desired = follow_position + inward * 5.1 + Vector3(0.0, 2.65, 0.0) - t * 0.45
		target = follow_position + Vector3(0.0, 1.10, 0.0) + t * 0.55
		target_fov = 66.0
	else:
		var close_mode: bool = camera_mode == 0
		var back: float = (7.8 if start_view else 4.5) if close_mode else (17.0 if start_view else 11.0)
		var height: float = (3.7 if start_view else 2.8) if close_mode else (8.0 if start_view else 5.0)
		# Follow the actual track arc rather than extending the current tangent.
		# This keeps the chase camera inboard of the external advertising wall.
		var safe_lane: float = clampf(offset - 0.75, 1.1, 6.3)
		var back_on_track: Vector3 = _at(follow_distance - back, safe_lane)
		desired = back_on_track + Vector3(0.0, height, 0.0)
		target = _at(follow_distance + (7.0 if close_mode else 9.0), offset) + Vector3(0.0, 1.1, 0.0)
		target_fov = (72.0 if close_mode else 77.0) if start_view else (69.0 if close_mode else 72.0)
	if boost_left > 0.0:
		target_fov += 4.0
	camera.global_position = camera.global_position.lerp(desired, clampf(dt * (11.0 if look_back_held else (9.0 if camera_mode == 2 else 5.0)), 0.0, 1.0))
	camera.fov = lerpf(camera.fov, target_fov, clampf(dt * 3.0, 0.0, 1.0))
	if race_mode == FLYING_LAP_MODE and flying_lap_with_leadout and start_state == "RUN_UP" and flying_lap_leadout.handoff_done and not look_back_held:
		# Ease the change in aim when the camera moves from the lead-out to the player.
		var aim := (target - camera.global_position).normalized()
		target = camera.global_position + (-camera.global_basis.z).slerp(aim, 1.0 - exp(-12.0 * dt))
	camera.look_at(target)
	# Follow the bicycle frame, independently of animated head/bone motion.
	var follow_ratio: float = 0.08 if look_back_held else (1.0 if camera_mode == 2 else (0.0 if camera_mode == 3 else (0.22 if camera_mode == 0 else 0.12)))
	var pov_rock_roll: float = deg_to_rad(1.8) * pov_sway if camera_mode == 2 and not look_back_held else 0.0
	var desired_roll: float = -visual_rolls[0] * follow_ratio + pov_rock_roll
	if camera_mode == 2 and not look_back_held:
		# Project the actual frame-up into the camera plane; this accounts for
		# opposite local forward axes and also works when following a leadout.
		desired_roll = atan2(-pov_up.dot(camera.global_basis.x), pov_up.dot(camera.global_basis.y)) + pov_rock_roll
	camera_roll = lerp_angle(camera_roll, desired_roll, clampf(dt * (12.0 if _curve_factor(follow_distance) == 0.0 else 8.0), 0.0, 1.0))
	camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), camera_roll)

func _update_boost_dog(dt: float) -> void:
	if boost_dog == null or bikes.is_empty():
		return
	var active: bool = boost_left > 0.0 and not trainer_seen and not finished and start_state == "RACING"
	if not active:
		boost_dog.call("set_boost_visual", false, dt, Vector3.ZERO, Vector3.FORWARD, Vector3.ZERO, 0.0)
		return
	var forward: Vector3 = _direction(distances[0], lane_offsets[0])
	# Place the dog 2.6 metres in front of the front wheel, on the same banked lane.
	var dog_position: Vector3 = _at(distances[0] + 2.6, lane_offsets[0]) + Vector3.UP * 0.03
	# The point is expressed in bicycle-local coordinates: it stays attached to
	# the handlebar even when the bicycle steers or leans on the banking.
	var handlebar_world: Vector3 = bikes[0].to_global(Vector3(0.0, 1.02, 0.53))
	boost_dog.call("set_boost_visual", true, dt, dog_position, forward, handlebar_world, visual_rolls[0])

func _race_lighting_enabled() -> bool:
	var settings := get_node_or_null("GameSettings")
	return settings == null or settings.race_lighting

func _set_stadium_training_lighting(training: bool) -> void:
	stadium_training_lighting = training
	if stadium_environment != null:
		stadium_environment.ambient_light_energy = venue.training_ambient_energy if training else RACE_AMBIENT_LIGHT_ENERGY
	if stadium_sun != null and not venue.outdoor:
		stadium_sun.light_energy = 0.2 if training else 0.0
	if arena != null:
		arena.set_track_lighting_training(training)

func _build_world() -> void:
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("192b40")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffffff")
	env.ambient_light_energy = RACE_AMBIENT_LIGHT_ENERGY
	stadium_environment = env
	sky.environment = env
	add_child(sky)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, 28, 0)
	light.light_energy = 0.0
	stadium_sun = light
	add_child(light)
	var floor := MeshInstance3D.new()
	floor.name = "ArenaOndergrond"
	# The broad underlay needs the same opening as the visible infield floor;
	# otherwise it hides every below-ground stair despite the cut-out above it.
	var ground := ArrayMesh.new()
	var vertices := PackedVector3Array()
	for bounds in [Rect2(-110,-110,107.725,220),Rect2(2.275,-110,107.725,220),Rect2(-2.275,-110,4.55,105.3),Rect2(-2.275,4.7,4.55,105.3)]:
		var a := Vector3(bounds.position.x,0,bounds.position.y)
		var b := Vector3(bounds.position.x,0,bounds.end.y)
		var c := Vector3(bounds.end.x,0,bounds.position.y)
		var d := Vector3(bounds.end.x,0,bounds.end.y)
		vertices.append_array(PackedVector3Array([a,b,c,c,b,d]))
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	ground.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	floor.mesh = ground
	floor.material_override = _mat(Color("294b45"))
	floor.position.y = -0.2
	add_child(floor)
	# Photo-inspired pine wood with UVs following the 250 m track and its bank.
	# Track finish, blue apron and race marks are separate thin paint surfaces.
	_build_realistic_track()
	boost_dog = preload("res://boost_dog.gd").new()
	add_child(InterpolationGuard.interpolate(boost_dog))
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 72
	add_child(InterpolationGuard.interpolate(camera))
	countdown_label = Label3D.new()
	countdown_label.name = "Aftelklok"
	countdown_label.font_size = 256
	countdown_label.outline_size = 56
	countdown_label.outline_modulate = Color("0b1a2d")
	countdown_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	countdown_label.no_depth_test = true
	countdown_label.render_priority = 20
	countdown_label.outline_render_priority = 19
	countdown_label.visible = false
	add_child(countdown_label)

# The normal is perpendicular to the banked track rather than straight upwards.
# Using this for paint avoids the floating-line effect in the old build.
func _track_normal(distance: float, offset: float) -> Vector3:
	var along: Vector3 = _at(distance + 0.12, offset) - _at(distance - 0.12, offset)
	var outward: Vector3 = _at(distance, offset + 0.06) - _at(distance, offset - 0.06)
	return outward.cross(along).normalized()

func _track_textured_surface(inner: float, outer: float, texture: Texture2D, name_text: String, length_tile: float, width_tile: float, tint: Color, roughness: float, sections: int = 1) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.albedo_color = tint
	mat.texture_repeat = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Keep UVs and normals continuous while giving local lights smaller mesh bounds.
	for section in range(sections):
		var section_name := name_text
		if sections > 1:
			section_name += " %d" % (section + 1)
		_add_track_surface_section(inner, outer, mat, section_name, length_tile, width_tile, section * 1000 / sections, (section + 1) * 1000 / sections)

func _add_track_surface_section(inner: float, outer: float, mat: Material, name_text: String, length_tile: float, width_tile: float, first_segment: int, end_segment: int) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	# 1,000 segments for smooth banking, especially in the 42-degree curves.
	for i in range(first_segment, end_segment):
		var s0: float = LAP * float(i) / 1000.0
		var s1: float = LAP * float(i + 1) / 1000.0
		var a: Vector3 = _at(s0, inner)
		var b: Vector3 = _at(s0, outer)
		var c: Vector3 = _at(s1, inner)
		var d: Vector3 = _at(s1, outer)
		var n0: Vector3 = _track_normal(s0, (inner + outer) * 0.5)
		var n1: Vector3 = _track_normal(s1, (inner + outer) * 0.5)
		# Clockwise front faces in Godot: keep the upward normals on the lit side.
		# Reorder normals and UVs together with the triangle vertices.
		for v in [a, c, b, c, d, b]:
			verts.append(v)
		for n in [n0, n1, n0, n1, n1, n0]:
			normals.append(n)
		for uv in [Vector2(s0 / length_tile, 0.0), Vector2(s1 / length_tile, 0.0), Vector2(s0 / length_tile, (outer-inner)/width_tile), Vector2(s1 / length_tile, 0.0), Vector2(s1 / length_tile, (outer-inner)/width_tile), Vector2(s0 / length_tile, (outer-inner)/width_tile)]:
			uvs.append(uv)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var surface := MeshInstance3D.new()
	surface.name = name_text
	surface.mesh = mesh
	surface.material_override = mat
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func _build_realistic_track() -> void:
	# The apron and wooden surface share an edge, but now have independent bank angles.
	_track_textured_surface(0.0, TRACK_EDGE, BLUE_APRON_TEXTURE, "Cote d'Azur - licht geschilderde aanloop", 8.0, 0.78, Color("ffffff"), 0.80)
	_track_textured_surface(TRACK_EDGE, TRACK_OUTER_EDGE, WOOD_TEXTURE, "Piste - gelakte grenenhouten latten", 12.5, 2.24, Color("f6f1e7"), 0.75, 8)
	preload("res://track_branding.gd").build(self)
	# The inner and outer edges have a painted lip but NO collision mesh.
	_track_band(0.00, 0.035, Color("e1f4f4"), 0.0, LAP, 0.010)
	_track_band(0.754, 0.786, Color("f2eee2"), 0.0, LAP, 0.010)
	_track_band(8.995, 9.035, Color("dcd3b7"), 0.0, LAP, 0.008)
	_track_band(9.038, 9.095, Color("1b3450"), 0.0, LAP, 0.008)
	# UCI-style longitudinal lines: 5 cm wide, distance from WOOD inner edge.
	# Measuring line 20 cm, sprinters line 85 cm, stayers line >= 2.45 m.
	_track_band(0.98, 1.03, Color("24262a"), 0.0, LAP, 0.010)
	_track_band(1.63, 1.68, Color("c03936"), 0.0, LAP, 0.010)
	_track_band(3.53, 3.58, Color("2874a7"), 0.0, LAP, 0.010)
	# Discreet black distance ticks every 5 metres, slightly longer every 10.
	_track_distance_ticks()
	# Pursuit starting lines sit in the middle of the two straights.
	var pursuit_a: float = fposmod(PURSUIT_START_M, LAP)
	var pursuit_b: float = fposmod(PURSUIT_START_M + LAP * 0.5, LAP)
	_track_band(TRACK_EDGE + 0.02, TRACK_OUTER_EDGE - 0.05, Color("bb262b"), pursuit_a, 0.10, 0.025)
	_track_band(TRACK_EDGE + 0.02, TRACK_OUTER_EDGE - 0.05, Color("bb262b"), pursuit_b, 0.10, 0.025)
	# A modest 4 cm white 200 m line, 50 m after the lap's finish reference.
	_track_band(TRACK_EDGE, TRACK_OUTER_EDGE, Color("f6f2e7"), 50.0, 0.04, 0.016)
	# Regulation-inspired finish: 72 cm white strip + 4 cm black in centre.
	# Centred at race distance zero; the race timing reference is unchanged.
	_track_band(TRACK_EDGE, TRACK_OUTER_EDGE, Color("f7f6ed"), -0.36, 0.72, 0.017)
	_track_band(TRACK_EDGE, TRACK_OUTER_EDGE, Color("151719"), -0.02, 0.04, 0.024)

func _track_distance_ticks() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in range(1, 50):
		var s: float = float(i) * 5.0
		var outer: float = 1.20 if (i % 2 == 0) else 1.13
		var n: Vector3 = _track_normal(s, 1.04)
		var a: Vector3 = _at(s - 0.019, 0.978) + n * 0.014
		var b: Vector3 = _at(s - 0.019, outer) + n * 0.014
		var c: Vector3 = _at(s + 0.019, 0.978) + n * 0.014
		var d: Vector3 = _at(s + 0.019, outer) + n * 0.014
		for v in [a, b, c, c, b, d]:
			verts.append(v)
			normals.append(n)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var obj := MeshInstance3D.new()
	obj.name = "Afstandsmerktekens elke vijf meter"
	obj.mesh = mesh
	obj.material_override = _mat(Color("28282b"))
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)

func _track_band(inner: float, outer: float, color: Color, start_s: float = 0.0, extent: float = LAP, lift: float = 0.0) -> void:
	# Tiny perpendicular markings require only a few segments, not 1,000.
	var segments: int = maxi(2, int(ceil(extent * 4.0)))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in range(segments):
		var s0: float = start_s + float(i) / float(segments) * extent
		var s1: float = start_s + float(i + 1) / float(segments) * extent
		var n0: Vector3 = _track_normal(s0, (inner + outer) * 0.5)
		var n1: Vector3 = _track_normal(s1, (inner + outer) * 0.5)
		var a: Vector3 = _at(s0, inner) + n0 * lift
		var b: Vector3 = _at(s0, outer) + n0 * lift
		var c: Vector3 = _at(s1, inner) + n1 * lift
		var d: Vector3 = _at(s1, outer) + n1 * lift
		# Match the clockwise front-face winding of the corrected wood mesh.
		for vertex in [a, c, b, c, d, b]:
			verts.append(vertex)
		for normal in [n0, n1, n0, n1, n1, n0]:
			normals.append(normal)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	obj.material_override = _mat(color)
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)

func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.95
	return material

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	race_overlay = preload("res://race_hud.gd").new()
	layer.add_child(race_overlay)
	race_hud_items.append(race_overlay)
	elimination_notice = Label.new()
	elimination_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	elimination_notice.position = Vector2(-420, 135)
	elimination_notice.custom_minimum_size = Vector2(840, 90)
	elimination_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elimination_notice.add_theme_font_size_override("font_size", 38)
	elimination_notice.add_theme_color_override("font_color", Color("ffe6c8"))
	elimination_notice.visible = false
	layer.add_child(elimination_notice)
	race_hud_items.append(elimination_notice)
	# Existing detailed readouts live in the scrollable developer layer.
	hud = Label.new()
	note = Label.new()
	note.add_theme_color_override("font_color", Color("ffd199"))
	rankings = Label.new()
	var developer_labels: Array[Label] = [hud, note, rankings]
	race_overlay.set_developer_texts(developer_labels)
	minimap = race_overlay.map
	minimap.configure_track(track_geometry, FINISH_REFERENCE_S)
	race_overlay.lap_length_m = LAP
	# Separate mode gallery and race configuration, above a quiet arena.
	var menu = preload("res://race_menu.gd").new()
	menu.keyboard_mapping = keyboard_mapping
	menu.avatar_game = self
	menu.library = pursuit_library
	menu.records_store = performance_records
	menu.flying_lap_records = flying_lap_records
	setup_panel = menu
	layer.add_child(menu)
	for page in [menu.derny_page, menu.exercise_page, menu.madison_page, menu.ftp_page, menu.workout_play_page]:
		var panel := VideoList.new()
		page.add_child(panel)
		video_training_lists[page] = panel
	rider_count_input = menu.count_input
	laps_input = menu.laps_input
	difficulty_slider = menu.difficulty_slider
	difficulty_label = menu.difficulty_label
	rider_count_input.value = rider_count
	laps_input.value = race_laps
	ai_difficulty = difficulty_slider.value
	menu.difficulty_changed.connect(_difficulty_changed)
	menu.start_requested.connect(_confirm_start)
	menu.training_environment_requested.connect(_training_environment_requested)
	menu.workout_environment_requested.connect(_workout_environment_requested)
	menu.piste_environment_requested.connect(_piste_environment_requested)
	menu.exercise_environment_requested.connect(_exercise_environment_requested)
	menu.madison_environment_requested.connect(_madison_environment_requested)
	menu.training_upload_requested.connect(_upload_training)
	get_node("/root/ActivityUploads").status_changed.connect(func(message):
		menu.derny_page.upload_status = message
		menu.exercise_page.upload_status = message
		menu.madison_page.upload_status = message
		menu.ftp_page.upload_status = message
	)
	strava_client.status_changed.connect(func(message):
		menu.derny_page.upload_status = message
		menu.exercise_page.upload_status = message
		menu.madison_page.upload_status = message
		menu.ftp_page.upload_status = message
	)
	result_panel = PanelContainer.new()
	result_panel.position = Vector2(24, 255)
	result_panel.custom_minimum_size = Vector2(425, 380)
	result_panel.visible = false
	layer.add_child(result_panel)
	race_hud_items.append(result_panel)
	var result_box := VBoxContainer.new()
	result_box.add_theme_constant_override("separation", 6)
	result_panel.add_child(result_box)
	result_title = Label.new()
	result_title.add_theme_font_size_override("font_size", 22)
	result_box.add_child(result_title)
	result_body = Label.new()
	result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_body.custom_minimum_size = Vector2(405, 170)
	result_body.add_theme_font_size_override("font_size", 16)
	result_box.add_child(result_body)
	result_graph = preload("res://stats_graph.gd").new()
	result_graph.custom_minimum_size = Vector2(340, 118)
	result_box.add_child(result_graph)
	# Finishing overlay: semi-transparent backdrop and a proper results table.
	finish_overlay = ColorRect.new()
	finish_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	finish_overlay.theme = MenuSkin.create()
	finish_overlay.color = Color(0.07, 0.16, 0.27, 0.08)
	finish_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	finish_overlay.hide()
	layer.add_child(finish_overlay)
	var center := MarginContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right"]: center.add_theme_constant_override("margin_"+side,64)
	center.add_theme_constant_override("margin_top",22);center.add_theme_constant_override("margin_bottom",30)
	finish_overlay.add_child(center)
	var results_stack := VBoxContainer.new();results_stack.add_theme_constant_override("separation",14);center.add_child(results_stack)
	var results_brand := HBoxContainer.new();results_stack.add_child(results_brand);results_brand.add_child(MenuSkin.logo());results_brand.add_spacer(false)
	var results_body := HBoxContainer.new();results_body.size_flags_vertical=Control.SIZE_EXPAND_FILL;results_stack.add_child(results_body)
	var shell := PanelContainer.new()
	shell.custom_minimum_size = Vector2(1320, 0)
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var shell_style := MenuSkin.sheet(26)
	shell.add_theme_stylebox_override("panel", shell_style)
	results_body.add_child(shell)
	video_results = VideoList.new()
	video_results.custom_minimum_size.x = 390
	video_results.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	results_body.add_child(video_results)
	results_body.add_spacer(false)
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", 13)
	shell.add_child(sheet)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 14)
	sheet.add_child(title_row)
	var heading_stack := VBoxContainer.new()
	title_row.add_child(heading_stack)
	finish_heading = Label.new()
	finish_heading.add_theme_font_override("font", MenuSkin.display())
	finish_heading.add_theme_font_size_override("font_size", 36)
	finish_heading.add_theme_color_override("font_color", MenuSkin.INK)
	heading_stack.add_child(finish_heading)
	var subtitle := Label.new()
	finish_subtitle = subtitle
	subtitle.text = "RACE_S_P_R_I_N_T_2_5_0_M_OFFICIAL_RACE_RESULTS"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", MenuSkin.MUTED)
	heading_stack.add_child(subtitle)
	title_row.add_spacer(false)
	finish_badge = Label.new()
	finish_badge.add_theme_font_size_override("font_size", 26)
	finish_badge.add_theme_color_override("font_color", MenuSkin.INK)
	title_row.add_child(finish_badge)
	var accent := ColorRect.new()
	accent.color = MenuSkin.WOOD
	accent.custom_minimum_size = Vector2(0, 3)
	sheet.add_child(accent)
	finish_results = Label.new()
	finish_results.add_theme_font_size_override("font_size", 16)
	finish_results.add_theme_color_override("font_color", MenuSkin.INK)
	sheet.add_child(finish_results)
	var table_row := HBoxContainer.new()
	table_row.add_theme_constant_override("separation", 16)
	table_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_child(table_row)
	var table_scroll := ScrollContainer.new()
	table_scroll.custom_minimum_size = Vector2(815, 270)
	table_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_row.add_child(table_scroll)
	_build_finish_photo_ui(table_row)
	finish_table = GridContainer.new()
	finish_table.columns = 5
	finish_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	finish_table.add_theme_constant_override("h_separation", 3)
	finish_table.add_theme_constant_override("v_separation", 4)
	table_scroll.add_child(finish_table)
	pursuit_save_box = VBoxContainer.new()
	pursuit_save_box.add_theme_constant_override("separation", 8)
	sheet.add_child(pursuit_save_box)
	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 16)
	pursuit_save_box.add_child(save_row)
	pursuit_save_name = LineEdit.new()
	pursuit_save_name.placeholder_text = "MAIN_NAME_YOUR_RIDE"
	pursuit_save_name.max_length = 48
	pursuit_save_name.custom_minimum_size = Vector2(550, 52)
	pursuit_save_name.add_theme_font_size_override("font_size", 22)
	save_row.add_child(pursuit_save_name)
	pursuit_save_button = Button.new()
	pursuit_save_button.text = "MAIN_SAVE_RIDE"
	pursuit_save_button.custom_minimum_size = Vector2(220, 52)
	_style_finish_button(pursuit_save_button, MenuSkin.BLUE, Color.WHITE)
	pursuit_save_button.pressed.connect(_save_pursuit_ride)
	save_row.add_child(pursuit_save_button)
	pursuit_save_status = Label.new()
	pursuit_save_status.add_theme_font_size_override("font_size", 18)
	pursuit_save_status.add_theme_color_override("font_color", MenuSkin.MUTED)
	pursuit_save_box.add_child(pursuit_save_status)
	pursuit_save_box.hide()
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	sheet.add_child(buttons)
	var again := Button.new()
	again.name = "ReplayRaceButton"
	again.text = "MAIN_RACE_AGAIN"
	again.custom_minimum_size = Vector2(340, 58)
	_style_finish_button(again, MenuSkin.BLUE, Color.WHITE)
	again.pressed.connect(_restart_same_race)
	var strava_button := Button.new()
	strava_button.text = "MAIN_EXPORT_TO_STRAVA"
	strava_button.icon = load("res://strava_logo.svg")
	strava_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	strava_button.custom_minimum_size = Vector2(250, 58)
	_style_finish_button(strava_button, MenuSkin.PAPER, MenuSkin.INK, MenuSkin.LINE)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		strava_button.add_theme_color_override(state, MenuSkin.BLUE)
	strava_button.pressed.connect(_export_to_strava)
	buttons.add_child(strava_button)
	var fit_button := Button.new()
	fit_button.text = "RESULT_EXPORT_FIT"
	fit_button.custom_minimum_size = Vector2(210, 58)
	_style_finish_button(fit_button, MenuSkin.PAPER, MenuSkin.INK, MenuSkin.LINE)
	fit_button.pressed.connect(func(): _export_strava_fit(true))
	buttons.add_child(fit_button)
	buttons.add_spacer(false)
	buttons.add_child(again)
	var quit := Button.new()
	quit.name = "MainMenuButton"
	quit.text = "RACE_MENU_MAIN_MENU"
	quit.custom_minimum_size = Vector2(200, 48)
	quit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuSkin.primary(quit)
	quit.pressed.connect(_leave_result_page)
	title_row.add_child(quit)
	title_row.move_child(quit, 0)

func _build_finish_photo_ui(row: HBoxContainer) -> void:
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.96, 0.94)                 # white photo border
	style.set_content_margin_all(8)
	style.set_corner_radius_all(4)
	frame.add_theme_stylebox_override("panel", style)
	row.add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	frame.add_child(stack)
	finish_photo_rect = TextureRect.new()
	finish_photo_rect.custom_minimum_size = Vector2(416, 260)
	finish_photo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	finish_photo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stack.add_child(finish_photo_rect)
	finish_photo_caption = Label.new()
	finish_photo_caption.add_theme_font_size_override("font_size", 14)
	finish_photo_caption.add_theme_color_override("font_color", Color("1b2533"))
	finish_photo_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finish_photo_caption.text = "MAIN_FINISH_PHOTO"
	stack.add_child(finish_photo_caption)
	# Off-screen camera at the photographers' spot; renders only once, when the winner crosses the line.
	finish_photo_viewport = SubViewport.new()
	finish_photo_viewport.name = "FinishFotoViewport"
	finish_photo_viewport.size = Vector2i(1040, 650)
	finish_photo_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	finish_photo_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(finish_photo_viewport)
	finish_photo_camera = Camera3D.new()
	finish_photo_camera.name = "FinishFotoCamera"
	finish_photo_camera.fov = 30.0
	finish_photo_camera.cull_mask = 0xFFFFF & ~2     # no floating name tags on the photo
	finish_photo_viewport.add_child(finish_photo_camera)
	finish_photo_camera.current = true

func _take_team_finish_photo(front: float, offsets: Array[float], lanes: Array[float], seconds: float) -> void:
	team_finish_photo.capture(self, front, offsets, lanes, seconds)

func _take_finish_photo(winner: int) -> void:
	if finish_photo_viewport == null or winner < 0 or winner == finish_photo_rider:
		return
	finish_photo_taken = true
	finish_photo_rider = winner
	var line_d: float = _rider_distance(winner, _race_length())
	var lane: float = lane_offsets[winner] if winner < lane_offsets.size() else 1.0
	# Photographer: infield side, a few metres past the line, camera above the handrail, aiming back at the line.
	var spot: Vector3 = _at(line_d + FINISH_PHOTO_AFTER_LINE_M, FINISH_PHOTO_INFIELD_OFFSET)
	spot.y = 1.5
	var target: Vector3 = _at(line_d - 0.3, lane) + Vector3.UP * 0.85
	finish_photo_camera.global_position = spot
	finish_photo_camera.look_at(target, Vector3.UP)
	finish_photo_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	finish_photo_caption.text = String(TranslationServer.translate("RESULT_FINISH_PHOTO")) % [_rider_name(winner).to_upper(), finish_times[winner]]
	# Avoid duplicate connections if several riders cross within one frame.
	if not finish_photo_capture_pending:
		finish_photo_capture_pending = true
		RenderingServer.frame_post_draw.connect(_grab_finish_photo, CONNECT_ONE_SHOT)

func _grab_finish_photo() -> void:
	finish_photo_capture_pending = false
	if finish_photo_viewport == null:
		return
	var img: Image = finish_photo_viewport.get_texture().get_image()
	team_finish_photo.clear(self)
	if img == null or img.is_empty():
		return
	finish_photo_rect.texture = ImageTexture.create_from_image(img)
	if race_mode == 2 and arena != null:
		var stadium_screen: Node = arena.find_child("InfinityScreen", true, false)
		if stadium_screen != null and stadium_screen.get("scoreboard") != null:
			stadium_screen.scoreboard.show_elimination_photo(finish_photo_rect.texture, 5.0)

func _active_player_name() -> String:
	if (start_state != "SETUP" or _restarting_event or omnium_race.enabled()) and not rider_names.is_empty():
		return rider_names[0]
	return player_display_name

## Countries for the flags in the pursuit bar: the player and the opponent (or opposing team).
func _pursuit_countries() -> Array:
	var own := str(get_player_appearance_base().get("country", "belgium"))
	var other := pursuit_opponent_country
	if rider_identities.size() > 1 and not str(rider_identities[team_size if race_mode == 5 and team_size < rider_identities.size() else 1].get("country", "")).is_empty():
		other = str(rider_identities[team_size if race_mode == 5 and team_size < rider_identities.size() else 1].get("country", ""))
	if not pursuit_replay.is_empty() and not str(pursuit_replay.get("country", "")).is_empty():
		other = str(pursuit_replay.get("country", ""))
	return [own, other]

func _rider_name(index: int) -> String:
	if index == 0:
		var rider_name := _active_player_name()
		return tr("RECORDS_YOU").to_upper() if rider_name == "JIJ" else rider_name
	return rider_names[index] if index < rider_names.size() else "AI"

func _set_race_hud_visible(is_visible: bool) -> void:
	for item in race_hud_items:
		if is_instance_valid(item):
			item.visible = is_visible

func _set_menu_visible(is_visible: bool) -> void:
	if setup_panel == null:
		return
	setup_panel.visible = is_visible
	if not is_visible:
		video_group = _video_session()
		video_training_results = null
	if is_visible:
		results_podium.clear()
		_clear_elimination_feedback()
		setup_panel.call("show_choices")
	_set_race_hud_visible(not is_visible)
	if result_panel != null:
		result_panel.hide()
	for bike in bikes:
		bike.visible = not is_visible
	for person in get_tree().get_nodes_in_group("stadium_people"):
		person.visible = not is_visible
	if boost_dog != null:
		boost_dog.visible = not is_visible
	if arena != null and arena.get("board") != null:
		arena.get("board").visible = not is_visible
	_refresh_video_controls()

func _training_environment_requested(active: bool) -> void:
	if active:
		if not _use_venue(setup_panel.venue_id): return
		setup_panel.ftp_page.activity_venue = VenueCatalog.metadata(venue.id)
		if training_environment == null:
			training_environment = preload("res://training_environment.gd").new()
			InterpolationGuard.interpolate(training_environment)
			add_child(training_environment)
		broadcast_intro.cancel()
		training_environment.enter()
		_video_training_started(setup_panel.ftp_page, "FTP20" if setup_panel.ftp_page.twenty_mode else "FTPRamp")
	elif training_environment != null:
		training_environment.leave()
		_video_training_ended(setup_panel.ftp_page)
		exit_menu.set_exit_visible(true)

func _workout_environment_requested(active: bool) -> void:
	if active:
		if not _use_venue(setup_panel.venue_id): return
		setup_panel.workout_play_page.activity_venue = VenueCatalog.metadata(venue.id)
		if training_environment == null:
			training_environment = preload("res://training_environment.gd").new()
			InterpolationGuard.interpolate(training_environment)
			add_child(training_environment)
		broadcast_intro.cancel()
		training_environment.training_page = setup_panel.workout_play_page
		training_environment.enter()
		_video_training_started(setup_panel.workout_play_page, "Workout")
	elif training_environment != null:
		training_environment.leave()
		training_environment.training_page = null
		_video_training_ended(setup_panel.workout_play_page)
		exit_menu.set_exit_visible(true)

func _piste_start_blocker() -> String:
	if not trainer_seen: return ""
	var ftp = setup_panel.ftp_page
	if ftp.bridge_update_needed:
		return String(TranslationServer.translate("BRIDGE_THE_BRIDGE_LACKS_CURRENT_POWER_DATA_UPDATE_AND_RESTART_THE_BRIDGE"))
	if not ftp.live(_now_s()):
		return String(TranslationServer.translate("BRIDGE_NO_FRESH_POWER_READINGS_CHECK_THE_TRAINER_CONNECTION"))
	if not ftp.release_complete() or not setup_panel.workout_play_page.release_complete() or trainer_control.phase == "RELEASING":
		return String(TranslationServer.translate("BRIDGE_TRAINER_CONTROL_HAS_NOT_BEEN_RELEASED_YET_WAIT_FOR_CONFIRMATION_FROM_T"))
	return ""

func _piste_environment_requested(active: bool) -> void:
	if active:
		var page = setup_panel.derny_page
		var blocker := _piste_start_blocker()
		if not blocker.is_empty():
			page.session.phase = "RESULT"
			page.session.reason = blocker
			return
		if not _use_venue(setup_panel.venue_id): return
		if derny_training_environment == null:
			derny_training_environment = preload("res://derny_environment.gd").new()
			add_child(InterpolationGuard.interpolate(derny_training_environment))
		piste_training = derny_training_environment
		broadcast_intro.cancel()
		piste_training.enter()
		_video_training_started(setup_panel.derny_page, "Derny")
	elif piste_training != null:
		piste_training.leave()
		_video_training_ended(setup_panel.derny_page)
		exit_menu.set_exit_visible(true)

func _exercise_environment_requested(active: bool) -> void:
	if active:
		var location: String = setup_panel.venue_id
		if not setup_panel.exercise_page.omnium_origin.is_empty(): location = String(setup_panel.tournament_page.manager.state.active.get("venue_id", VenueCatalog.DEFAULT_ID))
		var blocker := _piste_start_blocker()
		if not blocker.is_empty():
			setup_panel.exercise_page.session.phase = "RESULT"
			setup_panel.exercise_page.session.reason = blocker
			return
		if not _use_venue(location): return
		if exercise_training_environment == null:
			exercise_training_environment = preload("res://piste_exercise_environment.gd").new()
			add_child(InterpolationGuard.interpolate(exercise_training_environment))
		piste_training = exercise_training_environment
		broadcast_intro.cancel()
		piste_training.enter()
		_video_training_started(setup_panel.exercise_page, String(setup_panel.exercise_page.kind).capitalize().replace(" ", ""))
	elif piste_training != null:
		piste_training.leave()
		_video_training_ended(setup_panel.exercise_page)
		exit_menu.set_exit_visible(true)

func _madison_environment_requested(active: bool) -> void:
	if active:
		var blocker := _piste_start_blocker()
		if not blocker.is_empty():
			setup_panel.madison_page.session.phase = "RESULT"
			setup_panel.madison_page.session.reason = blocker
			return
		if not _use_venue(setup_panel.venue_id): return
		if madison_training_environment == null:
			madison_training_environment = preload("res://madison_training_environment.gd").new()
			add_child(InterpolationGuard.interpolate(madison_training_environment))
		piste_training = madison_training_environment
		broadcast_intro.cancel()
		piste_training.enter()
		_video_training_started(setup_panel.madison_page, "MadisonTraining")
	elif madison_training_environment != null:
		madison_training_environment.leave()
		_video_training_ended(setup_panel.madison_page)
		exit_menu.set_exit_visible(true)

func _difficulty_changed(value: float) -> void:
	ai_difficulty = value
	difficulty_label.text = String(TranslationServer.translate("RACE_AI_STRENGTH")) % int(ai_difficulty)

func _confirm_start() -> void:
	if setup_panel == null or start_state != "SETUP" or bridge_bind_error != OK:
		return
	var choice: int = int(setup_panel.get("selected"))
	if choice not in setup_panel.PLAYABLE:
		return
	if choice in [1,2] and setup_panel.page != 4: return
	if choice == setup_panel.SPRINT_INDEX and not setup_panel.startlist_page.can_start(): return
	if not _use_venue(setup_panel.venue_id): return
	var replay: Dictionary = {}
	var options = null
	if choice in [1, 2]:
		options = setup_panel.get("pursuit_options" if choice == 1 else "team_options")
		if not options.can_start():
			return
		if options.is_replay():
			replay = options.library.load_ride(options.selected_ride_id())
			if replay.is_empty() or replay["distance_m"] != options.distance_m():
				options.refresh_rides()
				setup_panel.pursuit_flow._load_candidates(true)
				setup_panel.pursuit_flow.status.text = "RACE_THIS_RIDE_IS_NO_LONGER_AVAILABLE_CHOOSE_ANOTHER_OPPONENT"
				setup_panel.pursuit_flow.status.show()
				return
	if choice in [1,2]:
		pursuit_opponent_percent = float(options.opponent_percent)
		if not replay.is_empty(): replay = PursuitRecords.scaled_replay(replay, pursuit_opponent_percent)
	if not trainer_seen:
		demo_launch_watts = float(setup_panel.get("demo_power_input").value)
	race_mode = int(setup_panel.MODES[choice]["race_id"])
	if choice == 6: keirin_percent = setup_panel.keirin_derny.value
	if race_mode == SPRINT_MODE:
		race_laps = 3
		rider_count = 2
	elif race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]:
		race_laps = ceili(FLYING_200_M / LAP) if race_mode == FLYING_200_MODE else 1
		rider_count = 1
		flying_lap_with_leadout = race_mode == FLYING_LAP_MODE and setup_panel.flying_lap_variant.selected == 1
	else:
		race_laps = roundi(setup_panel.time_trial_distance.get_selected_id() / LAP) if choice == 7 else (roundi(options.distance_m() / LAP) if choice in [1, 2] else ((2 * (int(setup_panel.elimination_count_picker.get_selected_id()) - 2) + 2) if choice == 5 else (clampi(int(laps_input.value) / 10, 1, 12) * 10 if choice in [3, 8] else clampi(int(laps_input.value), 1, 30))))
		if choice == 6: race_laps = 6
		if choice == 2:
			team_size = options.team_size()
			team_resistance_mode = options.resistance_mode()
			team_library.configure_team(team_size)
		rider_count = 1 if choice == 7 else (team_size * 2 if choice == 2 else (2 if choice == 1 else (int(setup_panel.elimination_count_picker.get_selected_id()) if choice == 5 else clampi(int(rider_count_input.value), 6, 16 if choice in [3, 8] else 12))))
		if choice == 6: rider_count = 6
	if choice in [1, 2]:
		var selected_ai: Dictionary = options.selected_ai()
		if choice == 1: pursuit_opponent_config = selected_ai
		else: pursuit_opponent_country = String(selected_ai.get("country", "netherlands"))
	_clear_elimination_feedback()
	selected_startlist.clear()
	startlist_mode = -1
	if choice in [0,3,5,6,8,setup_panel.SPRINT_INDEX] and setup_panel.page == 5:
		if not setup_panel.startlist_page.can_start(): return
		selected_startlist.assign(setup_panel.startlist_page.lineup.duplicate(true))
		startlist_mode = race_mode
	_configure_peloton()
	if race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]:
		_prepare_flying_lap()
	elif choice == 7:
		time_trial_start_type = "flying" if setup_panel.time_trial_start.selected == 1 else "standing"
		time_trial_reference_kind = ["last", "recent", "alltime", "none"][setup_panel.time_trial_reference.selected]
		time_trial_reference = time_trial_records.references(roundi(_race_length()), -1.0, time_trial_start_type, venue.id).get(time_trial_reference_kind, {})
		_prepare_pursuit({}, 0.0)
	elif choice in [1, 2]:
		_prepare_pursuit(replay, options.configured_cp())
		if choice == 2:
			team_race.prepare(self, replay, options.configured_cp())
			team_race.ours.configure_factors(options.configured_factors())
	else:
		_tt_prepare_event()
	replay_setup = {"riders": rider_identities.duplicate(true), "forms": rider_forms.duplicate(), "replay": replay.duplicate(true), "cp": options.configured_cp() if options != null else 0.0, "team_factors": team_race.ours.position_factors.duplicate()}
	replay_setup["venue_id"] = venue.id
	for key in ["race_mode", "race_laps", "rider_count", "ai_difficulty", "keirin_percent", "demo_launch_watts", "sprint_tactics_seed", "flying_lap_with_leadout", "time_trial_start_type", "time_trial_reference_kind", "time_trial_reference", "team_size", "team_resistance_mode", "pursuit_opponent_percent", "pursuit_opponent_country", "pursuit_opponent_config"]:
		replay_setup[key] = get(key)
	trainer_control.arm()
	zero_stable = 0.0
	_set_menu_visible(false)
	broadcast_intro.start()

# Godot user:// is writable in exported Windows and Linux games.
# Full real trainer records, including the original measurement times.
func _recording_csv_number(entry: Dictionary, key: String, format: String) -> String:
	# Dropout markers have no sensor readings; keep these cells empty.
	return format % float(entry[key]) if entry.get(key) != null else ""

func _save_recording(reason: String) -> void:
	if not sprint_event.is_empty(): return
	if reason in ["finish", "elimination"]:
		if recording_active and _ride_control_mode() == "trainer" and not ride_records.is_empty():
			var finish: float = neutral_start.elapsed + flying_start.elapsed + finish_times[0]
			if finish_times[0] >= 0 and finish > float(ride_records[-1].time_s):
				ride_records.append({"time_s":finish, "distance_m":_training_distance(),
					"game_speed_kmh":speeds[0] * 3.6, "trainer_speed_kmh":trainer_speed_kmh,
					"power_w":watts, "power_virtual":trainer_virtual, "power_held":dropout_since >= 0.0, "cadence_rpm":cadence, "heart_rate_bpm":trainer_heart_rate_bpm,
					"lane":player_lane + 1, "draft_pct":_draft_drag_reduction(0) * 100.0})
		recording_active = false
		ride_completed = true
		_archive_completed_ride()
	if recording_saved:
		return
	if ride_records.is_empty():
		recording_message = String(TranslationServer.translate("EXPORT_NO_KICKR_READINGS_RECORDED_CHECK_THE_LIVE_CONNECTION_AND_START_A_RACE"))
		print(recording_message)
		return
	var folder: String = OS.get_user_data_dir().path_join("recordings")
	var error: Error = DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		recording_message = String(TranslationServer.translate("EXPORT_ERROR_RECORDING_DIRECTORY_UNAVAILABLE_D")) % error
		push_warning(recording_message)
		return
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var filename: String = "kickr_ride_%s_%s_%d.csv" % [stamp, reason, Time.get_ticks_msec()]
	var path: String = folder.path_join(filename)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		recording_message = String(TranslationServer.translate("EXPORT_ERROR_RECORDING_NOT_SAVED_D")) % FileAccess.get_open_error()
		push_warning(recording_message)
		return
	file.store_csv_line(PackedStringArray(["time_s", "distance_m", "power_w", "trainer_speed_kmh", "game_speed_kmh", "cadence_rpm", "lane", "draft_pct", "heart_rate_bpm"]))
	for entry in ride_records:
		file.store_csv_line(PackedStringArray([
			"%.3f" % float(entry["time_s"]), "%.3f" % float(entry["distance_m"]),
			_recording_csv_number(entry, "power_w", "%.1f"), _recording_csv_number(entry, "trainer_speed_kmh", "%.2f"),
			_recording_csv_number(entry, "game_speed_kmh", "%.2f"), _recording_csv_number(entry, "cadence_rpm", "%.1f"),
			str(int(entry["lane"])) if entry.get("lane") != null else "", _recording_csv_number(entry, "draft_pct", "%.2f"),
			str(entry["heart_rate_bpm"]) if entry.get("heart_rate_bpm") != null else ""
		]))
	file.close()
	recording_saved = true
	recording_active = false
	recording_folder = folder
	recording_message = String(TranslationServer.translate("EXPORT_KICKR_RECORDING_SAVED_S_D_READINGS")) % [filename, ride_records.size()]
	print(recording_message, " in ", path)

# GPS-free indoor cycling export. Strava accepts TCX files with real workout samples.
# The virtual track is represented by recorded distance, NOT fabricated ocean GPS.
func _export_strava_tcx() -> void:
	if ride_records.size() < 2:
		recording_message = String(TranslationServer.translate("EXPORT_STRAVA_EXPORT_NO_KICKR_DATA_AVAILABLE_DEMO_IS_NOT_EXPORTED"))
		push_warning(recording_message)
		if finish_overlay != null and finish_overlay.visible:
			_refresh_fullscreen_results()
		return
	if strava_export_path != "":
		recording_message = "Strava TCX: " + strava_export_path
		if finish_overlay != null and finish_overlay.visible:
			_refresh_fullscreen_results()
		return
	var folder: String = OS.get_user_data_dir().path_join("recordings")
	var err: Error = DirAccess.make_dir_recursive_absolute(folder)
	if err != OK:
		recording_message = String(TranslationServer.translate("EXPORT_STRAVA_EXPORT_COULD_NOT_CREATE_DIRECTORY_D")) % err
		push_warning(recording_message)
		return
	var epoch: int = ride_start_unix
	if epoch <= 0:
		epoch = int(Time.get_unix_time_from_system() - float(ride_records[-1]["time_s"]))
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path: String = folder.path_join("velodrome_250_strava_%s.tcx" % stamp)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		recording_message = String(TranslationServer.translate("EXPORT_STRAVA_EXPORT_FAILED_D")) % FileAccess.get_open_error()
		push_warning(recording_message)
		return
	var start_time: String = Time.get_datetime_string_from_unix_time(epoch) + "Z"
	file.store_line('<?xml version="1.0" encoding="UTF-8"?>')
	file.store_line('<TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:ns3="http://www.garmin.com/xmlschemas/ActivityExtension/v2">')
	file.store_line('  <Activities><Activity Sport="Biking">')
	file.store_line('    <Id>%s</Id>' % start_time)
	var initial_distance: float = float(ride_records[0]["distance_m"])
	var total_time: float = maxf(0.0, float(ride_records[-1]["time_s"]) - float(ride_records[0]["time_s"]))
	var total_distance: float = maxf(0.0, float(ride_records[-1]["distance_m"]) - initial_distance)
	file.store_line('    <Lap StartTime="%s">' % start_time)
	file.store_line('      <TotalTimeSeconds>%.3f</TotalTimeSeconds>' % total_time)
	file.store_line('      <DistanceMeters>%.3f</DistanceMeters>' % total_distance)
	file.store_line('      <Calories>0</Calories><Intensity>Active</Intensity><TriggerMethod>Manual</TriggerMethod>')
	file.store_line('      <Track>')
	for entry in ride_records:
		var seconds: float = float(entry["time_s"]) - float(ride_records[0]["time_s"])
		var time_iso: String = Time.get_datetime_string_from_unix_time(epoch + int(seconds)) + "Z"
		var metres: float = maxf(0.0, float(entry["distance_m"]) - initial_distance)
		var rpm: float = float(entry.get("cadence_rpm", -1.0))
		var power: float = float(entry.get("power_w", -1.0))
		var speed_ms: float = float(entry.get("game_speed_kmh", -1.0)) / 3.6
		file.store_line('        <Trackpoint><Time>%s</Time><DistanceMeters>%.3f</DistanceMeters>' % [time_iso, metres])
		var heart_rate: int = preload("res://fit_export.gd").heart_rate_value(entry.get("heart_rate_bpm"))
		if heart_rate != 255:
			file.store_line('          <HeartRateBpm><Value>%d</Value></HeartRateBpm>' % heart_rate)
		if rpm >= 0.0:
			file.store_line('          <Cadence>%d</Cadence>' % clampi(roundi(rpm), 0, 254))
		if speed_ms >= 0.0 or power >= 0.0:
			file.store_line('          <Extensions><ns3:TPX>')
			if speed_ms >= 0.0: file.store_line('            <ns3:Speed>%.3f</ns3:Speed>' % speed_ms)
			if power >= 0.0: file.store_line('            <ns3:Watts>%d</ns3:Watts>' % maxi(0, roundi(power)))
			file.store_line('          </ns3:TPX></Extensions>')
		file.store_line('        </Trackpoint>')
	file.store_line('      </Track></Lap>')
	file.store_line('    <Notes>Velodrome 250 - virtuele indoorbaan, zonder GPS. Vermogen/cadans gemeten via Wahoo KICKR.</Notes>')
	file.store_line('  </Activity></Activities></TrainingCenterDatabase>')
	file.close()
	strava_export_path = path
	recording_message = String(TranslationServer.translate("EXPORT_STRAVA_TCX_SAVED")) + path
	print(recording_message)
	if finish_overlay != null and finish_overlay.visible:
		_refresh_fullscreen_results()

# Test-only telemetry from the game simulation. No physical trainer data is implied.
func _capture_demo_fit_sample() -> void:
	_capture_player_demo_fit_sample(false)

func _capture_player_demo_fit_sample(force: bool = false) -> void:
	if trainer_seen or not _riding() or finish_times[0] >= 0.0:
		return
	if not force and not demo_fit_records.is_empty() and _training_seconds() - float(demo_fit_records[-1]["time_s"]) < DEMO_FIT_SAMPLE_INTERVAL and (start_state == "RUN_UP" or distances[0] < _race_length()):
		return
	# Estimate cadence for UI/export testing only, based on simulated speed.
	var simulated_cadence: float = clampf(speeds[0] * 6.0, 0.0, 130.0)
	demo_fit_records.append({"time_s": _training_seconds(), "distance_m": _training_distance(), "power_w": watts, "game_speed_kmh": speeds[0] * 3.6, "cadence_rpm": simulated_cadence})

func _capture_flying_lap_boundary() -> void:
	if not recording_active:
		return
	var seconds := _training_seconds()
	var sample := {"time_s": seconds, "distance_m": _training_distance(), "power_w": watts,
		"power_virtual":trainer_virtual, "power_held":dropout_since >= 0.0,
		"trainer_speed_kmh": trainer_speed_kmh, "game_speed_kmh": speeds[0] * 3.6,
		"cadence_rpm": cadence, "heart_rate_bpm": trainer_heart_rate_bpm, "lane": player_lane + 1, "draft_pct": 0.0}
	if not ride_records.is_empty() and float(ride_records[-1].time_s) == seconds:
		ride_records[-1] = sample
	else:
		ride_records.append(sample)

func _confirm_demo_fit_export(with_gps: bool) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = String(TranslationServer.translate("EXPORT_TEST_EXPORT_SIMULATED_RIDE"))
	dialog.dialog_text = String(TranslationServer.translate("EXPORT_WARNING_THIS_FILE_CONTAINS_SIMULATED_POWER_CADENCE_AND_SPEED_NO_REAL_K"))
	dialog.ok_button_text = "EXPORT_SAVE_DEMO_FIT"
	dialog.cancel_button_text = "WORKOUT_EDITOR_CANCEL"
	add_child(dialog)
	dialog.confirmed.connect(func(): _export_strava_fit(with_gps, true))
	dialog.popup_centered(Vector2i(580, 220))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)

# Export FIT v1.0. Does not require Strava credentials, Python, or an online connection.
# The GPS coordinates are fictional; FIT indoor is the default/recommended export.
func _export_strava_fit(with_gps: bool, demo_confirmed: bool = false) -> void:
	if with_gps and not ride_activity_saved.is_empty() and FileAccess.file_exists(get_node("/root/ActivityUploads").store.path(ride_activity_saved, "fit")):
		var uploads := get_node("/root/ActivityUploads")
		var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if folder.is_empty(): folder = OS.get_user_data_dir().path_join("recordings")
		if DirAccess.make_dir_recursive_absolute(folder) != OK:
			_on_strava_status(tr("ACTIVITY_SAVE_FAILED")); return
		var destination := folder.path_join(ride_activity_saved + ".fit")
		var result: Error = uploads.store.export_fit(ride_activity_saved, destination)
		_on_strava_status(tr("ACTIVITY_EXPORTED") + " " + destination if result == OK else tr("ACTIVITY_SAVE_FAILED"))
		return
	var is_demo: bool = ride_records.size() < 2
	if is_demo and not demo_confirmed:
		_confirm_demo_fit_export(with_gps)
		return
	var export_records: Array[Dictionary] = demo_fit_records if is_demo else ride_records
	if export_records.size() < 2:
		recording_message = String(TranslationServer.translate("EXPORT_FIT_EXPORT_AT_LEAST_2_READINGS_REQUIRED_COMPLETE_A_DEMO_RACE_FIRST"))
		push_warning(recording_message)
		_refresh_fullscreen_results()
		return
	var old_path: String = fit_gps_export_path if with_gps else fit_export_path
	if old_path != "":
		recording_message = String(TranslationServer.translate("EXPORT_FIT_ALREADY_SAVED")) + old_path
		_refresh_fullscreen_results()
		return
	var folder: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if folder.is_empty():
		folder = OS.get_user_data_dir().path_join("recordings")
	var err: Error = DirAccess.make_dir_recursive_absolute(folder)
	if err != OK:
		recording_message = String(TranslationServer.translate("EXPORT_FIT_EXPORT_DESTINATION_DIRECTORY_UNAVAILABLE_D")) % err
		push_warning(recording_message)
		return
	var epoch: int = ride_start_unix
	if epoch <= 0:
		epoch = int(Time.get_unix_time_from_system() - float(export_records[-1]["time_s"]))
	var payload: PackedByteArray = preload("res://fit_export.gd").build(export_records, epoch, with_gps)
	if payload.is_empty():
		recording_message = String(TranslationServer.translate("EXPORT_FIT_EXPORT_INSUFFICIENT_DATA"))
		push_warning(recording_message)
		return
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var suffix: String = ("DEMO_virtual_gps" if with_gps else "DEMO_indoor") if is_demo else ("virtual_gps" if with_gps else "indoor")
	var path: String = folder.path_join("velodrome_250_%s_%s.fit" % [suffix, stamp])
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		recording_message = String(TranslationServer.translate("EXPORT_FIT_EXPORT_COULD_NOT_CREATE_FILE_D")) % FileAccess.get_open_error()
		push_warning(recording_message)
		return
	file.store_buffer(payload)
	file.close()
	if with_gps:
		fit_gps_export_path = path
	else:
		fit_export_path = path
	recording_message = (String(TranslationServer.translate("EXPORT_NOTE_SIMULATED_TEST_RIDE")) if is_demo else "") + String(TranslationServer.translate("EXPORT_FIT_SAVED_S_S")) % [suffix, path]
	print(recording_message)
	_refresh_fullscreen_results()

func _notification(what: int) -> void:
	if is_inside_tree() and get_viewport() == get_window(): window_notification(what)
	if what == NOTIFICATION_PREDELETE:
		trainer_control.close()
		_save_recording("exit")

func window_notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_look_back()
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if exit_menu != null: exit_menu.show_quit()
		return

func _show_results() -> void:
	var first_show: bool = not results_shown
	results_shown = true
	if result_panel == null:
		return
	result_panel.show()
	var rank := 1
	for i in range(1, rider_count):
		if finish_times[i] >= 0.0 and _race_better(i, 0):
			rank += 1
	var ordered: Array[int] = []
	for n in range(rider_count): ordered.append(n)
	ordered.sort_custom(func(a, b): return _race_better(a, b))
	var avg_speed: float = _race_length() / maxf(0.1, finish_times[0]) * 3.6
	var avg_power: float = player_power_integral / maxf(0.1, finish_times[0])
	var winner_gap_text := "+0.00 s" if rank == 1 else "--"
	if rank > 1 and not ordered.is_empty():
		var champion: int = ordered[0]
		if race_mode == 0 and scratch_rules.credits[champion] != scratch_rules.credits[0]:
			winner_gap_text = String(TranslationServer.translate("RACE_D_LAP_S_BEHIND")) % (scratch_rules.credits[champion] - scratch_rules.credits[0])
		elif finish_times[champion] >= 0.0:
			winner_gap_text = "+%.2f s" % (finish_times[0] - finish_times[champion])
	result_title.text = String(TranslationServer.translate("RACE_SPRINT_COMPLETED_PLACE_D_D")) % [rank, rider_count]
	var table := String(TranslationServer.translate("RESULT_FINISH_TIME_2F_S_AVG_SPEED_1F_KM_H_PEAK_SPEED_1F_KM_H_AVG_POWER_0F_W_P")) % [finish_times[0], avg_speed, player_speed_peak_kmh, avg_power, player_peak_watts, winner_gap_text]
	for pos in range(ordered.size()):
		var idx: int = ordered[pos]
		if finish_times[idx] >= 0.0:
			table += "%d. %-15s %.2f s\n" % [pos + 1, _rider_name(idx), finish_times[idx]]
		else:
			var gap_m: float = distances[idx] - distances[0]
			table += String(TranslationServer.translate("RESULT_D_15S_STILL_RACING_0F_M")) % [pos + 1, _rider_name(idx), gap_m]
	table += tr("RESULT_LAP_TIMES_TEXT")
	for idx in range(rider_count):
		table += "%s: " % _rider_name(idx)
		if lap_times[idx].is_empty():
			table += "--"
		else:
			for k in range(lap_times[idx].size()):
				table += "%d:%.2f  " % [k + 1, float(lap_times[idx][k])]
		table += "\n"
	result_body.text = table
	if first_show:
		result_graph.call("set_title", String(TranslationServer.translate("HUD_YOUR_POWER_OVER_D_M")) % int(_race_length()))
		result_graph.call("set_samples", player_samples, _race_length(), maxf(900.0, player_peak_watts * 1.05))

func _lean_debug_text() -> String:
	var on_bend: bool = _curve_factor(distances[0]) > 0.001
	return "BANK DEBUG: %s | offset %.1f m | lean %.1f deg" % ["BOCHT" if on_bend else "RECHT", _track_s(distances[0]), rad_to_deg(visual_rolls[0])]

func _ai_diagnostics_text() -> String:
	var uses_wprime: bool = race_mode in [0, 1, 2, 3, 8, SPRINT_MODE]
	var text: String = "\nAI: %d%% | CP / W-prime model X\n" % int(ai_difficulty) if uses_wprime else "\nAI: %d%% (80%% = beta.10)\nAI resterende inspanning (TT) / anaeroob\n" % int(ai_difficulty)
	for j in range(1, rider_count):
		# The reserve and its maximum must come from the same model, including
		# the rider's form and configured W-prime factor. Legacy capacities are
		# smaller and can otherwise turn a valid reserve into more than 100%.
		var reserve: float = x_ai.wprime[j] / maxf(1.0, x_ai.wmax[j]) if uses_wprime else (tt_effort_remaining if _profile(j) == 1 else ai_energy_j[j] / maxf(1.0, AI_CAPACITY_J[_profile(j)] * _form(j)))
		var energy_pct: int = roundi(100.0 * clampf(reserve, 0.0, 1.0))
		# Shared-model watts already include difficulty; display them once.
		var displayed_power: float = ai_power_w[j] if uses_wprime or _profile(j) == 1 else ai_power_w[j] * ai_difficulty / 80.0
		text += "%s: %d%%  %.0f W\n" % [_rider_name(j), energy_pct, displayed_power]
	return text

func _update_hud() -> void:
	omnium_race.update_hud(self)
	if race_overlay != null: race_overlay.set_keyboard_hints(keyboard_mapping, _keyboard_profile())
	if setup_panel != null and setup_panel.visible:
		setup_panel.footer_label.text = keyboard_mapping.menu_hint()
		setup_panel.update_bridge_status(trainer_seen, connected and trainer_ready, bridge_bind_error != OK, trainer_virtual)
		return
	var status := "KICKR LIVE" if connected else (String(TranslationServer.translate("HUD_KICKR_WAITING_FOR_DATA")) if trainer_seen else "DEMO (startpreset %.0f W)" % demo_launch_watts)
	if not connected and _power_hold_active():
		status = String(TranslationServer.translate("HUD_KICKR_SIGNAL_LOST_HOLDING_0F_W_D_S")) % [last_good_watts, ceili(DROPOUT_HOLD_SECONDS - (_now_s() - dropout_since))]
	var stage := "SPRINT!"
	if finished:
		stage = "FINISH!"
	elif start_state == "SETUP":
		stage = String(TranslationServer.translate("HUD_CHOOSE_AI_STRENGTH_AND_PRESS_START"))
	elif start_state == "WAIT_STOP":
		stage = String(TranslationServer.translate("HUD_WAITING_FOR_STANDSTILL")) if _start_requires_standstill() else String(TranslationServer.translate("HUD_READY_TO_START"))
	elif start_state == "COUNTDOWN":
		stage = String(TranslationServer.translate("HUD_START_IN_D")) % maxi(1, ceili(countdown))
	elif trainer_seen and not connected and _power_hold_active():
		stage = String(TranslationServer.translate("HUD_SIGNAL_LOST_CONTINUING_AT_0F_W")) % last_good_watts
	elif trainer_seen and not connected:
		stage = String(TranslationServer.translate("HUD_PAUSED_NO_KICKR_DATA"))
	elif not trainer_seen and boost_left > 0.0:
		stage = "1500 W BOOST! %.1f s" % boost_left
	elif not trainer_seen and recovery_left > 0.0:
		stage = String(TranslationServer.translate("HUD_BOOST_TAPER_1F_S")) % recovery_left
	hud.text = String(TranslationServer.translate("HUD_VELODROME_250_S_S_LAP_D_D_TIME_1F_S_0F_W_1F_KM_H_CADENCE_S_REMAINING_0")) % [status, stage, mini(race_laps, int(distances[0] / LAP) + 1), race_laps, clock, watts, speeds[0] * 3.6, "--" if cadence < 0 else str(roundi(cadence)), _race_length() - distances[0], player_lane + 1, LANES.size(), roundi(100.0 * _draft_drag_reduction(0))]
	if lap_notice != "" and clock < lap_notice_until:
		hud.text += "\n" + lap_notice
	var order: Array[int] = []
	for n in range(rider_count): order.append(n)
	order.sort_custom(func(a, b): return _race_better(a, b))
	var rows := String(TranslationServer.translate("HUD_SCRATCH_STANDINGS_RELATIVE_TO_YOU")) if race_mode == 0 else String(TranslationServer.translate("HUD_STANDINGS_RELATIVE_TO_YOU"))
	for i in range(order.size()):
		var racer: int = order[i]
		var gap: float = distances[racer] - distances[0]
		var gap_text: String = tr("RECORDS_YOU").to_upper() if racer == 0 else (String(TranslationServer.translate("HUD_0F_M_AHEAD")) % gap if gap >= 0.0 else String(TranslationServer.translate("HUD_0F_M_BEHIND")) % -gap)
		if race_mode == 0 and racer != 0 and scratch_rules.credits[racer] != scratch_rules.credits[0]:
			gap_text = String(TranslationServer.translate("HUD_D_LAP_S")) % (scratch_rules.credits[racer] - scratch_rules.credits[0])
		var finished_text: String = " | %.2f s" % finish_times[racer] if finish_times[racer] >= 0.0 else ""
		rows += "%d. %s  %s%s\n" % [i + 1, _rider_name(racer), gap_text, finished_text]
	rows += String(TranslationServer.translate("HUD_FINAL_LAP"))
	for j in range(rider_count):
		var n: int = lap_times[j].size()
		rows += "%s: %s\n" % [_rider_name(j), ("%d: %.2f s" % [n, float(lap_times[j][n - 1])]) if n > 0 else "--"]
	rows += _ai_diagnostics_text()
	rankings.text = rows
	minimap.set_progress(distances)
	# camera changes do not alter race state
	if arena != null:
		var board: Label3D = arena.get("board")
		if race_mode == 4 and board != null:
			board.text = "ACHTERVOLGING\n%s: %.0f m\n%s: %.0f m" % [_rider_name(0), distances[0], _rider_name(1), distances[1]]
		elif race_mode != 4 and arena.has_method("set_ranking"):
			arena.call("set_ranking", distances)
	# The original result panel is intentionally hidden during the finish replay.
	# All results move to the dedicated full-screen page after 10 seconds.
	if finished:
		var rank := 1
		for i in range(1, rider_count):
			if finish_times[i] >= 0.0 and _race_better(i, 0):
				rank += 1
		note.text = String(TranslationServer.translate("HUD_FINISH_PLACE_D_D_2F_S_S_R_RETRY")) % [rank, rider_count, finish_times[0], recording_message if recording_message != "" else String(TranslationServer.translate("HUD_DEMO_NO_REAL_RECORDING"))]
	elif start_state == "SETUP":
		note.text = "RACE_CHOOSE_THE_RACE_MODE_AI_STRENGTH_RIDERS_AND_LAPS"
	elif start_state == "WAIT_STOP":
		if not _start_requires_standstill():
			note.text = "RACE_YOU_MAY_KEEP_PEDALLING_WAIT_FOR_VALID_TRAINER_DATA" if trainer_seen else "RACE_READY_FOR_THE_LEAD_IN"
		elif trainer_seen and not connected:
			note.text = "RACE_KICKR_WAITING_FOR_FRESH_BLUETOOTH_DATA"
		elif trainer_seen and trainer_speed_kmh < 0.0:
			note.text = "RACE_KICKR_SPEED_UNAVAILABLE_START_BLOCKED"
		elif trainer_seen:
			note.text = String(TranslationServer.translate("RACE_STOP_PEDALLING_KICKR_MUST_REPORT_0_W_AND_0_KM_H_1F_KM_H")) % trainer_speed_kmh
		else:
			note.text = String(TranslationServer.translate("RACE_DEMO_0_W_0_KM_H_STARTING_POWER_0F_W_ARROW_KEYS")) % demo_launch_watts
	elif start_state == "COUNTDOWN":
		note.text = String(TranslationServer.translate("RACE_KEEP_PEDALLING_GENTLY_THE_LEAD_IN_BEGINS_AFTER_THE_COUNTDOWN")) if not _start_requires_standstill() else (String(TranslationServer.translate("RACE_REMAIN_STATIONARY_UNTIL_START")) if trainer_seen else String(TranslationServer.translate("RACE_START_FROM_STANDSTILL_0F_W_FROM_GO_ARROW_KEYS_CHANGE_PRESET")) % demo_launch_watts)
	else:
		note.text = String(TranslationServer.translate("RACE_KICKR_RECORDING_D_READINGS_P_SAVE")) % ride_records.size() if recording_active else (recording_message if recording_message != "" else (String(TranslationServer.translate("RACE_SPACE_ONE_OFF_ARCADE_BOOST")) if not boost_used and not trainer_seen else String(TranslationServer.translate("RACE_CHOOSE_YOUR_LINE_TACTICALLY_SPRINT_TO_THE_FINISH_P_SAVE_KICKR_RECORDIN"))))

	if start_state == "NEUTRAL":
		hud.text = String(TranslationServer.translate("RACE_NEUTRALISED_LAP_0F_W_1F_KM_H_S")) % [watts, speeds[0] * 3.6, neutral_start.notice(self)]
		note.text = "RACE_RACE_TIMING_AND_LAP_COUNTING_BEGIN_AT_THE_FLYING_START"
	if start_state == "RUN_UP":
		hud.text = String(TranslationServer.translate("RACE_LEAD_IN_LAP_0F_W_1F_KM_H_S")) % [watts, speeds[0] * 3.6, flying_start.notice(self)]
		note.text = "RACE_ACCELERATE_FOR_THE_FLYING_START_THE_CLOCK_STARTS_AT_GO"
	_update_compact_hud(order)

static func _gear_from_packet(packet: Dictionary) -> String:
	if packet.has("gear"):
		var value: Variant = _bridge_optional_integer(packet["gear"], 1, 12)
		return str(value) if value != null else "—"
	# Preserve legacy display-only gear labels when no canonical gear is present.
	var label: Variant = packet.get("gear_label")
	if label is String:
		var trimmed: String = label.strip_edges()
		return trimmed.left(16) if not trimmed.is_empty() else "—"
	return "—"

func _hud_leader_gap(order: Array[int]) -> String:
	if order.size() < 2:
		return String(TranslationServer.translate("RACE_HUD_LEADING"))
	var reference: int = order[1] if order[0] == 0 else order[0]
	var gap: float = distances[0] - distances[reference]
	var output: String = String(TranslationServer.translate("HUD_0F_M_AHEAD")) % gap if gap > 0.5 else (String(TranslationServer.translate("HUD_0F_M_BEHIND")) % -gap if gap < -0.5 else (String(TranslationServer.translate("RACE_HUD_LEADING")) if order[0] == 0 else String(TranslationServer.translate("HUD_0_M_BEHIND"))))
	# Distances already include travelled laps; never add lap credits a second time.
	if race_mode == 0 and scratch_rules.credits[0] != scratch_rules.credits[reference]:
		output += String(TranslationServer.translate("HUD_D_LAP")) % (scratch_rules.credits[0] - scratch_rules.credits[reference])
	return output

func _update_compact_hud(order: Array[int]) -> void:
	if race_overlay != null: _update_race_standings(order)
	if race_mode == 5:
		team_race.hud(self)
		return
	if race_overlay == null:
		return
	if race_mode in [0,1,8]: peloton_info = peloton_state.sample(distances, _lap_credits(), finish_times)
	var race_positions: Array[float] = _race_positions()
	if race_mode in [0, 1, 8]: order = _physical_order(race_positions)
	var physical_positions: Array[float] = []
	var names: Array[String] = []
	var gaps: Array[String] = []
	var colours: Array[Color] = []
	var palette := [Color("ffdc46"), Color("54d39b"), Color("52b5fa"), Color("ff7676")]
	for id in range(rider_count):
		physical_positions.append(_rider_distance(id, distances[id]))
		names.append(_rider_name(id))
		var delta: float = race_positions[id] - race_positions[0]
		var gap_text: String = tr("RECORDS_YOU").to_upper() if id == 0 else "%+d m" % roundi(delta)

		gaps.append(gap_text)
		var colour: Color = palette[id % palette.size()]
		if id < rider_kits.size():
			colour = Color.from_string(str(rider_kits[id].get("jersey_color", "")), colour)
		colours.append(colour)
	var notice := ""
	if start_state == "WAIT_STOP":
		notice = String(TranslationServer.translate("RACE_STOP_PEDALLING_TO_START_THE_COUNTDOWN")) if trainer_seen else String(TranslationServer.translate("RACE_READY_TO_START_DEMO"))
		if not _start_requires_standstill(): notice = String(TranslationServer.translate("RACE_YOU_MAY_KEEP_PEDALLING_READY_FOR_THE_LEAD_IN"))
		if trainer_seen and (not connected or trainer_speed_kmh < 0.0):
			notice = String(TranslationServer.translate("RACE_WAITING_FOR_VALID_TRAINER_DATA"))
	elif start_state == "COUNTDOWN":
		notice = (String(TranslationServer.translate("RACE_REMAIN_STATIONARY_START_IN_D")) if _start_requires_standstill() else String(TranslationServer.translate("RACE_YOU_MAY_KEEP_PEDALLING_START_IN_D"))) % maxi(1, ceili(countdown))
	elif trainer_seen and not connected and not finished:
		notice = String(TranslationServer.translate("RACE_TRAINER_CONNECTION_INTERRUPTED_POWER_TEMPORARILY_HELD")) if _power_hold_active() else String(TranslationServer.translate("RACE_RACE_PAUSED_WAITING_FOR_TRAINER_CONNECTION"))
	elif finished:
		notice = "Finish · %.2f s" % finish_times[0]
	if race_mode == 2 and start_state == "RACING" and not finished:
		var remaining_count: int = elimination_rules.remaining_count()
		var head_rear := -INF
		for i in range(rider_count):
			if finish_times[i] < 0.0: head_rear = maxf(head_rear, distances[i] - REAR_TRAILING_EDGE_M)
		var remaining_m := maxf(0.0, elimination_rules.next_line_m - head_rear)
		notice = String(TranslationServer.translate("RACE_D_RIDERS_ELIMINATION_IN_0F_M")) % [remaining_count, remaining_m] if remaining_count > 2 else String(TranslationServer.translate("RACE_FINAL_LAST_TWO_RIDERS"))
		if remaining_count > 2 and remaining_m > 0.0 and remaining_m <= LAP:
			notice += " · " + tr("RACE_ELIMINATION_NEXT_CROSSING")
	if _now_s() < name_view_notice_until: notice = String(TranslationServer.translate("HUD_V_RIDER_NAMES")) + [String(TranslationServer.translate("COMMON_AUTO")), String(TranslationServer.translate("COMMON_ON")), String(TranslationServer.translate("COMMON_OFF"))][rider_name_mode]
	if clock < race_event_until: notice = race_event_message
	if start_state == "NEUTRAL" and (not trainer_seen or connected or _power_hold_active()): notice = neutral_start.notice(self)
	if race_mode == 3 and start_state == "RACING" and keirin.phase == "PACED": notice = String(TranslationServer.translate("RACE_DERNY_1F_KM_H_LEAVES_AFTER_3_LAPS" if sprint_event.is_empty() else "SPRINT_OMNIUM_DERNY_NOTICE")) % [keirin.speed*3.6, int(ceil(maxf(0.0, keirin.EXIT_M - keirin.distance)))]
	if start_state == "RUN_UP" and (not trainer_seen or connected or _power_hold_active()):
		notice = flying_start.notice(self)
		if race_mode == FLYING_LAP_MODE and flying_lap_with_leadout:
			var key: String = keyboard_mapping.caption(_keyboard_profile(), "madison_grab")
			var guidance: String = flying_lap_leadout.notice(key)
			if not guidance.is_empty(): notice += "\n" + guidance
	var effort := _elimination_player_effort()
	if effort > 0.0:
		if not notice.is_empty(): notice += "\n"
		notice += tr("HUD_ELIMINATION_PUSH_EFFORT") % [EliminationPush.POWER_W, effort]
	var shown_seconds: float = finish_times[0] if finish_times[0] >= 0.0 else clock
	var markers: Array[float] = [_rider_distance(0, 0.0)]
	if race_mode == 4:
		markers.append(_rider_distance(1, 0.0))
	minimap.set("start_lines", markers)
	var pursuit_lap_pair: Array[float] = [-1.0, -1.0]
	var pursuit_delta := 0.0
	var pursuit_live_gap: Variant = null
	var pursuit_stats_pair: Array = [{}, {}]
	if race_mode == 4:
		# First arrival selects the checkpoint; the other time stays empty.
		var latest: int = maxi(pursuit_half_crossings[0].size(), pursuit_half_crossings[1].size())
		if latest > 0:
			for i in range(2):
				if pursuit_half_crossings[i].size() == latest:
					var prior: float = float(pursuit_half_crossings[i][latest - 2]) if latest > 1 else 0.0
					pursuit_lap_pair[i] = float(pursuit_half_crossings[i][latest - 1]) - prior
					if pursuit_half_stats[i].size() >= latest:
						pursuit_stats_pair[i] = pursuit_half_stats[i][latest - 1]
			var first: int = 0 if pursuit_half_crossings[0].size() == latest else 1
			var first_time: float = float(pursuit_half_crossings[first][latest - 1])
			if pursuit_half_crossings[0].size() == latest and pursuit_half_crossings[1].size() == latest:
				pursuit_live_gap = float(pursuit_half_crossings[1][latest - 1]) - float(pursuit_half_crossings[0][latest - 1])
			else:
				pursuit_live_gap = maxf(0.0, clock - first_time) * (1.0 if first == 0 else -1.0)
			pursuit_delta = -float(pursuit_live_gap)

	race_overlay.update_race({"run_up": start_state == "RUN_UP", "flying_lap": race_mode in [FLYING_LAP_MODE, FLYING_200_MODE], "solo_start_type": time_trial_start_type, "neutralised": start_state == "NEUTRAL", "solo_time_trial": race_mode in [7, FLYING_LAP_MODE, FLYING_200_MODE], "solo_crossings": pursuit_half_crossings[0], "solo_reference": time_trial_reference, "solo_reference_kind": time_trial_reference_kind, "solo_distance_m": _race_length(), "solo_remaining_m": maxf(0.0, _race_length() - distances[0]), "elimination": race_mode == 2, "eliminated": elimination_rules.eliminated if race_mode == 2 else [], "off_track": range(rider_count).filter(func(i: int) -> bool: return finish_times[i] >= 0.0) if race_mode == 2 else [], "omnium": omnium_race.enabled() or not _sprint_standings.is_empty(), "event": _sprint_omnium_event(), "points_race": race_mode in [1, 8], "race_positions": race_positions if race_mode in [0,1,8] else [], "peloton": peloton_info, "peloton_gap": PelotonState.gap_text(race_positions[0], peloton_info) if race_mode in [0,1,8] else "","pursuit_live_gap": pursuit_live_gap, "pursuit_stats": pursuit_stats_pair, "pursuit": race_mode == 4, "team_half_crossings": pursuit_half_crossings[0], "opponent_half_crossings": pursuit_half_crossings[1], "pursuit_laps": pursuit_lap_pair, "pursuit_split_delta": pursuit_delta, "pursuit_opponent": _rider_name(1) if pursuit_replay.is_empty() else str(pursuit_replay.get("name", "")), "pursuit_countries": _pursuit_countries(), "draft_enabled": race_mode not in [4, 5, 7, FLYING_LAP_MODE, FLYING_200_MODE] or _controls_flying_lap_leadout(), "speed_kmh": speeds[0] * 3.6, "draft_reduction": _draft_drag_reduction(0), "draft_max": SCRATCH_DRAFT_MAX_DRAG_REDUCTION if race_mode in [0, 1, 3, 8, SPRINT_MODE, FLYING_LAP_MODE] else DRAFT_MAX_DRAG_REDUCTION, "watts": watts, "gear": trainer_gear if connected else "—", "pc_control": not trainer_seen, "pc_energy_fraction": _pc_energy_fraction(), "pc_delivered_watts": pc_delivered_watts, "pc_power_limit_watts": pc_power_limit_watts, "heart_rate_bpm": trainer_heart_rate_bpm, "cadence_rpm": cadence if cadence >= 0.0 and connected else null, "lap_credit": _lap_credits()[0] if race_mode in [0, 1, 8] else 0, "lap": _hud_race_lap(), "laps": race_laps, "seconds": shown_seconds, "position": order.find(0) + 1, "count": elimination_rules.remaining_count() if race_mode == 2 and not omnium_race.enabled() else rider_count, "leader_gap": PelotonState.gap_text(race_positions[0], peloton_info) if race_mode in [0,1,8] else (_hud_elimination_gap() if race_mode == 2 else _hud_leader_gap(order)), "order": order, "distances": physical_positions, "names": names, "gaps": gaps, "colours": colours, "notice": notice})

func _result_cell(value: String, tint: Color, bg: Color, width: float, right: bool = false, header: bool = false) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 51 if not header else 43)
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_content_margin_all(7)
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", style)
	finish_table.add_child(panel)
	var label := Label.new()
	label.text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_size_override("font_size", 20 if not header else 16)
	label.custom_minimum_size.x = width - 14
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.tooltip_text = value
	label.add_theme_color_override("font_color", tint)
	panel.add_child(label)

func _result_rider_cell(rider: int, tint: Color, bg: Color, width: float) -> void:
	_result_cell(_rider_name(rider), tint, bg, width)
	if not omnium_race.enabled(): return
	var panel: Node = finish_table.get_child(finish_table.get_child_count() - 1)
	var name_label: Label = panel.get_child(0)
	panel.remove_child(name_label)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var flag := TextureRect.new()
	flag.texture = preload("res://national_flags.gd").texture(String(rider_identities[rider].country))
	flag.custom_minimum_size = Vector2(26, 18)
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(flag)
	name_label.custom_minimum_size.x = maxf(0.0, width - 48)
	row.add_child(name_label)

func _continue_omnium() -> void:
	if not omnium_race.enabled() or omnium_studio.running(): return
	if not omnium_race.committed and not omnium_race.manager.state.active.is_empty(): return
	var completed := {}
	if omnium_race.committed and omnium_race.discipline() == "points":
		for tournament in omnium_race.manager.state.archive:
			if tournament.id == omnium_race.context.id: completed = tournament.duplicate(true)
	if omnium_race.committed:
		var raced: Dictionary = completed if not completed.is_empty() else omnium_race.manager.state.active.duplicate(true)
		if omnium_studio.after(self, raced, omnium_race.discipline(), _reset.bind(completed)): return
	_reset(completed)

func _leave_result_page() -> void:
	if omnium_race.enabled(): _continue_omnium()
	else: exit_menu.show_results_leave()

func _update_result_navigation() -> void:
	if finish_overlay == null: return
	var in_omnium: bool = omnium_race.enabled()
	var ready: bool = not in_omnium or omnium_race.committed or omnium_race.manager.state.active.is_empty()
	var again := finish_overlay.find_child("ReplayRaceButton", true, false) as Button
	var back := finish_overlay.find_child("MainMenuButton", true, false) as Button
	if again != null:
		again.text = "MAIN_CONTINUE_OMNIUM" if in_omnium else "MAIN_RACE_AGAIN"
		again.disabled = not ready
		again.tooltip_text = "" if ready else String(TranslationServer.translate("MAIN_THE_FULL_RESULTS_ARE_STILL_BEING_CALCULATED"))
	if back != null:
		back.text = "RACE_MENU_OMNIUM" if in_omnium else "RACE_MENU_MAIN_MENU"
		back.disabled = not ready
		back.tooltip_text = "" if ready else String(TranslationServer.translate("MAIN_THE_FULL_RESULTS_ARE_STILL_BEING_CALCULATED"))

func _refresh_fullscreen_results() -> void:
	if not results_completion.refresh_due(self): return
	omnium_race.sample(self)
	_update_result_navigation()
	if omnium_race.enabled() and not omnium_race.error.is_empty(): recording_message = omnium_race.error
	if finish_overlay != null and finish_overlay.visible: results_completion.start(self)
	if finish_table != null:
		if race_mode == 8: finish_table.columns = 5
		if race_mode != 1 and finish_table.has_meta("points_result_key"): finish_table.remove_meta("points_result_key")
	if finish_photo_rect != null: finish_photo_rect.get_parent().get_parent().visible = finish_photo_rect.texture != null
	#if race_mode == 1:
	#	preload("res://points_presentation.gd").results(self)
	if race_mode in [1, 8]:
		(preload("res://tempo_presentation.gd") if race_mode == 8 else (preload("res://omnium/omnium_points_presentation.gd") if omnium_race.enabled() else preload("res://points_presentation.gd"))).results(self)
		return
	if race_mode == 5:
		team_race.results(self)
		return
	if finish_results == null or finish_table == null:
		return
	var ordered: Array[int] = []
	for n in range(rider_count): ordered.append(n)
	ordered.sort_custom(func(a: int, b: int) -> bool: return _race_better(a, b))
	var player_place: int = ordered.find(0) + 1
	finish_heading.text = String(TranslationServer.translate("RESULT_TIME_TRIAL")) % int(_race_length()) if race_mode == 7 else String(TranslationServer.translate("RESULT_PURSUIT_D_KM")) % int(_race_length() / 1000.0) if race_mode == 4 else (String(TranslationServer.translate("RESULT_KEIRIN_RESULTS")) if race_mode == 3 else (String(TranslationServer.translate("RESULT_ELIMINATION_RACE_RESULTS")) if race_mode == 2 else String(TranslationServer.translate("RESULT_SCRATCH_RACE_RESULTS"))))
	if race_mode == FLYING_LAP_MODE: finish_heading.text = "FLYING_LAP_TITLE"
	if race_mode == FLYING_200_MODE: finish_heading.text = "FLYING_200_TITLE"
	if race_mode == SPRINT_MODE: finish_heading.text = "SPRINT_RESULTS"
	if omnium_race.enabled(): finish_heading.text = "Omnium · " + tr(finish_heading.text)
	if finish_subtitle != null:
		finish_subtitle.text = (String(TranslationServer.translate("RESULT_FLYING_START_125_M_SPLITS")) if time_trial_start_type == "flying" else String(TranslationServer.translate("RESULT_STANDING_START_125_M_SPLITS"))) if race_mode == 7 else String(TranslationServer.translate("RESULT_YOUR_TIME_AND_OPPONENT")) if race_mode == 4 else String(TranslationServer.translate("MAIN_OFFICIAL_RACE_RESULTS"))
		if race_mode == FLYING_LAP_MODE:
			finish_subtitle.text = "FLYING_LAP_LEADOUT" if flying_lap_with_leadout else "FLYING_LAP_SOLO"
	if pursuit_save_box != null:
		pursuit_save_box.visible = race_mode == 4 and finish_times[0] >= 0.0
	finish_badge.text = "#%d / %d" % [player_place, rider_count]
	var complete: bool = _all_riders_finished()
	var status := String(TranslationServer.translate("MAIN_ALL_RIDERS_FINISHED")) if complete else String(TranslationServer.translate("RESULT_RIDERS_STILL_RACING_RESULTS_UPDATE_AUTOMATICALLY"))
	if results_completion.active and not complete:
		var classified := 0
		for end_time in finish_times:
			if end_time >= 0.0: classified += 1
		status = String(TranslationServer.translate("RESULT_RESULTS_BEING_CALCULATED_AT_ACCELERATED_SPEED_D_D_RIDERS_FINISHED")) % [classified, rider_count]
	if race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]:
		finish_badge.text = "%.3f s" % finish_times[0]
		status = tr("FLYING_LAP_NEW_RECORD") if flying_lap_new_record else ""
	var summary: String = String(TranslationServer.translate("RESULT_YOUR_TIME_S_AVG_POWER_0F_W_PEAK_0F_W_S")) % [preload("res://omnium/omnium_results.gd").clock(finish_times[0]) if finish_times[0] >= 0.0 else String(TranslationServer.translate("RESULT_STILL_RACING")), player_power_integral / maxf(0.1, finish_times[0]), player_peak_watts, status]
	if omnium_race.enabled():
		var omnium_scores := preload("res://omnium/omnium_scoring.gd")
		var earned: int = omnium_scores.place_points(player_place)
		var previous: Dictionary = omnium_scores.totals(omnium_race.context.riders, omnium_race.context.results)
		summary += String(TranslationServer.translate("RESULT_OMNIUM_D_POINTS_TOTAL_D_S")) % [earned, int(previous[rider_identities[0].id]) + earned, "opgeslagen" if omnium_race.committed else "voorlopig"]
	if race_mode == 0 and not scratch_rules.events.is_empty():
		var gains := 0
		for event in scratch_rules.events:
			if event.get("kind", "") == "gain":
				gains += 1
		summary += "\nRondewinsten: %d" % gains
	if strava_export_path != "":
		summary += String(TranslationServer.translate("EXPORT_TCX_SAVED_IN_RECORDINGS_FOLDER"))
	if fit_export_path != "":
		summary += String(TranslationServer.translate("EXPORT_INDOOR_FIT_SAVED_IN_DOWNLOADS"))
	if fit_gps_export_path != "":
		summary += String(TranslationServer.translate("EXPORT_GPS_FIT_SAVED_IN_DOWNLOADS"))
	if recording_message != "":
		summary += "\n" + recording_message
	finish_results.text = summary
	for child in finish_table.get_children():
		finish_table.remove_child(child)
		child.queue_free()
	var white := MenuSkin.INK
	var gold := MenuSkin.INK
	var header_bg := MenuSkin.PALE
	_result_cell(String(TranslationServer.translate("RESULT_PLACE")), gold, header_bg, 54, false, true)
	_result_cell(String(TranslationServer.translate("SETTINGS_RIDER")), gold, header_bg, 205, false, true)
	var omnium_scratch: bool = omnium_race.enabled() and race_mode == 0
	_result_cell(String(TranslationServer.translate("MAIN_TIME_GAP")), gold, header_bg, 180, true, true)
	if omnium_race.enabled(): _result_cell(String(TranslationServer.translate("OMNIUM_OMNIUM_POINTS")), gold, header_bg, 130, true, true)
	if race_mode not in [0,2]: _result_cell(String(TranslationServer.translate("HUD_LAP_TIMES")), gold, header_bg, 300, false, true)
	finish_table.columns = finish_table.get_child_count()
	var leader_time: float = -1.0
	for index in ordered:
		if finish_times[index] >= 0.0:
			leader_time = finish_times[index]
			break
	var rider_colors: Array[Color] = [MenuSkin.INK, MenuSkin.INK, MenuSkin.INK, MenuSkin.INK]
	for rank in range(ordered.size()):
		var rider: int = ordered[rank]
		var row_bg: Color = MenuSkin.GOLD if rank == 0 else (MenuSkin.PAPER if rank % 2 == 0 else MenuSkin.IVORY)
		var display_time: String = preload("res://omnium/omnium_results.gd").clock(finish_times[rider]) if finish_times[rider] >= 0.0 else String(TranslationServer.translate("RESULT_STILL_RACING"))
		if race_mode == 0 and scratch_rules.credits[rider] != 0:
			display_time += String(TranslationServer.translate("RESULT_D_LAP")) % scratch_rules.credits[rider]
		var gap: String = "+" + preload("res://omnium/omnium_results.gd").clock(maxf(0.0, finish_times[rider] - leader_time)) if finish_times[rider] >= 0.0 and leader_time >= 0.0 else "--"
		if race_mode == 0 and not ordered.is_empty():
			var leader_credit: int = scratch_rules.credits[ordered[0]]
			if scratch_rules.credits[rider] != leader_credit:
				gap = String(TranslationServer.translate("RESULT_D_LAP_S")) % (leader_credit - scratch_rules.credits[rider])
		if rank == 0:
			gap = "SOLO" if race_mode in [7, FLYING_LAP_MODE, FLYING_200_MODE] else String(TranslationServer.translate("RESULT_WINNER"))
		var laps_display := ""
		for lap in range(lap_times[rider].size()):
			if lap > 0:
				laps_display += "  |  "
			laps_display += "%d: %s" % [lap + 1, preload("res://omnium/omnium_results.gd").clock(float(lap_times[rider][lap]))]
		if laps_display == "":
			laps_display = "--"
		_result_cell("%d" % (rank + 1), gold if rank == 0 else white, row_bg, 54)
		_result_rider_cell(rider, rider_colors[_profile(rider)], row_bg, 205)
		if omnium_scratch:
			display_time = preload("res://omnium/omnium_results.gd").scratch_time(rider, ordered, finish_times, scratch_rules.credits)
		if not omnium_scratch and rank > 0: display_time = gap
		_result_cell(display_time, white, row_bg, 180, true)
		if omnium_race.enabled(): _result_cell(str(preload("res://omnium/omnium_scoring.gd").place_points(rank + 1)), white, row_bg, 130, true)
		if race_mode not in [0,2]: _result_cell(laps_display, white, row_bg, 300)

func _rider_distance(rider: int, progress: float) -> float:
	if race_mode == FLYING_200_MODE:
		var offset := FLYING_200_M if start_state == "RACING" else FLYING_200_M + _flying_run_up_length()
		return progress + fposmod(-offset, LAP)
	if race_mode == 5:
		return progress + PURSUIT_START_M + float(rider / team_size) * LAP * 0.5
	return progress + PURSUIT_START_M + float(rider) * LAP * 0.5 if race_mode == 4 else (progress + PURSUIT_START_M if race_mode == 7 else progress)

func _flying_run_up_length() -> float:
	if race_mode == FLYING_200_MODE:
		return LAP * (3.5 if LAP < 333.333 else 2.0) - FLYING_200_M
	return flying_start.lap_run_up_length(LAP)

func _prepare_flying_lap() -> void:
	flying_closing_crossing = -1.0
	time_trial_start_type = "flying"
	time_trial_reference_kind = "none"
	time_trial_reference = {}
	_prepare_pursuit({}, 0.0)
	if race_mode == FLYING_LAP_MODE and flying_lap_with_leadout:
		flying_lap_leadout.prepare(self)
	elif race_mode == FLYING_200_MODE and setup_panel != null:
		_show_flying_200_line()

func _show_flying_200_line() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(12):
		var inside := lerpf(TRACK_EDGE, TRACK_OUTER_EDGE, i / 12.0)
		var outside := lerpf(TRACK_EDGE, TRACK_OUTER_EDGE, (i + 1) / 12.0)
		var vertices := [_at(-FLYING_200_M - 0.03, inside), _at(-FLYING_200_M - 0.03, outside),
			_at(-FLYING_200_M + 0.03, outside), _at(-FLYING_200_M + 0.03, inside)]
		for index in [0, 1, 2, 0, 2, 3]:
			surface.add_vertex(vertices[index] + Vector3.UP * 0.012)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("efe7d1")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	flying_200_line = MeshInstance3D.new()
	flying_200_line.name = "Flying200TimingLine"
	flying_200_line.mesh = surface.commit()
	flying_200_line.material_override = material
	add_child(flying_200_line)

func _prepare_pursuit(replay: Dictionary, cp: float) -> void:
	performance_context.clear()
	performance_id = ride_activity_id if not ride_activity_id.is_empty() else Crypto.new().generate_random_bytes(12).hex_encode()
	performance_recorded = false
	pursuit_half_crossings = [[], []]
	pursuit_half_stats = [[], []]
	pursuit_energy.assign([0.0, 0.0])
	pursuit_crossing_energy.assign([0.0, 0.0])
	pursuit_replay = replay.duplicate(true)
	pursuit_trace.clear()
	pursuit_trace.append({"t": 0.0, "d": 0.0, "p": 0.0, "lane": LANES[0]})
	pursuit_saved_id = ""
	baseline_speed = 0.0
	boost_left = 0.0
	recovery_left = 0.0
	pursuit_pacer = PursuitPacer.new()
	if pursuit_replay.is_empty() and race_mode not in [7, FLYING_LAP_MODE, FLYING_200_MODE]:
		if not pursuit_opponent_config.is_empty():
			pursuit_pacer.wprime_j = float(pursuit_opponent_config.get("w_prime_j", 20000.0))
			pursuit_pacer.max_power_w = float(pursuit_opponent_config.get("max_power_w", 800.0))
		pursuit_pacer.difficulty_percent = pursuit_opponent_percent
		pursuit_pacer.start_sprint_allowed = race_mode == 4
		pursuit_pacer.prepare(self, _race_length(), cp, _rider_distance(1, 0.0), LANES[0])
		rider_names[1] = String(pursuit_opponent_config.get("name", "AI-tegenstander"))
	elif not pursuit_replay.is_empty():
		rider_names[1] = "Rit: " + String(pursuit_replay["name"]).left(24)
	if bikes.size() > 1 and bikes[1].get_child_count() > 1:
		bikes[1].get_child(1).text = _rider_name(1)
	if pursuit_save_box != null:
		pursuit_save_box.hide()
		pursuit_save_name.text = ""
		pursuit_save_button.disabled = false
		pursuit_save_status.text = "RESULT_SAVE_THIS_RIDE_TO_RACE_AGAINST_IT_LATER"

func _pursuit_move_lanes(dt: float) -> Array[float]:
	var heights: Array[float] = [0.0, 0.0]
	var position: float = _rider_distance(0, distances[0])
	var previous: float = _at(position, lane_offsets[0]).y
	lane_offsets[0] = move_toward(lane_offsets[0], LANES[player_lane], LANE_CHANGE_MPS * dt)
	heights[0] = _at(position, lane_offsets[0]).y - previous
	# The opponent is always on the lowest line, including saved-ride playback.
	if race_mode == 4:
		lane_offsets[1] = LANES[0]
		ai_lane_targets[1] = LANES[0]
	return heights

func _record_pursuit_sample(seconds: float, distance: float, force: bool = false) -> void:
	if not force and seconds - float(pursuit_trace[-1]["t"]) < 0.2:
		return
	var sample := {"t": seconds, "d": distance, "p": maxf(0.0, watts), "lane": lane_offsets[0]}
	if seconds > float(pursuit_trace[-1]["t"]) + 0.000001:
		pursuit_trace.append(sample)

func _register_pursuit_half_crossings(rider: int, previous: float, step: float, dt: float, power: float) -> void:
	if step <= 0.0:
		pursuit_energy[rider] += power * dt
		return
	var next: int = pursuit_half_crossings[rider].size() + 1
	while next <= race_laps * 2 and float(next) * LAP * 0.5 <= previous + step + 0.000001:
		var line_distance: float = float(next) * LAP * 0.5
		var crossing: float
		if rider == 1 and not pursuit_replay.is_empty():
			crossing = PursuitRecords.time_at_distance(pursuit_replay, line_distance)
		else:
			crossing = clock - dt + dt * clampf((line_distance - previous) / step, 0.0, 1.0)
		var prior: float = float(pursuit_half_crossings[rider][-1]) if not pursuit_half_crossings[rider].is_empty() else 0.0
		var elapsed: float = maxf(0.000001, crossing - prior)
		var energy_at_line: float = pursuit_energy[rider] + power * clampf(crossing - (clock - dt), 0.0, dt)
		var segment_energy: float = energy_at_line - pursuit_crossing_energy[rider]
		if rider == 1 and not pursuit_replay.is_empty():
			segment_energy = _pursuit_replay_energy(prior, crossing)
		pursuit_crossing_energy[rider] = energy_at_line
		pursuit_half_stats[rider].append({"kmh": LAP * 0.5 / elapsed * 3.6, "watts": segment_energy / elapsed})
		pursuit_half_crossings[rider].append(crossing)
		next += 1
	var active_dt: float = dt
	if previous + step >= _race_length():
		active_dt *= clampf((_race_length() - previous) / step, 0.0, 1.0)
	pursuit_energy[rider] += power * active_dt

func _pursuit_replay_energy(start: float, end: float) -> float:
	# Integrate the saved piecewise-linear wattage, including partial samples.
	var energy := 0.0
	var samples: Array = pursuit_replay["samples"]
	for j in range(1, samples.size()):
		var a: Dictionary = samples[j - 1]
		var z: Dictionary = samples[j]
		var left: float = maxf(start, float(a["t"]))
		var right: float = minf(end, float(z["t"]))
		if right <= left:
			continue
		var span: float = float(z["t"]) - float(a["t"])
		var pa: float = lerpf(float(a["p"]), float(z["p"]), (left - float(a["t"])) / span)
		var pb: float = lerpf(float(a["p"]), float(z["p"]), (right - float(a["t"])) / span)
		energy += (pa + pb) * 0.5 * (right - left)
		if right >= end:
			break
	return energy

func _update_pursuit(dt: float) -> void:
	if dt <= 0.0:
		return
	boost_left = 0.0
	recovery_left = 0.0
	var previous_lanes: Array[float] = lane_offsets.duplicate()
	var lateral_height: Array[float] = _pursuit_move_lanes(dt)
	draft_strengths.fill(0.0)
	draft_leaders.fill(-1)
	var player_actual_power: float = _pc_power(dt)
	var new_finisher := false
	for i in range(1 if race_mode in [7, FLYING_LAP_MODE, FLYING_200_MODE] else 2):
		if finish_times[i] >= 0.0:
			continue
		var previous: float = distances[i]
		var power: float = player_actual_power if i == 0 else 0.0
		var step: float
		var end_time: float = clock
		if i == 1 and not pursuit_replay.is_empty():
			var sample: Dictionary = PursuitRecords.at_time(pursuit_replay, clock)
			step = maxf(0.0, float(sample["d"]) - previous)
			speeds[i] = float(sample["speed"]) * _path_metric(_rider_distance(i, float(sample["d"])), LANES[0])
			power = sample["p"]
			while lap_times[i].size() < race_laps and float(lap_times[i].size() + 1) * LAP <= float(sample["d"]) + 0.00001:
				var crossing: float = PursuitRecords.time_at_distance(pursuit_replay, float(lap_times[i].size() + 1) * LAP)
				lap_times[i].append(crossing - last_lap_crossing[i])
				last_lap_crossing[i] = crossing
			if clock >= float(pursuit_replay["time_s"]):
				end_time = float(pursuit_replay["time_s"])
		else:
			if i == 1:
				power = pursuit_pacer.power(dt)
			var result: Dictionary = PursuitPacer.advance(self, previous, speeds[i], power, dt, lane_offsets[i], _rider_distance(i, 0.0), lateral_height[i], absf(lane_offsets[i] - previous_lanes[i]))
			speeds[i] = result["speed"]
			step = result["step"]
			if race_mode == FLYING_200_MODE:
				var origin := _rider_distance(i, 0.0)
				var line := (floorf((previous + origin) / LAP) + 1.0) * LAP - origin
				if line <= minf(previous + step, _race_length()) + 0.000001:
					var crossing := clock - dt + dt * clampf((line - previous) / maxf(step, 0.000001), 0.0, 1.0)
					lap_times[i].append(crossing - last_lap_crossing[i])
					last_lap_crossing[i] = crossing
			else:
				_register_lap_crossings(i, previous, step, dt)
			if race_mode in [FLYING_LAP_MODE, FLYING_200_MODE] and flying_closing_crossing < 0.0:
				var split_distance := 100.0 if race_mode == FLYING_200_MODE or LAP <= 200.0 else 200.0
				var split_at := _race_length() - split_distance
				if previous < split_at and previous + step >= split_at:
					flying_closing_crossing = clock - dt + dt * (split_at - previous) / maxf(step, 0.000001)
			if previous + step >= _race_length():
				end_time = clock - dt + dt * (_race_length() - previous) / maxf(step, 0.000001)
		if i > 0: ai_power_w[i] = power
		_register_pursuit_half_crossings(i, previous, step, dt, power)
		distances[i] = minf(_race_length(), previous + step)
		var crossed: bool = distances[i] >= _race_length() - 0.000001
		if crossed:
			distances[i] = _race_length()
		if i == 0:
			baseline_speed = speeds[i]
			player_power_integral += power * (maxf(0.0, end_time - (clock - dt)) if crossed else dt)
			player_peak_watts = maxf(player_peak_watts, power)
			player_speed_peak_kmh = maxf(player_speed_peak_kmh, speeds[i] * 3.6)
			if player_samples.is_empty() or distances[i] - player_samples[-1].x >= 2.5 or crossed:
				player_samples.append(Vector2(distances[i], power))
			_record_pursuit_sample(end_time if crossed else clock, distances[i], crossed)
			if crossed and race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]:
				clock = end_time
				_capture_flying_lap_boundary()
			if not trainer_seen:
				_capture_demo_fit_sample()
		else:
			ai_power_w[i] = power
			ai_energy_j[i] = pursuit_pacer.reserve_j
			tt_effort_remaining = pursuit_pacer.reserve_j / maxf(1.0, pursuit_pacer.capacity_j)
		if crossed:
			finish_times[i] = end_time
			coast_distances[i] = _race_length()
			coast_speeds[i] = speeds[i]
			new_finisher = true
	if new_finisher and sprint_event.is_empty():
		_take_finish_photo(_winner_index())
	if finish_times[0] >= 0.0 and not finished:
		if race_mode == 7:
			if ride_activity_id.is_empty() and sprint_event.is_empty():
				time_trial_records.add(roundi(_race_length()), finish_times[0], pursuit_half_crossings[0], time_trial_start_type, venue.id)
		elif race_mode == FLYING_200_MODE and sprint_event.is_empty():
			if not trainer_seen or setup_panel == null:
				flying_lap_new_record = flying_200_records.record(venue.id, false, finish_times[0])
			else:
				var previous: float = setup_panel.best_flying_lap(venue.id, false, "physical" if _ride_control_mode() == "trainer" else _ride_power_source(), FLYING_200_MODE)
				flying_lap_new_record = previous <= 0.0 or finish_times[0] < previous
		elif race_mode == FLYING_LAP_MODE and sprint_event.is_empty():
			if setup_panel == null:
				flying_lap_new_record = flying_lap_records.record(venue.id, flying_lap_with_leadout, finish_times[0])
			else:
				var previous: float = setup_panel.best_flying_lap(venue.id, flying_lap_with_leadout, "physical" if _ride_control_mode() == "trainer" else _ride_power_source())
				flying_lap_new_record = previous <= 0.0 or finish_times[0] < previous
		elif sprint_event.is_empty():
			_register_performance()
		finished = true
		running = false
		finish_elapsed = 0.0
		_save_recording("finish")

func _save_pursuit_ride() -> void:
	if race_mode not in [4, 5] or finish_times[0] < 0.0 or not pursuit_saved_id.is_empty():
		return
	var metadata := performance_context.duplicate(true)
	metadata["performance_id"] = performance_context.get("id", "")
	var result: Dictionary = (team_library if race_mode == 5 else pursuit_library).save(pursuit_save_name.text, int(_race_length()), finish_times[0], pursuit_trace, metadata)
	if result.has("error"):
		pursuit_save_status.text = result["error"]
		return
	pursuit_saved_id = result["id"]
	pursuit_save_status.text = String(TranslationServer.translate("RESULT_SAVED_S_AVAILABLE_AS_AN_OPPONENT_AT_THIS_DISTANCE")) % result["name"]
	pursuit_save_button.disabled = true
	if setup_panel != null:
		setup_panel.get("team_options" if race_mode == 5 else "pursuit_options").refresh_rides()

func _style_finish_button(button: Button, fill: Color, ink: Color, outline: Color = Color.TRANSPARENT) -> void:
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(11)
	style.set_content_margin_all(9)
	style.border_color = outline
	style.set_border_width_all(2 if outline.a > 0.0 else 0)
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.18)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", style)

func _on_strava_status(message: String) -> void:
	recording_message = message
	if finish_overlay != null and finish_overlay.visible:
		_refresh_fullscreen_results()

func _on_strava_activity_created(activity_id: String) -> void:
	strava_activity_url = "https://www.strava.com/activities/" + activity_id
	var done := ConfirmationDialog.new()
	done.title = String(TranslationServer.translate("MAIN_STRAVA_UPLOAD_SUCCESSFUL"))
	done.dialog_text = String(TranslationServer.translate("STRAVA_YOUR_RIDE_HAS_BEEN_PUBLISHED_AS_A_VIRTUAL_ACTIVITY")) + strava_desired_title + "\n\n" + (String(TranslationServer.translate("STRAVA_SCREENSHOT_SAVED_IN_DOWNLOADS_ADD_IT_TO_STRAVA_MANUALLY")) if not strava_screenshot_path.is_empty() else "") + String(TranslationServer.translate("STRAVA_OPEN_THE_ACTIVITY_IN_STRAVA"))
	done.ok_button_text = "MAIN_OPEN_IN_STRAVA"
	done.cancel_button_text = "SETTINGS_CLOSE"
	add_child(done)
	done.confirmed.connect(func(): OS.shell_open(strava_activity_url))
	done.confirmed.connect(done.queue_free)
	done.canceled.connect(done.queue_free)
	done.popup_centered(Vector2i(650, 290))

func _strava_activity_title() -> String:
	if omnium_race.enabled(): return "Vélodrome - Omnium - " + String({"scratch":String(TranslationServer.translate("RACE_MENU_SCRATCH_RACE")), "tempo":String(TranslationServer.translate("RACE_MENU_TEMPO_RACE")), "elimination":String(TranslationServer.translate("RACE_MENU_ELIMINATION_RACE")), "points":String(TranslationServer.translate("RACE_MENU_POINTS_RACE"))}.get(omnium_race.discipline(), ""))
	for mode in preload("res://race_menu.gd").MODES:
		if int(mode.get("race_id", -1)) == race_mode:
			return "Velodrome - " + String(TranslationServer.translate(mode["title"]))
	return "Velodrome"

func _strava_activity_description() -> String:
	if race_mode in [FLYING_LAP_MODE, FLYING_200_MODE]: return _strava_result_description()
	var level: float = pursuit_opponent_percent if race_mode in [4, 5] else (keirin_percent if race_mode == 3 else ai_difficulty)
	return tr("STRAVA_LEVEL_AND_RESULTS") % [roundi(level), _strava_result_description()]

func _strava_result_description() -> String:
	if race_mode == FLYING_200_MODE:
		return tr("STRAVA_FINISH_TIME") % finish_times[0]
	if race_mode == FLYING_LAP_MODE:
		var variant := tr("FLYING_LAP_LEADOUT") if flying_lap_with_leadout else tr("FLYING_LAP_SOLO")
		return "%s · %s\n%s" % [variant, tr("FLYING_LAP_TITLE"), tr("STRAVA_FINISH_TIME") % finish_times[0]]
	if race_mode == 7:
		var lines: PackedStringArray = []
		if time_trial_start_type == "flying": lines.append(String(TranslationServer.translate("MENU_FLYING_START_1_LEAD_IN_LAP")))
		lines.append(tr("STRAVA_FINISH_TIME") % finish_times[0] if finish_times[0] >= 0.0 else String(TranslationServer.translate("MAIN_TIME_TRIAL_NOT_YET_COMPLETED")))
		if not lap_times[0].is_empty():
			lines.append(tr("STRAVA_250_M_LAP_TIMES") % VenueCatalog.lap_length_label(LAP))
			for lap in range(lap_times[0].size()):
				lines.append(tr("STRAVA_LAP_TIME") % [lap + 1, float(lap_times[0][lap])])
		return "\n".join(lines)
	if race_mode == 5:
		if team_race.times[0] < 0.0 or team_race.times[1] < 0.0:
			return String(TranslationServer.translate("MAIN_RESULTS_ARE_NOT_YET_FINAL"))
		return tr("STRAVA_RANK") % [2 if team_race.better(1, 0) else 1, 2]
	if not _all_riders_finished():
		return String(TranslationServer.translate("MAIN_RESULTS_ARE_NOT_YET_FINAL"))
	var order: Array[int] = []
	for rider in range(rider_count): order.append(rider)
	order.sort_custom(func(a: int, b: int) -> bool: return _race_better(a, b))
	var description := tr("STRAVA_RANK") % [order.find(0) + 1, rider_count]
	if race_mode in [1, 8]:
		description += String(TranslationServer.translate("STRAVA_D_POINTS")) % (tempo_rules.points[0] if race_mode == 8 else points_rules.points[0])
	return description

func _export_to_strava() -> void:
	strava_desired_title = _strava_activity_title()
	strava_desired_description = _strava_activity_description()
	# Use a plain Window rather than ConfirmationDialog internals: Godot 4 has no get_vbox().
	var dialog := Window.new()
	dialog.title = String(TranslationServer.translate("MAIN_EXPORT_TO_STRAVA"))
	dialog.size = Vector2i(730, 510)
	dialog.min_size = Vector2i(660, 450)
	dialog.transient = true
	dialog.exclusive = true
	add_child(dialog)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	dialog.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)
	var instruction := Label.new()
	instruction.text = "STRAVA_CHOOSE_AN_ACTIVITY_TITLE_AN_OPTIONAL_RESULTS_SCREENSHOT_IS_SAVED_IN_DO"
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(instruction)
	var title_label := Label.new()
	title_label.text = "STRAVA_STRAVA_ACTIVITY_NAME"
	content.add_child(title_label)
	var title_input := LineEdit.new()
	title_input.text = strava_desired_title
	content.add_child(title_input)
	var description_label := Label.new()
	description_label.text = "STRAVA_DESCRIPTION"
	content.add_child(description_label)
	var description_preview := RichTextLabel.new()
	description_preview.text = strava_desired_description
	description_preview.custom_minimum_size.y = 115
	description_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(description_preview)
	var picture_check := CheckBox.new()
	picture_check.text = "STRAVA_SAVE_RESULTS_SCREEN_AS_PNG_IN_DOWNLOADS"
	picture_check.button_pressed = strava_save_screenshot
	content.add_child(picture_check)
	if ride_records.size() < 2:
		var demo_label := Label.new()
		demo_label.text = "STRAVA_NOTE_DEMO_WITH_SIMULATED_VALUES_USE_ONLY_AS_A_PRIVATE_TEST"
		demo_label.add_theme_color_override("font_color", Color("ffb448"))
		demo_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(demo_label)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(space)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	content.add_child(buttons)
	var cancel_button := Button.new()
	cancel_button.text = "WORKOUT_EDITOR_CANCEL"
	cancel_button.custom_minimum_size = Vector2(125, 38)
	buttons.add_child(cancel_button)
	var upload_button := Button.new()
	upload_button.text = "MAIN_UPLOAD_RIDE"
	upload_button.custom_minimum_size = Vector2(145, 38)
	buttons.add_child(upload_button)
	cancel_button.pressed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	upload_button.pressed.connect(func():
		strava_desired_title = title_input.text.strip_edges()
		if strava_desired_title.is_empty():
			strava_desired_title = _strava_activity_title()
		strava_save_screenshot = picture_check.button_pressed
		dialog.hide()
		_start_strava_upload_with_capture()
		dialog.queue_free()
	)
	dialog.popup_centered()

func _start_strava_upload_with_capture() -> void:
	strava_screenshot_path = ""
	if strava_save_screenshot:
		# Save the results view before opening any other popups.
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		if image != null:
			var downloads: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
			var shot_name: String = "Velodrome_250_uitslag_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
			var screenshot_path: String = downloads.path_join(shot_name)
			if image.save_png(screenshot_path) == OK:
				strava_screenshot_path = screenshot_path
	_start_strava_upload()

func _player_activity_samples() -> Array[Dictionary]:
	# Never use pursuit_trace: in team pursuit that is the leader's replay data.
	# ride_records and demo_fit_records contain only rider 0's measurements.
	return ride_records if ride_records.size() >= 2 else demo_fit_records

func _start_strava_upload() -> void:
	if ride_completed and not ride_activity_saved.is_empty():
		_archive_completed_ride()
		if not ride_activity_saved.is_empty():
			var uploads := get_node("/root/ActivityUploads")
			var entry: Dictionary = uploads.store.load_activity(ride_activity_saved)
			if entry.get("status") in ["pending", "retry", "failed", "unavailable"] and str(entry.get("upload_id", "")).is_empty():
				entry.title = strava_desired_title; entry.description = strava_desired_description
				if not uploads.store.save(entry):
					_on_strava_status(tr("ACTIVITY_SAVE_FAILED")); return
			uploads.request_upload(ride_activity_saved)
		return
	# Strava needs FIT bytes, not a permanent copy in Windows Downloads.
	# Only the explicit EXPORT .FIT button writes to Downloads.
	var is_demo: bool = ride_records.size() < 2
	var samples: Array[Dictionary] = _player_activity_samples()
	if samples.size() < 2:
		_on_strava_status(String(TranslationServer.translate("STRAVA_STRAVA_INSUFFICIENT_RIDE_READINGS_TO_UPLOAD")))
		return
	var epoch: int = ride_start_unix
	if epoch <= 0:
		epoch = int(Time.get_unix_time_from_system() - float(samples[-1]["time_s"]))
	var payload: PackedByteArray = preload("res://fit_export.gd").build(samples, epoch, true)
	if payload.is_empty():
		_on_strava_status(String(TranslationServer.translate("STRAVA_STRAVA_FAILED_TO_BUILD_FIT_FILE")))
		return
	var temp_path := "user://strava_upload_temp.fit"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		_on_strava_status(String(TranslationServer.translate("STRAVA_STRAVA_COULD_NOT_CREATE_TEMPORARY_FIT_FILE")))
		return
	file.store_buffer(payload)
	file.close()
	strava_client.call("begin_export", ProjectSettings.globalize_path(temp_path), strava_desired_title, strava_desired_description)

func _register_performance() -> void:
	if race_mode not in [4, 5] or performance_recorded or finish_times[0] < 0.0:
		return
	var proof := {"version": PursuitRecords.VERSION, "physics": PursuitRecords.PHYSICS, "name": String(TranslationServer.translate("RESULT_COMPLETED_PERFORMANCE")), "time_s": finish_times[0], "distance_m": roundi(_race_length()), "samples": pursuit_trace}
	if not PursuitRecords.valid(proof): return
	if performance_context.is_empty():
		if performance_id.is_empty(): performance_id = ride_activity_id if not ride_activity_id.is_empty() else Crypto.new().generate_random_bytes(12).hex_encode()
		var player: String = player_display_name.strip_edges().left(64)
		performance_context = {"id": performance_id, "mode": race_mode, "distance_m": roundi(_race_length()), "team_size": team_size if race_mode == 5 else 0, "seconds": finish_times[0], "player_name": player if not player.is_empty() else String(TranslationServer.translate("OMNIUM_OMNIUM_PAGE_PLAYER")), "finished_at": Time.get_unix_time_from_system(), "finished_local": Time.get_datetime_string_from_system(false, true), "legacy": false}
	performance_context.merge(VenueCatalog.metadata(venue.id))
	performance_context["activity_ref"] = ride_activity_id
	performance_recorded = not ride_activity_id.is_empty() or performance_records.add(performance_context)
	if not performance_recorded and pursuit_save_status != null:
		pursuit_save_status.text = performance_records.last_error


func _lap_credits() -> Array[int]:
	return tempo_rules.credits if race_mode == 8 else (points_rules.credits if race_mode == 1 else scratch_rules.credits)

func _race_positions() -> Array[float]:
	return PelotonState.race_positions(distances, _lap_credits(), LAP) if race_mode in [0,1,8] else distances.duplicate()

func _physical_order(positions: Array[float]) -> Array[int]:
	var order: Array[int] = []
	for i in range(positions.size()): order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return a < b if positions[a] == positions[b] else positions[a] > positions[b])
	return order

func _points_order() -> Array[int]:
	var order: Array[int] = []
	for i in range(rider_count): order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return (tempo_rules if race_mode == 8 else points_rules).better(a,b,distances))
	return order

func _update_race_standings(race_order: Array[int]) -> void:
	var panel = race_overlay.points_panel
	_sprint_standings = _sprint_omnium_standings()
	if not _sprint_standings.is_empty():
		panel.update_standings(_sprint_standings, "", String(TranslationServer.translate("SPRINT_OMNIUM")))
		panel.show()
		return
	if omnium_race.enabled() or race_mode not in [0, 1, 8]:
		panel.hide()
		return
	var scratch := race_mode == 0
	var credits := _lap_credits()
	if scratch and not credits.any(func(value: int) -> bool: return value != 0):
		panel.hide()
		return
	var countries: Array = RaceCountries.roster(self).start_list
	var jury = tempo_rules if race_mode == 8 else points_rules
	var order := race_order if scratch else _points_order()
	var bonuses := _recent_hud_points_awards(jury) if not scratch else {}
	var rows: Array[Dictionary] = []
	for place in range(order.size()):
		var i := order[place]
		if scratch and credits[i] == 0: continue
		var row := {"id": str(i), "rank": place + 1, "name": _rider_name(i), "country": countries[i], "player": i == 0, "laps": credits[i]}
		if not scratch:
			row["score"] = jury.points[i]
			row["bonus"] = int(bonuses.get(i, {}).get("points", 0))
		rows.append(row)
	panel.update_standings(rows, "RONDEWINST / -VERLIES" if scratch else String(TranslationServer.translate("RACE_HUD_STANDINGS_POINTS")))
	panel.show()

## Sprint-omnium: naam van de lopende wedstrijd voor de HUD.
func _sprint_omnium_event() -> Dictionary:
	if sprint_event.is_empty() or not sprint_controller.has_method("hud_event"): return {}
	return sprint_controller.call("hud_event", self)

## Sprint-omnium, afvalling: tussenstand van het omnium met de verdiende punten.
func _sprint_omnium_standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if race_mode != 2 or sprint_event.is_empty() or not sprint_controller.has_method("hud_standings"): return rows
	rows.assign(sprint_controller.call("hud_standings", self))
	return rows

func _recent_hud_points_awards(jury) -> Dictionary:
	var awards := {}
	var since := clock - HUD_POINTS_AWARD_SECONDS
	for event in jury.events:
		if float(event.seconds) > since:
			_add_hud_points_award(awards, int(event.rider), float(event.seconds), int(event.points))
	for sprint in jury.sprints:
		for place in range(sprint.order.size()):
			if int(sprint.awards[place]) != 0 and float(sprint.times[place]) > since:
				_add_hud_points_award(awards, int(sprint.order[place]), float(sprint.times[place]), int(sprint.awards[place]))
	return awards

static func _add_hud_points_award(awards: Dictionary, rider: int, at: float, points: int) -> void:
	var previous: Dictionary = awards.get(rider, {})
	var last_time := float(previous.get("time", -INF))
	if at >= last_time:
		awards[rider] = {"time": at, "points": points + (int(previous.points) if at == last_time else 0)}

func _update_bunch_presentation() -> void:
	# Scratch/points/elimination start with a neutral lap. Show the full rider
	# card there too, instead of falling back to a name-only Label3D.
	var active: bool = race_mode in [0, 1, 2, 3, 8, SPRINT_MODE] and start_state in ["NEUTRAL", "RACING"]
	if active: peloton_info = peloton_state.sample(distances, _lap_credits(), finish_times)
	if peloton_markers != null: peloton_markers.update_bunch(self, peloton_info, active)
	for i in range(bikes.size()):
		for child in bikes[i].get_children():
			if child is Label3D: child.visible = not active and _rider_label_visible(i)
	for i in range(rider_energy_badges.size()):
		var reserve: float = (pc_energy_model.wprime[1] / maxf(1.0, pc_energy_model.wmax[1]) if pc_energy_model.initialized and not trainer_seen else -1.0) if i == 0 else (x_ai.wprime[i]/maxf(1.,x_ai.wmax[i]) if x_ai.initialized else -1.0)
		var power: float = (watts if trainer_seen else pc_delivered_watts) if i == 0 else ai_power_w[i]
		rider_energy_badges[i].show_rider(power, reserve, bikes[i].global_position, active and finish_times[i] < 0.0 and _rider_label_visible(i), (tempo_rules.points[i] if race_mode == 8 else points_rules.points[i]) if race_mode in [1, 8] else 0, race_mode in [1, 8], _compact_rider_name(_rider_name(i)))

func _announce_race_event(message: String, player_event: bool = true) -> void:
	if not player_event and clock < race_event_until: return
	race_event_message = message
	race_event_until = clock+(10.0 if player_event else 5.0)
	if not player_event or DisplayServer.get_name() == "headless": return
	if race_event_sound == null:
		race_event_sound = AudioStreamPlayer.new()
		add_child(race_event_sound)
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = 22050
		var samples := PackedByteArray()
		samples.resize(11025*2)
		for i in range(11025):
			var t: float = float(i)/22050.0
			samples.encode_s16(i*2, int(12000.0*sin(TAU*880.0*t)*exp(-7.0*t)))
		stream.data = samples
		race_event_sound.stream = stream
	race_event_sound.play()


static func _compact_rider_name(full_name: String) -> String:
	var name := full_name.strip_edges()
	var split_at := name.find(" ")
	if split_at <= 0:
		return name
	var surname := name.substr(split_at + 1).strip_edges()
	if surname.is_empty():
		return name
	return "%s. %s" % [name.substr(0, 1).to_upper(), surname]

func _cycle_rider_names() -> void:
	rider_name_mode = (rider_name_mode + 1) % 3
	name_view_notice_until = _now_s() + 3.0
	_update_bunch_presentation()

func _rider_label_visible(index: int) -> bool:
	# The player already has name/power in the HUD, in every V mode.
	if index == 0 or rider_name_mode == 2: return false
	if broadcast_intro != null and (broadcast_intro.active or broadcast_intro.holding_chase): return false
	if rider_name_mode == 1: return true
	var radius: float = 10.0 if crowded_labels.get(index, false) else 8.0
	var neighbours := 0
	for other in range(bikes.size()):
		if other == index or finish_times[other] >= 0.0: continue
		if bikes[index].position.distance_squared_to(bikes[other].position) < radius * radius:
			neighbours += 1
	crowded_labels[index] = neighbours >= 2
	# World-space proximity includes lapped riders in the same physical bunch.
	return not crowded_labels[index] and (camera == null or camera.position.distance_to(bikes[index].position) < 40.0)

func available_pursuit_riders() -> Array[Dictionary]:
	_load_rider_config()
	var ids: Array[int] = []
	# All fifteen AI slots supported by the largest race, plus personal extra slots.
	for i in range(1, 16): ids.append(i)
	if rider_config_ready:
		for section in rider_config.get_sections():
			var slot := Catalog.rider_slot(section)
			if slot > 0 and slot not in ids: ids.append(slot)
	ids.sort()
	var result: Array[Dictionary] = []
	for id in ids:
		var entry := _configured_rider(id, 1 + ((id - 1) % 3))
		result.append(entry)
	return result

func _record_ai_performances() -> void:
	if not sprint_event.is_empty(): return
	if race_mode in [2, 5]: return # Elimination exits and team results are not individual distance records.
	if race_mode == 4 and not pursuit_replay.is_empty(): return
	for i in range(1, mini(rider_count, rider_identities.size())):
		var power: float = ai_power_w[i] if i < ai_power_w.size() else 0.0
		ai_observed_peak[i] = maxf(ai_observed_peak[i], power)
		if finish_times[i] >= 0.0 and not ai_recorded[i]:
			ai_recorded[i] = true
			var identity: Dictionary = rider_identities[i]
			var parameters := {"cp_w":pursuit_pacer.cp_w if race_mode == 4 else float(identity.get("cp_w",0.0)), "max_power_w":float(identity.get("max_power_w",0.0)), "w_prime_j":float(identity.get("w_prime_j",0.0))}
			parameters.merge(VenueCatalog.metadata(venue.id))
			ai_personal_records.record(String(identity.get("id", "")), race_mode, roundi(_race_length()), ai_difficulty if race_mode in [0,1,3,8,SPRINT_MODE] else pursuit_opponent_percent, finish_times[i], ai_observed_peak[i], rider_forms[i], parameters)

func _update_elimination_jury(dt: float) -> void:
	var rear: Array[float] = []
	for i in range(rider_count): rear.append(distances[i] - REAR_TRAILING_EDGE_M)
	var event: Dictionary = elimination_rules.sample(rear, clock - dt, dt)
	if event.is_empty(): return
	var loser: int = int(event.get("eliminated_id", -1))
	if loser < 0:
		elimination_notice.text = "MAIN_PHOTO_FINISH_JURY_DECISION"
		elimination_notice_until = clock + 4.0
		return
	finish_times[loser] = clock
	coast_distances[loser] = distances[loser]
	coast_speeds[loser] = speeds[loser]
	var exit_target := _elimination_box_target(loser)
	var exit_countries: Array = RaceCountries.roster(self).get("start_list", [])
	var exit_country: String = String(exit_countries[loser]) if loser < exit_countries.size() else ""
	elimination_exit[loser] = {"stage": 0, "start_d": coast_distances[loser], "position": Vector3.ZERO, "target": exit_target, "gate_z": _elimination_exit_gate(exit_target), "box_country": exit_country, "heading": Vector3.FORWARD}
	elimination_notice.text = String(TranslationServer.translate("RACE_ELIMINATED_RIDER")) % _rider_name(loser).to_upper()
	elimination_notice_until = clock + 4.0
	_take_elimination_photo(loser, float(event.get("line_m", 0.0)))
	if loser == 0 and not finished:
		finished = true
		finish_elapsed = 0.0
		_save_recording("elimination")

func _take_elimination_photo(rider: int, line_m: float) -> void:
	if results_completion.active: return
	if finish_photo_viewport == null: return
	var spot: Vector3 = _at(line_m - 3.4, FINISH_PHOTO_INFIELD_OFFSET)
	spot.y = 1.5
	finish_photo_camera.global_position = spot
	finish_photo_camera.look_at(_at(line_m + 0.6, lane_offsets[rider]) + Vector3.UP * 0.65, Vector3.UP)
	finish_photo_caption.text = String(TranslationServer.translate("RESULT_ELIMINATION_REAR_WHEEL_S")) % _rider_name(rider).to_upper()
	finish_photo_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not finish_photo_capture_pending:
		finish_photo_capture_pending = true
		RenderingServer.frame_post_draw.connect(_grab_finish_photo, CONNECT_ONE_SHOT)

func _elimination_box_target(rider: int) -> Vector3:
	if venue.outdoor and is_instance_valid(arena):
		return arena.infield.waiting_spots[rider % arena.infield.waiting_spots.size()]
	if venue.id == "gent" and is_instance_valid(arena):
		var cabins: Array = arena.infield.cabins
		if not cabins.is_empty(): return cabins[rider % cabins.size()].to_global(Vector3(0.0, .15, 2.1))
	var row: Node = arena.find_child("Rennersboxen", true, false) if arena != null else null
	var roster: Dictionary = RaceCountries.roster(self)
	var countries: Array = roster.get("start_list", [])
	var country: String = String(countries[rider]) if rider < countries.size() else ""
	var box_index := -1
	if row != null:
		var assigned: Array = row.get("assigned_countries")
		if assigned.has(country): box_index = assigned.find(country)
	var center := Vector3(-14.1, 0.15, 30.0)
	if box_index >= 0 and box_index < row.boxes.size():
		center = row.boxes[box_index].to_global(Vector3(0.0, 0.15, 1.55))
	var slot := 0
	for key in elimination_exit:
		var previous: Dictionary = elimination_exit[key]
		if String(previous.get("box_country", "")) == country:
			slot += 1
	if box_index < 0:
		return center + Vector3(0.0, 0.0, 2.0 * float(slot))
	return center + Vector3(-0.35 * float(slot % 2), 0.0, 0.75 * float(slot / 2))

func _elimination_exit_gate(target: Vector3) -> float:
	if venue.id != VenueCatalog.DEFAULT_ID: return 0.0
	var gates: Array = preload("res://infield_layout.gd").GATE_Z
	var best: float = float(gates[0])
	for z in gates:
		if absf(target.z - float(z)) < absf(target.z - best): best = float(z)
	return best

func _race_exit_distance() -> float:
	if venue.outdoor and is_instance_valid(arena): return fposmod(arena.infield.gate_distance, LAP)
	return OPPOSITE_STRAIGHT_GATE_M

func _venue_exit_waypoints(rider: int, target: Vector3) -> PackedVector3Array:
	if not is_instance_valid(arena): return PackedVector3Array()
	if venue.outdoor:
		var infield: Node3D = arena.infield
		var slot: int = rider % infield.waiting_spots.size()
		return PackedVector3Array([infield.to_global(Vector3(0.0, 0.135, 5.65)), infield.entry_points[slot], infield.slot_approaches[slot], target])
	if venue.id == "gent":
		return PackedVector3Array([Vector3(-10.9, 0.15, 0.0), Vector3(-10.5, 0.15, target.z), target])
	return PackedVector3Array()

## Uitbollen na het afvallen: eerst omhoog sturen en snelheid verliezen, het peloton laten wegrijden, en pas als
## alles eronder vrij is naar de veiligheidsstrook en zo naar de opening bij de box. Nooit door iemand heen.
func _roll_out_eliminated(rider: int, route: Dictionary, dt: float) -> void:
	var lane: float = lane_offsets[rider]
	var speed: float = coast_speeds[rider]
	var place: float = coast_distances[rider]
	var elapsed: float = float(route.get("elapsed", 0.0)) + dt
	route["elapsed"] = elapsed
	if not route.has("lane_up"):
		var highest := lane + EXIT_CLIMB_M
		for other in range(rider_count):
			if finish_times[other] < 0.0 and absf(EliminationMotion.signed_gap(place, distances[other], LAP)) < 6.0:
				highest = maxf(highest, lane_offsets[other] + EliminationMotion.LANE_SPACING)
		route["lane_up"] = clampf(minf(highest, lane + EXIT_CLIMB_MAX_M), lane, maxf(lane, LANES[-1]))
	var gate_left := fposmod(_race_exit_distance() - place, LAP)
	var descending: bool = route.get("descending", false)
	if not descending and elapsed >= EXIT_CLIMB_SECONDS and (lane >= float(route["lane_up"]) - 0.1 or elapsed >= EXIT_CLIMB_SECONDS * 3.0):
		descending = _exit_corridor_clear(rider, lane, speed, EXIT_SAFETY_LANE)
		route["descending"] = descending
	# Zijwaarts: enkel verder als de strook waar hij naartoe stuurt vrij is.
	var wanted := 0.0
	if descending:
		if _exit_corridor_clear(rider, lane, speed, EXIT_SAFETY_LANE): wanted = -minf(EXIT_DESCEND_MPS, sqrt(2.0 * EXIT_LATERAL_MPS2 * maxf(0.0, lane - EXIT_SAFETY_LANE)))
	elif _exit_climb_clear(rider, lane, speed): wanted = minf(EXIT_CLIMB_MPS, sqrt(2.0 * EXIT_LATERAL_MPS2 * maxf(0.0, float(route["lane_up"]) - lane)))
	var sideways := move_toward(float(route.get("sideways", 0.0)), wanted, EXIT_LATERAL_MPS2 * dt) if wanted != 0.0 else 0.0
	route["sideways"] = sideways
	lane = clampf(lane + sideways * dt, EXIT_SAFETY_LANE, maxf(lane, float(route["lane_up"])))
	if descending and lane - EXIT_SAFETY_LANE < 0.02: lane = EXIT_SAFETY_LANE
	lane_offsets[rider] = lane
	# Snelheid: eerst duidelijk trager dan het pak, daarna rustig naar de opening toe.
	var target := minf(EXIT_CRUISE_MPS, sqrt(EXIT_GATE_MPS * EXIT_GATE_MPS + 2.0 * 1.2 * gate_left))
	var braking := EXIT_BRAKE_MPS2
	for other in range(rider_count):
		if other == rider or finish_times[other] >= 0.0: continue
		var gap := EliminationMotion.signed_gap(place, distances[other], LAP)
		if gap > -3.0 and gap < 8.0: target = minf(target, maxf(EXIT_GATE_MPS, speeds[other] - EXIT_DROP_MPS))
		if absf(lane_offsets[other] - lane) >= EliminationMotion.LATERAL_CLEARANCE: continue
		if gap > 0.0 and gap < 3.0:
			target = minf(target, maxf(0.0, speeds[other] - 1.5))
			# Vlak achter een wiel: meteen inhouden, zodat het voorwiel nooit overlapt.
			braking = maxf(braking, 10.0 if gap < 2.3 else 4.0)
	coast_speeds[rider] = move_toward(speed, minf(speed, target), braking * dt)
	var step: float = (speed + coast_speeds[rider]) * 0.5 * dt / _path_metric(_rider_distance(rider, place), lane)
	coast_distances[rider] = place + step
	if gate_left > step: return
	if lane > LANES[0] + 0.02 or (lane > EXIT_SAFETY_LANE and not _exit_corridor_clear(rider, lane, speed, EXIT_SAFETY_LANE)): return
	route["stage"] = 1
	route["position"] = _at(_rider_distance(rider, coast_distances[rider]) - FRONT_WHEEL_TIP_M, lane)
	route["heading"] = _direction(_rider_distance(rider, coast_distances[rider]), lane)

## Is alles onder de renner vrij, nu en zolang het duurt om helemaal naar binnen te sturen?
func _exit_corridor_clear(rider: int, lane: float, speed: float, inner: float) -> bool:
	var seconds := (lane - inner) / EXIT_DESCEND_MPS + 0.6
	for other in range(rider_count):
		if other == rider or finish_times[other] >= 0.0 or lane_offsets[other] >= lane - 0.05: continue
		var gap := EliminationMotion.signed_gap(coast_distances[rider], distances[other], LAP)
		var later: float = gap + (speeds[other] - speed) * seconds
		# Wie van achteren komt, loopt nog wat sneller in doordat de afgevallen renner vertraagt.
		if gap < 0.0: later += 0.5 * EXIT_BRAKE_MPS2 * seconds * seconds
		if gap * later <= 0.0 or minf(absf(gap), absf(later)) < EXIT_CLEAR_M: return false
	return true

func _exit_climb_clear(rider: int, lane: float, speed: float) -> bool:
	for other in range(rider_count):
		if other == rider or finish_times[other] >= 0.0: continue
		var above: float = lane_offsets[other] - lane
		if above < 0.05 or above > EliminationMotion.LANE_SPACING * 2.0: continue
		var gap := EliminationMotion.signed_gap(coast_distances[rider], distances[other], LAP)
		var later: float = gap + (speeds[other] - speed) * 0.6
		if gap * later <= 0.0 or minf(absf(gap), absf(later)) < EliminationMotion.MIN_GAP: return false
	return true

func _update_eliminated_exit(rider: int, dt: float) -> void:
	if race_mode == 3:
		keirin.update_finish_exit(self, rider, dt)
		return
	var route: Dictionary = elimination_exit[rider]
	var stage: int = int(route["stage"])
	if not route.has("waypoints"):
		route["waypoints"] = _venue_exit_waypoints(rider, route["target"])
	var custom_route: PackedVector3Array = route["waypoints"]
	var last_stage := 4 if custom_route.is_empty() else custom_route.size() + 1
	if stage == last_stage:
		coast_speeds[rider] = 0.0
		return
	if stage == 0:
		_roll_out_eliminated(rider, route, dt)
	else:
		# Follow the stadium's infield access corridor to the assigned waiting place.
		var current: Vector3 = route["position"]
		var gate_z: float = float(route["gate_z"])
		var destination: Vector3 = Vector3(-9.6, 0.15, gate_z) if stage == 1 else (Vector3(-14.1, 0.15, gate_z) if stage == 2 else Vector3(route["target"]))
		if not custom_route.is_empty(): destination = custom_route[stage - 1]
		var vector: Vector3 = destination - current
		vector.y = 0.0
		var speed: float = move_toward(coast_speeds[rider], minf(3.1, maxf(0.0, vector.length() * 1.5)), 3.0 * dt)
		coast_speeds[rider] = speed
		if vector.length() > 0.01:
			route["heading"] = vector.normalized()
			current = current.move_toward(destination, speed * dt)
			current.y = 0.15
			route["position"] = current
		if current.distance_to(destination) < 0.12:
			route["stage"] = stage + 1
			if route["stage"] == last_stage: coast_speeds[rider] = 0.0
	elimination_exit[rider] = route

func _clear_elimination_feedback() -> void:
	elimination_notice_until = -1.0
	if elimination_notice != null:
		elimination_notice.text = ""
		elimination_notice.hide()

func _hud_elimination_gap() -> String:
	if finish_times[0] >= 0.0: return String(TranslationServer.translate("RESULT_ELIMINATED")) if elimination_rules.eliminated.has(0) else "Finish"
	var opponents: Array[int] = []
	for i in range(1, rider_count):
		if finish_times[i] < 0.0: opponents.append(i)
	if opponents.is_empty(): return "—"
	opponents.sort_custom(func(a: int, b: int) -> bool: return distances[a] < distances[b])
	# When the player is last, show the negative gap to the next active rider.
	# Eliminated/coasting riders never become the reference.
	return "%+.1f m" % (distances[0] - distances[opponents[0]])

func available_startlist_riders() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Array[String] = []
	for entry in available_pursuit_riders():
		if String(entry.id) not in seen:
			result.append(entry);seen.append(String(entry.id))
	# Keep reserve choices even for a sixteen-rider race. Personal extra slots are preserved.
	for slot in range(16, 64):
		if result.size() >= 24: break
		var entry := _configured_rider(slot,1+((slot-1)%3))
		if String(entry.id) not in seen:
			result.append(entry);seen.append(String(entry.id))
	return result

func _upload_training(activity: Dictionary) -> void:
	if not activity.get("demo", false):
		var uploads := get_node("/root/ActivityUploads")
		var id: String = uploads.capture_training(activity)
		if not id.is_empty(): uploads.request_upload(id)
		else: uploads.status_changed.emit(tr("ACTIVITY_SAVE_FAILED"))
		return
	var page = setup_panel.ftp_page if activity.get("kind","") == "ftp_test" else setup_panel.derny_page if activity.get("kind","derny") == "derny" else setup_panel.exercise_page
	if strava_client.working:
		page.upload_status = String(TranslationServer.translate("STRAVA_A_STRAVA_UPLOAD_IS_ALREADY_IN_PROGRESS"))
		return
	var payload := preload("res://training_store.gd").fit_payload(activity)
	if payload.is_empty():
		page.upload_status = String(TranslationServer.translate("STRAVA_AT_LEAST_TWO_RIDE_READINGS_REQUIRED_FOR_STRAVA"))
		return
	var file := FileAccess.open("user://training_upload.fit",FileAccess.WRITE)
	if file == null:
		page.upload_status = String(TranslationServer.translate("STRAVA_COULD_NOT_CREATE_STRAVA_FILE"))
		return
	file.store_buffer(payload)
	file.close()
	strava_desired_title = "Velodrome - " + str(activity.get("title","Dernytraining")) + (" (PC-proefrit)" if activity.get("demo",false) else "")
	if not String(activity.get("omnium_id", "")).is_empty():
		strava_desired_title = String(TranslationServer.translate("STRAVA_VE_LODROME_OMNIUM_WARM_UP_RIDE"))
	strava_desired_description = String(TranslationServer.translate("STRAVA_DERNY_TRAINING_AVERAGE_STARTING_SPEED_D_KM_H_HIGHEST_COMPLETED_STEP_D_")) % [int(activity.get("start_speed_kmh",30)),int(activity.get("completed_kmh",0)),float(activity.get("assisted_seconds",0))]
	if activity.get("kind","derny") != "derny" and activity.get("kind","") != "ftp_test":
		strava_desired_description = String(TranslationServer.translate("STRAVA_S_S_STARTED_AT_A_VIRTUAL_ROLLING_SPEED_OF_0F_KM_H_VIRTUAL_SPEED_AND_DI")) % [activity.get("title","Pistetraining"),activity.get("reason",""),activity.get("initial_speed_kmh",30)]
		if activity.get("kind") == "flying_start": strava_desired_description += String(TranslationServer.translate("STRAVA_PASSAGE_2F_KM_H_PEAK_0F_W")) % [activity.get("entry_speed_kmh",0),activity.get("peak_power_w",0)]
		elif activity.get("kind") == "free_ride": strava_desired_description += String(TranslationServer.translate("STRAVA_FREE_RIDING_2F_KM_D_COMPLETED_LAPS")) % [float(activity.get("distance_m",0))/1000,activity.get("laps",[]).size()]
		else: strava_desired_description += String(TranslationServer.translate("STRAVA_PELOTON_0F_KM_H_1F_M_GAINED")) % [activity.get("peloton_kmh",30),activity.get("gained_m",0)]
	if activity.get("kind","") == "ftp_test":
		strava_desired_description = String(TranslationServer.translate("STRAVA_FTP_TEST_S_ESTIMATED_FTP_0F_W_VIRTUAL_SPEED_AND_DISTANCE_POWER_HEART_R")) % [activity.get("reason",""),float(activity.get("ftp_w",0.0))]
	strava_desired_description += preload("res://training_activity_metadata.gd").roubaix(activity)
	if activity.get("demo",false): strava_desired_description = String(TranslationServer.translate("STRAVA_SIMULATED_PC_TEST_RIDE")) + strava_desired_description
	strava_save_screenshot = false
	strava_screenshot_path = ""
	strava_client.begin_export(ProjectSettings.globalize_path("user://training_upload.fit"),strava_desired_title,strava_desired_description)

func _ride_control_mode() -> String:
	if ride_power_mask & 3: return "mixed" if ride_power_mask & 4 else "trainer"
	return "keyboard" if ride_power_mask & 4 else "unknown"

func _ride_power_source() -> String:
	if ride_power_held and ride_power_mask & 3 or ride_power_mask not in [0, 1, 2, 4]: return "mixed"
	if ride_power_mask == 1: return "physical"
	if ride_power_mask in [2, 4]: return "manual"
	return "unknown"

func _archived_race_result(complete: bool) -> Dictionary:
	var result := {}
	if race_mode == 2 and elimination_rules.eliminated.has(0):
		result.rank = rider_count - elimination_rules.eliminated.find(0)
		result.outcome = "PERFORMANCE_ELIMINATED"
	elif finish_times[0] >= 0.0:
		result.finish_seconds = finish_times[0]
	if complete and race_mode not in [7, FLYING_LAP_MODE, FLYING_200_MODE] and not result.has("rank"):
		if race_mode == 5:
			result.rank = 2 if team_race.better(1, 0) else 1
		else:
			var rank := 1
			for rider in range(1, rider_count):
				if _race_better(rider, 0): rank += 1
			result.rank = rank
	if complete and race_mode in [1, 8]:
		result.points = tempo_rules.points[0] if race_mode == 8 else points_rules.points[0]
	if complete and race_mode in [0, 1, 8]:
		result.lap_credit = _lap_credits()[0]
	if race_mode in [4, 5, 7, FLYING_LAP_MODE, FLYING_200_MODE]: result.splits = pursuit_half_crossings[0].duplicate()
	if race_mode == 2 and elimination_rules.eliminated.has(0):
		result.eliminated_at_s = clock
	if race_mode in [1, 8]:
		var jury = tempo_rules if race_mode == 8 else points_rules
		result.sprints = []
		for sprint in jury.sprints:
			var place: int = sprint.order.find(0)
			if place >= 0:
				result.sprints.append({"lap":sprint.lap, "rank":place + 1, "points":sprint.awards[place]})
		result.lap_events = []
		for event in jury.events:
			if event.rider == 0: result.lap_events.append({"seconds":event.seconds, "delta":event.delta})
	elif race_mode == 0:
		result.lap_events = []
		for event in scratch_rules.events:
			if event.rider == 0: result.lap_events.append({"seconds":event.time_s, "delta":1 if event.kind == "gain" else -1})
	return result

func _archive_completed_ride() -> void:
	if not trainer_seen: return
	if not ride_completed or ride_activity_id.is_empty() or ride_start_unix <= 0: return
	if _ride_control_mode() == "trainer" and ride_records.is_empty(): return
	var uploads := get_node("/root/ActivityUploads")
	var complete := _all_riders_finished()
	if not ride_activity_saved.is_empty():
		if complete and not ride_result_final:
			ride_result_final = uploads.finish_race(ride_activity_saved, _archived_race_result(true), _strava_activity_description())
		return
	var metadata := {"id":ride_activity_id, "kind":"race", "race_mode":race_mode,
		"started_unix":ride_start_unix, "started_local":ride_start_local,
		"ended_unix":Time.get_unix_time_from_system(), "duration_s":neutral_start.elapsed + flying_start.elapsed + maxf(0, finish_times[0]),
		"distance_m":_training_distance(), "event_distance_m":roundi(_race_length()),
		"title":_strava_activity_title(), "description":_strava_activity_description(),
		"power_source":_ride_power_source(), "control_mode":_ride_control_mode(), "trainer_virtual":ride_power_mask & 2 != 0, "export_only":ride_power_mask > 0, "fit_eligible":_ride_control_mode() == "trainer",
		"location":VenueCatalog.location(venue.id), "result":_archived_race_result(complete),
		"result_final":complete, "participants":rider_count, "player_name":_active_player_name()}
	metadata.merge(VenueCatalog.metadata(venue.id))
	metadata["analysis_references"] = ride_analysis_references
	metadata["lap_times_s"] = lap_times[0].duplicate()
	metadata["lap_timer_offset_s"] = neutral_start.elapsed + flying_start.elapsed
	match race_mode:
		4, 5:
			metadata["difficulty"] = pursuit_opponent_percent
			metadata["opponent_kind"] = "ai" if pursuit_replay.is_empty() else "replay"
			if race_mode == 5:
				metadata["team_size"] = team_size
				metadata["resistance_mode"] = team_resistance_mode
		7:
			metadata["start_type"] = time_trial_start_type
		9, 12:
			metadata["start_type"] = "flying"
			metadata["leadout"] = race_mode == FLYING_LAP_MODE and flying_lap_with_leadout
		3:
			metadata["difficulty"] = keirin_percent
		_:
			metadata["difficulty"] = ai_difficulty
	if omnium_race.enabled():
		metadata["omnium_id"] = str(omnium_race.context.id)
		metadata["discipline"] = omnium_race.discipline()
		metadata["attempt_id"] = str(omnium_race.attempt.id)
		metadata["format"] = omnium_race.context.get("format", "")
		metadata["difficulty"] = omnium_race.context.get("strength", ai_difficulty)
	var samples := ride_records if not ride_records.is_empty() else demo_fit_records
	if ride_records.is_empty() and _ride_control_mode() == "keyboard":
		for sample in samples: sample.erase("cadence_rpm")
	ride_activity_saved = uploads.capture(metadata, samples, true)
	ride_result_final = not ride_activity_saved.is_empty() and complete


func attach_video_controls(window: Control) -> void:
	video_controls = preload("res://video/video_controls.gd").new()
	video_controls.game = self
	video_controls.video = video
	window.add_child(video_controls)

func _refresh_video_controls() -> void:
	if video_controls != null: video_controls.refresh()

func _video_session(omnium_id: String = "") -> String:
	if omnium_race.enabled(): omnium_id = str(omnium_race.context.get("id", ""))
	if not omnium_id.is_empty(): return "omnium_" + omnium_id
	return Crypto.new().generate_random_bytes(12).hex_encode()

func _video_can_start() -> bool:
	if video_quitting or video_leaving: return false
	var scope := _ride_context()
	return not video_training.is_empty() and scope in ["piste", "setup"] or (scope in ["race", "rollers"] and start_state != "SETUP")

func _toggle_video() -> void:
	if video.busy():
		video.stop()
		return
	if not _video_can_start(): return
	if video_group.is_empty(): video_group = _video_session()
	var discipline := video_training
	if discipline.is_empty():
		for mode in setup_panel.MODES:
			if mode.race_id == race_mode:
				discipline = String(mode.key).capitalize().replace(" ", "")
				break
	video.start(get_viewport(), video_group, String(venue.id).capitalize().replace(" ", ""), discipline)

func clear_training_videos(page: Control) -> void:
	var panel: Control = video_training_lists.get(page)
	if panel == null: return
	panel.show_clips([])
	if video_training_results == panel and video_training.is_empty():
		video_training_results = null

func _video_training_started(page: Control, discipline: String) -> void:
	video_training = discipline
	video_training_results = video_training_lists[page]
	video_training_results.show_clips([])
	var omnium_id := str(page.omnium_origin) if page == setup_panel.exercise_page else ""
	video_group = _video_session(omnium_id)
	_refresh_video_controls()

func _video_training_ended(page: Control) -> void:
	if video_training.is_empty() or video_training_results != video_training_lists[page]: return
	video.stop()
	video_training = ""
	video_training_results.show_clips(video.clips.get(video_group, []))
	_refresh_video_controls()

func _video_saved(session: String) -> void:
	if session != video_group: return
	if finish_overlay.visible: video_results.show_clips(video.clips[session])
	if video_training.is_empty() and is_instance_valid(video_training_results):
		video_training_results.show_clips(video.clips[session])

func leave_race_with_videos() -> void:
	if video_leaving: return
	var session := video_group
	var was_finished := finished
	video_leaving = true
	video.stop()
	_reset()
	video_leaving = false
	if not was_finished and start_state == "SETUP" and (video.busy() or not video.clips.get(session, []).is_empty()):
		exit_menu.show_video_results(session)

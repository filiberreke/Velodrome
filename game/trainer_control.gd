extends RefCounted
## Local bridge SIM client. One mutation in flight; ACK is not hardware proof.
const PORT := 51725
const PUSH_MIN_SPEED_MS := 4.0
const PUSH_MAX_GRADE := 1.5
const TRAINER_BIKE_MASS_KG := 8.0
const PUSH_GRADE_DEADBAND := 0.04
var last_push_grade := 0.0
var port := PORT
var socket := PacketPeerUDP.new()
var session := "g%d-%d" % [Time.get_ticks_usec(), randi()]
var sequence := 0
var requests: Dictionary = {}
var pending: Dictionary = {}
var state: Dictionary = {}
var phase := "IDLE"
var error := ""
var enabled_before := false
var owned := false
var may_resume := false
var aero_supported := false
var road_cassette := false ## Wide gears for the climbs outside the stadium; the scene sets this every frame.
var last_road_cassette := false
const STALL_S := 3.0 ## The bridge drops a silent game after five seconds.
const RECHECK_S := 0.25 ## Ask again this soon while the trainer is still changing over.
var last_tick := -100.0
var last_status := -100.0
var last_heartbeat := -100.0
var last_change := -100.0
var last_grade := INF
var last_aero := INF
var newest_state := -1
var armed := true
var allow_released_session := false
var resuming := false ## Picking up our own ride again, not starting a new one.
var requested_erg := 0
var last_target := -1
var last_response := -100.0
var debug_commands := false
var grade_rate := 10.0
var grade_deadline := INF # Optional wall-clock deadline for transient feedback.
var erg_only := false # Explicit training opt-in; race probing stays SIM-only.

func arm(explicit_start: bool = true) -> void:
	# Explicit start can claim a confirmed release; telemetry recovery is limited
	# to the existing may_resume permission for our own released session.
	armed = true
	error = ""
	allow_released_session = explicit_start
	resuming = false

## Grade for the trainer from the rider's route grade. A rider of about 80 kg
## carries momentum through the short climb into each bend and the descent out of
## it (1.3 m on the stayers line); a trainer flywheel stores far less energy and
## would turn that oscillation into a pedal wall. The game speed model keeps the
## full physics. The trainer gets a direct share for feel plus a slow part with
## the rider's inertia time scale; sustained climbs still reach the full grade.
class RouteGradeFilter extends RefCounted:
	const FAST_RATE := 8.0 # Former frame-noise smoothing, per second.
	const INERTIA_TAU_S := 4.0
	const DIRECT_SHARE := 0.2
	var fast := 0.0
	var slow := 0.0
	var value := 0.0

	func reset() -> void:
		fast = 0.0
		slow = 0.0
		value = 0.0

	func step(raw: float, dt: float) -> float:
		if dt <= 0.0:
			return value
		fast = lerpf(fast, raw, 1.0 - exp(-FAST_RATE * dt))
		slow = lerpf(slow, raw, 1.0 - exp(-dt / INERTIA_TAU_S))
		value = DIRECT_SHARE * fast + (1.0 - DIRECT_SHARE) * slow
		return value

## Some trainers only accept steps of 5 W or start at 50 W. Ask for the nearest
## power they do accept; the bridge refuses anything else.
func supported_power(watts: int) -> int:
	var limits: Variant = state.get("power_range")
	if watts <= 0 or not limits is Dictionary: return watts
	var low := int(limits.get("min_w", 0))
	var step := maxi(1, int(limits.get("increment_w", 1)))
	var highest := low + (int(limits.get("max_w", 1300)) - low) / step * step
	var nearest := clampi(low + roundi(float(watts - low) / step) * step, low, maxi(low, highest))
	while nearest <= 0: nearest += step
	return nearest

static func route_grade(previous: Vector3, current: Vector3) -> float:
	# Bank angle itself is not road grade. Use rise / horizontal travelled path.
	var horizontal := Vector2(current.x - previous.x, current.z - previous.z).length()
	if horizontal < 0.01:
		return 0.0
	return snappedf(clampf(100.0 * (current.y - previous.y) / horizontal, -20.0, 20.0), 0.01)

static func push_grade_for(power: float, mass: float, speed: float) -> float:
	if not is_finite(power) or power <= 0.0 or not is_finite(mass) or mass <= 0.0 or not is_finite(speed) or speed <= 0.0:
		return 0.0
	return minf(PUSH_MAX_GRADE, 100.0 * power / (mass * 9.81 * maxf(PUSH_MIN_SPEED_MS, speed)))

func _open() -> bool:
	if socket.is_bound(): return true
	if socket.bind(0, "127.0.0.1") != OK: return false
	return socket.set_dest_address("127.0.0.1", port) == OK

func _request(command: String, params: Dictionary, now: float, mutation: bool = false) -> void:
	sequence += 1
	var packet := {"type": "command", "v": 1, "id": "%s-%d" % [session, sequence], "command": command}
	packet.merge(params)
	if debug_commands and command in ["set_grade","set_target_power"]:
		print("MADISON_TRAINER_COMMAND ", JSON.stringify({"at_s":now,"packet":packet}))
	var request := {"packet": packet, "raw": JSON.stringify(packet).to_utf8_buffer(), "at": now, "retry_at": now + 0.3, "tries": 0, "seq": sequence}
	if command == "set_grade": request["expires_at"] = grade_deadline
	requests[packet.id] = request
	if mutation: pending = request
	socket.put_packet(request.raw)
	# Bound stale status/heartbeat bookkeeping if the bridge disappears.
	for id in requests.keys():
		if now - float(requests[id].at) > 4.0 and id != pending.get("packet", {}).get("id", ""):
			requests.erase(id)

func shift(direction: int, now: float) -> void:
	if direction not in [-1,1] or not armed or not enabled_before or phase not in ["READY","ACTIVE"]: return
	if state.get("desired_mode", "") != "SIM": return
	if not pending.is_empty() and not pending.packet.has("push_duration_ms"): return
	if not _open(): return
	_request("shift", {"direction":direction}, now)

func _block(reason: String, release_owned: bool = false, now: float = 0.0) -> void:
	armed = false
	allow_released_session = false
	error = reason
	push_warning("Trainerkoppeling: " + reason)
	phase = "BLOCKED"
	if release_owned: release(now)

## The bridge answers at once, but the trainer needs a moment to follow: until then the mode
## it reports is the old one. That says nothing about somebody else using the trainer.
func _changing_over() -> bool:
	if not state.has("target_w") or not state.has("desired_mode"): return false
	var wanted: String = "RELEASED" if state.desired_mode == "ERG" and int(state.target_w) == 0 else str(state.desired_mode)
	return state.get("mode", wanted) != wanted

## The bridge itself let go: it heard nothing from us, or nothing from the trainer, for a few
## seconds. Nobody else took over and nobody pressed stop, so the ride may pick up again.
func _let_go(report: Variant) -> bool:
	return not erg_only and armed and enabled_before and report is Dictionary and report.get("reconnect_ready", false) == true and not report.get("udp_owned", false) and not report.get("disabled", false)

## The game or the bridge stood still, for instance while the game built another stadium. By now
## the bridge may have let go of the trainer. Ask how things stand instead of claiming the old session.
func _start_over() -> void:
	requests.clear() # Late answers say nothing about the present.
	pending = {}
	state = {}
	owned = false
	allow_released_session = true
	resuming = true
	phase = "PROBE"
	last_status = -100.0
	last_grade = INF
	last_push_grade = 0.0
	last_aero = INF
	last_target = -1

## For long work in the game that cannot be split: keeps the trainer ours in the meantime.
func sign_of_life(now: float) -> void:
	if not owned or phase != "ACTIVE" or now - last_heartbeat < 1.0: return
	_request("heartbeat", {}, now)
	last_heartbeat = now
	last_tick = now

func release(now: float) -> void:
	road_cassette = false
	var command: Dictionary = pending.get("packet", {})
	var acquiring: bool = command.get("command", "") == "set_grade" or (command.get("command", "") == "set_target_power" and int(command.get("watts", 0)) > 0)
	if not owned and not acquiring: return
	# 0 W is Reset/release; 0% would keep road resistance active.
	may_resume = true
	owned = false
	pending = {}
	phase = "RELEASING"
	_request("set_target_power", {"watts": 0}, now, true)

func _receive(now: float) -> void:
	while socket.get_available_packet_count() > 0:
		var raw := socket.get_packet()
		if socket.get_packet_ip() != "127.0.0.1" or socket.get_packet_port() != port: continue
		var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
		if parsed is Dictionary: handle_response(parsed, now)

func handle_response(packet: Dictionary, now: float) -> void:
	var id: Variant = packet.get("id")
	if not id is String or not requests.has(id) or packet.get("v") != 1: return
	if packet.get("type") not in ["ack", "error"]: return
	last_response = now
	var request: Dictionary = requests[id]
	requests.erase(id)
	var command: String = request.packet.command
	# An accepted load may arrive after stop, while Reset is already in flight.
	# Do not let that old ACK resurrect ownership or restart heartbeats.
	if erg_only and not armed and (command == "set_mode" or (command == "set_target_power" and int(request.packet.get("watts", 0)) > 0)):
		if pending.get("packet", {}).get("id", "") == id: pending = {}
		return
	if pending.get("packet", {}).get("id", "") == id: pending = {}
	if command == "shift":
		# An older bridge/ERG refusal must not interrupt the active trainer lease.
		if packet.get("ok") != true: push_warning("Schakelen: " + str(packet.get("message", "Bridge bijwerken vereist")))
		return
	if packet.get("ok") != true:
		var code: String = str(packet.get("code", "invalid_reply"))
		if phase in ["PROBE", "READY", "ACTIVE"] and _let_go(packet.get("state")):
			_start_over()
			return
		if phase == "RELEASING" and command != "set_target_power" and not erg_only: return # Sent before we let go.
		# Console/another client owns control now. Never reset their session.
		if code in ["no_lease", "control_busy", "wrong_mode"]:
			owned = false
			may_resume = false
		_block(code, owned, now)
		return
	if not packet.get("state") is Dictionary: 
		_block("invalid_state", owned, now)
		return
	if int(request.seq) >= newest_state:
		state = packet.state
		newest_state = int(request.seq)
		aero_supported = state.get("aero_scale_supported", false) == true
	if state.get("disabled", false):
		owned = false
		_block(str(state.get("last_error", "bridge_disabled")))
		return
	if command == "set_target_power" and int(request.packet.get("watts", 0)) == 0:
		if erg_only and not state.get("release_confirmed", false):
			phase = "RELEASING"
			return
		# Reset is a release, not a positive ERG target.
		# A new race may already have armed while the previous release was pending.
		# Continue probing instead of stranding the new race in BLOCKED.
		if enabled_before and armed and (allow_released_session or may_resume):
			phase = "PROBE"
			last_status = -100.0
			state = {}
		else:
			phase = "BLOCKED" if enabled_before else "IDLE"
		return
	if command == "set_target_power":
		owned = true
		allow_released_session = false
		phase = "ACTIVE"
		last_target = int(request.packet.watts)
		return
	if command == "set_mode" and phase == "SWITCHING":
		# The bridge clears its lease during mode preparation; next control command reacquires it.
		owned = false
		phase = "READY"
		last_grade = INF
		last_push_grade = 0.0
		last_aero = INF
		last_target = -1
		return
	if erg_only and phase == "RELEASING" and state.get("release_confirmed", false) and not state.get("udp_owned", false):
		phase = "IDLE"
	if phase in ["BLOCKED", "RELEASING", "IDLE"]: return
	if command == "set_grade":
		owned = true
		allow_released_session = false
		may_resume = false
		phase = "ACTIVE"
		last_heartbeat = now
	elif command == "set_mode":
		phase = "READY"
		last_grade = INF # The trainer starts from nothing, also when the slope has not changed.
		last_push_grade = 0.0
		last_aero = INF
	elif command == "status" and phase == "PROBE":
		if not state.get("started", false): return
		if state.get("waiting_for_feedback", false): return
		if state.get("mode") == "RELEASED" and not state.get("release_confirmed", false): return
		if state.get("reconnect_ready", false) and not state.get("release_confirmed", false): return
		if not erg_only and _changing_over():
			last_status = minf(last_status, now - 1.0 + RECHECK_S)
			return
		if erg_only:
			if not state.get("power_supported", false):
				_block(String(TranslationServer.translate("TRAINER_ERG_UNSUPPORTED")))
			elif state.get("udp_owned", false):
				_block("control_busy")
			elif state.get("mode") == "SIM" or (state.get("mode") == "RELEASED" and state.get("release_confirmed", false)):
				phase = "READY"
			else:
				_block("TRAINER_SESSION_KEPT")
		elif not state.get("simulation_supported", false):
			_block("simulation_unsupported")
		elif state.get("udp_owned", false):
			# On a fresh race only, clear a stale lease held by our own UDP port.
			# Never touch another controller's active session.
			if resuming and state.get("udp_owned_by_requester", false) and state.get("desired_mode") == "SIM" and state.get("desired_sim_backend") == "simulation":
				# Still ours: carry on without letting the resistance drop.
				owned = true
				allow_released_session = false
				phase = "ACTIVE"
				last_heartbeat = -100.0
			elif allow_released_session and state.get("udp_owned_by_requester", false):
				_request("set_target_power", {"watts": 0}, now, true)
			else:
				_block("control_busy")
		elif state.get("mode") == "RELEASED" and state.get("release_confirmed", false) and (allow_released_session or may_resume or state.get("reconnect_ready", false)):
			_request("set_mode", {"mode": "SIM"}, now, true)
		elif state.get("mode") == "SIM" and state.get("desired_mode") == "SIM":
			phase = "READY"
		else:
			_block("TRAINER_MODE_KEPT")
	elif command in ["heartbeat", "status"] and owned and phase != "SWITCHING":
		if _let_go(state):
			_start_over()
		elif not state.get("udp_owned", false) or (state.get("desired_mode") == "SIM" and state.get("desired_sim_backend") != "simulation") or state.get("desired_mode") not in ["SIM", "ERG"]:
			owned = false
			may_resume = false
			_block("TRAINER_TAKEN_OVER")

func tick(enabled: bool, grade: float, aero: float, now: float, erg_watts: int = 0, push_grade: float = 0.0, push_seconds: float = 0.0) -> void:
	requested_erg = clampi(erg_watts, 0, 1300)
	enabled = enabled and armed
	if not socket.is_bound() and not enabled: return
	if not _open():
		_block(String(TranslationServer.translate("TRAINER_COMMAND_SOCKET_UNAVAILABLE")))
		return
	if enabled and not enabled_before and phase != "RELEASING":
		phase = "PROBE"
		error = ""
		state = {}
		last_status = -100.0
		last_grade = INF
		last_push_grade = 0.0
		last_aero = INF
		last_target = -1
	if not enabled and enabled_before:
		release(now)
		armed = false
	if enabled and enabled_before and not erg_only and phase in ["PROBE", "READY", "ACTIVE"] and last_tick >= 0.0 and now - last_tick > STALL_S:
		_start_over()
	last_tick = now
	enabled_before = enabled
	_receive(now)
	if not pending.is_empty() and now >= float(pending.get("expires_at", INF)):
		# Do not retry a short force pulse after its intended lifetime.
		_block("TRAINER_PUSH_EXPIRED", true, now)
		return
	if not pending.is_empty() and now >= float(pending.retry_at):
		if pending.packet.has("push_duration_ms"):
			# A lost ACK must not replay a pulse with its old duration. Let
			# this tick send the current grade and remaining time under a new id.
			requests.erase(pending.packet.id)
			pending = {}
			last_grade = INF
		elif int(pending.tries) >= 3:
			var was_release: bool = pending.packet.command == "set_target_power"
			pending = {}
			# Mid-ride the bridge may only be out of breath: from here on just ask, until it answers.
			if not erg_only and enabled and (owned or resuming): _start_over()
			else: _block("FTP_NO_RESPONSE_FROM_BRIDGE", owned and not was_release, now)
		else:
			socket.put_packet(pending.raw) # Identical id, content and source port.
			pending.tries += 1
			pending.retry_at = now + 0.3 * pow(2.0, int(pending.tries))
	if (phase in ["PROBE", "READY", "ACTIVE", "RELEASING"] or (erg_only and phase == "BLOCKED")) and now - last_status >= 1.0:
		_request("status", {}, now)
		last_status = now
	if owned and phase == "ACTIVE" and now - last_heartbeat >= 1.0:
		_request("heartbeat", {}, now)
		last_heartbeat = now
	if not enabled or phase not in ["READY", "ACTIVE"] or not pending.is_empty(): return
	var push_supported: bool = state.get("push_grade_supported", false)
	var push_ms := clampi(floori(push_seconds * 1000.0), 0, 5000) if push_supported else 0
	push_grade = snappedf(clampf(push_grade, 0.0, PUSH_MAX_GRADE), 0.01) if push_ms > 0 else 0.0
	var push_edge := (push_grade > 0.0) != (last_push_grade > 0.0)
	if now - last_change < 0.2 and not push_edge: return
	var target_mode := "ERG" if requested_erg > 0 else "SIM"
	# An ERG-only trainer has no road mode; its page releases the trainer instead.
	if erg_only and target_mode == "SIM" and not state.get("simulation_supported", false): return
	if state.get("desired_mode", "SIM") != target_mode:
		# Switch modes only within our own session; never take over another controller.
		if not owned and state.get("udp_owned", false): return
		phase = "SWITCHING"
		_request("set_mode", {"mode": target_mode}, now, true)
		last_change = now
		return
	if target_mode == "ERG":
		var erg_target := supported_power(requested_erg)
		if erg_target != last_target:
			_request("set_target_power", {"watts": erg_target, "ramp_w_per_s": 300.0}, now, true)
			last_change = now
		return
	grade = snappedf(clampf(grade, -20.0, 20.0), 0.01)
	aero = snappedf(clampf(aero, 0.0, 1.0), 0.01)
	var road_supported: bool = state.get("road_cassette_supported", false) == true
	var cassette_edge := road_supported and road_cassette != last_road_cassette
	if not push_edge and not cassette_edge and absf(push_grade - last_push_grade) < PUSH_GRADE_DEADBAND and absf(grade - last_grade) < 0.05 and (not aero_supported or absf(aero - last_aero) < 0.02): return
	var params := {"grade_pct": grade, "ramp_pct_per_s": clampf(grade_rate, 0.1, 100.0)}
	if aero_supported: params["aero_scale"] = aero
	if road_supported: params["cassette"] = "road" if road_cassette else "track"
	if push_grade > 0.0:
		params["push_grade_pct"] = push_grade
		params["push_duration_ms"] = push_ms
	_request("set_grade", params, now, true)
	last_grade = grade
	last_push_grade = push_grade
	last_aero = aero
	last_road_cassette = road_cassette
	last_change = now

func close() -> void:
	if socket.is_bound():
		release(Time.get_ticks_msec() / 1000.0)
		socket.close()



extends Node
## Receives Strava's OAuth redirect on this computer, so nobody has to copy the
## code from the address bar. Listens on loopback only, and only while the connect
## dialog is open. The random state proves that the answer belongs to our request.
signal received(result: Dictionary)
const PORTS := [18754, 28754, 38754, 48754]
const DEFAULT_PATH := "/strava/callback"
const MAX_REQUEST := 16384
const PEER_TIMEOUT_MS := 10000
var servers: Array[TCPServer] = []
var peers: Array[Dictionary] = []
var expected_state := ""
var callback_path := DEFAULT_PATH

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _exit_tree() -> void:
	stop()

## Returns the redirect_uri to send to Strava, or "" when nothing can listen there.
func start(configured: String, state: String) -> String:
	stop()
	expected_state = state
	var pattern := RegEx.create_from_string("^http://(localhost|127\\.0\\.0\\.1)(?::([0-9]+))?(/[^?#]*)?$")
	var parts := pattern.search(configured)
	if parts == null: return ""
	callback_path = parts.get_string(3) if parts.get_string(3).length() > 1 else DEFAULT_PATH
	var ports: Array = PORTS if parts.get_string(2).is_empty() else [int(parts.get_string(2))]
	for port in ports:
		if _listen(port): return "http://%s:%d%s" % [parts.get_string(1), port, callback_path]
	return ""

func _listen(port: int) -> bool:
	var ipv4 := TCPServer.new()
	if ipv4.listen(port, "127.0.0.1") != OK: return false
	servers = [ipv4]
	# Browsers may resolve localhost to ::1 first. Not every computer has IPv6.
	if not IP.get_local_addresses().has("0:0:0:0:0:0:0:1"): return true
	var ipv6 := TCPServer.new()
	if ipv6.listen(port, "::1") == OK: servers.append(ipv6)
	return true

func stop() -> void:
	for server in servers: server.stop()
	for entry in peers: entry.peer.disconnect_from_host()
	servers.clear()
	peers.clear()

func _process(_delta: float) -> void:
	for server in servers:
		while server.is_connection_available():
			peers.append({"peer": server.take_connection(), "data": PackedByteArray(), "since": Time.get_ticks_msec()})
	# Browsers open spare connections, so one silent connection must not block the rest.
	for entry in peers.duplicate():
		if not peers.has(entry): return # An accepted answer stopped the server.
		_read(entry)

func _read(entry: Dictionary) -> void:
	var peer: StreamPeerTCP = entry.peer
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - int(entry.since) > PEER_TIMEOUT_MS:
		peer.disconnect_from_host()
		peers.erase(entry)
		return
	var available := peer.get_available_bytes()
	if available <= 0: return
	entry.data.append_array(peer.get_data(available)[1])
	var request: String = entry.data.get_string_from_ascii()
	if not request.contains("\r\n\r\n") and entry.data.size() < MAX_REQUEST: return
	peers.erase(entry)
	_answer(peer, request)

func _answer(peer: StreamPeerTCP, request: String) -> void:
	var line := request.get_slice("\r\n", 0).split(" ")
	if line.size() != 3 or line[0] != "GET" or line[1].get_slice("?", 0) != callback_path:
		_reply(peer, "404 Not Found", "STRAVA_BROWSER_FAILED", "STRAVA_BROWSER_WRONG_REQUEST")
		return
	var result := parse(line[1])
	if expected_state.is_empty() or result.state != expected_state:
		_reply(peer, "400 Bad Request", "STRAVA_BROWSER_FAILED", "STRAVA_BROWSER_WRONG_REQUEST")
		return
	var issue := problem(result, expected_state)
	_reply(peer, "200 OK", "STRAVA_BROWSER_DONE" if issue.is_empty() else "STRAVA_BROWSER_FAILED",
		"STRAVA_BROWSER_RETURN" if issue.is_empty() else issue)
	stop()
	received.emit(result)

func _reply(peer: StreamPeerTCP, status: String, title: String, message: String) -> void:
	var heading := String(TranslationServer.translate(title)).xml_escape()
	var text := String(TranslationServer.translate(message)).xml_escape()
	# replaceState removes the one-time code from the address bar and history.
	var html := """<!DOCTYPE html><html lang="%s"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>V&eacute;lodrome</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#f5f1e7;color:#122c50;font:18px/1.5 Arial,sans-serif}main{max-width:32rem;margin:1rem;padding:2rem;background:#fffdf8;border:2px solid #164e98;border-radius:14px}h1{margin-top:0;font-size:1.6rem}</style></head>
<body><main><h1>%s</h1><p>%s</p></main><script>history.replaceState(null,"","/")</script></body></html>""" % [TranslationServer.get_locale().left(2), heading, text]
	var body := html.to_utf8_buffer()
	var head := "HTTP/1.1 %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n" % [status, body.size()]
	peer.put_data(head.to_ascii_buffer() + body)
	peer.disconnect_from_host()

## Accepts the callback path, a full URL pasted from the address bar, or a bare code.
static func parse(text: String) -> Dictionary:
	var result := {"code": "", "scope": "", "state": "", "error": ""}
	text = text.strip_edges()
	if not text.contains("="):
		if not text.contains("/"): result.code = text
		return result
	var query := text.substr(text.find("?") + 1).get_slice("#", 0)
	for pair in query.split("&", false):
		var key := pair.get_slice("=", 0)
		if result.has(key): result[key] = pair.substr(key.length() + 1).uri_decode()
	return result

## Returns the translation key of the problem, or an empty string.
static func problem(result: Dictionary, state: String) -> String:
	if not result.state.is_empty() and result.state != state: return "STRAVA_CLIENT_OLD_CALLBACK"
	if not result.error.is_empty(): return "STRAVA_CLIENT_STRAVA_PERMISSION_WAS_DENIED_TRY_RECONNECTING"
	if result.code.is_empty(): return "STRAVA_CLIENT_NO_AUTHORISATION_CODE_SUPPLIED"
	if not result.scope.is_empty() and not result.scope.split(",").has("activity:write"):
		return "STRAVA_CLIENT_STRAVA_DID_NOT_GRANT_ACTIVITY_WRITE_PERMISSION_RECONNECT_AND_APPROVE_U"
	return ""

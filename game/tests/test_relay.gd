extends SceneTree
## Nur zum Testen auf dem eigenen Rechner (127.0.0.1): verhält sich wie relay/worker.js.
##   godot --headless --path . -s res://tests/test_relay.gd
## Nach -- : --port=8787  --lag=150-300 (jede Nachricht so viele ms später, die Reihenfolge bleibt wie bei jedem WebSocket)
##   --stall=2 (alle paar Sekunden steht die Leitung eines Mitspielers so lange still, dann kommt alles auf einmal)
##   --stats=datei (Nachrichten und Bytes je Sekunde, größte Nachricht)

const MAX_PLAYERS := 8

var server := TCPServer.new()
var pending: Array[WebSocketPeer] = []
var peers := {}   # id -> WebSocketPeer
var lag := Vector2.ZERO
var stall := 0.0
var stats_file := ""
var rng := RandomNumberGenerator.new()
var queue: Array = []        # [wann (ms), an wen, Text, von wem (0 = Relay)]
var last := {}               # "von>an" -> wann die letzte dort ankommt
var up: Array = []           # [wann, von, Text]: unterwegs zum Relay
var stalled := {}            # id -> bis wann
var next_stall := 0.0
var sec := {"t": 0, "in": 0, "in_b": 0, "out": 0, "out_b": 0}
var seconds: Array = []
var biggest := {}            # Art -> Bytes


func _init() -> void:
	var port := 8787
	for arg in OS.get_cmdline_user_args():
		var v := arg.get_slice("=", 1)
		if arg.begins_with("--port="):
			port = int(v)
		elif arg.begins_with("--lag="):
			lag = Vector2(float(v.get_slice("-", 0)), float(v.get_slice("-", 1)))
		elif arg.begins_with("--stall="):
			stall = float(v)
		elif arg.begins_with("--stats="):
			stats_file = v
	if server.listen(port, "127.0.0.1") != OK:
		quit(1)


func _send(to: int, text: String, from := 0) -> void:
	var now := Time.get_ticks_msec()
	var at: float = maxf(now + rng.randf_range(lag.x, lag.y) * 0.5, last.get(to, 0.0))
	if stalled.get(to, 0.0) > at:
		at = stalled[to]
	last[to] = at
	queue.append([at, to, text, from])


func _count(way: String, bytes: int) -> void:
	sec[way] += 1
	sec[way + "_b"] += bytes


func _tick_stats() -> void:
	var t := Time.get_ticks_msec() / 1000
	if t == sec["t"]:
		return
	if sec["in"] > 0:
		sec["peers"] = peers.size()
		seconds.append(sec)
	sec = {"t": t, "in": 0, "in_b": 0, "out": 0, "out_b": 0}
	if stats_file != "":
		var f := FileAccess.open(stats_file, FileAccess.WRITE)
		f.store_string(JSON.stringify({"seconds": seconds, "biggest": biggest}))


func _process(_delta: float) -> bool:
	var now := float(Time.get_ticks_msec())
	_tick_stats()
	if stall > 0.0 and now > next_stall:
		next_stall = now + rng.randf_range(4000, 9000)
		var who := peers.keys().filter(func(id): return id != 1)
		if not who.is_empty():
			stalled[who.pick_random()] = now + stall * 1000.0
	while server.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 1 << 18
		ws.outbound_buffer_size = 1 << 18
		ws.accept_stream(server.take_connection())
		pending.append(ws)
	for ws: WebSocketPeer in pending.duplicate():
		ws.poll()
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			pending.erase(ws)
			var host := ws.get_requested_url().contains("role=host")
			var reason := ""
			if host and peers.has(1):
				reason = "taken"
			elif not host and not peers.has(1):
				reason = "no room"
			elif peers.size() >= MAX_PLAYERS:
				reason = "full"
			if reason != "":
				ws.send_text(JSON.stringify({"type": "error", "reason": reason}))
				ws.close(1000, reason)
				_closing.append(ws)
				continue
			var id: int = 1 if host else maxi(1, peers.keys().max()) + 1
			peers[id] = ws
			last.erase(id)
			_send(id, JSON.stringify({"type": "welcome", "id": id}))
	for ws: WebSocketPeer in _closing.duplicate():
		ws.poll()
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_closing.erase(ws)
	for id in peers.keys():
		if not peers.has(id):
			continue
		var ws: WebSocketPeer = peers[id]
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var raw := ws.get_packet()
			_count("in", raw.size())
			var at: float = maxf(now + rng.randf_range(lag.x, lag.y) * 0.5, last.get(-id, 0.0))
			if stalled.get(id, 0.0) > at:
				at = stalled[id]
			last[-id] = at
			up.append([at, id, raw])
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			peers.erase(id)
			up = up.filter(func(u): return u[1] != id)
			if id == 1:
				for other in peers.keys():
					peers[other].send_text(JSON.stringify({"type": "error", "reason": "host left"}))
					peers[other].close(1000, "host left")
					_closing.append(peers[other])
				peers.clear()
				queue.clear()
			elif peers.has(1):
				_send(1, JSON.stringify({"type": "leave", "id": id}))
	for u in up.filter(func(u): return u[0] <= now):
		_relay(u[1], u[2])
	up = up.filter(func(u): return u[0] > now)
	for q in queue.filter(func(q): return q[0] <= now):
		if peers.has(q[1]):
			_count("out", (q[2] as String).to_utf8_buffer().size())
			peers[q[1]].send_text(q[2])
	queue = queue.filter(func(q): return q[0] > now)
	return false


var _closing: Array[WebSocketPeer] = []


func _relay(id: int, raw: PackedByteArray) -> void:
	if raw.size() > 65536:
		return   # verwirft auch worker.js
	var msg = JSON.parse_string(raw.get_string_from_utf8())
	var out := JSON.stringify({"type": "msg", "from": id, "d": msg["d"]})
	if msg["d"] is Dictionary and not msg["d"].is_empty():
		var what := str(msg["d"].keys()[0])
		if what == "ev":
			what += " " + str(msg["d"]["ev"][0])
		biggest[what] = maxi(biggest.get(what, 0), raw.size())
	for other in peers:
		if other == id or (id != 1 and other != 1) or (id == 1 and int(msg.get("to", 0)) not in [0, other]):
			continue
		_send(other, out, id)

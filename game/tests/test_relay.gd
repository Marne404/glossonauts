extends SceneTree
## Nur zum Testen auf dem eigenen Rechner (127.0.0.1): verhält sich wie relay/worker.js.
##   godot --headless --path . -s res://tests/test_relay.gd

var server := TCPServer.new()
var pending: Array[WebSocketPeer] = []
var peers := {}   # id -> WebSocketPeer
var next_id := 2


func _init() -> void:
	if server.listen(8787, "127.0.0.1") != OK:
		quit(1)


func _process(_delta: float) -> bool:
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
			var id := 1 if host else next_id
			if not host:
				next_id += 1
			peers[id] = ws
			ws.send_text(JSON.stringify({"type": "welcome", "id": id}))
	for id in peers.keys():
		var ws: WebSocketPeer = peers[id]
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var msg = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			var out := JSON.stringify({"type": "msg", "from": id, "d": msg["d"]})
			for other in peers:
				if other == id or (id != 1 and other != 1) or (id == 1 and int(msg["to"]) not in [0, other]):
					continue
				peers[other].send_text(out)
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			peers.erase(id)
			if peers.has(1):
				peers[1].send_text(JSON.stringify({"type": "leave", "id": id}))
	return false

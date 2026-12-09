extends Node
## Verbindung über das kleine Relay (Cloudflare Worker, siehe relay/).
## Die Lehrkraft ist der Host: Ihr Spiel entscheidet alles, das Relay reicht nur Nachrichten weiter.

signal joined(my_id: int)
signal peer_left(id: int)
signal message(from: int, data: Dictionary)
signal failed(reason: String)

var socket: WebSocketPeer
var my_id := 0
var is_host := false


static func relay_url() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			return arg.trim_prefix("--relay=")
	if OS.has_feature("web"):
		# Nur beim lokalen Testen darf die Adresse das Relay bestimmen
		var host := str(JavaScriptBridge.eval("location.hostname", true))
		if host in ["localhost", "127.0.0.1"]:
			return "ws://127.0.0.1:8787"
	return str(ProjectSettings.get_setting("glossonauts/relay_url", ""))


func open(code: String, host: bool) -> void:
	close()
	is_host = host
	var url := relay_url()
	if url == "":
		failed.emit("no relay")
		return
	socket = WebSocketPeer.new()
	socket.inbound_buffer_size = 1 << 18
	socket.outbound_buffer_size = 1 << 18
	if socket.connect_to_url("%s/room/%s?role=%s" % [url, code, "host" if host else "join"]) != OK:
		socket = null
		failed.emit("connect")


func close() -> void:
	if socket:
		socket.close()
	socket = null
	my_id = 0


func online() -> bool:
	return socket != null and my_id != 0


## to = 0: an alle anderen
func send(data: Dictionary, to := 0) -> void:
	if socket and socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify({"to": to, "d": data}))


func _process(_delta: float) -> void:
	if socket == null:
		return
	socket.poll()
	while socket and socket.get_available_packet_count() > 0:
		var msg = JSON.parse_string(socket.get_packet().get_string_from_utf8())
		if not msg is Dictionary:
			continue
		match str(msg.get("type", "")):
			"welcome":
				my_id = int(msg["id"])
				joined.emit(my_id)
			"leave":
				peer_left.emit(int(msg["id"]))
			"error":
				var reason := str(msg.get("reason", ""))
				close()
				failed.emit(reason)
			"msg":
				if msg.get("d") is Dictionary:
					message.emit(int(msg["from"]), msg["d"])
	if socket and socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		close()
		failed.emit("closed")

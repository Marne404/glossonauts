extends RefCounted
## Zwischen den Spielern: geben, Tauziehen, grüßen, Emotes, Gehen der anderen (kitchen_fx/geben.gd).
## PART=give (ich gebe und bekomme) | tug (ich ziehe, ich halte) | peers (zwei andere, Kamera daneben) | emotes | mine (eigene Emotes)
##      | walk (Mitspieler mit 10 ruckelnden Meldungen je Sekunde, misst das Ruckeln) | careless
##      Mehrere mit Komma. ITEMS=ntomata,ladi DIST=1.4

var f
var k
var dist := 1.4
var things := ["ntomata", "ladi", "piato", "karpouzi"]


var began := false


## (mehrere Teile hintereinander: gezählt wird ab dem ersten)
func start() -> void:
	if not began:
		f.start()
	began = true


## Meldung wie aus dem Netz
func moved(id: int, at: Vector3, yaw: float, pitch := 0.0) -> void:
	k._peer(id)
	k.peers[id]["pos"] = at
	k.peers[id]["yaw"] = yaw
	k.peers[id]["pitch"] = pitch


func put(id: int, at: Vector3, look: Vector3, pitch := 0.0) -> void:
	moved(id, at, atan2(-(look.x - at.x), -(look.z - at.z)), pitch)


func give_to(who: int, id: String) -> void:
	var uid: int = k.held_by(who)
	if uid:
		k._remove_item(uid)
	k.perform(who, "take", id)


## Auf die andere Figur klicken
func click(who: int, target: int) -> void:
	for it in k.items.values():
		it["got_ms"] = -9999
	k.perform(who, "player", target)


func clear() -> void:
	for uid in k.items.keys():
		k._remove_item(uid)


func pulls(who: int, n: int, every: float) -> void:
	for i in n:
		if k.tug.is_empty():
			return
		# (die Schutzzeiten zählen echte Zeit, der Film läuft schneller)
		k.tug["last"].clear()
		k.perform(who, "pull", null)
		await f.wait(every)


func run(film) -> void:
	f = film
	k = f.k
	if OS.has_environment("DIST"):
		dist = float(OS.get_environment("DIST"))
	if OS.has_environment("ITEMS"):
		things = OS.get_environment("ITEMS").split(",")
	for part in (OS.get_environment("PART") if OS.has_environment("PART") else "give").split(","):
		k.tug = {}
		clear()
		for id in k.peers.keys():
			k._remove_peer(id)
		f.player_view()
		await call(part)


## Ich in der Mitte der Küche, die andere Figur vor mir
func face() -> void:
	f.player(Vector3(-0.2, 0, -1.2), Vector3(-0.2 + dist, 1.05, -1.2))
	put(7, Vector3(-0.2 + dist, 0, -1.2), Vector3(-0.2, 0, -1.2))


func give() -> void:
	face()
	await f.wait(1.2)
	start()
	for id in things:
		give_to(k.my_id, id)
		f.mark("ich habe " + id)
		await f.wait(1.0)
		f.mark("ich gebe " + id)
		k.player.reach(k.peers[7]["pos"] + Vector3(0, 1.1, 0))
		click(k.my_id, 7)
		await f.wait(1.8)
		f.mark("ich bekomme " + id)
		click(7, k.my_id)
		await f.wait(1.8)
		clear()
		await f.wait(0.3)


func tug() -> void:
	face()
	await f.wait(1.2)
	start()
	var id: String = things[0]
	give_to(7, id)
	await f.wait(1.7)
	f.mark("ich ziehe, die andere haelt dagegen, ich gewinne")
	click(k.my_id, 7)
	pulls(7, 9, 0.24)
	await pulls(k.my_id, 30, 0.15)
	await f.wait(2.6)
	f.mark("sie zieht an meinem, ich verliere")
	click(7, k.my_id)
	pulls(k.my_id, 9, 0.26)
	await pulls(7, 30, 0.15)
	await f.wait(2.6)
	f.mark("ich ziehe, sie behaelt es")
	click(k.my_id, 7)
	pulls(k.my_id, 6, 0.3)
	await f.wait(0.4)
	await pulls(7, 30, 0.13)
	await f.wait(2.2)


## Man wird gezogen, während man woandershin schaut
func away() -> void:
	face()
	f.player(Vector3(-0.2, 0, -1.2), Vector3(-0.4, 1.0, -3.4))
	await f.wait(1.0)
	start()
	give_to(k.my_id, things[0])
	await f.wait(1.7)
	f.mark("sie zieht von der Seite")
	click(7, k.my_id)
	pulls(k.my_id, 20, 0.2)
	await pulls(7, 30, 0.14)
	await f.wait(2.0)


func peers() -> void:
	var a := Vector3(-0.7, 0, -1.7)
	var b := a + Vector3(dist, 0, 0)
	f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	put(7, a, b)
	put(8, b, a)
	var mid := (a + b) * 0.5
	f.cam(mid + Vector3(0.1, 1.3, 1.95), mid + Vector3(0, 0.98, 0), 56.0)
	await f.wait(1.2)
	start()
	for id in things:
		give_to(7, id)
		await f.wait(0.9)
		f.mark("7 gibt " + id)
		click(7, 8)
		await f.wait(2.4)
		f.mark("7 zieht an " + id)
		click(7, 8)
		pulls(8, 12, 0.24)
		await pulls(7, 30, 0.16)
		await f.wait(2.6)
		clear()
	f.mark("gruessen")
	click(7, 8)
	await f.wait(2.8)


func emotes() -> void:
	face()
	await f.wait(1.0)
	start()
	if OS.has_environment("HOLD"):
		give_to(7, OS.get_environment("HOLD"))
		await f.wait(0.8)
	for e in k.EMOTES:
		f.mark(e[0])
		k.perform(7, "emote", e[0])
		await f.wait(2.6)
	f.mark("gruesst mich")
	click(7, k.my_id)
	await f.wait(2.4)


func mine() -> void:
	face()
	await f.wait(1.0)
	start()
	if OS.has_environment("HOLD"):
		give_to(k.my_id, OS.get_environment("HOLD"))
		await f.wait(0.8)
	for e in k.EMOTES:
		f.mark(e[0])
		k.request("emote", e[0])
		await f.wait(2.6)


## Weg um den Tisch, gemeldet wie von sync(): alle 0,1 s, mit schwankender Laufzeit
func path(t: float) -> Array:
	var pts := [Vector3(-2.0, 0, -1.6), Vector3(1.8, 0, -1.6), Vector3(1.8, 0, -0.4), Vector3(-1.2, 0, -0.4)]
	var way := 2.4 * maxf(t, 0.0)
	for i in pts.size() - 1:
		var l: float = pts[i].distance_to(pts[i + 1])
		var d: Vector3 = (pts[i + 1] - pts[i]).normalized()
		var yaw := atan2(-d.x, -d.z)
		if way < l:
			return [pts[i] + d * way, yaw]
		way -= l
		if i < pts.size() - 2:
			# auf der Stelle drehen
			if way < 0.9:
				var n: Vector3 = (pts[i + 2] - pts[i + 1]).normalized()
				return [pts[i + 1], lerp_angle(yaw, atan2(-n.x, -n.z), way / 0.9)]
			way -= 0.9
	return [pts[-1], PI * 0.5 + minf(way, 2.0) * 0.8]


func walk() -> void:
	f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	f.cam(Vector3(0, 1.75, 1.9), Vector3(0, 0.75, -1.1), 62.0)
	moved(7, path(0)[0], path(0)[1])
	if OS.has_environment("HOLD"):
		give_to(7, OS.get_environment("HOLD"))
	await f.wait(1.0)
	start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var t := 0.0
	var next := 0.0
	var queue := []
	var last = null
	var speeds := []
	var jerk := 0.0
	var turn := 0.0
	var was: Vector3 = k.peers[7]["scout"].position
	var yaw_was: float = k.peers[7]["scout"].rotation.y
	var tv := 0.0
	while t < 7.6:
		await f.process_frame
		var dt := 1.0 / 30.0
		t += dt
		if t >= next:
			next += 0.1
			var p := path(t)
			p[0] = (p[0] as Vector3).snapped(Vector3.ONE * 0.01)
			if last == null or p != last:
				queue.append([t + rng.randf_range(0.02, 0.07), p])
				last = p
		while not queue.is_empty() and queue[0][0] <= t:
			moved(7, queue[0][1][0], queue[0][1][1])
			queue.pop_front()
		var now: Vector3 = k.peers[7]["scout"].position
		var v := was.distance_to(now) / dt
		var w := angle_difference(yaw_was, k.peers[7]["scout"].rotation.y) / dt
		if not speeds.is_empty():
			jerk += absf(v - speeds[-1])
			turn += absf(w - tv)
		tv = w
		speeds.append(v)
		was = now
		yaw_was = k.peers[7]["scout"].rotation.y
	var even := speeds.slice(24, 44)
	print("FILM_ geradeaus %.2f bis %.2f m/s (vorher 1.2 bis 3.7)" % [even.min(), even.max()])
	print("FILM_ Ruckeln Tempo %.3f m/s je Bild, Drehung %.3f rad/s je Bild, Spitze %.2f m/s" % [jerk / speeds.size(), turn / speeds.size(), speeds.max()])


## Unachtsam: gleich weitermachen, doppelt klicken, werfen, weggehen, von vorn – mitten in jeder Bewegung
func careless() -> void:
	face()
	await f.wait(1.0)
	start()
	give_to(k.my_id, "ntomata")
	await f.wait(0.8)
	f.mark("geben, doppelt")
	click(k.my_id, 7)
	click(k.my_id, 7)
	await f.wait(0.3)
	f.mark("sie wirft sofort")
	k.perform(7, "throw", [0.3, 0.2, 1.0])
	await f.wait(1.2)
	give_to(7, "psomi")
	await f.wait(1.7)
	f.mark("Tauziehen, sie legt ab")
	click(k.my_id, 7)
	await pulls(k.my_id, 3, 0.15)
	k.perform(7, "place", [k.peers[7]["pos"].x, 0.0, -0.6])
	await f.wait(1.0)
	give_to(7, "piato")
	await f.wait(1.7)
	f.mark("Tauziehen, sie geht weg")
	click(k.my_id, 7)
	await pulls(k.my_id, 2, 0.15)
	k._on_peer_left(7)
	await f.wait(1.2)
	face()
	await f.wait(0.8)
	give_to(7, "ladi")
	await f.wait(1.7)
	f.mark("Tauziehen, von vorn")
	click(k.my_id, 7)
	await pulls(k.my_id, 2, 0.15)
	k.reset()
	await f.wait(1.0)
	give_to(k.my_id, "ladi")
	await f.wait(0.6)
	f.mark("geben, sie geht dabei weg")
	click(k.my_id, 7)
	await f.wait(0.2)
	k._on_peer_left(7)
	await f.wait(1.0)

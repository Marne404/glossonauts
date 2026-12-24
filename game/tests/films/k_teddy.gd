extends RefCounted
## Das Suchspiel mit dem Teddy. PART=
##   spots  jedes Versteck: aus der Raummitte, beim Hervorlinsen, von nah (FPS=1 COLS=6; ROOMS=garden für einen Raum)
##   acts   jeder Handgriff von nah (FPS=6), ONLY=wave,giggle
##   found  finden, tanzen, weg – Augen des Spielers (FPS=6), SPOTS=living/1,garden/0
##   wild   wie ein unachtsames Kind: doppelt klicken, ausschalten, weglaufen
## PEER=1 (bei found): eine andere Figur findet ihn

const Rooms := preload("res://scripts/rooms.gd")
## Von hier schaut man sich gewöhnlich um (Raumkoordinaten)
const STAND := {"kitchen": Vector3(0.4, 0, 1.75), "living": Vector3(0.9, 0, -0.4), "bedroom": Vector3(1.2, 0, -0.2), "bathroom": Vector3(-0.6, 0, 0.3), "garden": Vector3(1.0, 0, -1.6)}

var f
var n := 0


func run(film) -> void:
	f = film
	seed(5)
	f.k.player.set_physics_process(false)
	var part := OS.get_environment("PART") if OS.has_environment("PART") else "spots"
	if OS.has_environment("MISSION"):
		# mit einem laufenden Auftrag daneben (bedroom/change: Kleider im Schrank)
		var m := OS.get_environment("MISSION").split("/")
		for j in Rooms.missions(m[0]).size():
			if Rooms.missions(m[0])[j]["key"] == m[1]:
				f.h.pick_mission(m[0], j)
	go("kitchen", 0)
	await f.wait(0.5)
	await call(part)


## Teddy hierhin (als hätte ihn der Host dort versteckt)
func go(key: String, i: int) -> void:
	if key == "bedroom":
		f.h.state[key]["wardrobe"] = 1
		f.h._show(key, "wardrobe", true)
	f.h.teddy.show_spot("", 0)
	f.h.hide_game = {"room": key, "i": i, "found": {}, "t": 0.0, "hint": false}
	f.h._show_bear()


func at(key: String, i: int) -> Vector3:
	return Rooms.center(key) + Rooms.HIDES[key][i][0]


## bis zur nächsten vollen Sekunde (+ s) nach dem Start
func until(s: float) -> void:
	while Engine.get_frames_drawn() < f._frame0 + int(s * 30.0):
		await f.process_frame


func look(from: Vector3, to: Vector3) -> void:
	f.player(from, to)
	f.player_view()


## Nah: ein paar Schritte davor, auf Augenhöhe eines Kindes
func near(key: String, i: int, d := 1.25) -> Vector3:
	var p := at(key, i)
	var peek: Vector3 = Rooms.HIDES[key][i][3].get("peek", Vector3.ZERO)
	var outs: Array = Rooms.HIDES[key][i][3]["out"]
	var yaw: float = Rooms.HIDES[key][i][1]
	var dir: Vector3 = (Rooms.center(key) + outs[0] - p) * Vector3(1, 0, 1) if not outs.is_empty() else Vector3(sin(yaw), 0, cos(yaw))
	return Rooms.clamp_to_room(p + peek + dir.normalized() * d, key, 0.3) * Vector3(1, 0, 1)


func spots() -> void:
	var list := OS.get_environment("ROOMS").split(",") if OS.has_environment("ROOMS") else PackedStringArray(Rooms.HIDES.keys())
	for key in list:
		for i in Rooms.HIDES[key].size():
			go(key, i)
			f.k.player.global_position = Rooms.center(key) + STAND[key]
			if n == 0:
				await f.wait(0.5)
				f.start()
			f.mark("%s %d %s" % [key, i, Rooms.HIDES[key][i][2]])
			look(Rooms.center(key) + STAND[key], at(key, i) + Vector3(0, 0.15, 0))
			await until(n + 0.5)
			f.h.teddy.play("peek")
			await until(n + 1.5)
			look(near(key, i), at(key, i) + (Rooms.HIDES[key][i][3].get("peek", Vector3.ZERO) as Vector3) * 0.5 + Vector3(0, 0.15, 0))
			await until(n + 2.8)
			n += 3


func acts() -> void:
	var list := OS.get_environment("ONLY").split(",") if OS.has_environment("ONLY") else PackedStringArray(["ear", "look", "peek", "giggle", "wave", "hop", "cover"])
	go("bedroom", 0)
	var p := at("bedroom", 0)
	look(p + Vector3(0.25, 0, -1.0), p + Vector3(0, 0.16, 0))
	f.cam(p + Vector3(0.3, 0.55, -0.95), p + Vector3(0, 0.17, 0), 34.0)
	await f.wait(0.5)
	f.start()
	for a in list:
		f.mark(a)
		f.h.teddy._t = 0.0
		f.h.teddy.play(a)
		await f.wait(float(f.h.teddy.ACTS[a]) + 0.2)


func found() -> void:
	var who: int = f.k.my_id
	if OS.has_environment("PEER"):
		who = 7
		f.k._peer(7)
	for s in (OS.get_environment("SPOTS") if OS.has_environment("SPOTS") else "living/1,bedroom/1,garden/0").split(","):
		var key := s.split("/")[0]
		var i := int(s.split("/")[1])
		go(key, i)
		var from := near(key, i, 2.0)
		if who == 7:
			f.k.peers[7]["pos"] = from
			f.k.peers[7]["yaw"] = atan2(-(at(key, i).x - from.x), -(at(key, i).z - from.z))
			(f.k.peers[7]["scout"] as Node3D).position = from
			var side := (at(key, i) - from).cross(Vector3.UP).normalized()
			f.k.player.global_position = from
			look(Rooms.clamp_to_room(from + side * 1.6 + (from - at(key, i)) * 0.4, key, 0.3) * Vector3(1, 0, 1), from.lerp(at(key, i), 0.7) + Vector3(0, 0.4, 0))
		else:
			look(from, at(key, i) + Vector3(0, 0.15, 0))
		await f.wait(0.7)
		if n == 0:
			f.start()
		n += 1
		f.mark("%s %d" % [key, i])
		await f.wait(0.3)
		f.h._hide_ms = -1000
		f.k.perform(who, "use", key + "/bear")
		if not f.h.teddy.dancing():
			print("FILM_ERROR nicht gefunden: ", s)
		await f.wait(float(OS.get_environment("AFTER")) if OS.has_environment("AFTER") else 4.0)


func wild() -> void:
	var h = f.h
	go("living", 2)
	look(near("living", 2, 1.6), at("living", 2))
	await f.wait(0.5)
	f.start()
	f.mark("doppelt klicken")
	for j in 5:
		f.k.perform(f.k.my_id, "use", str(h.hide_game["room"] if j == 0 else "") + "/bear")
		f.k.perform(f.k.my_id, "use", "living/bear")
		await f.wait(0.1)
	if int(h.hide_game["found"].get(f.k.my_id, 0)) != 1:
		print("FILM_ERROR gezählt: ", h.hide_game["found"])
	for t in [0.1, 0.5, 1.2, 3.4]:
		f.mark("aus nach %.1f" % t)
		go("living", 2)
		await f.wait(0.8)
		h._hide_ms = -1000
		f.k.perform(f.k.my_id, "use", "living/bear")
		await f.wait(t)
		f.k.perform(f.k.my_id, "hide", false)
		await f.wait(0.3)
		if h.teddy.visible or h.teddy.dancing():
			print("FILM_ERROR noch da")
		f.k.perform(f.k.my_id, "hide", true)
	f.mark("Schrank auf, während er wackelt")
	go("bedroom", 1)
	h.state["bedroom"]["wardrobe"] = 0
	h._show("bedroom", "wardrobe", true)
	look(near("bedroom", 1, 1.8), at("bedroom", 1))
	await f.wait(0.5)
	h.teddy.play("rattle")
	await f.wait(0.4)
	f.k.perform(f.k.my_id, "use", "bedroom/wardrobe")
	await f.wait(1.2)
	f.mark("weglaufen")
	h._hide_ms = -1000
	f.k.perform(f.k.my_id, "use", "bedroom/bear")
	await f.wait(0.6)
	look(Rooms.center("garden"), Rooms.center("garden") + Vector3(0, 0, 3))
	await f.wait(4.0)
	f.k.reset()
	await f.wait(0.5)

extends RefCounted
## Der Hund für sich allein, jede Stimmung.  PART="calm hungry beg happy" [CAM=front|side|face|far] FPS=6 tools/film.sh hund

const Rooms := preload("res://scripts/rooms.gd")

## Der Auftrag aus Sicht eines Spielers: PART=mission [CAM=…] [NEAR=1: dicht am Napf]
## Kamera in Koordinaten des Hundes (+z = vorn): [Ort, Blickpunkt, Öffnung]
const CAMS := {"front": [Vector3(-1.0, 0.85, 1.9), Vector3(0.0, 0.35, 0.1), 38.0], "side": [Vector3(-2.1, 0.65, 0.2), Vector3(0.0, 0.42, 0.25), 40.0],
	"face": [Vector3(-0.65, 0.95, 1.5), Vector3(0.0, 0.72, 0.5), 26.0], "far": [Vector3(-1.5, 1.6, 2.6), Vector3(0.0, 0.3, 0.2), 45.0]}


func run(f) -> void:
	var c := Rooms.center("garden")
	var r: Node3D = f.h.rooms["garden"]
	var dog = r.dog
	f.k.player.set_physics_process(false)
	f.k.player.global_position = c + Vector3(3.4, 0, -1.6)
	if OS.get_environment("PART") == "wild":
		await _wild(f, c, dog)
		return
	if OS.get_environment("PART") == "mission":
		await _mission(f, c, dog)
		return
	var cam: Array = CAMS[OS.get_environment("CAM") if OS.has_environment("CAM") else "front"]
	f.cam(dog.to_global(cam[0]), dog.to_global(cam[1]), cam[2])
	(f.h.npcs["garden"]["node"] as Node3D).scale = Vector3.ONE * 0.001
	await f.wait(0.5)
	f.start()
	for part in OS.get_environment("PART").split(" ", false):
		f.mark(part)
		match part:
			"hungry":
				dog.mood = "hungry"
				await f.wait(9.4)
			"beg", "happy", "play", "wait":
				dog.mood = part
				for i in 30:
					dog.watch(f.k.player.global_position + Vector3(0.0, 1.0, 0.0), 0.3)
					await f.wait(0.1)
			"eat":
				dog.mood = "calm"
				dog.set_food(1.0)
				dog.eat()
				await f.wait(7.0)
			"zeit":
				# Kosten je Bild: Leben und Haltung (Mikrosekunden)
				var t0 := Time.get_ticks_usec()
				for n in 200:
					dog._process(1.0 / 60.0)
				var t1 := Time.get_ticks_usec()
				for n in 200:
					dog._pose(1.0 / 60.0)
				print("FILM_ZEIT Leben %.0f µs, Haltung %.0f µs" % [(t1 - t0) / 200.0, (Time.get_ticks_usec() - t1) / 200.0])
				await f.wait(0.2)
			"pet":
				dog.mood = "happy"
				for i in 25:
					dog.pet(dog.head_top() + Vector3(0, 0.03, 0))
					await f.wait(0.1)
			"go":
				dog.mood = "calm"
				dog.go_to(c + Vector3(3.6, 0, -2.0), true)
				await f.wait(1.6)
				dog.go_home()
				await f.wait(3.5)
			_:
				dog.mood = "calm"
				dog._habit = "" if part == "calm" else part
				dog._habit_t = 0.0
				dog._habit_for = 3.4
				await f.wait(3.4)


## Hinschauen, die Dose holen, zurückkommen, füttern, zusehen
func _mission(f, c: Vector3, dog) -> void:
	var see: Vector3 = c + (Vector3(5.3, 0.45, -2.5) if OS.has_environment("NEAR") else Vector3(5.3, 0.6, -1.75))
	var at: Vector3 = c + (Vector3(4.55, 0, -1.75) if OS.has_environment("NEAR") else Vector3(3.6, 0, -2.2))
	f.k.player.set_physics_process(true)
	for i in Rooms.missions("garden").size():
		if Rooms.missions("garden")[i]["key"] == "dog":
			f.h.pick_mission("garden", i)
	f.player(at, see)
	if OS.has_environment("CAM"):
		var cam: Array = CAMS[OS.get_environment("CAM")]
		f.cam(dog.to_global(cam[0]), dog.to_global(cam[1] + Vector3(0.1, 0.1, 0.1)), cam[2] + 8.0)
	else:
		f.player_view()
	f.start()
	f.mark("0 Wunsch")
	await f.wait(12.0)
	f.mark("1 Dose, noch weit weg")
	f.player(c + Vector3(0.6, 0, -3.2), see)
	await f.hold("trofi")
	await f.wait(3.2)
	f.mark("2 nah")
	f.player(at, see)
	await f.wait(2.0)
	f.mark("3 in den Napf")
	await f.use("garden", "dogbowl")
	await f.wait(17.0)


## Wie ein unachtsames Kind: leerer Klick, werfen, hinstellen, doppelt klicken, mitten im Gießen wechseln, weglaufen
func _wild(f, c: Vector3, dog) -> void:
	var i := 0
	for n in Rooms.missions("garden").size():
		if Rooms.missions("garden")[n]["key"] == "dog":
			i = n
	f.h.pick_mission("garden", i)
	f.player(c + Vector3(3.6, 0, -2.2), c + Vector3(5.3, 0.6, -1.75))
	f.player_view()
	f.start()
	f.mark("leere Hand")
	await f.use("garden", "dogbowl", 0.6)
	f.mark("falsches Ding")
	await f.hold("sporoi")
	await f.use("garden", "dogbowl", 0.8)
	await f.hold("")
	f.mark("werfen")
	await f.hold("trofi")
	await f.wait(0.8)
	f.req("throw", [0.6, 0.1, -0.5])
	await f.wait(2.0)
	f.mark("neu holen, zweimal klicken (auf den Hund)")
	for uid in f.k.items.keys():
		f.k._remove_item(uid)
	await f.hold("trofi")
	await f.wait(0.6)
	f.req("use", "garden/dog")
	f.req("use", "garden/dog")
	await f.wait(1.3)
	f.mark("anderer Auftrag mitten im Gießen")
	f.h.pick_mission("garden", 0)
	await f.wait(4.0)
	f.mark("wieder der Hund, füttern, weglaufen")
	f.h.pick_mission("garden", i)
	await f.hold("trofi")
	await f.wait(0.5)
	await f.use("garden", "dogbowl", 2.0)
	f.k.player.global_position = Vector3.ZERO
	await f.wait(0.6)
	f.player(c + Vector3(3.6, 0, -2.2), c + Vector3(5.3, 0.6, -1.75))
	await f.wait(3.0)
	print("WILD Futter ", dog.food(), " Stimmung ", dog.mood, " Dose ", f.k.source_looks["trofi"].scale)

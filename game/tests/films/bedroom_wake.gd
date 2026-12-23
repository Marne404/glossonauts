extends RefCounted
## Wecker stellen aus der Sicht des Kindes: tools/film.sh bedroom_wake
##   PART=play (Auftrag, normale Klicks) | fast (so schnell es geht, über die Sieben hinaus) | hours (alle 12 Stellungen nah)
##   AT=1.7 Abstand zum Wecker · CAM=clock|girl (statt der Augen des Kindes)

const Rooms := preload("res://scripts/rooms.gd")


func run(f) -> void:
	var h: Node3D = f.h
	var part := OS.get_environment("PART")
	var away := float(OS.get_environment("AT")) if OS.has_environment("AT") else 1.7
	var i := 0
	while Rooms.missions("bedroom")[i]["key"] != "wake":
		i += 1
	var c: Vector3 = Rooms.center("bedroom")
	var clock: Vector3 = h._place_of("bedroom", "alarm")
	f.k.player.global_position = c + Vector3(0.6, 0, 0.8)
	await f.wait(0.6)
	h.pick_mission("bedroom", i)
	f.player(Vector3(clock.x + 0.15, 0, clock.z - away), clock)
	f.player_view()
	match OS.get_environment("CAM"):
		"clock": f.cam(clock + Vector3(0.12, 0.35, -1.0), clock + Vector3(0, 0.02, 0), 40.0)
		"girl": f.cam(clock + Vector3(0.2, 0.6, -2.4), clock + Vector3(0.7, 0.1, 0), 45.0)
	f.start()
	if part == "hours":
		for n in 12:
			f.mark("%d" % int(h.state["bedroom"]["alarm"]))
			await f.wait(0.9)
			var a: Node3D = h.rooms["bedroom"]._parts["clock"]
			var v := int(h.state["bedroom"]["alarm"])
			var off := absf(angle_difference(a._short.rotation.z, TAU * v / 12.0)) + absf(angle_difference(a._long.rotation.z, 0.0))
			if off > 0.0001 or a._label.text != "%d:00" % v:
				print("FILM_ERROR Zeiger falsch bei ", v, ": ", off)
			while n < 11 and h.fx["bedroom"].get("ringing") == true:
				await f.wait(0.2)
			await f.use("bedroom", "alarm", 0.1)
		return
	f.mark("Wunsch")
	await f.wait(2.6)
	f.mark("stellen")
	for n in (5 if part == "fast" else 3):
		await f.use("bedroom", "alarm", 0.12 if part == "fast" else 0.6)
	f.mark("fertig")
	await f.wait(6.0)

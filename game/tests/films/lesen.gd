extends RefCounted
## «Θέλω να διαβάσω ένα βιβλίο.» ganz: Übergabe, Weg, Aufklappen und eine Runde Lesen. VIEW=player|nah|seite|oben
## QUATSCH=1: wie ein unachtsames Kind (falsches Ding, ablegen, doppelt klicken, hinausgehen, mittendrin wechseln)
const Rooms := preload("res://scripts/rooms.gd")

func run(f) -> void:
	var c := Rooms.center("living")
	f.k.player.global_position = c + Vector3(-0.6, 0, -2.4)
	await f.wait(0.6)
	for j in Rooms.missions("living").size():
		if Rooms.missions("living")[j]["key"] == "read":
			f.h.pick_mission("living", j)
	var sofa := c + Vector3(-1.3, 0.8, 0.3)
	f.player(c + Vector3(-0.75, 0, -1.95), c + Vector3(0.0, 1.0, -0.2))
	if f.view != "player":
		f.cam(c + Vector3(-1.0, 1.5, -2.3), c + Vector3(0.0, 0.9, -0.4))
	await f.wait(0.6)
	f.start()
	if OS.get_environment("QUATSCH") == "1":
		await _quatsch(f, c)
		return
	f.mark("nehmen")
	await f.hold("vivlio")
	await f.wait(1.6)
	f.mark("geben")
	await f.use("living", "sofa", 1.3)
	f.player(c + Vector3(-0.6, 0, -1.35), sofa)
	match f.view:
		"nah": f.cam(sofa + Vector3(0.55, 0.5, -1.35), sofa + Vector3(0, 0.05, 0))
		"seite": f.cam(sofa + Vector3(1.9, 0.35, -0.25), sofa + Vector3(0, 0.0, 0))
		"oben": f.cam(sofa + Vector3(0.62, 0.62, 0.0), sofa + Vector3(0, -0.02, -0.28))
	f.mark("lesen")
	await f.wait(float(OS.get_environment("DAUER")) if OS.has_environment("DAUER") else 24.0)
	f.mark("naechster Auftrag")
	f.h.pick_mission("living", 0)
	await f.wait(1.5)


func _quatsch(f, c: Vector3) -> void:
	f.mark("Sofa mit leerer Hand")
	await f.use("living", "sofa", 0.6)
	f.mark("Fernbedienung aufs Sofa")
	await f.hold("tilekontrol")
	await f.use("living", "sofa", 0.8)
	f.mark("Buch nehmen, auf den Teppich legen")
	await f.hold("vivlio")
	await f.wait(0.6)
	f.req("place", [c.x + 0.1, 0.02, c.z - 0.9])
	await f.wait(1.2)
	f.mark("wieder nehmen, doppelt geben")
	for uid in f.k.items:
		if f.k.items[uid]["id"] == "vivlio":
			f.req("pick", uid)
	await f.wait(0.5)
	if f.held() != "vivlio":
		await f.hold("vivlio")
	f.req("use", "living/sofa")
	f.req("use", "living/sofa")
	await f.wait(0.15)
	f.req("use", "living/sofa")
	await f.wait(1.2)
	f.mark("hinausgehen")
	f.k.player.global_position = Vector3(0, 0, 0)
	await f.wait(1.0)
	f.mark("wieder da")
	f.player(c + Vector3(-0.6, 0, -1.35), c + Vector3(-1.3, 0.8, 0.3))
	f.player_view()
	await f.wait(1.0)
	# mitten im Fliegen, Aufklappen, Umblättern wechseln
	for t in [0.2, 3.6, 7.4]:
		f.mark("Wechsel nach %.1f s" % t)
		var i: int = f.h.mission["living"]
		for j in Rooms.missions("living").size():
			if Rooms.missions("living")[j]["key"] == "read":
				i = j
		f.h.pick_mission("living", i)
		await f.wait(0.4)
		await f.hold("vivlio")
		await f.wait(0.3)
		f.req("use", "living/sofa")
		await f.wait(t)
		f.h.pick_mission("living", 0)
		await f.wait(1.0)
	print("FILM_X versteckt: ", f.h.fx_hides, " Buch draußen: ", f.k.items.values().any(func(it): return it["id"] == "vivlio"))

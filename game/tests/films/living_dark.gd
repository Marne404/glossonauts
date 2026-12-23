extends RefCounted
## «Είναι σκοτεινά εδώ!» mit allem drumherum. PART=angst (nur Dunkel, nah) | mission (Blick wie ein Kind: Figur, Schalter, Figur) | frei (nach dem Auftrag schalten,
## Küche und zurück, anderer Auftrag im Dunkeln) | raum (dunkler Raum aus vier Richtungen)

func run(f) -> void:
	var h = f.h
	var c: Vector3 = f.Rooms.center("living")
	var i := 0
	for j in f.Rooms.missions("living").size():
		if f.Rooms.missions("living")[j]["key"] == "dark":
			i = j
	var nikos := c + Vector3(0.35, 0.95, -0.75)
	var switch := c + Vector3(0.75, 1.25, -3.97)
	var part := OS.get_environment("PART")
	f.player(c + Vector3(1.9, 0, 0.4), nikos)
	f.player_view()
	await f.wait(1.5)
	f.start()
	f.mark("hell")
	await f.wait(0.5)
	h.pick_mission("living", i)
	f.mark("dunkel")
	if part == "raum":
		await f.wait(2.5)
		for p in [[Vector3(3, 0, 3), Vector3(-1, 1, -2)], [Vector3(-3, 0, 2.5), Vector3(1, 1, -3)], [Vector3(2.5, 0, -3), Vector3(-2, 1.4, 3.5)], [Vector3(-0.5, 0, -2.8), Vector3(-1.8, 1.3, 4)]]:
			f.player(c + p[0], c + p[1])
			await f.wait(1.0)
		h.use(f.k.my_id, "living/light")
		await f.wait(1.5)
		for p in [[Vector3(3, 0, 3), Vector3(-1, 1, -2)], [Vector3(-3, 0, 2.5), Vector3(1, 1, -3)]]:
			f.player(c + p[0], c + p[1])
			await f.wait(1.0)
		return
	if part == "angst":
		f.player(c + Vector3(1.75, 0, 0.25), nikos)
		await f.wait(12.0)
		await f.use("living", "light")
		await f.wait(4.5)
		return
	await f.wait(8.0)
	f.player(c + Vector3(1.7, 0, -1.2), switch)
	f.mark("Schalter")
	await f.wait(1.2)
	f.player(c + Vector3(1.3, 0, -2.4), switch)
	await f.wait(0.8)
	await f.use("living", "light")
	f.mark("Licht")
	await f.wait(0.5)
	f.player(c + Vector3(1.6, 0, -2.2), nikos)
	await f.wait(5.0)
	f.player(c + Vector3(1.9, 0, 0.2), nikos + Vector3(0, 0.35, 0))
	await f.wait(6.0)
	if part != "frei":
		return
	f.mark("wieder aus")
	h.use(f.k.my_id, "living/light")
	await f.wait(3.0)
	h.use(f.k.my_id, "living/light")
	f.mark("wieder an")
	await f.wait(3.0)
	h.use(f.k.my_id, "living/light")
	await f.wait(1.0)
	f.mark("Kueche")
	f.player(Vector3(0, 0, 1), Vector3(0, 1, -3))
	await f.wait(1.0)
	f.mark("zurueck, anderer Auftrag")
	f.player(c + Vector3(1.9, 0, 0.4), nikos)
	h.pick_mission("living", 0)
	await f.wait(2.0)
	await f.hold("tilekontrol")
	await f.use("living", "tv")
	await f.wait(1.0)
	await f.use("living", "movie2")
	await f.wait(3.0)
	f.mark("read")
	h.pick_mission("living", 2)
	await f.wait(2.0)

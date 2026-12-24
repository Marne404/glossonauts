extends RefCounted
## Θέλω να στρώσω το κρεβάτι in beiden Reihenfolgen und wie ein unachtsames Kind.
##   ORDER=cover|pillow|quick|careless|wechsel VIEW=player|close|side|top|bench [WALK=s] tools/film.sh makebed

const COVER := "kouverta_y"
const PILLOW := "maxilari_y"


func run(f) -> void:
	var c: Vector3 = f.Rooms.center("bedroom")
	var how := OS.get_environment("ORDER")
	f.player(c + Vector3(0.75, 0, 0.35), c + Vector3(-1.35, 0.55, 2.7))
	await f.wait(0.6)
	f.h.pick_mission("bedroom", 2)
	await f.wait(float(OS.get_environment("WALK")) if OS.has_environment("WALK") else 3.6)
	match f.view:
		"close": f.cam(c + Vector3(-0.6, 1.45, 1.3), c + Vector3(-2.0, 0.65, 2.75), 60.0)
		"side": f.cam(c + Vector3(-2.6, 1.5, 0.6), c + Vector3(-1.6, 0.55, 2.9), 60.0)
		"bench": f.cam(c + Vector3(1.6, 1.5, -1.7), c + Vector3(2.45, 0.3, -3.4), 60.0)
		"top": f.cam(c + Vector3(0.6, 2.6, 0.7), c + Vector3(-1.1, 0.3, 2.8), 55.0)
	f.start()
	f.mark("wartet")
	await f.wait(1.0)
	match how:
		"wechsel":
			# mit Νυστάζω! im Wechsel: nie zwei Decken, nie keine
			f.mark("Decke sinkt, dann schlafen")
			await f.hold(COVER)
			await f.use("bedroom", "bed", 1.1)
			f.h.pick_mission("bedroom", 0)
			await f.wait(1.0)
			f.mark("sie liegt")
			f.h.npcs["bedroom"]["at"] = "bed_lie"
			f.h.npcs["bedroom"]["mood"] = "asleep"
			f.h.npcs["bedroom"]["motion"].snap()
			await f.wait(3.0)
			f.mark("wieder Bett machen")
			f.h.pick_mission("bedroom", 2)
			await f.wait(3.4)
			f.mark("Kissen und Decke")
			await f.hold(PILLOW)
			await f.use("bedroom", "bed", 0.8)
			await f.hold(COVER)
			await f.use("bedroom", "bed", 5.0)
			f.mark("fertig, dann schlafen")
			f.h.pick_mission("bedroom", 0)
			await f.wait(1.0)
		"careless":
			f.mark("falsches Ding")
			await f.hold("pitzames")
			await f.use("bedroom", "bed", 0.8)
			f.mark("leere Hand")
			await f.hold("")
			await f.use("bedroom", "bed", 0.8)
			f.mark("Doppelklick Kissen")
			await f.hold(PILLOW)
			await f.use("bedroom", "bed", 0.12)
			await f.use("bedroom", "bed", 0.4)
			f.mark("sofort Decke")
			await f.hold(COVER)
			await f.use("bedroom", "bed", 0.3)
			f.mark("von vorn im Flug")
			f.h.pick_mission("bedroom", 2)
			await f.wait(1.5)
			await f.hold(COVER)
			await f.use("bedroom", "bed", 1.0)
			f.mark("anderer Auftrag mittendrin")
			f.h.pick_mission("bedroom", 3)
			await f.wait(1.5)
			f.h.pick_mission("bedroom", 2)
			await f.wait(3.0)
		_:
			var ids := [PILLOW, COVER] if how == "pillow" else [COVER, PILLOW]
			f.mark("1 " + ids[0])
			await f.hold(ids[0])
			await f.use("bedroom", "bed", 0.75 if how == "quick" else 3.6)
			f.mark("2 " + ids[1])
			await f.hold(ids[1])
			await f.use("bedroom", "bed", 9.0)

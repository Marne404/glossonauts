extends RefCounted
## Νυστάζω! so, wie man es spielt: Kamera steht, wo der Spieler steht, wenn er klickt. PART=night: ab der Lampe.
## PART=wild: falsche Reihenfolge, doppelt klicken, mitten im Umziehen wechseln oder weggehen.
const Rooms := preload("res://scripts/rooms.gd")

func run(f) -> void:
	var c: Vector3 = Rooms.center("bedroom")
	if OS.get_environment("PART") == "wild":
		await _wild(f, c)
		return
	var night: bool = OS.get_environment("PART") == "night"
	f.player(c + Vector3(-0.7, 0, 1.25), c + Vector3(1.0, 0.95, 0))
	await f.wait(0.5)
	f.h.pick_mission("bedroom", 0)
	if not night:
		f.start()
	f.mark("0")
	await f.wait(3.5 if not night else 0.2)
	f.mark("1 nehmen")
	await f.hold("pitzames")
	await f.wait(1.6 if not night else 0.3)
	f.mark("2 anziehen")
	await f.use("bedroom", "npc")
	await f.wait(3.9 if not night else 1.0)
	if night:
		f.start()
	f.mark("3 Lampe")
	if night:
		f.player(c + Vector3(1.75, 0, 1.3), c + Vector3(0.1, 0.75, 2.4))
	await f.use("bedroom", "lamp")
	await f.wait(2.4)
	f.mark("4 Bett")
	f.player(c + Vector3(1.75, 0, 1.3), c + Vector3(0.0, 0.75, 2.5))
	await f.use("bedroom", "bed")
	await f.wait(6.0)
	f.player(c + Vector3(1.0, 0, 1.5), c + Vector3(-0.3, 0.75, 2.75))
	await f.wait(6.0)


func _wild(f, c: Vector3) -> void:
	f.player(c + Vector3(1.75, 0, 1.9), c + Vector3(0.4, 0.8, 0.9))
	f.h.pick_mission("bedroom", 0)
	await f.wait(0.6)
	f.start()
	f.mark("Lampe zuerst, Bett zu frueh")
	await f.use("bedroom", "lamp")
	await f.use("bedroom", "bed")
	await f.wait(1.0)
	f.mark("falsche Kleider")
	await f.hold("roucha_kokkina")
	await f.use("bedroom", "npc")
	await f.wait(0.6)
	f.mark("Schlafanzug, doppelt, gleich ins Bett")
	await f.hold("pitzames")
	await f.use("bedroom", "npc")
	await f.use("bedroom", "npc")
	await f.wait(0.6)
	await f.use("bedroom", "bed")
	await f.use("bedroom", "bed")
	await f.wait(5.5)
	f.mark("naechster Auftrag aus dem Bett")
	f.h.pick_mission("bedroom", 3)
	await f.wait(4.0)
	f.h.pick_mission("bedroom", 0)
	await f.wait(0.4)
	f.mark("Wechsel mitten im Wirbel")
	await f.hold("pitzames")
	await f.use("bedroom", "npc")
	await f.wait(0.75)
	f.h.pick_mission("bedroom", 1)
	await f.wait(1.5)
	f.h.pick_mission("bedroom", 0)
	await f.wait(0.4)
	f.mark("weggehen und wiederkommen")
	await f.hold("pitzames")
	await f.use("bedroom", "npc")
	await f.wait(0.6)
	var at: Vector3 = f.k.player.global_position
	f.k.player.global_position = Vector3.ZERO
	await f.wait(0.6)
	f.k.player.global_position = at
	await f.wait(2.5)
	await f.use("bedroom", "lamp")
	await f.use("bedroom", "bed")
	f.k.player.global_position = Vector3.ZERO
	await f.wait(0.6)
	f.k.player.global_position = at
	f.player(at, c + Vector3(0, 0.7, 2.6))
	await f.wait(3.0)

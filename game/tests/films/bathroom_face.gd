## Γιάννης wäscht sich das Gesicht, gesehen von dort, wo man im Bad gewöhnlich steht.
## PART=behind (hinter ihm), right (rechts), hasty (so schnell wie möglich klicken), swap (mittendrin anderer Auftrag)
const Rooms := preload("res://scripts/rooms.gd")

var f


func run(film) -> void:
	f = film
	var part := OS.get_environment("PART")
	var spot: Vector3 = {"right": Vector3(1.3, 0, -1.35), "hasty": Vector3(-0.9, 0, -0.9), "swap": Vector3(-1.0, 0, -1.0)}.get(part, Vector3(-0.35, 0, -0.35))
	var close := OS.get_environment("VIEW") == "close"
	var c := Rooms.center("bathroom")
	f.k.player.global_position = c + Vector3(-1.5, 0, 0.5)
	await f.wait(0.6)
	f.h.pick_mission("bathroom", 4)
	f.player(c + spot, c + Vector3(0, 1.05, -2.2))
	if close:
		f.cam(c + Vector3(-1.0, 1.55, -2.05), c + Vector3(0.05, 0.98, -2.5))
	else:
		f.player_view()
	f.start()
	match part:
		"hasty":
			await f.wait(0.3)
			for i in 40:
				var step: int = f.h._current_step("bathroom")
				f.mark(str(step))
				if step < 0:
					break
				await f.hold("petseta" if step == 3 else "")
				f.req("use", "bathroom/" + ["tap", "basin", "tap", "npc"][step])
				await f.wait(0.25)
			await f.wait(2.5)
		"swap":
			await f.wait(3.0)
			await f.use("bathroom", "tap", 1.0)
			await f.use("bathroom", "basin", 1.1)
			f.mark("anderer Auftrag: Kamm")
			f.h.pick_mission("bathroom", 3)
			await f.wait(2.5)
			f.mark("zurück")
			f.h.pick_mission("bathroom", 4)
			await f.wait(2.0)
			await f.use("bathroom", "tap", 0.6)
			await f.use("bathroom", "basin", 2.4)
			await f.use("bathroom", "tap", 1.5)
			f.mark("Dusche")
			f.h.pick_mission("bathroom", 2)
			await f.wait(3.0)
		_:
			await f.wait(8.0)
			f.mark("Hahn auf")
			await f.use("bathroom", "tap", 1.4)
			f.mark("waschen")
			await f.use("bathroom", "basin", 4.0)
			f.mark("Hahn zu")
			await f.use("bathroom", "tap", 3.0)
			f.mark("Handtuch")
			await f.hold("petseta")
			await f.use("bathroom", "npc", 7.0)

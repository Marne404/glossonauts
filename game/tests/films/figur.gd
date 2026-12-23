extends RefCounted
## Körperbewegung der Figuren (npc_motion.gd). Aufruf: PART=sofa tools/film.sh figur   (sofa, bed, shower, moods, sitmoods, greet, round)
## VIEW=side zeigt sofa und bed von der Seite, sonst schräg von vorn; CAM siehe c().

var f

func at(key: String, place: String, mood := "") -> void:
	f.h.npcs[key]["at"] = place
	f.h.npcs[key]["mood"] = mood
	f.mark("%s %s" % [place, mood])


func c(key: String, from: Vector3, to: Vector3, fov := 45.0) -> void:
	var m: Vector3 = f.Rooms.center(key)
	# CAM=x,y,z,zielx,ziely,zielz,winkel (Raumkoordinaten): andere Kamera
	var o := OS.get_environment("CAM").split_floats(",")
	if o.size() == 7:
		from = Vector3(o[0], o[1], o[2])
		to = Vector3(o[3], o[4], o[5])
		fov = o[6]
	f.cam(m + from, m + to, fov)


func run(film) -> void:
	f = film
	var part := OS.get_environment("PART")
	var side: bool = f.view == "side"
	match part:
		"sofa":
			f.player(f.Rooms.center("living") + Vector3(2.5, 0, -2.5), f.Rooms.center("living") + Vector3(-1.3, 1, 0.5))
			c("living", Vector3(-3.4, 1.2, -0.6) if side else Vector3(0.3, 1.35, -2.3), Vector3(-1.3, 0.75, 0.3))
			f.h._put("living", "cushion", 1, 0)
			await f.wait(0.6)
			f.start()
			at("living", "sofa_sit")
			await f.wait(4.0)
			at("living", "sofa_lie", "asleep")
			await f.wait(3.5)
			at("living", "stand")
			await f.wait(4.5)
		"bed":
			f.player(f.Rooms.center("bedroom") + Vector3(2.8, 0, -1.5), f.Rooms.center("bedroom") + Vector3(0, 1, 2.5))
			c("bedroom", Vector3(0.4, 1.5, 0.2) if side else Vector3(2.6, 1.5, 1.6), Vector3(0.1, 0.7, 2.5))
			await f.wait(0.6)
			f.start()
			at("bedroom", "bed_lie", "asleep")
			await f.wait(6.0)
			at("bedroom", "stand")
			await f.wait(4.5)
		"shower":
			f.player(f.Rooms.center("bathroom") + Vector3(-1.5, 0, -0.5), f.Rooms.center("bathroom") + Vector3(2.0, 1, 2.0))
			c("bathroom", Vector3(-0.6, 1.5, 0.0), Vector3(1.7, 0.8, 1.9), 50.0)
			await f.wait(0.6)
			f.start()
			at("bathroom", "shower")
			await f.wait(4.0)
			at("bathroom", "mat")
			await f.wait(3.0)
			at("bathroom", "sink")
			await f.wait(3.5)
		"moods", "sitmoods":
			f.player(f.Rooms.center("living") + Vector3(3.0, 0, 3.0), f.Rooms.center("living") + Vector3(-1.3, 1, 0.5))
			if part == "moods":
				c("living", Vector3(2.2, 1.35, 0.35), Vector3(0.35, 0.85, -0.75), 42.0)
			else:
				f.h.npcs["living"]["at"] = "sofa_sit"
				c("living", Vector3(-0.3, 1.3, -1.7), Vector3(-1.3, 0.85, 0.4), 40.0)
			await f.wait(0.5)
			f.player(f.Rooms.center("living") + Vector3(3.0, 0, -3.2), f.Rooms.center("living") + Vector3(-1.3, 1, 0.5))
			await f.wait(3.5 if part == "sitmoods" else 0.3)
			f.start()
			var only := OS.get_environment("MOOD")
			for m in (only.split(",") if only != "" else ["cold", "hot", "scared", "tired", "dance", "joy"]):
				at("living", "stand" if part == "moods" else "sofa_sit", m)
				await f.wait(float(OS.get_environment("SEC")) if OS.has_environment("SEC") else 3.0)
		"greet":
			var m: Vector3 = f.Rooms.center("living")
			f.player(m + Vector3(3.2, 0, -3.4), m + Vector3(0.35, 1.2, -0.75))
			f.player_view()
			await f.wait(0.6)
			f.start()
			for i in 60:
				f.player(m + Vector3(3.2, 0, -3.4).lerp(Vector3(-0.5, 0, -2.1), minf(i / 45.0, 1.0)), m + Vector3(0.35, 1.2, -0.75))
				await f.wait(0.06)
			await f.wait(3.0)
		"round":
			# von oben: der Weg um die Möbel, einmal steht jemand im Weg
			var m: Vector3 = f.Rooms.center("living")
			f.player(m + Vector3(3.5, 0, 3.0), m)
			f.cam(m + Vector3(2.3, 2.6, -3.3), m + Vector3(-0.5, 0.3, -0.4), 60.0)
			await f.wait(0.4)
			f.start()
			at("living", "sofa_sit")
			await f.wait(3.5)
			f.player(m + Vector3(-0.35, 0, -0.35), m)
			f._cam.current = true
			at("living", "stand")
			await f.wait(5.0)

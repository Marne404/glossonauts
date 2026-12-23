extends RefCounted
## Radio und Tanz (living/music). Aufruf: PART=radio tools/film.sh musik   (radio = nah: an, aus, an; dance = der ganze Tanz von vorn;
## stop = aus und wieder an, während Νίκος tanzt; real = wie ein Kind: am Radio stehen, einschalten, umdrehen; free = anderer Auftrag;
## mess = alles durcheinander; sync = Zahlen: liegt der Takt richtig?)
## CAM=x,y,z,zielx,ziely,zielz,winkel (Raumkoordinaten), SEC = Länge

func run(f) -> void:
	var m: Vector3 = f.Rooms.center("living")
	var o := OS.get_environment("CAM").split_floats(",")
	var sec := float(OS.get_environment("SEC")) if OS.has_environment("SEC") else 0.0
	var set_cam := func(a: Vector3, b: Vector3, fov: float) -> void:
		if o.size() == 7:
			f.cam(m + Vector3(o[0], o[1], o[2]), m + Vector3(o[3], o[4], o[5]), o[6])
		else:
			f.cam(m + a, m + b, fov)
	var part := OS.get_environment("PART")
	f.h.pick_mission("living", 3 if part != "free" else 6)
	f.player(m + Vector3(2.2, 0, 0.9), m + Vector3(3.55, 1.0, 1.35))
	await f.wait(1.2)
	match part:
		"radio":
			set_cam.call(Vector3(2.35, 1.35, 0.95), Vector3(3.5, 1.15, 1.35), 48.0)
			f.start()
			await f.wait(0.5)
			f.mark("an")
			await f.use("living", "radio", sec if sec > 0.0 else 5.0)
			f.mark("aus")
			await f.use("living", "radio", 2.0)
			f.mark("an")
			await f.use("living", "radio", 1.5)
		"dance":
			f.player(m + Vector3(2.3, 0, 0.3), m + Vector3(0.35, 0.85, -0.75))
			set_cam.call(Vector3(2.5, 1.45, 0.75), Vector3(0.35, 0.8, -0.75), 48.0)
			if f.view == "player":
				f.player_view()
			f.start()
			await f.wait(0.5)
			f.mark("an")
			await f.use("living", "radio", 0.1)
			var b0 := 0
			var n := int((sec if sec > 0.0 else 40.0) * 30)
			for i in n:
				var b := int(f.h.rooms["living"].radio.beat)
				if b != b0 or i == 0:
					b0 = b
					f.mark("Schlag %d" % b)
				await f.process_frame
		"stop":
			f.player(m + Vector3(2.3, 0, 0.3), m + Vector3(0.35, 0.85, -0.75))
			set_cam.call(Vector3(2.5, 1.45, 0.75), Vector3(0.35, 0.8, -0.75), 48.0)
			await f.use("living", "radio", 9.5)
			f.start()
			f.mark("aus")
			await f.use("living", "radio", 6.0)
			f.mark("an")
			await f.use("living", "radio", 7.0)
		"real":
			f.player_view()
			f.start()
			await f.wait(1.0)
			f.mark("an")
			await f.use("living", "radio", 1.0)
			for i in 20:
				f.player(m + Vector3(2.2, 0, 0.9), m + Vector3(3.55, 1.0, 1.35).lerp(Vector3(0.35, 0.95, -0.75), smoothstep(0, 19, i)))
				await f.process_frame
			await f.wait(sec if sec > 0.0 else 9.0)
		"mess":
			# unachtsam: einschalten, während er noch vom Sofa kommt; doppelt klicken; hinausgehen; mitten im Tanz ein anderer Auftrag
			f.h.pick_mission("living", 5)
			f.player(m + Vector3(3.2, 0, -3.0), m + Vector3(0.35, 0.85, -0.75))
			set_cam.call(Vector3(2.0, 1.6, -2.2), Vector3(-0.3, 0.7, -0.2), 60.0)
			await f.wait(3.5)
			f.start()
			f.h.pick_mission("living", 3)
			await f.wait(0.2)
			f.mark("an, noch auf dem Sofa")
			await f.use("living", "radio", 11.0)
			f.mark("doppelt")
			await f.use("living", "radio", 0.2)
			await f.use("living", "radio", 7.3)
			f.mark("hinaus und zurück")
			f.k.player.global_position = Vector3.ZERO
			await f.wait(1.5)
			f.player(m + Vector3(3.2, 0, -3.0), m + Vector3(0.35, 0.85, -0.75))
			f._cam.current = true
			await f.wait(3.0)
			f.mark("anderer Auftrag")
			f.h.pick_mission("living", 5)
			await f.wait(3.5)
		"sync":
			# wie weit liegt die Uhr neben der gehörten Stelle (ms)? auch nach der Schleife und nach Ton aus/an
			f.start()
			await f.use("living", "radio", 0.1)
			var r: Node3D = f.h.rooms["living"].radio
			for i in 48:
				await f.wait(0.5)
				if i == 40 or i == 42:
					f.k.sfx.enabled = i == 42
				var p: float = f.k.sfx.radio_pos()
				print("FILM_SYNC %.1f s: Schlag %.2f, Datei %.2f s, daneben %.0f ms" % [i * 0.5, r.beat, p,
					(fposmod(r.beat * r.BEAT - p + 1.0, r.LOOP * r.BEAT) - 1.0) * 1000.0 if p >= 0.0 else NAN])
		"free":
			set_cam.call(Vector3(-1.2, 1.7, -2.6), Vector3(2.0, 0.9, 0.6), 60.0)
			f.start()
			for i in 4:
				f.mark("an" if i % 2 == 0 else "aus")
				await f.use("living", "radio", 2.5)

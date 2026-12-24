extends "res://tests/house_test.gd"
## Reißt einen Auftrag immer wieder mitten heraus (anderer Auftrag, von vorn, Raum verlassen) und prüft, dass nichts
## liegen bleibt und nichts kaputtgeht. Aufruf: ONLY=living/nap tools/test.sh abbruch_test   (ohne ONLY: alle Aufträge)


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await process_frame
	await process_frame
	h = k.house
	k._start_playing()
	h.open_all = true
	for r in Rooms.ROOMS:
		h.unlocked[r] = true
	var only := OS.get_environment("ONLY")
	for key in h.rooms:
		for i in Rooms.missions(key).size():
			var id := "%s/%s" % [key, Rooms.missions(key)[i]["key"]]
			if only == "" or only == id:
				await tear(key, i, id, 7 if only != "" else 3)
	print("RESULT: ", "OK" if failed == 0 else "%d FAIL" % failed)
	quit(1 if failed else 0)


func tear(key: String, i: int, id: String, times: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var other := posmod(i + 1, Rooms.missions(key).size())
	var before := -1
	var after := 0
	for n in times:
		var stop := [false]
		_steps(key, i, stop)
		await wait(rng.randf_range(0.2, 7.0))
		stop[0] = true
		match n % 3:
			0: h.pick_mission(key, other)
			1: h.reset()
			2:
				k.player.global_position = Vector3.ZERO
				await wait(0.4)
				h.pick_mission(key, other)
		h.pick_mission(key, other)
		await wait(5.0)
		k.player.global_position = Rooms.center(key)
		await hold("")
		h.pick_mission(key, other)
		await wait(1.0)
		# Symbole über dem Kopf (scout_bubbles.gd) werden wiederverwendet: ihr Vorrat (höchstens MAX je Sorte) zählt nicht
		after = k.find_children("*", "", true, false).filter(func(q): return not str(k.get_path_to(q)).contains("/Bubbles/")).size()
		if before < 0:
			before = after
	check("%s: nach %d Abbrüchen bleibt nichts liegen (Nodes %d → %d)" % [id, times, before, after], after - before < 12)
	check("%s: kein Ding bleibt unsichtbar" % id, h.fx_hides.is_empty())


func _steps(key: String, i: int, stop: Array) -> void:
	h.pick_mission(key, i)
	k.player.global_position = Rooms.center(key)
	await wait(0.3)
	var m: Dictionary = Rooms.missions(key)[i]
	for s in m["steps"]:
		if stop[0]:
			return
		match str(s["do"]):
			"take":
				k.request("take", Rooms.step_items(s)[0])
			"throw":
				k.request("throw", [0.0, 0.2, -1.0])
			"set":
				var thing: String = {"apples": "tree"}.get(s["thing"], s["thing"])
				for n in 8:
					if not stop[0] and not (s["is"] as Array).has(int(h.state[key][s["thing"]])):
						await use(key, thing, 0.3)
			"use":
				var th: String = Rooms.step_things(s)[0]
				for it in (s["items"] if s.has("items") else [Rooms.step_items(s)[0] if not Rooms.step_items(s).is_empty() else ""]):
					if stop[0]:
						return
					if Ing.ITEMS.has(th):
						k.request("take", th)
						continue
					var uid: int = k.held_by(k.my_id)
					if uid and held() != it:
						k._remove_item(uid)
					if it != "" and held() != it:
						k.request("take", it)
					await use(key, th, 0.3)
		await wait(float(s.get("seconds", 0.0)) + 0.7)

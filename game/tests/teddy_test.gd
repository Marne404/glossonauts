extends SceneTree
## Das Suchspiel, auch so, wie es ein Gast in der Klasse erlebt (Ereignis „bear“, danach der neue Stand als JSON).
##   tools/test.sh teddy_test

const Rooms := preload("res://scripts/rooms.gd")

var failed := 0


func _init() -> void:
	go()


func check(label: String, ok: bool) -> void:
	print("PASS  " if ok else "FAIL  ", label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func go() -> void:
	await process_frame
	var k: Node3D = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	var h = k.house
	var t = h.teddy
	await wait(0.3)
	k._start_playing()
	# --- nur die Küche ist offen: das nächste Versteck ist trotzdem ein anderes
	k.request("hide", true)
	var same := 0
	for n in 40:
		var old: int = h.hide_game["i"]
		h._hide_ms = -1000
		k.player.global_position = h._bear.global_position
		k.request("use", "kitchen/bear")
		same += int(old == int(h.hide_game["i"]))
	check("nie zweimal dasselbe Versteck", same == 0 and int(h.hide_game["found"][k.my_id]) == 40)
	k.request("hide", false)
	check("aus: Teddy ist weg", not t.visible and not t.dancing() and h._bear_body.collision_layer == 0)
	# --- Host: Tanz, Satz bleibt stehen, zweiter Klick zählt nicht
	for key in Rooms.ROOMS:
		h.unlocked[key] = true
	k.request("hide", true)
	h.hide_game["room"] = "living"
	h.hide_game["i"] = 2
	h._show_bear()
	k.player.global_position = h._bear.global_position + Vector3(0.3, 0, 1.6)
	await wait(0.2)
	h._hide_ms = -1000
	k.request("use", "living/bear")
	check("tanzt am alten Ort", t.dancing() and t.room() == "living")
	check("Satz bleibt stehen", h.hide_text() == ["Μπράβο!", "Ήταν δίπλα στην τηλεόραση."])
	k.request("use", str(h._bear_body.get_meta("room")) + "/bear")
	k.request("use", "living/bear")
	check("zweiter Klick zählt nicht", int(h.hide_game["found"][k.my_id]) == 1)
	await wait(5.2)
	check("sitzt im neuen Versteck", not t.dancing() and t.room() == h.hide_game["room"] and t.position.distance_to(h._bear.position) < 1.0)
	check("fragt wieder", h.hide_text()[0] == Rooms.HIDE_ASK)
	# --- Gast: Stand (JSON) ohne Ereignis, dann Ereignis und neuer Stand
	var stand := func(room: String, i: int) -> Dictionary:
		var b: Dictionary = h.block()
		b["hd"] = [room, i, 0, [[7, 2]]]
		return JSON.parse_string(JSON.stringify(b))
	k.online_role = "client"
	h.leave_class()
	check("Klasse verlassen: aus", h.hide_text().is_empty() and not t.visible)
	h.apply_block(stand.call("bedroom", 1))
	check("frisch dazugekommen: sitzt sofort da", t.room() == "bedroom" and not t.dancing())
	k._event("bear", h._bear.global_position, "bedroom|1|0|7")
	h.apply_block(stand.call("garden", 0))
	h.apply_block(stand.call("garden", 0))
	check("Gast sieht den Tanz im alten Raum", t.dancing() and t.room() == "bedroom" and h.hide_text()[1].begins_with("Ήταν"))
	await wait(4.0)
	check("Gast: danach im neuen Raum", t.room() == "garden" and h._bear_body.get_meta("room") == "garden" and h._bear_body.collision_layer != 0)
	k._event("bear", Vector3.ZERO, "quatsch|99|x|")
	k._event("bear", Vector3.ZERO, "")
	k._event("bear", h._bear.global_position, "garden|0|9|7")
	h.apply_block(stand.call("kitchen", 3))
	await wait(1.0)
	var off: Dictionary = stand.call("kitchen", 3)
	off["hd"] = []
	h.apply_block(off)
	check("mitten im Tanz beendet", not t.visible and not t.dancing())
	# --- jeder Handgriff in jedem Versteck läuft durch, das Fell bleibt am Platz
	k.online_role = ""
	for key in Rooms.HIDES:
		for i in Rooms.HIDES[key].size():
			h.hide_game = {"room": key, "i": i, "found": {}, "t": 0.0, "hint": false}
			h._show_bear()
			for a in t.ACTS:
				t.play(a)
				for n in 30:
					t._hide(0.1)
			if t.position.distance_to(h._bear.position) > 0.01:
				check("%s %d kommt zurück ins Versteck" % [key, i], false)
	check("alle Handgriffe", true)
	print("RESULT: ", "OK" if failed == 0 else "%d FAILED" % failed)
	quit(1 if failed else 0)

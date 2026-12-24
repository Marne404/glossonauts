extends SceneTree
## Headless-Test für das ganze Haus: alle Aufträge von Anfang bis Ende (wie ein Spieler, nur ohne Maus),
## Türen, Wörter, Suchspiel, Puzzle, Spielen ohne Maus, Tauziehen.
## Aufruf: godot --headless --path . -s res://tests/house_test.gd

const Ing := preload("res://scripts/ingredients.gd")
const Rooms := preload("res://scripts/rooms.gd")
const World := preload("res://scripts/world.gd")

var k: Node3D
var h: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func said() -> String:
	return k.hud.feedback.text


func held() -> String:
	var uid: int = k.held_by(k.my_id)
	return k.items[uid]["id"] if uid else ""


func stand_at(key: String, what: String) -> void:
	var at: Vector3 = h._place_of(key, what)
	k.player.global_position = Rooms.clamp_to_room(Vector3(at.x, 0, at.z).move_toward(Rooms.center(key), 1.0), key, 0.4)


func use(key: String, what: String, seconds := 0.1) -> void:
	stand_at(key, what)
	k.request("use", key + "/" + what)
	await wait(seconds)


## Etwas anderes in die Hand (oder nichts, wenn id leer ist)
func hold(id: String) -> void:
	var uid: int = k.held_by(k.my_id)
	if uid and held() != id:
		k._remove_item(uid)
	if id != "" and held() != id:
		k.request("take", id)
		await wait(0.1)
		if held() != id:
			check("%s in der Hand (es heißt: %s)" % [id, said()], false)


func play(key: String, i: int) -> bool:
	var m: Dictionary = Rooms.missions(key)[i]
	await hold("")
	await wait(0.6)
	k.request("mission", [key, i])
	k.player.global_position = Rooms.center(key)
	await wait(0.3)
	for si in m["steps"].size():
		var s: Dictionary = m["steps"][si]
		if h.finished[key] or h._current_step(key) != si:
			check("%s/%s: Schritt %d ist dran (dran ist %d)" % [key, m["key"], si, h._current_step(key)], false)
			return false
		match s["do"]:
			"take":
				await hold(Rooms.step_items(s)[0])
			"throw":
				await hold(s["item"])
				k.request("throw", [0.0, 0.2, -1.0])
			"set":
				var what: String = s["thing"]
				if what == "tv":
					await hold("tilekontrol")
					if si == 1:
						await use(key, "tv")
					else:
						await use(key, "movie2")
				elif what == "apples":
					for n in 3:
						await use(key, "tree")
				else:
					for n in 12:
						if not (s["is"] as Array).has(int(h.state[key][what])):
							await use(key, what)
			"use":
				var thing: String = Rooms.step_things(s)[0]
				if s.has("items"):
					for id in s["items"]:
						await hold(id)
						await use(key, thing, 0.8)
				elif Ing.ITEMS.has(thing):
					k.request("take", thing)
				else:
					var it := Rooms.step_items(s)
					await hold(it[0] if not it.is_empty() else "")
					await use(key, thing)
		var t := 0.0
		while h._current_step(key) == si and t < 6.0:
			await wait(0.1)
			t += 0.1
		if h._current_step(key) == si:
			check("%s/%s: Schritt „%s“ (es heißt: %s)" % [key, m["key"], s["text"], said()], false)
			return false
	return h.finished[key]


func key_event(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func tap(code: Key) -> void:
	key_event(code)
	await wait(0.08)
	key_event(code, false)
	await wait(0.08)


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await process_frame
	await process_frame
	h = k.house
	k._start_playing()

	# --- Wörter
	var latin := RegEx.create_from_string("[A-Za-z]")
	var bad := []
	for key in Rooms.ROOMS:
		for m in Rooms.missions(key):
			for t in Rooms.texts(m):
				if latin.search(t):
					bad.append(t)
			for s in m["steps"]:
				for id in Rooms.step_items(s):
					if not Ing.ITEMS.has(id):
						bad.append("kein Ding: " + id)
			if not ResourceLoader.exists("res://assets/icons/%s.png" % m["icon"]):
				bad.append("kein Bild: " + m["icon"])
	for t in Rooms.THINGS:
		if latin.search(Rooms.THINGS[t]["gr"] + Rooms.THINGS[t]["acc"]):
			bad.append(t)
	for id in Ing.ITEMS:
		if not ResourceLoader.exists("res://assets/icons/%s.png" % id):
			bad.append("kein Bild: " + id)
	for p in Rooms.PUZZLES:
		if not ResourceLoader.exists("res://assets/puzzle/%s.jpg" % p["key"]):
			bad.append("kein Foto: " + p["key"])
	check("Wörter, Bilder und Dinge vollständig %s" % [bad], bad.is_empty())

	# --- Türen: verschlossen, bis man genug geschafft hat
	check("am Anfang ist nur die Küche offen", h.unlocked.keys() == ["kitchen"])
	var living: int = h.room_door["living"]
	k.request("door", living)
	check("Wohnzimmer verschlossen: %s" % said(), not k.world.doors[living]["is_open"] and said() == "Η πόρτα είναι κλειδωμένη.")
	check("ein Rezept öffnet das Wohnzimmer", h.recipe_finished() == "living")
	k.request("door", living)
	check("Tür geht auf", k.world.doors[living]["is_open"])

	# ONLY=living/nap: nur dieser eine Auftrag (schnell, während man an seiner Animation arbeitet)
	if OS.has_environment("ONLY"):
		var o := OS.get_environment("ONLY").split("/")
		for r in Rooms.ROOMS:
			h.unlocked[r] = true
		for i in Rooms.missions(o[0]).size():
			if Rooms.missions(o[0])[i]["key"] == o[1]:
				check("Auftrag %s" % OS.get_environment("ONLY"), await play(o[0], i) and h.completed[o[0]].has(i))
				await wait(3.0)
		quit(1 if failed else 0)
		return

	# --- Alle Aufträge
	for key in h.rooms:
		for i in Rooms.missions(key).size():
			if key == "living" and i == 2:
				check("nach zwei Aufträgen ist das Schlafzimmer offen", h.unlocked.has("bedroom"))
			var ok: bool = await play(key, i)
			check("Auftrag %s/%s" % [key, Rooms.missions(key)[i]["key"]], ok and h.completed[key].has(i))
	check("alle Räume offen", h.unlocked.size() == 5)

	# --- Auftrag gewechselt, während das Ding noch zur Figur fliegt: der neue Auftrag bleibt, wie er ist
	k.request("mission", ["living", 1])
	k.player.global_position = Rooms.center("living")
	await wait(0.4)
	await hold("maxilari")
	await use("living", "sofa", 0.1)
	k.request("mission", ["living", 2])
	await wait(1.5)
	check("Wechsel mitten in der Übergabe verstellt nichts (Kissen %d, Schritte %s)" % [h.state["living"]["cushion"], h.steps["living"]],
		int(h.state["living"]["cushion"]) == 0 and h.steps["living"].is_empty())

	# --- Mit dem Ablegen-Knopf hingelegt statt angeklickt: zählt genauso
	for c in [["living", 1, "maxilari", "sofa", Vector3(0.6, 0.1, -0.2)], ["bedroom", 2, "kouverta_y", "bed", Vector3(0.3, 0.2, 0.2)],
			["bedroom", 2, "maxilari_y", "bed", Vector3(-0.6, 0.2, 0.2)], ["garden", 4, "trofi", "dogbowl", Vector3.ZERO]]:
		await hold("")
		if c[2] != "maxilari_y":
			k.request("mission", [c[0], c[1]])
		k.player.global_position = Rooms.center(c[0])
		await wait(0.4)
		await hold(c[2])
		await wait(0.2)
		stand_at(c[0], c[3])
		var at: Vector3 = h._place_of(c[0], c[3]) + c[4]
		var before: int = h.steps[c[0]].size()
		k.request("place", [at.x, at.y, at.z])
		await wait(1.6)
		check("%s auf %s abgelegt zählt" % [c[2], c[3]], h.steps[c[0]].size() == before + 1)
	# ohne passenden Auftrag bleibt es einfach liegen
	k.request("mission", ["living", 3])
	k.player.global_position = Rooms.center("living")
	await wait(0.4)
	await hold("maxilari")
	stand_at("living", "sofa")
	var seat: Vector3 = h._place_of("living", "sofa")
	k.request("place", [seat.x, seat.y + 0.1, seat.z - 0.2])
	await wait(1.0)
	check("ohne Auftrag liegt das Kissen auf dem Sofa", h.steps["living"].is_empty() and k.items.values().any(func(it): return it["id"] == "maxilari" and it["holder"] == 0))

	# --- Auf Sofa, Bett und Beeten Abgelegtes bekommt man wieder (dort liegt der Klickbereich des Möbels darüber)
	for c in [["living", "tilekontrol", "sofa", Vector3(0.5, 0.05, -0.2)], ["bedroom", "roucha_kokkina", "bed", Vector3(0.2, 0.3, 0.0)],
			["garden", "potistiri", "flowers", Vector3(0.2, 0.0, 0.2)], ["garden", "potistiri", "soil", Vector3(-0.3, 0.0, 0.0)]]:
		await hold("")
		k.request("mission", [c[0], 3 if c[0] == "living" else 2])
		k.player.global_position = Rooms.center(c[0])
		await wait(0.4)
		await hold(c[1])
		await wait(0.2)
		stand_at(c[0], c[2])
		var on: Vector3 = h._place_of(c[0], c[2]) + c[3]
		k.request("place", [on.x, on.y, on.z])
		await wait(0.9)
		var lies: Node3D = null
		for it in k.items.values():
			if it["id"] == c[1]:
				lies = it["node"]
		var got := false
		for a in 8:
			# von der Seite, an die man herankommt
			k.player.global_position = Rooms.clamp_to_room(lies.global_position + Vector3(0, 0, 1.6).rotated(Vector3.UP, a * PI / 4.0), c[0], 0.4) * Vector3(1, 0, 1)
			var d: Vector3 = lies.global_position + Vector3(0, 0.06, 0) - (k.player.global_position + Vector3(0, 1.6, 0))
			k.player.rotation.y = atan2(-d.x, -d.z)
			k.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
			k.player.camera.rotation.x = k.player.pitch
			await physics_frame
			var hit: Dictionary = k.player.look_hit()
			got = got or (not hit.is_empty() and hit.collider == lies)
		check("%s auf %s: wieder zu greifen" % [c[1], c[2]], got)

	# --- Zu früh und falsch
	await hold("")
	k.request("mission", ["bathroom", 0])
	k.player.global_position = Rooms.center("bathroom")
	await wait(0.5)
	await hold("sapouni")
	await use("bathroom", "basin")
	check("zuerst den Hahn: „%s“" % said(), said() == "Όχι ακόμα!")
	k.request("mission", ["living", 0])
	await hold("")
	k.player.global_position = Rooms.center("living")
	await wait(0.5)
	await use("living", "tv")
	check("ohne Fernbedienung: „%s“" % said(), said() == "Πάρε το τηλεκοντρόλ!")

	# --- Suchspiel: jedes Versteck
	k.request("hide", true)
	check("Suchspiel fragt", h.hide_text()[0] == Rooms.HIDE_ASK)
	for n in 6:
		h._hide_ms = -1000
		var room: String = h.hide_game["room"]
		k.player.global_position = h._bear.global_position
		k.request("use", room + "/bear")
		await wait(0.05)
	check("sechsmal gefunden", int(h.hide_game["found"].get(k.my_id, 0)) == 6)
	k.request("hide", false)
	check("Suchspiel aus", h.hide_text().is_empty())
	# in jedem Versteck sieht man den Teddy von irgendwo aus der Augenhöhe
	k.request("hide", true)
	for key in Rooms.HIDES:
		for i in Rooms.HIDES[key].size():
			h.hide_game["room"] = key
			h.hide_game["i"] = i
			h._show_bear()
			for n in 3:
				await physics_frame
			var at: Vector3 = h._bear.global_position + Vector3(0, 0.17, 0)
			var seen := 0
			for a in 48:
				for d: float in [0.9, 1.6, 2.4]:
					var eye: Vector3 = at + Vector3(cos(a * TAU / 48), 0, sin(a * TAU / 48)) * d
					eye.y = 1.6
					if not (Rooms.ROOMS[key]["rect"] as Rect2).grow(-0.3).has_point(Vector2(eye.x, eye.z)):
						continue
					var hit := k.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, World.L_SOLID | World.L_ITEM | World.L_DOOR))
					if not hit.is_empty() and hit["collider"] == h._bear_body:
						seen += 1
			check("Versteck %s „%s“ zu sehen (%d)" % [key, Rooms.HIDES[key][i][2], seen], seen >= 3)
	k.request("hide", false)

	# --- Puzzle
	k.request("puzzle_pick", 2)
	check("Puzzle gemischt", not h.puzzle["solved"] and int(h.puzzle["pic"]) == 2)
	for i in 12:
		if h.puzzle["order"][i] != i:
			k.request("puzzle", [i, (h.puzzle["order"] as Array).find(i)])
	check("Puzzle gelöst: „%s“" % said(), h.puzzle["solved"] and said().contains("Μετέωρα"))
	k.books.open_puzzle(h.puzzle)
	await wait(0.1)
	check("Fenster hält den Spieler an", k._blocked())
	k.books.close()
	k.books.open_grammar()
	await wait(0.1)
	k.books.close()

	# --- Stand hin und zurück
	var b: Dictionary = JSON.parse_string(JSON.stringify(h.block()))
	h.apply_block(b)
	check("Stand übersteht die Übertragung (%d Zeichen)" % JSON.stringify(b).length(), JSON.stringify(h.block()) == JSON.stringify(b).replace(".0", ""))

	# --- Ohne Maus: hinlaufen, nehmen, ablegen
	await hold("")
	k.player.global_position = Vector3(-1.6, 0, 7.6)
	k.player.rotation.y = 0.0
	var z: float = k.player.global_position.z
	key_event(KEY_DOWN)
	await wait(0.4)
	key_event(KEY_DOWN, false)
	check("Pfeil runter geht rückwärts", k.player.global_position.z > z + 0.2 and k.player.key_mode)
	var yaw: float = k.player.rotation.y
	key_event(KEY_LEFT)
	await wait(0.3)
	key_event(KEY_LEFT, false)
	check("Pfeil links dreht", k.player.rotation.y > yaw + 0.2)
	k.request("mission", ["living", 0])
	k.player.global_position = Vector3(-1.4, 0, 8.3)
	k.player.rotation.y = 0.0
	await wait(0.5)
	var names := []
	for n in 8:
		var hit: Dictionary = k._find_key_hit()
		names.append(str(hit["collider"].get_meta("id", "?")) if hit.has("collider") else "-")
		if names[-1] == "tilekontrol":
			break
		await tap(KEY_X)
	check("X wechselt bis zur Fernbedienung %s" % [names], names[-1] == "tilekontrol")
	await tap(KEY_SPACE)
	await wait(0.3)
	check("Leertaste nimmt sie", held() == "tilekontrol")
	await tap(KEY_ENTER)
	await wait(0.6)
	check("Enter legt sie ab", held() == "")

	print("ALLES OK" if failed == 0 else "%d FEHLER" % failed)
	quit(1 if failed else 0)

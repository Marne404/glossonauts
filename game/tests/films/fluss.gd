extends RefCounted
## Ein Kind spielt das ganze Spiel, nur mit echten Eingaben (tests/kind.gd). Gibt aus, wo es hakt, und wie lange jeder Auftrag dauert.
##   MODE=mouse|touch|keys  PART="menu kitchen living bedroom bathroom garden recipes teddy books wardrobe" (auch einzelne Aufträge: living/nap)
##   PACE=kid|quick  TWICE=1 (alles doppelt klicken)  TIMES=1 (jeder Auftrag für sich, immer vom selben Platz: zum Vergleichen)
##   Film:       HUD=1 MENU=1 LIMIT=3000 tools/film.sh fluss
##   Ohne Film:  HUD=1 MENU=1 FILM=fluss SHOTS=/ordner LIMIT=3000 tools/hidden.sh godot --path . --display-driver wayland
##               --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 -s tests/film.gd

const Rooms := preload("res://scripts/rooms.gd")
const Ing := preload("res://scripts/ingredients.gd")
const Kind := preload("res://tests/kind.gd")

var b: Kind
var f


func run(film) -> void:
	f = film
	var k: Node3D = f.k
	b = Kind.new(k)
	b.mode = OS.get_environment("MODE") if OS.has_environment("MODE") else "mouse"
	b.twice = OS.get_environment("TWICE") == "1"
	b.shots = OS.get_environment("SHOTS")
	if OS.get_environment("PACE") == "kid":
		b.turn = 2.6
		b.think = 0.5
	var part := OS.get_environment("PART") if OS.has_environment("PART") else "menu kitchen living bedroom bathroom garden recipes teddy books wardrobe"
	k.People.save_path = "user://look_kind.cfg"   # das eigene Aussehen auf diesem Rechner in Ruhe lassen
	f.start()
	b.watch()
	if not part.contains("menu"):
		ready_mode()
	var ms := Time.get_ticks_msec()
	for w in part.split(" ", false):
		f.mark(w)
		b.note("TEIL", w)
		match w:
			"menu":
				await menu()
			"kitchen":
				await b.dish()
				await b.wait(1.0)
			"recipes":
				await recipes()
			"teddy":
				await teddy()
			"books":
				await books()
			"wardrobe":
				await wardrobe()
			"locked":
				await locked()
			_:
				if OS.get_environment("TIMES") == "1":
					await times(w)
				elif w.contains("/"):
					await one(w)
				else:
					await room(w)
	b.stop()
	b.note("ENDE", "%d Klicks, %.0f s auf der Uhr, %.0f Bilder je Sekunde" % [b.clicks, (Time.get_ticks_msec() - ms) / 1000.0,
		Engine.get_process_frames() * 1000.0 / Time.get_ticks_msec()])


func menu() -> void:
	var k := b.k
	await b.wait(1.2)
	if b.mode == "keys":
		await b.tap_key(KEY_SPACE)
		await b.wait(0.2)
		await b.tap_key(KEY_SPACE)
	else:
		if b.mode == "touch":
			k.touch.last_was_touch = true
		var solo: Button = null
		for x in k.hud.find_children("*", "Button", true, false):
			if (x as Button).text.begins_with("Παίζω μόν"):
				solo = x
		await b.press(solo, "Παίζω μόνος")
	var w := await b.until(func(): return not k.hud.menu.visible, 2.0)
	b.note("MENÜ", "Spiel beginnt %.1f s nach dem Klick" % w)
	ready_mode()
	w = await b.until(func(): return k.player.camera.current, 4.0)
	b.note("MENÜ", "eigene Augen nach %.1f s" % w)


func ready_mode() -> void:
	if b.mode == "touch":
		# der unsichtbare Bildschirm hat keine Finger: so tun, als wäre es ein Tablet
		b.k.touch.enabled = true
		b.k.touch.shown = true


## Zu jeder verschlossenen Tür laufen und klopfen
func locked() -> void:
	for l in b.h._links:
		if not b.h.unlocked.has(l[1]) and Rooms.room_at(b.p.global_position) == l[0]:
			await b.click({"door": l[2]}, "verschlossene Tür", func(): return b.k.hud.feedback.text.contains("κλειδωμένη"))


func room(key: String) -> void:
	await b.go_room(key)
	if b.h.here != key:
		b.note("GEHT NICHT", "Raum %s nicht betreten" % key, true)
		return
	var n: int = Rooms.missions(key).size()
	for i in n + 1:
		if b.h.completed[key].size() >= n:
			break
		await b.mission(key)
		if not b.h.finished[key]:
			await skip(key)
			continue
		if b.h.completed[key].size() < n:
			if not await b.talk(key):
				await skip(key)
	await b.wait(4.0)


func skip(key: String) -> void:
	await b.tap_key(KEY_TAB)
	await b.wait(0.3)
	b.note("KARTE", "mit Tab weiter zu " + b.h.current(key)["key"])


func one(w: String) -> void:
	var a := w.split("/")
	await b.go_room(a[0])
	await pick(a[0], a[1])
	await b.mission(a[0])
	await b.wait(3.0)


func pick(key: String, what: String) -> void:
	for i in Rooms.missions(key).size():
		if Rooms.missions(key)[i]["key"] == what:
			if b.mode == "touch":
				for n in 9:
					await b.press(b.k.hud.arrows[1], "Pfeil")
					await b.wait(0.1)
					if b.h.mission[key] == i:
						break
			else:
				await b.tap_key((KEY_1 + i) as Key)


## Jeder Auftrag für sich, leere Hände, gleicher Anfang: Raummitte, Blick zur Figur
func times(w: String) -> void:
	var a := w.split("/")
	for m in Rooms.missions(a[0]):
		if a.size() > 1 and a[1] != m["key"]:
			continue
		for uid in b.k.items.keys():
			b.k._remove_item(uid)
		b.p.global_position = Rooms.center(a[0]) + Vector3(0.8, 0.05, 0.8)
		b._pos = Vector3.INF
		await b.wait(0.4)
		await pick(a[0], m["key"])
		await b.wait(2.0)
		await b.mission(a[0])
		await b.wait(3.0)


func recipes() -> void:
	var k := b.k
	await b.go_room("kitchen")
	for i in Ing.RECIPES.size():
		if OS.has_environment("ONLY") and not Ing.RECIPES[i]["key"] in OS.get_environment("ONLY").split(","):
			continue
		if b.held() != "":
			await b.park()
		if b.mode == "touch":
			while k.recipe_i != i:
				await b.press(k.hud.arrows[1], "Pfeil")
				await b.wait(0.2)
		else:
			await b.tap_key((KEY_1 + i) as Key)
		await b.wait(0.5)
		await b.dish()
		var w := await b.until(func(): return k.hud.celebrate_panel.modulate.a > 0.5, 6.0)
		b.note("LOB", "Rezeptkarte %.1f s nach dem letzten Schritt" % w)
		b.snap("Rezept")
		await b.wait(1.5)


func teddy() -> void:
	var k := b.k
	var tries := 0
	if b.mode == "touch":
		await b.press(k.hud.hide_button, "Suchspiel")
	else:
		await b.tap_key(KEY_H)
	await b.wait(0.4)
	if b.h.hide_game.is_empty():
		b.note("GEHT NICHT", "Suchspiel fängt nicht an", true)
		return
	var seen := {}
	while seen.size() < int(OS.get_environment("TEDDYS") if OS.has_environment("TEDDYS") else "8") and tries < 40:
		tries += 1
		var g: Dictionary = b.h.hide_game
		var spot := "%s/%d" % [g["room"], g["i"]]
		seen[spot] = true
		var t := b.now()
		await b.go_room(g["room"])
		var ok := await b.click({"use": g["room"] + "/bear"}, "Teddy " + spot, func(): return "%s/%d" % [b.h.hide_game["room"], b.h.hide_game["i"]] != spot)
		b.note("TEDDY", "%s %s %.1f s" % [spot, "gefunden" if ok else "NICHT GEFUNDEN", b.now() - t], true)
		if not ok:
			b.h._hide_again()
		await b.wait(1.0)
	if b.mode == "touch":
		await b.press(k.hud.hide_button, "Suchspiel")
	else:
		await b.tap_key(KEY_H)


func books() -> void:
	var k := b.k
	await b.go_room("living")
	await b.click({"use": "living/grammar"}, "Grammatikbuch", func(): return k.books.is_open)
	await b.wait(1.5)
	b.snap("Buch")
	if b.mode == "touch":
		await b.press(k.books._book._close, "Buch schließen")
	else:
		await b.tap_key(KEY_RIGHT)
		await b.wait(1.0)
		b.snap("Buch2")
		await b.tap_key(KEY_ESCAPE)
	var w := await b.until(func(): return not k.books.is_open, 2.0)
	b.note("BUCH", "zu nach %.1f s, Maus gefangen: %s" % [w, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED])
	await b.click({"use": "living/puzzle"}, "Puzzle", func(): return k.books.is_open)
	await b.wait(0.8)
	var t := b.now()
	for n in 14:
		var order: Array = b.h.puzzle["order"]
		var at := -1
		for i in order.size():
			if order[i] != i:
				at = i
				break
		if at < 0:
			break
		var from := order.find(at)
		var v: Node = k.books.puzzle
		if b.mode == "keys":
			await _to_slot(v, from)
			await b.tap_key(KEY_SPACE)
			await _to_slot(v, at)
			await b.tap_key(KEY_SPACE)
		else:
			await b.press_at(v._cam.unproject_position(v.board.to_global(v.Board.slot_pos(from) + Vector3(0, 0.008, 0))))
			await b.press_at(v._cam.unproject_position(v.board.to_global(v.Board.slot_pos(at) + Vector3(0, 0.008, 0))))
		if b.h.puzzle["order"][at] != at:
			b.note("GESCHLUCKT", "Puzzle: Tausch %d/%d kam nicht an" % [at, from], true)
	b.note("PUZZLE", "gelöst: %s in %.1f s" % [b.h.puzzle["solved"], b.now() - t], true)
	await b.wait(1.0)
	b.snap("Puzzle")
	if b.mode == "touch":
		for x in k.books.puzzle.find_children("*", "Button", true, false):
			if (x as Button).text.begins_with("Κλείνω"):
				await b.press(x, "Puzzle schließen")
	else:
		await b.tap_key(KEY_ESCAPE)
	w = await b.until(func(): return not k.books.is_open, 2.0)
	b.note("PUZZLE", "zu nach %.1f s" % w)
	await b.wait(0.5)


func wardrobe() -> void:
	var k := b.k
	if b.mode == "touch":
		await b.press(k.hud.wardrobe_button, "Garderobe")
	else:
		await b.tap_key(KEY_C)
	var w := await b.until(func(): return k.wardrobe.is_open, 2.0)
	if w < 0.0:
		b.note("GESCHLUCKT", "Knopf der Garderobe: Fenster offen %s/%s, Knopf %s" % [k.books.is_open, k.hud.menu.visible, k.hud.wardrobe_button.get_global_rect()], true)
		await b.press(k.hud.wardrobe_button, "Garderobe")
		w = await b.until(func(): return k.wardrobe.is_open, 2.0)
	b.note("GARDEROBE", "offen nach %.1f s" % w)
	await b.wait(1.0)
	var before := str(k.wardrobe.look)
	if b.mode == "keys":
		await b.tap_key(KEY_DOWN)
		await b.tap_key(KEY_RIGHT)
	else:
		for x in k.wardrobe.find_children("*", "Button", true, false):
			if (x as Button).text in ["›", ">", "▶", "→"] and (x as Button).is_visible_in_tree():
				await b.press(x, "Pfeil Garderobe")
				break
	b.note("GARDEROBE", "etwas geändert: %s" % (before != str(k.wardrobe.look)), true)
	if b.mode == "touch":
		for x in k.wardrobe.find_children("*", "Button", true, false):
			if (x as Button).text in ["Έτοιμο", "Έτοιμο!", "Κλείνω", "Εντάξει"]:
				await b.press(x, "Garderobe schließen")
	else:
		await b.tap_key(KEY_ESCAPE)
	w = await b.until(func(): return not k.wardrobe.is_open, 2.0)
	b.note("GARDEROBE", "zu nach %.1f s, Maus gefangen: %s" % [w, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED], w < 0.0)


## Mit den Pfeiltasten zu diesem Platz auf dem Puzzle
func _to_slot(v: Node, slot: int) -> void:
	for n in 12:
		if v._cursor == slot:
			return
		var dx: int = slot % 4 - v._cursor % 4
		await b.tap_key(KEY_RIGHT if v._cursor < 0 or dx > 0 else (KEY_LEFT if dx < 0 else (KEY_DOWN if slot > v._cursor else KEY_UP)))

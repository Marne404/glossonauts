extends RefCounted
## Oberfläche in Bewegung: Startmenü und Spielstart, Grammatikbuch, Rezeptkarte, Garderobe, Pause (Esc).
##   HUD=1 PART=menu|book|card|wardrobe|pause|all tools/film.sh k_buch    TOUCH=1: mit dem Finger statt mit der Maus
## Alles läuft über echte Eingaben (Klick, Berührung, Taste); der helle Punkt zeigt, wo gerade gedrückt wird.

var f
var k
var finger := false
var _dot: Panel


func run(film) -> void:
	f = film
	k = f.k
	finger = OS.get_environment("TOUCH") == "1"
	var part := OS.get_environment("PART") if OS.has_environment("PART") else "all"
	k.hud.visible = true
	f._note.position = Vector2(12, 4)
	f._note.add_theme_font_size_override("font_size", 18)
	_dot = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.75)
	sb.border_color = Color(0.9, 0.2, 0.2)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	_dot.add_theme_stylebox_override("panel", sb)
	_dot.size = Vector2(28, 28)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.modulate.a = 0.0
	f._note.get_parent().add_child(_dot)
	f.player(Vector3(0, 0, 2.2), Vector3(0, 1.6, -3))
	f.player_view()
	k.player.camera.rotation.x = 0.0
	k.player.pitch = 0.0
	await f.wait(0.3)
	if part != "menu":
		await f.wait(1.5)
		f.start()
	for p in ["menu", "book", "card", "wardrobe", "pause"]:
		if part in [p, "all"]:
			await call("_" + p)


func at(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _show(pos: Vector2) -> void:
	_dot.position = pos - _dot.size / 2.0
	_dot.modulate.a = 1.0
	_dot.create_tween().tween_property(_dot, "modulate:a", 0.0, 0.5)


func press(pos: Vector2, on: bool) -> void:
	var p: Vector2 = f.root.get_final_transform() * pos
	if finger:
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.position = p
		t.pressed = on
		Input.parse_input_event(t)
	else:
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = p
		m.global_position = p
		m.pressed = on
		m.button_mask = MOUSE_BUTTON_MASK_LEFT if on else 0
		Input.parse_input_event(m)
	_show(pos)


func tap(pos: Vector2) -> void:
	press(pos, true)
	await f.wait(0.07)
	press(pos, false)


func swipe(from: Vector2, to: Vector2, seconds := 0.35, let_go := true) -> void:
	press(from, true)
	var n := maxi(int(seconds * 30.0), 1)
	var was := from
	for i in n:
		await f.process_frame
		var now := from.lerp(to, float(i + 1) / n)
		if finger:
			var d := InputEventScreenDrag.new()
			d.index = 0
			d.position = f.root.get_final_transform() * now
			d.relative = f.root.get_final_transform().basis_xform(now - was)
			Input.parse_input_event(d)
		else:
			var m := InputEventMouseMotion.new()
			m.position = f.root.get_final_transform() * now
			m.global_position = m.position
			m.relative = f.root.get_final_transform().basis_xform(now - was)
			m.button_mask = MOUSE_BUTTON_MASK_LEFT
			Input.parse_input_event(m)
		was = now
		_show(now)
	if let_go:
		press(to, false)


func key(code: Key) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = on
		Input.parse_input_event(e)
		await f.process_frame


func button(layer: Node, text: String) -> Button:
	for b in layer.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text) and (b as Button).is_visible_in_tree():
			return b
	print("FILM_ERROR kein Knopf ", text)
	return null


func _menu() -> void:
	# wie beim Öffnen der Seite: Menü noch nicht da, Kamera im Menüblick
	var eye = k.get_children().filter(func(n): return n.get_script() == load("res://scripts/menu_view.gd"))[0]
	k.touch.enabled = false
	for c in [k.hud.recipe_card, k.hud.top_bar, k.hud.hints_panel]:
		c.visible = false
	k.hud._hud_up = false
	k.hud.menu.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	k.hud._menu_shown = false
	k.hud._menu_wait = 4
	eye._was_menu = true
	eye._w = 1.0
	eye.cam.current = true
	await f.process_frame
	f.start()
	f.mark("Menü erscheint")
	await f.wait(2.2)
	if OS.get_environment("KEYS") == "1":
		f.mark("Tasten")
		for c in [KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_UP, KEY_UP, KEY_UP]:
			await key(c)
			await f.wait(0.35)
		await key(KEY_ENTER)
	else:
		f.mark("Παίζω μόνος")
		await tap(at(button(k.hud, "Παίζω")))
	if finger:
		# Bildschirm ohne Touchscreen: so tun, als wäre einer da
		await f.wait(0.05)
		k.touch.enabled = true
		k.touch.shown = true
		k._on_touch_mode(true)
	await f.wait(2.5)


func _book() -> void:
	f.mark("Grammatikbuch auf")
	k.books.open_grammar()
	k._free_mouse()
	await f.wait(1.5)
	f.mark("Taste →")
	await key(KEY_RIGHT)
	await f.wait(1.2)
	f.mark("wischen zurück")
	var mid: Vector2 = k.get_viewport().get_visible_rect().size / 2.0
	await swipe(mid + Vector2(-380, 60), mid + Vector2(330, 40), 0.5)
	await f.wait(1.0)
	f.mark("halb ziehen, loslassen")
	await swipe(mid + Vector2(420, 160), mid + Vector2(150, 120), 0.4, false)
	await f.wait(0.5)
	press(mid + Vector2(150, 120), false)
	await f.wait(0.8)
	f.mark("Reiter έχω")
	await tap(at(button(k.books, "έχω")) - Vector2(0, 18))
	await f.wait(1.1)
	f.mark("Κλείνω")
	await tap(at(button(k.books, "Κλείνω")))
	await f.wait(1.0)


func _card() -> void:
	f.mark("nächstes Rezept")
	k._next_card(1)
	await f.wait(1.2)
	f.mark("zurück")
	k._next_card(-1)
	await f.wait(1.2)
	f.mark("anderer Raum")
	k.player.position = f.Rooms.center("living") + Vector3(0.5, 0, 0.5)
	await f.wait(1.5)
	k.player.position = Vector3(0, 0, 2.2)
	await f.wait(1.5)


func _wardrobe() -> void:
	f.mark("Garderobe auf")
	k.open_wardrobe()
	await f.wait(1.2)
	var w = k.wardrobe
	f.mark("Farbe")
	await tap(at(w._rows["outfit"]["swatches"][5]))
	await f.wait(1.6)
	f.mark("Hut")
	var word: Control = w._rows["hat"]["word"]
	await tap(at(word) + Vector2(165, 0))
	await f.wait(1.8)
	f.mark("Hose")
	await tap(at(w._rows["pants"]["swatches"][3]))
	await f.wait(1.6)
	f.mark("drehen")
	var p: Vector2 = at(w._viewport.get_parent())
	await swipe(p + Vector2(-110, 0), p + Vector2(120, 10), 0.4)
	await f.wait(1.6)
	f.mark("Τυχαία")
	await tap(at(button(w, "Τυχαία")))
	await f.wait(1.8)
	f.mark("Έτοιμο")
	await tap(at(button(w, "Έτοιμο")))
	await f.wait(1.0)


func _pause() -> void:
	f.mark("Esc")
	await key(KEY_ESCAPE)
	await f.wait(1.6)
	f.mark("Klick: weiter")
	await tap(k.get_viewport().get_visible_rect().size / 2.0)
	await f.wait(1.0)

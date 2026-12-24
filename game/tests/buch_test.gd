extends SceneTree
## Oberfläche, wie ein unachtsames Kind sie bedient: Fenster mitten in der Bewegung schließen und wieder öffnen, wild blättern,
## Tasten im Menü, Garderobe durchklicken, Verbindung weg, während das Buch offen ist. Aufruf: tools/test.sh buch_test

var k: Node3D
var failed := 0


func check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	failed += int(not ok)


func wait(s: float) -> void:
	await create_timer(s).timeout


func key(code: Key) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = on
		Input.parse_input_event(e)
		await process_frame


func rect_ok(c: Control) -> bool:
	return c.get_viewport_rect().grow(1.0).encloses(c.get_global_rect())


func _init() -> void:
	load("res://scripts/people.gd").save_path = "user://look_buch_test.cfg"
	k = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(k)
	await wait(1.2)
	var hud = k.hud
	check("Menü da, Oberfläche des Spiels noch nicht", hud.menu_look.visible and not hud.recipe_card.visible and not hud.top_bar.visible)
	check("Menükarte ganz im Bild", rect_ok(hud._menu_card))
	check("Kamera steht im Menüblick", not k.player.camera.current)

	# --- Menü mit Tasten
	await key(KEY_ENTER)
	check("erstes Enter startet noch nichts", hud.menu.visible and hud._menu_at == 0)
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check("Enter auf der zweiten Zeile: Garderobe", k.wardrobe.is_open and k._blocked())
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	var skin: int = k.wardrobe.look["skin"]
	await key(KEY_RIGHT)
	check("Garderobe: Zeile mit Pfeil geändert", int(k.wardrobe.look["skin"]) != skin)
	for i in 25:
		await key([KEY_DOWN, KEY_RIGHT, KEY_LEFT, KEY_SPACE, KEY_RIGHT][i % 5])
	for p in k.wardrobe._panes:
		check("Garderobe ganz im Bild %s" % p.get_global_rect(), rect_ok(p))
	await key(KEY_ESCAPE)
	check("Esc schließt die Garderobe, das Menü bleibt", not k.wardrobe.is_open and hud.menu.visible)
	k.open_wardrobe()
	await process_frame
	k.wardrobe.close()
	k.wardrobe._pick("hat", 2)
	k.open_wardrobe()
	await wait(0.6)
	check("sofort wieder geöffnet: bleibt da", k.wardrobe.visible and k.wardrobe._scout != null and is_instance_valid(k.wardrobe._scout))
	k.wardrobe._pick("extra", 0)
	k.wardrobe._pick("scarf", 4)
	check("Tuchfarbe bindet das Tuch um", int(k.wardrobe.look["extra"]) == 3)
	k.wardrobe.close()
	await wait(0.5)
	check("Garderobe danach weg", not k.wardrobe.visible and k.wardrobe._scout == null)

	# --- Spielstart: ein weicher Flug, sofort bedienbar
	var cam: Camera3D = root.get_camera_3d()
	var last := cam.global_position
	k._start_playing()
	check("sofort bedienbar", not k._blocked())
	var most := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1700:
		await process_frame
		var now := root.get_camera_3d().global_position
		most = maxf(most, now.distance_to(last))
		last = now
	check("Kamera springt nicht (größter Schritt %.3f m)" % most, most < 0.4)
	check("angekommen in den Augen des Spielers", k.player.camera.current)
	check("Karte und Knöpfe da, Menü weg", hud.recipe_card.visible and hud.recipe_card.modulate.a > 0.95 and not hud.menu_look.visible)

	# --- Buch
	var b = k.books
	var book = b._book
	b.open_grammar()
	await wait(1.0)
	check("Buch offen", b.is_open and book._cover >= 1.0)
	check("Oberfläche räumt das Feld", not hud.recipe_card.visible and not hud.top_bar.visible)
	check("Κλείνω ganz im Bild", rect_ok(book._close))
	for i in 2:
		var r: Rect2 = book._arrows[i].get_global_rect()
		check("Pfeil %d im Bild" % i, k.get_viewport().get_visible_rect().encloses(r))
	await key(KEY_RIGHT)
	await wait(0.9)
	check("→ blättert vor", book.spread == 1 and book._leaf < 0)
	await key(KEY_RIGHT)
	await wait(0.7)
	check("am Ende bleibt es liegen", book.spread == 1 and absf(book._nudge) < 1.0)
	for i in 12:
		await key([KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_TAB][i % 4])
		await wait(0.05)
	await wait(1.6)
	check("wild geblättert: kommt zur Ruhe", book._leaf < 0 and book.spread == book._want)
	# halb gezogen, dann schließen, dann wieder auf
	book.show_spread(0)
	await wait(1.0)
	book._grab(400.0, true)
	for x in 12:
		book._drag(400.0 - x * 30.0)
		await process_frame
	check("Blatt hängt am Finger", book._leaf == 0)
	b.close()
	check("Schließen gibt das Spiel sofort frei", not k._blocked())
	await process_frame
	b.open_grammar()
	await wait(1.6)
	check("mittendrin wieder geöffnet", b.visible and book._cover >= 1.0 and book._leaf < 0)
	b.close()
	b.open_puzzle(k.house.puzzle)
	await wait(0.6)
	check("Puzzle statt Buch", b.puzzle.open and not book.visible and not b.visible and b.is_open)
	b.close()
	b.open_grammar()
	await wait(0.8)
	check("Buch statt Puzzle", book.visible and not b.puzzle.visible and b.visible)
	await key(KEY_ESCAPE)
	await wait(0.8)
	check("Esc: Buch weg, Texturen frei", not b.visible and book._vps[0].size.x <= 2 and hud.recipe_card.visible)
	# --- Karten schnell durchblättern, währenddessen Fenster auf
	for i in 9:
		k._next_card(1 if i % 3 else -1)
		await wait(0.04)
	b.open_grammar()
	k._next_card(1)
	await wait(0.1)
	k._on_net_failed("host left")
	await wait(1.6)
	check("Verbindung weg: Buch zu, Menü da", not b.visible and hud.menu.visible and hud.menu_look.visible and not hud.recipe_card.visible)
	check("nichts vom Kartenwechsel übrig", hud._old_card == null or not is_instance_valid(hud._old_card))
	k._start_playing()
	await wait(1.7)
	check("noch einmal gestartet", k.player.camera.current and hud.recipe_card.visible)
	hud.toggle_emotes()
	hud.toggle_emotes()
	check("Emotes auf und sofort zu", not hud.emotes_open())
	await wait(0.4)
	check("Emote-Leiste weg", not hud.emote_bar.visible)
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)

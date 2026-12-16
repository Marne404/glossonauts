extends SceneTree
## Eingabe auf Geräten mit Touchscreen UND Tastatur (z. B. ROG Ally im Desktop-Modus):
## Tastatur geht immer, Touch-Knöpfe nur nach Berührung, Tastatur/Maus/Gamepad blenden sie wieder aus.
## Aufruf: godot --headless --path . -s res://tests/input_test.gd

var k: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = _window(pos)
	e.pressed = pressed
	Input.parse_input_event(e)
	await process_frame


func drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = _window(pos)
	Input.parse_input_event(e)
	await process_frame


## Bildschirmpunkt (Canvas, 720 hoch) -> Fensterpunkt (headless ist das Fenster anders groß)
func _window(pos: Vector2) -> Vector2:
	return root.get_final_transform() * pos


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(k)
	await process_frame
	# Spiel starten wie auf einem Touch-Gerät, aber mit der Tastatur bedient
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)
	await process_frame
	k.hud.menu.visible = false
	k.touch.enabled = true                      # Touchscreen vorhanden
	k.touch.shown = k.touch.last_was_touch
	check("Touch-Knöpfe aus, solange Tastatur benutzt wird", not k.touch._root.visible)
	k.player.position = Vector3(0, 0, 2.2)
	k.player.rotation.y = 0.0
	await create_timer(0.2).timeout
	var z0: float = k.player.position.z
	key(KEY_W, true)
	await create_timer(0.5).timeout
	key(KEY_W, false)
	check("W bewegt trotz Touchscreen (Δz=%.2f)" % (k.player.position.z - z0), k.player.position.z < z0 - 0.3)

	var t := InputEventScreenTouch.new()
	t.position = Vector2(100, 400)
	t.pressed = true
	Input.parse_input_event(t)
	await process_frame
	check("Berührung blendet Touch-Knöpfe ein", k.touch._root.visible and k.hud.touch_mode)
	t = t.duplicate()
	t.pressed = false
	Input.parse_input_event(t)
	await create_timer(0.8).timeout
	key(KEY_A, true)
	await process_frame
	key(KEY_A, false)
	check("Taste blendet sie wieder aus", not k.touch._root.visible and not k.hud.touch_mode)

	# --- Touch-Gesten wie auf dem iPad
	await touch(0, Vector2(500, 300), true)
	await touch(0, Vector2(500, 300), false)
	var taps := [0]
	k.touch.interact.connect(func(): taps[0] += 1)
	await touch(1, k.touch._act_at(), true)
	check("großer Knopf fasst sofort an", taps[0] == 1)
	var yaw0: float = k.player.rotation.y
	await drag(1, k.touch._act_at() + Vector2(-60, 0))
	await drag(1, k.touch._act_at() + Vector2(-120, 0))
	await process_frame
	check("vom großen Knopf aus wischen dreht die Sicht", absf(k.player.rotation.y - yaw0) > 0.2)
	await touch(1, k.touch._act_at() + Vector2(-120, 0), false)
	check("loslassen fasst nicht noch einmal an", taps[0] == 1)
	# Joystick: genau dort, wo der Daumen landet; zieht man weiter, wandert er mit
	var start := Vector2(300, 500)
	await touch(2, start, true)
	await drag(2, start + Vector2(0, -300))
	check("Joystick nach vorn (move=%s)" % k.touch.move, k.touch.move.y < -0.95)
	await drag(2, start + Vector2(0, -320))
	check("Joystick wandert mit (Mitte %s)" % k.touch._origin, k.touch._origin.y < start.y - 200)
	await drag(2, k.touch._origin + Vector2(0, 4))
	check("zurückziehen hält sofort an", k.touch.move.length() < 0.15)
	await touch(2, start, false)
	check("loslassen: stehen", k.touch.move == Vector2.ZERO)
	await touch(3, Vector2(900, 200), true)
	await touch(3, Vector2(900, 200), false)
	check("kurz tippen rechts = anfassen", taps[0] == 2)
	k.touch.set_held(null)
	await touch(4, k.touch._put_at(), true)
	await touch(4, k.touch._put_at(), false)
	check("ohne etwas in der Hand kein Ablegen-Knopf (Tipp = Umschauen/Anfassen)", taps[0] == 3)

	var z1: float = k.player.position.z
	k.hud.menu.visible = true
	await process_frame
	key(KEY_W, true)
	await create_timer(0.4).timeout
	key(KEY_W, false)
	check("im Menü läuft man nicht", absf(k.player.position.z - z1) < 0.05)
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)

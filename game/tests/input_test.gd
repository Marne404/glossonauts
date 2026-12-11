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

	var z1: float = k.player.position.z
	k.hud.menu.visible = true
	await process_frame
	key(KEY_W, true)
	await create_timer(0.4).timeout
	key(KEY_W, false)
	check("im Menü läuft man nicht", absf(k.player.position.z - z1) < 0.05)
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)

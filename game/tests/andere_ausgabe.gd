extends SceneTree
## Schüler mit einer anderen Ausgabe des Spiels (für den Teil „version“ in klasse_test.gd). Benutzt nur, was es schon immer gab, läuft
## also auch in alten Ständen. Aufruf in deren Ordner: godot --headless --path . -s /…/andere_ausgabe.gd -- --relay=… CODE23
## Schreibt mit, was dieser Schüler liest; er klickt alle 2 s auf einen Apfel und geht nach 9 s.

func _init() -> void:
	var k: Node3D = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(k)
	await process_frame
	await process_frame
	k.join_online(OS.get_cmdline_user_args()[1])
	var said := ""
	var end := Time.get_ticks_msec() + 9000
	var click := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < end:
		await process_frame
		if k.hud.feedback.text != said:
			said = k.hud.feedback.text
			print("SAGT: ", said)
		if Time.get_ticks_msec() > click:
			click += 2000
			k.hud.say("…")
			said = "…"
			k.request("take", "milo")
	print("MENÜ %s: %s" % [k.hud.menu.visible, k.hud.menu_status.text])
	print("DINGE ", k.items.size())
	k.net.close()
	await create_timer(0.3).timeout
	quit()

extends SceneTree
## Zwei Instanzen gegen das lokale Relay (tests/test_relay.gd oder wrangler dev):
##   godot --headless --path . -s res://tests/net_test.gd -- --relay=ws://127.0.0.1:8787 host CODE23
##   godot --headless --path . -s res://tests/net_test.gd -- --relay=ws://127.0.0.1:8787 join CODE23

var k: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func until(condition: Callable, seconds := 15.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await process_frame
	return false


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var role := args[1]
	var code := args[2]
	k = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(k)
	await process_frame
	k.online_role = "host" if role == "host" else "client"
	k.room_code = code
	k.net.open(code, role == "host")
	check("verbunden", await until(func(): return k.net.online()))
	if role == "host":
		check("Schüler ist da", await until(func(): return k.peers.size() == 1, 30))
		check("sieht Schüler nehmen und schneiden", await until(func(): return k.done.has("ntomata"), 30))
		k.request("take", "feta")
		await create_timer(0.3).timeout
		k.request("bowl")
		await create_timer(2.0).timeout
		k.request("recipe", 5)
		check("Schüler geht: Figur entfernt", await until(func(): return k.peers.is_empty(), 30))
	else:
		check("sieht die Lehrkraft", await until(func(): return k.peers.has(1)))
		k.request("door", 0)
		check("Tür offen (vom Host bestätigt)", await until(func(): return k.world.doors[0]["is_open"]))
		k.request("take", "ntomata")
		check("Tomate in meiner Hand", await until(func(): return k.held_by(k.my_id) != 0))
		k.request("cut")
		check("geschnitten", await until(func(): return k.held_by(k.my_id) != 0 and k.items[k.held_by(k.my_id)]["cut"]))
		await create_timer(0.3).timeout
		k.request("bowl")
		check("Tomate in der Schüssel", await until(func(): return k.done.has("ntomata")))
		check("Feta der Lehrkraft kommt an", await until(func(): return k.done.has("feta")))
		check("Rezept der Lehrkraft (Τζατζίκι) kommt an", await until(func(): return k.recipe_i == 5 and k.hud.recipe_title.text == "Τζατζίκι"))
		k.request("recipe", 2)
		await create_timer(1.0).timeout
		check("Schüler kann das Rezept nicht wechseln", k.recipe_i == 5)
		k.request("take", "angouri")
		await until(func(): return k.held_by(k.my_id) != 0)
		k.request("place", [-0.5, 0.0, 2.6])
		check("abgelegte Gurke landet am Boden", await until(func():
			return k.items.values().any(func(i): return i["id"] == "angouri" and i["holder"] == 0 and i["node"].global_position.y < 0.1)))
	print("RESULT %s: %s" % [role, "OK" if failed == 0 else "%d FEHLER" % failed])
	k.net.close()
	await create_timer(0.5).timeout
	quit(failed)

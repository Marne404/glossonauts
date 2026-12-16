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
	# eigene Datei je Rolle; der Schüler hat sich Name Πιγκουίνος (11) und eine blaue Figur ausgesucht
	k.People.save_path = "user://test_look_%s.cfg" % role
	k.People.save_mine({"name": 11, "skin": 5, "hat": 3} if role != "host" else {})
	k.online_role = "host" if role == "host" else "client"
	k.room_code = code
	k.net.open(code, role == "host")
	check("verbunden", await until(func(): return k.net.online()))
	if role == "host":
		check("Schüler ist da", await until(func(): return k.peers.size() == 1, 30))
		var sid: int = k.peers.keys()[0]
		check("Aussehen des Schülers kommt an (Name Πιγκουίνος)", await until(func(): return int(k._look_of(sid)["name"]) == 11, 30))
		check("sieht Schüler nehmen und schneiden", await until(func(): return k.done.has("ntomata"), 30))
		check("Tomate zählt für den Schüler", k.done.get("ntomata") == sid)
		k.request("take", "feta")
		await create_timer(0.3).timeout
		k.request("bowl")
		await create_timer(2.0).timeout
		k.request("recipe", 5)
		# --- Geben und Nehmen: Schüler steht neben mir
		k.player.position = Vector3(0, 0, 1.5)
		check("Schüler steht nah", await until(func(): return k.peers[sid]["pos"].distance_to(k.player.position) < 1.5, 30))
		k.request("take", "angouri")
		await create_timer(0.3).timeout
		k.request("player", sid)
		check("Gurke dem Schüler gegeben", await until(func(): return k.held_by(sid) != 0 and k.items[k.held_by(sid)]["id"] == "angouri"))
		check("meine Hand ist leer", k.held_by(k.my_id) == 0)
		k.request("player", sid)
		check("gleich zurücknehmen geht nicht (Schutzzeit)", k.held_by(k.my_id) == 0)
		await create_timer(1.7).timeout
		k.request("player", sid)
		check("nach der Schutzzeit weggenommen", k.held_by(k.my_id) != 0 and k.held_by(sid) == 0)
		# --- Wettkampf
		k.request("mode", true)
		check("Wettkampf an, Schüssel leer", k.competitive and k.done.is_empty())
		check("Schüler legt im Wettkampf etwas hinein", await until(func(): return k.done.values().has(sid), 30))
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
		k.request("mode", true)
		await create_timer(0.6).timeout
		check("Schüler kann den Wettkampf nicht einschalten", not k.competitive)
		# --- neben die Lehrkraft stellen: sie gibt mir die Gurke und nimmt sie wieder
		k.player.position = Vector3(0.6, 0, 1.5)
		check("bekomme die Gurke von der Lehrkraft", await until(func():
			return k.held_by(k.my_id) != 0 and k.items[k.held_by(k.my_id)]["id"] == "angouri", 30))
		check("Lehrkraft nimmt sie mir wieder weg", await until(func(): return k.held_by(k.my_id) == 0, 30))
		check("Wettkampf kommt an", await until(func(): return k.competitive, 30))
		check("Umschalter auf der Karte zeigt Αγώνας", k.hud.competitive and k.hud.score_label.visible)
		k.request("take", "giaourti")
		await until(func(): return k.held_by(k.my_id) != 0)
		k.request("bowl")
		check("mein Joghurt zählt für mich", await until(func(): return k.done.get("giaourti", 0) == k.my_id, 30))
		check("auf der Karte steht mein Name", await until(func():
			return k.hud.checklist_rows["giaourti"]["who"].visible and k.hud.checklist_rows["giaourti"]["who"].text == "Πιγκουίνος"))
		k.request("emote", "clap")
		await create_timer(0.5).timeout
	print("RESULT %s: %s" % [role, "OK" if failed == 0 else "%d FEHLER" % failed])
	k.net.close()
	await create_timer(0.5).timeout
	quit(failed)

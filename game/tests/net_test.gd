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


## Die Pfanne, wenn sie draußen ist (sonst leer).
func pan() -> Dictionary:
	for it in k.items.values():
		if it["id"] == "tigani":
			return it
	return {}


func pan_on_hob() -> bool:
	return k.recipe_i == 4 and k.steps.has("2") and not pan().is_empty() \
		and pan()["node"].global_position.distance_to(Vector3(3.06, 0.934, -3.32)) < 0.05


## Was ich gerade halte (sonst leer).
func plate_in_hand() -> bool:
	return not mine().is_empty() and mine()["id"] == "piato"


func rack_front_gone() -> bool:
	return not k.world.rack_plates[0].visible and k.world.rack_plates[1].visible


func no_plate() -> bool:
	return k.items.values().all(func(it): return it["id"] != "piato")


func mine() -> Dictionary:
	var uid: int = k.held_by(k.my_id)
	return k.items[uid] if uid else {}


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
		check("sieht Schüler waschen, schneiden und hineingeben", await until(func(): return k.done.has("ntomata"), 30))
		check("Tomate zählt für den Schüler (auch Waschen und Schneiden)", k.done.get("ntomata") == sid
			and k.steps.get("0:ntomata") == sid and k.steps.get("1:ntomata") == sid and k.steps.get("2:ntomata") == sid)
		k.request("take", "kremmydi")
		await create_timer(0.3).timeout
		k.request("cut")
		await create_timer(1.8).timeout
		k.request("bowl")
		await create_timer(2.0).timeout
		check("meine Zwiebel ist drin", k.done.has("kremmydi"))
		# --- Pommes: Pfanne aufs Kochfeld, Öl hinein – der Schüler muss beides sehen
		k.request("recipe", 4)
		k.player.position = Vector3(3.0, 0, -2.3)
		await create_timer(0.2).timeout
		k.request("take", "tigani")
		await create_timer(0.3).timeout
		k.request("place", [3.06, 0.934, -3.32])
		await create_timer(1.2).timeout
		check("Pfanne steht auf dem Herd, Schritt abgehakt", k.steps.has("2"))
		var pan_uid := 0
		for uid in k.items:
			if k.items[uid]["id"] == "tigani":
				pan_uid = uid
		k.request("take", "ladi")
		await create_timer(0.3).timeout
		k.request("into", pan_uid)
		await create_timer(2.6).timeout
		check("Öl in der Pfanne", pan().get("in", {}).has("ladi") and k.steps.has("3:ladi"))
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
		var tap := -1
		for i in k.world.doors.size():
			if k.world.doors[i]["name"] == "η βρύση":
				tap = i
		k.request("door", tap)
		check("Wasser läuft (vom Host bestätigt)", await until(func(): return k.world.water_running()))
		# --- Teller aus dem Abtropfgestell nehmen und auf den Boden werfen
		k.request("take", "piato@rack")
		check("Teller aus dem Gestell in meiner Hand", await until(plate_in_hand))
		check("im Gestell fehlt bei mir ein Teller", await until(rack_front_gone, 3))
		k.request("throw", [0.0, -0.3, 1.0])
		check("geworfen: Teller zerbrochen (vom Host bestätigt)", await until(no_plate))
		await create_timer(0.4).timeout
		check("zerbrochener Teller bleibt im Gestell weg", not k.world.rack_plates[0].visible)
		k.request("take", "ntomata")
		check("Tomate in meiner Hand", await until(func(): return k.held_by(k.my_id) != 0))
		k.request("wash")
		check("gewaschen", await until(func(): return mine().get("washed", false) and not mine()["busy"]))
		check("Häkchen fürs Waschen in den Schritten", await until(func(): return k.steps.has("0:ntomata")))
		check("Häkchen fürs Waschen auf meiner Karte", k.hud.checklist_rows["0:ntomata"]["mark"].visible)
		k.request("cut")
		check("geschnitten", await until(func(): return k.held_by(k.my_id) != 0 and k.items[k.held_by(k.my_id)]["cut"]))
		await create_timer(0.3).timeout
		k.request("bowl")
		check("Tomate in der Schüssel", await until(func(): return k.done.has("ntomata")))
		check("Zwiebel der Lehrkraft kommt an", await until(func(): return k.done.has("kremmydi") and k.steps.has("2:kremmydi")))
		check("Pfanne der Lehrkraft steht auf dem Herd", await until(pan_on_hob, 30))
		check("Öl in der Pfanne kommt an", await until(func(): return not pan().is_empty() and pan()["in"].has("ladi"), 30))
		check("Schrankfach der Pfanne ist bei mir leer", not k.source_looks["tigani"].visible)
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
			return k.hud.checklist_rows["2:giaourti"]["who"].visible and k.hud.checklist_rows["2:giaourti"]["who"].text == "Πιγκουίνος"))
		k.request("emote", "clap")
		await create_timer(0.5).timeout
	print("RESULT %s: %s" % [role, "OK" if failed == 0 else "%d FEHLER" % failed])
	k.net.close()
	await create_timer(0.5).timeout
	quit(failed)

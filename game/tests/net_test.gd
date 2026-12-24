extends SceneTree
## Zwei Instanzen gegen das lokale Relay (tests/test_relay.gd oder wrangler dev):
##   godot --headless --path . -s res://tests/net_test.gd -- --relay=ws://127.0.0.1:8787 host CODE23
##   godot --headless --path . -s res://tests/net_test.gd -- --relay=ws://127.0.0.1:8787 join CODE23

var k: Node3D
var failed := 0
## Schüler: Kam eine Übergabe als Bewegung an?
var saw_give := false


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
	k.net.message.connect(func(_from, _data): saw_give = saw_give or not k.geben.gives.is_empty())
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
		check("Übergabe läuft von Hand zu Hand", not k.geben.gives.is_empty())
		check("Gurke dem Schüler gegeben", await until(func(): return k.held_by(sid) != 0 and k.items[k.held_by(sid)]["id"] == "angouri"))
		check("meine Hand ist leer", k.held_by(k.my_id) == 0)
		k.request("player", sid)
		check("gleich zurücknehmen geht nicht (Schutzzeit)", k.held_by(k.my_id) == 0)
		await create_timer(1.7).timeout
		k.request("player", sid)
		check("Tauziehen beginnt, noch hat der Schüler die Gurke", not k.tug.is_empty() and k.held_by(sid) != 0)
		check("Schüler zieht dagegen und behält sie", await until(func(): return k.tug.is_empty() and k.held_by(sid) != 0, 8))
		await create_timer(1.7).timeout
		k.request("player", sid)
		for n in 12:
			k.request("pull")
			await create_timer(0.1).timeout
		check("Sieg wird gezeigt", await until(func(): return not k.geben.wins.is_empty(), 8))
		check("beim zweiten Mal ziehe ich schneller", await until(func(): return k.held_by(k.my_id) != 0 and k.held_by(sid) == 0, 8))
		# --- Wettkampf
		k.request("mode", true)
		check("Wettkampf an, Schüssel leer", k.competitive and k.done.is_empty())
		check("Schüler legt im Wettkampf etwas hinein", await until(func(): return k.done.values().has(sid), 30))
		await create_timer(3.0).timeout
		k.request("mode", false)
		# --- Haus: Tür aufschließen, Schüler erledigt den Auftrag im Wohnzimmer, Suchspiel, Puzzle
		k.request("door", k.house.room_door["living"])
		check("Lehrkraft schließt das Wohnzimmer auf", k.house.unlocked.has("living"))
		k.request("mission", ["living", 0])
		check("Schüler schafft den Auftrag", await until(func(): return k.house.finished["living"], 40))
		check("alle drei Schritte vom Schüler", k.house.steps["living"].values().all(func(w): return w == sid))
		k.request("hide", true)
		check("Schüler findet den Teddy", await until(func(): return k.house.hide_game["found"].has(sid), 40))
		check("Schüler tauscht ein Puzzleteil", await until(func(): return k.house.puzzle["order"][0] == 0, 40))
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
		check("Übergabe kommt als Bewegung an", await until(func(): return saw_give, 30))
		check("bekomme die Gurke von der Lehrkraft", await until(func():
			return k.held_by(k.my_id) != 0 and k.items[k.held_by(k.my_id)]["id"] == "angouri", 30))
		check("Tauziehen kommt an", await until(func(): return not k.tug.is_empty(), 30))
		check("Balken ist zu sehen", await until(func(): return k.hud.tug_panel.visible, 3))
		var pulled := 0
		for n in 14:
			k.request("pull")
			await create_timer(0.1).timeout
			if not k.tug.is_empty():
				pulled = maxi(pulled, int(k.tug["n"][1]))
		check("meine Züge kommen zurück (%d)" % pulled, pulled >= 2)
		check("ich habe sie noch", await until(func(): return k.tug.is_empty() and k.held_by(k.my_id) != 0, 8))
		check("Lehrkraft nimmt sie mir beim zweiten Mal weg", await until(func(): return k.held_by(k.my_id) == 0, 30))
		check("Wettkampf kommt an", await until(func(): return k.competitive, 30))
		check("Umschalter auf der Karte zeigt Αγώνας", k.hud.competitive and k.hud.score_label.visible)
		k.request("take", "giaourti")
		await until(func(): return k.held_by(k.my_id) != 0)
		k.request("bowl")
		check("mein Joghurt zählt für mich", await until(func(): return k.done.get("giaourti", 0) == k.my_id, 30))
		check("auf der Karte steht mein Name", await until(func():
			return k.hud.checklist_rows["2:giaourti"]["who"].visible and k.hud.checklist_rows["2:giaourti"]["who"].text == "Πιγκουίνος"))
		# --- Haus
		check("Tür zum Wohnzimmer geht auf", await until(func(): return k.world.doors[k.house.room_door["living"]]["is_open"], 30))
		var living: int = k.house.room_door["living"]
		check("Tür steht auch bei mir ganz offen, ins Wohnzimmer hinein", await until(func():
			return absf(k.doors_fx._by_door[living].x - 1.0) < 0.03 and k.doors_fx.side(living) == k.doors_fx._side_of(k.doors_fx._by_door[living], Vector3(2, 0, 3)), 4))
		check("Raum ist auch bei mir aufgeschlossen", await until(func(): return k.house.unlocked.has("living"), 5))
		k.player.position = Vector3(0.4, 0, 7.6)
		check("Karte zeigt den Auftrag", await until(func(): return k.hud.is_mission and k.hud.recipe_title.text == "Θέλω να δω μια ταινία.", 5))
		await create_timer(1.0).timeout
		k.request("take", "tilekontrol")
		check("Schritt 1 abgehakt", await until(func(): return k.house.steps["living"].has("0"), 8))
		k.request("use", "living/tv")
		check("Fernseher an", await until(func(): return k.house.state["living"]["tv"] == 1, 8))
		k.request("use", "living/movie3")
		check("Film läuft, Auftrag fertig", await until(func(): return k.house.state["living"]["tv"] == 4 and k.house.finished["living"], 8))
		k.request("mission", ["living", 3])
		await create_timer(0.6).timeout
		check("Schüler kann keinen Auftrag wählen", k.house.mission["living"] == 0)
		check("Suchspiel kommt an", await until(func(): return not k.house.hide_game.is_empty(), 20))
		k.player.position = k.house._bear.global_position
		await create_timer(0.6).timeout
		k.request("use", str(k.house.hide_game["room"]) + "/bear")
		check("mein Fund zählt", await until(func(): return k.house.hide_game.get("found", {}).get(k.my_id, 0) == 1, 8))
		k.request("puzzle", [0, (k.house.puzzle["order"] as Array).find(0)])
		check("Puzzleteil liegt richtig", await until(func(): return k.house.puzzle["order"][0] == 0, 8))
		k.request("emote", "clap")
		await create_timer(0.5).timeout
	print("RESULT %s: %s" % [role, "OK" if failed == 0 else "%d FEHLER" % failed])
	k.net.close()
	await create_timer(0.5).timeout
	quit(failed)

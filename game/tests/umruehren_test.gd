extends SceneTree
## Umrühren (kitchen_fx/umruehren.gd) wie ein unachtsames Kind: zu früh, doppelt, weglaufen, Rezept wechseln, von vorn,
## die Mitspielerin geht mittendrin; dazu das Gerät einer Mitspielerin, das nur Ereignis und Zustand bekommt.
## Aufruf: tools/test.sh umruehren_test

const Ing := preload("res://scripts/ingredients.gd")
const TABLE := Vector3(0, 0, 1.6)

var k: Node3D
var failed := 0


func _init() -> void:
	go()


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func dish(i: int, but := "", who := 1) -> void:
	var rec: Dictionary = Ing.RECIPES[i]
	k._set_recipe(i)
	for id in rec["items"]:
		if id != but:
			k.done[id] = who
	for key in Ing.all_keys(rec):
		if key.contains(":") and not (but != "" and key.ends_with(but)):
			k.steps[key] = who
	k._refresh_bowl()
	k._refresh_steps()


func mixed(i: int) -> bool:
	return k.steps.has(str(Ing.find_step(Ing.RECIPES[i], "mix")))


## (Drehen darf sie sich: das fertige Gericht feiert, siehe feier.gd.) Nichts darf hängen bleiben: Schüssel sichtbar, keine Bühne, Kamera gerade, kein Ding in Arbeit
func tidy(label: String) -> void:
	# der Blick richtet sich weich auf (player.gd), höchstens eine halbe Sekunde lang
	var end := Time.get_ticks_msec() + 700
	while k.player.lean != Vector3.ZERO and not k.mixing.running() and Time.get_ticks_msec() < end:
		await process_frame
	var busy := 0
	for uid in k.items:
		if k.items[uid]["busy"]:
			busy += 1
	check(label + ": aufgeräumt", not k.mixing.running() and k.bowl_contents.visible and k.mixing._stage == null and busy == 0
		and k.player.lean == Vector3.ZERO and (k.world.dishes["bowl"]["node"].rotation * Vector3(1, 0, 1)).length() < 0.001)


func go() -> void:
	await process_frame
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await wait(0.3)
	k._start_playing()
	k.player.global_position = TABLE
	check("Spur für 41 Obststücke und 156 Krümel", k.mixing.Bahn.count("fruit") == 41 and k.mixing.Bahn.count("yogurt") == 156)
	k.perform(1, "take", "koutali")
	await wait(0.4)
	var uid: int = k.held_by(1)
	# zu früh
	dish(3, "banana")
	k.perform(1, "bowl", null)
	await wait(0.1)
	check("zu früh: rührt nicht", not k.mixing.running() and not k.items[uid]["busy"])
	# richtig, zweimal geklickt, alles Mögliche dazwischen
	for i in [3, 5]:
		dish(i)
		k.perform(1, "bowl", null)
		await wait(0.4)
		var t0: float = k.mixing.t
		k.perform(1, "bowl", null)
		k.perform(1, "throw", [0.0, 0.2, -1.0])
		k.perform(1, "place", [0.6, 0.8, 0.5])
		k.perform(1, "take", "milo")
		await wait(0.2)
		check("doppelt geklickt: fängt nicht von vorn an", k.mixing.t > t0)
		check("Löffel in der Schüssel", k.items[uid]["node"].global_position.distance_to(k.World.BOWL_POS) < 0.35)
		check("noch nicht fertig", not mixed(i))
		await wait(1.5)
		check("Schritt erledigt nach 2,1 s", mixed(i))
		check("Löffel wieder in der Hand", k.held_by(1) == uid and not k.items[uid]["busy"])
		await wait(0.4)
		await tidy(Ing.RECIPES[i]["key"])
		k.perform(1, "bowl", null)
		check("schon gerührt: kein zweites Mal", not k.mixing.running())
	# weglaufen
	dish(3)
	k.perform(1, "bowl", null)
	await wait(0.6)
	k.player.global_position = Vector3(2.4, 0, 2.6)
	await wait(0.2)
	check("weggelaufen: Löffel sofort wieder frei", not k.items[uid]["busy"] and k.held_by(1) == uid)
	await wait(1.6)
	check("weggelaufen: Schritt zählt trotzdem", mixed(3))
	await tidy("weggelaufen")
	k.player.global_position = TABLE
	# Rezept wechseln
	dish(5)
	k.perform(1, "bowl", null)
	await wait(0.7)
	k._set_recipe(2)
	await wait(0.1)
	await tidy("Rezept gewechselt")
	await wait(1.6)
	check("Rezept gewechselt: kein fremder Schritt abgehakt", k.steps.is_empty())
	check("Löffel noch in der Hand", k.held_by(1) == uid)
	# von vorn, an verschiedenen Stellen
	for pause in [0.05, 0.5, 1.5, 1.8]:
		dish(5)
		if not k.held_by(1):
			k.perform(1, "take", "koutali")
			await wait(0.3)
		k.perform(1, "bowl", null)
		await wait(pause)
		k.reset()
		await wait(0.1)
		await tidy("von vorn nach %.2f s" % pause)
		check("alles leer", k.items.is_empty() and k.steps.is_empty())
	await wait(2.0)
	# die andere geht
	k._peer(8)
	k.peers[8]["pos"] = Vector3(0, 0, -0.6)
	k.peers[8]["yaw"] = PI
	dish(3, "", 8)
	k.perform(8, "take", "koutali")
	await wait(0.4)
	k.perform(8, "bowl", null)
	await wait(0.7)
	k._drop_items_of(8)
	k._remove_peer(8)
	await wait(2.6)
	await tidy("Mitspielerin gegangen")
	check("ihr Löffel liegt frei herum", k.items.size() == 1 and k.items.values()[0]["holder"] == 0)
	# Gerät einer Mitspielerin: Zustand und Ereignis vom Host, der Löffel folgt der eigenen Bewegung
	k.reset()
	k._peer(9)
	k.peers[9]["pos"] = Vector3(0, 0, 1.6)
	dish(5, "", 9)
	k.perform(9, "take", "koutali")
	await wait(0.6)
	uid = k.held_by(9)
	k.items[uid]["busy"] = true
	var during: Dictionary = JSON.parse_string(JSON.stringify(k._snapshot()))
	k.items[uid]["busy"] = false
	k.steps[str(Ing.find_step(Ing.RECIPES[5], "mix"))] = 9
	var after: Dictionary = JSON.parse_string(JSON.stringify(k._snapshot()))
	k.steps.erase(str(Ing.find_step(Ing.RECIPES[5], "mix")))
	k.online_role = "client"
	k._event("mix", k.World.BOWL_POS, "9|%d" % uid)
	for i in 6:
		k._apply_snapshot(during)
		await wait(0.1)
	check("Client: rührt mit", k.items[uid].has("led") and k.items[uid]["node"].global_position.distance_to(k.World.BOWL_POS) < 0.35)
	k._apply_snapshot(after)
	await wait(1.6)
	check("Client: Schritt kommt vom Host", mixed(5) and k.held_by(9) == uid)
	await tidy("Client")
	k.online_role = ""
	print("FAILED: ", failed)
	quit(1 if failed else 0)

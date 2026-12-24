extends SceneTree
## Feier (kitchen_fx/feier.gd): der Stand gilt sofort, gefeiert wird im richtigen Moment, und wer weiterklickt, wartet auf nichts.
## Aufruf: tools/test.sh feier_test

const Ing := preload("res://scripts/ingredients.gd")
const Rooms := preload("res://scripts/rooms.gd")
const World := preload("res://scripts/world.gd")

var k: Node3D
var h: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func finish_recipe(i: int, who := 1) -> void:
	k._set_recipe(i)
	var rec: Dictionary = k.recipe()
	for id in rec["items"]:
		k.done[id] = who
	for key in Ing.all_keys(rec):
		var p: PackedStringArray = (str(key) + ":").split(":")
		k._mark(int(p[0]), who, p[1])


func finish_mission(key: String, name: String) -> int:
	var i: int = Rooms.missions(key).find_custom(func(m): return m["key"] == name)
	h.pick_mission(key, i)
	var m: Dictionary = h.current(key)
	for si in m["steps"].size():
		if m["steps"][si].get("wear", false):
			h._put(key, "wear", 2 if name == "dress" else 1, 1)
		for sk in Ing.step_keys(m, si):
			var p: PackedStringArray = (str(sk) + ":").split(":")
			h._mark(key, si, 1, p[1])
	return i


## Steht alles am Gericht wieder, wie es soll?
func at_rest() -> bool:
	var on_plate: bool = k.recipe()["dish"] == "plate"
	var want := World.BOWL_POS + Vector3(0, -0.037 if on_plate else -0.03, 0)
	return k.bowl_contents.position.distance_to(want) < 0.001 and k.world.dishes.values().all(func(d):
		return absf((d["node"] as Node3D).position.y - World.TABLE_TOP_Y) < 0.001 and (d["node"] as Node3D).scale == Vector3.ONE)


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await process_frame
	await process_frame
	h = k.house
	k._start_playing()
	h.open_all = true
	for r in Rooms.ROOMS:
		h.unlocked[r] = true
	await wait(0.5)
	var lamp: float = k.world.table_lamp.light_energy

	# --- Rezept
	finish_recipe(0)
	check("Rezept: Weiter-Knopf sofort da", k.hud.next_button.visible)
	check("Lob steht sofort fest", k.hud.celebrate_text.text == k.recipe()["done"])
	await wait(0.9)
	check("Karte ist zu sehen", k.hud.celebrating() and k.hud.celebrate_panel.modulate.a > 0.9)
	check("Gericht dreht sich, Schnipsel fliegen", k.feier._ware != null and k.feier._paper.visible)
	k._next_card(1)
	check("mitten in der Drehung weiter: neues Rezept sofort", k.recipe_i == 1 and k.steps.is_empty())
	check("Gericht steht wieder still", at_rest())
	await wait(0.4)
	check("Karte ist weg", not k.hud.celebrating() and k.hud.celebrate_panel.modulate.a < 0.05)
	check("Lampe wieder wie vorher", is_equal_approx(k.world.table_lamp.light_energy, lamp))
	await wait(7.0)
	check("Schnipsel sind weggeräumt", not k.feier._paper.visible)
	for n in [2, 1, 0]:
		finish_recipe(n)
		await wait([0.2, 0.7, 2.0][n])
		k.reset()
		check("von vorn mitten in der Feier (Rezept %d)" % n, at_rest() and k.steps.is_empty() and k.feier._dish_t < 0.0)
	await wait(0.8)
	check("danach feiert nichts mehr", not k.hud.celebrating() and is_equal_approx(k.world.table_lamp.light_energy, lamp))

	# --- Mitspielende: jubeln, und eine geht mittendrin
	k._peer(7)
	k._peer(8)
	k._set_mode(true)
	finish_recipe(4, 7)
	check("Wettkampf: Siegerin steht fest %s" % [k.winners()], k.winners() == [7] and k.hud.celebrate_sub.text.begins_with("Κερδίζει"))
	await wait(0.5)
	k._remove_peer(7)
	await wait(0.6)
	check("die anderen klatschen", k.peers[8]["scout"].emote_playing() == "clap")
	k._remove_peer(8)
	k._set_mode(false)
	await wait(5.5)

	# --- bei der Klasse kommt die Nachricht vor dem Stand an, manchmal deutlich
	k._set_recipe(3)
	k.online_role = "client"
	k._on_message(1, {"party": true})
	await wait(1.0)
	check("Klasse: ohne Stand noch keine Feier", not k.hud.celebrating())
	for id in k.recipe()["items"]:
		k.done[id] = 1
	for key in Ing.all_keys(k.recipe()):
		k.steps[key] = 1
	k._refresh_bowl()
	k._refresh_steps()
	await wait(0.4)
	check("Klasse: mit dem Stand geht es los", k.hud.celebrating() and k.feier._ware != null)
	k._on_message(1, {"room_party": ["living", 99, ""]})
	check("unsinnige Nachricht ändert nichts", k.feier._wait.is_empty())
	k.online_role = ""
	await wait(5.5)
	check("Gericht steht danach still", at_rest())

	# --- Auftrag: erst ankommen, dann feiern
	k.player.global_position = Rooms.center("living") + Vector3(0.8, 0, 0.8)
	await wait(0.4)
	k.peers.clear()
	h.pick_mission("living", 0)
	await wait(2.5)
	finish_mission("living", "games")
	check("Auftrag gilt sofort", h.finished["living"] and k.hud.next_button.visible)
	await wait(0.6)
	check("Karte wartet, solange er geht", not k.hud.celebrating() and k.feier.wish("living") == 1)
	var t := 0.0
	while not k.hud.celebrating() and t < 9.0:
		await wait(0.1)
		t += 0.1
	check("Karte kommt, wenn er sitzt (nach %.1f s)" % (t + 0.6), k.hud.celebrating() and h.npcs["living"]["motion"].posture == "sit" and t < 7.0)
	check("über ihm steht so lange nichts", h.npcs["living"]["wish"].text == "")
	await wait(4.6)
	check("danach steht der Dank über ihm", h.npcs["living"]["wish"].text == h.current("living")["done"])

	# --- weiterklicken, bevor gefeiert wurde
	h.pick_mission("living", 0)
	await wait(2.0)
	finish_mission("living", "nap")
	await wait(0.4)
	k._next_card(1)
	await wait(1.0)
	check("weitergeklickt: keine alte Karte mehr", not k.hud.celebrating() and k.feier._wait.is_empty())
	check("neuer Wunsch steht da", h.npcs["living"]["wish"].text == h.current("living")["name"])
	finish_mission("living", "nap")
	await wait(0.2)
	k.feier._wait["sub"] = "Η πόρτα για το μπάνιο είναι ανοιχτή!"
	k._next_card(1)
	await wait(0.2)
	check("die neue Tür wird trotzdem gemeldet", k.hud.feedback.text == "Η πόρτα για το μπάνιο είναι ανοιχτή!")

	# --- Doppelklick auf die Figur schneidet den Schluss nicht ab, die Karte wählt sofort weiter
	var i := finish_mission("living", "music")
	k.player.global_position = h._place_of("living", "npc") * Vector3(1, 0, 1) + Vector3(1.2, 0, 0)
	h.use(1, "living/npc")
	check("Klick auf die Figur gleich danach: noch nicht weiter, keine Meldung", h.finished["living"] and int(h.mission["living"]) == i)
	await wait(1.7)
	h.use(1, "living/npc")
	check("etwas später: nächster Auftrag", not h.finished["living"] and int(h.mission["living"]) != i)

	# --- von vorn und hinausgehen, während noch gewartet wird
	h.pick_mission("living", 0)
	await wait(2.0)
	finish_mission("living", "nap")
	await wait(0.3)
	k.reset()
	await wait(4.0)
	check("von vorn: keine Karte", not k.hud.celebrating() and k.feier._wait.is_empty())
	finish_mission("living", "nap")
	await wait(0.2)
	k.player.global_position = Vector3(0, 0, 2.2)
	await wait(0.3)
	check("hinausgegangen: das Lob kommt trotzdem", k.hud.celebrating())
	await wait(5.0)

	# --- jeder Auftrag wird gefeiert, auch ohne eigene Zeitangabe
	for key in h.rooms:
		k.player.global_position = Rooms.center(key) + Vector3(0.8, 0, 0.8)
		await wait(0.3)
		for j in Rooms.missions(key).size():
			finish_mission(key, Rooms.missions(key)[j]["key"])
			t = 0.0
			while not k.hud.celebrating() and t < 9.0:
				await wait(0.1)
				t += 0.1
			check("%s/%s: gefeiert nach %.1f s" % [key, Rooms.missions(key)[j]["key"], t], t < 8.6)
	print("RESULT: ", "OK" if failed == 0 else "%d FAIL" % failed)
	quit(1 if failed else 0)

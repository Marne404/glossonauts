extends RefCounted
## Streuen und Löffeln in der Küche: Salz, Pfeffer, Ρίγανη, Joghurt, Oliven – in Schüssel und Blech.
## PART="salad fries tzatziki pizza" (Standard: alle), CLOSE=1 nahe Kamera, PEER=1 eine andere Figur macht es,
## PART=mess: Unfug (doppelt klicken, falsches Ding, Rezept wechseln, von vorn, Mitspielerin geht mittendrin).

var f
var k
var who := 1


func act(action: String, value: Variant, note: String, seconds: float) -> void:
	f.mark(note)
	k.perform(who, action, value)
	await f.wait(seconds)


## Alles, was im Gericht schon liegen soll
func given(recipe: int, ids: Array) -> void:
	k._set_recipe(recipe)
	var rec: Dictionary = k.recipe()
	for i in rec["steps"].size():
		var step: Dictionary = rec["steps"][i]
		if step["do"] == "put":
			for id in step["items"]:
				if id in ids:
					k.steps["%d:%s" % [i, id]] = who
					k.done[id] = who
		elif step["do"] != "mix":
			for key in f.Ing.step_keys(rec, i):
				k.steps[key] = who
	k._done_count = k.done.size()
	k._refresh_bowl()
	k._refresh_steps()


func add(id: String, seconds := 2.6) -> void:
	await act("take", id, "nehmen", 0.6)
	await act("bowl", null, id, seconds)


func stand(at: Vector3, look: Vector3) -> void:
	if who == k.my_id:
		f.player(at, look)
	else:
		k.peers[who]["pos"] = at
		k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))
		var fwd := ((look - at) * Vector3(1, 0, 1)).normalized()
		var side := fwd.cross(Vector3.UP)
		f.cam(at + side * 1.3 + fwd * 1.0 + Vector3(0, 1.5, 0), at + fwd * 0.5 + Vector3(0, 0.95, 0), 46.0)
	if OS.has_environment("CLOSE"):
		f.cam(look + Vector3(-0.3, 0.42, 0.52), look + Vector3(0.02, 0.08, 0), 44.0)


func run(film) -> void:
	f = film
	k = f.k
	who = k.my_id
	f.player_view()
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	var bowl: Vector3 = f.World.BOWL_POS
	var parts := (OS.get_environment("PART") if OS.has_environment("PART") else "salad fries tzatziki pizza").split(" ")
	stand(Vector3(0, 0, 1.45), bowl)
	await f.wait(0.8)
	var first := true
	for part in parts:
		match part:
			"salad":
				given(0, ["ntomata", "angouri", "kremmydi", "feta", "ladi"])
			"fries":
				given(4, ["patata", "ladi"])
			"tzatziki":
				given(5, [])
			"pizza":
				given(2, ["zymi", "saltsa", "tyri", "salami"])
		if first:
			f.start()
			first = false
		match part:
			"salad":
				await add("elies")
				await add("alati")
				await add("rigani", 3.2)
			"fries":
				await add("alati")
				await add("piperi")
				await add("rigani", 3.0)
			"tzatziki":
				await add("giaourti", 3.0)
				k.done["angouri"] = who
				k.done["skordo"] = who
				for id in ["angouri", "skordo"]:
					k.steps["3:" + id] = who
				k._done_count = k.done.size()
				k._refresh_bowl()
				await add("alati")
				await add("piperi")
			"pizza":
				# Blech auf die Arbeitsplatte, belegt bis auf die Oliven
				k.done.clear()
				var spot := Vector3(-0.55, 0.92, -3.3)
				stand(Vector3(-0.55, 0, -2.5), spot)
				await act("take", "tapsi", "Blech", 0.5)
				await act("place", [spot.x, spot.y, spot.z], "hinstellen", 0.8)
				var tray := 0
				for uid in k.items:
					if k.items[uid]["id"] == "tapsi":
						tray = uid
				for id in ["zymi", "saltsa", "tyri", "salami"]:
					k.items[tray]["in"][id] = who
				k._restyle(k.items[tray])
				await act("take", "elies", "nehmen", 0.6)
				await act("into", tray, "Oliven auf die Pizza", 3.0)
				stand(Vector3(0, 0, 1.45), bowl)
			"mess":
				await mess()


func mess() -> void:
	given(4, ["patata", "ladi"])
	f.start()
	await act("take", "alati", "zweimal klicken", 0.5)
	await act("bowl", null, "zweimal klicken", 0.05)
	await act("bowl", null, "zweimal klicken", 0.3)
	await act("take", "alati", "sofort noch einmal Salz", 0.5)
	await act("bowl", null, "sofort noch einmal Salz", 2.0)
	await act("place", [0.5, 0.8, 0.6], "weg damit", 0.8)
	await act("take", "ladi", "zu früh / falsch", 0.5)
	await act("bowl", null, "zu früh / falsch", 0.8)
	await act("place", [0.7, 0.8, 0.5], "weg damit", 0.6)
	await act("take", "piperi", "Pfeffer und gleich Ρίγανη", 0.5)
	await act("bowl", null, "Pfeffer und gleich Ρίγανη", 0.15)
	await act("take", "rigani", "Pfeffer und gleich Ρίγανη", 0.5)
	await act("bowl", null, "Pfeffer und gleich Ρίγανη", 2.8)
	given(4, ["patata", "ladi"])
	await act("take", "alati", "Rezept wechseln", 0.5)
	await act("bowl", null, "Rezept wechseln", 0.9)
	k._set_recipe(5)
	await f.wait(2.0)
	await act("take", "giaourti", "von vorn", 0.5)
	await act("bowl", null, "von vorn", 1.0)
	k.reset()
	await f.wait(1.5)
	given(0, ["ntomata", "angouri", "kremmydi", "feta"])
	k._peer(8)
	k.peers[8]["pos"] = Vector3(-0.9, 0, 0.5)
	k.peers[8]["yaw"] = -PI / 2.0
	await f.wait(0.6)
	k.perform(8, "take", "elies")
	await f.wait(0.8)
	k.perform(8, "bowl", null)
	f.mark("Mitspielerin geht mittendrin")
	await f.wait(0.9)
	k._drop_items_of(8)
	k._remove_peer(8)
	await f.wait(2.4)
	print("FILM_REST Dinge: ", k.items.size())

extends RefCounted
## Feier und Übergänge: HUD=1 PART=salad|pizza|toast|card|next|comp|peer|rooms tools/film.sh k_feier
## salad/pizza/toast: letzter Schritt des Rezepts; card: Schritte abhaken; next: sofort weiterklicken, mitten in der Feier von vorn;
## comp: Wettkampf mit Ergebnis (die andere Figur rührt um); peer: Kamera daneben; rooms: ROOM=living/nap,living/games – Auftrag zu Ende spielen

var f
var k
const AT := Vector3(0, 0, 1.75)


## Rezept i bis kurz vor den letzten Schritt
func ready_to_finish(i: int) -> void:
	k._set_recipe(i)
	var rec: Dictionary = k.recipe()
	for si in rec["steps"].size() - 1:
		for key in f.Ing.step_keys(rec, si):
			k.steps[key] = k.my_id
		if rec["steps"][si]["do"] == "put" and rec["steps"][si]["to"] == "dish":
			for id in rec["steps"][si]["items"]:
				k.done[id] = k.my_id
	k._refresh_bowl()
	k._refresh_steps()


func finish_it(who: int) -> void:
	var last: Dictionary = k.recipe()["steps"][-1]
	if last["do"] == "mix":
		k.perform(who, "take", "koutali")
		await f.wait(0.7)
		f.mark("umruehren")
		k.perform(who, "bowl", null)
	elif last["do"] == "serve":
		k.perform(who, "take", last["tool"])
		await f.wait(0.1)
		var it: Dictionary = k.items[k.held_by(who)]
		for s in k.recipe()["steps"]:
			if s["do"] == "put" and s["to"] == last["tool"]:
				for id in s["items"]:
					it["in"][id] = who
		it["cooked"] = true
		k._restyle(it)
		await f.wait(0.7)
		f.mark("anrichten")
		k.perform(who, "bowl", null)
	else:
		k.perform(who, "take", last["items"][-1])
		for id in last["items"].slice(0, -1):
			k.steps["%d:%s" % [k.recipe()["steps"].size() - 1, id]] = who
			k.done[id] = who
		await f.wait(0.7)
		f.mark("letzte Zutat")
		k.perform(who, "bowl", null)


func run(film) -> void:
	f = film
	k = f.k
	var W = f.World
	f.player_view()
	var part := OS.get_environment("PART") if OS.has_environment("PART") else "salad"
	var keys: Array = f.Ing.RECIPES.map(func(r): return r["key"])
	f.player(AT, W.BOWL_POS + Vector3(0, 0.12, 0))
	match part:
		"card":
			k._set_recipe(0)
			k.world.set_door(k.world.doors.find_custom(func(d): return d["name"] == "η βρύση"), true, true)
			await f.wait(0.8)
			f.start()
			var rec: Dictionary = k.recipe()
			for key in f.Ing.all_keys(rec).slice(0, 11):
				f.mark(key)
				var p: PackedStringArray = (key + ":").split(":")
				k._mark(int(p[0]), 1, p[1])
				k._tell(1, "Μπράβο!", k._hint())
				await f.wait(1.1)
		"next":
			ready_to_finish(0)
			await f.wait(0.8)
			f.start()
			await finish_it(1)
			await f.wait(2.4)
			f.mark("sofort weiter")
			k._next_card(1)
			await f.wait(1.5)
			f.mark("und weiter")
			k._next_card(1)
			await f.wait(2.0)
			ready_to_finish(4)
			await finish_it(1)
			await f.wait(2.2)
			f.mark("von vorn")
			k.reset()
			await f.wait(3.0)
		"comp", "peer":
			k._peer(7)
			k.looks[7] = f.k.People.clean({}, 7)
			k.peers[7]["pos"] = Vector3(0.62, 0, -0.62)
			k.peers[7]["yaw"] = atan2(0.62, -1.12)
			if part == "comp":
				k._set_mode(true)
			else:
				f.cam(Vector3(-1.7, 1.7, 1.7), Vector3(0.25, 0.95, 0.0), 55.0)
			ready_to_finish(0)
			for key in ["2:ntomata", "2:angouri", "3:feta"]:
				k.steps[key] = 7
			k._refresh_steps()
			await f.wait(0.8)
			f.start()
			await finish_it(7)
			await f.wait(8.0)
		"rooms":
			for r in OS.get_environment("ROOM").split(","):
				var p := r.split("/")
				for i in f.Rooms.missions(p[0]).size():
					if f.Rooms.missions(p[0])[i]["key"] == p[1]:
						await f.play(p[0], i)
						await f.wait(6.0)
						f.mark("weiter")
						k._next_card(1)
						await f.wait(2.0)
		_:
			ready_to_finish(keys.find(part))
			await f.wait(0.8)
			f.start()
			await finish_it(1)
			await f.wait(9.0)

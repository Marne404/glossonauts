extends RefCounted
## Zutaten hineingeben: alle sechs Rezepte, jede feste Zutat, aus den Augen des Spielers.
## PART="salad toast pizza fruit fries tzatziki" (Auswahl), PEER=1: eine andere Figur macht es, die Kamera steht daneben.
## ORDER="tyri,salami,psomi": andere Reihenfolge. Unfug prüft tests/hineingeben_test.gd.

const PAN_AT := Vector3(-0.55, 0.92, -3.3)
var f
var k
var who := 1


func stand(at: Vector3, look: Vector3) -> void:
	if who == k.my_id:
		f.player(at, look)
		return
	k.peers[who]["pos"] = at
	k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))
	k.peers[who]["scout"].position = at
	var fwd := ((look - at) * Vector3(1, 0, 1)).normalized()
	var side := fwd.cross(Vector3.UP)
	f.cam(at - side * 0.95 + fwd * 1.0 + Vector3(0, 1.6, 0), at + fwd * 0.55 + Vector3(0, 0.9, 0), 50.0)


## Schon gewaschen und geschnitten in die Hand
func give(id: String) -> void:
	k.perform(who, "take", id)
	var uid: int = k.held_by(who)
	if not uid:
		print("FILM_ERROR nicht in der Hand: ", id)
		return
	var it: Dictionary = k.items[uid]
	it["washed"] = true
	if f.Ing.needs_cut(id):
		k._set_cut(it, true)


func vessel(id: String, at: Vector3) -> int:
	for uid in k.items.keys():
		if k.items[uid]["id"] == id:
			k._remove_item(uid)
	var uid: int = k.next_uid
	k.next_uid += 1
	k._create_item(uid, id, false)
	k.items[uid]["node"].global_position = at
	k._set_loose(k.items[uid], true)
	return uid


func put(id: String, vuid := 0, seconds := 1.5) -> void:
	give(id)
	await f.wait(0.55)
	f.mark(id)
	k.perform(who, "into" if vuid else "bowl", vuid if vuid else null)
	await f.wait(seconds)


func check(id: String, inside: Dictionary) -> void:
	if not inside.has(id):
		print("FILM_ERROR nicht angekommen: ", id, " – ", k.hud.feedback.text)


func run(film) -> void:
	f = film
	k = f.k
	who = k.my_id
	f.player_view()
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	var parts := OS.get_environment("PART").split(" ", false)
	if parts.is_empty():
		parts = PackedStringArray(["salad", "toast", "pizza", "fruit", "fries", "tzatziki"])
	var started := false
	for part in parts:
		var ri: int = f.Ing.RECIPES.find_custom(func(r): return r["key"] == part)
		var rec: Dictionary = f.Ing.RECIPES[ri]
		k._set_recipe(ri)
		var vuid := 0
		var target := "dish"
		for step in rec["steps"]:
			if step["do"] == "put" and step["to"] != "dish":
				target = step["to"]
		if target == "tigani":
			vuid = vessel("tigani", f.World.BURNERS[0])
			stand(Vector3(f.World.BURNERS[0].x, 0, -2.4), f.World.BURNERS[0])
		elif target == "tapsi":
			vuid = vessel("tapsi", PAN_AT)
			stand(Vector3(PAN_AT.x, 0, -2.4), PAN_AT)
		else:
			stand(Vector3(0, 0, 1.25), f.World.BOWL_POS)
		await f.wait(0.8)
		if not started:
			started = true
			f.start()
		var list: Array = []
		for step in rec["steps"]:
			if step["do"] == "put":
				list.append_array(step["items"])
			elif step["do"] in ["set"]:
				k.steps[str(rec["steps"].find(step))] = who
		if OS.has_environment("ORDER"):
			list = OS.get_environment("ORDER").split(",")
		for id in list:
			# was davor kommt, gilt als getan
			var si: int = f.Ing.find_step(rec, "put", id)
			if f.Ing.style(id) != "":
				if vuid and rec["steps"][si]["to"] == target:
					k.items[vuid]["in"][id] = who
					k._restyle(k.items[vuid])
				elif not vuid:
					k.done[id] = who
					k._refresh_bowl()
				k.steps["%d:%s" % [si, id]] = who
				continue
			await put(id, vuid)
			check(id, k.items[vuid]["in"] if vuid else k.done)
		await f.wait(0.5)


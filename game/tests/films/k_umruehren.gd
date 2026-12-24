extends RefCounted
## Umrühren mit dem Löffel: Obstsalat und Tzatziki, wie der Spieler es sieht.
## PART=fruit|tzatziki|all (Standard: beide)  PEER=1: eine andere Figur rührt, man steht daneben  CAM=1: nah von schräg oben
## PART=tour: alles nacheinander (je 3 s): Spieler Obst, Tzatziki; von nah Obst, Tzatziki; eine andere Figur Obst, Tzatziki
## PART=stress: zu früh, zweimal klicken, weglaufen, Rezept wechseln, alles von vorn, die andere Figur geht mittendrin

const TABLE := Vector3(0, 0, 1.55)

var f
var who := 1


func ready(recipe: int, but := "") -> void:
	var k = f.k
	var rec: Dictionary = f.Ing.RECIPES[recipe]
	k._set_recipe(recipe)
	for id in rec["items"]:
		if id != but:
			k.done[id] = who
	k.steps.clear()
	for key in f.Ing.all_keys(rec):
		if key.contains(":") and not (but != "" and key.ends_with(but)):
			k.steps[key] = who
	k._refresh_bowl()
	k._refresh_steps()


func stand(at: Vector3, look: Vector3) -> void:
	if who == f.k.my_id:
		f.player(at, look)
		return
	f.k.peers[who]["pos"] = at
	f.k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))


func spoon() -> void:
	if not f.k.held_by(who):
		f.k.perform(who, "take", "koutali")


func run(film) -> void:
	f = film
	var k = f.k
	who = k.my_id
	f.player_view()
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(1.25, 0, 1.35), f.World.BOWL_POS + Vector3(0, 0.15, 0.2))
	if OS.has_environment("CAM"):
		f.cam(f.World.BOWL_POS + Vector3(0.12, 0.5, 0.42), f.World.BOWL_POS + Vector3(0, 0.05, 0), 42.0)
	stand(TABLE, f.World.BOWL_POS)
	var part := OS.get_environment("PART")
	if part == "stress":
		await stress()
		return
	if part == "tour":
		await tour()
		return
	var list := [3, 5]
	if part == "fruit":
		list = [3]
	elif part == "tzatziki":
		list = [5]
	ready(list[0])
	spoon()
	await f.wait(1.0)
	f.start()
	for i in list:
		ready(i)
		spoon()
		f.mark("fertig zum Umruehren")
		await f.wait(0.5)
		f.mark("umruehren")
		k.perform(who, "bowl", null)
		await f.wait(4.0)


func tour() -> void:
	var k = f.k
	var bowl: Vector3 = f.World.BOWL_POS
	ready(3)
	spoon()
	await f.wait(1.0)
	f.start()
	for view in 3:
		if view == 1:
			f.cam(bowl + Vector3(-0.1, 0.42, 0.42), bowl + Vector3(0, 0.03, 0.02), 42.0)
		elif view == 2:
			k._remove_item(k.held_by(who))
			who = 7
			k._peer(7)
			stand(TABLE, bowl)
			f.player(Vector3(1.25, 0, 1.35), bowl + Vector3(0, 0.15, 0.2))
			f.player_view()
			spoon()
		for i in [3, 5]:
			ready(i)
			f.mark("%s %s" % [["Spieler", "nah", "andere Figur"][view], "Obst" if i == 3 else "Tzatziki"])
			await f.wait(0.6)
			k.perform(who, "bowl", null)
			await f.wait(2.4)


func stress() -> void:
	var k = f.k
	ready(3, "banana")
	spoon()
	await f.wait(0.8)
	f.start()
	f.mark("zu frueh")
	k.perform(who, "bowl", null)
	await f.wait(0.8)
	ready(3)
	f.mark("zweimal klicken")
	k.perform(who, "bowl", null)
	await f.wait(0.3)
	k.perform(who, "bowl", null)
	await f.wait(0.5)
	f.mark("wegwerfen, ablegen, anderes nehmen: geht nicht")
	k.perform(who, "throw", [0.0, 0.2, -1.0])
	k.perform(who, "place", [0.6, 0.8, 0.5])
	k.perform(who, "take", "milo")
	f.mark("weglaufen")
	stand(Vector3(1.6, 0, 2.6), Vector3(0, 0.8, 0.5))
	await f.wait(2.6)
	stand(TABLE, f.World.BOWL_POS)
	ready(5)
	await f.wait(0.5)
	f.mark("Rezept wechseln")
	k.perform(who, "bowl", null)
	await f.wait(0.9)
	k._set_recipe(0)
	await f.wait(2.0)
	ready(5)
	await f.wait(0.3)
	f.mark("alles von vorn")
	k.perform(who, "bowl", null)
	await f.wait(1.0)
	k.reset()
	await f.wait(1.5)
	f.mark("die andere Figur geht")
	k._peer(8)
	k.peers[8]["pos"] = Vector3(0.0, 0, -0.55)
	k.peers[8]["yaw"] = PI
	ready(3)
	k.perform(8, "take", "koutali")
	await f.wait(1.0)
	k.perform(8, "bowl", null)
	await f.wait(0.9)
	k._drop_items_of(8)
	k._remove_peer(8)
	await f.wait(2.5)
	var left := 0
	for uid in k.items:
		if k.items[uid]["busy"]:
			left += 1
	print("FILM_REST busy=", left, " Dinge=", k.items.size(), " Schritte=", k.steps.size())

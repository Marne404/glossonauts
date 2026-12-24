extends RefCounted
## Gießen: Öl in den Salat, Öl in die Pfanne, Soße auf die Pizza, Essig (kommt in keinem Rezept vor: direkt aufgerufen).
## PART=salad,pan,pizza,vinegar  PEER=1: eine andere Figur gießt, die Kamera steht daneben. VIEW=close: Kamera dicht am Gefäß.
## PART=client: wie es bei einem Schüler ankommt, wenn die Lehrkraft gießt (nur Zustand und Ereignis, alle 0,1 s).
## PART=mess: so, wie ein Kind es stört (gleich das Nächste nehmen, weglaufen, Rezept wechseln, von vorn, Figur geht weg).

var f
var who := 1


func stand(at: Vector3, look: Vector3) -> void:
	var fwd := ((look - at) * Vector3(1, 0, 1)).normalized()
	var side := fwd.cross(Vector3.UP)
	if who == f.k.my_id:
		f.player(at, look)
	else:
		f.k.peers[who]["pos"] = at
		f.k.peers[who]["yaw"] = atan2(-fwd.x, -fwd.z)
		f.k.peers[who]["scout"].position = at
		if at.x > 2.0:
			side = -side
		f.cam(at + side * 1.5 + fwd * 0.9 + Vector3(0, 1.6, 0), at + fwd * 0.6 + Vector3(0, 0.95, 0), 45.0)
	if f.view == "close":
		f.cam(look - side * 0.62 - fwd * 0.3 + Vector3(0, 0.42, 0), look + Vector3(0, 0.1, 0), 42.0)


func act(action: String, value: Variant, note: String, seconds: float) -> void:
	f.mark(note)
	f.k.perform(who, action, value)
	await f.wait(seconds)


## Alle Schritte vor `n` als erledigt eintragen
func ready(n: int) -> void:
	var k = f.k
	for i in n:
		for key in f.Ing.step_keys(k.recipe(), i):
			k.steps[key] = 1
			var p: PackedStringArray = key.split(":")
			if k.recipe()["steps"][i]["do"] == "put" and k.recipe()["steps"][i]["to"] == "dish" and p.size() == 2:
				k.done[p[1]] = 1
	k._refresh_bowl()
	k._refresh_steps()


## Pfanne oder Blech hinstellen
func vessel(id: String, at: Vector3, inside := {}) -> int:
	var k = f.k
	var uid: int = k.next_uid
	k.next_uid += 1
	k._create_item(uid, id, false)
	var it: Dictionary = k.items[uid]
	it["node"].global_position = at
	it["in"] = inside
	k._set_loose(it, true)
	k._restyle(it)
	return uid


func run(film) -> void:
	f = film
	var W = f.World
	var k = f.k
	var parts := (OS.get_environment("PART") if OS.has_environment("PART") else "salad,pan,pizza,vinegar").split(",")
	f.player_view()
	for l in k.world.find_children("*", "Label3D", true, false):
		if l != k.world.dish_label:
			l.visible = false
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	var table := [Vector3(0.1, 0, 1.75), W.BOWL_POS]
	var started := false
	for part in parts:
		k.reset()
		var look: Vector3 = W.BOWL_POS
		var item := "ladi"
		var into := 0
		match part:
			"salad", "mess", "client":
				k._set_recipe(0)
				ready(4)
				stand(table[0], table[1])
			"vinegar":
				k._set_recipe(0)
				ready(4)
				item = "ksidi"
				stand(Vector3(-1.05, 0, 1.3), table[1])
			"pan":
				k._set_recipe(4)
				ready(3)
				into = vessel("tigani", W.BURNERS[0])
				look = W.BURNERS[0]
				stand(Vector3(2.9, 0, -2.4), look)
			"pizza":
				k._set_recipe(2)
				ready(2)
				look = Vector3(-0.55, 0.92, -3.3)
				into = vessel("tapsi", look, {"zymi": 1})
				item = "saltsa"
				stand(Vector3(-0.5, 0, -2.45), look)
		await f.wait(0.5)
		if not started:
			started = true
			f.start()
		if part == "client":
			await client()
			continue
		await act("take", item, part + ": nehmen", 0.8)
		if part == "mess":
			await mess()
			continue
		f.mark(part + ": giessen")
		if part == "vinegar":
			var uid: int = k.held_by(who)
			k.items[uid]["busy"] = true
			k._pour(uid, item, look, func(): pass)
		elif into:
			k.perform(who, "into", into)
		else:
			k.perform(who, "bowl", null)
		await f.wait(2.9)


## Alles, was ein Kind mitten im Gießen anstellen kann; am Ende darf nichts übrig sein.
func mess() -> void:
	var k = f.k
	k.perform(who, "bowl", null)
	await f.wait(0.3)
	await act("bowl", null, "zweimal geklickt", 0.7)
	await act("take", "alati", "gleich das Naechste genommen", 1.8)
	left("naechstes")
	for how in ["weglaufen", "Rezept gewechselt", "von vorn", "Pfanne weggetragen", "Figur weg"]:
		k.reset()
		var pan: bool = how == "Pfanne weggetragen"
		k._set_recipe(4 if pan else 0)
		ready(3 if pan else 4)
		var into := vessel("tigani", f.World.BURNERS[0]) if pan else 0
		if how == "Figur weg":
			who = 9
			k._peer(9)
			f.player(Vector3(-1.6, 0, 1.6), f.World.BOWL_POS)
		if pan:
			stand(Vector3(2.9, 0, -2.4), f.World.BURNERS[0])
		elif how != "Figur weg":
			stand(Vector3(0.1, 0, 1.75), f.World.BOWL_POS)
		else:
			k.peers[9]["pos"] = Vector3(0.1, 0, 1.75)
		await act("take", "ladi", how, 0.6)
		k.perform(who, "into" if pan else "bowl", into if pan else null)
		await f.wait(1.0)
		match how:
			"weglaufen":
				f.player(Vector3(-2.6, 0, 3.2), Vector3(0, 0.8, 0.5))
			"Rezept gewechselt":
				k._set_recipe(2)
			"von vorn":
				k.reset()
			"Pfanne weggetragen":
				k.perform(who, "pick", into)
			"Figur weg":
				k._drop_items_of(9)
				k._remove_peer(9)
		await f.wait(2.4)
		left(how)
	who = k.my_id


func left(how: String) -> void:
	var fx: Array = f.k.get_children().filter(func(n): return n.get_script() == f.k.Giessen)
	var bottles: Array = f.k.items.values().filter(func(it): return it.get("to_bowl", false))
	if not fx.is_empty() or not bottles.is_empty():
		print("FILM_ERROR nach „%s“ übrig: %d Effekte, %d Flaschen" % [how, fx.size(), bottles.size()])


func client() -> void:
	var k = f.k
	k._peer(1)
	k.peers[1]["pos"] = Vector3(0.1, 0, 1.75)
	var snap: Dictionary = k._snapshot()
	k.online_role = "client"
	k.my_id = 2
	snap["p"] = [[1, 0.1, 0, 1.75, 0.08]]
	f.cam(Vector3(1.5, 1.6, 0.9), Vector3(0.1, 0.95, 1.1), 45.0)
	f.mark("bei einem Schueler")
	var uid := 900
	var held := [uid, "ladi", false, 1, false, 0, 0, 0, 0, 0, 0, 0]
	snap["i"] = [held]
	for i in 32:
		if i == 8:
			k._on_message(1, {"ev": ["giessen", 0.0, 0.8, 0.5, "1|%d" % uid]})
			# ab hier meldet der Host eine Flasche in Arbeit (Ort absichtlich falsch: er darf hier nicht stören)
			snap["i"] = [[uid, "ladi", false, 0, true, 0.5, 2.0, 0.5, 0, 0, 0, 0]]
		if i == 26:
			snap["done"] = snap["done"] + [["ladi", 1]]
		if i == 31:
			snap["i"] = []
		if i % 2 == 0 or i > 24:
			k._on_message(1, {"s": snap.duplicate(true)})
		await f.wait(0.1)
	await f.wait(0.6)
	left("client")
	if k.items.has(uid):
		print("FILM_ERROR Flasche ist beim Schüler noch da")
	k.online_role = ""
	k.my_id = 1

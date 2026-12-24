extends SceneTree
## Hineingeben (kitchen_fx/hineingeben.gd): alles kommt an, nichts bleibt liegen – auch wenn man doppelt klickt, das Rezept
## wechselt, von vorn anfängt, die Pfanne wegnimmt oder jemand geht. Host und Mitspieler laufen hier nebeneinander,
## eine Attrappe statt des Netzes reicht die Nachrichten weiter.
## Aufruf: tools/test.sh hineingeben_test

const Ing := preload("res://scripts/ingredients.gd")
const World := preload("res://scripts/world.gd")


class Wire extends Node:
	var other: Node3D
	var me := 1
	func online() -> bool:
		return true
	func send(data: Dictionary, _to := 0) -> void:
		other._on_message(me, JSON.parse_string(JSON.stringify(data)))
	func close() -> void:
		pass


var a: Node3D   # Host
var b: Node3D   # Mitspieler (Nummer 2)
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func give(who: int, id: String) -> int:
	a.perform(who, "take", id)
	var uid: int = a.held_by(who)
	if uid:
		a.items[uid]["washed"] = true
		if Ing.needs_cut(id):
			a._set_cut(a.items[uid], true)
	return uid


func vessel(id: String, at: Vector3) -> int:
	var uid: int = a.next_uid
	a.next_uid += 1
	a._create_item(uid, id, false)
	a.items[uid]["node"].global_position = at
	a._set_loose(a.items[uid], true)
	return uid


## Nichts fällt mehr, kein loses Stück hängt noch irgendwo
func calm(k: Node3D) -> bool:
	return k.put_fx.flights.is_empty() and k.pantry.get_children().all(func(c): return not c.has_meta("put_root")) \
		and k.items.values().all(func(it): return not it.get("put", false) and it["node"].get_children().all(func(c): return not c.has_meta("put_root")))


func start(recipe: String, tool := "") -> int:
	a.reset()
	a._set_recipe(Ing.RECIPES.find_custom(func(r): return r["key"] == recipe))
	var uid := 0
	if tool != "":
		uid = vessel(tool, World.BURNERS[0])
		for i in a.recipe()["steps"].size():
			if a.recipe()["steps"][i]["do"] == "set" and tool == "tigani":
				a.steps[str(i)] = 1
	await wait(0.35)
	return uid


func done_before(id: String) -> void:
	for i in Ing.find_step(a.recipe(), "put", id):
		for key in Ing.step_keys(a.recipe(), i):
			a.steps[key] = 1


func _init() -> void:
	a = load("res://scenes/kitchen.tscn").instantiate()
	b = load("res://scenes/kitchen.tscn").instantiate()
	for k in [a, b]:
		k.no_save = true
		root.add_child(k)
	await process_frame
	var wa := Wire.new()
	var wb := Wire.new()
	wa.other = b
	wb.other = a
	wb.me = 2
	for k in [a, b]:
		k.add_child(wa if k == a else wb)
		k.net = wa if k == a else wb
		k._start_playing()
	b.my_id = 2
	a.online_role = "host"
	b.online_role = "client"
	a._peer(2)
	a.player.position = Vector3(0, 0, 1.6)
	b.player.position = Vector3(0.6, 0, 1.5)
	await wait(0.4)

	# --- jede feste Zutat jedes Rezepts, abwechselnd vom Host und vom Mitspieler
	var who := 1
	for rec in Ing.RECIPES:
		var tool := ""
		for step in rec["steps"]:
			if step["do"] == "put" and step["to"] != "dish":
				tool = step["to"]
		var v := await start(rec["key"], tool)
		for step in rec["steps"]:
			if step["do"] != "put":
				continue
			for id in step["items"]:
				if Ing.style(id) != "":
					continue
				done_before(id)
				var uid := give(who, id)
				await wait(0.25)
				var t0 := Time.get_ticks_msec()
				a.perform(who, "bowl" if step["to"] == "dish" else "into", null if step["to"] == "dish" else v)
				var inside := func(k): return k.done if step["to"] == "dish" else k.items[v]["in"]
				while not inside.call(a).has(id) and Time.get_ticks_msec() - t0 < 2500:
					await process_frame
				var took := Time.get_ticks_msec() - t0
				check("%s: %s kommt an (%d ms)" % [rec["key"], id, took], inside.call(a).has(id) and took < 700)
				check("%s: Hand ist frei" % id, a.held_by(who) == 0)
				await wait(1.35)
				check("%s: Ding ist weg, nichts fällt mehr" % id, not a.items.has(uid) and calm(a))
				check("%s: auch beim Mitspieler" % id, inside.call(b).has(id) and not b.items.has(uid) and calm(b))
				who = 3 - who

	# --- zu schnell und durcheinander
	await start("salad")
	done_before("ntomata")
	give(1, "ntomata")
	a.perform(1, "bowl", null)
	a.perform(1, "bowl", null)
	await wait(0.1)
	a.perform(1, "bowl", null)
	give(1, "ntomata")
	a.perform(1, "bowl", null)
	check("dieselbe noch einmal: haben wir schon", a.hud.feedback.text == "Αυτό το έχουμε ήδη!" and a.held_by(1) != 0)
	a._remove_item(a.held_by(1))
	give(1, "angouri")
	a.perform(1, "bowl", null)
	give(2, "kremmydi")
	a.perform(2, "bowl", null)
	check("drei fallen zugleich", a.put_fx.flights.size() == 3)
	await wait(0.4)
	check("solange zeigt das Gericht sie noch nicht", a.put_fx.shown(null, a.done).size() < a.done.size() or a.done.is_empty())
	await wait(1.5)
	check("alle drei sind drin", a.done.keys() == ["ntomata", "angouri", "kremmydi"] and b.done.keys() == a.done.keys() and calm(a) and calm(b))

	# --- mittendrin abbrechen
	for when: float in [0.05, 0.3, 0.45, 0.62, 0.9]:
		for how in ["Rezept", "von vorn", "geht", "Stück weg"]:
			await start("salad")
			done_before("ntomata")
			var uid := give(2, "ntomata")
			await wait(0.1)
			a.perform(2, "bowl", null)
			await wait(when)
			match how:
				"Rezept":
					a._set_recipe(5)
				"von vorn":
					a.reset()
				"geht":
					a._on_peer_left(2)
				"Stück weg":
					if a.items.has(uid):
						a._remove_item(uid)
			await wait(1.5)
			var ok: bool = calm(a) and not a.items.has(uid)
			if how != "geht":
				# (nach dem Gehen bekommt der Mitspieler nichts mehr geschickt)
				ok = ok and calm(b) and not b.items.has(uid) and a.done.keys() == b.done.keys()
			if how in ["Rezept", "von vorn"]:
				ok = ok and a.done.is_empty()
			elif how == "geht":
				ok = ok and a.done.has("ntomata")
			check("%s nach %.2f s: aufgeräumt" % [how, when], ok)
			a._peer(2)

	# --- Toast in jeder Reihenfolge, zu zweit fast gleichzeitig, und die Pfanne wird dabei weggenommen
	for order in [["psomi", "salami", "tyri"], ["tyri", "salami", "psomi"], ["salami", "psomi", "tyri"], ["psomi", "tyri", "salami"]]:
		for gap: float in [0.12, 1.2]:
			var v := await start("toast", "tigani")
			done_before("psomi")
			for id in order:
				give(who, id)
				a.perform(who, "into", v)
				who = 3 - who
				await wait(gap)
			await wait(1.9)
			check("Toast %s alle %.2f s" % [order, gap], a.items[v]["in"].keys() == order and b.items[v]["in"].keys() == order and calm(a) and calm(b))
			var h: float = a.items[v]["visual"].get_node("inside").position.y
			check("liegt richtig (%.3f)" % h, is_equal_approx(h, 0.013) and a.items[v]["visual"].rotation == Vector3.ZERO)
	for when: float in [0.1, 0.4, 0.6]:
		var v := await start("toast", "tigani")
		done_before("psomi")
		give(1, "psomi")
		a.perform(1, "into", v)
		await wait(when)
		a.perform(2, "pick", v)
		await wait(1.6)
		check("Pfanne nach %.1f s weggenommen: Brot ist trotzdem drin" % when, a.items[v]["in"].has("psomi") and calm(a) and calm(b) and a.held_by(2) == v)
		a.perform(2, "throw", [0.0, -0.5, -1.0])
		await wait(0.6)

	print("FEHLER: %d" % failed)
	quit(1 if failed else 0)

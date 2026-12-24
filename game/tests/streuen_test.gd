extends SceneTree
## Streuen und Schütten (kitchen_fx/streuen.gd) ohne Bildschirm: beim Host und bei einem Mitspieler (zwei Küchen im selben
## Baum, die Nachrichten gehen als JSON hinüber), samt Abbrüchen. tools/test.sh streuen_test

const Ing := preload("res://scripts/ingredients.gd")
const Sprinkle := preload("res://scripts/kitchen_fx/streuen.gd")

class Wire extends Node:
	var other: Node3D
	func online() -> bool: return true
	func send(data: Dictionary, _to := 0) -> void:
		if other != null:
			other._on_message(1, JSON.parse_string(JSON.stringify(data)))
	func close() -> void: pass

var host: Node3D
var guest: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func effects(k: Node3D) -> Array:
	return k.get_children().filter(func(c): return c.get_script() == Sprinkle and not c.is_queued_for_deletion())


func clean(what: String) -> void:
	await wait(0.5)
	for k in [host, guest]:
		var who := "Host" if k == host else "Gast"
		check("%s, %s: nichts bleibt liegen" % [what, who], effects(k).is_empty() and k.items.is_empty() and Sprinkle._covering.is_empty())
		check("%s, %s: Schild wieder da" % [what, who], k.world.dish_label.modulate.a == 1.0)


## Alles bis auf `ids` ist schon im Gericht
func given(recipe: int, ids: Array) -> void:
	host.reset()
	host._set_recipe(recipe)
	var rec: Dictionary = host.recipe()
	for i in rec["steps"].size():
		for key in Ing.step_keys(rec, i):
			var id: String = key.get_slice(":", 1) if ":" in key else ""
			if rec["steps"][i]["do"] == "mix" or (rec["steps"][i]["do"] == "put" and id in ids):
				continue
			host.steps[key] = 1
			if rec["steps"][i]["do"] == "put":
				host.done[id] = 1
	host._refresh_bowl()
	await wait(0.3)


func _init() -> void:
	go()


func go() -> void:
	await process_frame
	for i in 2:
		var k: Node3D = load("res://scenes/kitchen.tscn").instantiate()
		k.no_save = true
		root.add_child(k)
		k._start_playing()
		if i == 0:
			host = k
		else:
			guest = k
	var a := Wire.new()
	a.other = guest
	host.add_child(a)
	host.net = a
	host.online_role = "host"
	var b := Wire.new()
	guest.add_child(b)
	guest.net = b
	guest.online_role = "client"
	guest.my_id = 2
	host._peer(2)
	await wait(0.4)

	for c in [[0, "elies"], [0, "alati"], [0, "rigani"], [4, "alati"], [4, "piperi"], [4, "rigani"], [5, "giaourti"], [5, "piperi"]]:
		var id: String = c[1]
		var what := "%s in %s" % [id, Ing.RECIPES[c[0]]["key"]]
		await given(c[0], [id])
		var who := 2 if id in ["giaourti", "rigani"] else 1
		host.perform(who, "take", id)
		await wait(0.5)
		host.perform(who, "bowl", null)
		check(what + ": Hand gleich wieder frei", host.held_by(who) == 0 and guest.held_by(who) == 0)
		check(what + ": bei beiden zu sehen", effects(host).size() == 1 and effects(guest).size() == 1)
		await wait(0.8)
		for k in [host, guest]:
			var fx: Array = effects(k)
			if fx.size() == 1:
				var node: Node3D = fx[0].node
				check(what + ": gekippt", node.global_basis.y.y < -0.05)
				check(what + ": etwas fällt", fx[0].cream != null or (fx[0].mm != null and fx[0].left > 0))
		check(what + ": noch nicht drin", not host.done.has(id))
		await wait(1.05)
		check(what + ": drin (beide)", host.done.has(id) and guest.done.has(id))
		await wait(0.6)
		await clean(what)

	# Oliven auf die Pizza, das Blech wird mittendrin weggenommen
	await given(2, ["elies"])
	host.player.global_position = Vector3(-0.55, 0, -2.4)
	host.perform(1, "take", "tapsi")
	await wait(0.3)
	host.perform(1, "place", [-0.55, 0.92, -3.3])
	await wait(0.8)
	var tray: int = host.items.keys()[0]
	for id in ["zymi", "saltsa", "tyri", "salami"]:
		host.items[tray]["in"][id] = 1
	host.perform(1, "take", "elies")
	await wait(0.3)
	host.perform(1, "into", tray)
	await wait(0.7)
	check("Pizza: Oliven fallen aufs Blech", effects(guest).size() == 1 and effects(guest)[0].vuid == tray and effects(guest)[0].mm != null)
	host.perform(2, "pick", tray)
	await wait(1.4)
	check("Pizza: Oliven drauf, obwohl jemand das Blech nimmt", host.items[tray]["in"].has("elies") and guest.items[tray]["in"].has("elies"))
	await wait(0.6)
	host._remove_item(tray)
	await wait(0.2)
	await clean("Pizza")

	# Abbrüche: zu jedem Zeitpunkt von vorn, anderes Rezept, Mitspieler geht
	for id in ["elies", "giaourti", "rigani", "alati"]:
		for t in [0.0, 0.25, 0.7, 1.2, 1.6, 2.0]:
			await given(5 if id == "giaourti" else 0, [id])
			host.perform(1, "take", id)
			await wait(0.15)
			host.perform(1, "bowl", null)
			await wait(t)
			host.reset()
			await wait(0.15)
			check("%s, von vorn nach %.2f" % [id, t], effects(host).is_empty() and effects(guest).is_empty())
	await clean("von vorn")
	for t in [0.1, 0.9, 1.4]:
		await given(0, ["elies"])
		host.perform(1, "take", "elies")
		await wait(0.3)
		host.perform(1, "bowl", null)
		await wait(t)
		host._set_recipe(3)
		await wait(2.7 - t)
		check("anderes Rezept nach %.1f: keine Oliven im Obstsalat" % t, not host.done.has("elies"))
		await clean("anderes Rezept")
	host._peer(3)
	await given(5, ["giaourti"])
	host.perform(3, "take", "giaourti")
	await wait(0.3)
	host.perform(3, "bowl", null)
	await wait(0.8)
	host._drop_items_of(3)
	host._remove_peer(3)
	await wait(2.0)
	check("Mitspieler geht: Joghurt kommt an", host.done.has("giaourti"))
	await clean("Mitspieler geht")
	# weglaufen und gleich etwas Neues nehmen
	await given(4, ["alati", "piperi"])
	host.perform(1, "take", "alati")
	await wait(0.3)
	host.perform(1, "bowl", null)
	host.perform(1, "bowl", null)
	await wait(0.1)
	host.perform(1, "take", "piperi")
	host.player.global_position = Vector3(3.0, 0, 3.0)
	await wait(0.1)
	check("Neues in der Hand: der Streuer macht allein weiter", host.held_by(1) != 0 and effects(host).size() == 1 and not effects(host)[0].hand)
	host.perform(1, "bowl", null)
	await wait(0.8)
	check("zwei Streuer gleichzeitig", effects(host).size() == 2 and effects(guest).size() == 2)
	await wait(1.9)
	check("beides drin", host.done.has("alati") and host.done.has("piperi"))
	await clean("zwei Streuer")
	print("ENDE, Fehler: ", failed)
	quit(1 if failed else 0)

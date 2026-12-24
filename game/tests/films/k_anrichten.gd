extends RefCounted
## Anrichten: Toast aus der Pfanne auf den Teller, Pommes in die Schüssel, Pizza vom Blech auf den Teller.
## PART=toast,fries,pizza (Standard: alle drei)  PEER=1: eine andere Figur macht es  VIEW=close|side: Kamera daneben
## PART=quatsch: wie ein unachtsames Kind (doppelt klicken, zu früh, weglaufen, Rezept wechseln, von vorn, Mitspielerin geht)

## CLIENT=1: gefilmt wird, was eine Mitspielerin sieht (die Lehrkraft richtet an; CLIENT=2: sie selbst), mit 80 ms Verzögerung

const Ing := preload("res://scripts/ingredients.gd")
const TABLE := Vector3(0, 0, 1.75)

var f
var who := 1
## Hier wird gespielt (ohne CLIENT dasselbe wie f.k)
var host: Node3D


## Verbindung ohne Netz: die Nachricht kommt nach 80 ms bei der anderen Küche an
class Wire extends "res://scripts/net.gd":
	var other: Node3D
	var me := 1

	func online() -> bool:
		return true

	func send(data: Dictionary, _to := 0) -> void:
		var text := JSON.stringify(data)
		get_tree().create_timer(0.08).timeout.connect(func(): other._on_message(me, JSON.parse_string(text)))


func connect_two() -> void:
	var box := SubViewport.new()
	box.own_world_3d = true
	box.size = Vector2i(8, 8)
	f.root.add_child(box)
	host = load("res://scenes/kitchen.tscn").instantiate()
	host.no_save = true
	box.add_child(host)
	await f.wait(0.4)
	host._start_playing()
	for pair in [[host, f.k, 1, "host"], [f.k, host, 2, "client"]]:
		var w := Wire.new()
		w.other = pair[1]
		w.me = pair[2]
		pair[0].add_child(w)
		pair[0].net = w
		pair[0].my_id = pair[2]
		pair[0].online_role = pair[3]
	f.k.net.send({"hello": true, "v": f.k.VERSION, "look": {}})
	await f.wait(0.5)


func stand(at: Vector3, look: Vector3) -> void:
	if host != f.k and who == 1:
		host.player.global_position = at
		host.player.rotation.y = atan2(-(look.x - at.x), -(look.z - at.z))
		f.cam(at + Vector3(1.35, 1.55, -0.75), at + Vector3(0, 0.95, -0.55), 50.0)
		f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
		return
	if who == f.k.my_id:
		f.player(at, look)
	else:
		f.k.peers[who]["pos"] = at
		f.k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))
	match f.view:
		"close":
			f.cam(look + Vector3(0.62, 0.5, 0.55), look + Vector3(0.0, 0.05, 0), 45.0)
		"side":
			f.cam(look + Vector3(1.3, 0.35, 0.35), look + Vector3(0, 0.12, 0.35), 45.0)
		_:
			if who != f.k.my_id:
				f.cam(at + Vector3(1.35, 1.55, -0.75), at + Vector3(0, 0.95, -0.55), 50.0)
			else:
				f.player_view()


## Alles bis zum Anrichten ist getan, das fertige Gericht liegt im Gefäß in der Hand.
func ready(recipe: int, tool: String, cooked := true) -> int:
	var k = host
	k._clear_items()
	k._set_recipe(recipe)
	var rec: Dictionary = k.recipe()
	var si := Ing.find_step(rec, "serve")
	for i in si:
		for key in Ing.step_keys(rec, i):
			k.steps[key] = who
	k._refresh_steps()
	k.perform(who, "take", tool)
	var uid: int = k.held_by(who)
	var it: Dictionary = k.items[uid]
	for step in rec["steps"]:
		if step["do"] == "put" and step["to"] == tool:
			for id in step["items"]:
				it["in"][id] = who
	it["cooked"] = cooked
	it["cook"] = 1.0 if cooked else 0.5
	k._restyle(it)
	return uid


func run(film) -> void:
	f = film
	var W = f.World
	var k = f.k
	host = k
	if OS.has_environment("CLIENT"):
		await connect_two()
		k = host
		who = int(OS.get_environment("CLIENT"))
	who = k.my_id if not OS.has_environment("CLIENT") else who
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	stand(TABLE, W.BOWL_POS)
	var list := OS.get_environment("PART").split(",") if OS.has_environment("PART") else PackedStringArray(["toast", "fries", "pizza"])
	var started := false
	for part in list:
		if part == "quatsch":
			if not started:
				f.start()
			started = true
			await silly()
			continue
		ready({"toast": 1, "fries": 4, "pizza": 2}[part], "tapsi" if part == "pizza" else "tigani")
		if OS.has_environment("MASS"):
			measure(k.items[k.held_by(who)]["node"])
			measure(k.world.dishes[k.recipe()["dish"]]["node"])
		await f.wait(1.0)
		if not started:
			f.start()
		started = true
		f.mark(part)
		await f.wait(0.3)
		k.perform(who, "bowl", null)
		await f.wait(float(OS.get_environment("AFTER")) if OS.has_environment("AFTER") else 4.0)
		var si := Ing.find_step(k.recipe(), "serve")
		if not k.steps.has(str(si)):
			print("FILM_ERROR nicht angerichtet: ", part)
		if part == "fries" and not OS.has_environment("AFTER"):
			f.mark("weglegen, salzen")
			k.perform(who, "place", [0.62, 0.8, 0.75])
			await f.wait(0.7)
			k.perform(who, "take", "alati")
			await f.wait(0.7)
			k.perform(who, "bowl", null)
			await f.wait(3.0)


## Maße nachsehen (für KINDS in anrichten.gd)
func measure(node: Node3D) -> void:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = node.global_transform.affine_inverse() * m.global_transform
		var rings := {}
		for v in m.mesh.get_faces() if m.mesh else PackedVector3Array():
			var p: Vector3 = xf * v
			if p.z < 0.02:
				var key := snappedf(p.y, 0.004)
				var r := Vector2(p.x, p.z).length()
				var old: Vector2 = rings.get(key, Vector2(9, 0))
				rings[key] = Vector2(minf(old.x, r), maxf(old.y, r))
		var keys := rings.keys()
		keys.sort()
		print("FILM_MASS ", m.name, " ", keys.map(func(q): return "%.3f: %.3f-%.3f" % [q, rings[q].x, rings[q].y]))


func silly() -> void:
	var k = host
	f.mark("zu frueh")
	ready(1, "tigani", false)
	await f.wait(0.8)
	k.perform(who, "bowl", null)
	await f.wait(0.8)
	for t in [0.2, 0.6, 0.9, 1.2]:
		f.mark("Rezeptwechsel nach %.1f" % t)
		ready(4, "tigani")
		await f.wait(0.8)
		k.perform(who, "bowl", null)
		k.perform(who, "bowl", null)
		await f.wait(t)
		k._set_recipe(2)
		await f.wait(1.6)
		f.mark("von vorn nach %.1f" % t)
		ready(2, "tapsi")
		await f.wait(0.8)
		k.perform(who, "bowl", null)
		await f.wait(t)
		k.reset()
		await f.wait(1.0)
	f.mark("weglaufen, doppelt, ablegen")
	ready(1, "tigani")
	await f.wait(0.8)
	k.perform(who, "bowl", null)
	await f.wait(0.2)
	stand(Vector3(0.9, 0, 2.9), f.World.BOWL_POS)
	k.perform(who, "bowl", null)
	k.perform(who, "place", [0.6, 0.8, 0.8])
	k.perform(who, "throw", [0.0, 0.2, -1.0])
	await f.wait(2.4)
	k.perform(who, "throw", [0.0, 0.2, -1.0])
	await f.wait(1.2)
	if who != k.my_id:
		stand(TABLE, f.World.BOWL_POS)
		for t in [0.3, 0.9]:
			f.mark("Mitspielerin geht nach %.1f" % t)
			ready(4, "tigani")
			await f.wait(0.8)
			k.perform(who, "bowl", null)
			await f.wait(t)
			k._drop_items_of(who)
			k._remove_peer(who)
			await f.wait(2.0)
			k._peer(who)
			stand(TABLE, f.World.BOWL_POS)

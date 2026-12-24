extends RefCounted
## Schneiden auf dem Brett: jede Zutat, wie die Spielerin es sieht.
## ONLY=angouri,psomi nur diese · PEER=1 eine andere Figur schneidet · CAM=close nah von der Seite · AT=0.4,-2.5 anderer Standort
## CLIENT=2: gefilmt wird das Gerät einer Mitspielerin, die selbst schneidet (CLIENT=1: die Lehrkraft schneidet), 80 ms verzögert
## TWO=1 zwei schneiden zugleich
## MESS=1 wie ein ungeduldiges Kind: doppelt klicken, weggehen, werfen, Rezept wechseln, von vorn, Mitspielerin geht

const ALL := ["angouri", "ntomata", "kremmydi", "psomi", "tyri", "salami", "milo", "karpouzi", "banana", "portokali", "patata", "skordo", "piperia"]

var f
var who := 1
## Hier wird geschnitten (ohne CLIENT dasselbe wie f.k)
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
	if who == f.k.my_id:
		f.player(at, look)
		return
	if host != f.k:
		host.player.global_position = at
		host.player.rotation.y = atan2(-(look.x - at.x), -(look.z - at.z))
		f.cam(Vector3(1.0, 1.55, -3.45), Vector3(0.05, 1.02, -3.0), 52.0)
		return
	f.k.peers[who]["pos"] = at
	f.k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))
	f.cam(Vector3(1.0, 1.55, -3.45), Vector3(0.05, 1.02, -3.0), 52.0)


func give(id: String) -> void:
	var old: int = host.held_by(who)
	if old:
		host._remove_item(old)
	host.perform(who, "take", id)
	await f.wait(0.6)
	var uid: int = host.held_by(who)
	if uid == 0:
		print("FILM_ERROR nicht in der Hand: ", id)
	else:
		host.items[uid]["washed"] = true


func run(film) -> void:
	f = film
	var k = f.k
	host = k
	if OS.has_environment("CLIENT"):
		await connect_two()
		k = host
		k._set_recipe(0)
	who = int(OS.get_environment("CLIENT")) if OS.has_environment("CLIENT") else k.my_id
	f.player_view()
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	k._set_recipe(0)
	var at := Vector3(0.12, 0, -2.6)
	if OS.has_environment("AT"):
		var p := OS.get_environment("AT").split(",")
		at = Vector3(float(p[0]), 0, float(p[1]))
	stand(at, f.World.BOARD_POS + Vector3(0, 0.05, 0))
	if OS.get_environment("CAM") == "close":
		f.cam(Vector3(0.75, 1.3, -2.75), Vector3(0.12, 0.98, -3.3), 36.0)
	await f.wait(0.6)
	if OS.has_environment("MESS"):
		await mess()
		return
	var list: Array = ALL
	if OS.has_environment("ONLY"):
		list = Array(OS.get_environment("ONLY").split(","))
	await give(list[0])
	f.start()
	for id in list:
		if id != list[0]:
			await give(id)
		f.mark(id)
		k.perform(who, "cut", null)
		if OS.has_environment("TWO"):
			k._peer(8)
			k.peers[8]["pos"] = Vector3(0.75, 0, -2.6)
			k.peers[8]["yaw"] = 0.5
			k.perform(8, "take", "piperia")
			k.items[k.held_by(8)]["washed"] = true
			await f.wait(0.3)
			k.perform(8, "cut", null)
		await f.wait(2.2)
		var uid: int = k.held_by(who)
		if uid == 0 or not k.items[uid]["cut"] or k.items[uid]["busy"]:
			print("FILM_ERROR nicht geschnitten: ", id)


func mess() -> void:
	var k = f.k
	await give("angouri")
	f.start()
	f.mark("doppelt geklickt")
	k.perform(who, "cut", null)
	await f.wait(0.15)
	k.perform(who, "cut", null)
	k.perform(who, "bowl", null)
	k.perform(who, "throw", [0.0, 0.2, -1.0])
	await f.wait(2.0)
	f.mark("mittendrin weggehen")
	await give("psomi")
	k.perform(who, "cut", null)
	await f.wait(0.5)
	stand(Vector3(0.8, 0, -0.6), Vector3(0, 1, 1))
	await f.wait(1.8)
	stand(Vector3(0.12, 0, -2.6), f.World.BOARD_POS)
	f.mark("gleich noch eins")
	await give("ntomata")
	k.perform(who, "cut", null)
	await f.wait(1.4)
	k._remove_item(k.held_by(who))
	k.perform(who, "take", "kremmydi")
	await f.wait(0.05)
	k.items[k.held_by(who)]["washed"] = true
	k.perform(who, "cut", null)
	await f.wait(2.0)
	f.mark("Rezept gewechselt")
	await give("banana")
	k.perform(who, "cut", null)
	await f.wait(0.7)
	k._set_recipe(3)
	await f.wait(1.5)
	f.mark("von vorn")
	await give("salami")
	k.perform(who, "cut", null)
	await f.wait(0.7)
	k.reset()
	await f.wait(1.5)
	if who != k.my_id:
		f.mark("Mitspielerin geht")
		await give("angouri")
		k.perform(who, "cut", null)
		await f.wait(0.6)
		k._drop_items_of(who)
		k._remove_peer(who)
		await f.wait(2.0)
	f.mark("Ende")
	await f.wait(0.5)

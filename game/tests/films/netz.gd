extends "res://tests/films/k_schneiden.gd"
## Was ein Schüler sieht: gefilmt wird sein Gerät, die Lehrkraft spielt daneben über eine gedachte Leitung (LAG=200 ms je Richtung).
##   WHO=2 er tut es selbst (sonst WHO=1 die Lehrkraft) PART=waschen,schneiden,giessen,streuen,obst,ruehren,herd,ofen,geben,ball,zaehne tools/film.sh netz

const Cook := preload("res://tests/cook.gd")

class Slow extends "res://scripts/net.gd":
	var other: Node3D
	var me := 1
	var lag := 0.2

	func online() -> bool:
		return true

	func send(data: Dictionary, _to := 0) -> void:
		var text := JSON.stringify(data)
		get_tree().create_timer(lag).timeout.connect(func(): other._on_message(me, JSON.parse_string(text)))


func both(at: Vector3, look: Vector3, off := Vector3(1.25, 0, 0.0)) -> void:
	var mine := at if who == 2 else at + off
	f.player(mine, look)
	if who == 1:
		host.player.global_position = at
		host.player.rotation.y = atan2(-(look.x - at.x), -(look.z - at.z))
	else:
		host.player.global_position = at + Vector3(-1.6, 0, 1.2)
	await f.wait(0.7)


func todo(action: String, value: Variant = null, seconds := 0.7) -> void:
	(f.k if who == 2 else host).request(action, value)
	await f.wait(seconds)


func take(id: String) -> void:
	var uid: int = host.held_by(who)
	if uid:
		host._remove_item(uid)
	await todo("take", id, 0.9)


func done_before(i: int) -> void:
	for j in i:
		for key in f.Ing.step_keys(host.recipe(), j):
			host.steps[key] = 1
		if host.recipe()["steps"][j]["do"] == "put" and host.recipe()["steps"][j]["to"] == "dish":
			for id in host.recipe()["steps"][j]["items"]:
				host.done[id] = 1
	host._refresh_bowl()


func ready_item(washed: bool, cut: bool) -> void:
	var it: Dictionary = host.items[host.held_by(who)]
	it["washed"] = washed
	if cut:
		host._set_cut(it, true)
	await f.wait(0.5)


func run(film) -> void:
	f = film
	var k = f.k
	await connect_two()
	for pair in [[host, k], [k, host]]:
		var w := Slow.new()
		w.other = pair[1]
		w.me = pair[0].my_id
		w.lag = float(OS.get_environment("LAG")) / 1000.0 if OS.has_environment("LAG") else 0.2
		pair[0].add_child(w)
		pair[0].net = w
	for key in host.house.rooms:
		host.house.unlocked[key] = true
	host.house_changed("")
	who = int(OS.get_environment("WHO")) if OS.has_environment("WHO") else 1
	f.player_view()
	var bowl: Vector3 = f.World.BOWL_POS
	var table := Vector3(0, 0, 1.5)
	await f.wait(0.6)
	f.start()
	for part in OS.get_environment("PART").split(",", false):
		f.mark(part)
		match part:
			"waschen":
				host.request("recipe", 0)
				host.world.set_door(Cook.door(host, "η βρύση"), true)
				await both(Vector3(1.1, 0, -2.7), f.World.SPOUT_POS)
				await take("ntomata")
				await todo("wash", null, 2.8)
			"schneiden":
				host.request("recipe", 0)
				await both(Vector3(0.12, 0, -2.6), f.World.BOARD_POS)
				await take("angouri")
				await ready_item(true, false)
				await todo("cut", null, 3.4)
			"giessen", "streuen":
				host.request("recipe", 0)
				done_before(4)
				await both(table, bowl, Vector3(1.2, 0, -0.95))
				await take("ladi" if part == "giessen" else "rigani")
				await todo("bowl", null, 3.2)
			"obst":
				host.request("recipe", 3)
				await both(table, bowl, Vector3(1.2, 0, -0.95))
				await take("milo")
				await ready_item(true, true)
				await todo("bowl", null, 1.6)
			"ruehren":
				host.request("recipe", 5)
				done_before(5)
				await both(table, bowl, Vector3(1.2, 0, -0.95))
				await take("koutali")
				await todo("bowl", null, 3.2)
			"herd":
				host.request("recipe", 1)
				var spot: Vector3 = f.World.BURNERS[0]
				await both(Vector3(spot.x, 0, -2.5), spot, Vector3(-1.2, 0, 0.0))
				await take("tigani")
				done_before(1)
				await todo("place", [spot.x, spot.y, spot.z], 1.3)
				for id in ["psomi", "tyri", "salami"]:
					await take(id)
					await ready_item(false, true)
					await todo("into", Cook.find(host, "tigani"), 1.5)
				await todo("door", host.world.switches["hob"], 7.2)
				await todo("pick", Cook.find(host, "tigani"), 1.0)
				await both(table, bowl, Vector3(1.2, 0, -0.95))
				await todo("bowl", null, 3.6)
			"ofen":
				host.request("recipe", 2)
				await both(Vector3(3.0, 0, -2.0), Vector3(3.32, 0.4, -3.3), Vector3(-1.3, 0, -0.2))
				await take("tapsi")
				done_before(4)
				var tray: Dictionary = host.items[Cook.find(host, "tapsi")]
				tray["in"] = {"zymi": 1, "saltsa": 1, "tyri": 1, "salami": 1, "elies": 1}
				host._restyle(tray)
				await todo("door", host.world.oven_flap, 1.2)
				await todo("place", [f.World.OVEN_SPOT.x, f.World.OVEN_SPOT.y, f.World.OVEN_SPOT.z], 1.4)
				await todo("door", host.world.oven_flap, 1.0)
				await todo("door", host.world.switches["oven"], 9.0)
				await todo("door", host.world.oven_flap, 1.2)
				await todo("pick", Cook.find(host, "tapsi"), 1.2)
				await both(table, bowl, Vector3(1.2, 0, -0.95))
				await todo("bowl", null, 3.4)
			"geben":
				host.reset()
				f.player(Vector3(0.7, 0, 2.6), Vector3(-0.9, 1.1, 2.6))
				host.player.global_position = Vector3(-0.9, 0, 2.6)
				host.player.rotation.y = -PI / 2.0
				await f.wait(0.8)
				await take("angouri")
				await todo("player", 3 - who, 3.0)
				await todo("player", 3 - who, 0.4)
				for i in 14:
					await todo("pull", null, 0.12)
				await f.wait(2.2)
			"ball":
				host.reset()
				host.house.pick_mission("garden", 2)
				f.player(Vector3(1.6, 0, 20.5), f.Rooms.center("garden") + Vector3(0.6, 0.9, -1.3))
				host.player.global_position = Vector3(-0.2, 0, 20.3)
				host.player.rotation.y = 0.0
				await f.wait(0.8)
				await take("bala")
				await todo("throw", [0.05, 0.25, -1.0], 5.0)
			"zaehne":
				host.house.pick_mission("bathroom", 1)
				f.player(Vector3(8.6, 0, 7.6), Vector3(7.5, 1.1, 6.3))
				host.player.global_position = Vector3(6.4, 0, 7.4)
				host.player.rotation.y = -0.8
				await f.wait(1.2)
				await take("odontovourtsa")
				await todo("take", "odontokrema", 1.2)
				await todo("use", "bathroom/npc", 7.0)
	await f.wait(0.6)

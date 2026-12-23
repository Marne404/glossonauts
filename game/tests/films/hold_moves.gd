extends RefCounted
## Nehmen, Ablegen, Unterbrechen, Werfen, Türen – mit den Augen des Spielers. PART=take_put|throw|shards|doors|big|walk (Standard: take_put)

var f

func go(at: Vector3, look: Vector3) -> void:
	f.player(at, look)


func from_source(id: String, dist := 1.0) -> void:
	var p: Vector3 = f.k.sources[id].global_position
	var side := Vector3(0, 0, dist)
	if absf(p.x) > 2.9:
		side = Vector3(-signf(p.x) * dist, 0, 0)
	go(Vector3(p.x + side.x, 0, p.z + side.z), p)


## wie ein Klick: Hand sofort los, dann der Wunsch
func click(action: String, value: Variant, at: Vector3) -> void:
	f.k.player.reach(at)
	f.req(action, value)


func take(id: String) -> void:
	f.mark("take " + id)
	click("take", id, f.k.sources[id].global_position)


func place(at: Vector3) -> void:
	f.mark("place")
	click("place", [at.x, at.y, at.z], at)


func run(film) -> void:
	f = film
	f.player_view()
	await call(OS.get_environment("PART") if OS.has_environment("PART") else "take_put")


func take_put() -> void:
	from_source("ntomata")
	await f.wait(0.5)
	f.start()
	await f.wait(0.2)
	take("ntomata")
	await f.wait(1.0)
	go(Vector3(-0.5, 0, -2.45), Vector3(-0.5, 0.9, -3.3))
	await f.wait(0.3)
	place(Vector3(-0.5, 0.9, -3.3))
	await f.wait(1.0)
	var uid := 0
	for u in f.k.items:
		uid = u
	f.mark("pick")
	click("pick", uid, f.k.items[uid]["node"].global_position)
	await f.wait(0.9)
	# schnell hin und her: ablegen, sofort wieder nehmen
	place(Vector3(-0.4, 0.9, -3.3))
	await f.wait(0.45)
	f.mark("pick schnell")
	click("pick", uid, f.k.items[uid]["node"].global_position)
	await f.wait(0.25)
	place(Vector3(-0.6, 0.9, -3.3))
	await f.wait(1.0)
	from_source("ladi")
	await f.wait(0.2)
	take("ladi")
	await f.wait(0.9)
	place(f.k.sources["ladi"].global_position + Vector3(-0.35, 0, 0.1))
	await f.wait(1.0)


func throw() -> void:
	go(Vector3(-1.5, 0, 2.4), Vector3(-1.9, 0.0, 0.6))
	await f.wait(0.4)
	await f.hold("piato")
	await f.wait(0.7)
	f.start()
	await f.wait(0.2)
	for id in ["piato", "milo", "karpouzi"]:
		await f.hold(id)
		await f.wait(0.7)
		f.mark("throw " + id)
		var aim: Vector3 = -f.k.player.camera.global_basis.z
		f.req("throw", [aim.x, aim.y, aim.z])
		await f.wait(1.5)


func door(i: int, note: String) -> void:
	f.mark(note)
	f.k.holding.open_door(f.k.my_id, i)
	f.req("door", i)
	await f.wait(0.9)


func doors() -> void:
	var world = f.k.world
	f.start()
	for i in world.doors.size():
		var d: Dictionary = world.doors[i]
		var spot: Array = f.k.holding._handle(d, f.k.player.global_position)
		var p: Vector3 = spot[0].global_transform * spot[1]
		if d["name"] == "η πόρτα":
			continue
		if OS.has_environment("ONE") and i != int(OS.get_environment("ONE")):
			continue
		go(Vector3(p.x + 0.25, 0, p.z + 0.95), p)
		await f.wait(0.25)
		await door(i, "%d %s %s" % [i, d["type"], d["name"]])
		if i in [0, 2]:
			await f.hold("milo")
			await f.wait(0.5)
			await door(i, "mit Apfel zu")
			await f.hold("")


func big() -> void:
	f.start()
	for id in ["maxilari", "kouverta", "kalathi", "potistiri", "bala", "tigani", "tapsi"]:
		var room := str(f.Ing.ITEMS[id].get("room", "kitchen"))
		var p: Vector3 = f.k.sources[id].global_position
		var c: Vector3 = f.Rooms.center(room) if room != "kitchen" else Vector3(0, 0, 0)
		var dir := Vector3(c.x - p.x, 0, c.z - p.z).normalized()
		go(Vector3(p.x, 0, p.z) + dir * 1.1, p)
		await f.wait(0.3)
		take(id)
		await f.wait(0.8)
		var to := Vector3(p.x, 0.0, p.z) + dir * 1.9 + dir.cross(Vector3.UP) * 0.4
		go(Vector3(p.x, 0, p.z) + dir * 1.1 + dir * 1.6, to)
		await f.wait(0.2)
		place(to)
		await f.wait(0.8)


func walk() -> void:
	go(Vector3(-1.5, 0, 3.0), Vector3(-1.5, 1.2, -3))
	f.start()
	for id in ["ntomata", "ladi", "maxilari"]:
		await f.hold(id)
		go(Vector3(-1.5, 0, 3.0), Vector3(-1.5, 1.2, -3))
		await f.wait(0.6)
		f.mark("gehen " + id)
		f.k.player.set_meta("film_walk", true)
		for n in 40:
			f.k.player.velocity = -f.k.player.global_basis.z * 2.4
			await f.physics_frame
		f.mark("drehen " + id)
		for n in 20:
			f.k.player.rotate_y(0.07)
			await f.process_frame
		await f.wait(0.6)


func shards() -> void:
	go(Vector3(-1.5, 0, 2.4), Vector3(-1.6, 0.0, 1.0))
	await f.hold("piato")
	await f.wait(0.7)
	f.start()
	var aim: Vector3 = -f.k.player.camera.global_basis.z
	f.req("throw", [aim.x, aim.y, aim.z])
	await f.wait(1.6)

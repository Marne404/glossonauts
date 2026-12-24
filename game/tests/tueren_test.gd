extends SceneTree
## Türen: schieben niemanden, stecken in niemandem, warten, gehen zur freien Seite auf, Schlösser, Umkehren mittendrin.
##   tools/test.sh tueren_test

var k: Node3D
var fx: Node
var fails := 0
var _shape := CapsuleShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func named(word: String, nth := 0) -> int:
	for i in k.world.doors.size():
		if k.world.doors[i]["name"] == word:
			nth -= 1
			if nth < 0:
				return i
	return -1


func put(at: Vector3) -> void:
	k.player.global_position = at
	k.player.velocity = Vector3.ZERO


## Steckt ein Blatt in einer Figur an dieser Stelle?
func inside(at: Vector3) -> bool:
	_shape.radius = 0.27
	_shape.height = 1.7
	_query.shape = _shape
	_query.collision_mask = 8
	_query.transform = Transform3D(Basis(), at + Vector3(0, 0.95, 0))
	for h in k.get_world_3d().direct_space_state.intersect_shape(_query, 8):
		if h.collider.get_parent().get_script() == null and fx.leaves.any(func(l): return l.bodies.has(h.collider)):
			return true
	return false


## Klicken und zusehen: [schnellste Bewegung der eigenen Figur m/s, steckte ein Blatt in ihr?, Weg]
func watch(i: int, seconds: float, click := true) -> Array:
	if click:
		k.holding.open_door(k.my_id, i)
		k.request("door", i)
	var fast := 0.0
	var hit := false
	var from: Vector3 = k.player.global_position
	var last := from
	for n in int(seconds * 60.0):
		await physics_frame
		var now: Vector3 = k.player.global_position
		fast = maxf(fast, Vector2(now.x - last.x, now.z - last.z).length() * 60.0)
		last = now
		hit = hit or inside(now)
	return [fast, hit, Vector2(last.x - from.x, last.z - from.z).length()]


func x(i: int) -> float:
	return fx._by_door[i].x


func _init() -> void:
	await process_frame
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await wait(0.5)
	k._start_playing()
	fx = k.doors_fx
	for job in [["το ψυγείο", 0, Vector3(-2.5, 0, -2.2)], ["το ψυγείο", 1, Vector3(-2.4, 0, -2.0)], ["το συρτάρι", 1, Vector3(0.0, 0, -2.7)],
			["το συρτάρι", 3, Vector3(2.5, 0, -2.7)], ["το ντουλάπι", 0, Vector3(-1.1, 0, -2.6)], ["το ντουλάπι", 1, Vector3(0.1, 0, -2.6)],
			["το ντουλάπι", 4, Vector3(-0.2, 0, -2.75)]]:
		var i := named(job[0], job[1])
		put(job[2])
		await wait(0.15)
		var a: Array = await watch(i, 1.6)
		check("%s %d auf, dicht davor: ganz offen (%.2f), nicht geschoben (%.1f m/s, %.2f m), nichts steckt (%s)" % [job[0], job[1], x(i), a[0], a[2], a[1]],
			absf(x(i) - 1.0) < 0.03 and a[0] < 2.0 and not a[1])
		a = await watch(i, 1.8)
		check("%s %d zu: ganz zu (%.2f), %.1f m/s, steckt %s" % [job[0], job[1], x(i), a[0], a[1]], absf(x(i)) < 0.01 and a[0] < 2.0 and not a[1])
	await rooms()
	await others()
	await locks()
	await hurry()
	print("%d Fehler" % fails)
	quit(1 if fails else 0)


func rooms() -> void:
	for key in k.house.room_door:
		k.house.unlocked[key] = true
	k.house.open_all = true
	await wait(0.2)
	var spots := {"living": [Vector3(2.0, 0, 4.25), Vector3(0, 0, 1)], "garden": [Vector3(2.0, 0, 12.75), Vector3(0, 0, 1)],
		"bedroom": [Vector3(-4.25, 0, 10.5), Vector3(-1, 0, 0)], "bathroom": [Vector3(4.25, 0, 6.5), Vector3(1, 0, 0)]}
	for key in spots:
		var i: int = k.house.room_door[key]
		for s in [-1.0, 1.0]:
			put(spots[key][0] + spots[key][1] * s * 1.0)
			await wait(0.2)
			var free: bool = not fx._furniture(fx._by_door[i], float(fx._side_of(fx._by_door[i], k.player.global_position)))
			var a: Array = await watch(i, 1.6)
			check("%s von %s auf (drüben frei: %s): offen %.2f, %.1f m/s, %.2f m, steckt %s" % [key, "vorn" if s < 0 else "drinnen", free, x(i), a[0], a[2], a[1]],
				absf(x(i) - 1.0) < 0.03 and a[0] < 2.0 and not a[1] and (not free or a[2] < 0.05))
			a = await watch(i, 2.2)
			check("%s wieder zu: %.2f, %.1f m/s, steckt %s" % [key, x(i), a[0], a[1]], absf(x(i)) < 0.01 and a[0] < 2.0 and not a[1])


func others() -> void:
	var i: int = k.house.room_door["living"]
	put(Vector3(-1.0, 0, 2.0))
	k._peer(7)
	k.peers[7]["pos"] = Vector3(-1.0, 0, 1.0)
	await wait(0.6)
	k.perform(7, "door", i)
	await wait(1.5)
	k.peers[7]["pos"] = Vector3(2.0, 0, 4.25)
	await wait(1.0)
	k.request("door", i)
	await wait(1.4)
	check("Tür wartet auf die Figur im Rahmen (%.2f), Zustand schon zu" % x(i), x(i) > 0.1 and not k.world.doors[i]["is_open"])
	check("Wohnzimmer bleibt sichtbar, solange sie offen steht", k.house._visible.has("living"))
	k.peers[7]["pos"] = Vector3(0.0, 0, 3.0)
	await wait(1.8)
	check("Figur weg: Tür geht zu (%.2f)" % x(i), x(i) < 0.01)
	# jemand bleibt einfach vor dem Kühlschrank stehen
	var f := named("το ψυγείο", 0)
	k.peers[7]["pos"] = Vector3(-2.5, 0, -2.2)
	await wait(1.0)
	k.request("door", f)
	await wait(2.0)
	check("Kühlschrank wartet auf die Figur davor (%.2f)" % x(f), x(f) < 0.8)
	await wait(5.0)
	check("aber nicht ewig (%.2f)" % x(f), x(f) > 0.95)
	k._remove_peer(7)
	k.request("door", f)
	await wait(0.2)
	check("Figur geht mitten in der Bewegung: kein Fehler", true)
	await wait(1.4)


func locks() -> void:
	k.house.open_all = false
	k.house.unlocked = {"kitchen": true}
	var i: int = k.house.room_door["living"]
	put(Vector3(2.0, 0, 2.9))
	k.player.rotation.y = PI
	await wait(0.3)
	check("Schloss hängt", fx.locks["living"]["node"].is_visible_in_tree())
	await watch(i, 0.8)
	check("verschlossen: bleibt zu, nur gerüttelt", not k.world.doors[i]["is_open"] and x(i) == 0.0)
	k.house.recipe_finished()
	await wait(4.5)
	check("aufgeschlossen: Schloss weg (%s), Spalt offen (%.2f)" % [fx.locks["living"]["state"], x(i)], fx.locks["living"]["state"] == "wink" and x(i) > 0.05)
	check("Zustand bleibt zu", not k.world.doors[i]["is_open"])
	await watch(i, 1.5)
	check("erstes Mal auf (%.2f), winkt nicht mehr" % x(i), absf(x(i) - 1.0) < 0.03 and fx.locks["living"]["state"] == "gone")
	await watch(i, 1.8)
	# mitten im Aufschließen von vorn und wieder verschlossen (eine Klasse verlassen)
	k.house.unlocked["bedroom"] = true
	fx._drop_lock(fx.locks["bedroom"])
	await wait(0.4)
	k.house.unlocked.erase("bedroom")
	await wait(0.3)
	check("wieder verschlossen: Schloss hängt wieder an der Tür", fx.locks["bedroom"]["state"] == "shut"
		and fx.locks["bedroom"]["node"].get_parent() == k.world.doors[k.house.room_door["bedroom"]]["nodes"][0]["node"])


func hurry() -> void:
	# sofort nach dem Öffnen dagegenlaufen: die Schublade hält stand
	var d := named("το συρτάρι", 1)
	put(Vector3(0.0, 0, -1.5))
	await watch(d, 0.45)
	for n in 60:
		k.player.velocity = Vector3(0, 0, -2.4)
		await physics_frame
	check("Schublade lässt sich nicht zuschieben (z=%.2f, %.2f)" % [k.player.global_position.z, x(d)], k.player.global_position.z > -2.4 and x(d) > 0.9)
	await watch(d, 1.4)
	put(Vector3(0.0, 0, -1.9))
	for i in [named("το συρτάρι", 1), named("το ντουλάπι", 1), named("το ψυγείο", 0), k.house.room_door["living"]]:
		for n in 5:
			k.request("door", i)
			await wait(0.09)
		await wait(1.6)
		check("%s fünfmal schnell: am Ende offen (%.2f)" % [k.world.doors[i]["name"], x(i)], absf(x(i) - 1.0) < 0.03 and k.world.doors[i]["is_open"])
	k.request("door", named("το ντουλάπι", 1))
	await wait(0.15)
	k.reset()
	await wait(2.0)
	check("von vorn mittendrin: alles zu", fx.leaves.all(func(l): return l.x < 0.2 and not l.open))
	for l in fx.leaves:
		if l.busy:
			print("FAIL  noch in Bewegung: %s %d x=%.3f v=%.3f goal=%.2f t=%.2f wob=%.4f/%.3f stuck=%.2f" % [l.kind, l.i, l.x, l.v, l.goal, l.t, l.wob, l.wob_v, l.stuck])
	check("nichts bewegt sich mehr", fx.leaves.all(func(l): return not l.busy))

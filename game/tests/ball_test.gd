extends "res://tests/house_test.gd"
## Wirft den Ball aus allen Ecken in alle Richtungen (auch über den Zaun, aufs Beet, in andere Räume) und prüft: Er bleibt dort
## liegen, wo man ihn wieder nehmen kann, springt unterwegs nicht, und liegt beim nächsten Auftrag wieder an seinem Platz.
## Aufruf: tools/test.sh ball_test

const Ball := preload("res://scripts/ball.gd")


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await process_frame
	await process_frame
	h = k.house
	k._start_playing()
	h.open_all = true
	for r in Rooms.ROOMS:
		h.unlocked[r] = true
	await physics_frame
	await physics_frame
	h.pick_mission("garden", 2)
	k.player.global_position = Rooms.center("garden")
	await wait(0.3)
	many()
	await real()
	await careless()
	await class_view()
	print("RESULT: ", "OK" if failed == 0 else "%d FAIL" % failed)
	quit(1 if failed else 0)


## Nur die Rechnung, dafür sehr oft
func many() -> void:
	var space: PhysicsDirectSpaceState3D = k.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var n := {"alle": 0, "Zaun": 0, "gefangen": 0}
	var bad := {}
	var longest := 0.0
	var size := 0
	for key in Rooms.ROOMS:
		var half: Vector2 = (Rooms.ROOMS[key]["rect"] as Rect2).size * 0.5 - Vector2(0.4, 0.4)
		for i in 700 if key == "garden" else 150:
			var at := Rooms.center(key) + Vector3(rng.randf_range(-half.x, half.x), 0, rng.randf_range(-half.y, half.y))
			var q := PhysicsShapeQueryParameters3D.new()
			var body := CapsuleShape3D.new()
			body.radius = 0.28
			body.height = 1.5
			q.shape = body
			q.transform = Transform3D(Basis(), at + Vector3(0, 0.8, 0))
			q.collision_mask = World.L_SOLID | World.L_PLAYER | World.L_SURFACE
			if not space.intersect_shape(q, 1).is_empty():
				continue
			var yaw := rng.randf() * TAU
			var pitch := rng.randf_range(-1.2, 1.4)
			var aim := Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch))
			var hand := at + Vector3(0, 1.2, 0) + Vector3(cos(yaw + 0.4), 0, sin(yaw + 0.4)) * 0.5
			var b := Ball.new()
			b.plan(space, at + Vector3(0, 1.2, 0), hand, aim, 0.13, [] as Array[RID], h.catchers("bala"))
			n["alle"] += 1
			var text := b.pack(7)
			size = maxi(size, text.length())
			var c := Ball.new()
			if c.unpack(text) != 7 or c.segs.size() != b.segs.size():
				_note(bad, "verschickt", at, aim)
				continue
			longest = maxf(longest, c.dur)
			if c.dur > 12.0:
				_note(bad, "dauert lange, Teile %s" % [c.segs.map(func(s): return [int(s[3]), snappedf(s[2], 0.01)])], at, aim)
			if c.grab >= 0:
				n["gefangen"] += 1
			if c.segs.any(func(s): return int(s[3]) == Ball.STILL and s[2] > 0.1):
				n["Zaun"] += 1
			for j in range(1, c.segs.size()):
				if Ball._at(c.segs[j - 1], c.segs[j - 1][2]).distance_to(c.segs[j][0]) > 0.06:
					_note(bad, "springt", at, aim)
					break
			var end := c.rest()
			if not (Rooms.ROOMS[Rooms.room_at(end)]["rect"] as Rect2).grow(0.3).has_point(Vector2(end.x, end.z)):
				_note(bad, "draußen", at, aim)
			# nichts steckt darin, und darunter ist etwas
			var sq := PhysicsShapeQueryParameters3D.new()
			var small := SphereShape3D.new()
			small.radius = 0.09
			sq.shape = small
			sq.transform = Transform3D(Basis(), end)
			sq.collision_mask = Ball.MASK
			var hits := space.intersect_shape(sq, 1)
			if not hits.is_empty():
				_note(bad, "steckt in %s bei %s, Teile %s" % [(hits[0]["collider"] as Node3D).position, end - Rooms.center(key), c.segs.map(func(s): return [int(s[3]), snappedf(s[2], 0.01)])], at, aim)
			var ray := PhysicsRayQueryParameters3D.create(end, end - Vector3(0, 0.2, 0), World.RAY_REST)
			var under := space.intersect_ray(ray)
			if under.is_empty() or absf(end.y - 0.13 - under["position"].y) > 0.03:
				_note(bad, "schwebt %.2f" % end.y, at, aim)
	var list := "%s längster Flug %.1f s, längste Nachricht %d Zeichen" % [n, longest, size]
	for what in bad:
		list += " | %s: %d× z. B. %s" % [what, bad[what].size(), bad[what][0]]
	check("Würfe: keiner geht verloren, keiner dauert ewig – " + list, bad.is_empty() and longest < 12.0)
	check("Würfe über den Zaun und zum Fangen kamen vor", n["Zaun"] > 5 and n["gefangen"] > 5)


func _note(bad: Dictionary, what: String, at: Vector3, aim: Vector3) -> void:
	if not bad.has(what):
		bad[what] = []
	bad[what].append([Rooms.room_at(at), at - Rooms.center(Rooms.room_at(at)), aim])


func ball() -> Dictionary:
	for it in k.items.values():
		if it["id"] == "bala":
			return it
	return {}


## Wirklich werfen: aus der Hand, liegen lassen, wieder nehmen
func real() -> void:
	var c := Rooms.center("garden")
	for a in [[Vector3(2, 0, 0), Vector3(-1, 0.1, -1), "auf Sofia"], [Vector3(6.8, 0, 0), Vector3(1, 0.4, 0), "über den Zaun"],
			[Vector3(0, 0, -4.4), Vector3(0, 0.2, -1), "an die Hauswand"], [Vector3(-3.0, 0, 1.6), Vector3(-0.6, 0.3, 1), "aufs Beet"],
			[Vector3(5.2, 0, -1.5), Vector3(0.1, 0.1, -1), "auf den Hund"], [Vector3(6, 0, -4), Vector3(0, 0.6, -1), "über die Hecke"]]:
		k.player.global_position = c + a[0]
		await wait(0.2)
		if held() != "bala":
			if ball().is_empty():
				k.request("take", "bala")
			else:
				k.request("pick", k.items.find_key(ball()))
		await wait(0.4)
		check("Ball %s: in der Hand" % a[2], held() == "bala")
		k.request("throw", [a[1].x, a[1].y, a[1].z])
		await wait(0.2)
		check("Ball %s: fliegt" % a[2], ball().has("fly"))
		var t := 0.0
		while (ball().has("fly") or ball()["busy"] or not h.fx_hides.is_empty()) and t < 25.0:
			await wait(0.1)
			t += 0.1
		var it := ball()
		var p: Vector3 = it["node"].global_position - c
		check("Ball %s: liegt frei, sichtbar, anklickbar (%s nach %.1f s)" % [a[2], p, t], not it["busy"] and it["node"].visible and it["node"].collision_layer == 2
			and absf(p.x) < 8.0 and absf(p.z) < 5.6 and p.y > -0.02 and (it["visual"] as Node3D).transform.is_equal_approx(Transform3D()))
	h.pick_mission("garden", 0)
	await wait(0.3)
	check("Nächster Auftrag: Ball wieder an seinem Platz", ball().is_empty() and k.source_looks["bala"].visible and h.fx_hides.is_empty())


## Wie ein ungeduldiges Kind: mitten im Flug nehmen, zweimal werfen, weglaufen, Auftrag wechseln, Ball mit ins Haus nehmen
func careless() -> void:
	var c := Rooms.center("garden")
	h.pick_mission("garden", 2)
	k.player.global_position = c + Vector3(-0.2, 0, -3.3)
	await wait(0.3)
	k.request("take", "bala")
	await wait(0.3)
	k.request("throw", [-0.3, 0.2, 1.0])
	k.request("throw", [-0.3, 0.2, 1.0])
	k.request("pick", k.items.find_key(ball()))
	check("Ungeduld: gleich nach dem Wurf noch nicht zu nehmen", held() == "" and ball().has("fly"))
	await wait(1.5)
	k.request("pick", k.items.find_key(ball()))
	await wait(0.3)
	check("Ungeduld: nach dem ersten Hüpfer gefangen", held() == "bala" and not ball().has("fly") and h.fx["garden"].mode == "wait" and h.fx_hides.is_empty())
	# auf Sofia, und während sie ihn hat, geht man weg und kommt wieder
	var to: Vector3 = h.npcs["garden"]["node"].global_position - k.player.global_position
	k.request("throw", [to.x, 0.0, to.z])
	var t := 0.0
	while h.fx["garden"].prop == null and t < 6.0:
		await wait(0.05)
		t += 0.05
	check("Ungeduld: Sofia hat den Ball (nach %.1f s)" % t, h.fx["garden"].prop != null and not ball()["node"].visible)
	k.player.global_position = Vector3.ZERO
	await wait(1.0)
	k.player.global_position = c + Vector3(-0.2, 0, -3.3)
	await wait(6.0)
	check("Ungeduld: kommt trotzdem zurück", h.fx["garden"].prop == null and ball()["node"].visible and h.fx_hides.is_empty())
	# Auftrag wechseln, während sie ihn hält
	k.request("pick", k.items.find_key(ball()))
	await wait(0.3)
	to = h.npcs["garden"]["node"].global_position - k.player.global_position
	k.request("throw", [to.x, 0.0, to.z])
	await wait(1.2)
	h.pick_mission("garden", 0)
	await wait(0.4)
	check("Ungeduld: anderer Auftrag mitten im Spiel räumt auf", ball().is_empty() and h.fx_hides.is_empty() and k.source_looks["bala"].visible
		and h.npcs["garden"]["motion"].poses == h.POSES["garden"] and h.npcs["garden"]["scout"].hop == 0.0)
	# ohne diesen Auftrag, und in der Küche
	k.request("take", "bala")
	await wait(0.3)
	k.player.global_position = Vector3(0, 0, 2.2)
	await wait(0.2)
	k.request("throw", [0.0, 0.1, -1.0])
	await wait(6.0)
	var p: Vector3 = ball()["node"].global_position
	check("Ball in der Küche: liegt dort (%s)" % p, Rooms.room_at(p) == "kitchen" and not ball()["busy"] and ball()["node"].collision_layer == 2)
	h.pick_mission("garden", 2)
	await wait(0.3)
	check("Ball aus der Küche: beim nächsten Auftrag wieder im Garten", ball().is_empty())


## Ein zweites Gerät, das nur den Stand der Lehrkraft bekommt: sieht denselben Flug, Ball endet am selben Ort
func class_view() -> void:
	var k2: Node3D = load("res://scenes/kitchen.tscn").instantiate()
	k2.no_save = true
	root.add_child(k2)
	await wait(0.3)
	k2._start_playing()
	k2.online_role = "client"
	k2.my_id = 2
	var c := Rooms.center("garden")
	k.player.global_position = c + Vector3(-0.2, 0, -3.3)
	k2.player.global_position = c + Vector3(3.0, 0, 3.0)
	for aim in [Vector3(-0.5, 0.2, 1.0), Vector3.ZERO]:
		if held() == "":
			if ball().is_empty():
				k.request("take", "bala")
			else:
				k.request("pick", k.items.find_key(ball()))
		var there := []
		var sent: Object = null
		var far := 0.0
		var played := false
		for i in 260:
			if i == 8:
				var a: Vector3 = aim if aim != Vector3.ZERO else h.npcs["garden"]["node"].global_position - k.player.global_position
				k.request("throw", [a.x, a.y, a.z])
			if not ball().is_empty() and ball().has("fly") and ball()["fly"] != sent:
				sent = ball()["fly"]
				k2._event("throw", sent.hand, "1|" + sent.pack(k.items.find_key(ball())))
			if i % 2 == 0:
				k2._apply_snapshot(JSON.parse_string(JSON.stringify(k._snapshot())))
				k2.house.apply_block(JSON.parse_string(JSON.stringify(h.block())))
			await wait(0.05)
			there = k2.items.values().filter(func(it): return it["id"] == "bala")
			# beim Ausholen ist er in der eigenen Hand woanders als in der Hand der Figur, die die anderen sehen
			if there.size() == 1 and ball().has("fly") and there[0].has("fly") and minf(ball()["fly"].t, there[0]["fly"].t) > 0.25:
				far = maxf(far, (there[0]["node"] as Node3D).global_position.distance_to(ball()["node"].global_position))
			played = played or k2.house.fx["garden"].prop != null
		check("Klasse: derselbe Flug (höchstens %.2f m auseinander)" % far, sent != null and far < 0.35)
		check("Klasse: Sofia spielt auch dort damit", played)
		check("Klasse: liegt am selben Ort, sichtbar", there.size() == 1 and there[0]["node"].visible and not there[0].has("fly") and k2.house.fx_hides.is_empty()
			and there[0]["node"].global_position.distance_to(ball()["node"].global_position) < 0.03)
	k2.queue_free()

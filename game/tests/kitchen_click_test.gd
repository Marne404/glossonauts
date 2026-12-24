extends SceneTree
## Prüft, ob das Fadenkreuz Türen, Zutaten, Brett und Schüssel wirklich trifft – und ob man in den anderen Räumen
## an jedes Ding herankommt, mit Fadenkreuz und ohne Maus (Pfeiltasten, X).
## Aufruf: godot --headless --path . -s res://tests/kitchen_click_test.gd

var kitchen: Node3D
var failed := 0


func aim(from: Vector3, target: Vector3) -> Dictionary:
	var player = kitchen.player
	player.position = from
	var d := target - (from + Vector3(0, 1.6, 0))
	player.rotation.y = atan2(-d.x, -d.z)
	player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	player.camera.rotation.x = player.pitch
	await physics_frame
	await physics_frame
	return player.look_hit()


func check(label: String, hit: Dictionary, key: String, value: Variant) -> void:
	var ok: bool = not hit.is_empty() and str(hit.collider.get_meta(key, "")) == str(value)
	print(("PASS  " if ok else "FAIL  ") + label + ("" if ok or hit.is_empty() else "  traf: " + str(hit.collider.get_meta("kind", "?"))))
	if not ok:
		failed += 1


func door_center(i: int) -> Vector3:
	for body in kitchen.find_children("*", "StaticBody3D", true, false):
		if body.get_meta("kind", "") == "door" and body.get_meta("door", -1) == i:
			return body.global_position
	return Vector3.INF


## Stellen im Raum, an denen man stehen kann (Schrittweite 25 cm), nächste zuerst
func places(room: String, at: Vector3) -> Array:
	var r: Rect2 = kitchen.Rooms.ROOMS[room]["rect"]
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.5
	var out := []
	var x := r.position.x + 0.35
	while x < r.end.x - 0.3:
		var z := r.position.y + 0.35
		while z < r.end.y - 0.3:
			var d := Vector2(x - at.x, z - at.z).length()
			if d > 0.55 and d < 2.4:
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = shape
				q.transform = Transform3D(Basis(), Vector3(x, 0.85, z))
				q.collision_mask = kitchen.World.L_SOLID | kitchen.World.L_PLAYER
				q.exclude = [kitchen.player.get_rid()]
				if kitchen.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
					out.append(Vector3(x, 0, z))
			z += 0.25
		x += 0.25
	out.sort_custom(func(a, b): return a.distance_to(at) < b.distance_to(at))
	return out


## Kommt man heran? Zählt die Stellen, von denen man es mit dem Fadenkreuz bzw. mit den Tasten erreicht.
func reach(body: Node3D, room: String) -> void:
	var c: Vector3 = body.global_position
	var mouse := 0
	var keys := 0
	var spots := places(room, c)
	var everything := func(_b): return true
	var stride := maxi(spots.size() / 30, 1)
	for n in range(0, spots.size(), stride):
		var from: Vector3 = spots[n]
		var hit := await aim(from, c)
		if not hit.is_empty() and hit.collider == body:
			mouse += 1
		if kitchen.key_aim._candidates(kitchen.player, everything, 14).any(func(o): return o["body"] == body):
			keys += 1
	var ok := mouse >= 2 and keys >= 2
	print(("PASS  " if ok else "FAIL  ") + "%s: %s (%d Stellen, Fadenkreuz %d, Tasten %d)" % [room, body.get_meta("id", body.get_meta("label", "Tür")), spots.size(), mouse, keys])
	if not ok:
		failed += 1


func _init() -> void:
	kitchen = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(kitchen)
	await process_frame
	for i in kitchen.world.doors.size():
		if kitchen.world.doors[i].has("room"):
			continue
		var c := door_center(i)
		var from := Vector3(c.x, 0, c.z + 1.7)
		var back := Vector3(c.x, 0, c.z + 1.5)
		if kitchen.world.doors[i].has("switch"):
			# Herdschalter: vor dem Herd stehen (rechts daneben stehen die Kisten, dort kommt man nicht hin)
			from = Vector3(2.9, 0, -2.3)
			back = Vector3(2.6, 0, -2.0)
		var name: String = kitchen.world.doors[i]["name"]
		check("%d %s auf" % [i, name], await aim(from, c), "door", i)
		kitchen.world.set_door(i, true, true)
		# offen: muss auch wieder zu gehen
		await physics_frame
		if not kitchen.world.doors[i].has("switch"):
			back = Vector3(door_center(i).x, 0, door_center(i).z + 1.5)
		check("%d %s zu" % [i, name], await aim(back, door_center(i)), "door", i)
		kitchen.world.set_door(i, false, true)
	# alles offen, dann jede Quelle von vorn anvisieren (Kisten an der rechten Wand von links)
	for i in kitchen.world.doors.size():
		kitchen.world.set_door(i, true, true)
	await physics_frame
	for body in kitchen.find_children("*", "StaticBody3D", true, false):
		if body.get_meta("kind", "") == "source" and kitchen.pantry.is_ancestor_of(body) or body.get_parent() == kitchen.world.door_bin and body.get_meta("kind", "") == "source":
			var c: Vector3 = body.global_position
			# Unterschrank (Pfanne, Blech): die offene Schublade darüber verdeckt ihn – Schubladen dafür zu
			for i in kitchen.world.doors.size():
				if kitchen.world.doors[i]["type"] == "drawer":
					kitchen.world.set_door(i, not (c.y < 0.5 and c.z < -3.0), true)
			if c.x > 3.0:
				# Kisten: von oben auf den sichtbaren Haufen zielen (wie ein Spieler), nicht in seine Mitte
				var box: BoxShape3D = (body.get_child(0) as CollisionShape3D).shape
				c.y += box.size.y * 0.4
			# Die offene Kühlschranktür ist fest: nur für Kühlschrank-Zutaten offen lassen
			for i in kitchen.world.doors.size():
				if kitchen.world.doors[i]["name"] == "το ψυγείο":
					kitchen.world.set_door(i, c.x < -2.0, true)
			await physics_frame
			var from := Vector3(2.3, 0, c.z) if c.x > 3.0 else Vector3(c.x, 0, -1.7)
			if body.get_parent() == kitchen.world.door_bin:
				# Türfächer: die offene Tür steht quer, man schaut von vor dem Kühlschrank zur Seite hinein
				from = kitchen.World.FRIDGE_POS + Vector3(0.25, 0, 1.55)
			if body.collision_layer == kitchen.World.L_DOOR:
				# Klickfläche des Schrankfachs (Pfanne, Blech): aus der Nähe in die Schranköffnung zielen
				check("Quelle %s aus der Nähe" % body.get_meta("label"), await aim(Vector3(c.x, 0, -2.45), Vector3(c.x, 0.1, -3.12)), "id", body.get_meta("id"))
				continue
			check("Quelle " + str(body.get_meta("label")), await aim(from, c), "id", body.get_meta("id"))
	check("Schneidebrett", await aim(Vector3(0.1, 0, -1.9), Vector3(0.1, 0.95, -3.35)), "kind", "cutboard")
	check("Schüssel", await aim(Vector3(0, 0, 1.9), Vector3(0, 0.85, 0.5)), "kind", "bowl")
	# --- Haus: Türen von beiden Seiten, dann alles in den Räumen (Schrank und Duschvorhang offen)
	for i in kitchen.world.doors.size():
		if kitchen.world.doors[i].has("room"):
			kitchen.world.set_door(i, false, true)
	await physics_frame
	for body in kitchen.find_children("*", "StaticBody3D", true, false):
		if body.get_meta("kind", "") == "door" and kitchen.world.doors[body.get_meta("door")].has("room"):
			for l in kitchen.house._links:
				if l[2] == body.get_meta("door"):
					await reach(body, l[0])
					await reach(body, l[1])
	kitchen.house._put("bedroom", "wardrobe", 1, 0)
	await reach(kitchen.house.rooms["living"].things["tv"], "living")
	kitchen.house._put("living", "tv", 1, 0)
	await create_timer(1.0).timeout
	for body in kitchen.find_children("*", "StaticBody3D", true, false):
		var kind := str(body.get_meta("kind", ""))
		if kind in ["source", "use"] and not kitchen.pantry.is_ancestor_of(body) and body.collision_layer != 0 and not kitchen.world.is_ancestor_of(body):
			var room: String = kitchen.Rooms.room_at(body.global_position)
			if not str(body.get_meta("id", "")) in ["npc", "tv"]:
				await reach(body, room)
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)

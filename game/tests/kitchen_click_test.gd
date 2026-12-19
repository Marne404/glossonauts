extends SceneTree
## Prüft, ob das Fadenkreuz Türen, Zutaten, Brett und Schüssel wirklich trifft.
## Aufruf: godot --headless --path . -s res://tests/kitchen_click_test.gd

var kitchen: Node3D
var failed := 0


func aim(from: Vector3, target: Vector3) -> Dictionary:
	var player = kitchen.player
	player.position = from
	var d := target - (from + Vector3(0, 1.6, 0))
	player.rotation.y = atan2(-d.x, -d.z)
	player.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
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


func _init() -> void:
	kitchen = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(kitchen)
	await process_frame
	for i in kitchen.world.doors.size():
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
		if body.get_meta("kind", "") == "source":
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
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)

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
	var node: Node3D = kitchen.world.doors[i]["nodes"][0]["node"]
	var body: Node3D = node.find_children("*", "StaticBody3D", true, false)[0]
	return body.global_position


func _init() -> void:
	kitchen = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(kitchen)
	await process_frame
	for i in kitchen.world.doors.size():
		var c := door_center(i)
		var from := Vector3(c.x, 0, c.z + 1.7)
		var name: String = kitchen.world.doors[i]["name"]
		check("%d %s auf" % [i, name], await aim(from, c), "door", i)
		kitchen.world.set_door(i, true, true)
		# offen: muss auch wieder zu gehen
		await physics_frame
		check("%d %s zu" % [i, name], await aim(Vector3(door_center(i).x, 0, door_center(i).z + 1.5), door_center(i)), "door", i)
		kitchen.world.set_door(i, false, true)
	for i in kitchen.world.doors.size():
		kitchen.world.set_door(i, i < 2, true)
	for body in kitchen.get_children():
		if body is StaticBody3D and body.get_meta("kind", "") == "source":
			var c: Vector3 = body.global_position
			check("Zutat " + str(body.get_meta("id")), await aim(Vector3(c.x, 0, -1.7), c), "id", body.get_meta("id"))
	check("Schneidebrett", await aim(Vector3(0.1, 0, -1.9), Vector3(0.1, 0.95, -3.35)), "kind", "cutboard")
	check("Schüssel", await aim(Vector3(0, 0, 1.9), Vector3(0, 0.85, 0.5)), "kind", "bowl")
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)

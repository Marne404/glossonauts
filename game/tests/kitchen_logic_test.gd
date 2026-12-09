extends SceneTree
## Headless-Logiktest: spielt den Salat-Ablauf ohne Maus durch.
## Aufruf: godot --headless --path . -s res://tests/kitchen_logic_test.gd

var kitchen: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func act(action: String, value: Variant = null, wait := 0.8) -> void:
	kitchen.request(action, value)
	await create_timer(wait).timeout


func held() -> Dictionary:
	var uid: int = kitchen.held_by(1)
	return kitchen.items[uid] if uid else {}


func _init() -> void:
	kitchen = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(kitchen)
	await process_frame

	for i in kitchen.world.doors.size():
		await act("door", i, 0.0)
	await create_timer(0.6).timeout
	check("alle %d Türen offen" % kitchen.world.doors.size(), kitchen.world.doors.all(func(d): return d["is_open"]))

	await act("take", "tomate", 0.1)
	check("Tomate in der Hand", held().get("id") == "tomate")
	await act("bowl")
	check("ohne Schneiden abgelehnt", not kitchen.done.has("tomate"))
	await act("cut", null, 1.6)
	check("Tomate geschnitten, wieder in der Hand", held().get("cut") == true)
	await act("bowl")
	check("Tomate in der Schüssel", kitchen.done.has("tomate") and held().is_empty())

	await act("take", "karotte", 0.1)
	await act("bowl")
	check("Karotte abgelehnt", not kitchen.done.has("karotte") and not held().is_empty())
	var uid: int = kitchen.held_by(1)
	await act("place", [0.3, 0.76, 0.95], 2.0)
	var node: RigidBody3D = kitchen.items[uid]["node"]
	check("Karotte fällt und liegt auf dem Tisch (y=%.2f)" % node.global_position.y,
		kitchen.items[uid]["holder"] == 0 and node.global_position.y > 0.7 and node.global_position.y < 0.85)
	await act("pick", uid, 0.1)
	check("Karotte wieder aufgehoben", kitchen.held_by(1) == uid)
	await act("place", [0.8, 0.9, -3.4], 0.1)
	check("zu weit weg wird abgelehnt", kitchen.held_by(1) == uid)
	await act("place", [0.2, 0.0, 2.6], 2.0)
	check("Karotte liegt auf dem Boden", node.global_position.y < 0.1 and node.global_position.y > -0.05)

	for id in ["gurke", "paprika", "zwiebel", "feta", "oliven", "olivenoel", "oregano"]:
		await act("take", id, 0.1)
		if kitchen.Ing.ITEMS[id]["cut"]:
			await act("cut", null, 1.6)
		await act("bowl")
	check("alle 8 Zutaten drin", kitchen.done.size() == kitchen.RECIPE.size())
	check("Schüssel gefüllt", kitchen.bowl_contents.get_child_count() == 8)
	kitchen.reset()
	check("Neustart leert alles", kitchen.done.is_empty() and kitchen.items.is_empty())
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)

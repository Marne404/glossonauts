extends SceneTree
## Headless: Steht alles auf, was in den vier Räumen herumliegt? Strahl nach unten unter jedem nehmbaren Ding und jedem
## Versteck des Teddys: der Abstand zur Fläche darunter darf höchstens 3 cm sein (schwebt/steckt nicht).
## Aufruf: godot --headless --path . -s res://tests/standfest_test.gd

const Ing := preload("res://scripts/ingredients.gd")
const Rooms := preload("res://scripts/rooms.gd")

var failed := 0


func _init() -> void:
	go()


func go() -> void:
	await process_frame
	var k: Node3D = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	for i in 5:
		await physics_frame
	var space := k.get_world_3d().direct_space_state
	var spots: Array = []
	for id in Ing.ITEMS:
		if str(Ing.ITEMS[id].get("room", "")) in ["living", "bedroom", "bathroom", "garden"]:
			spots.append([id, (k.source_looks[id] as Node3D).global_position])
	for key in ["living", "bedroom", "bathroom", "garden"]:
		for i in Rooms.HIDES[key].size():
			spots.append(["Teddy %s %d" % [key, i], Rooms.center(key) + Rooms.HIDES[key][i][0]])
	for s in spots:
		var from: Vector3 = s[1] + Vector3(0, 0.22, 0)   # nicht zu knapp: sonst beginnt der Strahl im Polster
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -1.5, 0), 1 | 64)
		var hit := space.intersect_ray(q)
		var gap: float = (s[1] as Vector3).y - (hit["position"] as Vector3).y if not hit.is_empty() else 9.0
		var ok := absf(gap) <= 0.03
		if not ok:
			failed += 1
		print("%s  %s steht auf (Abstand %.0f mm)" % ["PASS" if ok else "FAIL", s[0], gap * 1000.0])
	print("RESULT: ", "OK" if failed == 0 else "%d FAILED" % failed)
	quit(1 if failed else 0)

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
	for key in Rooms.HIDES:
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
	# Wo der Teddy nach dem Fund tanzt, steht nichts im Weg, und er steht auf
	var box := BoxShape3D.new()
	box.size = Vector3(0.34, 0.34, 0.34)
	for key in Rooms.HIDES:
		for i in Rooms.HIDES[key].size():
			for o in Rooms.HIDES[key][i][3]["out"]:
				var at: Vector3 = Rooms.center(key) + o
				var sq := PhysicsShapeQueryParameters3D.new()
				sq.shape = box
				sq.transform.origin = at + Vector3(0, 0.23, 0)
				sq.collision_mask = 1 | 8
				if at.y > 0.4:
					sq.collision_mask = 1    # auf dem Tisch
				var hits := space.intersect_shape(sq).filter(func(h): return not h["collider"] is CharacterBody3D)
				var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.22, 0), at - Vector3(0, 1, 0), 1 | 64))
				var gap: float = at.y - (ray["position"] as Vector3).y if not ray.is_empty() else 9.0
				var ok: bool = hits.is_empty() and absf(gap) <= 0.03 and Rooms.room_at(at) == key
				if not ok:
					failed += 1
					for h in hits:
						print("  im Weg: ", h["collider"].get_path(), " ", (h["collider"] as Node3D).global_position, " ", h["collider"].get_meta_list())
				print("%s  Teddy tanzt frei: %s %d %s (%d im Weg, Abstand %.0f mm)" % ["PASS" if ok else "FAIL", key, i, o, hits.size(), gap * 1000.0])
	print("RESULT: ", "OK" if failed == 0 else "%d FAILED" % failed)
	quit(1 if failed else 0)

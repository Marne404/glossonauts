extends SceneTree
## Headless-Test für die Körperbewegung der Figuren (npc_motion.gd): springt zwischen allen Plätzen hin und her, auch mitten in der
## Bewegung, und prüft: kommt an, geht nicht durch Möbel, nichts springt, die Hüfte liegt auf der Sitzfläche.
## Aufruf: godot --headless --path . --fixed-fps 30 -s res://tests/figur_test.gd

const Rooms := preload("res://scripts/rooms.gd")

var k: Node3D
var h: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func _init() -> void:
	go()


func go() -> void:
	await process_frame
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	h = k.house
	await process_frame
	k._start_playing()
	seed(7)
	for key in ["living", "bedroom", "bathroom", "garden"]:
		await _room(key)
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)


func _room(key: String) -> void:
	var c: Vector3 = Rooms.center(key)
	# in der Ecke stehen, damit niemand im Weg ist
	k.player.global_position = c + {"living": Vector3(3.2, 0, -2.5), "bedroom": Vector3(3.2, 0, 2.0), "bathroom": Vector3(-2.2, 0, -1.2), "garden": Vector3(3, 0, 4)}[key]
	for i in 5:
		await process_frame
	var n: Dictionary = h.npcs[key]
	var m = n["motion"]
	var places: Array = h.POSES[key].keys()
	var jump := 0.0
	var where := ""
	var inside := ""
	var late := ""
	var last := Vector3.INF
	for round in 24:
		var at: String = places[randi() % places.size()] if places.size() > 1 else "stand"
		n["at"] = at
		n["mood"] = ["", "cold", "hot", "tired", "asleep", "joy", "dance", "scared"][randi() % 8]
		# mal zu Ende gehen lassen, mal mittendrin umentscheiden
		var frames := 330 if round % 3 == 2 else randi_range(3, 80)
		for f in frames:
			await process_frame
			var head: Vector3 = n["scout"].body_point(Vector3(0, 1.29, 0), "head")
			if last != Vector3.INF and head.distance_to(last) > jump:
				jump = head.distance_to(last)
				where = "%s %s %.2f" % [at, m.move, m.move_t]
			last = head
			if m.move == "walk" and not (key == "bathroom" and m.node.position.x > 1.3 and m.node.position.z > 1.6):
				for r in m._obstacles():
					if (r as Rect2).grow(-m.BODY_R - 0.02).has_point(Vector2(m.node.position.x, m.node.position.z)):
						inside = "%s bei %s" % [at, m.node.position]
			if m.settled and round % 3 == 2 and f > 60:
				break
		if round % 3 == 2:
			var p: Array = h.POSES[key][at]
			var ok: bool = m.settled and m.posture == m._kind(p) and Vector2(m.node.position.x - p[0].x, m.node.position.z - p[0].z).length() < 0.06
			if m.posture == "sit":
				ok = ok and absf(n["scout"].rig.to_global(Vector3(0, 0.58, 0)).y - p[0].y - m.SIT_H) < 0.02
			if not ok:
				late += " %s(%s %s)" % [at, m.posture, m.move]
	check("%s: kommt überall an%s" % [key, late], late == "")
	check("%s: geht um die Möbel herum %s" % [key, inside], inside == "")
	check("%s: kein Sprung (Kopf höchstens %.3f m je Bild, %s)" % [key, jump, where], jump < 0.14)

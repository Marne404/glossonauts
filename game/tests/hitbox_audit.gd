extends SceneTree
## Hitbox-Prüfung zum Anschauen: Karte der Küche von oben (10-cm-Raster).
##   .  frei            #  Modell und Kollision (richtig)
##   m  Modell ohne Kollision (man läuft hindurch)
##   o  Kollision ohne Modell (unsichtbare Wand)
## Aufruf: godot --headless --path . -s res://tests/hitbox_audit.gd [-- open]

var k: Node3D


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(k)
	await process_frame
	await physics_frame
	if "open" in OS.get_cmdline_user_args():
		for i in k.world.doors.size():
			k.world.set_door(i, true, true)
	await physics_frame
	await physics_frame
	var boxes: Array[AABB] = []
	for m in k.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if k.player.is_ancestor_of(mi):
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		if b.size.x > 5.0 or b.size.z > 5.0:
			continue
		if b.end.y < 0.25 or b.position.y > 1.75:
			continue
		if absf(b.get_center().x) > 4.0 or absf(b.get_center().z) > 4.0:
			continue
		boxes.append(b)
	var space := k.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.05
	cap.height = 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1 | 8
	q.exclude = [k.player.get_rid()]
	print("     x: -4 ................................................................ +4")
	for zi in range(-40, 41):
		var z := zi * 0.1
		var line := "%5.1f " % z
		for xi in range(-40, 41):
			var x := xi * 0.1
			q.transform = Transform3D(Basis(), Vector3(x, 1.0, z))
			var solid := not space.intersect_shape(q, 1).is_empty()
			var mesh := false
			for b in boxes:
				if x >= b.position.x and x <= b.end.x and z >= b.position.z and z <= b.end.z:
					mesh = true
					break
			line += "#" if solid and mesh else ("o" if solid else ("m" if mesh else "."))
		print(line)
	quit()

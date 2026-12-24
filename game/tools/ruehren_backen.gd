extends SceneTree
## Rechnet aus, wie das Obst beim Umrühren purzelt und wohin Gurke, Knoblauch, Salz und Pfeffer im Joghurt treiben,
## und schreibt beides nach assets/kitchen/ruehren.res (abgespielt von scripts/kitchen_fx/ruehrbahn.gd).
## Nur nötig, wenn sich der Weg des Löffels, die Schüssel oder die Anzahl der Stücke in dish.gd ändert:
##   printf '[physics]\n3d/physics_engine="Jolt Physics"\n' > override.cfg
##   tools/hidden.sh godot --path . --display-driver wayland --rendering-method gl_compatibility --audio-driver Dummy -s tools/ruehren_backen.gd
##   rm override.cfg      (nicht --headless: ohne Grafik weiß Godot nicht, wo die Krümel eines MultiMesh liegen)

const Bahn := preload("res://scripts/kitchen_fx/ruehrbahn.gd")
const Dish := preload("res://scripts/dish.gd")
const Items := preload("res://scripts/items.gd")
## Physik mag keine Zentimeter: alles zehnmal so groß
const S := 10.0
## Innenwand der Schüssel [Radius, Höhe], darüber eine unsichtbare Wand, damit nichts herausfällt
const WALL := [[0.0, 0.0], [0.086, 0.004], [0.108, 0.018], [0.127, 0.036], [0.138, 0.062], [0.146, 0.09], [0.15, 0.13], [0.15, 0.4]]

var res := Resource.new()


func _init() -> void:
	go()


func go() -> void:
	await process_frame
	await fruit()
	yogurt()
	print("gespeichert: ", ResourceSaver.save(res, Bahn.TRACKS, ResourceSaver.FLAG_COMPRESS))
	quit()


func fruit() -> void:
	Engine.physics_ticks_per_second = 240
	var world := Node3D.new()
	root.add_child(world)
	PhysicsServer3D.area_set_param(world.get_world_3d().space, PhysicsServer3D.AREA_PARAM_GRAVITY, 9.8 * S * 1.7)
	# die Wand aus dicken Keilen: durch eine dünne Fläche drückt der Löffel die Stücke hindurch
	var bowl := StaticBody3D.new()
	for j in WALL.size() - 1:
		for i in 32:
			var pts := PackedVector3Array()
			for c in [[j, i], [j, i + 1], [j + 1, i + 1], [j + 1, i]]:
				var a: float = TAU * c[1] / 32.0
				var out := Vector3(cos(a), 0, sin(a))
				var slope: float = WALL[j + 1][0] - WALL[j][0]
				var rise: float = WALL[j + 1][1] - WALL[j][1]
				var p: Vector3 = (out * WALL[c[0]][0] + Vector3(0, WALL[c[0]][1], 0)) * S
				pts.append(p)
				pts.append(p + (out * rise - Vector3(0, slope, 0)).normalized() * 0.8)
			var wedge := ConvexPolygonShape3D.new()
			wedge.points = pts
			_shape(bowl, wedge)
	world.add_child(bowl)
	var pile := Node3D.new()
	var all := {}
	for id in ["milo", "karpouzi", "fraoula", "banana", "kerasi", "portokali"]:
		all[id] = 1
	Dish._fruit(pile, all)
	var bodies: Array[RigidBody3D] = []
	for piece: Node3D in pile.get_children():
		var at := piece.transform
		var one := Items.bake(piece, true)
		var mesh: Mesh = (one.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		var pts := PackedVector3Array()
		for p in (mesh.create_convex_shape(true, true) as ConvexPolygonShape3D).points:
			pts.append(p * S * Dish.FILL * Bahn.PLUMP)
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		var body := RigidBody3D.new()
		body.transform = Transform3D(at.basis.orthonormalized(), at.origin * S * Dish.FILL)
		body.mass = 1.0
		body.continuous_cd = true
		body.linear_damp = 1.5
		body.angular_damp = 2.5
		var skin := PhysicsMaterial.new()
		skin.friction = 0.35
		body.physics_material_override = skin
		_shape(body, hull)
		world.add_child(body)
		bodies.append(body)
	# der Löffel: Laffe und Stiel
	var spoon := AnimatableBody3D.new()
	spoon.sync_to_physics = false
	var scoop := ConvexPolygonShape3D.new()
	var egg := PackedVector3Array()
	for i in 12:
		for j in range(-2, 3):
			var a := TAU * i / 12.0
			var c := cos(j * 0.6)
			egg.append(Vector3(cos(a) * c * 0.042, sin(j * 0.6) * 0.014, sin(a) * c * 0.029) * S)
	scoop.points = egg
	_shape(spoon, scoop)
	var stick := BoxShape3D.new()
	stick.size = Vector3(0.12, 0.012, 0.012) * S
	_shape(spoon, stick, Vector3(0.095, 0.005, 0) * S)
	spoon.position = Vector3(0, 20, 0)
	world.add_child(spoon)
	for i in 360:
		await physics_frame
	var out := PackedFloat32Array()
	var frames := int(round((Bahn.STILL - Bahn.DIP) * Bahn.FPS)) + 1
	var t := Bahn.DIP - 0.1
	var n := 0
	var lost := 0
	while n < frames:
		var c := Bahn.scoop(t)
		var above := maxf(Bahn.DIP - t, 0.0) * 1.1 + maxf(t - Bahn.OUT, 0.0) * 1.3
		spoon.transform = Transform3D(Bahn.lean(c, Vector3(0, 0, 1)), (c + Vector3(0, above, 0)) * S)
		for b in bodies:
			# alles drängt sanft zur Mitte: die Furche des Löffels schließt sich wieder
			b.apply_central_force(b.position * Vector3(-1, 0, -1) * (22.0 if t < Bahn.OUT else 60.0))
		await physics_frame
		# zum Schluss etwas Zeitraffer, damit bei STILL wirklich alles liegt
		t += 1.0 / 240.0 if t < Bahn.OUT else 1.0 / 440.0
		if t >= Bahn.DIP + n / Bahn.FPS:
			n += 1
			for b in bodies:
				var q := b.quaternion
				var p := b.position / (S * Dish.FILL)
				out.append_array([p.x, p.y, p.z, q.x, q.y, q.z, q.w])
				if not p.is_finite() or p.y < -0.01 or Vector2(p.x, p.z).length() > 0.155:
					lost += 1
					print("daneben: Stück ", bodies.find(b), " Bild ", n, " ", p)
	# schaut am Ende etwas durch die Schüssel?
	for b in bodies:
		var most := 0.0
		for p in ((b.get_child(0) as CollisionShape3D).shape as ConvexPolygonShape3D).points:
			var w := b.transform * p / S
			var r := Vector2(w.x, w.z).length()
			most = maxf(most, r - (lerpf(0.094, 0.152, clampf(w.y / 0.028, 0.0, 1.0)) + 0.026 * clampf((w.y - 0.028) / 0.056, 0.0, 1.0)))
		if most > 0.0:
			print("daneben: Stück ", bodies.find(b), " steckt ", most, " in der Wand")
	var top := 0.0
	var fast := 0.0
	for b in bodies:
		top = maxf(top, b.position.y / S)
		fast = maxf(fast, b.linear_velocity.length() / S)
	print("Obst: ", bodies.size(), " Stücke, ", frames, " Bilder, daneben ", lost, ", höchste Mitte ", top, ", Rest-Tempo ", fast)
	res.set_meta("fruit", out)
	res.set_meta("fruit_n", bodies.size())
	world.queue_free()
	pile.free()


func _shape(body: Node3D, shape: Shape3D, at := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = at
	body.add_child(cs)


## Krümel im Joghurt: der Löffel nimmt mit, was ihm nahe kommt, und lässt es ein Stück weiter wieder los.
func yogurt() -> void:
	var pile := Node3D.new()
	var all := {}
	for id in ["giaourti", "angouri", "skordo", "alati", "piperi"]:
		all[id] = 1
	Dish._tzatziki(pile, all, false)
	var at := PackedVector2Array()
	var turn := PackedFloat32Array()
	var grip := PackedFloat32Array()   # wie leicht sich jedes mitnehmen lässt
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for c in pile.get_children():
		if c is MultiMeshInstance3D:
			for i in (c as MultiMeshInstance3D).multimesh.instance_count:
				var p := (c as MultiMeshInstance3D).multimesh.get_instance_transform(i).origin
				at.append(Vector2(p.x, p.z))
				turn.append(0.0)
				grip.append(rng.randf_range(0.35, 1.0))
	pile.free()
	var v := PackedVector2Array()
	v.resize(at.size())
	var out := PackedFloat32Array()
	var frames := int(round((Bahn.STILL - Bahn.DIP) * Bahn.FPS)) + 1
	var n := 0
	var t := Bahn.DIP
	var dt := 1.0 / 240.0
	while n < frames:
		if t >= Bahn.DIP + n / Bahn.FPS - 0.0001:
			n += 1
			for i in at.size():
				out.append_array([at[i].x, Bahn.height(at[i].x, at[i].y, t), at[i].y, turn[i]])
		var s := Bahn.scoop(t)
		var tip := Vector2(s.x, s.z)
		var to := Bahn.scoop(t + dt)
		var go := (Vector2(to.x, to.z) - tip) / dt if t < Bahn.OUT else Vector2.ZERO
		for i in at.size():
			var d := at[i] - tip
			var near := exp(-d.length_squared() / 0.00075) * grip[i]
			# mitgenommen und zur Seite gedrückt; das Übrige kreist träge mit
			# (ein Zug zur Mitte, sonst sammelt sich alles am Rand)
			var want := go * near * 0.85 + d.normalized() * go.length() * near * 0.3
			want += Vector2(-at[i].y, at[i].x) * go.length() * 1.6 - at[i] * go.length() * 0.42
			v[i] = v[i].lerp(want, 1.0 - exp(-dt * (40.0 if want.length() > v[i].length() else 14.0)))
			var p := at[i] + v[i] * dt
			p = p.limit_length(0.119)
			turn[i] += v[i].length() * dt * 14.0 * (grip[i] - 0.6)
			at[i] = p
		# nicht zu Klumpen: wer sich zu nahe kommt, weicht aus
		if int(t / dt) % 8 == 0:
			for i in at.size():
				for j in i:
					var d := at[i] - at[j]
					var l := d.length()
					if l < 0.011 and l > 0.0001:
						var push := d / l * (0.011 - l) * 0.12 * minf(go.length() * 3.0, 1.0)
						at[i] += push
						at[j] -= push
		t += dt
	print("Joghurt: ", at.size(), " Krümel, ", frames, " Bilder")
	res.set_meta("yogurt", out)
	res.set_meta("yogurt_n", at.size())

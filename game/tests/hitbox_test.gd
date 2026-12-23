extends SceneTree
## Hitbox-Test: Man läuft nirgends hinein, und was man ablegt, bleibt auf der sichtbaren Fläche liegen
## (Kühlschrankfächer, Schränke, Schubladen, Stuhl, Kommode, Regal) statt hindurchzufallen oder in der Deko zu stecken.
## Aufruf: godot --headless --path . -s res://tests/hitbox_test.gd

const World := preload("res://scripts/world.gd")

var k: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func door_named(word: String, nth := 0) -> int:
	for i in k.world.doors.size():
		if k.world.doors[i]["name"] == word:
			if nth == 0:
				return i
			nth -= 1
	return -1


func open_all(open: bool) -> void:
	for i in k.world.doors.size():
		k.world.set_door(i, open, true)
	await physics_frame
	await physics_frame


## Von `from` aus (Augenhöhe 1,6 m) auf `at` schauen: was trifft der Blick?
func aim(from: Vector3, at: Vector3) -> Dictionary:
	var p = k.player
	p.position = from
	p.velocity = Vector3.ZERO
	var d := at - (from + Vector3(0, 1.6, 0))
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.camera.rotation.x = p.pitch
	await physics_frame
	await physics_frame
	return p.look_hit()


## Nimmt `id`, schaut von `from` auf `at` und legt es dort ab. Ergebnis: wo es liegt (INF = nicht abgelegt).
func put(id: String, from: Vector3, at: Vector3) -> Vector3:
	var old: int = k.held_by(1)
	if old:
		k._remove_item(old)
	k.request("take", id)
	var uid: int = k.held_by(1)
	var hit := await aim(from, at)
	if hit.is_empty():
		return Vector3.INF
	if OS.has_environment("HB_DEBUG"):
		print("   aim hit %s kind=%s label=%s n=%s layer=%d" % [hit.position, hit.collider.get_meta("kind", ""), hit.collider.get_meta("label", ""), hit.normal, hit.collider.collision_layer])
	k._put_down_at(hit)
	await create_timer(0.7).timeout
	if not k.items.has(uid) or k.items[uid]["holder"] != 0:
		return Vector3.INF
	return k.items[uid]["node"].global_position


func walk(from: Vector3, yaw: float, seconds: float) -> Vector3:
	var p = k.player
	p.position = from
	p.rotation.y = yaw
	p.velocity = Vector3.ZERO
	k.touch.enabled = true
	k.touch.shown = true
	k.touch.move = Vector2(0, -1)
	await create_timer(seconds).timeout
	k.touch.move = Vector2.ZERO
	k.touch.shown = false
	k.touch.enabled = false
	return p.position


## Wie tief das zuletzt abgelegte `id` in Möbeln oder Deko steckt (0 = frei). Unabhängig von der Ablege-Logik
## gemessen: waagerechte Strahlen quer durch das Ding auf halber Höhe, in acht Richtungen.
func overlap(id: String) -> float:
	var uid := 0
	for u in k.items:
		if k.items[u]["id"] == id and k.items[u]["holder"] == 0:
			uid = maxi(uid, u)
	if uid == 0:
		return INF
	var it: Dictionary = k.items[uid]
	var node: Node3D = it["node"]
	var space := k.get_world_3d().direct_space_state
	var c: Vector3 = node.global_position + Vector3(0, float(it["h"]) * 0.5, 0)
	var size := Vector3.ZERO
	for ch in node.get_children():
		if ch is CollisionShape3D:
			size = (ch.shape as BoxShape3D).size
	var worst := 0.0
	for i in 8:
		var a := TAU * i / 8.0
		var dir := node.global_basis * Vector3(cos(a), 0, sin(a))
		# so weit reicht das Ding in dieser Richtung (Ellipse in seinem Kasten)
		var reach := 1.0 / sqrt(pow(cos(a) / (size.x * 0.5), 2.0) + pow(sin(a) / (size.z * 0.5), 2.0))
		var q := PhysicsRayQueryParameters3D.create(c, c + dir * reach, World.L_SOLID | World.L_SURFACE)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			worst = maxf(worst, reach - c.distance_to(hit.position))
	return worst


func near(a: float, b: float, tol := 0.03) -> bool:
	return absf(a - b) <= tol


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(k)
	await process_frame
	k.hud.menu.visible = false
	await physics_frame

	# --- Laufen: nichts, wo man hindurch- oder hineinläuft
	await open_all(true)
	var p := await walk(Vector3(-2.3, 0, -1.6), 0.0, 1.5)
	check("nicht in den offenen Kühlschrank laufen (z=%.2f)" % p.z, p.z > -2.75)
	await open_all(false)
	p = await walk(Vector3(-2.5, 0, 3.6), PI / 2.0, 1.5)
	check("nicht durch die Topfpflanze laufen (x=%.2f)" % p.x, p.x > -3.05)
	p = await walk(Vector3(1.95, 0, 2.8), PI, 1.5)
	check("nicht in die geschlossene Tür zum Wohnzimmer laufen (z=%.2f)" % p.z, p.z < 3.95)
	p = await walk(Vector3(-2.2, 0, 0.5), -PI / 2.0, 1.5)
	check("Stuhl hält auf (x=%.2f)" % p.x, p.x < -1.6)
	p = await walk(Vector3(3.32, 0, -2.0), 0.0, 1.5)
	check("Herd hält auf (z=%.2f)" % p.z, p.z > -2.8)

	# --- Ablegen im Kühlschrank: auf den Böden, nicht hindurch
	await open_all(true)
	var front := Vector3(-2.3, 0, -1.9)
	var r := await put("milo", front, World.FRIDGE_POS + Vector3(0.1, 0.29, 0.2))
	check("Kühlschrank unten: auf dem Boden des Fachs (y=%.2f)" % r.y, near(r.y, 0.28, 0.04))
	r = await put("milo", front, World.FRIDGE_POS + Vector3(0.45, 0.93, -0.3))
	check("Kühlschrank oben: auf dem oberen Boden (y=%.2f)" % r.y, near(r.y, 0.905))
	r = await put("milo", front, World.FRIDGE_POS + Vector3(-0.1, 0.55, 0.15))
	check("Kühlschrank Mitte: auf dem Glasboden (y=%.2f)" % r.y, near(r.y, 0.54))
	r = await put("fraoula", front, World.FRIDGE_POS + Vector3(0.3, 1.52, -0.2))
	check("Gefrierfach: auf dessen Boden (y=%.2f)" % r.y, near(r.y, 1.50))

	# --- Schränke
	await open_all(false)
	k.world.set_door(door_named("το ντουλάπι", 4), true, true)
	k.world.set_door(door_named("το ντουλάπι", 5), true, true)
	await physics_frame
	r = await put("milo", Vector3(0.0, 0, -2.2), Vector3(0.0, 1.62, -3.75))
	check("Oberschrank: steht im Schrank (y=%.2f)" % r.y, near(r.y, 1.59))
	await open_all(false)
	k.world.set_door(door_named("το ντουλάπι", 0), true, true)
	k.world.set_door(door_named("ο φούρνος"), true, true)
	await physics_frame
	r = await put("milo", Vector3(-1.1, 0, -1.6), Vector3(-0.8, 0.06, -3.45))
	check("Unterschrank: auf dem Schrankboden (y=%.2f, z=%.2f)" % [r.y, r.z], near(r.y, 0.04) and r.z < -3.2)
	r = await put("milo", Vector3(2.9, 0, -1.6), Vector3(3.6, 0.1, -3.4))
	check("Ofen: auf dem Ofenboden (y=%.2f, z=%.2f)" % [r.y, r.z], near(r.y, 0.08) and r.z < -3.2)

	# --- Schublade: bleibt darin und fährt mit
	await open_all(true)
	var d0 := door_named("το συρτάρι", 3)
	var drawer: Node3D = k.world.drawers[3]
	r = await put("fraoula", Vector3(2.2, 0, -2.0), drawer.global_position + Vector3(0.2, -0.08, 0.1))
	check("Schublade: liegt auf dem Schubladenboden (y=%.2f)" % r.y, near(r.y, 0.57))
	var uid := 0
	for u in k.items:
		if k.items[u]["id"] == "fraoula" and k.items[u]["holder"] == 0:
			uid = u
	var z_open: float = k.items[uid]["node"].global_position.z
	k.request("door", d0)
	await create_timer(0.7).timeout
	var z_closed: float = k.items[uid]["node"].global_position.z
	check("Schublade zu: das Ding fährt mit (%.2f -> %.2f)" % [z_open, z_closed], near(z_open - z_closed, 0.5))
	k.request("door", d0)
	await create_timer(0.7).timeout
	r = await put("ladi", Vector3(2.2, 0, -2.0), drawer.global_position + Vector3(-0.2, -0.08, 0.1))
	check("Flasche passt nicht in die Schublade („%s“)" % k.hud.feedback.text, r == Vector3.INF and k.held_by(1) != 0)

	# --- Deko: nichts steckt darin
	await open_all(false)
	r = await put("milo", Vector3(-1.38, 0, -2.2), Vector3(-1.38, 1.0, -3.72))
	check("Toaster: liegt obendrauf oder davor, nicht darin (y=%.2f, z=%.2f)" % [r.y, r.z], r.y > 1.05 or r.z > -3.6)
	r = await put("milo", Vector3(-1.05, 0, -0.9), Vector3(-1.0, 0.33, 0.5))
	check("Stuhl: liegt auf der Sitzfläche (y=%.2f)" % r.y, r.y > 0.25 and r.y < 0.6)
	r = await put("milo", Vector3(-2.2, 0, 2.6), Vector3(-3.62, 0.64, 2.85))
	check("Kommode: liegt auf der Platte (y=%.2f)" % r.y, r.y > 0.55 and r.y < 0.75)
	r = await put("milo", Vector3(0.0, 0, -1.5), Vector3(0.0, 0.9, -3.3))
	check("Arbeitsplatte/Brett (y=%.2f)" % r.y, r.y > 0.89 and r.y < 1.0)
	r = await put("milo", Vector3(2.9, 0, -1.9), Vector3(3.58, 0.92, -3.3))
	check("Kochfeld (y=%.2f)" % r.y, near(r.y, 0.92, 0.025))

	# --- Blick: in den offenen Ofen und Schrank sieht man hinein
	await open_all(true)
	var hit := await aim(Vector3(2.9, 0, -1.6), Vector3(3.32, 0.14, -3.5))
	check("offener Ofen: Ofenboden fürs Blech anvisierbar („%s“)" % ("" if hit.is_empty() else str(hit.collider.get_meta("label", ""))),
		not hit.is_empty() and str(hit.collider.get_meta("station", "")) == "oven")
	# durch den Glasboden greift man nach dem, was darunter liegt
	hit = await aim(Vector3(-2.9, 0, -1.9), World.FRIDGE_POS + Vector3(-0.3, 0.4, 0.08))
	check("Kühlschrank: Teig unter dem Glasboden anvisierbar („%s“)" % ("" if hit.is_empty() else str(hit.collider.get_meta("label", ""))),
		not hit.is_empty() and str(hit.collider.get_meta("id", "")) == "zymi")
	# --- Kühlschranktür: was in den Türfächern steht, nimmt man heraus (die Tür bleibt dabei offen)
	var fridge_door := door_named("το ψυγείο", 0)
	for i in k.world.doors.size():
		if k.world.doors[i]["name"] == "το ψυγείο" and (k.sources["gala"] as Node3D).get_parent().get_parent() == k.world.doors[i]["nodes"][0]["node"]:
			fridge_door = i
	for id in ["gala", "chymos", "avgo", "ketsap"]:
		var old: int = k.held_by(1)
		if old:
			k._remove_item(old)
		var at: Vector3 = (k.sources[id] as Node3D).global_position
		hit = await aim(World.FRIDGE_POS + Vector3(0.25, 0, 1.55), at)
		var kind := "" if hit.is_empty() else str(hit.collider.get_meta("kind", ""))
		var got := "" if hit.is_empty() else str(hit.collider.get_meta("id", ""))
		if not hit.is_empty():
			k._interact(hit)
		await create_timer(0.6).timeout
		var uid2: int = k.held_by(1)
		check("Kühlschranktür: %s nehmen (Blick trifft %s %s, Tür offen %s)" % [id, kind, got, k.world.doors[fridge_door]["is_open"]],
			got == id and uid2 != 0 and k.items[uid2]["id"] == id and k.world.doors[fridge_door]["is_open"])
	# neben den Sachen trifft man weiter die Tür (zum Schließen)
	hit = await aim(World.FRIDGE_POS + Vector3(0.25, 0, 1.55), (k.sources["gala"] as Node3D).global_position + Vector3(0, 0.75, 0))
	check("Kühlschranktür: daneben ist es die Tür („%s“)" % ("" if hit.is_empty() else str(hit.collider.get_meta("kind", ""))),
		not hit.is_empty() and str(hit.collider.get_meta("kind", "")) == "door")
	await open_all(false)

	# --- Zwischen den Kisten: ein breites Ding steckt nicht in den Kisten, ein schmales liegt im Spalt
	var gap := Vector3(3.62, 0.79, (World.FRUIT_CRATE.z + World.VEG_CRATE.z) / 2.0)
	for id in ["karpouzi", "psomi", "milo", "fraoula"]:
		k._clear_items()
		r = await put(id, Vector3(2.55, 0, gap.z), gap)
		var stuck := INF if r == Vector3.INF else overlap(id)
		check("Spalt zwischen den Kisten: %s steckt nirgends (liegt bei y=%.2f z=%.2f, steckt %.0f mm)" % [id, r.y, r.z, stuck * 1000.0],
			r != Vector3.INF and stuck < 0.012)
		if id == "fraoula":
			check("Spalt: die kleine Erdbeere liegt unten im Spalt (y=%.2f)" % r.y, near(r.y, 0.78, 0.02))
	k._clear_items()
	# in der Kiste und auf dem Tisch liegt alles wie vorher auf der Fläche
	r = await put("karpouzi", Vector3(-0.2, 0, -1.0), World.TABLE_POS + Vector3(-0.3, World.TABLE_TOP_Y, -0.3))
	check("Tisch: Wassermelone liegt auf der Platte (y=%.2f)" % r.y, near(r.y, World.TABLE_TOP_Y, 0.03))
	r = await put("karpouzi", Vector3(0.0, 0, 2.0), Vector3(0.0, 0.0, 3.0))
	check("Boden: Wassermelone liegt auf dem Boden (y=%.2f)" % r.y, near(r.y, 0.0, 0.02))

	# Abtropfgestell, Spüle und Hahn
	k._clear_items()
	var seen := await aim(Vector3(0.5, 0, -2.5), World.RACK_POS + Vector3(0, 0.22, 0))
	check("Gestell: der Blick trifft die Teller (zum Nehmen)", not seen.is_empty() and str(seen.collider.get_meta("kind", "")) == "source"
		and seen.collider.has_meta("rack"))
	var basin := World.SINK_POS + Vector3(0.12, -World.SINK_DEPTH, 0.04)
	seen = await aim(Vector3(1.1, 0, -2.75), basin)
	check("Spüle: der Blick trifft das Becken", not seen.is_empty() and str(seen.collider.get_meta("kind", "")) == "sink")
	seen = await aim(Vector3(1.1, 0, -2.5), World.SINK_POS + Vector3(0, 0.2, -0.16))
	check("Hahn: anklickbar am Bogen", not seen.is_empty() and str(seen.collider.get_meta("kind", "")) == "door"
		and k.world.doors[int(seen.collider.get_meta("door", 0))]["name"] == "η βρύση")
	seen = await aim(Vector3(1.1, 0, -2.5), World.SINK_POS + Vector3(-0.13, 0.05, -0.25))
	check("Hahn: anklickbar am Hebel", not seen.is_empty() and str(seen.collider.get_meta("kind", "")) == "door"
		and k.world.doors[int(seen.collider.get_meta("door", 0))]["name"] == "η βρύση")
	r = await put("ntomata", Vector3(1.1, 0, -2.75), basin)
	check("Spüle: die Tomate liegt auf dem Beckenboden (y=%.3f)" % r.y, near(r.y, World.COUNTER_Y - World.SINK_DEPTH, 0.015))
	k._clear_items()
	r = await put("ntomata", Vector3(1.9, 0, -2.5), Vector3(1.75, World.COUNTER_Y, -3.4))
	check("Arbeitsplatte neben der Spüle trägt weiter (y=%.3f)" % r.y, near(r.y, World.COUNTER_Y, 0.015))
	k._clear_items()
	r = await put("ntomata", Vector3(0.0, 0, 2.4), World.TABLE_POS + Vector3(0.9, 0.0, 0.9))
	var mat := await put("karpouzi", Vector3(2.0, 0, 2.2), Vector3(2.0, 0.0, 3.5))
	check("Fußmatte: flach (y=%.3f)" % mat.y, mat.y < 0.04)
	check("Teppich: die Tomate liegt obenauf, nicht darunter (y=%.3f)" % r.y, r.y > 0.01 and r.y < 0.05)

	print("RESULT: " + ("OK" if failed == 0 else "%d FAILED" % failed))
	quit(failed)

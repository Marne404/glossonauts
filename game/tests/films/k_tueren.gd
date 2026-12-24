extends RefCounted
## Türen, Schubladen, Kühlschrank, Schränke und das Wort am Fadenkreuz – mit den Augen des Spielers und echten Klicks.
## PART=fridge|drawers|cupboards|rooms|locked|unlock|way|hover|peer|careless (mehrere mit Komma; Standard: alle)

var f
var k

func named(word: String, nth := 0) -> int:
	for i in k.world.doors.size():
		if k.world.doors[i]["name"] == word:
			nth -= 1
			if nth < 0:
				return i
	return -1


func handle(i: int) -> Vector3:
	var s: Array = k.holding._handle(k.world.doors[i], k.player.global_position)
	return (s[0] as Node3D).global_transform * (s[1] as Vector3)


## Mitte des Klickkastens (zum Zielen)
func face(i: int) -> Vector3:
	for body in f.get_nodes_in_group("aim"):
		if body.get_meta("kind", "") == "door" and body.get_meta("door", -1) == i:
			return (body.get_child(0) as Node3D).global_position
	return handle(i)


## Klick auf das, was in der Bildmitte ist
func click(note: String, seconds := 1.0) -> void:
	f.mark(note)
	var hit: Dictionary = k.player.look_hit()
	if hit.is_empty() or str(hit.collider.get_meta("kind", "")) != "door":
		print("FILM_ERROR kein Türtreffer: ", note, " ", hit.get("collider"))
	else:
		k._interact(hit)
	await f.wait(seconds)


func stand(at: Vector3, look: Vector3, seconds := 0.45) -> void:
	f.player(at, look)
	await f.wait(seconds)


## sanft umschauen
func turn(look: Vector3, seconds := 0.5) -> void:
	var p = k.player
	var d: Vector3 = look - p.camera.global_position
	var a0: float = p.rotation.y
	var b0: float = p.pitch
	var a1 := a0 + angle_difference(a0, atan2(-d.x, -d.z))
	var b1 := atan2(d.y, Vector2(d.x, d.z).length())
	var n := int(seconds * 30.0)
	for i in n:
		var e := smoothstep(0.0, 1.0, float(i + 1) / n)
		p.rotation.y = lerpf(a0, a1, e)
		p.pitch = lerpf(b0, b1, e)
		p.camera.rotation.x = p.pitch
		await f.process_frame


func walk(dir: Vector3, seconds: float) -> void:
	for n in int(seconds * 60.0):
		k.player.velocity = dir * 2.4
		await f.physics_frame


func run(film) -> void:
	f = film
	k = f.k
	f.player_view()
	var parts := OS.get_environment("PART") if OS.has_environment("PART") else "fridge,drawers,cupboards,rooms,way,locked,unlock,hover,peer,careless"
	await f.wait(0.5)
	f.start()
	for p in parts.split(","):
		await call(p)


func fridge() -> void:
	for n in 2:
		var i := named("το ψυγείο", n)
		var at := Vector3(-2.5, 0, -1.75)
		await stand(at, face(i))
		await click("Kuehlschrank %d auf" % n, 1.0)
		await turn(Vector3(-2.6, 0.8 if k.world.doors[i]["nodes"][0]["node"].global_position.y < 1.2 else 1.75, -3.3), 0.5)
		await f.wait(0.5)
		await turn(face(i), 0.4)
		await click("Kuehlschrank %d zu" % n, 1.2)
	# dicht davor
	var i := named("το ψυγείο", 0)
	await stand(Vector3(-2.4, 0, -2.4), face(i))
	await click("dicht davor auf", 1.4)
	await turn(face(i), 0.4)
	await click("zu", 1.2)


func drawers() -> void:
	for n in [0, 3]:
		var i := named("το συρτάρι", n)
		var h := face(i)
		await stand(Vector3(h.x + 0.1, 0, h.z + 0.75), h)
		await click("Schublade %d auf" % n, 1.1)
		await turn(face(i), 0.3)
		await click("Schublade %d zu" % n, 1.0)


func cupboards() -> void:
	for n in [0, 1, 4, 5, 7]:
		var i := named("το ντουλάπι", n)
		var h := handle(i)
		await stand(Vector3(h.x + (0.3 if h.x < 0.5 else -0.3), 0, h.z + 1.0), h)
		await click("Schrank %d auf" % n, 1.2)
		await turn(face(i), 0.35)
		await click("Schrank %d zu" % n, 1.1)


func rooms() -> void:
	for key in ["living", "bathroom", "bedroom", "garden"]:
		var i: int = k.house.room_door[key]
		var h := handle(i)
		var c := Vector3({"living": 2.0, "bathroom": 4.25, "bedroom": -4.25, "garden": 2.0}[key], 1.2, {"living": 4.25, "bathroom": 6.5, "bedroom": 10.5, "garden": 12.75}[key])
		var out: Vector3 = {"living": Vector3(0, 0, -1), "bathroom": Vector3(-1, 0, 0), "bedroom": Vector3(1, 0, 0), "garden": Vector3(0, 0, -1)}[key]
		await stand(Vector3(c.x, 0, c.z) + out * 1.5, c)
		await click("%s auf" % key, 1.2)
		await walk(-out, 1.25)
		await turn(k.player.camera.global_position + out * 2.0, 0.6)
		await turn(face(i), 0.4)
		await click("%s zu, von drinnen" % key, 1.3)


func way() -> void:
	var i: int = k.house.room_door["living"]
	k._peer(7)
	k.peers[7]["pos"] = Vector3(1.6, 0, 3.0)
	k.peers[7]["yaw"] = PI
	await stand(Vector3(0.6, 0, 2.2), Vector3(2.0, 1.2, 4.25), 0.8)
	await click("jemand steht vor der Tuer: auf", 1.6)
	k.peers[7]["pos"] = Vector3(2.0, 0, 4.25)
	await f.wait(1.0)
	k.request("door", i)
	f.mark("jemand steht im Rahmen: zu")
	await f.wait(1.6)
	f.mark("er geht weiter")
	k.peers[7]["pos"] = Vector3(0.0, 0, 3.4)
	await f.wait(2.0)
	k._remove_peer(7)


func lock_all() -> void:
	k.house.open_all = false
	k.house.unlocked = {"kitchen": true}
	k.online_role = ""


func locked() -> void:
	lock_all()
	await stand(Vector3(2.0, 0, 2.7), Vector3(2.0, 1.2, 4.25), 0.8)
	await click("verschlossen", 1.3)
	await click("noch einmal", 0.3)
	await click("und schnell noch einmal", 1.3)


func unlock() -> void:
	lock_all()
	await stand(Vector3(0.6, 0, 1.6), Vector3(1.6, 1.2, 4.25), 0.8)
	f.mark("Rezept fertig: aufgeschlossen")
	k.house.recipe_finished()
	await f.wait(7.5)
	await stand(Vector3(2.0, 0, 2.7), Vector3(2.0, 1.2, 4.25), 0.5)
	await click("zum ersten Mal auf", 1.6)


## Schloss und Schlüssel aus der Nähe
func key() -> void:
	lock_all()
	await stand(Vector3(2.0, 0, 3.15), Vector3(2.0, 0.85, 4.1), 0.8)
	f.mark("aufschliessen von nah")
	k.house.recipe_finished()
	await f.wait(8.0)


func hover() -> void:
	f.mark("Wort: umschauen")
	await stand(Vector3(0.2, 0, -1.9), Vector3(-1.1, 0.6, -3.1), 0.7)
	for to in [Vector3(-0.5, 0.65, -3.1), Vector3(0.1, 0.94, -3.3), Vector3(0.1, 2.0, -3.55), Vector3(1.1, 1.1, -3.7), Vector3(2.1, 1.0, -3.4), Vector3(0.0, 0.3, -3.1)]:
		await turn(to, 0.6)
		await f.wait(0.35)
	f.mark("an der Kante")
	for n in 5:
		await turn(Vector3(0.55, 0.3 + 0.02 * (n % 2), -3.1), 0.12)
		await turn(Vector3(0.53, 0.5, -3.1), 0.12)
	f.mark("Kueche von schraeg und von nah")
	await stand(Vector3(-2.0, 0, -2.2), Vector3(-3.0, 1.3, -2.9), 0.6)
	await stand(Vector3(3.0, 0, -1.0), Vector3(3.6, 0.95, -1.4), 0.6)
	await turn(Vector3(3.6, 0.95, -0.1), 1.2)
	await stand(Vector3(2.0, 0, 3.5), Vector3(2.1, 1.3, 4.25), 0.7)


func peer() -> void:
	k._peer(7)
	for job in [["το ψυγείο", 0, Vector3(-2.5, 0, -1.9)], ["το συρτάρι", 1, Vector3(0.0, 0, -2.6)], ["το ντουλάπι", 1, Vector3(0.2, 0, -2.3)], ["η πόρτα", 0, Vector3(2.0, 0, 3.0)]]:
		var i := named(job[0], job[1])
		var at: Vector3 = job[2]
		k.peers[7]["pos"] = at
		var h := handle(i)
		k.peers[7]["yaw"] = atan2(-(h.x - at.x), -(h.z - at.z))
		f.player(at + Vector3(2.1 if at.x < 1.0 else -1.7, 0, 0.35 if at.z < 2.0 else -1.2), h.lerp(at + Vector3(0, 0.9, 0), 0.5))
		await f.wait(0.6)
		for note in ["auf", "zu"]:
			f.mark("andere: %s %s" % [["Kuehlschrank", "Schublade", "Schrank", "Tuer"][["το ψυγείο", "το συρτάρι", "το ντουλάπι", "η πόρτα"].find(job[0])], note])
			k.perform(7, "door", i)
			await f.wait(0.15)
			if note == "auf" and at.z < 0.0:
				# am eigenen Gerät macht jeder selbst Platz; hier spielen wir das nach
				k.peers[7]["pos"] = at + Vector3(0.25, 0, 0.75)
			await f.wait(1.3)
	k._remove_peer(7)


func careless() -> void:
	var i := named("το συρτάρι", 1)
	var h := handle(i)
	await stand(Vector3(h.x, 0, h.z + 0.7), h)
	f.mark("viermal schnell")
	for n in 4:
		k.holding.open_door(k.my_id, i)
		k.request("door", i)
		await f.wait(0.16)
	await f.wait(0.8)
	var d: int = k.house.room_door["living"]
	await stand(Vector3(2.0, 0, 2.6), Vector3(2.0, 1.2, 4.25))
	await click("auf und gleich hinein", 0.15)
	await walk(Vector3(0, 0, 1), 0.7)
	k.request("door", d)
	f.mark("zu, waehrend man im Rahmen steht")
	await f.wait(1.0)
	await walk(Vector3(0, 0, 1), 0.7)
	await f.wait(1.0)
	await turn(Vector3(2.0, 1.2, 4.25), 0.5)
	await f.wait(0.6)
	f.mark("von vorn mitten im Oeffnen")
	k.request("door", d)
	await f.wait(0.2)
	k.reset()
	await f.wait(1.0)

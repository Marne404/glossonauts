extends RefCounted
## Kochen am Herd: Pfanne hinstellen, Schalter, garen, fertig, ausschalten.
## PART=toast|fries|early (zu früh hochgenommen, zurückgestellt, Schalter vergessen)|wild (leer, falsches Rezept, von vorn)
## PART=client: dasselbe auf dem Gerät einer Mitspielerin (Zustände des Hosts aufgezeichnet und als Netzmeldungen wieder eingespielt)
## VIEW=close: nah an der Pfanne. PEER=1: eine andere Figur macht es, die Kamera steht daneben. BURNER=0..2

var f
var k
var who := 1
var spot: Vector3
var pan := 0
var stand := Vector3(3.0, 0, -2.6)
var pan_look: Vector3
var knob_look: Vector3


func run(film) -> void:
	f = film
	k = f.k
	who = k.my_id
	spot = f.World.BURNERS[int(OS.get_environment("BURNER"))]
	pan_look = spot + Vector3(0, 0.06, 0.05)
	knob_look = f.World.STOVE_POS + Vector3(-0.3, 0.82, 0.47)
	f.player_view()
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		k.peers[7]["pos"] = Vector3(3.2, 0, -2.6)
		k.peers[7]["yaw"] = 0.0
		f.player(Vector3(2.15, 0, -2.75), Vector3(3.1, 0.95, -3.15))
	elif OS.get_environment("VIEW") == "close":
		f.player(stand, spot)
		f.cam(spot + Vector3(-0.12, 0.42, 0.5), spot + Vector3(0, 0.03, 0.03), 42.0)
	else:
		f.player(stand, pan_look)
	match OS.get_environment("PART"):
		"fries":
			await cook(4, ["ladi", "patata"])
		"early":
			await early()
		"wild":
			await wild()
		"client":
			await client()
		_:
			await cook(1, ["psomi", "tyri", "salami"])


func recipe(i: int) -> void:
	k.reset()
	k._set_recipe(i)
	if i == 1:
		k.steps = {"0:psomi": who, "0:tyri": who, "0:salami": who}
	elif i == 4:
		k.steps = {"0:patata": who, "1:patata": who}
	await f.wait(0.3)
	k.perform(who, "take", "tigani")
	await f.wait(1.2)
	pan = k.held_by(who)


func do(action: String, value: Variant, note: String, seconds: float) -> void:
	f.mark(note)
	if action == "door" and who == k.my_id:
		if OS.get_environment("VIEW") != "close" and seconds > 0.2:
			# wie im Spiel: erst zum Schalter schauen, dann drücken, dann wieder zur Pfanne
			await look(pan_look, knob_look)
			k.holding.open_door(who, value)
			k.perform(who, action, value)
			await f.wait(0.45)
			await look(knob_look, pan_look)
			await f.wait(seconds - 0.75)
			return
		k.holding.open_door(who, value)
	k.perform(who, action, value)
	await f.wait(seconds)


func look(a: Vector3, b: Vector3) -> void:
	for i in 9:
		f.player(stand, a.lerp(b, smoothstep(0.0, 1.0, (i + 1) / 9.0)))
		await f.wait(0.033)


func fill(list: Array) -> void:
	for id in list:
		k._added_to_vessel(who, pan, id)
		await f.wait(0.35)


func cook(r: int, list: Array) -> void:
	await recipe(r)
	f.start()
	await do("place", [spot.x + 0.05, spot.y, spot.z + 0.06], "hinstellen", 1.2)
	f.mark("fuellen")
	await fill(list)
	var knob: int = k.world.switches["hob"]
	await do("door", knob, "anschalten", 6.0)
	f.mark("fertig")
	await f.wait(2.0)
	await do("door", knob, "ausschalten", 3.0)
	await do("pick", pan, "nehmen", 1.6)


func early() -> void:
	await recipe(4)
	await do("place", [spot.x, spot.y, spot.z], "hinstellen", 0.8)
	await fill(["ladi", "patata"])
	var knob: int = k.world.switches["hob"]
	f.start()
	await do("door", knob, "anschalten", 3.0)
	await do("pick", pan, "zu frueh hoch", 2.0)
	await do("place", [spot.x, spot.y, spot.z], "wieder hin", 2.0)
	await do("door", knob, "zu frueh aus", 2.0)
	await do("door", knob, "wieder an", 3.5)
	f.mark("fertig, Herd vergessen")
	await f.wait(4.0)
	await do("pick", pan, "nehmen, Herd noch an", 3.0)


func wild() -> void:
	await recipe(1)
	var knob: int = k.world.switches["hob"]
	f.start()
	await do("door", knob, "leer an", 1.5)
	await do("place", [spot.x, spot.y, spot.z], "leere Pfanne auf heisse Platte", 2.0)
	f.mark("fuellen, heiss")
	await fill(["psomi", "tyri", "salami"])
	await f.wait(2.0)
	await do("door", knob, "aus", 0.15)
	await do("door", knob, "an", 0.15)
	await do("door", knob, "aus", 0.15)
	await do("door", knob, "an", 1.5)
	f.mark("anderes Rezept mitten drin")
	k._set_recipe(4)
	await f.wait(1.5)
	f.mark("von vorn")
	k.reset()
	await f.wait(2.0)
	# eine andere geht mitten im Hinstellen und noch einmal, während sie die heiße Pfanne hält
	for held in [false, true]:
		k._peer(7)
		k.peers[7]["pos"] = Vector3(3.4, 0, -2.6)
		k.perform(7, "take", "tigani")
		await f.wait(0.8)
		k.perform(7, "place", [spot.x, spot.y, spot.z])
		await f.wait(0.15 if not held else 0.8)
		if held:
			k.perform(7, "pick", k.items.keys()[-1])
			await f.wait(0.3)
		f.mark("Mitspielerin geht, " + ("haelt sie" if held else "stellt gerade hin"))
		k._on_peer_left(7)
		await f.wait(1.5)
		k.reset()
		await f.wait(0.3)


func client() -> void:
	var tape := []
	var going := [true]
	var record := func():
		while going[0]:
			tape.append(JSON.stringify(k._snapshot()))
			await f.wait(k.SYNC_INTERVAL)
	record.call()
	await cook(1, ["psomi", "tyri", "salami"])
	going[0] = false
	k.reset()
	await f.wait(3.5)
	k.online_role = "client"
	k.my_id = 2
	f.cam(spot + Vector3(-0.75, 0.75, 0.35), spot + Vector3(0, 0.08, 0.1), 50.0)
	f.start()
	f.mark("als Mitspielerin")
	for s in tape:
		k._apply_snapshot(JSON.parse_string(s))
		await f.wait(k.SYNC_INTERVAL)
	k.online_role = ""
	k.my_id = 1

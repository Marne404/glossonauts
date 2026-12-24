extends RefCounted
## Backen im Ofen: Klappe, Blech hinein, Schalter, backen (8 s), fertig, herausholen, zum Tisch.
## PART="full early:near" (mehrere nacheinander, je mit eigenem Blick): full (Standard) | early (zu früh auf, weiter backen) | empty (leerer Ofen, leeres Blech) | careless (Neustart,
## Rezeptwechsel, doppelt klicken) | leave (Mitspieler geht mittendrin).  PEER=1: eine andere Figur macht es.
## CAM=near|low|far : fester Blick auf den Ofen statt der Augen des Spielers.  BACK=2.6 : weiter weg stehen (z)

var f
var who := 1
var front := Vector3(3.05, 0, -1.95)


func stand(at: Vector3, look: Vector3) -> void:
	if who == f.k.my_id:
		f.player(at, look)
		return
	f.k.peers[who]["pos"] = at
	f.k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))


func act(action: String, value: Variant, note: String, seconds: float) -> void:
	f.mark(note)
	f.k.perform(who, action, value)
	await f.wait(seconds)


var _begun := false

func begin() -> void:
	if not _begun:
		_begun = true
		f.start()


func tray() -> int:
	for uid in f.k.items:
		if f.k.items[uid]["id"] == "tapsi":
			return uid
	return 0


## Pizza bis vor den Ofen fertig belegt, Blech in der Hand
func prepared(inside := ["zymi", "saltsa", "tyri", "salami", "elies"]) -> void:
	var k = f.k
	k.reset()
	k._set_recipe(2)
	k.perform(who, "take", "tapsi")
	var it: Dictionary = k.items[tray()]
	for id in inside:
		it["in"][id] = who
	k._restyle(it)
	if inside.size() == 5:
		k.steps = {"0:tyri": who, "0:salami": who, "1:zymi": who, "2:saltsa": who, "3:tyri": who, "3:salami": who, "3:elies": who}
		k._refresh_steps()
	await f.wait(1.0)


func view(what: String) -> void:
	match what:
		"player":
			f.player_view()
		"near":
			f.cam(Vector3(3.3, 0.95, -2.2), Vector3(3.32, 0.35, -3.3), 45.0)
		"low":
			f.cam(Vector3(2.9, 0.6, -2.3), Vector3(3.32, 0.3, -3.4), 45.0)
		"far":
			f.cam(Vector3(2.2, 1.6, -0.6), Vector3(3.32, 0.5, -3.2), 45.0)


func run(film) -> void:
	f = film
	var k = f.k
	var W = f.World
	who = k.my_id
	if OS.has_environment("BACK"):
		front = Vector3(2.7, 0, -float(OS.get_environment("BACK")))
	f.player_view()
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(1.9, 0, -1.3), Vector3(3.2, 0.7, -3.0))
	view(OS.get_environment("CAM"))
	var spot := [W.OVEN_SPOT.x, W.OVEN_SPOT.y, W.OVEN_SPOT.z]
	var look := Vector3(3.2, 0.42, -3.2)
	stand(front, look)
	var parts := OS.get_environment("PART").split(" ", false)
	if parts.is_empty():
		parts = PackedStringArray(["full"])
	for one: String in parts:
		var bits := one.split(":")
		if bits.size() > 1:
			view(bits[1])
		who = 7 if k.peers.has(7) else k.my_id
		stand(front, look)
		await play(bits[0], spot, look)


func play(part: String, spot: Array, look: Vector3) -> void:
	var k = f.k
	var flap: int = k.world.oven_flap
	var sw: int = k.world.switches["oven"]
	match part:
		"early":
			await prepared()
			begin()
			await act("door", flap, "auf", 0.8)
			await act("place", spot, "hinein", 0.8)
			await act("door", flap, "zu", 0.7)
			await act("door", sw, "an", 4.0)
			await act("door", flap, "zu frueh auf", 1.6)
			await act("pick", tray(), "nehmen", 1.2)
			await act("place", spot, "wieder hinein", 0.8)
			await act("door", flap, "zu", 5.0)
			await act("door", flap, "auf", 1.5)
		"empty":
			await prepared([])
			begin()
			await act("door", flap, "auf", 0.8)
			await act("door", flap, "zu (leer)", 0.7)
			await act("door", sw, "an, leer", 2.5)
			await act("door", flap, "auf, leer, heiss", 1.2)
			await act("place", spot, "leeres Blech", 0.9)
			await act("door", flap, "zu", 2.5)
			await act("door", sw, "aus", 1.5)
			await act("door", flap, "auf", 1.2)
			await act("door", sw, "an bei offener Klappe", 1.2)
		"careless":
			await prepared()
			begin()
			await act("door", flap, "auf", 0.15)
			await act("place", spot, "sofort hinein", 0.15)
			await act("door", flap, "sofort zu", 0.1)
			await act("door", sw, "an", 0.1)
			await act("door", sw, "aus", 0.1)
			await act("door", sw, "an", 3.0)
			f.mark("Rezept wechseln")
			k._set_recipe(0)
			await f.wait(1.0)
			f.mark("von vorn")
			k.reset()
			await f.wait(1.0)
			await prepared()
			await act("door", flap, "auf", 0.7)
			await act("place", spot, "hinein", 0.7)
			await act("door", flap, "zu", 0.6)
			await act("door", sw, "an", 3.0)
			f.mark("von vorn, mitten im Backen")
			k.reset()
			await f.wait(1.5)
			await prepared()
			await act("place", [3.0, 0.0, -2.0], "auf den Boden", 1.0)
			await act("pick", tray(), "aufheben", 0.8)
			await act("place", spot, "Klappe zu: Klick auf den Ofen", 1.0)
		"leave":
			await prepared()
			begin()
			await act("door", flap, "auf", 0.6)
			await act("place", spot, "hinein", 0.15)
			f.mark("Mitspieler geht")
			k._drop_items_of(who)
			k._remove_peer(who)
			who = k.my_id
			await f.wait(1.0)
			await act("door", flap, "zu", 0.6)
			await act("door", sw, "an", 4.0)
		_:
			await prepared()
			begin()
			await f.wait(0.3)
			await act("door", flap, "auf", 0.9)
			await act("place", spot, "hinein", 0.9)
			await act("door", flap, "zu", 0.8)
			await act("door", sw, "an", 9.6)
			await act("door", sw, "aus", 0.7)
			await act("door", flap, "auf", 1.3)
			await act("pick", tray(), "nehmen", 1.4)
			await act("door", flap, "zu", 0.5)
			var from := front
			f.mark("zum Tisch")
			for i in 24:
				var at := from.lerp(Vector3(0.6, 0, 1.5), (i + 1) / 24.0)
				stand(at, Vector3(0, 0.8, 0) if i > 6 else Vector3(0, 0.8, 0).lerp(look, 1.0 - i / 7.0))
				await f.wait(0.05)
			await act("bowl", null, "auf den Teller", 2.2)

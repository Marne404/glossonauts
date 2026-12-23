extends RefCounted
## Handgriffe der Küche mit den eigenen Händen und mit denen einer Mitspielerin: Waschen, Schneiden, Gießen, Umrühren.
## PEER=1: eine andere Figur macht es, die Kamera steht daneben.

var f
var who := 1


func stand(at: Vector3, look: Vector3) -> void:
	if who == f.k.my_id:
		f.player(at, look)
		return
	f.k.peers[who]["pos"] = at
	f.k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))
	var fwd := (look - at) * Vector3(1, 0, 1)
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	f.cam(at + side * 1.35 + fwd * 0.75 + Vector3(0, 1.55, 0), at + fwd * 0.35 + Vector3(0, 0.95, 0), 50.0)


func act(action: String, value: Variant, note: String, seconds: float) -> void:
	f.mark(note)
	f.k.perform(who, action, value)
	await f.wait(seconds)


func run(film) -> void:
	f = film
	var W = f.World
	var k = f.k
	who = k.my_id
	f.player_view()
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(-3.3, 0, 3.3), Vector3(0, 1, 0))
	k._set_recipe(0)
	k.world.set_door(k.world.doors.find_custom(func(d): return d["name"] == "η βρύση"), true, true)
	var sink := [Vector3(1.1, 0, -2.75), Vector3(1.1, 0.95, -3.6)]
	var board := [Vector3(0.1, 0, -2.6), W.BOARD_POS]
	var table := [Vector3(0, 0, 1.55), W.BOWL_POS]
	stand(sink[0], sink[1])
	await f.wait(0.8)
	f.start()
	await act("take", "ntomata", "nehmen", 0.8)
	await act("wash", null, "waschen", 2.4)
	stand(board[0], board[1])
	await f.wait(0.5)
	await act("cut", null, "schneiden", 2.2)
	stand(table[0], table[1])
	await f.wait(0.5)
	await act("bowl", null, "in die Schuessel", 1.2)
	k.steps = {"0:ntomata": who, "0:angouri": who, "1:ntomata": who, "1:angouri": who, "1:kremmydi": who, "2:ntomata": who, "2:angouri": who,
		"2:kremmydi": who, "3:feta": who, "3:elies": who}
	await act("take", "ladi", "nehmen", 0.8)
	await act("bowl", null, "giessen", 2.8)
	await act("take", "maxilari", "Kissen", 1.0)
	await act("place", [0.7, 0.02, 1.3], "ablegen", 1.0)
	await act("take", "piato", "Teller", 0.9)
	await act("throw", [0.6, -0.4, -1.0], "werfen", 1.2)

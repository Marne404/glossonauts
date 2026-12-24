extends RefCounted
## Waschen unter der βρύση. ITEMS="ntomata kerasi karpouzi" wählt die Dinge, PEER=1: eine Mitspielerin wäscht,
## CAM=side|front: Kamera daneben. TAP=1: nur der Hahn (auf, laufen, zu, Tropfen).

var f
var who := 1


func stand(at: Vector3, look: Vector3) -> void:
	if who == f.k.my_id:
		f.player(at, look)
		return
	f.k.peers[who]["pos"] = at
	f.k.peers[who]["yaw"] = atan2(-(look.x - at.x), -(look.z - at.z))


func run(film) -> void:
	f = film
	var k = f.k
	var W = f.World
	who = k.my_id
	f.player_view()
	k._set_recipe(3)
	if OS.has_environment("PEER"):
		who = 7
		k._peer(7)
		f.player(Vector3(-0.1, 0, -2.45), W.WASH_POS + Vector3(0, 0.15, 0.2))
	var tap: int = k.world.doors.find_custom(func(d): return d["name"] == "η βρύση")
	stand(Vector3(1.1, 0, float(OS.get_environment("Z")) if OS.has_environment("Z") else -2.65), W.WASH_POS + Vector3(0, 0.02, 0))
	match OS.get_environment("CAM"):
		"side":
			f.cam(W.WASH_POS + Vector3(-0.55, 0.22, 0.45), W.WASH_POS + Vector3(0, 0.04, 0), 40.0)
		"other":
			f.cam(Vector3(0.0, 1.5, -3.35), Vector3(1.05, 1.0, -3.3), 50.0)
		"front":
			f.cam(W.WASH_POS + Vector3(0.12, 0.5, 0.95), W.WASH_POS + Vector3(0, 0.02, 0), 30.0)
	await f.wait(0.6)
	f.start()
	f.mark("Hahn auf")
	if who == k.my_id:
		k.holding.open_door(who, tap)
	k.perform(who, "door", tap)
	await f.wait(1.2)
	if OS.has_environment("TAP"):
		f.mark("Hahn zu")
		if who == k.my_id:
			k.holding.open_door(who, tap)
		k.perform(who, "door", tap)
		await f.wait(3.2)
		return
	var ids := OS.get_environment("ITEMS").split(" ", false)
	if ids.is_empty():
		ids = PackedStringArray(["ntomata", "kerasi", "angouri", "karpouzi"])
	for id in ids:
		f.mark(id)
		var uid: int = k.held_by(who)
		if uid:
			k._remove_item(uid)
		k.perform(who, "take", id)
		await f.wait(0.6)
		k.perform(who, "wash", null)
		await f.wait(3.2)

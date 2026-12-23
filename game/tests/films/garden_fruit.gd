extends RefCounted
## Äpfel pflücken, wie es ein Kind sieht: Korb nehmen, vor dem Baum dreimal klicken, danach zu Sofia schauen.
## CASE=play (Standard), fast (drei schnelle Klicks), empty (ohne Korb, dann voller Korb), peer (jemand anderes pflückt), state (nur der Stand kommt),
## walk (läuft beim Pflücken)
## CAM="x,y,z,zielx,ziely,zielz" (Raumkoordinaten) statt der eigenen Augen, CROWN=1: nur der Baum

const APPLES := Vector3(4.3, 2.1, 0.5)
const STAND := Vector3(2.75, 0, -0.35)

var f
var c: Vector3


func look(at: Vector3, to: Vector3) -> void:
	f.player(c + at, c + to)
	if OS.has_environment("CAM"):
		var v := OS.get_environment("CAM").split_floats(",")
		f.cam(c + Vector3(v[0], v[1], v[2]), c + Vector3(v[3], v[4], v[5]), 50.0)
	else:
		f.player_view()


## Kopf ruhig von einem Blick zum nächsten drehen
func turn(at: Vector3, from: Vector3, to: Vector3, seconds: float) -> void:
	var n := int(seconds * 30.0)
	for i in n + 1:
		f.player(c + at, c + from.lerp(to, smoothstep(0.0, 1.0, float(i) / n)))
		await f.k.get_tree().process_frame


func run(film) -> void:
	f = film
	var Rooms = f.Rooms
	c = Rooms.center("garden")
	var case := OS.get_environment("CASE")
	var sofia := Vector3(0.9, 1.2, -1.3)
	f.k.player.global_position = c + Vector3(0.8, 0, 0.8)
	await f.wait(0.6)
	f.h.pick_mission("garden", Rooms.missions("garden").find_custom(func(m): return m["key"] == "fruit"))
	var start := Vector3(1.6, 0, 1.6)
	look(start, sofia)
	await f.wait(1.0)
	f.start()
	f.mark("Wunsch")
	await f.wait(1.0)
	if case == "empty":
		look(STAND, APPLES)
		await f.wait(0.6)
		f.mark("ohne Korb")
		await f.use("garden", "tree", 1.4)
		await f.use("garden", "tree", 0.3)
		await f.use("garden", "tree", 1.2)
		await turn(STAND, APPLES, sofia_now(), 0.5)
		await f.wait(1.2)
	var who: int = f.k.my_id
	if case == "peer":
		who = 7
		f.k._peer(7)
		f.k.peers[7]["pos"] = c + STAND
		f.k.peers[7]["yaw"] = atan2(-(APPLES.x - STAND.x), -(APPLES.z - STAND.z))
	f.mark("Korb nehmen")
	if case == "peer":
		look(Vector3(1.6, 0, 1.9), Vector3(3.6, 1.5, 0.2))
		await f.wait(0.6)
	else:
		look(Vector3(2.3, 0, 1.4), Vector3(3.4, 0.2, 1.9))
	f.k.perform(who, "take", "kalathi")
	await f.wait(1.0)
	if case != "peer":
		await turn(Vector3(2.3, 0, 1.4), Vector3(3.4, 0.2, 1.9), APPLES, 0.5)
		look(STAND, APPLES)
	await f.wait(1.2)
	if case == "state":
		# wie bei einer Mitspielerin: der Stand kommt übers Netz, gleich drei Äpfel auf einmal
		var b: Dictionary = f.h.block().duplicate(true)
		b["s"]["garden"]["apples"] = 3
		f.h.apply_block(b)
		await f.wait(2.4)
	for i in (0 if case == "state" else 3):
		f.mark("Klick %d" % (i + 1))
		f.k.perform(who, "use", "garden/tree")
		if case == "walk":
			# läuft und dreht sich, während der Apfel fliegt
			var to := STAND + Vector3(-0.5, 0, 0.7) * (i + 1)
			for n in 30:
				f.player(c + (STAND + Vector3(-0.5, 0, 0.7) * i).lerp(to, n / 30.0), c + APPLES + Vector3(0, -0.5, 0.8 * sin(n / 30.0 * TAU)))
				await f.k.get_tree().process_frame
		else:
			await f.wait(0.12 if case == "fast" else 1.3)
	if case == "fast":
		await f.wait(1.5)
	if case != "peer":
		await turn(STAND, APPLES, sofia_now(), 0.5)
	f.mark("fertig")
	await f.wait(4.5)
	if case == "empty":
		look(STAND, APPLES)
		f.mark("Korb voll")
		await f.use("garden", "tree", 1.5)


func sofia_now() -> Vector3:
	return (f.h.npcs["garden"]["node"] as Node3D).position + Vector3(0, 1.25, 0)

extends RefCounted
## Haare der Figur im Bad rundum: ordentlich, zerzaust, nass. Aufruf: COLS=6 FPS=2 tools/film.sh frisur
## PART=front|door|right filmt das Kämmen: vom Spiegel aus, von der Tür aus, von rechts (dann kämmt die rechte Hand).

const Rooms := preload("res://scripts/rooms.gd")
const ScoutHair := preload("res://scripts/scout/scout_hair.gd")

func run(f) -> void:
	if OS.has_environment("PART"):
		await comb(f, OS.get_environment("PART"))
		return
	var n: Dictionary = f.h.npcs["bathroom"]
	n["at"] = "stand"
	f.player(Rooms.center("bathroom") + Vector3(-1.5, 0, 2.2), Rooms.center("bathroom"))
	await f.wait(1.0)
	var hair: Node3D = ScoutHair.of(n["scout"])
	f.start()
	for look in [["ordentlich", 0.0, 0.0], ["zerzaust", 1.0, 0.0], ["nass", 0.0, 1.0]]:
		f.mark(look[0])
		hair.muss(look[1], true)
		hair.wetness(look[2], true)
		for a in [0.0, 0.7, 1.57, 2.4, 3.14, 4.4]:
			var c: Vector3 = (n["node"] as Node3D).global_position + Vector3(0, 1.32, 0)
			var yaw: float = (n["node"] as Node3D).global_rotation.y + a
			f.cam(c + Vector3(-sin(yaw), 0.28, -cos(yaw)) * 1.5, c, 34.0)
			await f.wait(0.5)


func comb(f, part: String) -> void:
	var c := Rooms.center("bathroom")
	var head := c + Vector3(0, 1.3, -1.98)
	f.player(c + {"front": Vector3(-0.95, 0, -1.7), "door": Vector3(-1.7, 0, 0.2), "right": Vector3(1.15, 0, -1.6)}[part], head - Vector3(0, 0.1, 0))
	await f.wait(0.8)
	f.h.pick_mission("bathroom", 3)
	if part == "front":
		f.cam(c + Vector3(0.42, 1.62, -2.86), head + Vector3(0, 0.06, 0), 62.0)
	else:
		f.player_view()
	f.start()
	f.mark("Wunsch")
	await f.wait(6.5)
	await f.hold("xtena")
	f.mark("Kamm geholt")
	await f.wait(1.6)
	f.mark("kämmen")
	await f.use("bathroom", "npc")
	await f.wait(3.2)
	f.mark("fertig")
	await f.wait(8.0)

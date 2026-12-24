extends RefCounted
## Der Ball im Garten: RUN="weg fang zaun wand" (Standard: alle), CAM=player|close|side
##   RUN=weg tools/film.sh ball

const Rooms := preload("res://scripts/rooms.gd")

## Name: [wo man steht, Zielpunkt des Wurfs, Dauer danach, feste Kamera (Ort, Blick)]
const RUNS := {
	"fang": [Vector3(-0.2, 0, -3.3), Vector3(0.9, 1.4, -1.3), 7.0, Vector3(3.2, 1.5, -2.6), Vector3(0.5, 0.8, -2.0)],
	"weg": [Vector3(-0.2, 0, -3.3), Vector3(-1.6, 1.8, 1.0), 10.0, Vector3(2.6, 1.7, -1.6), Vector3(-1.0, 0.6, 0.6)],
	"zaun": [Vector3(2.2, 0, 3.2), Vector3(2.0, 2.6, 6.5), 12.0, Vector3(-1.6, 1.9, 0.6), Vector3(1.8, 0.8, 3.8)],
	"wand": [Vector3(-0.4, 0, -2.8), Vector3(-0.5, 1.7, -5.5), 9.0, Vector3(3.0, 1.9, -1.4), Vector3(-0.3, 0.8, -3.6)],
	"hund": [Vector3(3.0, 0, -1.2), Vector3(5.5, 1.0, -2.9), 9.0, Vector3(2.4, 1.7, -3.9), Vector3(4.4, 0.5, -2.2)],
}


func run(f) -> void:
	var only := OS.get_environment("RUN").split(" ", false)
	var c := Rooms.center("garden")
	f.k.player.global_position = c + Vector3(0.8, 0, 0.8)
	await f.wait(0.5)
	var first := true
	for name in RUNS:
		if not only.is_empty() and not only.has(name):
			continue
		var s: Array = RUNS[name]
		f.h.pick_mission("garden", 2)
		await f.hold("")
		f.player(c + s[0], c + Vector3(0.9, 1.0, -1.3))
		if OS.get_environment("CAM") == "side":
			f.cam(c + s[3], c + s[4], 50.0)
		else:
			f.player_view()
		await f.wait(0.6)
		if first:
			f.start()
			first = false
		f.mark(name + ": wartet")
		await f.wait(3.6 if only.size() == 1 else 1.0)
		f.mark(name + ": in der Hand")
		await f.hold("bala")
		await f.wait(1.2)
		f.player(c + s[0], c + s[1])
		var aim: Vector3 = -f.k.player.camera.global_basis.z
		f.mark(name + ": geworfen")
		f.req("throw", [aim.x, aim.y, aim.z])
		var t := 0.0
		while t < s[2]:
			await f.wait(1.0 / 30.0)
			t += 1.0 / 30.0
			# wie ein Kind: dem Ball nachschauen
			var fx = f.h.fx["garden"]
			var to: Vector3 = fx.ball
			if t > 0.25:
				var pl = f.k.player
				var d: Vector3 = to.lerp(f.h.npcs["garden"]["node"].global_position + Vector3(0, 0.8, 0), 0.5) - (pl.global_position + Vector3(0, 1.6, 0))
				pl.rotation.y = lerp_angle(pl.rotation.y, atan2(-d.x, -d.z), 0.08)
				pl.pitch = lerpf(pl.pitch, atan2(d.y, Vector2(d.x, d.z).length()), 0.08)
				pl.camera.rotation.x = pl.pitch

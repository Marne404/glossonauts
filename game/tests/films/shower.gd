extends RefCounted
## Duschen aus Kinderaugen: Die Spielfigur steht, wo man beim Klicken meistens steht. Aufruf: PART=weit tools/film.sh shower
## PART: weit (2,6 m entfernt), eilig (alles sofort nacheinander), falsch (falsche Reihenfolge, Doppelklicks, Wasser zwischendurch aus)

const Rooms := preload("res://scripts/rooms.gd")


func run(f) -> void:
	var part := OS.get_environment("PART") if OS.has_environment("PART") else "weit"
	var c := Rooms.center("bathroom")
	var fast: bool = part == "eilig"
	f.player(c + Vector3(0.3, 0, 0.55), c + Vector3(2.1, 1.15, 2.1))
	f.player_view()
	await f.wait(0.6)
	f.h.pick_mission("bathroom", 2)
	f.start()
	await f.wait(0.5 if fast else 4.0)
	if part == "falsch":
		await _wrong(f)
		return
	f.mark("Wasser an")
	await f.use("bathroom", "shower", 0.4 if fast else 2.5)
	f.mark("Seife")
	await f.hold("sapouni")
	await f.use("bathroom", "shower", 3.0 if fast else 4.5)
	f.mark("Shampoo")
	await f.hold("sampouan")
	await f.use("bathroom", "shower", 3.0 if fast else 7.0)
	f.mark("Wasser aus")
	await f.use("bathroom", "shower", 0.6 if fast else 5.0)
	f.mark("Handtuch")
	await f.hold("petseta")
	await f.use("bathroom", "npc", 2.4)
	f.mark("fertig")
	await f.wait(3.0 if fast else 8.0)


func _wrong(f) -> void:
	f.mark("Handtuch zuerst")
	await f.hold("petseta")
	await f.use("bathroom", "npc", 0.6)
	f.mark("Wasser an, zweimal")
	await f.hold("")
	await f.use("bathroom", "shower", 0.2)
	await f.use("bathroom", "shower", 1.6)
	await f.use("bathroom", "shower", 0.6)
	f.mark("Shampoo vor der Seife")
	await f.hold("sampouan")
	await f.use("bathroom", "shower", 0.8)
	f.mark("Seife, zweimal")
	await f.hold("sapouni")
	await f.use("bathroom", "shower", 0.15)
	await f.use("bathroom", "shower", 1.0)
	f.mark("Wasser aus, noch voller Seife")
	await f.hold("")
	await f.use("bathroom", "shower", 5.0)
	f.mark("Shampoo ohne Wasser")
	await f.hold("sampouan")
	await f.use("bathroom", "shower", 5.0)
	f.mark("anderer Auftrag, mittendrin")
	f.h.pick_mission("bathroom", 2)
	await f.wait(2.5)
	await f.use("bathroom", "shower", 1.0)
	await f.hold("sapouni")
	await f.use("bathroom", "shower", 1.6)
	f.h.pick_mission("bathroom", 0)
	await f.wait(3.5)

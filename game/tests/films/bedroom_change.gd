extends RefCounted
## Ελένη zieht sich um (missions/bedroom_change.gd), gespielt wie von einem Kind: zusehen, Ντουλάπα öffnen, Kleidung holen, hingehen.
## PART=wish (nur unzufrieden) | show (rot-grün-gelb hochhalten) | swap (nur der Wechsel) | child (alles falsch herum) | sonst alles. ITEM=roucha_kitrina.
## VIEW=close: von vorn, nah. FACE=ward: der Spieler steht zwischen Figur und Ντουλάπα.

var f
var c := Vector3.ZERO
const HER := Vector3(1.0, 0, 0.0)


func look(at: Vector3) -> void:
	var off := 2.7 if f.view == "close" else (at - HER).length()
	f.player(c + HER + (at - HER).normalized() * off, c + HER + Vector3(0, 1.05, 0))
	if f.view == "close":
		var d: Vector3 = (at - HER).normalized()
		f.cam(c + HER + d * 1.9 + Vector3(0, 1.35, 0), c + HER + Vector3(0, 1.05, 0), 50.0)
	elif f.view == "side":
		var d: Vector3 = (at - HER).normalized().rotated(Vector3.UP, 1.1)
		f.cam(c + HER + d * 2.6 + Vector3(0, 1.5, 0), c + HER + Vector3(0, 1.15, 0), 55.0)
	else:
		f.player_view()


func walk(from: Vector3, to: Vector3, s: float) -> void:
	for i in int(s * 30):
		look(from.lerp(to, smoothstep(0.0, 1.0, i / (s * 30.0))))
		await f.wait(0.03)
	look(to)


## Ein unachtsames Kind: Pyjama geben, doppelt klicken, Ντουλάπα wieder zu, mitten im Wechsel hinausgehen, Auftrag wechseln
func child(near: Vector3, item: String) -> void:
	await f.use("bedroom", "wardrobe", 1.0)
	f.mark("Pyjama geben")
	await f.hold("pitzames")
	await f.wait(0.8)
	await f.use("bedroom", "npc", 1.6)
	await f.hold(item)
	f.mark("Ντουλάπα zu, geben, noch ein Klick")
	await f.wait(0.3)
	await f.use("bedroom", "wardrobe", 0.6)
	await f.use("bedroom", "npc", 0.2)
	await f.use("bedroom", "npc", 2.6)
	f.mark("von vorn, mittendrin hinaus und zurück")
	f.h.pick_mission("bedroom", 4)
	await f.wait(0.8)
	await f.use("bedroom", "wardrobe", 0.6)
	await f.hold("roucha_kitrina")
	await f.wait(0.5)
	await f.use("bedroom", "npc", 0.5)
	f.k.player.global_position = Vector3.ZERO
	await f.wait(0.7)
	look(near)
	await f.wait(1.6)
	f.mark("von vorn, in der Drehung ein anderer Auftrag")
	f.h.pick_mission("bedroom", 4)
	await f.wait(0.8)
	await f.use("bedroom", "wardrobe", 0.6)
	await f.hold(item)
	await f.wait(0.4)
	await f.use("bedroom", "npc", 1.9)
	f.h.pick_mission("bedroom", 3)
	await f.wait(2.0)


func run(film) -> void:
	f = film
	c = f.Rooms.center("bedroom")
	var part := OS.get_environment("PART")
	var item := OS.get_environment("ITEM") if OS.has_environment("ITEM") else "roucha_prasina"
	var near := HER + Vector3(-0.7, 0, -1.6) if OS.get_environment("FACE") == "ward" else HER + Vector3(1.3, 0, 1.35)
	f.k.player.global_position = c + near
	await f.wait(0.6)
	f.h.pick_mission("bedroom", 4)
	look(near)
	if part == "swap":
		await f.wait(1.5)
	f.start()
	f.mark("0 Wunsch")
	if part == "child":
		await child(near, item)
		return
	if part != "swap" and part != "show":
		await f.wait(9.6)
	if part == "wish":
		return
	f.mark("1 Ντουλάπα")
	await f.use("bedroom", "wardrobe", 0.35)
	if part != "swap":
		await f.wait(3.4)
	if part == "show":
		for id in ["pitzames", item]:
			f.mark("hält " + id)
			await f.hold(id)
			await f.wait(3.6)
		return
	f.mark("2 " + item)
	await f.hold(item)
	if part == "swap":
		await f.wait(0.6)
	else:
		await walk(HER + Vector3(-1.7, 0, -2.4), HER + Vector3(1.5, 0, -1.1), 1.4)
		await walk(HER + Vector3(1.5, 0, -1.1), near, 1.0)
		await f.wait(2.6)
	f.mark("3 geben")
	if part == "swap":
		f.start()
	await f.use("bedroom", "npc")
	await f.wait(8.0 if part == "swap" else 17.0)

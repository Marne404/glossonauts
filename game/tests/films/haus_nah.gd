extends RefCounted
## Jedes Ding und jeder Zustand der vier Räume aus der Nähe (Ort und Blickpunkt in Raumkoordinaten).
##   ROOMS="living" [SHOTS="Regal,Kamin"] COLS=3 W=640 FPS=1 tools/film.sh haus_nah      (je Einstellung eine Sekunde)

const Rooms := preload("res://scripts/rooms.gd")

## [Name, Kamera, Blick, {Zustand: Wert}]
const SHOTS := {
	"kitchen": [
		["Fenster", Vector3(-1.5, 1.6, -1.0), Vector3(-6, 1.3, -2.2)], ["Fenster nah", Vector3(-3.2, 1.6, -2.0), Vector3(-7, 0.9, -2.0)],
		["Fenster 2", Vector3(1.5, 1.6, 1.5), Vector3(6, 1.3, 2.2)], ["Fenster 2 nah", Vector3(3.2, 1.6, 2.0), Vector3(7, 0.9, 2.0)]],
	"living": [
		["Regal", Vector3(-2.2, 1.5, -1.5), Vector3(-3.7, 1.15, -1.5)], ["Bücher nah", Vector3(-2.8, 1.6, -1.9), Vector3(-3.7, 1.45, -1.98)],
		["Sessel", Vector3(-1.9, 1.5, -0.9), Vector3(-3.15, 0.45, 0.3)], ["Tisch", Vector3(-0.7, 1.3, -0.2), Vector3(-1.4, 0.45, -1.35)],
		["Kamin", Vector3(1.6, 1.5, -0.1), Vector3(3.7, 0.95, 0.1)], ["Radio", Vector3(2.4, 1.5, 1.4), Vector3(3.6, 0.9, 1.35), {"radio": 1}],
		["Bank Gitarre Uhr", Vector3(-1.0, 1.6, 1.9), Vector3(-1.1, 0.75, 3.8)], ["Sofa Kissen", Vector3(-0.6, 1.4, -0.7), Vector3(-1.2, 0.5, 0.95), {"cushion": 1}],
		["Pflanze", Vector3(2.2, 1.5, 2.2), Vector3(3.5, 0.5, 3.5)], ["Fernseher an", Vector3(-1.3, 1.5, -1.6), Vector3(-1.6, 0.9, -3.6), {"tv": 1}],
		["Licht aus", Vector3(-3.4, 2.0, 3.4), Vector3(1.0, 0.6, -1.5), {"light": 0, "tv": 0}], ["Fenster auf", Vector3(-2.0, 1.6, 2.2), Vector3(-2.0, 1.4, 6.0), {"light": 1, "window": 1}]],
	"bedroom": [
		["Schreibtisch", Vector3(-2.0, 1.6, 0.1), Vector3(-3.6, 0.85, 0.5)], ["Schreibtisch oben", Vector3(-3.0, 1.6, 0.4), Vector3(-3.6, 0.7, 0.35)],
		["Spielecke", Vector3(1.7, 1.4, 2.0), Vector3(2.6, 0.15, 3.3)], ["Bett gemacht", Vector3(0.6, 1.7, 0.9), Vector3(-0.8, 0.4, 2.8)],
		["Bett leer", Vector3(0.6, 1.7, 0.9), Vector3(-0.8, 0.4, 2.8), {"bed": 0}], ["Bank Decke Kissen", Vector3(2.4, 1.4, -2.2), Vector3(2.5, 0.35, -3.5), {"bed": 3}],
		["Schrank offen", Vector3(-1.0, 1.5, -1.7), Vector3(-1.05, 1.0, -3.6), {"wardrobe": 1}], ["Nachttisch", Vector3(0.6, 1.4, 2.5), Vector3(0.8, 0.75, 3.6), {"wardrobe": 0}],
		["Lampe aus", Vector3(2.8, 2.0, -2.8), Vector3(-0.5, 0.6, 1.5), {"lamp": 0}], ["Tür und Katze", Vector3(1.8, 1.6, 0.2), Vector3(4.0, 1.1, 0.3), {"lamp": 1}]],
	"bathroom": [
		["Waschbecken", Vector3(-0.5, 1.6, -1.3), Vector3(0.05, 0.95, -2.8), {"tap": 1}], ["Waschsachen rechts", Vector3(0.9, 1.45, -1.7), Vector3(1.0, 0.8, -2.6), {"tap": 0}],
		["Waschsachen links", Vector3(-0.9, 1.45, -1.7), Vector3(-0.95, 0.8, -2.6)], ["Handtuch", Vector3(1.5, 1.5, -1.2), Vector3(2.7, 0.9, -1.3)],
		["Wäsche", Vector3(-1.2, 1.4, 1.1), Vector3(-2.4, 0.3, 1.9)], ["Dusche an", Vector3(0.6, 1.6, 0.9), Vector3(2.35, 1.0, 2.3), {"shower": 1, "curtain": 1}],
		["Matte", Vector3(0.0, 1.3, 1.2), Vector3(1.0, 0.0, 2.2), {"shower": 0, "curtain": 0}]],
	"garden": [
		["Welke Blumen", Vector3(-3.2, 1.3, 1.6), Vector3(-4.3, 0.2, 0.2), {"flowers": 0}], ["Blumen frisch", Vector3(-3.2, 1.3, 1.6), Vector3(-4.3, 0.2, 0.2), {"flowers": 1}],
		["(gegossen)", Vector3(-3.2, 1.3, 1.6), Vector3(-4.3, 0.2, 0.2)], ["Erde leer", Vector3(-3.4, 1.4, 1.7), Vector3(-4.3, 0.2, 3.1), {"soil": 0}],
		["Samen", Vector3(-3.4, 1.4, 1.7), Vector3(-4.3, 0.2, 3.1), {"soil": 1}], ["Gegossen 0–1 s", Vector3(-3.4, 1.4, 1.7), Vector3(-4.3, 0.2, 3.1), {"soil": 2}],
		["1–2 s", Vector3(-3.4, 1.4, 1.7), Vector3(-4.3, 0.2, 3.1)], ["2–3 s", Vector3(-3.4, 1.4, 1.7), Vector3(-4.3, 0.2, 3.1)],
		["Baum", Vector3(2.9, 1.6, -1.2), Vector3(4.9, 1.9, 1.0), {"apples": 0}], ["1 Apfel gepflückt", Vector3(2.9, 1.6, -1.2), Vector3(4.9, 1.9, 1.0), {"apples": 1}],
		["3 Äpfel gepflückt", Vector3(2.9, 1.6, -1.2), Vector3(4.9, 1.9, 1.0), {"apples": 3}], ["Korb in der Hand", Vector3(2.9, 1.6, -1.2), Vector3(4.9, 1.5, 1.0), {"apples": 3}, "kalathi"],
		["Korb leer, Ball", Vector3(2.2, 1.4, 1.2), Vector3(3.0, 0.1, 2.5), {"apples": 0}], ["Hund, Napf leer", Vector3(3.7, 1.4, -2.0), Vector3(5.3, 0.3, -2.7), {"dogbowl": 0}],
		["Napf voll", Vector3(3.7, 1.4, -2.0), Vector3(5.3, 0.3, -2.7), {"dogbowl": 1}], ["Napf nah", Vector3(4.6, 0.9, -1.8), Vector3(5.15, 0.05, -2.35)],
		["Tisch", Vector3(-1.9, 1.5, -3.0), Vector3(-2.0, 0.75, -4.3), {"dogbowl": 0}], ["Wasserhahn, Kanne leer", Vector3(-4.3, 1.5, -3.8), Vector3(-5.2, 0.5, -5.1), {"can": 0}],
		["Kanne leer in der Hand", Vector3(-3.9, 1.6, -3.4), Vector3(-5.6, 0.9, -5.1), {"can": 0}, "potistiri"], ["Kanne voll in der Hand", Vector3(-3.9, 1.6, -3.4), Vector3(-5.6, 0.9, -5.1), {"can": 1}, "potistiri"], ["Schuppen", Vector3(-3.6, 1.6, -1.2), Vector3(-6.7, 0.9, -2.2), {"can": 0}],
		["Liege", Vector3(4.4, 1.6, 4.4), Vector3(6.8, 0.6, 3.9)], ["Weg und Laterne", Vector3(2.6, 1.6, -2.0), Vector3(1.6, 0.4, -5.0)],
		["Von oben", Vector3(0.5, 9.0, 7.5), Vector3(0.0, 0.0, 0.3)]],
}


func run(f) -> void:
	var only := OS.get_environment("ROOMS").split(" ", false)
	var first := true
	var names := OS.get_environment("SHOTS").split(",", false)   # nur diese Einstellungen (Teil des Namens)
	for key in SHOTS:
		if not only.is_empty() and not only.has(key):
			continue
		var c := Rooms.center(key)
		# die Spielfigur steht dort, wo sie nicht im Bild ist
		f.k.player.global_position = c + Vector3(0, -3.0, 0)
		f.k.player.set_physics_process(false)
		if key != "kitchen":
			(f.h.npcs[key]["node"] as Node3D).scale = Vector3.ONE * 0.001
		await f.wait(0.6)
		for s in SHOTS[key]:
			if not names.is_empty() and not Array(names).any(func(n): return str(s[0]).contains(n)):
				continue
			if s.size() > 3:
				for what in s[3]:
					f.h.state[key][what] = s[3][what]
					f.h._show(key, what)
			if s.size() > 4:
				# in der Hand: durch die Augen des Spielers
				await f.hold(s[4])
				f.player(c + Vector3(s[1].x, 0, s[1].z), c + s[2])
				f.player_view()
			else:
				if f.held() != "":
					await f.hold("")
				f.cam(c + s[1], c + s[2], 55.0)
			f.mark(s[0])
			if first:
				first = false
				f.start()
			await f.wait(1.0)

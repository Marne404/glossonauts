extends RefCounted
## Standbilder aus der Sicht der Spielfigur (mit HUD=1: Wort, Schilder, Karte), je Einstellung eine Sekunde.
##   HUD=1 SHOTS="Küche,Garten" FPS=1 COLS=3 W=640 tools/film.sh bild        SKIN=3 andere Hautfarbe der eigenen Hände
## Zeile: [Name, Raum, Ort, Blick (Raumkoordinaten), {hold, state, mission}]

const Rooms := preload("res://scripts/rooms.gd")
const Scout := preload("res://scripts/scout/scout.gd")

const SHOTS := [
	["Küche Eingang", "kitchen", Vector3(0, 0, 3.0), Vector3(0, 1.0, -2.0)],
	["Küche Fliesen nah", "kitchen", Vector3(0.5, 0, -2.6), Vector3(0.5, 1.2, -4.0)],
	["Küche Fenster", "kitchen", Vector3(-1.5, 0, 0.5), Vector3(4.0, 0.6, 2.0)],
	["Küche Tisch", "kitchen", Vector3(0, 0, 1.6), Vector3(0, 0.8, 0.4), {"hold": "gala"}],
	["Küche Spüle", "kitchen", Vector3(0.3, 0, -2.5), Vector3(0.3, 0.9, -3.4), {"hold": "milo"}],
	["Küche Herd", "kitchen", Vector3(2.6, 0, -2.2), Vector3(3.3, 0.9, -3.5), {"hold": "tigani"}],
	["Küche Kühlschrank", "kitchen", Vector3(-2.2, 0, -1.6), Vector3(-2.6, 1.2, -3.6)],
	["Garten zum Haus", "garden", Vector3(2.0, 0, 1.0), Vector3(1.0, 1.2, -6.0)],
	["Garten Hauswand", "garden", Vector3(-3.6, 0, -3.0), Vector3(-5.0, 1.0, -6.0), {"hold": "potistiri"}],
	["Garten Schatten Hand", "garden", Vector3(3.2, 0, -0.2), Vector3(4.9, 0.6, 1.0), {"hold": "kalathi"}],
	["Garten Sonne Hand", "garden", Vector3(-2.6, 0, 1.4), Vector3(-4.3, 0.2, 1.0), {"hold": "sporoi"}],
	["Garten Erde", "garden", Vector3(-3.4, 0, 1.6), Vector3(-4.3, 0.1, 3.1), {"mission": 1}],
	["Garten Blumen", "garden", Vector3(-3.0, 0, 1.3), Vector3(-4.3, 0.2, 0.2), {"mission": 0}],
	["Garten Weg", "garden", Vector3(1.6, 0, -4.4), Vector3(3.0, 0.4, 0.0)],
	["Garten Hund", "garden", Vector3(4.0, 0, -1.9), Vector3(5.4, 0.4, -2.8)],
	["Bad Zahnbürste", "bathroom", Vector3(0.7, 0, -1.5), Vector3(0.0, 1.1, -2.6), {"hold": "odontovourtsa", "mission": 1}],
	["Bad Kamm", "bathroom", Vector3(0.7, 0, -1.5), Vector3(0.0, 1.1, -2.6), {"hold": "xtena", "mission": 3}],
	["Bad nah", "bathroom", Vector3(0.45, 0, -1.2), Vector3(0.05, 1.3, -2.0), {"mission": 0}],
	["Bett", "bedroom", Vector3(0.9, 0, 0.9), Vector3(-0.9, 0.4, 2.6), {"mission": 2}],
	["Schlafzimmer", "bedroom", Vector3(2.8, 0, -1.0), Vector3(-2.0, 0.9, -1.0)],
	["Schrank", "bedroom", Vector3(-1.0, 0, -2.0), Vector3(-1.05, 1.0, -3.6), {"state": {"wardrobe": 1}}],
	["Wohnzimmer Tür", "living", Vector3(2.4, 0, 2.6), Vector3(-1.3, 0.9, -1.0)],
	["Wohnzimmer Regal", "living", Vector3(-2.5, 0, -1.6), Vector3(-3.7, 1.35, -1.9)],
	["Wohnzimmer Fenster auf", "living", Vector3(-1.0, 0, 1.9), Vector3(-2.6, 1.7, 4.0), {"state": {"window": 1}}],
	["Wohnzimmer nah", "living", Vector3(0.0, 0, -0.9), Vector3(-0.8, 1.2, -1.6), {"mission": 0}],
]


func run(f) -> void:
	var names := OS.get_environment("SHOTS").split(",", false)
	if OS.has_environment("SKIN"):
		f.k.player.set_look(Scout.SKIN_COLORS[int(OS.get_environment("SKIN"))], Scout.OUTFIT_COLORS[2])
	var first := true
	var n := 0
	for s: Array in SHOTS:
		if not names.is_empty() and not Array(names).any(func(t): return str(s[0]).contains(t)):
			continue
		var opt: Dictionary = s[4] if s.size() > 4 else {}
		var c := Rooms.center(s[1])
		if s[1] != "kitchen":
			f.k.player.global_position = c + s[2]
			await f.process_frame
			f.h.pick_mission(s[1], int(opt.get("mission", 0)))
			for t in opt.get("state", {}):
				f.h.state[s[1]][t] = opt["state"][t]
		f.player(c + s[2], c + s[3])
		f.player_view()
		if opt.has("hold"):
			await f.hold(opt["hold"])
		else:
			var uid: int = f.k.held_by(f.k.my_id)
			if uid:
				f.k._remove_item(uid)
		if first:
			# das erste Bild darf sich erst beruhigen
			await f.wait(1.5)
			first = false
			f.start()
		n += 1
		f.mark(s[0])
		var until: int = f._frame0 + n * 60
		while Engine.get_frames_drawn() < until:
			f.player(c + s[2], c + s[3])
			await f.process_frame

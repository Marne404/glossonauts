extends SceneTree
## Eine Klasse über das Netz: Lehrkraft (dieser Prozess) und echte weitere Instanzen als Schüler, dazwischen das Relay.
## Alles startet dieser Test selbst. Nach jeder Handlung wird verglichen, was beide sehen; jedes Bild passt auf beiden Seiten eine
## Wache auf, dass nichts verschwindet, doppelt da ist, unsichtbar in der Luft hängt oder für immer beschäftigt bleibt.
##   tools/test.sh klasse_test                          alles (dauert lange)
##   PART=kueche,tueren tools/test.sh klasse_test       nur diese Teile (Funktionen part_…)
##   ONLY=living/nap PART=auftraege …                   ein Auftrag;  RECIPE=toast PART=kueche …  ein Rezept
##   LAG=150-300 (ms hin und zurück)  STALL=1.5 (Leitung hängt manchmal so lange, Sekunden)
##   LOGS=/ordner behält die Ausgaben der Schüler

const Ing := preload("res://scripts/ingredients.gd")
const Rooms := preload("res://scripts/rooms.gd")
const World := preload("res://scripts/world.gd")
const PARTS := ["kueche", "auftraege", "tueren", "geben", "ball", "spiele", "spaet", "geht", "reset", "gleich", "version", "last"]

const SINK := Vector3(1.1, 0, -2.5)
const BOARD := Vector3(0.1, 0, -2.4)
const STOVE := Vector3(3.0, 0, -2.3)
const TABLE := Vector3(0, 0, 1.75)

var k: Node3D
var h: Node3D
var code := ""
var failed := 0
var role := "host"
var relay := ""
var logs := ""
var pids := []
## Antworten der Schüler: Nummer des Auftrags -> Antwort
var answers := {}
var _n := 0
var _all: FileAccess
## Schüler: Aufträge, die der Reihe nach erledigt werden
var todo := []
## Wache: Kennwort -> seit wann (s); gemeldet wird jedes nur einmal
var since := {}
var told := {}
var t := 0.0
var base_nodes := {}
var roam := -1


func check(label: String, ok: bool) -> bool:
	print(("PASS  " if ok else "FAIL  ") + label)
	if _all != null:
		# (tools/test.sh zeigt nur die ersten Zeilen)
		_all.store_line("%7.1f %s  %s" % [Time.get_ticks_msec() / 1000.0, "PASS" if ok else "FAIL", label])
		_all.flush()
	if not ok:
		failed += 1
	return ok


func wait(s: float) -> void:
	await create_timer(s).timeout


func until(condition: Callable, seconds := 10.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await process_frame
	return condition.call()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[1] == "join":
		role = "join"
		code = args[2]
		await start()
		await pupil()
		return
	logs = OS.get_environment("LOGS")
	if logs == "":
		logs = OS.get_environment("TMPDIR") + "/klasse_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(logs)
	_all = FileAccess.open(logs + "/alles.txt", FileAccess.WRITE)
	var port := 20000 + OS.get_process_id() % 20000
	relay = "ws://127.0.0.1:%d" % port
	ProjectSettings.set_setting("glossonauts/relay_url", relay)
	pids.append(godot("relay", ["-s", "res://tests/test_relay.gd", "--", "--port=%d" % port, "--lag=" + (OS.get_environment("LAG") if OS.has_environment("LAG") else "0-0"),
		"--stall=" + OS.get_environment("STALL"), "--stats=" + logs + "/stats.json"]))
	await wait(1.5)
	code = "ABCD23"
	await start()
	var want := OS.get_environment("PART").split(",", false)
	for p in PARTS:
		if want.is_empty() or want.has(p):
			print("---- ", p)
			await call("part_" + p)
			await everyone_leaves()
	report("Lehrkraft", told.keys())
	for pid in pids:
		OS.kill(pid)
	for f in DirAccess.get_files_at(logs):
		if f.ends_with(".log"):
			var text := FileAccess.get_file_as_string(logs + "/" + f)
			var bad := []
			var lines := text.split("\n")
			for i in lines.size():
				if lines[i].contains("SCRIPT ERROR") or lines[i].contains("Parse Error"):
					bad.append(lines[i] + " " + (lines[i + 1].strip_edges() if i + 1 < lines.size() else ""))
			check("%s ohne Fehler im Protokoll %s" % [f, bad.slice(0, 4)], bad.is_empty())
	print("ALLES OK" if failed == 0 else "%d FEHLER (Protokolle: %s)" % [failed, logs])
	quit(1 if failed else 0)


func godot(name: String, args: Array) -> int:
	return OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", "%s/%s.log" % [logs, name]] + args)


func start() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await process_frame
	await process_frame
	h = k.house
	k.People.save_path = "user://klasse_%s_%d.cfg" % [role, OS.get_process_id()]
	k.People.save_mine({})
	if role == "join":
		k._load_my_look()
	process_frame.connect(watch)
	if role == "host":
		k.online_role = "host"
		k.room_code = code
		k.net.message.connect(func(from, d): if d.has("t"): answers[int(d["t"][0])] = d["t"][1])
		k.net.open(code, true)
		await until(func(): return k.net.online())
		for key in Rooms.ROOMS:
			h.unlocked[key] = true
		await wait(0.5)
		for c in k.get_children():
			base_nodes[c.get_instance_id()] = true
	else:
		k.net.message.connect(func(_from, d): if d.has("t"): todo.append(d["t"]))
		var go := OS.get_environment("GO")
		if go != "":
			await until(func(): return FileAccess.file_exists(go), 900.0)
		k.join_online(code)


# ---------------------------------------------------------------- Schüler: tut, was der Test sagt

func pupil() -> void:
	var had_class := false
	var said := ""
	while true:
		await process_frame
		had_class = had_class or k.net.online()
		if k.hud.feedback.text != said:
			said = k.hud.feedback.text
			print("SAGT: ", said)
		if k.net.socket == null and k.online_role == "" and k.hud.menu.visible and had_class and OS.get_environment("STAY") == "":
			print("WIEDER ALLEIN: ", k.hud.menu_status.text, " Dinge ", k.items.size(), " Gestell ", k.rack)
			await wait(0.3)
			quit(0)
			return
		if roam >= 0:
			var a := t * 0.9 + roam
			k.player.global_position = Vector3(cos(a) * 2.6, 0, 1.6 + sin(a) * 1.5)
			k.player.rotation.y = -a
			k.player.pitch = sin(t) * 0.4
		while not todo.is_empty():
			var job: Array = todo.pop_front()
			var out: Variant = null
			match str(job[1]):
				"req":
					k.request(str(job[2]), job[3])
				"at":
					k.player.global_position = k._vec(job[2], 0)
					k.player.rotation.y = float(job[3])
				"see":
					out = see()
				"told":
					out = told.keys()
				"get":
					var e := Expression.new()
					var err := e.parse(str(job[2]), ["k", "h", "me"])
					out = e.execute([k, h, k.my_id]) if err == OK else e.get_error_text()
				"mark":
					base_nodes = {}
					for c in k.get_children():
						base_nodes[c.get_instance_id()] = true
				"roam":
					roam = int(job[2])
				"click_door":
					click_door(int(job[2]))
				"click":
					k._interact({"collider": h.rooms[job[2]].things[job[3]], "position": h._place_of(job[2], job[3])})
				"crash":
					OS.kill(OS.get_process_id())
				"leave":
					k.net.close()
					await wait(0.2)
					quit(0)
					return
			k.net.send({"t": [job[0], out]}, 1)


## Den Schüler etwas tun lassen; kommt zurück, wenn er es getan hat (und der Host den Wunsch bekommen hat).
func ask(id: int, what: Array, seconds := 12.0) -> Variant:
	_n += 1
	var n := _n
	k.net.send({"t": [n] + what}, id)
	if not await until(func(): return answers.has(n) or not k.peers.has(id), seconds):
		check("Schüler %d antwortet auf %s" % [id, what], false)
	return answers.get(n)


## Ein Schüler kommt dazu; Ergebnis: seine Nummer
func joins(wait_for := true) -> int:
	var before: Array = k.peers.keys()
	pids.append(godot("schueler_%d" % pids.size(), ["-s", "res://tests/klasse_test.gd", "--", "--relay=" + relay, "join", code]))
	if not wait_for:
		return 0
	if not await until(func(): return k.peers.size() > before.size(), 40):
		check("Schüler kommt dazu", false)
		return 0
	for id in k.peers:
		if not before.has(id):
			return id
	return 0


func everyone_leaves() -> void:
	for id in k.peers.keys():
		var got = await ask(id, ["told"])
		report("Schüler %d" % id, got if got is Array else [])
		k.net.send({"t": [0, "leave"]}, id)
	await until(func(): return k.peers.is_empty())
	await wait(0.6)
	k.reset()
	k.request("recipe", 0)
	await wait(0.4)


var _reported := {}
func report(who: String, list: Array) -> void:
	for text in list:
		if not _reported.has(who + text):
			_reported[who + text] = true
			check("Wache %s: %s" % [who, text], false)


# ---------------------------------------------------------------- Wer was tut: `who` = 1 (Lehrkraft) oder Nummer eines Schülers

func act(who: int, action: String, value: Variant = null) -> void:
	if who == 1:
		k.request(action, value)
	else:
		await ask(who, ["req", action, value])


func stand(who: int, at: Vector3, look := Vector3.INF) -> void:
	at.y = 0.0
	var yaw := 0.0
	if look != Vector3.INF:
		yaw = atan2(at.x - look.x, at.z - look.z)
	if who == 1:
		k.player.global_position = at
		k.player.rotation.y = yaw
	else:
		await ask(who, ["at", [at.x, at.y, at.z], yaw])
		await until(func(): return not k.peers.has(who) or k.peers[who]["pos"].distance_to(at) < 0.1, 5)


func held(who: int) -> String:
	var uid: int = k.held_by(who)
	return k.items[uid]["id"] if uid else ""


func free_hand(who: int) -> bool:
	var uid: int = k.held_by(who)
	return uid != 0 and not k.items[uid]["busy"]


func find(id: String) -> int:
	for uid in k.items:
		if k.items[uid]["id"] == id:
			return uid
	return 0


func door(word: String) -> int:
	for i in k.world.doors.size():
		if k.world.doors[i]["name"] == word:
			return i
	return -1


func set_door(who: int, i: int, open: bool) -> void:
	if k.world.doors[i]["is_open"] != open:
		await act(who, "door", i)
		await until(func(): return k.world.doors[i]["is_open"] == open, 3)
		await wait(0.5)


## In die Hand nehmen: hat es jemand anderes, gibt er es; liegt es irgendwo, wird es aufgehoben.
func grab(who: int, id: String) -> bool:
	if held(who) == id:
		return true
	if held(who) != "":
		var p: Vector3 = k._player_pos(who)
		var to := Rooms.clamp_to_room(p + Vector3(0.5, 0.02, 0.5), Rooms.room_at(p), 0.5)
		await act(who, "place", [to.x, to.y, to.z])
		await until(func(): return held(who) == "", 3)
	var uid := find(id) if Ing.is_single(id) else 0
	if uid and k.items[uid]["holder"] != 0:
		var other: int = k.items[uid]["holder"]
		await until(func(): return not k.items.has(uid) or not k.items[uid]["busy"], 5)
		await act(other, "player", who)
	elif uid:
		await until(func(): return not k.items.has(uid) or not k.items[uid]["busy"], 5)
		await act(who, "pick" if k.items.has(uid) else "take", uid if k.items.has(uid) else id)
	else:
		await act(who, "take", id)
	return await until(func(): return held(who) == id and free_hand(who), 4)


# ---------------------------------------------------------------- Was man sieht

## Alles, was bei Lehrkraft und Schülern gleich sein muss, flach als Kennwort -> Text oder Zahlen (Ort)
func see() -> Dictionary:
	var out := {}
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		var inside: Array = it["in"].keys()
		inside.sort()
		out["ding %s %s" % [uid, it["id"]]] = "Hand %s, geschnitten %s, gewaschen %s, gar %s, darin %s, beschäftigt %s, gekocht %d" % [
			it["holder"], it["cut"], it["washed"], it["cooked"], inside, it["busy"], int(it["cook"] * 10.0)]
		var node: Node3D = it["node"]
		if it["holder"] == 0 and not it["busy"]:
			out["ort %s %s" % [uid, it["id"]]] = [node.global_position.x, node.global_position.y, node.global_position.z]
		out["aussehen %s %s" % [uid, it["id"]]] = "%s, geführt %s, Wort %s, Schaden %s" % [it["visual"].visible, it.has("led") or it.has("below") or it.has("fly"),
			node.get_meta("label"), snappedf((it["visual"] as Node3D).scale.x / float(it.get("vs", 1.0)), 0.25)]
	for i in k.world.doors.size():
		out["tür %d %s" % [i, k.world.doors[i]["name"]]] = str(k.world.doors[i]["is_open"])
	out["gericht"] = sorted(k.done)
	out["gericht zu sehen"] = "%s %s" % [k.bowl_contents.visible, k.bowl_contents.scale.snapped(Vector3.ONE * 0.1)]
	out["schritte"] = sorted(k.steps)
	out["rezept"] = "%d %s" % [k.recipe_i, k.competitive]
	out["gestell"] = str(k.rack.map(func(v): return v == 0))
	out["tauziehen"] = str(k.tug.is_empty())
	out["arbeit"] = "waschen %d, rühren %s, anrichten %s" % [k.wash_fx.jobs.size(), k.mixing.running(), k.serving.active()]
	var b: Dictionary = h.block()
	for key in h.rooms:
		out["raum " + key] = JSON.stringify([sorted(b["s"][key]), b["m"][key][0], b["m"][key][1], sorted(h.steps[key]), b["n"][key]])
		var f = h.fx.get(key)
		out["animation " + key] = "%s %s" % [f.m["key"] if f != null else "-", h._fx_seen.get(key, {}).get("done")]
		var node: Node3D = h.npcs[key]["node"]
		if (h.rooms[key] as Node3D).visible:
			out["figur " + key] = [node.position.x, node.position.y, node.position.z]
			out["haltung " + key] = "%s, wartet %s, hält %s, Satz %s, Ding %s" % [h.npcs[key]["motion"].posture, h.npcs[key]["motion"].settled, h.npcs[key]["visual_id"], h.npcs[key]["wish"].text, f.prop_id if f != null else ""]
	out["suchspiel"] = JSON.stringify([b["hd"], h.hide_text(), "%s %d tanzt %s" % [h.teddy.room(), h.teddy._i, h.teddy.dancing()]])
	out["puzzle"] = JSON.stringify(b["pz"])
	out["offen"] = str(sorted(h.unlocked))
	var names := {}
	for id in k.peers.keys() + [k.my_id]:
		names[str(id)] = k._look_of(id)["name"]
	out["leute"] = sorted(names)
	var gone := []
	for id in k.source_looks:
		if Ing.is_single(id) and not (k.source_looks[id] as Node3D).visible:
			gone.append(id)
	out["vorrat leer"] = str(gone)
	return out


func sorted(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort()
	return ", ".join(PackedStringArray(keys.map(func(x): return "%s=%s" % [x, str(d[x]).trim_suffix(".0")])))


func differs(a: Dictionary, b: Dictionary) -> Array:
	var out := []
	for key in a.keys() + b.keys():
		if a.has(key) and b.has(key):
			if a[key] is Array:
				if k._vec(a[key], 0).distance_to(k._vec(b[key], 0)) > (0.03 if key.begins_with("ort") else 0.25):
					out.append("%s: %s | %s" % [key, a[key], b[key]])
			elif str(a[key]) != str(b[key]):
				out.append("%s: %s | %s" % [key, a[key], b[key]])
		elif not (key.begins_with("figur") or key.begins_with("haltung")) and not out.has(key + " nur auf einer Seite"):
			out.append(key + " nur auf einer Seite")
	return out


## Sehen alle dasselbe? (bis zu `seconds` Zeit, bis es sich beruhigt hat)
func same(label: String, seconds := 6.0) -> bool:
	var bad := []
	for id in k.peers.keys():
		var end := Time.get_ticks_msec() + int(seconds * 1000)
		while true:
			var theirs = await ask(id, ["see"])
			bad = differs(see(), theirs) if theirs is Dictionary else ["keine Antwort"]
			if bad.is_empty() or Time.get_ticks_msec() > end:
				break
			await wait(0.15)
		if not bad.is_empty():
			return check("%s: Lehrkraft und Schüler %d sehen dasselbe %s" % [label, id, bad.slice(0, 6)], false)
	return check("%s: alle sehen dasselbe" % label, true)


## Nichts darf übrig bleiben: Knoten, die seit dem Anfang dazugekommen sind (ohne Dinge und Figuren)
func leftovers() -> Array:
	var out := []
	var known := {}
	for uid in k.items:
		known[k.items[uid]["node"].get_instance_id()] = true
	for id in k.peers:
		known[k.peers[id]["scout"].get_instance_id()] = true
	for c in k.get_children():
		if not base_nodes.has(c.get_instance_id()) and not known.has(c.get_instance_id()):
			out.append("%s %s" % [c.get_class(), c.get_script().resource_path.get_file() if c.get_script() != null else c.name])
	return out


# ---------------------------------------------------------------- Wache (jedes Bild, auf jeder Seite)

func late(what: String, on: bool, seconds: float) -> void:
	if not on:
		since.erase(what)
	elif not since.has(what):
		since[what] = t
	elif t - since[what] > seconds and not told.has(what):
		told[what] = true
		print("WACHE %.1f  %s" % [t, what])


func watch() -> void:
	t = Time.get_ticks_msec() / 1000.0
	if k == null or h == null or not is_instance_valid(k):
		return
	var singles := {}
	var seen := {}
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		var name := "%s(%d)" % [it["id"], uid]
		var node: Node3D = it["node"]
		seen[name] = true
		late("%s bleibt beschäftigt" % name, it["busy"], 9.0)
		late("%s gehört jemandem, den es nicht gibt" % name, it["holder"] != 0 and not k._present(it["holder"]) and not it["busy"], 1.5)
		var hidden: bool = h.fx_hides.has(it["id"])
		late("%s ist unsichtbar" % name, h.sees(node.global_position) and not hidden and (not node.visible or not it["visual"].visible or it["visual"].scale.x < 0.1), 1.5)
		late("%s liegt da und lässt sich nicht nehmen" % name, it["holder"] == 0 and not it["busy"] and not hidden and node.collision_layer == 0, 1.5)
		# (über dem Zaun darf der Ball kurz sein)
		late("%s ist unter dem Boden oder weit weg" % name, node.global_position.y < -0.1 or node.global_position.y > 5.0 or not Rooms.inside(node.global_position), 6.0)
		var p: Vector3 = k._player_pos(it["holder"])
		late("%s ist weit weg von seiner Hand" % name, it["holder"] != 0 and not it["busy"] and k._present(it["holder"])
			and Vector2(p.x - node.global_position.x, p.z - node.global_position.z).length() > 1.4, 2.0)
		if it["holder"] == 0 and not it["busy"]:
			late("%s wird noch geführt, obwohl es liegt" % name, it.has("led") or it.has("below") or it.get("wind", 0) != 0, 2.0)
		if Ing.is_single(it["id"]):
			late("%s gibt es doppelt" % it["id"], singles.has(it["id"]), 0.5)
			singles[it["id"]] = true
	for w in since.keys():
		if w.contains("(") and not seen.has(w.get_slice(" ", 0)):
			since.erase(w)
	for key in h.fx_hides:
		# (steht niemand im Raum, ruht die Animation dort)
		late("%s bleibt versteckt" % key, (h.rooms[str(Ing.ITEMS[key].get("room", "living"))] as Node3D).visible, 12.0)
	for w in since.keys():
		if w.ends_with("bleibt versteckt") and not h.fx_hides.has(w.get_slice(" ", 0)):
			since.erase(w)
	late("jemand hält zwei Dinge", two_in_hand(), 0.3)
	late("das Gericht bleibt unsichtbar", not k.bowl_contents.visible, 6.0)
	late("Anrichten hört nicht auf", k.serving.active(), 7.0)
	late("Rühren hört nicht auf", k.mixing.running(), 7.0)
	late("Tauziehen hört nicht auf", not k.tug.is_empty(), 8.0)


func two_in_hand() -> bool:
	var who := {}
	for uid in k.items:
		var w: int = k.items[uid]["holder"]
		if w != 0:
			if who.has(w):
				return true
			who[w] = true
	return false


# ---------------------------------------------------------------- Küche: jeder Handgriff von beiden, jede Zutat geht einmal von Hand zu Hand

func part_kueche() -> void:
	var a: int = await joins()
	if a == 0:
		return
	await ask(a, ["mark"])
	for i in Ing.RECIPES.size():
		if OS.has_environment("RECIPE") and Ing.RECIPES[i]["key"] != OS.get_environment("RECIPE"):
			continue
		await cook(i, [1, a] if i % 2 == 0 else [a, 1])


func cook(ri: int, who: Array) -> void:
	k.request("recipe", ri)
	var rec: Dictionary = k.recipe()
	var n := 0
	var party := ""
	for i in rec["steps"].size():
		var step: Dictionary = rec["steps"][i]
		match step["do"]:
			"wash", "cut":
				continue
			"put":
				if step["to"] != "dish" and find(step["to"]) == 0:
					var c: int = who[n % 2]
					await stand(c, Vector3(-0.55, 0, -2.4))
					check("%s: %s holt %s" % [rec["key"], c, step["to"]], await grab(c, step["to"]))
					await act(c, "place", [-0.55, 0.92, -3.3])
					await until(func(): return held(c) == "" and not k.items[find(step["to"])]["busy"], 3)
				for id in step["items"]:
					n += 1
					await add(rec, id, step["to"], who[n % 2], who[(n + 1) % 2])
			"set", "cook", "serve", "mix":
				n += 1
				var c: int = who[n % 2]
				var o: int = who[(n + 1) % 2]
				match step["do"]:
					"set":
						await stand(c, STOVE)
						await grab(c, step["tool"])
						var spot: Vector3 = World.BURNERS[0] if step["at"] == "hob" else World.OVEN_SPOT
						if step["at"] == "oven":
							await set_door(o, k.world.oven_flap, true)
						await act(c, "place", [spot.x, spot.y, spot.z])
						await until(func(): return k.steps.has(str(i)), 4)
						if step["at"] == "oven":
							await wait(0.6)
							await set_door(c, k.world.oven_flap, false)
					"cook":
						await set_door(c, k.world.switches[step["at"]], true)
						await until(func(): return k.steps.has(str(i)), 12)
						await set_door(o, k.world.switches[step["at"]], false)
					"serve":
						await stand(c, STOVE)
						if step["tool"] == "tapsi":
							await set_door(o, k.world.oven_flap, true)
						await grab(c, step["tool"])
						await stand(c, TABLE, World.BOWL_POS)
						await act(c, "bowl")
						await until(func(): return k.steps.has(str(i)), 5)
						await wait(0.5)
						await until(func(): return free_hand(c), 4)
						await act(c, "place", [1.2, 0.02, 2.0])
						await until(func(): return held(c) == "", 3)
					"mix":
						await stand(c, TABLE, World.BOWL_POS)
						await grab(c, "koutali")
						await act(c, "bowl")
						await until(func(): return k.steps.has(str(i)), 5)
						await until(func(): return free_hand(c), 4)
						await act(c, "place", [-1.2, 0.02, 2.0])
						await until(func(): return held(c) == "", 3)
				check("%s: Schritt „%s“ von %d" % [rec["key"], step["text"], c], k.steps.get(str(i), 0) == c or step["do"] == "cook" and k.steps.has(str(i)))
				await same("%s „%s“" % [rec["key"], step["text"]])
	check("%s fertig" % rec["key"], k._current_step() < 0)
	check("%s: Karte mit Lob beim Schüler: %s" % [rec["key"], party], await until_there(who.max(), "k.hud.celebrate_text.text", rec["done"]))
	await wait(1.0)
	await same("%s am Ende" % rec["key"], 9.0)


func until_there(who: int, what: String, want: Variant, seconds := 5.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var got: Variant
	while Time.get_ticks_msec() < end:
		got = await ask(who, ["get", what])
		if str(got) == str(want):
			return true
		await wait(0.1)
	print("      bei %d: %s = %s (erwartet %s)" % [who, what, got, want])
	return false


## Eine Zutat: a nimmt sie und wäscht, gibt sie b, b schneidet, legt sie ab, a gibt sie hinein.
func add(rec: Dictionary, id: String, to: String, a: int, b: int) -> void:
	var name := "%s/%s" % [rec["key"], id]
	await stand(a, SINK)
	await stand(b, BOARD)
	if not check("%s: %d nimmt es" % [name, a], await grab(a, id)):
		return
	var uid: int = k.held_by(a)
	if Ing.wash_needed(rec, id):
		await set_door(b, door("η βρύση"), true)
		await act(a, "wash")
		check("%s: %d wäscht" % [name, a], await until(func(): return k.items.has(uid) and k.items[uid]["washed"] and not k.items[uid]["busy"], 4))
		await same(name + " gewaschen")
		await set_door(a, door("η βρύση"), false)
	if Ing.needs_cut(id):
		await act(a, "player", b)
		check("%s: %d gibt es %d" % [name, a, b], await until(func(): return k.held_by(b) == uid, 3))
		await act(b, "cut")
		check("%s: %d schneidet" % [name, b], await until(func(): return k.items.has(uid) and k.items[uid]["cut"] and not k.items[uid]["busy"], 5))
		await same(name + " geschnitten")
		await stand(b, TABLE, World.BOWL_POS)
		await act(b, "place", [0.45, 0.76, 0.75])
		await until(func(): return k.items.has(uid) and k.items[uid]["holder"] == 0 and not k.items[uid]["busy"], 3)
		await same(name + " abgelegt")
		await stand(a, TABLE + Vector3(0.6, 0, 0))
		await act(a, "pick", uid)
		await until(func(): return k.held_by(a) == uid, 3)
	if to == "dish":
		await stand(a, TABLE, World.BOWL_POS)
		await act(a, "bowl")
	else:
		var v := find(to)
		var at: Vector3 = k.items[v]["node"].global_position
		await stand(a, Vector3(at.x, 0, at.z + 1.0), at)
		await act(a, "into", v)
	var si := Ing.find_step(rec, "put", id, to)
	check("%s: %d gibt es hinein" % [name, a], await until(func(): return k.steps.get("%d:%s" % [si, id], 0) == a, 5))
	await until(func(): return not k.items.has(uid), 4)
	await same(name + " drin")


# ---------------------------------------------------------------- Alle Aufträge, die Schritte abwechselnd

func part_auftraege() -> void:
	var a: int = await joins()
	if a == 0:
		return
	await ask(a, ["mark"])
	var only := OS.get_environment("ONLY")
	for key in h.rooms:
		for i in Rooms.missions(key).size():
			var name: String = "%s/%s" % [key, Rooms.missions(key)[i]["key"]]
			if only != "" and not name.contains(only):
				continue
			await mission(key, i, [1, a] if i % 2 == 0 else [a, 1])


func place_by(key: String, what: String, side: float) -> Vector3:
	var at: Vector3 = h._place_of(key, what)
	var mid := Rooms.center(key)
	var to := Vector3(at.x, 0, at.z).move_toward(mid, 1.1)
	var across := (mid - Vector3(at.x, 0, at.z)).normalized().cross(Vector3.UP)
	return Rooms.clamp_to_room(to + across * side * 0.45, key, 0.4)


func mission(key: String, i: int, who: Array, upto := 99) -> bool:
	var m: Dictionary = Rooms.missions(key)[i]
	var name := "%s/%s" % [key, m["key"]]
	k.request("mission", [key, i])
	for x in who.size():
		await stand(who[x], Rooms.center(key) + Vector3(0.5 - x, 0, 0.3))
	await same(name + " beginnt")
	for si in mini(m["steps"].size(), upto):
		var s: Dictionary = m["steps"][si]
		var a: int = who[si % who.size()]
		var other: int = who[(si + 1) % who.size()]
		if h.finished[key] or h._current_step(key) != si:
			return check("%s: Schritt %d ist dran (dran ist %d)" % [name, si, h._current_step(key)], false)
		var thing: String = Rooms.step_things(s)[0] if s.has("thing") else ""
		if thing == "apples":
			await stand(a, place_by(key, "tree", 1.0))
			await stand(other, place_by(key, "tree", -1.0))
		elif thing != "" and not Ing.ITEMS.has(thing):
			await stand(a, place_by(key, thing, 1.0), h._place_of(key, thing))
			await stand(other, place_by(key, thing, -1.0), h._place_of(key, thing))
		var it := Rooms.step_items(s)
		match s["do"]:
			"take":
				await grab(a, it[0])
			"throw":
				await grab(a, it[0])
				await act(a, "throw", [0.0, 0.2, -1.0])
			"set":
				if thing == "tv":
					await grab(a, "tilekontrol")
					await act(a, "use", key + ("/tv" if si == 1 else "/movie2"))
				elif thing == "apples":
					await grab(a, "kalathi")
					for n in 3:
						# der Korb geht zwischendurch zum anderen
						var p: int = a if n % 2 == 0 else other
						await grab(p, "kalathi")
						await act(p, "use", key + "/tree")
						await until(func(): return int(h.state[key]["apples"]) == n + 1 and not h.tree.busy(), 5)
				else:
					for n in 12:
						if not (s["is"] as Array).has(int(h.state[key][thing])):
							await act(who[n % 2], "use", key + "/" + thing)
							await wait(0.15)
			"use":
				if s.has("items"):
					for id in s["items"]:
						var p: int = who[(s["items"] as Array).find(id) % 2]
						await grab(p, id)
						await act(p, "use", key + "/" + thing)
						await until(func(): return h.steps[key].has("%d:%s" % [si, id]), 6)
				elif Ing.ITEMS.has(thing):
					await grab(a, it[0])
					await act(a, "take", thing)
				else:
					if not it.is_empty():
						await grab(a, it[0])
					elif held(a) != "":
						await act(a, "player", other)
						if held(a) != "":
							var p: Vector3 = k._player_pos(a)
							await act(a, "place", [p.x, 0.02, p.z + 0.4])
						await until(func(): return held(a) == "", 3)
					await act(a, "use", key + "/" + thing)
		if not await until(func(): return h.finished[key] or h._current_step(key) != si, 8):
			return check("%s: Schritt „%s“ von %d (beim Host: %s)" % [name, s["text"], a, k.hud.feedback.text], false)
		await same("%s „%s“" % [name, s["text"]], 9.0)
	if upto < m["steps"].size():
		return true
	check("%s geschafft" % name, h.finished[key])
	for x in who:
		await stand(x, Rooms.center(key) + Vector3(0.4 if x == 1 else -0.4, 0, 0))
	check("%s: Lob beim Schüler" % name, await until_there(who.max(), "k.hud.celebrate_text.text", m["done"], 10))
	check("%s: Lob bei der Lehrkraft" % name, await until(func(): return k.hud.celebrate_text.text == m["done"], 10))
	await wait(1.0)
	return await same(name + " am Ende", 12.0)


# ---------------------------------------------------------------- Türen und Schalter

func part_tueren() -> void:
	var a: int = await joins()
	if a == 0:
		return
	await ask(a, ["mark"])
	for i in k.world.doors.size():
		var d: Dictionary = k.world.doors[i]
		var name := "Tür %d „%s“" % [i, d["name"]]
		var at: Vector3 = d["nodes"][0]["node"].global_position
		var spot := Rooms.clamp_to_room(Vector3(at.x, 0, at.z).move_toward(Rooms.center(Rooms.room_at(at)), 1.2), Rooms.room_at(at), 0.4)
		await stand(a, spot, at)
		await stand(1, spot + Vector3(0.3, 0, 0.3), at)
		var was: bool = d["is_open"]
		await act(a, "door", i)
		check("%s: der Schüler öffnet" % name, await until(func(): return d["is_open"] != was, 3))
		await same(name + " offen")
		await leaf_same(a, i, name)
		await act(1, "door", i)
		await same(name + " zu")
		await leaf_same(a, i, name)
	# --- verschlossen
	h.unlocked.erase("garden")
	h.unlocked.erase("bathroom")
	k.house_changed("")
	var g: int = h.room_door["garden"]
	await same("Garten verschlossen")
	await stand(a, Vector3(2, 0, 11.6), Vector3(2, 0, 13))
	await act(a, "door", g)
	await wait(0.6)
	check("verschlossene Tür bleibt für den Schüler zu", not k.world.doors[g]["is_open"])
	check("er liest, was zu tun ist", await until_there(a, "k.hud.feedback.text", "Η πόρτα είναι κλειδωμένη."))
	await act(1, "door", g)
	await same("Lehrkraft schließt auf")
	check("beim Schüler ist aufgeschlossen", await until_there(a, "h.unlocked.has('garden')", true))
	await act(a, "door", g)
	await wait(0.5)
	check("jetzt darf er sie bewegen", not k.world.doors[g]["is_open"])
	# --- eine Tür fällt zu, während jemand darin steht
	await set_door(1, g, true)
	await stand(a, Vector3(2, 0, 12.75))
	await act(1, "door", g)
	await wait(1.0)
	await same("Schüler steht in der Tür")
	h.unlocked["bathroom"] = true
	k.house_changed("")


func leaf_same(a: int, i: int, name: String) -> void:
	if not k.doors_fx.moves(i):
		return
	var end := Time.get_ticks_msec() + 4000
	var mine := []
	var theirs: Variant
	while Time.get_ticks_msec() < end:
		theirs = await ask(a, ["get", "[k.doors_fx._by_door[%d].x, k.doors_fx._by_door[%d].span]" % [i, i]])
		mine = [k.doors_fx._by_door[i].x, k.doors_fx._by_door[i].span]
		if theirs is Array and absf(mine[0] - theirs[0]) < 0.06 and absf(mine[1] - theirs[1]) < 0.01:
			return
		await wait(0.1)
	check("%s: Blatt steht bei beiden gleich %s %s" % [name, mine, theirs], false)


# ---------------------------------------------------------------- Miteinander

func part_geben() -> void:
	var a: int = await joins()
	var b: int = await joins()
	if a == 0 or b == 0:
		return
	await stand(1, Vector3(-1.0, 0, 2.8))
	await stand(a, Vector3(0.2, 0, 2.8))
	await stand(b, Vector3(-0.4, 0, 1.9))
	for pair in [[1, a, "angouri"], [a, 1, "piato"], [a, b, "ladi"], [b, 1, "tigani"], [b, a, "karpouzi"]]:
		var name := "%s von %d an %d" % [pair[2], pair[0], pair[1]]
		await grab(pair[0], pair[2])
		var uid: int = k.held_by(pair[0])
		await act(pair[0], "player", pair[1])
		check(name, await until(func(): return k.held_by(pair[1]) == uid, 3))
		await same(name)
		# Tauziehen: der Geber will es zurück und gewinnt
		await wait(1.6)
		await act(pair[0], "player", pair[1])
		check(name + ": Tauziehen beginnt", not k.tug.is_empty())
		var end := Time.get_ticks_msec() + 6000
		while not k.tug.is_empty() and Time.get_ticks_msec() < end:
			await act(pair[0], "pull")
			await wait(0.1)
		check(name + ": zurückgezogen", await until(func(): return k.held_by(pair[0]) == uid, 1))
		await same(name + " zurück")
		# und noch einmal, diesmal hält der andere fest
		await wait(1.6)
		await act(pair[1], "player", pair[0])
		end = Time.get_ticks_msec() + 6000
		while not k.tug.is_empty() and Time.get_ticks_msec() < end:
			await act(pair[0], "pull")
			await wait(0.1)
		check(name + ": festgehalten", k.held_by(pair[0]) == uid)
		# mitten im Tauziehen weglaufen
		await wait(1.6)
		await act(pair[1], "player", pair[0])
		await stand(pair[1], Vector3(-3.0, 0, -1.0))
		check(name + ": weggelaufen, Tauziehen vorbei", await until(func(): return k.tug.is_empty(), 3))
		await same(name + " nach dem Weglaufen")
		await stand(pair[1], {1: Vector3(-1.0, 0, 2.8), a: Vector3(0.2, 0, 2.8), b: Vector3(-0.4, 0, 1.9)}[pair[1]])
		await act(pair[0], "place", [k._player_pos(pair[0]).x, 0.02, k._player_pos(pair[0]).z + 0.5])
		await until(func(): return held(pair[0]) == "", 2)
	# --- beide geben sich im selben Moment etwas
	await grab(1, "milo")
	await grab(a, "banana")
	k.net.send({"t": [0, "req", "player", 1]}, a)
	k.request("player", a)
	await wait(0.8)
	check("beide geben gleichzeitig: jeder behält seins", held(1) == "milo" and held(a) == "banana")
	await same("beide geben gleichzeitig")
	# --- beide wollen es derselben Person geben
	await grab(b, "milo")
	await act(1, "place", [-1.4, 0.02, 3.2])
	await until(func(): return held(1) == "", 2)
	k.net.send({"t": [0, "req", "player", 1]}, a)
	k.net.send({"t": [0, "req", "player", 1]}, b)
	await wait(1.2)
	check("zwei geben mir zugleich etwas: einer behält seins", held(1) != "" and (held(a) != "") != (held(b) != ""))
	await same("zwei geben zugleich")
	# --- Emotes
	for e in k.EMOTES:
		await act(a, "emote", e[0])
		check("Emote %s des Schülers bei mir zu sehen" % e[0], await until(func(): return k.peers[a]["say"].text == e[1] and k.peers[a]["said"] < 2.0, 2))
		check("… und beim anderen Schüler", await until_there(b, "k.peers[%d]['say'].text" % a, e[1], 3))
		await act(1, "emote", e[0])
		check("… meins beim Schüler", await until_there(a, "k.peers[1]['say'].text", e[1], 3))
	await same("nach den Emotes")
	# --- Aussehen und Name geändert
	k.net.send({"t": [0, "get", "k._on_look_saved({'name': 7, 'skin': 2, 'hat': 1})"]}, a)
	await until(func(): return int(k._look_of(a)["name"]) == 7, 3)
	await same("neuer Name")


# ---------------------------------------------------------------- Ball

func part_ball() -> void:
	var a: int = await joins()
	var b: int = await joins()
	if a == 0 or b == 0:
		return
	k.request("mission", ["garden", 0])
	var from := [Vector3(0, 0, 18), Vector3(-6.8, 0, 20), Vector3(6.8, 0, 21), Vector3(0, 0, 22.8), Vector3(1.8, 0, 14)]
	var aims := [Vector3(0, 0.3, -1), Vector3(-1, 0.9, 0), Vector3(1, 1.1, 0.2), Vector3(0.2, 1.2, 1), Vector3(0.1, 0.1, -1)]
	for i in 15:
		var who: int = [1, a, b][i % 3]
		await stand(who, from[i % 5])
		if held(who) != "bala" and find("bala") and k.items[find("bala")]["holder"] == 0:
			await stand(who, Rooms.clamp_to_room(k.items[find("bala")]["node"].global_position, Rooms.room_at(k.items[find("bala")]["node"].global_position), 0.5))
		if held(who) != "bala" and find("bala") and k.items[find("bala")]["holder"] != 0:
			await stand(k.items[find("bala")]["holder"], from[i % 5] + Vector3(-0.8 if from[i % 5].x > 0 else 0.8, 0, 0))
		check("Wurf %d: %d hat den Ball" % [i, who], await grab(who, "bala"))
		await stand(who, from[i % 5])
		var aim: Vector3 = aims[i % 5]
		await act(who, "throw", [aim.x, aim.y, aim.z])
		if i % 4 == 3:
			# jemand fängt ihn, bevor er liegt
			var c: int = [1, a, b][(i + 1) % 3]
			var uid := find("bala")
			await until(func(): return not k.items[uid]["busy"], 6)
			await act(c, "pick", uid)
			await wait(0.3)
			await same("Wurf %d gefangen" % i)
			continue
		await until(func(): return find("bala") and not k.items[find("bala")]["busy"] and not k.items[find("bala")].has("fly"), 12)
		await same("Wurf %d" % i, 8)
		var at: Vector3 = k.items[find("bala")]["node"].global_position
		check("Wurf %d: der Ball liegt, wo man ihn holen kann %s" % [i, at.snapped(Vector3.ONE * 0.1)], (Rooms.ROOMS["garden"]["rect"] as Rect2).grow(0.1).has_point(Vector2(at.x, at.z)) or Rooms.room_at(at) == "living")
	# --- und in der Küche alles andere werfen
	for id in ["piato", "ntomata", "bol", "angouri"]:
		var who: int = a if id != "bol" else 1
		await stand(who, Vector3(-1.5, 0, 2.5))
		await grab(who, id)
		await act(who, "throw", [0.3, 0.1, -1.0])
		await wait(1.4)
		await same("geworfen: " + id)


# ---------------------------------------------------------------- Teddy und Puzzle

func part_spiele() -> void:
	var a: int = await joins()
	var b: int = await joins()
	if a == 0 or b == 0:
		return
	k.request("hide", true)
	for i in 8:
		var who: int = [a, 1, b][i % 3]
		var room: String = h.hide_game["room"]
		var at: Vector3 = h._bear.global_position
		await stand(who, Rooms.clamp_to_room(Vector3(at.x, 0, at.z).move_toward(Rooms.center(room), 1.0), room, 0.4), at)
		var n: int = h.hide_game["found"].get(who, 0)
		if i % 4 == 3:
			# zwei finden ihn im selben Augenblick: er zählt nur für einen
			var other: int = [a, b][i % 2] if who == 1 else 1
			await stand(other, k._player_pos(who) + Vector3(0.3, 0, 0))
			for w in [other, who]:
				if w == 1:
					k.request("use", room + "/bear")
				else:
					k.net.send({"t": [0, "req", "use", room + "/bear"]}, w)
			var sum := 0
			await wait(0.6)
			for w in h.hide_game["found"]:
				sum += h.hide_game["found"][w]
			check("Teddy %d: zwei zugleich, einmal gezählt (%d)" % [i, sum], sum == i + 1)
		else:
			await act(who, "use", room + "/bear")
			check("Teddy %d: %d findet ihn in %s" % [i, who, room], await until(func(): return int(h.hide_game["found"].get(who, 0)) == n + 1, 3))
		await wait(0.9)
		await same("Teddy %d" % i, 14)
	k.request("hide", false)
	await same("Suchspiel aus")
	# --- Puzzle: alle zugleich
	k.request("puzzle_pick", 1)
	await same("neues Puzzle")
	k.net.send({"t": [0, "get", "k.books.open_puzzle(h.puzzle)"]}, a)
	var tries := 0
	while not h.puzzle["solved"] and tries < 12:
		tries += 1
		var open := range(12).filter(func(x): return h.puzzle["order"][x] != x)
		for j in mini(3, open.size()):
			var x: int = open[j]
			var what := [x, (h.puzzle["order"] as Array).find(x)]
			if j == 0:
				k.request("puzzle", what)
			else:
				k.net.send({"t": [0, "req", "puzzle", what]}, [a, b][j - 1])
		await wait(0.5)
	check("Puzzle gemeinsam gelöst (%d Runden)" % tries, h.puzzle["solved"])
	await same("Puzzle gelöst")
	await ask(b, ["req", "puzzle_pick", 2])
	await same("Schüler nimmt ein neues Bild")
	k.net.send({"t": [0, "get", "k.books.close()"]}, a)


# ---------------------------------------------------------------- Später dazu

## Startet `who` mit etwas und kommt zurück, solange es noch läuft.
func begin_work(what: String, who: int) -> void:
	match what:
		"waschen":
			await stand(who, SINK)
			k.request("recipe", 0)
			await set_door(1, door("η βρύση"), true)
			await grab(who, "ntomata")
			await act(who, "wash")
		"schneiden":
			k.request("recipe", 0)
			await stand(who, BOARD)
			await grab(who, "kremmydi")
			await act(who, "cut")
		"gießen", "streuen", "hineinlegen":
			k.request("recipe", 5 if what != "gießen" else 0)
			k.done.clear()
			k.steps.clear()
			await stand(who, TABLE)
			if what == "gießen":
				# alles davor ist schon getan
				for key in ["0:ntomata", "0:angouri", "1:ntomata", "1:angouri", "1:kremmydi", "2:ntomata", "2:angouri", "2:kremmydi", "3:feta", "3:elies"]:
					k.steps[key] = 1
				for id in ["ntomata", "angouri", "kremmydi", "feta", "elies"]:
					k.done[id] = 1
				k._refresh_bowl()
				await grab(who, "ladi")
			elif what == "streuen":
				for key in ["0:angouri", "1:angouri", "1:skordo", "2:giaourti", "3:angouri", "3:skordo"]:
					k.steps[key] = 1
				for id in ["giaourti", "angouri", "skordo"]:
					k.done[id] = 1
				k._refresh_bowl()
				await grab(who, "alati")
			else:
				await grab(who, "giaourti")
			await act(who, "bowl")
		"rühren":
			k.request("recipe", 3)
			for key in Ing.all_keys(k.recipe()):
				if key != "3":
					k.steps[key] = 1
			for id in k.recipe()["items"]:
				k.done[id] = 1
			k._refresh_bowl()
			await stand(who, TABLE)
			await grab(who, "koutali")
			await act(who, "bowl")
		"braten", "anrichten", "in die Pfanne gießen", "Pfanne abstellen":
			k.request("recipe", 4 if what != "anrichten" else 1)
			if find("tigani"):
				k._remove_item(find("tigani"))
			await stand(who, STOVE)
			await grab(who, "tigani")
			var pan: Dictionary = k.items[find("tigani")]
			if what == "anrichten":
				pan["in"] = {"psomi": 1, "tyri": 1, "salami": 1}
				pan["cooked"] = true
				k._restyle(pan)
				for key in Ing.all_keys(k.recipe()):
					if key != "4":
						k.steps[key] = 1
				await stand(who, TABLE)
				await wait(0.3)
				await act(who, "bowl")
				return
			await act(who, "place", [World.BURNERS[0].x, World.BURNERS[0].y, World.BURNERS[0].z])
			if what == "Pfanne abstellen":
				return
			await until(func(): return k.steps.has("2"), 4)
			if what == "braten":
				pan["in"] = {"ladi": 1, "patata": 1}
				k._restyle(pan)
				for key in ["0:patata", "1:patata", "3:ladi", "4:patata"]:
					k.steps[key] = 1
				k.world.set_door(k.world.switches["hob"], false)
				await act(who, "door", k.world.switches["hob"])
				await wait(1.0)
			else:
				await grab(who, "ladi")
				await act(who, "into", find("tigani"))
		"Blech in den Ofen", "backen":
			k.request("recipe", 2)
			if find("tapsi"):
				k._remove_item(find("tapsi"))
			await stand(who, STOVE)
			await set_door(1, k.world.oven_flap, true)
			await grab(who, "tapsi")
			var tray: Dictionary = k.items[find("tapsi")]
			tray["in"] = {"zymi": 1, "saltsa": 1, "tyri": 1, "salami": 1, "elies": 1}
			k._restyle(tray)
			for key in Ing.all_keys(k.recipe()):
				if not key in ["4", "5", "6"]:
					k.steps[key] = 1
			await act(who, "place", [World.OVEN_SPOT.x, World.OVEN_SPOT.y, World.OVEN_SPOT.z])
			if what == "backen":
				await until(func(): return k.steps.has("4"), 4)
				await set_door(1, k.world.oven_flap, false)
				await act(who, "door", k.world.switches["oven"])
				await wait(1.0)
		"tauziehen":
			var other: int = 1
			await stand(other, Vector3(-1.0, 0, 2.8))
			await stand(who, Vector3(0.2, 0, 2.8))
			await grab(other, "banana")
			await wait(1.6)
			await act(who, "player", other)
		"geben":
			await stand(1, Vector3(-1.0, 0, 2.8))
			await stand(who, Vector3(0.2, 0, 2.8))
			await grab(who, "banana")
			await act(who, "player", 1)
		"werfen", "Ball werfen":
			await stand(who, Vector3(-1.5, 0, 2.5) if what == "werfen" else Vector3(0, 0, 18))
			await grab(who, "milo" if what == "werfen" else "bala")
			await act(who, "throw", [0.2, 0.6, -1.0])
		"halten":
			await stand(who, Vector3(0.2, 0, 2.8))
			await grab(who, "karpouzi")
		"ablegen":
			await stand(who, TABLE)
			await grab(who, "milo")
			await act(who, "place", [0.45, 0.76, 0.75])


const WORK := ["waschen", "schneiden", "gießen", "streuen", "hineinlegen", "rühren", "braten", "anrichten", "in die Pfanne gießen", "Pfanne abstellen",
	"Blech in den Ofen", "backen", "tauziehen", "geben", "werfen", "Ball werfen", "halten", "ablegen"]


## Ein Schüler, der auf Zuruf dazukommt: [Startdatei]
func ready_to_join() -> String:
	var go := "%s/go_%d" % [logs, pids.size()]
	OS.set_environment("GO", go)
	joins(false)
	OS.set_environment("GO", "")
	return go


func let_in(go: String) -> int:
	var before: Array = k.peers.keys()
	FileAccess.open(go, FileAccess.WRITE).store_string("los")
	if not await until(func(): return k.peers.size() > before.size(), 30):
		check("Schüler kommt dazu", false)
		return 0
	for id in k.peers:
		if not before.has(id):
			return id
	return 0


func wanted(list: Array) -> Array:
	var only := OS.get_environment("ONLY")
	return list if only == "" else list.filter(func(w): return str(w).contains(only))


func part_spaet() -> void:
	var a: int = await joins()
	if a == 0:
		return
	var next: String = ready_to_join()
	await wait(5.0)
	for what in wanted(WORK):
		await begin_work(what, a)
		var go := next
		var c: int = await let_in(go)
		if c == 0:
			return
		await same("%s, einer kommt mittendrin dazu" % what, 14)
		next = ready_to_join()
		k.net.send({"t": [0, "leave"]}, c)
		await until(func(): return not k.peers.has(c), 5)
		await clean(a)
		await wait(4.0)
	for m in wanted(["living/cold", "living/games", "living/read", "living/movie", "bedroom/sleepy", "bathroom/shower", "bathroom/hands", "garden/water", "garden/fruit", "garden/dog"]):
		var key: String = m.get_slice("/", 0)
		var i := 0
		while Rooms.missions(key)[i]["key"] != m.get_slice("/", 1):
			i += 1
		await mission(key, i, [a, 1], maxi(1, Rooms.missions(key)[i]["steps"].size() - 1))
		var c: int = await let_in(next)
		if c == 0:
			return
		await stand(c, Rooms.center(key) + Vector3(0, 0, 0.8))
		await same("%s, einer kommt vor dem letzten Schritt dazu" % m, 14)
		next = ready_to_join()
		k.net.send({"t": [0, "leave"]}, c)
		await until(func(): return not k.peers.has(c), 5)
		await clean(a)
		await wait(4.0)
	FileAccess.open(next, FileAccess.WRITE).store_string("los")
	await wait(2.0)


func clean(a: int) -> void:
	await wait(0.3)
	k.reset()
	await wait(0.4)
	check("nach „von vorn“ ist alles weg", k.items.is_empty())
	# Was sich ein Handgriff beim ersten Mal anlegt und behält (Dampf, Tropfen), ist in Ordnung; es darf nur nicht mit jedem Mal mehr werden
	var more := leftovers()
	if more.size() > 45 and not told.has("voll"):
		told["voll"] = true
		check("in der Küche sammeln sich Knoten an: %s" % [more.slice(-20)], false)
	if a:
		await same("von vorn", 8)


# ---------------------------------------------------------------- Einer geht mittendrin

func part_geht() -> void:
	var b: int = await joins()
	if b == 0:
		return
	var n := 0
	for what in wanted(WORK):
		n += 1
		var a: int = await joins()
		if a == 0:
			return
		await begin_work(what, a)
		await wait([0.05, 0.35, 0.8][n % 3])
		var items: int = k.items.size()
		# mal ordentlich, mal reißt die Verbindung einfach ab
		k.net.send({"t": [0, "crash" if n % 2 else "leave"]}, a)
		check("%s: er ist weg" % what, await until(func(): return not k.peers.has(a), 6))
		await wait(3.5)
		check("%s: nichts gehört ihm mehr, nichts ist beschäftigt %s" % [what, k.items.values().map(func(it): return [it["id"], it["holder"], it["busy"]])],
			k.items.values().all(func(it): return it["holder"] != a and not it["busy"]))
		if what in ["waschen", "schneiden", "rühren", "anrichten", "halten", "ablegen", "werfen", "tauziehen", "geben", "Ball werfen", "braten"]:
			check("%s: das Ding ist noch da" % what, k.items.size() == items and items > 0)
		await same("%s, dann gegangen" % what, 8)
		# der Nächste kann alles aufheben
		for uid in k.items.keys():
			if k.items.has(uid) and k.items[uid]["holder"] == 0:
				var at: Vector3 = k.items[uid]["node"].global_position
				await stand(b, Rooms.clamp_to_room(Vector3(at.x, 0, at.z + 0.8), Rooms.room_at(at), 0.5))
				await act(b, "pick", uid)
				var id: String = k.items[uid]["id"]
				check("%s: ein anderer nimmt %s auf" % [what, id], await until(func(): return k.held_by(b) == uid, 2))
				await act(b, "place", [k._player_pos(b).x, 0.02, k._player_pos(b).z])
				await until(func(): return k.held_by(b) == 0, 2)
		await clean(b)
	# --- mitten im Handgriff einer Hausfigur
	for m in wanted(["bathroom/teeth", "bathroom/hands", "garden/water", "garden/plant", "bedroom/dress", "living/read", "garden/fruit"]):
		var a: int = await joins()
		var key: String = m.get_slice("/", 0)
		var i := 0
		while Rooms.missions(key)[i]["key"] != m.get_slice("/", 1):
			i += 1
		var steps: Array = Rooms.missions(key)[i]["steps"]
		var upto := 2 if m != "garden/plant" else 4
		if m in ["living/read", "bathroom/hands", "garden/fruit"]:
			upto = 1
		await mission(key, i, [a], upto)
		var s: Dictionary = steps[upto]
		var thing: String = Rooms.step_things(s)[0]
		var use := thing if thing != "apples" else "tree"
		await stand(a, place_by(key, use, 1.0))
		if not Rooms.step_items(s).is_empty():
			await grab(a, Rooms.step_items(s)[0])
		await act(a, "use", key + "/" + use)
		await wait(0.3)
		k.net.send({"t": [0, "crash"]}, a)
		check("%s: er ist weg" % m, await until(func(): return not k.peers.has(a), 6))
		await wait(4.0)
		check("%s: nichts gehört ihm mehr %s" % [m, k.items.values().map(func(it): return [it["id"], it["holder"], it["busy"]])],
			k.items.values().all(func(it): return it["holder"] != a and not it["busy"]))
		await same("%s, dann gegangen" % m, 9)
		await clean(b)


# ---------------------------------------------------------------- Lehrkraft setzt mittendrin zurück

func part_reset() -> void:
	var a: int = await joins()
	if a == 0:
		return
	await ask(a, ["mark"])
	for what in wanted(WORK):
		for how in ["reset", "recipe", "mode"]:
			await begin_work(what, a)
			await wait({"reset": 0.25, "recipe": 0.6, "mode": 0.1}[how])
			match how:
				"reset":
					k.reset()
				"recipe":
					k.request("recipe", posmod(k.recipe_i + 2, 6))
				"mode":
					k.request("mode", true)
			await wait(3.2)
			var name := "%s, dann %s" % [what, {"reset": "von vorn", "recipe": "anderes Rezept", "mode": "Wettkampf"}[how]]
			check("%s: niemand steckt fest %s" % [name, k.items.values().map(func(it): return [it["id"], it["holder"], it["busy"]])], k.items.values().all(func(it): return not it["busy"]))
			if how != "reset":
				check("%s: das Rezept fängt leer an %s %s" % [name, k.done, k.steps], k.done.is_empty() and k.items.values().all(func(it): return it["in"].is_empty())
					and k.steps.keys().all(func(s): return k.recipe()["steps"][int(s)]["do"] in ["wash", "cut", "set"]))
			await same(name, 8)
			if how == "mode":
				k.request("mode", false)
			k.request("recipe", 0)
			await clean(a)
			var left = await ask(a, ["get", "me"])
			check("%s: der Schüler lebt noch" % name, left != null)
	# --- Auftrag gewechselt, während die Figur etwas bekommt
	for m in wanted(["living/nap", "living/read", "living/games", "living/cold", "bedroom/sleepy", "bedroom/dress", "bathroom/teeth", "bathroom/comb", "garden/dog", "garden/plant", "garden/water"]):
		var key: String = m.get_slice("/", 0)
		var i := 0
		while Rooms.missions(key)[i]["key"] != m.get_slice("/", 1):
			i += 1
		var steps: Array = Rooms.missions(key)[i]["steps"]
		var upto := 0
		while steps[upto]["do"] != "use" or Rooms.step_things(steps[upto])[0] == "odontokrema":
			upto += 1
		for pause in [0.2, 0.7]:
			await mission(key, i, [a], upto)
			await stand(a, place_by(key, Rooms.step_things(steps[upto])[0], 1.0))
			await grab(a, Rooms.step_items(steps[upto])[0])
			await act(a, "use", key + "/" + Rooms.step_things(steps[upto])[0])
			await wait(pause)
			k.request("mission", [key, posmod(i + 1, Rooms.missions(key).size())])
			await wait(2.5)
			check("%s gewechselt nach %.1f s: neuer Auftrag unberührt %s" % [m, pause, h.steps[key]], h.steps[key].is_empty() or h._current_step(key) <= 1)
			await same("%s gewechselt nach %.1f s" % [m, pause], 9)
			await clean(a)


# ---------------------------------------------------------------- Zwei klicken im selben Moment dasselbe an

func both(a: int, b: int, action: String, value: Variant = null) -> void:
	for w in [a, b]:
		if w == 1:
			k.request(action, value)
		else:
			k.net.send({"t": [0, "req", action, value]}, w)


func part_gleich() -> void:
	var a: int = await joins()
	var b: int = await joins()
	if a == 0 or b == 0:
		return
	for pair in [[a, b], [1, a], [a, 1]]:
		await stand(pair[0], Vector3(-0.4, 0, 2.2))
		await stand(pair[1], Vector3(0.5, 0, 2.2))
		both(pair[0], pair[1], "take", "tigani")
		await wait(0.7)
		check("beide nehmen die Pfanne: einer hat sie", (held(pair[0]) == "tigani") != (held(pair[1]) == "tigani") and k.items.size() == 1)
		await same("beide nehmen die Pfanne")
		var w: int = k.items[find("tigani")]["holder"]
		await act(w, "place", [0.0, 0.02, 3.0])
		await until(func(): return held(w) == "" and not k.items[find("tigani")]["busy"], 3)
		both(pair[0], pair[1], "pick", find("tigani"))
		await wait(0.7)
		check("beide heben sie auf: einer hat sie", (held(pair[0]) == "tigani") != (held(pair[1]) == "tigani"))
		await same("beide heben sie auf")
		k.reset()
		await wait(0.5)
		for id in ["feta", "alati", "ladi"]:
			k.request("recipe", 0)
			for key in Ing.all_keys(k.recipe()):
				if not key.ends_with(id):
					k.steps[key] = 1
			for x in k.recipe()["items"]:
				if x != id:
					k.done[x] = 1
			await grab(pair[0], id)
			await grab(pair[1], id)
			both(pair[0], pair[1], "bowl")
			await wait(4.5)
			check("beide geben %s hinein: einmal drin, der andere hat seins noch" % id, k.done.has(id) and (held(pair[0]) == id) != (held(pair[1]) == id))
			await same("beide geben %s hinein" % id)
			k.reset()
			await wait(0.5)
		# --- umrühren
		k.request("recipe", 3)
		for key in Ing.all_keys(k.recipe()):
			if key != "3":
				k.steps[key] = 1
		for id in k.recipe()["items"]:
			k.done[id] = 1
		await grab(pair[0], "koutali")
		await grab(pair[1], "koutali")
		both(pair[0], pair[1], "bowl")
		await wait(3.5)
		check("beide rühren: fertig, beide haben ihren Löffel", k.steps.has("3") and free_hand(pair[0]) and free_hand(pair[1]))
		await same("beide rühren")
		k.reset()
		# --- waschen und schneiden zugleich
		await set_door(1, door("η βρύση"), true)
		k.request("recipe", 3)
		await stand(pair[0], SINK)
		await stand(pair[1], SINK + Vector3(-0.7, 0, 0))
		await grab(pair[0], "milo")
		await grab(pair[1], "fraoula")
		both(pair[0], pair[1], "wash")
		await wait(3.0)
		check("beide waschen zugleich", k.items.values().all(func(it): return it["washed"] and not it["busy"]) and k.items.size() == 2)
		await same("beide waschen")
		await act(pair[1], "place", [0.6, 0.02, -1.5])
		await until(func(): return held(pair[1]) == "", 2)
		await grab(pair[1], "banana")
		both(pair[0], pair[1], "cut")
		await wait(4.5)
		check("beide schneiden zugleich", k.items.values().all(func(it): return not it["busy"]) and k.items.values().filter(func(it): return it["cut"]).size() == 2)
		await same("beide schneiden")
		k.reset()
		await wait(0.5)
		# --- beide wollen dieselbe Tür öffnen: danach ist sie offen
		for i in [0, h.room_door["living"], door("η βρύση"), k.world.oven_flap, k.world.switches["hob"]]:
			var d: Dictionary = k.world.doors[i]
			both_door(pair, i)
			await wait(0.8)
			check("beide öffnen „%s“: offen" % d["name"], d["is_open"])
			await same("beide öffnen „%s“" % d["name"])
			both_door(pair, i)
			await wait(0.8)
			check("beide schließen „%s“: zu" % d["name"], not d["is_open"])
			await same("beide schließen „%s“" % d["name"])
		# --- und denselben Schalter im Haus
		for what in ["living/window", "living/light", "living/radio", "living/console", "bedroom/lamp", "bedroom/wardrobe", "bathroom/tap"]:
			var key: String = what.get_slice("/", 0)
			var id: String = what.get_slice("/", 1)
			await stand(pair[0], place_by(key, id, 1.0))
			await stand(pair[1], place_by(key, id, -1.0))
			await wait(0.3)
			var was: int = h.state[key][id]
			both_click(pair, key, id)
			await wait(0.8)
			check("beide drücken „%s“: umgeschaltet" % what, int(h.state[key][id]) != was)
			await same("beide drücken „%s“" % what)
		k.reset()
		await wait(0.6)


## Wie ein echter Klick: durch _interact, mit dem, was das eigene Bild gerade zeigt
func both_door(pair: Array, i: int) -> void:
	for w in pair:
		if w == 1:
			click_door(i)
		else:
			k.net.send({"t": [0, "click_door", i]}, w)


func both_click(pair: Array, key: String, id: String) -> void:
	for w in pair:
		if w == 1:
			k._interact({"collider": h.rooms[key].things[id], "position": h._place_of(key, id)})
		else:
			k.net.send({"t": [0, "click", key, id]}, w)


func click_door(i: int) -> void:
	for body in k.get_tree().get_nodes_in_group("aim"):
		if str(body.get_meta("kind", "")) == "door" and int(body.get_meta("door", -1)) == i:
			k._interact({"collider": body, "position": (body as Node3D).global_position})
			return
	print("keine Klickfläche für Tür ", i)


# ---------------------------------------------------------------- Andere Ausgabe des Spiels

## Echte andere Ausgaben: Kopien dieses Spiels mit anderer Nummer. ALT=/ordner,/ordner: auch wirklich alte Stände (game/ aus git, importiert)
func part_version() -> void:
	var here := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var dirs := {}
	for v in [int(k.VERSION) - 1, int(k.VERSION) + 1]:
		var dir := "%s/ausgabe_%d" % [logs, v]
		OS.execute("cp", ["-a", "--reflink=auto", here, dir])
		var f := FileAccess.open(dir + "/scripts/kitchen.gd", FileAccess.READ_WRITE)
		var text := f.get_as_text().replace("const VERSION := %d" % k.VERSION, "const VERSION := %d" % v)
		f.resize(0)
		f.seek(0)
		f.store_string(text)
		f.close()
		dirs["Ausgabe %d" % v] = dir
	for dir in OS.get_environment("ALT").split(",", false):
		dirs[dir.get_file()] = dir
	for v in dirs:
		for others in [false, true]:
			if others:
				await joins()
			var name := "%s%s" % [v, ", während andere da sind" if others else ""]
			var before: int = k.peers.size()
			var log := "%s/%s.txt" % [logs, name.validate_filename().replace(" ", "_")]
			pids.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", dirs[v], "--log-file", log, "-s", here + "/tests/andere_ausgabe.gd", "--", "--relay=" + relay, code]))
			var inside := false
			var end := Time.get_ticks_msec() + 20000
			while Time.get_ticks_msec() < end and not FileAccess.get_file_as_string(log).contains("DINGE"):
				inside = inside or k.peers.size() > before
				await wait(0.1)
			var read := FileAccess.get_file_as_string(log)
			check("%s: kommt nicht in die Klasse" % name, not inside and k.items.is_empty())
			check("%s: Meldung im Menü oder bei jedem Klick" % name, read.contains("MENÜ true: Η τάξη έχει άλλη έκδοση") or read.count("SAGT: Άνοιξε ξανά τη σελίδα!") >= 2)
			check("%s: kein Fehler" % name, not read.contains("SCRIPT ERROR"))
			if others:
				await same("%s: die Klasse geht weiter" % name)
				await everyone_leaves()
	for v in dirs:
		if dirs[v].begins_with(logs):
			OS.execute("rm", ["-rf", dirs[v]])


# ---------------------------------------------------------------- Volle Klasse: wie viel geht über die Leitung?

func part_last() -> void:
	var all := [1]
	for i in 6:
		var id: int = await joins()
		if id:
			all.append(id)
	check("sechs Schüler da", all.size() == 7)
	k.request("hide", true)
	# alle laufen, nehmen, legen ab; 25 Dinge liegen herum
	var ids := ["milo", "banana", "angouri", "ntomata", "piato", "bol", "psomi"]
	for id in all:
		if id != 1:
			k.net.send({"t": [0, "roam", all.find(id)]}, id)
	var end := Time.get_ticks_msec() + 30000
	var n := 0
	while Time.get_ticks_msec() < end:
		n += 1
		var who: int = all[n % 7]
		var p: Vector3 = k._player_pos(who)
		if held(who) == "":
			act(who, "take", ids[n % 7])
		else:
			act(who, "place", [clampf(p.x + 0.4, -3.8, 3.8), 0.02, clampf(p.z, -1.5, 3.5)])
		k.player.global_position = Vector3(sin(n * 0.3) * 1.5, 0, 2.6)
		k.player.rotation.y = n * 0.2
		await wait(0.12)
	for id in all:
		if id != 1:
			k.net.send({"t": [0, "roam", -1]}, id)
	await wait(1.5)
	await same("volle Klasse", 10)
	print("Dinge zuletzt: ", k.items.size(), ", Stand ", JSON.stringify(k._snapshot()).length(), " Zeichen, Haus ", JSON.stringify(h.block()).length())
	await wait(1.2)
	var stats = JSON.parse_string(FileAccess.get_file_as_string(logs + "/stats.json"))
	var busy: Array = stats["seconds"].filter(func(s): return s["peers"] == 7)
	busy = busy.slice(maxi(busy.size() - 25, 0), busy.size() - 4)
	var sum := {"in": 0.0, "in_b": 0.0, "out": 0.0, "out_b": 0.0}
	for s in busy:
		for key in sum:
			sum[key] += float(s[key]) / busy.size()
	print("Je Sekunde: %.0f Nachrichten hinein (%.1f KB), %.0f hinaus (%.1f KB), je Schüler %.1f KB" % [sum["in"], sum["in_b"] / 1024.0, sum["out"], sum["out_b"] / 1024.0, sum["out_b"] / 6144.0])
	print("Größte Nachrichten: ", stats["biggest"])
	check("keine Nachricht über 64 KB (das Relay verwirft sie)", stats["biggest"].values().all(func(b): return b < 60000))

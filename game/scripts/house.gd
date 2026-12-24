extends "res://scripts/world.gd"
## Das Haus um die Küche herum: Wände und Türen zwischen den Räumen, Aufträge, die Figuren, die etwas brauchen,
## das Suchspiel mit dem Teddy und das Puzzle. Was es gibt und wie es heißt, steht in rooms.gd.
##
## Wie in der Küche entscheidet der Host: use() und die anderen Aktionen laufen nur bei ihm. Alles Sichtbare hängt
## an block() – das bekommen die Mitspielenden, sobald sich etwas ändert, und apply_block() zeigt es.
## Gezeichnet wird nur, wo man gerade ist (und was man durch eine offene Tür oder ein Fenster sieht).

const Rooms := preload("res://scripts/rooms.gd")
const Room := preload("res://scripts/room.gd")
const MissionFx := preload("res://scripts/missions/mission_fx.gd")
const NpcMotion := preload("res://scripts/npc_motion.gd")
const GardenTree := preload("res://scripts/missions/garden_tree.gd")
const ScoutHair := preload("res://scripts/scout/scout_hair.gd")
const HouseWindow := preload("res://scripts/house_window.gd")
const Teddy := preload("res://scripts/kitchen_fx/teddy.gd")
const Warm := preload("res://scripts/warm.gd")
const SAVE := "user://house.cfg"

## Wo die Figur in ihrem Raum ist: [Ort (Fußpunkt; im Sitzen und Liegen unter der Hüfte, y = Sitzfläche), Drehung, Haltung, Angaben]
## Angaben (siehe npc_motion.gd): seat = Sitzplatz, front = so weit davor stehen die Füße beim Hinsetzen, lie = Hüfte im Liegen (vom
## Sitzpunkt aus, y über dem Boden), via = nur über diesen Punkt hinein und hinaus,
## turns = dreht sich im Stehen zu den Spielenden um
const POSES := {
	"living": {"stand": [Vector3(0.35, 0, -0.75), -2.2, "stand", {"turns": true}], "sofa_sit": [Vector3(-1.3, 0.45, 0.4), 0.0, "sit", {"seat": "sofa", "front": 0.42}],
		"sofa_lie": [Vector3(-1.3, 0.45, 0.4), 0.0, "lie", {"seat": "sofa", "front": 0.42, "lie": Vector3(0.035, 0.618, 0.36)}]},
	"bedroom": {"stand": [Vector3(1.0, 0, 0.0), -2.4, "stand", {"turns": true}], "bedside": [Vector3(1.64, 0, 3.52), 0.65, "stand", {"turns": true}],
		"makebed": [Vector3(-2.42, 0, 2.62), -PI / 2.0, "stand"],
		"bed_lie": [Vector3(0.145, 0.4, 2.55), -PI / 2.0, "bed", {"seat": "bed", "front": 0.42, "lie": Vector3(0.05, 0.585, 0.445)}]},
	"bathroom": {"stand": [Vector3(0.7, 0, -0.6), 0.9, "stand", {"turns": true}], "sink": [Vector3(0.0, 0, -2.2), 0.0, "stand"],
		"shower": [Vector3(2.35, 0.17, 2.35), PI / 2.0, "stand", {"via": Vector3(1.38, 0, 2.3)}], "mat": [Vector3(1.1, 0, 1.75), 0.9, "stand", {"turns": true}]},
	"garden": {"stand": [Vector3(0.9, 0, -1.3), -0.4, "stand", {"turns": true}], "flowers": [Vector3(-3.86, 0, 1.06), 0.0, "stand", {"turns": true}],
		"tree": [Vector3(5.5, 0, -1.05), 1.88, "stand", {"turns": true}],
		"dog": [Vector3(5.79, 0, -2.34), 1.25, "stand"]},
}
## So lange braucht man für ein Verstecken höchstens, bis der Hinweis kommt (s)
const HINT_AFTER := 12.0
const PIECES := Vector2i(4, 3)
const PuzzleBoard := preload("res://scripts/puzzle_board.gd")
## So lange (ms) nach dem Ende eines Auftrags beginnt ein Klick auf die Figur noch nicht den nächsten
const TALK_AFTER := 1500
const TALK_CARD := 900
## Hauswand zum Garten im Browser (siehe _calm_outside)
const OUTSIDE_TINT := Color(0.81, 0.81, 0.82)
## Licht aus (Wohnzimmer, Schlafzimmer): blaues Restlicht, Mond statt Sonne, dunkler Himmel
const NIGHT := {"ambient": 0.1, "ambient_color": Color(0.42, 0.53, 0.95), "moon": 0.8, "moon_color": Color(0.5, 0.68, 1.0), "sky": 0.07}

## kitchen.gd
var k: Node3D
var rooms := {}          # Kennwort -> Room
## Raum -> {Zustand: Zahl}
var state := {}
var _touched := {}       # "raum/zustand" -> wer zuletzt
var mission := {}        # Raum -> Nummer
var steps := {}          # Raum -> {Schlüssel: wer}
var finished := {}       # Raum -> Auftrag geschafft, noch keinen neuen begonnen
var completed := {}      # Raum -> {Nummer: true}
var unlocked := {"kitchen": true}
var npcs := {}           # Raum -> {"scout", "at", "mood", "held", "wear"…}
## Suchspiel: {} = aus, sonst {"room", "i", "found": {wer: Anzahl}, "t": Sekunden, "hint": bool}
var hide_game := {}
var puzzle := {"pic": 0, "order": [], "solved": false, "by": {}}
var recipes_done := 0
## Raum -> Nummer der Tür in world.doors, durch die man ihn betritt
var room_door := {}
var here := "kitchen"
var npc_aimed := ""           # Raum der Figur, die man gerade ansieht (ihr Schild zeigt dann „ο Νίκος“)
var open_all := false

var _walls: Array = []       # [Knoten, [Räume]]
var _links: Array = []       # [Raum a, Raum b, Nummer der Tür]
var _window: HouseWindow       # Flügel und Vorhänge am Gartenfenster
var _visible := {}
var _seen := {}              # Raum -> bis wann noch sichtbar (die Tür fällt erst zu)
var _bear: Node3D            # der Ort des Verstecks; was man sieht, ist teddy
var _bear_body: StaticBody3D
var teddy: Teddy
var _env: Environment
var _sun: DirectionalLight3D
var _day := {}
var _dim := 1.0              # 1 = Tag, 0 = Licht aus
var _acts: Array = []        # laufende Handgriffe der Figuren: {"room", "act", "t", "for"}
var _hide_ms := 0
var _finished_ms := {}      # Raum -> wann der Auftrag geschafft war
var _warming := ""          # dieser Raum wird gerade im Hintergrund vorbereitet
var fx := {}                # Raum -> Animationen des laufenden Auftrags (missions/<raum>_<auftrag>.gd)
## Dinge, die gerade eine Animation zeigt: ihr fliegendes Original bleibt so lange unsichtbar (mission_fx.take_prop)
var fx_hides := {}
## Dinge in einer Hand, die eine Animation führt: Kennwort -> Callable(lage: Transform3D, ding: Dictionary) -> Transform3D (kitchen.gd ruft es
## jedes Bild auf, nachdem das Ding seinen Platz in der Hand hat; die Hand folgt dem Ding)
var fx_pose := {}
var _fx_seen := {}          # Raum -> {"i", "steps", "done"}: was davon schon gezeigt wurde
var _synced := false         # als Gast schon einen Stand bekommen
var tree: Node3D             # der Apfelbaum im Garten (garden_tree.gd)
var _turn := {}              # zählt mit, wie oft ein Auftrag begonnen hat (späte Handgriffe verfallen)


func _ready() -> void:
	for key in Rooms.ROOMS:
		if key == "kitchen":
			continue
		state[key] = (Rooms.STATES[key] as Dictionary).duplicate()
		mission[key] = 0
		steps[key] = {}
		finished[key] = false
		completed[key] = {}
		var r := Room.new()
		r.key = key
		r.k = k
		r.name = key
		add_child(r)
		rooms[key] = r
		_make_npc(key)
	tree = GardenTree.new()
	rooms["garden"].add_child(tree)
	tree.setup(self)
	_build_walls()
	_build_outside()
	for n in k.get_children():
		if n is WorldEnvironment:
			_env = (n as WorldEnvironment).environment
		elif n is DirectionalLight3D:
			_sun = n
	_day = {"ambient": _env.ambient_light_energy, "ambient_color": _env.ambient_light_color, "sun": _sun.light_energy,
		"sun_color": _sun.light_color, "sky": _env.background_energy_multiplier}
	_make_bear()
	_shuffle()
	for key in state:
		for s in state[key]:
			_show(key, s, true)
	if OS.has_feature("web"):
		open_all = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('ola')||''", true)) != ""
	load_progress()
	for key in rooms:
		_begin(key, _next_open(key, -1), true)
	_look_around(true)
	if DisplayServer.get_name() != "headless":
		_warm_up()


func _process(_delta: float) -> void:
	pass


func _exit_tree() -> void:
	# Figur und Bewegung kennen sich gegenseitig: Ring auflösen
	for key in npcs:
		npcs[key].erase("motion")


## Jeden Raum einmal klein im Hintergrund zeichnen, solange noch das Menü zu sehen ist. Sonst übersetzt der Browser
## die Shader erst beim ersten Betreten, und das Bild bleibt dort sekundenlang stehen.
func _warm_up() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(96, 64)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var cam := Camera3D.new()
	cam.fov = 100.0
	view.add_child(cam)
	cam.current = true
	for i in 10:
		await get_tree().process_frame
	for key in rooms:
		_warming = key
		if get_tree().root.has_node("AutoQuality"):
			get_tree().root.get_node("AutoQuality").settle()
		var half: Vector2 = (Rooms.ROOMS[key]["rect"] as Rect2).size * 0.5 - Vector2(0.4, 0.4)
		var sweep := 0
		# Wohnzimmer noch einmal mit dem Schein des Fernsehers: ein Licht mehr heißt für den Browser andere Shader
		for side in [1.0, -1.0, 1.0, -1.0] if key == "living" else [1.0, -1.0]:
			sweep += 1
			var mid := Rooms.center(key)
			cam.position = mid + Vector3(half.x * side, 2.4, half.y * side)
			cam.look_at(mid + Vector3(0, 0.6, 0))
			# von nah nach fern: je Bild nur ein Teil der Shader, sonst steht das Menü sekundenlang
			for far in [2.0, 3.0, 4.0, 5.0, 6.5, 40.0]:
				cam.far = far
				if key == "living" and sweep > 2:
					rooms[key].telly.shine_once()
				await get_tree().process_frame
	_warming = ""
	if get_tree().root.has_node("AutoQuality"):
		get_tree().root.get_node("AutoQuality").settle()
	await Warm.run(self, view, cam)
	view.queue_free()
	# das Ruckeln dabei zählt nicht für die automatische Bildqualität
	var quality := get_tree().root.get_node_or_null("AutoQuality")
	if quality != null:
		quality.settle()


# ---------------------------------------------------------------- Bauen

func _wall_piece(model: String, x: float, z: float, yaw: float, who: Array, wide := 1.0) -> Node3D:
	var n := _model(R + model + ".gltf", Vector3(x, 0, z), yaw, Vector3(wide, 1, 1))
	_retex(n, load(R + "room_texture.png"))
	_walls.append([n, who])
	if who.has("garden"):
		for m in n.find_children("*", "MeshInstance3D", true, false):
			_calm_outside(m)
	return n


func _post(x: float, z: float, who: Array) -> void:
	var box := Items.box(self, Vector3(0.51, 4.0, 0.51), Vector3(x, 2.0, z), Color(0.98, 0.96, 0.91))
	_walls.append([box, who])
	if who.has("garden"):
		_calm_outside(box)


## Hauswand zum Garten: In der Sonne brennt das Weiß im Browser aus (man sieht weder Leisten noch Schatten). Die Flächen nach
## draußen bekommen deshalb ein ruhigeres Weiß; innen bleibt die Wand, wie sie ist.
func _calm_outside(mi: MeshInstance3D) -> void:
	if not is_web_look():
		return
	var out := ArrayMesh.new()
	var turn := mi.global_basis
	var mats: Array = []
	for i in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(i) as BaseMaterial3D
		var arrays := mi.mesh.surface_get_arrays(i)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index = PackedInt32Array(range(normals.size()))
		var inner := PackedInt32Array()
		var outer := PackedInt32Array()
		for t in range(0, index.size(), 3):
			var n := turn * (normals[index[t]] + normals[index[t + 1]] + normals[index[t + 2]])
			var out_there := n.normalized().z > 0.3
			for j in 3:
				if out_there:
					outer.append(index[t + j])
				else:
					inner.append(index[t + j])
		for side in 2:
			var faces := outer if side == 1 else inner
			if faces.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = faces
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var m := mat
			if side == 1:
				m = mat.duplicate() as BaseMaterial3D
				m.albedo_color = mat.albedo_color * OUTSIDE_TINT
			mats.append(m)
	mi.mesh = out
	mi.material_override = null
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])


## Wand mit Türöffnung (1,6 m breit bei `door`, 2,8 m hoch) von a bis b; flat: sie läuft in x-Richtung.
func _solid_wall(flat: bool, at: float, a: float, b: float, door := INF) -> void:
	var parts: Array = [[a, b, 0.0, 4.0]]
	if door != INF:
		parts = [[a, door - 0.8, 0.0, 4.0], [door + 0.8, b, 0.0, 4.0], [door - 0.8, door + 0.8, 2.8, 4.0]]
	for p in parts:
		var size := Vector3(p[1] - p[0], p[3] - p[2], 0.5)
		var pos := Vector3((p[0] + p[1]) / 2.0, (p[2] + p[3]) / 2.0, at)
		solid(self, size if flat else Vector3(size.z, size.y, size.x), pos if flat else Vector3(pos.z, pos.y, pos.x))


func _build_walls() -> void:
	var q := PI / 2.0
	# Küche | Wohnzimmer
	_wall_piece("wall", -2, 4.25, PI, ["kitchen", "living"])
	_wall_piece("wall_doorway", 2, 4.25, PI, ["kitchen", "living"])
	_solid_wall(true, 4.25, -4.0, 4.0, 2.0)
	_door("living", "kitchen", Vector3(2.8, 0, 4.25), PI, -1.5)
	# Wohnzimmer | Garten
	_wall_piece("wall_window_open", -2, 12.75, PI, ["living", "garden"])
	_window = HouseWindow.new()
	_window.position = Vector3(-2, 0, 12.75)
	_window.sfx = k.sfx
	add_child(_window)
	_walls.append([_window, ["living", "garden"]])
	_wall_piece("wall_doorway", 2, 12.75, PI, ["living", "garden"])
	_solid_wall(true, 12.75, -4.0, 4.0, 2.0)
	_door("garden", "living", Vector3(2.8, 0, 12.75), PI, -1.5)
	# Wohnzimmer | Schlafzimmer
	_wall_piece("wall", -4.25, 6.5, q, ["living", "bedroom"])
	_wall_piece("wall_doorway", -4.25, 10.5, q, ["living", "bedroom"])
	_solid_wall(false, -4.25, 4.5, 12.5, 10.5)
	_door("bedroom", "living", Vector3(-4.25, 0, 11.3), q, 1.5)
	# Wohnzimmer | Bad
	_wall_piece("wall_doorway", 4.25, 6.5, q, ["living", "bathroom"])
	_wall_piece("wall", 4.25, 10.5, q, ["living", "bathroom"])
	_solid_wall(false, 4.25, 4.5, 12.5, 6.5)
	_door("bathroom", "living", Vector3(4.25, 0, 7.3), q, -1.5)
	# Schlafzimmer außen
	for x in [-10.5, -6.5]:
		_wall_piece("wall", x, 4.25, 0.0, ["bedroom", "kitchen"])
		_wall_piece("wall", x, 12.75, 0.0, ["bedroom", "garden", "living"])
	_wall_piece("wall_window_closed", -12.75, 6.5, q, ["bedroom"])
	_wall_piece("wall", -12.75, 10.5, q, ["bedroom"])
	_solid_wall(true, 4.25, -12.5, -4.5)
	_solid_wall(true, 12.75, -12.5, -4.5)
	_solid_wall(false, -12.75, 4.0, 13.0)
	# Bad außen
	_wall_piece("wall", 7.5, 5.25, 0.0, ["bathroom", "kitchen"], 1.5)
	_wall_piece("wall", 7.5, 11.75, 0.0, ["bathroom", "garden", "living"], 1.5)
	_wall_piece("wall_window_closed", 10.75, 8.5, q, ["bathroom"])
	for z in [6.0, 11.0]:
		_walls.append([Items.box(self, Vector3(0.49, 4.0, 1.02), Vector3(10.75, 2.0, z), Color(0.98, 0.96, 0.91)), ["bathroom"]])
	_solid_wall(true, 5.25, 4.5, 10.5)
	_solid_wall(true, 11.75, 4.5, 10.5)
	_solid_wall(false, 10.75, 5.0, 12.0)
	for p in [[-4.25, 4.25, ["living", "bedroom"]], [4.25, 4.25, ["living", "bathroom"]], [-4.25, 12.75, ["living", "bedroom", "garden"]],
			[4.25, 12.75, ["living", "garden", "bathroom"]], [-12.75, 4.25, ["bedroom", "kitchen"]], [-12.75, 12.75, ["bedroom", "garden"]],
			[10.75, 5.25, ["bathroom", "kitchen"]], [10.75, 11.75, ["bathroom", "garden"]]]:
		_post(p[0], p[1], p[2])


## Tür in den Raum `into`: at = Fußpunkt am Scharnier (Wandmitte), yaw = Richtung der geschlossenen Tür.
func _door(into: String, from: String, at: Vector3, yaw: float, swing: float) -> void:
	var pivot := Node3D.new()
	pivot.position = at
	pivot.rotation.y = yaw
	add_child(pivot)
	var leaf: Node3D = (load(R + "door_A.gltf") as PackedScene).instantiate()
	leaf.scale = Vector3(0.995, 0.995, 0.8)
	pivot.add_child(leaf)
	solid(pivot, Vector3(1.58, 2.78, 0.14), Vector3(0.8, 1.4, 0), "door", DOOR_LAYERS)
	# Schilder: auf jeder Seite steht, was dahinter liegt
	for side in [1.0, -1.0]:
		var n := Vector3(0, 0, side).rotated(Vector3.UP, yaw)
		var probe := at + Vector3(0.8, 0, 0).rotated(Vector3.UP, yaw) + n * 1.2
		var beyond: String = from if Rooms.room_at(probe) == into else into
		var l := label(pivot, Rooms.ROOMS[beyond]["gr"], Vector3(0.8, 2.02, side * 0.15), 0.0032)
		l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		l.rotation.y = 0.0 if side > 0.0 else PI
		l.double_sided = false
	var index: int = k.world._add_door("hinge", "η πόρτα", "την πόρτα", [{"node": pivot, "closed": yaw, "open": yaw + swing}])
	k.world.doors[index]["room"] = into
	room_door[into] = index
	_links.append([from, into, index])
	_walls.append([pivot, [from, into]])


## Bäume rund um Garten, Schlafzimmer und Bad (die der Küche stehen in world.gd).
func _build_outside() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var trees: Array = []
	for i in 18:
		var a := PI * (i / 17.0) * 1.3 - 0.15 * PI
		var at := Vector3(cos(a) * rng.randf_range(14.5, 18.0), -0.07, 13.0 + sin(a) * rng.randf_range(15.0, 18.0))
		trees.append([at, rng.randf() * TAU, rng.randf_range(4.4, 6.8)])
	_trees(trees)


func _make_npc(key: String) -> void:
	var who: Dictionary = Rooms.PEOPLE[key]
	var look := Scout.DEFAULT_LOOK.duplicate()
	look.merge(who["look"], true)
	var scout := Scout.new(look)
	var holder := Node3D.new()
	rooms[key].add_child(holder)
	holder.add_child(scout)
	if who.has("hair"):
		ScoutHair.put_on(scout, who["hair"])
	var tag := label(holder, who["name"], Vector3(0, 1.86, 0), 0.0021)
	tag.modulate = UI.SUN_LIGHT
	# Sprechblase: der Wunsch steht über dem Kopf, bis er erfüllt ist
	var wish := label(holder, "", Vector3(0, 2.2, 0), 0.0032)
	wish.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wish.width = 940.0
	wish.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var body := solid(holder, Vector3(0.75, 1.6, 0.6), Vector3(0, 0.8, 0), "use", L_PEER)
	body.set_meta("id", "npc")
	body.set_meta("room", key)
	body.set_meta("label", who["gr"])
	var p: Array = POSES[key]["stand"]
	holder.position = p[0]
	holder.rotation.y = p[1]
	npcs[key] = {"node": holder, "scout": scout, "tag": tag, "wish": wish, "body": body, "at": "stand", "mood": "", "held": "",
		"look": look, "worn": -1, "visual": null, "visual_id": "", "arrived": true}
	npcs[key]["motion"] = NpcMotion.new()
	npcs[key]["motion"].setup(self, key, npcs[key], POSES[key])


func _make_bear() -> void:
	_bear = Node3D.new()
	add_child(_bear)
	teddy = Teddy.new()
	add_child(teddy)
	teddy.setup(self, k)
	_bear_body = teddy.body
	_show_bear()


# ---------------------------------------------------------------- Was zu sehen ist

## Nur der eigene Raum wird gezeichnet, dazu was hinter einer offenen Tür oder dem Gartenfenster liegt.
func _look_around(force := false) -> void:
	here = Rooms.room_at(k.player.global_position)
	var now := Time.get_ticks_msec()
	var vis := {here: true}
	if _warming != "":
		vis[_warming] = true
	if here == "garden":
		vis["living"] = true
	elif here == "living":
		vis["garden"] = true
	for l in _links:
		if k.world.doors[l[2]]["is_open"] or (k.doors_fx != null and k.doors_fx.ajar(l[2])):
			_seen[l[2]] = now + 500
		if int(_seen.get(l[2], 0)) > now:
			if l[0] == here:
				vis[l[1]] = true
			elif l[1] == here:
				vis[l[0]] = true
	if vis == _visible and not force:
		return
	_visible = vis
	k.world.visible = vis.has("kitchen")
	k.pantry.visible = vis.has("kitchen")
	for key in rooms:
		(rooms[key] as Node3D).visible = vis.has(key)
	for w in _walls:
		(w[0] as Node3D).visible = (w[1] as Array).any(func(r): return vis.has(r))


func sees(at: Vector3) -> bool:
	return _visible.has(Rooms.room_at(at))


## Jedes Bild (bei allen): Sichtbarkeit, Licht, Figuren, Handgriffe, Suchspiel.
func tick(delta: float) -> void:
	_look_around()
	var dark := (here == "living" and int(state["living"]["light"]) == 0) or (here == "bedroom" and int(state["bedroom"]["lamp"]) == 0)
	var goal := 0.0 if dark else 1.0
	if _dim != goal:
		_dim = move_toward(_dim, goal, delta * 1.9)
		_night()
	for i in range(_acts.size() - 1, -1, -1):
		_acts[i]["t"] += delta
		if _acts[i]["t"] > _acts[i]["for"]:
			_acts.remove_at(i)
	_spare()
	for key in npcs:
		_fx_tick(key, delta)
		_move_npc(key, delta)
	teddy.tick(delta)
	if k.online_role != "client":
		for key in rooms:
			_check(key)
		if not hide_game.is_empty() and not hide_game["hint"]:
			hide_game["t"] = float(hide_game["t"]) + delta
			if hide_game["t"] > HINT_AFTER:
				hide_game["hint"] = true
				_changed_hide()


## Wohnzimmer und Garten sieht man immer beide (Fenster). Wer im Nebenraum hinter dem Rücken des Spielers steht, bewegt sich nicht:
## das ist im Wohnzimmer und im Garten sonst gut ein Drittel der Rechenzeit.
func _spare() -> void:
	var cam := get_viewport().get_camera_3d()
	for key in npcs:
		var off := false
		if cam != null and key != here and _visible.has(key) and npcs[key]["motion"].settled:
			off = _behind(cam, (npcs[key]["node"] as Node3D).global_position)
		(npcs[key]["scout"] as Scout).away = off
	var dog: Node3D = rooms["garden"].dog
	if dog != null:
		dog.away = cam != null and here != "garden" and _behind(cam, dog.global_position)


## Sicher außerhalb des Bildes (auch auf breiten Schirmen und mit etwas Abstand zum Rand)
func _behind(cam: Camera3D, at: Vector3) -> bool:
	var to := at + Vector3(0, 0.8, 0) - cam.global_position
	return to.length() > 2.0 and to.normalized().dot(-cam.global_basis.z) < 0.15


## Licht zwischen Tag (_dim = 1) und Nacht (0). Die Sonne geht erst aus, dann kommt (draußen) der Mond.
func _night() -> void:
	_window.shine(1.0 - _dim)
	var day := smoothstep(0.0, 1.0, _dim)
	_env.ambient_light_energy = lerpf(NIGHT["ambient"], _day["ambient"], day)
	_env.ambient_light_color = (NIGHT["ambient_color"] as Color).lerp(_day["ambient_color"], day)
	_env.background_energy_multiplier = lerpf(NIGHT["sky"], _day["sky"], day)
	var sunny := _dim >= 0.5
	_sun.light_color = _day["sun_color"] if sunny else NIGHT["moon_color"]
	_sun.light_energy = float(_day["sun"]) * smoothstep(0.5, 1.0, _dim) if sunny else float(NIGHT["moon"]) * (1.0 - smoothstep(0.0, 0.5, _dim))
	k.player.set_dark(1.0 - day)


## Animationen des laufenden Auftrags: vergleicht den Stand mit dem zuletzt gezeigten und ruft die passenden Stellen
## auf. Läuft bei allen gleich, weil auch der Stand bei allen gleich ist.
func _fx_tick(key: String, delta: float) -> void:
	var seen: Dictionary = _fx_seen.get(key, {})
	var now: Array = steps[key].keys()
	if seen.is_empty() or seen["i"] != int(mission[key]) or (seen["done"] and not finished[key]) \
			or not (seen["steps"] as Array).all(func(s): return now.has(s)):
		if fx.has(key):
			(fx[key] as MissionFx).drop_prop()
			(fx[key] as MissionFx).end()
			npcs[key]["motion"].release()
			(fx[key] as Node).queue_free()
			# der Handgriff gehörte zum alten Auftrag (sonst wäscht sich die Figur mit leeren Händen weiter und jeder Klick verfällt)
			_acts = _acts.filter(func(a): return a["room"] != key)
		var path := "res://scripts/missions/%s_%s.gd" % [key, current(key)["key"]]
		var f: MissionFx = (load(path) if ResourceLoader.exists(path) else MissionFx).new()
		f.house = self
		f.k = k
		f.room = rooms[key]
		f.key = key
		f.m = current(key)
		f.npc = npcs[key]
		f.scout = npcs[key]["scout"]
		rooms[key].add_child(f)
		fx[key] = f
		seen = {"i": int(mission[key]), "steps": [], "done": false}
		_fx_seen[key] = seen
		f.begin()
	var f: MissionFx = fx[key]
	for s in now:
		if not (seen["steps"] as Array).has(s):
			seen["steps"].append(s)
			var parts := str(s).split(":")
			f.step_done(int(parts[0]), int(steps[key][s]), parts[1] if parts.size() > 1 else "")
	if finished[key] and not seen["done"]:
		seen["done"] = true
		f.finish()
	f.t += delta
	f.act_name = ""
	for a in _acts:
		if a["room"] == key:
			f.act_name = a["act"]
			f.act_t = a["t"]
			f.act_for = a["for"]
	f.calm_t = f.calm_t + delta if finished[key] and f.settled() and f.act_name == "" else 0.0
	if f.act_name == "" and f.prop_id != "" and f.prop_auto:
		f.drop_prop()
	if (rooms[key] as Node3D).visible:
		f.tick(delta)


func _move_npc(key: String, delta: float) -> void:
	var n: Dictionary = npcs[key]
	(n["motion"] as NpcMotion).step(delta, (rooms[key] as Node3D).visible)
	k.hide_in_face(n["scout"], (rooms[key] as Node3D).visible)
	if n.has("cover"):
		var on: bool = int(state[key]["blanket"]) == 1 and n["motion"].posture != "stand"
		_fit_cover(n, on, delta)
	_npc_hands(key, n)


## Hände der Figur: halten, was man ihr gegeben hat, und die kleinen Handgriffe (waschen, putzen, kämmen …).
func _npc_hands(key: String, n: Dictionary) -> void:
	var scout: Scout = n["scout"]
	var act := ""
	var t := 0.0
	for a in _acts:
		if a["room"] == key:
			act = a["act"]
			t = a["t"]
	var goals: Array = [{}, {}]
	var at := func(p: Vector3) -> Dictionary:
		return {"pos": scout.to_global(p), "w": 1.0, "open": false}
	var s := sin(t * 13.0)
	match act:
		"foam", "rinse":
			goals = [at.call(Vector3(-0.07 + s * 0.03, 0.86, -0.46)), at.call(Vector3(0.07 - s * 0.03, 0.88, -0.46))]
		"face":
			goals = [at.call(Vector3(-0.13, 1.16 + s * 0.05, -0.34)), at.call(Vector3(0.13, 1.16 - s * 0.05, -0.34))]
		"dry":
			goals = [at.call(Vector3(-0.1 + s * 0.04, 1.0, -0.42)), at.call(Vector3(0.1 + s * 0.04, 1.0, -0.42))]
		"brush":
			goals[1] = at.call(Vector3(0.06 + s * 0.05, 1.12, -0.4))
		"comb":
			goals[1] = at.call(Vector3(0.24, 1.5 - 0.14 * absf(sin(t * 4.0)), -0.12 + 0.1 * sin(t * 4.0)))
		_:
			if n["held"] != "":
				# vor der Brust, geht bei jeder Haltung mit
				for i in 2:
					goals[i] = {"pos": scout.body_point(Vector3(-0.12 + 0.24 * i, 0.84, -0.35)), "w": 1.0, "open": false}
	scout.hand_goal[0] = goals[0]
	scout.hand_goal[1] = goals[1]
	# sichtbares Ding in der Hand
	_npc_visual(key, n)
	if fx.has(key) and (rooms[key] as Node3D).visible:
		(fx[key] as MissionFx).hands(get_process_delta_time())


func _npc_visual(key: String, n: Dictionary) -> void:
	var scout: Scout = n["scout"]
	if n["held"] != n["visual_id"]:
		n["visual_id"] = n["held"]
		if n["visual"] != null:
			(n["visual"] as Node).queue_free()
			n["visual"] = null
		if n["held"] != "":
			var v := Items.visual(n["held"], false)
			(n["node"] as Node3D).add_child(v)
			n["visual"] = v
	if n["visual"] != null:
		var v := n["visual"] as Node3D
		# zwischen den Händen: kommt mit ihnen hoch und geht beim Gehen und Hinsetzen mit
		var mid := ((scout._arms[0][2] as Node3D).global_position + (scout._arms[1][2] as Node3D).global_position) * 0.5
		var tilt := (scout.chest.global_basis.orthonormalized() * Basis.from_euler(Vector3(0.5, PI, 0) if n["held"] == "vivlio" else Vector3(0.25, 0, 0)))
		v.global_transform = Transform3D(tilt, mid + scout.chest.global_basis.orthonormalized() * Vector3(0, -0.02, -0.05))


func _show(key: String, what: String, instant := false) -> void:
	var v := int(state[key][what])
	if key == "living" and what == "window":
		_window.set_open(v == 1, instant)
		(rooms[key] as Node).shown["window"] = v
		return
	if key == "living" and what == "blanket":
		_cover_npc("living", v == 1)
		return
	if what == "wear":
		_dress(v)
		return
	if what == "can" or what == "paste":
		(rooms[key] as Node).shown[what] = v
		k.redecorate("potistiri" if what == "can" else "odontovourtsa")
		return
	if what == "apples":
		k.redecorate("kalathi")
	rooms[key].show_state(what, v, instant)


## Decke über den Beinen der Figur auf dem Sofa.
func _cover_npc(key: String, on: bool) -> void:
	var n: Dictionary = npcs[key]
	if not n.has("cover"):
		var c := MeshInstance3D.new()
		c.mesh = Room.Mesh3.blob(Vector3(0.38, 0.17, 0.4), 3.0, 10, 24)
		c.material_override = Items.mat(Color("d9604f"))
		c.visible = false
		# am Körper (nicht am Boden): bleibt beim Hinlegen auf den Beinen
		(n["scout"] as Scout).rig.add_child(c)
		n["cover"] = c
		n["cover_w"] = 0.0


func _fit_cover(n: Dictionary, on: bool, delta: float) -> void:
	var c := n["cover"] as Node3D
	n["cover_w"] = move_toward(float(n["cover_w"]), 1.0 if on else 0.0, delta * 3.5)
	var w := smoothstep(0.0, 1.0, float(n["cover_w"]))
	c.visible = w > 0.01
	if not c.visible:
		return
	var flat: float = clampf(float((n["scout"] as Scout).body.get("recline", 0.0)) / 1.3, 0.0, 1.0)
	c.position = Vector3(0, 0.56, -0.17).lerp(Vector3(0, 0.38, -0.05), flat)
	c.scale = Vector3(0.82, 0.95, 0.68).lerp(Vector3(0.8, 2.2, 0.55), flat) * lerpf(0.4, 1.0, w)


## Kleidung im Schlafzimmer: wear -> Farbe von Jacke und Hose.
func _dress(v: int) -> void:
	var n: Dictionary = npcs["bedroom"]
	if n["worn"] == v:
		return
	n["worn"] = v
	var look: Dictionary = (n["look"] as Dictionary).duplicate()
	(n["scout"] as Scout).set_look_data(look)
	var c: Color = Ing.ITEMS[Rooms.WEAR[v]]["color"] if v > 0 else Color.WHITE
	(n["scout"] as Scout).set_wear({"outfit_rgb": c, "pants_rgb": c.darkened(0.12), "sash_rgb": c.lightened(0.16), "pocket_rgb": c.darkened(0.08), "hat": 3 if v == 1 else 0, "hat_rgb": c} if v > 0 else {})
	(n["scout"] as Scout).apply_look()


## Dinge, die ein Zustand schon irgendwo hinlegt (Kissen auf dem Sofa, Decke und Kissen auf dem Bett): so lange ist ihr Platz leer,
## sonst sähe man sie doppelt. [Raum, Zustand, Bit]
const PLACED := {"maxilari": ["living", "cushion", 1], "kouverta_y": ["bedroom", "bed", 1], "maxilari_y": ["bedroom", "bed", 2]}

func placed(id: String) -> bool:
	return PLACED.has(id) and int(state[PLACED[id][0]][PLACED[id][1]]) & int(PLACED[id][2]) != 0


## Zusatz am Aussehen eines Dings: Wasser in der Gießkanne, Zahnpasta auf der Bürste, Äpfel im Korb.
func decorate(id: String, visual: Node3D) -> void:
	if state.is_empty():
		return
	match id:
		"potistiri":
			var full := int(state["garden"]["can"]) == 1
			if not Items.water_look(visual, full) and full:
				Items.disc(visual, 0.075, 0.01, Vector3(-0.005, 0.24, 0), Color(0.5, 0.8, 1.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"odontovourtsa":
			if int(state["bathroom"]["paste"]) == 1:
				var b := Items.bounds(visual, Transform3D())
				Items.mesh(visual, Room.Mesh3.blob(Vector3(0.012, 0.008, 0.02)), Vector3(b.get_center().x, b.end.y, b.position.z + 0.03), Color(0.95, 0.4, 0.45))
		"kalathi":
			for i in int(state["garden"]["apples"]):
				var h := Node3D.new()
				h.name = "Milo%d" % i
				h.visible = tree.landed(i)
				h.position = Vector3(cos(i * 2.1) * 0.065, 0.1 if visual.find_child("Basket", true, false) == null else 0.055, sin(i * 2.1) * 0.075)
				h.rotation = Vector3(0.3 * (i - 1), i * 1.7, 0.2)
				h.set_meta("rest", h.position)
				visual.add_child(h)
				Items.fit(h, Items.pick("food/apple", K + "apple.glb"), 0.125)


func _show_wish(key: String) -> void:
	var n: Dictionary = npcs[key]
	var m := current(key)
	var text: String = m["done"] if finished[key] else m["name"]
	# der Dank steht erst da, wenn gefeiert ist (kitchen_fx/feier.gd)
	var party: int = k.feier.wish(key) if finished[key] else 0
	if party > 0:
		text = m["name"] if party == 1 else ""
	(n["wish"] as Label3D).text = text
	(n["wish"] as Label3D).modulate = UI.SUN_LIGHT if finished[key] and party == 0 else UI.CREAM


func _show_bear() -> void:
	if hide_game.is_empty():
		teddy.show_spot("", 0)
		return
	var i := int(hide_game["i"]) % (Rooms.HIDES[hide_game["room"]] as Array).size()
	_bear.position = Rooms.center(hide_game["room"]) + Rooms.HIDES[hide_game["room"]][i][0]
	teddy.show_spot(hide_game["room"], i)


# ---------------------------------------------------------------- Aufträge (nur Host)

func current(key: String) -> Dictionary:
	return Rooms.missions(key)[int(mission[key])]


func _current_step(key: String) -> int:
	var m := current(key)
	for i in m["steps"].size():
		for sk in Ing.step_keys(m, i):
			if not steps[key].has(sk):
				return i
	return -1


## Nächster Auftrag, der noch nicht geschafft ist (nach `from`), sonst einfach der nächste.
func _next_open(key: String, from: int) -> int:
	var n := Rooms.missions(key).size()
	for j in range(1, n + 1):
		var i := posmod(from + j, n)
		if not completed[key].has(i):
			return i
	return posmod(from + 1, n)


func _begin(key: String, i: int, quiet := false) -> void:
	mission[key] = i
	_turn[key] = int(_turn.get(key, 0)) + 1
	steps[key] = {}
	finished[key] = false
	_acts = _acts.filter(func(a): return a["room"] != key)
	var m := current(key)
	var n: Dictionary = npcs[key]
	n["held"] = ""
	n["mood"] = m.get("mood", "")
	n["at"] = m.get("npc", "stand")
	n["arrived"] = false
	# Raum herrichten: was der Auftrag verlangt, sonst bleibt alles, wie es ist
	for s in m["setup"]:
		_put(key, s, int(m["setup"][s]), 0)
	# niemand duscht mehr: Wasser aus, Vorhang auf
	if key == "bathroom" and m.get("npc", "") != "shower":
		_put(key, "shower", 0, 0)
		_put(key, "curtain", 0, 0)
	# im Dunkeln fände man für den nächsten Auftrag nichts
	if key == "living" and not (m["setup"] as Dictionary).has("light"):
		_put(key, "light", 1, 0)
	# die Decke bleibt bei dem Auftrag, in dem man sie bekommt
	if state[key].has("blanket") and not m["setup"].has("blanket"):
		_put(key, "blanket", 0, 0)
	# die Dinge dieses Raums liegen wieder an ihrem Platz (außer jemand hält sie)
	for uid in k.items.keys():
		var it: Dictionary = k.items[uid]
		if str(Ing.ITEMS[it["id"]].get("room", "")) == key and it["holder"] == 0:
			k._remove_item(uid)
	_changed(key)
	if not quiet:
		_tell_room(key, "«%s»" % m["name"], "Τώρα: %s." % m["steps"][0]["text"])


## Setzt einen Zustand; wer = wer es war (0: das Spiel selbst).
func _put(key: String, what: String, v: int, who: int) -> void:
	_touched[key + "/" + what] = who
	if int(state[key][what]) == v:
		return
	state[key][what] = v
	_show(key, what)


## Die Lehrkraft (oder wer allein spielt) wählt einen Auftrag auf der Karte.
func pick_mission(key: String, i: int) -> void:
	if i >= 0 and i < Rooms.missions(key).size():
		_begin(key, i)


## Ist der Schritt, der gerade dran ist, inzwischen erfüllt? (nehmen, anschalten, zumachen)
func _check(key: String) -> void:
	if finished[key]:
		return
	var i := _current_step(key)
	if i < 0:
		return
	var step: Dictionary = current(key)["steps"][i]
	match str(step["do"]):
		"take":
			for uid in k.items:
				var it: Dictionary = k.items[uid]
				if it["holder"] != 0 and not it["busy"] and Rooms.step_items(step).has(it["id"]):
					_mark(key, i, it["holder"])
					return
		"set":
			var what := str(step["thing"])
			var v := int(state[key][what])
			if what == "apples" and tree.busy():
				return   # erst wenn der Apfel im Korb liegt
			if (step["is"] as Array).has(v):
				_mark(key, i, int(_touched.get(key + "/" + what, 0)))


func _mark(key: String, i: int, who: int, item := "") -> void:
	var m := current(key)
	var step: Dictionary = m["steps"][i]
	var sk := ("%d:%s" % [i, item]) if step.has("items") else str(i)
	if steps[key].has(sk):
		return
	steps[key][sk] = who if who != 0 else k.my_id
	var n: Dictionary = npcs[key]
	if _current_step(key) != i:
		# was der Schritt nebenbei ändert (beim Benutzen hat _do_step das schon getan)
		if step["do"] == "set":
			for s in step.get("set", {}):
				_put(key, s, int(step["set"][s]), who)
		if step.has("npc"):
			n["at"] = step["npc"]
			n["arrived"] = false
		if step.has("mood"):
			n["mood"] = step["mood"]
	_changed(key)
	if _current_step(key) >= 0:
		return
	finished[key] = true
	_finished_ms[key] = Time.get_ticks_msec()
	completed[key][int(mission[key])] = true
	if n["mood"] in ["cold", "hot", "scared"]:
		n["mood"] = ""
	if n["mood"] == "" and n["at"] in ["stand", "sink", "mat", "flowers", "bedside"]:
		n["mood"] = "joy"
	_changed(key)
	save_progress()
	var open_now := _unlock()
	var all: bool = completed[key].size() >= Rooms.missions(key).size()
	var sub := "Η πόρτα για %s είναι ανοιχτή!" % Rooms.ROOMS[open_now]["acc"] if open_now != "" \
		else ("Έκανες όλες τις αποστολές %s!" % Rooms.ROOMS[key]["in"] if all else talk_to(key))
	k.party_all(key, int(mission[key]), sub)


func talk_to(key: String) -> String:
	return "Μίλα με %s!" % Rooms.PEOPLE[key]["acc"]


## Geht jetzt eine neue Tür auf? Ergebnis: Kennwort des Raums oder "".
func _unlock() -> String:
	var got := ""
	for key in Rooms.ROOMS:
		var r: Dictionary = Rooms.ROOMS[key]
		if unlocked.has(key) or not r.has("from"):
			continue
		var n: int = recipes_done if r["from"] == "kitchen" else completed[r["from"]].size()
		if unlocked.has(r["from"]) and n >= int(r["need"]):
			unlocked[key] = true
			got = key
			k._house_dirty = true
			save_progress()
	return got


func recipe_finished() -> String:
	recipes_done += 1
	save_progress()
	return _unlock()


## Darf `who` diese Tür öffnen? Die Lehrkraft schließt jede auf.
func may_open(who: int, index: int) -> bool:
	var into := str(k.world.doors[index].get("room", ""))
	if into == "" or unlocked.has(into):
		return true
	if open_all or (k.online_role == "host" and who == k.my_id):
		unlocked[into] = true
		k._house_dirty = true
		save_progress()
		return true
	k._nope(who, "Η πόρτα είναι κλειδωμένη.", Rooms.ROOMS[into]["locked"])
	return false


func _tell_room(key: String, text: String, sub := "") -> void:
	for who in [k.my_id] + k.peers.keys():
		if Rooms.room_at(k._player_pos(who)) == key:
			k._tell(who, text, sub)


func _changed(key: String) -> void:
	_show_wish(key)
	k.house_changed(key)


# ---------------------------------------------------------------- Benutzen (nur Host)

## Klick auf das Ding id im Raum key als Wunsch: bei Schaltern gleich dazu, wie es danach sein soll („living/window=1“).
func wish(key: String, id: String) -> String:
	if Rooms.THINGS.has(id) and Rooms.THINGS[id].has("on") and state.has(key) and state[key].has(id):
		return "%s/%s=%d" % [key, id, 0 if int(state[key][id]) > 0 else 1]
	return "%s/%s" % [key, id]


## who klickt auf das Ding id im Raum key.
func use(who: int, id: String) -> void:
	var want := id.get_slice("=", 1) if id.contains("=") else ""
	var parts := id.get_slice("=", 0).split("/")
	if parts.size() != 2:
		return
	var key := parts[0]
	var what := parts[1]
	var uid: int = k.held_by(who)
	if uid and k.items[uid]["busy"]:
		return
	var held: String = k.items[uid]["id"] if uid else ""
	if what == "bear":
		# ohne Raum: der Teddy tanzt gerade; anderer Raum: jemand war schneller
		if key == str(hide_game.get("room", "")):
			_found(who)
		return
	if not state.has(key) or not rooms[key].things.has(what) and what != "npc":
		return
	if k._player_pos(who).distance_to(_place_of(key, what)) > 5.0:
		return
	k._reach_fx(who, _place_of(key, what) + (rooms[key].things[what].get_meta("touch", Vector3.ZERO) if what != "npc" else Vector3.ZERO))
	if what == "npc" and finished[key]:
		# der Klick galt noch dem letzten Schritt (Doppelklick): die Figur darf ihren Schluss erst zeigen. Die Karte wählt jederzeit weiter.
		# Steht schon auf der Karte „Μίλα με …“, ist der Klick gemeint.
		var since: int = Time.get_ticks_msec() - int(_finished_ms.get(key, -100000))
		if since < (TALK_AFTER if k.feier.wish(key) != 2 else TALK_CARD):
			return
		_begin(key, _next_open(key, int(mission[key])))
		return
	if _use_for_mission(who, key, what, uid, held):
		return
	if want != "" and state[key].has(what) and (int(state[key][what]) > 0) == (int(want) > 0):
		return   # jemand hat im selben Moment gedrückt: es ist schon so, wie es sein soll
	_use_freely(who, key, what, uid, held)


func _place_of(key: String, what: String) -> Vector3:
	if what == "npc":
		return (npcs[key]["node"] as Node3D).global_position + Vector3(0, 0.9, 0)
	return (rooms[key].things[what] as Node3D).global_position


## Liegt dieser Weltpunkt auf dem Bildschirm?
func is_tv(point: Vector3) -> bool:
	return point.distance_to(rooms["living"].to_global(rooms["living"].spots["tv"])) < 0.8


## Passt der Klick zum Auftrag? Dann Schritt erledigen; kommt er zu früh, sagen, was zuerst dran ist.
func _use_for_mission(who: int, key: String, what: String, uid: int, held: String) -> bool:
	if finished[key]:
		return false
	var now := _current_step(key)
	var m := current(key)
	if held == "" and m["steps"][now]["do"] == "use" and Rooms.step_things(m["steps"][now]).has(what) and _acts.any(func(a): return a["room"] == key):
		return true   # die Figur ist noch dabei: nicht „Πρώτα πάρε το σαπούνι“ sagen, sie hat es ja in der Hand
	for i in range(now, m["steps"].size()):
		var step: Dictionary = m["steps"][i]
		if step["do"] != "use" or not Rooms.step_things(step).has(what):
			continue
		var want := Rooms.step_items(step)
		if not want.is_empty() and not want.has(held):
			if i == now and (what in ["npc", "basin", "shower", "soil", "flowers", "dogbowl"] or not Rooms.THINGS[what].has("on")) and held == "":
				if what == "shower":
					return false
				k._nope(who, "Πρώτα πάρε %s." % Ing.ITEMS[want[0]]["acc"], "Τώρα: %s." % step["text"])
				return true
			continue
		if want.is_empty() and held != "" and step.get("act", "") != "":
			continue
		if want.is_empty() and what in ["tap", "shower"]:
			continue
		if i > now:
			k._nope(who, "Όχι ακόμα!", "Πρώτα: %s." % m["steps"][now]["text"])
			return true
		if step.get("act", "") in ["rinse", "face"] and int(state[key].get("tap", 1)) == 0:
			# der Hahn ist wieder zu: ohne Wasser geht es nicht
			k._nope(who, "Όχι ακόμα!", "Πρώτα: %s." % m["steps"][0]["text"])
			return true
		if step.has("items") and steps[key].has("%d:%s" % [i, held]):
			k._nope(who, "Αυτό το έχουμε ήδη!")
			return true
		_do_step(who, key, i, what, uid, held)
		return true
	return false


func _do_step(who: int, key: String, i: int, what: String, uid: int, held: String) -> void:
	# die Figur ist noch beschäftigt (Doppelklick)
	if _acts.any(func(a): return a["room"] == key):
		return
	var step: Dictionary = current(key)["steps"][i]
	var turn: int = _turn.get(key, 0)
	var item := held if step.has("items") else ""
	var text: String = step["text"]
	if step.has("items"):
		text = "Βάζω %s στο κρεβάτι" % Ing.ITEMS[held]["acc"]
	k._tell(who, text + ".")
	var seconds := float(step.get("seconds", 0.0))
	# der Figur in die Hände, nicht in den Bauch
	var to := _place_of(key, what) if what != "npc" else (npcs[key]["scout"] as Scout).body_point(Vector3(0, 0.9, -0.38))
	var flies: bool = step.get("item_to", "") in ["home", "npc"]
	if step.has("act") and not flies:
		_act_all(key, step["act"], seconds)
	var finish := func():
		if turn != _turn.get(key, 0):
			return
		for s in step.get("set", {}):
			_put(key, s, int(step["set"][s]), who)
		if key == "bedroom" and step.get("wear", false):
			_put(key, "wear", maxi(Rooms.WEAR.find(held), 0), who)
		if step.has("items"):
			_put(key, "bed", int(state[key]["bed"]) | (1 if held == "kouverta_y" else 2), who)
		if step.get("item_to", "") == "npc":
			npcs[key]["held"] = held
		if i == _current_step(key):
			_mark(key, i, who, item)
	match str(step.get("item_to", "")):
		"home", "npc":
			_give(uid, key, to, seconds, step["item_to"] == "home", finish, step.get("act", ""))
		_:
			if seconds > 0.0:
				if uid:
					k.items[uid]["busy"] = false
				get_tree().create_timer(seconds).timeout.connect(func():
					if i == _current_step(key):
						finish.call())
			else:
				finish.call()


## Das Gehaltene geht zur Figur bzw. an seinen Bestimmungsort, bleibt dort `seconds` und kehrt dann an seinen Platz zurück.
func _give(uid: int, key: String, to: Vector3, seconds: float, home: bool, finish: Callable, act_name := "") -> void:
	var it: Dictionary = k.items[uid]
	var node: Node3D = it["node"]
	node.global_position = k._hand_anchor(it["holder"]) - Vector3(0, it["h"] * 0.5, 0)
	it["busy"] = true
	it["holder"] = 0
	# unterwegs: ein Auftrag kann das Ding schon hier übernehmen (act("give_…") in missions/)
	_act_all(key, "give_" + str(it["id"]), 0.45)
	var tw := node.create_tween()
	k._arc(tw, node, node.global_position, to, 0.45, 0.2)
	if act_name != "":
		# der Handgriff beginnt, wenn das Ding bei der Figur angekommen ist
		tw.tween_callback(_act_all.bind(key, act_name, seconds))
	if seconds > 0.0:
		# an den Händen der Figur mitbewegen
		var scout: Scout = npcs[key]["scout"]
		var hand := scout._arms[1][2] as Node3D
		tw.tween_method(func(_t: float):
			node.global_position = hand.global_position - Vector3(0, float(it["h"]) * 0.4, 0), 0.0, 1.0, seconds)
	tw.tween_callback(finish)
	if home and k.sources.has(it["id"]):
		var back: Vector3 = (k.source_looks[it["id"]] as Node3D).global_position
		if seconds > 0.0:
			var from := [to]
			tw.tween_callback(func(): from[0] = node.global_position)
			tw.tween_method(func(t: float):
				node.global_position = (from[0] as Vector3).lerp(back, t) + Vector3(0, sin(t * PI) * 0.3, 0), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		if k.items.has(uid):
			k._remove_item(uid))


## Ohne Auftrag (oder nebenbei): schalten, öffnen, benutzen – oder das Ding beim Namen nennen.
func _use_freely(who: int, key: String, what: String, uid: int, held: String) -> void:
	var d: Dictionary = Rooms.THINGS[what]
	if what == "npc":
		var step := _current_step(key)
		k._tell(who, "«%s»" % current(key)["name"], "Τώρα: %s." % current(key)["steps"][step]["text"] if step >= 0 else "")
		return
	if what.begins_with("movie"):
		if held != "tilekontrol":
			k._nope(who, "Πάρε το τηλεκοντρόλ!")
			return
		_put(key, "tv", int(what.right(1)) + 1, who)
		k._tell(who, "Διαλέγω %s." % d["acc"])
		_changed(key)
		return
	if d.has("on"):
		if d.get("needs", "") != "" and held != d["needs"]:
			k._nope(who, "Πάρε %s!" % Ing.ITEMS[d["needs"]]["acc"], "Μετά: %s %s." % [d["on"], d["acc"]])
			return
		# Doppelklick beim Hineinreichen von Seife oder Shampoo: das Wasser läuft weiter
		if what == "shower" and _current_step(key) >= 0:
			var step: Dictionary = current(key)["steps"][_current_step(key)]
			if step["do"] == "use" and k.items.values().any(func(it): return it["busy"] and Rooms.step_items(step).has(it["id"])):
				return
		var v := 0 if int(state[key][what]) > 0 else 1
		_put(key, what, v, who)
		if what == "shower" and mission[key] != 2:
			_put(key, "curtain", 0, who)
		k._tell(who, "%s %s." % [d["on"] if v == 1 else d["off"], d["acc"]])
		k._event_all("switch", _place_of(key, what), what + str(v))
		_changed(key)
		return
	match what:
		"alarm":
			if fx.has(key) and fx[key].get("ringing") == true:
				k._tell(who, "Είναι %s η ώρα." % Rooms.HOURS[int(state[key]["alarm"])])
				return
			var v := int(state[key]["alarm"]) % 12 + 1
			_put(key, "alarm", v, who)
			k._tell(who, "Είναι %s η ώρα." % Rooms.HOURS[v])
			k._event_all("tick", _place_of(key, what))
			_changed(key)
		"tree":
			var n := int(state[key]["apples"])
			if held != "kalathi":
				k._nope(who, "Πάρε πρώτα το καλάθι!")
				k._event_all("apple", Vector3.ZERO, "basket")
			elif n >= 3:
				k._nope(who, "Το καλάθι είναι γεμάτο!")
				k._event_all("apple", Vector3.ZERO, "full")
			else:
				_put(key, "apples", n + 1, who)
				k._tell(who, Rooms.APPLES[n + 1])
				_changed(key)
		"hose":
			if held == "potistiri":
				k._tell(who, "Γεμίζω το ποτιστήρι με νερό.")
				_act_all(key, "fill", 1.2)
				_put(key, "can", 1, who)
				_changed(key)
			else:
				k._nope(who, "Πάρε το ποτιστήρι!")
		"flowers", "soil":
			if held == "potistiri" and int(state[key]["can"]) == 1:
				k._tell(who, "Ποτίζω %s." % ("τα λουλούδια" if what == "flowers" else "το χώμα"))
				_act_all(key, "water_" + what, 1.6)
				_put(key, "can", 0, who)
				if what == "flowers":
					_put(key, "flowers", 1, who)
				elif int(state[key]["soil"]) == 1:
					_put(key, "soil", 2, who)
				_changed(key)
			elif held == "potistiri":
				k._nope(who, "Το ποτιστήρι είναι άδειο!", "Γέμισέ το με νερό.")
			elif held == "sporoi" and what == "soil" and int(state[key]["soil"]) == 0:
				k._tell(who, "Φυτεύω τους σπόρους στο χώμα.")
				_give(uid, key, _place_of(key, what), 0.0, true, func(): _put(key, "soil", 1, who); _changed(key))
			else:
				_name_it(who, what)
		"dogbowl":
			if held == "trofi":
				k._tell(who, "Βάζω φαγητό στο μπολ του σκύλου.")
				_give(uid, key, _place_of(key, what), 0.0, true, func(): _put(key, "dogbowl", 1, who); _changed(key))
			else:
				_name_it(who, what)
		"sofa":
			if held == "maxilari":
				k._tell(who, "Βάζω το μαξιλάρι στον καναπέ.")
				_give(uid, key, _place_of(key, what), 0.0, true, func(): _put(key, "cushion", 1, who); _changed(key))
			else:
				_name_it(who, what)
		"bed":
			if held in ["kouverta_y", "maxilari_y"]:
				k._tell(who, "Βάζω %s στο κρεβάτι." % Ing.ITEMS[held]["acc"])
				var bit := 1 if held == "kouverta_y" else 2
				_give(uid, key, _place_of(key, what), 0.0, true, func(): _put(key, "bed", int(state[key]["bed"]) | bit, who); _changed(key))
			else:
				_name_it(who, what)
		"dog":
			k._tell(who, "Γαβ γαβ!", "Αυτός είναι ο σκύλος.")
		_:
			_name_it(who, what)


## „Αυτός είναι ο καναπές.“
func _name_it(who: int, what: String) -> void:
	var gr: String = Rooms.THINGS[what]["gr"]
	var art := gr.split(" ")[0]
	var this: String = {"ο": "Αυτός είναι", "η": "Αυτή είναι", "το": "Αυτό είναι", "τα": "Αυτά είναι"}.get(art, "Αυτό είναι")
	k._tell(who, "%s %s." % [this, gr])


## Klick auf ein liegendes Ding, das ein Auftrag „benutzen“ will (Zahnpasta auf die Bürste).
func use_item(who: int, target_id: String) -> bool:
	var key := str(Ing.ITEMS[target_id].get("room", ""))
	if key == "" or finished[key]:
		return false
	var i := _current_step(key)
	if i < 0:
		return false
	var step: Dictionary = current(key)["steps"][i]
	var uid: int = k.held_by(who)
	if step["do"] != "use" or not Rooms.step_things(step).has(target_id) or uid == 0 or not Rooms.step_items(step).has(k.items[uid]["id"]):
		return false
	k._tell(who, step["text"] + ".")
	k._event_all("squeeze", k._hand_anchor(who))
	for s in step.get("set", {}):
		_put(key, s, int(step["set"][s]), who)
	_mark(key, i, who)
	return true


## Will der Auftrag genau dieses Ding genau dort haben, wo man es gerade ablegt (Decke aufs Bett, Futter in den Napf)? „raum/ding“ oder ""
func wanted_at(id: String, at: Vector3) -> String:
	var key := str(Ing.ITEMS[id].get("room", ""))
	if not rooms.has(key) or finished[key]:
		return ""
	var step: Dictionary = current(key)["steps"][maxi(_current_step(key), 0)]
	if step["do"] != "use" or not step.get("item_to", "") in ["home", "npc"] or not Rooms.step_items(step).has(id):
		return ""
	for what in Rooms.step_things(step):
		if not rooms[key].things.has(what):
			continue
		for c in (rooms[key].things[what] as Node).get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				var half: Vector3 = ((c as CollisionShape3D).shape as BoxShape3D).size * 0.5 + Vector3(0.05, 0.3, 0.05)
				var p := ((c as CollisionShape3D).to_local(at) / half).abs()
				if p.x < 1.0 and p.y < 1.0 and p.z < 1.0:
					return "%s/%s" % [key, what]
	return ""


## Wo Figuren stehen, die dieses geworfene Ding fangen wollen (ihr Auftrag heißt: werfen)
func catchers(id: String) -> Array:
	var out := []
	for key in npcs:
		if (current(key)["steps"] as Array).any(func(s): return s["do"] == "throw" and Rooms.step_items(s).has(id)):
			out.append((npcs[key]["node"] as Node3D).global_position)
	return out


## Etwas wurde geworfen (Ball).
func thrown(who: int, id: String) -> void:
	var key := str(Ing.ITEMS[id].get("room", ""))
	if key == "" or finished[key]:
		return
	var i := _current_step(key)
	if i >= 0 and current(key)["steps"][i]["do"] == "throw" and Rooms.step_items(current(key)["steps"][i]).has(id):
		_mark(key, i, who)


## Lohnt es sich, dieses Ding ohne Maus anzusteuern?
func fits(body: Object, held: String) -> bool:
	var id := str(body.get_meta("id", ""))
	if id.begins_with("movie"):
		return held == "tilekontrol"
	if id == "tv":
		return int(state["living"]["tv"]) != 1
	return true


## Was der Knopf gerade tut (Touch und Tastatur): Verb
func verb(body: Object, held: String) -> String:
	var id := str(body.get_meta("id", ""))
	var key := str(body.get_meta("room", ""))
	if id == "bear":
		return "βρήκα!"
	if id == "npc":
		return "δίνω" if held != "" else "μιλάω"
	if id == "grammar":
		return "διαβάζω"
	if id == "puzzle":
		return "παίζω"
	if id.begins_with("movie"):
		return "διαλέγω"
	var d: Dictionary = Rooms.THINGS.get(id, {})
	if d.has("on") and state.has(key):
		return str(d["off"] if int(state[key][id]) > 0 else d["on"]).to_lower()
	return {"tree": "μαζεύω", "flowers": "ποτίζω", "alarm": "αλλάζω", "hose": "γεμίζω", "basin": "πλένω"}.get(id, "βάζω" if held != "" else "κοιτάω")


# ---------------------------------------------------------------- Handgriffe sichtbar machen

func _act_all(key: String, act: String, seconds: float) -> void:
	k._event_all("act", Vector3.ZERO, "%s:%s:%.1f" % [key, act, seconds])


## Läuft bei allen: Bewegung der Figur, Schaum, Tropfen, Gießen.
func act(text: String) -> void:
	var p := text.split(":")
	if p.size() != 3 or not rooms.has(p[0]):
		return
	var room: Node3D = rooms[p[0]]
	var seconds := clampf(float(p[2]), 0.2, 6.0)
	_acts.append({"room": p[0], "act": p[1], "t": 0.0, "for": seconds})
	if fx.has(p[0]):
		var f: MissionFx = fx[p[0]]
		f.act_name = p[1]
		f.act_t = 0.0
		f.act_for = seconds
		if f.act(p[1], seconds):
			return
	if not room.visible:
		return
	var at := (npcs[p[0]]["node"] as Node3D).to_global(Vector3(0, 0.92, -0.42))
	match p[1]:
		"foam":
			var showering: bool = npcs[p[0]]["at"] == "shower"
			for i in int(seconds / 0.3):
				get_tree().create_timer(i * 0.3).timeout.connect(func():
					_foam(at + (Vector3(-0.35, 1.05, 0) if showering else Vector3.ZERO), 9 if showering else 6))
			k.sfx.play("shake", at)
		"rinse", "face":
			for i in int(seconds / 0.4):
				get_tree().create_timer(i * 0.4).timeout.connect(func():
					k._drops(at + Vector3(0, 0.25 if p[1] == "face" else 0.0, 0), 10, 0.8))
			k.sfx.play("pour", at)
		"brush":
			for i in int(seconds / 0.4):
				get_tree().create_timer(0.3 + i * 0.4).timeout.connect(func(): _foam(at + Vector3(0, 0.24, 0.04), 3))
			k.sfx.play("shake", at)
		"fill":
			var f := room.to_global(room.spots["hose"])
			k._pour_stream(f, 0.75, Color(0.6, 0.85, 1.0))
			k.sfx.play("pour", f)
		"water", "water_flowers", "water_soil":
			var spot := "flowers"
			if p[1] == "water_soil" or (p[1] == "water" and current("garden")["key"] == "plant"):
				spot = "soil"
			var c := room.to_global(room.spots[spot])
			for i in 8:
				get_tree().create_timer(i * 0.18).timeout.connect(func():
					k._drops(c + Vector3((i - 3.5) * 0.26, 0.55, 0.0), 12, 0.5))
			k.sfx.play("pour", c)


## Seifenblasen und Schaum: weiße Kügelchen, die aufsteigen und zerplatzen.
func _foam(at: Vector3, count: int) -> void:
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.022
	m.height = 0.044
	m.radial_segments = 8
	m.rings = 4
	var fm := Items.mat(Color(1, 1, 1, 0.85))
	fm.roughness = 0.2
	m.material = fm
	p.mesh = m
	p.amount = count
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 0.7
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.09
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.gravity = Vector3(0, 0.1, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.5
	p.position = at
	p.finished.connect(p.queue_free)
	k.add_child(p)
	p.emitting = true


# ---------------------------------------------------------------- Suchspiel

func set_hide(on: bool) -> void:
	if on == not hide_game.is_empty():
		return
	hide_game = {"room": "", "i": 0, "found": {}, "t": 0.0, "hint": false} if on else {}
	if on:
		_hide_again()
	else:
		_changed_hide()


func _hide_again() -> void:
	var list: Array = Rooms.HIDES.keys().filter(func(r): return unlocked.has(r))
	if list.size() > 1:
		list.erase(hide_game["room"])
	var old := [hide_game["room"], hide_game["i"]]
	hide_game["room"] = list[randi() % list.size()]
	var n := (Rooms.HIDES[hide_game["room"]] as Array).size()
	hide_game["i"] = randi() % n
	if old == [hide_game["room"], hide_game["i"]]:
		# nur ein Raum offen: wenigstens ein anderes Versteck
		hide_game["i"] = (int(hide_game["i"]) + 1 + randi() % (n - 1)) % n
	hide_game["t"] = 0.0
	hide_game["hint"] = false
	_changed_hide()


func _changed_hide() -> void:
	_show_bear()
	k.house_changed("")


func _found(who: int) -> void:
	if hide_game.is_empty() or k._player_pos(who).distance_to(_bear.global_position) > 4.5 \
			or Time.get_ticks_msec() - _hide_ms < 700:
		return
	_hide_ms = Time.get_ticks_msec()
	var hint: String = Rooms.HIDES[hide_game["room"]][hide_game["i"]][2]
	hide_game["found"][who] = int(hide_game["found"].get(who, 0)) + 1
	k._event_all("bear", _bear.global_position, "%s|%d|%d|%d" % [hide_game["room"], hide_game["i"], teddy.stage(hide_game["room"], hide_game["i"], who), who])
	k._tell(who, "Μπράβο! Βρήκες το αρκουδάκι!", hint.replace("Είναι", "Ήταν"))
	for other in [k.my_id] + k.peers.keys():
		if other != who:
			k._tell(other, "%s βρήκε το αρκουδάκι!" % k.People.cap(k.People.nom(k._name_i(who))), hint.replace("Είναι", "Ήταν"))
	_hide_again()


## Zeile oben auf dem Bildschirm: [Frage, Hinweis]
func hide_text() -> Array:
	if hide_game.is_empty():
		return []
	var was: Array = teddy.was()
	if not was.is_empty():
		# gerade gefunden: der Satz bleibt stehen, solange er tanzt
		return ["Μπράβο!", str(Rooms.HIDES[was[0]][was[1]][2]).replace("Είναι", "Ήταν")]
	var where := "Είναι %s." % Rooms.ROOMS[hide_game["room"]]["in"]
	if hide_game["hint"]:
		where += " " + str(Rooms.HIDES[hide_game["room"]][int(hide_game["i"])][2])
	return [Rooms.HIDE_ASK, where]


# ---------------------------------------------------------------- Puzzle

func _shuffle() -> void:
	var order: Array = range(PIECES.x * PIECES.y)
	while order == range(order.size()):
		order.shuffle()
	puzzle["order"] = order
	puzzle["solved"] = false
	puzzle["by"] = {}


func puzzle_pick(i: int) -> void:
	puzzle["pic"] = posmod(i, Rooms.PUZZLES.size())
	_shuffle()
	k.house_changed("")


## Zwei Teile tauschen. piece: Dieses Teil soll nach b, auch wenn es jemand inzwischen von a weggelegt hat.
func puzzle_swap(who: int, a: int, b: int, piece := -1) -> void:
	var order: Array = puzzle["order"]
	if piece >= 0:
		a = order.find(piece)
		if b >= 0 and b < order.size() and order[b] == b:
			return    # dort liegt seit eben schon das richtige
	if puzzle["solved"] or a == b or a < 0 or b < 0 or a >= order.size() or b >= order.size():
		return
	var t = order[a]
	order[a] = order[b]
	order[b] = t
	if order[a] == a or order[b] == b:
		puzzle["by"][who] = int(puzzle["by"].get(who, 0)) + int(order[a] == a) + int(order[b] == b)
	if order == range(order.size()):
		puzzle["solved"] = true
		var p: Dictionary = Rooms.PUZZLES[puzzle["pic"]]
		k._tell(0, "Μπράβο! Είναι %s!" % p["gr"], p["where"])
	k.house_changed("")
	if not k.peers.is_empty():
		k._reach_fx(who, rooms["living"].puzzle.to_global(PuzzleBoard.slot_pos(b)))


## Jemand hebt ein Teil an oder legt es hin („wer:teil“, −1 = keins): zu sehen auf dem Tisch und in der Nahansicht.
func puzzle_held(what: String) -> void:
	var p := what.split(":")
	if p.size() != 2 or int(p[0]) == k.my_id:
		return
	var board: PuzzleBoard = rooms["living"].puzzle
	board.other_holds(int(p[0]), int(p[1]))
	if int(p[1]) >= 0 and int(p[1]) < board.pieces.size():
		k._show_reach(int(p[0]), board.to_global(PuzzleBoard.slot_pos(board.pieces[int(p[1])].slot)))


# ---------------------------------------------------------------- Abgleich und Speichern

func block() -> Dictionary:
	var st := {}
	var ms := {}
	var np := {}
	for key in rooms:
		st[key] = state[key]
		ms[key] = [mission[key], int(finished[key]), steps[key].keys().map(func(s): return [s, steps[key][s]]), completed[key].keys()]
		np[key] = [npcs[key]["at"], npcs[key]["mood"], npcs[key]["held"]]
	var hd := []
	if not hide_game.is_empty():
		hd = [hide_game["room"], hide_game["i"], int(hide_game["hint"]), hide_game["found"].keys().map(func(w): return [w, hide_game["found"][w]])]
	return {"s": st, "m": ms, "n": np, "u": unlocked.keys(), "hd": hd, "pz": [puzzle["pic"], puzzle["order"], int(puzzle["solved"])]}


func apply_block(b: Dictionary) -> void:
	for key in rooms:
		var st = b.get("s", {}).get(key, {})
		if st is Dictionary:
			for what in state[key]:
				if st.has(what) and int(st[what]) != int(state[key][what]):
					state[key][what] = int(st[what])
					_show(key, what, not _synced)
		var m = b.get("m", {}).get(key)
		if m is Array and m.size() == 4:
			mission[key] = clampi(int(m[0]), 0, Rooms.missions(key).size() - 1)
			finished[key] = int(m[1]) == 1
			steps[key] = {}
			for e in m[2]:
				steps[key][str(e[0])] = int(e[1])
			completed[key] = {}
			for i in m[3]:
				completed[key][int(i)] = true
		var n = b.get("n", {}).get(key)
		if n is Array and n.size() == 3:
			if npcs[key]["at"] != str(n[0]):
				npcs[key]["at"] = str(n[0])
				npcs[key]["arrived"] = false
			npcs[key]["mood"] = str(n[1])
			npcs[key]["held"] = str(n[2]) if Ing.ITEMS.has(str(n[2])) else ""
			if not _synced:
				# frisch dazugekommen: die Figuren sind schon da, wo sie hingehören
				npcs[key]["motion"].snap()
		_show_wish(key)
	_synced = true
	unlocked = {}
	for r in b.get("u", []):
		unlocked[str(r)] = true
	var hd = b.get("hd", [])
	hide_game = {}
	if hd is Array and hd.size() == 4 and Rooms.HIDES.has(str(hd[0])):
		var found := {}
		for e in hd[3]:
			found[int(e[0])] = int(e[1])
		hide_game = {"room": str(hd[0]), "i": int(hd[1]), "hint": int(hd[2]) == 1, "found": found, "t": 0.0}
	_show_bear()
	var pz = b.get("pz", [])
	if pz is Array and pz.size() == 3 and pz[1] is Array and pz[1].size() == PIECES.x * PIECES.y:
		puzzle = {"pic": posmod(int(pz[0]), Rooms.PUZZLES.size()), "order": pz[1].map(func(v): return int(v)), "solved": int(pz[2]) == 1, "by": {}}


## Der eigene Fortschritt bleibt auf dem Gerät (nur wer die Küche leitet bzw. allein spielt).
func save_progress() -> void:
	if k.online_role == "client" or k.no_save:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("house", "recipes", recipes_done)
	cfg.set_value("house", "unlocked", unlocked.keys())
	for key in completed:
		cfg.set_value("house", "done_" + key, completed[key].keys())
	cfg.save(SAVE)


func load_progress() -> void:
	unlocked = {"kitchen": true}
	recipes_done = 0
	for key in completed:
		completed[key] = {}
	if open_all:
		for key in Rooms.ROOMS:
			unlocked[key] = true
	var cfg := ConfigFile.new()
	if k.no_save or cfg.load(SAVE) != OK:
		return
	recipes_done = int(cfg.get_value("house", "recipes", 0))
	for r in cfg.get_value("house", "unlocked", []):
		if Rooms.ROOMS.has(str(r)):
			unlocked[str(r)] = true
	for key in completed:
		for i in cfg.get_value("house", "done_" + key, []):
			if int(i) < Rooms.missions(key).size():
				completed[key][int(i)] = true


## Zurück aus der Klasse: der eigene Fortschritt und alles auf Anfang.
func leave_class() -> void:
	hide_game = {}
	_synced = false
	_show_bear()
	load_progress()
	# in der Klasse waren mehr Türen offen als bei einem selbst
	for key in room_door:
		if not unlocked.has(key):
			k.world.set_door(room_door[key], false)
	reset()


## Alles auf Anfang (nur die Aufträge, die gerade laufen; Türen und Geschafftes bleiben).
func reset() -> void:
	for key in rooms:
		for s in Rooms.STATES[key]:
			_put(key, s, int(Rooms.STATES[key][s]), 0)
		_begin(key, int(mission[key]), true)
	_shuffle()
	k.house_changed("")

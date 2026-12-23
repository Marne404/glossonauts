extends "res://scripts/world.gd"
## Ein Raum des Hauses (Wohnzimmer, Schlafzimmer, Bad, Garten): Boden, Möbel und alles, was sich verändert.
## Ursprung = Mitte des Raums. Die Wände stehen in house.gd (sie gehören immer zwei Räumen).
## Was gerade an, offen oder nass ist, sagt house.gd über show_state(): Dieser Raum zeigt es nur.

const Rooms := preload("res://scripts/rooms.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")
const FlowerBed := preload("res://scripts/flower_bed.gd")
const AlarmClock := preload("res://scripts/alarm_clock.gd")
const HO := "res://assets/house/"
const SOIL := Color(0.42, 0.27, 0.17)

var key := ""
## Die Küche (kitchen.gd): dort werden die nehmbaren Dinge angemeldet
var k: Node3D
## Kennwort -> anklickbarer Körper
var things := {}
## Zustände, wie sie gerade zu sehen sind
var shown := {}
## Wohin eine Wirkung gehört (Hände am Waschbecken, Blumen …): Kennwort -> Ort im Raum
var spots := {}

var _t := 0.0
var _parts := {}         # Kennwort -> Knoten (oder Liste)
var _lamp: OmniLight3D
var _fills: Array[OmniLight3D] = []
var radio: Node3D          # radio.gd (nur im Wohnzimmer)
var _screen: ShaderMaterial
## Das Spiel der Konsole auf dem Fernseher (tv_game.gdshader): Startbild; gespielt wird in missions/living_games.gd
var game: ShaderMaterial
var telly: Node3D          # tv.gd (nur im Wohnzimmer)
var _dog: AnimationPlayer
var _tw := {}


func _ready() -> void:
	position = Rooms.center(key)
	match key:
		"living":
			_living()
		"bedroom":
			_bedroom()
		"bathroom":
			_bathroom()
		"garden":
			_garden()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if key == "bathroom":
		_steam_tick()


# ---------------------------------------------------------------- Hilfen

## Etwas zum Anklicken: Kennwort aus rooms.gd (THINGS), Kasten, Ort.
func thing(id: String, size: Vector3, pos: Vector3, layer := L_DOOR) -> StaticBody3D:
	var b := solid(self, size, pos, "use", layer)
	b.set_meta("id", id)
	b.set_meta("room", key)
	b.set_meta("label", Rooms.THINGS[id]["gr"] if Rooms.THINGS.has(id) else "")
	things[id] = b
	return b


## Ein nehmbares Ding an seinem Platz.
func source(id: String, pos: Vector3, yaw := 0.0) -> void:
	k._add_source(id, pos, 1.0, self, 1, yaw)


func _block(size: Vector3, pos: Vector3) -> void:
	solid(self, size, pos, "", L_PLAYER)


func _room_light(energy := 0.8) -> void:
	var web := is_web_look()
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, 2.3, 0)
	_lamp.omni_range = 7.5
	_lamp.light_color = Color(1.0, 0.88, 0.7)
	_lamp.set_meta("energy", energy * (0.7 if web else 1.0))
	_lamp.light_energy = _lamp.get_meta("energy")
	add_child(_lamp)
	for p in [Vector3(-2.2, 2.3, -2.0), Vector3(2.2, 2.3, 2.0)]:
		var f := OmniLight3D.new()
		f.position = p
		f.omni_range = 5.5
		f.light_color = Color(1.0, 0.95, 0.86)
		f.set_meta("energy", 0.32)
		f.light_energy = 0.32
		add_child(f)
		_fills.append(f)


## Decke, Boden (aus einer Textur) und Deckenlampe.
func _shell(floor_tex: Texture2D, tiles: Vector2, size := Vector2(8, 8)) -> void:
	solid(self, Vector3(size.x + 0.6, 0.2, size.y + 0.6), Vector3(0, -0.1, 0))
	var f := Items.box(self, Vector3(size.x + 0.5, 0.1, size.y + 0.5), Vector3(0, -0.05, 0), Color.WHITE)
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = floor_tex
	fm.uv1_triplanar = true
	fm.uv1_scale = Vector3(tiles.x, 1, tiles.y)
	fm.roughness = 0.7
	f.material_override = fm
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ceiling := Items.box(self, Vector3(size.x + 0.6, 0.08, size.y + 0.6), Vector3(0, CEILING_Y + 0.04, 0), Color(1.0, 0.98, 0.94))
	var cm := ceiling.material_override as StandardMaterial3D
	cm.emission_enabled = true
	cm.emission = Color(1.0, 0.97, 0.92)
	cm.emission_energy_multiplier = 0.42
	_parts["ceiling"] = cm
	for side in [-1.0, 1.0]:
		for strip in [Items.box(self, Vector3(size.x, 0.1, 0.07), Vector3(0, CEILING_Y - 0.05, side * (size.y / 2.0 - 0.035)), WHITE),
				Items.box(self, Vector3(0.07, 0.1, size.y), Vector3(side * (size.x / 2.0 - 0.035), CEILING_Y - 0.05, 0), WHITE)]:
			strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ceiling_lamp(at: Vector3) -> void:
	var cord := Items.disc(self, 0.008, 0.5, Vector3(at.x, CEILING_Y - 0.25, at.z), Color(0.15, 0.15, 0.17))
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var holder := Node3D.new()
	holder.position = Vector3(at.x, CEILING_Y - 0.68, at.z)
	add_child(holder)
	Items.fit(holder, KF + "lampSquareCeiling.glb", 0.5)
	_parts["shade"] = _shine(holder, Color(1.0, 0.82, 0.55), 0.9)


## Lässt ein Modell warm leuchten; Ergebnis: seine Materialien (zum Ausschalten).
func _shine(node: Node, color: Color, energy: float, only := "") -> Array:
	var out: Array = []
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if only != "" and not str(mi.name).contains(only):
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var mat := (src.duplicate() if src else StandardMaterial3D.new()) as BaseMaterial3D
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = energy
			mat.set_meta("energy", energy)
			mi.set_surface_override_material(i, mat)
			out.append(mat)
	return out


## Wandfarbe: dünne Tafel vor dem Putz, mit Aussparungen für Türen und Fenster.
## side: "n" (−z), "s" (+z), "w" (−x), "e" (+x); holes: [[Mitte, unten, oben], …], jede 1,6 m breit
func _paint(color: Color, holes := {}, half := Vector2(4, 4), low := 0.62) -> void:
	var mat := Items.mat(color)
	mat.roughness = 0.95
	for side: String in ["n", "s", "w", "e"]:
		var along: float = half.x if side in ["n", "s"] else half.y
		var pieces: Array = []     # [von, bis, unten, oben]
		var from := -along
		var list: Array = holes.get(side, [])
		list.sort_custom(func(a, b): return a[0] < b[0])
		for h in list:
			pieces.append([from, h[0] - 0.8, low, CEILING_Y])
			if h[1] > low:
				pieces.append([h[0] - 0.8, h[0] + 0.8, low, h[1]])
			if h[2] < CEILING_Y:
				pieces.append([h[0] - 0.8, h[0] + 0.8, h[2], CEILING_Y])
			from = h[0] + 0.8
		pieces.append([from, along, low, CEILING_Y])
		for p in pieces:
			if p[1] - p[0] < 0.01:
				continue
			var mid: float = (p[0] + p[1]) / 2.0
			var h: float = p[3] - p[2]
			var y: float = (p[2] + p[3]) / 2.0
			var m := MeshInstance3D.new()
			var b := BoxMesh.new()
			var flat: bool = side in ["n", "s"]
			b.size = Vector3(p[1] - p[0], h, 0.02) if flat else Vector3(0.02, h, p[1] - p[0])
			m.mesh = b
			m.material_override = mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sgn := -1.0 if side in ["n", "w"] else 1.0
			m.position = Vector3(mid, y, sgn * (half.y - 0.0)) if flat else Vector3(sgn * half.x, y, mid)
			add_child(m)


## Dielen: warme Holzbretter mit Fugen (wird wiederholt).
static func plank_texture(base := Color(0.8, 0.58, 0.38)) -> ImageTexture:
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for row in 4:
		var shade := rng.randf_range(0.9, 1.06)
		var joint := rng.randi_range(10, 118)
		for y in 32:
			for x in 128:
				var grain := sin((y + sin(x * 0.05 + row) * 2.0) * 1.1) * 0.018
				var c := base * (shade + grain)
				if y == 0 or x == joint:
					c = base * 0.68
				img.set_pixel(x, row * 32 + y, Color(c, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func bath_texture() -> ImageTexture:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dark := (x < 32) != (y < 32)
			var c := Color(0.62, 0.84, 0.88) if dark else Color(0.95, 0.98, 0.98)
			if x % 32 == 0 or y % 32 == 0:
				c = Color(0.8, 0.86, 0.88)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## BloxBits-Modell (siehe Items.pick) hinstellen; null, wenn die Dateien fehlen (dann das bisherige Modell nehmen).
## surf: mit genauen Flächen zum Ablegen
func _bb(model: String, pos: Vector3, yaw: float, size: float, surf := true) -> Node3D:
	var path := Items.pick(model, "")
	if path == "":
		return null
	return _prop(path, pos, yaw, size) if surf else _deco(path, pos, yaw, size)


## Bild im Rahmen: motif = Ausschnitt aus bilder.png (eigene Zeichnungen: Insel, Sonnenblume, Ölzweig, Katze); "" = Spiegelglas
const MOTIFS := {"insel": Rect2(0, 0, 512, 284), "blume": Rect2(0, 288, 160, 224), "elia": Rect2(164, 288, 160, 224), "gata": Rect2(328, 288, 184, 184)}

func _picture(path: String, pos: Vector3, yaw: float, size: float, motif: String) -> void:
	var holder := _deco(path, pos, yaw, size)
	var box := Items.bounds(holder.get_child(0), Transform3D())
	# Innenmaß der drei Rahmen (halbe Breite und Höhe, Anteil am Rahmen)
	var inner := Vector2(0.883, 0.803) if path.contains("large") else (Vector2(0.666, 0.738) if path.contains("medium") else Vector2(0.532, 0.528))
	var q := QuadMesh.new()
	q.size = Vector2(box.size.x * inner.x, box.size.y * inner.y)
	var m := StandardMaterial3D.new()
	m.roughness = 0.8
	if motif == "":
		m.albedo_texture = preload("res://assets/house/spiegel.png")
		m.roughness = 0.1
	else:
		m.albedo_texture = preload("res://assets/house/bilder.png")
		var r: Rect2 = MOTIFS[motif]
		m.uv1_offset = Vector3(r.position.x, r.position.y, 0) / 512.0
		m.uv1_scale = Vector3(r.size.x / 512.0, r.size.y / 512.0, 1.0)
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = Vector3(0, box.size.y / 2.0, box.size.z * 0.25 + 0.006)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)


## Sanfte Bewegung einer Eigenschaft (ersetzt eine noch laufende).
func _ease(name: String, node: Object, prop: String, value: Variant, seconds := 0.4) -> void:
	if _tw.has(name) and (_tw[name] as Tween).is_valid():
		(_tw[name] as Tween).kill()
	var tw := create_tween()
	tw.tween_property(node, prop, value, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tw[name] = tw


# ---------------------------------------------------------------- Το σαλόνι

const TV_AT := Vector3(-1.3, 0, -3.62)
const SOFA_AT := Vector3(-1.3, 0, 0.95)

func _living() -> void:
	_shell(plank_texture(), Vector2(0.8, 0.8))
	_room_light()
	_ceiling_lamp(Vector3(-1.3, 0, -0.6))
	_paint(Color(0.98, 0.86, 0.62), {"n": [[2.0, 0.0, 2.8]], "s": [[-2.0, 1.2, 2.8], [2.0, 0.0, 2.8]],
		"w": [[2.0, 0.0, 2.8]], "e": [[-2.0, 0.0, 2.8]]})
	# Fernseher auf der Kommode
	var stand := _prop(KF + "cabinetTelevision.glb", TV_AT, 0.0, 1.9)
	_block(Vector3(1.9, 0.75, 0.6), TV_AT + Vector3(0, 0.37, 0))
	var top := Items.bounds(stand, Transform3D()).size.y
	_prop(KF + "televisionModern.glb", TV_AT + Vector3(0, top, 0), 0.0, 1.5)
	var kt := 1.5 / 0.6848
	var screen := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.668, 0.3685) * kt
	screen.mesh = q
	_screen = ShaderMaterial.new()
	_screen.shader = preload("res://scripts/tv.gdshader")
	screen.material_override = _screen
	screen.position = TV_AT + Vector3(0, top + 0.2622 * kt, 0.0214 * kt + 0.006)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(screen)
	# Bild der Konsole: liegt vor dem Fernsehbild, solange sie an ist; sonst winzig dahinter (so ist der Shader schon übersetzt)
	var play := MeshInstance3D.new()
	play.mesh = q
	game = ShaderMaterial.new()
	game.shader = preload("res://scripts/tv_game.gdshader")
	play.material_override = game
	play.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	play.position = screen.position
	add_child(play)
	_parts["game"] = play
	spots["tv"] = screen.position
	thing("tv", Vector3(1.5, 0.95, 0.12), screen.position - Vector3(0, 0, 0.05))
	var names: Array = []
	for i in 3:
		var at := screen.position + Vector3((i - 1) * q.size.x / 3.0, 0, 0.03)
		thing("movie%d" % (i + 1), Vector3(q.size.x / 3.0 - 0.03, q.size.y, 0.05), at)
		var l := label(self, ["κινούμενα\nσχέδια", "κωμωδία", "περιπέτεια"][i], at + Vector3(0, -0.29, 0.01), 0.0012)
		l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		names.append(l)
	_parts["movie_names"] = names
	telly = preload("res://scripts/tv.gd").new()
	add_child(telly)
	telly.setup(self, _screen, names, screen.position)
	# Sofa, Teppich, Tisch
	_prop(F + "couch.gltf", SOFA_AT, PI, 2.7)
	_block(Vector3(2.7, 1.1, 1.3), SOFA_AT + Vector3(0, 0.55, 0.05))
	thing("sofa", Vector3(2.5, 0.75, 1.15), SOFA_AT + Vector3(0, 0.4, 0.0), L_DOOR)
	spots["sofa"] = SOFA_AT + Vector3(0, 0.5, -0.1)
	var cushion := Node3D.new()
	# liegt da, wo die Figur später den Kopf hinlegt (POSES "sofa_lie" in house.gd)
	cushion.position = SOFA_AT + Vector3(0.70, 0.44, -0.18)
	cushion.rotation = Vector3(0.1, PI / 2.0, 0.0)
	add_child(cushion)
	cushion.add_child(Items.visual("maxilari", false))
	_parts["cushion"] = cushion
	var rug := _deco(F + "rug_oval_A.gltf", Vector3(-1.3, 0.002, -1.2), 0.0, 3.6)
	rug.scale.y *= 0.25
	_surfaces(rug)
	var table := _deco(F + "table_low.gltf", Vector3(-1.3, 0, -1.3), 0.0, 1.5)
	table.scale.y = 1.5
	_surfaces(table)
	_block(Vector3(1.5, 0.47, 0.94), Vector3(-1.3, 0.235, -1.3))
	source("tilekontrol", Vector3(-0.85, 0.47, -1.15), 0.5)
	# Puzzle auf dem Tisch
	var board := Items.box(self, Vector3(0.52, 0.02, 0.4), Vector3(-1.5, 0.48, -1.3), Color(0.55, 0.36, 0.2))
	_parts["puzzle"] = board
	var pic := MeshInstance3D.new()
	var pq := PlaneMesh.new()
	pq.size = Vector2(0.48, 0.36)
	pic.mesh = pq
	pic.position = Vector3(-1.5, 0.492, -1.3)
	pic.material_override = Items.mat(Color.WHITE)
	pic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pic)
	_parts["puzzle_pic"] = pic
	thing("puzzle", Vector3(0.56, 0.12, 0.44), Vector3(-1.5, 0.5, -1.3))
	# Konsole und Controller auf dem Schränkchen neben dem Fernseher
	var side_at := Vector3(-3.0, 0, -3.62)
	_prop(F + "cabinet_small.gltf", side_at, 0.0, 0.7)
	_block(Vector3(0.7, 0.7, 0.7), side_at + Vector3(0, 0.35, 0))
	var con := Node3D.new()
	con.position = side_at + Vector3(-0.08, 0.7, -0.1)
	add_child(con)
	var shell := MeshInstance3D.new()
	shell.mesh = Mesh3.blob(Vector3(0.19, 0.045, 0.13), 6.0)
	shell.position.y = 0.045
	shell.material_override = Items.mat(Color(0.93, 0.94, 0.96))
	con.add_child(shell)
	_parts["strip"] = Items.box(con, Vector3(0.3, 0.012, 0.004), Vector3(0, 0.045, 0.131), Color(0.14, 0.15, 0.2)).material_override
	var led := Items.mesh(con, _ball(0.012), Vector3(0.13, 0.066, 0.127), Color(0.3, 0.33, 0.36))
	_parts["led"] = led.material_override
	thing("console", Vector3(0.44, 0.18, 0.32), con.position + Vector3(0, 0.08, 0))
	source("xeiristirio", side_at + Vector3(0.14, 0.7, 0.22), 0.3)
	# Bücherregale an der linken Wand, darin das Grammatikbuch und ein Buch zum Lesen
	var kb := 2.0
	var globe := Items.pick("school/globe", "") != ""
	for n in 2:
		var at := Vector3(-3.7, 0, -2.0 + n * 0.94)
		_prop(KF + "bookcaseOpen.glb", at, PI / 2.0, kb)
		_block(Vector3(0.6, 2.0, 0.92), at + Vector3(0, 1.0, 0))
		for i in 3:
			if n == 0 and i == 2:
				continue
			var y := 0.148 * kb + 0.273 * kb * i
			if globe and n == 1 and i == 2:
				_bb("school/globe", at + Vector3(0.02, y, -0.2), 0.6, 0.42)
				_deco(KF + "books.glb", at + Vector3(0.02, y, 0.2), PI / 2.0, 0.3)
				continue
			if globe and n == i:
				_bb("school/book_stack", at + Vector3(0.03, y, 0.2 - 0.4 * n), 0.4 + n, 0.34)
				_deco(KF + "books.glb", at + Vector3(0.02, y, -0.2 + 0.4 * n), PI / 2.0, 0.3)
				continue
			for j in 2:
				_deco(KF + "books.glb", at + Vector3(0.02, y, (j - 0.5) * 0.36), PI / 2.0 + 0.06 * (i - j), 0.3)
	var shelf_y := (0.148 + 0.273 * 2) * kb
	thing("bookcase", Vector3(0.2, 2.0, 1.86), Vector3(-3.88, 1.0, -1.53))
	source("vivlio", Vector3(-3.62, shelf_y, -2.18), PI / 2.0)
	var gram := Node3D.new()
	gram.position = Vector3(-3.6, shelf_y, -1.78)
	gram.rotation.y = PI / 2.0
	add_child(gram)
	# das große Lederbuch, damit man es nicht mit dem blauen Buch zum Lesen verwechselt
	var tome := Items.pick("rpg/book", F + "book_single.gltf")
	if tome.begins_with(F):
		Items.tint(Items.fit(gram, tome, 0.38), Color(0.45, 0.65, 1.0))
	else:
		Items.fit(gram, tome, 0.38, Vector3(0, 0, PI / 2.0))
	thing("grammar", Vector3(0.36, 0.42, 0.2), gram.position + Vector3(0.05, 0.2, 0))
	# Sessel (mit dem Kissen), Bank unter dem Fenster (mit der Decke)
	if _bb("christmas/armchair_red", Vector3(-3.15, 0, 0.25), 0.5, 1.02) == null:
		_prop(F + "armchair.gltf", Vector3(-3.15, 0, 0.25), PI / 2.0 + 0.5, 1.35)
	_block(Vector3(1.15, 0.9, 1.15), Vector3(-3.15, 0.45, 0.25))
	source("maxilari", Vector3(-3.05, 0.563 if Items.pick("christmas/armchair_red", "") != "" else 0.4, 0.2), 0.5)
	_prop(F + "table_low.gltf", Vector3(-1.95, 0, 3.55), 0.0, 1.5)
	_block(Vector3(1.5, 0.35, 0.9), Vector3(-1.95, 0.17, 3.55))
	source("kouverta", Vector3(-1.6, 0.32, 3.5), 0.1)
	_bb("school/book_stack", Vector3(-2.35, 0.32, 3.6), 0.5, 0.36)
	# Radio auf dem Schränkchen rechts
	var rad := Vector3(3.6, 0, 1.35)
	_prop(F + "cabinet_small.gltf", rad, -PI / 2.0, 0.8)
	_block(Vector3(0.8, 0.8, 0.8), rad + Vector3(0, 0.4, 0))
	radio = preload("res://scripts/radio.gd").new()
	radio.position = rad + Vector3(-0.05, 0.8, 0)
	radio.rotation.y = -PI / 2.0
	radio.sfx = k.sfx
	add_child(radio)
	_surfaces(radio.body)
	thing("radio", Vector3(0.34, 0.4, 0.52), rad + Vector3(-0.05, 0.98, 0))
	spots["radio"] = rad + Vector3(-0.05, 0.8, 0)
	# Lichtschalter neben der Küchentür
	_switch("light", Vector3(0.75, 1.25, -3.97), 0.0)
	_moonlight(Vector3(-2.0, 2.0, 3.97), Vector3(1.35, 0.0, 0.75))
	# Fenster zum Garten
	thing("window", Vector3(1.7, 1.7, 0.3), Vector3(-2.0, 2.0, 4.1))
	spots["window"] = Vector3(-2.0, 1.9, 4.0)
	# Deko
	_deco(F + "lamp_standing.gltf", Vector3(0.35, 0, 1.0), 0.0, 1.75)
	_block(Vector3(0.35, 1.7, 0.35), Vector3(0.35, 0.85, 1.0))
	if _bb("office/plant_tall", Vector3(3.55, 0, 3.55), 0.6, 1.15) == null:
		_prop(KF + "pottedPlant.glb", Vector3(3.55, 0, 3.55), 0.6, 1.1)
	_block(Vector3(0.42, 1.0, 0.42), Vector3(3.55, 0.5, 3.55))
	_prop(F + "cactus_medium_A.gltf", Vector3(-3.6, 0, 3.6), 0.4, 0.7)
	_block(Vector3(0.4, 0.8, 0.4), Vector3(-3.6, 0.4, 3.6))
	# Kamin an der rechten Wand, darüber das große Bild
	var fire := Vector3(3.68, 0, -0.12)
	if _bb("christmas/fireplace", fire, PI, 1.5):
		_block(Vector3(0.62, 1.1, 1.5), fire + Vector3(0, 0.55, 0))
		_bb("school/plant_pot_small", fire + Vector3(0.02, 1.055, 0.5), 0.0, 0.3)
		_bb("christmas/candle", fire + Vector3(-0.02, 1.055, -0.52), 0.0, 0.2)
		_bb("christmas/candle", fire + Vector3(0.1, 1.055, -0.4), 1.0, 0.15)
		_picture(F + "pictureframe_large_B.gltf", Vector3(3.95, 1.5, -0.12), -PI / 2.0, 1.25, "insel")
	else:
		_picture(F + "pictureframe_large_B.gltf", Vector3(3.95, 1.45, 0.2), -PI / 2.0, 1.1, "insel")
	_picture(F + "pictureframe_medium.gltf", Vector3(-3.95, 1.6, 0.25), PI / 2.0, 0.7, "elia")
	# Gitarre an der Wand, Uhr, Tasse
	var guitar := _deco(KK + "guitar_A.gltf", Vector3(-0.45, 0.0, 3.78), PI, 1.05)
	guitar.rotation.x = 0.17
	_bb("school/staff_wall_clock", Vector3(0.0, 1.95, 3.97), PI / 2.0, 0.42, false)
	_bb("office/mug", Vector3(-1.92, 0.47, -1.55), 0.7, 0.12)


## Lichtschalter an der Wand (Wippe kippt).
func _switch(id: String, at: Vector3, yaw: float) -> void:
	var h := Node3D.new()
	h.position = at
	h.rotation.y = yaw
	add_child(h)
	Items.box(h, Vector3(0.13, 0.2, 0.016), Vector3.ZERO, Color(0.97, 0.97, 0.95))
	var rocker := Items.box(h, Vector3(0.07, 0.12, 0.024), Vector3(0, 0, 0.014), UI.SUN)
	_parts["rocker"] = rocker
	thing(id, Vector3(0.3, 0.36, 0.14), at)


## Mondschein, wenn das Licht aus ist (_lights): Schimmer auf der Scheibe, ein Fenster aus Licht auf dem Boden und ein Lichtkegel
## ohne Schatten, der von dort die Umrisse zeigt. window = Mitte der Scheibe (Wand in +z), floor_at = Fleck am Boden.
func _moonlight(window: Vector3, floor_at: Vector3) -> void:
	var spot := SpotLight3D.new()
	spot.position = window + Vector3(0, 0.5, -0.1)
	spot.light_color = Color(0.55, 0.72, 1.0)
	spot.spot_range = 8.5
	spot.spot_angle = 45.0
	spot.spot_angle_attenuation = 1.6
	spot.spot_attenuation = 0.6
	# bleibt immer an (nur ohne Kraft): sonst übersetzt der Browser beim ersten Dunkelwerden alle Shader des Raums neu
	spot.light_energy = 0.0
	add_child(spot)
	spot.basis = Basis.looking_at(floor_at + Vector3(-0.5, 0.6, -0.6) - spot.position)
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			# vier Scheiben mit weichem Rand
			var p := Vector2(absf(x - 31.5), absf(y - 31.5))
			var a := smoothstep(1.0, 4.0, p.x) * smoothstep(1.0, 4.0, p.y) * (1.0 - smoothstep(24.0, 31.0, p.x)) * (1.0 - smoothstep(24.0, 31.0, p.y))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.albedo_color = Color(0.5, 0.68, 1.0, 0.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# am Boden in Richtung des Mondlichts gestreckt
	var away := Vector3(floor_at.x - window.x, 0, floor_at.z - window.z).normalized()
	var panes: Array = []
	for xf: Transform3D in [Transform3D(Basis(Vector3(1.5, 0, 0), Vector3(0, 1.5, 0), Vector3(0, 0, 1)), window + Vector3(0, 0, -0.02)),
			Transform3D(Basis(Vector3(1.2, 0, 0), away * 1.9, Vector3.UP), Vector3(floor_at.x, 0.008, floor_at.z))]:
		var q := MeshInstance3D.new()
		q.mesh = QuadMesh.new()
		q.transform = xf
		q.material_override = mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visible = false
		add_child(q)
		panes.append(q)
	_parts["moon"] = [spot, mat, panes]


# ---------------------------------------------------------------- Το υπνοδωμάτιο

const BED_AT := Vector3(-0.9, 0, 2.72)
const WARD_AT := Vector3(-1.05, 0, -3.62)

func _bedroom() -> void:
	_shell(plank_texture(Color(0.72, 0.54, 0.4)), Vector2(0.8, 0.8))
	_room_light(0.7)
	_ceiling_lamp(Vector3(0, 0, -0.6))
	_paint(Color(0.76, 0.84, 0.97), {"e": [[2.0, 0.0, 2.8]], "w": [[-2.0, 1.2, 2.8]]})
	# Bett: Kissen und Decke sind eigene Teile, damit man es machen kann
	var bed := Node3D.new()
	bed.position = BED_AT
	bed.rotation.y = PI
	var bk := 2.5 / 3.1
	bed.scale = Vector3.ONE * bk
	add_child(bed)
	var plain := Items.mat(Color(0.97, 0.96, 0.94))
	var cover: Array = []
	var pillows: Array = []
	for p in Items.parts(F + "bed_double_A.gltf"):
		var box: AABB = p["aabb"]
		var mi := MeshInstance3D.new()
		mi.mesh = p["mesh"]
		bed.add_child(mi)
		if box.size.x > 1.0 and box.size.x < 1.5:
			pillows.append(mi)
		elif box.size.x > 3.05:
			cover.append(mi)
		elif box.size.x > 2.9:
			# die Matratze: mit Decke das Modell, ohne Decke weiß bezogen
			cover.append(mi)
			var sheet := MeshInstance3D.new()
			sheet.mesh = p["mesh"]
			sheet.material_override = plain
			sheet.scale = Vector3(0.985, 0.985, 0.985)
			bed.add_child(sheet)
	_parts["cover"] = cover
	_parts["pillows"] = pillows
	_surfaces(bed)
	_block(Vector3(2.5, 0.8, 2.42), BED_AT + Vector3(0, 0.4, 0))
	thing("bed", Vector3(2.5, 0.7, 2.4), BED_AT + Vector3(0, 0.36, 0))
	spots["bed"] = BED_AT + Vector3(0, 0.55, 0)
	# Nachttisch mit Lampe und Wecker
	var ns := Vector3(0.8, 0, 3.55)
	_prop(F + "cabinet_small.gltf", ns, PI, 0.72)
	_block(Vector3(0.72, 0.72, 0.72), ns + Vector3(0, 0.36, 0))
	thing("nightstand", Vector3(0.7, 0.68, 0.7), ns + Vector3(0, 0.33, 0))
	var lamp := _prop(F + "lamp_table.gltf", ns + Vector3(0.22, 0.72, 0.1), 0.0, 0.42)
	_parts["shade2"] = _shine(lamp, Color(1.0, 0.8, 0.5), 0.9)
	thing("lamp", Vector3(0.36, 0.44, 0.36), ns + Vector3(0.22, 0.93, 0.1))
	# großer Wecker mit gehenden Zeigern: leicht nach hinten gelehnt und zu dem gedreht, der davorsteht
	var clock := AlarmClock.new()
	clock.position = ns + Vector3(-0.115, 0.72, -0.14)
	clock.rotation = Vector3(0.16, -0.14, 0)
	clock.scale = Vector3.ONE * AlarmClock.BIG
	add_child(clock)
	_parts["clock"] = clock
	var alarm := thing("alarm", Vector3(0.5, 0.58, 0.26), ns + Vector3(-0.115, 1.05, -0.12))
	# gegriffen wird das Rädchen an der Seite, damit die Hand nicht vor den Zeigern steht
	alarm.set_meta("touch", clock.position + clock.basis * AlarmClock.KNOB - alarm.position)
	spots["alarm"] = alarm.position
	# Kleiderschrank: zwei Türen, darin die Kleidung auf den Böden
	var kw := 2.3
	var ward := _deco(KF + "bookcaseClosedDoors.glb", WARD_AT, 0.0, kw)
	for m in ward.find_children("*", "MeshInstance3D", true, false):
		if not str(m.name).begins_with("door") and not str(m.name).begins_with("knob"):
			_surfaces(m as MeshInstance3D, false)
	_block(Vector3(1.1, 2.3, 0.66), WARD_AT + Vector3(0, 1.15, 0))
	var leaves: Array = []
	for d in ward.find_children("door*", "Node3D", true, false):
		leaves.append(d)
	_parts["leaves"] = leaves
	var body := thing("wardrobe", Vector3(1.08, 2.0, 0.1), WARD_AT + Vector3(0, 1.3, 0.33), L_DOOR)
	_parts["ward_body"] = body
	# offen: zum Schließen auf einen der Flügel klicken (dazwischen greift man nach den Kleidern)
	var flaps: Array = []
	for side in [-1.0, 1.0]:
		var flap := solid(self, Vector3(0.16, 1.7, 0.5), WARD_AT + Vector3(side * 0.6, 1.25, 0.5), "use", 0)
		flap.set_meta("id", "wardrobe")
		flap.set_meta("room", key)
		flap.set_meta("label", Rooms.THINGS["wardrobe"]["gr"])
		flaps.append(flap)
	_parts["flaps"] = flaps
	var y1 := 0.153 * kw
	var y2 := 0.435 * kw
	source("roucha_kokkina", Vector3(WARD_AT.x - 0.24, y1, -3.6))
	source("roucha_prasina", Vector3(WARD_AT.x + 0.24, y1, -3.6))
	source("roucha_kitrina", Vector3(WARD_AT.x - 0.24, y2, -3.6))
	source("pitzames", Vector3(WARD_AT.x + 0.24, y2, -3.6))
	# Decke und Kissen warten auf der Bank, Sessel am Fenster
	_prop(F + "table_low.gltf", Vector3(2.5, 0, -3.45), 0.0, 1.6)
	_block(Vector3(1.6, 0.34, 1.0), Vector3(2.5, 0.17, -3.45))
	source("kouverta_y", Vector3(2.15, 0.34, -3.4))
	source("maxilari_y", Vector3(2.8, 0.34, -3.4))
	_prop(F + "armchair.gltf", Vector3(-3.2, 0, -2.2), PI / 2.0, 1.3)
	_block(Vector3(1.15, 0.9, 1.25), Vector3(-3.2, 0.45, -2.2))
	var rug := _deco(F + "rug_rectangle_A.gltf", Vector3(-0.4, 0.002, -0.7), 0.0, 3.0)
	rug.scale.y *= 0.25
	_surfaces(rug)
	# Schreibtisch an der Wand
	var desk := Vector3(-3.55, 0, 0.35)
	if _bb("office/desk", desk, 0.0, 1.45):
		_block(Vector3(0.75, 0.75, 1.45), desk + Vector3(0, 0.37, 0))
		_bb("office/office_chair_blue", Vector3(-2.85, 0, 0.3), PI - 0.35, 1.0)
		_block(Vector3(0.5, 0.9, 0.5), Vector3(-2.85, 0.45, 0.3))
		_bb("school/globe", desk + Vector3(-0.12, 0.71, -0.48), 0.5, 0.4)
		_bb("school/notebook", desk + Vector3(0.08, 0.71, 0.05), PI / 2.0 + 0.15, 0.3)
		_bb("school/book_stack", desk + Vector3(-0.1, 0.71, 0.5), 0.3, 0.32)
		_bb("school/randoseru", Vector3(-3.5, 0, 1.4), 0.4, 0.42)
		_bb("school/staff_wall_clock", Vector3(-3.97, 1.75, 0.35), 0.0, 0.42, false)
	else:
		_deco(F + "lamp_standing.gltf", Vector3(-3.5, 0, 0.0), 0.0, 1.7)
		_block(Vector3(0.35, 1.7, 0.35), Vector3(-3.5, 0.85, 0.0))
	# Spielecke: Kiste mit Stofftier, davor die Eisenbahn
	var toys := Vector3(2.75, 0, 3.5)
	var crate := _bb("farm/crate", toys, PI / 2.0, 0.85)
	if crate:
		_block(Vector3(0.85, 0.4, 0.65), toys + Vector3(0, 0.2, 0))
		_bb("beach/beach_ball", toys + Vector3(0.2, 0.06, 0.0), 0.8, 0.36)
	_deco(KK + "chicken_plushie_A.gltf", toys + Vector3(-0.2, 0.07 if crate else 0.0, 0.0), PI + 0.2, 0.42)
	_deco(KK + "puzzlecube_incomplete.gltf", toys + Vector3(-0.75, 0, -0.15), 0.4, 0.15)
	_bb("christmas/toy_train", toys + Vector3(0.1, 0, -0.75), PI - 0.35, 0.42)
	_picture(F + "pictureframe_medium.gltf", Vector3(-0.9, 1.65, 3.95), PI, 0.8, "blume")
	_picture(F + "pictureframe_small_C.gltf", Vector3(3.93, 1.6, -0.4), -PI / 2.0, 0.5, "gata")
	_picture(F + "pictureframe_large_B.gltf", Vector3(1.0, 1.5, -3.95), 0.0, 1.0, "insel")
	if _bb("office/plant_tall", Vector3(3.5, 0, 0.3), 0.2, 1.05) == null:
		_prop(KF + "pottedPlant.glb", Vector3(3.5, 0, 0.3), 0.2, 1.0)
	_block(Vector3(0.42, 1.0, 0.42), Vector3(3.5, 0.5, 0.3))


# ---------------------------------------------------------------- Το μπάνιο

const BASIN_AT := Vector3(0.0, 0, -2.72)
const SHOWER_AT := Vector3(2.35, 0, 2.35)

func _bathroom() -> void:
	_shell(bath_texture(), Vector2(1.0, 1.0), Vector2(6, 6))
	_room_light(0.75)
	_ceiling_lamp(Vector3(0, 0, 0))
	_paint(Color(0.72, 0.91, 0.9), {"w": [[-2.0, 0.0, 2.8]], "e": [[0.0, 1.2, 2.8]]}, Vector2(3, 3))
	# Waschbecken, Spiegel, Hahn
	var kb := 1.0
	_prop(KF + "bathroomSinkSquare.glb", BASIN_AT, 0.0, kb)
	_block(Vector3(0.74, 1.0, 0.52), BASIN_AT + Vector3(0, 0.5, 0))
	thing("basin", Vector3(0.72, 0.3, 0.36), BASIN_AT + Vector3(0, 0.78, 0.08))
	thing("tap", Vector3(0.24, 0.24, 0.2), BASIN_AT + Vector3(0, 1.0, -0.16))
	spots["tap"] = BASIN_AT + Vector3(0, 0.955, -0.02)
	# Spiegel: Holzrahmen mit Glas (das Modell aus dem Möbelpaket sah vor der hellen Wand aus wie ein Brett)
	_picture(F + "pictureframe_medium.gltf", Vector3(0, 1.32, -2.93), 0.0, 1.05, "")
	thing("mirror", Vector3(0.8, 1.0, 0.12), Vector3(0, 1.85, -2.9))
	var stream := Items.disc(self, 0.012, 0.17, BASIN_AT + Vector3(0, 0.875, -0.02), Color(0.7, 0.9, 1.0, 0.75))
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stream.visible = false
	_parts["stream"] = stream
	# Zwei Schränkchen mit allem fürs Waschen
	for x in [-1.0, 1.0]:
		var at := Vector3(x, 0, -2.62)
		_prop(F + "cabinet_small.gltf", at, 0.0, 0.8)
		_block(Vector3(0.8, 0.8, 0.8), at + Vector3(0, 0.4, 0))
	source("sapouni", Vector3(0.78, 0.8, -2.42), 0.2)
	_prop(HO + "toothcup.glb", Vector3(1.05, 0.8, -2.75), 0.0, 0.14)
	source("odontovourtsa", Vector3(1.05, 0.8, -2.42), 0.3)
	source("odontokrema", Vector3(1.26, 0.8, -2.62), 0.2)
	source("xtena", Vector3(-1.05, 0.8, -2.42), 0.6)
	source("sampouan", Vector3(-0.78, 0.8, -2.68))
	# Handtuch
	var rack := _deco(HO + "towelrack.glb", Vector3(2.9, 1.15, -1.95), -PI / 2.0, 0.8)
	for m in rack.find_children("*", "MeshInstance3D", true, false):
		for i in (m as MeshInstance3D).mesh.get_surface_count():
			(m as MeshInstance3D).set_surface_override_material(i, Items.mat([Color(0.7, 0.72, 0.76), Color(0.98, 0.62, 0.5), Color(1.0, 0.93, 0.85)][i % 3]))
	# neben dem Fenster besteht die Wand aus glatten Stücken: auch dort den blauen Sockel
	for z in [-2.5, 2.5]:
		Items.box(self, Vector3(0.03, 0.62, 1.0), Vector3(2.99, 0.31, z), Color(0.52, 0.71, 0.91)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ts := Vector3(2.55, 0, -0.95)
	_prop(F + "cabinet_small.gltf", ts, -PI / 2.0, 0.7)
	_block(Vector3(0.7, 0.7, 0.7), ts + Vector3(0, 0.35, 0))
	source("petseta", ts + Vector3(-0.02, 0.7, 0), 0.1)
	_prop(KF + "toilet.glb", Vector3(2.5, 0, 0.45), -PI / 2.0, 0.85)
	_block(Vector3(0.75, 0.85, 0.55), Vector3(2.5, 0.42, 0.45))
	_prop(KF + "washer.glb", Vector3(-2.45, 0, 2.5), PI, 0.88)
	_block(Vector3(0.75, 0.88, 0.75), Vector3(-2.45, 0.44, 2.5))
	if _bb("school/chunky_trash_bin", Vector3(-1.6, 0, 2.65), 0.0, 0.42) == null:
		_prop(KF + "trashcan.glb", Vector3(-1.6, 0, 2.7), 0.0, 0.4)
	# Wäschekorb und Badeschuhe
	var hamper := _bb("farm/basket", Vector3(-2.5, 0, 1.6), 0.2, 0.62, false)
	if hamper:
		hamper.scale.y = 2.4
		for c in [[Vector3(0.02, 0.24, -0.1), 0.5, "8fb7e8"], [Vector3(-0.03, 0.27, 0.12), 1.9, "f2f0ea"]]:
			Items.tint(_deco(KK + "Textiles_A.gltf", Vector3(-2.5, 0, 1.6) + c[0], c[1], 0.32), Color(c[2]), true)
		_block(Vector3(0.5, 0.3, 0.62), Vector3(-2.5, 0.15, 1.6))
	_bb("beach/flip_flops", Vector3(0.55, 0, 2.55), 0.5, 0.3)
	# Dusche mit Vorhang
	var shower := _deco(KF + "shower.glb", SHOWER_AT, 0.0, 2.3)
	for d in shower.find_children("door*", "", true, false):
		(d as Node3D).visible = false
	_surfaces(shower)
	_block(Vector3(1.2, 2.3, 1.2), SHOWER_AT + Vector3(0, 1.15, 0))
	thing("shower", Vector3(1.24, 2.2, 1.24), SHOWER_AT + Vector3(0, 1.15, 0))
	spots["shower"] = SHOWER_AT + Vector3(0, 1.2, 0)
	var curtain := Node3D.new()
	curtain.position = SHOWER_AT
	add_child(curtain)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_texture = _curtain_texture()
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.roughness = 0.9
	for side in 2:
		var c := MeshInstance3D.new()
		c.mesh = _wavy(1.26, 2.05)
		c.material_override = cloth
		c.position = Vector3(-0.63, 0.12, 0) if side == 0 else Vector3(0, 0.12, -0.65)
		c.rotation.y = PI / 2.0 if side == 0 else 0.0
		curtain.add_child(c)
	_parts["curtain"] = curtain
	for s in [[Vector3(0.03, 0.03, 1.3), Vector3(-0.63, 2.19, 0)], [Vector3(1.3, 0.03, 0.03), Vector3(0, 2.19, -0.65)]]:
		Items.box(self, s[0], SHOWER_AT + s[1], METAL.lightened(0.3))
	_parts["steam"] = _steam(SHOWER_AT + Vector3(0, 2.1, 0), 0.5, 22)
	_parts["rain"] = _rain(SHOWER_AT + Vector3(0, 2.0, 0))
	var mat := _deco(HO + "bathmat.glb", Vector3(1.15, 0.004, 1.9), PI / 2.0, 0.95)
	_surfaces(mat)
	if _bb("office/plant_tall", Vector3(-2.6, 0, 0.6), 0.6, 1.0) == null:
		_prop(KF + "pottedPlant.glb", Vector3(-2.6, 0, 0.6), 0.6, 0.9)
	_block(Vector3(0.4, 0.9, 0.4), Vector3(-2.6, 0.45, 0.6))
	_picture(F + "pictureframe_small_C.gltf", Vector3(-1.2, 1.5, 2.93), PI, 0.5, "gata")


## Vorhang: gewellter Stoff, Breite w, Höhe h, Unterkante bei y = 0.
func _wavy(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 42
	for i in n:
		for j in [[i, 0.0], [i + 1, 0.0], [i + 1, 1.0], [i, 0.0], [i + 1, 1.0], [i, 1.0]]:
			var u: float = float(j[0]) / n
			var x := (u - 0.5) * w
			st.set_uv(Vector2(u, 1.0 - j[1]))
			st.set_normal(Vector3(-cos(u * TAU * 7.0) * 0.75, 0, 1).normalized())
			st.add_vertex(Vector3(x, j[1] * h, sin(u * TAU * 7.0) * 0.028))
	return st.commit()


func _curtain_texture() -> ImageTexture:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var c := Color(0.98, 0.98, 0.99)
			var p := Vector2(x % 16 - 7.5, (y + (8 if (x / 16) % 2 == 1 else 0)) % 16 - 7.5)
			if p.length() < 4.2:
				c = Color("58a6e0")
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _steam(at: Vector3, radius: float, count: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.07
	m.height = 0.14
	m.radial_segments = 8
	m.rings = 4
	var sm := Items.mat(Color(1, 1, 1, 0.2))
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = sm
	p.mesh = m
	p.amount = count
	p.lifetime = 1.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.3
	p.gravity = Vector3(0, 0.15, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	p.position = at
	p.emitting = false
	add_child(p)
	return p


func _rain(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.006, 0.06, 0.006)
	var wm := Items.mat(Color(0.7, 0.88, 1.0, 0.7))
	m.material = wm
	p.mesh = m
	p.amount = 50
	p.lifetime = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.22, 0.02, 0.22)
	p.direction = Vector3.DOWN
	p.spread = 3.0
	p.initial_velocity_min = 2.4
	p.initial_velocity_max = 2.9
	p.gravity = Vector3(0, -4, 0)
	p.position = at
	p.emitting = false
	add_child(p)
	return p


func _steam_tick() -> void:
	var stream := _parts["stream"] as Node3D
	if stream.visible:
		stream.scale = Vector3(1.0 + sin(_t * 37.0) * 0.12, 1.0, 1.0 + cos(_t * 29.0) * 0.12)


# ---------------------------------------------------------------- Ο κήπος

const TREE_AT := Vector3(4.9, 0, 1.0)
const FLOWERS_AT := Vector3(-4.3, 0, 0.2)
const SOIL_AT := Vector3(-4.3, 0, 3.1)

func _garden() -> void:
	var web := is_web_look()
	var g := Color(0.46, 0.7, 0.3) * (GRASS_WEB_TINT if web else 1.0)
	# Rasen auf Höhe des Hausbodens
	Items.box(self, Vector3(16.6, 0.1, 11.6), Vector3(0, -0.05, 0), Color(g, 1.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	solid(self, Vector3(16.6, 0.2, 11.8), Vector3(0, -0.1, 0))
	# Steinplatten von der Tür zum Baum
	for i in 6:
		var stone := Items.mesh(self, Mesh3.blob(Vector3(0.37 - 0.03 * (i % 2), 0.05, 0.28 + 0.03 * (i % 3)), 2.8, 8, 20),
			Vector3(2.0 + sin(i * 1.3) * 0.25 + i * 0.22, -0.005, -4.7 + i * 0.85), Color(0.72, 0.68, 0.62) * (0.8 if web else 1.0))
		stone.rotation.y = i * 0.7
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Zaun: je Feld ein Pfosten mit zwei Latten; am Ende jeder Reihe steht der Pfosten der nächsten
	var rails: Array = []
	var posts: Array = [[Vector3(8.15, 0, 5.75), 0.0, 1.16]]
	for i in 12:
		rails.append([Vector3(-8.15 + (i + 0.5) * 16.3 / 12.0, 0, 5.75), PI / 2.0, 1.42])
	for side in [-1.0, 1.0]:
		for i in 8:
			rails.append([Vector3(side * 8.15, 0, -5.65 + (i + 0.5) * 11.4 / 8.0), 0.0, 1.49])
		posts.append([Vector3(side * 8.15, 0, -5.65), 0.0, 1.16])
	if _bb_many("farm/fence_straight", rails):
		_bb_many("farm/fence_post", posts)
	else:
		for f in [[4, "x", 5.75], [3, "z", -8.15], [3, "z", 8.15]]:
			var n: int = f[0]
			var span := (16.3 if f[1] == "x" else 11.4) / n
			for i in n:
				var c := (i - (n - 1) / 2.0) * span
				var h := _deco(HO + "fence.glb", Vector3(c, 0, f[2]) if f[1] == "x" else Vector3(f[2], 0, c), 0.0 if f[1] == "x" else PI / 2.0, span)
				h.scale = Vector3(1.0, 0.62, 0.62)
	# low: so hoch sieht der Zaun aus, darüber fliegt ein Ball hinweg (ball.gd)
	solid(self, Vector3(16.6, 3, 0.3), Vector3(0, 1.5, 5.75)).set_meta("low", 1.1)
	for side in [-1.0, 1.0]:
		solid(self, Vector3(0.3, 3, 11.8), Vector3(side * 8.15, 1.5, 0)).set_meta("low", 1.1)
	# rechts neben dem Haus: Hecke
	solid(self, Vector3(4.2, 3, 0.4), Vector3(6.2, 1.5, -5.5)).set_meta("low", 1.3)
	var hedge: Array = []
	for i in 5:
		hedge.append([Vector3(4.75 + i * 0.78, -0.12, -5.4 + 0.08 * (i % 2)), i * 1.3, 1.35 + 0.15 * (i % 2)])
	_many(_bush(), hedge, PLANTS_WEB_TINT if web else 1.0)
	# Tisch unter dem Fenster mit Samen und Hundefutter
	_surfaces(_model(R + "table_round_B.gltf", Vector3(-2.0, 0, -4.35), 0.0, Vector3(0.5, 0.75, 0.5)))
	_block(Vector3(1.3, 0.75, 1.3), Vector3(-2.0, 0.37, -4.35))
	source("sporoi", Vector3(-2.3, 0.75, -4.15))
	source("trofi", Vector3(-1.75, 0.75, -4.1))
	# Wasserhahn an der Hauswand
	var hose := Vector3(-5.6, 0, -5.2)
	Items.mesh(self, Mesh3.blob(Vector3(0.13, 0.54, 0.12), 6.0), hose + Vector3(0, 0.52, 0.06), Color(0.4, 0.37, 0.36))
	var spout := MeshInstance3D.new()
	spout.mesh = Items.part_at(Items.parts(R + "kitchencounter_sink_backsplash.gltf"), Vector3(0, 1.4, -0.38))["mesh"]
	spout.scale = Vector3.ONE * 0.62
	spout.position = hose + Vector3(0, 0.42, 0.33)
	spout.material_override = Items.mat(Color(0.5, 0.55, 0.62))
	Items.gloss(spout, 0.3)
	add_child(spout)
	Items.disc(self, 0.42, 0.04, hose + Vector3(0, 0.02, 0.25), Color(0.42, 0.44, 0.48))
	# Handrad vorn am Pfosten: dreht sich, wenn Wasser kommt (missions/garden_can.gd)
	var wheel := Node3D.new()
	wheel.position = hose + Vector3(0, 0.9, 0.225)
	add_child(wheel)
	var ring: Array = []
	for i in 25:
		ring.append(Vector3(cos(TAU * i / 24.0), sin(TAU * i / 24.0), 0) * 0.068)
	var red := Color(0.86, 0.22, 0.17)
	Items.mesh(wheel, Mesh3.tube(ring, 0.014, 8, [], 1.0, false), Vector3.ZERO, red)
	for i in 3:
		Items.mesh(wheel, Mesh3.blob(Vector3(0.066, 0.009, 0.009), 3.0, 6, 10), Vector3.ZERO, red).rotation.z = PI * i / 3.0
	Items.mesh(wheel, Mesh3.blob(Vector3(0.02, 0.02, 0.05), 3.0, 6, 12), Vector3(0, 0, -0.025), Color(0.5, 0.55, 0.62))
	_parts["hose_wheel"] = wheel
	_block(Vector3(0.6, 1.2, 0.5), hose + Vector3(0, 0.6, 0.0))
	thing("hose", Vector3(0.5, 1.4, 0.6), hose + Vector3(0, 0.75, 0.1))
	spots["hose"] = hose + Vector3(0, 1.15, 0.3)
	source("potistiri", hose + Vector3(0.9, 0, 0.35), 0.6)
	# Beete
	for b in [[FLOWERS_AT, "flowers"], [SOIL_AT, "soil"]]:
		var at: Vector3 = b[0]
		# runde Balken als Rand, darin die gepflügte Erde
		var frame := Color(0.4, 0.23, 0.13)
		for t in [-1.0, 1.0]:
			Items.mesh(self, Mesh3.blob(Vector3(1.29, 0.12, 0.07), 6.0, 8, 16), at + Vector3(0, 0.1, t * 0.62), frame)
			Items.mesh(self, Mesh3.blob(Vector3(0.07, 0.115, 0.62), 6.0, 8, 16), at + Vector3(t * 1.22, 0.1, 0), frame)
		var tilled := Items.pick("farm/soil_tilled", "")
		if tilled != "":
			var mats := {}
			for t in [-1.0, 1.0]:
				var tile := _deco(tilled, at + Vector3(t * 0.59, 0.06, 0), PI / 2.0 + PI / 2.0 * t, 1.2)
				_share_mats(tile, mats)
				for m in tile.find_children("*", "MeshInstance3D", true, false):
					(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_parts[str(b[1]) + "_earth"] = mats.values()[0]
		else:
			var earth := MeshInstance3D.new()
			earth.mesh = Mesh3.blob(Vector3(1.18, 0.16, 0.6), 6.0, 10, 24)
			earth.material_override = Items.mat(SOIL)
			earth.position = at + Vector3(0, 0.03, 0)
			add_child(earth)
			_parts[str(b[1]) + "_earth"] = earth.material_override
		# das leere Beet nur so hoch wie sein Rand: Der Ball rollt darüber
		var up := 0.5 if b[1] == "flowers" else 0.22
		_block(Vector3(2.4, up, 1.25), at + Vector3(0, up * 0.5, 0))
		thing(b[1], Vector3(2.4, 0.6 if b[1] == "flowers" else 0.3, 1.25), at + Vector3(0, 0.3 if b[1] == "flowers" else 0.15, 0))
		spots[b[1]] = at + Vector3(0, 0.45, 0)
	_parts["flowers"] = FlowerBed.new()
	add_child(_parts["flowers"])
	(_parts["flowers"] as FlowerBed).setup(_plants(FLOWERS_AT, web, 3, {}), Color(1, 1, 1) * (0.9 if web else 1.0))
	_parts["grown"] = _plants(SOIL_AT, web, 9, {})
	# Keimlinge: kommen nach dem Gießen als Erstes aus der Erde und bleiben als Blätter am Fuß der Blumen
	var sprouts: Array = []
	if Items.pick("farm/wheat_1_sprout", "") != "":
		for f in _parts["grown"]:
			sprouts.append(_bb("farm/wheat_1_sprout", (f as Node3D).position - Vector3(0, 0.09, 0), (f as Node3D).rotation.y, 0.27, false))
	_parts["sprouts"] = sprouts
	var seeds: Array = []
	for i in 10:
		var s := Items.mesh(self, Mesh3.blob(Vector3(0.05, 0.03, 0.05)), SOIL_AT + Vector3(-0.9 + (i % 5) * 0.45, 0.19, -0.22 + (i / 5) * 0.44), Color(0.9, 0.76, 0.5))
		seeds.append(s)
	_parts["seeds"] = seeds
	# Der Apfelbaum: jeder Apfel ist ein eigenes Teil. 3, 4 und 5 werden gepflückt (die vorderen, zum Haus hin)
	var apples: Array = []
	var tree_model := Items.pick("farm/tree_apple_parts", "")
	if tree_model != "":
		var tree := _deco(tree_model, TREE_AT + Vector3(0, -0.03, 0), 0.0, 3.7)
		for m in tree.find_children("Apple*", "MeshInstance3D", true, false):
			(m as Node3D).scale *= 0.85
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			apples.append(m)
		var front := Vector3(-1.0, 0, -0.8).normalized()
		apples.sort_custom(func(a, b): return _to_world(a).origin.dot(front) > _to_world(b).origin.dot(front))
		# die drei vordersten an die Plätze 3, 4, 5
		for i in 3:
			apples.insert(3 + i, apples.pop_front() if i == 0 else apples.pop_at(0))
	else:
		_deco(N + "CommonTree_1.gltf", TREE_AT + Vector3(0, -0.05, 0), 0.7, 4.6)
		for i in 9:
			var a := TAU * i / 9.0 + 0.3
			var h := Node3D.new()
			h.position = TREE_AT + Vector3(cos(a) * (0.75 + 0.1 * (i % 3)), 2.3 + 0.22 * (i % 3), sin(a) * (0.75 + 0.1 * (i % 3)))
			add_child(h)
			Items.fit(h, K + "apple.glb", 0.17)
			apples.append(h)
	# auch der Stamm zählt als Baum (wer nah daran steht, ist schon unter den Ästen)
	var trunk := solid(self, Vector3(0.5, 3, 0.5), TREE_AT + Vector3(0, 1.5, 0), "use")
	trunk.set_meta("id", "tree")
	trunk.set_meta("room", key)
	trunk.set_meta("label", Rooms.THINGS["tree"]["gr"])
	# die ganze Krone, über Augenhöhe: So trifft man auch die äußeren Äpfel
	thing("tree", Vector3(2.9, 1.7, 2.9), TREE_AT + Vector3(0, 2.48, 0))
	_parts["apples"] = apples
	spots["tree"] = TREE_AT + Vector3(0, 1.8, 0)
	source("kalathi", TREE_AT + Vector3(-1.5, 0, 0.9), 0.4)
	source("bala", Vector3(2.7, 0, 2.7))
	# Der Hund
	var dog_at := Vector3(5.5, 0, -2.9)
	var dog := _deco(HO + "skylos.glb", dog_at, -PI / 2.0 + 0.25, 1.15)
	_parts["dog"] = dog
	for a in dog.find_children("*", "AnimationPlayer", true, false):
		_dog = a
		for n in ["Idle", "Eating"]:
			_dog.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_dog.play("Idle")
	_block(Vector3(0.9, 0.8, 0.45), dog_at + Vector3(0, 0.4, 0))
	thing("dog", Vector3(1.0, 0.85, 0.5), dog_at + Vector3(0.05, 0.42, 0))
	spots["dog"] = dog_at + Vector3(0, 0.95, 0)
	# genau vor der Schnauze, wenn er den Kopf senkt
	var bowl_at := dog_at + Vector3(-0.969, 0, 0.247) * 0.65
	Items.tint(_deco(Items.pick("food/bowl", R + "bowl.gltf"), bowl_at, 0.0, 0.42), Color(0.95, 0.45, 0.4), true)
	var bone := _deco(KK + "bone_A.gltf", bowl_at + Vector3(0.1, 0, 0.5), 0.5, 0.26)
	bone.position.y = 0.0
	thing("dogbowl", Vector3(0.5, 0.22, 0.5), bowl_at + Vector3(0, 0.11, 0))
	spots["dogbowl"] = bowl_at + Vector3(0, 0.2, 0)
	var food := Node3D.new()
	food.position = bowl_at + Vector3(0, 0.085, 0)
	add_child(food)
	Items.mesh(food, Mesh3.blob(Vector3(0.165, 0.055, 0.165)), Vector3.ZERO, Color(0.5, 0.3, 0.17))
	Items.specks(food, 26, 0.13, 0.045, Color(0.66, 0.4, 0.2), Vector3(0.034, 0.022, 0.034), 5, 0.02)
	_parts["food"] = food
	_garden_deco(web)


## Rundherum: Büsche am Zaun, Gras, Schuppen, Liege mit Schirm.
func _garden_deco(web: bool) -> void:
	var leaf := PLANTS_WEB_TINT if web else 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bushes: Array = []
	var low: Array = []
	for i in 12:
		var at := Vector3(-7.5 + i * 1.25, -0.06, 5.2 + rng.randf_range(-0.15, 0.1))
		if i % 3 == 0:
			bushes.append([at, rng.randf() * TAU, rng.randf_range(0.8, 1.15)])
		else:
			low.append([at + Vector3(0, 0.05, 0), rng.randf() * TAU, rng.randf_range(0.5, 0.75)])
	for at in [Vector3(-7.6, -0.06, 1.2), Vector3(7.55, -0.06, -1.4), Vector3(7.6, -0.06, 1.5), Vector3(-7.5, -0.06, 4.0)]:
		bushes.append([at, rng.randf() * TAU, rng.randf_range(0.9, 1.2)])
	_many(_bush(), bushes, leaf)
	if not _bb_many("nature/plant_leafy_a", low.filter(func(t): return low.find(t) % 2 == 0), leaf):
		_many(N + "Fern_1.gltf", low, leaf)
	else:
		_bb_many("nature/fern_a", low.filter(func(t): return low.find(t) % 2 == 1), leaf)
	# Grasbüschel und Gänseblümchen: am Zaun und an den Beeten, nicht auf dem Weg
	var tufts: Array = []
	var daisies: Array = []
	while tufts.size() < 46:
		var at := Vector3(rng.randf_range(-7.8, 7.8), 0, rng.randf_range(-5.0, 5.4))
		var edge := absf(at.x) > 6.3 or at.z > 4.3
		var bed := (absf(at.x - SOIL_AT.x) < 1.35 and (absf(at.z - SOIL_AT.z) < 0.75 or absf(at.z - FLOWERS_AT.z) < 0.75))
		var path := absf(at.x - 2.6) < 1.1 and at.z < 0.6
		if bed or path or (not edge and rng.randf() < 0.8):
			continue
		tufts.append([at, rng.randf() * TAU, rng.randf_range(0.2, 0.34)])
		if tufts.size() % 4 == 0:
			daisies.append([at + Vector3(0.2, 0, 0.12), rng.randf() * TAU, rng.randf_range(0.18, 0.24)])
	if _bb_many("nature/grass_tuft_a", tufts, leaf, false):
		_bb_many("nature/flower_daisy_a", daisies, 0.9 if web else 1.0, false)
		_bb_many("nature/rock_boulder_a", [[Vector3(7.5, -0.04, 5.0), 0.4, 0.8], [Vector3(-7.4, -0.04, -4.6), 1.9, 0.7]])
		_bb_many("nature/rock_medium_a", [[Vector3(6.95, -0.03, 5.25), 1.2, 0.42], [Vector3(-6.8, -0.03, -4.9), 0.2, 0.4], [Vector3(-3.0, -0.03, 4.6), 2.2, 0.4]])
	else:
		_many(N + "Grass_Common_Tall.gltf", tufts, leaf, false)
	# Schuppen links, daran Schaufel und Eimer
	var shed := Vector3(-6.75, 0, -2.2)
	if _bb("farm/shed_l_1", shed, 0.0, 2.7, false):
		_block(Vector3(2.4, 2.3, 2.3), shed + Vector3(0, 1.15, 0))
	# Liege unter dem Sonnenschirm in der Ecke
	var rest := Vector3(6.55, 0, 3.75)
	if _bb("beach/sun_lounger", rest, 0.5, 1.75):
		_block(Vector3(0.9, 0.5, 1.6), rest + Vector3(0, 0.25, 0))
		_bb("beach/beach_umbrella", rest + Vector3(0.85, 0, 0.5), 0.0, 2.3, false)
		_block(Vector3(0.15, 2.0, 0.15), rest + Vector3(0.85, 1.0, 0.5))
	_deco(KK + "post_lantern.gltf", Vector3(0.75, 0, -4.9), PI / 2.0, 2.0)
	_block(Vector3(0.2, 2.0, 0.2), Vector3(0.75, 1.0, -4.9))


## Busch: BloxBits, sonst KayKit
func _bush() -> String:
	return Items.pick("rpg/bush", KK + "Bush_1_E_Color1.gltf")


## Eine Reihe Blumen im Beet (abwechselnd Tulpen und Margeriten); wachsen über scale, welken: flower_bed.gd.
## mats sammelt die gemeinsamen Materialien (zum Umfärben beim Welken).
func _plants(at: Vector3, web: bool, rseed: int, mats: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = rseed
	var out: Array = []
	var new := Items.pick("nature/flower_tulip_red", "") != ""
	for i in 8 if new else 6:
		var h: Node3D
		if new:
			h = _bb("nature/flower_tulip_red" if i % 2 else "nature/flower_daisy_a",
				at + Vector3(-0.92 + i * 0.263, 0.15, 0.24 if i % 2 else -0.2) + Vector3(rng.randf_range(-0.04, 0.04), 0, rng.randf_range(-0.05, 0.05)),
				# die Margeriten schauen abwechselnd nach vorn und nach hinten: von jeder Seite sieht man offene Blüten
				rng.randf_range(-0.5, 0.5) + (PI if i % 4 == 0 else 0.0), 0.52 if i % 2 else 0.44, false)
		else:
			h = _deco(N + ("Flower_3_Group" if i % 2 else "Flower_4_Group") + ".gltf",
				at + Vector3(-0.9 + i * 0.36, 0.14, rng.randf_range(-0.2, 0.2)), rng.randf() * TAU, rng.randf_range(0.6, 0.75))
		_share_mats(h, mats)
		out.append(h)
	for m in mats.values():
		(m as BaseMaterial3D).albedo_color = Color(1, 1, 1) * (0.9 if web else 1.0)
	return out


## Eigene, aber gemeinsame Kopien der Materialien unter node (mats: Vorlage -> Kopie).
func _share_mats(node: Node, mats: Dictionary) -> void:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src != null and not mats.has(src):
				mats[src] = src.duplicate()
			mi.set_surface_override_material(i, mats.get(src))


# ---------------------------------------------------------------- Zustände zeigen

## Zeigt einen Zustand (tv, window, light …). instant: ohne Bewegung (beim Aufbau und beim Beitritt).
func show_state(what: String, v: int, instant := false) -> void:
	var before := int(shown.get(what, -1))
	shown[what] = v
	var sec := 0.0 if instant else 0.45
	match key + "/" + what:
		"living/tv", "living/console":
			# das Bild selbst stellt tv.gd
			var tv := int(shown.get("tv", 0))
			for i in 3:
				(_parts["movie_names"][i] as Label3D).visible = tv == 1
				(things["movie%d" % (i + 1)] as StaticBody3D).collision_layer = L_DOOR if tv == 1 else 0
			var led := _parts["led"] as StandardMaterial3D
			var on := int(shown.get("console", 0)) == 1
			led.albedo_color = Color(0.3, 1.0, 0.45) if on else Color(0.3, 0.33, 0.36)
			led.emission_enabled = on
			led.emission = Color(0.2, 1.0, 0.4)
			_show_game(on, tv, instant)
		"living/light", "bedroom/lamp":
			_lights(v == 1, sec)
			if _parts.has("rocker"):
				# die Wippe kippt; im Dunkeln glimmt sie, damit man sie findet
				var rocker := _parts["rocker"] as MeshInstance3D
				var glim := rocker.material_override as StandardMaterial3D
				glim.emission_enabled = true
				glim.emission = Color(1.0, 0.72, 0.25)
				glim.emission_energy_multiplier = 0.0 if v == 1 else 0.75
				var tip := -0.24 if v == 1 else 0.24
				if instant:
					rocker.rotation.x = tip
				else:
					_ease("rocker", rocker, "rotation:x", tip, 0.09)
		"living/radio":
			radio.switch(v == 1, instant)
		"living/cushion":
			(_parts["cushion"] as Node3D).visible = v == 1
		"bedroom/wardrobe":
			(_parts["ward_body"] as StaticBody3D).collision_layer = L_DOOR if v == 0 else 0
			for flap in _parts["flaps"]:
				(flap as StaticBody3D).collision_layer = L_DOOR if v == 1 else 0
			var n := 0
			for leaf in _parts["leaves"]:
				var a: float = (-1.9 if str(leaf.name).contains("Left") else 1.9) * v
				if instant:
					(leaf as Node3D).rotation.y = a
				else:
					_ease("leaf%d" % n, leaf, "rotation:y", a, 0.5)
				n += 1
		"bedroom/bed":
			for m in _parts["cover"]:
				(m as Node3D).visible = v & 1 != 0
			for m in _parts["pillows"]:
				(m as Node3D).visible = v & 2 != 0
		"bedroom/alarm":
			(_parts["clock"] as AlarmClock).show_hour(v, instant)
		"bathroom/tap":
			(_parts["stream"] as Node3D).visible = v == 1
		"bathroom/shower":
			(_parts["steam"] as CPUParticles3D).emitting = v == 1
			(_parts["rain"] as CPUParticles3D).emitting = v == 1
		"bathroom/curtain":
			(_parts["curtain"] as Node3D).visible = v == 1
		"garden/flowers":
			(_parts["flowers"] as FlowerBed).show_all(v == 1, instant)
			_soil_look("flowers_earth", v == 1, sec)
		"garden/soil":
			for s in _parts["seeds"]:
				(s as Node3D).visible = v == 1
			# nach dem Gießen: erst die Keimlinge, dann wachsen daraus die Blumen
			var grow := v == 2 and before != 2 and not instant
			var n := 0
			for f in _parts["grown"]:
				_pop_up("gr%d" % n, f, v == 2, grow, 0.75 + n * 0.16, 1.1)
				n += 1
			n = 0
			for f in _parts["sprouts"]:
				_pop_up("sp%d" % n, f, v == 2, grow, 0.1 + n * 0.07, 0.5)
				n += 1
			_soil_look("soil_earth", v == 2, sec)
		"garden/apples":
			for i in (_parts["apples"] as Array).size():
				# die vordersten drei werden gepflückt
				(_parts["apples"][i] as Node3D).visible = not i in [3, 4, 5].slice(0, v)
		"garden/dogbowl":
			(_parts["food"] as Node3D).visible = v == 1
			if _dog != null:
				_dog.play("Eating" if v == 1 else "Idle", 0.3)


## Konsole an oder aus: Leuchtstreifen vorn am Gerät, und das Spiel erscheint auf dem Fernseher (außer es läuft ein Film).
func _show_game(on: bool, tv: int, instant: bool) -> void:
	var strip := _parts["strip"] as StandardMaterial3D
	strip.emission_enabled = true
	strip.emission = Color(0.25, 0.75, 1.0)
	var pic := _parts["game"] as Node3D
	var was := pic.scale.x > 0.5
	var see := on and tv == 0
	if instant:
		strip.emission_energy_multiplier = 1.6 if on else 0.0
	else:
		_ease("strip", strip, "emission_energy_multiplier", 1.6 if on else 0.0, 0.7)
	if see == was and not instant:
		return
	pic.scale = Vector3.ONE * (1.0 if see else 0.01)
	pic.position.z = (spots["tv"] as Vector3).z + (0.002 if see else -0.02)
	if instant or not see:
		if _tw.has("boot"):
			(_tw["boot"] as Tween).kill()
		game.set_shader_parameter("boot", 1.0 if see else 0.0)
	else:
		game.set_shader_parameter("boot", 0.0)
		_ease("boot", game, "shader_parameter/boot", 1.0, 1.5)
		k.sfx.play("emote", to_global(pic.position))


## Pflanze da oder nicht; grow: nach delay Sekunden aus der Erde wachsen (mit leichtem Überschwingen).
func _pop_up(name: String, node: Node3D, on: bool, grow: bool, delay: float, seconds: float) -> void:
	if _tw.has(name) and (_tw[name] as Tween).is_valid():
		(_tw[name] as Tween).kill()
	node.visible = on
	node.scale = Vector3.ONE * (0.01 if grow or not on else 1.0)
	if grow:
		var tw := create_tween()
		tw.tween_property(node, "scale", Vector3.ONE, seconds).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tw[name] = tw


## Erde im Beet: gegossen dunkel, sonst trocken und heller.
func _soil_look(part: String, wet: bool, sec: float) -> void:
	var m := _parts[part] as BaseMaterial3D
	var c := (Color(0.5, 0.48, 0.5) if wet else Color(0.86, 0.88, 0.92)) if m.albedo_texture != null else (SOIL.darkened(0.35) if wet else SOIL)
	if sec <= 0.0:
		m.albedo_color = c
	else:
		_ease(part, m, "albedo_color", c, 0.9)


## Raumlicht an/aus (die Helligkeit draußen und das Umgebungslicht regelt house.gd). Beim Einschalten wird zuerst der Schirm
## warm, dann breitet sich das Licht von der Lampe her aus.
func _lights(on: bool, sec: float) -> void:
	var list: Array = [_lamp]
	list.append_array(_fills)
	for i in list.size():
		var l := list[i] as OmniLight3D
		_glide("l%d" % i, l, "light_energy", float(l.get_meta("energy")) if on else 0.0, sec * (1.0 if on else 0.6))
	if on and sec > 0.0:
		_lamp.omni_range = 3.0
	_glide("lr", _lamp, "omni_range", 7.5, sec * 1.4)
	for part in ["shade", "shade2"]:
		for i in (_parts.get(part, []) as Array).size():
			var m := _parts[part][i] as BaseMaterial3D
			_glide(part + str(i), m, "emission_energy_multiplier", float(m.get_meta("energy")) if on else 0.0, sec * (0.4 if on else 0.6))
	if _parts.has("ceiling"):
		_glide("ceiling", _parts["ceiling"], "emission_energy_multiplier", 0.42 if on else 0.0, sec * (1.2 if on else 0.6))

	if _parts.has("moon"):
		var moon: Array = _parts["moon"]
		for pane in moon[2]:
			(pane as Node3D).visible = not on or sec > 0.0
		_glide("moon", moon[0], "light_energy", 0.0 if on else 1.1, sec * (0.6 if on else 1.5))
		_glide("moon2", moon[1], "albedo_color:a", 0.0 if on else 0.3, sec * (0.6 if on else 1.5))
		if on and sec > 0.0:
			(_tw["moon2"] as Tween).tween_callback(func():
				for pane in moon[2]:
					(pane as Node3D).visible = false)


## Wie _ease, aber mit sec = 0 sofort.
func _glide(name: String, node: Object, prop: String, value: float, sec: float) -> void:
	if sec > 0.0:
		_ease(name, node, prop, value, sec)
	else:
		if _tw.has(name) and (_tw[name] as Tween).is_valid():
			(_tw[name] as Tween).kill()
		node.set_indexed(prop, value)


## Bild auf dem Puzzle-Tisch.
func set_puzzle_picture(tex: Texture2D) -> void:
	if _parts.has("puzzle_pic"):
		var m := (_parts["puzzle_pic"] as MeshInstance3D).material_override as StandardMaterial3D
		m.albedo_texture = tex

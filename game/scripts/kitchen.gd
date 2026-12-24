extends Node3D
## Glossonauts. In der Küche bereitet man gemeinsam griechische Rezepte zu, in den anderen Räumen des Hauses
## (house.gd, room.gd, rooms.gd) hilft man Figuren, die auf Griechisch sagen, was sie brauchen.
## Alles, was man tut, erscheint als griechischer Satz („Ανοίγω το ψυγείο“, „Κόβω την ντομάτα.“).
##
## Mehrspieler: Der Host (Lehrkraft, oder man selbst beim Alleinspielen) entscheidet alles.
## Mitspielende schicken nur Wünsche (request) und bekommen den Zustand zurück (_snapshot).
##
## Bedienung:
##   Linksklick  – Türen/Schubladen/Wasserhahn/Herdschalter, Zutat nehmen, waschen (Spüle), schneiden (Brett),
##                 in Pfanne/Blech oder Schüssel/Teller geben, Pfanne aufs Kochfeld, Blech in den Ofen;
##                 auf eine Figur: ihr das Gehaltene geben, ihr etwas aus der Hand nehmen oder Hallo sagen
##   Rechtsklick – gehaltene Zutat ablegen (auf eine Figur: geben)
##   1–6 / Tab Rezept wählen (nur Host), M Wettkampf an/aus (nur Host), E Emotes, F winken, C eigene Figur,
##   R von vorn (nur Host), H Suchspiel an/aus (nur Host), WASD / Maus, Esc
## Ohne Maus: ← → drehen, ↑ ↓ gehen, Leertaste = Linksklick auf das nächste Ding, X = das Ding daneben, Enter = ablegen

const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const Dish := preload("res://scripts/dish.gd")
const World := preload("res://scripts/world.gd")
const Ball := preload("res://scripts/ball.gd")
const PlayerScript := preload("res://scripts/player.gd")
const Net := preload("res://scripts/net.gd")
const Hud := preload("res://scripts/hud.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")
const People := preload("res://scripts/people.gd")
const UIIcons := preload("res://scripts/ui_theme.gd")
const Wardrobe := preload("res://scripts/wardrobe.gd")
const Sfx := preload("res://scripts/sfx.gd")
const House := preload("res://scripts/house.gd")
const Rooms := preload("res://scripts/rooms.gd")
const Books := preload("res://scripts/books.gd")
const MenuView := preload("res://scripts/menu_view.gd")
const KeyAim := preload("res://scripts/key_aim.gd")
const Holding := preload("res://scripts/holding.gd")
const PutFx := preload("res://scripts/kitchen_fx/hineingeben.gd")
const Geben := preload("res://scripts/kitchen_fx/geben.gd")
const DoorsFx := preload("res://scripts/kitchen_fx/tueren.gd")
const AimWord := preload("res://scripts/kitchen_fx/wort.gd")
const Ofen := preload("res://scripts/kitchen_fx/ofen.gd")
const Herd := preload("res://scripts/kitchen_fx/herd.gd")
const Giessen := preload("res://scripts/kitchen_fx/giessen.gd")
const Umruehren := preload("res://scripts/kitchen_fx/umruehren.gd")
const Chopping := preload("res://scripts/kitchen_fx/schneiden.gd")
const Feier := preload("res://scripts/kitchen_fx/feier.gd")
const Sprinkle := preload("res://scripts/kitchen_fx/streuen.gd")
const Anrichten := preload("res://scripts/kitchen_fx/anrichten.gd")
const WashFx := preload("res://scripts/kitchen_fx/waschen.gd")

## Stand des Spiels: Lehrkraft und Klasse müssen denselben haben (sonst gäbe es verschiedene Türen und Räume)
const VERSION := 4

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const SYNC_INTERVAL := 0.1
const MAX_ITEMS := 40
const EMOTES := People.EMOTES
## So lange kann einem niemand wegnehmen, was man gerade bekommen hat (ms)
const STEAL_GUARD_MS := 1500
## So nah muss man an einer anderen Figur stehen, um ihr etwas zu geben oder zu nehmen (m)
const PLAYER_REACH := 2.6
## Werfen: Anfangstempo, und was beim Aufprall zerbricht (ab welchem Tempo; an der Wand schon früher)
const THROW_SPEED := 4.0
const THROW_LIFT := 1.2
const BREAKABLE := ["piato", "bol"]
const BREAK_SPEED := 5.2
const BREAK_SPEED_WALL := 3.5
## Kollisionsebene der anderen Figuren (nur zum Anklicken)
const PEER_LAYER := 32
## Tauziehen um ein Ding: So viel bringt ein Zug, so lange dauert es höchstens (s)
const PULL := 0.13
const TUG_SECONDS := 5.0
const TUG_REACH := 3.4

var world: Node3D
var player
## Dinge in den Händen (holding.gd): wo sie sind und wo die Hände sitzen
var holding
## Zwischen den Spielern (kitchen_fx/geben.gd): geben, Tauziehen, Emotes, wie die anderen Figuren gehen und schauen
var geben
## Backofen: Klappe, Licht, Backen, Küchenuhr (kitchen_fx/ofen.gd)
var ofen
## Umrühren mit dem Löffel (kitchen_fx/umruehren.gd)
var mixing := Umruehren.new()
## Messer, Stücke und Hände beim Schneiden (kitchen_fx/schneiden.gd)
var chopping: Chopping
## Anrichten: Pfanne/Blech über dem Geschirr kippen (kitchen_fx/anrichten.gd)
var serving := Anrichten.new()
## Kochen auf dem Herd (kitchen_fx/herd.gd)
var herd
var sfx: Node
## Waschen: Bewegung, Wasser über dem Ding, nasser Glanz
var wash_fx: Node3D
var wardrobe: CanvasLayer
var net: Node
var hud: CanvasLayer
var touch: CanvasLayer
## Vorräte und Gericht der Küche (unsichtbar, wenn man in einem anderen Raum ist)
var pantry: Node3D
var house: Node3D
var books: CanvasLayer
## Feier bei fertigem Rezept und Auftrag (kitchen_fx/feier.gd)
var feier: Node3D
var key_aim := KeyAim.new()
var _key_hit := {}
## Tauziehen: {} oder {"uid", "taker", "holder", "v" (−1 = bleibt, 1 = weg), "t", "last": {wer: ms},
## "n": [Züge des Ziehenden, des Haltenden]}
var tug := {}
## Fortschritt nicht speichern (Tests ohne Bildschirm)
var no_save := DisplayServer.get_name() == "headless" or OS.has_feature("webdev")
var _house_dirty := false
var _card := ""
var _house_steps := {}
var bowl_contents: Node3D
## Festes fällt Stück für Stück ins Gefäß (kitchen_fx/hineingeben.gd)
var put_fx: PutFx
## Türen, Schubladen, Kühlschrank (kitchen_fx/tueren.gd) und das Wort zum Angeschauten (kitchen_fx/wort.gd)
var doors_fx: Node
var aim_word: CanvasLayer
var held_label: Label3D

## uid -> {"node": RigidBody3D, "id": String, "cut": bool, "holder": int, "busy": bool, "visual": Node3D}
var items := {}
var next_uid := 1
## id -> StaticBody3D der Quelle (dorthin kommen Flaschen und Streuer nach dem Benutzen zurück)
var sources := {}
## Die Teller im Abtropfgestell: 0 = steht da, uid = gerade draußen, -1 = zerbrochen (bis „von vorn“)
var rack: Array[int] = [0, 0, 0, 0]
## Zutat im Gericht auf dem Tisch -> wer sie hineingelegt hat (Spieler-Nummer); danach sieht das Gericht aus
var done := {}
## Erledigte Schritte des Rezepts: Schlüssel (Ing.step_keys, z. B. "0:patata" oder "5") -> wer es getan hat
var steps := {}
## Wie lange Braten (μάτι) und Backen (φούρνος) dauern, in Sekunden
var cook_seconds := {"hob": 6.0, "oven": 8.0}
## Wer Herd bzw. Ofen zuletzt angeschaltet hat (dem zählt das Garen)
var _switch_by := {}
## id -> sichtbarer Vorrat einer Quelle (Pfanne und Blech gibt es nur einmal: sind sie draußen, ist das Fach leer)
var source_looks := {}
## id -> großzügige Klickfläche um Pfanne bzw. Blech im Schrank
var source_grabs := {}
var _steps_count := 0
## Wettkampf: Wer legt die meisten Zutaten hinein? (stellt der Host ein)
var competitive := false
## Aussehen und Name (People) aller Spieler: id -> look
var looks := {}
var my_look := {}
var recipe_i := 0
var my_id := 1
var online_role := ""        # "", "host", "client"
var room_code := ""
## Mitspielende (ohne mich): id -> {"pos", "yaw", "scout", "reach", "reach_time"}
var peers := {}
var _sync_time := 0.0
## Das angeschaute Ding, sofern es ein Wort hat (auch tv.gd fragt danach)
var _hover_obj: Object = null
## „Von vorn“ muss man zweimal drücken (ms des ersten Drückens)
var _reset_asked := -100000
## Wie viele Zutaten zuletzt im Gericht waren (für Klang und Hüpfer, wenn eine dazukommt)
var _done_count := 0
var _ping_time := 0.0
## Host: wer mit einer anderen Ausgabe des Spiels angeklopft hat (gehört nicht zur Klasse)
var _refused := {}
## Zählt mit, wie oft das Gericht neu begonnen hat: was da noch in der Luft ist, gehört nicht mehr dazu
var _round := 0
## Schüler: noch kein Stand angekommen. Der erste gilt sofort, ohne dass alle Türen aufschwingen
var _fresh := true
var _last_sent := ""
var _singles: Array = []
var _source_count := 0
var _source_out := {}         # Quelle -> ihr Ding ist gerade draußen (ihr Platz ist leer)


func _ready() -> void:
	sfx = Sfx.new()
	add_child(sfx)
	world = World.new()
	add_child(world)
	# Licht, Himmel und Wiese gehören allen Räumen
	for n in world.common:
		world.remove_child(n)
		add_child(n)
	pantry = Node3D.new()
	add_child(pantry)
	world.door_moved.connect(_on_door_moved)
	world.tap.sfx = sfx
	wash_fx = WashFx.new()
	add_child(wash_fx)
	wash_fx.setup(self)
	_build_sources()
	ofen = Ofen.new()
	ofen.k = self
	pantry.add_child(ofen)
	bowl_contents = Node3D.new()
	bowl_contents.position = World.BOWL_POS
	pantry.add_child(bowl_contents)
	put_fx = PutFx.new()
	put_fx.k = self
	add_child(put_fx)
	aim_word = AimWord.new()
	aim_word.k = self
	add_child(aim_word)
	held_label = World.label(self, "", Vector3.ZERO, 0.0009)
	held_label.no_depth_test = true

	player = PlayerScript.new()
	player.position = Vector3(0, 0, 2.2)
	add_child(player)
	holding = Holding.new()
	serving.k = self
	herd = Herd.new(self)
	holding.k = self
	geben = Geben.new()
	geben.k = self
	mixing.k = self
	chopping = Chopping.new()
	chopping.k = self
	add_child(chopping)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	sfx.listener = player.camera
	add_child(MenuView.new(self))
	player.stepped.connect(func(): sfx.play("step", Vector3.INF, 0.14))
	_load_my_look()

	net = Net.new()
	add_child(net)
	net.joined.connect(_on_joined)
	net.peer_left.connect(_on_peer_left)
	net.message.connect(_on_message)
	net.failed.connect(_on_net_failed)

	hud = Hud.new()
	add_child(hud)
	hud.play_solo.connect(_start_playing)
	hud.host_room.connect(host_online)
	hud.join_room.connect(join_online)
	hud.recipe_pick.connect(func(step: int): _next_card(step))
	hud.mode_pick.connect(func(on: bool): request("mode", on))
	hud.emote_pick.connect(func(id: String):
		request("emote", id)
		_recapture())
	hud.open_wardrobe.connect(open_wardrobe)
	wardrobe = Wardrobe.new()
	add_child(wardrobe)
	wardrobe.saved.connect(_on_look_saved)
	wardrobe.closed.connect(_recapture)
	books = Books.new()
	add_child(books)
	books.closed.connect(_recapture)
	books.puzzle.k = self
	books.puzzle.swap.connect(func(a: int, b: int, piece: int): request("puzzle", [a, b, piece]))
	books.puzzle.pick.connect(func(i: int): request("puzzle_pick", i))
	books.puzzle.holding.connect(func(piece: int): if online_role != "": request("puzzle_hold", piece))
	books.sound.connect(func(id: String, gain: float): sfx.play(id, Vector3.INF, 0.08, gain))
	hud.hide_pick.connect(func(): request("hide", house.hide_game.is_empty()))
	touch = TouchControls.new()
	add_child(touch)
	touch.blockers = hud.touch_blockers
	touch.avoid = hud.recipe_card
	player.touch = touch
	touch.interact.connect(_touch_interact)
	touch.put_down.connect(_touch_put_down)
	touch.throw.connect(_throw_now)
	touch.emotes.connect(func(): hud.toggle_emotes())
	touch.restart.connect(_ask_reset)
	touch.set_restart_visible(true)
	touch.mode_changed.connect(_on_touch_mode)
	hud.sound_toggle.connect(func(): hud.set_sound(sfx.toggle()))
	hud.set_sound(sfx.enabled)
	# jeder Knopf auf dem Bildschirm klickt leise
	for layer in [hud, wardrobe, books]:
		for b in layer.find_children("*", "BaseButton", true, false):
			(b as BaseButton).pressed.connect(sfx.play.bind("ui"))
	Giessen.warm(self)
	feier = Feier.new()
	feier.k = self
	add_child(feier)
	house = House.new()
	house.k = self
	add_child(house)
	doors_fx = DoorsFx.new()
	add_child(doors_fx)
	doors_fx.setup(self)
	doors_fx.stock(source_looks)
	_set_recipe(0)
	house_changed("")
	if Net.relay_url() == "":
		hud.menu_status.text = "Το παιχνίδι με την τάξη δεν είναι ακόμα έτοιμο."
	if OS.has_feature("web"):
		var code = JavaScriptBridge.eval("new URLSearchParams(location.search).get('room')||''", true)
		hud.code_edit.text = str(code).to_upper().left(6)


## Wo alles liegt. Aus jeder Quelle kann man beliebig oft nehmen.
func _build_sources() -> void:
	# Kühlschrank: oben Joghurt und Feta, auf dem Glasboden Salami, Käse und Oliven, unten der Teig
	var fz := World.FRIDGE_POS.z + 0.08
	var fx := World.FRIDGE_POS.x
	_add_source("giaourti", Vector3(fx - 0.3, 0.905, fz), 1.35, pantry, 2)
	_add_source("feta", Vector3(fx + 0.3, 0.905, fz), 1.3)
	_add_source("salami", Vector3(fx - 0.38, 0.543, fz), 1.2, pantry, 1, 0.4)
	_add_source("tyri", Vector3(fx + 0.0, 0.543, fz), 1.25)
	_add_source("elies", Vector3(fx + 0.38, 0.543, fz), 1.25)
	_add_source("zymi", Vector3(fx - 0.3, 0.285, fz), 1.4)
	# Kühlschranktür: Milch und Saft unten, Eier und Ketchup im mittleren Fach. Sie hängen an der Tür und fahren mit.
	# Etiketten nach innen (yaw = PI): so sieht man sie an der offenen Tür.
	# Eigene Klickbereiche („nehmen“), sonst träfe der Tipp die Tür dahinter und sie ginge zu.
	var bin: Node3D = world.door_bin
	_add_source("gala", Vector3(1.15, World.DOOR_BIN_LOW, -0.07), 1.0, bin, 1, PI)
	_add_source("chymos", Vector3(0.7, World.DOOR_BIN_LOW, -0.07), 1.0, bin, 1, PI)
	_add_source("avgo", Vector3(1.05, World.DOOR_BIN_MID, -0.07), 1.0, bin, 5)
	_add_source("ketsap", Vector3(0.5, World.DOOR_BIN_MID, -0.07), 1.0, bin, 1, PI)
	# Arbeitsplatte: Brot, Öl, Essig, Salz, Pfeffer. Das Öl ist groß und hat seinen festen Platz ganz vorn
	# neben dem Herd, die kleinen Gewürze stehen dahinter an der Wand.
	_add_source("psomi", Vector3(-1.0, World.COUNTER_Y, -3.35), 1.0, pantry, 1, -0.3)
	_add_source("ladi", World.OIL_POS, 1.0)
	var spices := ["ksidi", "alati", "piperi"]
	for i in spices.size():
		_add_source(spices[i], Vector3(1.62 + i * 0.22, World.COUNTER_Y, -3.7), 1.0)
	# Oberschränke: Teller und Schüssel links, Tomatensoße und Oregano rechts
	_add_source("piato", Vector3(-0.22, 1.6, -3.74), 1.25, pantry, 3)
	# auch aus dem Abtropfgestell kann man Teller nehmen
	var rack_body := World.solid(pantry, Vector3(0.34, 0.34, 0.32), World.RACK_POS + Vector3(0, 0.22, -0.016), "source", 2)
	rack_body.set_meta("id", "piato")
	rack_body.set_meta("rack", true)
	rack_body.set_meta("label", Ing.ITEMS["piato"]["gr"])
	_add_source("bol", Vector3(0.22, 1.6, -3.74), 1.3, pantry, 2)
	_add_source("saltsa", Vector3(1.98, 1.6, -3.74), 1.25)
	_add_source("rigani", Vector3(2.42, 1.6, -3.74), 1.25)
	# Unterschränke: Pfanne (unter dem Brett) und Backblech (neben dem Herd)
	_add_source("tigani", Vector3(0.0, 0.045, -3.5), 1.0)
	_add_source("tapsi", Vector3(2.2, 0.045, -3.5), 1.0)
	for id in ["tigani", "tapsi"]:
		# Sie liegen flach unten im Schrank: zum Anklicken zählt das ganze Fach (nur fürs Zielen, nichts liegt darauf)
		var at: Vector3 = (source_looks[id] as Node3D).position
		var grab := World.solid(pantry, Vector3(0.7, 0.5, 0.7), Vector3(at.x, 0.29, -3.45), "source", World.L_DOOR)
		grab.set_meta("id", id)
		grab.set_meta("label", Ing.ITEMS[id]["gr"])
		source_grabs[id] = grab
	# Schubladen: Besteck
	var tools := ["maxairi", "pirouni", "koutali"]
	for i in tools.size():
		_add_source(tools[i], Vector3(0, -0.085, 0.06), 1.35, world.drawers[i], 3)
	# Kisten: Obst und Gemüse als natürliche Haufen. Bereich in der Kiste (x: vorn −/hinten +, z), Größe in m, Anzahl.
	# Größen untereinander stimmig (Wassermelone groß, Kirschen klein). Vorn nebeneinander das Kleine, hinten das Große.
	var piles := [
		[World.FRUIT_CRATE, [
			["karpouzi", Rect2(0.0, -0.33, 0.33, 0.33), 0.27, 1],
			["banana", Rect2(0.0, 0.0, 0.33, 0.33), 0.19, 4],
			["milo", Rect2(-0.33, -0.33, 0.32, 0.165), 0.085, 6],
			["portokali", Rect2(-0.33, -0.165, 0.32, 0.165), 0.085, 6],
			["fraoula", Rect2(-0.33, 0.0, 0.32, 0.165), 0.045, 14],
			["kerasi", Rect2(-0.33, 0.165, 0.32, 0.165), 0.06, 9]]],
		[World.VEG_CRATE, [
			["angouri", Rect2(0.0, -0.33, 0.33, 0.33), 0.21, 6],
			["patata", Rect2(0.0, 0.0, 0.33, 0.33), 0.085, 9],
			["ntomata", Rect2(-0.33, -0.33, 0.32, 0.165), 0.08, 7],
			["piperia", Rect2(-0.33, -0.165, 0.32, 0.165), 0.095, 5],
			["kremmydi", Rect2(-0.33, 0.0, 0.32, 0.165), 0.08, 6],
			["skordo", Rect2(-0.33, 0.165, 0.32, 0.165), 0.06, 7]]]]
	for c in piles:
		for p in c[1]:
			_add_pile(p[0], c[0], p[1], p[2], p[3])


## Eine Quelle: `copies` gleiche Dinge nebeneinander, ein gemeinsamer Klickbereich.
## Ein Haufen in der Kiste: zufällig (aber bei allen gleich) verteilt, gedreht und leicht gekippt,
## ohne Überschneidungen; was unten keinen Platz mehr hat, liegt obendrauf.
func _add_pile(id: String, crate: Vector3, area: Rect2, size: float, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var holder := Node3D.new()
	holder.position = crate
	pantry.add_child(holder)
	var k := size / float(Ing.ITEMS[id]["size"])
	var placed: Array[Rect2] = []   # belegte Grundflächen
	# lange Sachen (Gurken, Bananen) liegen längs in z, runde brauchen einen Kreis
	var long := id in ["angouri", "banana"]
	var half := Vector2(size * 0.2, size * 0.5) if long else Vector2(size * 0.46, size * 0.46)
	for n in count:
		var visual := Items.visual(id, false)
		visual.scale = Vector3.ONE * k
		var pos := Vector3.INF
		for attempt in 60:
			var x := rng.randf_range(area.position.x + half.x, area.end.x - half.x)
			var z := rng.randf_range(area.position.y + half.y, area.end.y - half.y)
			if count == 1:
				x = area.get_center().x
				z = area.get_center().y
			var foot := Rect2(x - half.x, z - half.y, half.x * 2.0, half.y * 2.0)
			var ok := true
			for q in placed:
				if q.grow(-0.004).intersects(foot):
					ok = false
					break
			if ok:
				pos = Vector3(x, 0.0, z)
				placed.append(foot)
				break
		if pos == Vector3.INF:
			# kein Platz mehr unten: obendrauf, zwischen zwei unteren
			var a1: Rect2 = placed[rng.randi() % placed.size()]
			var a2: Rect2 = placed[rng.randi() % placed.size()]
			var c := (a1.get_center() + a2.get_center()) / 2.0
			pos = Vector3(c.x, size * (0.16 if long else 0.4), c.y)
		visual.position = pos
		var yaw := (rng.randf_range(-0.12, 0.12) + PI / 2.0 if id == "angouri" else rng.randf_range(-0.2, 0.2)) if long \
			else rng.randf_range(0.0, TAU)
		var tilt := 0.0 if count == 1 else rng.randf_range(-0.25, 0.25)
		visual.rotation = Vector3(tilt, yaw, 0.0 if long else rng.randf_range(-0.2, 0.2))
		holder.add_child(visual)
	_quiet(Items.bake(holder))
	var b := Items.bounds(holder, Transform3D())
	var body := World.solid(pantry, Vector3(area.size.x, maxf(b.size.y, 0.1), area.size.y),
		crate + Vector3(area.get_center().x, maxf(b.size.y, 0.1) / 2.0, area.get_center().y), "source", 2)
	sources[id] = body
	body.set_meta("id", id)
	body.set_meta("scale", k)
	body.set_meta("label", Ing.ITEMS[id]["gr"])


## Vorräte in Kisten, Schränken und im Kühlschrank werfen keinen Schatten: den sähe man kaum, und er kostet auf dem
## iPad je Schattenstufe noch einmal alle Dreiecke.
func _quiet(holder: Node3D) -> void:
	for m in holder.find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## fit: Grundfläche (x, z), in die alles passen muss (Fächer der Kisten); dann wird kleiner skaliert und mittig gesetzt.
func _add_source(id: String, pos: Vector3, scl: float, parent: Node3D = pantry, copies := 1, yaw := 0.0, fit := Vector2.ZERO) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.scale = Vector3.ONE * scl
	holder.rotation.y = yaw
	parent.add_child(holder)
	var step: float = Ing.ITEMS[id]["size"] * (0.8 if copies > 2 else 0.98)
	for i in copies:
		var visual := Items.visual(id, false)
		var off := (i - (copies - 1) / 2.0) * step
		if fit != Vector2.ZERO:
			# nebeneinander im Fach, leicht verdreht wie hineingelegt
			# 2 × 2 dicht nebeneinander, leicht verdreht wie hineingelegt
			var w := Items.bounds(visual, Transform3D()).size
			var d := maxf(w.x, w.z) * 0.95
			visual.position = Vector3(((i % 2) - 0.5) * d * 1.1 + (i / 2) * d * 0.12, 0, ((i / 2) - 0.5) * d) if copies > 1 else Vector3.ZERO
			visual.rotation.y = 0.5 + 1.3 * i
		elif id in ["piato", "bol"]:
			visual.position = Vector3(0, i * 0.022, 0)   # gestapelt
		elif copies > 2:
			# Besteck: Griffe nach vorn, wie in jeder Schublade
			visual.position = Vector3(off, 0, 0)
			visual.rotation.y = -PI / 2.0
		else:
			visual.position = Vector3(off * 0.9, 0, -off * 0.5)
			visual.rotation.y = 0.6 * i
		holder.add_child(visual)
	if fit != Vector2.ZERO:
		var inner := Items.bounds(holder, holder.transform.affine_inverse())
		var k := minf(scl, minf(fit.x / inner.size.x, fit.y / inner.size.z))
		holder.scale = Vector3.ONE * k
		var c := inner.get_center()
		holder.position = pos - Vector3(c.x * k, inner.position.y * k, c.z * k)
	Items.bake(holder)
	if parent != pantry or absf(pos.y - World.COUNTER_Y) > 0.001:
		_quiet(holder)
	var b := Items.bounds(holder, Transform3D())
	var size := b.size.max(Vector3.ONE * 0.14)
	var body := World.solid(parent, size, b.get_center(), "source", 2)
	sources[id] = body
	source_looks[id] = holder
	body.set_meta("id", id)
	body.set_meta("label", Ing.ITEMS[id]["gr"])


# ---------------------------------------------------------------- Menü und Verbindung

func _start_playing() -> void:
	hud.menu.visible = false
	touch.set_restart_visible(online_role != "client")
	# Touch-Knöpfe nur, wenn zuletzt der Bildschirm berührt wurde. Geräte mit Touchscreen und
	# Tastatur (ROG Ally, Laptops) werden sonst wie ein Computer bedient.
	touch.enabled = TouchControls.is_touch_device()
	touch.shown = touch.enabled and touch.last_was_touch
	_on_touch_mode(touch.active())


## Wechsel zwischen Touch und Tastatur/Maus/Gamepad.
func _on_touch_mode(on: bool) -> void:
	hud.set_touch_mode(on)
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not _blocked():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func host_online() -> void:
	room_code = ""
	for i in 6:
		room_code += CODE_CHARS[randi() % CODE_CHARS.length()]
	online_role = "host"
	hud.menu_status.text = "Σύνδεση…"
	net.open(room_code, true)


func join_online(code: String) -> void:
	if code.length() != 6:
		hud.menu_status.text = "Ο κωδικός έχει 6 χαρακτήρες."
		return
	room_code = code
	online_role = "client"
	hud.menu_status.text = "Σύνδεση…"
	net.open(code, false)


func _on_joined(id: int) -> void:
	if online_role == "client":
		_clear_items()
	my_id = id
	_refused.clear()
	looks.clear()
	_load_my_look()
	if online_role == "client":
		_fresh = true
		player.position = Vector3(-1.5 + 0.5 * (id % 7), 0, 2.4)
		net.send({"hello": true, "look": my_look, "v": VERSION}, 1)
	hud.set_host(online_role != "client")
	hud.menu_status.text = ""
	hud.show_room(room_code, peers.size() + 1)
	_start_playing()


func _on_net_failed(reason: String) -> void:
	var text: String = {"no room": "Δεν υπάρχει τάξη με αυτόν τον κωδικό.", "full": "Η τάξη είναι γεμάτη.",
		"host left": "Ο εκπαιδευτικός έφυγε από την τάξη.",
		"version": "Η τάξη έχει άλλη έκδοση του παιχνιδιού. Άνοιξε ξανά τη σελίδα!",
		"no relay": "Το παιχνίδι με την τάξη δεν είναι ακόμα έτοιμο."}.get(reason, "Η σύνδεση χάθηκε.")
	for id in peers.keys():
		if online_role == "host":
			_drop_items_of(id)
		_remove_peer(id)
	var was_guest := online_role == "client"
	online_role = ""
	my_id = 1
	if was_guest:
		# allein geht es in einer frischen Küche weiter, nicht mit den Resten der Klasse (Teller fehlen, Häkchen von anderen)
		reset()
	looks.clear()
	competitive = false
	tug = {}
	books.close()
	house.leave_class()
	if house.here != "kitchen" and not house.unlocked.has(house.here):
		player.position = Vector3(0, 0, 2.2)
	_load_my_look()
	hud.show_room("", 0)
	hud.set_host(true)
	hud.menu_status.text = text
	hud.menu.visible = true
	touch.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_peer_left(id: int) -> void:
	_refused.erase(id)
	_drop_items_of(id)
	_remove_peer(id)
	# das Aussehen bleibt gespeichert: sein Name steht weiter an den Zutaten, die er hineingelegt hat
	hud.show_room(room_code, peers.size() + 1)


func _on_message(from: int, data: Dictionary) -> void:
	if online_role == "host":
		if data.has("hello"):
			if int(data.get("v", 1)) != VERSION:
				# alte Seite noch offen: würde andere Türen sehen
				_refused[from] = true
				_refuse(from)
				if data.has("v"):
					# sie vergleicht die Ausgabe selbst und geht mit einer Meldung zurück ins Menü
					net.send({"s": {"v": VERSION}}, from)
				return
			_house_dirty = true
			looks[from] = People.clean(data.get("look"), from)
			_peer(from)
			_apply_peer_look(from)
			_last_sent = ""
			hud.show_room(room_code, peers.size() + 1)
			_send_looks()
		elif data.has("look") and peers.has(from):
			looks[from] = People.clean(data["look"], from)
			_apply_peer_look(from)
			_send_looks()
			_refresh_steps()
		elif data.has("pose") and peers.has(from):
			var p = data["pose"]
			if p is Array and p.size() == 4:
				var pos := Vector3(float(p[0]), clampf(float(p[1]), 0, 1), float(p[2]))
				if not pos.is_finite():
					return
				if not Rooms.inside(pos):
					pos = Rooms.clamp_to_room(pos, Rooms.room_at(pos))
				peers[from]["pos"] = pos
				peers[from]["yaw"] = float(p[3])
				# wohin er schaut (hoch, runter): nur fürs Auge
				peers[from]["pitch"] = clampf(float(data.get("n", 0.0)), -1.3, 1.3)
		elif data.has("a") and peers.has(from):
			perform(from, str(data["a"]), data.get("v"))
		elif data.has("a") and _refused.has(from):
			# ganz alte Seiten bleiben einfach stehen: bei jedem Klick noch einmal sagen, was zu tun ist
			_refuse(from)
	elif online_role == "client" and from == 1:
		if data.has("s"):
			if int(data["s"].get("v", 1)) != VERSION:
				net.close()
				_on_net_failed("version")
				return
			_apply_snapshot(data["s"])
		elif data.has("h") and data["h"] is Dictionary:
			house.apply_block(data["h"])
			if house.here != "kitchen":
				house_changed(house.here)
			house_changed("")
		elif data.has("room_party") and data["room_party"] is Array and data["room_party"].size() == 3:
			if house.rooms.has(str(data["room_party"][0])):
				_party_room(str(data["room_party"][0]), int(data["room_party"][1]), str(data["room_party"][2]))
		elif data.has("say") and data["say"] is Array and data["say"].size() == 2:
			hud.say(str(data["say"][0]), str(data["say"][1]))
		elif data.has("reach"):
			_show_reach(int(data["reach"][0]), _vec(data["reach"], 1))
		elif data.has("guide") and data["guide"] is Array and data["guide"].size() == 3:
			holding.guide_item(int(data["guide"][0]), int(data["guide"][1]), clampf(float(data["guide"][2]), 0.0, 10.0))
		elif data.has("knob") and data["knob"] is Array and data["knob"].size() == 2:
			var i := int(data["knob"][1])
			if i >= 0 and i < world.doors.size() and int(data["knob"][0]) != my_id:
				holding.open_door(int(data["knob"][0]), i)
		elif data.has("party"):
			feier.dish(str(data["party"]) if data["party"] is String else "")
		elif data.has("looks") and data["looks"] is Dictionary:
			for k in data["looks"]:
				var id := int(k)
				looks[id] = People.clean(data["looks"][k], id)
				if peers.has(id):
					_apply_peer_look(id)
			_refresh_steps()
		elif data.has("emote") and data["emote"] is Array and data["emote"].size() == 2:
			_show_emote(int(data["emote"][0]), str(data["emote"][1]), int(data.get("to", 0)))
		elif data.has("ev") and data["ev"] is Array and data["ev"].size() == 5:
			_event(str(data["ev"][0]), _vec(data["ev"], 1), str(data["ev"][4]))


func _refuse(who: int) -> void:
	net.send({"say": ["Άνοιξε ξανά τη σελίδα!", "Έχεις μια παλιά έκδοση του παιχνιδιού."]}, who)


# ---------------------------------------------------------------- Eingabe

func _unhandled_input(event: InputEvent) -> void:
	if _blocked():
		return
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		match pad.button_index:
			JOY_BUTTON_A:
				_touch_interact()
			JOY_BUTTON_B:
				_touch_put_down()
			JOY_BUTTON_RIGHT_STICK:
				_throw_now()
			JOY_BUTTON_X:
				request("emote", "wave")
			JOY_BUTTON_Y:
				hud.toggle_emotes()
			JOY_BUTTON_RIGHT_SHOULDER:
				_next_card(1)
			JOY_BUTTON_LEFT_SHOULDER:
				_next_card(-1)
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if hud.emotes_open() and key.physical_keycode >= KEY_1 and key.physical_keycode < KEY_1 + EMOTES.size():
			# Emote ohne Maus: Nummer drücken
			hud.close_emotes()
			request("emote", EMOTES[key.physical_keycode - KEY_1][0])
			_recapture()
		elif key.physical_keycode == KEY_SPACE:
			player.key_mode = true
			if _tugging():
				return
			_key_hit = _find_key_hit()
			if not _key_hit.is_empty():
				_interact(_key_hit)
		elif key.physical_keycode == KEY_X:
			player.key_mode = true
			key_aim.next(player, _fits)
		elif key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
			player.key_mode = true
			_key_put_down()
		elif key.physical_keycode == KEY_H and online_role != "client":
			request("hide", house.hide_game.is_empty())
		elif key.physical_keycode == KEY_R:
			_ask_reset()
		elif key.physical_keycode == KEY_F:
			request("emote", "wave")
		elif key.physical_keycode == KEY_E:
			hud.toggle_emotes()
			if hud.emotes_open() and not player.key_mode:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				_recapture()
		elif key.physical_keycode == KEY_Q:
			_throw_now()
		elif key.physical_keycode == KEY_C:
			open_wardrobe()
		elif key.physical_keycode == KEY_M and online_role != "client":
			request("mode", not competitive)
		elif key.physical_keycode == KEY_TAB:
			_next_card(1)
		elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
			_pick_card(key.physical_keycode - KEY_1)
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	# Aus Berührungen nachgebildete Klicks erledigt die Touch-Steuerung
	if mb.device == InputEvent.DEVICE_ID_EMULATION or touch.active():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		hud.close_emotes()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if _tugging():
		return
	var hit: Dictionary = player.look_hit()
	if hit.is_empty():
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_interact(hit)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_put_down_at(hit)


## Touch: Tippen = Linksklick auf das, was in der Bildschirmmitte anvisiert ist.
func _touch_interact() -> void:
	if _blocked() or _tugging():
		return
	var hit: Dictionary = player.look_hit()
	if not hit.is_empty():
		_interact(hit)


## Q / Werfen-Knopf: das Gehaltene in Blickrichtung werfen.
func _throw_now() -> void:
	if _blocked() or _tugging() or not held_by(my_id):
		return
	var aim: Vector3 = -player.camera.global_basis.z
	request("throw", [_r(aim.x), _r(aim.y), _r(aim.z)])


func _touch_put_down() -> void:
	if _blocked() or _tugging():
		return
	var hit: Dictionary = player.look_hit()
	if not hit.is_empty():
		_put_down_at(hit)


## Rechtsklick / Ablegen-Knopf: in die Schüssel, in Pfanne/Blech, einer Figur geben oder dort hinlegen.
func _put_down_at(hit: Dictionary) -> void:
	var kind := str(hit.collider.get_meta("kind", ""))
	if kind == "loose" and _goes_into(int(hit.collider.get_meta("uid", 0))):
		player.reach(hit.position)
		request("into", int(hit.collider.get_meta("uid", 0)))
		return
	match kind:
		"bowl":
			request("bowl")
		"player":
			player.reach(hit.position)
			request("player", hit.collider.get_meta("peer"))
		_:
			var id := str(hit.collider.get_meta("id", ""))
			# mit der leeren Kanne gibt es am Beet nichts zu gießen: dort will man sie nur loswerden
			var empty: bool = id in ["soil", "flowers"] and int(house.state["garden"]["can"]) == 0 and items.get(held_by(my_id), {}).get("id", "") == "potistiri"
			if kind == "use" and not empty and id in ["npc", "dogbowl", "soil", "flowers", "basin", "shower"]:
				_interact(hit)
				return
			player.reach(hit.position)
			request("place", [hit.position.x, hit.position.y, hit.position.z])


## Liegt gerade ein Fenster über dem Spiel (Startmenü, Garderobe, Buch oder Puzzle)?
func _blocked() -> bool:
	return hud.menu.visible or wardrobe.is_open or books.is_open


## Mitten im Tauziehen zieht jeder Druck, egal wohin man gerade schaut.
func _tugging() -> bool:
	if tug.is_empty() or not my_id in [tug["taker"], tug["holder"]]:
		return false
	request("pull")
	return true


## So kurz (ms) nacheinander auf dieselbe Tür oder denselben Schalter: ein Doppelklick
const DOUBLE_CLICK := 300
var _switched: Object = null
var _switched_ms := -10000


func _interact(hit: Dictionary) -> void:
	var body: Object = hit.collider
	var kind := str(body.get_meta("kind", ""))
	if _tugging():
		return
	if kind == "door" or (kind == "use" and Rooms.THINGS.get(str(body.get_meta("id", "")), {}).has("on")):
		# Doppelklick (machen viele Kinder überall): der zweite schließt nicht gleich wieder, was der erste geöffnet hat
		var now := Time.get_ticks_msec()
		var again: bool = body == _switched and now - _switched_ms < DOUBLE_CLICK
		# ebenso, wenn eben erst jemand anderes sie bewegt hat: der Klick galt noch dem alten Bild
		if kind == "door" and now - int(world.doors[int(body.get_meta("door"))].get("moved_ms", -10000)) < DOUBLE_CLICK:
			again = true
		if again:
			return
		_switched = body
		_switched_ms = now
	if kind == "door":
		holding.open_door(my_id, int(body.get_meta("door")))
	elif kind in ["source", "loose", "cutboard", "bowl", "player", "sink", "station", "use"]:
		player.reach(hit.position)
	match kind:
		"door":
			# mit dem gewünschten Ergebnis: Klicken zwei zugleich (oder einer noch einmal, bevor die Antwort da ist), geht sie nicht gleich wieder zu
			var i := int(body.get_meta("door"))
			request("door", [i, not world.doors[i]["is_open"]])
		"source":
			request("take", str(body.get_meta("id")) + ("@rack" if body.has_meta("rack") else ""))
		"loose":
			var target := int(body.get_meta("uid"))
			request("into" if _goes_into(target) else "pick", target)
		"cutboard":
			request("cut")
		"sink":
			request("wash")
		"station":
			# Pfanne aufs Kochfeld, Blech in den Ofen
			if held_by(my_id):
				request("place", [hit.position.x, hit.position.y, hit.position.z])
		"bowl":
			request("bowl")
		"player":
			request("player", body.get_meta("peer"))
		"use":
			match str(body.get_meta("id", "")):
				"grammar":
					books.open_grammar()
					_free_mouse()
				"puzzle":
					books.open_puzzle(house.puzzle)
					_free_mouse()
				var id:
					request("use", house.wish(str(body.get_meta("room", "")), id))


func _free_mouse() -> void:
	sfx.play("ui")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ---------------------------------------------------------------- Ohne Maus

## Lohnt es sich, dieses Ding jetzt auszuwählen? (abhängig davon, was man in der Hand hat)
func _fits(body: Object) -> bool:
	var kind := str(body.get_meta("kind", ""))
	var mine := held_by(my_id)
	var held: String = items[mine]["id"] if mine else ""
	match kind:
		"door", "player":
			return true
		"source":
			return mine == 0 or (held == "odontovourtsa" and str(body.get_meta("id", "")) == "odontokrema")
		"loose":
			var uid := int(body.get_meta("uid", 0))
			return mine == 0 or _goes_into(uid) or (held == "odontovourtsa" and items.has(uid) and items[uid]["id"] == "odontokrema")
		"cutboard":
			return mine != 0 and Ing.needs_cut(held) and not items[mine]["cut"]
		"sink":
			return mine != 0 and held in Ing.WASHABLE and not items[mine]["washed"] and not items[mine]["cut"]
		"bowl":
			return mine != 0
		"station":
			return mine != 0 and Ing.is_vessel(held)
		"use":
			return house.fits(body, held)
	return false


func _find_key_hit() -> Dictionary:
	return key_aim.pick(player, _fits)


## Enter: das Gehaltene dorthin legen, wo man hinschaut – auf Tisch oder Platte vor einem, sonst auf den Boden.
func _key_put_down() -> void:
	if not held_by(my_id):
		return
	_key_hit = _find_key_hit()
	if not _key_hit.is_empty() and str(_key_hit.collider.get_meta("kind", "")) in ["bowl", "player"]:
		_put_down_at(_key_hit)
		return
	var eye: Vector3 = player.camera.global_position
	var fwd: Vector3 = -player.global_basis.z
	var space := get_world_3d().direct_space_state
	for down: float in [0.5, 0.65, 0.8, 0.95, 1.1]:
		var dir := (fwd * cos(down) + Vector3.DOWN * sin(down)).normalized()
		var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * 2.6, World.RAY_REST | World.L_PLAYER, [player.get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.normal.y > 0.7:
			_put_down_at(hit)
			return
	var at: Vector3 = player.global_position + fwd * 0.6
	request("place", [at.x, 0.02, at.z])


# ---------------------------------------------------------------- Karte: Rezept oder Auftrag

## Vor oder zurück: in der Küche das Rezept, in den anderen Räumen der Auftrag.
func _next_card(step: int) -> void:
	if house.here == "kitchen":
		request("recipe", posmod(recipe_i + step, Ing.RECIPES.size()))
	else:
		request("mission", [house.here, posmod(int(house.mission[house.here]) + step, Rooms.missions(house.here).size())])


func _pick_card(i: int) -> void:
	if house.here == "kitchen":
		if i < Ing.RECIPES.size():
			request("recipe", i)
	elif i < Rooms.missions(house.here).size():
		request("mission", [house.here, i])


## Karte oben links passend zum Raum, in dem man steht.
func _show_card() -> void:
	var key: String = house.here
	var id := "%s/%d" % [key, recipe_i if key == "kitchen" else int(house.mission[key])]
	if id != _card:
		_card = id
		feier.next()
		if key == "kitchen":
			hud.set_recipe(recipe_i, recipe())
		else:
			hud.set_mission(int(house.mission[key]), house.current(key), Rooms.missions(key).size())
		_steps_count = 0
		_house_steps.erase(key)
	_refresh_card()


func _refresh_card() -> void:
	var key: String = house.here if house != null else "kitchen"
	hud.me = my_id
	if key == "kitchen":
		hud.refresh(steps, _people_info(), competitive, _score_text(steps, recipe()))
	else:
		hud.refresh(house.steps[key], _people_info(), competitive, _score_text(house.steps[key], {}))


## Im Haus hat sich etwas geändert (key = Raum, "" = Suchspiel, Puzzle oder alles).
func house_changed(key: String) -> void:
	_house_dirty = true
	if house == null:
		return
	if key == house.here or key == "":
		_show_card()
		if key != "":
			var n: int = house.steps[key].size()
			if n > int(_house_steps.get(key, 0)):
				sfx.play("good", Vector3.INF, 0.0)
			_house_steps[key] = n
	show_hide()
	books.show_puzzle(house.puzzle)


func show_hide() -> void:
	hud.set_hide(house.hide_text(), _hide_scores(), online_role != "client")


func _hide_scores() -> String:
	if house.hide_game.is_empty():
		return ""
	var found: Dictionary = house.hide_game["found"]
	var who := found.keys()
	who.sort_custom(func(a, b): return found[a] > found[b])
	return " · ".join(PackedStringArray(who.map(func(id): return "%s %d" % [People.word(_look_of(id)["name"]), found[id]])))


## Auftrag geschafft: Karte mit Lob bei allen, die im Raum sind (der Host schickt es an alle).
func party_all(key: String, i: int, sub: String) -> void:
	_party_room(key, i, sub)
	if online_role == "host":
		net.send({"room_party": [key, i, sub]})


func _party_room(key: String, i: int, sub: String) -> void:
	if house.here != key or i < 0 or i >= Rooms.missions(key).size():
		return
	# Karte und Schnipsel kommen, sobald die Figur so weit ist
	feier.room(key, i, sub)


## Aussehen eines Dings erneuern (Wasser in der Kanne, Äpfel im Korb …)
func redecorate(id: String) -> void:
	for uid in items:
		if items[uid]["id"] == id:
			_restyle(items[uid])


## Halte ich gerade eine Zutat und zeige auf ein Kochgefäß (Pfanne, Blech)? Dann kommt sie dort hinein.
func _goes_into(target: int) -> bool:
	var mine := held_by(my_id)
	return mine != 0 and items.has(target) and Ing.is_vessel(items[target]["id"]) and not Ing.is_vessel(items[mine]["id"])


## Tür, Schublade, Ofenklappe oder Wasserhahn bewegt sich (bei allen: Host und Mitspielende).
func _on_door_moved(i: int, open: bool) -> void:
	if doors_fx != null and doors_fx.moves(i):
		return   # klingt, wenn sich das Blatt wirklich löst und ankommt
	var d: Dictionary = world.doors[i]
	var at: Vector3 = (d["nodes"][0]["node"] as Node3D).global_position
	if ofen.door_moved(i, open):
		return
	if d["name"] == "η βρύση" or d["type"] == "knob":
		sfx.play("tap", at)
	elif d["type"] == "drawer":
		sfx.play("drawer_open" if open else "drawer_close", at)
	elif open:
		sfx.play("door_open", at)
	else:
		# das Zufallen hört man, wenn die Tür ankommt
		get_tree().create_timer(0.22).timeout.connect(func(): sfx.play("door_close", at))


## Mein Wunsch: Als Mitspieler an den Host schicken, sonst selbst ausführen.
func request(action: String, value: Variant = null) -> void:
	if online_role == "client":
		net.send({"a": action, "v": value}, 1)
	else:
		perform(my_id, action, value)


# ---------------------------------------------------------------- Aktionen (nur Host)

func perform(who: int, action: String, value: Variant) -> void:
	var uid := held_by(who)
	match action:
		"door":
			# Nummer (umschalten) oder [Nummer, offen?]
			var wish: Array = value if value is Array and value.size() == 2 else [value, null]
			if typeof(wish[0]) in [TYPE_INT, TYPE_FLOAT] and int(wish[0]) >= 0 and int(wish[0]) < world.doors.size():
				var i := int(wish[0])
				if typeof(wish[1]) == TYPE_BOOL and wish[1] == world.doors[i]["is_open"]:
					return   # schon geschehen, jemand war schneller
				if not world.doors[i]["is_open"]:
					if not house.may_open(who, i):
						if who != my_id:
							holding.open_door(who, i)
						_event_all("rattle", _player_pos(who), "%d|%d" % [i, who])
						return
					doors_fx.pick_side(who, i)
				world.set_door(i, not world.doors[i]["is_open"])
				if world.doors[i].has("switch"):
					_switch_by[world.doors[i]["switch"]] = who
				if who != my_id:
					# die eigene Hand ist schon seit dem Klick unterwegs
					holding.open_door(who, i)
				if online_role == "host":
					net.send({"knob": [who, i]})
				_tell(who, world.phrase(i))
		"recipe":
			# Nur wer die Küche leitet (Host bzw. beim Alleinspielen man selbst), wählt das Rezept
			if who == my_id and typeof(value) in [TYPE_INT, TYPE_FLOAT] and int(value) >= 0 and int(value) < Ing.RECIPES.size():
				_set_recipe(int(value))
				_tell(0, recipe()["name"], "Νέα συνταγή!")
		"take":
			var from := str(value).split("@")
			_take(who, from[0], from.size() > 1 and from[1] == "rack")
		"throw":
			if value is Array and value.size() == 3:
				_throw(who, uid, _vec(value, 0))
		"pick":
			var other := int(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 0
			if uid and items.has(other) and house.use_item(who, items[other]["id"]):
				return
			if uid:
				_nope(who, "Κρατάς ήδη κάτι.", "Άφησέ το πρώτα.")
			elif items.has(other) and items[other]["holder"] == 0 and not items[other]["busy"]:
				_reach_fx(who, items[other]["node"].global_position)
				_hold(who, other)
				_tell(who, "Παίρνω %s." % Ing.ITEMS[items[other]["id"]]["acc"])
		"place":
			if value is Array and value.size() == 3:
				_place(who, uid, _vec(value, 0))
		"cut":
			_cut(who, uid)
		"wash":
			_wash(who, uid)
		"into":
			if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
				_put_into(who, uid, int(value))
		"bowl":
			_to_bowl(who, uid)
		"wave":
			_emote_all(who, "wave")
		"emote":
			if EMOTES.any(func(e): return e[0] == str(value)):
				_emote_all(who, str(value))
		"player":
			if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
				_with_player(who, int(value))
		"use":
			house.use(who, str(value))
		"pull":
			_pull(who)
		"mission":
			# wie beim Rezept: nur wer das Spiel leitet
			if who == my_id and value is Array and value.size() == 2 and house.rooms.has(str(value[0])):
				house.pick_mission(str(value[0]), int(value[1]))
		"hide":
			if who == my_id and typeof(value) == TYPE_BOOL:
				house.set_hide(value)
		"puzzle":
			if value is Array and value.size() in [2, 3]:
				house.puzzle_swap(who, int(value[0]), int(value[1]), int(value[2]) if value.size() == 3 else -1)
		"puzzle_hold":
			if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
				_event_all("puzzle_hold", Vector3.ZERO, "%d:%d" % [who, int(value)])
		"puzzle_pick":
			if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
				house.puzzle_pick(int(value))
		"mode":
			# Nur wer die Küche leitet
			if who == my_id and typeof(value) == TYPE_BOOL and value != competitive:
				_set_mode(value)


func recipe() -> Dictionary:
	return Ing.RECIPES[recipe_i]


func _set_recipe(i: int) -> void:
	feier.stop_dish()
	recipe_i = i
	_round += 1
	put_fx.cancel()
	serving.cancel()
	done.clear()
	steps.clear()
	# Pfanne und Blech fangen leer an
	for uid in items:
		var it: Dictionary = items[uid]
		if Ing.is_vessel(it["id"]) and (not it["in"].is_empty() or it["cooked"]):
			it["in"] = {}
			it["cooked"] = false
			it["cook"] = 0.0
			_restyle(it)
	world.set_dish(recipe()["dish"])
	_show_card()
	_refresh_bowl()
	_refresh_steps()


func held_by(who: int) -> int:
	for uid in items:
		if items[uid]["holder"] == who:
			return uid
	return 0


func _take(who: int, id: String, from_rack := false) -> void:
	if not Ing.ITEMS.has(id):
		return
	if held_by(who):
		if not house.use_item(who, id):
			_nope(who, "Κρατάς ήδη κάτι.", "Άφησέ το πρώτα.")
		return
	var slot := rack.find(0) if from_rack and id == "piato" else -1
	if from_rack and slot < 0:
		_nope(who, "Δεν έχει άλλα πιάτα εδώ.", "Πάρε ένα από το ντουλάπι.")
		return
	if Ing.is_single(id) and items.values().any(func(it): return it["id"] == id):
		# Pfanne, Blech und alles aus den anderen Räumen gibt es nur einmal
		_nope(who, "%s είναι ήδη έξω." % _cap(Ing.ITEMS[id]["gr"]))
		return
	if items.size() >= MAX_ITEMS:
		# ältestes liegengebliebenes Ding wegräumen (nicht Pfanne oder Blech)
		for uid in items.keys():
			if items[uid]["holder"] == 0 and not items[uid]["busy"] and not Ing.is_single(items[uid]["id"]):
				_remove_item(uid)
				break
	var uid := next_uid
	next_uid += 1
	_create_item(uid, id, false)
	_put_at_source(items[uid], who)
	if slot >= 0:
		# der vorderste Teller aus dem Gestell: er steht dort hochkant
		rack[slot] = uid
		var plate: Node3D = world.rack_plates[slot]
		items[uid]["node"].global_position = plate.get_meta("centre")
		items[uid]["node"].rotation = Vector3(PI / 2.0, 0, 0)
	_hold(who, uid)
	_tell(who, "Παίρνω %s." % Ing.ITEMS[id]["acc"], _item_hint(items[uid]))


## Ein frisch genommenes Ding beginnt genau dort, wo es steht (Kiste, Fach, Schublade): gleiche Lage, gleiche Größe.
func _put_at_source(it: Dictionary, who: int) -> void:
	var id: String = it["id"]
	var node: Node3D = it["node"]
	if not sources.has(id):
		node.global_position = _hand_anchor(who)
		return
	var body: Node3D = sources[id]
	if source_looks.has(id):
		var look: Node3D = source_looks[id]
		it["vs"] = look.scale.x
		if Ing.is_single(id):
			node.global_transform = look.global_transform.orthonormalized()
			return
	else:
		it["vs"] = float(body.get_meta("scale", 1.0))
	node.global_position = body.global_position - Vector3(0, float(it["h"]) * 0.5 * float(it["vs"]), 0)


## Werfen: das Gehaltene fliegt in Blickrichtung im Bogen, bis es irgendwo auftrifft. Teller und Schüsseln
## zerbrechen, wenn sie hart aufkommen (auf dem Boden, an der Wand); sanft auf Tisch oder Arbeitsplatte
## geworfen bleiben sie heil. Alles andere landet einfach dort.
func _throw(who: int, uid: int, aim: Vector3) -> void:
	if not uid:
		_nope(who, "Δεν κρατάς τίποτα.")
		return
	var it: Dictionary = items[uid]
	if it["busy"] or aim.length() < 0.1:
		return
	if Ing.is_vessel(it["id"]):
		_nope(who, "Αυτό δεν το πετάμε!")
		return
	var node: RigidBody3D = it["node"]
	_tell(who, "Πετάω %s." % Ing.ITEMS[it["id"]]["acc"])
	if Ing.ITEMS[it["id"]].get("bounces", false):
		_throw_ball(who, uid, aim)
		return
	# Dicht vor einer Wand beginnt der Flug entsprechend früher
	var from: Vector3 = holding.throw_from(who, holding._grip(it))
	var eye := _player_pos(who) + Vector3(0, 1.5, 0)
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, from, World.L_SOLID | World.L_SURFACE))
	if not wall.is_empty():
		from = wall.position + (eye - wall.position).normalized() * 0.08
	var v := aim.normalized() * THROW_SPEED + Vector3(0, THROW_LIFT, 0)
	var g := Vector3(0, -9.8, 0)
	# Flugbahn vorab in kleinen Stücken abtasten: Wände, Möbel (auch geschlossene Türen), Flächen, andere Dinge
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [node.get_rid()]
	var mask := World.L_SOLID | World.L_PLAYER | World.L_SURFACE | World.L_ITEM
	var dt := 1.0 / 60.0
	var t := 0.0
	var at := from
	var end := from
	var normal := Vector3.UP
	var flight := 0.0
	while t < 3.0:
		var next := from + v * (t + dt) + 0.5 * g * (t + dt) * (t + dt)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, next, mask, exclude))
		if not hit.is_empty():
			end = hit.position
			normal = hit.normal
			flight = t + dt * at.distance_to(end) / maxf(at.distance_to(next), 0.0001)
			break
		if next.y <= 0.0 or not Rooms.inside(next):
			# aus dem Haus heraus gibt es nicht: am Rand ist Schluss
			end = Rooms.clamp_to_room(next, Rooms.room_at(at))
			end.y = maxf(next.y, 0.0)
			normal = Vector3.UP if next.y <= 0.0 else (end - next).normalized()
			flight = t + dt
			break
		at = next
		t += dt
		end = next
		flight = t
	if normal == Vector3.ZERO:
		normal = Vector3.UP   # der Wurf begann schon in etwas drin
	var speed := (v + g * flight).length()
	it["holder"] = 0
	it["busy"] = true
	it["on"] = 0
	it["carrier"] = null
	_event_all("throw", from, str(who))
	it["wind"] = who
	var start := {}
	var axis := Vector3.UP.cross(aim).normalized() if absf(aim.normalized().y) < 0.95 else Vector3.RIGHT
	var tw := node.create_tween()
	tw.tween_interval(Holding.WIND)
	tw.tween_callback(func():
		it["wind"] = 0
		it["hand"] = 0
		it["let_go"] = 0.0
		start["at"] = node.global_position
		start["q"] = node.global_basis.get_rotation_quaternion())
	tw.tween_method(func(s: float):
		# der Abstand zwischen ausgestreckter Hand und berechneter Bahn gleicht sich im Flug aus
		var off: Vector3 = (start["at"] - from) * (1.0 - minf(s / maxf(flight, 0.02), 1.0))
		node.global_position = from + v * s + 0.5 * g * s * s + off
		node.quaternion = Quaternion(axis, s * 11.0 * smoothstep(0.0, 0.14, s)) * (start["q"] as Quaternion), 0.0, flight, maxf(flight, 0.02))
	# Schwung in Wurfrichtung (an der Wand zurückgeworfen): dorthin rutschen die Scherben
	var push := v * Vector3(1, 0, 1) * 0.07
	if normal.y < 0.5:
		push = push.bounce(normal) * 0.6
	tw.tween_callback(_landed.bind(who, uid, end, normal, speed, push))
	house.thrown(who, it["id"])


## Ein Ball hüpft weiter (ball.gd): Die ganze Bahn steht beim Wurf fest, alle bekommen sie und spielen sie selbst ab.
func _throw_ball(who: int, uid: int, aim: Vector3) -> void:
	var it: Dictionary = items[uid]
	var exclude: Array[RID] = [(it["node"] as RigidBody3D).get_rid()]
	if peers.has(who):
		exclude.append((peers[who]["body"] as StaticBody3D).get_rid())
	var ball := Ball.new()
	var r := float(it["h"]) * 0.5
	var from: Vector3 = holding.throw_from(who, holding._grip(it)) + Vector3(0, r, 0)
	ball.plan(get_world_3d().direct_space_state, _player_pos(who) + Vector3(0, 1.2, 0), from, aim, r, exclude, house.catchers(it["id"]))
	it["holder"] = 0
	it["busy"] = true
	it["on"] = 0
	it["carrier"] = null
	_event_all("throw", from, "%d|%s" % [who, ball.pack(uid)])
	house.thrown(who, it["id"])


## Bei allen: `who` holt aus (holding.gd bewegt den Ball so lange noch in der Hand), dann fliegt er los.
func _start_ball(who: int, text: String) -> void:
	var ball := Ball.new()
	var uid := ball.unpack(text)
	if uid == 0 or not items.has(uid):
		return
	var it: Dictionary = items[uid]
	ball.wait = Holding.WIND
	it["wind"] = who
	it["fly"] = ball


func _fly_ball(uid: int, delta: float) -> void:
	var it: Dictionary = items[uid]
	var ball: Ball = it["fly"]
	var node: RigidBody3D = it["node"]
	if ball.wait > 0.0:
		ball.wait -= delta
		if ball.wait > 0.0:
			return
		it["wind"] = 0
		it["hand"] = 0
		it["let_go"] = 0.0
		ball.hand = node.global_transform * Vector3(0, ball.r * float(it.get("vs", 1.0)), 0)
		ball.turn_from = node.global_basis.get_rotation_quaternion()
		node.global_rotation = Vector3(0, node.global_rotation.y, 0)
	var going := ball.step(delta) and int(it["holder"]) == 0
	if int(it["holder"]) == 0:
		node.global_position = ball.pos - Vector3(0, ball.r, 0)
	if going:
		(it["visual"] as Node3D).global_transform = ball.look(Quaternion(Vector3.UP, node.global_rotation.y))
		if ball.bump > 0.7 and house.sees(ball.pos) and not house.fx_hides.has(it["id"]):
			sfx.play("plop", ball.pos, 0.12, clampf(ball.bump - 6.0, -9.0, 0.0))
	else:
		it.erase("fly")
		(it["visual"] as Node3D).transform = Transform3D()
	if online_role == "client" or int(it["holder"]) != 0 or not it["busy"] and going:
		return
	if going:
		# nach dem ersten Hüpfer kann man ihn schon fangen
		if ball.seg > 0 and ball.segs[ball.seg][3] != Ball.STILL and ball.end_of(0) < ball.t:
			it["busy"] = false
			it["was_loose"] = true
			_set_loose(it, true)
		return
	it["busy"] = false
	it["was_loose"] = true
	_set_loose(it, true)
	var foot := node.global_position
	var rest := _rest_point(uid, foot + Vector3(0, 0.3, 0), foot)
	it["on"] = rest["on"]
	if (rest["pos"] as Vector3).distance_to(foot) > 0.015 or rest["carrier"] != null:
		_set_down(uid, rest, 0.25, 0.0)


func _landed(who: int, uid: int, at: Vector3, normal: Vector3, speed: float, push := Vector3.ZERO) -> void:
	if not items.has(uid):
		return
	var it: Dictionary = items[uid]
	var id: String = it["id"]
	var wall := normal.y < 0.5
	# von einer Wand prallt es ab und fällt davor herunter
	var start := at + (Vector3(normal.x, 0, normal.z).normalized() * 0.12 if wall and Vector2(normal.x, normal.z).length() > 0.1 else Vector3.ZERO)
	var rest := _rest_point(uid, start + Vector3(0, 0.3, 0), start)
	if id in BREAKABLE and (speed > BREAK_SPEED or (wall and speed > BREAK_SPEED_WALL)):
		var slot := rack.find(uid)
		if slot >= 0:
			rack[slot] = -1
		_remove_item(uid)
		_event_all("break", at, "%s|%s|%s" % [_r(rest["pos"].y), _r(push.x), _r(push.z)])
		_tell(who, "Ωχ! Έσπασε %s!" % Ing.ITEMS[id]["gr"], "Πάρε ένα άλλο.")
		return
	_event_all("land", at)
	it["busy"] = false
	_set_down(uid, rest, clampf(sqrt(maxf(start.y - rest["pos"].y, 0.0) / 4.9), 0.1, 0.7), 0.0)


## Scherben: der Teller zerspringt dort, wo er auftrifft (die Stücke liegen erst noch beisammen), sie hüpfen in
## Wurfrichtung (push) auseinander, tippen noch einmal auf, bleiben liegen und verschwinden dann.
func _shards(at: Vector3, ground: float, push := Vector3.ZERO) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var mat := Items.mat(Color(0.97, 0.97, 0.94))
	mat.roughness = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bits(at + Vector3(0, 0.03, 0), Color(0.93, 0.92, 0.88), 14, 1.5)
	var count := 9
	var angle := rng.randf() * TAU
	for i in count:
		var span := TAU / count * rng.randf_range(0.6, 1.4)
		var size := rng.randf_range(0.075, 0.125)
		var piece := MeshInstance3D.new()
		piece.mesh = _wedge(size, span, 0.011)
		piece.material_override = mat
		add_child(piece)
		var mid := angle + span * 0.5
		angle += span
		var out := Vector3(cos(mid), 0, sin(mid))
		var from := at + out * size * 0.55
		var away := out * rng.randf_range(0.12, 0.42) + push * rng.randf_range(0.4, 1.3)
		var to := Rooms.clamp_to_room(Vector3(at.x + away.x, ground + 0.007, at.z + away.z), Rooms.room_at(at), 0.15)
		var hop := rng.randf_range(0.1, 0.3)
		var spin := Vector3(rng.randf_range(-7, 7), rng.randf_range(-3, 3), rng.randf_range(-7, 7))
		var yaw := -mid + rng.randf_range(-0.6, 0.6)
		piece.position = from
		piece.rotation.y = -mid
		var tw := piece.create_tween()
		tw.tween_method(func(t: float):
			# bis 0.68 der große Satz, danach ein kleiner; dabei dreht sich das Stück flach
			var u := t / 0.68
			var y := lerpf(from.y, to.y, minf(u * u, 1.0)) + sin(u * PI) * hop if u < 1.0 else to.y + sin((t - 0.68) / 0.32 * PI) * hop * 0.16
			piece.position = Vector3(lerpf(from.x, to.x, 1.0 - (1.0 - t) * (1.0 - t)), y, lerpf(from.z, to.z, 1.0 - (1.0 - t) * (1.0 - t)))
			var w := (1.0 - minf(t / 0.9, 1.0)) * minf(t * 6.0, 1.0)
			piece.rotation = spin * w + Vector3(0, lerp_angle(-mid, yaw, t), 0), 0.0, 1.0, rng.randf_range(0.5, 0.7) + sqrt(maxf(at.y - ground, 0.0)) * 0.25)
		tw.tween_interval(6.5 + rng.randf() * 1.5)
		tw.tween_property(piece, "scale", Vector3.ONE * 0.01, 0.4)
		tw.tween_callback(piece.queue_free)


## Eine Scherbe: Kreisausschnitt mit etwas Dicke, um seinen Schwerpunkt herum.
func _wedge(radius: float, span: float, thick: float) -> ArrayMesh:
	var rim: Array[Vector3] = []
	for i in 4:
		var a := span * i / 3.0
		rim.append(Vector3(cos(a), 0, sin(a)) * radius)
	var centre := Vector3.ZERO
	for q in rim:
		centre += q / 5.0
	var up := Vector3(0, thick * 0.5, 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var outline: Array[Vector3] = [Vector3.ZERO]
	outline.append_array(rim)
	for i in range(1, outline.size() - 1):
		for side in [1.0, -1.0]:
			for q in [outline[0], outline[i], outline[i + 1]]:
				st.add_vertex(q - centre + up * side)
	for i in outline.size():
		var a := outline[i] - centre
		var b := outline[(i + 1) % outline.size()] - centre
		for q in [a + up, b + up, b - up, a + up, b - up, a - up]:
			st.add_vertex(q)
	st.generate_normals()
	return st.commit()


func _hold(who: int, uid: int) -> void:
	var it: Dictionary = items[uid]
	it["holder"] = who
	it["by"] = who
	it["got_ms"] = Time.get_ticks_msec()
	it["carrier"] = null
	_set_loose(it, false)
	# was darauf lag, rutscht nach unten
	for other in items:
		if items[other].get("on", 0) == uid and items[other]["holder"] == 0 and not items[other]["busy"]:
			_settle(other, items[other]["node"].global_position)


func _place(who: int, uid: int, point: Vector3) -> void:
	if not uid:
		_nope(who, "Δεν κρατάς τίποτα.")
		return
	var it: Dictionary = items[uid]
	if it["busy"] or not point.is_finite() or not Rooms.inside(point) \
			or point.distance_to(_player_pos(who) + Vector3(0, 1.4, 0)) > 3.6:
		return
	var rest := _rest_point(uid, _player_pos(who) + Vector3(0, 1.6, 0), point)
	if it["h"] > float(rest["max_h"]):
		_nope(who, "Δεν χωράει στο συρτάρι.")
		return
	# Kissen aufs Sofa gelegt statt angeklickt: zählt genauso
	var asked: String = house.wanted_at(it["id"], rest["pos"])
	if asked != "":
		house.use(who, asked)
		return
	# Pfanne oder Blech auf dem Kochfeld bzw. im Ofen: rückt auf die Platte bzw. in die Mitte
	var station := World.station_at(rest["pos"]) if Ing.is_vessel(it["id"]) else ""
	if Ing.is_vessel(it["id"]) and World.station_at(point) == "oven" and not world.oven_closed():
		# die Klappe fällt vielleicht noch auf: trotzdem hinein, nicht davor auf den Boden
		station = "oven"
	if station != "":
		var spot := World.station_spot(station, rest["pos"])
		if _spot_free(spot, uid):
			rest = {"pos": spot, "on": 0, "carrier": null, "max_h": INF}
	if station != "":
		_tell(who, "Βάζω %s %s." % [Ing.ITEMS[it["id"]]["acc"], "στο μάτι" if station == "hob" else "στον φούρνο"])
	else:
		_tell(who, "Αφήνω %s." % Ing.ITEMS[it["id"]]["acc"])
	if station == "oven" and rest["pos"] == World.OVEN_SPOT:
		ofen.slide_in(who, uid, World.OVEN_SPOT)
		return
	if station == "hob" and it["id"] == "tigani" and rest["on"] == 0:
		herd.put_on(uid, rest["pos"])
		return
	_set_down(uid, rest, 0.4, 0.1)


## Liegt dort noch nichts anderes?
func _spot_free(spot: Vector3, mine: int) -> bool:
	for uid in items:
		if uid != mine and (items[uid]["node"] as Node3D).global_position.distance_to(spot) < 0.16:
			return false
	return true


## Wo ein Ding liegen bleibt, wenn man es bei `point` ablegt: auf der Fläche darunter, nicht in Wänden.
## Kein Physik-Fallen: das Ding wird sanft hingesetzt und liegt dann still (ruckelt nicht, fällt nirgends hinein).
## Ergebnis: pos, on (uid des Dings darunter), carrier (Schublade, mit der es mitfährt), max_h (Platz nach oben).
func _rest_point(uid: int, eye: Vector3, point: Vector3) -> Dictionary:
	var it: Dictionary = items[uid]
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [(it["node"] as RigidBody3D).get_rid()]
	var half := maxf(it.get("w", 0.08), 0.04) * 0.5
	var start := point + Vector3(0, 0.03, 0)
	# Woran trifft der Blick? Senkrechte Flächen (Wand, Schrankseite): ein Stück davor absetzen.
	# Unterseiten (Regalboden von unten): darunter, nicht im Brett.
	var q := PhysicsRayQueryParameters3D.create(eye, point + (point - eye).normalized() * 0.05,
		World.L_SOLID | World.L_ITEM | World.L_DOOR | World.L_SURFACE, exclude)
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and hit.normal.y < 0.7:
		var n: Vector3 = hit.normal
		n.y = 0.0
		if n.length() > 0.2:
			start = hit.position + n.normalized() * (half + 0.015) + Vector3(0, 0.03, 0)
		else:
			start = hit.position - Vector3(0, 0.02, 0)
	# senkrecht nach unten auf die nächste Fläche (Wände, Möbel, andere Dinge; keine Türen)
	q = PhysicsRayQueryParameters3D.create(start, start + Vector3(0, -4.0, 0), World.RAY_REST, exclude)
	q.hit_from_inside = true
	hit = space.intersect_ray(q)
	if not hit.is_empty() and hit.normal == Vector3.ZERO:
		# Start steckt in etwas: von oben auf dessen Oberseite
		q.from = start + Vector3(0, 1.2, 0)
		q.hit_from_inside = false
		hit = space.intersect_ray(q)
	var pos := Vector3(start.x, 0.0, start.z)
	var on := 0
	var carrier: Node3D = null
	var max_h := INF
	if not hit.is_empty():
		pos = hit.position
		var under: Object = hit.collider
		if str(under.get_meta("kind", "")) == "loose":
			on = int(under.get_meta("uid", 0))
			# liegt das untere Ding in einer Schublade, fährt dieses auch mit
			if items.has(on):
				carrier = items[on].get("carrier")
		else:
			carrier = under.get_meta("carrier") if under.has_meta("carrier") else null
			max_h = float(under.get_meta("max_h", INF))
		if carrier != null and not is_instance_valid(carrier):
			carrier = null
		if carrier != null and max_h == INF:
			max_h = maxf(World.DRAWER_MAX_H - (pos.y - carrier.global_position.y + 0.09), 0.0)
	# Der Strahl prüft nur einen Punkt. Ein breites Ding (Wassermelone) im schmalen Spalt zwischen den Kisten
	# stünde dann auf dem Regal und steckte links und rechts in den Kisten: mit ganzer Grundfläche nachprüfen.
	if on == 0 and carrier == null:
		pos = _clear_spot(it, pos, exclude)
	pos = Rooms.clamp_to_room(pos, Rooms.room_at(pos))
	return {"pos": pos, "on": on, "carrier": carrier, "max_h": max_h}


## Wie weit ein Ding höchstens angehoben wird, um frei zu liegen (Kistenrand, Brettkante; kein Fach höher)
const LIFT_MAX := 0.24

## Platz für das ganze Ding (nicht nur seine Mitte) bei `pos`: Steckt es dort in Möbeln oder Deko, rückt es erst
## ein Stück zur Seite auf derselben Fläche; passt es auch dort nicht (Spalt), liegt es obenauf (auf den Rändern).
## Geht beides nicht, bleibt es wie bisher bei `pos`.
func _clear_spot(it: Dictionary, pos: Vector3, exclude: Array[RID]) -> Vector3:
	var node: RigidBody3D = it["node"]
	var cs: CollisionShape3D = null
	for c in node.get_children():
		if c is CollisionShape3D:
			cs = c
	if cs == null or not (cs.shape is BoxShape3D):
		return pos
	var full: Vector3 = (cs.shape as BoxShape3D).size
	# schmaler als der Klickbereich (runde Dinge füllen ihren Kasten nicht aus, kleine haben einen größeren,
	# damit man sie trifft) und knapp über der Fläche, auf der es liegt
	var shape := BoxShape3D.new()
	shape.size = Vector3(full.x * 0.7, maxf(full.y - 0.03, 0.02), full.z * 0.7)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = World.L_SOLID | World.L_SURFACE
	q.exclude = exclude
	q.margin = 0.0
	var space := get_world_3d().direct_space_state
	var yaw := Basis(Vector3.UP, node.global_rotation.y)
	var up := Vector3(0, 0.03 + shape.size.y * 0.5, 0)
	var free := func(at: Vector3) -> bool:
		q.transform = Transform3D(yaw, at + up)
		return space.intersect_shape(q, 1).is_empty()
	if free.call(pos):
		return pos
	# zur Seite: nur auf derselben Fläche (gleiche Höhe), nicht vom Tisch oder in die Kiste hinein
	var w := maxf(full.x, full.z)
	for r: float in [w * 0.3, w * 0.6, w * 0.9]:
		for i in 8:
			var a := TAU * i / 8.0
			var at: Vector3 = pos + Vector3(cos(a), 0, sin(a)) * r
			var rq := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.03, 0), at + Vector3(0, -0.06, 0), World.RAY_REST, exclude)
			var hit := space.intersect_ray(rq)
			if hit.is_empty() or absf(float(hit.position.y) - pos.y) > 0.012 or float(hit.normal.y) < 0.9:
				continue
			at.y = hit.position.y
			if free.call(at):
				return at
	# obenauf: so weit anheben, bis nichts mehr im Weg ist
	var lift := 0.02
	while lift <= LIFT_MAX:
		if free.call(pos + Vector3(0, lift, 0)):
			# genau aufsetzen: von dort wieder so weit hinunter, wie es geht
			q.transform = Transform3D(yaw, pos + Vector3(0, lift, 0) + up)
			q.motion = Vector3(0, -0.02, 0)
			var safe: float = space.cast_motion(q)[0]
			q.motion = Vector3.ZERO
			return pos + Vector3(0, lift - 0.02 * safe, 0)
		lift += 0.02
	return pos


## Sanft absetzen (Bogen, am Ende ein kleines Nachfedern), danach liegt das Ding still.
func _set_down(uid: int, rest: Dictionary, seconds: float, height: float) -> void:
	var it: Dictionary = items[uid]
	var node: RigidBody3D = it["node"]
	# Die Hand ist sofort frei (man kann gleich das Nächste nehmen), das Ding erledigt den Rest
	it["holder"] = 0
	it["busy"] = true
	it["on"] = rest["on"]
	var carrier: Node3D = rest.get("carrier")
	var from := node.global_position
	var target: Vector3 = rest["pos"]
	# In der Schublade: Ziel relativ zu ihr merken, sie kann sich währenddessen bewegen
	var local := carrier.to_local(target) if carrier != null else Vector3.ZERO
	var q0 := node.global_basis.get_rotation_quaternion()
	var q1 := Quaternion(Vector3.UP, node.global_rotation.y)
	var tw := node.create_tween()
	tw.tween_method(func(t: float):
		node.global_position = from.lerp(target, t) + Vector3(0, sin(t * PI) * height, 0)
		node.quaternion = q0.slerp(q1, t), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		node.global_position = target
		if carrier != null and is_instance_valid(carrier):
			node.global_position = carrier.to_global(local)
			it["carrier"] = carrier
			it["carrier_at"] = local
		it["busy"] = false
		_set_loose(it, true)
		_squash(it))


## Kleines Nachfedern beim Aufsetzen (nur das Aussehen, nicht der Klickbereich).
func _squash(it: Dictionary) -> void:
	var v: Node3D = it["visual"]
	if not is_instance_valid(v):
		return
	var tw := v.create_tween()
	tw.tween_property(v, "scale", Vector3(1.07, 0.9, 1.07), 0.07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(v, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Nach unten nachrutschen, wenn das, worauf etwas lag, weggenommen wurde.
func _settle(uid: int, from: Vector3) -> void:
	var rest := _rest_point(uid, from + Vector3(0, 0.5, 0), from + Vector3(0, 0.02, 0))
	if absf(rest["pos"].y - from.y) > 0.005:
		_set_down(uid, rest, 0.25, 0.0)


func _cut(who: int, uid: int) -> void:
	if not uid:
		_nope(who, "Πρώτα πάρε ένα υλικό.")
		return
	var it: Dictionary = items[uid]
	var d: Dictionary = Ing.ITEMS[it["id"]]
	if it["busy"]:
		return
	if not Ing.needs_cut(it["id"]):
		_nope(who, "Αυτό δεν το κόβουμε.")
		return
	if it["cut"]:
		_nope(who, "Είναι ήδη %s!" % Ing.cut_word(it["id"]))
		return
	if Ing.wash_needed(recipe(), it["id"]) and not it["washed"]:
		_nope(who, "Πρώτα πλύνε %s!" % d["acc"], "Πήγαινε στη βρύση.")
		return
	_tell(who, "Κόβω %s." % d["acc"])
	var node: RigidBody3D = it["node"]
	var at: Vector3 = chopping.place(it)
	it["busy"] = true
	it["cutting"] = true
	# Messer, Hände und Stücke zeigt jedes Gerät selbst (kitchen_fx/schneiden.gd); hier nur der Weg aufs Brett und das Ergebnis
	_event_all("chop", at, "%d|%d" % [who, uid])
	var from := node.global_position
	var q0 := node.global_basis.get_rotation_quaternion()
	var tw := node.create_tween()
	tw.tween_method(func(t: float):
		node.global_position = from.lerp(at, t) + Vector3(0, sin(t * PI) * 0.1, 0)
		node.quaternion = q0.slerp(Quaternion.IDENTITY, t), 0.0, 1.0, Chopping.LAND).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(Chopping.seconds(it["id"]) - Chopping.LAND)
	tw.tween_callback(func():
		if not items.has(uid):
			return
		_set_cut(it, true)
		it["busy"] = false
		it["cutting"] = false
		if not _present(it["holder"]):
			# wer geschnitten hat, ist inzwischen gegangen: das Ding bleibt auf dem Brett liegen
			it["holder"] = 0
			_set_loose(it, true)
		if not _mark(Ing.find_step(recipe(), "cut", it["id"]), who, it["id"]) and _present(it["holder"]):
			_tell(who, "Μπράβο!", _item_hint(it)))


## Schneiden zeigen: `extra` = "wer|Nummer des Dings", `at` = sein Platz auf dem Brett
func _chop_fx(at: Vector3, extra: String) -> void:
	var p := extra.split("|")
	if p.size() == 2:
		chopping.start(int(p[0]), int(p[1]), at)


## Ein paar kleine Stückchen, die kurz hochspringen (Schneiden, Hineinlegen).
## Wassertropfen, die kurz wegspritzen (Waschen, Abschütteln).
func _drops(at: Vector3, count: int, speed: float) -> void:
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.006
	m.height = 0.012
	m.radial_segments = 6
	m.rings = 3
	var water := Items.mat(Color(0.62, 0.86, 1.0, 0.75))
	water.roughness = 0.1
	water.emission_enabled = true
	water.emission = Color(0.3, 0.55, 0.8)
	water.emission_energy_multiplier = 0.4
	m.material = water
	p.mesh = m
	p.amount = count
	p.one_shot = true
	p.explosiveness = 0.9
	p.lifetime = 0.45
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.5, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


func _bits(at: Vector3, color: Color, count := 7, speed := 1.1) -> void:
	var p := CPUParticles3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.014, 0.008, 0.014)
	m.material = Items.mat(color)
	p.mesh = m
	p.amount = count
	p.lifetime = 0.45
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -7.0, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	p.position = at
	p.finished.connect(p.queue_free)
	add_child(p)
	p.emitting = true


## Auf das Gefäß auf dem Tisch geklickt: Zutat hinein, Pfanne/Blech anrichten oder mit dem Löffel umrühren.
func _to_bowl(who: int, uid: int) -> void:
	if uid and not items[uid]["busy"]:
		var id: String = items[uid]["id"]
		if Ing.is_vessel(id):
			_serve(who, uid)
			return
		if id == "koutali" and Ing.find_step(recipe(), "mix") >= 0:
			_mix(who, uid)
			return
	_put_into(who, uid, 0)


## Die gehaltene Zutat kommt ins Gefäß auf dem Tisch (vuid = 0) oder in Pfanne/Blech (vuid = dessen Nummer).
func _put_into(who: int, uid: int, vuid: int) -> void:
	if not uid:
		_nope(who, "Πρώτα πάρε ένα υλικό.")
		return
	var it: Dictionary = items[uid]
	if it["busy"]:
		return
	var id: String = it["id"]
	var d: Dictionary = Ing.ITEMS[id]
	var rec := recipe()
	var target := "dish"
	if vuid != 0:
		if not items.has(vuid) or items[vuid]["holder"] != 0 or items[vuid]["busy"] or not Ing.is_vessel(items[vuid]["id"]):
			return
		target = items[vuid]["id"]
	var where := Ing.in_phrase(rec, target)
	var si := Ing.find_step(rec, "put", id, target)
	if si < 0:
		var goes := Ing.goes_to(rec, id)
		if goes == "":
			_nope(who, "%s δεν είναι στη συνταγή." % _cap(d["gr"]), rec["name"])
		else:
			_nope(who, "%s δεν πάει %s." % [_cap(d["gr"]), where], "Βάλε %s %s." % [d["acc"], Ing.in_phrase(rec, goes)])
		return
	if steps.has("%d:%s" % [si, id]) or _on_the_way(id):
		_nope(who, "Αυτό το έχουμε ήδη!")
		return
	if Ing.wash_needed(rec, id) and not it["washed"]:
		_nope(who, "Πρώτα πλύνε %s!" % d["acc"], "Πήγαινε στη βρύση.")
		return
	if Ing.needs_cut(id) and not it["cut"]:
		_nope(who, "Πρώτα κόψε %s!" % d["acc"], "Πήγαινε στη σανίδα κοπής.")
		return
	if _not_yet(who, si):
		return
	_tell(who, "Βάζω %s %s." % [d["acc"], where])
	var at: Vector3 = World.BOWL_POS
	if vuid != 0:
		at = (items[vuid]["node"] as Node3D).global_position + Vector3(0, 0.05, 0)
	var turn := _round
	var arrive := func():
		if turn != _round:
			return
		if vuid == 0:
			_added(who, id)
		else:
			_added_to_vessel(who, vuid, id)
	var node: RigidBody3D = it["node"]
	node.global_position = _hand_anchor(who) - Vector3(0, it.get("h", 0.1) * 0.5, 0)
	it["busy"] = true
	it["to_bowl"] = true
	if Ing.style(id) == "":
		# Die Hand kippt es hinein, dann ist sie frei; das erste Stück, das ankommt, zählt (_added)
		_event_all("put", at, "%d|%d|%d|%s" % [who, uid, vuid, id])
		return
	_reach_fx(who, at + Vector3(0, 0.2, 0))
	_pour(uid, id, at, arrive)


## Flasche, Streuer oder Glas: über das Gefäß halten, kippen und gießen bzw. schütteln, dann zurückstellen.
func _pour(uid: int, id: String, at: Vector3, arrive: Callable) -> void:
	if Ing.style(id) != "pour":
		_sprinkle(uid, id, at, arrive)
		return
	# läuft auf jedem Gerät für sich (kitchen_fx/giessen.gd); hier entscheidet nur noch arrive
	var giver: int = items[uid]["holder"]
	var fx := Giessen.start(self, giver, uid, at)
	if fx != null:
		fx.arrive = arrive
	if online_role == "host":
		net.send({"ev": ["giessen", _r(at.x), _r(at.y), _r(at.z), "%d|%d" % [giver, uid]]})


## Streuen und aus dem Glas schütten: die Bewegung macht jedes Gerät selbst (kitchen_fx/streuen.gd), hier zählt nur die Zeit.
func _sprinkle(uid: int, id: String, at: Vector3, arrive: Callable) -> void:
	var who: int = items[uid]["holder"]
	var node: Node3D = items[uid]["node"]
	var vessel := 0
	for v in items:
		if at != World.BOWL_POS and Ing.is_vessel(items[v]["id"]) and (items[v]["node"] as Node3D).global_position.distance_to(at) < 0.06:
			vessel = v
	var from := _player_pos(who) - at
	_event_all("sprinkle", at, "%d|%d|%s|%.2f|%d" % [who, uid, id, atan2(from.x, from.z), vessel])
	# man kann schon das Nächste nehmen
	items[uid]["holder"] = 0
	var tw := node.create_tween()
	tw.tween_interval(Sprinkle.ARRIVE[id])
	tw.tween_callback(arrive)
	tw.tween_interval(Sprinkle.GONE - Sprinkle.ARRIVE[id])
	tw.tween_callback(func():
		if items.has(uid):
			_remove_item(uid))


## Unter dem Wasserstrahl waschen (die βρύση muss laufen).
func _wash(who: int, uid: int) -> void:
	if not uid:
		_nope(who, "Πρώτα πάρε ένα υλικό.")
		return
	var it: Dictionary = items[uid]
	if it["busy"]:
		return
	var id: String = it["id"]
	var d: Dictionary = Ing.ITEMS[id]
	if not Ing.WASHABLE.has(id):
		_nope(who, "Αυτό δεν το πλένουμε.")
		return
	if it["washed"]:
		_nope(who, "Είναι ήδη %s!" % Ing.washed_word(id))
		return
	if not world.water_running():
		_nope(who, "Άνοιξε πρώτα τη βρύση!")
		return
	_tell(who, "Πλένω %s." % d["acc"])
	it["busy"] = true
	it["cutting"] = true
	# Bewegung, Wasser und Glanz macht jedes Gerät selbst; am Ende ruft es hier _wash_done
	_event_all("wash", World.WASH_POS, "%d|%d" % [who, uid])


## Fertig gewaschen (nur Host, aus kitchen_fx/waschen.gd).
func _wash_done(who: int, uid: int) -> void:
	var it: Dictionary = items[uid]
	var id: String = it["id"]
	it["washed"] = true
	_restyle(it)
	it["busy"] = false
	it["cutting"] = false
	if not _present(it["holder"]):
		# wer gewaschen hat, ist inzwischen gegangen: das Ding bleibt in der Spüle liegen
		it["holder"] = 0
		_settle(uid, World.WASH_POS + Vector3(0, 0.25, 0))
	if not _mark(Ing.find_step(recipe(), "wash", id), who, id) and _present(it["holder"]):
		_tell(who, "Μπράβο!", _item_hint(it))


## Fertig Gebratenes oder Gebackenes aus Pfanne bzw. Blech auf dem Tisch anrichten.
func _serve(who: int, uid: int) -> void:
	var it: Dictionary = items[uid]
	var rec := recipe()
	var si := Ing.find_step(rec, "serve", "", it["id"])
	if si < 0:
		_nope(who, "%s δεν είναι στη συνταγή." % _cap(Ing.ITEMS[it["id"]]["gr"]), rec["name"])
		return
	if steps.has(str(si)):
		_nope(who, "Αυτό το έχουμε ήδη!")
		return
	if not it["cooked"]:
		var b := _blocking(si)
		_nope(who, "Δεν είναι έτοιμο ακόμα!", ("Πρώτα: %s." % rec["steps"][b]["text"]) if b >= 0 else "")
		return
	_tell(who, "%s." % rec["steps"][si]["text"])
	it["busy"] = true
	_event_all("serve", World.BOWL_POS, "%d|%d" % [who, uid])


## Das Essen ist auf dem Tisch gelandet (nur beim Host, siehe kitchen_fx/anrichten.gd).
func _served(who: int, uid: int) -> void:
	var it: Dictionary = items[uid]
	for id in it["in"]:
		done[id] = who
	it["in"] = {}
	it["cooked"] = false
	it["cook"] = 0.0
	_restyle(it)
	if not _mark(Ing.find_step(recipe(), "serve", "", it["id"]), who):
		_tell(who, "Μπράβο!", _hint())
	_refresh_bowl()


## Mit dem Löffel im Gefäß umrühren.
func _mix(who: int, uid: int) -> void:
	var it: Dictionary = items[uid]
	var rec := recipe()
	var si := Ing.find_step(rec, "mix")
	if steps.has(str(si)):
		_nope(who, "Αυτό το έχουμε ήδη!")
		return
	if mixing.running() or _not_yet(who, si):
		return
	_tell(who, "%s." % rec["steps"][si]["text"])
	it["busy"] = true
	_event_all("mix", World.BOWL_POS, "%d|%d" % [who, uid])


## Fertig gerührt (nur beim Host, siehe kitchen_fx/umruehren.gd). Das Rezept könnte inzwischen gewechselt haben.
func _mixed(who: int) -> void:
	var si := Ing.find_step(recipe(), "mix")
	if si < 0 or steps.has(str(si)) or _blocking(si) >= 0:
		return
	if not _mark(si, who):
		_tell(who, "Μπράβο!", _hint())


## Der Löffel ist wieder frei: zurück in die Hand oder, wenn der Spieler inzwischen weg ist, auf den Tisch.
func _mix_over(uid: int) -> void:
	if not items.has(uid):
		return
	var it: Dictionary = items[uid]
	it["busy"] = false
	if it["holder"] == 0:
		_settle(uid, it["node"].global_position + Vector3(0, 0.2, 0))


## Ein durchgehender Strahl (Wasser im Garten, house.gd; das Gießen in der Küche macht kitchen_fx/giessen.gd): läuft aus der Öffnung nach unten, steht kurz, wird dünner und
## reißt oben ab. Unten, wo er ankommt, breitet sich ein kleiner Fleck aus.
func _pour_stream(at: Vector3, drop: float, color: Color) -> void:
	var mat := Items.mat(Color(color, 0.92))
	mat.roughness = 0.12
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.25
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0075
	cyl.bottom_radius = 0.0045
	cyl.height = 1.0
	cyl.radial_segments = 10
	cyl.rings = 1
	var holder := Node3D.new()
	holder.position = at
	add_child(holder)
	# der Zylinder hängt an der Öffnung: skaliert man den Halter, wächst der Strahl nach unten
	var stream := MeshInstance3D.new()
	stream.mesh = cyl
	stream.material_override = mat
	stream.position.y = -0.5
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(stream)
	holder.scale = Vector3(1.0, 0.001, 1.0)
	var blot := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.03
	disc.bottom_radius = 0.03
	disc.height = 0.004
	disc.radial_segments = 16
	blot.mesh = disc
	blot.material_override = mat
	blot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blot.position = at - Vector3(0, drop - 0.003, 0)
	blot.scale = Vector3(0.01, 1.0, 0.01)
	blot.visible = false
	add_child(blot)
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale:y", drop, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): blot.visible = true)
	tw.tween_property(blot, "scale", Vector3(1.0, 1.0, 1.0), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# leichtes Zittern, solange es läuft
	tw.parallel().tween_method(func(t: float):
		holder.scale.x = 1.0 + sin(t * 40.0) * 0.12
		holder.scale.z = 1.0 + cos(t * 33.0) * 0.12, 0.0, 0.6, 0.6)
	# abreißen: das obere Ende fällt nach unten
	tw.tween_method(func(t: float):
		holder.position = at - Vector3(0, drop * t, 0)
		holder.scale = Vector3(1.0 - t * 0.5, maxf(drop * (1.0 - t), 0.001), 1.0 - t * 0.5), 0.0, 1.0, 0.16)
	tw.tween_callback(holder.queue_free)
	var fade := blot.create_tween()
	fade.tween_interval(1.0)
	fade.tween_property(blot, "scale", Vector3(0.01, 1.0, 0.01), 0.35)
	fade.tween_callback(blot.queue_free)


## Zutat ist im Gericht auf dem Tisch angekommen.
func _added(who: int, id: String) -> void:
	# Rezept könnte inzwischen gewechselt haben
	var si := Ing.find_step(recipe(), "put", id, "dish")
	if si < 0 or done.has(id):
		return
	done[id] = who
	if not put_fx.falling(null, id):
		_refresh_bowl()
	if not _mark(si, who, id):
		_tell(who, "Μπράβο! %s" % _cap(Ing.ITEMS[id]["gr"]), _hint())


## Zutat ist in Pfanne oder Blech angekommen.
func _added_to_vessel(who: int, vuid: int, id: String) -> void:
	if not items.has(vuid):
		return
	var v: Dictionary = items[vuid]
	var si := Ing.find_step(recipe(), "put", id, v["id"])
	if si < 0 or v["in"].has(id):
		return
	v["in"][id] = who
	if not put_fx.falling(v["node"], id):
		_restyle(v)
		_squash(v)
		sfx.play("plop", (v["node"] as Node3D).global_position)
	if not _mark(si, who, id):
		_tell(who, "Μπράβο! %s" % _cap(Ing.ITEMS[id]["gr"]), _hint())


# ---------------------------------------------------------------- Schritte des Rezepts

func _step_done(i: int) -> bool:
	for key in Ing.step_keys(recipe(), i):
		if not steps.has(key):
			return false
	return true


## Erster Schritt, der noch nicht fertig ist (-1: alles fertig).
func _current_step() -> int:
	for i in recipe()["steps"].size():
		if not _step_done(i):
			return i
	return -1


## Welcher frühere Schritt mit demselben Gefäß noch fehlt (-1: keiner, Schritt i ist an der Reihe).
func _blocking(i: int) -> int:
	var all: Array = recipe()["steps"]
	var mine := Ing.targets(all[i])
	for j in i:
		if _step_done(j):
			continue
		for t in Ing.targets(all[j]):
			if mine.has(t):
				return j
	return -1


## Sagt, was zuerst kommt, wenn Schritt i noch nicht an der Reihe ist.
func _not_yet(who: int, i: int) -> bool:
	var b := _blocking(i)
	if b < 0:
		return false
	_nope(who, "Όχι ακόμα!", "Πρώτα: %s.%s" % [recipe()["steps"][b]["text"], _where(recipe()["steps"][b])])
	return true


## Pfanne/Blech für diesen Schritt noch im Schrank? Dann sagen, wo sie sind.
func _where(step: Dictionary) -> String:
	for id in Ing.targets(step):
		if Ing.is_vessel(id) and not items.values().any(func(it): return it["id"] == id):
			return " %s είναι στο ντουλάπι." % _cap(Ing.ITEMS[id]["gr"])
	return ""


## Was als Nächstes auf der Rezeptkarte steht.
func _hint() -> String:
	var i := _current_step()
	if i < 0:
		return ""
	var step: Dictionary = recipe()["steps"][i]
	return "Τώρα: %s.%s" % [step["text"], _where(step)]


## Was mit diesem Ding als Nächstes zu tun ist (wenn es zum Rezept gehört).
func _item_hint(it: Dictionary) -> String:
	var rec := recipe()
	var id: String = it["id"]
	var d: Dictionary = Ing.ITEMS[id]
	if Ing.is_vessel(id):
		# der nächste offene Schritt mit dieser Pfanne bzw. diesem Blech
		for i in rec["steps"].size():
			if Ing.targets(rec["steps"][i]).has(id) and not _step_done(i):
				return "%s." % rec["steps"][i]["text"]
		return ""
	var goes := Ing.goes_to(rec, id)
	if goes == "" or steps.has("%d:%s" % [Ing.find_step(rec, "put", id), id]):
		return ""
	if Ing.wash_needed(rec, id) and not it["washed"]:
		return "Πλύνε %s." % d["acc"]
	if Ing.needs_cut(id) and not it["cut"]:
		return "Κόψε %s." % d["acc"]
	return "Βάλε %s %s.%s" % [d["acc"], Ing.in_phrase(rec, goes), _where({"do": "put", "to": goes})]


## Schritt i (bzw. darin die Zutat item) ist erledigt. Ergebnis: Ist damit das ganze Rezept fertig?
func _mark(i: int, who: int, item := "") -> bool:
	if i < 0:
		return false
	var rec := recipe()
	var key := ("%d:%s" % [i, item]) if item != "" else str(i)
	if steps.has(key) or not Ing.step_keys(rec, i).has(key):
		return false
	steps[key] = who
	if item != "":
		# Was davor mit dieser Zutat zu tun war, gilt damit auch als getan (lag z. B. schon geschnitten herum)
		for j in i:
			var early: Dictionary = rec["steps"][j]
			if early["do"] in ["wash", "cut"] and (early["items"] as Array).has(item):
				if not steps.has("%d:%s" % [j, item]):
					steps["%d:%s" % [j, item]] = who
	_refresh_steps()
	if steps.size() < Ing.all_keys(rec).size():
		return false
	_refresh_bowl()
	var opened: String = house.recipe_finished()
	if opened != "":
		get_tree().create_timer(4.9).timeout.connect(func():
			_tell(0, "Η πόρτα για %s είναι ανοιχτή!" % Rooms.ROOMS[opened]["acc"], "Κάποιος σε χρειάζεται εκεί!"))
	var result := _result_text()
	feier.dish(result)
	if online_role == "host":
		net.send({"party": result if result != "" else true})
	return true


## Rezeptkarte nachziehen; bei jedem neuen Häkchen klingelt es.
func _refresh_steps() -> void:
	_refresh_card()
	if steps.size() > _steps_count:
		sfx.play("good", Vector3.INF, 0.0)
	_steps_count = steps.size()


## Ist das Gericht gar (angerichtet) bzw. ganz fertig? Dann sieht es gebacken/getoastet aus.
func _dish_finished() -> bool:
	var rec := recipe()
	var si := Ing.find_step(rec, "serve")
	return steps.has(str(si)) if si >= 0 else steps.size() == Ing.all_keys(rec).size()


## Herd und Ofen (nur beim Host): Pfanne/Blech an ihrem Platz abhaken und garen, solange es heiß ist.
func _cook_tick(delta: float) -> void:
	var rec := recipe()
	var all: Array = rec["steps"]
	for uid in items:
		var it: Dictionary = items[uid]
		if not Ing.is_vessel(it["id"]):
			continue
		it["cooking"] = false
		if it["holder"] != 0 or it["busy"]:
			continue
		var station := World.station_at((it["node"] as Node3D).global_position)
		if station == "":
			continue
		for i in all.size():
			var step: Dictionary = all[i]
			if step.get("tool", "") != it["id"] or step.get("at", "") != station or steps.has(str(i)) or _blocking(i) >= 0:
				continue
			if step["do"] == "set":
				_mark(i, int(it.get("by", my_id)))
			elif step["do"] == "cook" and world.is_on(station) and (station != "oven" or world.oven_closed()):
				it["cooking"] = true
				it["cook"] = minf(it["cook"] + delta / float(cook_seconds[station]), 1.0)
				if it["cook"] >= 1.0:
					it["cooking"] = false
					it["cooked"] = true
					_restyle(it)
					if not _mark(i, int(_switch_by.get(station, it.get("by", my_id)))):
						_tell(0, step["ready"], _hint())
			break


func _on_the_way(id: String) -> bool:
	for uid in items:
		if items[uid]["id"] == id and items[uid].get("to_bowl", false):
			return true
	return false


## Bewegung in einem Bogen, wie von einer Hand getragen.
func _arc(tw: Tween, node: Node3D, from: Vector3, to: Vector3, seconds: float, height: float) -> void:
	tw.tween_method(func(t: float):
		node.global_position = from.lerp(to, t) + Vector3(0, sin(t * PI) * height, 0), 0.0, 1.0, seconds) \
		.set_trans(Tween.TRANS_SINE)


func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


## Von vorn (nur wer die Küche leitet): erst nachfragen, beim zweiten Drücken alles zurücksetzen.
## Ein versehentlicher Tipp auf den Knopf räumt so nicht die ganze Küche leer.
func _ask_reset() -> void:
	if online_role == "client" or _blocked():
		return
	var now := Time.get_ticks_msec()
	if now - _reset_asked < 3500:
		_reset_asked = -100000
		reset()
		_tell(0, "Όλα από την αρχή!")
	else:
		_reset_asked = now
		hud.say("Όλα από την αρχή;", "Πάτησε ξανά.")


func reset() -> void:
	put_fx.cancel()
	feier.stop_dish()
	feier.next()
	_round += 1
	serving.cancel()
	_clear_items()
	rack.fill(0)
	done.clear()
	steps.clear()
	_refresh_bowl()
	_refresh_steps()
	for i in world.doors.size():
		world.set_door(i, false)
	tug = {}
	house.reset()


func _drop_items_of(who: int) -> void:
	if not tug.is_empty() and who in [tug["taker"], tug["holder"]]:
		tug = {}
	var uid := held_by(who)
	if uid:
		var it: Dictionary = items[uid]
		if not it["busy"]:
			var at: Vector3 = it["node"].global_position
			_set_down(uid, _rest_point(uid, at + Vector3(0, 0.5, 0), at), 0.35, 0.0)
		elif not it.get("cutting", false):
			# (beim Schneiden legt das Ende des Schneidens es aufs Brett, siehe _cut)
			it["holder"] = 0


## Meldung „das geht (so) nicht“: wie _tell, dazu ein freundlicher tiefer Ton bei dem, den es betrifft.
func _nope(who: int, text: String, sub := "") -> void:
	_tell(who, text, sub)
	if who == my_id or who == 0:
		sfx.play("nope")
	elif online_role == "host":
		net.send({"ev": ["nope", 0, 0, 0, ""]}, who)


## Etwas, das alle sehen und hören sollen (Schneiden): beim Host und bei allen Mitspielenden.
func _event_all(what: String, at: Vector3, extra := "") -> void:
	_event(what, at, extra)
	if online_role == "host":
		net.send({"ev": [what, _r(at.x), _r(at.y), _r(at.z), extra]})


func _event(what: String, at: Vector3, extra: String) -> void:
	match what:
		"nope":
			sfx.play("nope")
		"give", "tugwin":
			geben.event(what, extra)
		"chop":
			_chop_fx(at, extra)
		"put":
			var e := extra.split("|")
			if e.size() == 4 and Ing.ITEMS.has(e[3]):
				put_fx.start(int(e[0]), int(e[1]), int(e[2]), e[3])
		"oven":
			ofen.slide_sound(at)
		"throw":
			sfx.play("throw", at)
			if extra != "":
				# wer wirft; bei einem Ball dahinter seine ganze Bahn
				var p := extra.split("|", true, 1)
				holding.swing(int(p[0]), holding._in_hand(int(p[0])))
				if p.size() > 1:
					_start_ball(int(p[0]), p[1])
		"land":
			sfx.play("put", at)
		"break":
			sfx.play("break", at)
			var p := (extra + "|0|0").split("|")
			_shards(at, float(p[0]), Vector3(float(p[1]), 0, float(p[2])))
		"giessen":
			var p := (extra + "|0").split("|")
			Giessen.start(self, int(p[0]), int(p[1]), at)
		"sprinkle":
			Sprinkle.play(self, at, extra)
		"wash":
			wash_fx.start(int(extra.get_slice("|", 0)), int(extra.get_slice("|", 1)))
		"rattle":
			var p := extra.split("|")
			if p.size() == 2 and int(p[0]) >= 0 and int(p[0]) < world.doors.size() and (online_role != "client" or int(p[1]) != my_id):
				if online_role == "client":
					holding.open_door(int(p[1]), int(p[0]))
				doors_fx.rattle(int(p[0]), int(p[1]))
		"mix":
			put_fx.hurry()
			mixing.begin(int(extra.get_slice("|", 0)), int(extra.get_slice("|", 1)))
		"serve":
			serving.begin(int(extra.get_slice("|", 0)), int(extra.get_slice("|", 1)))
		"act":
			house.act(extra)
		"switch":
			sfx.play("tap" if extra.begins_with("shower") or extra.begins_with("tap") else
				(("door_open" if extra.ends_with("1") else "door_close") if extra.begins_with("wardrobe") or extra.begins_with("window") else "ui"), at)
		"tick":
			sfx.play("tap", at)
		"apple":
			house.tree.shake(extra)
		"squeeze":
			sfx.play("plop", at)
		"bear":
			var b := (extra + "|||").split("|")
			house.teddy.found(b[0], int(b[1]), int(b[2]), int(b[3]))
		"found":
			sfx.play("done", Vector3.INF, 0.0)
			feier.confetti(at + Vector3(0, 0.1, 0), 36, 0.7)
		"puzzle_hold":
			house.puzzle_held(extra)


## Griechische Meldung unten auf dem Bildschirm: Hauptsatz und (kleiner) zweite Zeile. who = 0: an alle.
func _tell(who: int, text: String, sub := "") -> void:
	if who == my_id or who == 0:
		hud.say(text, sub)
	if online_role == "host" and who != my_id:
		net.send({"say": [text, sub]}, who)


## Die Hand von `who` bleibt an diesem Ding, bis `seconds` um sind – bei allen, auch wenn es schon losgelassen ist
## (holder = 0). Solange es noch jemandem gehört, geschieht das von selbst. Mehr dazu: holding.gd, docs/animationen.md
func guide_all(who: int, uid: int, seconds: float) -> void:
	holding.guide_item(who, uid, seconds)
	if online_role == "host":
		net.send({"guide": [who, uid, _r(seconds)]})


func _reach_fx(who: int, point: Vector3) -> void:
	_show_reach(who, point)
	if online_role == "host":
		net.send({"reach": [who, point.x, point.y, point.z]})


func _show_reach(who: int, point: Vector3) -> void:
	if who == my_id:
		# mit der Fernbedienung zeigt und drückt man, statt nach dem Fernseher zu greifen
		var mine := held_by(my_id)
		if mine and items[mine]["id"] == "tilekontrol" and house.is_tv(point):
			player.kick(Vector3(-0.45, 0.75, -1.3))
		else:
			player.reach(point, 0.35)
	elif peers.has(who) and not books.puzzle.visible:   # ganz nah am Puzzle würde der Arm alles verdecken, dort zeigt es der farbige Rand
		peers[who]["reach"] = point
		peers[who]["reach_time"] = 0.5


# ---------------------------------------------------------------- Dinge

func _create_item(uid: int, id: String, cut: bool) -> void:
	var body := RigidBody3D.new()
	body.mass = 0.2
	body.collision_layer = 0
	body.collision_mask = 3
	body.continuous_cd = true
	body.linear_damp = 0.3
	body.angular_damp = 2.0
	body.freeze = true
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	var material := PhysicsMaterial.new()
	material.friction = 0.9
	material.bounce = 0.15
	body.physics_material_override = material
	body.set_meta("kind", "loose")
	body.set_meta("uid", uid)
	body.set_meta("label", Ing.ITEMS[id]["gr"])
	body.add_to_group("aim")
	var visual := Items.visual(id, cut)
	body.add_child(visual)
	var size := Items.bounds(visual, Transform3D()).size.max(Vector3.ONE * 0.07)
	if house != null:
		house.decorate(id, visual)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position.y = size.y / 2.0
	body.add_child(cs)
	add_child(body)
	items[uid] = {"node": body, "id": id, "cut": cut, "holder": 0, "busy": false, "visual": visual, "h": size.y,
		"w": maxf(size.x, size.z), "on": 0, "grab": 1.0, "was_held": false, "was_loose": true,
		"washed": false, "cooked": false, "cook": 0.0, "cooking": false, "in": {}, "by": 0}


func _set_cut(it: Dictionary, cut: bool) -> void:
	it["cut"] = cut
	_restyle(it)


## Aussehen und Wort neu aufbauen: geschnitten, gewaschen (steht im Wort), Inhalt von Pfanne oder Blech.
func _restyle(it: Dictionary) -> void:
	var id: String = it["id"]
	# Lage und Größe in der Hand bleiben (sonst ist es ein Bild lang größer)
	var was: Transform3D = (it["visual"] as Node3D).transform
	var old: Node3D = it["visual"]
	old.queue_free()
	var visual := Items.visual(id, it["cut"])
	visual.transform = was
	visual.scale = Vector3.ONE * float(it.get("vs", 1.0))   # nicht mitten im Nachfedern stehen bleiben (_squash)
	it["visual"] = visual
	it["node"].add_child(visual)
	if house != null:
		house.decorate(id, visual)
	var word: String = Ing.ITEMS[id]["gr"]
	if it["cut"]:
		word += " · " + Ing.cut_word(id)
	elif it["washed"]:
		word += " · " + Ing.washed_word(id)
	if Ing.is_vessel(id):
		var inside: Node3D = herd.food(it) if id == "tigani" else Dish.in_vessel(id, put_fx.shown(it["node"], it["in"]), it["cooked"])
		inside.name = "inside"   # so findet es anrichten.gd
		if id != "tigani":
			inside.position.y = 0.004
		visual.add_child(inside)
	aim_word.rebuilt(old, visual)
	(it["node"] as Node).set_meta("label", word)
	if wash_fx != null:
		wash_fx.dress(it)


## Liegt das Ding frei herum (anklickbar)? Es bleibt immer eingefroren: keine Physik, kein Zittern.
func _set_loose(it: Dictionary, loose: bool) -> void:
	var node: RigidBody3D = it["node"]
	node.freeze = true
	node.collision_layer = 2 if loose else 0


func _remove_item(uid: int) -> void:
	var wait = items[uid].get("wait")
	if wait != null and is_instance_valid(wait):
		# „Περίμενε…“ gehört der Küche, nicht dem Ding
		(wait as Node).queue_free()
	items[uid]["node"].queue_free()
	items.erase(uid)
	# ein weggeräumter Teller steht wieder im Gestell (ein zerbrochener nicht, siehe _landed)
	var slot := rack.find(uid)
	if slot >= 0:
		rack[slot] = 0


func _clear_items() -> void:
	put_fx.cancel()
	mixing.cancel()
	serving.cancel()
	for uid in items.keys():
		_remove_item(uid)


func _refresh_bowl() -> void:
	for child in bowl_contents.get_children():
		bowl_contents.remove_child(child)
		child.queue_free()
	var rec := recipe()
	var on_plate: bool = rec["dish"] == "plate"
	bowl_contents.position = World.BOWL_POS + Vector3(0, -0.037 if on_plate else -0.03, 0)
	if done.size() < (rec["items"] as Array).size():
		mixing.cancel()
	bowl_contents.rotation.y = serving.yaw
	var shown := put_fx.shown(null, done)
	bowl_contents.add_child(Dish.build(rec, shown, _dish_finished()))
	if shown.size() > _done_count and not put_fx.quiet and not serving.active():
		# etwas ist dazugekommen: das Gericht federt kurz und es plumpst (Gestreutes ist leicht und liegt schon)
		var style := Ing.style(shown.keys()[-1])
		var soft: float = {"shake": 0.0, "scoop": 0.25}.get(style, 1.0)
		bowl_contents.scale = Vector3.ONE.lerp(Vector3(1.12, 0.78, 1.12), soft)
		var tw := bowl_contents.create_tween()
		tw.tween_property(bowl_contents, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		if soft > 0.0:
			sfx.play("plop", World.BOWL_POS)
		_bits(World.BOWL_POS + Vector3(0, 0.08, 0), UIIcons.SUN, 9, 1.3)
	_done_count = shown.size()


# ---------------------------------------------------------------- Mitspielende

func _peer(id: int) -> Dictionary:
	if not peers.has(id):
		var look := _look_of(id)
		var scout := Scout.new(look)
		add_child(scout)
		# zum Anklicken: geben, nehmen, Hallo sagen (blockiert niemanden beim Gehen)
		var body := StaticBody3D.new()
		body.collision_layer = PEER_LAYER
		body.collision_mask = 0
		body.set_meta("kind", "player")
		body.set_meta("peer", id)
		body.add_to_group("aim")
		body.set_meta("label", People.word(look["name"]))
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.36
		cap.height = 1.75
		cs.shape = cap
		cs.position.y = 0.88
		body.add_child(cs)
		scout.add_child(body)
		peers[id] = {"pos": Vector3(0, 0, 2.2), "yaw": 0.0, "scout": scout, "reach": Vector3.ZERO, "reach_time": 0.0,
			"body": body}
		geben.add_person(id, People.word(look["name"]))
		scout.position = peers[id]["pos"]
	return peers[id]


func _remove_peer(id: int) -> void:
	if peers.has(id):
		peers[id]["scout"].queue_free()
		peers.erase(id)


# ---------------------------------------------------------------- Aussehen und Namen

func _load_my_look() -> void:
	my_look = People.clean(People.load_mine(), my_id)
	looks[my_id] = my_look
	player.set_look(People.color_of(my_look), Scout.OUTFIT_COLORS[int(my_look["outfit"]) % Scout.OUTFIT_COLORS.size()])


func _look_of(id: int) -> Dictionary:
	return looks[id] if looks.has(id) else People.default_look(id)


func _name_i(id: int) -> int:
	return int(_look_of(id)["name"])


func open_wardrobe() -> void:
	if wardrobe.is_open:
		return
	hud.close_emotes()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	wardrobe.open(my_look)


func _on_look_saved(look: Dictionary) -> void:
	People.save_mine(look)
	_load_my_look()
	if online_role == "host":
		_send_looks()
	elif online_role == "client":
		net.send({"look": my_look}, 1)
	_refresh_steps()


## Maus wieder einfangen (nach Menüs auf dem Bildschirm), außer auf Touch-Geräten.
func _recapture() -> void:
	if not _blocked() and not touch.active() and not hud.emotes_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Host: allen das Aussehen aller schicken (nach Beitritt, Abschied oder Änderung).
func _send_looks() -> void:
	if online_role != "host" or not net.online():
		return
	var d := {}
	for id in looks:
		d[str(id)] = looks[id]
	net.send({"looks": d})


func _apply_peer_look(id: int) -> void:
	if not peers.has(id):
		return
	var look := _look_of(id)
	var scout: Scout = peers[id]["scout"]
	scout.set_look_data(look)
	scout.apply_look()
	var tag := scout.get_node_or_null("NameTag") as Label3D
	if tag:
		tag.text = People.word(look["name"])
	(peers[id]["body"] as Node).set_meta("label", People.word(look["name"]))


## Für die Rezeptkarte: id -> Name und Farbe
func _people_info() -> Dictionary:
	var info := {}
	for id in looks:
		info[id] = {"name": People.word(looks[id]["name"]), "color": People.color_of(looks[id])}
	return info


# ---------------------------------------------------------------- Miteinander

func _present(id: int) -> bool:
	return id == my_id or peers.has(id)


## Auf eine andere Figur geklickt: geben, wegnehmen oder Hallo sagen.
func _with_player(who: int, target: int) -> void:
	if target == who or not _present(target) or not _present(who):
		return
	if _player_pos(who).distance_to(_player_pos(target)) > PLAYER_REACH:
		_nope(who, "Πήγαινε πιο κοντά!")
		return
	var mine := held_by(who)
	var theirs := held_by(target)
	var me := _name_i(who)
	var them := _name_i(target)
	if mine == 0 and theirs != 0:
		var it: Dictionary = items[theirs]
		if it["busy"]:
			return
		var since: int = Time.get_ticks_msec() - int(it.get("got_ms", 0))
		if since < 600 and it.get("gave", 0) == who:
			# doppelt geklickt beim Geben
			return
		if since < STEAL_GUARD_MS:
			_nope(who, "Περίμενε λίγο!", "%s μόλις το πήρε." % People.cap(People.nom(them)))
			return
		if not tug.is_empty():
			_nope(who, "Περίμενε λίγο!")
			return
		# nicht einfach weg: beide ziehen daran, wer schneller drückt, bekommt es
		tug = {"uid": theirs, "taker": who, "holder": target, "v": 0.0, "t": 0.0, "last": {}, "n": [0, 0]}
		var what: String = Ing.ITEMS[it["id"]]["acc"]
		_tell(who, "Τράβα!", "%s κρατάει γερά %s." % [People.cap(People.nom(them)), what])
		_tell(target, "Τράβα!", "%s σου τραβάει %s!" % [People.cap(People.nom(me)), what])
		_pull(who)
	elif mine != 0 and theirs == 0:
		var it: Dictionary = items[mine]
		if it["busy"]:
			return
		_event_all("give", _player_pos(target), "%d|%d|%d" % [who, target, mine])
		_hold(target, mine)
		it["gave"] = who
		var what: String = Ing.ITEMS[it["id"]]["acc"]
		_tell(who, "Δίνω %s %s." % [what, People.to(them)])
		_tell(target, "%s σου δίνει %s." % [People.cap(People.nom(me)), what])
	elif mine == 0 and theirs == 0:
		_emote_all(who, "wave", target)
		_tell(who, "Γεια σου, %s!" % People.voc(them))
		_tell(target, "%s σου λέει γεια!" % People.cap(People.nom(me)))
	else:
		_reach_fx(who, _player_pos(target) + Vector3(0, 1.0, 0))
		_nope(who, "%s κρατάει ήδη κάτι." % People.cap(People.nom(them)))


## Einmal ziehen (Klick, Tipp oder Leertaste)
func _pull(who: int) -> void:
	if tug.is_empty() or not who in [tug["taker"], tug["holder"]]:
		return
	var now := Time.get_ticks_msec()
	if now - int(tug["last"].get(who, -1000)) < 90:
		return
	tug["last"][who] = now
	tug["n"][0 if who == tug["taker"] else 1] += 1
	tug["v"] = clampf(float(tug["v"]) + (PULL if who == tug["taker"] else -PULL), -1.0, 1.0)


## Läuft das Tauziehen noch, und wer hat gewonnen? (nur Host)
func _tug_tick(delta: float) -> void:
	if tug.is_empty():
		return
	var uid: int = tug["uid"]
	var taker: int = tug["taker"]
	var holder: int = tug["holder"]
	if not items.has(uid) or items[uid]["holder"] != holder or items[uid]["busy"] or not _present(taker) or held_by(taker) != 0:
		tug = {}
		return
	tug["t"] = float(tug["t"]) + delta
	var v: float = tug["v"]
	var far := _player_pos(taker).distance_to(_player_pos(holder)) > TUG_REACH
	if absf(v) < 0.999 and float(tug["t"]) < TUG_SECONDS and not far:
		return
	tug = {}
	var what: String = Ing.ITEMS[items[uid]["id"]]["acc"]
	if v > 0.0 and not far:
		_event_all("tugwin", _player_pos(taker), "%d|%d|%d" % [taker, holder, uid])
		_hold(taker, uid)
		_tell(taker, "Παίρνω %s από %s!" % [what, People.acc(_name_i(holder))])
		_tell(holder, "%s σου πήρε %s!" % [People.cap(People.nom(_name_i(taker))), what])
	else:
		_event_all("tugwin", _player_pos(holder), "%d|%d|%d" % [holder, taker, uid])
		items[uid]["got_ms"] = Time.get_ticks_msec()
		_tell(holder, "Μπράβο! Κρατάς ακόμα %s!" % what)
		_tell(taker, "%s κρατάει ακόμα %s." % [People.cap(People.nom(_name_i(holder))), what])


## to: wen er damit meint (0 = alle); dessen Figur schaut her und nickt
func _emote_all(who: int, id: String, to := 0) -> void:
	_show_emote(who, id, to)
	if online_role == "host":
		net.send({"emote": [who, id], "to": to})


## Emote sichtbar machen: die Figur bewegt sich, über dem Kopf steht der Satz.
func _show_emote(who: int, id: String, to := 0) -> void:
	var phrase := ""
	for e in EMOTES:
		if e[0] == id:
			phrase = e[1]
	if phrase == "":
		return
	sfx.play("emote", _player_pos(who) + Vector3(0, 1.5, 0))
	if who == my_id:
		hud.say(phrase)
	if who == my_id or peers.has(who):
		geben.emote(who, id, phrase)
		if to != 0 and _present(to):
			geben.greeted(to, who)


# ---------------------------------------------------------------- Wettkampf

func _set_mode(on: bool) -> void:
	competitive = on
	feier.next()
	if on:
		_round += 1
		serving.cancel()
		put_fx.cancel()
		done.clear()
		steps.clear()
		for uid in items:
			var it: Dictionary = items[uid]
			if Ing.is_vessel(it["id"]):
				it["in"] = {}
				it["cooked"] = false
				it["cook"] = 0.0
				_restyle(it)
	_refresh_bowl()
	_refresh_steps()
	if on:
		_tell(0, "Αγώνας!", "Ποιος βάζει τα περισσότερα υλικά;")
	else:
		_tell(0, "Μαγειρεύουμε μαζί!")


## Wer hat wie viele Zutaten hineingetan und wie viele Schritte erledigt? who -> [Zutaten, Schritte]
func scores(from := steps, rec := recipe()) -> Dictionary:
	var out := {}
	for key in from:
		var who: int = from[key]
		var got: Array = out.get(who, [0, 0])
		got[1] += 1
		var i := int(str(key).split(":")[0])
		if not rec.is_empty() and i < rec["steps"].size() and rec["steps"][i]["do"] == "put":
			got[0] += 1
		out[who] = got
	return out


static func _amount(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]


## Punktestand auf der Karte: in der Küche zählen die Zutaten jedes Kindes, bei den Aufträgen die Schritte.
func _score_text(from: Dictionary, rec: Dictionary) -> String:
	var sc := scores(from, rec)
	var who := sc.keys()
	who.sort_custom(func(a, b): return sc[a] > sc[b])
	return "\n".join(PackedStringArray(who.map(func(id):
		return "%s: %s" % [People.word(_look_of(id)["name"]), _amount(sc[id][0], "υλικό", "υλικά") if not rec.is_empty() \
			else _amount(sc[id][1], "βήμα", "βήματα")])))


## Wer vorn liegt (bei Gleichstand mehrere)
func winners() -> Array:
	var sc := scores()
	var best := [0, 0]
	for who in sc:
		if sc[who] > best:
			best = sc[who]
	return sc.keys().filter(func(who): return sc[who] == best)


## Ergebnis des Wettkampfs, wenn das Gericht fertig ist („Κερδίζει η Γάτα με 4 υλικά!“). Bei gleich vielen Zutaten
## entscheiden die übrigen Schritte.
func _result_text() -> String:
	if not competitive:
		return ""
	var sc := scores()
	if sc.is_empty():
		return ""
	var first := winners()
	var names := first.map(func(who): return People.nom(_name_i(who)))
	var amount := _amount(sc[first[0]][0], "υλικό", "υλικά")
	if names.size() == 1:
		return "Κερδίζει %s με %s!" % [names[0], amount]
	var joined := ", ".join(PackedStringArray(names.slice(0, -1))) + " και " + str(names[-1])
	return "Ισοπαλία! %s με %s." % [People.cap(joined), amount]


# ---------------------------------------------------------------- Touch: was der große Knopf gerade tut

func _context(kind: String, hit: Dictionary) -> Dictionary:
	var held := held_by(my_id)
	var held_id: String = items[held]["id"] if held else ""
	match kind:
		"source":
			return {"icon": UIIcons.icon(str(hit.collider.get_meta("id", ""))), "verb": "παίρνω"}
		"loose":
			var uid := int(hit.collider.get_meta("uid", 0))
			if _goes_into(uid):
				return {"icon": UIIcons.icon(held_id), "verb": "βάζω"}
			return {"icon": UIIcons.icon(items[uid]["id"]) if items.has(uid) else null, "verb": "παίρνω"}
		"door":
			var i := int(hit.collider.get_meta("door", 0))
			var open: bool = i < world.doors.size() and world.doors[i]["is_open"]
			if i < world.doors.size() and world.doors[i].has("switch"):
				return {"icon": null, "verb": "σβήνω" if open else "ανάβω"}
			return {"icon": null, "verb": "κλείνω" if open else "ανοίγω"}
		"cutboard":
			return {"icon": UIIcons.icon("maxairi"), "verb": "κόβω"}
		"sink":
			return {"icon": UIIcons.icon(held_id) if held_id != "" else null, "verb": "πλένω"}
		"station":
			return {"icon": UIIcons.icon(held_id), "verb": "βάζω"} if held_id != "" else {}
		"bowl":
			if held_id == "koutali" and Ing.find_step(recipe(), "mix") >= 0:
				return {"icon": UIIcons.icon(held_id), "verb": "ανακατεύω"}
			return {"icon": UIIcons.icon(held_id) if held_id != "" else UIIcons.icon("bol"), "verb": "βάζω"}
		"player":
			var other := held_by(int(hit.collider.get_meta("peer", 0)))
			if held:
				return {"icon": UIIcons.icon(held_id), "verb": "δίνω"}
			if other:
				return {"icon": UIIcons.icon(items[other]["id"]), "verb": "παίρνω"}
			return {"icon": null, "verb": "γεια!"}
		"use":
			return {"icon": UIIcons.icon(held_id) if held_id != "" else UIIcons.icon(str(hit.collider.get_meta("id", ""))),
				"verb": house.verb(hit.collider, held_id)}
	return {}


func _player_pos(who: int) -> Vector3:
	if who == my_id or not peers.has(who):
		return player.global_position
	return peers[who]["pos"]


## Wo die rechte Hand eines Spielers gerade ist.
func _hand_anchor(who: int) -> Vector3:
	# hat sie etwas, dann dessen Mitte: so springt nichts, wenn ein Handgriff das Ding übernimmt
	var uid := held_by(who)
	if uid:
		return (items[uid]["node"] as Node3D).global_position + Vector3(0, items[uid]["h"] * 0.5, 0)
	if who == my_id or not peers.has(who):
		return player.grip_point()
	var scout: Scout = peers[who]["scout"]
	return (scout._arms[1][2] as Node3D).global_position + Vector3(0, -0.1, 0)


## Figuren weichen aus, aber man kann durch sie hindurchgehen: steckt die eigene Nase in ihrem Kopf, sähe man nur eine gelbe Fläche.
func hide_in_face(scout: Scout, seen: bool) -> void:
	if seen:
		var d: float = player.camera.global_position.distance_to(scout.body_point(Vector3(0, 1.27, 0), "head"))
		seen = d > (0.56 if scout.visible else 0.64)
	scout.visible = seen


func _before_draw() -> void:
	if holding != null and is_instance_valid(player):
		holding.refresh()


func _process(delta: float) -> void:
	player.controls_enabled = not _blocked()
	hud.overlay = wardrobe.is_open or books.is_open
	hud.set_key_mode(player.key_mode and not touch.active())
	touch.paused = _blocked()
	var was_here: String = house.here
	house.tick(delta)
	if house.here != was_here:
		_show_card()
		if not hud.menu.visible:
			hud.say(People.cap(Rooms.ROOMS[house.here]["gr"]))
	for id in peers:
		var scout: Scout = peers[id]["scout"]
		hide_in_face(scout, house.sees(scout.position))
		peers[id]["reach_time"] -= delta
	geben.people(delta)

	held_label.visible = false
	var mine := held_by(my_id)
	player.holding = mine != 0 and not items[mine]["busy"]
	if online_role != "client":
		_cook_tick(delta)
		_tug_tick(delta)
	for i in mini(rack.size(), world.rack_plates.size()):
		world.rack_plates[i].visible = rack[i] == 0
	# Was es nur einmal gibt (Pfanne, Blech, alles in den anderen Räumen): ist es draußen, ist sein Platz leer
	var outside := {}
	for uid in items:
		outside[items[uid]["id"]] = true
	for key in house.npcs:
		outside[house.npcs[key]["held"]] = true
	for id in _single_ids():
		var out: bool = outside.has(id) or house.placed(id)
		if out == _source_out.get(id, not out):
			continue
		_source_out[id] = out
		(source_looks[id] as Node3D).visible = not out
		(sources[id] as StaticBody3D).collision_layer = 0 if out else 2
		if source_grabs.has(id):
			(source_grabs[id] as StaticBody3D).collision_layer = 0 if out else World.L_DOOR
	ofen.tick(delta)
	mixing.tick(delta)
	serving.tick(delta)
	var my_held := ""
	wash_fx.tick(delta)
	for uid in items:
		var it: Dictionary = items[uid]
		if it.has("fly"):
			_fly_ball(uid, delta)
		var held: bool = it["holder"] != 0 and not it["busy"]
		# Was in einer Schublade liegt, fährt mit ihr mit
		var carrier = it.get("carrier")
		if carrier != null and not held and not it["busy"]:
			if is_instance_valid(carrier):
				it["node"].global_position = (carrier as Node3D).to_global(it["carrier_at"])
			else:
				it["carrier"] = null
		if held and (not it["was_held"] or it.get("shown_holder", 0) != it["holder"]):
			sfx.play("pick", it["node"].global_position)
		var loose: bool = it["holder"] == 0 and not it["busy"]
		if loose and not it["was_loose"]:
			sfx.play("put", it["node"].global_position)
		it["was_loose"] = loose
		holding.move(uid, it, delta)
		geben.item(uid, it)
		it["was_held"] = held
		it["shown_holder"] = it["holder"]
		if held:
			if it["holder"] == my_id:
				my_held = it["id"]
		if held and house.fx_pose.has(it["id"]):
			(it["node"] as Node3D).global_transform = house.fx_pose[it["id"]].call((it["node"] as Node3D).global_transform, it)
		var elsewhere: bool = house.fx_hides.has(it["id"]) and int(it["holder"]) == 0
		(it["node"] as Node3D).visible = house.sees((it["node"] as Node3D).global_position) and not elsewhere
		if loose:
			# was eine Animation gerade woanders zeigt, lässt sich hier nicht anklicken
			(it["node"] as RigidBody3D).collision_layer = 0 if elsewhere else 2

	holding.hands(delta)
	player.set_outside(house.here == "garden")
	hud.set_held(my_held, Ing.ITEMS[my_held]["gr"] if my_held != "" else "")
	touch.set_held(UIIcons.icon(my_held) if my_held != "" else null)
	var bath: Dictionary = house.state["bathroom"]
	# zu hören im eigenen Raum und nebenan im Wohnzimmer (nicht im Garten); wer in der Küche steht, hört ihren Hahn
	if (int(bath["tap"]) == 1 or int(bath["shower"]) == 1) and house.here != "kitchen":
		sfx.set_water(house.here in ["bathroom", "living"], Rooms.center("bathroom"))
	else:
		sfx.set_water(world.water_running() and house.here in ["kitchen", "living"], World.TAP_POS)
	_aim_stream()
	if not tug.is_empty() and my_id in [tug["taker"], tug["holder"]]:
		var them: int = tug["holder"] if tug["taker"] == my_id else tug["taker"]
		hud.set_tug(float(tug["v"]) * (1.0 if tug["taker"] == my_id else -1.0), People.word(_look_of(them)["name"]))
	else:
		hud.set_tug(INF, "")
	sfx.set_radio(int(house.state["living"]["radio"]) == 1, house.rooms["living"].to_global(house.rooms["living"].spots["radio"]))
	herd.tick(delta)
	sfx.set_sizzle(herd.sizzle > 0.02 and house.here in ["kitchen", "living"], herd.pan_at, herd.sizzle)
	_sync(delta)


## Quellen, die es nur einmal gibt (einmal ausgesucht statt jedes Bild)
func _single_ids() -> Array:
	if _source_count != source_looks.size():
		_source_count = source_looks.size()
		_singles = source_looks.keys().filter(func(id): return Ing.is_single(id))
	return _singles


## Der Wasserstrahl endet auf dem, was unter dem Hahn liegt oder gehalten wird, sonst am Beckenboden.
func _aim_stream() -> void:
	var stop := World.COUNTER_Y - World.SINK_DEPTH
	var spout := World.SPOUT_POS
	for uid in items:
		var it: Dictionary = items[uid]
		var node: Node3D = it["node"]
		if not is_instance_valid(node) or not node.visible or wash_fx.moves(uid):
			continue
		var at := node.global_position
		var off := Vector2(at.x - spout.x, at.z - spout.z).length()
		if off < maxf(float(it["w"]) * 0.5, 0.03) and at.y < spout.y - 0.02 and at.y > stop - 0.05:
			stop = maxf(stop, minf(at.y + float(it["h"]) * 0.92, spout.y - 0.03))
	world.stream_stop = wash_fx.stream_stop(stop)


## Nur das angeschaute Ding zeigt sein Wort (nur Griechisch).
func _physics_process(delta: float) -> void:
	var hit: Dictionary
	if player.key_mode and not touch.active() and not _blocked():
		hit = _find_key_hit()
		_key_hit = hit
		player.aim_point = hit.position if not hit.is_empty() else Vector3.INF
		hud.aim_at(player.camera.unproject_position(hit.position) if not hit.is_empty() else Vector2.INF)
	else:
		# unter einem Fenster oder dem Menü steht kein Wort im Raum
		hit = player.look_hit() if not _blocked() else {}
		_key_hit = {}
		player.aim_point = Vector3.INF
		hud.aim_at(Vector2.INF)
	var word := ""
	var kind := "" if hit.is_empty() else str(hit.collider.get_meta("kind", ""))
	# Schüssel/Teller haben schon ein festes Schild darüber, Figuren ihr Namensschild
	if not hit.is_empty() and not kind in ["bowl", "player"]:
		word = str(hit.collider.get_meta("label", ""))
	# Hausfiguren: ihr Name steht schon über dem Kopf und bekommt beim Hinsehen den Artikel (statt eines Worts mitten im Gesicht)
	house.npc_aimed = ""
	if not hit.is_empty() and str(hit.collider.get_meta("id", "")) == "npc":
		house.npc_aimed = str(hit.collider.get_meta("room", ""))
		word = ""
	if kind == "sink" and not wash_fx.jobs.is_empty():
		# das Wort stünde mitten auf dem, was gerade gewaschen wird
		word = ""
	if books.puzzle.visible:
		# die Kamera fliegt noch vom Puzzle zurück
		word = ""
	hud.set_aim(kind in ["door", "source", "loose", "cutboard", "bowl", "player", "sink", "use"]
		or (kind == "station" and held_by(my_id) != 0))
	touch.set_context(_context(kind, hit))
	_hover_obj = hit.collider if word != "" else null
	# solange die eigene Hand gießt, schneidet oder streut, stünde das Wort mitten im Handgriff
	if holding.at_work(my_id):
		word = ""
	aim_word.aim(word, hit)


# ---------------------------------------------------------------- Abgleich

func _sync(delta: float) -> void:
	if not net.online():
		return
	_ping_time += delta
	_sync_time += delta
	if _sync_time < SYNC_INTERVAL:
		return
	# im Takt bleiben (nicht auf das nächste Bild aufrunden): so gehen die Figuren bei den anderen gleichmäßig
	_sync_time = minf(_sync_time - SYNC_INTERVAL, SYNC_INTERVAL)
	if online_role == "host" and _house_dirty and not peers.is_empty():
		_house_dirty = false
		net.send({"h": house.block()})
	# Gesendet wird nur, wenn sich etwas geändert hat (schont das Gratis-Kontingent)
	var data: Dictionary
	if online_role == "host":
		data = {"s": _snapshot()}
	else:
		data = {"pose": [_r(player.position.x), _r(player.position.y), _r(player.position.z), _r(player.rotation.y)],
			"n": snappedf(player.pitch, 0.05)}
	var text := JSON.stringify(data)
	if text != _last_sent or _ping_time > 25.0:
		if online_role == "client" or not peers.is_empty():
			net.send(data, 1 if online_role == "client" else 0)
			_last_sent = text
			_ping_time = 0.0


func _r(v: float) -> float:
	return snappedf(v, 0.01)


func _snapshot() -> Dictionary:
	var list := []
	for uid in items:
		var it: Dictionary = items[uid]
		var node: Node3D = it["node"]
		var held: bool = it["holder"] != 0 and not it["busy"]
		var pos := Vector3.ZERO if held else node.global_position
		var rot := Vector3.ZERO if held else node.global_rotation
		var entry := [uid, it["id"], it["cut"], it["holder"], it["busy"], _r(pos.x), _r(pos.y), _r(pos.z), _r(rot.x), _r(rot.y), _r(rot.z),
			int(it["washed"]) | (int(it["cooked"]) << 1) | (int(it["cooking"]) << 2)]
		if Ing.is_vessel(it["id"]):
			# Garfortschritt in Zehnteln und was darin liegt
			entry.append(int(float(it["cook"]) * 10.0))
			entry.append((it["in"] as Dictionary).keys().map(func(id): return [id, it["in"][id]]))
		list.append(entry)
	var people := [[my_id, _r(player.position.x), _r(player.position.y), _r(player.position.z), _r(player.rotation.y), snappedf(player.pitch, 0.05)]]
	for id in peers:
		var p: Dictionary = peers[id]
		# weitergegeben wird der schon geglättete Weg: zweimal im 0,1-Takt abgetastet würde er sonst ruckeln
		people.append([id, _r(p["at"].x), _r(p["at"].y), _r(p["at"].z), _r(wrapf(p["at_yaw"], -PI, PI)), snappedf(p["at_pitch"], 0.05)])
	var done_list := []
	for id in done:
		done_list.append([id, done[id]])
	return {"v": VERSION, "tg": [tug["uid"], tug["taker"], tug["holder"], snappedf(tug["v"], 0.05)] if not tug.is_empty() else [],
		"tn": tug["n"] if not tug.is_empty() else [],
		"d": world.doors.map(func(d): return d["is_open"]), "ds": doors_fx.sides(), "i": list, "done": done_list, "p": people, "r": recipe_i,
		"c": competitive, "st": steps.keys().map(func(key): return [key, steps[key]]),
		"rk": rack.map(func(v): return 1 if v == 0 else 0)}


func _apply_snapshot(s: Dictionary) -> void:
	var r := int(s.get("r", 0))
	if r != recipe_i and r >= 0 and r < Ing.RECIPES.size():
		_set_recipe(r)
	if s.get("ds") is Array:
		doors_fx.set_sides(s["ds"])
	for i in mini(s["d"].size(), world.doors.size()):
		if world.doors[i]["is_open"] != s["d"][i]:
			world.set_door(i, s["d"][i], _fresh)
	# Teller im Gestell: fehlt seit eben einer, kommt der neue Teller in einer Hand von dort
	var rack_from := -1
	if s.get("rk") is Array:
		for i in mini(rack.size(), s["rk"].size()):
			var there := int(s["rk"][i]) == 1
			if rack[i] == 0 and not there:
				rack_from = i
			rack[i] = 0 if there else -1
	var tg = s.get("tg", [])
	tug = {"uid": int(tg[0]), "taker": int(tg[1]), "holder": int(tg[2]), "v": float(tg[3]), "t": 0.0, "n": [0, 0]} if tg is Array and tg.size() == 4 else {}
	if not tug.is_empty() and s.get("tn") is Array and s["tn"].size() == 2:
		tug["n"] = [int(s["tn"][0]), int(s["tn"][1])]
	var seen := {}
	for e in s["i"]:
		var uid := int(e[0])
		seen[uid] = true
		var is_new := not items.has(uid)
		if is_new:
			_create_item(uid, str(e[1]), bool(e[2]))
		var it: Dictionary = items[uid]
		var flags := int(e[11]) if e.size() > 11 else 0
		var inside := {}
		if e.size() > 13 and e[13] is Array:
			for pair in e[13]:
				if pair is Array and pair.size() == 2 and Ing.ITEMS.has(str(pair[0])):
					inside[str(pair[0])] = int(pair[1])
		var changed: bool = it["cut"] != bool(e[2]) or it["washed"] != bool(flags & 1) or it["cooked"] != bool(flags & 2) \
			or put_fx.differs(it["node"], it["in"], inside)
		if inside.size() > it["in"].size() and not put_fx.falling(it["node"]):
			sfx.play("plop", it["node"].global_position)
		it["cut"] = bool(e[2])
		it["washed"] = bool(flags & 1)
		it["cooked"] = bool(flags & 2)
		it["cooking"] = bool(flags & 4)
		it["cook"] = float(e[12]) / 10.0 if e.size() > 12 else 0.0
		it["in"] = inside
		if changed:
			_restyle(it)
		it["holder"] = int(e[3])
		it["busy"] = bool(e[4])
		if is_new and it["holder"] != 0 and not it["busy"]:
			# frisch genommen: kommt von seinem Platz in die Hand (nicht vom Nullpunkt des Raums)
			_put_at_source(it, it["holder"])
			if it["id"] == "piato" and rack_from >= 0:
				it["node"].global_position = world.rack_plates[rack_from].get_meta("centre")
				it["node"].rotation = Vector3(PI / 2.0, 0, 0)
				rack_from = -1
		it["node"].collision_layer = 2 if it["holder"] == 0 and not it["busy"] else 0
		if (it["holder"] == 0 or it["busy"]) and not it.has("led") and not (it["busy"] and serving.leads(uid)) \
				and not wash_fx.moves(uid):
			var pos := _vec(e, 5)
			var rot := _vec(e, 8)
			var node: Node3D = it["node"]
			if it.has("fly"):
				pass   # fliegt hier schon auf seiner eigenen Bahn
			elif is_new:
				node.global_position = pos
				node.global_rotation = rot
			elif it.get("net_at") == pos and node.global_position.distance_squared_to(pos) < 0.000001 \
					and absf(node.global_basis.get_rotation_quaternion().dot(Quaternion.from_euler(rot))) > 0.99999:
				pass   # liegt still: nichts zu tun (in der Klasse kommen zehn Stände je Sekunde)
			elif not it.get("put", false):
				it["net_at"] = pos
				var tw := node.create_tween().set_parallel()
				tw.tween_property(node, "global_position", pos, SYNC_INTERVAL)
				tw.tween_property(node, "quaternion", Quaternion.from_euler(rot), SYNC_INTERVAL)
	for uid in items.keys():
		if not seen.has(uid):
			_remove_item(uid)
	var present := {}
	for e in s["p"]:
		var id := int(e[0])
		if id != my_id:
			present[id] = true
			var p := _peer(id)
			p["pos"] = _vec(e, 1)
			p["yaw"] = float(e[4])
			p["pitch"] = float(e[5]) if e.size() > 5 else 0.0
	for id in peers.keys():
		if not present.has(id):
			_remove_peer(id)
	hud.show_room(room_code, peers.size() + 1)
	var now := {}
	for e in s["done"]:
		if e is Array and e.size() == 2 and Ing.ITEMS.has(str(e[0])):
			now[str(e[0])] = int(e[1])
	var comp := bool(s.get("c", false))
	var now_steps := {}
	for e in s.get("st", []):
		if e is Array and e.size() == 2:
			now_steps[str(e[0])] = int(e[1])
	if now != done or comp != competitive or now_steps != steps:
		done = now
		competitive = comp
		steps = now_steps
		_refresh_bowl()
		_refresh_steps()
	_fresh = false


func _vec(a: Array, from: int) -> Vector3:
	return Vector3(float(a[from]), float(a[from + 1]), float(a[from + 2]))

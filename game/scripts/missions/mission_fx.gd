extends Node3D
## Grundlage für die Animationen eines Auftrags. Je Auftrag eine Datei: missions/<raum>_<auftrag>.gd
## (z. B. living_movie.gd). house.gd legt sie an, ruft sie auf und hängt sie in den Raum (Ursprung = Raummitte, Boden).
##
## Alles hier läuft auf ALLEN Geräten (Lehrkraft und Klasse) und nur fürs Auge: nie den Spielstand ändern
## (state, steps, mission, npcs[..]["at"/"mood"/"held"], k.items[..]["busy"/"holder"]) – das macht allein house.gd.
## Reihenfolge: begin() → step_done(i) / act(name) … → finish() → end(). end() kommt auch mitten im Auftrag
## (anderer Auftrag gewählt, von vorn): dann muss alles, was man angelegt oder verstellt hat, wieder weg sein.

const Items := preload("res://scripts/items.gd")
const Ing := preload("res://scripts/ingredients.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")

var house: Node3D
var k: Node3D
var room: Node3D
var key := ""            # Raum
var m := {}              # Auftrag aus rooms.gd
var npc := {}            # house.npcs[key]
var scout: Scout
## Zeit seit begin() und, solange ein Handgriff läuft, dessen Name, Zeit und Dauer
var t := 0.0
var act_name := ""
var act_t := 0.0
var act_for := 0.0
## Das Ding, das die Figur gerade zeigt (take_prop), am Raum hängend
var prop: Node3D
var prop_id := ""
## true = das Ding wird am Ende des Handgriffs von selbst wieder abgegeben
var prop_auto := true


# ---------------------------------------------------------------- zum Überschreiben

## Der Auftrag beginnt; der Raum ist schon hergerichtet.
func begin() -> void:
	pass

## Schritt i ist erledigt (item bei Schritten mit mehreren Dingen, sonst ""). who = wer es war.
func step_done(_i: int, _who: int, _item: String) -> void:
	pass

## Ein Handgriff der Figur beginnt (foam, rinse, dry, brush …). true = ich zeige alles selbst, false = Standard.
func act(_name: String, _seconds: float) -> bool:
	return false

## Jedes Bild, solange der Auftrag läuft und der Raum zu sehen ist (auch nach finish() bis zum nächsten Auftrag).
func tick(_delta: float) -> void:
	pass

## Hände der Figur (nach der Standardhaltung, jedes Bild). true = ich habe scout.hand_goal selbst gesetzt.
func hands(_delta: float) -> bool:
	return false

func finish() -> void:
	pass

func end() -> void:
	pass


# ---------------------------------------------------------------- Werkzeug

## Weltpunkt vor der Figur (Koordinaten der Figur: −z = vorn, y = Höhe; Gesicht ≈ (0, 1.2, −0.3), Brust ≈ 0.85)
func at_scout(p: Vector3) -> Vector3:
	return scout.to_global(p)

## Hand i (0 = links, 1 = rechts) zu einem Weltpunkt führen
func hand(i: int, world: Vector3, w := 1.0, open := false) -> void:
	scout.hand_goal[i] = {"pos": world, "w": w, "open": open}

func hand_pos(i: int) -> Vector3:
	return (scout._arms[i][2] as Node3D).global_position

func hand_xf(i: int) -> Transform3D:
	return (scout._arms[i][2] as Node3D).global_transform

## Das übergebene Ding übernehmen: das fliegende Original wird unsichtbar (auf jedem Gerät), dafür gibt es hier ein
## eigenes, das man jedes Bild frei bewegt (prop). Mit drop_prop() wieder abgeben.
func take_prop(id: String) -> Node3D:
	drop_prop()
	prop_id = id
	prop = Items.visual(id, false)
	house.decorate(id, prop)
	add_child(prop)
	_hide_original(true)
	return prop

func drop_prop() -> void:
	if prop != null:
		prop.queue_free()
		prop = null
	if prop_id != "":
		_hide_original(false)
		prop_id = ""

func _hide_original(on: bool) -> void:
	if on:
		house.fx_hides[prop_id] = true
	else:
		house.fx_hides.erase(prop_id)

## 0→1 weich in der Zeit von a bis b
static func ease_in_out(x: float, a: float, b: float) -> float:
	return smoothstep(a, b, x)

## 0→1→0: blendet am Anfang ein und am Ende aus
static func bell(x: float, dur: float, fade := 0.25) -> float:
	return smoothstep(0.0, fade, x) * (1.0 - smoothstep(dur - fade, dur, x))

## Einmalige Teilchen (räumen sich selbst weg). opts: amount, life, speed, spread, gravity, dir, radius, size, mesh, scale_min/max
func burst(at: Vector3, color: Color, opts := {}) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh: Mesh = opts.get("mesh")
	if mesh == null:
		var s := SphereMesh.new()
		s.radius = float(opts.get("size", 0.015))
		s.height = s.radius * 2.0
		s.radial_segments = 8
		s.rings = 4
		s.material = Items.mat(color)
		mesh = s
	p.mesh = mesh
	p.amount = int(opts.get("amount", 8))
	p.lifetime = float(opts.get("life", 0.7))
	p.one_shot = true
	p.explosiveness = float(opts.get("explosive", 0.9))
	p.direction = opts.get("dir", Vector3.UP)
	p.spread = float(opts.get("spread", 45.0))
	p.initial_velocity_min = float(opts.get("speed", 0.8)) * 0.6
	p.initial_velocity_max = float(opts.get("speed", 0.8))
	p.gravity = Vector3(0, float(opts.get("gravity", -4.0)), 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = float(opts.get("radius", 0.03))
	p.scale_amount_min = float(opts.get("scale_min", 0.6))
	p.scale_amount_max = float(opts.get("scale_max", 1.3))
	var c := Curve.new()
	c.add_point(Vector2(0, 0.3)); c.add_point(Vector2(0.15, 1)); c.add_point(Vector2(0.7, 1)); c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	p.finished.connect(p.queue_free)
	k.add_child(p)
	p.global_position = at
	p.emitting = true
	return p

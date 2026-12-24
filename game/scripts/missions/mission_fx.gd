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
## So lange ist die Figur schon an ihrem Platz, ohne dass ein Handgriff läuft (zählt ab finish())
var calm_t := 0.0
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

## Ein Handgriff der Figur beginnt (foam, rinse, dry, brush …; "give_<ding>" = das Ding fliegt gerade 0,45 s lang los). true = ich zeige alles selbst, false = Standard.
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

## Wann ist der schönste Moment? Ab finish() jedes Bild gefragt: so viele Sekunden dauert es noch, bis Karte und Schnipsel kommen
## (0 = jetzt; der Spielstand gilt längst, wer weiterklickt, wartet nicht). Ohne eigene Angabe: sobald die Figur an ihrem Platz ist
## (steht, sitzt, liegt) und kein Handgriff mehr läuft. Eigene Auflösung (Kuckuck, neues Kleid …)? Dann hier überschreiben, z. B.
## func party_delay() -> float: return TADA - _s     oder     return 0.0 if _state == "read" else 1.0
## Nach 8 s kommt die Feier in jedem Fall.
func party_delay() -> float:
	return 0.35 - calm_t

func end() -> void:
	pass


# ---------------------------------------------------------------- Werkzeug

## Weltpunkt vor der Figur (Koordinaten der Figur: −z = vorn, y = Höhe; Gesicht ≈ (0, 1.2, −0.3), Brust ≈ 0.85)
func at_scout(p: Vector3) -> Vector3:
	return scout.to_global(p)

## Hand i (0 = links, 1 = rechts) zu einem Weltpunkt führen
func hand(i: int, world: Vector3, w := 1.0, open := false) -> void:
	scout.hand_goal[i] = {"pos": world, "w": w, "open": open}

## Weltpunkt am Körper, der im Sitzen, Liegen und Gehen mitgeht (at_scout() kennt nur die stehende Figur). Gleiche Koordinaten wie dort:
## Brust ≈ (0, 0.85, −0.25), Bauch ≈ (0, 0.75, −0.25). part = "head": Mund ≈ (0, 1.13, −0.33), Stirn ≈ (0, 1.4, −0.3), Scheitel ≈ (0, 1.57, 0)
func body_point(p: Vector3, part := "chest") -> Vector3:
	return scout.body_point(p, part)

## Hat die Figur ihren Platz erreicht (steht, sitzt oder liegt ruhig)? Handgriffe am besten erst dann zeigen.
func settled() -> bool:
	return npc["motion"].settled

## Haltung: "stand", "sit" oder "lie"; moving() = laufende Bewegung ("" | "walk" | "sit_down" | "lie_down" | "sit_up" | "get_up")
func posture() -> String:
	return npc["motion"].posture

## Wird dieses Ding gerade übergeben? (Unterwegs und in keiner Hand ist es auch, wenn es jemand hinlegt oder wirft.)
func given(id: String) -> bool:
	return house._acts.any(func(a): return a["room"] == key and a["act"] == "give_" + id)

func moving() -> String:
	return npc["motion"].move

## Kopf und Augen für eine Weile auf einen Weltpunkt richten (geht vor dem Blick zu den Spielenden). Für Bewegtes jedes Bild aufrufen.
func look_to(p: Vector3, seconds := 0.3, w := 1.0) -> void:
	npc["motion"].look_to(p, seconds, w)

## Gesicht für eine Weile, z. B. {"eyes": "happy", "mouth": "grin", "blush": 0.5}. eyes: dot sclera wide happy closed squeeze star heart
## teary; mouth: smile flat wavy open teeth cheeky o pout grin frown tongue; dazu open, lid 0..1, brow_r, brow_a, sweat, tears
func face_for(face: Dictionary, seconds: float) -> void:
	npc["motion"].face_for(face, seconds)

## true: Die Figur grüßt und jubelt nicht von selbst (der Auftrag zeigt etwas Eigenes). Endet mit dem Auftrag.
func quiet(on := true) -> void:
	npc["motion"].quiet = on

## Im Stehen zu einem Weltpunkt drehen und so bleiben; Vector3.INF = wieder wie sonst (zu den Spielenden oder zurück)
func turn_to(p: Vector3) -> void:
	var to: Vector3 = room.to_local(p) - (npc["node"] as Node3D).position if p != Vector3.INF else p
	npc["motion"].turn_wish = atan2(-to.x, -to.z) if p != Vector3.INF else INF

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

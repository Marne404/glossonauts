extends RefCounted
## Wie man jedes Ding hält. Eine Tabelle statt Sonderfälle im Code: resolve(id, cut, maße) ergibt den fertigen Griff,
## holding.gd rechnet daraus, wo Ding und Hand sind.
##
## kind  "palm" = liegt auf der offenen Hand; "fist" = umfasst (Flasche, Stiel, Henkel); "two" = mit beiden Händen
## at    Griffpunkt im Ding (Ursprung = Mitte der Unterseite); bei "two" die Mitte zwischen beiden Händen
## r     Dicke dort (Halbmesser): so weit schließen sich die Finger
## dir   welche Richtung des Dings beim Halten nach oben zeigt (Standard: es steht aufrecht)
## spin  Drehung um diese Achse, tilt = das Ganze samt Hand kippen (x < 0: nach vorn), roll = nur das Ding kippen
## pos   Ort des Griffpunkts vor der Kamera (x rechts, y hoch, z < 0 vorn)
## s     Größe in der eigenen Hand (Kissen und Decke würden sonst alles verdecken), nur in der Ego-Sicht
## w     bei "two": halber Abstand der Hände. rigid = Hand dreht sich mit dem Ding mit (Henkel)
## heavy schwingt träger nach

const Ing := preload("res://scripts/ingredients.gd")

const POS_PALM := Vector3(0.21, -0.25, -0.47)
const POS_FIST := Vector3(0.22, -0.215, -0.47)
const POS_TWO := Vector3(0.06, -0.345, -0.56)

## Werkzeug: in der Faust, Spitze nach vorn oben
const TOOL := {"kind": "fist", "r": 0.008, "tilt": Vector3(-0.75, 0.35, 0), "pos": Vector3(0.21, -0.23, -0.44)}

const TABLE := {
	# Obst und Gemüse: rund auf der Hand; Langes in der Faust
	"karpouzi": {"kind": "two", "at": Vector3(0, 0.1, 0), "w": 0.125, "s": 0.8, "heavy": 1.0},
	"banana": {"kind": "fist", "at": Vector3(0, 0.025, 0.03), "r": 0.02, "dir": Vector3(0, 0, -1), "tilt": Vector3(-0.5, 0.3, 0)},
	"angouri": {"kind": "fist", "at": Vector3(-0.045, 0.021, 0), "r": 0.021, "dir": Vector3(1, 0, 0), "tilt": Vector3(-0.5, 0.3, 0)},
	"salami": {"kind": "fist", "at": Vector3(-0.03, 0.03, 0), "r": 0.03, "dir": Vector3(1, 0, 0), "tilt": Vector3(-0.5, 0.3, 0)},
	"psomi": {"kind": "two", "at": Vector3(0, 0.06, 0), "w": 0.13, "s": 0.85},
	# Flaschen, Gläser, Dosen: umfasst, bleiben aufrecht
	"gala": {"kind": "fist"}, "chymos": {"kind": "fist"}, "ketsap": {"kind": "fist"}, "elies": {"kind": "fist"},
	"giaourti": {"kind": "fist"}, "saltsa": {"kind": "fist"}, "ladi": {"kind": "fist", "s": 0.82}, "ksidi": {"kind": "fist"},
	"alati": {"kind": "fist"}, "piperi": {"kind": "fist"}, "rigani": {"kind": "fist"}, "odontokrema": {"kind": "fist"},
	"sampouan": {"kind": "fist"}, "trofi": {"kind": "fist"},
	# Besteck und Stiele
	"maxairi": {"like": "tool", "at": Vector3(0.05, 0.003, 0), "dir": Vector3(-1, 0, 0)},
	"koutali": {"like": "tool", "at": Vector3(0.05, 0.005, 0), "dir": Vector3(-1, 0, 0)},
	"pirouni": {"like": "tool", "at": Vector3(0.05, 0.003, 0), "dir": Vector3(-1, 0, 0)},
	"odontovourtsa": {"like": "tool", "at": Vector3(0, 0.01, 0.05), "dir": Vector3(0, 0, -1)},
	"xtena": {"like": "tool", "at": Vector3(0, 0.005, 0.097), "dir": Vector3(0, 0, -1)},
	"tilekontrol": {"like": "tool", "at": Vector3(0, 0.01, 0.03), "r": 0.016, "dir": Vector3(0, 0, -1)},
	# Geschirr und Bleche: flach auf der Hand, Pfanne am Stiel, Blech mit beiden Händen
	"sporoi": {"s": 0.6},
	"piato": {"pos": Vector3(0.21, -0.27, -0.5)},
	"bol": {"pos": Vector3(0.21, -0.27, -0.49)},
	"feta": {"pos": Vector3(0.21, -0.26, -0.48)},
	"tigani": {"kind": "fist", "at": Vector3(0, 0.066, 0.21), "r": 0.014, "rigid": true, "s": 0.8, "heavy": 0.6,
		"pos": Vector3(0.24, -0.27, -0.4), "hand": Vector3(0.1, 0.1, -0.5), "spin": 0.35},
	"tapsi": {"kind": "two", "at": Vector3(0, 0.006, 0), "w": 0.17, "s": 0.85, "heavy": 0.4},
	# Weiches und Großes: unten, mit beiden Händen
	"maxilari": {"kind": "two", "at": Vector3(0, 0.06, 0), "w": 0.225, "s": 0.62},
	"kouverta": {"kind": "two", "at": Vector3(0, 0.05, 0), "w": 0.22, "s": 0.6},
	"maxilari_y": {"kind": "two", "at": Vector3(0, 0.06, 0), "w": 0.235, "s": 0.62},
	"kouverta_y": {"kind": "two", "at": Vector3(0, 0.05, 0), "w": 0.24, "s": 0.58},
	"petseta": {"kind": "two", "at": Vector3(0, 0.03, 0), "w": 0.15, "s": 0.8},
	"pitzames": {"like": "clothes"}, "roucha_kokkina": {"like": "clothes"}, "roucha_prasina": {"like": "clothes"},
	"roucha_kitrina": {"like": "clothes"},
	"bala": {"kind": "two", "at": Vector3(0, 0.11, 0), "w": 0.118, "s": 0.85},
	"xeiristirio": {"kind": "two", "at": Vector3(0, 0.03, 0.02), "w": 0.08, "pos": Vector3(0.05, -0.29, -0.46)},
	"vivlio": {"kind": "two", "at": Vector3(0, 0.1, 0), "w": 0.11, "s": 0.75, "spin": 1.5708, "tilt": Vector3(-0.75, 0, 0), "hand": Vector3(0.75, 0.35, -1.75)},
	# Mit Henkel
	"potistiri": {"kind": "fist", "at": Vector3(-0.18, 0.13, 0), "r": 0.014, "s": 0.75, "spin": 1.85, "rigid": true, "heavy": 0.8,
		"pos": Vector3(0.23, -0.24, -0.42)},
	"kalathi": {"kind": "fist", "at": Vector3(0, 0.37, 0), "r": 0.01, "s": 0.7, "spin": 1.5708, "rigid": true, "heavy": 0.5,
		"pos": Vector3(0.24, -0.17, -0.5), "hand": Vector3(-0.1, 0.3, -0.25)},
}

const LIKE := {
	"tool": TOOL,
	"clothes": {"kind": "two", "at": Vector3(0, 0.02, 0), "w": 0.12, "s": 0.85},
}

## Türgriff, Schalter, Hahn: Hand von vorn darüber
const HANDLE := {"kind": "handle", "r": 0.018}

static var _cache := {}


## Fertiger Griff für ein Ding. size = Maße des Modells (nur beim ersten Mal nötig).
static func of(id: String, cut := false, size := Vector3.ONE * 0.1) -> Dictionary:
	var key := id + ("|" if cut else "")
	if _cache.has(key):
		return _cache[key]
	var g := {"kind": "palm", "at": Vector3.ZERO, "r": 0.0, "dir": Vector3.UP, "spin": 0.0, "tilt": Vector3.ZERO, "s": 1.0, "w": 0.0,
		"rigid": false, "heavy": 0.0, "roll": Vector3.ZERO}
	# Geschnittenes liegt immer in der offenen Hand
	var t: Dictionary = TABLE.get(id, {}) if not cut else {}
	if t.has("like"):
		g.merge(LIKE[t["like"]], true)
	g.merge(t, true)
	var kind: String = g["kind"]
	if kind == "fist" and not t.has("at"):
		# aufrecht umfasst, etwas unter der Mitte
		g["at"] = Vector3(0, size.y * 0.42, 0)
		g["r"] = minf(size.x, size.z) * 0.5
	if not g.has("pos"):
		g["pos"] = {"palm": POS_PALM, "fist": POS_FIST, "two": POS_TWO}[kind]
	if not g.has("hand"):
		# Drehung der rechten Hand (Finger nach -Z, Handrücken +Y, Daumen -X)
		g["hand"] = {"palm": Vector3(0.25, 0.55, -2.65), "fist": Vector3(0.2, 0.6, -1.45), "two": Vector3(0.35, 0.35, -1.95)}[kind]
		if kind == "palm" and maxf(size.x, size.z) * float(g["s"]) >= 0.155:
			# Teller, Schüsseln: ganz flach darunter
			g["hand"] = Vector3(0.06, 0.55, -3.05)
			g["r"] = maxf(g["r"], 0.013)
	g["size"] = size
	# Lage des Dings und der Hand im Blick (Vorwärts = -Z)
	var tilt := Basis.from_euler(g["tilt"])
	var up := Basis(Vector3.UP, g["spin"]) * Basis.from_euler(g["roll"]) * _to_up(g["dir"])
	g["item"] = tilt * up
	g["axis"] = (g["dir"] as Vector3).normalized()
	g["hand_basis"] = tilt * Basis.from_euler(g["hand"])
	# steht es (auch auf dem Tisch) so da, dass die Hand von der Seite kommt? Sonst greift sie von oben zu.
	g["stand"] = g["rigid"] or (kind == "fist" and g["dir"] == Vector3.UP)
	# Finger: um dünne Stiele ganz herum, um Dickes weit offen
	g["bend"] = (0.55 if maxf(size.x, size.z) * float(g["s"]) < 0.155 else 0.0) if kind == "palm" else (0.75 if kind == "two" else clampf(0.11 / (float(g["r"]) * float(g["s"]) + 0.035), 0.5, 2.35))
	_cache[key] = g
	return g


## Dreht `dir` nach oben; die Oberseite des Dings zeigt dabei zum Betrachter.
static func _to_up(dir: Vector3) -> Basis:
	if dir == Vector3.UP:
		return Basis()
	var y := dir.normalized()
	var z := Vector3.UP
	var x := y.cross(z)
	return Basis(x, y, z).inverse()

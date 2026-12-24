extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να ακούσω μουσική.» Νίκος summt vor sich hin und schaut zum Radio. Geht es an: aufhorchen, mit der Hand am Ohr lauschen,
## mit dem Fuß wippen, dann tanzen – im Takt der Musik (radio.gd: beat), acht Schläge je Figur (DANCE). Geht es aus, hält er inne
## und schaut fragend; geht es wieder an, tanzt er weiter.
## Der Tanz läuft über scout.pose_fn: Füße und Hüfte stehen genau, wo die Schrittfolge sie haben will, Arme und Kopf federn nach.

## Arme und Kopf federn: so viele Schläge früher bekommen sie ihr Ziel, damit sie auf dem Schlag ankommen
const LEAD := 0.17
## Reihenfolge der Figuren (je 8 Schläge)
const DANCE := ["groove", "greek_r", "greek_l", "clap", "up", "groove", "twist", "clap"]

## Schrittfolgen: Fuß 0 = links, 1 = rechts: [Schlag, an dem er ankommt, x (+ = rechts), z (− = vorn), Höhe, Zehen hoch].
## body: Hüfte [Schlag, x]. Alles beginnt und endet am Platz.
const STEPS := {
	"groove": {
		0: [[2, 0.2, 0.0, 0.0, 0.0], [3, 0.0, 0.0, 0.0, 0.0], [5, -0.16, 0.0, 0.0, 0.0], [8, 0.0, 0.0, 0.0, 0.0]],
		1: [[1, 0.16, 0.0, 0.0, 0.0], [4, 0.0, 0.0, 0.0, 0.0], [6, -0.2, 0.0, 0.0, 0.0], [7, 0.0, 0.0, 0.0, 0.0]],
		"body": [[1, 0.13], [2, 0.18], [3, 0.03], [4, 0.0], [5, -0.13], [6, -0.18], [7, -0.03], [8, 0.0]]},
	# wie im Kreis: Schritt, dahinter kreuzen, Schritt, Bein vor – und zurück
	"greek_r": {
		0: [[2, 0.31, 0.12, 0.0, 0.0], [4, 0.33, -0.25, 0.17, 0.5], [5, 0.13, 0.0, 0.0, 0.0], [8, 0.0, 0.0, 0.0, 0.0]],
		1: [[1, 0.17, 0.0, 0.0, 0.0], [3, 0.3, 0.0, 0.0, 0.0], [6, 0.02, -0.25, 0.17, 0.5], [7, 0.0, 0.0, 0.0, 0.0]],
		"body": [[1, 0.12], [2, 0.2], [3, 0.32], [4, 0.36], [5, 0.12], [6, 0.05], [7, 0.02], [8, 0.0]]},
	"clap": {
		0: [[1, 0.0, -0.06, 0.12, -0.2], [2, 0.0, 0.0, 0.0, 0.0], [5, 0.0, -0.06, 0.12, -0.2], [6, 0.0, 0.0, 0.0, 0.0]],
		1: [[3, 0.0, -0.06, 0.12, -0.2], [4, 0.0, 0.0, 0.0, 0.0]],
		"body": [[1, 0.05], [2, 0.0], [3, -0.05], [4, 0.0], [5, 0.05], [6, 0.0]]},
	"up": {"body": [[1, 0.05], [2, 0.05], [3, -0.05], [4, -0.05], [5, 0.05], [6, 0.05], [7, -0.05], [8, 0.0]]},
	"twist": {"body": []},
}

var _stage := "wait"        # wait = noch kein Radio, play, off
var _in := 0.0              # wie sehr die Bewegung zählt (weich ein und aus)
var _from := -1.0           # Schlag, an dem er zuhört; −1: noch unterwegs zu seinem Platz
var _tap := 0.0             # ab hier wippt der Fuß
var _dance := 0.0           # ab hier wird getanzt
var _off_t := 0.0
var _nudge := 2.5
var _beat := 0.0
var _last := -1
var _again := false


## Gefeiert wird, sobald er im Takt mitgeht
func party_delay() -> float:
	return 0.0 if _from >= 0.0 and _beat >= _tap else 1.0


func end() -> void:
	if scout.pose_fn == Callable(self, "_pose"):
		scout.pose_fn = Callable()


func tick(delta: float) -> void:
	var on: bool = room.radio.on
	var ready := settled() and posture() == "stand"
	if on and _stage != "play" and _in <= 0.0:
		_stage = "play"
		_from = -1.0
		scout.pose_fn = _pose
		scout.stop_emote()
	elif not on and _stage == "play":
		_stage = "off"
		_off_t = 0.0
		_again = true
		npc["motion"].quiet = false
	match _stage:
		"wait":
			_wait(delta, ready)
		"play":
			_beat = room.radio.beat
			if _from >= 0.0 and _beat < _from - 1.0:
				_from = -1.0      # aus und wieder an, während man draußen war
			if _from < 0.0 and ready:
				# erst lauschen, dann wippen, dann tanzen – jeweils auf einen Taktanfang; beim zweiten Mal geht es schneller
				_from = _beat
				_tap = ceilf((_from + 1.0) / 2.0) * 2.0 if _again else ceilf((_from + 3.5) / 4.0) * 4.0
				_dance = ceilf((_tap + (1.0 if _again else 4.0)) / 4.0) * 4.0
				npc["motion"].quiet = true
			if _from >= 0.0:
				_in = move_toward(_in, 1.0, delta * 3.0)
				if _beat < _tap - 2.0:
					look_to(room.to_global(room.spots["radio"]) + Vector3(0, 0.3, 0), 0.2)
				elif _beat > _dance:
					npc["motion"].quiet = false
				_marks()
		"off":
			_off_t += delta
			_in = move_toward(_in, 0.0, delta * 2.6)
			if _off_t > 0.5 and _off_t < 2.2:
				look_to(room.to_global(room.spots["radio"]) + Vector3(0, 0.3, 0), 0.2)
			if _off_t > 0.7 and _off_t - delta <= 0.7 and ready:
				scout.bubble("question", 1.5, 0.4)
			if _off_t > 6.0:
				_wait(delta, ready)


## Vor dem Einschalten: ab und zu summen, zum Radio schauen, eine Note über dem Kopf – das zeigt, was er meint.
func _wait(delta: float, ready: bool) -> void:
	_nudge -= delta
	if not ready:
		_nudge = maxf(_nudge, 1.0)
	if _nudge < 0.0:
		_nudge = 6.5
		scout.fidget("hum")
		scout.bubble("note", 1.8, 0.5, 0.9)
		look_to(room.to_global(room.spots["radio"]) + Vector3(0, 0.3, 0), 2.0)


## Kleine Zeichen auf bestimmten Schlägen (jeder Schlag nur einmal)
func _marks() -> void:
	var b := int(_beat)
	if b == _last:
		return
	_last = b
	if not _again and b <= int(_from) + 1 and b > int(_from):
		scout.bubble("exclaim", 0.9, 0.5)
	if _beat >= _dance:
		var u := (b - int(_dance)) % 8
		if u == 4 or u == 0:
			scout.bubble("note", 1.5, 1.5 if u == 0 else -1.5, 0.85)


# ---------------------------------------------------------------- Bewegung

func _figure(b: float) -> String:
	return DANCE[int((b - _dance) / 8.0) % DANCE.size()]


## Ablauf der Schlüsselstellen: bewegt sich nur kurz vor der Ankunft und steht dann.
static func _track(keys: Array, u: float, at: int, quick := 0.7) -> float:
	var v := 0.0
	var before := 0.0
	for key in keys:
		var t: float = key[0]
		if u < t:
			return lerpf(v, float(key[at]), smoothstep(t - minf(quick, t - before), t, u))
		v = key[at]
		before = t
	return v


## Fuß i: [Versatz, Zehen]. Zwischen zwei Stellen am Boden hebt er sich in einem kleinen Bogen.
static func _foot(keys: Array, u: float) -> Array:
	var y := _track(keys, u, 3)
	var before := 0.0
	var low := true
	var p := Vector2.ZERO
	for key in keys:
		var t: float = key[0]
		var q := Vector2(key[1], key[2])
		if u < t:
			if low and key[3] == 0.0 and p != q:
				var span := minf(0.7, t - before)
				y += 0.05 * sin(PI * clampf((u - t + span) / span, 0.0, 1.0))
			break
		low = key[3] == 0.0
		p = q
		before = t
	return [Vector3(_track(keys, u, 1), y, _track(keys, u, 2)), _track(keys, u, 4)]


## Siehe scout.gd (pose_fn). Hängt nur von der Uhr ab.
func _pose(arm: Array, face: Dictionary, fx: Array, moving: float) -> Dictionary:
	var off := {"hip": Vector3.ZERO, "chest": Vector3.ZERO, "head": Vector3.ZERO, "rig": Vector3.ZERO, "swing": 1.0, "feet": [Vector3.ZERO, Vector3.ZERO]}
	var w := smoothstep(0.0, 1.0, _in) * (1.0 - moving)
	if _stage == "off":
		_puzzled(arm, face, off)
	elif _stage == "wait" or _from < 0.0:
		return off
	if w <= 0.0:
		return off
	var b := _beat + LEAD
	var ear := w * (1.0 - smoothstep(_tap - 0.6, _tap, b))
	var tap := w * smoothstep(_tap - 0.6, _tap, b) * (1.0 - smoothstep(_dance - 0.5, _dance, b))
	if ear > 0.0:
		_listen(arm, face, off, b, ear)
	if tap > 0.0:
		_tap_foot(arm, face, fx, off, b, tap)
	if b >= _dance:
		_step(arm, face, fx, off, b, w)
	off["swing"] = 1.0 - w
	return off


## Hand i nach p (Angaben für die rechte Hand, links gespiegelt)
func _hand(arm: Array, i: int, p: Vector3, wrist: Vector2, k: float) -> void:
	var m := -1.0 if i == 0 else 1.0
	arm[i] = Scout._blend_arm(arm[i], scout.reach(i, Vector3(p.x * m, p.y, p.z), Vector2(wrist.x, wrist.y * m)), k)


## Aufhorchen, dann die Hand hinters Ohr und sich dem Radio entgegenbeugen
func _listen(arm: Array, face: Dictionary, off: Dictionary, b: float, w: float) -> void:
	var t := b - LEAD - _from
	var lean := w * smoothstep(0.7, 1.6, t)
	var jolt := w * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.7, 1.4, t))
	_hand(arm, 1, Vector3(0.36, 1.23, -0.06), Vector2(0.3, 0.5), lean)
	_hand(arm, 0, Vector3(0.16, 0.86, -0.27), Vector2.ZERO, lean * 0.8)
	off["hip"] += Vector3(-0.1, 0.0, -0.05) * lean
	off["chest"] += Vector3(-0.1, 0.22, -0.08) * lean + Vector3(0.1, 0, 0) * jolt
	off["head"] += Vector3(0.05, 0.3, -0.16 + 0.05 * sin(b * PI)) * lean + Vector3(0.1, 0, 0) * jolt
	off["rig"] += Vector3(0, 0.02 * jolt - 0.015 * lean, 0)
	face["eyes"] = "wide" if t < 1.1 else "sclera"
	face["mouth"] = "o" if t < 1.6 else "smile"
	face["brow_r"] = 0.8
	face["blush"] = 0.3 * lean


## Hände in die Hüften, der rechte Fuß klopft den Takt, der Kopf nickt mit
func _tap_foot(arm: Array, face: Dictionary, fx: Array, off: Dictionary, b: float, w: float) -> void:
	var f := fposmod(_beat, 1.0)
	# Zehen hoch zwischen den Schlägen, auf den Schlag herunter
	var toe := smoothstep(0.12, 0.6, f) * (1.0 - smoothstep(0.84, 1.0, f))
	var nod := 0.5 + 0.5 * cos(TAU * b)
	fx[1] = Vector2(0.03, 0.8) * toe * w
	off["feet"][1] = Vector3(0.05, 0, -0.12) * w
	for i in 2:
		_hand(arm, i, Vector3(0.25, 0.7, -0.03), Vector2(0.4, 0.0), w)
	off["rig"] += Vector3(-0.025, -0.014 * nod, 0) * w
	off["hip"] += Vector3(0, 0, 0.05) * w
	off["chest"] += Vector3(0.05, 0, -0.03 - 0.03 * nod) * w
	off["head"] += Vector3(0.08 - 0.22 * nod, 0, 0.08 * cos(PI * b)) * w
	face["eyes"] = "happy"
	face["mouth"] = "smile"
	face["brow_r"] = 0.4


func _step(arm: Array, face: Dictionary, fx: Array, off: Dictionary, b: float, w: float) -> void:
	var what := _figure(b)
	var u := fposmod(b - _dance, 8.0)                       # Arme und Kopf (eilen voraus)
	var hu := fposmod(_beat - _dance, 8.0) if _beat >= _dance else 0.0   # Füße und Hüfte (genau)
	var low := _figure(_beat) if _beat >= _dance else what
	var mir := -1.0 if low == "greek_l" else 1.0
	var steps: Dictionary = STEPS["greek_r" if low == "greek_l" else low]
	for i in 2:
		var j := i if mir > 0.0 else 1 - i
		if steps.has(j):
			var ft := _foot(steps[j], hu)
			off["feet"][i] = (ft[0] as Vector3) * Vector3(mir, 1, 1) * w
			fx[i].y += float(ft[1]) * w
	var x := _track(steps["body"], hu, 1, 0.95) * mir
	off["rig"].x += x * w
	var on := 0.5 + 0.5 * cos(TAU * u)                     # 1 auf dem Schlag
	var hon := 0.5 + 0.5 * cos(TAU * hu)
	var s := sin(PI * (u - 0.5))                            # −1 / 1 auf den Schlägen im Wechsel (rechts bei 1, 3 …)
	face["eyes"] = "happy"
	face["mouth"] = "grin"
	face["brow_r"] = 0.5
	face["blush"] = 0.35
	match what:
		"groove":
			# Schritt – tipp, die Ellenbogen pumpen gegen den Schritt
			off["rig"].y -= 0.038 * hon * w
			off["hip"] += Vector3(0, s * 0.14, -s * 0.05) * w
			off["chest"] += Vector3(0.02, -s * 0.26, s * 0.08) * w
			off["head"] += Vector3(0.07 - 0.12 * on, s * 0.1, -s * 0.12) * w
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				_hand(arm, i, Vector3(0.26, 0.9 + 0.1 * s * m, -0.24 - 0.08 * s * m), Vector2(-0.1, 0.0), w)
		"greek_r", "greek_l":
			# Arme zur Seite wie auf den Schultern der Nachbarn, Brust heraus, Blick in Tanzrichtung
			var gm := -1.0 if what == "greek_l" else 1.0
			var go := smoothstep(0.2, 1.0, u) * (1.0 - smoothstep(3.6, 4.6, u)) - smoothstep(4.2, 5.0, u) * (1.0 - smoothstep(6.4, 7.4, u))
			var kick := smoothstep(3.3, 4.0, u) * (1.0 - smoothstep(4.1, 4.7, u)) + smoothstep(5.3, 6.0, u) * (1.0 - smoothstep(6.1, 6.7, u))
			off["rig"].y += (-0.03 * hon + 0.012) * w
			off["hip"] += Vector3(0.05 * kick, 0, 0) * w
			off["chest"] += Vector3(0.07 + 0.05 * kick, 0, -go * gm * 0.07) * w
			off["head"] += Vector3(0.09 - 0.08 * on, -go * gm * 0.42, -go * gm * 0.05) * w
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				var wave := 0.07 * on + go * gm * m * 0.1
				arm[i] = Scout._blend_arm(arm[i], [0.12, m * (1.6 + wave), 0.16, 0.0, 0.0, m * 0.2], w)
			face["mouth"] = "open" if kick > 0.5 else "grin"
			face["open"] = 0.7
		"clap":
			# Knie hoch, klatschen auf 2, 4 und 6, dann ein Sprung
			var jump := smoothstep(6.45, 6.75, hu) * (1.0 - smoothstep(7.1, 7.5, hu))
			var air := sin(PI * clampf((hu - 6.4) / 1.1, 0.0, 1.0)) if low == "clap" else 0.0
			var crouch := smoothstep(5.9, 6.3, hu) * (1.0 - smoothstep(6.35, 6.6, hu)) + 0.7 * smoothstep(7.4, 7.55, hu) * (1.0 - smoothstep(7.6, 8.0, hu))
			var up := smoothstep(6.3, 6.7, u)
			var apart := smoothstep(0.2, 0.85, absf(u - 2.0 * roundf(u * 0.5)))   # 0 = Hände zusammen
			off["rig"].y += ((-0.03 * hon) * (1.0 - jump) * (1.0 - crouch) - 0.075 * crouch + 0.15 * air) * w
			for i in 2:
				fx[i] += Vector2(0.15 * air, -0.35 * air) * w
			var side := -1.0 if int(u / 2.0) % 2 == 0 else 1.0
			for i in 2:
				_hand(arm, i, Vector3(-0.02 + 0.27 * apart, 1.0 + 0.04 * apart, -0.37 + 0.06 * apart), Vector2(0.0, 0.75), w * (1.0 - up))
				var m := -1.0 if i == 0 else 1.0
				arm[i] = Scout._blend_arm(arm[i], [0.25, m * 2.35, 0.1, 0.0, 0.0, 0.0], w * up)
			off["hip"] += Vector3(-0.12 * crouch, 0, 0) * w
			off["chest"] += Vector3(0.03 - 0.12 * crouch + 0.08 * air, 0, side * 0.05 * (1.0 - up)) * w
			off["head"] += Vector3(0.05 + 0.14 * air, 0, side * 0.12 * on * (1.0 - up)) * w
			face["mouth"] = "open" if air > 0.15 else "grin"
			face["open"] = 1.0
		"up":
			# Arme hoch und wiegen, je zwei Schläge eine Seite
			var sw := sin(PI * 0.5 * u)
			off["rig"].y -= 0.036 * hon * w
			off["hip"] += Vector3(0, 0, -sw * 0.13) * w
			off["chest"] += Vector3(0.06, 0, sw * 0.16) * w
			off["head"] += Vector3(0.1 - 0.06 * on, 0, -sw * 0.16) * w
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				arm[i] = Scout._blend_arm(arm[i], [0.3, m * (2.35 + 0.08 * on) - sw * 0.34, 0.22 + 0.15 * on, 0.0, 0.0, -sw * 0.4], w)
				# die Ferse der entlasteten Seite hebt sich
				fx[i].y -= 0.42 * maxf(-sin(PI * 0.5 * hu) * m, 0.0) * w
			face["mouth"] = "open"
			face["open"] = 0.6
		"twist":
			# in die Knie und wieder hoch, Hüfte gegen Schultern
			var deep := sin(PI * hu / 8.0)
			off["rig"].y -= (0.02 * hon + 0.12 * deep) * w
			off["hip"] += Vector3(-0.1 * deep, s * 0.3, 0) * w
			off["chest"] += Vector3(-0.02, -s * 0.36, s * 0.06) * w
			off["head"] += Vector3(0.12 * deep, s * 0.22, -s * 0.1) * w
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				_hand(arm, i, Vector3(0.27 + 0.05 * s * m, 0.88, -0.22 - 0.07 * s * m), Vector2.ZERO, w)
				fx[i].y -= (0.25 * deep + 0.1 * maxf(s * m, 0.0)) * w
			face["eyes"] = "squeeze" if deep > 0.75 else "happy"


## Die Musik ist weg: stehen bleiben, zum Radio schauen, Schultern sinken
func _puzzled(arm: Array, face: Dictionary, off: Dictionary) -> void:
	var k := smoothstep(0.35, 0.8, _off_t)
	var gone := 1.0 - smoothstep(3.2, 4.2, _off_t)
	var sag := smoothstep(1.6, 2.4, _off_t) * gone
	var ask := k * (1.0 - smoothstep(1.8, 2.4, _off_t))
	# Hände fragend nach außen
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		arm[i] = Scout._blend_arm(arm[i], [0.35, m * 0.55, 1.35, -m * 0.3, 0.5, 0.0], ask * 0.9)
	off["chest"] += Vector3(-0.1, 0, 0) * sag
	off["head"] += Vector3(-0.2, 0, 0) * sag + Vector3(0.0, 0, 0.16) * ask
	off["rig"] += Vector3(0, -0.012, 0) * sag
	face["eyes"] = "wide" if _off_t < 0.7 else ("sclera" if gone > 0.5 else "dot")
	face["mouth"] = "o" if _off_t < 1.2 else ("pout" if gone > 0.5 else "smile")
	face["brow_r"] = 0.6 * gone
	face["brow_a"] = -0.5 * gone
	face["blush"] = 0.0

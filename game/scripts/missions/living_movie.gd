extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να δω μια ταινία.» Das Bild, seine Übergänge, der Schein und das Drücken der Fernbedienung stecken in scripts/tv.gd
## (das gilt auch ohne Auftrag). Hier: wie Νίκος mitgeht. Im Stehen dreht er sich zum Fernseher und freut sich auf die Auswahl;
## auf dem Sofa lebt er mit dem Film: wiegt sich beim Zeichentrick im Takt, lacht über die Torte, zittert mit dem Schiff.
## Alles hängt an tv.film und tv.story, also passt es auch, wenn man danach aus-, ein- und umschaltet.

var tv: Node3D
var _film := 0               # zuletzt gesehen
var _since := 0.0            # Sekunden seit dem letzten Umschalten
var _turned := 0.0           # so weit ist die Figur (gegen ihren Platz) zum Fernseher gedreht
var _turn_v := 0.0
var _w := 0.0                # wie stark das Mitgehen im Sitzen wirkt
var _face_now := {}
var _peek := 0.0             # schaut kurz zu den Spielenden
var _peek_in := 7.0
var _remote_t := INF         # Sekunden seit die Fernbedienung genommen wurde
var _told := false

const MOUTH := Vector3(0.03, 1.10, -0.37)
const BELLY := Vector3(0.09, 0.75, -0.27)
const KNEE := Vector3(0.12, 0.70, -0.24)


func begin() -> void:
	tv = room.telly
	_film = tv.film


func end() -> void:
	_hand_over()


func step_done(i: int, _who: int, _item: String) -> void:
	match i:
		0:
			_remote_t = 0.0
			if posture() == "stand" and moving() == "" and room.visible:
				scout.play_emote("yes")
		2:
			# er geht los: die Drehung zum Fernseher gehört ab jetzt zum Gehen
			_hand_over()
			quiet()
			if room.visible:
				_face({"eyes": "star", "mouth": "grin", "blush": 0.5}, 1.6)


## Die eigene Drehung an die Figur abgeben, damit beim Gehen und nach einem Abbruch nichts springt.
func _hand_over() -> void:
	(npc["node"] as Node3D).rotation.y += _turned
	scout.rotation.y = 0.0
	_turned = 0.0
	_turn_v = 0.0
	scout.turn_rate = 0.0


func tick(delta: float) -> void:
	_since += delta
	_remote_t += delta
	if tv.film != _film:
		_film = tv.film
		_since = 0.0
		_told = false
		_peek = 0.0
		_peek_in = 7.0
	var standing := posture() == "stand" and moving() == ""
	if standing and not house.finished[key]:
		_wait_for_film(delta)
	elif _turned != 0.0:
		_hand_over()


## Vor der Auswahl: nach der Fernbedienung dreht er sich zum Fernseher; geht der an, klatscht er; dauert es, überlegt er mit.
func _wait_for_film(delta: float) -> void:
	var node := npc["node"] as Node3D
	var to := room.to_local(tv.global_position) - node.position
	var goal := angle_difference(node.rotation.y, atan2(-to.x, -to.z)) if _remote_t < INF and (_remote_t > 1.1 or _film > 0) else 0.0
	var diff := goal - _turned
	_turn_v = move_toward(_turn_v, clampf(diff * 7.0, -4.2, 4.2), delta * 26.0)
	_turned += _turn_v * delta
	scout.rotation.y = _turned
	if absf(goal) < 0.01 or absf(diff) > 1.4:
		return
	look_to(tv.global_position, 0.3, 0.9)
	if _film == 1:
		if not _told and _since > 0.35:
			_told = true
			scout.play_emote("clap")
			_face({"eyes": "star", "mouth": "grin", "blush": 0.5}, 2.2)
		elif _since > 6.0 and fmod(_since, 9.0) > 6.0 and scout.emote_playing() == "":
			scout.play_emote("think")


## Läuft nach der Haltung der Figur (npc_motion) und legt das Mitgehen darauf.
func hands(delta: float) -> bool:
	if _turned != 0.0 or _turn_v != 0.0:
		scout.turn_rate = _turn_v if absf(_turn_v) > 0.05 else 0.0
	var sits: bool = posture() == "sit" and moving() == "" and not scout.body.is_empty()
	_w = move_toward(_w, 1.0 if sits else 0.0, delta * (2.2 if sits else 6.0))
	if not sits:
		if moving() == "walk" and house.finished[key] and _film > 0:
			look_to(tv.global_position, 0.2, 0.55)
		return false
	match _film:
		0: _off()
		1: _choosing()
		2: _cartoon()
		3: _comedy()
		4: _adventure()
	_watch(delta)
	return true


## Blick zum Bild; ab und zu ein Blick zu den Spielenden („Siehst du das auch?“), aber nie mitten im Spaß.
func _watch(delta: float) -> void:
	if _film == 0:
		if _since < 0.7:
			look_to(tv.global_position, 0.2, 0.9)
		return
	var calm: bool = {1: true, 2: tv.story < 3.2, 3: tv.story > 8.2, 4: tv.story < 1.6}.get(_film, true)
	_peek_in -= delta
	if _peek_in <= 0.0 and calm and _peek <= 0.0:
		_peek = 1.5
		_peek_in = 13.0
	if _peek > 0.0:
		_peek -= delta
		var eyes: Vector3 = k.player.camera.global_position
		if eyes.distance_to(scout.global_position) < 4.0 and (scout.global_basis.inverse() * (eyes - scout.global_position)).z < -0.3:
			look_to(eyes, 0.2, 0.95)
			return
	look_to(tv.global_position + Vector3(0, 0.1, 0), 0.2, 0.95)


# ---------------------------------------------------------------- Mitgehen (im Sitzen)

## Aus: verdutzt, dann hebt er fragend die Hände.
func _off() -> void:
	if _since < 0.7:
		_face({"eyes": "wide", "mouth": "o", "brow_r": 0.8}, 0.3)
	elif _since < 2.9:
		if not _told:
			_told = true
			scout.bubble("question", 1.6, 0.5)
		_face({"eyes": "sclera", "mouth": "pout", "brow_r": 0.8, "brow_a": -0.35}, 0.3)
		var u := bell(_since - 0.7, 2.2, 0.35)
		_lean(Vector3(0.03, 0, -0.05) * u, Vector3(0, 0, 0.2) * u)
		_both(Vector3(0.33, 0.88, -0.27), u, true)


func _choosing() -> void:
	# gespannt nach vorn gebeugt, die Beine zappeln
	var u := smoothstep(0.1, 0.7, _since)
	_lean(Vector3(-0.12 + 0.02 * sin(_since * 5.0), 0, 0.03 * sin(_since * 2.0)) * u, Vector3(0.08, 0, 0.08 * sin(_since * 2.0)) * u)
	_legs(0.22 * sin(_since * 8.0) * u, -0.22 * sin(_since * 8.0) * u)
	_face({"eyes": "star" if _since < 1.8 else "sclera", "mouth": "grin" if _since < 1.8 else "smile", "brow_r": 0.5, "blush": 0.4}, 0.3)


## Im Takt des Hüpfers; beim Salto staunt er, danach klatscht er.
func _cartoon() -> void:
	var s: float = tv.story
	var a: float = tv.t * PI / 0.6
	var b := sin(a)
	var wow := bell(s - 4.1, 1.7, 0.25)
	var clap := bell(s - 5.75, 2.1, 0.25)
	var sway := 1.0 - 0.8 * wow
	_lean(Vector3(0.05 * wow, 0.05 * b * sway, 0.13 * b * sway), Vector3(0.10 * wow, 0, 0.17 * sin(a - 0.7) * sway),
		Vector3(0.016 * b * sway, 0.014 * absf(cos(a)) * (0.4 + clap), 0))
	_legs(0.3 * b * sway, -0.3 * b * sway)
	var c := 0.5 + 0.5 * sin(tv.t * TAU / 0.3)
	_both(Vector3(0.015 + 0.10 * c, 0.98, -0.37), clap)
	# sonst patscht er abwechselnd auf die Knie
	if clap < 0.02 and wow < 0.02:
		for i in 2:
			_one(i, KNEE + Vector3(0, 0.075 * maxf(b if i == 0 else -b, 0.0), 0), 1.0)
	if wow > 0.3:
		_face({"eyes": "wide", "mouth": "o", "brow_r": 0.9}, 0.3)
	elif clap > 0.2:
		_face({"eyes": "star", "mouth": "grin", "blush": 0.6, "brow_r": 0.6}, 0.3)
	else:
		_face({"eyes": "happy", "mouth": "smile", "blush": 0.35, "brow_r": 0.3}, 0.3)


## Er sieht die Torte vor dem Mann im Film: Hand vor den Mund. Dann Lachen aus vollem Hals.
func _comedy() -> void:
	var s: float = tv.story
	var sees := bell(s - 1.8, 1.5, 0.2)
	var big := smoothstep(3.25, 3.5, s) * (1.0 - smoothstep(5.0, 5.7, s))
	var slap := smoothstep(5.6, 6.0, s) * (1.0 - smoothstep(7.6, 8.1, s))
	var wipe := bell(s - 8.0, 1.5, 0.3)
	var sh := absf(sin(s * 13.0))
	var rock := sin(s * 3.6)
	var beat := absf(sin(s * 7.0))
	_lean(Vector3(-0.10, 0, 0) * sees + Vector3(0.15 + 0.10 * sh, 0.07 * rock, 0.12 * rock) * big + Vector3(-0.24 + 0.13 * beat, 0, 0.05 * rock) * slap,
		Vector3(-0.02, 0, 0.06) * sees + Vector3(0.30 + 0.09 * sh, 0, 0.12 * rock) * big + Vector3(0.10 + 0.08 * beat, 0, 0.1 * rock) * slap + Vector3(-0.05, 0, 0.1) * wipe,
		Vector3(0, 0.012 * sh * big, 0))
	var kick := sin(s * 9.0) * (big + 0.4 * slap)
	_legs(0.30 * big + 0.24 * kick, 0.30 * big - 0.24 * kick)
	if sees > 0.0:
		_one(1, MOUTH, sees)
	if big > 0.0:
		_both(BELLY, big)
	if slap > 0.0:
		_one(0, BELLY, slap)
		_one(1, KNEE + Vector3(0.02, 0.24 * beat, -0.02), slap)
	if wipe > 0.0:
		_one(1, Vector3(0.11, 1.19 + 0.012 * sin(s * 9.0), -0.36), wipe)
	if big > 0.3:
		_face({"eyes": "squeeze", "mouth": "open", "open": 0.75 + 0.25 * snappedf(sh, 0.5), "blush": 0.7, "tears": 1.0 if s > 4.0 else 0.0, "brow_r": 0.4}, 0.3)
	elif slap > 0.3:
		_face({"eyes": "happy", "mouth": "open", "open": 0.55 + 0.25 * snappedf(beat, 0.5), "blush": 0.6}, 0.3)
	elif sees > 0.2:
		_face({"eyes": "wide", "mouth": "o", "brow_r": 0.9}, 0.3)
	else:
		_face({"eyes": "happy" if s > 5.0 else "sclera", "mouth": "smile", "blush": 0.4 if s > 5.0 else 0.0}, 0.3)


## Er sitzt mit im Boot: neigt sich mit dem Schiff, bangt vor der Welle, jubelt, wenn die Insel kommt.
func _adventure() -> void:
	var s: float = tv.story
	var roll: float = tv.tilt()
	var fear := smoothstep(2.4, 3.1, s) * (1.0 - smoothstep(4.5, 4.9, s))
	var slide := bell(s - 4.6, 1.3, 0.25)
	var cheer := smoothstep(6.5, 6.8, s) * (1.0 - smoothstep(8.7, 9.2, s))
	var rest := smoothstep(9.2, 9.8, s)
	var pump := absf(sin(s * TAU / 0.72))
	var tremble := sin(s * 41.0) * 0.012 * fear
	_lean(Vector3(-0.09 * (1.0 - rest) * (1.0 - cheer) - 0.12 * fear + 0.22 * slide + 0.05 * cheer, 0, 0.55 * roll + tremble),
		Vector3(0.05 + 0.08 * fear - 0.05 * slide + 0.12 * cheer, 0, 0.3 * roll + tremble),
		Vector3(0.05 * roll, 0.022 * pump * cheer, 0))
	_legs(0.5 * slide + 0.2 * sin(s * 9.0) * cheer, 0.5 * slide - 0.2 * sin(s * 9.0) * cheer)
	if fear > 0.0:
		_both(Vector3(0.055, 0.97, -0.35), fear)
	if slide > 0.0:
		_both(Vector3(0.30, 0.80, -0.20), slide, true)
	# Arme hoch über Winkel statt Zielpunkte: so kippt der Ellbogen beim Pumpen nicht um
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		scout.body["arm"][i] = Scout._blend_arm(scout.body["arm"][i], [2.75, sd * (0.5 + 0.12 * pump), 0.75 - 0.55 * pump, 0.0, 0.0, 0.0], cheer * _w)
	if cheer > 0.3:
		_face({"eyes": "star", "mouth": "open", "open": 0.9, "blush": 0.5, "brow_r": 0.8}, 0.3)
	elif slide > 0.4:
		_face({"eyes": "squeeze", "mouth": "teeth", "brow_r": 0.5}, 0.3)
	elif fear > 0.3:
		_face({"eyes": "wide", "mouth": "wavy" if s < 3.6 else "o", "brow_r": 1.0, "brow_a": -0.6, "sweat": 1.0}, 0.3)
	else:
		_face({"eyes": "sclera", "mouth": "smile", "brow_r": 0.4}, 0.3)


# ---------------------------------------------------------------- Werkzeug

## Brust, Kopf (Winkel) und Becken (Versatz) zusätzlich zur Sitzhaltung
func _lean(chest: Vector3, head: Vector3, pelvis := Vector3.ZERO) -> void:
	scout.body["chest"] += chest * _w
	scout.body["head"] += head * _w
	scout.body["pelvis"] += pelvis * _w


## Unterschenkel links/rechts nach vorn schwingen
func _legs(l: float, r: float) -> void:
	scout.body["leg"][0][1] += l * _w
	scout.body["leg"][1][1] += r * _w


## Hand i an einen Punkt am Körper (für rechts angegeben, links gespiegelt)
func _one(i: int, p: Vector3, w: float, open := false) -> void:
	hand(i, body_point(Vector3(p.x * (-1.0 if i == 0 else 1.0), p.y, p.z)), w * _w, open)


func _both(p: Vector3, w: float, open := false) -> void:
	if w > 0.0:
		_one(0, p, w, open)
		_one(1, p, w, open)


## Gesicht nur setzen, wenn es sich ändert oder gleich abläuft
var _face_left := 0.0

func _face(f: Dictionary, seconds: float) -> void:
	_face_left -= get_process_delta_time()
	if f == _face_now and _face_left > 0.1:
		return
	_face_now = f
	_face_left = maxf(seconds, 0.5)
	face_for(f, _face_left + 0.1)

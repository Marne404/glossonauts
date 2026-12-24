class_name ScoutMoods
extends RefCounted
## Stimmungen, die man der ganzen Figur ansieht (nicht nur dem Gesicht): frieren, schwitzen, frische Luft genießen, Angst, müde, Freude, tanzen, schlafen.
## Laufen im Stehen und im Sitzen; scout.gd ruft pose() jedes Bild auf. arm, face und fx (Füße: Anheben, Kippen) werden geändert,
## zurück kommen Zusatzwinkel für Hüfte, Brust, Kopf, der Versatz des Körpers und wie stark die Arme beim Gehen noch schwingen.

## Schläge je Minute beim Tanzen
const BPM := 116.0
## So lange dauert eine Runde (s): fächeln, Stirn wischen, durchatmen / einnicken, hochschrecken, gähnen
const HOT_LOOP := 6.4
const TIRED_LOOP := 9.0
## Zzz alle … Sekunden
const ZZZ_EVERY := 2.8
## Ein tiefer Atemzug (s)
const FRESH_LOOP := 4.2

const HEAD_TURNS := [0.0, -0.55, -0.5, 0.45, 0.1, 0.6, -0.25]


## 0→1→0 zwischen a und b
static func _part(t: float, a: float, b: float, fade := 0.35) -> float:
	return smoothstep(a, a + fade, t) * (1.0 - smoothstep(b - fade, b, t))


static func pose(sc: Scout, mood: int, t: float, w: float, moving: float, arm: Array, face: Dictionary, fx: Array, st: Dictionary) -> Dictionary:
	var off := {"hip": Vector3.ZERO, "chest": Vector3.ZERO, "head": Vector3.ZERO, "rig": Vector3.ZERO, "swing": 1.0}
	var on := w * smoothstep(0.0, 0.4, t)
	var still := on * (1.0 - moving)
	# Hand i nach p (rechte Hand; links gespiegelt)
	var at := func(i: int, p: Vector3, wrist: Vector2, k: float) -> void:
		if k > 0.005:
			var m := -1.0 if i == 0 else 1.0
			arm[i] = Scout._blend_arm(arm[i], sc.reach(i, Vector3(p.x * m, p.y, p.z), Vector2(wrist.x, wrist.y * m)), k)
	var lying := sc.pose == Scout.Pose.LIE
	match mood:
		Scout.Mood.COLD:
			if lying:
				return off
			# Arme um sich geschlungen, zitternd in Schüben; zwischendurch die Oberarme reiben
			var gust := 0.35 + 0.65 * smoothstep(-0.2, 0.7, sin(t * 1.5))
			var rub := _part(fmod(t, 4.2), 1.4, 3.2) * sin(t * 13.0) * 0.045
			at.call(0, Vector3(-0.17, 0.87 + rub, -0.235), Vector2(0.1, 0.5), on)
			at.call(1, Vector3(-0.17, 0.80 - rub, -0.265), Vector2(0.1, 0.5), on)
			var sh := sin(t * 43.0) * 0.016 * gust
			off["chest"] = Vector3(-0.09, sh * 0.8, sh) * on
			off["hip"] = Vector3(-0.14, 0, 0) * on
			off["head"] = Vector3(-0.02, -sh, sh * 1.6) * on
			off["rig"] = Vector3(sh * 0.2, -0.028, 0) * still
			# von einem Fuß auf den anderen
			for i in 2:
				fx[i] = Vector2(0.035 * maxf(sin(t * 5.0 + i * PI), 0.0) * _part(fmod(t, 4.2), 0.0, 1.6), 0.0) * still
			off["swing"] = lerpf(1.0, 0.1, on)
			face["brow_r"] = 0.4
			if gust > 0.8 and w > 0.3 and face["eyes"] != "happy":
				face["eyes"] = "squeeze"
		Scout.Mood.HOT:
			if lying:
				return off
			var c := fmod(t, HOT_LOOP)
			var fan := _part(c, 0.0, 2.9) * still
			var wipe := _part(c, 3.0, 4.8, 0.4) * still
			var puff := _part(c, 4.7, HOT_LOOP, 0.4) * still
			# sich mit der flachen Hand Luft zufächeln
			var f := sin(t * 13.0)
			at.call(1, Vector3(0.17 + f * 0.035, 1.1, -0.40), Vector2(-0.35, 0.9 + f * 0.55), fan)
			# mit dem Handrücken über die Stirn
			var x := smoothstep(3.4, 4.3, c)
			at.call(0, Vector3(lerpf(-0.10, 0.2, x), 1.34 - 0.03 * x, -0.31), Vector2(0.5, 0.0), wipe)
			off["head"] = Vector3(0.12, -0.1, 0.06 * sin(t * 3.0)) * fan + Vector3(0.16, lerpf(-0.25, 0.25, x), 0.0) * wipe + Vector3(-0.22, 0, 0) * puff
			off["chest"] = Vector3(0.08, 0, 0) * (fan + wipe) + Vector3(-0.15, 0, 0) * puff
			off["rig"] = Vector3(0, -0.02 * puff, 0)
			if puff > 0.4:
				face["mouth"] = "o"
				face["eyes"] = "closed"
			elif wipe > 0.4:
				face["eyes"] = "squeeze"
				face["mouth"] = "wavy"
			var n := int(t / HOT_LOOP)
			if c > 4.3 and int(st.get("drop", -1)) != n and w > 0.5:
				st["drop"] = n
				sc.bubble("drop", 1.1, 0.7, 0.8)
		Scout.Mood.SCARED:
			if lying:
				return off
			# geduckt, Hände vor dem Mund, Blick huscht umher
			var tr := sin(t * 37.0) * 0.012
			at.call(0, Vector3(0.05, 0.99, -0.33), Vector2(-0.3, 0.3), on)
			at.call(1, Vector3(0.05, 0.96, -0.34), Vector2(-0.3, 0.3), on)
			var i := int(t / 0.85)
			var yaw: float = HEAD_TURNS[i % HEAD_TURNS.size()]
			off["chest"] = Vector3(-0.07, yaw * 0.25, tr) * on
			off["hip"] = Vector3(-0.2, 0, 0) * on
			off["head"] = Vector3(0.02, yaw, tr * 2.0) * on
			off["rig"] = Vector3(tr * 0.3, -0.055, 0.02) * still
			off["swing"] = lerpf(1.0, 0.1, on)
			if w > 0.3:
				sc._pupil = Vector2(clampf(yaw * 1.6, -1.0, 1.0), 0.0)
				face["mouth"] = "wavy" if i % 3 else "o"
				face["sweat"] = 1.0
		Scout.Mood.TIRED:
			if lying:
				return off
			var c := fmod(t, TIRED_LOOP)
			# einnicken, hochschrecken, gähnen
			var nod := smoothstep(0.8, 3.4, c) * (1.0 - smoothstep(3.55, 3.75, c)) * still
			var yawn := _part(c, 5.0, 7.6, 0.55) * still
			off["chest"] = Vector3(-0.07 + 0.14 * yawn, 0, sin(t * 0.9) * 0.05) * on
			off["head"] = Vector3(-0.1 - 0.34 * nod + 0.42 * yawn, 0, sin(t * 0.9 - 0.7) * 0.09 + 0.12 * nod) * on
			off["rig"] = Vector3(sin(t * 0.9) * 0.018, -0.022 - 0.012 * nod, 0) * still
			off["hip"] = Vector3((-0.07 - 0.1 * nod) * on, 0, sin(t * 0.9) * 0.03 * still)
			at.call(1, Vector3(0.05, 1.1, -0.37), Vector2(-0.5, 0.0), yawn)
			off["swing"] = lerpf(1.0, 0.6, on)
			face["lid"] = 0.62 + 0.3 * nod
			if nod > 0.82:
				face["eyes"] = "closed"
			elif c > 3.6 and c < 4.3 and still > 0.5:
				face["lid"] = 0.2
				face["brow_r"] = 0.5
			if yawn > 0.35:
				face["eyes"] = "closed"
				face["mouth"] = "open"
				face["open"] = 1.0
				face["brow_r"] = 0.3
		Scout.Mood.JOY:
			if lying:
				return off
			# beschwingt: wiegen und alle paar Sekunden zwei kleine Hüpfer
			var c := fmod(t, 3.6)
			var hop := _part(c, 0.0, 1.0, 0.15) * still
			var b := absf(sin(c * PI * 2.0)) * hop
			off["rig"] = Vector3(sin(t * 2.6) * 0.014 * still, 0.05 * b - 0.02 * hop, 0)
			fx[0] = Vector2(maxf(0.05 * b - 0.02 * hop, 0.0), -0.25 * b)
			fx[1] = fx[0]
			off["head"] = Vector3(0.05, 0, sin(t * 2.6) * 0.09) * on
			off["chest"] = Vector3(0.04, 0, -sin(t * 2.6) * 0.03) * on
			at.call(0, Vector3(0.17, 0.9 + 0.05 * b, -0.29), Vector2(-0.2, 0.0), hop)
			at.call(1, Vector3(0.17, 0.9 + 0.05 * b, -0.29), Vector2(-0.2, 0.0), hop)
			if t > 2.2 and hop < 0.3 and w > 0.3:
				face["mouth"] = "smile"
		Scout.Mood.DANCE:
			if lying:
				return off
			var beat := t * BPM / 60.0
			var s := sin(beat * PI)
			var dip := 0.5 - 0.5 * cos(beat * TAU)
			# acht Schläge Ellenbogen pumpen, acht Schläge Arme nach oben wiegen
			var up := smoothstep(7.6, 8.4, fmod(beat, 16.0)) * (1.0 - smoothstep(15.5, 16.0, fmod(beat, 16.0)))
			var d := on * lerpf(1.0, 0.4, moving)
			off["hip"] = Vector3(0, s * 0.16, s * 0.15) * d
			off["chest"] = Vector3(0.03, -s * 0.24, -s * 0.12) * d
			off["head"] = Vector3(-0.09 * dip + 0.05, s * 0.1, s * 0.14) * d
			off["rig"] = Vector3(s * 0.034, -0.045 * dip, 0) * still
			for i in 2:
				# die Ferse des entlasteten Fußes hebt sich
				fx[i] = Vector2(0.0, -0.42 * maxf(s if i == 0 else -s, 0.0)) * still
				var m := -1.0 if i == 0 else 1.0
				at.call(i, Vector3(0.24, 0.86 + 0.09 * s * m, -0.24 + 0.07 * s * m), Vector2(-0.1, 0.0), d * (1.0 - up))
				arm[i] = Scout._blend_arm(arm[i], [2.65, m * (0.42 + 0.0) - s * 0.3, 0.45, 0.0, 0.0, -s * 0.3], d * up)
			off["swing"] = lerpf(1.0, 0.2, on)
			if up > 0.5 and w > 0.3:
				face["mouth"] = "open"
				face["open"] = 0.6
		Scout.Mood.FRESH:
			if lying:
				return off
			# frische Luft genießen: Arme weit, Brust raus, Gesicht in den Wind, tief ein- und ausatmen
			var c := fmod(t, FRESH_LOOP) / FRESH_LOOP
			var air := smoothstep(0.0, 0.42, c) * (1.0 - smoothstep(0.52, 1.0, c))
			var gust := sin(t * 1.9) + 0.5 * sin(t * 3.3)
			for i in 2:
				at.call(i, Vector3(0.49, 0.93 + 0.11 * air + 0.012 * sin(t * 2.3 + i), -0.13 + 0.02 * gust), Vector2(-0.35, 0.35 + 0.05 * gust), on)
				fx[i] = Vector2(0.0, -0.3 * air) * still
			off["chest"] = Vector3(0.1 + 0.09 * air, 0, 0.02 * gust) * on
			off["hip"] = Vector3(-0.03, 0, -0.012 * gust) * on
			off["head"] = Vector3(0.2 + 0.1 * air, 0, 0.03 * gust) * on
			off["rig"] = Vector3(0.006 * gust, 0.02 * air, 0) * still
			off["swing"] = lerpf(1.0, 0.3, on)
			if w > 0.3 and c > 0.5 and c < 0.86:
				face["mouth"] = "open"
				face["open"] = 0.35
		Scout.Mood.ASLEEP:
			off["head"] = Vector3(sin(t * 1.35) * 0.025, 0, 0) * on
			var n := int((t - 0.9) / ZZZ_EVERY)
			if t > 0.9 and int(st.get("z", -1)) != n and w > 0.9:
				st["z"] = n
				sc.bubble("zzz", 2.3, 0.35, 0.9)
	return off
